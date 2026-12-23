import Foundation
import CoreGraphics

/// The five authored door patterns in peekaboo.js. Each step is a swap of
/// slots, so a door keeps its identity even across successive finds.
struct DiscoveryShuffle {
    let start: Int
    let swaps: [(a: Int, b: Int)]

    init(turn: Int, round: Int) {
        let count = [1, 1, 2, 2, 3][turn % 5]
        start = ([1, 0, 2, 1, 2][turn % 5] + round) % 3
        var current = start
        var steps: [(Int, Int)] = []
        for i in 0..<count {
            let first = (current + 1) % 3, second = (current + 2) % 3
            if count == 3 && i == 1 {
                steps.append((min(first, second), max(first, second)))
                continue
            }
            var pick = (turn + round + i).isMultiple(of: 2) ? first : second
            if i == count - 1 && pick == start { pick = pick == first ? second : first }
            steps.append((min(current, pick), max(current, pick)))
            current = pick
        }
        swaps = steps
    }
}

/// Work in the original game's 440 x 520 design space. The gesture and the
/// painter ask for the same point, including while bubbles rise and bob.
struct DiscoveryCloud {
    struct Spot {
        let center: CGPoint
        let radius: Double
        let gold: Bool
    }
    static let ring = CGPoint(x: 150, y: 388)
    let spots: [Spot]

    init(wave: Int, count: Int, bonus: Bool) {
        var points: [Spot] = []
        if !bonus {
            let middle = CGPoint(x: 190 + wave * 53 % 90, y: 170 + wave * 37 % 60)
            points.append(Spot(center: middle, radius: 50, gold: true))
        }
        // Bounded deterministic scatter from bubbles.js. Release the gold one last.
        for attempt in 0..<600 where points.count < count {
            let i = points.count
            let radius = Double(37 + (i * 7 + attempt * 3 + wave * 5) % 7)
            let pad = radius + (bonus ? 18 : 16)
            let u = Double((attempt * 97 + i * 131 + wave * 61) % 1000) / 1000
            let v = Double((attempt * 61 + i * 173 + wave * 29) % 1000) / 1000
            let x = pad + u * (440 - 2 * pad), y = 10 + pad + v * (362 - 2 * pad)
            if attempt > 400 || points.allSatisfy({ hypot($0.center.x - x, $0.center.y - y) >= $0.radius + radius + 6 }) {
                points.append(Spot(center: CGPoint(x: x, y: y), radius: radius, gold: false))
            }
        }
        spots = points.reversed()
    }

    func rise(_ i: Int, age: Double, calm: Bool) -> Double {
        calm ? 1 : min(1, max(0, (age - 0.25 - Double(i) * 0.11) / 0.75))
    }

    func position(_ i: Int, age: Double, calm: Bool) -> Spot {
        let home = spots[i]
        if calm { return home }
        let e = 1 - pow(1 - rise(i, age: age, calm: calm), 3)
        let phase = Double(i) * 1.9
        let dx = sin(age * (0.7 + Double(i % 4) * 0.17) + phase) * Double(9 + i % 3 * 4)
        let dy = cos(age * (0.9 + Double(i % 3) * 0.21) + phase * 1.7) * Double(7 + i % 4 * 3)
        let x = Self.ring.x + (home.center.x + dx * e - Self.ring.x) * e
        let y = Self.ring.y + (home.center.y + dy * e - Self.ring.y) * e
        return Spot(center: CGPoint(x: x, y: y), radius: home.radius * (0.25 + 0.75 * e), gold: home.gold)
    }

    func hit(_ point: CGPoint, popped: Set<Int>, age: Double, calm: Bool, lateHelp: Bool = false) -> Int? {
        var nearest: Int?, distance = Double.infinity
        let reach = age >= 8 ? 1.6 : 1.22
        for i in spots.indices.reversed() where !popped.contains(i) && rise(i, age: age, calm: calm) >= 0.55 {
            let spot = position(i, age: age, calm: calm)
            let d = hypot(spot.center.x - point.x, spot.center.y - point.y)
            if d < distance && (lateHelp || age >= 15 || d <= spot.radius * reach + 6) {
                nearest = i
                distance = d
            }
        }
        return nearest
    }
}
