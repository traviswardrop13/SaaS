// Compiled by arcade-voice-checks.py with the app's actual signal analyser.
import Foundation
@testable import SonaSpeechCore

private struct Fixture: Decodable {
    let game: String
    let round: NativePracticeSelection
    let cards: [NativeArcadeCheckpointSelection]
    let hiss: NativeArcadeCheckpointSelection
    let quick: NativeArcadeCheckpointSelection
}

@MainActor private final class Input: PracticeAudioDriver, GuidedPracticePromptProviding,
    NativeArcadeCheckpointPromptProviding {
    var granted = true, opened = false, current = true, recognition = true, missingModel = false
    var transcript = "", now = 0.0, opens = 0, models = 0, wins = 0, ends = 0
    var saves = 0, hold = false, receiptWait: CheckedContinuation<Void, Never>?
    var attempts = [Int](), credits = [GameSayingCredit](), launched = [Int]()
    var frameHandler: (@MainActor (PracticeAcousticFrame) -> Void)?
    var sampleRate = 48_000.0, stream = PracticePCMWindowStream()
    var shapeMagnitudes = [Double](repeating: 0, count: 256)

    var interruption: (@MainActor () -> Void)?
    var checked = 0, recognitionStarts = 0
    var holdCheck = false, checkWait: CheckedContinuation<Void, Never>?
    func setInterruptionHandler(_ handler: (@MainActor () -> Void)?) { interruption = handler }
    func requestPermissions() async -> Bool { granted }
    var spoken = [String]()
    var holdCue = false, cueWait: CheckedContinuation<Void, Never>?
    func playPrompt(_ prompt: PracticePrompt) async throws {
        precondition(!opened)
        await play(prompt)
    }
    func playOverMicrophone(_ prompt: PracticePrompt) async throws {
        precondition(opened)
        await play(prompt)
    }
    private func play(_ prompt: PracticePrompt) async {
        models += 1; spoken.append(prompt.text)
        if holdCue {
            precondition(prompt.volume > 0 && (!prompt.text.isEmpty || prompt.encodedAudio == PianoSound.boostChime))
            await withCheckedContinuation { cueWait = $0 }
        }
    }
    func stopPlayback() { cueWait?.resume(); cueWait = nil }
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
    func startRecognition(words: [String], maxMilliseconds: Double) async -> Bool {
        recognitionStarts += 1
        return recognition
    }
    func finishRecognition() async -> PracticeRecognitionResult {
        checked += 1
        if holdCheck {
            holdCheck = false
            await withCheckedContinuation { checkWait = $0 }
        }
        defer { transcript = "" }
        return recognition ? .onDevice(transcript) : .unavailable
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
    static let signal: [Float] = (0..<3200).map { index in
        let phase: Double = 2 * Double.pi * 187.5 * Double(index) / 48_000
        var total = 0.0
        for harmonic in 1...24 { total += 0.12 / Double(harmonic) * sin(Double(harmonic) * phase) }
        return Float(total)
    }
    static func tones(_ parts: [(Double, Double)]) -> [Float] {
        (0..<800).map { index in
            let phase: Double = 2 * Double.pi * Double(index) / 48_000
            var total = 0.0
            for (gain, hertz) in parts { total += gain * sin(hertz * phase) }
            return Float(total)
        }
    }
    // A low, three-harmonic tone rather than the 24-harmonic voice fixture.
    // The latter has energy above 3.5 kHz and can validly pass both families.
    static let lowTone = tones([(0.1, 180), (0.05, 360), (0.03, 540)])
    static let hiss = tones([(0.09, 4200), (0.08, 5760), (0.05, 7680)])
    func emit(_ count: Int, voice: Bool = false, extra: [Float]? = nil) {
        for i in 0..<count {
            let k = (i % 4) * 800
            let data = voice ? Array(Self.signal[k..<(k + 800)]) : (extra ?? [Float](repeating: 0, count: 800))
            stream.append(data, sampleRate: sampleRate, startedAtMilliseconds: now)
            now += 1000.0 / 60
            for slice in stream.drain(windowSize: 1024) { analyse(slice) }
        }
    }
    // Feed the game's own 24 kHz WAV through the production 48 kHz analyser.
    func piano(_ pitch: Int, withVoice: Bool = false, overlapping: Int? = nil) {
        let wav = [UInt8](PianoSound.wave(pitch).dropFirst(44))
        let second = overlapping.map { [UInt8](PianoSound.wave($0).dropFirst(44)) } ?? []
        let count = wav.count / 2
        for offset in stride(from: 0, to: count * 2, by: 800) {
            var data: [Float] = []
            for n in offset..<(offset+800) {
                let j = n / 2
                let sample = j < count ? Int16(bitPattern: UInt16(wav[j*2]) | (UInt16(wav[j*2+1]) << 8)) : 0
                let speech: Float = withVoice && n < 12_800 ? Self.signal[n % 3200] : 0
                let other: Float = j * 2 + 1 < second.count ?
                    Float(Int16(bitPattern: UInt16(second[j*2]) | (UInt16(second[j*2+1]) << 8))) / 32_768 : 0
                data.append(Float(sample) / 32_768 + speech + other)
            }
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
    var readyWrites = 0
    func practice(_ plan: GuidedPracticePlan, game: String) -> GuidedPracticeController {
        .init(plan: plan, arcadeGameID: game, isCurrent: { self.current }, apply: { effect in
            if case .saveVerifiedAttempt(let attempt) = effect { self.attempts.append(attempt.result.reps) }
            if case .readyForGame = effect { self.readyWrites += 1 }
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
        let game = f.game
        let g = a.practice(plan, game: game)
        check(!plan.gameTitle.isEmpty && plan.gameTitle != "Game" && g.requiredReps == 5, game + " has its own five-rep opening")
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
        if partial {
            // One at 12s then a timeout. Reopen only for the missing four.
            // A second timeout after three more leaves just one, even across
            // interruption, replay, stale callbacks and silence.
            for banked in [1, 4] {
                guard await wait(game + " remaining attempt", { a.opened && !a.attempts.isEmpty }) else {
                    await g.close()
                    return
                }
                check(g.reps == banked && g.requiredReps == 5 && a.launched.isEmpty, game + " partial never launches")
                a.emit(42)
                await wait(game + " closes before reminder") { !a.opened }
                let before = a.models
                a.now += 250; g.advance()
                await wait(game + " remaining reminder") { a.models > before }
                a.now += 300; g.advance()
                await wait(game + " listens again") { a.opened }
                window = a.now
                a.emit(30)
                if banked == 4 {
                    let stale = a.frameHandler
                    g.setForeground(false)
                    await wait(game + " paused with four") { !a.opened && g.presentation == .paused }
                    g.setForeground(true)
                    check(!a.opened && g.reps == 4 && a.launched.isEmpty, game + " must explicitly resume")
                    g.resumeAfterTap()
                    a.now += 350; g.advance()
                    await wait(game + " resumes after tap") { a.opened }
                    a.emit(30)
                    let current = a.frameHandler
                    a.frameHandler = stale
                    a.say(plan.content.target.word)
                    a.frameHandler = current
                    check(g.reps == 4 && a.launched.isEmpty, game + " old microphone frames are ignored")
                    g.replay(slow: false)
                    await wait(game + " closes for replay") { !a.opened }
                    let models = a.models
                    a.now += 250; g.advance()
                    await wait(game + " one remaining model") { a.models > models }
                    a.now += 300; g.advance()
                    await wait(game + " ready after replay") { a.opened }
                    a.emit(30)
                    check(g.reps == 4 && a.launched.isEmpty, game + " replay preserves four")
                }
                for _ in 0..<(banked == 1 ? 3 : 1) { a.say(plan.content.target.word) }
                a.now = banked == 1 ? window + 20_000 : a.now + 500
                g.advance()
                await wait(game + " closes partial") { !a.opened }
                a.now += 250; g.advance()
            }
        }
        if partial {
            await wait(game + " fifth light") { g.presentation == .launching && a.readyWrites == 1 }
            check(g.reps == 5 && !a.opened && a.launched.isEmpty, game + " finished charging before transition")
            g.pause()
            await Task.yield()
            check(a.launched.isEmpty && g.presentation == .paused, game + " pause can interrupt the launch animation")
            g.resumeAfterTap()
        }
        await wait(game + " settles practice") { !a.launched.isEmpty }
        g.advance()
        check(a.attempts == (partial ? [1, 3, 1] : [5]) && a.readyWrites == 1 && a.launched == [5] && !a.opened,
              game + " saves actual reps only, then launches once with exactly five")
        await g.close()
    }

    static func power(_ f: Fixture) async {
        let a = Input()
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: { event in
            check(a.opened && NativePracticeOccurrenceScope.current != nil, f.game + " one live capture with occurrence")
            a.credits.append(event)
            return a.credits.count == 1
        }, driver: a, nowMilliseconds: { a.now })
        let target = f.cards[0].bare.text
        power.install(f.cards[0])
        check(!a.opened && power.title == target, f.game + " charge target, mic waits for play")
        power.poll(playing: true)
        guard await wait(f.game + " listens immediately", { power.phase == .listening }) else { return }
        check(a.opened && a.models == 0, f.game + " no mid-game prompt")
        a.emit(41)
        a.transcript = target
        a.now += 20_000
        a.emit(38)
        power.poll(playing: true)
        try? await Task.sleep(nanoseconds: 10_000_000)
        check(a.credits.isEmpty && a.opens == 1, f.game + " no timer or transcript-only credit")
        a.emit(45, extra: Input.lowTone.map { $0 * 0.25 })
        a.emit(40)
        await Task.yield()
        check(a.checked == 0 && a.credits.isEmpty, f.game + " quiet background hum never earns a boost")
        check(power.willPlayGameAudio(duration: 0.55), f.game + " audible during live listening")
        if f.game == "tiles" {
            for pitch in PianoSound.notes.indices {
                _ = power.willPlayGameAudio(duration: PianoSound.duration(pitch))
                a.piano(pitch)
                a.emit(12)
                await Task.yield()
            }
        } else {
            a.emit(30, voice: true)
        }
        a.emit(50)
        try? await Task.sleep(nanoseconds: 10_000_000)
        check(a.credits.isEmpty && a.checked == 0, f.game + " no speaker-only credit")
        if f.game == "dino" {
            // Two brief noises on opposite sides of a roar are not one saying.
            a.emit(4, voice: true)
            _ = power.willPlayGameAudio(duration: 0.08)
            a.emit(12, voice: true)
            a.emit(4, voice: true)
            a.emit(50)
            try? await Task.sleep(nanoseconds: 10_000_000)
            check(a.credits.isEmpty && a.checked == 0, "no joining clicks across a speaker mask")
        }
        a.say("taco")
        await wait(f.game + " recognition checked") { a.checked == 1 }
        check(a.credits.isEmpty, f.game + " wrong word veto")
        if f.game == "tiles" {
            _ = power.willPlayGameAudio(duration: 0.55)
            a.transcript = target
            a.piano(4, withVoice: true)
            a.emit(32)
        } else { a.say(target) }
        await wait(f.game + " live credit") { a.credits.count == 1 && power.phase == .listening }
        await wait(f.game + " powered-up cue") { a.models == 1 }
        // The chime's tail runs on the real clock.
        try? await Task.sleep(nanoseconds: 200_000_000)
        check(a.models == 1 && a.opens == 1 && a.opened, f.game + " one powered-up cue, and the mic never closes for it")
        a.transcript = target
        a.emit(53, voice: true)
        await wait(f.game + " following rep during boost") { a.credits.count == 2 }
        a.emit(85, voice: true)
        a.now += 1_000
        a.emit(55, voice: true)
        try? await Task.sleep(nanoseconds: 10_000_000)
        check(a.credits.count == 2, f.game + " sustained sound and starved frames cannot rearm")
        a.emit(28)
        a.say(target)
        await wait(f.game + " released and rearmed") { a.credits.count == 3 }
        check(a.credits.map(\.sequence) == [1,2,3] && Set(a.credits.map(\.gateID)).count == 1 &&
              a.credits.allSatisfy { $0.gameID == f.game && $0.word == target && $0.sound == f.round.sound },
              f.game + " unique captured sayings")
        let stale = a.frameHandler
        a.interruption?()
        power.poll(playing: true)
        await wait(f.game + " interruption closes") { !a.opened && power.phase == .interrupted }
        check(a.opens == 1 && a.models == 1, f.game + " waits for explicit resume, no extra cues during boost")
        power.poll(playing: false)
        power.poll(playing: true)
        await wait(f.game + " resume") { a.opens == 2 && power.phase == .listening }
        let fresh = a.frameHandler
        a.frameHandler = stale
        a.emit(34)
        a.say(target)
        a.frameHandler = fresh
        a.current = false
        a.emit(34)
        a.say(target)
        await power.interrupt()
        check(a.credits.count == 3 && !a.opened, f.game + " no stale or sibling credit")
        a.current = true
        a.granted = false
        power.poll(playing: true)
        await wait(f.game + " mic denied") { power.phase == .unavailable }
        check(a.credits.count == 3 && !a.opened, f.game + " no denial credit")
        a.granted = true
        a.recognition = false
        power.retry()
        await wait(f.game + " mic recovered") { power.phase == .listening }
        a.emit(45)
        // With no word check on this phone, the sound has to be held.
        a.emit(40, voice: true); a.emit(28)
        await wait(f.game + " acoustic fallback") { a.credits.count == 4 }
        await power.interrupt()
        check(!a.opened && a.opens == 3 && a.credits.last?.gateID != a.credits.first?.gateID,
              f.game + " fresh owner after re-entry")
        print("CHECK", f.game, "live target", target, "held sound, veto, bleed, interruption, recovery")
    }

    static func continuousListening(_ f: Fixture) async {
        let a = Input()
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: { a.credits.append($0); return false },
            driver: a, nowMilliseconds: { a.now })
        power.poll(playing: true)
        power.install(f.hiss)
        power.install(f.cards[0])
        guard await wait("start before target loads", { power.phase == .listening }) else { return }
        check(power.title == f.hiss.bare.text && f.hiss.family == "hiss", "first target stays fixed")
        a.emit(42)
        // Three minutes elapse, spanning twelve on-device recognition budgets.
        for interval in 1...15 {
            a.now += 12_000
            a.emit(12)
            await wait("refresh local recognition without mic reopen") { a.recognitionStarts == interval + 1 }
        }
        check(a.opens == 1 && a.credits.isEmpty, "no silence credit in a three-minute run")
        a.emit(40)
        a.transcript = f.hiss.bare.text
        a.emit(18, extra: Input.lowTone)
        a.emit(40)
        await Task.yield()
        check(a.credits.isEmpty && a.checked == 0, "recognition alone cannot override a wrong sound family")
        a.emit(18, extra: Input.hiss)
        a.emit(40)
        await wait("hiss after three minutes") { a.credits.count == 1 }
        check(a.credits.first?.sound == "S" && a.opens == 1, "S sound credits against S")
        a.holdCheck = true
        a.emit(16, extra: Input.hiss)
        a.emit(40)
        guard await wait("checking paused", { a.checkWait != nil }) else { return }
        power.cancel()
        power.poll(playing: true)
        a.checkWait?.resume()
        a.checkWait = nil
        await wait("serialized close and reopen") { power.phase == .listening && a.opens == 2 }
        check(a.credits.count == 1, "a late recognition result cannot earn a boost")
        await power.interrupt()
    }

    /// The bug families met in 1.0.19: an ordinary voice charged a game up and
    /// then could not slow it down, and any other word nearby spoiled a good try.
    static func ordinaryVoice(_ f: Fixture) async {
        let a = Input()
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: { a.credits.append($0); return false },
            driver: a, nowMilliseconds: { a.now })
        power.install(f.cards[0])
        power.poll(playing: true)
        guard await wait("ordinary voice opens", { power.phase == .listening }) else { return }
        a.emit(45)
        let energy: Double = Input.signal.reduce(0.0) { sum, sample in sum + Double(sample) * Double(sample) }
        let level: Double = 0.042 / sqrt(energy / Double(Input.signal.count))
        for (n, heard) in ["", "Go", "Well", "Your turn"].enumerated() {
            a.transcript = heard
            for i in 0..<45 {
                let k = (i % 4) * 800
                a.emit(1, extra: Input.signal[k..<(k + 800)].map { Float(Double($0) * level) })
            }
            a.emit(40)
            await wait("a held \(f.cards[0].bare.text) at speaking volume while Apple writes '\(heard)'") { a.credits.count == n + 1 }
        }
        check(a.checked == 0, "a held sound never waits for the word check")
        // The moving games' sounds give way to the child.
        a.emit(60)
        check(power.mayPlayCue(duration: 0.24), "a crash is heard in the quiet")
        var ran = 0
        while ran < 30, power.mayPlayCue(duration: 0.15) { a.emit(6); ran += 1 }
        check(ran < 10, "a long run of sounds must end so the child can be heard, ran \(ran)")
        a.emit(60)
        for i in 0..<6 {
            let k = (i % 4) * 800
            a.emit(1, extra: Input.signal[k..<(k + 800)].map { Float(Double($0) * level) })
        }
        check(power.hearing && !power.mayPlayCue(duration: 0.24), "nothing plays over a child's voice")
        await power.interrupt()
    }

    /// "Not sure" used to be a yes: a quick noise slowed the game for "rrrr".
    static func shortNoise(_ f: Fixture) async {
        for apple in [true, false] {
            let a = Input()
            a.recognition = apple
            let power = NativeArcadePowerController(isCurrent: { true }, credit: { a.credits.append($0); return false },
                driver: a, nowMilliseconds: { a.now })
            power.install(f.cards[0])
            power.poll(playing: true)
            guard await wait("short noise opens", { power.phase == .listening }) else { return }
            a.emit(45)
            for _ in 0..<3 {
                a.transcript = ""
                a.emit(9, voice: true); a.emit(60)
                await wait("a quick noise is asked for again, Apple \(apple)") { power.askAgain }
                a.emit(60)
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            check(a.credits.isEmpty, "a quick noise never counts as \(f.cards[0].bare.text), Apple \(apple)")
            // Starts wobbly, then settles: it has until the sound ends.
            for i in 0..<48 { a.emit(1, voice: (i / 4).isMultiple(of: 2), extra: Input.lowTone) }
            a.emit(40, voice: true); a.emit(50)
            await wait("a wobbly start still counts once it is held, Apple \(apple)") { a.credits.count == 1 }
            if apple {
                a.transcript = f.cards[0].bare.text
                a.emit(9, voice: true); a.emit(60)
                await wait("a quick good try Apple heard still counts") { a.credits.count == 2 }
            }
            await power.interrupt()
        }
    }

    /// A "k" is over in a moment, so its games leave the microphone longer gaps.
    static func quickSound(_ selection: NativeArcadeCheckpointSelection) async {
        let a = Input()
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: { _ in false },
            driver: a, nowMilliseconds: { a.now })
        power.install(selection)
        power.poll(playing: true)
        guard await wait("quick sound opens", { power.phase == .listening }) else { return }
        a.emit(60)
        check(power.mayPlayCue(duration: 0.20), "a star may still ding")
        a.emit(60)
        check(!power.mayPlayCue(duration: 0.20), "a second after a ding is too soon for a quick sound")
        a.emit(60)
        check(power.mayPlayCue(duration: 0.20), "and then a star may ding again")
        await power.interrupt()
    }

    static func boostAudio(_ selection: NativeArcadeCheckpointSelection) async {
        let a = Input()
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: {
            a.credits.append($0)
            return true
        }, driver: a, nowMilliseconds: { a.now })
        power.install(selection)
        power.poll(playing: true)
        guard await wait("open before cue", { power.phase == .listening }) else { return }
        a.emit(45)
        a.holdCue = true
        a.say(selection.bare.text)
        guard await wait("boost credited", { a.credits.count == 1 }) else { return }
        if selection.volume == 0 {
            check(a.opened && a.opens == 1 && a.models == 0 && power.phase == .listening,
                  "muted play never interrupts the listener for a cue")
        } else {
            guard await wait("speaker owns the session", { a.cueWait != nil }) else { return }
            check(a.opened && a.opens == 1 && power.phase == .listening, "the cue plays without closing the mic")
            a.emit(16, voice: true); a.emit(40)
            check(a.credits.count == 1 && !power.hearing, "nothing counts while our own cue is playing")
        }
        await power.interrupt()
        check(a.cueWait == nil && !a.opened && a.opens == 1 && a.credits.count == 1,
              "exit during cue stops playback without reopening or granting a second credit")
    }

    static func overlappingMusic(_ f: Fixture) async {
        let a = Input()
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: { a.credits.append($0); return false },
            driver: a, nowMilliseconds: { a.now })
        power.install(f.cards[0])
        power.poll(playing: true)
        guard await wait("chord test opens", { power.phase == .listening }) else { return }
        a.emit(40)
        for (lead, other) in [(0,5), (2,3), (1,6)] {
            _ = power.willPlayGameAudio(duration: 0.55)
            _ = power.willPlayGameAudio(duration: 0.55)
            a.piano(lead, overlapping: other)
            a.emit(40)
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        check(a.credits.isEmpty && a.checked == 0, "two simultaneous notes never award a voice boost")
        await power.interrupt()
    }

    /// "It's getting faster! Say rrrr to slow it down!"
    static func speedUp(_ f: Fixture) async {
        let a = Input(), target = f.cards[0]
        let power = NativeArcadePowerController(isCurrent: { a.current }, credit: { a.credits.append($0); return false },
            driver: a, speedUpLine: { s in ["one", s.bare.text, "three"].map { .init(text: $0, encodedAudio: Data([1])) } },
            nowMilliseconds: { a.now })
        power.install(target)
        check(!power.saySpeedUp(), "Echo never talks before the mic is listening")
        power.poll(playing: true)
        guard await wait("speed-up test opens", { power.phase == .listening }) else { return }
        a.emit(40)
        check(!power.saySpeedUp() && !power.talking && a.opened, "a line that is not here yet costs no listening")
        try? await Task.sleep(nanoseconds: 20_000_000)
        a.emit(3, voice: true)
        check(power.hearing && !power.saySpeedUp() && a.opened, "Echo never talks over the child")
        a.emit(40, voice: true); a.emit(40)
        guard await wait("the child's try still counts", { a.credits.count == 1 && power.phase == .listening }) else { return }
        a.emit(20)
        a.holdCue = true
        check(power.saySpeedUp() && power.talking && !power.saySpeedUp(), "one line at a time")
        check(!power.willPlayGameAudio(duration: 0.3) && !power.mayPlayCue(duration: 0.1),
              "game sounds wait for Echo")
        guard await wait("Echo owns the session", { a.cueWait != nil }) else { return }
        check(a.opened && a.opens == 1 && power.phase == .listening, "the mic stays open while Echo talks")
        a.emit(60, voice: true); a.emit(40)
        check(!power.hearing && a.credits.count == 1 && a.checked <= 1, "but what it hears is Echo, so it is thrown away")
        a.holdCue = false
        a.stopPlayback()
        guard await wait("the mic opens again", { power.phase == .listening && !power.talking }) else { return }
        check(a.spoken == ["one", target.bare.text, "three"] && a.opened, "all three parts in order, \(a.spoken)")
        check(a.credits.count == 1, "Echo's voice is never a try")
        a.emit(40); a.say(target.bare.text)
        await wait("the child is heard right after") { a.credits.count == 2 }
        a.emit(40)
        a.holdCue = true
        check(power.saySpeedUp(), "ready for another")
        guard await wait("talking again", { a.cueWait != nil }) else { return }
        await power.interrupt()
        check(!a.opened && !power.talking && power.phase == .idle, "leaving mid-line stops Echo and keeps the mic closed")
        a.holdCue = false
        power.poll(playing: true)
        guard await wait("a new session listens", { power.phase == .listening }) else { return }
        a.emit(40); a.say(target.bare.text)
        await wait("and hears the child") { a.credits.count == 3 }
        await power.interrupt()

        let b = Input()
        let quiet = NativeArcadePowerController(isCurrent: { true }, credit: { _ in false }, driver: b,
            speedUpLine: { _ in [] }, nowMilliseconds: { b.now })
        quiet.install(target); quiet.poll(playing: true)
        guard await wait("no line test opens", { quiet.phase == .listening }) else { return }
        for _ in 0..<5 { b.emit(20); check(!quiet.saySpeedUp(), "no voice, no line"); await Task.yield() }
        check(b.opened && b.opens == 1 && b.models == 0, "a missing voice never takes the mic away")
        await quiet.interrupt()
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
                await power(f)
            }
        }
        for task in tasks { await task.value }
        await recovery(fixtures[0])
        await continuousListening(fixtures[0])
        await ordinaryVoice(fixtures[0])
        await shortNoise(fixtures[0])
        await overlappingMusic(fixtures.first { $0.game == "tiles" }!)
        await boostAudio(fixtures[0].cards[0])
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let raw = try JSONSerialization.jsonObject(with: data) as! [[String: Any]]
        var silent = (raw[0]["cards"] as! [[String: Any]])[0]
        silent["volume"] = 0
        let muted = try JSONDecoder().decode(NativeArcadeCheckpointSelection.self,
            from: JSONSerialization.data(withJSONObject: silent))
        await boostAudio(muted)
        await quickSound(fixtures[0].quick)
        for f in fixtures where f.game != "dino" { await speedUp(f) }
        print("\(checks) checks, \(failures) failures")
        if failures != 0 { exit(1) }
    }
}
