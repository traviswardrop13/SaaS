#if DEBUG && os(iOS)
import AVFoundation
import SonaFamilyRules
import SonaSpeechCore
import SwiftUI

/// Debug builds only: none of this file is compiled into Release.
///
/// "--trace-audio" prints one "[AUDIO_TRACE]" line for every sound the app
/// starts. It listens at Apple's own play calls, so a new sound cannot slip
/// past by using a player this file has never heard of.
@MainActor enum AudioTrace {
    struct Sound {
        enum Kind: String { case cue, piano = "PIANO", recording, speech, other }
        let kind: Kind
        let name: String
    }
    private(set) static var heard: [Sound] = []
    private static var known: [Data: Sound] = [:]
    private static let file = URL(fileURLWithPath: "/tmp/fruit-slice-audio-trace.log")

    static func startIfAsked() {
        let arguments = ProcessInfo.processInfo.arguments
        guard known.isEmpty, arguments.contains("--trace-audio") || FruitSliceAudioSmoke.on else { return }
        for note in PianoSound.notes.indices {
            known[PianoSound.wave(note)] = Sound(kind: .piano, name: "note \(note)")
        }
        known[PianoSound.boostChime] = Sound(kind: .piano, name: "boost chime (note 6)")
        for cue in ArcadeCue.all { known[cue.wave] = Sound(kind: .cue, name: "\(cue)") }
        for clip in Bundle.main.urls(forResourcesWithExtension: "wav", subdirectory: nil) ?? [] {
            if let data = try? Data(contentsOf: clip) {
                known[data] = Sound(kind: .recording, name: clip.lastPathComponent)
            }
        }
        try? Data().write(to: file) // The simulator shares the Mac's /tmp. A phone has none.
        swap(AVAudioPlayer.self, #selector(AVAudioPlayer.play as (AVAudioPlayer) -> () -> Bool),
             #selector(AVAudioPlayer.tracedPlay as (AVAudioPlayer) -> () -> Bool))
        swap(AVAudioPlayer.self, #selector(AVAudioPlayer.play(atTime:)), #selector(AVAudioPlayer.tracedPlay(atTime:)))
        swap(AVAudioPlayerNode.self, #selector(AVAudioPlayerNode.play as (AVAudioPlayerNode) -> () -> Void),
             #selector(AVAudioPlayerNode.tracedPlay))
        swap(AVSpeechSynthesizer.self, #selector(AVSpeechSynthesizer.speak(_:)), #selector(AVSpeechSynthesizer.tracedSpeak(_:)))
        write("on, \(known.count) known sounds")
    }

    private static func swap(_ type: AnyClass, _ old: Selector, _ new: Selector) {
        guard let first = class_getInstanceMethod(type, old), let second = class_getInstanceMethod(type, new) else {
            return write("cannot listen to \(old)")
        }
        method_exchangeImplementations(first, second)
    }

    static func write(_ line: String) {
        let text = "[AUDIO_TRACE] " + line + "\n"
        FileHandle.standardError.write(Data(text.utf8))
        if let log = try? FileHandle(forWritingTo: file) {
            log.seekToEndOfFile(); log.write(Data(text.utf8)); try? log.close()
        }
    }

    /// Echo's lines are fetched, so their bytes get a name as they are played.
    static func name(_ prompt: PracticePrompt) {
        guard let bytes = prompt.encodedAudio, known[bytes] == nil, !prompt.text.isEmpty else { return }
        known[bytes] = Sound(kind: .speech, name: "“\(prompt.text)”")
    }

    static func note(_ sound: Sound, _ detail: String) {
        heard.append(sound)
        write("\(heard.count). \(sound.kind.rawValue): \(sound.name), \(detail)")
    }

    static func note(_ player: AVAudioPlayer) {
        let bytes = player.data ?? player.url.flatMap { try? Data(contentsOf: $0) }
        let sound = bytes.flatMap { known[$0] }
            ?? Sound(kind: .other, name: player.url?.lastPathComponent ?? "\(bytes?.count ?? 0) bytes")
        note(sound, String(format: "%.2f s, volume %.2f", player.duration, player.volume))
    }
}

private extension AVAudioPlayer {
    // Each name is exchanged with Apple's, so calling it here plays the sound.
    @MainActor @objc func tracedPlay() -> Bool { AudioTrace.note(self); return tracedPlay() }
    @MainActor @objc func tracedPlay(atTime time: TimeInterval) -> Bool { AudioTrace.note(self); return tracedPlay(atTime: time) }
}
private extension AVAudioPlayerNode {
    @MainActor @objc func tracedPlay() {
        AudioTrace.note(.init(kind: .other, name: "audio engine"), "player node")
        tracedPlay()
    }
}
private extension AVSpeechSynthesizer {
    @MainActor @objc func tracedSpeak(_ line: AVSpeechUtterance) {
        AudioTrace.note(.init(kind: .speech, name: line.speechString), "installed voice")
        tracedSpeak(line)
    }
}

/// "--fruit-slice-audio-smoke" plays one real Fruit Slice run by itself: swipes
/// through fruit, a held "rrrr" that earns the slowdown, then misses until the
/// hearts run out. It fails if a piano note was played, or anything else that
/// is not a slash, the slowdown's breath, or Echo and Rachel talking. The boards, the listener, the sound check
/// and the players are the app's. Only the microphone's input is made here.
@MainActor enum FruitSliceAudioSmoke {
    nonisolated static let on = ProcessInfo.processInfo.arguments.contains("--fruit-slice-audio-smoke")
    private(set) static var microphone: SmokeMicrophone?
    static var driver: PracticeAudioDriver? {
        guard on else { return nil }
        if microphone == nil { microphone = SmokeMicrophone() }
        return microphone
    }
    private static var boosts = 0
    private static var started = false
    private static var over = false

    static func heardSound() { boosts += 1; AudioTrace.write("rep \(boosts) accepted") }

    static func selection() throws -> NativeArcadeCheckpointSelection {
        let child = #"{"onboarded":true,"childAge":"7","focusSounds":["R"],"targetSound":"R","wordPosition":"i"}"#
        let result = try NativeFamilyRules.evaluate(.arcadeCheckpoint, input: NativeRuleFields(sound: "R", game: "slice", card: 0),
                                                    storage: ["sona.profile.v1": child])
        return try JSONDecoder().decode(NativeArcadeCheckpointSelection.self, from: result.value)
    }

    /// `swipe` cuts every fruit in the air in one stroke and says how many.
    static func run(swipe: @escaping () -> Int) async {
        guard on, !started else { return }
        started = true
        func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        func cut(_ strokes: Int) async {
            for _ in 0..<strokes {
                let count = swipe()
                if count > 0 { AudioTrace.write("swipe: \(count) fruit") }
                await pause(0.55)
            }
        }
        await pause(1.5)
        await cut(12)
        for round in 1...2 {
            // Nothing counts while Echo talks, so say it until it is heard.
            for _ in 0..<8 where boosts < round {
                AudioTrace.write("holding rrrr")
                microphone?.voice = true
                await pause(0.8)
                microphone?.voice = false
                await pause(0.5)
            }
            await cut(7)
        }
        AudioTrace.write("missing fruit until the hearts run out")
        await pause(30)
        // The board leaves the screen when the run ends, which cancels this.
        if !Task.isCancelled { finish(ended: false) }
    }

    static func finish(ended: Bool) {
        guard on, !over else { return }
        over = true
        let heard = AudioTrace.heard
        let slashes = heard.filter { $0.name == "slash" }.count, slows = heard.filter { $0.name == "slow" }.count
        let piano = heard.filter { $0.kind == .piano }.count
        let voices = heard.filter { $0.kind == .speech || $0.name == "R-sound.wav" }.count
        let strange = heard.count - slashes - slows - voices
        let passed = ended && slashes >= 3 && slows >= 1 && boosts >= 1 && piano == 0 && strange == 0
        AudioTrace.write("\(passed ? "PASS" : "FAIL") \(heard.count) sounds: \(slashes) slash, \(slows) slow, \(voices) voice, \(piano) piano, "
            + "\(strange) unexpected, \(boosts) reps, run ended \(ended)")
        exit(passed ? 0 : 1)
    }
}

struct FruitSliceAudioSmokeView: View {
    private let ledger = ArcadeLedger(owner: "fruit-slice-audio-smoke")

    var body: some View {
        NativeGuidedArcadeView(game: .slice, ledger: ledger, isCurrent: { true },
            load: { try FruitSliceAudioSmoke.selection() },
            credit: { _ in FruitSliceAudioSmoke.heardSound(); return true },
            onFinish: { _ in
                Task {
                    // Long enough for a sound on the results page to be caught.
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    ledger.erase()
                    FruitSliceAudioSmoke.finish(ended: true)
                }
            }, onReplay: {}, onExit: {}) { _, loseLife in
                FruitSliceView(onLifeLost: loseLife)
            }
    }
}

/// Hands the real listener frames of silence, or of a steady made-up voice.
/// Prompts go to the real driver's own player.
@MainActor final class SmokeMicrophone: PracticeAudioDriver {
    var voice = false
    private let real = ApplePracticeAudioDriver()
    private var clock: Timer?

    func setInterruptionHandler(_ handler: (@MainActor () -> Void)?) {}
    func requestPermissions() async -> Bool { true }
    func playPrompt(_ prompt: PracticePrompt) async throws { AudioTrace.name(prompt); try await real.playPrompt(prompt) }
    func playOverMicrophone(_ prompt: PracticePrompt) async throws { try await playPrompt(prompt) }
    func stopPlayback() { real.stopPlayback() }
    func startRecognition(words: [String], maxMilliseconds: Double) async -> Bool { false }
    func closeMicrophone() async -> String { clock?.invalidate(); clock = nil; return "" }

    func openMicrophone(onFrame: @escaping @MainActor (PracticeAcousticFrame) -> Void,
                        onInterruption: @escaping @MainActor () -> Void) async throws {
        clock?.invalidate()
        clock = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.clock != nil else { return }
                let sound = self.voice ? Self.held : Self.silence
                onFrame(PracticeAcousticFrame(timestampMilliseconds: ProcessInfo.processInfo.systemUptime * 1_000,
                                              sampleRate: 48_000, samples: sound.samples, spectrumDecibels: sound.spectrum,
                                              energyRMS: sound.level, shapeSpectrumBytes: sound.shape))
            }
        }
    }

    private typealias Still = (samples: [Float], spectrum: [Float], shape: [UInt8], level: Double)
    private static let silence = still([Float](repeating: 0, count: 1_024))
    /// 187.5 Hz with 24 harmonics: every 1,024-sample window of it is the same.
    private static let held = still((0..<1_024).map { index in
        (1...24).reduce(Float(0)) { sum, k in
            sum + 0.12 / Float(k) * sin(Float(k) * 2 * .pi * Float(index % 256) / 256)
        }
    })

    private static func still(_ samples: [Float]) -> Still {
        func decibels(_ part: [Float]) -> [Double] {
            let n = part.count
            let shaped = part.enumerated().map { i, sample -> Double in
                let turn = 2 * Double.pi * Double(i) / Double(n)
                return Double(sample) * (0.42 - 0.5 * cos(turn) + 0.08 * cos(2 * turn))
            }
            return (0..<n / 2).map { bin in
                var real = 0.0, imaginary = 0.0
                for (i, value) in shaped.enumerated() {
                    let angle = 2 * Double.pi * Double(bin * i % n) / Double(n)
                    real += value * cos(angle); imaginary -= value * sin(angle)
                }
                return 20 * log10(max(hypot(real, imaginary) / Double(n), 1e-20))
            }
        }
        let recent = Array(samples.suffix(512))
        let level = sqrt(recent.reduce(0) { $0 + Double($1) * Double($1) } / 512)
        return (samples, decibels(samples).map { Float($0) },
                decibels(recent).map { UInt8(min(255, max(0, (($0 + 100) * 255 / 70).rounded(.down)))) }, level)
    }
}
#endif
