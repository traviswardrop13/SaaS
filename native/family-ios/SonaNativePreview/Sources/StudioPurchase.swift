#if DEBUG || SONA_STUDIO
import Foundation
import Combine
#if SONA_STUDIO_SALES
import StoreKit
import RevenueCat
import SonaFamilyAccess
#endif

/// An adult-only upgrade. Keep the existing family storefront, anonymous
/// RevenueCat identity and grandfathered catalog access completely separate.
/// Never persist the signed transaction, or let a preview turn on purchases.
@MainActor
final class StudioPurchase: ObservableObject {
    @Published private(set) var unlocked = false
    @Published private(set) var price: String?
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    #if SONA_STUDIO_SALES
    private static let productID = StudioCreatorProof.productID
    private static let groupID = StudioCreatorProof.groupID
    private var proof: StudioCreatorProof?
    var transaction: String? { proof?.transaction() }
    private var updates: Task<Void, Never>?
    private var expiryCheck: Task<Void, Never>?
    private var refreshPending = false

    deinit { updates?.cancel(); expiryCheck?.cancel() }

    private var available: Bool {
        Bundle.main.bundleIdentifier == "com.speaksona.app" && Purchases.isConfigured
    }

    private var maySell: Bool {
        available && (try? FamilyAccessConfiguration.bundled().freeMode) == false
    }

    // A build flag alone cannot start selling. If the server is disabled,
    // unreachable or missing a prerequisite, leave only Restore available.
    private func salesReady() async throws -> Bool {
        struct Reply: Decodable { let ok: Bool; let product: String }
        let url = URL(string: "https://app.speaksona.com/api/studio")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpShouldHandleCookies = false
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard response.url == url, (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 512 else { return false }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        return reply.ok && reply.product == Self.productID
    }

    private func package() async throws -> RevenueCat.Package? {
        guard maySell, try await salesReady() else { return nil }
        let offers = try await Purchases.shared.offerings()
        return offers.offering(identifier: "studio")?.availablePackages.first { package in
            let p = package.storeProduct
            return p.productIdentifier == Self.productID &&
                p.subscriptionGroupIdentifier == Self.groupID &&
                p.productCategory == .subscription &&
                p.subscriptionPeriod?.unit == .month && p.subscriptionPeriod?.value == 1 &&
                p.introductoryDiscount == nil && p.price > 0 &&
                !p.localizedPriceString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    // StoreKit proves this is an eligible local transaction. The server
    // independently verifies its signature, current status and revocation
    // before spending anything. A family login or "full" never grants this.
    private func currentProof() async -> StudioCreatorProof? {
        for await evidence in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let value) = evidence else { continue }
            guard let eligible = StudioCreatorProof(product: value.productID, group: value.subscriptionGroupID,
                autoRenewable: value.productType == .autoRenewable, revoked: value.revocationDate != nil,
                upgraded: value.isUpgraded, expiry: value.expirationDate, signed: evidence.jwsRepresentation)
            else { continue }
            return eligible
        }
        return nil
    }

    func confirm(_ expected: String) async throws {
        try Task.checkCancellation()
        guard available, transaction == expected else { throw StudioFailure.subscription }
        let live = await currentProof()
        try Task.checkCancellation()
        guard live?.transaction() == expected, transaction == expected else { throw StudioFailure.subscription }
    }

    private func checkCurrent() async {
        let current = await currentProof()
        expiryCheck?.cancel()
        proof = current
        unlocked = transaction != nil
        guard unlocked, let expiry = current?.expiry else { return }
        price = nil
        message = nil
        // A subscription can expire while the adult is still editing, without
        // a transaction update. The getter also checks time at point of use.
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

    private func finishOperation() {
        busy = false
        guard refreshPending else { return }
        refreshPending = false
        Task { [weak self] in await self?.refresh() }
    }

    private func watchChanges() {
        guard updates == nil else { return }
        // RevenueCat owns finishing transactions. This listener only refreshes
        // the visible creator after Ask to Buy approval, an upgrade or a refund.
        updates = Task { [weak self] in
            for await evidence in StoreKit.Transaction.updates {
                if Task.isCancelled { return }
                guard case .verified(let value) = evidence, value.subscriptionGroupID == Self.groupID else { continue }
                await self?.refresh()
            }
        }
    }
    #else
    var transaction: String? { nil }
    #endif

    func refresh() async {
        #if SONA_STUDIO_SALES
        guard !busy else { refreshPending = true; return }
        busy = true; message = nil; price = nil
        defer { finishOperation() }
        // The adult can open Studio before the normal storefront has appeared.
        // Use that storefront's idempotent initializer and anonymous identity.
        if !Purchases.isConfigured {
            try? await NativeStorefrontHost.makeClient()?.configurePreservingIdentity()
        }
        guard available else {
            expiryCheck?.cancel()
            proof = nil
            unlocked = false
            message = "Studio purchases aren’t available right now."
            return
        }
        watchChanges()
        await checkCurrent()
        guard !unlocked else { return }
        let offer = try? await package()
        price = offer?.storeProduct.localizedPriceString
        if price == nil { message = "Studio isn’t available for purchase right now." }
        #endif
    }

    func buy() async {
        #if SONA_STUDIO_SALES
        guard maySell, !busy, !unlocked, let shown = price else { return }
        busy = true; message = nil
        defer { finishOperation() }
        await checkCurrent()
        guard !unlocked else { return }
        do {
            guard let offer = try await package() else {
                price = nil; message = "Studio isn’t available for purchase right now."; return
            }
            guard shown == offer.storeProduct.localizedPriceString else {
                price = offer.storeProduct.localizedPriceString
                message = "The price has changed. Please check the new price first."
                return
            }
            try Task.checkCancellation()
            let result = try await Purchases.shared.purchase(package: offer)
            guard !result.userCancelled else { return }
            await checkCurrent()
            if !unlocked {
                price = nil
                message = "Apple is still confirming your plan. Try Restore purchases in a moment."
            }
        } catch {
            await checkCurrent()
            guard !unlocked else { return }
            let native = error as NSError
            switch native.domain == RevenueCat.ErrorCode.errorDomain ? RevenueCat.ErrorCode(rawValue: native.code) : nil {
            case .purchaseCancelledError: break
            case .paymentPendingError:
                price = nil; message = "Your purchase is waiting for approval."
            default:
                price = nil; message = "We couldn’t confirm your plan. Try Restore purchases."
            }
        }
        #endif
    }

    func restore() async {
        #if SONA_STUDIO_SALES
        guard available, !busy else { return }
        busy = true; message = nil
        defer { finishOperation() }
        do {
            _ = try await Purchases.shared.restorePurchases()
            await checkCurrent()
            if !unlocked { message = "No active Studio subscription was found." }
        } catch {
            message = "We couldn’t restore purchases right now. Please try again."
        }
        #endif
    }
}
#endif
