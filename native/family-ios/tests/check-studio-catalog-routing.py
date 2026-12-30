#!/usr/bin/env python3
"""Compile the shelf's actual selection and tap handlers without SwiftUI or StoreKit."""
from pathlib import Path
from shutil import copyfile
import subprocess
import sys
import tempfile

project = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
src = project / "SonaNativePreview/Sources"
app = (src / "SonaNativePreviewApp.swift").read_text()
books = (src / "BookShelfView.swift").read_text()
catalog = (src / "BookCatalog.swift").read_text()
games = (src / "GamesView.swift").read_text()
grownups = (src / "GrownUpsView.swift").read_text()
adventures = (src / "AdventureView.swift").read_text()
shelf = (src / "StudioShelf.swift").read_text()
editor = (src / "StudioEditor.swift").read_text()


def between(code, first, last):
    i = code.index(first)
    return code[i:code.index(last, i)]


for screen, source in [(games, ".game(game.shippingID)"), (games, ".adventure(story.game)"),
                       (books, ".book(book.id)")]:
    if "StudioCustomize(source: " + source not in screen:
        sys.exit("Missing parent customization on " + source)
gate = between(grownups, "struct StudioCatalogGate:", "struct GrownUpsCodeCheck:")
assert "if unlocked {" in gate and "entry.editor()" in gate and "GrownUpsCodeCheck" in gate
assert "StudioCatalogGate(entry: entry)" in app
assert 'studioStarter' not in app + editor + shelf
assert '.contextMenu' in shelf and '.accessibilityAction(named:' in shelf
assert "catalogStart(request.source) == request" in app
assert 'StudioCreateButton' not in games and 'StudioCreateButton' not in books
assert 'shelf?.create?("game")' in (src / "HomeView.swift").read_text()
assert "StudioCatalogGate(entry: entry)" in between(app, "else if let request = newStudioRequest,", "Back to the shelf")
assert r".environment(\.studioNewActivityKind, request.kind)" in app
assert "storefront: storefront(allowsWebsiteRestore: true)" in between(app, "private var studioEntry:", "private var studioSeats:")
assert "premiumAccess: records.studioPremiumAccess(for: owner)" in shelf
assert "openPremium: openPremium, premiumVisit: premiumVisit" in shelf
assert "onDismiss: { premiumVisit += 1 }" in shelf
assert "SonaNavigation { storefront() }" in shelf
assert "@State private var fromScratch = true" in editor
assert "prepareShelfDraft()" in between(editor, ".task(id: premiumVisit)", ".onChange(of: premiumAccess)")

# Keep controls for source availability local to this test. The product code
# chooses which permission matters, when to recheck it and what to show next.
code = """
import Foundation
private enum BookArtworkError: Error { case unavailable }
""" + between(catalog, "struct NativeBookCatalog:", "enum BookCalendar") + """
enum BookShelfView {
""" + between(books, "static func customizableBook(", "    #endif") + """
}
""" + between(games, "enum NativeGame:", "struct GamesView:") + between(
    adventures, "private enum AdventureLoadError:", "private enum AdventureColors") + """
enum FamilyHomework {
    static func localDay(_ date: Date) -> String { "2026-12-13" }
}
@MainActor final class NativeFamilyState {
    enum Grant { case stripe, apple, parentLifetime }
    struct Access { var grants: Set<Grant> = [] }
    enum Origin: String { case app, website }
    struct Child { var origin = Origin.app; var slot = "1" }
    struct Family { var origin = Origin.app; var sourceFingerprint = "household" }
    struct Document { var primaryFamily: Family? = Family() }
    var activeID: Child? = Child()
    var document: Document? = Document()
    var entitlement = Access()
    var isPreview = false
}
""" + between(shelf, "extension NativeFamilyState {", "/// Observe saves") + """
@main @MainActor final class Route {
    struct Permissions {
        var allowsStory = true
        var game = true
        var book = true
        func allows(_ source: NativeGame) -> Bool { game }
        func allowsBook(named title: String) -> Bool { book }
    }
    struct Family { var libraryAccess = Permissions() }
    struct Shelf { var context: StudioContext?; var storageFailed = false }
    enum Sheet { case studioCatalog, other }

    var family = Family()
    var foundStories = try! NativeAdventureCatalog.bundled.get().stories
    var studioFocus = StudioFocus(sound: "R", position: "i", assignedWords: [])
    var studioContext: StudioContext? = StudioContext(owner: StudioOwner(origin: "test", slot: "kid",
        fingerprint: "local", preview: true), connection: nil)
    lazy var studio = Shelf(context: studioContext)
    var catalogRequest: StudioCatalogStart?
    private var newStudioRequest: StudioNewRequest?
    var sheet: Sheet?
    var experience: String?
    var reminderExiting = false

    var preparedShelfToken: UUID?
    var newActivityKind: String? { newStudioRequest?.kind }
    var draft, remix: StudioActivity?
    var maker = StudioMaker()
    let original = StudioOriginalDocument()
    var catalogSession: StudioCatalogStart? { catalogRequest }
""" + between(editor, "private func prepareShelfDraft()", "    private func startCatalogDraft()") + """
""" + between(app, "private struct StudioNewRequest:", "    private func studioPlay(") + """
    static func main() throws { try Route().exercise() }
    func exercise() throws {
        let records = NativeFamilyState()
        let owner = records.studioOwner!
        precondition(!records.studioPremiumAccess(for: owner))
        records.entitlement.grants = [.apple]
        precondition(!records.studioPremiumAccess(for: owner))
        records.entitlement.grants.insert(.stripe)
        precondition(records.studioPremiumAccess(for: owner))
        records.entitlement.grants = [.parentLifetime]
        precondition(records.studioPremiumAccess(for: owner))
        records.activeID?.slot = "2"
        precondition(!records.studioPremiumAccess(for: owner))
        records.activeID?.slot = "1"
        records.document?.primaryFamily?.sourceFingerprint = "other"
        precondition(!records.studioPremiumAccess(for: owner))
        records.document?.primaryFamily?.sourceFingerprint = "household"
        records.isPreview = true
        precondition(!records.studioPremiumAccess(for: owner))
        records.isPreview = false
        records.activeID?.origin = .website
        precondition(records.studioOwner == nil)
        precondition(StudioCatalogIdeas.formatHint(in:"Write a storybook about a whale") == "book")
        precondition(StudioCatalogIdeas.formatHint(in:"Build a GAME about rockets") == "game")
        precondition(StudioCatalogIdeas.formatHint(in:"Make a game and book") == nil)
        precondition(StudioCatalogIdeas.formatHint(in:"A bookmark") == nil)
        let makeBook = newStudioAction("book")!
        let makeGame = newStudioAction("game")!
        precondition(newStudioAction("unknown") == nil)
        studioFocus = .init(sound: "R", position: "f", assignedWords: ["car"])
        precondition(newStudioAction("book") == nil && newStudioAction("game") != nil)
        studioFocus = .init(sound: "R", position: "i", assignedWords: [],
            assignment: .init(id: "old", start: "2026-12-01", due: "2026-12-02"))
        precondition(newStudioAction("book") == nil && newStudioAction("game") == nil)
        studioFocus = .init(sound: "S", position: "i", assignedWords: [])
        makeBook()
        precondition(sheet == nil)
        studioFocus = .init(sound: "R", position: "i", assignedWords: [])
        studio.storageFailed = true
        makeGame()
        precondition(sheet == nil)
        studio.storageFailed = false
        let prior = studioContext
        studioContext = nil
        makeGame()
        precondition(sheet == nil)
        studioContext = prior
        makeBook()
        makeGame()
        precondition(sheet == .studioCatalog && newStudioRequest?.kind == "book")
        prepareShelfDraft()
        precondition(original.kind == "book" && maker.mode == "book")
        original.kind = "game"
        prepareShelfDraft()
        precondition(original.kind == "game", "A delayed restore overwrote the parent's edits")
        original.clear()
        prepareShelfDraft()
        precondition(original.kind == "book")
        sheet = nil
        makeGame()
        precondition(sheet == .studioCatalog && newStudioRequest?.kind == "game")
        sheet = nil
        newStudioRequest = nil
        precondition(catalogAction(.game("rocket")) == nil)
        let game = StudioCatalogSource.game("dino")
        let book = StudioCatalogSource.book("rabbit-rocket-rescue")
        let tap = catalogAction(game)!
        let read = catalogAction(book)!
        family.libraryAccess.game = false
        family.libraryAccess.book = false
        family.libraryAccess.allowsStory = false
        tap()
        read()
        precondition(sheet == nil && catalogRequest == nil)
        precondition(catalogAction(.adventure("robo")) == nil)
        family.libraryAccess = Permissions()
        let old = studioContext
        studioContext = nil
        tap()
        precondition(sheet == nil)
        studioContext = old
        experience = "playing"
        read()
        precondition(sheet == nil)
        experience = nil
        tap()
        read()
        precondition(sheet == .studioCatalog && catalogRequest?.source == game)
        sheet = nil
        read()
        precondition(sheet == .studioCatalog && catalogRequest?.source == book)
        sheet = nil
        studioFocus = .init(sound: "S", position: "i", assignedWords: [])
        read()
        tap()
        precondition(sheet == nil && catalogAction(book) == nil)
        studioFocus = .init(sound: "R", position: "i", assignedWords: [])
        precondition(catalogAction(.book("rory-halloween")) == nil)
        precondition(BookShelfView.customizableBook(id: "rory-halloween", on: "2026-10-31") != nil)
        precondition(BookShelfView.customizableBook(id: "rory-halloween", on: "2026-11-01") == nil)
        var requests = 0
        let sounds = StudioCatalog.shared.words.keys.sorted()
        precondition(!sounds.isEmpty)
        func verify(_ start: StudioCatalogStart) {
            let doc = StudioOriginalDocument()
            let begun = start.begin(doc, owner: studioContext!.owner, focus: start.focus,
                                    today: "2026-12-13", canCreate: true)
            precondition(begun)
            let themes = StudioCatalogIdeas.themes.map { $0.1 }
            for text in [start.idea] + themes.map({ start.themedIdea($0, editing: start.idea, themes: themes) }) {
                doc.idea = text
                for length in [4, 6] {
                    doc.length = length
                    let brief = try? doc.proposal(defaultSound: start.focus.sound, choices: [start.focus.sound],
                                                  privateLabel: "PrivateStudent")
                    precondition(brief?.idea == text && brief?.kind == start.kind &&
                                 brief?.sound == start.focus.sound && brief?.length == length, start.title + " " + text)
                    requests += 1
                }
            }
        }
        for sound in sounds {
            studioFocus = .init(sound: sound, position: "i", assignedWords: [])
            for kind in ["game", "book"] {
                original.clear()
                maker = StudioMaker()
                for prompt in StudioCatalogIdeas.starters(kind:kind, sound:sound) {
                    preparedShelfToken = nil
                    newStudioAction(kind)!()
                    precondition(sheet == .studioCatalog)
                    prepareShelfDraft()
                    precondition(original.kind == kind && original.current == nil && !original.busy)
                    precondition(original.idea.isEmpty)
                    original.idea = prompt
                    prepareShelfDraft()
                    precondition(original.idea == prompt)
                    _ = try original.proposal(defaultSound:sound, choices:sounds, privateLabel:"PrivateStudent")
                    original.idea = "Keep this edit"
                    prepareShelfDraft()
                    precondition(original.idea == "Keep this edit")
                    original.clear()
                    prepareShelfDraft()
                    precondition(original.idea.isEmpty)
                    sheet = nil
                    original.clear()
                }
                preparedShelfToken = nil
                newStudioAction(kind)!()
                prepareShelfDraft()
                precondition(original.idea.isEmpty)
                original.idea = "A dinosaur helps a friend on a rocket."
                let brief = try original.proposal(defaultSound: newStudioRequest!.focus.sound, choices: sounds,
                                                  privateLabel: "PrivateStudent")
                precondition(brief.kind == kind && brief.sound == sound && catalogRequest == nil)
                sheet = nil
            }
            for game in NativeGame.allCases {
                guard NativeGame.featured.contains(game) else {
                    precondition(catalogStart(.game(game.shippingID)) == nil)
                    continue
                }
                let start = catalogStart(.game(game.shippingID))!
                precondition(start.title == game.title)
                verify(start)
            }
            for story in foundStories {
                let start = catalogStart(.adventure(story.game))
                if story.talk && story.sound != sound {
                    precondition(start == nil)
                    continue
                }
                precondition(start?.kind == (story.talk ? "book" : "game") && start?.title == story.gameName)
                verify(start!)
            }
        }
        let oldAction = catalogAction(.adventure("bridge"))!
        foundStories = []
        oldAction()
        precondition(sheet == nil && catalogAction(.adventure("bridge")) == nil)
        let catalog = try NativeBookCatalog.bundled.get()
        for item in catalog.books {
            studioFocus = .init(sound: item.sound, position: "i", assignedWords: [])
            let canStart = item.inSeason(on: "2026-12-13") && item.isOpen(on: "2026-12-13")
                && StudioCatalog.shared.words[item.sound]?.isEmpty == false
            precondition((catalogAction(.book(item.id)) != nil) == canStart, item.title)
            if StudioCatalog.shared.words[item.sound]?.isEmpty == false {
                verify(StudioCatalogStart(source: .book(item.id), title: item.title, kind: "book",
                       bookSound: item.sound, owner: studioContext!.owner, focus: studioFocus, today: "2026-12-13")!)
            }
        }
        print("PASS", requests, "catalog request variations, stale taps, active child, locked content, seasonal dates and found adventures")
        print("PASS", sounds.count * 2, "blank game/book starts, 144 preserved parent ideas, restore, reset, Premium grants and family isolation")
    }
}
"""

with tempfile.TemporaryDirectory(prefix="sona-studio-route-") as tmp:
    root = Path(tmp)
    adapter = root / "Route.swift"
    adapter.write_text(code)
    for file in ["Books.json", "Adventures.json", "StudioCatalog.json", "StudioScript.txt", "StudioOriginal.txt", "StudioBrief.txt"]:
        copyfile(src.parent / "Content" / file, root / file)
    modules = ["StudioModels", "StudioMaker", "StudioLibrary", "StudioOriginalEditorModel", "StudioCatalogStart", "StudioCatalogIdeas"]
    subprocess.run(["swiftc", "-swift-version", "5", "-DSONA_STUDIO", "-DSONA_STUDIO_SALES",
                    "-DSONA_STUDIO_JOURNEYS", "-module-cache-path", root / "modules",
                    *(src / (name + ".swift") for name in modules), project/"tests/StudioSampleIdeas.swift", adapter, "-o", root / "test"], check=True)
    subprocess.run([root / "test"], check=True)
