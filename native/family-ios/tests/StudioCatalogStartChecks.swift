import Foundation

extension StudioReleaseChecks {
    @MainActor static func checkCatalog() async throws {
        let owner = StudioOwner(origin: "test", slot: "A", fingerprint: "private-roster", preview: true)
        let sibling = StudioOwner(origin: "test", slot: "B", fingerprint: "private-roster", preview: true)
        let focus = StudioFocus(sound: "R", position: "i", assignedWords: [],
            assignment: .init(id: "private-assignment", start: "2026-12-08", due: "2026-12-14"))
        let day = "2026-12-13"
        func start(_ source: StudioCatalogSource, _ kind: String, _ sound: String? = nil,
                   plan: StudioFocus? = nil, day date: String? = nil) -> StudioCatalogStart? {
            StudioCatalogStart(source: source, title: "Private local title", kind: kind, bookSound: sound,
                               owner: owner, focus: plan ?? focus, today: date ?? day)
        }
        let game = start(.game("rocket"), "game")!
        let book = start(.book("rabbit-rocket-rescue"), "book", "R")!
        precondition(game.idea != book.idea && game.idea.lowercased().contains("rocket"))
        precondition(start(.game("run"), "game") != nil && start(.game("sprint"), "game") == nil)
        precondition(start(.adventure("bridge"), "game") != nil)
        precondition(start(.adventure("robo"), "book", "R") != nil)
        precondition(start(.adventure("robo"), "book") == nil)
        precondition(start(.game("rocket"), "book", "R") == nil)
        precondition(start(.book("rabbit-rocket-rescue"), "game") == nil)
        precondition(start(.game("unknown"), "game") == nil)
        precondition(start(book.source, "book", "S") == nil)
        precondition(start(game.source, "game", day: "2026-12-15") == nil)
        precondition(start(book.source, "book", "R", day: "2026-12-07") == nil)
        let final = StudioFocus(sound: "R", position: "f", assignedWords: ["car"])
        precondition(start(book.source, "book", "R", plan: final) == nil)
        precondition(start(game.source, "game", plan: final) != nil)
        let limited = StudioFocus(sound: "R", position: "i", assignedWords: ["rain"])
        precondition(start(book.source, "book", "R", plan: limited) == nil)
        let voiced = StudioFocus(sound: "THV", position: "i", assignedWords: [])
        precondition(start(game.source, "game", plan: voiced) == nil)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = StudioLibrary(root: root)
        let context = StudioContext(owner: owner, connection: nil)
        library.bind(context)
        let fixtures = StudioImagineAccess(sounds: ["R"], books: ["R"], profileLabel: "PrivateStudent")
        for selection in [game, book] {
            let doc = StudioOriginalDocument()
            func apply(_ active: StudioOwner = owner, _ target: StudioFocus = focus,
                       _ allowed: Bool = true, _ date: String = day) -> Bool {
                selection.begin(doc, owner: active, focus: target, today: date, canCreate: allowed)
            }
            precondition(!apply(sibling) && !apply(owner, limited) && !apply(owner, focus, false))
            precondition(!apply(owner, focus, true, "2026-12-15") && doc.idea.isEmpty)
            precondition(apply() && doc.current == nil && doc.idea == selection.idea)
            let themes = ["Add a comet.", "Make it a dinosaur rescue."]
            doc.idea += " I want a playful ending."
            let edited = doc.idea
            doc.idea = selection.themedIdea(themes[0], editing: doc.idea, themes: themes)
            doc.idea = selection.themedIdea(themes[1], editing: doc.idea, themes: themes)
            precondition(doc.idea == edited + " " + themes[1])
            precondition(!apply() && doc.idea.hasSuffix("dinosaur rescue."))
            let brief = try doc.proposal(defaultSound: "L", choices: ["R", "L"], privateLabel: "PrivateStudent")
            precondition(brief.sound == "R" && brief.kind == selection.kind && brief.length == 4)
            precondition(brief.idea == doc.idea && brief.previous == nil && brief.pageIndex == nil)
            precondition(StudioJourneyLocalWriter.supports(brief))
            let data = try StudioAPI.originalRequest(brief, transaction: "test").httpBody!
            let request = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            let original = request["original"] as! [String: Any]
            precondition(Set(original.keys) == ["idea", "length", "sound", "kind"])
            let wire = String(decoding: data, as: UTF8.self)
            for value in [selection.title, "PrivateStudent", "private-assignment", "private-roster", "rabbit-rocket-rescue"] {
                precondition(!wire.contains(value))
            }
            // Use a local, deterministic writer fixture. Exercise the actual
            // review and storage code without signing a transaction or paying.
            let requestText = "Make a " + selection.kind + " about a dinosaur on a rocket."
            let response = try await fixtures.create(requestText, prior: nil, sound: "R", useModel: false)
            try doc.accept(response.item, for: brief, privateLabel: "PrivateStudent")
            precondition(focus.shows(response.item) && !doc.reviewed && !apply())
            for page in doc.pages.indices.dropLast() { doc.approve(page) }
            precondition(!doc.reviewed && library.parent.allSatisfy { $0.id != response.item.id })
            doc.approve(doc.pages.count - 1)
            precondition(doc.reviewed)
            try library.save(response.item, owner: owner)
            doc.clear()
            precondition(apply() && doc.idea == selection.idea)
        }
        let saved = library.parent
        precondition(saved.count == 2 && Set(saved.map(\.kind)) == ["game", "book"])
        let reopened = StudioLibrary(root: root)
        reopened.bind(StudioContext(owner: sibling, connection: nil))
        precondition(reopened.parent.isEmpty)
        reopened.bind(context)
        precondition(reopened.parent == saved && saved.allSatisfy { reopened.seat(for: $0, owner: owner) != nil })
        print("PASS Built-in games, adventures and books, eligibility, edits, reset, and private AI requests")
    }
}
