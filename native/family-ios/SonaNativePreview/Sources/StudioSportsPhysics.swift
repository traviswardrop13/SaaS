#if DEBUG || SONA_STUDIO
import Foundation

// Arena coordinates are in points on a 360 x 240 field. Neither the player's
// device size nor changes in display refresh rate alter the simulation.
struct SportPoint: Equatable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    static let zero = SportPoint(0, 0)
    static func + (a: Self, b: Self) -> Self { Self(a.x + b.x, a.y + b.y) }
    static func - (a: Self, b: Self) -> Self { Self(a.x - b.x, a.y - b.y) }
    static func * (p: Self, scale: Double) -> Self { Self(p.x * scale, p.y * scale) }
    func dot(_ b: Self) -> Double { x * b.x + y * b.y }
    var length: Double { hypot(x, y) }
    var unit: Self { length > 0.0001 ? self * (1 / length) : Self(0, -1) }
    func mix(_ to: Self, _ fraction: Double) -> Self { self + (to - self) * fraction }
    func distance(from a: Self, to b: Self) -> Double {
        let delta = b - a
        let t = (self - a).dot(delta) / max(0.00001, delta.dot(delta))
        return (self - a.mix(b, max(0, min(1, t)))).length
    }
}

struct StudioSportCourse {
    enum Kind: String, CaseIterable { case putt, bowling, volley, skate, hoops }
    let kind: Kind
    let seed, goal, variant: Int
    let obstacle: String
    let easy, tricky: Bool

    init(kind: Kind, seed: Int, goal: Int, variant: Int, obstacle: String, difficulty: String, simple: Bool) {
        self.kind = kind
        self.seed = seed
        self.goal = min(5, max(2, goal))
        self.variant = min(2, max(0, variant))
        self.obstacle = obstacle
        easy = simple || difficulty == "easy"
        tricky = !easy && difficulty == "tricky"
    }

    // Stateless: retrying a hole, resizing or entering the background cannot
    // consume another random value and change the child's course.
    func sample(_ round: Int, _ slot: Int = 0) -> Double {
        var bits = UInt64(truncatingIfNeeded: seed &+ (round &* 41) &+ (slot &* 809)) &+ 0x9e3779b97f4a7c15
        bits = (bits ^ (bits >> 30)) &* 0xbf58476d1ce4e5b9
        bits = (bits ^ (bits >> 27)) &* 0x94d049bb133111eb
        return Double((bits ^ (bits >> 31)) & 0xffff) / 65536
    }

    func breeze(_ round: Int) -> Double {
        guard !easy, obstacle == "wind" || obstacle == "current" else { return 0 }
        return (sample(round, 12) > 0.5 ? 1 : -1) * (tricky ? 1.25 : 1)
    }
}

// MARK: Mini golf

struct SportPutt {
    struct Bumper {
        let point: SportPoint
        let radius: Double
    }
    let course: StudioSportCourse
    private(set) var score = 0
    private(set) var strokes = 0
    private(set) var ball = SportPoint.zero
    private(set) var aim = SportPoint.zero
    private(set) var velocity = SportPoint.zero
    private(set) var cup = SportPoint.zero
    private(set) var bumpers = [Bumper]()
    private(set) var sunk = 0.0
    private(set) var caddy = SportPoint.zero
    private(set) var rebounds = 0
    private var guided = false
    static let radius = 8.0
    private static let friction = 442.0
    var catchRadius: Double { course.easy ? 17 : (course.tricky ? 11 : 14) }
    var moving: Bool { velocity != .zero || sunk > 0 }
    var ready: Bool { !moving && score < course.goal && (ball - aim).length > 0.1 }

    init(_ course: StudioSportCourse) {
        self.course = course
        setUp()
    }

    private mutating func setUp() {
        strokes = 0
        rebounds = 0
        let forward = ((course.seed &+ score) & 1) == 0
        ball = SportPoint(forward ? 48 : 312, 68 + course.sample(score) * 119)
        cup = SportPoint(forward ? 312 : 48, 70 + course.sample(score, 1) * 107)
        let clear = course.easy || course.obstacle == "none"
        let count = clear ? 0 : (course.variant == 0 && course.obstacle != "rocks" ? 1 : 2)
        bumpers = (0..<count).map { i in
            let x = count == 1 ? 180 : (i == 0 ? 133.0 : 227.0)
            let onLine = ball.mix(cup, (x - ball.x) / (cup.x - ball.x))
            let shift = course.variant == 2 && i == 1 ? 37.0 : course.sample(score, 2 + i) * 26 - 13
            let radius = course.tricky ? 26.0 : 21.0
            return Bumper(point: SportPoint(x, min(165, max(89, onLine.y + shift))), radius: radius)
        }
        aim = cup
        if course.easy || guided { suggest() }
        // Put the caddy beside the fairway, away from the opening shot.
        let path = guide() + [cup, ball]
        func room(_ spot: SportPoint) -> Double {
            path.reduce(400) { min($0, ($1 - spot).length) }
        }
        let choices = [SportPoint(47, 55), .init(47, 193), .init(312, 55), .init(312, 193)]
            .filter { $0.x != 312 || cup.x != 312 || $0.y > cup.y }
            .filter { $0.x != 47 || cup.x != 48 || $0.y > cup.y }
        caddy = choices.max { room($0) < room($1) } ?? SportPoint(47, 193)
    }

    mutating func point(at p: SportPoint) {
        guard !moving && score < course.goal else { return }
        if (p - cup).length < 23 { aim = cup }
        else { aim = SportPoint(max(0, min(360, p.x)), max(0, min(240, p.y))) }
    }

    func clear(from start: SportPoint, to end: SportPoint) -> Bool {
        bumpers.allSatisfy { bumper in
            // A settled ball resting against a bumper can always move away.
            let spacing = min((bumper.point - start).length - 0.001, bumper.radius + Self.radius + 2)
            return bumper.point.distance(from: start, to: end) >= spacing
        }
    }

    // Shortest clear route through tangent points and the two side fairways.
    // Only the next landing spot is suggested. The player still takes the shot.
    mutating func suggest() {
        guard !moving && score < course.goal else { return }
        guided = true
        if clear(from: ball, to: cup) { aim = cup; return }
        var stops = [ball, cup]
        for bumper in bumpers {
            for i in 0..<12 {
                let theta = Double(i) * .pi / 6
                stops.append(bumper.point + SportPoint(cos(theta), sin(theta)) * (bumper.radius + Self.radius + 7))
            }
        }
        var distances = [Double](repeating: .infinity, count: stops.count)
        var first = [Int](repeating: 1, count: stops.count)
        var frontier = Set(stops.indices)
        distances[0] = 0
        while let next = frontier.min(by: { (distances[$0], $0) < (distances[$1], $1) }) {
            frontier.remove(next)
            if next == 1 { break }
            for i in frontier {
                // Prefer a slightly longer route over an extra stroke.
                let distance = distances[next] + (stops[i] - stops[next]).length + 60
                if distance < distances[i], clear(from: stops[next], to: stops[i]) {
                    first[i] = next == 0 ? i : first[next]
                    distances[i] = distance
                }
            }
        }
        aim = stops[first[1]]
    }

    mutating func putt() {
        guard ready else { return }
        let delta = aim - ball
        // Constant rolling friction. A clear shot stops exactly at the marker.
        velocity = delta.unit * sqrt(2 * Self.friction * delta.length)
        strokes += 1
        rebounds = 0
    }

    mutating func tick(_ dt: Double) {
        if sunk > 0 {
            sunk = max(0, sunk - dt)
            if sunk == 0 && score < course.goal { setUp() }
            return
        }
        guard velocity != .zero else { return }
        let speed = velocity.length
        let next = max(0, speed - Self.friction * dt)
        let direction = velocity.unit
        ball = ball + direction * ((speed + next) * 0.5 * min(dt, speed / Self.friction))
        velocity = direction * next
        if (ball - cup).length <= catchRadius {
            ball = cup
            velocity = .zero
            sunk = 0.66
            score += 1
            return
        }
        if ball.x < 20 || ball.x > 340 {
            ball.x = max(20, min(340, ball.x))
            velocity.x *= -0.76
            rebounds += 1
        }
        if ball.y < 30 || ball.y > 220 {
            ball.y = max(30, min(220, ball.y))
            velocity.y *= -0.76
            rebounds += 1
        }
        for bumper in bumpers {
            let offset = ball - bumper.point
            let radius = bumper.radius + Self.radius
            if offset.length <= radius {
                let normal = offset.unit
                ball = bumper.point + normal * (radius + 0.05)
                let approach = velocity.dot(normal)
                if approach < 0 {
                    let spin = course.breeze(score) * 0.23
                    velocity = (velocity - normal * (1.65 * approach)) + SportPoint(-normal.y, normal.x) * (spin * approach)
                    rebounds += 1
                }
            }
        }
        if velocity == .zero {
            aim = cup
            if guided || strokes >= 3 || course.easy { suggest() }
        }
    }

    // Draw the actual bank off a cushion, including any windmill spin.
    func guide() -> [SportPoint] {
        guard ready else { return [] }
        var ghost = self
        ghost.putt()
        var points = [ball]
        for _ in 0..<160 {
            ghost.tick(1.0 / 120)
            if (ghost.ball - points[points.count - 1]).length > 9 { points.append(ghost.ball) }
            if ghost.velocity == .zero { break }
        }
        points.append(ghost.ball)
        return points
    }
}

// MARK: Bowling

struct SportBowling {
    struct Pin {
        var point: SportPoint
        var velocity = SportPoint.zero
        var angle = 0.0
        var spin = 0.0
        var down = false
    }

    let course: StudioSportCourse
    private(set) var pins: [Pin]
    private(set) var ball = SportPoint(180, 209)
    private(set) var velocity = SportPoint.zero
    private(set) var aim = SportPoint(180, 89)
    private(set) var curve = 0
    private(set) var time = 0.0
    private(set) var rolling = false
    private(set) var rolls = 0
    private(set) var lastHit = 0
    private(set) var pocket = false
    private var acceleration = 0.0
    private var guided = false
    static let radius = 16.0
    static let pinRadius = 10.0
    var score: Int { pins.reduce(0) { $0 + ($1.down ? 1 : 0) } }
    var standing: [SportPoint] { pins.compactMap { $0.down ? nil : $0.point } }
    var spin: Double {
        let bend = course.easy ? 280.0 : (course.tricky ? 690 : 540)
        return Double(curve) * bend + course.breeze(rolls) * 57
    }
    var speed: Double { 240 + max(0, 172 - aim.y) * 1.3 }
    var launch: SportPoint {
        let flight = (ball.y - aim.y) / speed
        let vx = (aim.x - ball.x) / max(flight, 0.01) - spin * 0.5 * flight
        return SportPoint(vx, -speed)
    }

    init(_ course: StudioSportCourse) {
        self.course = course
        let offset = (course.sample(0) - 0.5) * 34
        let mirror = course.sample(0, 1) < 0.5 ? -1.0 : 1.0
        let rack: [SportPoint]
        switch course.variant {
        case 1: rack = [.init(0, 50), .init(-46, 54), .init(46, 54), .init(-69, 94), .init(69, 94)]
        case 2: rack = [.init(-27, 108), .init(0, 81), .init(27, 54), .init(-52, 55), .init(51, 106)]
        default: rack = [.init(0, 105), .init(-17, 77), .init(17, 77), .init(-34, 49), .init(34, 49)]
        }
        pins = rack.prefix(course.goal).map { p in
            Pin(point: SportPoint(180 + p.x * mirror + offset, p.y + course.sample(1) * 9))
        }
        if course.easy { aim = pins[0].point }
    }

    mutating func point(at p: SportPoint) {
        guard !rolling && !standing.isEmpty else { return }
        let near = standing.min { ($0 - p).length < ($1 - p).length }
        if let pin = near, (pin - p).length < (course.easy ? 54 : 24) { aim = pin }
        else { aim = SportPoint(max(70, min(290, p.x)), max(35, min(151, p.y))) }
    }

    mutating func lineUp() {
        guided = true
        if !rolling, let target = standing.first { aim = target }
    }

    mutating func nextPin() {
        let targets = standing.sorted { $0.x < $1.x }
        guard !rolling && !targets.isEmpty else { return }
        aim = targets[((targets.firstIndex(of: aim) ?? -1) + 1) % targets.count]
    }

    mutating func hook() {
        guard !rolling else { return }
        curve = curve == 1 ? -1 : curve + 1
    }

    func guide() -> [SportPoint] {
        guard !rolling && !standing.isEmpty else { return [] }
        var points = [SportPoint]()
        let targets = standing
        let direction = launch
        for i in 1...17 {
            let t = Double(i) * 10 / speed
            let p = ball + direction * t + SportPoint(spin * t * t / 2, 0)
            guard p.x > 68 && p.x < 292 else { break }
            if targets.contains(where: { ($0 - p).length < 15 }) { break }
            points.append(p)
        }
        return points
    }

    mutating func roll() {
        guard !rolling && !standing.isEmpty else { return }
        velocity = launch
        acceleration = spin
        time = 0
        rolling = true
        lastHit = 0
        pocket = false
        rolls += 1
    }

    private mutating func tip(_ i: Int, impulse: SportPoint) {
        let fresh = !pins[i].down
        pins[i].down = true
        pins[i].velocity = pins[i].velocity + impulse
        if fresh {
            lastHit += 1
            pins[i].spin = (impulse.x < 0 ? -1 : 1) * min(17, impulse.length / 12)
        }
    }

    mutating func tick(_ dt: Double) {
        guard rolling else { return }
        time += dt
        if ball.y > -20 {
            velocity.x += acceleration * dt / 2
            ball = ball + velocity * dt
            velocity.x += acceleration * dt / 2
            if ball.x < 79 || ball.x > 281 {
                if course.easy || course.obstacle == "rocks" {
                    ball.x = max(79, min(281, ball.x))
                    velocity.x *= -0.7
                    acceleration = 0
                } else {
                    pocket = true
                    ball.x = ball.x < 180 ? 53 : 307
                    velocity.x = 0
                    acceleration = 0
                }
            }
            for i in pins.indices where !pocket && !pins[i].down {
                let delta = pins[i].point - ball
                if delta.length < Self.pinRadius + Self.radius {
                    let normal = delta.unit
                    let force = max(0, normal.dot(velocity))
                    guard force > 0 else { continue }
                    // Heavier ball retains most of its momentum.
                    tip(i, impulse: normal * (force * 0.92) + velocity * 0.33)
                    velocity = velocity - normal * (force * 0.14)
                }
            }
        }
        // A sliding pin can carry momentum into another pin in the rack.
        for i in pins.indices where pins[i].down && pins[i].velocity.length > 1 {
            pins[i].point = pins[i].point + pins[i].velocity * dt
            pins[i].angle += pins[i].spin * dt
            pins[i].velocity = pins[i].velocity * exp(-4.3 * dt)
            pins[i].spin *= exp(-3.7 * dt)
            for j in pins.indices where !pins[j].down {
                let delta = pins[j].point - pins[i].point
                if delta.length < 2 * Self.pinRadius {
                    let force = delta.unit.dot(pins[i].velocity)
                    if force > 20 {
                        let impulse = delta.unit * (force * 0.72)
                        tip(j, impulse: impulse)
                        pins[i].velocity = pins[i].velocity - impulse
                    }
                }
            }
        }
        if time > 1.12 {
            rolling = false
            velocity = .zero
            ball = SportPoint(180, 209)
            if let pin = standing.first {
                if course.easy || guided || lastHit == 0 { aim = pin }
                else { aim = SportPoint(180, 89) }
            }
        }
    }
}

// MARK: Rally

struct SportVolley {
    let course: StudioSportCourse
    private(set) var score = 0
    private(set) var misses = 0
    private(set) var retrying = false
    private(set) var lane = 0
    private(set) var destination = 0
    private(set) var ball = SportPoint(180, 51)
    private(set) var paddleX = 180.0
    private(set) var phase = 0.0
    private(set) var waiting = true
    private(set) var returning = false
    private(set) var chosen = false
    private var start = SportPoint.zero

    var count: Int { course.easy ? 3 : (course.tricky ? 5 : 3 + course.variant % 2) }
    var width: Double { 320 / Double(count) }
    var marker: SportPoint { SportPoint(x(destination), 142) }
    var paddle: SportPoint { SportPoint(paddleX, 164) }
    var snapped: Bool { abs(paddleX - x(lane)) < 0.1 }
    var moving: Bool { !waiting || !snapped }
    var successful: Bool { returning && phase < 0.37 }
    func x(_ lane: Int) -> Double { 20 + width * (Double(lane) + 0.5) }
    func lane(at point: SportPoint) -> Int { min(count - 1, max(0, Int((point.x - 20) / width))) }

    init(_ course: StudioSportCourse) {
        self.course = course
        lane = count / 2
        paddleX = x(lane)
        destination = nextLane(from: lane)
    }

    private func nextLane(from position: Int) -> Int {
        if course.variant == 2 && score % 2 == 1 { return position >= count / 2 ? 0 : count - 1 }
        return (position + 1 + Int(course.sample(score) * Double(count - 1))) % count
    }

    mutating func move(to newLane: Int) {
        guard score < course.goal else { return }
        lane = min(count - 1, max(0, newLane))
        chosen = true
        if waiting {
            start = ball
            waiting = false
            returning = false
            phase = 0
        }
    }

    mutating func tick(_ dt: Double, waitForPlayer: Bool) {
        let gap = x(lane) - paddleX
        paddleX += max(-dt * 950, min(dt * 950, gap))
        guard !waiting else { return }
        let lift = 55 + course.sample(score, 4) * 27
        let loft = SportPoint(70 + course.sample(score, 5) * 220, 68)
        let hang = course.tricky ? 1.05 : 1.45
        phase = min(1, phase + dt / (returning ? 0.69 : hang))
        let lead = 4 * phase * (1 - phase)
        let side = course.breeze(score) * 18 + (course.variant == 1 ? 12 : 0)
        if returning {
            ball = start.mix(loft, phase) + SportPoint(-side * lead, -lift * lead)
            if phase >= 1 {
                returning = false
                if score == course.goal || (!chosen && (waitForPlayer || course.easy || retrying)) { waiting = true }
                start = ball
                phase = 0
            }
        } else {
            ball = start.mix(marker, phase) + SportPoint(side * lead, -lift * lead * 0.86)
            if phase >= 1 {
                // A late change of lane still counts if the child moved to
                // the correct spot before the bounce. Never score by waiting.
                if chosen && lane == destination {
                    score += 1
                    retrying = false
                    paddleX = x(lane)
                    returning = true
                    start = ball
                    if score < course.goal { destination = nextLane(from: lane) }
                } else {
                    misses += 1
                    retrying = true
                    ball = loft
                    waiting = true
                }
                chosen = false
                phase = 0
            }
        }
    }
}

// MARK: Skate park

struct SportSkate {
    enum State { case start, riding, linedUp, landing, braking, retry, finished }
    let course: StudioSportCourse
    private(set) var state = State.start
    private(set) var score = 0
    private(set) var misses = 0
    private(set) var retrying = false
    private(set) var travel = 0.0
    private(set) var speed = 0.0
    private(set) var lift = 0.0
    private(set) var velocity = 0.0
    private(set) var earned = false
    private(set) var spinning = false
    private(set) var spin = 0.0
    private(set) var jumps = 0
    private(set) var elapsed = 0.0
    private(set) var round = 0
    private(set) var buffered = false
    static let heroX = 74.0
    var height: Double { 70 + 31 * course.sample(round, 2) }
    var hang: Double { 0.82 + 0.13 * Double(course.variant) + 0.12 * course.sample(round, 3) }
    var gravity: Double { 8 * height / (hang * hang) }
    var target: SportPoint { SportPoint(277 - travel, track(203) - height - 30) }
    var board: SportPoint { SportPoint(Self.heroX, track(travel) - lift) }
    var jumpX: Double { target.x - speed * hang / 2 }
    var window: Double {
        // Slow runs have a shorter jump. Never paint a launch strip that
        // extends into the cone or outside of the collectible's reach.
        min(course.tricky ? 21 : 28, speed * hang / 2 - 26)
    }
    var inZone: Bool { abs(Self.heroX - jumpX) <= window }
    var moving: Bool { state == .riding || state == .landing || state == .braking }
    var airborne: Bool { lift > 0 || velocity > 0 }

    init(_ course: StudioSportCourse) {
        self.course = course
        speed = pace
    }

    private var pace: Double {
        let base = course.tricky ? 154.0 : (course.easy ? 96 : 126)
        return base + course.sample(round) * 19 + course.breeze(round) * 12
    }

    func track(_ distance: Double) -> Double {
        switch course.variant {
        case 1: return 193 + 8 * sin(distance / 40)
        case 2: return 193 - 16 * exp(-pow((distance - 125) / 38, 2))
        default: return 193
        }
    }

    mutating func ride() {
        switch state {
        case .start, .retry:
            state = .riding
            jumps = 0
            travel = 0
        case .riding, .linedUp:
            if airborne {
                if !spinning && velocity > 0 { spinning = true }
                return
            }
            if jumpX > Self.heroX + window {
                // Queue an early tap until the wheels reach the launch strip.
                buffered = true
                return
            }
            jump()
        case .landing, .braking, .finished: break
        }
    }

    private mutating func jump() {
        velocity = gravity * hang / 2
        buffered = false
        state = .riding
        jumps += 1
    }

    mutating func tick(_ dt: Double, waitForPlayer: Bool) {
        guard moving else { return }
        if state == .braking {
            elapsed += dt
            travel -= speed * 0.36 * dt
            if elapsed > 0.43 {
                state = .retry
                elapsed = 0
                travel = 0
            }
            return
        }
        if state == .landing {
            elapsed += dt
            travel += speed * dt
            if elapsed >= 0.5 {
                round = score
                speed = pace
                state = score == course.goal ? .finished : .start
                earned = false
                travel = 0
                jumps = 0
                elapsed = 0
            }
            return
        }
        travel += speed * dt
        if !airborne && jumps == 0 && jumpX <= Self.heroX {
            if buffered { jump() }
            else if inZone && (course.easy || waitForPlayer || retrying) {
                state = .linedUp
                return
            }
        }
        if airborne {
            lift += velocity * dt - gravity * dt * dt / 2
            velocity -= gravity * dt
            if spinning { spin = min(1, spin + dt / (hang * 0.41)) }
            let rider = board - SportPoint(0, 30)
            let reach = course.tricky ? 25.0 : 32.0
            if !earned && (rider - target).length <= reach {
                earned = true
                retrying = false
                score += 1
            }
            if lift <= 0 {
                lift = 0
                velocity = 0
                spin = 0
                spinning = false
                if earned { state = .landing; return }
            }
        }
        // Stop before the cone if we did not jump. A missed collectible
        // after a jump gets the same gentle restart with timing assistance.
        if !earned && !airborne && target.x < Self.heroX + 25 {
            misses += 1
            retrying = true
            state = .braking
            buffered = false
            lift = 0
            velocity = 0
            spin = 0
            spinning = false
        }
    }
}

// MARK: Basketball

struct SportHoops {
    let course: StudioSportCourse
    private(set) var score = 0
    private(set) var misses = 0
    private(set) var retrying = false
    private(set) var round = 0
    private(set) var meter = 0.0
    private(set) var direction = 1.0
    private(set) var ball = SportPoint.zero
    private(set) var velocity = SportPoint.zero
    private(set) var flight = 0.0
    private(set) var shooting = false
    private(set) var made = false
    private(set) var short: Bool?
    private(set) var bounces = 0
    private(set) var manual = false
    private var locked = false
    private var endTime = 0.0
    static let radius = 12.0
    static let gravity = 575.0
    var rim: SportPoint { SportPoint(266 + course.sample(round) * 24, 94 + course.sample(round, 1) * 37) }
    var start: SportPoint { SportPoint(69 + course.sample(round, 2) * 19, 154) }
    var halfWidth: Double { course.tricky ? 30 : (course.easy ? 40 : 35) }
    var netLeft: SportPoint { rim - SportPoint(halfWidth, 0) }
    var netRight: SportPoint { rim + SportPoint(halfWidth, 0) }
    var boardX: Double { netRight.x + 8 }
    var wind: Double { course.breeze(round) * 44 }
    var gravity: Double { Self.gravity + Double(course.variant) * 40 }
    var apex: Double { 42 + Double(course.variant) * 7 }
    var up: Double { sqrt(2 * gravity * (start.y - apex)) }
    var duration: Double { up / gravity + sqrt(2 * (rim.y - apex) / gravity) }
    var center: Double { 0.36 + course.sample(round, 4) * 0.28 }
    var zone: Double {
        // Shallow approaches need additional clearance at the front rim.
        // A release anywhere in the marked zone should always score.
        let descent = sqrt(2 * gravity * (rim.y - apex))
        let approach = (rim.x - start.x) / duration + wind * duration * 0.5
        let clearance = max(21, 2 + 16 * hypot(descent, approach) / descent)
        return (halfWidth - clearance) / factor
    }
    var factor: Double { course.tricky ? 153 : (course.easy ? 86 : 117) }
    var inside: Bool { abs(meter - center) <= zone }
    var lockedOn: Bool { locked || manual }
    var trajectory: SportPoint {
        let distance = rim.x - start.x + (meter - center) * factor
        return SportPoint(distance / duration - wind * duration / 2, -up)
    }

    init(_ course: StudioSportCourse) {
        self.course = course
        ball = start
        if course.easy { lineUp() }
    }

    mutating func lineUp() {
        guard !shooting else { return }
        meter = center
        locked = true
        manual = false
    }

    mutating func setPower(_ fraction: Double) {
        guard !shooting && score < course.goal else { return }
        meter = max(0, min(1, fraction))
        manual = true
        short = nil
        locked = false
    }

    func guide() -> [SportPoint] {
        guard !shooting && score < course.goal else { return [] }
        return (1...15).map { i in
            let time = duration * Double(i) / 15
            return start + trajectory * time + SportPoint(wind, gravity) * (0.5 * time * time)
        }
    }

    mutating func shoot() {
        guard !shooting && score < course.goal else { return }
        shooting = true
        made = false
        short = nil
        bounces = 0
        velocity = trajectory
        endTime = 2.3
        flight = 0
    }

    mutating func tick(_ dt: Double, waitForPlayer: Bool) {
        guard shooting else {
            guard score < course.goal && !manual else { return }
            if waitForPlayer || course.easy || retrying { lineUp() }
            if locked { return }
            meter += dt * direction * (course.tricky ? 0.79 : 0.51)
            if meter <= 0 || meter >= 1 {
                meter = max(0, min(1, meter))
                direction *= -1
            }
            return
        }

        flight += dt
        let previous = ball
        let acceleration = SportPoint(wind, gravity)
        ball = ball + velocity * dt + acceleration * (dt * dt * 0.5)
        velocity = velocity + acceleration * dt
        if !made {
            if ball.x >= boardX - Self.radius && ball.y < rim.y + 8 && ball.y > rim.y - 72 && velocity.x > 0 {
                ball.x = boardX - Self.radius
                velocity.x *= -0.69
                bounces += 1
            }
            for edge in [netLeft, netRight] {
                let offset = ball - edge
                let normal = offset.unit
                if offset.length < Self.radius + 3 && normal.dot(velocity) < 0 {
                    ball = edge + normal * (Self.radius + 3)
                    velocity = velocity - normal * (1.64 * normal.dot(velocity))
                    bounces += 1
                }
            }
            // Enter from above, between the two rims, after the release.
            if previous.y < rim.y && ball.y >= rim.y && velocity.y > 0 &&
                abs(ball.x - rim.x) < halfWidth - Self.radius {
                score += 1
                made = true
                retrying = false
                velocity.x *= 0.23
                velocity.y *= 0.64
                endTime = flight + 0.59
            }
        }
        if ball.y > 182 && velocity.y > 0 {
            ball.y = 182
            velocity.y *= -0.47
            velocity.x *= 0.6
            if !made { endTime = min(endTime, flight + 0.34) }
        }
        if flight >= endTime || ball.x > 384 || ball.x < -24 {
            shooting = false
            if !made {
                misses += 1
                retrying = true
                short = meter < center
            }
            round = score
            ball = start
            velocity = .zero
            manual = false
            locked = false
            meter = 0
            direction = 1
            if waitForPlayer || course.easy || retrying { lineUp() }
        }
    }
}
#endif
