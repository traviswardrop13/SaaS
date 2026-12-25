import Foundation

/// Horizontal coordinates are fractions of the playfield. The tower stays in
/// the same place when the playfield resizes or the child's voice changes pace.
struct LiveStackRun {
    struct Block {
        let x, width: Double
        let paint: String
    }

    static let fullWidth = 0.36
    static let colors = ["blue", "pink", "purple", "coral", "orange", "yellow", "green"]
    private(set) var rows = [
        Block(x: 0.5, width: 0.43, paint: "green"),
        Block(x: 0.5, width: 0.40, paint: "yellow"),
        Block(x: 0.5, width: fullWidth, paint: "orange")
    ]
    private(set) var lives = NativeArcadeLives()
    private(set) var best = 0
    private(set) var streak = 0
    private(set) var built = 0
    private(set) var floorCount = 0
    private(set) var floor = 0
    private(set) var launched: Double?
    private(set) var elapsed = 0.0
    private(set) var falling: Block?
    private(set) var releasedAt = 0.5
    private(set) var missed = false
    private var phase = 0.5
    private var droppedAt: Double?

    var top: Block { rows[rows.count - 1] }
    var started: Bool { droppedAt != nil }
    var age: Double { elapsed - (droppedAt ?? -.infinity) }
    var ready: Bool { lives.hearts > 0 && age >= 0.38 }
    var x: Double { 0.5 + (0.5 - abs(phase - 1)) * (0.98 - top.width) }

    func goal(level: Int) -> Int {
        NativeArcadeDifficulty.stackGoal(level: level, stage: min(2, floor))
    }

    func isGold(level: Int) -> Bool { floorCount + 1 == goal(level: level) }

    func moving(level: Int) -> Block {
        Block(x: x, width: top.width, paint: isGold(level: level) ? "gold" : Self.colors[built % Self.colors.count])
    }

    func reach(help: Double) -> Double {
        0.48 * top.width + 0.10 * help + (missed ? 0.045 : 0)
    }

    func canLand(help: Double) -> Bool { abs(x - top.x) <= reach(help: help) }

    mutating func tick(_ dt: Double, speed: Double, level: Int) {
        guard speed > 0, lives.hearts > 0 else { return }
        elapsed += dt
        guard ready else { return }
        let pace = NativeArcadeDifficulty.stackSpeed(level: level, stage: min(2, floor))
        let distance = dt * speed * pace * (missed ? 0.28 : 0.365)
        phase = (phase + distance / (0.98 - top.width)).truncatingRemainder(dividingBy: 2)
    }

    /// nil means a second input during landing. Accessibility activation
    /// places the block over the tower without requiring a precisely timed tap.
    mutating func drop(level: Int, help: Double, aligned: Bool = false) -> Bool? {
        guard ready else { return nil }
        let piece = moving(level: level)
        releasedAt = aligned ? top.x : piece.x
        let delta = aligned ? 0 : piece.x - top.x
        let snap = 0.052 + 0.115 * help + (missed ? 0.03 : 0)
        missed = abs(delta) > reach(help: help)
        droppedAt = elapsed
        falling = nil
        if missed {
            falling = piece
            streak = 0
            _ = lives.miss(at: elapsed, protected: false)
        } else {
            let placed: Block
            if isGold(level: level) {
                // Only an actual landing launches Echo and restores the width.
                placed = Block(x: 0.5, width: Self.fullWidth, paint: "gold")
                launched = elapsed
                floorCount = 0
                floor += 1
            } else {
                // A slightly off-centre drop sheds the overhang. Keep a minimum
                // platform so one shaky landing never ruins the whole tower.
                let trim = abs(delta) <= snap ? 0 : min(top.width - 0.21, abs(delta))
                let sign = delta < 0 ? -1.0 : 1.0
                placed = Block(x: top.x + sign * trim / 2, width: top.width - trim, paint: piece.paint)
                if trim > 0 {
                    falling = Block(x: placed.x + sign * top.width / 2, width: trim, paint: piece.paint)
                }
                floorCount += 1
            }
            rows.append(placed)
            if rows.count > 10 { rows.removeFirst() }
            built += 1
            streak += 1
            best = max(streak, best)
        }
        phase = built.isMultiple(of: 2) ? 0 : 1
        return !missed
    }
}
