import Foundation
import Combine
import SonaFamilyMigration

enum NativeParentPremiumStatus { case signedOut, signedIn, premium }

enum ParentRestoreError: LocalizedError {
    case invalidEmail, invalidCode, rateLimited, offline, invalidSession, changedHousehold, preview
    var errorDescription: String? {
        switch self {
        case .invalidEmail: return "Enter the parent email address used for the purchase."
        case .invalidCode: return "That code is invalid or expired. Request a new code."
        case .rateLimited: return "Too many attempts. Please try again later."
        case .offline: return "Sona couldn’t check family access. Connect to the internet and try again."
        case .invalidSession: return "Sign in again to restore your family’s access."
        case .changedHousehold: return "The family has changed. Reopen Settings to continue."
        case .preview: return "Email sign-in is available in the Sona family app."
        }
    }
}

/// The adult's sign-in proof is scoped to the local family. Authentication and
/// payment are independent: only a fresh, authoritative status response grants access.
@MainActor
final class NativeParentPremiumStore: ObservableObject {
    private struct Owner: Equatable {
        let origin: LegacyOrigin
        let account: String
    }
    private let client: NativeParentPremiumClient
    private let storage: any FamilyConnectionStorage
    private let installation: String
    private let now: () -> Date
    private let uptime: () -> TimeInterval
    private let lifetime: TimeInterval
    private var owner: Owner?
    private var sessionProof: String?
    private var authRevision = UUID()
    private var statusRevision = UUID()
    private var deadline: Date?
    private var uptimeDeadline: TimeInterval?
    private var expires: Task<Void, Never>?
    var accessChanged: (() -> Void)?

    init(client: NativeParentPremiumClient = .init(), storage: any FamilyConnectionStorage = FamilyKeychain(),
         defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init,
         uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, lifetime: TimeInterval = 180) {
        self.client = client
        self.storage = storage
        self.now = now
        self.uptime = uptime
        self.lifetime = lifetime
        // The install nonce is only a lookup namespace. It carries no access
        // and prevents a fresh container reusing the previous family's Keychain entry.
        let key = "sona.parent-premium.installation.v1"
        if let prior = defaults.string(forKey: key), UUID(uuidString: prior) != nil { installation = prior }
        else { installation = UUID().uuidString; defaults.set(installation, forKey: key) }
    }

    func bind(origin: LegacyOrigin?, fingerprint: String?) {
        let newOwner = origin.flatMap { origin in
            fingerprint.map { Owner(origin: origin, account: "parent-premium.v1|" + installation + "|" + origin.rawValue + "|" + $0) }
        }
        guard newOwner != owner else { return }
        authRevision = UUID()
        statusRevision = UUID()
        owner = newOwner
        sessionProof = nil
        clearGrant()
        if let newOwner { sessionProof = try? readProof(newOwner) }
        objectWillChange.send()
    }

    func status(for origin: LegacyOrigin) -> NativeParentPremiumStatus {
        guard owner?.origin == origin, sessionProof != nil else { return .signedOut }
        if let deadline, let uptimeDeadline, now() < deadline, uptime() < uptimeDeadline { return .premium }
        return .signedIn
    }

    func requestCode(email: String, origin: LegacyOrigin) async throws -> String {
        let current = try requireOwner(origin)
        let revision = authRevision
        let challenge = try await client.start(email: email)
        try check(current, revision)
        return challenge
    }

    func verify(email: String, code: String, challenge: String, origin: LegacyOrigin) async throws {
        let current = try requireOwner(origin)
        let revision = UUID()
        authRevision = revision
        let proof = try await client.verify(email: email, code: code, challenge: challenge)
        try check(current, revision)
        try storage.write(Data(proof.utf8), account: current.account)
        statusRevision = UUID()
        sessionProof = proof
        clearGrant()
        objectWillChange.send()
        try await refresh(origin: origin)
    }

    func refresh(origin: LegacyOrigin) async throws {
        let current = try requireOwner(origin)
        let auth = authRevision
        if sessionProof == nil {
            sessionProof = try readProof(current)
            if sessionProof != nil { objectWillChange.send() }
        }
        guard let proof = sessionProof else { return }
        let revision = UUID()
        statusRevision = revision
        let began = now()
        let beganUptime = uptime()
        let status = try await client.status(proof: proof)
        try check(current, auth)
        guard revision == statusRevision, proof == sessionProof else { return }
        if !status.signedIn {
            sessionProof = nil
            clearGrant()
            objectWillChange.send()
            try storage.delete(account: current.account)
        } else if status.premium {
            scheduleExpiry(at: began.addingTimeInterval(lifetime), uptimeDeadline: beganUptime + lifetime)
        } else {
            clearGrant()
        }
    }

    func signOut(origin: LegacyOrigin) async throws {
        let current = try requireOwner(origin)
        let savedProof = try readProof(current)
        // Clear the device first, including when the server is unreachable.
        try storage.delete(account: current.account)
        authRevision = UUID()
        statusRevision = UUID()
        sessionProof = nil
        clearGrant()
        objectWillChange.send()
        if let savedProof { try await client.logout(proof: savedProof) }
    }

    private func scheduleExpiry(at end: Date, uptimeDeadline endUptime: TimeInterval) {
        let remaining = min(end.timeIntervalSince(now()), endUptime - uptime())
        guard remaining > 0 else { clearGrant(); return }
        let wasGranted = owner.map { status(for: $0.origin) == .premium } ?? false
        expires?.cancel()
        deadline = end
        uptimeDeadline = endUptime
        expires = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.clearGrant()
        }
        objectWillChange.send()
        if !wasGranted { accessChanged?() }
    }

    private func clearGrant() {
        expires?.cancel()
        expires = nil
        guard deadline != nil else { return }
        deadline = nil
        uptimeDeadline = nil
        objectWillChange.send()
        accessChanged?()
    }

    private func requireOwner(_ origin: LegacyOrigin) throws -> Owner {
        guard let owner, owner.origin == origin else { throw ParentRestoreError.changedHousehold }
        return owner
    }

    private func check(_ previous: Owner, _ revision: UUID) throws {
        try Task.checkCancellation()
        guard previous == owner, revision == authRevision else { throw ParentRestoreError.changedHousehold }
    }

    private func readProof(_ owner: Owner) throws -> String? {
        guard let data = try storage.read(account: owner.account) else { return nil }
        let value = String(decoding: data, as: UTF8.self)
        guard NativeParentPremiumClient.isProof(value) else { throw ParentRestoreError.invalidSession }
        return value
    }
}

private final class ParentNoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct NativeParentPremiumClient {
    private static let host = "https://app.speaksona.com"
    private static let endpoint = URL(string: host + "/api/parent-offer")!
    private static let cookie = "__Host-sona-parent-premium"
    private let session: URLSession
    private let enabled: Bool

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 20
        session = URLSession(configuration: config, delegate: ParentNoRedirect(), delegateQueue: nil)
        enabled = Bundle.main.bundleIdentifier == "com.speaksona.app"
    }

    // Intercepted transport for the local native regression harness.
    init(session: URLSession) { self.session = session; enabled = true }

    struct AccountStatus: Decodable { let signedIn, premium: Bool }
    private struct Challenge: Decodable { let challenge: String }
    private struct SignIn: Decodable { let signedIn: Bool }

    static func isProof(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    func start(email: String) async throws -> String {
        let (data, _) = try await call(fields: ["action": "start", "email": email])
        guard let challenge = try? JSONDecoder().decode(Challenge.self, from: data).challenge,
              Self.isProof(challenge) else { throw ParentRestoreError.offline }
        return challenge
    }

    func verify(email: String, code: String, challenge: String) async throws -> String {
        let (data, response) = try await call(fields: ["action": "verify", "email": email, "code": code, "challenge": challenge])
        guard (try? JSONDecoder().decode(SignIn.self, from: data).signedIn) == true,
              let field = response.value(forHTTPHeaderField: "Set-Cookie"),
              let cookie = HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": field], for: Self.endpoint)
                .first(where: { $0.name == Self.cookie && $0.isSecure && $0.isHTTPOnly &&
                    $0.path == "/" && $0.domain == Self.endpoint.host }),
              Self.isProof(cookie.value) else { throw ParentRestoreError.invalidSession }
        return cookie.value
    }

    func status(proof: String) async throws -> AccountStatus {
        let (data, _) = try await call(proof: proof)
        guard let status = try? JSONDecoder().decode(AccountStatus.self, from: data),
              status.signedIn || !status.premium else { throw ParentRestoreError.offline }
        return status
    }

    func logout(proof: String) async throws {
        _ = try await call(fields: ["action": "logout"], proof: proof)
    }

    private func call(fields: [String: String]? = nil, proof: String? = nil) async throws -> (Data, HTTPURLResponse) {
        guard enabled else { throw ParentRestoreError.preview }
        var req = URLRequest(url: Self.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.httpShouldHandleCookies = false
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let proof {
            guard Self.isProof(proof) else { throw ParentRestoreError.invalidSession }
            req.setValue(Self.cookie + "=" + proof, forHTTPHeaderField: "Cookie")
        }
        if let fields {
            req.httpMethod = "POST"
            req.setValue(Self.host, forHTTPHeaderField: "Origin")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONEncoder().encode(fields)
        }
        let result: (Data, URLResponse)
        do { result = try await session.data(for: req) }
        catch { try Task.checkCancellation(); throw ParentRestoreError.offline }
        guard let http = result.1 as? HTTPURLResponse, http.url == Self.endpoint else { throw ParentRestoreError.offline }
        switch http.statusCode {
        case 200: return (result.0, http)
        case 400: throw fields?["action"] == "start" ? ParentRestoreError.invalidEmail : ParentRestoreError.invalidCode
        case 429: throw ParentRestoreError.rateLimited
        default: throw ParentRestoreError.offline
        }
    }
}
