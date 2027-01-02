import Foundation
import SonaFamilyAccess
import SonaFamilyMigration
import SonaFamilyStorefront

/// Records what the app asked the phone to do.
@MainActor final class FakePhone: NativeTrialReminderClient {
    var isAvailable = true
    var status: NativeTrialReminderAuthorization
    var allows = true, schedules = true
    var asked = 0
    var waiting: [String: NativeTrialReminderRequest] = [:]
    var cancelled: [String] = []
    init(_ status: NativeTrialReminderAuthorization) { self.status = status }
    func authorization() async throws -> NativeTrialReminderAuthorization { status }
    func requestAuthorization() async throws -> Bool {
        asked += 1; status = allows ? .granted : .denied; return allows
    }
    func schedule(_ request: NativeTrialReminderRequest) async throws -> Bool {
        guard schedules else { return false }
        waiting[request.id] = request; return true
    }
    func cancel(id: String) async throws { cancelled.append(id); waiting[id] = nil }
}

@MainActor final class Memory: NativeTrialReminderPersistence {
    var state = NativeTrialReminderLocalState()
    nonisolated init() {}
    func load() throws -> NativeTrialReminderLocalState { state }
    func save(_ state: NativeTrialReminderLocalState) throws { self.state = state }
}

@main @MainActor struct TrialReminderChecks {
    static var count = 0
    static func check(_ passed: Bool, _ what: String) {
        guard passed else { print("FAIL \(what)"); exit(1) }
        count += 1
    }
    nonisolated static let now = Date(timeIntervalSince1970: 1_800_000_000)
    nonisolated static let end = now.addingTimeInterval(7 * 86_400)
    static let week = FamilyStorePeriod(count: 1, unit: .week)

    static func offer(_ kind: FamilyProductKind, eligibility: FamilyIntroEligibility = .eligible) -> FamilyStoreOffer {
        let config = try! FamilyAccessConfiguration.bundled(), ids = config.products
        let plans = FamilyStoreCompatibility.offers(configuration: config, products: [
            .init(identifier: ids.annual, localizedPrice: "CHF 60"),
            .init(identifier: ids.monthly, localizedPrice: "CHF 9.90", introduction: .free(week), eligibility: eligibility),
        ], offeringProductIDs: ids.restorableIDs)
        return plans.first { $0.kind == kind }!
    }
    static func info(_ period: String, product: String = FamilyStoreProductID.monthly, end: Date? = end,
                     renews: Bool? = true) -> FamilyPurchaseCustomerInfo {
        .init(activeEntitlements: ["full": .init(productIdentifier: product, periodType: period,
                                                 expirationDate: end, willRenew: renews)])
    }
    static func store(_ phone: FakePhone, _ memory: Memory = .init(),
                      record: (@MainActor () async -> NativeTrialReminderStatus?)? = nil) async -> NativeTrialReminderStore {
        let store = NativeTrialReminderStore(client: phone, persistence: memory, statusProvider: record,
            now: { now }, timeZone: { TimeZone(identifier: "UTC")! },
            timeouts: .init(status: 500, authorization: 500, store: 500))
        _ = await store.refreshAuthorization() // the price page reads the status as it opens
        return store
    }

    static func main() async {
        await timing(); await priceWords(); await purchases(); await answers(); await laterChecks(); await daily(); await question()
        print("PASS \(count) trial reminder checks")
    }

    static func timing() async {
        let ms = now.timeIntervalSince1970 * 1_000, hour = NativeTrialReminderPolicy.hour
        let finish = end.timeIntervalSince1970 * 1_000
        let request = NativeTrialReminderPolicy.trial(end: finish, now: ms)
        check(request?.at == finish - 48 * hour, "the reminder shows 48 hours before the trial ends")
        check(request?.id == "sona-trial-end", "one identifier, so one trial notification")
        check(request?.body == "Your free trial ends in 2 days.", "the words match the timing")
        check(NativeTrialReminderPolicy.trial(end: ms + 48.5 * hour, now: ms) == nil, "too late to give 2 days")
        let nudges = NativeTrialReminderPolicy.nudges(start: ms, end: finish, clock: nil, now: ms, timeZone: TimeZone(identifier: "UTC")!)
        let day = NativeTrialReminderPolicy.localDay(finish - 48 * hour, timeZone: TimeZone(identifier: "UTC")!)
        check(!nudges.isEmpty && !nudges.contains { $0.id.hasSuffix(day.replacingOccurrences(of: "-", with: "")) },
              "a legacy daily reminder skips the trial reminder's day")
    }

    static func priceWords() async {
        let fresh = await store(FakePhone(.prompt)), on = await store(FakePhone(.granted)), off = await store(FakePhone(.denied))
        let trial = offer(.monthly)
        check(fresh.trialReminderPromise(for: trial, at: now) == .optional, "not asked yet is only an offer")
        check(on.trialReminderPromise(for: trial, at: now) == .on, "allowed notifications can be promised")
        check(off.trialReminderPromise(for: trial, at: now) == .none, "refused notifications promise nothing")
        for eligibility: FamilyIntroEligibility in [.ineligible, .unknown] {
            check(on.trialReminderPromise(for: offer(.monthly, eligibility: eligibility), at: now) == .none, "no trial, no reminder words")
        }
        check(on.trialReminderPromise(for: offer(.annual), at: now) == .none, "annual never mentions a reminder")
    }

    static func purchases() async {
        // Never asked: the question waits, and iOS has not been touched.
        var phone = FakePhone(.prompt), reminders = await store(phone)
        reminders.receiveStorefront(.purchased(info("TRIAL"), offer(.monthly)))
        let early = reminders.trialStep
        await reminders.waitForPendingWork()
        check(early != nil && early == reminders.trialStep, "the question is ready before the price page closes")
        check(early?.trial == .init(endsAt: end, renewalPrice: "CHF 9.90/month") && early?.outcome == nil, "Apple's end date, the store's price")
        check(phone.asked == 0 && phone.waiting.isEmpty, "a purchase never opens the iOS box or schedules by itself")
        check(reminders.takeTrialStep() == early && reminders.takeTrialStep() == nil, "asked once")

        // Already allowed: no question, just the reminder.
        phone = FakePhone(.granted); reminders = await store(phone)
        reminders.receiveStorefront(.purchased(info("TRIAL"), offer(.monthly)))
        await reminders.waitForPendingWork()
        check(reminders.trialStep == nil && phone.asked == 0 && phone.waiting.keys.sorted() == ["sona-trial-end"], "allowed: only the trial reminder is set")

        // Already refused: told, never asked.
        phone = FakePhone(.denied); reminders = await store(phone)
        reminders.receiveStorefront(.purchased(info("TRIAL"), offer(.monthly)))
        await reminders.waitForPendingWork()
        check(reminders.trialStep?.outcome == .notificationsOff && phone.asked == 0 && phone.waiting.isEmpty, "refused before: not asked again")

        // Allowed, but the phone would not take it.
        phone = FakePhone(.granted); phone.schedules = false; reminders = await store(phone)
        reminders.receiveStorefront(.purchased(info("TRIAL"), offer(.monthly)))
        await reminders.waitForPendingWork()
        check(reminders.trialStep?.outcome == .notScheduled, "a failed reminder is said, not promised")

        // Everyone else is left alone.
        let others: [(FamilyPurchaseCustomerInfo, FamilyStoreOffer, String)] = [
            (info("NORMAL", product: FamilyStoreProductID.annual), offer(.annual), "annual"),
            (info("NORMAL"), offer(.monthly, eligibility: .ineligible), "paid monthly"),
            (info("NORMAL"), offer(.monthly), "a trial the page offered but Apple charged"),
            (info("TRIAL", renews: false), offer(.monthly), "a trial already cancelled"),
            (info(""), offer(.monthly), "a record without a period"),
            (info("TRIAL", end: nil), offer(.monthly), "a trial without an end"),
            (.init(), offer(.monthly), "a purchase still waiting for approval"),
        ]
        for (answer, plan, name) in others {
            for status: NativeTrialReminderAuthorization in [.prompt, .granted] {
                phone = FakePhone(status); reminders = await store(phone)
                reminders.receiveStorefront(.purchased(answer, plan))
                await reminders.waitForPendingWork()
                check(reminders.trialStep == nil && phone.asked == 0 && phone.waiting.isEmpty, "no question or reminder for \(name)")
            }
        }

        // Ask to Buy, approved later while the page is still open.
        phone = FakePhone(.prompt); reminders = await store(phone)
        reminders.receiveStorefront(.recoveredSale(info("TRIAL"), offer(.monthly)))
        await reminders.waitForPendingWork()
        check(reminders.trialStep?.trial.endsAt == end, "a sale approved later asks once the trial is confirmed")

        // A record that catches up a moment later, with notifications allowed.
        phone = FakePhone(.granted)
        reminders = await store(phone, record: { NativeTrialReminderStatus(customerInfo: info("TRIAL")) })
        reminders.receiveStorefront(.purchased(info(""), offer(.monthly)))
        await reminders.waitForPendingWork()
        check(phone.waiting["sona-trial-end"] != nil, "scheduled only once the record says trial")
    }

    static func answers() async {
        let trial = NativeConfirmedTrial(endsAt: end, renewalPrice: "CHF 9.90/month")
        var phone = FakePhone(.prompt), memory = Memory(), reminders = await store(phone, memory)
        var outcome = await reminders.enableTrialReminder(for: trial)
        check(outcome == .scheduled && phone.asked == 1, "the parent's tap asks once and sets it")
        check(phone.waiting.keys.sorted() == ["sona-trial-end"] && memory.state.notify.nudge == nil, "daily practice reminders stay off")
        outcome = await reminders.enableTrialReminder(for: trial)
        check(outcome == .scheduled && phone.asked == 1 && phone.waiting.count == 1, "already allowed is not asked again")

        phone = FakePhone(.prompt); phone.allows = false; memory = Memory(); reminders = await store(phone, memory)
        outcome = await reminders.enableTrialReminder(for: trial)
        check(outcome == .notificationsOff && phone.waiting.isEmpty, "Don't Allow sets nothing")
        outcome = await reminders.enableTrialReminder(for: trial)
        check(outcome == .notificationsOff && phone.asked == 1, "and is never asked again")

        phone = FakePhone(.granted); phone.schedules = false; reminders = await store(phone)
        outcome = await reminders.enableTrialReminder(for: trial)
        check(outcome == .notScheduled, "a scheduling failure is reported")
    }

    static func laterChecks() async {
        var answer = NativeTrialReminderStatus(customerInfo: info("TRIAL"))
        for (change, name) in [(info("NORMAL"), "converts"), (info("TRIAL", renews: false), "is cancelled"), (.init(), "ends")] {
            let phone = FakePhone(.granted)
            answer = NativeTrialReminderStatus(customerInfo: info("TRIAL"))
            let reminders = await store(phone, record: { answer })
            _ = await reminders.syncIfDue(context: .nonHome, force: true)
            check(phone.waiting["sona-trial-end"] != nil, "the daily check sets a confirmed trial")
            answer = NativeTrialReminderStatus(customerInfo: change)
            _ = await reminders.syncIfDue(context: .nonHome, force: true)
            check(phone.waiting.isEmpty && phone.cancelled.contains("sona-trial-end"), "taken back when the trial \(name)")
        }
    }

    static func daily() async {
        let ms = now.timeIntervalSince1970 * 1_000, utc = TimeZone(identifier: "UTC")!
        let week = NativeTrialReminderPolicy.practice(now: ms, clock: 1_000, skip: nil, timeZone: utc)
        check(week.count == 7 && Set(week.map(\.id)).count == 7 && week.allSatisfy { $0.at > ms }, "one a day for a week, from tomorrow")
        check(NativeTrialReminderPolicy.practice(now: ms, clock: 1_000, skip: week[2].at, timeZone: utc).count == 6, "never beside the trial reminder")

        // Before the price: the tap asks iOS, and nothing is sent yet.
        var phone = FakePhone(.prompt), memory = Memory(), reminders = await store(phone, memory)
        check(reminders.canOfferPracticeReminders, "offered to a family never asked")
        var on = await reminders.enablePracticeReminders()
        check(on && phone.asked == 1 && phone.waiting.isEmpty && !reminders.canOfferPracticeReminders, "yes is kept, nothing is set before a plan")
        reminders.receiveStorefront(.purchased(info("NORMAL", product: FamilyStoreProductID.annual), offer(.annual)))
        await reminders.waitForPendingWork()
        check(phone.waiting.count == 7 && phone.waiting["sona-trial-end"] == nil, "yearly: the week is set")
        let first = phone.waiting.values.map(\.at).min()!
        _ = reminders.countedRep(occurredAt: Date(timeIntervalSince1970: first / 1_000 - 3_600), timeZone: utc)
        await reminders.waitForPendingWork()
        check(phone.cancelled.contains(NativeTrialReminderPolicy.nudgeID(first, timeZone: utc)), "a day already played is not reminded")

        // The free week keeps its own reminder, and the two share no day.
        phone = FakePhone(.prompt); memory = Memory(); reminders = await store(phone, memory)
        await reminders.enablePracticeReminders()
        check(reminders.trialReminderPromise(for: offer(.monthly), at: now) == .on, "the price can promise the trial reminder")
        reminders.receiveStorefront(.purchased(info("TRIAL"), offer(.monthly)))
        await reminders.waitForPendingWork()
        check(phone.waiting["sona-trial-end"] != nil && phone.waiting.count == 7 && reminders.trialStep == nil && phone.asked == 1,
              "trial reminder and six practice ones, with no second question")

        // No plan: a yes alone never sends anything.
        phone = FakePhone(.prompt); phone.allows = false; reminders = await store(phone)
        on = await reminders.enablePracticeReminders()
        check(!on && phone.waiting.isEmpty && !reminders.canOfferPracticeReminders, "Don't Allow is the end of it")
    }

    static func question() async {
        let trial = NativeConfirmedTrial(endsAt: end, renewalPrice: "CHF 9.90/month")
        func settle() async { for _ in 0..<20 { await Task.yield() }; try? await Task.sleep(nanoseconds: 5_000_000) }
        for (outcome, expected): (NativeTrialReminderOutcome, NativeTrialReminderStepController.Phase)
            in [(.scheduled, .finished), (.notificationsOff, .off), (.notScheduled, .notScheduled)] {
            var asked = 0, done = 0
            let page = NativeTrialReminderStepController(step: .init(trial: trial), isCurrent: { true },
                enable: { _ in asked += 1; return outcome }, wait: { _ in }, onDone: { done += 1 })
            page.turnOn()
            check(asked == 0, "a tap carried over from the price page does nothing")
            page.begin(); await settle()
            check(asked == 0, "opening the page asks nothing")
            page.turnOn(); page.turnOn(); await settle()
            check(asked == 1 && page.phase == expected, "one tap, one request")
            if expected != .finished { page.goOn() }
            check(done == 1, "every answer leads on")
        }
        var asked = 0, done = 0
        let page = NativeTrialReminderStepController(step: .init(trial: trial), isCurrent: { true },
            enable: { _ in asked += 1; return .scheduled }, wait: { _ in }, onDone: { done += 1 })
        page.begin(); await settle(); page.notNow()
        check(asked == 0 && page.phase == .off && done == 0, "Not now asks nothing and says it is off")
        await settle(); page.goOn()
        check(done == 1, "then continues")
        let off = NativeTrialReminderStepController(step: .init(trial: trial, outcome: .notificationsOff), isCurrent: { true },
            enable: { _ in asked += 1; return .scheduled }, wait: { _ in }, onDone: {})
        off.begin(); await settle(); off.turnOn(); await settle()
        check(asked == 0 && off.phase == .off, "a parent who refused before is not asked")
    }
}
