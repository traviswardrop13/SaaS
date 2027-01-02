import Foundation
import SonaFamilyMigration

public enum FamilyProductKind: String, Codable, CaseIterable, Sendable { case monthly, lifetime, annual, weekly }
public struct FamilyStoreProducts: Codable, Sendable {
    // Older catalog snapshots do not contain this native-only product.
    public var weekly: String { FamilyStoreProductID.weekly }
    public var annual: String
    public var monthly: String
    public var lifetime: String
    public func id(for kind: FamilyProductKind) -> String {
        switch kind {
        case .monthly: return monthly
        case .annual: return annual
        case .weekly: return weekly
        case .lifetime: return lifetime
        }
    }
    public var restorableIDs: Set<String> { [annual, weekly, monthly, lifetime] }
}

public struct FamilyStorePeriod: Equatable, Sendable {
    public enum Unit: String, Sendable { case day, week, month, year }
    public var count: Int
    public var unit: Unit
    public init(count: Int, unit: Unit) { self.count = count; self.unit = unit }
}
public enum FamilyIntroEligibility: Sendable { case eligible, ineligible, unknown }
public enum FamilyStoreIntro: Sendable { case none, free(FamilyStorePeriod), other }

/// Populate only from the actual App Store/RevenueCat product, not a URL,
/// marketing default or a locally typed price. There is no buying API here.
public struct FamilyStoreProduct: Sendable {
    public var identifier: String
    public var localizedPrice: String
    public var introduction: FamilyStoreIntro
    public var eligibility: FamilyIntroEligibility
    /// "Under $5 a month", worked out from the store's own yearly price.
    public var perMonthWords: String?
    public init(identifier: String, localizedPrice: String, introduction: FamilyStoreIntro = .none,
                eligibility: FamilyIntroEligibility = .unknown, perMonthWords: String? = nil) {
        self.perMonthWords = perMonthWords
        self.identifier = identifier; self.localizedPrice = localizedPrice
        self.introduction = introduction; self.eligibility = eligibility
    }
}
public enum FamilyOfferTerms: Equatable, Sendable {
    case freeTrial(FamilyStorePeriod, confirmedEligible: Bool)
    case chargedToday
    /// Apple has not said yet whether this buyer gets the free days, so the
    /// screen says neither: no trial, and no claim about today.
    case unconfirmed
    case onePayment
}
public struct FamilyStoreOffer: Equatable, Sendable {
    public let kind: FamilyProductKind
    public let productID: String
    public let localizedPrice: String
    public let terms: FamilyOfferTerms
    public var perMonthWords: String? = nil
}

public extension FamilyStoreProduct {
    /// Only when the whole number is honest: a twelfth of the yearly price sits
    /// just under it. $59.99 is $4.9991 a month, so "Under $5 a month".
    static func perMonthWords(yearly: Decimal, format: (Decimal) -> String?) -> String? {
        var month = yearly / 12, whole = Decimal()
        NSDecimalRound(&whole, &month, 0, .up)
        guard yearly > 0, whole > month, whole - month <= whole / 20, let price = format(whole) else { return nil }
        return "Under \(price) a month"
    }
}

extension FamilyAccessConfiguration {
    /// Yearly is always charged today; only monthly may carry free days.
    public func allowsIntroductoryOffer(on productID: String) -> Bool {
        !yearlyFirst || productID == products.monthly
    }
}

public enum FamilyStoreCompatibility {
    /// Sale choices are separate from all historically restorable products.
    public static func offers(configuration: FamilyAccessConfiguration, products: [FamilyStoreProduct],
                              offeringProductIDs: Set<String>, alreadyPremium: Bool = false) -> [FamilyStoreOffer] {
        guard !alreadyPremium else { return [] }
        if configuration.yearlyFirst {
            func paid(_ kind: FamilyProductKind) -> FamilyStoreOffer? {
                guard offeringProductIDs.contains(configuration.products.id(for: kind)),
                      let p = product(kind, configuration: configuration, products: products),
                      case .none = p.introduction else { return nil }
                return .init(kind: kind, productID: p.identifier, localizedPrice: p.localizedPrice,
                             terms: .chargedToday, perMonthWords: p.perMonthWords)
            }
            // Never default to a shorter renewal if Apple omits the yearly plan.
            // The offering decides the other plans: Experiments assign
            // offerings.current, so a bundled sellWeekly/sellMonthly flag must
            // not hide a package RevenueCat actually returned.
            guard configuration.sellYearly, let year = paid(.annual) else { return [] }
            var result = [year]
            if offeringProductIDs.contains(configuration.products.monthly),
               let month = product(.monthly, configuration: configuration, products: products),
               let terms = confirmedTerms(month) {
                result.append(.init(kind: .monthly, productID: month.identifier,
                                    localizedPrice: month.localizedPrice, terms: terms))
            }
            if let week = paid(.weekly) { result.append(week) }
            return result
        }

        // Older catalogs use the monthly product as their anchor.
        guard let month = product(.monthly, configuration: configuration, products: products),
              let terms = subscriptionTerms(month) else { return [] }
        var result: [FamilyStoreOffer] = [.init(kind: .monthly, productID: month.identifier, localizedPrice: month.localizedPrice, terms: terms)]
        if configuration.sellYearly, offeringProductIDs.contains(configuration.products.annual),
           let year = product(.annual, configuration: configuration, products: products),
           let terms = subscriptionTerms(year) {
            result.append(.init(kind: .annual, productID: year.identifier, localizedPrice: year.localizedPrice, terms: terms))
        }
        if offeringProductIDs.contains(configuration.products.lifetime),
           let once = product(.lifetime, configuration: configuration, products: products) {
            result.append(.init(kind: .lifetime, productID: once.identifier, localizedPrice: once.localizedPrice, terms: .onePayment))
        }
        return result
    }

    /// Parse only a completed SDK CustomerInfo answer. Malformed/missing data
    /// is unavailable, never evidence to revoke an existing purchase.
    public static func customerInfoAnswer(_ json: Data, entitlementID: String) -> FamilyVerification {
        guard let root = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return .unavailable }
        let info = (root["customerInfo"] as? [String: Any]) ?? root
        guard let entitlements = info["entitlements"] as? [String: Any],
              let active = entitlements["active"] as? [String: Any] else { return .unavailable }
        if let entitlement = active[entitlementID] {
            guard entitlement is [String: Any] else { return .unavailable }
            return .confirmed(active: true)
        }
        return .confirmed(active: false)
    }

    public static func appleRefreshDue(state: FamilyEntitlementState, configuration: FamilyAccessConfiguration, at now: Date) -> Bool {
        guard state.grants.contains(.apple), let checked = state.appleCheckedAt else { return true }
        return now.timeIntervalSince(checked) >= configuration.appleRecheckSeconds
    }
    public static func clinicianRefreshDue(state: FamilyEntitlementState, configuration: FamilyAccessConfiguration, at now: Date) -> Bool {
        guard let checked = state.clinicianCheckedAt else { return true }
        return now.timeIntervalSince(checked) >= configuration.clinicianRecheckSeconds
    }

    private static func product(_ kind: FamilyProductKind, configuration: FamilyAccessConfiguration, products: [FamilyStoreProduct]) -> FamilyStoreProduct? {
        products.first { $0.identifier == configuration.products.id(for: kind) && !$0.localizedPrice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    /// A trial is promised only to a buyer Apple has confirmed for it.
    private static func confirmedTerms(_ product: FamilyStoreProduct) -> FamilyOfferTerms? {
        guard let terms = subscriptionTerms(product) else { return nil }
        if case .freeTrial(_, confirmedEligible: false) = terms { return .unconfirmed }
        return terms
    }
    private static func subscriptionTerms(_ product: FamilyStoreProduct) -> FamilyOfferTerms? {
        if product.eligibility == .ineligible { return .chargedToday }
        switch product.introduction {
        case .none: return .chargedToday
        case .other: return nil
        case .free(let period):
            guard period.count > 0 else { return nil }
            return .freeTrial(period, confirmedEligible: product.eligibility == .eligible)
        }
    }
}
