import Foundation

/// One clock per run. Real foreground seconds drive both the baseline and
/// recovery, independently of the simulation seconds consumed by a board.
struct ArcadePace {
    // Every age, every game: 20% faster after 15 seconds, then 10% more every
    // 15 seconds, each step eased in over three. A run is meant to end, so it
    // keeps climbing to three times the starting speed (nearly five minutes).
    static let step: TimeInterval = 15
    static let stepEase: TimeInterval = 3
    static let start = 0.90
    static let top = 3.0

    // Saying the sound applies the same proportion at every point of the climb.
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
    var steps: Int { Int(elapsed / Self.step) }
    private func level(_ n: Int) -> Double { n < 1 ? 1 : min(Self.top, 1.1 + 0.1 * Double(n)) }
    /// False once the speed has stopped climbing, so nothing says "faster" then.
    var climbing: Bool { level(steps) > level(steps - 1) }
    /// Just got faster: the bar says so, voice or no voice.
    var steppedUp: Bool { climbing && elapsed - Double(steps) * Self.step < 4 }
    var climb: Double {
        let before = level(steps - 1)
        return before + (level(steps) - before) * ease((elapsed - Double(steps) * Self.step) / Self.stepEase)
    }
    var speed: Double { Self.start * climb * multiplier }
}
