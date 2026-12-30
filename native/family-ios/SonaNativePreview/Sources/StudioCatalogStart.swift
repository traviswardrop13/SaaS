#if DEBUG || SONA_STUDIO
import Foundation

enum StudioCatalogSource: Equatable {
    case game(String), adventure(String), book(String)

    var identifier: String {
        switch self {
        case .game(let key): return "game-" + key
        case .adventure(let key): return "adventure-" + key
        case .book(let key): return "book-" + key
        }
    }
}

/// A local, short-lived selection. Only the editable idea, kind, length and sound
/// become a new original brief. No catalog text, progress or profile is attached.
struct StudioCatalogStart: Equatable {
    let source: StudioCatalogSource
    let title, idea, kind: String
    let owner: StudioOwner
    let focus: StudioFocus

    init?(source: StudioCatalogSource, title: String, kind: String, bookSound: String?,
          owner: StudioOwner, focus: StudioFocus, today: String) {
        guard focus.covers(today), StudioCatalog.shared.words[focus.sound]?.isEmpty == false,
              focus.allowsCreation(kind: kind, sound: focus.sound) else { return nil }
        switch kind {
        case "book": guard bookSound?.uppercased() == focus.sound else { return nil }
        case "game": guard bookSound == nil else { return nil }
        default: return nil
        }
        let premise: String?
        switch source {
        case .game(let key):
            guard kind == "game" else { return nil }
            premise = StudioCatalogIdeas.games[key]
        case .adventure(let key):
            premise = StudioCatalogIdeas.games[key]
        case .book(let key):
            guard kind == "book" else { return nil }
            // Ten old adventures are books now ("story-robo"). They keep the
            // idea written for the adventure.
            premise = StudioCatalogIdeas.books[key]
                ?? (key.hasPrefix("story-") ? StudioCatalogIdeas.games[String(key.dropFirst(6))] : nil)
        }
        guard let premise, !premise.isEmpty else { return nil }
        self.source = source
        self.title = title
        self.kind = kind
        self.idea = premise
        self.owner = owner
        self.focus = focus
    }

    // Switching theme chips replaces just the last suggestion. Preserve the
    // rest of the parent's wording, including an edited premise.
    func themedIdea(_ theme: String, editing text: String, themes: [String]) -> String {
        var base = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = themes.first(where: { base == $0 || base.hasSuffix(" " + $0) }) {
            base.removeLast(last.count)
            base = base.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (base.isEmpty ? idea : base) + " " + theme
    }

    /// StoreKit can finish after the code check, or refresh while a parent is
    /// typing. Initialize a blank document only. Never overwrite an edit.
    @MainActor func begin(_ project: StudioOriginalDocument, owner: StudioOwner, focus: StudioFocus,
                          today: String, canCreate: Bool) -> Bool {
        guard canCreate, self.owner == owner, self.focus == focus, focus.covers(today),
              !project.busy, project.current == nil, project.idea.isEmpty, project.sound.isEmpty else { return false }
        project.kind = kind
        project.sound = focus.sound
        project.length = 4
        project.idea = idea
        return true
    }
}
#endif
