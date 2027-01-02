import Combine
import Foundation
import SonaSpeechCore

/// The arcade has one foreground microphone session. The board owns time,
/// hearts and boosts. The ear only reports distinct accepted practice events.
@MainActor final class NativeArcadePowerController: ObservableObject {
    enum Phase { case idle, starting, listening, unavailable, interrupted }
    @Published private(set) var phase = Phase.idle
    @Published private(set) var title = ""
    /// The mic can hear a voice right now, so our own sounds give way to it.
    @Published private(set) var hearing = false
    /// Heard a clear different word. The banner asks again; nothing is taken away.
    @Published private(set) var askAgain = false
    /// Echo is saying the game got faster. Nothing heard counts, and the board
    /// is silent.
    @Published private(set) var talking = false

    private static let voice = NativeArcadeCheckpointAudio()
    private let speedUpLine: (NativeArcadeCheckpointSelection) async -> [PracticePrompt]
    private var speedUp: [PracticePrompt] = []
    private var fetching: Task<Void, Never>?
    private var fetchAgainAt = -Double.infinity

    private let isCurrent: () -> Bool
    // True only on transition into a newly earned boost. Repeated practice
    // during that boost refreshes its duration with no extra audio break.
    private let credit: (GameSayingCredit) async throws -> Bool
    private let driver: PracticeAudioDriver
    private let now: () -> Double
    private let occurrenceNow: () -> NativePracticeOccurrence
    private var selection: NativeArcadeCheckpointSelection?
    private var playing = false
    private var capture: UUID?
    private var inputGeneration = 0
    private var sequence = 0
    private var opening: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private var recognizing: Task<Void, Never>?
    private var recognitionStarted = false
    private var refreshAt = Double.infinity
    private var detector = ArcadeCheckpointDetector(family: "any", requiresWord: false, timing: .livePower)
    private var previousFrame: Double?
    private var quietSince: Double?
    private var armed = false
    private var held = HeldSoundMeter()
    /// A voice was heard but not yet held. The rest of it may still settle.
    private var unproven = false
    private var askAgainUntil = -Double.infinity
    private var speakerUntil = -Double.infinity
    /// Everything heard up to here is thrown away: it is our own voice or chime.
    private var deafUntil = -Double.infinity
    private var overlapUntil = -Double.infinity
    private var cueRunStart = -Double.infinity

    init(isCurrent: @escaping () -> Bool, credit: @escaping (GameSayingCredit) async throws -> Bool,
         driver: PracticeAudioDriver? = nil,
         speedUpLine: ((NativeArcadeCheckpointSelection) async -> [PracticePrompt])? = nil,
         nowMilliseconds: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime * 1_000 },
         occurrenceNow: @escaping () -> NativePracticeOccurrence = { .capture() }) {
        self.isCurrent = isCurrent
        self.credit = credit
        self.speedUpLine = speedUpLine ?? { await Self.speedUpPrompts($0) }
        self.now = nowMilliseconds
        self.occurrenceNow = occurrenceNow
        #if os(iOS)
        self.driver = driver ?? ApplePracticeAudioDriver()
        #else
        precondition(driver != nil, "A test driver is required outside iOS")
        self.driver = driver!
        #endif
    }

    func install(_ selection: NativeArcadeCheckpointSelection) {
        guard self.selection == nil, selection.isSupported, isCurrent() else { return }
        self.selection = selection
        title = selection.bare.text
        if playing { poll(playing: true) }
    }

    func poll(playing: Bool) {
        guard playing, isCurrent() else { cancel(); return }
        self.playing = true
        guard let selection, phase == .idle, capture == nil else { return }
        let id = UUID()
        capture = id
        phase = .starting
        let pendingClose = closing
        opening = Task { [weak self] in
            await pendingClose?.value
            guard let self, self.current(id) else { return }
            self.closing = nil
            self.driver.setInterruptionHandler { [weak self] in self?.interrupted(id) }
            let allowed = await self.driver.requestPermissions()
            guard self.current(id) else { return }
            guard allowed else { self.stop(.unavailable); return }
            self.detector = .init(family: selection.family, requiresWord: false, timing: .livePower)
            self.armed = false
            self.previousFrame = nil
            self.quietSince = nil
            await self.startInput(id)
            if self.current(id) { self.opening = nil }
        }
    }

    private func startInput(_ id: UUID) async {
        guard current(id) else { return }
        inputGeneration += 1
        let generation = inputGeneration
        do {
            try await driver.openMicrophone(
                onFrame: { [weak self] frame in
                    guard let self, self.inputGeneration == generation else { return }
                    self.receive(frame, from: id)
                },
                onInterruption: { [weak self] in
                    guard let self, self.inputGeneration == generation else { return }
                    self.interrupted(id)
                })
        } catch {
            if current(id) { stop(.unavailable) }
            return
        }
        guard current(id) else { return }
        await openRecognition(id)
        if current(id) { phase = .listening }
    }

    /// Echo's words around Rachel's own recording of the sound, because a
    /// computer voice bends a bare "rrrr". All three parts or nothing.
    private static func speedUpPrompts(_ selection: NativeArcadeCheckpointSelection) async -> [PracticePrompt] {
        guard let take = voice.bareTake(selection: selection),
              let first = await voice.lead("It's getting faster! Say", selection: selection),
              let last = await voice.lead("to slow it down!", selection: selection) else { return [] }
        return [first, take, last]
    }

    /// Fetch the line before it is needed. A slow voice service never holds the game.
    func prepareSpeedUp() {
        guard speedUp.isEmpty, fetching == nil, now() >= fetchAgainAt,
              let selection, selection.voiceOn, selection.volume > 0 else { return }
        fetchAgainAt = now() + 10_000
        fetching = Task { [weak self] in
            guard let line = await self?.speedUpLine(selection), let self else { return }
            self.speedUp = line
            self.fetching = nil
        }
    }

    /// "It's getting faster! Say rrrr to slow it down!" False when it is not
    /// the moment: the child is talking or a try is still being checked.
    /// Everything heard while Echo talks is thrown away, so his voice can never
    /// count as the child's.
    func saySpeedUp() -> Bool {
        guard phase == .listening, let id = capture, current(id), !hearing, recognizing == nil,
              !detector.hasBurst, let selection else { return false }
        guard !speedUp.isEmpty else { prepareSpeedUp(); return false }
        let line = speedUp
        talking = true
        recognizing = Task { [weak self] in
            guard let self, self.current(id) else { return }
            await self.play(line, tail: min(250, selection.voiceTailMilliseconds), for: id)
            guard self.current(id) else { return }
            self.talking = false
            self.recognizing = nil
        }
        return true
    }

    /// Games are much quieter than Echo and Rachel's voice, which play in full.
    static let gameShare: Float = 0.3

    private func playCue(_ id: UUID, volume: Float) async {
        // The chime is 0.14 seconds. A long tail would eat the next try.
        await play([.init(text: "", encodedAudio: PianoSound.boostChime, volume: volume * Self.gameShare)], tail: 90, for: id)
    }

    private func play(_ prompts: [PracticePrompt], tail: Double = 0, for id: UUID) async {
        // Leave the microphone running. Turning it off and on again froze the
        // board for a moment each time. Instead we go deaf until our own sound
        // is over, and never treat that time as the quiet between two tries.
        deafUntil = .infinity
        if hearing { hearing = false }
        for prompt in prompts {
            guard current(id) else { return }
            try? await driver.playOverMicrophone(prompt)
        }
        guard current(id) else { return }
        deafUntil = now() + tail
        // Start the word check again: it was listening to us too.
        if tail > 0 { try? await Task.sleep(nanoseconds: UInt64(tail * 1_000_000)) }
        await openRecognition(id)
    }

    func retry() {
        guard playing, phase == .unavailable, isCurrent() else { return }
        phase = .idle
        poll(playing: true)
    }

    /// Always let the game play. The capture side filters our own sounds.
    func willPlayGameAudio(duration: TimeInterval) -> Bool {
        guard isCurrent(), !talking, let selection, selection.volume > 0 else { return false }
        if duration.isFinite && duration > 0 {
            let end = now() + duration * 1_000 + 120
            overlapUntil = max(overlapUntil, min(end, speakerUntil))
            speakerUntil = max(speakerUntil, end)
        }
        return true
    }

    /// The moving games' cues give way to the child. We cannot listen through
    /// our own sound, so nothing plays over a voice we can hear, and a run of
    /// cues ends after 0.9 seconds. A quick sound ("k", "ch") is over before a
    /// gap comes, so its games keep a longer one.
    func mayPlayCue(duration: TimeInterval) -> Bool {
        guard isCurrent(), let selection, selection.volume > 0, !hearing, !talking,
              duration.isFinite, duration > 0 else { return false }
        let time = now(), end = time + duration * 1_000 + 120
        let rest = time - speakerUntil
        let quick = !HeldSoundMeter.sounds.contains(selection.sound)
        if quick && rest >= 0 && rest < 1_500 { return false }
        if rest >= 250 { cueRunStart = time } else if end - cueRunStart > 900 { return false }
        speakerUntil = max(speakerUntil, end)
        return true
    }

    func cancel() {
        playing = false
        stop(.idle)
    }

    func interrupt() async {
        cancel()
        await closing?.value
    }

    private func interrupted(_ id: UUID) {
        guard id == capture else { return }
        stop(.interrupted)
    }

    private func current(_ id: UUID) -> Bool {
        capture == id && playing && isCurrent() && !Task.isCancelled
    }

    private func stop(_ next: Phase) {
        if phase != next { phase = next }
        if hearing { hearing = false }
        if askAgain { askAgain = false }
        if talking { talking = false }
        deafUntil = -Double.infinity
        held.reset()
        unproven = false
        guard capture != nil else { return }
        capture = nil
        driver.setInterruptionHandler(nil)
        let startup = opening, check = recognizing
        opening = nil
        recognizing = nil
        startup?.cancel()
        check?.cancel()
        driver.stopPlayback()
        recognitionStarted = false
        // Never let a delayed permission result or a closing recognition
        // request take down a subsequent session. Finish before reopening.
        closing = Task { [driver] in
            await startup?.value
            _ = await driver.closeMicrophone()
            await check?.value
        }
    }

    private func openRecognition(_ id: UUID) async {
        guard let selection, current(id) else { return }
        let started = await driver.startRecognition(words: [selection.bare.text], maxMilliseconds: 15_000)
        guard current(id) else { return }
        recognitionStarted = started
        // Each check lasts 15 seconds at most. `receive` asks for a fresh one
        // sooner once it has heard something.
        refreshAt = now() + 12_000
    }

    private func receive(_ frame: PracticeAcousticFrame, from id: UUID) {
        guard capture == id, phase == .listening, let selection else { return }
        guard current(id) else { cancel(); return }
        let time = frame.timestampMilliseconds
        guard time.isFinite, previousFrame.map({ time > $0 }) ?? true else { return }
        let gap = previousFrame.map { time - $0 > 100 } ?? false
        previousFrame = time
        let threshold = ArcadeCheckpointDetector.bar(roomFloor: detector.roomFloor ?? 0, timing: .livePower)
        guard let quiet = frame.quietObservation(threshold: threshold) else {
            quietSince = nil
            held.reset()
            _ = detector.ingest(frame)
            return
        }
        if gap { breakPartialBurst(selection) }
        if time <= deafUntil {
            breakPartialBurst(selection)
            return
        }
        if time <= speakerUntil && !quiet {
            // Non-musical effects can contain an actual voice or roar, or a
            // swish close to "sss". For piano, keep hearing a distinct voice
            // over the note.
            let musical = selection.gameID == "tiles"
            if !musical || Self.isSpeakerNote(frame, threshold: threshold, overlapping: time <= overlapUntil) {
                breakPartialBurst(selection)
                return
            }
        }
        if quiet {
            if quietSince == nil { quietSince = time }
        } else {
            quietSince = nil
            // The word check reads everything since it began, so a grown-up's
            // "Go, go!" from ten seconds ago used to turn down the child's own
            // good sound. In silence it is left alone: starting one costs the
            // moving board a frame.
            refreshAt = min(refreshAt, now() + 4_000)
        }
        let voice = quietSince.map { time - $0 < 120 } ?? true
        if hearing != voice { hearing = voice }
        if askAgain, now() >= askAgainUntil { askAgain = false }
        // An entire held sound earns just one credit. In particular, elapsed
        // time without frames and our own speaker cannot count as a breath.
        // A breath while the last try is still being checked does count, or a
        // child who says it again quickly is missed.
        if !armed, let quietSince, time - quietSince >= 120 { armed = true }
        guard recognizing == nil else { return }
        if now() >= refreshAt, !detector.hasBurst, quiet {
            recognizing = Task { [weak self] in
                guard let self, self.current(id) else { return }
                await self.openRecognition(id)
                if self.current(id) { self.recognizing = nil }
            }
        }
        guard armed else { held.reset(); unproven = false; return }
        var burst = detector.ingest(frame) != nil
        // A held "rrrr" or "sss" is its own proof. Slow the game at once: no
        // wait for Apple, which has no way to write a bare sound down.
        let holdable = HeldSoundMeter.sounds.contains(selection.sound)
        let steady = holdable && held.ingest(frame, threshold: threshold) && detector.allowsFamily
        if holdable, !steady {
            // A child's "rrrr" can wobble before it settles, so it has until it
            // ends. Only then is it a short noise, for Apple to decide.
            if burst { unproven = true }
            burst = unproven && quietSince.map { time - $0 >= 120 } ?? false
        }
        guard burst || steady else { return }
        unproven = false
        held.reset()
        armed = quietSince.map { time - $0 >= 120 } ?? false
        detector = .init(family: selection.family, requiresWord: false,
                         roomFloor: detector.roomFloor, timing: .livePower)
        let occurrence = occurrenceNow()
        recognizing = Task { [weak self] in
            guard let self, self.current(id) else { return }
            let result = self.recognitionStarted && !steady ? await self.driver.finishRecognition() : .unavailable
            guard self.current(id) else { return }
            // A sound that can be held must be held, or be written down by Apple
            // as the sound. "Not sure" used to be a yes, so a quick "bah" or a
            // laugh slowed the game for "rrrr" (Travis, 31 Dec 2026). A quick
            // sound ("k", "ch") cannot be held, and Apple is often unsure of it,
            // so there only a clear different word is turned down.
            let rejected: Bool
            if steady {
                rejected = false
            } else if case .onDevice(let transcript) = result {
                let verdict = PracticeWordVerdict.evaluate(transcript: transcript, sound: selection.sound,
                    word: selection.bare.text, level: "isolation", position: selection.bare.position)
                rejected = holdable ? verdict != .pass : verdict == .fail
            } else {
                rejected = holdable
            }
            var playCue = false
            if rejected {
                self.askAgainUntil = self.now() + 2_000
                self.askAgain = true
            } else {
                self.askAgain = false
                self.sequence += 1
                let event = GameSayingCredit(gateID: id, sequence: self.sequence,
                                             gameID: selection.gameID, sound: selection.sound,
                                             word: selection.bare.text, position: selection.bare.position)
                playCue = (try? await NativePracticeOccurrenceScope.$current.withValue(occurrence) {
                    try await self.credit(event)
                }) ?? false
            }
            guard self.current(id) else { return }
            if playCue && selection.volume > 0 {
                await self.playCue(id, volume: selection.volume)
            } else {
                await self.openRecognition(id)
            }
            if self.current(id) { self.recognizing = nil }
        }
    }

    // A loud tap on either side of a blocked interval must not combine into
    // one continuous sound. Preserve a complete burst pending its verdict.
    private func breakPartialBurst(_ selection: NativeArcadeCheckpointSelection) {
        quietSince = nil
        held.reset()
        guard !detector.hasBurst else { return }
        detector = .init(family: selection.family, requiresWord: false,
                         roomFloor: detector.roomFloor, timing: .livePower)
    }

    /// Test the measured spectrum against the game's synthesized notes and
    /// their five harmonics. A key's decay may overlap the next key. Distinct
    /// energy from a simultaneous voice must still reach the existing detector.
    private static func isSpeakerNote(_ frame: PracticeAcousticFrame, threshold: Double, overlapping: Bool) -> Bool {
        let db = frame.spectrumDecibels
        let bin = frame.sampleRate / Double(frame.samples.count)
        guard let peak = db.max(), peak.isFinite else { return true }
        var notes = [Double]()
        // Fit peaks between FFT bins. Considering only local maxima prevents
        // one note from erasing the entire playable range of frequencies.
        let upper = Int(min(Double(db.count - 2), 550 / bin))
        guard upper > 0 else { return true }
        for i in 1...upper where db[i] >= peak - 14 && db[i] >= db[i-1] && db[i] >= db[i+1] {
            let left = Double(db[i-1]), mid = Double(db[i]), right = Double(db[i+1])
            let d = left - 2 * mid + right
            let shift = d.isFinite && d < 0 ? 0.5 * (left - right) / d : 0
            let frequency = (Double(i) + shift) * bin
            if let pitch = PianoSound.notes.min(by: { abs(frequency - $0) < abs(frequency - $1) }),
               abs(frequency - pitch) <= (overlapping ? 20 : 14) {
                notes.append(pitch)
            }
        }
        guard !notes.isEmpty else { return false }
        var total = 0.0, residual = 0.0
        for i in db.indices {
            let level = pow(10.0, Double(db[i] - peak) / 10)
            total += level
            let hz = Double(i) * bin
            let matches = notes.contains { pitch in
                let multiple = (hz / pitch).rounded()
                return multiple >= 1 && multiple <= 5 && abs(hz - pitch * multiple) <= 2.1 * bin
            }
            if !matches { residual += level }
        }
        let fraction = residual / max(total, 1e-12)
        return fraction < 0.08 || (frame.energyRMS ?? 1) * sqrt(fraction) < threshold
    }
}
