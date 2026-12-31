import Foundation

enum BookArtworkError: Error { case unavailable }

struct NativeBookCatalog: Decodable {
    struct Addition: Decodable { let bookIDs: [String] }
    let version: Int
    let books: [NativeBook]
    let nativeAdditions: [Addition]?

    // A sound-level reading record predates native-only titles and cannot complete them.
    func containsLegacyTitle(_ id: String) -> Bool {
        !(nativeAdditions ?? []).contains { $0.bookIDs.contains(id) }
    }

    static let bundled = Result {
        let url = Bundle.main.url(forResource: "Books", withExtension: "json", subdirectory: "Content")
            ?? Bundle.main.url(forResource: "Books", withExtension: "json")
        guard let url else { throw BookArtworkError.unavailable }
        let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard catalog.version == 1, !catalog.books.isEmpty,
              Set(catalog.books.map(\.id)).count == catalog.books.count,
              catalog.books.allSatisfy({ !$0.pages.isEmpty }) else { throw BookArtworkError.unavailable }
        return catalog
    }

    /// The books a child can read today for one sound, in shelf order. The
    /// bookshelf and Today's story both use this list.
    func shelf(sound: String, on day: String) -> [NativeBook] {
        books.filter { (sound.isEmpty || $0.sound.uppercased() == sound.uppercased()) && $0.inSeason(on: day) }
    }
}

struct NativeBook: Decodable, Identifiable, Equatable {
    static func == (first: Self, second: Self) -> Bool { first.id == second.id }

    let id: String
    let title: String
    let sound: String
    let emoji: String
    let cover: String
    let coverAlt: String
    let pages: [NativeBookPage]
    let opens: String?
    let season: NativeBookSeason?

    func inSeason(on day: String) -> Bool {
        guard let season else { return true }
        return season.startsOn <= day && day <= season.endsOn
    }

    func isOpen(on day: String) -> Bool { opens.map { $0 <= day } ?? true }

    static func soundLabel(_ sound: String) -> String { sound == "THV" ? "TH (voiced)" : sound }
}

struct NativeBookSeason: Decodable {
    let startsOn: String
    let endsOn: String
}

struct NativeBookPage: Decodable {
    let text: String
    let art: String
    let alt: String
    let emoji: String
    let crop: BookArtCrop?
    let key: String?
}

struct BookArtCrop: Decodable, Hashable, Sendable {
    let column: Int
    let row: Int
    let columns: Int
    let rows: Int
}

enum BookCalendar {
    static func day(_ date: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = .current
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: date)
    }
}
