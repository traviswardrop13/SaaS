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

    /// The books a child can read today for one sound, in shelf order. The
    /// bookshelf and Today's story both use this list.
    func shelf(sound: String, on day: String) -> [NativeBook] {
        books.filter { (sound.isEmpty || $0.sound.uppercased() == sound.uppercased()) && $0.inSeason(on: day) }
    }

    func filtered(sound: String, position: BookPosition?, day: String) -> [NativeBook] {
        shelf(sound: sound, on: day).filter {
            position == nil || $0.position == position
        }.sorted { first, second in
            let firstOpen = first.isOpen(on: day), secondOpen = second.isOpen(on: day)
            if firstOpen != secondOpen { return firstOpen }
            if !firstOpen { return (first.opens ?? "") < (second.opens ?? "") }
            return false
        }
    }

    static let bundled = Result {
        let url = Bundle.main.url(forResource: "Books", withExtension: "json", subdirectory: "Content")
            ?? Bundle.main.url(forResource: "Books", withExtension: "json")
        guard let url else { throw BookArtworkError.unavailable }
        let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard catalog.version == 1, !catalog.books.isEmpty,
              Set(catalog.books.map(\.id)).count == catalog.books.count,
              catalog.books.allSatisfy({ !$0.pages.isEmpty }) else { throw BookArtworkError.unavailable }
        #if DEBUG || SONA_POSITION_BOOKS
        // Keep the original shelf usable even if a review bundle is missing or malformed.
        let supplement = Bundle.main.url(forResource: "PositionBooks", withExtension: "json", subdirectory: "Content")
            ?? Bundle.main.url(forResource: "PositionBooks", withExtension: "json")
        guard let supplement,
              let stories = try? JSONDecoder().decode(PositionStories.self, from: Data(contentsOf: supplement))
        else { return catalog }
        return stories.adding(to: catalog) ?? catalog
        #else
        return catalog
        #endif
    }
}

enum BookPosition: String, Decodable, CaseIterable {
    case initial = "i", medial = "m", final = "f"
    var label: String {
        switch self {
        case .initial: return "Beginning"
        case .medial: return "Middle"
        case .final: return "End"
        }
    }
}

// Reuse the original accessible illustrations, never their audio or reading history.
private struct PositionStories: Decodable {
    struct Story: Decodable {
        struct Line: Decodable {
            let scene: Int
            let text, key: String
        }
        let id, title, sound, source: String
        let position: BookPosition
        let coverPage: Int
        let pages: [Line]
    }
    let version: Int
    let initialIDs: Set<String>
    let descriptions: [String: [String]]
    let books: [Story]

    func adding(to catalog: NativeBookCatalog) -> NativeBookCatalog? {
        let art = Dictionary(uniqueKeysWithValues: catalog.books.map { ($0.id, $0) })
        let sounds = Set(catalog.books.map(\.sound))
        var ids = Set(art.keys)
        var titles = Set(catalog.books.map { $0.title.lowercased() })
        guard version == 1, !books.isEmpty, initialIDs.isSubset(of: ids) else { return nil }
        var result = catalog.books
        for index in result.indices where initialIDs.contains(result[index].id) {
            result[index].position = .initial
        }
        for story in books {
            guard let source = art[story.source], source.season == nil, source.opens == nil,
                  sounds.contains(story.sound), ids.insert(story.id).inserted,
                  titles.insert(story.title.lowercased()).inserted else { return nil }
            let descriptions = descriptions[story.source]
            guard descriptions == nil || descriptions?.count == source.pages.count else { return nil }
            var pages: [NativeBookPage] = []
            for line in story.pages {
                guard line.scene > 0, line.scene <= source.pages.count,
                      !line.text.isEmpty, !line.key.isEmpty else { return nil }
                let scene = source.pages[line.scene - 1]
                let alt = scene.alt.isEmpty ? descriptions?[line.scene - 1] : scene.alt
                guard let alt, !alt.isEmpty else { return nil }
                pages.append(NativeBookPage(text: line.text, art: scene.art, alt: alt,
                                            emoji: scene.emoji, crop: scene.crop, key: line.key))
            }
            guard let index = story.pages.firstIndex(where: { $0.scene == story.coverPage }) else { return nil }
            let cover = pages[index]
            result.append(NativeBook(id: story.id, title: story.title, sound: story.sound,
                                     emoji: cover.emoji, cover: cover.art, coverAlt: cover.alt,
                                     pages: pages, opens: nil, season: nil, position: story.position))
        }
        let additions = (catalog.nativeAdditions ?? []) + [.init(bookIDs: books.map(\.id))]
        return NativeBookCatalog(version: catalog.version, books: result, nativeAdditions: additions)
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
    var position: BookPosition?
    var positionSummary: String { position.map { $0.label + " · " } ?? "" }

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
