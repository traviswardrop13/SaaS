import Foundation

/// The media notes from arcade-tiles, including its softer wrong-key sound.
/// Keep the release inside the audio gate's listening delay.
enum PianoSound {
    static let notes = [261.63, 293.66, 329.63, 349.23, 392.0, 440.0, 493.88, 130.8]
    static let thud = 7
    static func duration(_ pitch: Int) -> TimeInterval { pitch == thud ? 0.18 : 0.55 }

    static let boostChime = wave(6, seconds: 0.14)
    static func wave(_ pitch: Int) -> Data { wave(pitch, seconds: duration(pitch)) }

    private static func wave(_ pitch: Int, seconds: TimeInterval) -> Data {
        let rate = 24_000
        let frames = Int(Double(rate) * seconds)
        let harmonics = [1.0, 0.5, 0.28, 0.14, 0.07]
        let phase = 2 * Double.pi * notes[pitch]
        var samples = [Double]()
        samples.reserveCapacity(frames)
        var peak = 0.0
        for index in 0..<frames {
            let time = Double(index) / Double(rate)
            var sample = 0.0
            for (k, amplitude) in harmonics.enumerated() {
                let decay = exp(-time * (4 + 2.2 * Double(k)))
                sample += amplitude * decay * sin(phase * Double(k + 1) * time)
            }
            sample *= min(1, time / 0.006) * min(1, (seconds - time) / 0.05)
            peak = max(peak, abs(sample))
            samples.append(sample)
        }
        var data = Data(capacity: frames * 2 + 44)
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); append(UInt32(36 + frames * 2))
        data.append(contentsOf: "WAVEfmt ".utf8); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2))
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: "data".utf8); append(UInt32(frames * 2))
        let scale = Double(Int16.max) * (pitch == thud ? 0.1 : 0.4) / peak
        for sample in samples { append(Int16(sample * scale)) }
        return data
    }
}
