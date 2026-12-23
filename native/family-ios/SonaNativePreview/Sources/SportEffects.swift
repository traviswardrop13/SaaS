import AVFoundation
import Combine

/// The original court and pitch cues, rendered locally with the web game's
/// oscillator envelopes and swept noise. No audio session changes while the
/// speech host owns the microphone.
@MainActor final class SportEffects: ObservableObject {
    private var players: [SportMatch.Sound: AVAudioPlayer] = [:]

    func play(_ sound: SportMatch.Sound?, volume: Float?) {
        guard let sound, let volume, volume.isFinite, volume > 0 else { return }
        if players[sound] == nil { players[sound] = try? AVAudioPlayer(data: Self.wave(sound)) }
        guard let player = players[sound] else { return }
        player.currentTime = 0
        player.volume = min(1, volume)
        player.play()
    }

    func stop() { players.values.forEach { $0.stop() } }

    nonisolated static func wave(_ sound: SportMatch.Sound) -> Data {
        let rate = 22_050
        var samples = [Double](repeating: 0, count: rate / 2)
        var end = 0
        func tone(_ hz: Double, _ duration: Double, _ gain: Double, to: Double? = nil, delay: Double = 0, triangle: Bool = false) {
            let offset = Int(delay * Double(rate)), count = Int(duration * Double(rate))
            end = max(end, offset + count)
            var angle = 0.0
            for i in 0..<count {
                let t = Double(i) / Double(rate)
                let envelope = t < 0.01 ? t / 0.01 : (duration - t) / (duration - 0.01)
                let amplitude = 0.0001 * pow(gain / 0.0001, envelope)
                angle += 2 * .pi * hz * pow((to ?? hz) / hz, t / duration) / Double(rate)
                samples[offset + i] += amplitude * (triangle ? 2 / .pi * asin(sin(angle)) : sin(angle))
            }
        }
        func noise(_ duration: Double, _ from: Double, _ to: Double, _ gain: Double) {
            let count = Int(duration * Double(rate))
            end = max(end, count)
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
            var seed: UInt32 = 107
            for i in 0..<count {
                let t = Double(i) / Double(count)
                let angle = 2 * .pi * from * pow(to / from, t) / Double(rate)
                let alpha = sin(angle) / 2.2
                seed = seed &* 1664525 &+ 1013904223
                let x = (Double(seed) / Double(UInt32.max) * 2 - 1) * pow(1 - t, 1.6)
                let y = (alpha * (x - x2) + 2 * cos(angle) * y1 - (1 - alpha) * y2) / (1 + alpha)
                x2 = x1; x1 = x; y2 = y1; y1 = y
                samples[i] += gain * y
            }
        }
        switch sound {
        case .roll: noise(0.5, 260, 160, 0.3)
        case .whoosh: noise(0.28, 700, 2600, 0.28)
        case .kick: tone(130, 0.14, 0.45, to: 55); noise(0.09, 900, 300, 0.35)
        case .save: tone(210, 0.16, 0.35, to: 95); noise(0.12, 700, 260, 0.3)
        case .net:
            noise(0.45, 2600, 800, 0.45)
            tone(659.3, 0.22, 0.07, delay: 0.05)
            tone(784, 0.3, 0.07, delay: 0.17)
        case .swish: noise(0.42, 4200, 1300, 0.5); tone(1046.5, 0.25, 0.06)
        case .bounce: tone(150, 0.16, 0.3, to: 70)
        case .clank: tone(1180, 0.22, 0.12, triangle: true); tone(1790, 0.18, 0.06)
        }
        var bytes = Data()
        func write<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
        }
        bytes.append(contentsOf: "RIFF".utf8)
        write(UInt32(36 + 2 * end))
        bytes.append(contentsOf: "WAVEfmt ".utf8)
        write(UInt32(16)); write(UInt16(1)); write(UInt16(1))
        write(UInt32(rate)); write(UInt32(rate * 2)); write(UInt16(2)); write(UInt16(16))
        bytes.append(contentsOf: "data".utf8)
        write(UInt32(2 * end))
        let pcm = samples.prefix(end).map { Int16(max(-1, min(1, $0)) * 32767).littleEndian }
        pcm.withUnsafeBytes { bytes.append(contentsOf: $0) }
        return bytes
    }
}
