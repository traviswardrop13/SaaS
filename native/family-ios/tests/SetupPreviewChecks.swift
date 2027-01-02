import Foundation

@main
struct SetupPreviewChecks {
    static func main() {
        let ids = ["R", "S", "L", "TH", "THV", "P", "B", "M", "N", "T",
                   "D", "K", "G", "F", "V", "Z", "SH", "CH", "J"]
        let form = NativeSetupForm(askMinutes: true, sounds: ids.map { id in
            let word = id == "THV" ? "mother" : (id == "SH" ? "shoe" : "")
            return .init(id: id, label: id, pieces: [.init(text: word, marked: false)])
        }, showSales: true, askQuestions: true, showTherapistLogin: true)
        let steps = form.order
        precondition(steps.firstIndex(of: .demo)! > steps.firstIndex(of: .sounds)!)
        var draft = form.initialDraft
        draft.step = .demo
        for id in ids {
            draft.mode = "speech"
            draft.focusSounds = [id]
            let before = draft
            let target = NativeSetupDemoCopy.target(draft: draft, form: form)
            precondition(target.hasPrefix(id == "THV" ? "the voiced TH sound" : "the \(id) sound"))
            precondition(draft == before)
        }
        draft.focusSounds = ["SH", "R"]
        precondition(NativeSetupDemoCopy.target(draft: draft, form: form) == "the SH sound in “shoe”")
        draft.focusSounds = ["THV"]
        precondition(NativeSetupDemoCopy.target(draft: draft, form: form) == "the voiced TH sound in “mother”")
        draft.chooseAllSounds()
        precondition(NativeSetupDemoCopy.target(draft: draft, form: form) == "a practice sound")
        precondition(draft.next(in: form) && draft.step == .rachel)

        var preview = NativeSetupDemoSession(kind: .fruit)
        preview.reconfigure(kind: .fruit, now: 0, foreground: true, reducedMotion: false, interactive: true)
        preview.resize(CGSize(width: 276, height: 208))
        preview.advance(now: 0)
        precondition(!preview.fruit.fruits.isEmpty)
        for n in 1...90 { preview.advance(now: Double(n) / 30) }
        precondition(preview.clock.phase == .normal)
        var normal = preview
        preview.select(.afterPractice, now: 3)
        for n in 1...30 {
            let now = 3 + Double(n) / 30
            preview.advance(now: now)
            normal.advance(now: now)
        }
        precondition(preview.clock.phase == .afterPractice)
        precondition(preview.fruit.time < normal.fruit.time)
        precondition((preview.previewPace?.remaining ?? 0) > 0)
        // The preview slows for as long as a real game does, whatever that is set to.
        let held = Int(30 * (ArcadePace.hold - 0.3)), over = Int(30 * (ArcadePace.hold + ArcadePace.recover + 0.4))
        for n in 31...held { preview.advance(now: 3 + Double(n) / 30) }
        precondition(preview.clock.phase == .afterPractice && preview.previewPace?.help == 1)
        for n in (held + 1)...over { preview.advance(now: 3 + Double(n) / 30) }
        precondition(preview.clock.phase == .normal && preview.previewPace?.remaining == 0)
        preview.select(.afterPractice, now: 11)
        preview.foreground(false, now: 11.1)
        preview.advance(now: 99)
        precondition(!preview.clock.isAnimating && preview.fruit.fruits.isEmpty)
        preview.foreground(true, now: 100)
        precondition(preview.clock.phase == .normal && preview.previewPace?.remaining == 0)
        preview.reducedMotion(true, now: 101)
        preview.select(.afterPractice, now: 102)
        let still = preview.fruit.fruits.map(\.y)
        preview.advance(now: 120)
        precondition(!preview.clock.isAnimating && preview.fruit.fruits.map(\.y) == still)
        precondition(preview.clock.phase == .afterPractice)
        preview.select(.normal, now: 121)
        precondition(preview.clock.phase == .normal)
        preview.disappear()
        preview.select(.afterPractice, now: 130)
        precondition(!preview.clock.mounted && preview.clock.phase == .normal)
        preview.reconfigure(kind: .piano, now: 0, foreground: true, reducedMotion: false)
        preview.advance(now: 2.1)
        precondition(preview.previewPace == nil && preview.clock.phase == .afterPractice)
        print("PASS setup preview targets, no extra questions, speed, interruption and Reduce Motion")
    }
}
