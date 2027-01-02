import XCTest
import SonaFamilyMigration
import SonaFamilyAccess
@testable import SonaFamilyStorefront

private actor SyntheticStoreClient: FamilyStorefrontClient {
    var configureCount = 0, lookupCount = 0, catalogCount = 0, buyCount = 0, restoreCount = 0
    private(set) var purchasedProductID: String?
    var answer = FamilyPurchaseCustomerInfo()
    var restored = FamilyPurchaseCustomerInfo()
    var bought = FamilyPurchaseCustomerInfo(activeEntitlements: ["full": .init(productIdentifier: FamilyStoreProductID.monthly)])
    var lookupError: FamilyPurchaseFailure?
    var buyError: FamilyPurchaseFailure?
    private var duringTransaction: (@MainActor @Sendable () async -> Void)?
    func observeTransaction(_ callback: @escaping @MainActor @Sendable () async -> Void) {
        duringTransaction = callback
    }
    var catalogValue: FamilyStorefrontCatalog
    init(_ catalog: FamilyStorefrontCatalog) { catalogValue = catalog }
    func configurePreservingIdentity() async throws { configureCount += 1 }
    func customerInfo() async throws -> FamilyPurchaseCustomerInfo {
        lookupCount += 1; if let lookupError { throw lookupError }; return answer
    }
    func restorePurchases() async throws -> FamilyPurchaseCustomerInfo {
        restoreCount += 1
        await duringTransaction?()
        return restored
    }
    func purchase(product: SonaFamilyMigration.FamilyStoreProduct) async throws -> FamilyPurchaseCustomerInfo {
        buyCount += 1
        purchasedProductID = product.identifier
        await duringTransaction?()
        if let buyError { throw buyError }
        return bought
    }
    func catalog(configuration: FamilyAccessConfiguration) async throws -> FamilyStorefrontCatalog { catalogCount += 1; return catalogValue }
    private(set) var eligibilityCount = 0
    private var eligibility = FamilyIntroEligibility.unknown
    private var heldAnswers: [CheckedContinuation<Void, Never>]?
    func monthlyTrialEligibility(configuration: FamilyAccessConfiguration) async -> FamilyIntroEligibility {
        eligibilityCount += 1
        if heldAnswers != nil { await withCheckedContinuation { heldAnswers?.append($0) } }
        return eligibility
    }
    func setEligibility(_ value: FamilyIntroEligibility) { eligibility = value }
    func holdEligibility() { heldAnswers = [] }
    func answerEligibility(_ value: FamilyIntroEligibility) {
        eligibility = value
        let waiting = heldAnswers ?? []
        heldAnswers = nil
        waiting.forEach { $0.resume() }
    }
    func setLookupError(_ error: FamilyPurchaseFailure?) { lookupError = error }
    func setBuyError(_ error: FamilyPurchaseFailure?) { buyError = error }
    func setBought(_ info: FamilyPurchaseCustomerInfo) { bought = info }
    func setRestored(_ info: FamilyPurchaseCustomerInfo) { restored = info }
    func setAnswer(_ info: FamilyPurchaseCustomerInfo) { answer = info }
    func counts() -> [Int] { [configureCount, lookupCount, catalogCount, buyCount, restoreCount] }
}

@MainActor final class StorefrontTests: XCTestCase {
    private func configuration() throws -> FamilyAccessConfiguration {
        var config = try FamilyAccessConfiguration.bundled()
        config.freeMode = false
        config.sellYearly = false
        config.sellWeekly = false
        config.sellMonthly = false
        config.annualOnlyNoTrial = false
        return config
    }
    private func annualConfiguration() throws -> FamilyAccessConfiguration {
        var config = try configuration()
        config.sellYearly = true
        config.annualOnlyNoTrial = true
        return config
    }
    private func product(_ id: String, price: String = "CHF 12.34", eligibility: FamilyIntroEligibility = .eligible) -> FamilyStorefrontProduct {
        let once = id == FamilyStoreProductID.lifetime
        let annual = id == FamilyStoreProductID.annual
        return .init(purchase: .init(identifier: id, localizedPrice: price, billingPeriod: once ? .once : annual ? .year : .month,
                                    introductoryOffer: once ? nil : .free(.init(count: 1, unit: .week))),
                     display: .init(identifier: id, localizedPrice: price,
                                    introduction: once ? .none : .free(.init(count: 1, unit: .week)), eligibility: eligibility))
    }
    private func catalog() -> FamilyStorefrontCatalog {
        let p = [product(FamilyStoreProductID.monthly), product(FamilyStoreProductID.annual), product(FamilyStoreProductID.lifetime)]
        return .init(products: p, offeringProductIDs: Set(p.map { $0.purchase.identifier }))
    }
    private func make(_ client: SyntheticStoreClient, access: FamilyEntitlementState = .init(),
                      config: FamilyAccessConfiguration? = nil,
                      persist: @escaping @MainActor (FamilyAppleAccessUpdate) async throws -> Void = { _ in }) throws -> FamilyStorefrontStore {
        FamilyStorefrontStore(configuration: try config ?? configuration(), initialAccess: access, client: client,
                              actualBundleIdentifier: "com.speaksona.app", persistAppleAccess: { patch in
                                  try await persist(patch)
                                  return .init(active: patch.active, checkedAt: patch.lastAuthoritativeRefresh)
                              })
    }
    func testPreviewBundleMakesZeroCallsEvenWhenClientIsSupplied() async throws {
        let client = SyntheticStoreClient(catalog())
        let store = FamilyStorefrontStore(configuration: try configuration(), initialAccess: .init(), client: client,
            actualBundleIdentifier: "com.speaksona.family.native-preview", persistAppleAccess: { _ in
                XCTFail("Preview persisted"); throw FamilyPurchaseFailure.failed
            })
        await store.load(); await store.restore(); await store.purchaseSelected()
        XCTAssertEqual(store.phase, .preview); XCTAssertFalse(store.canRestore); XCTAssertFalse(store.canPurchase)
        let counts = await client.counts(); XCTAssertEqual(counts, [0,0,0,0,0])
    }
    func testPublicInitializerCannotOverrideActualHostIdentity() async throws {
        let client = SyntheticStoreClient(catalog())
        let store = FamilyStorefrontStore(configuration: try configuration(), initialAccess: .init(), client: client,
            readAppleRevision: { XCTFail("Preview loaded a revision"); return nil }, persistAppleAccess: { _ in
                XCTFail("Preview persisted"); throw FamilyPurchaseFailure.failed
            })
        await store.load(); await store.restore()
        XCTAssertEqual(store.phase, .preview)
        let counts = await client.counts(); XCTAssertEqual(counts, [0,0,0,0,0])
    }
    func testMonthlyFirstOptionalLifetimeAnnualHiddenButConfigurationRetainsRestoreID() async throws {
        let client = SyntheticStoreClient(catalog()); let store = try make(client)
        await store.load()
        XCTAssertEqual(store.phase, .ready)
        XCTAssertEqual(store.offers.map(\.kind), [.monthly, .lifetime])
        XCTAssertEqual(store.selectedProductID, FamilyStoreProductID.monthly)
        XCTAssertTrue(try configuration().products.restorableIDs.contains(FamilyStoreProductID.annual))
    }
    func testLifetimeNotInCurrentOfferingIsNeverSold() async throws {
        let value = catalog()
        let client = SyntheticStoreClient(.init(products: value.products, offeringProductIDs: []))
        let store = try make(client); await store.load()
        XCTAssertEqual(store.offers.map(\.kind), [.monthly])
    }
    func testMissingMonthlySuppressesAllRows() async throws {
        let client = SyntheticStoreClient(.init(products: [product(FamilyStoreProductID.lifetime)], offeringProductIDs: [FamilyStoreProductID.lifetime]))
        let store = try make(client); await store.load()
        XCTAssertEqual(store.phase, .unavailable); XCTAssertTrue(store.offers.isEmpty); XCTAssertFalse(store.canPurchase)
    }
    /// The shipping choice: annual charged today, then monthly with its trial.
    private func shippingStore(_ eligibility: FamilyIntroEligibility) async throws -> (FamilyStorefrontStore, SyntheticStoreClient) {
        var config = try FamilyAccessConfiguration.bundled()
        config.freeMode = false
        let ids = config.products
        let (year, week) = paidPlans(config)
        let month = product(ids.monthly, price: "CHF 9.90", eligibility: eligibility)
        let client = SyntheticStoreClient(.init(products: [week, month, year], offeringProductIDs: [ids.annual, ids.monthly]))
        await client.setEligibility(eligibility)
        let store = try make(client, config: config)
        await store.open()
        return (store, client)
    }

    func testShippingPaywallDefaultsToAnnualAndSellsTheOfferingPlans() async throws {
        let (store, client) = try await shippingStore(.eligible)
        XCTAssertEqual(store.offers.map(\.kind), [.annual, .monthly])
        XCTAssertTrue(store.offers.leadWithYearly)
        XCTAssertEqual(store.selectedOffer?.kind, .annual)
        XCTAssertEqual(store.selectedOffer?.terms, .chargedToday)
        store.selectedProductID = FamilyStoreProductID.monthly
        await store.load()
        XCTAssertEqual(store.selectedOffer?.kind, .monthly)
        await store.open()
        XCTAssertEqual(store.selectedOffer?.kind, .annual)
        store.selectedProductID = FamilyStoreProductID.monthly
        await store.purchaseSelected()
        let bought = await client.purchasedProductID
        XCTAssertEqual(bought, FamilyStoreProductID.monthly)
    }

    func testEligibleMonthlyStatesItsTrialThenTheStorePrice() async throws {
        let (store, _) = try await shippingStore(.eligible)
        let month = try XCTUnwrap(store.offers.last)
        XCTAssertNotNil(month.sureTrial)
        XCTAssertEqual(month.priceSuffix, "/month")
        XCTAssertEqual(month.rowWords, "7 days free")
        XCTAssertEqual(month.buttonTitle, "Start my free week")
        XCTAssertEqual(month.billingLine, "7 days free, then CHF 9.90/month.")
        XCTAssertEqual(month.trialSteps(days: 7, reminder: .on).map { $0.0 + " " + $0.1 },
                       ["Today Free", "Day 5 Reminder", "Day 7 CHF 9.90/month"])
        XCTAssertTrue(month.purchaseDisclosure.contains("Renews at CHF 9.90"))
        XCTAssertEqual(store.offers.first?.priceSuffix, "/year")
        XCTAssertEqual(store.offers.first?.buttonTitle, "Start practicing!")
        XCTAssertTrue(store.offers.first?.billingLine.hasSuffix(" today, then yearly.") == true)
    }

    func testUnderAMonthPriceIsSaidOnlyWhenItIsTrue() {
        let dollars: (Decimal) -> String? = { "$\($0)" }
        XCTAssertEqual(SonaFamilyAccess.FamilyStoreProduct.perMonthWords(yearly: 59.99, format: dollars), "Under $5 a month")
        XCTAssertNil(SonaFamilyAccess.FamilyStoreProduct.perMonthWords(yearly: 60, format: dollars))
        XCTAssertNil(SonaFamilyAccess.FamilyStoreProduct.perMonthWords(yearly: 65, format: dollars))
        XCTAssertNil(SonaFamilyAccess.FamilyStoreProduct.perMonthWords(yearly: 0, format: dollars))
    }

    func testIneligibleOrUncheckedMonthlyShowsThePlainPriceAndNoTrial() async throws {
        for eligibility: FamilyIntroEligibility in [.ineligible, .unknown] {
            let (store, _) = try await shippingStore(eligibility)
            XCTAssertEqual(store.selectedOffer?.kind, .annual)
            XCTAssertTrue(store.offers.leadWithYearly)
            let month = try XCTUnwrap(store.offers.last)
            XCTAssertEqual(month.kind, .monthly)
            XCTAssertEqual(month.terms, eligibility == .unknown ? .unconfirmed : .chargedToday)
            XCTAssertNil(month.sureTrial)
            if eligibility == .unknown {
                XCTAssertEqual(month.billingLine, "Apple shows your exact terms before you confirm.")
                XCTAssertFalse(month.purchaseDisclosure.contains("today"))
            } else {
                XCTAssertEqual(month.billingLine, "CHF 9.90 today, then monthly.")
            }
            XCTAssertEqual(month.localizedPrice + month.priceSuffix, "CHF 9.90/month")
            for text in [month.rowWords, month.buttonTitle, month.billingLine, month.purchaseDisclosure] {
                XCTAssertFalse(text.lowercased().contains("free") || text.lowercased().contains("trial")
                               || text.lowercased().contains("remind"), text)
            }
        }
    }

    /// The live adapter's catalog never knows eligibility; the answer comes beside it.
    private func waitingStore(trial: FamilyTrialEligibility = .init(), owner: @escaping @MainActor () -> String? = { "a|" })
        async throws -> (FamilyStorefrontStore, SyntheticStoreClient) {
        var config = try FamilyAccessConfiguration.bundled()
        config.freeMode = false
        let (year, _) = paidPlans(config)
        let month = product(config.products.monthly, price: "CHF 9.90", eligibility: .unknown)
        let client = SyntheticStoreClient(.init(products: [month, year], offeringProductIDs: config.products.restorableIDs))
        await client.holdEligibility()
        let store = FamilyStorefrontStore(configuration: config, initialAccess: .init(), client: client,
            actualBundleIdentifier: "com.speaksona.app", trial: trial, trialOwner: owner,
            persistAppleAccess: { .init(active: $0.active, checkedAt: $0.lastAuthoritativeRefresh) })
        return (store, client)
    }
    private func settle() async { for _ in 0..<40 { await Task.yield(); try? await Task.sleep(nanoseconds: 1_000_000) } }

    func testPricesShowBeforeAppleAnswersAndTheTrialArrivesLater() async throws {
        let (store, client) = try await waitingStore()
        await store.open()
        XCTAssertEqual(store.phase, .ready)
        XCTAssertEqual(store.offers.map(\.terms), [.chargedToday, .unconfirmed])
        store.selectedProductID = FamilyStoreProductID.monthly
        await settle()
        await client.answerEligibility(.eligible)
        await settle()
        XCTAssertNotNil(store.offers.last?.sureTrial)
        XCTAssertEqual(store.offers.map(\.kind), [.annual, .monthly])
        XCTAssertEqual(store.selectedProductID, FamilyStoreProductID.monthly, "a late answer never moves the pick")
    }

    func testLateIneligibleAnswerShowsThePaidTerms() async throws {
        let (store, client) = try await waitingStore()
        await store.open(); await settle()
        await client.answerEligibility(.ineligible); await settle()
        XCTAssertEqual(store.offers.last?.terms, .chargedToday)
        XCTAssertEqual(store.selectedOffer?.kind, .annual)
    }

    func testTermsHoldStillDuringAPurchaseAndUpdateAfterItIsCancelled() async throws {
        let (store, client) = try await waitingStore()
        await store.open(); await settle()
        store.selectedProductID = FamilyStoreProductID.monthly
        await client.setBuyError(.cancelled)
        await client.observeTransaction { [weak store, weak client] in
            await client?.answerEligibility(.eligible)
            for _ in 0..<40 { await Task.yield(); try? await Task.sleep(nanoseconds: 1_000_000) }
            XCTAssertEqual(store?.operation, .purchasing)
            XCTAssertEqual(store?.offers.last?.terms, .unconfirmed)
            XCTAssertEqual(store?.selectedProductID, FamilyStoreProductID.monthly)
        }
        await store.purchaseSelected()
        XCTAssertNotNil(store.offers.last?.sureTrial)
        XCTAssertEqual(store.selectedProductID, FamilyStoreProductID.monthly)
    }

    func testTermsAndPickHoldStillWhileWaitingForApproval() async throws {
        let (store, client) = try await waitingStore()
        await store.open(); await settle()
        store.selectedProductID = FamilyStoreProductID.monthly
        await client.setBuyError(.pending)
        await store.purchaseSelected()
        XCTAssertTrue(store.awaitingApproval)
        await client.answerEligibility(.eligible); await settle()
        XCTAssertEqual(store.offers.last?.terms, .unconfirmed)
        await store.load(); await settle()
        await store.open(); await settle()
        XCTAssertEqual(store.offers.last?.terms, .unconfirmed)
        XCTAssertEqual(store.selectedProductID, FamilyStoreProductID.monthly)
    }

    func testAnEarlyAnswerFromSetupIsReadyWithThePrices() async throws {
        let trial = FamilyTrialEligibility()
        await trial.check(for: "a|") { .eligible }
        let (store, _) = try await waitingStore(trial: trial)
        await store.open()
        XCTAssertNotNil(store.offers.last?.sureTrial, "no wait for the second check")
        let (other, _) = try await waitingStore(trial: trial, owner: { "b|" })
        await other.open()
        XCTAssertEqual(other.offers.last?.terms, .unconfirmed, "another owner starts with no answer")
    }

    func testAPurchaseForgetsTheAnswer() async throws {
        let trial = FamilyTrialEligibility()
        await trial.check(for: "a|") { .eligible }
        let (store, _) = try await waitingStore(trial: trial)
        await store.open()
        await store.purchaseSelected()
        XCTAssertNil(trial.known(for: "a|"))
    }

    func testEligibilityIsHeldForOneOwnerAndOnlyWhenDefinite() async {
        let trial = FamilyTrialEligibility(limit: 0.05)
        await trial.check(for: "a|") { .unknown }
        XCTAssertNil(trial.known(for: "a|"))
        await trial.check(for: "a|") { .eligible }
        XCTAssertEqual(trial.known(for: "a|"), .eligible)
        XCTAssertNil(trial.known(for: "b|")); XCTAssertNil(trial.known(for: nil))
        await trial.check(for: "a|") { XCTFail("already answered"); return .ineligible }
        await trial.check(for: "a|", again: true) { .unknown }
        XCTAssertEqual(trial.known(for: "a|"), .eligible)
        await trial.check(for: "a|", again: true) { try? await Task.sleep(nanoseconds: 1_000_000_000); return .ineligible }
        XCTAssertEqual(trial.known(for: "a|"), .eligible, "a check that never answers is given up")
        await trial.check(for: "b|") { .ineligible }
        XCTAssertEqual(trial.known(for: "b|"), .ineligible)
        XCTAssertNil(trial.known(for: "a|"))
        trial.forget()
        XCTAssertNil(trial.known(for: "b|"))
    }

    func testReminderWordsSayTwoDaysAndOnlyPromiseWhenOn() {
        XCTAssertNil(FamilyTrialReminderPromise.none.text)
        XCTAssertEqual(FamilyTrialReminderPromise.optional.text, "We can remind you 2 days before it ends.")
        XCTAssertEqual(FamilyTrialReminderPromise.on.text, "We’ll remind you 2 days before it ends.")
    }

    func testAStoreCheckThatNeverAnswersIsGivenUp() async {
        let late = await FamilyStoreDeadline.value(within: 0.05) { () -> Int in
            try? await Task.sleep(nanoseconds: 2_000_000_000); return 1
        }
        XCTAssertNil(late)
        let quick = await FamilyStoreDeadline.value(within: 2) { 1 }
        XCTAssertEqual(quick, 1)
    }

    private func paidConfiguration() throws -> FamilyAccessConfiguration {
        var config = try configuration()
        config.sellYearly = true
        config.sellWeekly = true
        return config
    }

    private func paidPlans(_ config: FamilyAccessConfiguration) -> (FamilyStorefrontProduct, FamilyStorefrontProduct) {
        let week = FamilyStorefrontProduct(
            purchase: .init(identifier: config.products.weekly, localizedPrice: "$5.99", billingPeriod: .week),
            display: .init(identifier: config.products.weekly, localizedPrice: "$5.99"))
        let year = FamilyStorefrontProduct(
            purchase: .init(identifier: config.products.annual, localizedPrice: "$59.99", billingPeriod: .year),
            display: .init(identifier: config.products.annual, localizedPrice: "$59.99"))
        return (year, week)
    }

    func testOpeningAgainDefaultsToYearlyWhileRefreshingRetainsWeekly() async throws {
        let config = try paidConfiguration()
        let (year, week) = paidPlans(config)
        let client = SyntheticStoreClient(.init(products: [week, year], offeringProductIDs: [config.products.annual, config.products.weekly]))
        let store = try make(client, config: config)
        await store.open()
        XCTAssertEqual(store.selectedOffer?.kind, .annual)
        store.selectedProductID = config.products.weekly
        await store.load()
        XCTAssertEqual(store.selectedOffer?.kind, .weekly)
        await store.open()
        XCTAssertEqual(store.selectedOffer?.kind, .annual)
        XCTAssertEqual(store.selectedOffer?.terms, .chargedToday)
        let purchases = await client.buyCount
        XCTAssertEqual(purchases, 0)
    }

    func testOpeningAnnualOnlyIgnoresWeeklyPackageEvenOnReopen() async throws {
        let config = try annualConfiguration()
        let (year, week) = paidPlans(config)
        let client = SyntheticStoreClient(.init(products: [week, year], offeringProductIDs: [config.products.annual, config.products.weekly]))
        let store = try make(client, config: config)
        await store.open()
        XCTAssertEqual(store.selectedOffer?.kind, .annual)
        store.selectedProductID = config.products.weekly
        await store.open()
        XCTAssertEqual(store.offers.map(\.kind), [.annual, .weekly])
        XCTAssertEqual(store.selectedOffer?.kind, .annual)
        XCTAssertEqual(store.selectedOffer?.terms, .chargedToday)
    }

    func testOpeningDoesNotInterruptWeeklyPurchaseRestoreOrPendingApproval() async throws {
        let config = try paidConfiguration()
        let (year, week) = paidPlans(config)
        let client = SyntheticStoreClient(.init(products: [week, year], offeringProductIDs: [config.products.annual, config.products.weekly]))
        let store = try make(client, config: config)
        await store.open()
        store.selectedProductID = config.products.weekly
        await client.observeTransaction { [weak store] in
            guard let store else { return XCTFail("Store was released during a transaction") }
            let operation = store.operation
            XCTAssertTrue(operation == .purchasing || operation == .restoring)
            await store.open()
            XCTAssertEqual(store.operation, operation)
            XCTAssertEqual(store.selectedOffer?.kind, .weekly)
        }
        await store.restore()
        XCTAssertEqual(store.notice, .noActivePurchase)
        XCTAssertEqual(store.selectedOffer?.kind, .weekly)
        await client.setBuyError(.pending)
        await store.purchaseSelected()
        XCTAssertTrue(store.awaitingApproval)
        await store.open()
        XCTAssertEqual(store.selectedOffer?.kind, .weekly)
        XCTAssertFalse(store.canPurchase)
        let purchased = await client.purchasedProductID
        XCTAssertEqual(purchased, config.products.weekly)
        let counts = await client.counts()
        XCTAssertEqual(counts[2], 2)
        XCTAssertEqual(counts[3], 1)
        XCTAssertEqual(counts[4], 1)
    }

    func testPaidOptionsDefaultYearlyAndChargeOnlyTheSelectedPlan() async throws {
        let config = try paidConfiguration()
        let (year, week) = paidPlans(config)
        for selected in [year, week] {
            let client = SyntheticStoreClient(.init(
                products: [week, product(config.products.monthly), product(config.products.lifetime), year],
                offeringProductIDs: [config.products.annual, config.products.weekly]))
            await client.setBought(.init(activeEntitlements: ["full": .init(productIdentifier: selected.purchase.identifier)]))
            let store = try make(client, config: config)
            await store.load()
            XCTAssertEqual(store.offers.map(\.kind), [.annual, .weekly])
            XCTAssertEqual(store.selectedOffer?.kind, .annual)
            XCTAssertEqual(store.offers.map(\.terms), [.chargedToday, .chargedToday])
            XCTAssertTrue(store.offers.allSatisfy { !$0.purchaseDisclosure.lowercased().contains("trial") })
            XCTAssertTrue(store.selectedOffer?.purchaseDisclosure.contains("Apple charges $59.99 today. Renews at $59.99 a year") == true)
            if selected.purchase.billingPeriod == .week {
                store.selectedProductID = week.purchase.identifier
                XCTAssertTrue(store.selectedOffer?.purchaseDisclosure.contains("Apple charges $5.99 today. Renews at $5.99 a week") == true)
            }
            XCTAssertTrue(store.canPurchase)
            await store.purchaseSelected()
            let id = await client.purchasedProductID
            XCTAssertEqual(id, selected.purchase.identifier)
            XCTAssertTrue(store.access.premium)
            XCTAssertEqual(store.notice, .purchased)
        }
    }

    func testWeeklyFailsClosedOnWrongPeriodIntroOrPriceMismatch() async throws {
        let config = try paidConfiguration()
        let year = FamilyStorefrontProduct(
            purchase: .init(identifier: config.products.annual, localizedPrice: "£55", billingPeriod: .year),
            display: .init(identifier: config.products.annual, localizedPrice: "£55"))
        let id = config.products.weekly
        let invalid: [SonaFamilyMigration.FamilyStoreProduct] = [
            .init(identifier: id, localizedPrice: "£5", billingPeriod: .month),
            .init(identifier: id, localizedPrice: "£5", billingPeriod: .week, introductoryOffer: .free(.init(count: 7, unit: .day))),
            .init(identifier: id, localizedPrice: "£4", billingPeriod: .week)
        ]
        for item in invalid {
            let bad = FamilyStorefrontProduct(purchase: item, display: .init(identifier: id, localizedPrice: "£5"))
            let client = SyntheticStoreClient(.init(products: [year, bad], offeringProductIDs: [config.products.annual, config.products.weekly]))
            let store = try make(client, config: config)
            await store.load()
            XCTAssertEqual(store.offers.map(\.kind), [.annual])
            store.selectedProductID = id
            await store.purchaseSelected()
            let counts = await client.counts()
            XCTAssertEqual(counts[3], 0)
        }
    }

    func testPaidCatalogRestoresExistingPurchasesWithoutResellingThem() async throws {
        let config = try paidConfiguration()
        for id in config.products.restorableIDs {
            let client = SyntheticStoreClient(.init(products: [], offeringProductIDs: []))
            await client.setRestored(.init(activeEntitlements: ["full": .init(productIdentifier: id)]))
            let store = try make(client, config: config)
            await store.restore()
            XCTAssertTrue(store.access.premium)
            XCTAssertFalse(store.canPurchase)
        }
    }

    func testAnnualPlanUsesLocalizedPriceChargesTodayAndBuysOnlyTheAnnualSKU() async throws {
        let config = try annualConfiguration()
        let id = config.products.annual
        let year = FamilyStorefrontProduct(
            purchase: .init(identifier: id, localizedPrice: "$59.99", billingPeriod: .year),
            display: .init(identifier: id, localizedPrice: "$59.99"))
        let client = SyntheticStoreClient(.init(
            products: [year, product(config.products.lifetime), product(config.products.monthly)],
            offeringProductIDs: [config.products.annual]))
        let store = try make(client, config: config)
        await store.load()
        let offer = try XCTUnwrap(store.selectedOffer)
        XCTAssertEqual(store.phase, .ready)
        XCTAssertEqual(store.offers.map(\.kind), [.annual])
        XCTAssertEqual(offer.terms, .chargedToday)
        XCTAssertTrue(offer.purchaseDisclosure.contains("Apple charges $59.99 today."))
        XCTAssertTrue(offer.purchaseDisclosure.contains("Renews at $59.99 a year"))
        XCTAssertFalse(offer.purchaseDisclosure.localizedCaseInsensitiveContains("trial"))
        await store.purchaseSelected()
        let purchased = await client.purchasedProductID
        XCTAssertEqual(purchased, id)
        XCTAssertEqual(store.notice, .purchased)
    }
    func testAnnualPlanWillNotBuyAnIntroProductMislabeledAsFullPrice() async throws {
        let config = try annualConfiguration()
        let bad = product(config.products.annual)
        let mislabeled = FamilyStorefrontProduct(purchase: bad.purchase,
                                               display: .init(identifier: bad.display.identifier, localizedPrice: bad.display.localizedPrice))
        let client = SyntheticStoreClient(.init(products: [mislabeled, product(config.products.lifetime)],
                                                offeringProductIDs: config.products.restorableIDs))
        let store = try make(client, config: config)
        await store.load()
        XCTAssertEqual(store.phase, .unavailable)
        XCTAssertTrue(store.offers.isEmpty)
        XCTAssertFalse(store.canPurchase)
        XCTAssertTrue(store.canRestore)
        await store.purchaseSelected()
        let purchased = await client.purchasedProductID
        XCTAssertNil(purchased)
    }
    func testAnnualOnlySaleStillRestoresMonthlyAndLifetimeAccess() async throws {
        let config = try annualConfiguration()
        for id in [config.products.monthly, config.products.lifetime] {
            let client = SyntheticStoreClient(.init(products: [], offeringProductIDs: []))
            await client.setRestored(.init(activeEntitlements: [config.entitlement: .init(productIdentifier: id)]))
            let store = try make(client, config: config)
            await store.restore()
            XCTAssertEqual(store.notice, .restored)
            XCTAssertTrue(store.access.grants.contains(.apple))
            XCTAssertTrue(store.offers.isEmpty)
        }
    }
    func testExistingAccessUsesAConfirmationHeadingBeforeStoreLookup() throws {
        let client = SyntheticStoreClient(catalog())
        for grant in FamilyPremiumGrant.allCases {
            var access = FamilyEntitlementState()
            access.grants = [grant]
            XCTAssertEqual(try make(client, access: access).accessHeadline, "Your family already has access")
        }
        var free = try configuration()
        free.freeMode = true
        let freeStore = FamilyStorefrontStore(configuration: free, initialAccess: .init(), client: client,
            actualBundleIdentifier: "com.speaksona.app", persistAppleAccess: { _ in throw FamilyPurchaseFailure.failed })
        XCTAssertEqual(freeStore.accessHeadline, "Sona is free right now")
        XCTAssertNil(try make(client).accessHeadline)
    }

    func testUncertainTrialExplainsChargeAndRecurringPriceBeforePurchase() async throws {
        let monthly = product(FamilyStoreProductID.monthly, price: "CHF 12.34", eligibility: .unknown)
        let store = try make(SyntheticStoreClient(.init(products: [monthly], offeringProductIDs: [])))
        await store.load()
        let disclosure = try XCTUnwrap(store.selectedOffer).purchaseDisclosure
        XCTAssertTrue(disclosure.contains("Only new subscribers get 7 days free."))
        XCTAssertTrue(disclosure.contains("Apple charges CHF 12.34 today."))
        XCTAssertTrue(disclosure.contains("Renews at CHF 12.34 a month"))
        XCTAssertTrue(disclosure.contains("Apple Account settings"))
    }

    func testUnknownEligibilityRemainsQualified() async throws {
        let client = SyntheticStoreClient(.init(products: [product(FamilyStoreProductID.monthly, eligibility: .unknown)], offeringProductIDs: []))
        let store = try make(client); await store.load()
        XCTAssertEqual(store.offers.first?.terms, .freeTrial(.init(count: 1, unit: .week), confirmedEligible: false))
    }
    func testMismatchedDisplayedAndPurchasablePriceFailsClosed() async throws {
        let first = product(FamilyStoreProductID.monthly)
        let bad = FamilyStorefrontProduct(purchase: first.purchase, display: .init(identifier: first.display.identifier, localizedPrice: "different"))
        let client = SyntheticStoreClient(.init(products: [bad], offeringProductIDs: []))
        let store = try make(client); await store.load()
        XCTAssertTrue(store.offers.isEmpty); XCTAssertFalse(store.canPurchase)
    }
    func testAuthoritativeAppleNegativePreservesEveryOtherGrant() async throws {
        var access = FamilyEntitlementState(); access.grants = Set(FamilyPremiumGrant.allCases)
        let client = SyntheticStoreClient(catalog()); var updates: [FamilyAppleAccessUpdate] = []
        let store = try make(client, access: access) { updates.append($0) }
        await store.load()
        XCTAssertFalse(store.access.grants.contains(.apple))
        XCTAssertEqual(store.access.grants, access.grants.subtracting([.apple]))
        XCTAssertEqual(updates.count, 1); XCTAssertFalse(updates[0].active)
        XCTAssertNotNil(updates[0].lastAuthoritativeRefresh)
    }

    func testStorefrontUsesPersistedPurchaseWhenItsOwnRefreshIsOld() async throws {
        let client = SyntheticStoreClient(catalog())
        let oldRevision = UUID()
        let verified = NativeFamilyAppleAccess(active: true, checkedAt: nil, revision: UUID())
        let store = FamilyStorefrontStore(configuration: try configuration(), initialAccess: .init(), client: client,
            actualBundleIdentifier: "com.speaksona.app", readAppleRevision: { oldRevision }, persistAppleAccess: { patch in
                XCTAssertEqual(patch.source, .refresh(expectedRevision: oldRevision))
                XCTAssertFalse(patch.active)
                return verified
            })
        await store.load()
        XCTAssertEqual(store.phase, .alreadyOpen)
        XCTAssertTrue(store.access.grants.contains(.apple))
        XCTAssertNil(store.access.appleCheckedAt)
        XCTAssertFalse(store.canPurchase)
        let counts = await client.counts()
        XCTAssertEqual(counts[2], 0)
    }
    func testOfflinePreservesCachedAppleAndOtherGrantsAndClock() async throws {
        var access = FamilyEntitlementState(); access.grants = [.apple, .founder, .stripe]
        access.appleCheckedAt = Date(timeIntervalSince1970: 1234)
        let client = SyntheticStoreClient(catalog()); await client.setLookupError(.offline)
        let store = try make(client, access: access) { _ in XCTFail("Offline persisted a new answer") }
        await store.load()
        XCTAssertEqual(store.access.grants, access.grants); XCTAssertEqual(store.access.appleCheckedAt, access.appleCheckedAt)
    }
    func testEmptyRestoreDoesNotRevokeCachedApple() async throws {
        var access = FamilyEntitlementState(); access.grants = [.apple, .stripe]
        let client = SyntheticStoreClient(catalog()); let store = try make(client, access: access) { _ in XCTFail("Empty restore persisted") }
        await store.restore()
        XCTAssertEqual(store.notice, .noActivePurchase); XCTAssertEqual(store.access.grants, access.grants)
        let counts = await client.counts(); XCTAssertEqual(counts[4], 1)
    }
    func testPurchasePersistsBeforeSuccessAndDoesNotOverwriteUpdatedTherapistAccess() async throws {
        let client = SyntheticStoreClient(catalog()); var persisted: [FamilyAppleAccessUpdate] = []
        let store = try make(client) { persisted.append($0) }
        await store.load()
        var fresh = store.access; fresh.verifiedClinician = true; fresh.keepsFreeVersion = true
        store.updateAccess(fresh)
        await store.purchaseSelected()
        XCTAssertEqual(store.notice, .purchased); XCTAssertTrue(store.access.grants.contains(.apple))
        XCTAssertTrue(store.access.verifiedClinician); XCTAssertTrue(store.access.keepsFreeVersion)
        XCTAssertTrue(persisted.last?.active == true)
        let counts = await client.counts(); XCTAssertEqual(counts[3], 1)
    }
    func testFailedSaveRetriesPersistenceWithoutBuyingTwice() async throws {
        let client = SyntheticStoreClient(catalog()); var fail = false; var saves = 0
        let store = try make(client) { _ in saves += 1; if fail { throw FamilyPurchaseFailure.failed } }
        await store.load(); fail = true; await store.purchaseSelected()
        XCTAssertTrue(store.needsSaveRetry); XCTAssertFalse(store.canPurchase); XCTAssertEqual(store.notice, .savePending)
        fail = false; await store.retrySave()
        XCTAssertFalse(store.needsSaveRetry); XCTAssertEqual(store.notice, .purchased)
        let counts = await client.counts(); XCTAssertEqual(counts[3], 1); XCTAssertEqual(saves, 3)
    }
    func testPendingCannotTriggerASecondPurchase() async throws {
        let client = SyntheticStoreClient(catalog()); await client.setBuyError(.pending)
        let store = try make(client); await store.load(); await store.purchaseSelected(); await store.purchaseSelected()
        XCTAssertEqual(store.notice, .pending); XCTAssertTrue(store.awaitingApproval); XCTAssertFalse(store.canPurchase)
        let counts = await client.counts(); XCTAssertEqual(counts[3], 1)
    }
    func testCancellationDoesNotInventAnAppleGrant() async throws {
        let client = SyntheticStoreClient(catalog()); await client.setBuyError(.cancelled)
        let store = try make(client); await store.load(); await store.purchaseSelected()
        XCTAssertEqual(store.notice, .cancelled); XCTAssertFalse(store.access.grants.contains(.apple))
        let counts = await client.counts(); XCTAssertEqual(counts[3], 1); XCTAssertEqual(counts[4], 0)
    }
    func testAnnualRestoreUsesFullEntitlementWithoutAnnualSaleRow() async throws {
        let client = SyntheticStoreClient(catalog())
        await client.setRestored(.init(activeEntitlements: ["full": .init(productIdentifier: FamilyStoreProductID.annual)]))
        let store = try make(client); await store.restore()
        XCTAssertEqual(store.notice, .restored); XCTAssertTrue(store.access.grants.contains(.apple))
        XCTAssertTrue(store.offers.isEmpty)
    }
    func testFreeModeDoesNotConfigureOrSell() async throws {
        var config = try configuration(); config.freeMode = true
        let client = SyntheticStoreClient(catalog())
        let store = FamilyStorefrontStore(configuration: config, initialAccess: .init(), client: client,
            actualBundleIdentifier: "com.speaksona.app", persistAppleAccess: { _ in
                XCTFail("Free mode persisted"); throw FamilyPurchaseFailure.failed
            })
        await store.load(); await store.purchaseSelected()
        XCTAssertEqual(store.phase, .alreadyOpen); XCTAssertFalse(store.canPurchase)
        let counts = await client.counts(); XCTAssertEqual(counts, [0,0,0,0,0])
    }
}
