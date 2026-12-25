import CoreGraphics
import Foundation

// Gestures and drawings use the same geometry, including after a rotation.
private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
    hypot(a.x - b.x, a.y - b.y)
}

enum PicnicFruit: String, CaseIterable {
    case apple, orange, watermelon, strawberry, kiwi
}

struct PicnicLayout {
    let sideBySide: Bool
    let tray: CGRect
    let plateSize: CGFloat
    let echo: CGPoint
    let echoSize: CGFloat
    let wish: CGPoint
    let wishSize: CGFloat

    init(_ size: CGSize) {
        let w = size.width, h = size.height
        sideBySide = w > h * 1.25
        let mid = CGPoint(x: w * (sideBySide ? 0.739 : 0.5), y: h * (sideBySide ? 0.5 : 0.751))
        let width = min(sideBySide ? w * 0.49 : w * 0.96, h * (sideBySide ? 1.41 : 0.91))
        let height = min(h * (sideBySide ? 0.9 : 0.448), width * 0.77)
        tray = CGRect(x: mid.x - width / 2, y: mid.y - height / 2, width: width, height: height)
        plateSize = max(44, min(width * 0.248, height * 0.333))
        echoSize = min(w * (sideBySide ? 0.28 : 0.59), h * (sideBySide ? 0.69 : 0.431))
        echo = CGPoint(x: w * (sideBySide ? 0.175 : 0.364),
                       y: h * (sideBySide ? 0.88 : 0.532) - echoSize * 0.5)
        wishSize = min(echoSize * 0.66, w * (sideBySide ? 0.174 : 0.35))
        let belowHint = max(21, h * 0.053) + 25 + wishSize * 0.5
        wish = CGPoint(x: w * (sideBySide ? 0.375 : 0.759),
                       y: sideBySide ? h * 0.28 : max(h * 0.202, belowHint))
    }

    var beak: CGPoint { CGPoint(x: echo.x + echoSize * 0.039, y: echo.y + echoSize * 0.035) }

    func acceptsDrop(at point: CGPoint) -> Bool {
        distance(point, echo) <= echoSize * 0.56 || distance(point, wish) <= wishSize * 0.61
    }
}

struct PicnicWheel {
    struct Response {
        let fruit: PicnicFruit
        let served: Bool
        let origin: CGPoint
    }

    private var lives: NativeArcadeLives
    private var time = 0.0
    private(set) var started = false
    private(set) var score = 0
    private(set) var angle = 0.0
    private(set) var plates: [PicnicFruit] = [.orange, .apple, .watermelon]
    private(set) var request: PicnicFruit = .apple
    private(set) var response: Response?
    private(set) var age = 0.0
    var hearts: Int { lives.hearts }

    init(hearts: Int = 3) { lives = NativeArcadeLives(startingHearts: hearts) }

    func center(of fruit: PicnicFruit, in layout: PicnicLayout) -> CGPoint {
        let i = plates.firstIndex(of: fruit) ?? 0
        let a = angle + 2 * .pi * Double(i) / Double(plates.count)
        return CGPoint(x: layout.tray.midX + sin(a) * layout.tray.width * 0.334,
                       y: layout.tray.midY - cos(a) * layout.tray.height * 0.305)
    }

    // Grab the fruit under the finger at touch-down. A turning plate cannot
    // change that selection while a child is bringing it up to Echo.
    func pick(at point: CGPoint, in layout: PicnicLayout) -> PicnicFruit? {
        guard response == nil, hearts > 0 else { return nil }
        let closest = plates.min {
            distance(center(of: $0, in: layout), point) < distance(center(of: $1, in: layout), point)
        }
        guard let closest, distance(center(of: closest, in: layout), point) <= layout.plateSize * 0.62
        else { return nil }
        return closest
    }

    @discardableResult
    mutating func offer(_ fruit: PicnicFruit, from start: CGPoint, to end: CGPoint, in layout: PicnicLayout) -> Bool {
        guard hearts > 0, response == nil, plates.contains(fruit) else { return false }
        let tap = distance(start, end) <= max(15, layout.plateSize * 0.27)
        guard tap || layout.acceptsDrop(at: end) else { return false }
        started = true
        age = 0
        response = Response(fruit: fruit, served: fruit == request, origin: tap ? center(of: fruit, in: layout) : end)
        if fruit == request { score += 1 }
        else { _ = lives.miss(at: time, protected: score == 0) }
        return true
    }

    mutating func advance(dt: Double, speed: Double, stationary: Bool = false) {
        guard started, hearts > 0, dt > 0, speed > 0 else { return }
        time += dt
        if !stationary {
            let rate = 0.36 + 0.018 * Double(min(score, 18))
            angle = (angle + rate * dt * speed).truncatingRemainder(dividingBy: 2 * .pi)
        }
        // Charging a boost slows the tray, never the feedback or the next turn.
        guard let response else { return }
        age += dt
        guard age >= (response.served ? 0.68 : 0.84) else { return }
        self.response = nil
        guard response.served else { return }
        let count = score >= 10 ? 5 : (score >= 4 ? 4 : 3)
        if count > plates.count, let extra = PicnicFruit.allCases.filter({ !plates.contains($0) }).randomElement() {
            plates.append(extra)
            request = extra
        } else if let next = plates.filter({ $0 != request }).randomElement() {
            request = next
        }
    }
}

struct BubbleGroup: Identifiable {
    let id: Int
    let x: Double
    var y: Double
    let twins: Bool
    var value: Int { twins ? 2 : 1 }
}

struct BubbleLayout {
    let size: CGSize
    let diameter: CGFloat
    let gentle: Bool

    init(_ size: CGSize, gentle: Bool = false) {
        self.size = size
        self.gentle = gentle
        diameter = max(44, min(135, size.width * 0.226, size.height * 0.165))
    }

    func centers(_ group: BubbleGroup) -> [CGPoint] {
        let drift = gentle ? 0 : 0.038 * sin(group.y * 8 + Double(group.id))
        let gap = group.twins ? diameter * 0.63 : 0
        let margin = diameter * 0.54 + gap
        let x = min(size.width - margin, max(margin, size.width * (group.x + drift)))
        let y = size.height * group.y
        guard group.twins else { return [CGPoint(x: x, y: y)] }
        return [CGPoint(x: x - gap, y: y), CGPoint(x: x + gap, y: y)]
    }

    // Test the complete touch segment. Sampling its two endpoints alone skips
    // small bubbles when a quick swipe spans more than one screen update.
    func hit(_ group: BubbleGroup, from a: CGPoint, to b: CGPoint) -> Bool {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        func near(_ center: CGPoint, within radius: CGFloat) -> Bool {
            let projection = (center.x - a.x) * dx + (center.y - a.y) * dy
            let fraction = lengthSquared > 0 ? min(1, max(0, projection / lengthSquared)) : 0
            let point = CGPoint(x: a.x + fraction * dx, y: a.y + fraction * dy)
            return distance(center, point) <= radius
        }
        let targets = centers(group)
        if targets.contains(where: { near($0, within: diameter * 0.59) }) { return true }
        // The gold bridge is visible, so catching it counts too.
        guard group.twins else { return false }
        let bridge = CGPoint(x: (targets[0].x + targets[1].x) / 2, y: targets[0].y)
        return near(bridge, within: diameter * 0.20)
    }
}

struct BubbleMeadow {
    struct Burst: Identifiable {
        let group: BubbleGroup
        var age = 0.0
        var id: Int { group.id }
    }

    private let level: Int
    private var lives: NativeArcadeLives
    private var time = 0.0
    private var nextID = 4
    private var nextRow = 0.24
    private(set) var groups: [BubbleGroup]
    private(set) var bursts: [Burst] = []
    private(set) var score = 0
    private(set) var started = false
    private(set) var missedAt: Double?
    var hearts: Int { lives.hearts }
    var justMissed: Bool { missedAt.map { time - $0 < 0.5 } ?? false }

    init(level: Int = 1, hearts: Int = 3) {
        self.level = level
        lives = NativeArcadeLives(startingHearts: hearts)
        groups = [
            BubbleGroup(id: 0, x: 0.25, y: 0.25, twins: false),
            BubbleGroup(id: 1, x: 0.70, y: 0.46, twins: level >= 3),
            BubbleGroup(id: 2, x: 0.46, y: 0.67, twins: false)
        ]
        if level >= 2 { groups.append(BubbleGroup(id: 3, x: 0.78, y: 0.867, twins: false)) }
        nextRow = 1.035 - groups.last!.y
    }

    @discardableResult
    mutating func sweep(from start: CGPoint, to end: CGPoint, in layout: BubbleLayout) -> Int {
        guard hearts > 0 else { return 0 }
        let hits = groups.filter { layout.hit($0, from: start, to: end) }
        guard !hits.isEmpty else { return 0 }
        started = true
        groups.removeAll { group in hits.contains { $0.id == group.id } }
        bursts.append(contentsOf: hits.map { Burst(group: $0) })
        let count = hits.reduce(0) { $0 + $1.value }
        score += count
        return count
    }

    mutating func advance(dt: Double, speed: Double, stationary: Bool = false) {
        guard started, hearts > 0, dt > 0, speed > 0 else { return }
        time += dt
        for index in bursts.indices { bursts[index].age += dt }
        bursts.removeAll { $0.age > 0.38 }
        if groups.isEmpty {
            addGroup(at: stationary ? 0.48 : 0.83)
            nextRow = 0.205
        }
        guard !stationary else { return }
        let travel = dt * speed * 0.152
        for index in groups.indices { groups[index].y -= travel }
        if groups.contains(where: { $0.y < -0.08 }) {
            groups.removeAll { $0.y < -0.08 }
            if lives.miss(at: time, protected: false) { missedAt = time }
        }
        nextRow -= travel
        if nextRow <= 0 {
            addGroup(at: 1.035 + nextRow)
            nextRow += max(0.178, (level == 1 ? 0.229 : 0.204) - Double(score) * 0.0015)
        }
    }

    private mutating func addGroup(at y: Double) {
        let twins = nextID.isMultiple(of: level >= 3 ? 3 : 5)
        let x = Double.random(in: twins ? 0.31...0.69 : 0.17...0.83)
        groups.append(BubbleGroup(id: nextID, x: x, y: y, twins: twins))
        nextID += 1
    }
}
