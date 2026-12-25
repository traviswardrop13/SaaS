import Foundation
import CoreGraphics

extension SportCamera {
    func aimPoint(_ x: Double) -> CGPoint {
        soccer ? project(x, 0.8, 6.3).point : project(x, 3.05, 2.7).point
    }

    func canAim(from start: CGPoint) -> Bool {
        size.width > 0 && size.height > 0 && start.y >= size.height * (soccer ? 0.45 : 0.38)
    }

    /// Measure a short flick and a long drag against exactly the same line as
    /// the painted guide. A child can pause to aim without losing the shot.
    func liveAim(from start: CGPoint, delta: CGSize) -> Double? {
        let up = -delta.height
        guard canAim(from: start),
              up.isFinite, delta.width.isFinite, up >= max(19, min(42, size.height * 0.06)) else { return nil }
        let homeY = project(0, home.y, home.z).point.y
        let line = aimPoint(0)
        return (delta.width / up) * (homeY - line.y) / max(1, aimPoint(1).x - line.x)
    }

    func lift(_ delta: CGSize) -> Double {
        0.65 + min(1.35, max(0, -delta.height) / max(1, size.height * 0.26))
    }
}

/// An uninterrupted sequence of shots. Game points come from the ball
/// meeting the goal or rim. Practice credit never comes from this model.
struct LiveSportRun {
    enum Event { case scored, missed }
    private(set) var match: SportMatch
    private(set) var score = 0
    private var lives: NativeArcadeLives
    private var started = false
    private var elapsed = 0.0
    private var angle = -Double.pi / 2
    private(set) var trail: [SIMD3<Double>] = []
    private var trailTime = 0.0
    var hearts: Int { lives.hearts }
    var playing: Bool { started && hearts > 0 }
    var ready: Bool { hearts > 0 && match.phase == .ready }

    init(soccer: Bool, level: Int = 1, hearts: Int = 3) {
        match = SportMatch(soccer: soccer, level: level, goals: 0, live: true)
        lives = NativeArcadeLives(startingHearts: hearts)
        let amplitude = (soccer ? 1.20 : 0.60) + Double(match.level - 1) * 0.045
        match.track(match.level > 1 ? -amplitude : soccer ? -1.10 : 0)
    }

    @discardableResult
    mutating func shoot(aim: Double, from start: SIMD3<Double>, assisted: Bool, lift: Double = 1,
                        strength: Double = 1) -> Bool {
        guard ready, aim.isFinite, lift.isFinite, strength.isFinite,
              start.x.isFinite, start.y.isFinite, start.z.isFinite else { return false }
        let side = match.soccer ? 3.35 : 2.1
        let power = match.soccer ? max(0.65, min(2, lift)) : 1
        guard match.fire(aim: min(side, max(-side, aim)), power: power, from: start,
                         powered: assisted, active: true, boost: strength) else { return false }
        started = true
        trail = [start]
        trailTime = 0
        return true
    }

    /// Project dots using a copy of the real ball. This keeps the drawn
    /// bend or magnet assist faithful to the shot at release.
    func guide(camera: SportCamera, delta: CGSize, assisted: Bool, strength: Double = 1) -> [CGPoint] {
        let home = camera.project(0, camera.home.y, camera.home.z).point
        guard let aim = camera.liveAim(from: home, delta: delta) else { return [] }
        var shot = self
        guard shot.shoot(aim: aim, from: camera.held(delta), assisted: assisted,
                         lift: camera.lift(delta), strength: strength) else { return [] }
        // Equal time intervals leave a large empty gap by the hand and a
        // pile of dots near the apex. Space them on the projected path.
        let spacing = min(24, max(16, camera.size.width * 0.05))
        let start = shot.match.ball
        let (center, scale) = camera.project(start.x, start.y, start.z)
        var previous = center, distance = scale * 0.12 + 12
        var dots: [CGPoint] = []
        for _ in 0..<70 {
            _ = shot.match.tick(1.0 / 60, active: true)
            let b = shot.match.ball
            let next = camera.project(b.x, b.y, b.z).point
            let length = hypot(next.x - previous.x, next.y - previous.y)
            while length >= distance {
                let f = distance / length
                let dot = CGPoint(x: previous.x + f * (next.x - previous.x),
                                  y: previous.y + f * (next.y - previous.y))
                if !dots.contains(where: { hypot($0.x - dot.x, $0.y - dot.y) < 10 }) { dots.append(dot) }
                distance += spacing
            }
            distance -= length
            previous = next
            if shot.match.phase != .flying || (!match.soccer && (b.z >= 2.69 || shot.match.sound == .clank)) {
                dots.removeAll { hypot($0.x - next.x, $0.y - next.y) < 13 }
                dots.append(next)
                break
            }
        }
        return dots
    }

    /// Advance the challenge clock with the voice pace but keep rebounds,
    /// finger response and celebrations in real time. No free points or
    /// timeouts while a child is looking for an opening.
    mutating func step(_ seconds: Double, speed: Double) -> Event? {
        guard hearts > 0, seconds.isFinite, seconds > 0, speed.isFinite, speed > 0 else { return nil }
        let dt = min(0.05, seconds)
        elapsed += dt
        if match.phase == .ready || match.phase == .arriving || match.phase == .returning {
            patrol(dt * speed)
        }
        let previous = match.phase
        if previous == .flying {
            trailTime += dt
            if trailTime >= 1.0 / 30 {
                trailTime -= 1.0 / 30
                if trail.count >= 7 { trail.removeFirst() }
                trail.append(match.ball)
            }
        }
        if match.tick(dt, active: true) {
            let x = match.target
            match = SportMatch(soccer: match.soccer, level: match.level, goals: score, live: true)
            match.track(x)
        } else if previous == .flying && match.phase == .celebrating {
            score += 1
            return .scored
        } else if previous == .returning && match.phase == .ready && lives.miss(at: elapsed, protected: false) {
            return .missed
        }
        return nil
    }

    private mutating func patrol(_ time: Double) {
        let level = match.level, soccer = match.soccer
        // Bo waits on the first two kicks at level 1. Higher levels move
        // immediately. A first-time basketball player gets a still rim.
        guard level > 1 || score >= (soccer ? 2 : 1) else { return }
        let pressure = min(1, Double(score) / 12)
        let period = (soccer ? [5.0, 4.5, 3.9] : [5.6, 4.9, 4.2])[level - 1] - pressure * 0.85
        let amplitude = (soccer ? 1.20 : 0.60) + 0.32 * pressure + Double(level - 1) * 0.045
        angle += 2 * .pi * time / period
        let follow = 1 - exp(-8 * time)
        match.track(match.target + (amplitude * sin(angle) - match.target) * follow)
    }
}
