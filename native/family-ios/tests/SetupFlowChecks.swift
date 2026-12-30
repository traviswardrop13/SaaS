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
        let keys = ["name", "interests", "therapy", "sounds", "minutes"]
        check(ordinary.filter(\.isQuestion).map(\.rawValue) == keys, "five questions before the first plan")
        check(ordinary == [.welcome, .name, .rachel, .interests, .therapy, .sounds, .demo,
                           .minutes, .ready], "Rachel follows the name, demo follows sounds and plan precedes store")
        check(family(sales: false).order == ordinary, "household questions do not depend on sale capability")
        check(family(updates: true).order.suffix(2) == [.updates, .ready], "weekly email consent outside quiz count")
        check(form.order.last == .ready, "the trial reminder waits until Apple confirms a trial")
        let saved = try? JSONDecoder().decode([NativeSetupDraft.Step].self, from: Data("[\"remind\"]".utf8))
        check(saved == [.ready], "a draft saved on the old reminder page resumes at the plan")
        check(family(sales: false, login: false, asks: false, clinician: true).order == [.welcome,.name,.sounds,.ready], "clinician path")
        check(family(sales: false, login: false, asks: false, rewalk: true).order == [.welcome,.name,.sounds,.ready], "rewalk path")
        check(family(sales: false, login: false, asks: false).order == [.welcome,.name,.sounds,.ready], "additional child path")
        check(family(login: false).order == [.welcome,.name,.rachel,.sounds,.minutes,.ready], "verified family sees Rachel right after the name")
    }

    static func checkWalking() {
        let form = family()
        var d = form.initialDraft
        check(d.next(in: form) && d.step == .name, "welcome continues immediately")
        d.name = "  "
        check(!d.next(in: form), "trimmed required nickname")
        d.name = "James"; d.selectAge("6")
        check(d.next(in: form) && d.step == .rachel, "Rachel follows nickname")
        check(d.normalized(in: form) == d, "resuming Rachel does not require answering later questions")
        check(d.back(in: form) && d.step == .name && d.name == "James" && d.age == "6", "back from Rachel preserves name and age")
        check(d.next(in: form) && d.next(in: form) && d.step == .interests, "interests follow Rachel")
        check(d.back(in: form) && d.step == .rachel && d.next(in: form), "back from interests returns to Rachel")
        check(!d.next(in: form), "pick an interest or explicitly skip")
        d.interests = ["music"]
        check(d.next(in: form) && d.step == .therapy && d.back(in: form) && d.interests == ["music"], "back keeps interest")
        check(d.skipCurrent(in: form) && d.interests.isEmpty && d.step == .therapy, "skip clears interest")
        check(d.skipCurrent(in: form) && d.step == .sounds, "therapy optional")
        check(!d.skipCurrent(in: form) && !d.next(in: form), "sound or unsure required")
        d.chooseAllSounds(); check(d.next(in: form) && d.step == .demo, "unsure accepted")
        check(d.next(in: form) && d.step == .minutes, "demo leads directly to length without a format or time question")
        check(d.minutes == nil && d.skipCurrent(in: form) && d.step == .ready, "skip minutes and see the plan")
        check(d.back(in: form) && d.step == .minutes, "the plan returns to the last quiz question")
    }

    static func checkPersistence() throws {
        let name = "sona.toybox.model-tests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: name) else { throw CocoaError(.fileReadUnknown) }
        defer { defaults.removePersistentDomain(forName: name) }
        let store = NativeSetupDraftStore(defaults: defaults, owner: "child-a")
        let other = NativeSetupDraftStore(defaults: defaults, owner: "child-b")
        let f = family()
        var d = f.initialDraft
        d.name = "Tara"; d.owner = "child-a"; d.step = .moment; d.format = "game"
        d.moment = "afterDinner"; d.companion = "me"; d.focusSounds = ["R"]; d.interests = ["sports"]
        try store.save(d)
        check(store.read() == d && other.read() == nil, "local, owner-scoped restart and round-trip")
        check(store.read()?.normalized(in: f).step == .ready, "a retired question resumes at the plan")
        check(store.read()?.normalized(in: family(updates: true)).step == .updates, "a resumed draft retains the email choice")
        check(store.read()?.normalized(in: f).moment == "afterDinner", "the existing routine choice survives")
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
        let optIn = try decode(retired).normalized(in: family(updates: true))
        check(optIn.step == .updates, "retired question preserves the email choice")
        let legacy = try decode(held)
        check(legacy.normalized(in: f).step == .ready, "completed plan is not sent back to the old question")
        held["step"] = "format"; held["format"] = "story"
        let oldFormat = try decode(held).normalized(in: f)
        check(oldFormat.step == .minutes && oldFormat.receipt == d.receipt, "retired format step goes to routine without losing answers")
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
        var invalid = d; invalid.format = "x"; invalid.moment = "outside"; invalid.companion = "unknown"
        invalid = invalid.normalized(in: f)
        check(invalid.format.isEmpty && invalid.moment.isEmpty && invalid.companion.isEmpty && invalid.step == .ready,
              "stale optional choices sanitized")
    }
    static func checkSummary() throws {
        let location = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("SonaNativePreview/Content/Books.json")
        let catalog = try JSONDecoder().decode(NativeSetupBookCatalog.self, from: Data(contentsOf: location))
        var d = NativeSetupDraft()
        d.name = "James"; d.interests = ["music"]; d.mode = "speech"; d.focusSounds = ["L"]; d.format = "both"
        d.minutes = 5; d.moment = "afterDinner"; d.companion = "me"
        let plan = d.planSummary(using: catalog)
        check(plan.title == "James’ first session", "personalized first session title")
        check(plan.sound == "L sound" && plan.interest == "Music", "sound and interest stay on the first session screen")
        check(plan.paywallSubtitle == "L sound · 5 min", "the offer's card has the sound and minutes only")
        check(plan.routine == "5 minutes" && plan.moment == "After dinner" && plan.together == "With you", "routine recap")
        check(plan.firstGameID == "tiles" && plan.firstGameTitle == "Piano Tiles" && plan.recommendedBookTitle == "Lion and the Lock", "play then read")
        let games = ["sports":"run", "music":"tiles", "dinosaurs":"dino", "food":"slice"]
        check(Set(NativeSetupDraft.interestIDs) == Set(games.keys), "only interests with a matching live game")
        for (interest, id) in games {
            d.interests = [interest]
            check(d.planSummary(using: catalog).firstGameID == id, "playable game for " + interest)
        }
        d.moment = ""
        d.interests = ["music"]
        check(d.planSummary(using: catalog).moment.isEmpty, "no invented practice time")
        d.format = "story"
        d.interests = ["dinosaurs"]
        check(d.planSummary(using: catalog).firstGameID == "dino", "a legacy format does not suppress the first game")
        d.interests = ["building"]
        check(d.normalized(in: family()).interests.isEmpty, "a retired interest is not offered again")
        let changedCatalog = NativeSetupBookCatalog(books: [.init(id: "lion-locked-box", sound: "L", title: "Updated title")])
        check(d.planSummary(using: changedCatalog).recommendedBookTitle == "Updated title", "recommendation uses current bundled title")
        let missing = d.planSummary(using: .init(books: []))
        check(missing.recommendedBookID.isEmpty && missing.recommendedBookTitle == "Sound books",
              "missing resource cannot promise a specific book")
        for id in sounds {
            d.focusSounds = [id]; let summary = d.planSummary(using: catalog)
            check(catalog.books.contains { $0.id == summary.recommendedBookID && $0.title == summary.recommendedBookTitle && $0.sound == id },
                  "actual bundled sound book for " + id)
        }
        d.chooseAllSounds(); d.name = ""; d.minutes = nil; d.moment = "flexible"; d.companion = ""; d.interests = []; d.format = "game"
        let skipped = d.planSummary(using: catalog)
        check(skipped.title == "Your family’s first session" && skipped.routine.isEmpty && skipped.together.isEmpty, "optional answer fallbacks")
        check(skipped.bookSoundID == nil && skipped.recommendedBookID == "rory-rainbow" && skipped.firstGameID == "slice", "unsure and skipped interest recommendations")
        check(skipped.sound == "different sounds" && skipped.interest.isEmpty, "unsure sound and skipped interest")
        check(skipped.paywallSubtitle == "Explore different sounds", "the offer's card invents no sound or minutes")
    }

    static func main() throws {
        checkRoutes()
        checkWalking()
        try checkPersistence()
        try checkSummary()
        print("PASS \(count) native Toy Box setup checks")
    }
}
