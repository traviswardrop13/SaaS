#if DEBUG || SONA_STUDIO
import Foundation

/// Owns a single sports stop. Progress is independent of speech practice.
/// Every action has a button equivalent. With reduced motion the *same* physics
/// advance to the next decision before presenting the next frame.
struct StudioSportsMatch {
    let course: StudioSportCourse
    private(set) var golf: SportPutt
    private(set) var pins: SportBowling
    private(set) var volley: SportVolley
    private(set) var skate: SportSkate
    private(set) var hoops: SportHoops
    private(set) var paused = false
    private(set) var reduce = false
    private(set) var accessible = false
    private(set) var assisted = false
    private var remainder = 0.0
    private static let step = 1.0 / 120

    init(_ configuration: StudioSportCourse) {
        course = configuration
        golf = SportPutt(configuration)
        pins = SportBowling(configuration)
        volley = SportVolley(configuration)
        skate = SportSkate(configuration)
        hoops = SportHoops(configuration)
    }

    var wait: Bool { reduce || accessible || assisted || course.easy }
    var score: Int {
        switch course.kind {
        case .putt: return golf.score
        case .bowling: return pins.score
        case .volley: return volley.score
        case .skate: return skate.score
        case .hoops: return hoops.score
        }
    }

    var moving: Bool {
        switch course.kind {
        case .putt: return golf.moving
        case .bowling: return pins.rolling
        case .volley: return volley.moving
        case .skate: return skate.moving
        case .hoops: return hoops.shooting || (!hoops.lockedOn && hoops.score < course.goal)
        }
    }

    var finished: Bool { score >= course.goal && !moving }
    var animating: Bool { moving && !paused && !reduce }
    var canAct: Bool {
        guard !paused && score < course.goal else { return false }
        switch course.kind {
        case .putt: return golf.ready
        case .bowling: return !pins.rolling
        case .volley: return true
        case .skate: return skate.state != .landing && skate.state != .braking
        case .hoops: return !hoops.shooting
        }
    }
    var canPoint: Bool {
        guard !paused && score < course.goal else { return false }
        switch course.kind {
        case .putt: return !golf.moving
        case .bowling: return !pins.rolling
        case .volley: return true
        case .skate: return false
        case .hoops: return !hoops.shooting
        }
    }

    mutating func configure(reduceMotion: Bool, accessible: Bool) {
        reduce = reduceMotion
        self.accessible = accessible
        if wait && course.kind == .hoops { hoops.lineUp() }
        if wait && course.kind == .putt { golf.suggest() }
        if wait && course.kind == .bowling { pins.lineUp() }
        settle()
    }

    mutating func togglePause() {
        guard !finished else { return }
        paused.toggle()
        remainder = 0
        settle()
    }

    mutating func useGuide() {
        guard !paused && !finished else { return }
        switch course.kind {
        case .putt: golf.suggest()
        case .bowling: pins.nextPin()
        case .hoops: hoops.lineUp()
        case .skate, .volley: assisted = true
        }
    }

    mutating func hook() {
        guard canAct && course.kind == .bowling else { return }
        pins.hook()
    }

    mutating func point(at point: SportPoint) {
        guard canPoint && point.x.isFinite && point.y.isFinite else { return }
        let p = SportPoint(max(0, min(360, point.x)), max(0, min(240, point.y)))
        switch course.kind {
        case .putt: golf.point(at: p)
        case .bowling: pins.point(at: p)
        case .volley: play(lane: volley.lane(at: p))
        case .hoops: hoops.setPower((p.x - 58) / 244)
        case .skate: break
        }
    }

    mutating func play(lane: Int? = nil) {
        guard canAct else { return }
        switch course.kind {
        case .putt: golf.putt()
        case .bowling: pins.roll()
        case .volley:
            guard let lane else { return }
            volley.move(to: lane)
        case .skate: skate.ride()
        case .hoops: hoops.shoot()
        }
        settle()
    }

    private mutating func tick() {
        switch course.kind {
        case .putt: golf.tick(Self.step)
        case .bowling: pins.tick(Self.step)
        case .volley: volley.tick(Self.step, waitForPlayer: wait)
        case .skate: skate.tick(Self.step, waitForPlayer: wait)
        case .hoops: hoops.tick(Self.step, waitForPlayer: wait)
        }
    }

    mutating func advance(_ elapsed: Double) {
        guard animating && elapsed.isFinite && elapsed > 0 else { return }
        // Never jump over a decision when a frame stalls.
        remainder += min(0.08, elapsed)
        while remainder >= Self.step {
            tick()
            remainder -= Self.step
        }
    }

    private mutating func settle() {
        guard reduce && !paused else { return }
        // The longest physical sequence is < 4 seconds, including retries.
        for _ in 0..<600 {
            if !moving { break }
            tick()
        }
    }
}
#endif
