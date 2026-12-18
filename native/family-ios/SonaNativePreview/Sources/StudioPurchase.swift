#if DEBUG || SONA_STUDIO
import Foundation
import Combine
#if SONA_STUDIO_SALES
import StoreKit

extension StudioCreatorProof {
    init?(verified value: StoreKit.Transaction, signed: String) {
        let kind: Kind
        switch value.productType {
        case .autoRenewable: kind = .autoRenewable
        case .nonConsumable: kind = .nonConsumable
        default: return nil
        }
        let remoteAllowed = Self.isProduction(value)
        self.init(bundle: value.appBundleID, product: value.productID, group: value.subscriptionGroupID,
                  kind: kind, revoked: value.revocationDate != nil, upgraded: value.isUpgraded,
                  expiry: value.expirationDate, signed: signed, remoteAllowed: remoteAllowed)
    }

    private static func isProduction(_ value: StoreKit.Transaction) -> Bool {
        if #available(iOS 16, *) { return value.environment == .production }
        return value.environmentStringRepresentation == "Production"
    }
}
#endif

/// Studio is part of Sona Premium. The family storefront owns purchases and
/// restores. Only a live Apple proof can be sent to the hosted writer.
@MainActor
final class StudioPurchase: ObservableObject {
    @Published private(set) var busy = true
    @Published private var familyAccess = false
    @Published private var serverReady = false
    var onlineReady: Bool { serverReady && transaction != nil }

    #if SONA_STUDIO_SALES
    @Published private var proof: StudioCreatorProof?
    var unlocked: Bool { familyAccess || proof?.isCurrent() == true }
    var transaction: String? { proof?.transaction() }
    private var updates: Task<Void, Never>?
    private var expiryCheck: Task<Void, Never>?
    private var readiness: Task<Void, Never>?
    private var refreshID = UUID()

    deinit { updates?.cancel(); expiryCheck?.cancel(); readiness?.cancel() }

    private var available: Bool { Bundle.main.bundleIdentifier == StudioCreatorProof.bundleID }

    private static func checkWriter() async throws -> Bool {
        struct Reply: Decodable { let ok: Bool; let entitlement: String }
        let url = URL(string: "https://app.speaksona.com/api/studio")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpShouldHandleCookies = false
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard response.url == url, (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 512 else { return false }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        return reply.ok && reply.entitlement == "full"
    }

    private func currentProof(matching expected: String? = nil) async -> StudioCreatorProof? {
        var local: StudioCreatorProof?
        for await evidence in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let value) = evidence else { continue }
            guard let eligible = StudioCreatorProof(verified: value, signed: evidence.jwsRepresentation) else { continue }
            if let expected {
                if eligible.transaction() == expected { return eligible }
            } else if eligible.transaction() != nil {
                return eligible
            } else {
                local = eligible
            }
        }
        return local
    }

    func confirm(_ expected: String) async throws {
        try Task.checkCancellation()
        guard available, transaction == expected else { throw StudioFailure.subscription }
        let live = await currentProof(matching: expected)
        try Task.checkCancellation()
        guard live?.transaction() == expected, transaction == expected else { throw StudioFailure.subscription }
    }

    private func scheduleExpiry(_ expiry: Date) {
        // A subscription can expire while the adult is editing, without a
        // transaction update. The getters also check time at point of use.
        expiryCheck = Task { [weak self] in
            while expiry > Date() {
                let delay = max(0.01, min(86_400, expiry.timeIntervalSinceNow))
                do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            self?.expiryCheck = nil
            await self?.refresh()
        }
    }

    private func watchChanges() {
        guard updates == nil else { return }
        // RevenueCat owns finishing transactions. Listen for approvals,
        // upgrades and refunds, including the existing lifetime purchase.
        updates = Task { [weak self] in
            for await evidence in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { return }
                guard case .verified(let value) = evidence,
                      StudioCreatorProof.subscriptions.contains(value.productID) ||
                      value.productID == StudioCreatorProof.lifetime else { continue }
                await self?.refresh()
            }
        }
    }
    #else
    var transaction: String? { nil }
    var unlocked: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    func confirm(_ expected: String) async throws { throw StudioFailure.subscription }
    #endif

    /// Only non-Apple grants from the active family record. This never
    /// supplies a transaction, authorizes remote work or persists a grant.
    func updatePremiumAccess(_ granted: Bool) {
        #if SONA_STUDIO_SALES
        familyAccess = available && granted
        #endif
    }

    func refresh() async {
        #if SONA_STUDIO_SALES
        guard available else { busy = false; return }
        let id = UUID()
        refreshID = id
        busy = true
        watchChanges()
        let current = await currentProof()
        guard refreshID == id else { return }
        busy = false
        expiryCheck?.cancel()
        if let expiry = current?.expiry { scheduleExpiry(expiry) }
        readiness?.cancel()
        // Never offer a stale remote action during a new readiness check.
        serverReady = false
        proof = current
        guard transaction != nil else { serverReady = false; return }
        // The network cannot delay access to on-device creation.
        readiness = Task { [weak self] in
            let ready = (try? await Self.checkWriter()) == true
            guard !Task.isCancelled, self?.refreshID == id else { return }
            self?.serverReady = ready
        }
        #else
        busy = false
        #endif
    }
}
#endif
