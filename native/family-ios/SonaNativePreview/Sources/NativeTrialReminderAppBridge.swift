import Foundation
import SonaFamilyAccess
import SonaFamilyMigration
import SonaFamilyStorefront
#if canImport(NativeTrialReminders)
import NativeTrialReminders
#endif

extension NativeTrialReminderStatus {
    init(customerInfo: FamilyPurchaseCustomerInfo) {
        let full = customerInfo.fullEntitlement
        self.init(hasFullEntitlement: full != nil, periodType: full?.periodType ?? "",
            expirationMilliseconds: full?.expirationDate.map { $0.timeIntervalSince1970 * 1_000 }, willRenew: full?.willRenew)
    }
}

@MainActor extension NativeTrialReminderStore {
    static func offeredFreeEnd(_ offer: FamilyStoreOffer?, at date: Date, timeZone: TimeZone) -> Date? {
        guard let offer, case .freeTrial(let period, _) = offer.terms, period.count > 0 else { return nil }
        switch period.unit {
        case .day: return date.addingTimeInterval(Double(period.count) * 86_400)
        case .week: return date.addingTimeInterval(Double(period.count) * 7 * 86_400)
        case .month, .year:
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = timeZone
            return calendar.date(byAdding: period.unit == .year ? .year : .month, value: period.count, to: date)
        }
    }
    /// What the price screen may say. Only for a monthly trial Apple has
    /// confirmed this buyer will get, and never once notifications are refused.
    func trialReminderPromise(for offer: FamilyStoreOffer, at date: Date = Date(), timeZone: TimeZone = .current) -> FamilyTrialReminderPromise {
        guard offer.kind == .monthly, case .freeTrial(_, confirmedEligible: true) = offer.terms,
              let end = Self.offeredFreeEnd(offer, at: date, timeZone: timeZone),
              NativeTrialReminderPolicy.trial(end: end.timeIntervalSince1970 * 1_000,
                                              now: date.timeIntervalSince1970 * 1_000) != nil else { return .none }
        switch authorization {
        case .granted: return .on
        case .prompt: return .optional
        case .denied, .unknown, .unavailable: return .none
        }
    }
    func receiveStorefront(_ event: FamilyStorefrontReminderEvent) {
        switch event {
        case .purchased(let info, let offer): confirmSale(info, offer: offer)
        case .recoveredSale(let info, let offer): confirmSale(info, offer: offer)
        }
    }
    private func confirmSale(_ info: FamilyPurchaseCustomerInfo, offer: FamilyStoreOffer?) {
        let status = NativeTrialReminderStatus(customerInfo: info)
        var trial: NativeConfirmedTrial?
        if case .on = status.answer, let full = info.fullEntitlement, let end = full.expirationDate,
           full.productIdentifier == FamilyStoreProductID.monthly, let offer, offer.kind == .monthly {
            trial = .init(endsAt: end, renewalPrice: offer.localizedPrice + "/month")
        }
        purchaseSucceeded(status, trial: trial)
    }
    #if os(iOS)
    static func appDevice() -> NativeTrialReminderStore {
        let fetch: NativeTrialReminderStore.StatusProvider?
        if NativeStorefrontHost.canSell {
            fetch = {
                guard let client = NativeStorefrontHost.makeClient() else { return nil }
                do { return NativeTrialReminderStatus(customerInfo: try await client.customerInfo()) }
                catch { return nil }
            }
        } else { fetch = nil }
        return NativeTrialReminderStore(client: NativeTrialReminderUNClient(), persistence: NativeTrialReminderDefaults(), statusProvider: fetch)
    }
    #endif
}
