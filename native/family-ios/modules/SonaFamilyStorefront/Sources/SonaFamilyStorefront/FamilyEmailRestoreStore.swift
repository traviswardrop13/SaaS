import Foundation
import Combine
import SonaFamilyMigration

public enum FamilyEmailRestoreError: Error, Equatable { case invalidEmail, unavailable, invalidResponse }

/// Only a confirmed endpoint answer returns Bool; a request failure throws.
public protocol FamilyEmailRestoreClient: Sendable {
    func subscriptionActive(email: String) async throws -> Bool
    /// The same answer with the type and end date the server gave.
    func websiteAnswer(email: String) async throws -> NativeFamilyWebsiteAnswer
}
public extension FamilyEmailRestoreClient {
    func websiteAnswer(email: String) async throws -> NativeFamilyWebsiteAnswer {
        .init(active: try await subscriptionActive(email: email))
    }
}

/// The existing family subscription endpoint, never a checkout, SDK identity
/// call or clinician endpoint. No URL, error body or address is logged.
public struct FamilyWebsiteSubscriptionClient: FamilyEmailRestoreClient {
    private let session: URLSession
    public init(session: URLSession) { self.session = session }
    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil; configuration.httpCookieStorage = nil; configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 15; configuration.timeoutIntervalForResource = 20
        session = URLSession(configuration: configuration)
    }

    static func request(email: String) throws -> URLRequest {
        guard let address = NativeFamilyWebsiteAccess.normalizedEmail(email) else { throw FamilyEmailRestoreError.invalidEmail }
        // URLQueryItem permits a literal '+', which this server's URLSearchParams
        // reads as a space. Match encodeURIComponent, including plus addresses.
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        guard let escaped = address.addingPercentEncoding(withAllowedCharacters: allowed),
              let url = URL(string: "https://app.speaksona.com/api/subscription?email=" + escaped) else {
            throw FamilyEmailRestoreError.invalidEmail
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "GET"; request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpShouldHandleCookies = false
        return request
    }

    /// The server's subscription lookup is case-sensitive. Ask for the address
    /// as typed first, because a plan can be stored with capitals, then for its
    /// lowercase spelling. Only two confirmed answers of no make a no.
    public func websiteAnswer(email: String) async throws -> NativeFamilyWebsiteAnswer {
        let typed = try await confirmed(email: email), lower = email.lowercased()
        return typed.active || lower == email ? typed : try await confirmed(email: lower)
    }
    public func subscriptionActive(email: String) async throws -> Bool {
        try await websiteAnswer(email: email).active
    }

    private func confirmed(email: String) async throws -> NativeFamilyWebsiteAnswer {
        let request = try Self.request(email: email)
        do {
            let (data, response) = try await session.data(for: request, delegate: WebsiteRestoreRedirectGuard())
            guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), data.count <= 64_000,
                  let reply = try? JSONDecoder().decode(Reply.self, from: data), reply.ok, let active = reply.active else {
                throw FamilyEmailRestoreError.invalidResponse
            }
            return Self.answer(active: active, kind: reply.kind, exp: reply.exp)
        } catch let error as FamilyEmailRestoreError { throw error }
        catch is CancellationError { throw CancellationError() }
        catch { throw FamilyEmailRestoreError.unavailable }
    }
    /// `exp` is milliseconds, and 0 or missing means no end. An end date that
    /// cannot be read leaves the type unnamed, so it never reads as "forever".
    private static func answer(active: Bool, kind: String?, exp: Exp) -> NativeFamilyWebsiteAnswer {
        guard active, let kind else { return .init(active: active) }
        switch (kind, exp) {
        case (NativeFamilyWebsiteAnswer.once, _), (NativeFamilyWebsiteAnswer.subscription, _): return .init(active: true, kind: kind)
        case (NativeFamilyWebsiteAnswer.apple, .none): return .init(active: true, kind: kind)
        case (NativeFamilyWebsiteAnswer.apple, .at(let end)): return .init(active: true, kind: kind, expiresAt: end)
        default: return .init(active: true)
        }
    }
    private enum Exp { case none, at(Date), unreadable }
    private struct Reply: Decodable {
        let ok: Bool, active: Bool?, kind: String?, exp: Exp
        private enum Key: String, CodingKey { case ok, active, kind, exp }
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            ok = try values.decode(Bool.self, forKey: .ok)
            active = try values.decodeIfPresent(Bool.self, forKey: .active)
            // Optional detail. A strange one must not fail a parent's Restore.
            kind = try? values.decodeIfPresent(String.self, forKey: .kind)
            if !values.contains(.exp) || (try? values.decodeNil(forKey: .exp)) == true { exp = .none }
            else if let ms = try? values.decode(Double.self, forKey: .exp), ms.isFinite, ms >= 0, ms < 1e14 {
                exp = ms == 0 ? .none : .at(Date(timeIntervalSince1970: ms / 1_000))
            } else { exp = .unreadable }
        }
    }
}

private final class WebsiteRestoreRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public enum FamilyEmailRestoreNotice: Equatable, Sendable {
    case restored, noSubscription, invalidEmail, unavailable, savePending, changed
    public var text: String {
        switch self {
        case .restored: return "Your website access is restored."
        case .noSubscription: return "No website access found for that email."
        case .invalidEmail: return "Enter a valid email."
        case .unavailable: return "Couldn’t check right now. Check your connection and try again."
        case .savePending: return "Sona couldn’t save this access check on your device yet. Try saving again."
        case .changed: return "Your plan changed while this check was running. Please check again."
        }
    }
}

/// Construct only inside the existing Grown-ups presentation. Initialization
/// makes no request; preview bundles cannot restore even with an injected client.
@MainActor public final class FamilyEmailRestoreStore: ObservableObject {
    @Published public private(set) var busy = false
    @Published public private(set) var needsSaveRetry = false
    @Published public private(set) var notice: FamilyEmailRestoreNotice?
    public let origin: LegacyOrigin
    public let isAvailable: Bool
    public var canRestore: Bool { isAvailable && !busy && !needsSaveRetry }
    private let repository: NativeFamilyRepository?
    private let client: any FamilyEmailRestoreClient
    private let onChanged: @MainActor () async -> Void
    private var pending: Pending?
    private struct Pending {
        let answer: NativeFamilyWebsiteAnswer; let email: String; let checkedAt: Date
        let token: NativeFamilyWebsiteRestoreToken; let operationID: UUID
    }

    public convenience init(repository: NativeFamilyRepository?, origin: LegacyOrigin,
                            client: (any FamilyEmailRestoreClient)? = nil,
                            onChanged: @escaping @MainActor () async -> Void = {}) {
        self.init(repository: repository, origin: origin, client: client ?? FamilyWebsiteSubscriptionClient(),
                  actualBundleIdentifier: Bundle.main.bundleIdentifier, onChanged: onChanged)
    }
    init(repository: NativeFamilyRepository?, origin: LegacyOrigin, client: any FamilyEmailRestoreClient,
         actualBundleIdentifier: String?, onChanged: @escaping @MainActor () async -> Void = {}) {
        self.repository = repository; self.origin = origin; self.client = client; self.onChanged = onChanged
        isAvailable = actualBundleIdentifier == "com.speaksona.app" && repository != nil
    }

    public func restore(email: String) async {
        guard canRestore, let repository else { return }
        guard let address = NativeFamilyWebsiteAccess.normalizedEmail(email) else { notice = .invalidEmail; return }
        busy = true; notice = nil
        defer { busy = false }
        do {
            let token = try await repository.websiteRestoreToken(for: origin)
            try Task.checkCancellation()
            let reply = try await client.websiteAnswer(email: address)
            try Task.checkCancellation()
            let answer = Pending(answer: reply, email: address, checkedAt: Date(), token: token, operationID: UUID())
            pending = answer
            await save(answer)
        } catch { notice = .unavailable }
    }

    public func retrySave() async {
        guard isAvailable, !busy, let pending else { return }
        busy = true; defer { busy = false }
        await save(pending)
    }
    private func save(_ answer: Pending) async {
        guard let repository else { return }
        do {
            let result = try await repository.recordWebsiteRestore(active: answer.answer.active, email: answer.email,
                checkedAt: answer.checkedAt, origin: origin, expected: answer.token, operationID: answer.operationID,
                kind: answer.answer.kind, expiresAt: answer.answer.expiresAt)
            pending = nil; needsSaveRetry = false
            switch result {
            case .recorded(let saved): notice = saved.active ? .restored : .noSubscription
            case .noMatchingSubscription: notice = .noSubscription
            case .superseded: notice = .changed
            }
            await onChanged()
        } catch { needsSaveRetry = true; notice = .savePending }
    }
}
