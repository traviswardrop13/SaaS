import Foundation

/// A server-confirmed website subscription for this local household. It stays
/// in the protected native document, separate from Apple and ordinary backups.
public struct NativeFamilyWebsiteAccess: Codable, Equatable, Sendable {
    public let active: Bool
    public let email: String
    public let checkedAt: Date
    public let revision: UUID
    public let operationID: UUID
    /// What the server said this access is. Nil on every record 1.0.19 saved.
    /// Text, not an enum: an unknown word must never make the family's whole
    /// document unreadable.
    public let kind: String?
    /// The end of an App Store period, when the server gave one.
    public let expiresAt: Date?
    /// The first of two clear "not active" answers. See `NativeFamilyWebsiteCheck`.
    public let inactiveSince: Date?

    init(active: Bool, email: String, checkedAt: Date, revision: UUID, operationID: UUID,
         kind: String? = nil, expiresAt: Date? = nil, inactiveSince: Date? = nil) {
        self.active = active; self.email = email; self.checkedAt = checkedAt
        self.revision = revision; self.operationID = operationID
        self.kind = kind; self.expiresAt = expiresAt; self.inactiveSince = inactiveSince
    }

    public static func normalizedEmail(_ value: String) -> String? {
        let address = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return address.range(of: "^\\S+@\\S+\\.\\S+$", options: .regularExpression) != nil ? address : nil
    }
}

/// One confirmed reply from /api/subscription. `kind` is nil when the server
/// named no type this version knows, or gave an end date it cannot read.
public struct NativeFamilyWebsiteAnswer: Equatable, Sendable {
    public static let once = "once", subscription = "subscription", apple = "apple"
    public let active: Bool
    public let kind: String?
    public let expiresAt: Date?
    public init(active: Bool, kind: String? = nil, expiresAt: Date? = nil) {
        self.active = active
        self.kind = kind
        self.expiresAt = kind == Self.apple ? expiresAt : nil
    }
}

/// What an automatic re-check may do to saved website access. It leans toward
/// keeping: only a subscription, or an App Store plan past its end date, can
/// ever be turned off, and only by two clear answers three days apart.
enum NativeFamilyWebsiteCheck: Equatable {
    case keep
    case update(kind: String?, expiresAt: Date?, inactiveSince: Date?)
    case remove

    static let confirmAfter: TimeInterval = 3 * 86_400

    static func decide(_ saved: NativeFamilyWebsiteAccess, _ answer: NativeFamilyWebsiteAnswer, at now: Date) -> Self {
        guard saved.active else { return .keep }
        if answer.active {
            // Lifetime stays lifetime, even if a later reply names a subscription.
            var kind = saved.kind, end = saved.expiresAt
            if let named = answer.kind, kind != NativeFamilyWebsiteAnswer.once { kind = named; end = answer.expiresAt }
            if kind == saved.kind, end == saved.expiresAt, saved.inactiveSince == nil { return .keep }
            return .update(kind: kind, expiresAt: end, inactiveSince: nil)
        }
        switch saved.kind {
        case NativeFamilyWebsiteAnswer.subscription: break
        case NativeFamilyWebsiteAnswer.apple:
            guard let end = saved.expiresAt, now >= end else { return .keep }
        default:
            // Lifetime, or a record from before types were saved. The server can
            // answer "not active" for a real lifetime buyer (a lost or unset data
            // store skips the lifetime grant), so that answer proves nothing here.
            return .keep
        }
        // A first date in the future means the phone's clock moved. Start again.
        guard let first = saved.inactiveSince, first <= now else {
            return .update(kind: saved.kind, expiresAt: saved.expiresAt, inactiveSince: now)
        }
        return now.timeIntervalSince(first) >= confirmAfter ? .remove : .keep
    }
}

public enum NativeFamilyWebsiteCheckResult: Equatable, Sendable {
    case kept, updated, removed
    /// The answer calls for a removal, but not while the child is playing.
    case held
    /// The email or the record changed while the server was answering.
    case superseded
}

/// A same-document fence, never an account ID or a portable grant. Callers get
/// this from the repository before asking the existing subscription endpoint.
public struct NativeFamilyWebsiteRestoreToken: Equatable, Sendable {
    let subscriptionJSON: String?
    let revision: UUID?
}

public enum NativeFamilyWebsiteRestoreResult: Equatable, Sendable {
    case recorded(NativeFamilyWebsiteAccess)
    case noMatchingSubscription
    case superseded
}

public extension NativeFamilyRepository {
    func websiteRestoreToken(for origin: LegacyOrigin) throws -> NativeFamilyWebsiteRestoreToken {
        guard let document = try snapshot() else { throw NativeFamilyRepositoryError.notSeeded }
        guard let family = document.origins[origin.rawValue] else { throw NativeFamilyRepositoryError.originNotFound }
        return .init(subscriptionJSON: family.storage["sona.sub.v1"], revision: document.websiteAccess?[origin.rawValue]?.revision)
    }

    /// Persist only a confirmed answer against the origin captured by its parent
    /// action. A sibling/family switch cannot retarget it. A failed request never
    /// calls this method. Original Apple evidence and all child records stay held.
    @discardableResult
    func recordWebsiteRestore(active: Bool, email: String, checkedAt: Date, origin: LegacyOrigin,
                              expected: NativeFamilyWebsiteRestoreToken, operationID: UUID,
                              kind: String? = nil, expiresAt: Date? = nil) throws -> NativeFamilyWebsiteRestoreResult {
        guard let address = NativeFamilyWebsiteAccess.normalizedEmail(email), checkedAt.timeIntervalSince1970.isFinite else {
            throw NativeFamilyRepositoryError.invalidProfile
        }
        return try change { document in
            guard let family = document.origins[origin.rawValue] else { throw NativeFamilyRepositoryError.originNotFound }
            let current = document.websiteAccess?[origin.rawValue]
            if current?.operationID == operationID {
                guard current?.active == active, current?.email == address, current?.checkedAt == checkedAt else {
                    throw NativeFamilyRepositoryError.operationConflict
                }
                return .recorded(current!)
            }
            guard current?.revision == expected.revision,
                  family.storage["sona.sub.v1"] == expected.subscriptionJSON else { return .superseded }
            if !active {
                // Match Sona.restore: a negative about another address says
                // nothing about the cached subscription, including old records
                // with a missing/unrecognised source. Apple is never this grant.
                let matches: Bool
                if let current {
                    matches = current.active && current.email.lowercased() == address.lowercased()
                } else {
                    let cached = NativeFamilyOrigin.object(family.storage["sona.sub.v1"]) ?? [:]
                    let value = cached["active"]
                    let cachedActive: Bool
                    if let text = value as? String { cachedActive = !text.isEmpty }
                    else if let number = value as? NSNumber { cachedActive = number.doubleValue != 0 }
                    else { cachedActive = value != nil && !(value is NSNull) }
                    matches = cachedActive && (cached["source"] as? String) != "apple" &&
                        (cached["email"] as? String)?.lowercased() == address.lowercased()
                }
                guard matches else { return .noMatchingSubscription }
            }
            // Typing the same email again never forgets that it was lifetime.
            let lifetime = active && current?.active == true && current?.kind == NativeFamilyWebsiteAnswer.once &&
                current?.email.lowercased() == address.lowercased()
            let recorded = NativeFamilyWebsiteAccess(active: active, email: address, checkedAt: checkedAt,
                                                     revision: UUID(), operationID: operationID,
                                                     kind: lifetime ? NativeFamilyWebsiteAnswer.once : active ? kind : nil,
                                                     expiresAt: lifetime || !active ? nil : expiresAt)
            var values = document.websiteAccess ?? [:]; values[origin.rawValue] = recorded
            document.websiteAccess = values
            return .recorded(recorded)
        }
    }

    /// Apply one automatic re-check to exactly the record it asked about. No
    /// other grant is read or written: App Store, founder, founding family, free
    /// era and therapist access all live outside this record.
    @discardableResult
    func recordWebsiteCheck(_ answer: NativeFamilyWebsiteAnswer, email: String, at now: Date, origin: LegacyOrigin,
                            expected: NativeFamilyWebsiteRestoreToken, mayRemove: Bool) throws -> NativeFamilyWebsiteCheckResult {
        try change { document in
            guard let family = document.origins[origin.rawValue] else { throw NativeFamilyRepositoryError.originNotFound }
            guard let saved = document.websiteAccess?[origin.rawValue], saved.active, saved.email == email,
                  saved.revision == expected.revision,
                  family.storage["sona.sub.v1"] == expected.subscriptionJSON else { return .superseded }
            func save(active: Bool, kind: String?, expiresAt: Date?, inactiveSince: Date?) {
                document.websiteAccess?[origin.rawValue] = NativeFamilyWebsiteAccess(
                    active: active, email: saved.email, checkedAt: now, revision: UUID(), operationID: UUID(),
                    kind: kind, expiresAt: expiresAt, inactiveSince: inactiveSince)
            }
            switch NativeFamilyWebsiteCheck.decide(saved, answer, at: now) {
            case .keep: return .kept
            case .update(let kind, let end, let since):
                save(active: true, kind: kind, expiresAt: end, inactiveSince: since)
                return .updated
            case .remove:
                guard mayRemove else { return .held }
                save(active: false, kind: saved.kind, expiresAt: saved.expiresAt, inactiveSince: saved.inactiveSince)
                return .removed
            }
        }
    }
}
