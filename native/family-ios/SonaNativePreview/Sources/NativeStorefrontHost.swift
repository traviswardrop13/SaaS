import SwiftUI
import SonaFamilyAccess
import SonaFamilyMigration
import SonaFamilyStorefront

/// Apple pricing is shared with setup and locked content. Settings (behind the
/// grown-ups check) and a parent's setup also offer website Restore. A child's
/// tap on locked content does not.
struct NativeStorefrontHost: View {
    @StateObject private var store: FamilyStorefrontStore
    @StateObject private var websiteRestore: FamilyEmailRestoreStore
    @ObservedObject private var records: NativeFamilyState
    private let origin: LegacyOrigin
    private let allowsWebsiteRestore: Bool
    private let reminders: NativeTrialReminderStore?
    private let headline: String
    private let setupGameCover: String?
    private let analyticsSurface: String
    @State private var buyingOffer: (plan: String, price: String, trial: String, trialDays: Int)?

    @MainActor
    init(records: NativeFamilyState, configuration: FamilyAccessConfiguration, origin: LegacyOrigin,
         allowsWebsiteRestore: Bool = false, reminders: NativeTrialReminderStore? = nil,
         childName: String? = nil, setupPlan: NativeSetupPlanSummary? = nil,
         analyticsSurface: String = "store") {
        // Keep the chosen game art, leaving the family's recap on the preceding screen.
        let name = childName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.headline = setupPlan != nil || name.isEmpty ? "Unlock every game" : "Unlock every game for \(name)"
        self.analyticsSurface = analyticsSurface
        self.setupGameCover = (setupPlan?.firstGameID).flatMap { id in
            NativeGame.featured.first { $0.shippingID == id }?.cover
        }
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
                    headline: headline, setupGameCover: setupGameCover, reminders: reminders)
            } else {
                FamilyStorefrontView(store: store, websiteRestore: allowsWebsiteRestore ? websiteRestore : nil,
                    headline: headline, mascot: setupGameCover == nil ? "echo-cheer" : "toy-box-echo", setupGameCover: setupGameCover)
            }
        }
        .onChange(of: records.entitlement(for: origin)) { state in store.updateAccess(state) }
        .onAppear { NativeFamilyAnalytics.paywallAppeared(surface: analyticsSurface) }
        .onChange(of: store.phase) { phase in
            if phase == .ready { noteLoadedOffers() }
        }
        .onChange(of: store.offers) { _ in
            if store.phase == .ready { noteLoadedOffers() }
        }
        .onChange(of: store.selectedProductID) { _ in
            if let offer = store.selectedOffer { NativeFamilyAnalytics.planSelected(Self.snap(offer), surface: analyticsSurface) }
        }
        .onChange(of: store.operation) { operation in
            if operation == .purchasing, let offer = store.selectedOffer {
                let snap = Self.snap(offer)
                buyingOffer = snap
                NativeFamilyAnalytics.purchaseStarted(snap, surface: analyticsSurface)
            } else if operation != .purchasing {
                NativeFamilyAnalytics.purchaseAttemptEnded()
            }
        }
        .onChange(of: store.notice) { notice in
            // Restore, cancel and pending are not a completed purchase.
            guard notice == .purchased, let snap = buyingOffer ?? store.selectedOffer.map(Self.snap) else { return }
            NativeFamilyAnalytics.purchaseCompleted(snap, surface: analyticsSurface)
        }
        .onDisappear { NativeFamilyAnalytics.paywallLeft() }
    }

    private func noteLoadedOffers() {
        let offers = store.offers.map(Self.snap)
        NativeFamilyAnalytics.paywallLoaded(offers: offers, selected: store.selectedOffer.map(Self.snap), surface: analyticsSurface)
    }

    private static func snap(_ offer: FamilyStoreOffer) -> (plan: String, price: String, trial: String, trialDays: Int) {
        switch offer.terms {
        case .freeTrial(let period, confirmedEligible: true):
            return (offer.kind.rawValue, offer.localizedPrice, "free", NativeFamilyAnalytics.trialDays(count: period.count, unit: period.unit.rawValue))
        case .freeTrial, .unconfirmed, .chargedToday, .onePayment:
            return (offer.kind.rawValue, offer.localizedPrice, "none", 0)
        }
    }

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

/// Settings › Restore website access. The same email restore as the paywall's
/// "Paid on speaksona.com", reachable whatever plan the family already has.
struct NativeWebsiteRestoreHost: View {
    @StateObject private var store: FamilyEmailRestoreStore

    @MainActor init(records: NativeFamilyState, origin: LegacyOrigin) {
        _store = StateObject(wrappedValue: records.websiteRestoreStore(for: origin))
    }

    var body: some View {
        ScrollView { FamilyEmailRestoreView(store: store, expanded: true).padding() }
            .navigationTitle("Restore website access")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct NativeReminderStorefrontContent: View {
    let store: FamilyStorefrontStore
    let websiteRestore: FamilyEmailRestoreStore?
    let headline: String
    let setupGameCover: String?
    @ObservedObject var reminders: NativeTrialReminderStore
    var body: some View {
        FamilyStorefrontView(store: store, websiteRestore: websiteRestore, headline: headline,
            mascot: setupGameCover == nil ? "echo-cheer" : "toy-box-echo", setupGameCover: setupGameCover,
            reminder: { reminders.trialReminderPromise(for: $0) })
            .task {
                _ = await reminders.refreshAuthorization()
                _ = await reminders.syncIfDue(context: .nonHome)
            }
    }
}
