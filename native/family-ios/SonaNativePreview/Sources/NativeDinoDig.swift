import Foundation

struct NativeDinoPart: Decodable {
    enum Geometry { case ellipse([Double]), outline([[Double]]), curve([[Double]]) }
    let geometry: Geometry
    init(from decoder: Decoder) throws {
        var values = try decoder.unkeyedContainer(); let kind = try values.decode(String.self)
        switch kind {
        case "e": var numbers: [Double] = []; while !values.isAtEnd { numbers.append(try values.decode(Double.self)) }; geometry = .ellipse(numbers)
        case "o": geometry = .outline(try values.decode([[Double]].self))
        case "l": var points: [[Double]] = []; while !values.isAtEnd { points.append(try values.decode([Double].self)) }; geometry = .curve(points)
        default: throw DecodingError.dataCorruptedError(in: values, debugDescription: "Unknown original Dino drawing part")
        }
    }
}
struct NativeDinoDefinition: Decodable, Identifiable {
    struct Look: Decodable { let `as`: String; let pts: [[Double]]; let hush: Int? }
    struct Box: Decodable { let x, y, w, h: Double }
    struct Bone: Decodable, Identifiable {
        let id: String; let at: [Double]; let parts: [NativeDinoPart]; let marks: [NativeDinoPart]?
        let size, rot: Double?; let shout: String?; let box: Box
    }
    let id, name, a, fill, paint, edge, far: String
    let accent, accentEdge, light: String?
    let look: [Look]; let bones: [Bone]; let spots: [[Double]]
    let eye, cheek: [Double]; let nose: [Double]?; let box: Box
}
struct NativeDinoCatalog: Decodable {
    let dinos: [NativeDinoDefinition]
    static func load(bundle: Bundle = .main) throws -> Self {
        let url = bundle.url(forResource: "dino-catalog", withExtension: "json", subdirectory: "ArcadeDino") ?? bundle.url(forResource: "dino-catalog", withExtension: "json")
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}
struct NativeDinoCollection: Codable, Equatable {
    var last: String
    var got: [String]
    static let empty = Self(last: "", got: [])
    func sanitized(using catalog: NativeDinoCatalog) -> Self {
        let ids = Set(catalog.dinos.map(\.id)); var unique: [String] = []
        for id in got where ids.contains(id) && !unique.contains(id) { unique.append(id) }
        return .init(last: ids.contains(last) ? last : "", got: unique)
    }
}
struct NativeDinoCompletion { let dino: NativeDinoDefinition; let collection: NativeDinoCollection }

/// Only a finger or an accessibility action digs. Voice temporarily widens
/// that stroke. The arcade host owns the opening charge and practice counts.
struct NativeDinoDig {
    enum Phase: Equatable { case idle, ready, found, flying, placed, awake, complete }
    enum Event { case boneFound, flying, placed, moveCompleted(final: Bool), roundCompleted }
    let catalog: NativeDinoCatalog
    let dino: NativeDinoDefinition
    let level: Int
    private(set) var collection: NativeDinoCollection
    private(set) var phase: Phase = .idle
    private(set) var found = 0
    private(set) var rubs = 0
    private(set) var hasDug = false
    private(set) var clock = 0.0
    private(set) var cleared: Set<Int> = []
    private(set) var size = CGSize(width: 440, height: 560)
    private(set) var digRect = CGRect.zero
    private(set) var boneOrigin = CGPoint.zero
    private(set) var boneScale = 1.0
    private(set) var phaseAt = 0.0
    private var brushAt = 0.0, glowAt = 0.0
    private var lastPoint: CGPoint?
    private var uncovered = false
    static let columns = 28, rows = 14
    static let awakeDuration = 1.90
    init(catalog: NativeDinoCatalog, collection: NativeDinoCollection = .empty, level: Int = 1) {
        precondition(catalog.dinos.count > 0 && catalog.dinos.allSatisfy { $0.bones.count == 8 })
        self.catalog = catalog; let kept = collection.sanitized(using: catalog); self.collection = kept
        let last = catalog.dinos.firstIndex { $0.id == kept.last } ?? -1
        self.dino = catalog.dinos[(last + 1) % catalog.dinos.count]
        self.level = level == 2 || level == 3 ? level : 1
    }
    var pit: CGRect { CGRect(x: size.width * 0.04, y: size.height * 0.54, width: size.width * 0.92, height: size.height * 0.425) }
    var boardScale: Double { min(size.width / 440, size.height * 0.44 / 210) }
    var boardOrigin: CGPoint { .init(x: (size.width - 440 * boardScale) / 2, y: size.height * 0.038) }
    var currentBone: NativeDinoDefinition.Bone? { dino.bones.indices.contains(found) ? dino.bones[found] : nil }
    /// The counter follows the find. The mission score still waits for the
    /// bone to land and the collection handoff waits for the full reveal.
    var bonesDiscovered: Int {
        found + (phase == .found || phase == .flying ? 1 : 0)
    }
    var brushSize: Double { clock - brushAt >= 6 ? 1 : [1,0.85,0.72][level - 1] }
    var need: Double { clock - brushAt >= 6 ? 0.6 : [0.6,0.68,0.76][level - 1] }
    var glow: Bool { phase == .ready && clock >= glowAt }
    var phaseProgress: Double {
        let duration: Double
        switch phase { case .found: duration = 0.55; case .flying: duration = 0.75; case .placed: duration = 0.9; case .awake: duration = Self.awakeDuration; default: return 0 }
        return min(1, max(0, (clock - phaseAt) / duration))
    }
    var boneCells: [Int] {
        guard currentBone != nil else { return [] }
        let p = pit
        return (0..<(Self.columns * Self.rows)).filter { index in
            let x = p.minX + (Double(index % Self.columns) + 0.5) / Double(Self.columns) * p.width
            let y = p.minY + (Double(index / Self.columns) + 0.5) / Double(Self.rows) * p.height
            return abs(x - digRect.midX) <= digRect.width / 2 && abs(y - digRect.midY) <= digRect.height / 2
        }
    }
    var revealed: Double { let cells = boneCells; return cells.isEmpty ? 0 : Double(cells.filter { cleared.contains($0) }.count) / Double(cells.count) }
    mutating func resize(_ fresh: CGSize) {
        guard fresh.width.isFinite, fresh.height.isFinite, fresh.width > 0, fresh.height > 0 else { return }
        if size != fresh { endStroke() }
        size = fresh; if currentBone != nil && phase != .idle { positionBone() }
    }
    @discardableResult mutating func earnBrush() -> Bool {
        guard phase == .idle, currentBone != nil else { return false }
        positionBone(); cleared = []; lastPoint = nil; rubs = 0; uncovered = false
        phase = .ready; phaseAt = clock; brushAt = clock; glowAt = clock + 3
        return true
    }
    var brushCenter: CGPoint? { lastPoint }
    private func brushMultiplier(powered: Bool, strength: Double) -> Double {
        guard powered, strength.isFinite else { return 1 }
        return 1 + 0.45 * min(1, max(0, strength))
    }
    func brushRadius(powered: Bool, strength: Double = 1) -> Double {
        max(13, pit.width * 0.072) * brushSize * brushMultiplier(powered: powered, strength: strength)
    }
    mutating func endStroke() { lastPoint = nil }
    mutating func rub(at point: CGPoint, powered: Bool = false, strength: Double = 1) {
        guard phase == .ready, pit.contains(point) else { lastPoint = nil; return }
        hasDug = true
        let radius = brushRadius(powered: powered, strength: strength)
        if let lastPoint {
            let dx = point.x - lastPoint.x, dy = point.y - lastPoint.y
            let n = min(12, Int(ceil(hypot(dx,dy) / (radius * 0.5))))
            if n > 0 { for i in 1...n { erase(.init(x: lastPoint.x + dx * Double(i) / Double(n), y: lastPoint.y + dy * Double(i) / Double(n)), radius: radius) } }
        } else { erase(point, radius: radius) }
        lastPoint = point; rubs += 1
        // Sample coverage on a brush action. A resizing board or an easier
        // threshold after a hint must never finish a partial stroke itself.
        uncovered = uncovered || revealed >= need
        if abs(point.x - digRect.midX) < digRect.width * 0.7 && abs(point.y - digRect.midY) < digRect.height * 0.8 {
            glowAt = max(glowAt, clock + 1.25)
        }
    }
    /// The original Space/Enter alternative applies nine real brush circles.
    mutating func accessibleBrush(powered: Bool = false, strength: Double = 1) {
        guard phase == .ready else { return }
        hasDug = true
        let radius = max(14, pit.width * 0.085, digRect.width * 0.2, digRect.height * 0.2)
        for i in 0..<9 {
            erase(.init(x: digRect.midX + Double(i % 3 - 1) * digRect.width * 0.35,
                        y: digRect.midY + Double(i / 3 - 1) * digRect.height * 0.35),
                  radius: radius * brushMultiplier(powered: powered, strength: strength))
        }
        uncovered = uncovered || revealed >= need
    }
    /// dt is bounded like the original requestAnimationFrame loop. A paused
    /// board supplies active=false; elapsed background time is never replayed.
    mutating func advance(seconds: Double, active: Bool = true) -> Event? {
        guard active, seconds.isFinite else { return nil }; clock += min(0.05, max(0, seconds))
        switch phase {
        case .ready where uncovered: phase = .found; phaseAt = clock; return .boneFound
        case .found where clock - phaseAt > 0.55: phase = .flying; phaseAt = clock; return .flying
        case .flying where clock - phaseAt >= 0.75:
            found += 1; phase = .placed; phaseAt = clock; return .placed
        case .placed where clock - phaseAt >= 0.9:
            phase = .idle; cleared = []; return .moveCompleted(final: found == dino.bones.count)
        case .awake where clock - phaseAt >= Self.awakeDuration: phase = .complete; return .roundCompleted
        default: return nil
        }
    }
    /// A single charge opens the entire dig. Advance the next patch directly,
    /// leaving only the final reveal for the collection save and roar.
    mutating func advanceExcavation(seconds: Double, active: Bool = true) -> Event? {
        let event = advance(seconds: seconds, active: active)
        if case .moveCompleted(final: false) = event { earnBrush() }
        return event
    }
    mutating func wake() -> NativeDinoCompletion? {
        guard phase == .idle, found == dino.bones.count else { return nil }
        if !collection.got.contains(dino.id) { collection.got.append(dino.id) }; collection.last = dino.id
        phase = .awake; phaseAt = clock
        return .init(dino: dino, collection: collection)
    }
    private mutating func positionBone() {
        guard let b = currentBone else { return }; let p = pit, box = b.box
        let k = max(boardScale * 1.1, min(boardScale * 1.8, p.width * 0.6 / box.w, p.height * 0.75 / box.h))
        let w = box.w * k, h = box.h * k, spot = dino.spots[found % dino.spots.count]
        let x = max(p.minX + w / 2 + 10, min(p.maxX - w / 2 - 10, p.minX + p.width * spot[0]))
        let y = max(p.minY + h / 2 + 8, min(p.maxY - h / 2 - 8, p.minY + p.height * spot[1]))
        digRect = .init(x: x - w / 2, y: y - h / 2, width: w, height: h)
        boneScale = k; boneOrigin = .init(x: x - box.x * k, y: y - box.y * k)
    }
    private mutating func erase(_ point: CGPoint, radius: Double) {
        for row in 0..<Self.rows { for col in 0..<Self.columns {
            let x = pit.minX + (Double(col) + 0.5) / Double(Self.columns) * pit.width
            let y = pit.minY + (Double(row) + 0.5) / Double(Self.rows) * pit.height
            if pow(x - point.x, 2) + pow(y - point.y, 2) <= radius * radius { cleared.insert(row * Self.columns + col) }
        } }
    }
}
