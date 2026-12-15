// Compiled by arcade-voice-checks.py with the app's actual signal analyser.
import Foundation
@testable import SonaSpeechCore

private struct Fixture: Decodable {
    let game: String
    let round: NativePracticeSelection
    let cards: [NativeArcadeCheckpointSelection]
}

@MainActor private final class Input: PracticeAudioDriver, GuidedPracticePromptProviding,
    NativeArcadeCheckpointPromptProviding, NativeArcadePowerPromptProviding {
    var granted = true, opened = false, current = true, recognition = true, missingModel = false
    var transcript = "", now = 0.0, opens = 0, models = 0, wins = 0, ends = 0
    var saves = 0, hold = false, receiptWait: CheckedContinuation<Void, Never>?
    var attempts = [Int](), credits = [GameSayingCredit](), launched = [Int]()
    var frameHandler: (@MainActor (PracticeAcousticFrame) -> Void)?
    var sampleRate = 48_000.0, stream = PracticePCMWindowStream()
    var shapeMagnitudes = [Double](repeating: 0, count: 256)

    func setInterruptionHandler(_ handler: (@MainActor () -> Void)?) {}
    func requestPermissions() async -> Bool { granted }
    func playPrompt(_ prompt: PracticePrompt) async throws { precondition(!opened); models += 1 }
    func stopPlayback() {}
    func openMicrophone(onFrame: @escaping @MainActor (PracticeAcousticFrame) -> Void,
                        onInterruption: @escaping @MainActor () -> Void) async throws {
        precondition(!opened && granted)
        stream = PracticePCMWindowStream()
        shapeMagnitudes = [Double](repeating: 0, count: 256)
        opens += 1; opened = true; frameHandler = onFrame
    }
    func closeMicrophone() async -> String {
        frameHandler = nil; opened = false
        defer { transcript = "" }
        return transcript
    }
    func startRecognition(words: [String], maxMilliseconds: Double) async -> Bool { recognition }
    func finishRecognition() async -> PracticeRecognitionResult {
        recognition ? .onDevice(transcript) : .unavailable
    }
    func prepare(_ request: GuidedPracticeVoiceRequest, plan: GuidedPracticePlan) async throws -> PracticePrompt {
        .init(text: plan.content.text, parts: [])
    }
    func harderModel(selection: NativeArcadeCheckpointSelection,
                     ask: NativeArcadeCheckpointSelection.Ask) async -> PracticePrompt? {
        missingModel ? nil : .init(text: ask.modelText, encodedAudio: Data([1]))
    }
    func bareModels(selection: NativeArcadeCheckpointSelection, idea: Bool, includeLead: Bool) async -> [PracticePrompt] {
        [bareTake(selection: selection)!]
    }
    func lead(_ text: String, selection: NativeArcadeCheckpointSelection) async -> PracticePrompt? {
        .init(text: text, parts: [])
    }
    func bareTake(selection: NativeArcadeCheckpointSelection) -> PracticePrompt? {
        NativeArcadeCheckpointAudio().bareTake(selection: selection)
    }
    func handoff(selection: NativeArcadeCheckpointSelection) async -> PracticePrompt? { nil }

    // A periodic 187.5-Hz artificial signal with 24 harmonics. No child audio.
    static let signal = (0..<3200).map { index -> Float in
        let phase = 2 * Double.pi * 187.5 * Double(index) / 48_000
        return Float((1...24).reduce(0.0) { $0 + 0.12 / Double($1) * sin(Double($1) * phase) })
    }
    func emit(_ count: Int, voice: Bool = false) {
        for i in 0..<count {
            let k = (i % 4) * 800
            let data = voice ? Array(Self.signal[k..<(k + 800)]) : [Float](repeating: 0, count: 800)
            stream.append(data, sampleRate: sampleRate, startedAtMilliseconds: now)
            now += 1000.0 / 60
            for slice in stream.drain(windowSize: 1024) { analyse(slice) }
        }
    }
    // INSERT ANALYSER
    func say(_ text: String) {
        transcript = text
        emit(16, voice: true)
        emit(28)
    }

    func save(_ credit: GameSayingCredit) async throws {
        precondition(!opened && NativePracticeOccurrenceScope.current != nil)
        saves += 1
        if hold {
            hold = false
            await withCheckedContinuation { receiptWait = $0 }
        } else {
            while receiptWait != nil { try? await Task.sleep(nanoseconds: 1_000_000) }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        if !credits.contains(credit) { credits.append(credit) }
    }
    func card(_ selection: NativeArcadeCheckpointSelection,
              earn: @escaping () -> Void = {}) -> NativeArcadeCheckpointController {
        .init(id: UUID(), selection: selection, isCurrent: { self.current }, credit: { try await self.save($0) },
              onEarned: { self.wins += 1; earn() }, onEnd: { self.ends += 1 }, driver: self, provider: self,
              automaticallyAdvance: false, nowMilliseconds: { self.now })
    }
    func practice(_ plan: GuidedPracticePlan) -> GuidedPracticeController {
        .init(plan: plan, isCurrent: { self.current }, apply: { effect in
            if case .saveVerifiedAttempt(let attempt) = effect { self.attempts.append(attempt.result.reps) }
        }, onReady: { self.launched.append($0.verifiedReps) }, driver: self, provider: self,
        automaticallyAdvance: false, nowMilliseconds: { self.now })
    }
}

@MainActor @main private struct ArcadeVoiceChecks {
    static var failures = 0, checks = 0
    static func check(_ ok: Bool, _ label: String) {
        checks += 1
        if !ok { print("FAIL", label); failures += 1 }
    }
    @discardableResult static func wait(_ label: String, _ ok: () -> Bool) async -> Bool {
        let limit = ProcessInfo.processInfo.systemUptime + 4
        while !ok(), ProcessInfo.processInfo.systemUptime < limit {
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        let passed = ok()
        check(passed, label)
        return passed
    }

    static func charge(_ f: Fixture, partial: Bool = false) async {
        let a = Input(), plan = f.round.plan!
        let g = a.practice(plan)
        let game = f.game
        g.startAfterConsent()
        var window = 0.0
        for cycle in 0..<(partial ? 1 : 2) {
            let n = a.opens
            guard await wait(game + " room measurement", { a.opened && a.opens > n }) else { await g.close(); return }
            a.emit(42)
            await wait(game + " closes before model") { !a.opened }
            let before = a.models
            a.now += 250; g.advance()
            await wait(game + " model") { a.models > before }
            a.now += 300; g.advance()
            await wait(game + " rehearsal") { a.opened }
            window = a.now
            a.emit(30)
            check(g.reps == 0 && a.launched.isEmpty, game + " no voice yet")
            if cycle == 0 && !partial {
                a.transcript = plan.content.target.word
                a.now = window + 19_999; g.advance()
                check(a.opened && g.reps == 0 && a.launched.isEmpty, game + " quiet at 19.999 seconds")
                a.now = window + 20_000; g.advance()
                await wait(game + " waits after silence") { g.presentation == .quiet && !a.opened }
                check(a.attempts.isEmpty && a.launched.isEmpty, game + " no credit from transcript or timeout")
                g.retryQuietAfterTap()
            }
        }
        if partial {
            // Delay the one voiced input until 12 s into the 20 s listening
            // window. Guard against counting a missing sample interval.
            a.now = window + 11_500; g.advance()
            a.emit(30)
            check(a.opened && g.reps == 0 && a.launched.isEmpty, game + " no credit from absent input")
        }
        let count = partial ? 1 : plan.requiredReps
        for i in 1...count {
            a.say(plan.content.target.word)
            check(g.reps == i && a.launched.isEmpty, game + " voiced try \(i) of \(count), got \(g.reps)")
        }
        if partial {
            a.now = window + 19_999; g.advance()
            check(a.opened && g.reps == 1 && a.launched.isEmpty, game + " partial still listening at 19.999 seconds")
            a.now = window + 20_000
        } else { a.now += 500 }
        g.advance()
        await wait(game + " closes after practice") { !a.opened }
        a.now += 250; g.advance()
        await wait(game + " settles practice") { !a.launched.isEmpty || (partial && g.presentation == .quiet) }
        check(a.attempts == [count] && (a.launched == [count] || (partial && a.launched.isEmpty)),
              game + " saves only detected practice attempts")
        if partial {
            print("OBSERVED", game, "requested", plan.requiredReps, "one input at 12s, timeout at 20s, launched with", a.launched)
        }
        await g.close()
    }

    static func checkpoints(_ f: Fixture) async {
        var run = NativeArcadeRun(stageCount: f.game == "tiles" ? 4 : 3)
        let a = Input()
        for n in 0...2 {
            let board = NativeArcadeRun.Board(stage: max(0, n - 1))
            let advanced = n == 0 ? run.loseLife(board) : run.finishBoard(board)
            guard !advanced, case .checkpoint(let card) = run.phase else { check(false, f.game + " missing checkpoint"); return }
            let selection = f.cards[card.number]
            let tag = f.game + " card \(n)"
            check(card.number == n && selection.gameID == f.game && selection.sound == f.round.sound, tag + " charged sound")
            let gate = a.card(selection) { run.earn(card) }
            gate.startAfterConsent()
            guard await wait(tag + " opens", { gate.phase == .listening }) else { await gate.close(); return }
            a.emit(35)
            check(gate.listeningReady && a.wins == n && a.credits.count == n, tag + " no voice, no move")
            if n == 0 {
                a.now += 20_000; gate.advance()
                check(gate.phase == .listening && run.phase == .checkpoint(card), tag + " silence cannot revive")
                gate.setForeground(false)
                await wait(tag + " pauses") { !a.opened }
                gate.setForeground(true)
                check(!a.opened && gate.phase == .paused, tag + " no automatic reopen")
                gate.startAfterConsent()
                await wait(tag + " resumes") { gate.phase == .listening }
                a.emit(32)
                a.say("taco")
                await wait(tag + " rejects unrelated speech") { gate.phase == .listening && a.opens == 3 }
                check(a.credits.isEmpty && a.wins == 0, tag + " no credit for wrong word")
                a.emit(34)
            }
            let expected = gate.ask.text
            check(expected == selection.desired.text, tag + " matching prompt")
            a.say(expected)
            await wait(tag + " earns one move") { gate.phase == .earned }
            check(!a.opened && a.wins == n + 1 && a.credits.count == n + 1, tag + " saved once")
            check(a.credits.last?.gameID == f.game && a.credits.last?.word == expected, tag + " saved target")
            check(run.phase == .board(.init(stage: n)) && run.restoredLives == 1, tag + " right board after credit")
            await gate.close()
        }
        if f.game == "tiles" { check(!run.finishBoard(.init(stage: 2)), "Piano finale starts after song 3") }
        check(run.finishBoard(.init(stage: run.stageCount - 1)), f.game + " wins once")
        print("CHECK", f.game, "opening", f.round.requiredReps, "life + two gates", a.credits.map(\.word))
    }

    static func power(_ f: Fixture) async {
        let a = Input()
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: { try await a.save($0) },
            driver: a, provider: a, automaticallyTimeOut: false, nowMilliseconds: { a.now },
            wait: { _ in try Task.checkCancellation() })
        power.install(f.cards[0])
        for _ in 0..<6 { power.poll(playing: true); a.now += 1000 }
        check(power.phase == .idle, f.game + " early automatic power")
        power.poll(playing: true)
        await wait(f.game + " automatic power") { power.phase == .listening }
        check(!power.willPlayGameAudio(duration: 0.5), f.game + " audio properly gated")
        a.emit(31)
        a.now += 8_001; power.poll(playing: true)
        await wait(f.game + " quiet power closes") { power.phase == .idle && !a.opened }
        check(power.powerRemaining == 0 && a.credits.isEmpty, f.game + " no silent power")
        for text in ["taco", f.cards[0].bare.text] {
            power.tap()
            await wait(f.game + " tap-to-ask") { power.phase == .listening }
            a.emit(31)
            a.say(text)
            await wait(f.game + " settles") { power.phase == .idle && !a.opened }
            let expected = text == "taco" ? 0 : 1
            check(a.credits.count == expected && power.powerRevision == expected, f.game + " power result for " + text)
        }
        check(power.speedFactor == 0.55 && power.powerRemaining == (f.game == "slice" ? 10_000 : 8_000),
              f.game + " power duration")
        for _ in 0..<11 { a.now += 1000; power.poll(playing: true) }
        check(power.speedFactor == 1 && a.credits.count == 1, f.game + " returns to full speed")
        await power.interrupt()
    }

    static func recovery(_ f: Fixture) async {
        let a = Input()
        let gate = a.card(f.cards[0])
        gate.startAfterConsent()
        await wait("new life card starts") { gate.phase == .listening }
        a.hold = true; a.emit(32); a.say(gate.ask.text)
        await wait("save in flight") { a.receiptWait != nil }
        gate.pause()
        gate.startAfterConsent()
        try? await Task.sleep(nanoseconds: 50_000_000)
        let callback = a.receiptWait
        a.receiptWait = nil; callback?.resume()
        await wait("new life after a save interruption") { gate.phase == .earned }
        check(a.wins == 1 && a.saves == 1 && a.opens == 1, "Interrupted save reopened mic or wrote twice, wins=\(a.wins), saves=\(a.saves), opens=\(a.opens)")
        await gate.close()
        let b = Input()
        b.granted = false
        let denied = b.card(f.cards[0])
        denied.startAfterConsent()
        await wait("denial ends safely") { b.ends == 1 }
        check(b.credits.isEmpty && !b.opened && b.opens == 0 && b.wins == 0, "Denied input must not revive")
        await denied.close()
        let c = Input()
        c.missingModel = true
        let fallback = c.card(f.cards[1])
        fallback.startAfterConsent()
        await wait("missing model falls back") { fallback.phase == .listening }
        check(fallback.ask == f.cards[1].bare && c.credits.isEmpty, "Missing model grants nothing")
        await fallback.close()
    }

    static func main() async throws {
        setbuf(stdout, nil)
        let fixtures = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        check(fixtures.count == 6, "All six games")
        let tasks = fixtures.map { f in
            Task { @MainActor in
                await charge(f)
                await charge(f, partial: true)
                await checkpoints(f)
                await power(f)
            }
        }
        for task in tasks { await task.value }
        await recovery(fixtures[0])
        print("\(checks) checks, \(failures) failures")
        if failures != 0 { exit(1) }
    }
}
