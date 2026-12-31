import Foundation

/// Tells a held sound ("rrrr", "sss") from a word without asking Apple's
/// recognizer, which can only write words and so writes "Well" or "Go" for a
/// good "rrrr".
///
/// A held sound keeps the same colour; a word never does for long. On Rachel's
/// own recordings every sound that can be held stays steady for 450 ms or
/// more, and no spoken word tried ("wow", "go", "no", "taco"...) passes 170 ms.
/// It says a sound was held, never that it was the right one: the caller still
/// applies the sound-family check. Levels and band shapes only, no audio.
public struct HeldSoundMeter: Sendable {
    /// The sounds a mouth can hold. "kuh" and "ch" are over too soon.
    public static let sounds: Set<String> = ["R", "S", "L", "TH", "THV", "SH", "F", "V", "Z", "M", "N"]
    public static let requiredMilliseconds = 250.0
    private static let lookBack = 150.0, largestChange = 5.0
    private static let edges: [Double] = (0...14).map { 150 * pow(8_000.0 / 150, Double($0) / 14) }

    private var recent: [(time: Double, bands: [Double])] = []
    private var steadySince: Double?

    public init() {}

    public mutating func reset() { recent = []; steadySince = nil }

    /// Returns true once the sound has been held. Any quiet, missing or late
    /// frame starts over, so two short noises never add up to one held sound.
    public mutating func ingest(_ frame: PracticeAcousticFrame, threshold: Double) -> Bool {
        let time = frame.timestampMilliseconds
        guard frame.quietObservation(threshold: threshold) == false,
              recent.last.map({ time > $0.time && time - $0.time <= 100 }) ?? true,
              let bands = Self.bands(frame) else { reset(); return false }
        recent.append((time, bands))
        recent.removeAll { time - $0.time > Self.lookBack + 60 }
        let now = recent.suffix(3).map(\.bands)
        let before = recent.filter { time - $0.time >= Self.lookBack - 5 }.suffix(3).map(\.bands)
        guard now.count == 3, before.count == 3, Self.difference(now, before) < Self.largestChange else {
            steadySince = nil
            return false
        }
        if steadySince == nil { steadySince = time }
        return time - steadySince! >= Self.requiredMilliseconds
    }

    /// Loudness is taken out, so a voice may fade or swell while it is held.
    private static func bands(_ frame: PracticeAcousticFrame) -> [Double]? {
        let bin = frame.sampleRate / Double(frame.samples.count)
        var result = [Double]()
        for (low, high) in zip(edges, edges.dropFirst()) {
            let first = Int((low / bin).rounded(.up)), end = min(frame.spectrumDecibels.count, Int((high / bin).rounded(.up)))
            guard first < end else { continue }
            let power = frame.spectrumDecibels[first..<end].reduce(0.0) { $0 + pow(10, Double($1) / 10) }
            result.append(10 * log10(power + 1e-20))
        }
        guard let top = result.max(), top.isFinite, result.count >= 6 else { return nil }
        result = result.map { max($0, top - 30) }
        let mean = result.reduce(0, +) / Double(result.count)
        return result.map { $0 - mean }
    }

    private static func difference(_ a: [[Double]], _ b: [[Double]]) -> Double {
        guard let count = a.first?.count, (a + b).allSatisfy({ $0.count == count }) else { return .infinity }
        let total = (0..<count).reduce(0.0) { sum, i in
            let change = a.reduce(0) { $0 + $1[i] } / Double(a.count) - b.reduce(0) { $0 + $1[i] } / Double(b.count)
            return sum + change * change
        }
        return sqrt(total / Double(count))
    }
}
