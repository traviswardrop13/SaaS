#if canImport(RevenueCat)
import Foundation
import RevenueCat
import SonaFamilyMigration
import SonaFamilyAccess
import SonaFamilyStorefront

/// Add this file and the existing RevenueCatFamilyPurchaseClient.swift only to
/// the SDK-enabled release target. Pin purchases-ios-spm to exactly 5.80.3.
/// No SDK initialization or network work happens in this initializer.
public actor RevenueCatFamilyStorefrontClient: FamilyStorefrontClient {
    private let purchases: RevenueCatFamilyPurchaseClient
    private let keyIsCanonical: Bool
    private var registered: [String: SonaFamilyMigration.FamilyStoreProduct] = [:]

    public init(existingPublicAPIKey: String) {
        // Publishable iOS configuration from public/sona.js, not a secret key.
        // Refuse another project's key; never reset an already configured SDK.
        keyIsCanonical = existingPublicAPIKey == "appl_nONRfALUCMiZczeCggXKEusmVtl"
        purchases = RevenueCatFamilyPurchaseClient(publicAPIKey: existingPublicAPIKey)
    }

    private func requireReleaseIdentity() throws {
        guard Bundle.main.bundleIdentifier == "com.speaksona.app", keyIsCanonical else {
            throw FamilyPurchaseFailure.unavailable
        }
    }
    public func configurePreservingIdentity() async throws {
        try requireReleaseIdentity()
        try await purchases.configurePreservingIdentity()
    }
    public func customerInfo() async throws -> FamilyPurchaseCustomerInfo {
        try requireReleaseIdentity()
        return try await purchases.customerInfo()
    }
    public func restorePurchases() async throws -> FamilyPurchaseCustomerInfo {
        try requireReleaseIdentity()
        return try await purchases.restorePurchases()
    }
    public func purchase(product: SonaFamilyMigration.FamilyStoreProduct) async throws -> FamilyPurchaseCustomerInfo {
        try requireReleaseIdentity()
        guard registered[product.identifier] == product else { throw FamilyPurchaseFailure.unavailable }
        return try await purchases.purchase(product: product)
    }

    public func catalog(configuration: FamilyAccessConfiguration) async throws -> FamilyStorefrontCatalog {
        try await configurePreservingIdentity()
        guard configuration.entitlement == "full",
              configuration.products.monthly == FamilyStoreProductID.monthly,
              configuration.products.annual == FamilyStoreProductID.annual,
              configuration.products.lifetime == FamilyStoreProductID.lifetime else { throw FamilyPurchaseFailure.unavailable }
        let offerings: Offerings
        do { offerings = try await Purchases.shared.offerings() }
        catch { throw RevenueCatFamilyPurchaseClient.failure(from: error) }
        // Build 17 and older apps still read the current offering, and 1.0.19
        // reads family_annual_weekly. This paywall needs no change to either:
        // monthly is in default, yearly in both.
        let monthly = configuration.offersMonthlyTrial
        let weekly = !monthly && configuration.sellWeekly == true && configuration.annualOnlyNoTrial != true
        let family = offerings.offering(identifier: "family_annual_weekly")
        let standard = offerings.offering(identifier: "default") ?? offerings.current
        let packages: [Package]
        if monthly { packages = (standard?.availablePackages ?? []) + (family?.availablePackages ?? []) }
        else { packages = (weekly ? family : offerings.current)?.availablePackages ?? [] }
        let offered = Set(packages.map { $0.storeProduct.productIdentifier })
        let actual: [StoreProduct]
        if monthly {
            // Yearly must charge today. Monthly may carry Apple's free trial;
            // project() refuses a paid one or an unexpected period.
            actual = [configuration.products.annual, configuration.products.monthly].compactMap { id in
                packages.map(\.storeProduct).first {
                    $0.productIdentifier == id && $0.price > 0 && $0.subscriptionGroupIdentifier == "22245134" &&
                    ($0.introductoryDiscount == nil || configuration.allowsIntroductoryOffer(on: id))
                }
            }
        } else if configuration.yearlyFirst {
            // Keep the exact StoreKit products from the designated packages.
            // If a storefront has no weekly plan yet, yearly remains usable.
            actual = packages.compactMap { package in
                let product = package.storeProduct
                let year = configuration.sellYearly && package.packageType == .annual &&
                    product.productIdentifier == configuration.products.annual
                let week = weekly && package.packageType == .weekly &&
                    product.productIdentifier == configuration.products.weekly
                guard year || week, product.introductoryDiscount == nil, product.price > 0,
                      product.subscriptionGroupIdentifier == "22245134" else { return nil }
                return product
            }
        } else {
            var ids = [configuration.products.monthly]
            if offered.contains(configuration.products.lifetime) { ids.append(configuration.products.lifetime) }
            if configuration.sellYearly && offered.contains(configuration.products.annual) { ids.append(configuration.products.annual) }
            actual = await Purchases.shared.products(ids)
        }
        // The monthly trial's answer is asked separately, so a slow one never
        // holds back the prices. Older catalogs still ask here.
        let trials = monthly ? [] : actual.filter { $0.introductoryDiscount != nil }.map(\.productIdentifier)
        let eligible = trials.isEmpty ? [:] : await Self.eligibility(for: trials)
        let projected = actual.compactMap { Self.project($0, eligibility: eligible[$0.productIdentifier] ?? .unknown) }
        registered = Dictionary(projected.map { ($0.purchase.identifier, $0.purchase) }, uniquingKeysWith: { _, last in last })
        await purchases.register(products: actual.filter { registered[$0.productIdentifier] != nil })
        return FamilyStorefrontCatalog(products: projected, offeringProductIDs: offered)
    }

    /// Reads eligibility only. It never signs in, restores or buys.
    public func monthlyTrialEligibility(configuration: FamilyAccessConfiguration) async -> FamilyIntroEligibility {
        let id = configuration.products.monthly
        guard configuration.offersMonthlyTrial, id == FamilyStoreProductID.monthly,
              (try? await configurePreservingIdentity()) != nil else { return .unknown }
        let answer = await Purchases.shared.checkTrialOrIntroDiscountEligibility(productIdentifiers: [id])
        return Self.display(answer[id]?.status ?? .unknown)
    }
    private nonisolated static func display(_ eligibility: IntroEligibilityStatus) -> FamilyIntroEligibility {
        switch eligibility {
        case .eligible: return .eligible
        case .ineligible, .noIntroOfferExists: return .ineligible
        case .unknown: return .unknown
        @unknown default: return .unknown
        }
    }

    /// Unanswered means unknown, and unknown never promises a trial. The wait
    /// is short so a slow check cannot use up the store's four seconds.
    private static func eligibility(for ids: [String]) async -> [String: IntroEligibilityStatus] {
        await FamilyStoreDeadline.value(within: 1.5) {
            await Purchases.shared.checkTrialOrIntroDiscountEligibility(productIdentifiers: ids).mapValues(\.status)
        } ?? [:]
    }

    /// Public StoreProduct fields only. Unsupported paid intros or unexpected
    /// subscription periods fail closed; no handwritten prices/trial lengths.
    public nonisolated static func project(_ product: StoreProduct, eligibility: IntroEligibilityStatus) -> FamilyStorefrontProduct? {
        let billing: FamilyBillingPeriod
        switch product.productIdentifier {
        case FamilyStoreProductID.monthly:
            // StoreKit1's productType is the SDK's default nonConsumable, even
            // for a subscription. Its category+period are authoritative here.
            guard product.productCategory == .subscription,
                  product.subscriptionPeriod?.unit == .month, product.subscriptionPeriod?.value == 1 else { return nil }
            billing = .month
        case FamilyStoreProductID.weekly:
            guard product.productCategory == .subscription,
                  product.subscriptionPeriod?.unit == .week, product.subscriptionPeriod?.value == 1,
                  product.introductoryDiscount == nil, product.price > 0,
                  product.subscriptionGroupIdentifier == "22245134" else { return nil }
            billing = .week
        case FamilyStoreProductID.annual:
            guard product.productCategory == .subscription,
                  product.subscriptionPeriod?.unit == .year, product.subscriptionPeriod?.value == 1 else { return nil }
            billing = .year
        case FamilyStoreProductID.lifetime:
            guard product.productType == .nonConsumable, product.subscriptionPeriod == nil, product.introductoryDiscount == nil else { return nil }
            billing = .once
        default: return nil
        }
        guard !product.localizedPriceString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let intro: FamilyIntroductoryOffer?
        let displayIntro: FamilyStoreIntro
        if let discount = product.introductoryDiscount {
            guard discount.paymentMode == .freeTrial, discount.price == 0,
                  discount.numberOfPeriods > 0, discount.subscriptionPeriod.value > 0,
                  discount.subscriptionPeriod.value <= Int.max / discount.numberOfPeriods else { return nil }
            let count = discount.subscriptionPeriod.value * discount.numberOfPeriods
            let trialUnit: FamilyTrialUnit
            let displayUnit: FamilyStorePeriod.Unit
            switch discount.subscriptionPeriod.unit {
            case .day: trialUnit = .day; displayUnit = .day
            case .week: trialUnit = .week; displayUnit = .week
            case .month: trialUnit = .month; displayUnit = .month
            case .year: trialUnit = .year; displayUnit = .year
            @unknown default: return nil
            }
            let period = FamilyTrialPeriod(count: count, unit: trialUnit)
            guard period.displayText != nil else { return nil }
            intro = .free(period); displayIntro = .free(.init(count: count, unit: displayUnit))
        } else { intro = nil; displayIntro = .none }
        return FamilyStorefrontProduct(
            purchase: SonaFamilyMigration.FamilyStoreProduct(identifier: product.productIdentifier,
                localizedPrice: product.localizedPriceString, billingPeriod: billing, introductoryOffer: intro),
            display: SonaFamilyAccess.FamilyStoreProduct(identifier: product.productIdentifier,
                localizedPrice: product.localizedPriceString, introduction: displayIntro, eligibility: display(eligibility),
                perMonthWords: billing == .year ? perMonthWords(product) : nil))
    }

    private nonisolated static func perMonthWords(_ product: StoreProduct) -> String? {
        guard let formatter = product.priceFormatter?.copy() as? NumberFormatter else { return nil }
        formatter.minimumFractionDigits = 0; formatter.maximumFractionDigits = 0
        return SonaFamilyAccess.FamilyStoreProduct.perMonthWords(yearly: product.price) {
            formatter.string(from: $0 as NSDecimalNumber)
        }
    }
}
#endif
