import Foundation
import SonaFamilyMigration

/// Quietly re-checks access a parent restored by email, at launch and when the
/// app comes back to the front, at most once a day. It asks only about the saved
/// email. A request that fails, or a reply that is not clear, changes nothing.
@MainActor public final class FamilyWebsiteAccessRefresher {
    public static let interval: TimeInterval = 86_400
    private let repository: NativeFamilyRepository
    private let client: any FamilyEmailRestoreClient
    private let defaults: UserDefaults
    private let now: () -> Date
    private let available: Bool
    private let onChanged: @MainActor () async -> Void
    private var running = false
    private var held: Held?
    private struct Held {
        let answer: NativeFamilyWebsiteAnswer, email: String, at: Date
        let origin: LegacyOrigin, token: NativeFamilyWebsiteRestoreToken
    }

    public convenience init(repository: NativeFamilyRepository, onChanged: @escaping @MainActor () async -> Void) {
        self.init(repository: repository, client: FamilyWebsiteSubscriptionClient(), defaults: .standard, now: Date.init,
                  actualBundleIdentifier: Bundle.main.bundleIdentifier, onChanged: onChanged)
    }
    init(repository: NativeFamilyRepository, client: any FamilyEmailRestoreClient, defaults: UserDefaults,
         now: @escaping () -> Date, actualBundleIdentifier: String?, onChanged: @escaping @MainActor () async -> Void = {}) {
        self.repository = repository; self.client = client; self.defaults = defaults
        self.now = now; self.onChanged = onChanged
        available = actualBundleIdentifier == "com.speaksona.app"
    }

    /// `mayRemove` is asked after the server answers, right before saving. A
    /// removal that arrives during play waits for `applyHeldRemoval`.
    @discardableResult
    public func refreshIfDue(origin: LegacyOrigin, mayRemove: @MainActor () -> Bool) async -> NativeFamilyWebsiteCheckResult? {
        guard available, !running else { return nil }
        running = true
        defer { running = false }
        guard let saved = (try? await repository.snapshot())?.websiteAccess?[origin.rawValue], saved.active,
              !within(saved.checkedAt), !within(lastTry(origin)),
              let token = try? await repository.websiteRestoreToken(for: origin) else { return nil }
        // A try counts even when it fails, so a bad connection is not asked again
        // at every open. Access is kept meanwhile.
        defaults.set(now().timeIntervalSince1970, forKey: key(origin))
        guard let answer = try? await client.websiteAnswer(email: saved.email), !Task.isCancelled else { return nil }
        return await apply(.init(answer: answer, email: saved.email, at: now(), origin: origin, token: token), mayRemove: mayRemove())
    }

    /// Call when a game, book or story closes. Asks the server nothing.
    @discardableResult
    public func applyHeldRemoval(mayRemove: @MainActor () -> Bool) async -> NativeFamilyWebsiteCheckResult? {
        guard let waiting = held, mayRemove() else { return nil }
        held = nil
        // An answer older than a day is asked again rather than trusted.
        guard within(waiting.at) else { return nil }
        return await apply(waiting, mayRemove: true)
    }

    private func apply(_ check: Held, mayRemove: Bool) async -> NativeFamilyWebsiteCheckResult? {
        guard let result = try? await repository.recordWebsiteCheck(check.answer, email: check.email, at: check.at,
            origin: check.origin, expected: check.token, mayRemove: mayRemove) else { return nil }
        held = result == .held ? check : nil
        if result == .updated || result == .removed { await onChanged() }
        return result
    }

    private func key(_ origin: LegacyOrigin) -> String { "sona.website-access.tried.v1|" + origin.rawValue }
    private func lastTry(_ origin: LegacyOrigin) -> Date {
        Date(timeIntervalSince1970: defaults.double(forKey: key(origin)))
    }
    /// A time in the future (the phone's clock was moved) does not count.
    private func within(_ date: Date) -> Bool { (0..<Self.interval).contains(now().timeIntervalSince(date)) }
}
