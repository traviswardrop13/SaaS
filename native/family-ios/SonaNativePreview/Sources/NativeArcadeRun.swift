import Foundation

/// One clock per run. Real foreground seconds drive both the baseline and
/// recovery, independently of the simulation seconds consumed by a board.
struct ArcadePace {
    // Apply the same proportion at every point of both difficulty ramps.
    static let slowedFraction = 0.55
    static let easeIn: TimeInterval = 0.2
    static let hold: TimeInterval = 6
    static let recover: TimeInterval = 1

    private var last: TimeInterval?
    private(set) var elapsed: TimeInterval = 0
    private var atBoost: TimeInterval?
    private var previousHelp = 0.0

    mutating func advance(to time: TimeInterval, active: Bool) {
        guard active else { last = nil; return }
        guard time.isFinite else { return }
        if let last {
            guard time >= last else { return }
            elapsed += min(0.25, time - last)
        }
        last = time
    }

    mutating func boost() {
        previousHelp = help
        atBoost = elapsed
    }

    private func ease(_ fraction: Double) -> Double {
        let t = min(1, max(0, fraction))
        return t * t * (3 - 2 * t)
    }

    var help: Double {
        guard let atBoost else { return 0 }
        let age = elapsed - atBoost
        if age < Self.easeIn { return previousHelp + (1 - previousHelp) * ease(age / Self.easeIn) }
        return 1 - ease((age - Self.hold) / Self.recover)
    }
    var remaining: Double { atBoost.map { max(0, 1 - (elapsed - $0) / (Self.hold + Self.recover)) } ?? 0 }
    var multiplier: Double { 1 - help * (1 - Self.slowedFraction) }
    var speed: Double { speed(gentle: false) }
    func speed(gentle: Bool) -> Double {
        let base = 0.90 + (gentle ? 0.34 : 0.70) * (1 - exp(-elapsed / (gentle ? 85 : 65)))
        return base * multiplier
    }
}
