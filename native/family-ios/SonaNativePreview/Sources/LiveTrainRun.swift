import Foundation

/// A stop has two child actions: brake inside the station, then board the
/// waiting friend. Holding the button alone never completes a stop.
struct LiveTrainRun {
    enum State { case waiting, driving, overshot, boarding, departing }

    static let station = 0.73
    static let departureTime = 0.55
    private(set) var lives = NativeArcadeLives()
    private(set) var state = State.waiting
    private(set) var started = false
    private(set) var progress = 0.0
    private(set) var distance = 0.0
    private(set) var stops = 0
    private(set) var drops = 0
    private(set) var retry = false
    private(set) var departure = 0.0
    private var elapsed = 0.0
    private var enteredRadius = 0.0

    func radius(help: Double) -> Double {
        let base = 0.135 - 0.008 * Double(min(stops / 2, 4))
        return max(enteredRadius, base + 0.085 * help + (retry ? 0.035 : 0))
    }

    func inStation(help: Double) -> Bool {
        abs(progress - Self.station) <= radius(help: help)
    }

    mutating func drive() {
        guard lives.hearts > 0, state == .waiting else { return }
        started = true
        state = .driving
    }

    /// True only at the instant of crossing the far end of the station.
    mutating func tick(_ dt: Double, speed: Double, help: Double) -> Bool {
        guard speed > 0, lives.hearts > 0 else { return false }
        if state == .departing {
            departure += dt
            if departure >= Self.departureTime {
                progress = 0
                state = .waiting
            }
            return false
        }
        guard state == .driving else { return false }
        elapsed += dt
        let travel = speed * dt * (retry ? 0.23 : 0.29)
        progress += travel
        distance += travel
        if inStation(help: help) {
            // A fading boost cannot pull the platform out from under the train.
            enteredRadius = radius(help: help)
        } else if progress > Self.station {
            state = .overshot
            _ = lives.miss(at: elapsed, protected: false)
            return true
        }
        return false
    }

    /// Releasing early is a safe pause. A missed platform requires a new hold.
    mutating func brake(help: Double) -> Bool {
        guard state == .driving, inStation(help: help) else {
            cancelDrive()
            return false
        }
        state = .boarding
        progress = Self.station
        return true
    }

    mutating func cancelDrive() {
        if state == .overshot {
            enteredRadius = 0
            progress = 0
            retry = true
            state = .waiting
        } else if state == .driving {
            state = .waiting
        }
    }

    mutating func accessibleStop() {
        drive()
        guard state == .driving else { return }
        distance += Self.station - progress
        progress = Self.station
        _ = brake(help: 0)
    }

    func doorRadius(trainWidth: Double, help: Double) -> Double {
        max(33, trainWidth * 0.10) * (1 + help * 0.65 + Double(min(drops, 2)) * 0.28)
    }

    mutating func board(distance: Double, trainWidth: Double, help: Double) -> Bool {
        guard state == .boarding else { return false }
        guard distance <= doorRadius(trainWidth: trainWidth, help: help) else {
            drops += 1
            return false
        }
        stops += 1
        drops = 0
        retry = false
        enteredRadius = 0
        departure = 0
        state = .departing
        return true
    }
}
