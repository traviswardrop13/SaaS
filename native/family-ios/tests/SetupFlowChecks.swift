import Foundation

@main
struct SetupFlowChecks {
    static var count = 0
    static func check(_ actual: @autoclosure () -> Bool, _ description: String) {
        guard actual() else { print("FAIL \(description)"); exit(1) }
        count += 1
    }
    static let sounds = ["R", "S", "L", "TH", "THV", "P", "B", "M", "N", "T", "D",
                         "K", "G", "F", "V", "Z", "SH", "CH", "J"]
    static func family(sales: Bool = true, login: Bool = true, asks: Bool = true,
                       updates: Bool = false, clinician: Bool = false, rewalk: Bool = false) -> NativeSetupForm {
        NativeSetupForm(askMinutes: asks, sounds: sounds.map { .init(id: $0, label: $0, pieces: []) },
                        showSales: sales, askQuestions: asks, askUpdates: updates, showPlanMoment: sales,
                        showTherapistLogin: login, isClinician: clinician, rewalk: rewalk, isSingleChild: true)
    }
    static func checkRoutes() {
        let form = family(), ordinary = form.order
        check(ordinary == [.welcome, .name, .sounds, .hard, .demo, .rachel, .ready],
              "who, which sound, what is hard, one real try, Rachel, the first day")
        check(form.orderedSteps(reminders: true) == ordinary + [.reminder], "the reminder is the last page before the price")
        check(family(sales: false).order == ordinary, "household questions do not depend on sale capability")
        check(family(updates: true).order == ordinary, "the email is asked after the first game, not in setup")
        check(family(sales: false, login: false, asks: false, clinician: true).order == [.welcome,.name,.sounds,.ready], "clinician path")
        check(family(sales: false, login: false, asks: false, rewalk: true).order == [.welcome,.name,.sounds,.ready], "rewalk path")
        check(family(sales: false, login: false, asks: false).order == [.welcome,.name,.sounds,.ready], "additional child path")
        check(family(sales: false, login: false, asks: false).orderedSteps(reminders: true).last == .ready, "a second child is not asked about reminders")
        check(family(login: false).order == [.welcome,.name,.sounds,.rachel,.ready], "verified family still meets Rachel")
        for (old, page): (String, NativeSetupDraft.Step) in [("remind", .reminder), ("interests", .sounds), ("therapy", .sounds),
            ("minutes", .ready), ("updates", .ready), ("moment", .ready), ("days", .ready), ("format", .hard), ("buddy", .name)] {
            let saved = try? JSONDecoder().decode([NativeSetupDraft.Step].self, from: Data("[\"\(old)\"]".utf8))
            check(saved == [page], "a draft left on the old page goes on: " + old)
        }
    }

    static func checkWalking() {
        let form = family()
        var d = form.initialDraft
        check(d.minutes == nil, "no daily goal is invented for a family that was not asked")
        check(d.next(in: form) && d.step == .name, "welcome continues immediately")
        d.name = "  "
        check(!d.next(in: form), "trimmed required nickname")
        d.name = "James"; d.selectAge("6")
        check(d.next(in: form) && d.step == .sounds, "the sound follows the name")
        check(!d.skipCurrent(in: form) && !d.next(in: form), "sound or unsure required")
        check(d.back(in: form) && d.step == .name && d.name == "James" && d.age == "6", "back preserves name and age")
        check(d.next(in: form), "forward again")
        d.chooseAllSounds(); check(d.next(in: form) && d.step == .hard, "unsure accepted")
        check(!d.next(in: form), "pick what is hard or explicitly skip")
        d.hard = "forget"
        check(d.next(in: form) && d.step == .demo && d.back(in: form) && d.hard == "forget", "back keeps the answer")
        check(d.skipCurrent(in: form) && d.hard.isEmpty && d.step == .demo, "skip clears it")
        check(d.skipCurrent(in: form) && d.step == .rachel, "the try never holds anyone back")
        check(d.normalized(in: form) == d, "resuming Rachel does not require answering anything again")
        check(d.next(in: form) && d.step == .ready, "the first day")
        check(!d.next(in: form), "without reminders this is the last page")
        check(d.next(in: form, reminders: true) && d.step == .reminder, "the reminder page")
        check(!d.next(in: form, reminders: true) && !d.skipCurrent(in: form), "only its own two buttons finish it")
        check(d.normalized(in: form).step == .ready, "opened again later, setup goes back to the plan")
        check(d.back(in: form) && d.step == .ready, "back to the plan")
    }

    static func checkPersistence() throws {
        let name = "sona.toybox.model-tests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: name) else { throw CocoaError(.fileReadUnknown) }
        defer { defaults.removePersistentDomain(forName: name) }
        let store = NativeSetupDraftStore(defaults: defaults, owner: "child-a")
        let other = NativeSetupDraftStore(defaults: defaults, owner: "child-b")
        let f = family()
        var d = f.initialDraft
        d.name = "Tara"; d.owner = "child-a"; d.step = .ready; d.hard = "bored"; d.format = "game"
        d.moment = "afterDinner"; d.companion = "me"; d.focusSounds = ["R"]; d.interests = ["sports"]
        try store.save(d)
        check(store.read() == d && other.read() == nil, "local, owner-scoped restart and round-trip")
        check(store.read()?.normalized(in: f).step == .ready, "a saved setup resumes at the plan")
        check(store.read()?.normalized(in: f).hard == "bored", "the answer survives a restart")
        do {
            try other.save(d); check(false, "should block cross-child write")
        } catch NativeSetupDraftStore.Failure.ownerMismatch { check(true, "cross-child write rejected") }
        var held = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d)) as! [String:Any]
        for key in ["format", "days", "moment", "companion"] { held.removeValue(forKey: key) }
        held["step"] = "ready"
        func decode(_ value: [String:Any]) throws -> NativeSetupDraft {
            try JSONDecoder().decode(NativeSetupDraft.self, from: JSONSerialization.data(withJSONObject: value))
        }
        var retired = held
        retired["format"] = "game"
        retired["step"] = "days"
        retired["days"] = 4
        retired["minutes"] = 5
        let now = try decode(retired).normalized(in: f)
        check(now.step == .ready && now.receipt == d.receipt && now.name == d.name && now.focusSounds == d.focusSounds,
              "weekly frequency screen retires without losing a saved setup")
        check(!NativeSetupDraft.Step.allCases.map(\.rawValue).contains("days"), "no weekly frequency question")
        let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(now)) as! [String:Any]
        check(saved["days"] == nil && now.minutes == 5, "no stored weekly frequency or invented default")
        let legacy = try decode(held)
        check(legacy.normalized(in: f).step == .ready, "completed plan is not sent back to the old question")
        held["step"] = "format"; held["format"] = "story"
        let oldFormat = try decode(held).normalized(in: f)
        check(oldFormat.step == .hard && oldFormat.receipt == d.receipt, "retired format step goes on without losing answers")
        check(oldFormat.planSummary.firstGameID == "run", "former story choice cannot override selected game")
        held["step"] = "rachel"
        let intro = try decode(held).normalized(in: f)
        check(intro.step == .rachel && intro.focusSounds == d.focusSounds && intro.interests == d.interests,
              "resume Rachel with existing answers intact")
        for alias in ["buddy","piano","reel"] {
            held["step"] = alias
            let restored = try decode(held).normalized(in: f)
            check(f.order.contains(restored.step), "retired setup page redirects: " + alias)
        }
        held["submitted"] = true; held["step"] = "ready"
        let submitted = try decode(held)
        check(submitted.normalized(in: f) == submitted && submitted.receipt == d.receipt, "old uncertain transaction keeps receipt/payload")
        var retry = submitted
        check(!retry.next(in: f) && !retry.back(in: f) && !retry.skipCurrent(in: f), "submitted replay cannot mutate through navigation")
        held.removeValue(forKey: "receipt")
        do { _ = try decode(held); check(false, "submitted draft requires its receipt") }
        catch is DecodingError { check(true, "never invent receipts for submitted transactions") }
        var invalid = d; invalid.format = "x"; invalid.moment = "outside"; invalid.companion = "unknown"; invalid.hard = "x"
        invalid = invalid.normalized(in: f)
        check(invalid.format.isEmpty && invalid.moment.isEmpty && invalid.companion.isEmpty && invalid.hard.isEmpty && invalid.step == .ready,
              "stale optional choices sanitized")
    }
    static func checkSummary() {
        var d = NativeSetupDraft()
        d.name = "James"
        check(d.planSummary == .init(firstGameID: "slice", firstGameTitle: "Fruit Slice", line: "About 5 minutes a day."),
              "Fruit Slice first, with no answer needed")
        let games = ["sports":"run", "music":"tiles", "dinosaurs":"dino", "food":"slice"]
        check(Set(NativeSetupDraft.interestIDs) == Set(games.keys), "only interests with a matching live game")
        for (interest, id) in games {
            d.interests = [interest]
            check(d.planSummary.firstGameID == id, "a favorite saved earlier still picks the game: " + interest)
        }
        for option in NativeSetupDraft.hardOptions {
            d.hard = option.id
            check(!d.planSummary.line.isEmpty && !d.planSummary.line.contains("{"), "an answer for " + option.id)
        }
        check(d.named("{name} gets bored") == "James gets bored", "the child's own name")
        d.name = " "
        check(d.named("{name} gets bored") == "Your child gets bored", "or none")
    }

    static func main() throws {
        checkRoutes()
        checkWalking()
        try checkPersistence()
        checkSummary()
        print("PASS \(count) native setup checks")
    }
}
