import Foundation

/// The short sounds of Flappy Glide, Rise Up, Sound Sprint and Fruit Slice.
/// Made on the phone, no files. The microphone is open the whole time these
/// games run and cannot listen through a sound of ours, so every one is short,
/// and a tap or a lane change makes none at all.
enum ArcadeCue: Hashable {
    case slash, push, bump, gold, cheer
    /// The child's sound just slowed Fruit Slice: a breath of air, with no note in it.
    case slow
    /// Climbs one step for each star in a row.
    case star(Int)

    static let all: [ArcadeCue] = [.slash, .slow, .push, .bump, .gold, .cheer] + (0..<5).map(ArcadeCue.star)

    var duration: TimeInterval {
        switch self {
        case .slash: return 0.16
        case .slow: return 0.14
        case .push: return 0.15
        case .star: return 0.20
        case .bump: return 0.24
        case .gold: return 0.30
        case .cheer: return 0.38
        }
    }

    var wave: Data {
        let rate = 22_050
        let count = Int(duration * Double(rate))
        var samples = [Double](repeating: 0, count: count)

        func tone(_ from: Double, _ to: Double, at start: Double, for length: Double, gain: Double) {
            var angle = 0.0
            let first = Int(start * Double(rate))
            let frames = min(Int(length * Double(rate)), count - first)
            for i in 0..<max(0, frames) {
                let t = Double(i) / Double(rate)
                angle += 2 * Double.pi * from * pow(to / from, t / length) / Double(rate)
                let edge = min(1, t / 0.005) * min(1, (length - t) / 0.02)
                samples[first + i] += gain * edge * exp(-4 * t / length) * (sin(angle) + 0.25 * sin(2 * angle))
            }
        }
        // Air: noise through one moving low-pass filter.
        func air(_ from: Double, _ to: Double, gain: Double) {
            var seed: UInt32 = 107
            var low = 0.0
            for i in 0..<count {
                let part = Double(i) / Double(count)
                let cutoff = from * pow(to / from, part)
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = Double(seed) / Double(UInt32.max) * 2 - 1
                low += (1 - exp(-2 * Double.pi * cutoff / Double(rate))) * (noise - low)
                samples[i] += gain * low * sin(Double.pi * part)
            }
        }

        switch self {
        case .slash:
            // A blade through the air, then the soft thump of the cut.
            air(7_500, 900, gain: 0.85)
            tone(210, 90, at: 0.07, for: 0.09, gain: 0.22)
        case .slow: air(4_500, 700, gain: 1.3)
        case .push:
            tone(300, 120, at: 0, for: 0.15, gain: 0.42)
            air(1_800, 500, gain: 0.30)
        case .bump:
            tone(230, 75, at: 0, for: 0.24, gain: 0.50)
            air(900, 250, gain: 0.35)
        case .star(let step):
            let note = 783.99 * pow(2, [0.0, 2, 4, 7, 9][min(4, max(0, step))] / 12)
            tone(note, note, at: 0, for: 0.09, gain: 0.26)
            tone(note * 1.5, note * 1.5, at: 0.06, for: 0.14, gain: 0.26)
        case .gold:
            for (i, note) in [1_046.5, 1_318.5, 1_568.0].enumerated() {
                tone(note, note, at: 0.07 * Double(i), for: 0.16, gain: 0.26)
            }
        case .cheer:
            for (i, note) in [523.25, 659.25, 783.99, 1_046.5].enumerated() {
                tone(note, note, at: 0.07 * Double(i), for: 0.17, gain: 0.28)
            }
        }

        var data = Data(capacity: 44 + count * 2)
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); append(UInt32(36 + count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2))
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: "data".utf8); append(UInt32(count * 2))
        for sample in samples { append(Int16(max(-1, min(1, sample)) * 32_000)) }
        return data
    }
}
