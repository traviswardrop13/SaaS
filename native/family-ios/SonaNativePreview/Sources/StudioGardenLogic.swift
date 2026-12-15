#if DEBUG || SONA_STUDIO
import Foundation
import CoreGraphics

// These are toy rules only. They operate after a turn is unlocked and have
// no link to speech, account data or practice counts.
struct GardenPlan: Equatable {
    let goal, variant, layout: Int
    let obstacle: String
    let easy, hard: Bool
    let interests: [String]
    let hero: String
    private let salt: UInt64

    init(goal: Int, variant: Int, seed: Int, layout: Int, obstacle: String,
         difficulty: String, simple: Bool, interests: [String] = [], hero: String = "auto") {
        self.interests = interests
        self.hero = hero
        easy = simple || difficulty == "easy"
        hard = !easy && difficulty == "tricky"
        self.goal = max(2, min(easy ? 3 : 5, goal))
        self.variant = max(0, min(2, variant))
        self.layout = max(0, min(3, layout))
        self.obstacle = easy ? "none" : obstacle
        salt = UInt64(truncatingIfNeeded: seed) &* 17 &+ UInt64(self.layout * 3 + self.variant)
    }

    // Stable across launches, devices and Swift's randomized hash seeds.
    func shuffled<T>(_ items: [T], stream: Int) -> [T] {
        var items = items
        var state = salt &+ UInt64(truncatingIfNeeded: stream) &* 0x9e3779b97f4a7c15
        for i in stride(from: items.count - 1, to: 0, by: -1) {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            items.swapAt(i, Int((state >> 32) % UInt64(i + 1)))
        }
        return items
    }
}

enum GardenTouch {
    static func dropped(from start: CGPoint, to end: CGPoint, inside destination: CGRect) -> Bool {
        hypot(end.x - start.x, end.y - start.y) < 12 || destination.contains(end)
    }

    static func nearest(_ point: CGPoint, in points: [CGPoint], radius: CGFloat) -> Int? {
        var best: Int?
        var distance = radius
        for i in points.indices {
            let d = hypot(points[i].x - point.x, points[i].y - point.y)
            if d <= distance {
                best = i
                distance = d
            }
        }
        return best
    }
}

struct GardenPlots {
    let centers: [CGPoint]
    let width: CGFloat
    let basket: CGRect

    init(count: Int, layout: Int, size: CGSize) {
        let firstRow = count > 3 ? 2 : count
        centers = (0..<count).map { i in
            let rear = i < firstRow
            let row = rear ? firstRow : count - firstRow
            let column = rear ? i : i - firstRow
            let gap = size.width / CGFloat(row)
            let x = (CGFloat(column) + 0.5) * gap
            let y: CGFloat = count > 3 ? (rear ? 144 : 246) : (i.isMultiple(of: 2) ? 211 : 174)
            return CGPoint(x: layout.isMultiple(of: 2) ? x : size.width - x, y: y)
        }
        width = min(112, size.width * (count == 2 ? 0.37 : 0.285))
        basket = CGRect(x: size.width - 143, y: 0, width: 143, height: 103)
    }

    func bed(at point: CGPoint) -> Int? {
        centers.firstIndex { abs($0.x - point.x) <= width * 0.53 && abs($0.y - point.y) <= 49 }
    }

    func harvest(from start: CGPoint, to end: CGPoint) -> Int? {
        GardenTouch.dropped(from: start, to: end, inside: basket) ? bed(at: start) : nil
    }
}

enum GardenFood: String, CaseIterable {
    case apple, grapes, kiwi, lemon, orange, peach, pineapple, strawberry, watermelon
    case mushroom, carrot, pepper, cheese, pepperoni

    var art: String {
        switch self {
        case .carrot: return "game/snowman-carrot-v1"
        case .mushroom, .pepper, .cheese, .pepperoni: return "game/pizza-\(rawValue)-v1"
        default: return "fruit-" + rawValue
        }
    }
}

struct GardenKitchen: Equatable {
    enum Phase { case collect, mix, bake, serve, done }
    enum Style: String { case soup = "pizza soup", jam = "berry jam", punch = "fruit punch", pizza, sundae = "a sundae" }
    let style: Style
    private(set) var baked = false
    let plan: GardenPlan
    let order: [GardenFood]
    private(set) var tray: [GardenFood]
    private(set) var added = 0
    private(set) var rotation = 0.0
    private(set) var finished = false

    init(_ plan: GardenPlan) {
        self.plan = plan
        let favorites: [String: Style] = ["pizza": .pizza, "ice cream": .sundae, "candy": .sundae,
                                          "birthdays": .sundae, "fruit": plan.variant == 1 ? .jam : .punch]
        style = plan.interests.compactMap { favorites[$0] }.first ?? [.soup, .jam, .punch][plan.variant]
        let ingredients: [GardenFood]
        switch style {
        case .soup: ingredients = [.carrot, .mushroom, .pepper, .cheese, .pepperoni]
        case .jam, .sundae: ingredients = [.strawberry, .peach, .apple, .grapes, .watermelon]
        case .punch: ingredients = [.lemon, .orange, .pineapple, .kiwi, .strawberry]
        case .pizza: ingredients = [.pepperoni, .mushroom, .pepper, .pineapple]
        }
        var lineup = plan.shuffled(ingredients, stream: 1)
        if style == .pizza { lineup.insert(.cheese, at: 0) }
        order = Array(lineup.prefix(plan.goal))
        let amount = plan.easy ? plan.goal : plan.hard ? 5 : min(5, plan.goal + 1)
        tray = plan.shuffled(Array(lineup.prefix(amount)), stream: 2)
    }

    var dish: String { style.rawValue }
    var total: Int { order.count + (style == .pizza ? 3 : 2) }
    var progress: Int { added + (rotation >= targetRotation ? 1 : 0) + (baked ? 1 : 0) + (finished ? 1 : 0) }
    var next: GardenFood? { added < order.count ? order[added] : nil }
    var targetRotation: Double { .pi * (plan.easy ? 1.0 : plan.hard ? 3.0 : 2.0) }
    var phase: Phase {
        if finished { return .done }
        if style == .pizza && rotation < targetRotation { return .mix }
        if next != nil { return .collect }
        if style == .pizza && !baked { return .bake }
        return rotation < targetRotation ? .mix : .serve
    }

    mutating func add(_ food: GardenFood) -> Bool {
        guard phase == .collect, next == food else { return false }
        added += 1
        if plan.obstacle == "wind" && next != nil {
            // Keep the ingredients in play but change their positions.
            tray.append(tray.removeFirst())
        }
        return true
    }

    mutating func stir(from start: Double, to end: Double) {
        guard phase == .mix, start.isFinite, end.isFinite else { return }
        let arc = abs(atan2(sin(end - start), cos(end - start)))
        guard arc < .pi / 2 else { return }
        rotation = min(targetRotation, rotation + arc)
    }

    mutating func stirTap() -> Bool {
        guard phase == .mix else { return false }
        rotation = min(targetRotation, rotation + .pi / 2)
        return true
    }

    mutating func bake() -> Bool {
        guard phase == .bake else { return false }
        baked = true
        return true
    }

    mutating func serve() -> Bool {
        guard phase == .serve else { return false }
        finished = true
        return true
    }
}

struct GardenOrchard: Equatable {
    enum Tool { case clear, sow, water, pick }
    enum Bed { case soil, sprout, ripe, picked }
    let plan: GardenPlan
    let crops: [GardenFood]
    let garden: Int
    let orders: [Int]
    let stoneCount: Int
    private(set) var rocks: Set<Int>
    private(set) var beds: [Bed]
    private(set) var collected = [GardenFood]()

    init(_ plan: GardenPlan) {
        self.plan = plan
        let selection: [GardenFood]
        let favorites = ["pizza": 2, "fruit": 0, "jungle": 1, "beach": 1, "bunnies": 2]
        garden = plan.interests.compactMap { favorites[$0] }.first ?? plan.variant
        switch garden {
        case 0: selection = [.strawberry, .grapes, .apple, .peach, .orange]
        case 1: selection = [.lemon, .kiwi, .watermelon, .pineapple, .orange]
        default: selection = [.mushroom, .carrot, .pepper, .strawberry, .watermelon]
        }
        var plants = plan.shuffled(selection, stream: 10)
        let favorite: GardenFood? = plan.interests.contains("pizza") ? .pepper :
            plan.interests.contains("bunnies") ? .carrot : nil
        if let favorite, let index = plants.firstIndex(of: favorite) { plants.swapAt(index, 0) }
        crops = Array(plants.prefix(plan.goal))
        orders = plan.shuffled(Array(crops.indices), stream: 11)
        stoneCount = plan.obstacle == "rocks" ? max(1, plan.goal / 2) : 0
        rocks = Set(plan.shuffled(Array(crops.indices), stream: 12).prefix(stoneCount))
        beds = Array(repeating: .soil, count: plan.goal)
    }

    var tool: Tool {
        if !rocks.isEmpty { return .clear }
        if beds.contains(.soil) { return .sow }
        if beds.contains(.sprout) { return .water }
        return .pick
    }
    var ordered: Bool { !plan.easy && (plan.hard || plan.variant != 0 || plan.obstacle == "wind") }
    var finished: Bool { collected.count == crops.count }
    var request: Int? {
        guard tool == .pick && !finished else { return nil }
        return ordered ? orders[collected.count] : beds.firstIndex(of: .ripe)
    }
    var progress: Int {
        beds.reduce(stoneCount - rocks.count) { sum, bed in
            switch bed {
            case .soil: return sum
            case .sprout: return sum + 1
            case .ripe: return sum + 2
            case .picked: return sum + 3
            }
        }
    }

    // Taking the tool at the start of a stroke is important. A swipe which
    // waters the last plant must never pick the fruit on the same pass.
    mutating func touch(_ bed: Int, with tool: Tool) -> Bool {
        guard beds.indices.contains(bed), self.tool == tool else { return false }
        switch (tool, beds[bed]) {
        case (.clear, .soil):
            return rocks.remove(bed) != nil
        case (.sow, .soil):
            beds[bed] = .sprout
        case (.water, .sprout):
            beds[bed] = .ripe
        case (.pick, .ripe):
            guard !ordered || request == bed else { return false }
            beds[bed] = .picked
            collected.append(crops[bed])
        default: return false
        }
        return true
    }
}

struct GardenSalon: Equatable {
    enum Client { case buddy, puppy, monster, bear }
    let client: Client
    enum Tool { case sponge, rinse, comb }
    enum Hat: String, CaseIterable { case cap, bow, crown, tophat, sunhat, party, starclip }
    let plan: GardenPlan
    let routine: [Tool]
    let points: [CGPoint]
    let choices: [GardenFood]
    let snack: GardenFood
    let hats: [Hat]
    private(set) var stage = 0
    private(set) var clean = Set<Int>()
    private(set) var fed = false
    private(set) var hat: Hat?

    init(_ plan: GardenPlan) {
        self.plan = plan
        let pets: [String: Client] = ["puppies": .puppy, "monsters": .monster, "bears": .bear]
        let special = plan.interests.compactMap { pets[$0] }.first
        client = plan.hero == "auto" ? (special ?? .buddy) : .buddy
        if client == .puppy {
            routine = plan.easy ? [.sponge, .rinse] : [.sponge, .rinse, .comb]
        } else if plan.easy {
            routine = plan.variant == 2 ? [.comb] : [.sponge, .rinse]
        } else if plan.hard || ["rocks","wind"].contains(plan.obstacle) {
            routine = [.sponge, .rinse, .comb]
        } else {
            routine = [[.sponge, .rinse], [.sponge, .rinse, .comb], [.comb]][plan.variant]
        }
        // Keep the eyes and mouth visible, including the wide-eared buddies.
        let anchors = [CGPoint(x: 0.255, y: 0.19), CGPoint(x: 0.745, y: 0.19),
                       CGPoint(x: 0.29, y: 0.60), CGPoint(x: 0.71, y: 0.60),
                       CGPoint(x: 0.50, y: 0.81)]
        points = Array(plan.shuffled(anchors, stream: 21).prefix(plan.goal))
        let snacks: [GardenFood] = [.apple, .carrot, .strawberry, .watermelon]
        let options = plan.shuffled(snacks, stream: 22)
        snack = options[0]
        choices = plan.shuffled(Array(options.prefix(plan.easy ? 2 : plan.hard ? 4 : 3)), stream: 23)
        hats = Array(plan.shuffled(Hat.allCases, stream: 24).prefix(3))
    }

    var tool: Tool? { routine.indices.contains(stage) ? routine[stage] : nil }
    var finished: Bool { hat != nil }
    var progress: Int { stage * points.count + clean.count + (fed ? 1 : 0) + (finished ? 1 : 0) }
    var total: Int { points.count * routine.count + 2 }

    func spots(in face: CGRect, buddy: String) -> [CGPoint] {
        // Narrow bodies and high ears need a closer fit than the round octopus.
        let tall = ["bunny","bee","unicorn"].contains(buddy)
        let wide = ["octopus","frog","penguin"].contains(buddy)
        return points.map { point in
            let outerEar = client == .puppy && point.y < 0.3
            let scale: CGFloat = outerEar ? 1.15 : tall ? 0.70 : wide ? 1 : 0.86
            let y = tall && point.y < 0.3 ? point.y + 0.06 : point.y
            return CGPoint(x: face.midX + (point.x - 0.5) * face.width * scale,
                           y: face.minY + y * face.height)
        }
    }

    mutating func clean(_ spot: Int, with tool: Tool) -> Bool {
        guard self.tool == tool, points.indices.contains(spot), clean.insert(spot).inserted else { return false }
        if clean.count == points.count {
            stage += 1
            clean.removeAll()
        }
        return true
    }

    mutating func feed(_ food: GardenFood) -> Bool {
        guard tool == nil, !fed, food == snack else { return false }
        fed = true
        return true
    }

    mutating func dress(_ hat: Hat) -> Bool {
        guard fed, !finished, hats.contains(hat) else { return false }
        self.hat = hat
        return true
    }
}

struct GardenLagoon: Equatable {
    enum Phase { case aim, diving, net, miss, done }
    enum Fish: String, CaseIterable {
        case clownfish, angelfish, pufferfish, seahorse, jellyfish, octopus, turtle, shark, dolphin, whale
    }
    let plan: GardenPlan
    let swimmers: [Fish]
    let requests: [Fish]
    private(set) var count = 0
    private(set) var time = 0.0
    private(set) var phase = Phase.aim
    private(set) var castX = 0.5
    private(set) var depth = 0.0

    init(_ plan: GardenPlan) {
        self.plan = plan
        let favorites: [String: Fish] = ["whales": .whale, "dolphins": .dolphin, "turtles": .turtle,
                                        "sharks": .shark, "octopuses": .octopus, "fish": .clownfish]
        var species = [Fish]()
        for fish in plan.interests.compactMap({ favorites[$0] }) where !species.contains(fish) {
            species.append(fish)
        }
        let requested = !species.isEmpty
        for fish in plan.shuffled(Fish.allCases, stream: 31) where !species.contains(fish) {
            species.append(fish)
        }
        let number = plan.easy ? 2 : 3
        swimmers = Array(species.prefix(number))
        var route = [Fish]()
        while route.count < plan.goal {
            var batch = plan.shuffled(Array(species.prefix(number)), stream: 32 + route.count)
            if route.isEmpty, requested, let i = batch.firstIndex(of: species[0]) {
                batch.swapAt(0, i)
            } else if batch.first == route.last { batch.swapAt(0, 1) }
            route += batch
        }
        requests = Array(route.prefix(plan.goal))
    }
    var target: Fish? { requests.indices.contains(count) ? requests[count] : nil }
    var finished: Bool { phase == .done }
    var drift: Double {
        guard !plan.easy, plan.obstacle == "current" else { return 0 }
        return (plan.layout.isMultiple(of: 2) ? -0.048 : 0.048) * depth
    }
    var netX: Double { max(0.06, min(0.94, castX + drift)) }

    func position(of fish: Fish) -> CGPoint {
        guard let rank = swimmers.firstIndex(of: fish) else { return .zero }
        let lane = (rank + count) % swimmers.count
        let center = (Double(lane) + 0.5) / Double(swimmers.count)
        let wave = time * (plan.hard ? 1.32 : 0.86) + Double(rank * 2 + plan.layout)
        let standoff = [0.55, 0.70, 0.40][(rank + plan.layout) % 3]
        let base = plan.variant == 0 ? 0.56 : standoff
        // Distinct lanes leave a guaranteed touch target even at small widths.
        return CGPoint(x: center + (plan.easy ? 0 : 0.053 * sin(wave)),
                       y: base + (plan.easy ? 0 : 0.058 * cos(wave * 0.92)))
    }

    mutating func cast(start: CGPoint, end: CGPoint, width: CGFloat) -> Bool {
        guard width > 0, width.isFinite, end.x.isFinite else { return false }
        var x = min(0.90, max(0.10, end.x / width))
        // Snap a tap to the swimmer. A drag keeps the child's chosen heading.
        if hypot(end.x - start.x, end.y - start.y) < 12 {
            let positions = swimmers.map { position(of: $0).x }
            if let closest = positions.min(by: { abs($0 - x) < abs($1 - x) }),
               abs(closest - x) * width <= 42 { x = closest }
        }
        return cast(x: x)
    }

    mutating func cast(x: Double) -> Bool {
        guard phase == .aim, x.isFinite, (0...1).contains(x) else { return false }
        castX = x
        depth = 0
        phase = .diving
        return true
    }

    // Only a cast can start a dive. A net full of fish waits for the child
    // to lift it, even when the app returns from a long background pause.
    mutating func tick(_ elapsed: Double, still: Bool = false) {
        guard elapsed.isFinite, elapsed > 0, phase == .aim || phase == .diving else { return }
        let dt = min(elapsed, 0.1)
        if !still { time += dt }
        guard phase == .diving, let target else { return }
        depth = min(0.95, depth + dt * (still ? 5 : 1.15))
        let fish = position(of: target)
        let withinReach = depth >= fish.y && depth - fish.y < 0.135
        if (withinReach || (still && depth >= fish.y)), abs(netX - fish.x) <= (plan.easy ? 0.17 : plan.hard ? 0.103 : 0.127) {
            phase = .net
            depth = fish.y
        } else if depth >= 0.95 {
            phase = .miss
        }
    }

    mutating func lift(start: CGPoint, end: CGPoint) -> Bool {
        guard start.y - end.y > 30 else { return false }
        return lift()
    }

    mutating func lift() -> Bool {
        guard phase == .net else { return false }
        count += 1
        phase = count == requests.count ? .done : .aim
        depth = 0
        return true
    }

    mutating func retry() -> Bool {
        guard phase == .miss else { return false }
        phase = .aim
        depth = 0
        return true
    }
}

enum GardenMold: String, CaseIterable { case flower, heart, star }
enum GardenGlaze: String, CaseIterable { case berry, chocolate, vanilla }
enum GardenStamp: String, CaseIterable { case buddy, picture, treasure }

struct GardenPastry: Equatable {
    enum Phase { case shape, pipe, stamp, done }
    let plan: GardenPlan
    let mold: GardenMold
    let pattern: [GardenGlaze]
    private(set) var phase = Phase.shape
    private(set) var flavor: GardenGlaze
    private(set) var dots = Set<Int>()
    private(set) var decoration: GardenStamp?
    static let sprinkleLimit = 64
    private(set) var sprinkles = [CGPoint]()

    init(_ plan: GardenPlan) {
        self.plan = plan
        let favorites: [String: GardenMold] = ["space": .star, "stars": .star, "magic": .star,
                                               "gardens": .flower, "bees": .flower, "butterflies": .flower,
                                               "princesses": .heart, "fairies": .heart, "puppies": .heart]
        mold = plan.interests.compactMap { favorites[$0] }.first ?? plan.shuffled(GardenMold.allCases, stream: 41)[0]
        let lineup = plan.shuffled(GardenGlaze.allCases, stream: 42)
        let colors = plan.easy ? 1 : plan.hard ? 3 : plan.variant + 1
        pattern = (0..<plan.goal).map { lineup[$0 % colors] }
        flavor = lineup[0]
    }
    var finished: Bool { phase == .done }

    mutating func cut(_ shape: GardenMold) -> Bool {
        guard phase == .shape, mold == shape else { return false }
        phase = .pipe
        return true
    }

    mutating func choose(_ flavor: GardenGlaze) {
        if phase == .pipe { self.flavor = flavor }
    }

    mutating func pipe(_ i: Int) -> Bool {
        guard phase == .pipe, pattern.indices.contains(i), pattern[i] == flavor,
              dots.insert(i).inserted else { return false }
        if dots.count == pattern.count { phase = .stamp }
        return true
    }

    // The pastry artwork and touch surface share a 228 point artboard.
    var dotsAt: [CGPoint] { pattern.indices.map(dot) }

    private func dot(_ index: Int) -> CGPoint {
        let count = pattern.count
        if mold == .heart {
            let locations = [
                CGPoint(x: 62, y: 78), CGPoint(x: 166, y: 78),
                CGPoint(x: 114, y: 173), CGPoint(x: 63, y: 128), CGPoint(x: 165, y: 128)
            ]
            return locations[index]
        }
        let shift: Double = mold == .star ? -.pi/2 : Double(plan.layout) * .pi / 5
        let angle = Double(index)/Double(count) * 2 * .pi + shift
        let distance: CGFloat = mold == .star && count == 5 ? 63 : 56
        return CGPoint(x: 114 + cos(angle) * distance, y: 114 + sin(angle) * distance)
    }

    mutating func sprinkle(at point: CGPoint) -> Bool {
        guard phase == .stamp, sprinkles.count < Self.sprinkleLimit,
              hypot(point.x - 114, point.y - 114) <= 89 else { return false }
        if let previous = sprinkles.last, hypot(previous.x - point.x, previous.y - point.y) < 7 { return false }
        sprinkles.append(point)
        return true
    }

    mutating func clearSprinkles() {
        if phase == .stamp { sprinkles.removeAll() }
    }

    mutating func stamp(_ stamp: GardenStamp) -> Bool {
        guard phase == .stamp else { return false }
        decoration = stamp
        phase = .done
        return true
    }
}
#endif
