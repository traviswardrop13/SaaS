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
    private let setupCopy: FamilyStorefrontSetupCopy?
    private let analyticsSurface: String
    @State private var buyingOffer: (plan: String, price: String, trial: String, trialDays: Int)?

    @MainActor
    init(records: NativeFamilyState, configuration: FamilyAccessConfiguration, origin: LegacyOrigin,
         allowsWebsiteRestore: Bool = false, reminders: NativeTrialReminderStore? = nil,
         childName: String? = nil, setupPlan: NativeSetupPlanSummary? = nil,
         analyticsSurface: String = "store") {
        // The offer names the child when the family gave a name; never "Player 2".
        let name = childName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.headline = name.isEmpty ? "Unlock every game" : "Unlock every game for \(name)"
        self.analyticsSurface = analyticsSurface
        self.setupCopy = setupPlan.map { plan in
            let game = NativeGame.featured.first { $0.shippingID == plan.firstGameID }
            let covers = game.map { [Image($0.cover)] } ?? []
            return .init(headline: plan.paywallTitle, subtitle: plan.paywallSubtitle,
                         covers: covers, gameCover: game?.cover)
        }
        self.records = records
        self.reminders = reminders
        self.origin = origin
        self.allowsWebsiteRestore = allowsWebsiteRestore
        _websiteRestore = StateObject(wrappedValue: records.websiteRestoreStore(for: origin))
        _store = StateObject(wrappedValue: FamilyStorefrontStore(
            configuration: configuration, initialAccess: records.entitlement(for: origin),
            client: Self.makeClient(),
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
                    headline: headline, setupCopy: setupCopy, reminders: reminders)
            } else {
                FamilyStorefrontView(store: store, websiteRestore: allowsWebsiteRestore ? websiteRestore : nil,
                    headline: headline, mascot: setupCopy == nil ? "echo-cheer" : "toy-box-echo", setupCopy: setupCopy)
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
        case .freeTrial(let period, _):
            return (offer.kind.rawValue, offer.localizedPrice, "free", NativeFamilyAnalytics.trialDays(count: period.count, unit: period.unit.rawValue))
        case .chargedToday, .onePayment:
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

private struct NativeReminderStorefrontContent: View {
    let store: FamilyStorefrontStore
    let websiteRestore: FamilyEmailRestoreStore?
    let headline: String
    let setupCopy: FamilyStorefrontSetupCopy?
    @ObservedObject var reminders: NativeTrialReminderStore
    var body: some View {
        FamilyStorefrontView(store: store, websiteRestore: websiteRestore, headline: headline,
            mascot: setupCopy == nil ? "echo-cheer" : "toy-box-echo", setupCopy: setupCopy,
            reminderOn: { reminders.canPromiseTrialReminder(for: $0) })
            .task {
                _ = await reminders.refreshAuthorization()
                _ = await reminders.syncIfDue(context: .nonHome)
            }
    }
}
