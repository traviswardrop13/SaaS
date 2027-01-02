import XCTest
@testable import SonaFamilyAccess

final class FamilyAccessTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func configuration() throws -> FamilyAccessConfiguration {
        var config = try FamilyAccessConfiguration.bundled()
        config.freeMode = false // Exercise both policies, not the current business choice.
        config.sellYearly = false
        config.sellWeekly = false
        config.sellMonthly = false
        config.annualOnlyNoTrial = false
        return config
    }

    /// What the shipping app sells today.
    private func sellingPlans(introduction: FamilyStoreIntro = .free(.init(count: 1, unit: .week)),
                              eligibility: FamilyIntroEligibility, available: Set<String>? = nil,
                              yearIntroduction: FamilyStoreIntro = .none) throws -> [FamilyStoreOffer] {
        let config = try FamilyAccessConfiguration.bundled(), ids = config.products
        let products = [
            FamilyStoreProduct(identifier: ids.weekly, localizedPrice: "CHF 5.90"),
            FamilyStoreProduct(identifier: ids.monthly, localizedPrice: "CHF 10", introduction: introduction, eligibility: eligibility),
            FamilyStoreProduct(identifier: ids.lifetime, localizedPrice: "CHF 80"),
            FamilyStoreProduct(identifier: ids.annual, localizedPrice: "CHF 60", introduction: yearIntroduction),
        ]
        return FamilyStoreCompatibility.offers(configuration: config, products: products,
                                               offeringProductIDs: available ?? [ids.annual, ids.monthly])
    }

    func testShippingPlansAreAnnualChargedTodayThenMonthlyWithItsTrial() throws {
        let plans = try sellingPlans(eligibility: .eligible)
        XCTAssertEqual(plans.map(\.productID), ["com.speaksona.app.annual", "com.speaksona.app.monthly"])
        XCTAssertEqual(plans.map(\.terms), [.chargedToday, .freeTrial(.init(count: 1, unit: .week), confirmedEligible: true)])
        XCTAssertEqual(plans.map(\.localizedPrice), ["CHF 60", "CHF 10"])
    }

    func testMonthlyPromisesNoTrialUnlessThisBuyerIsConfirmed() throws {
        for eligibility: FamilyIntroEligibility in [.ineligible, .unknown] {
            let plans = try sellingPlans(eligibility: eligibility)
            XCTAssertEqual(plans.map(\.kind), [.annual, .monthly])
            // Unknown is neither a trial nor a claim that today is charged.
            XCTAssertEqual(plans.map(\.terms), [.chargedToday, eligibility == .unknown ? .unconfirmed : .chargedToday])
        }
        XCTAssertEqual(try sellingPlans(introduction: .none, eligibility: .eligible).last?.terms, .chargedToday)
    }

    func testAnnualStaysTheAnchorAndNeverCarriesAnIntroduction() throws {
        let ids = try FamilyAccessConfiguration.bundled().products
        XCTAssertEqual(try sellingPlans(eligibility: .eligible, available: [ids.annual, ids.weekly]).map(\.kind), [.annual, .weekly])
        XCTAssertTrue(try sellingPlans(eligibility: .eligible, available: [ids.monthly, ids.weekly]).isEmpty)
        XCTAssertTrue(try sellingPlans(eligibility: .eligible, yearIntroduction: .free(.init(count: 7, unit: .day))).isEmpty)
        let config = try FamilyAccessConfiguration.bundled()
        XCTAssertFalse(config.allowsIntroductoryOffer(on: ids.annual))
        XCTAssertTrue(config.allowsIntroductoryOffer(on: ids.monthly))
    }

    func testWeeklyIsSoldWhenTheOfferingIncludesItAndStillRestores() throws {
        let config = try FamilyAccessConfiguration.bundled()
        let ids = config.products
        XCTAssertFalse(try sellingPlans(eligibility: .eligible).contains { $0.kind == .weekly })
        XCTAssertEqual(try sellingPlans(eligibility: .eligible, available: [ids.annual, ids.weekly]).map(\.kind), [.annual, .weekly])
        XCTAssertTrue(config.products.restorableIDs.contains("com.speaksona.app.weekly"))
        let subscriber = try JSONSerialization.data(withJSONObject: ["entitlements": ["active": [config.entitlement:
            ["productIdentifier": "com.speaksona.app.weekly", "periodType": "NORMAL"]]]])
        XCTAssertEqual(FamilyStoreCompatibility.customerInfoAnswer(subscriber, entitlementID: config.entitlement), .confirmed(active: true))
    }

    func testAnnualWeeklyOfferFiltersLegacyProductsAndNeverAdvertisesTrials() throws {
        var config = try configuration()
        config.sellYearly = true
        config.sellWeekly = true
        let weekID = config.products.weekly
        let week = FamilyStoreProduct(identifier: weekID, localizedPrice: "CHF 5.90")
        let year = FamilyStoreProduct(identifier: config.products.annual, localizedPrice: "CHF 60")
        let month = FamilyStoreProduct(identifier: config.products.monthly, localizedPrice: "CHF 10")
        let once = FamilyStoreProduct(identifier: config.products.lifetime, localizedPrice: "CHF 80")
        let ids: Set<String> = [weekID, year.identifier, month.identifier, once.identifier]
        func plans(_ products: [FamilyStoreProduct], _ available: Set<String>? = nil) -> [FamilyStoreOffer] {
            FamilyStoreCompatibility.offers(configuration: config, products: products, offeringProductIDs: available ?? ids)
        }
        let both = plans([month, week, once, year])
        XCTAssertEqual(both.map(\.productID), [year.identifier, weekID])
        XCTAssertEqual(both.map(\.terms), [.chargedToday, .chargedToday])
        XCTAssertEqual(both.map(\.localizedPrice), ["CHF 60", "CHF 5.90"])
        XCTAssertEqual(plans([year, week], [year.identifier]).map(\.productID), [year.identifier])
        XCTAssertTrue(plans([week, month]).isEmpty)
        XCTAssertTrue(plans([year, week], [weekID]).isEmpty)
        var trial = week
        trial.introduction = .free(.init(count: 7, unit: .day))
        trial.eligibility = .ineligible
        XCTAssertEqual(plans([trial, year]).map(\.productID), [year.identifier])
        trial.identifier = year.identifier
        XCTAssertTrue(plans([trial, week]).isEmpty)
        XCTAssertTrue(ids.isSubset(of: config.products.restorableIDs))
    }

    func testFreshBuyCapableFamilyIsTrialFirstWithoutInventingATrial() throws {
        let policy = FamilyAccessPolicy(configuration: try configuration()), state = FamilyEntitlementState()
        XCTAssertTrue(policy.requiresTrialFirst(state, canSellHere: true, at: now))
        XCTAssertFalse(policy.practice(state, canSellHere: true, at: now))
        XCTAssertFalse(policy.game("slice", state: state, canSellHere: true, at: now).allowed)
        XCTAssertFalse(policy.book("Rory and the Rainbow", state: state, canSellHere: true, at: now))
        XCTAssertNil(state.localTrialEnd)
    }

    func testOldBuildThatCannotSellGetsOnlyTheFreeVersion() throws {
        let policy = FamilyAccessPolicy(configuration: try configuration()), state = FamilyEntitlementState()
        XCTAssertTrue(policy.practice(state, canSellHere: false, at: now))
        XCTAssertTrue(policy.game("slice", state: state, canSellHere: false, at: now).allowed)
        XCTAssertTrue(policy.game("tiles", state: state, canSellHere: false, at: now).allowed)
        XCTAssertTrue(policy.game("feed", state: state, canSellHere: false, at: now).allowed)
        XCTAssertTrue(policy.game("bubbles", state: state, canSellHere: false, at: now).allowed)
        XCTAssertFalse(policy.game("glide", state: state, canSellHere: false, at: now).allowed)
        XCTAssertTrue(policy.book("Rory and the Rainbow", state: state, canSellHere: false, at: now))
        XCTAssertFalse(policy.book("Sid the Seagull", state: state, canSellHere: false, at: now))
        XCTAssertFalse(policy.storyShown(state, canSellHere: false, at: now))
    }

    func testVerifiedClinicianAndKeptFreeVersionAreNotPremiumOrConsent() throws {
        let policy = FamilyAccessPolicy(configuration: try configuration())
        for kept in [false, true] {
            var state = FamilyEntitlementState()
            state.keepsFreeVersion = kept; state.verifiedClinician = !kept
            XCTAssertFalse(state.premium)
            XCTAssertTrue(policy.practice(state, canSellHere: true, at: now))
            XCTAssertFalse(policy.requiresTrialFirst(state, canSellHere: true, at: now))
            XCTAssertFalse(policy.story(state, at: now))
            XCTAssertTrue(policy.offersLockedContent(state, canSellHere: true, at: now))
        }
    }

    func testEveryIndependentPremiumGrantOpensReleasedContent() throws {
        let policy = FamilyAccessPolicy(configuration: try configuration())
        for grant in FamilyPremiumGrant.allCases {
            var state = FamilyEntitlementState(); state.grants.insert(grant)
            XCTAssertTrue(policy.story(state, at: now), grant.rawValue)
            XCTAssertTrue(policy.book("Sid the Seagull", state: state, canSellHere: true, at: now), grant.rawValue)
            XCTAssertTrue(policy.game("glide", state: state, canSellHere: true, at: now).allowed, grant.rawValue)
        }
    }

    func testParkedAndUnknownGamesStayClosedEvenInFreeMode() throws {
        var config = try configuration(); config.freeMode = true
        let policy = FamilyAccessPolicy(configuration: config)
        var state = FamilyEntitlementState(); state.grants = Set(FamilyPremiumGrant.allCases)
        for game in config.games.filter(\.parked) {
            XCTAssertFalse(policy.game(game.id, state: state, canSellHere: false, permission: .init(earnedGameID: game.id), at: now).allowed)
        }
        XCTAssertFalse(policy.game("unknown", state: state, canSellHere: false, at: now).allowed)
        XCTAssertTrue(policy.story(state, at: now))
    }

    func testOldLocalTrialHonoredUntilItsExactEnd() throws {
        let policy = FamilyAccessPolicy(configuration: try configuration())
        var state = FamilyEntitlementState(); state.localTrialEnd = now.addingTimeInterval(1)
        XCTAssertTrue(policy.story(state, at: now))
        XCTAssertTrue(policy.game("glide", state: state, canSellHere: true, at: now).allowed)
        XCTAssertFalse(policy.story(state, at: now.addingTimeInterval(1)))
    }

    func testEarnedGameIsMatchingOnlyAndNeverOpensAStory() throws {
        let policy = FamilyAccessPolicy(configuration: try configuration()), state = FamilyEntitlementState()
        let earned = FamilyGamePermission(earnedGameID: "glide")
        XCTAssertTrue(policy.game("glide", state: state, canSellHere: true, permission: earned, at: now).allowed)
        XCTAssertFalse(policy.game("stack", state: state, canSellHere: true, permission: earned, at: now).allowed)
        XCTAssertFalse(policy.game("robo", state: state, canSellHere: true, permission: .init(earnedGameID: "robo"), at: now).allowed)
        XCTAssertFalse(policy.game("glide", state: state, canSellHere: true, at: now).allowed)
    }

    func testSavedRunCannotOpenUnrelatedOrCompletedRounds() throws {
        let config = try configuration(), policy = FamilyAccessPolicy(configuration: config), state = FamilyEntitlementState()
        let games = ["slice", "tiles", "stack", "run", "glide"]
        let run = try XCTUnwrap(FamilySavedRun(games: games, round: 2, pending: true, configuration: config))
        XCTAssertTrue(policy.game("stack", state: state, canSellHere: true, permission: .init(run: run), at: now).allowed)
        XCTAssertFalse(policy.game("glide", state: state, canSellHere: true, permission: .init(run: run), at: now).allowed)
        let done = try XCTUnwrap(FamilySavedRun(games: games, round: 2, pending: true, completedRound: 2, configuration: config))
        XCTAssertEqual(policy.game("stack", state: state, canSellHere: true, permission: .init(earnedGameID: "stack", run: done), at: now).reason, .completed)
        XCTAssertNil(FamilySavedRun(games: ["stack"], round: 0, pending: true, configuration: config))
        XCTAssertNil(FamilySavedRun(games: games, round: -1, pending: true, configuration: config))
        XCTAssertTrue(policy.practice(state, canSellHere: true, activeRun: true, at: now))
    }

    func testDemoCompatibilityCannotUnlockBooksStoriesOrCatalog() throws {
        let config = try configuration(), policy = FamilyAccessPolicy(configuration: config)
        var state = FamilyEntitlementState(); state.legacyDemoStarted = now
        XCTAssertTrue(policy.legacyPremiumRoute(state, activeRun: false, at: now))
        XCTAssertFalse(policy.story(state, at: now))
        XCTAssertFalse(policy.book("Sid the Seagull", state: state, canSellHere: true, at: now))
        XCTAssertFalse(policy.game("glide", state: state, canSellHere: true, at: now).allowed)
        XCTAssertTrue(policy.legacyPremiumRoute(state, activeRun: false, at: now.addingTimeInterval(config.demoWindowSeconds)))
        XCTAssertFalse(policy.legacyPremiumRoute(state, activeRun: false, at: now.addingTimeInterval(config.demoWindowSeconds + 1)))
    }

    func testNetworkFailureNeverRevokesOrStampsCheck() {
        var state = FamilyEntitlementState(); state.grants = [.apple, .clinicianCoverage, .founder, .stripe]
        let before = state
        for source in [FamilyVerifiedSource.apple, .clinician, .stripe(account: "parent@example.invalid")] {
            state.apply(.unavailable, source: source, at: now)
            XCTAssertEqual(state, before)
        }
    }

    func testAuthoritativeAnswersRevokeOnlyTheirOwnGrant() {
        var state = FamilyEntitlementState(); state.grants = Set(FamilyPremiumGrant.allCases)
        state.stripeAccount = "parent@example.invalid"
        state.apply(.confirmed(active: false), source: .apple, at: now)
        XCTAssertFalse(state.grants.contains(.apple)); XCTAssertTrue(state.grants.contains(.stripe)); XCTAssertTrue(state.grants.contains(.freeEra))
        state.apply(.confirmed(active: false), source: .clinician, at: now)
        XCTAssertFalse(state.grants.contains(.clinicianCoverage)); XCTAssertTrue(state.grants.contains(.foundingFamily))
        state.apply(.confirmed(active: false), source: .stripe(account: "other@example.invalid"), at: now)
        XCTAssertTrue(state.grants.contains(.stripe))
        state.apply(.confirmed(active: false), source: .stripe(account: "PARENT@example.invalid"), at: now)
        XCTAssertFalse(state.grants.contains(.stripe)); XCTAssertTrue(state.premium)
    }

    func testRevenueCatRequiresActualCustomerInfoAndFullEntitlement() throws {
        let config = try configuration()
        XCTAssertEqual(FamilyStoreCompatibility.customerInfoAnswer(Data("{}".utf8), entitlementID: config.entitlement), .unavailable)
        let malformed = try JSONSerialization.data(withJSONObject: ["entitlements": ["active": [config.entitlement: false]]])
        XCTAssertEqual(FamilyStoreCompatibility.customerInfoAnswer(malformed, entitlementID: config.entitlement), .unavailable)
        XCTAssertEqual(FamilyStoreCompatibility.customerInfoAnswer(Data("{\"entitlements\":{\"active\":{}}}".utf8), entitlementID: config.entitlement), .confirmed(active: false))
        let data = try JSONSerialization.data(withJSONObject: ["customerInfo": ["entitlements": ["active": [config.entitlement: ["periodType": "TRIAL"]]]]])
        XCTAssertEqual(FamilyStoreCompatibility.customerInfoAnswer(data, entitlementID: config.entitlement), .confirmed(active: true))
    }

    func testStoreTermsNeverInventPriceEligibilityOrFreeDays() throws {
        let config = try configuration(), period = FamilyStorePeriod(count: 7, unit: .day)
        let month = FamilyStoreProduct(identifier: config.products.monthly, localizedPrice: "store month", introduction: .free(period), eligibility: .unknown)
        let once = FamilyStoreProduct(identifier: config.products.lifetime, localizedPrice: "store once")
        let year = FamilyStoreProduct(identifier: config.products.annual, localizedPrice: "store year")
        let offers = FamilyStoreCompatibility.offers(configuration: config, products: [month, once, year], offeringProductIDs: config.products.restorableIDs)
        XCTAssertEqual(offers.map(\.kind), [.monthly, .lifetime])
        XCTAssertEqual(offers[0].terms, .freeTrial(period, confirmedEligible: false))
        XCTAssertEqual(offers[0].localizedPrice, "store month")
        XCTAssertEqual(offers[1].terms, .onePayment)
        XCTAssertTrue(config.products.restorableIDs.contains(config.products.annual))
    }

    func testAnnualOfferDoesNotDependOnMonthlyAndUsesTheStorePrice() throws {
        var config = try configuration()
        config.sellYearly = true
        config.annualOnlyNoTrial = true
        let year = FamilyStoreProduct(identifier: config.products.annual, localizedPrice: "CHF 59.00")
        let lifetime = FamilyStoreProduct(identifier: config.products.lifetime, localizedPrice: "CHF 27.00")
        let offers = FamilyStoreCompatibility.offers(configuration: config, products: [year, lifetime],
                                                      offeringProductIDs: config.products.restorableIDs)
        XCTAssertEqual(offers.map(\.kind), [.annual])
        XCTAssertEqual(offers.first?.localizedPrice, year.localizedPrice)
        XCTAssertEqual(offers.first?.terms, .chargedToday)
        let month = FamilyStoreProduct(identifier: config.products.monthly, localizedPrice: "CHF 10.00")
        XCTAssertEqual(FamilyStoreCompatibility.offers(configuration: config, products: [month, year, lifetime],
                                                        offeringProductIDs: [config.products.annual]).map(\.kind), [.annual])
        XCTAssertEqual(FamilyStoreCompatibility.offers(configuration: config, products: [month, year, lifetime],
                                                        offeringProductIDs: config.products.restorableIDs).map(\.kind), [.annual, .monthly])
    }

    func testAnnualOfferRejectsMissingOfferingAndAnyIntroduction() throws {
        var config = try configuration()
        config.sellYearly = true
        config.annualOnlyNoTrial = true
        let id = config.products.annual
        let year = FamilyStoreProduct(identifier: id, localizedPrice: "CHF 59.00")
        XCTAssertTrue(FamilyStoreCompatibility.offers(configuration: config, products: [year],
                                                        offeringProductIDs: [config.products.lifetime]).isEmpty)
        XCTAssertTrue(FamilyStoreCompatibility.offers(configuration: config, products: [year],
                                                        offeringProductIDs: [id], alreadyPremium: true).isEmpty)
        for intro: FamilyStoreIntro in [.free(.init(count: 7, unit: .day)), .other] {
            let product = FamilyStoreProduct(identifier: id, localizedPrice: "CHF 59.00",
                                             introduction: intro, eligibility: .ineligible)
            XCTAssertTrue(FamilyStoreCompatibility.offers(configuration: config, products: [product],
                                                            offeringProductIDs: [id]).isEmpty)
        }
    }

    func testWrongMissingOrUnreadableMonthlyProductSellsNothing() throws {
        let config = try configuration()
        let once = FamilyStoreProduct(identifier: config.products.lifetime, localizedPrice: "store once")
        XCTAssertTrue(FamilyStoreCompatibility.offers(configuration: config, products: [once], offeringProductIDs: config.products.restorableIDs).isEmpty)
        let noPrice = FamilyStoreProduct(identifier: config.products.monthly, localizedPrice: " ")
        XCTAssertTrue(FamilyStoreCompatibility.offers(configuration: config, products: [noPrice, once], offeringProductIDs: config.products.restorableIDs).isEmpty)
        let paidIntro = FamilyStoreProduct(identifier: config.products.monthly, localizedPrice: "store month", introduction: .other)
        XCTAssertTrue(FamilyStoreCompatibility.offers(configuration: config, products: [paidIntro, once], offeringProductIDs: config.products.restorableIDs).isEmpty)
        let charged = FamilyStoreProduct(identifier: config.products.monthly, localizedPrice: "store month", introduction: .free(.init(count: 7, unit: .day)), eligibility: .ineligible)
        XCTAssertEqual(FamilyStoreCompatibility.offers(configuration: config, products: [charged], offeringProductIDs: []).first?.terms, .chargedToday)
    }
}
