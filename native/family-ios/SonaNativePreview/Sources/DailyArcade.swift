import Foundation

/// Local calendar labels. Advance Gregorian dates rather than adding
/// 86,400 seconds to a midnight (which can skip days at DST changes).
enum ArcadeCalendar {
    static func day(_ date: Date = Date(), in zone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func shift(_ key: String, days: Int) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let next = cal.date(byAdding: .day, value: days, to: date) else { return "" }
        return day(next, in: cal.timeZone)
    }
    static func streak(_ days: Set<String>, on today: String) -> Int {
        var date = days.contains(today) ? today : shift(today, days: -1)
        var result = 0
        while !date.isEmpty, days.contains(date) {
            result += 1
            date = shift(date, days: -1)
        }
        return result
    }
}

struct ArcadeStanding: Identifiable {
    let id: String
    let reps: Int
    let rank: Int

    static func ranked(_ entries: [(String, Int)]) -> [Self] {
        let sorted = entries.filter { $0.1 > 0 }.sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
        var rows: [Self] = []
        for (name, value) in sorted {
            let place = rows.last.flatMap { $0.reps == value ? $0.rank : nil } ?? rows.count + 1
            rows.append(Self(id: name, reps: value, rank: place))
        }
        return rows
    }
}

/// No voice, words, sounds, names or accounts. We only store a maximum of
/// two score entries per game and local day. The practice ledger stays canonical.
struct ArcadeLedger {
    struct Ticket: Equatable {
        let id: UUID
        let day, game: String
        let number: Int?
    }
    struct Score: Codable {
        let id: UUID
        var reps: Int
    }
    struct Board: Codable {
        var games = [String: [Score]]()
        func best(_ game: String) -> Int { games[game]?.map(\.reps).max() ?? 0 }
        func left(_ game: String) -> Int { max(0, 2 - (games[game]?.count ?? 0)) }
        var total: Int { games.keys.reduce(0) { $0 + best($1) } }
    }

    private let key: String
    private let defaults: UserDefaults
    init(owner: String, defaults: UserDefaults = .standard) {
        key = "sona.arcade.daily.v1." + owner
        self.defaults = defaults
    }

    var history: [String: Board] {
        guard let raw = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: Board].self, from: raw) else { return [:] }
        return decoded
    }
    func board(_ day: String) -> Board { history[day] ?? Board() }
    var joinsFamilyBoard: Bool {
        get { defaults.bool(forKey: key + ".share") }
        nonmutating set { defaults.set(newValue, forKey: key + ".share") }
    }
    func erase() {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: key + ".share")
    }
    private func save(_ entries: [String: Board]) {
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: key) }
    }

    // Opening a card, declining the mic and charging the board cost no tries.
    // At the first actual move we reserve immediately, including on force-quit.
    func start(game: String, id: UUID, day: String, openingReps: Int = 5) -> Ticket {
        var entries = history
        var board = entries[day] ?? Board()
        var attempts = board.games[game] ?? []
        if let i = attempts.firstIndex(where: { $0.id == id }) {
            return Ticket(id: id, day: day, game: game, number: i + 1)
        }
        guard attempts.count < 2 else { return Ticket(id: id, day: day, game: game, number: nil) }
        attempts.append(Score(id: id, reps: openingReps))
        board.games[game] = attempts
        entries[day] = board
        for old in entries.keys.sorted().dropLast(31) { entries.removeValue(forKey: old) }
        save(entries)
        return Ticket(id: id, day: day, game: game, number: attempts.count)
    }

    func update(_ ticket: Ticket, reps: Int) {
        guard let number = ticket.number else { return }
        let i = number - 1
        var entries = history
        guard var game = entries[ticket.day]?.games[ticket.game], game.indices.contains(i),
              game[i].id == ticket.id, reps > game[i].reps else { return }
        game[i].reps = reps
        entries[ticket.day]?.games[ticket.game] = game
        save(entries)
    }
}
