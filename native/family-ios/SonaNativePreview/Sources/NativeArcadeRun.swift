import Foundation

/// One clock per run. Real foreground seconds drive both the baseline and
/// recovery, independently of the simulation seconds consumed by a board.
struct ArcadePace {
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
        if age < 0.2 { return previousHelp + (1 - previousHelp) * ease(age / 0.2) }
        return 1 - ease((age - 2.7) / 2.5)
    }
    var remaining: Double { atBoost.map { max(0, 1 - (elapsed - $0) / 5.2) } ?? 0 }
    var speed: Double { speed(gentle: false) }
    func speed(gentle: Bool) -> Double {
        let base = 0.90 + (gentle ? 0.34 : 0.70) * (1 - exp(-elapsed / (gentle ? 85 : 65)))
        return max(0.7, base * (1 - help * 0.25))
    }
}
