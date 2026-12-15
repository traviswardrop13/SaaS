#if DEBUG || SONA_STUDIO
import Foundation

/// Deterministic play on a 360-point artboard. These states only answer
/// whether a motor turn is finished. They have no access to speech or credit.
struct QuestRules {
    let count: Int
    let variant: Int
    let easy: Bool
    let tricky: Bool
    let obstacle: String
    let layout: Int
    private let seed: UInt64

    init(_ level: StudioLevel, simple: Bool, difficulty: String) {
        easy = simple || difficulty == "easy"
        tricky = !simple && difficulty == "tricky"
        // A child's simplified controls take priority over the author's goal.
        // Easy adventures may still request their third step.
        count = simple ? 2 : min(easy ? 3 : 5, max(2, level.goal))
        variant = min(2, max(0, level.variant))
        layout = level.scene.layout
        obstacle = easy ? "none" : level.obstacle
        seed = UInt64(truncatingIfNeeded: level.seed) &* 0x9e3779b97f4a7c15
            ^ UInt64(truncatingIfNeeded: level.scene.key)
            ^ (UInt64(variant) << 32) ^ (UInt64(layout) << 48)
    }

    // Keep results stable across devices, even if Swift changes shuffle().
    struct Dice {
        var state: UInt64
        mutating func draw(_ limit: Int) -> Int {
            state &+= 0x9e3779b97f4a7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
            z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
            return Int((z ^ (z >> 31)) % UInt64(limit))
        }
    }
    var dice: Dice { Dice(state:seed) }
}

// MARK: - Crane

struct QuestCrane {
    struct Piece: Equatable, Identifiable {
        let id: String
        let x, y, width, height: Double
        init(_ id: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double) {
            self.id = id; self.x = x; self.y = y; self.width = width; self.height = height
        }
    }

    let pieces: [Piece]
    let count: Int
    let wind: Double
    let tolerance: Double
    private(set) var progress = 0
    private(set) var trolley = 180.0
    var solved: Bool { progress == count }
    var fixed: Int { pieces.count - count }
    var held: Piece? { solved ? nil : pieces[fixed + progress] }
    var hook: Double { trolley + wind }
    var aligned: Bool { held.map { abs($0.x-hook) <= tolerance } ?? false }

    init(_ rules: QuestRules) {
        var dice = rules.dice
        count = rules.count
        tolerance = rules.easy ? 33 : rules.tricky ? 12 : 20
        wind = rules.obstacle == "wind" ? (dice.draw(2) == 0 ? 15 : -15) : 0
        // Left and right are independent, but masonry must support the roof
        // and the bridge must be complete before the last cargo is placed.
        let offset = Double(dice.draw(33)) - 16
        let center = 180.0 + offset
        func pair(_ a: Piece, _ b: Piece, _ order: Int) -> [Piece] { order == 0 ? [a,b] : [b,a] }
        switch rules.variant {
        case 1:
            pieces = pair(Piece("pier-left",center-85,191,42,66),
                          Piece("pier-right",center+85,191,42,66),dice.draw(2))
                + pair(Piece("deck-left",center-70,152,142,29),
                       Piece("deck-right",center+70,152,142,29),dice.draw(2))
                + [Piece("train",center,114,155,57)]
        case 2:
            pieces = pair(Piece("robot-leg-left-v1",center-25,199,35,48),
                          Piece("robot-leg-right-v1",center+25,199,35,48),dice.draw(2))
                + [Piece("robot-torso-v1",center,159,94,73)]
                + pair(Piece("robot-arm-left-v1",center-59,160,48,58),
                       Piece("robot-arm-right-v1",center+59,160,48,58),dice.draw(2))
                + [Piece("robot-head-v1",center,109,95,60)]
        default:
            pieces = [Piece("castle-keep-v1",center,187,72,74)]
                + pair(Piece("castle-wall-left-v1",center-62,209,75,33),
                       Piece("castle-wall-right-v1",center+62,209,75,33),dice.draw(2))
                + pair(Piece("castle-tower-left-v1",center-109,177,48,100),
                       Piece("castle-tower-right-v1",center+109,177,48,100),dice.draw(2))
                + [Piece("castle-roof-v1",center,141,50,41)]
        }
        load()
    }

    private mutating func load() {
        guard let piece = held else { return }
        aim(piece.x < 180 ? 308 : 52)
    }

    mutating func aim(_ x: Double) {
        guard let piece = held, x.isFinite else { return }
        let margin = piece.width/2 + 4
        trolley = min(336,max(24,min(360-margin,max(margin,x)) - wind))
    }

    mutating func dragTrolley(_ x: Double) {
        // The trolley is what the finger moves. A crosswind displaces the hook.
        aim(x + wind)
    }

    mutating func nudge(_ sign: Int) { aim(hook + Double(sign) * (tolerance > 20 ? 32 : 18)) }

    @discardableResult
    mutating func drop() -> Bool {
        guard aligned else { return false }
        progress += 1
        load()
        return true
    }
}

// MARK: - Fossil workshop

struct QuestDig {
    struct Spot: Equatable {
        let center: CGPoint
        var stone: Bool
        var dust: Set<Int>
        // Rings of overlapping round sand grains can be removed independently.
        // Bounded state, even after minutes of scribbling.
        static let grains: [CGPoint] = {
            var points = [CGPoint.zero]
            for ring in 1...3 {
                for i in 0..<(ring * 6) {
                    let angle = Double(i) * .pi / Double(3 * ring)
                    points.append(CGPoint(x:cos(angle) * Double(ring) * 11,
                                          y:sin(angle) * Double(ring) * 11))
                }
            }
            return points
        }()
        var cleaned: Set<Int> { Set(Self.grains.indices).subtracting(dust) }

        func grain(_ id: Int) -> CGPoint {
            let local = Self.grains[id]
            return CGPoint(x:center.x+local.x, y:center.y+local.y)
        }
    }

    let mirrored: Bool
    let radius: Double
    private(set) var spots: [Spot]
    var progress: Int { spots.filter { $0.dust.isEmpty }.count }
    var solved: Bool { progress == spots.count }
    var hasStones: Bool { spots.contains { $0.stone } }

    init(_ rules: QuestRules) {
        let coordinates: [(Int,Int)]
        switch rules.variant {
        case 1: coordinates = [(66,115),(139,88),(139,164),(217,129),(290,103)]  // reef fish
        case 2: coordinates = [(70,119),(144,88),(144,160),(218,110),(286,145)] // turtle
        default: coordinates = [(64,76),(114,148),(183,104),(217,174),(281,114)] // long neck
        }
        var dice = rules.dice
        var sites = coordinates
        let flip = dice.draw(2) == 0
        mirrored = flip
        radius = rules.easy ? 44 : rules.tricky ? 21 : 29
        let rocks = rules.obstacle == "rocks" ? 2 : 0
        let rockOffset = dice.draw(rules.count)
        var result: [Spot] = []
        for i in 0..<rules.count {
            let (x,y) = sites.remove(at:dice.draw(sites.count))
            let stone = (i+rockOffset) % rules.count < rocks
            result.append(Spot(center:CGPoint(x:flip ? 360-x : x,y:y),stone:stone,dust:Set(Spot.grains.indices)))
        }
        spots = result
    }

    mutating func crack(at point: CGPoint) {
        guard point.x.isFinite, point.y.isFinite else { return }
        if let i = spots.indices.filter({ spots[$0].stone }).min(by: {
            Self.distance(point,spots[$0].center) < Self.distance(point,spots[$1].center)
        }), Self.distance(point,spots[i].center) <= 43 {
            spots[i].stone = false
        }
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x-b.x, a.y-b.y) }

    // Sweep a capsule over the full segment between touch samples. A quick
    // swipe on a slower device clears the same path as a careful one.
    mutating func brush(from: CGPoint, to: CGPoint) {
        let dx = to.x-from.x, dy = to.y-from.y
        let length = dx*dx + dy*dy
        guard length.isFinite else { return }
        for i in spots.indices where !spots[i].stone && !spots[i].dust.isEmpty {
            let spot = spots[i]
            let remaining = spot.dust.filter { id in
                let grain = spot.grain(id)
                let projection = (grain.x-from.x)*dx + (grain.y-from.y)*dy
                let t = length == 0 ? 0 : min(1,max(0,projection/length))
                return Self.distance(grain, CGPoint(x:from.x+dx*t,y:from.y+dy*t)) > radius
            }
            // Tiny last crumbs are hard to see or target.
            spots[i].dust = remaining.count <= 8 ? [] : remaining
        }
    }

    mutating func assist(_ index: Int) {
        guard spots.indices.contains(index), !spots[index].stone else { return }
        spots[index].dust.removeAll()
    }
}

// MARK: - Signal box

struct QuestCircuit {
    struct Tile: Equatable {
        let answer: Int
        let turnable: Bool
        var turns: Int
        // Bits run clockwise from the top. Straight wires have two equivalent
        // orientations. Compare actual ports, never turn counts.
        var ports: Int {
            let n = turns % 4
            return ((answer << n) | (answer >> (4-n))) & 15
        }
        var correct: Bool { ports == answer }
    }

    let columns: Int
    let rows = 3
    let inlet: Int
    let outlet: Int
    let path: [Int]
    private(set) var tiles: [Tile]
    private(set) var lit: Set<Int> = []
    private(set) var solved = false
    var progress: Int { tiles.filter { $0.turnable && (solved || $0.correct) }.count }
    var hint: Int? { solved ? nil : path.first { !tiles[$0].correct } }

    init(_ rules: QuestRules) {
        let width = max(3,rules.count)
        columns = width
        var dice = rules.dice
        var row = dice.draw(3)
        let entry = row * width
        inlet = entry
        var route = [entry]
        var wires = Array(repeating:0,count:width * 3)
        wires[entry] = 8
        // A monotone walk through the columns cannot intersect itself.
        // Every movable elbow and line therefore has a reachable solution.
        for x in 0..<width {
            let target: Int
            switch rules.variant {
            case 1: target = row == 0 ? 2 : 0
            case 2: target = (x % 2 == 0 || rules.tricky) ? (row+1+dice.draw(2)) % 3 : row
            default: target = row == 1 ? (dice.draw(2)*2) : 1
            }
            while row != target {
                let south = row < target
                wires[row*width+x] |= south ? 4 : 1
                row += south ? 1 : -1
                route.append(row*width+x)
                wires[row*width+x] |= south ? 1 : 4
            }
            wires[row*width+x] |= 2
            if x+1 < width {
                route.append(row*width+x+1)
                wires[row*width+x+1] = 8
            }
        }
        outlet = row*width + width-1
        path = route
        var candidates = route
        var tiles = wires.map { Tile(answer:$0,turnable:false,turns:0) }
        for _ in 0..<rules.count {
            let id = candidates.remove(at:dice.draw(candidates.count))
            let straight = wires[id] == 5 || wires[id] == 10
            let turns = rules.easy ? 3 : straight ? 1 : 1+dice.draw(3)
            tiles[id] = Tile(answer:wires[id],turnable:true,turns:turns)
        }
        self.tiles = tiles
        light()
    }

    private mutating func light() {
        lit.removeAll()
        guard tiles[inlet].ports & 8 != 0 else { return }
        var queue = [inlet]
        while let cell = queue.popLast() {
            guard lit.insert(cell).inserted else { continue }
            for (delta,port,opposite) in [(-columns,1,4),(1,2,8),(columns,4,1),(-1,8,2)] {
                guard tiles[cell].ports & port != 0 else { continue }
                let next = cell + delta
                guard tiles.indices.contains(next),
                      abs(next % columns - cell % columns) <= 1,
                      tiles[next].ports & opposite != 0 else { continue }
                queue.append(next)
            }
        }
        solved = lit.contains(outlet) && tiles[outlet].ports & 2 != 0 && lit.count == path.count
    }

    mutating func turn(_ index: Int) {
        guard !solved, tiles.indices.contains(index), tiles[index].turnable else { return }
        tiles[index].turns += 1
        light()
    }
}

// MARK: - Pocket band

struct QuestBand {
    struct Note: Equatable {
        let key: Int
        let instrument: Int
        let duration: Double
    }

    static let capacity = 16
    let keys: Int
    let phrase: [Int]
    let beat: Double
    var instrument: Int
    private(set) var progress = 0
    private(set) var missed = false
    private(set) var recording: [Note] = []
    private var lastTime: Double?
    var solved: Bool { progress == phrase.count }
    var target: Int? { solved ? nil : phrase[progress] }

    init(_ rules: QuestRules) {
        keys = rules.easy ? 3 : rules.tricky ? 5 : 4
        instrument = rules.variant
        beat = rules.easy ? 0.72 : rules.tricky ? 0.43 : 0.57
        var dice = rules.dice
        var tune = [dice.draw(keys)]
        while tune.count < rules.count {
            let last = tune.last!
            let note: Int
            switch rules.layout {
            case 1: note = (last + 1 + dice.draw(keys-1)) % keys
            case 2: note = (last + keys-1) % keys
            case 3: note = tune.count % 2 == 0 ? tune[0] : (tune[0]+1+dice.draw(keys-1)) % keys
            default: note = (last + 1) % keys
            }
            tune.append(note)
        }
        phrase = tune
    }

    var score: [Note] { phrase.map { Note(key:$0, instrument:instrument, duration:beat) } }

    mutating func play(_ key: Int, at time: Double) {
        guard (0..<keys).contains(key), time.isFinite else { return }
        if let target {
            missed = key != target
            if !missed { progress += 1 }
            return
        }
        // The last sixteen notes form a local, editable loop. There is never
        // a microphone, file, or recording of the child.
        if let last = recording.last, let lastTime {
            recording[recording.count-1] = Note(key:last.key, instrument:last.instrument,
                duration:min(1.2,max(0.16,time-lastTime)))
        }
        lastTime = time
        if recording.count == Self.capacity { recording.removeFirst() }
        recording.append(Note(key:key,instrument:instrument,duration:beat))
    }

    mutating func clear() { recording.removeAll(); lastTime = nil }

    mutating func undo() {
        guard !recording.isEmpty else { return }
        recording.removeLast()
        lastTime = nil
    }

    func arrangement(slow: Bool, encore: Bool) -> [Note] {
        let source = recording.isEmpty ? score : recording
        let notes = source.map { Note(key:$0.key,instrument:$0.instrument,duration:$0.duration * (slow ? 1.45 : 1)) }
        return encore && solved ? notes + notes : notes
    }
}

// MARK: - Tide runner

struct QuestSail {
    struct Leg: Equatable {
        let index: Int
        let start, end, current: Double
        let rock: Double?
        let tolerance: Double
    }

    struct Course: Equatable {
        let leg: Leg
        let rudder: Double
        let trim: Double
        var drift: Double { rudder + leg.current }
        var arrived: Bool { !hitRock && abs(drift-leg.end) <= leg.tolerance }

        func point(_ time: Double) -> CGPoint {
            let t = min(1,max(0,time))
            // Heading determines the initial velocity. The current builds
            // across the channel. Trim bends the middle of the course.
            let y = (1-t)*leg.start + t*rudder + leg.current*t*t + trim*(4*t*(1-t))
            return CGPoint(x:36 + 282*t, y:min(211,max(34,y)))
        }

        var collision: Double? {
            guard let y = leg.rock else { return nil }
            for step in 15...33 {
                let t = Double(step)/48
                let pt = point(t)
                if hypot(pt.x-177,pt.y-y) < 35 { return t }
            }
            return nil
        }
        var hitRock: Bool { collision != nil }
    }

    let legs: [Leg]
    private(set) var progress = 0
    private(set) var rudder = 120.0
    private(set) var trim = 0.0
    var solved: Bool { progress == legs.count }
    var leg: Leg { legs[min(progress,legs.count-1)] }
    var route: Course { Course(leg:leg,rudder:rudder,trim:trim) }

    init(_ rules: QuestRules) {
        var dice = rules.dice
        var from = 117.0 + Double(dice.draw(21))
        var high = dice.draw(2) == 0
        var channel: [Leg] = []
        for step in 0..<rules.count {
            let end = high ? 62 + Double(dice.draw(21)) : 161 + Double(dice.draw(21))
            // A route variant can change the vessel and buoy positions, never
            // reinstate a hazard the parent or clinician explicitly removed.
            let reef = rules.obstacle == "rocks"
            let force: Double
            switch rules.obstacle {
            case "current": force = 21.0 + Double(dice.draw(8))
            case "wind": force = 25.0 + Double(dice.draw(8))
            default: force = 0
            }
            let current = dice.draw(2) == 0 ? force : -force
            // Place the reef on the untrimmed course. One of the two other
            // sail settings always leaves room for the hull to pass.
            let middle = (from + end) / 2 - current / 4
            let rock = reef ? middle + Double(dice.draw(17)) - 8 : nil
            let leg = Leg(index:step,start:from,end:end,current:current,rock:rock,
                          tolerance:rules.easy ? 27 : rules.tricky ? 13 : 19)
            channel.append(leg)
            from = end
            high.toggle()
        }
        legs = channel
        rudder = leg.start
    }

    mutating func steer(_ y: Double) {
        guard !solved, y.isFinite else { return }
        rudder = min(214,max(30,y))
    }

    mutating func setTrim(_ value: Int) {
        guard !solved, leg.rock != nil else { return }
        trim = Double(min(1,max(-1,value))) * 65
    }

    mutating func hint() {
        guard !solved else { return }
        steer(leg.end-leg.current)
        trim = 0
        if route.hitRock {
            setTrim((leg.rock ?? 120) > 120 ? -1 : 1)
            if route.hitRock { trim = -trim }
        }
    }

    // Only the exact route the child launched can dock. A stale animation
    // completion cannot accidentally award another buoy after a pause.
    @discardableResult
    mutating func land(_ course: Course) -> Bool {
        guard !solved, course == route, course.arrived else { return false }
        progress += 1
        trim = 0
        rudder = solved ? course.leg.end : leg.start
        return true
    }
}
#endif
