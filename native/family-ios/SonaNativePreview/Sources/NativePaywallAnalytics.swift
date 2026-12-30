import SonaFamilyAccess
import SonaFamilyStorefront

/// Turns what the plan screen shows, and what the store confirms, into the
/// anonymous counts. It holds no view state, so the check can run it with a
/// fake store (`tests/paywall-analytics.py`).
@MainActor enum NativePaywallAnalytics {
    typealias Snapshot = (plan: String, price: String, trial: String, trialDays: Int)

    /// "free" only for free days Apple has confirmed this buyer gets, which is
    /// the only time the screen says so. "none" covers a buyer who is charged
    /// today and one Apple has not answered for: no free trial was shown.
    static func snapshot(_ offer: FamilyStoreOffer) -> Snapshot {
        switch offer.terms {
        case .freeTrial(let period, confirmedEligible: true):
            return (offer.kind.rawValue, offer.localizedPrice, "free",
                    NativeFamilyAnalytics.trialDays(count: period.count, unit: period.unit.rawValue))
        case .freeTrial, .unconfirmed, .chargedToday, .onePayment:
            return (offer.kind.rawValue, offer.localizedPrice, "none", 0)
        }
    }

    static func offersChanged(_ store: FamilyStorefrontStore, surface: String) {
        guard store.phase == .ready else { return }
        NativeFamilyAnalytics.paywallLoaded(offers: store.offers.map(snapshot),
                                            selected: store.selectedOffer.map(snapshot), surface: surface)
    }

    static func selectionChanged(_ store: FamilyStorefrontStore, surface: String) {
        guard let offer = store.selectedOffer else { return }
        NativeFamilyAnalytics.planSelected(snapshot(offer), surface: surface)
    }

    static func operationChanged(_ store: FamilyStorefrontStore, surface: String) {
        if store.operation == .purchasing, let offer = store.selectedOffer {
            NativeFamilyAnalytics.purchaseStarted(snapshot(offer), surface: surface)
        } else if store.operation != .purchasing {
            NativeFamilyAnalytics.purchaseAttemptEnded()
        }
    }

    /// The store sends `purchased` once, as Apple confirms the sale and before
    /// it is saved, so a failed save or a closed screen cannot lose it. A
    /// restore or a cancelled or waiting purchase sends nothing here, and a
    /// sale recovered later (approved, or found by Restore) is not counted.
    static func received(_ event: FamilyStorefrontReminderEvent, surface: String) {
        guard case .purchased(_, let offer) = event else { return }
        NativeFamilyAnalytics.purchaseCompleted(snapshot(offer), surface: surface)
    }
}
