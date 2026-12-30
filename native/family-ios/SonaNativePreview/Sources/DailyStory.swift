import Foundation

/// Today's story: one book from the child's own shelf, then a game as the
/// prize for reading it (Travis, 30 Dec 2026). The two have nothing to do with
/// each other. A new one comes at the family's local midnight, whether or not
/// yesterday's was read, and every book for the sound has its turn before one
/// comes back.
struct DailyStory: Identifiable, Equatable {
    static let games: [NativeGame] = NativeGame.featured
    let day, sound: String
    let book: NativeBook
    /// nil when this family can open no game: the story is still theirs.
    let game: NativeGame?

    /// The game is left out on purpose. A family that buys Premium halfway
    /// through a story keeps their page.
    var id: String { day + "|" + sound + "|" + book.id }

    /// `books` and `games` are the ones this family can open, in shelf order.
    static func selected(day: String, sound: String, books: [NativeBook], games open: [NativeGame]) -> DailyStory? {
        guard let number = number(of: day), !books.isEmpty else { return nil }
        let games = Self.games.filter(open.contains)
        func turn<T>(_ list: [T]) -> T { list[((number % list.count) + list.count) % list.count] }
        return DailyStory(day: day, sound: sound, book: turn(books), game: games.isEmpty ? nil : turn(games))
    }

    private static func number(of day: String) -> Int? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        return Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
    }
}
