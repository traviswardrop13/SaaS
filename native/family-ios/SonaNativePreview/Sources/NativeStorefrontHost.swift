import SwiftUI
import SonaFamilyAccess
import SonaFamilyMigration
import SonaFamilyStorefront

/// Apple pricing is shared with setup and locked content. Only routes behind
/// the grown-ups check enable website subscription Restore.
struct NativeStorefrontHost: View {
    @StateObject private var store: FamilyStorefrontStore
    @StateObject private var websiteRestore: FamilyEmailRestoreStore
    @ObservedObject private var records: NativeFamilyState
    private let origin: LegacyOrigin
    private let allowsWebsiteRestore: Bool
    private let reminders: NativeTrialReminderStore?
    private let headline: String
    /// Set at the end of setup, where the price is the next page, not a sheet.
    private let onClose: (@MainActor () -> Void)?

    @MainActor
    init(records: NativeFamilyState, configuration: FamilyAccessConfiguration, origin: LegacyOrigin,
         allowsWebsiteRestore: Bool = false, reminders: NativeTrialReminderStore? = nil,
         childName: String? = nil, onClose: (@MainActor () -> Void)? = nil) {
        // The offer names the child when the family gave a name; never "Player 2".
        let name = childName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.headline = name.isEmpty ? "Unlock Sona" : "Unlock Sona for \(name)"
        self.onClose = onClose
        _ = SonaDisplayFont.register
        self.records = records
        self.reminders = reminders
        self.origin = origin
        self.allowsWebsiteRestore = allowsWebsiteRestore
        _websiteRestore = StateObject(wrappedValue: records.websiteRestoreStore(for: origin))
        _store = StateObject(wrappedValue: FamilyStorefrontStore(
            configuration: configuration, initialAccess: records.entitlement(for: origin),
            client: Self.makeClient(),
            trial: records.trialEligibility, trialOwner: { records.scope },
            readAppleRevision: { try await records.appleAccessRevision(for: origin) },
            onReminderEvent: { event in reminders?.receiveStorefront(event) },
            onPaywallCount: { event in
                let surface = onClose == nil ? "store" : "setup"
                switch event {
                case .shown(let offering):
                    NativeFamilyPaywallAnalytics.paywallShown(offering: offering, surface: surface)
                case .planSelected(let plan, let offering, let price):
                    NativeFamilyPaywallAnalytics.planSelected(plan: plan, offering: offering, price: price, surface: surface)
                case .purchaseCompleted(let product, let package, let offering, let price, let plan):
                    NativeFamilyPaywallAnalytics.purchaseCompleted(product: product, package: package, offering: offering, price: price, plan: plan, surface: surface)
                }
            },
            persistAppleAccess: { patch in
                try await records.recordAppleAccess(active: patch.active, checkedAt: patch.lastAuthoritativeRefresh,
                                                    origin: origin, source: patch.source)
            }
        ))
    }

    var body: some View {
        Group {
            if let reminders {
                NativeReminderStorefrontContent(store: store, websiteRestore: allowsWebsiteRestore ? websiteRestore : nil,
                    headline: headline, onClose: onClose, reminders: reminders)
            } else {
                FamilyStorefrontView(store: store, websiteRestore: allowsWebsiteRestore ? websiteRestore : nil,
                    headline: headline, displayFont: SonaDisplayFont.name, celebrates: onClose != nil, onClose: onClose)
            }
        }.onChange(of: records.entitlement(for: origin)) { state in store.updateAccess(state) }
    }

    #if DEBUG
    /// "yearly", "monthly" or "loading", for review pictures only.
    @MainActor static func picture(_ which: String, childName: String) -> AnyView? {
        guard let configuration = try? FamilyAccessConfiguration.bundled() else { return nil }
        _ = SonaDisplayFont.register
        let ids = configuration.products
        let offers = FamilyStoreCompatibility.offers(configuration: configuration, products: [
            .init(identifier: ids.annual, localizedPrice: "$59.99", perMonthWords: "Under $5 a month"),
            .init(identifier: ids.monthly, localizedPrice: "$9.99", introduction: .free(.init(count: 1, unit: .week)), eligibility: .eligible)
        ], offeringProductIDs: [ids.annual, ids.monthly])
        let store = FamilyStorefrontStore(picture: which == "loading" ? [] : offers, monthly: which == "monthly",
                                          configuration: configuration)
        return AnyView(FamilyStorefrontView(store: store, headline: "Unlock Sona for \(childName)",
            displayFont: SonaDisplayFont.name, celebrates: true, onClose: {}, reminder: { _ in .on }))
    }
    #endif

    static var canSell: Bool {
        #if canImport(RevenueCat)
        Bundle.main.bundleIdentifier == "com.speaksona.app" && publicKey != nil
        #else
        false
        #endif
    }

    private static var publicKey: String? {
        let key = Bundle.main.object(forInfoDictionaryKey: "SonaRevenueCatPublicKey") as? String
        return key?.hasPrefix("appl_") == true ? key : nil
    }

    static func makeClient() -> (any FamilyStorefrontClient)? {
        #if canImport(RevenueCat)
        guard canSell, let publicKey else { return nil }
        return RevenueCatFamilyStorefrontClient(existingPublicAPIKey: publicKey)
        #else
        return nil
        #endif
    }
}

private struct NativeReminderStorefrontContent: View {
    let store: FamilyStorefrontStore
    let websiteRestore: FamilyEmailRestoreStore?
    let headline: String
    let onClose: (@MainActor () -> Void)?
    @ObservedObject var reminders: NativeTrialReminderStore
    var body: some View {
        FamilyStorefrontView(store: store, websiteRestore: websiteRestore, headline: headline,
            displayFont: SonaDisplayFont.name, celebrates: onClose != nil, onClose: onClose,
            reminder: { reminders.trialReminderPromise(for: $0) })
            .task {
                _ = await reminders.refreshAuthorization()
                _ = await reminders.syncIfDue(context: .nonHome)
            }
    }
}
