import Foundation

/// Read exactly two signed-in-bundle examples for each fictional request.
/// Only data, never a user-supplied program, crosses into this review session.
struct ReviewPair: Identifiable {
    let id: String
    let current, earlier: StudioShowcaseEntry
    let words: [String]
    let note: String
    let first: String
    var category: String { current.category }
    var book: Bool { category == "book" }
    var sound: String { current.brief.sound }
    var count: Int { current.manuscript.pages.count }
    var unit: String { book ? "pages" : category == "game" ? "rounds" : "pictures" }
    var symbol: String { book ? "book.closed.fill" : category == "game" ? "gamecontroller.fill" : "paintpalette.fill" }

    func matches(_ search: String) -> Bool {
        let query = search.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let digits = query.hasPrefix("#") ? String(query.dropFirst()) : query
        if let n = Int(digits) { return Int(id) == n }
        if query.hasPrefix("/") && query.hasSuffix("/") && query.count > 1 {
            return String(query.dropFirst().dropLast()).uppercased() == sound
        }
        let all = ([current.manuscript.title, earlier.manuscript.title, current.brief.idea, current.label, sound] + words).joined(separator:" ")
        return query.split(whereSeparator: { $0.isWhitespace }).allSatisfy { all.localizedCaseInsensitiveContains(String($0)) }
    }

    private struct Record: Decodable {
        let entry: StudioShowcaseEntry
        let first, note: String
    }
    private static func expand(_ entry: StudioShowcaseEntry) -> StudioShowcaseEntry? {
        var m = entry.manuscript
        let book = entry.brief.kind == "book"
        guard m.pages.count == (book ? 2 * entry.brief.length - 2 : entry.brief.length) else { return nil }
        for i in m.pages.indices where m.pages[i].script == "=" {
            guard !book && i > 0 else { return nil }
            m.pages[i].script = m.pages[i-1].script
        }
        return StudioShowcaseEntry(id:entry.id, category:entry.category, brief:entry.brief, manuscript:m)
    }
    static func load() -> [Self] {
        let prior = StudioShowcaseEntry.load()
        let file = Bundle.main.url(forResource:"TrialPairs",withExtension:"json",subdirectory:"Content")
            ?? Bundle.main.url(forResource:"TrialPairs",withExtension:"json")
        guard prior.count==50, let file, let data=try? Data(contentsOf:file), data.count < 4000000,
              let entries=try? JSONDecoder().decode([Record].self,from:data), entries.count==50 else { return [] }
        var list=[Self]()
        for (i,row) in entries.enumerated() {
            let id=String(format:"%02d",i+1)
            guard let current=expand(row.entry), let old=expand(prior[i]),
                  current.id==id, old.id==id, old.category==current.category, old.brief==current.brief,
                  ["clear","trapped","invalid"].contains(row.first) else { return [] }
            let words=StudioOriginal.words(current.brief)
            guard words.count==current.manuscript.pages.count else {return []}
            list.append(Self(id:id, current:current, earlier:old, words:words, note:row.note, first:row.first))
        }
        return list
    }
}
