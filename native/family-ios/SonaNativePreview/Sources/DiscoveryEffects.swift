import AVFoundation

/// Short local game effects. No audio engine or recording tap competes with
/// the voice gate. A paused board releases its players before the next ask.
final class DiscoveryEffects {
    enum Cue: Hashable { case pop, gold, burst, blow, drop, swap, miss, found }

    private struct Tone {
        let start, end, duration, delay, level: Double
        let noise: Bool

        init(_ start: Double, _ end: Double, _ duration: Double, _ delay: Double = 0,
             _ level: Double = 1, noise: Bool = false) {
            self.start = start
            self.end = end
            self.duration = duration
            self.delay = delay
            self.level = level
            self.noise = noise
        }
    }

    private var voices: [AVAudioPlayer] = []
    private var popIndex = 0
    private static let pitches = [640.0, 760, 900, 700, 840, 980, 720]

    func play(_ cue: Cue, volume: Float?) {
        guard let volume, volume.isFinite, volume > 0 else { return }
        let notes: [Tone]
        switch cue {
        case .pop:
            let f = Self.pitches[popIndex]
            popIndex = (popIndex + 1) % Self.pitches.count
            notes = [Tone(f, f * 2.1, 0.09)]
        case .blow: notes = [Tone(500, 1500, 0.5, 0, 0.45, noise: true)]
        case .gold: notes = [Tone(880, 1760, 0.12), Tone(1318.5, 1318.5, 0.2, 0.09, 0.55),
                            Tone(1760, 1760, 0.22, 0.18, 0.4)]
        case .drop: notes = [Tone(320, 170, 0.14), Tone(660, 660, 0.1, 0.05, 0.35)]
        case .swap: notes = [Tone(350, 560, 0.2, 0, 0.35, noise: true)]
        case .miss: notes = [Tone(375, 255, 0.15, 0, 0.55)]
        case .found: notes = [Tone(659, 659, 0.3), Tone(880, 880, 0.35, 0.13, 0.8)]
        case .burst:
            notes = [Tone(900, 3200, 0.22, 0, 0.9, noise: true), Tone(300, 1200, 0.2, 0, 0.8),
                     Tone(1046.5, 1046.5, 0.2, 0.16, 0.4), Tone(1318.5, 1318.5, 0.2, 0.28, 0.4),
                     Tone(1568, 1568, 0.3, 0.4, 0.4)]
        }
        voices.removeAll { !$0.isPlaying }
        guard let player = try? AVAudioPlayer(data: Self.wave(notes)) else { return }
        if voices.count >= 4 { voices.removeFirst().stop() }
        player.volume = min(1, volume) * 0.55
        if player.play() { voices.append(player) }
    }

    func stop() {
        voices.forEach { $0.stop() }
        voices.removeAll()
    }

    // arcade-bubbles' frequency slides and attack/release envelope, mono PCM.
    private static func wave(_ notes: [Tone]) -> Data {
        let rate = 22050.0
        let length = notes.map { $0.duration + $0.delay }.max() ?? 0
        var samples = [Double](repeating: 0, count: Int((rate * length).rounded(.up)))
        var seed = UInt32(1234567)
        for tone in notes {
            var phase = 0.0
            let count = Int(tone.duration * rate), offset = Int(tone.delay * rate)
            for i in 0..<count {
                let t = Double(i) / Double(count)
                phase += 2 * .pi * tone.start * pow(tone.end / tone.start, t) / rate
                seed = seed &* 1103515245 &+ 12345
                let noise = Double(seed) / Double(UInt32.max) * 2 - 1
                let value = tone.noise ? sin(phase) * 0.45 + noise * 0.55 : sin(phase)
                samples[i + offset] += value * tone.level * min(1, Double(i) / (rate * 0.004)) * pow(1 - t, 1.6)
            }
        }
        let bytes = UInt32(samples.count * 2)
        var data = Data("RIFF".utf8)
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        append(bytes + 36)
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(bytes)
        for sample in samples { append(Int16(clamping: Int(sample * 24000))) }
        return data
    }
}
