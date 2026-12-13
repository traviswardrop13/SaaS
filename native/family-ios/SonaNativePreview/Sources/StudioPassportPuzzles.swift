#if DEBUG || SONA_STUDIO
import Foundation

/// These small, untimed puzzles run entirely inside an earned island. They
/// cannot access the microphone, game selection, practice ledger or composer.
private struct PassportDice: RandomNumberGenerator {
    var key: UInt64
    init(_ seed: Int) { key = UInt64(truncatingIfNeeded:seed) }
    mutating func next() -> UInt64 {
        key &+= 0x9E3779B97F4A7C15
        var x = key
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        return x ^ (x >> 31)
    }
}

/// Return one move on a shortest path from the child's *current* position.
/// At most 200 states for the trail, 27 states for a three-ring nest.
private func firstPassportMove<State: Hashable, Move>(
    from initial: State, goal: (State) -> Bool, options: (State) -> [(Move, State)]
) -> Move? {
    if goal(initial) { return nil }
    var seen: Set<State> = [initial]
    var queue: [(State, Move?)] = [(initial,nil)]
    var head = 0
    while head < queue.count {
        let (state, first) = queue[head]
        head += 1
        for (move, next) in options(state) where seen.insert(next).inserted {
            if goal(next) { return first ?? move }
            queue.append((next,first ?? move))
        }
    }
    return nil
}

struct StudioPassportTrail: Equatable {
    private struct Visit: Hashable {
        var square: Int
        var mask: Int
    }
    let size, start, home: Int
    let rocks: Set<Int>
    let gifts: [Int]
    private var now: Visit
    private var history: [Visit] = []

    init(seed: Int, simple: Bool) {
        var dice = PassportDice(seed)
        let width = simple ? 4 : 5
        let cells = Array(0..<(width * width)).shuffled(using:&dice)
        let origin = cells[0]
        var blocked = Set<Int>()
        for tile in cells.dropFirst() where blocked.count < (simple ? 2 : 4) {
            // Every remaining open cell must be reachable. This permits a
            // wrong turn or a detour without ever needing to reset.
            blocked.insert(tile)
            var connected: Set<Int> = [origin]
            var todo = [origin]
            while let cell = todo.popLast() {
                for neighbor in Self.neighbors(cell,width) where !blocked.contains(neighbor) {
                    if connected.insert(neighbor).inserted { todo.append(neighbor) }
                }
            }
            if connected.count + blocked.count != cells.count { blocked.remove(tile) }
        }
        let free = cells.dropFirst().filter { !blocked.contains($0) }
        size = width
        start = origin
        home = free[0]
        rocks = blocked
        gifts = Array(free.dropFirst().prefix(simple ? 2 : 3))
        now = Visit(square:origin,mask:0)
    }

    var current: Int { now.square }
    var collected: Set<Int> {
        Set(gifts.indices.compactMap { now.mask & (1 << $0) == 0 ? nil : gifts[$0] })
    }
    var trail: [Int] { history.map(\.square) + [current] }
    var solved: Bool { won(now) }
    var canUndo: Bool { !history.isEmpty }
    var hint: Int? { firstPassportMove(from:now,goal:won,options:moves) }
    var choices: [Int] { solved ? [] : moves(now).map { $0.0 } }

    private static func neighbors(_ cell: Int, _ width: Int) -> [Int] {
        let column = cell % width
        var choices: [Int] = []
        if column > 0 { choices.append(cell-1) }
        if column + 1 < width { choices.append(cell+1) }
        if cell >= width { choices.append(cell-width) }
        if cell + width < width * width { choices.append(cell+width) }
        return choices
    }

    private func won(_ visit: Visit) -> Bool {
        visit.square == home && visit.mask == (1 << gifts.count) - 1
    }

    private func moves(_ visit: Visit) -> [(Int,Visit)] {
        Self.neighbors(visit.square,size).filter { !rocks.contains($0) }.map { i in
            let gift = gifts.firstIndex(of:i).map { 1 << $0 } ?? 0
            return (i,Visit(square:i,mask:visit.mask | gift))
        }
    }

    mutating func step(_ i: Int) -> Bool {
        guard !solved, let next = moves(now).first(where: { $0.0 == i }) else { return false }
        history.append(now)
        if history.count > 48 { history.removeFirst() }
        now = next.1
        return true
    }

    mutating func undo() { if let previous = history.popLast() { now = previous } }
}

/// A reversible constellation. Each touch toggles its star and its immediate
/// neighbors. Parity preserves a solution after any sequence of wrong moves.
struct StudioPassportLights: Equatable {
    private static let all = Set(0..<9)
    let simple: Bool
    private(set) var lit = all
    private var pending: Set<Int> = []
    private var history: [Int] = []

    init(seed: Int, simple: Bool) {
        var dice = PassportDice(seed)
        self.simple = simple
        let turns = simple ? 2 : 3 + Int(dice.next() % 4)
        for i in Array(0..<9).shuffled(using:&dice).prefix(turns) { flip(i) }
    }

    var solved: Bool { lit.count == 9 }
    var hint: Int? { solved ? nil : pending.min() }
    var canUndo: Bool { !history.isEmpty }

    func affected(_ index: Int) -> Set<Int> {
        guard Self.all.contains(index) else { return [] }
        if simple { return [index] }
        return Self.all.filter { abs($0/3 - index/3) + abs($0%3 - index%3) <= 1 }
    }

    private mutating func flip(_ index: Int) {
        lit.formSymmetricDifference(affected(index))
        pending.formSymmetricDifference([index])
    }

    mutating func toggle(_ index: Int) -> Bool {
        guard !solved, Self.all.contains(index) else { return false }
        history.append(index)
        if history.count > 48 { history.removeFirst() }
        flip(index)
        return true
    }

    mutating func undo() { if let last = history.popLast() { flip(last) } }
}

/// Move all the rings into the buddy's nest. A large ring cannot rest on
/// a smaller one. A hint and free undo are always available.
struct StudioPassportNest: Equatable {
    struct Hop: Equatable {
        let from, to: Int
    }
    let home, count: Int
    private(set) var towers: [[Int]]
    private var history: [Hop] = []

    init(seed: Int, simple: Bool) {
        var dice = PassportDice(seed)
        count = simple ? 2 : 3
        towers = [Array((1...count).reversed()),[],[]]
        home = 1 + Int(dice.next() % 2)
    }

    var solved: Bool { towers[home].count == count }
    var canUndo: Bool { !history.isEmpty }
    var hint: Hop? {
        firstPassportMove(from:towers,goal:{ $0[home].count == count },options:{ state in
            var moves: [(Hop,[[Int]])] = []
            for from in state.indices {
                for to in state.indices where Self.legal(state,from,to) {
                    var next = state
                    let ring = next[from].removeLast()
                    next[to].append(ring)
                    moves.append((Hop(from:from,to:to),next))
                }
            }
            return moves
        })
    }

    private static func legal(_ state: [[Int]], _ from: Int, _ to: Int) -> Bool {
        guard from != to, state.indices.contains(from), state.indices.contains(to),
              let top = state[from].last else { return false }
        return top < state[to].last ?? Int.max
    }

    mutating func move(from: Int, to: Int) -> Bool {
        guard !solved, Self.legal(towers,from,to) else { return false }
        history.append(Hop(from:from,to:to))
        if history.count > 48 { history.removeFirst() }
        let ring = towers[from].removeLast()
        towers[to].append(ring)
        return true
    }

    mutating func undo() {
        guard let last = history.popLast() else { return }
        let ring = towers[last.to].removeLast()
        towers[last.from].append(ring)
    }
}
#endif
