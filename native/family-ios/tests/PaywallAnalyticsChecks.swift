import Foundation
import SonaFamilyAccess
import SonaFamilyMigration
@testable import SonaFamilyStorefront

private actor FakeStore: FamilyStorefrontClient {
    let products: FamilyStorefrontCatalog
    let eligibility: FamilyIntroEligibility
    var info = FamilyPurchaseCustomerInfo()
    var buyError: FamilyPurchaseFailure?
    init(_ products: FamilyStorefrontCatalog, _ eligibility: FamilyIntroEligibility) {
        self.products = products; self.eligibility = eligibility
    }
    func set(info: FamilyPurchaseCustomerInfo) { self.info = info }
    func set(buyError: FamilyPurchaseFailure?) { self.buyError = buyError }
    func configurePreservingIdentity() async throws {}
    func customerInfo() async throws -> FamilyPurchaseCustomerInfo { info }
    func restorePurchases() async throws -> FamilyPurchaseCustomerInfo { info }
    func purchase(product: SonaFamilyMigration.FamilyStoreProduct) async throws -> FamilyPurchaseCustomerInfo {
        if let buyError { throw buyError }
        return owned(product.identifier)
    }
    func catalog(configuration: FamilyAccessConfiguration) async throws -> FamilyStorefrontCatalog { products }
    func monthlyTrialEligibility(configuration: FamilyAccessConfiguration) async -> FamilyIntroEligibility { eligibility }
}

private func owned(_ id: String) -> FamilyPurchaseCustomerInfo {
    .init(activeEntitlements: ["full": .init(productIdentifier: id)])
}

private struct Counted: Equatable {
    let event: String, plan: String?, trial: String?, days: Int?, surface: String?
}

/// Every request the counts would have made. The script replaces the one
/// network line with a call to this, so nothing leaves the Mac.
private var sent: [Counted] = []
func recordInsteadOfSending(_ request: URLRequest) {
    guard let data = request.httpBody,
          let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let p = body["p"] as? [String: Any] else { fatalError("Unreadable count") }
    sent.append(.init(event: body["e"] as? String ?? "", plan: p["plan"] as? String, trial: p["trial"] as? String,
                      days: p["trial_days"] as? Int, surface: p["surface"] as? String))
}

@MainActor private final class Screen {
    let store: FamilyStorefrontStore
    let client: FakeStore
    private let surface: String
    var saveFails = false

    init(_ eligibility: FamilyIntroEligibility, surface: String = "store") async throws {
        var config = try FamilyAccessConfiguration.bundled()
        config.freeMode = false
        let year = FamilyStorefrontProduct(
            purchase: .init(identifier: config.products.annual, localizedPrice: "$59.99", billingPeriod: .year),
            display: .init(identifier: config.products.annual, localizedPrice: "$59.99"))
        let month = FamilyStorefrontProduct(
            purchase: .init(identifier: config.products.monthly, localizedPrice: "$9.99", billingPeriod: .month,
                            introductoryOffer: .free(.init(count: 1, unit: .week))),
            display: .init(identifier: config.products.monthly, localizedPrice: "$9.99",
                           introduction: .free(.init(count: 1, unit: .week)), eligibility: .unknown))
        client = FakeStore(.init(products: [month, year], offeringProductIDs: config.products.restorableIDs), eligibility)
        // Apple's answer is held from setup, as it usually is on a phone.
        let trial = FamilyTrialEligibility(), client = self.client, configuration = config
        await trial.check(for: "family") { await client.monthlyTrialEligibility(configuration: configuration) }
        self.surface = surface
        var saveFailing: () -> Bool = { false }
        store = FamilyStorefrontStore(configuration: config, initialAccess: .init(), client: client,
            actualBundleIdentifier: "com.speaksona.app", trial: trial, trialOwner: { "family" },
            onReminderEvent: { NativePaywallAnalytics.received($0, surface: surface) },
            persistAppleAccess: { patch in
                if saveFailing() { throw FamilyPurchaseFailure.failed }
                return .init(active: patch.active, checkedAt: patch.lastAuthoritativeRefresh)
            })
        saveFailing = { [weak self] in self?.saveFails ?? false }
        sent = []
        NativeFamilyAnalytics.paywallAppeared(surface: surface)
        // The screen can hear of the default pick while prices still load.
        store.selectedProductID = config.products.annual
        changed()
        await store.open()
        changed()
    }
    /// What the plan screen's onChange handlers call, pick first.
    func changed() {
        NativePaywallAnalytics.selectionChanged(store, surface: surface)
        NativePaywallAnalytics.offersChanged(store, surface: surface)
        NativePaywallAnalytics.operationChanged(store, surface: surface)
    }
    func pick(_ id: String) { store.selectedProductID = id; changed() }
    func buy() async {
        async let sale: Void = store.purchaseSelected()
        while store.operation != .purchasing && store.notice == nil { await Task.yield() }
        changed()
        await sale
        changed()
    }
    func leave() { NativeFamilyAnalytics.paywallLeft() }
}

private var failures = 0, passes = 0
private func check(_ name: String, _ passed: Bool) {
    if passed { passes += 1 } else { failures += 1; print("FAIL \(name)\n     \(sent)") }
}
private func events(_ name: String) -> [Counted] { sent.filter { $0.event == name } }

@main struct PaywallAnalyticsChecks {
    @MainActor static func main() async throws {
        defer { UserDefaults.standard.removeObject(forKey: NativeFamilyAnalytics.idKey) }
        let monthly = FamilyStoreProductID.monthly, annual = FamilyStoreProductID.annual

        // Opening, with the trial confirmed.
        let open = try await Screen(.eligible, surface: "setup")
        check("shown, both plans, then the default pick once", sent == [
            .init(event: "paywall shown", plan: "annual", trial: "none", days: 0, surface: "setup"),
            .init(event: "plan offered", plan: "annual", trial: "none", days: 0, surface: "setup"),
            .init(event: "plan offered", plan: "monthly", trial: "free", days: 7, surface: "setup"),
            .init(event: "plan selected", plan: "annual", trial: "none", days: 0, surface: "setup")
        ])
        open.changed()
        await open.store.load()
        open.changed()
        check("a refresh counts nothing again", sent.count == 4)
        open.pick(monthly)
        open.changed()
        check("a new pick counts once", events("plan selected").map(\.plan) == ["annual", "monthly"]
              && events("plan selected").last?.trial == "free")
        open.leave()
        check("leaving without buying is a dismissal", events("paywall dismissed").map(\.plan) == ["monthly"])

        // Sales.
        for (id, plan, trial, days) in [(monthly, "monthly", "free", 7), (annual, "annual", "none", 0)] {
            let screen = try await Screen(.eligible)
            screen.pick(id)
            await screen.buy()
            check("\(plan) starts once", events("purchase started").map(\.plan) == [plan])
            check("\(plan) completes once", events("purchase completed")
                  == [.init(event: "purchase completed", plan: plan, trial: trial, days: days, surface: "store")])
            screen.leave()
            check("\(plan) is not also a dismissal", events("paywall dismissed").isEmpty)
        }

        // No confirmed trial: never "free".
        for eligibility: FamilyIntroEligibility in [.unknown, .ineligible] {
            let screen = try await Screen(eligibility)
            check("\(eligibility) terms", screen.store.offers.last?.terms == (eligibility == .unknown ? .unconfirmed : .chargedToday))
            screen.pick(monthly)
            await screen.buy()
            check("\(eligibility) never claims a free trial", !sent.contains { $0.trial == "free" || ($0.days ?? 0) != 0 })
            check("\(eligibility) monthly sale still counts", events("purchase completed").map(\.plan) == ["monthly"])
        }

        // Not a sale.
        for failure: FamilyPurchaseFailure in [.cancelled, .pending, .verificationPending, .offline] {
            let screen = try await Screen(.eligible)
            await screen.client.set(buyError: failure)
            screen.pick(monthly)
            await screen.buy()
            check("\(failure) is not a completed purchase",
                  events("purchase started").count == 1 && events("purchase completed").isEmpty)
        }
        let approved = try await Screen(.eligible)
        await approved.client.set(buyError: .pending)
        approved.pick(monthly)
        await approved.buy()
        await approved.client.set(info: owned(monthly))
        await approved.store.load()
        approved.changed()
        check("a later approval is not counted here", approved.store.access.premium && events("purchase completed").isEmpty)

        let restored = try await Screen(.eligible)
        await restored.client.set(info: owned(FamilyStoreProductID.weekly))
        await restored.store.restore()
        restored.changed()
        check("Restore is not a purchase", restored.store.notice == .restored
              && events("purchase started").isEmpty && events("purchase completed").isEmpty)
        let already = try await Screen(.eligible)
        await already.client.set(buyError: .alreadyPurchased)
        await already.client.set(info: owned(annual))
        await already.buy()
        check("buying what they already own is a restore",
              already.store.notice == .restored && events("purchase completed").isEmpty)

        // The case the on-screen notice misses.
        let unsaved = try await Screen(.eligible)
        unsaved.saveFails = true
        unsaved.pick(monthly)
        await unsaved.buy()
        check("a sale that could not be saved still counts",
              unsaved.store.notice == .savePending && events("purchase completed").map(\.plan) == ["monthly"])
        unsaved.saveFails = false
        await unsaved.store.retrySave()
        unsaved.changed()
        check("saving it later does not count it twice",
              unsaved.store.notice == .purchased && events("purchase completed").count == 1)

        guard failures == 0 else { print("\(failures) FAILURES, \(passes) passed"); exit(1) }
        print("PASS \(passes) paywall count checks, nothing sent")
    }
}
