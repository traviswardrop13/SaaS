import Foundation
import CoreGraphics

/// The same metre coordinates as Sona's courts. The goal, flight, finger
/// tracking and scoring all share a camera, including on a short phone.
struct SportCamera {
    let size: CGSize
    let soccer: Bool
    var live = false

    func project(_ x: Double, _ y: Double, _ z: Double) -> (point: CGPoint, scale: Double) {
        let w = Double(size.width), h = Double(size.height)
        // The live header and microphone leave a shorter court. Pull back
        // enough to show the top of the arc even from a fully lifted ball.
        let f = soccer ? min(w * 1.45, h * 1.14) : min(h * (live ? 0.82 : 1), w * 1.25)
        let cy = soccer ? h * 0.27 : h * 0.05 + 0.293 * f + max(0, h * 0.92 - f * 0.88) / 2
        let pitch = (soccer ? -3.0 : 10.0) * Double.pi / 180
        // In the full-height phone layout step closer to the spot so
        // the kick still starts under the thumb, as on the web's 440×560 pitch.
        let portrait = min(1, max(0, (h / max(w, 1) - 1.28) * 2))
        let dy = y - (soccer ? 1.3 + portrait * 0.28 : 1.6)
        let dz = z + (soccer ? 2 - portrait * 0.38 : 1.6)
        let scale = f / max(0.1, dy * sin(pitch) + dz * cos(pitch))
        return (CGPoint(x: w / 2 + x * scale, y: cy - (dy * cos(pitch) - dz * sin(pitch)) * scale), scale)
    }

    var home: SIMD3<Double> { soccer ? [0, 0.11, 0.5] : [0, 1, 0.3] }

    func held(_ offset: CGSize) -> SIMD3<Double> {
        let s = max(1, project(0, home.y, home.z).scale)
        let dx = offset.width / s, dy = max(0, -offset.height / s)
        if soccer { return home + [max(-0.125, min(0.125, dx * 0.5)), 0, min(0.15, dy * 0.5)] }
        return home + [max(-0.21, min(0.21, dx * 0.6)), min(0.27, dy * 0.6), 0]
    }

    func aim(from start: CGPoint, delta: CGSize) -> Double? {
        let up = -delta.height
        guard size.width > 0, size.height > 0,
              start.y >= size.height * (soccer ? 0.45 : 0.38), up >= max(24, size.height * 0.05) else { return nil }
        let line = project(0, 0.5, 6.3)
        let reach = soccer ? (project(0, home.y, home.z).point.y - line.point.y) / line.scale : 2.4
        return delta.width / up * reach
    }

    func power(up: Double, speed: Double, screenHeight: Double) -> Double {
        let h = max(1, screenHeight)
        return max(speed * 800 / (h * 1.4), up / (h * 0.3))
    }
}

/// Shared flight, contact and net physics. The original turn-based caller
/// predicts a moving target. In the live arcade, release commits to exactly
/// the opening the player saw, even if the voice boost expires in flight.
struct SportMatch {
    enum Phase { case arriving, ready, flying, deflected, returning, celebrating, done }
    enum Sound: String { case roll, kick, whoosh, clank, bounce, save, net, swish }
    enum Kick { case goal, save, high, wide }
    struct Dive {
        let from, to, direction: Double
        var time: Double
        var progress: Double { min(1, max(0, time / 0.35)) }
        var x: Double { from + (to - from) * progress }
    }

    let soccer: Bool
    let level, goals: Int
    let live: Bool
    private(set) var assisted = false
    private var bend = 0.0
    private(set) var phase = Phase.arriving
    private(set) var misses = 0
    private(set) var target = 0.0
    private(set) var age = 0.0
    private(set) var ball: SIMD3<Double>
    private(set) var spin = 0.0
    private(set) var dive: Dive?
    private(set) var feedback = ""
    private(set) var sound: Sound?
    private(set) var destination = SIMD3<Double>.zero
    private(set) var impact = SIMD3<Double>.zero
    private var start: SIMD3<Double>
    private var velocity = SIMD3<Double>.zero
    private var clock = 0.0
    private var napSide = 1.0
    private var loft = 0.0
    private var kick = Kick.goal
    private var board = false, rim = false, bounces = 0

    init(soccer: Bool, level: Int, goals: Int, live: Bool = false) {
        self.soccer = soccer
        self.live = live
        self.level = max(1, min(3, level))
        self.goals = goals
        start = soccer ? [goals.isMultiple(of: 2) ? -2.6 : 2.6, 0.11, 1.7] : [0, -0.35, 0.3]
        ball = start
        target = desired(at: 0)
        if live && goals == 0 {
            phase = .ready
            ball = SportCamera(size: .zero, soccer: soccer).home
        }
    }

    mutating func track(_ x: Double) {
        guard live, dive == nil, phase == .ready || phase == .arriving || phase == .returning else { return }
        target = x
    }

    private func desired(at t: Double) -> Double {
        if misses >= 2 { return soccer ? napSide * 1.35 : target }
        let lv = misses > 0 ? 1 : level
        let slower = misses == 1 ? 2.0 : 1.0
        let amplitude, period: Double
        if soccer {
            if goals < 3 - lv { return (goals == 0 ? -1.05 : 1.05) + 0.12 * sin(t * 1.4) }
            let early = goals < (lv == 1 ? 5 : 4)
            amplitude = lv == 3 || !early ? 1.6 : 1.25
            period = [[5.2, 4.0], [4.8, 3.8], [4.2, 3.4]][lv - 1][early ? 0 : 1]
        } else {
            if lv == 1 && goals < 2 { return 0 }
            let early = goals < (lv == 1 ? 5 : 3)
            amplitude = lv == 3 ? (early ? 0.9 : 1) : (early ? 0.6 : 0.9)
            period = [[5.6, 4.3], [5, 4], [4.4, 3.6]][lv - 1][early ? 0 : 1]
        }
        return amplitude * sin(t * 2 * .pi / (period * slower))
    }

    // Aim at the actual easing rim the ball will meet, not the leading
    // sinusoid. Bo starts a dive on release and commits to his prediction.
    var predicted: Double {
        if live { return target }
        if soccer { return desired(at: clock + 0.85) }
        var x = target
        for frame in 1...63 { x += (desired(at: clock + Double(frame) / 60) - x) * 0.1 }
        return x
    }

    var openSide: Double { predicted < 0 ? 1.6 : -1.6 }

    @discardableResult
    mutating func fire(aim: Double, power: Double, from origin: SIMD3<Double>, powered: Bool, active: Bool,
                       boost: Double = 1) -> Bool {
        guard active, phase == .ready, aim.isFinite, power.isFinite, power > 0 else { return false }
        phase = .flying
        feedback = ""
        age = 0
        start = origin
        ball = origin
        let help = powered ? min(1, max(0, boost)) : 0
        assisted = live && help > 0
        bend = 0
        if soccer { shootSoccer(aim, power, help) }
        else { shootBasket(aim, power, help) }
        return true
    }

    private mutating func shootBasket(_ aim: Double, _ power: Double, _ boost: Double) {
        let powered = boost > 0
        let arrival = predicted, help = min(2, misses)
        let tolerance = live ? (0.39 + 0.045 * Double(help) + 0.34 * boost)
                             : [0.55, 0.8, 1.4][help] + (powered ? 0.23 : 0)
        let low = [0.45, 0.35, 0.25][help], high = [2.0, 2.6, 3.2][help]
        let offset = min(abs(aim - arrival), abs(aim - target))
        let aligned = offset < tolerance
        var x = aim + arrival - target
        var strength = min(1.9, max(0.35, power))
        if (!live && misses >= 3) || (aligned && (low...high).contains(power)) {
            x = arrival + (misses >= 3 || powered ? 0 : max(-0.12, min(0.12, (aim - target) * 0.18)))
            strength = 1
        } else if aligned && power >= low * 0.7 && power < low {
            x = arrival
            strength = 0.9
        } else if aligned && power > high && power <= high * 1.3 {
            x = arrival
            strength = 1.12
        }
        destination = [x, 3.07, 2.7]
        let time = 1.05
        velocity = (destination - start) / time
        velocity.y = (velocity.y + 4.9 * time) * sqrt(strength)
        velocity.z *= strength
        rim = false
        board = false
        bounces = 0
        sound = .whoosh
    }

    private mutating func shootSoccer(_ aim: Double, _ power: Double, _ boost: Double) {
        let keeper = predicted, help = min(2, misses)
        let reach = live ? (level == 3 ? 0.91 : 0.78) : [level == 3 ? 0.85 : 0.78, 0.6, 0.45][help]
        var x = aim, y = 0.45 + min(1, max(0, (power - 0.6) / 1.4)) * 1.1
        kick = .goal
        if !live && misses >= 3 {
            if abs(x - keeper) < 1 || abs(x) > 1.9 { x = keeper >= 0 ? -1.4 : 1.4 }
            y = 0.6
        } else {
            if abs(x) > 1.95 {
                let edge = live ? 0.16 + 0.32 * boost : [0.35, 0.6, 1.2][help]
                if abs(x) < 1.95 + edge { x = x > 0 ? 1.75 : -1.75 }
                else { kick = .wide }
            }
            if kick == .goal && power > [3.4, 4.2, 6.0][help] { kick = .high; y = 2.6 }
            if power < [0.35, 0.28, 0.2][help] { y = 0.25 }
            if kick == .goal && abs(x - keeper) < reach {
                let bent = keeper + (x < keeper ? -1.0 : 1.0) * (reach + 0.15)
                if boost > 0 && abs(x - bent) <= 0.48 * boost && abs(bent) <= 1.95 {
                    if live { bend = bent - x }
                    x = bent
                }
                else { kick = .save }
            }
        }
        destination = [x, y, kick == .goal ? 6.55 : kick == .save ? 5.85 : 6.3]
        loft = 0.25 + min(0.5, power * 0.15)
        let direction = x >= keeper ? 1.0 : -1.0
        if kick == .save {
            // A straight shot lands in Bo's hands. Lean only for the ones
            // to either side so a centered save doesn't look like a miss.
            let lean = live ? (x - keeper) / reach * 0.4 : direction
            dive = Dive(from: target, to: min(1.6, max(-1.6, x)), direction: lean, time: -0.85 * 0.45)
        } else if live && kick == .goal {
            // Reach toward the flight path, leaving space for the ball
            // beyond the outstretched glove. Bo lands there for the next kick.
            let opening = abs(x - keeper)
            let travel = min(0.75, max(0, opening - 1.5))
            let lean = min(1, max(0, (opening - 0.8) / 0.65))
            dive = Dive(from: target, to: keeper + direction * travel, direction: direction * lean, time: -0.425)
        } else if kick == .goal {
            dive = Dive(from: target, to: min(1.2, max(-1.2, keeper - direction * 0.9)), direction: -direction, time: -0.425)
        }
        sound = .kick
    }

    mutating func takeSound() -> Sound? {
        defer { sound = nil }
        return sound
    }

    /// The caller supplies foreground game time only. Limit integration
    /// steps to avoid tunnelling through the rim on dropped display frames.
    mutating func tick(_ seconds: Double, active: Bool) -> Bool {
        guard active, seconds > 0, phase != .done else { return false }
        let dt = min(seconds, 0.05)
        age += dt
        if phase == .celebrating && age >= (soccer ? 1.3 : 1.15) {
            phase = .done
            return true
        }
        if let current = dive {
            dive?.time += dt
            if current.time >= 1.4 { target = current.to; dive = nil }
        } else if !live && phase != .celebrating {
            if misses < 2 && phase != .deflected { clock += dt }
            target += (desired(at: clock) - target) * min(1, dt * (soccer ? 5 : 6))
        }
        switch phase {
        case .arriving, .returning:
            let duration = live ? (phase == .returning ? 0.62 : 0.40)
                                : soccer ? (misses == 0 ? 0.7 : 0.8) : (misses == 0 ? 0.55 : 0.6)
            let k = min(1, age / duration)
            let home = SportCamera(size: .zero, soccer: soccer).home
            ball = home + (start - home) * pow(1 - k, 3)
            if soccer { ball.y += abs(sin(k * 2 * .pi)) * 0.12 * (1 - k) }
            spin += dt * (start.x > 0 ? -9 : 9)
            if k >= 1 { phase = .ready; age = 0; feedback = "" }
        case .flying, .deflected, .celebrating:
            if soccer { moveSoccer(dt) }
            else {
                spin -= dt * 10
                let steps = Int(ceil(dt / 0.004))
                for _ in 0..<steps { moveBasket(dt / Double(steps)) }
                if phase == .flying && (bounces >= 2 || age > 3.2 || ball.z > 4.45 || ball.z < -1 || abs(ball.x) > 5) {
                    misses += 1
                    feedback = misses >= 3 ? "Nearly!" : "So close!"
                    bringBack()
                }
            }
        case .ready, .done: break
        }
        return false
    }

    private mutating func moveBasket(_ dt: Double) {
        let previous = ball
        velocity.y -= 9.8 * dt
        ball += velocity * dt
        if phase == .celebrating {
            if ball.y > 2.5 {
                velocity.x = (velocity.x + (target - ball.x) * 30 * dt) * (1 - 3 * dt)
                velocity.z = (velocity.z + (2.7 - ball.z) * 30 * dt) * (1 - 3 * dt)
                velocity.y *= 1 - 2.4 * dt
            }
            return
        }
        if previous.z <= 3.03 && ball.z > 3.03 && abs(ball.x - target) < 0.9 && (2.8...4.1).contains(ball.y) {
            ball.z = 3.03
            velocity.z *= -0.55
            board = true
            sound = .clank
        }
        let dx = ball.x - target, dz = ball.z - 2.7
        let radius = hypot(dx, dz)
        // At dead center every point on the ring is equally near. Picking
        // its right edge avoids treating the center itself as solid metal.
        let nearest = radius < 0.000001 ? SIMD3(target + 0.30, 3.05, 2.7)
            : SIMD3(target + dx * 0.30 / radius, 3.05, 2.7 + dz * 0.30 / radius)
        let delta = ball - nearest
        let distance = sqrt((delta * delta).sum())
        if distance < 0.144 && distance > 0 {
            let normal = delta / distance
            let incoming = (velocity * normal).sum()
            if incoming < 0 {
                velocity -= normal * (1.5 * incoming)
                rim = true
                if incoming < -0.8 { sound = .clank }
            }
            ball += normal * (0.144 - distance)
        }
        if previous.y >= 3.05 && ball.y < 3.05 && velocity.y < 0 && radius < 0.258 {
            score(board ? "Bank shot!" : rim ? "It’s in!" : "SWISH!")
        } else if ball.y < 0.12 && velocity.y < 0 {
            ball.y = 0.12
            velocity *= [0.8, -0.5, 0.8]
            bounces += 1
            sound = .bounce
        }
    }

    private mutating func moveSoccer(_ dt: Double) {
        switch phase {
        case .flying:
            let k = min(1, age / (kick == .goal ? 0.85 : 0.85 * 5.85 / 6.3))
            ball = start + (destination - start) * k
            ball.x -= bend * 2 * k * (1 - k)
            ball.y += loft * 4 * k * (1 - k)
            spin += dt * 14
            guard k >= 1 else { return }
            if kick == .goal {
                score(bend != 0 ? "Curve kick!" : abs(ball.x) > 1.5 && (!live || ball.y > 1.2) ? "Top corner!" : "GOAL!")
                velocity.y = 0.5
            } else {
                phase = .deflected
                age = 0
                if kick == .save {
                    velocity = [(ball.x - target) * 2, 2.6, -3.2]
                    feedback = misses == 0 ? "Saved!" : "Saved again!"
                    sound = .save
                } else {
                    velocity = [ball.x * 0.6, 1.2, 2.5]
                    feedback = kick == .high ? "Too high!" : "Just wide!"
                    sound = .whoosh
                }
                misses += 1
                if misses == 2 { napSide = target >= 0 ? 1 : -1 }
            }
        case .deflected:
            velocity.y -= 9.8 * dt
            ball += velocity * dt
            spin += dt * 6
            if ball.y < 0.11 {
                ball.y = 0.11
                velocity *= [0.8, -0.45, 0.8]
                if velocity.y > 0.6 { sound = .bounce }
            }
            if age >= 1 { bringBack() }
        case .celebrating:
            velocity.y -= 9.8 * dt
            ball.y = max(0.11, ball.y + velocity.y * dt)
            ball.z = min(7.02, ball.z + dt * 1.2)
        default: break
        }
    }

    private mutating func score(_ message: String) {
        impact = ball
        phase = .celebrating
        feedback = message
        sound = soccer ? .net : .swish
        age = 0
    }

    private mutating func bringBack() {
        phase = .returning
        age = 0
        start = soccer ? [min(2.2, max(-2.2, ball.x)), 0.11, min(5.3, max(2, ball.z))]
                       : [min(1.2, max(-1.2, ball.x)), -0.35, 0.3]
        ball = start
    }
}
