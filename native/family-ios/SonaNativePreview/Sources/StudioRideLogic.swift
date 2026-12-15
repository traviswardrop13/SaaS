#if DEBUG || SONA_STUDIO
import Foundation

/// Local toy states. A puzzle cannot issue a speech receipt or advance a round.
struct StudioRideKit {
    let columns, rows: Int
    let tray: [Int]
    private(set) var placed: Set<Int> = []
    var count: Int { rows * columns }
    var solved: Bool { placed.count == count }

    init(level: Int, stage: Int = 0) {
        // Keep the chosen model for its entire story. Alternate cut direction
        // between builds, increasing challenge within the adult's chosen level.
        let across = stage.isMultiple(of: 2)
        if level == 0 {
            columns = across ? 2 : 1
            rows = across ? 1 : 2
        } else if level == 1 && stage < 2 {
            columns = 2
            rows = 2
        } else {
            columns = across ? 3 : 2
            rows = across ? 2 : 3
        }
        var order = Array(0..<(rows * columns)).shuffled()
        if order == order.sorted() { order.reverse() }
        tray = order
    }

    mutating func put(_ piece: Int, at slot: Int) {
        guard piece == slot, (0..<count).contains(piece) else { return }
        placed.insert(piece)
    }
}

struct StudioRideTrail {
    let columns, rows: Int
    let blocked: Set<Int>
    let stations: [Int]
    private(set) var route: [Int]
    private var scoreHistory = [0]
    var earned: Int { scoreHistory.last! }
    var current: Int { route.last! }
    var solved: Bool { earned == stations.count }
    var count: Int { columns * rows }

    init(level: Int, stage: Int = 0) {
        let w = 3 + level, h = level == 2 ? 4 : 3
        columns = w
        rows = h
        // A winding corridor crosses every column. Other cells are a mix
        // of passages and scenery. At least one path always stays open.
        var row = Int.random(in: 0..<h)
        route = [row * w]
        var passage = route
        var stops: [Int] = []
        for col in 1..<w {
            passage.append(row * w + col)
            let dest = (0..<h).filter { $0 != row }.randomElement()!
            while row != dest {
                row += row < dest ? 1 : -1
                passage.append(row * w + col)
            }
            stops.append(row * w + col)
        }
        stations = stops
        let outside = Set(0..<(w * h)).subtracting(passage).shuffled()
        blocked = Set(outside.prefix(level == 0 ? 0 : level + min(stage, 3)))
    }

    func neighbors(of cell: Int) -> [Int] {
        [cell - columns, cell - 1, cell + 1, cell + columns].filter {
            (0..<count).contains($0) && !blocked.contains($0) &&
            abs($0 % columns - cell % columns) + abs($0 / columns - cell / columns) == 1
        }
    }

    /// Returns only the first move, never walks it. Revisiting a cell is
    /// allowed, so any number of detours can be undone without a reset.
    var hint: Int? {
        guard !solved else { return nil }
        let goal = stations[earned]
        var visited = Set([current])
        var queue = [(current, current)]
        var index = 0
        while index < queue.count {
            let (cell, first) = queue[index]
            index += 1
            for next in neighbors(of: cell) where visited.insert(next).inserted {
                let step = cell == current ? next : first
                if next == goal { return step }
                queue.append((next, step))
            }
        }
        return nil
    }

    mutating func walk(_ cell: Int) {
        guard !solved, neighbors(of: current).contains(cell) else { return }
        if route.count == 96 { route.removeFirst(); scoreHistory.removeFirst() }
        route.append(cell)
        let score = earned + (cell == stations[earned] ? 1 : 0)
        scoreHistory.append(score)
    }

    mutating func undo() {
        guard !solved, route.count > 1 else { return }
        route.removeLast()
        scoreHistory.removeLast()
    }
}

struct StudioRideRace {
    let goals: [Int]
    let speed: Double
    private(set) var lane = 1
    private(set) var position: Double = 1
    private(set) var progress: Double = 0
    private(set) var distance: Double = 0
    private(set) var collected = 0
    private(set) var started = false
    var solved: Bool { collected == goals.count }
    var goal: Int? { solved ? nil : goals[collected] }
    var moving: Bool { !solved && started && (progress < 1 || position != Double(lane)) }

    init(level: Int, stage: Int = 0) {
        var last = 1
        let extra = level == 0 ? 0 : min(stage / 2, 5 - (3 + level))
        goals = (0..<(3 + level + extra)).map { _ in
            last = (0..<3).filter { $0 != last }.randomElement()!
            return last
        }
        speed = [0.48, 0.67, 0.92][level] + (level == 0 ? 0 : Double(stage) * 0.045)
    }

    mutating func steer(_ row: Int, instant: Bool) {
        guard !solved, (0..<3).contains(row) else { return }
        lane = row
        started = true
        if instant {
            position = Double(row)
            progress = 1
            checkArrival()
        }
    }

    /// Ease between lanes, coast up to a missed item and wait. New prizes
    /// always occupy a different lane, so coasting can never finish a game.
    mutating func tick(_ seconds: Double) {
        guard moving, seconds.isFinite, seconds > 0 else { return }
        let dt = min(0.06, seconds)
        let offset = Double(lane) - position
        position += abs(offset) < 0.012 ? offset : offset * (1 - exp(-dt * 13))
        let delta = min(1 - progress, speed * dt)
        distance += delta
        progress += delta
        checkArrival()
    }

    private mutating func checkArrival() {
        guard progress >= 1, lane == goal, position == Double(lane) else { return }
        collected += 1
        progress = 0
    }
}
#endif
