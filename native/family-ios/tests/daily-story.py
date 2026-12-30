"""Today's story: the right sound every day, a word on every page, then the game.

Runs the shipping catalog, picker and saved progress against the real Books.json.
"""
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

project = Path(__file__).resolve().parents[1]
source = project / "SonaNativePreview/Sources"
game = (source / "GamesView.swift").read_text()
game = game[game.index("enum NativeGame:"):game.index("    var cover:")] + "}\n"
sounds = re.search(r"static let sounds = \[.*?\]", (source / "GrownUpsView.swift").read_text()).group()
calendar = (source / "DailyArcade.swift").read_text().split("struct ArcadeStanding:")[0]
runner = r'''
@main struct Check {
    SOUNDS
    static func check(_ value: Bool, _ why: String) { if !value { print("FAIL " + why); exit(1) } }

    static func main() throws {
        let args = CommandLine.arguments
        let catalog = try JSONDecoder().decode(NativeBookCatalog.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
        let art = URL(fileURLWithPath: args[2])
        let all = NativeGame.featured
        let start = "2027-01-02"
        var pages = 0

        for book in catalog.books {
            check(sounds.contains(book.sound), book.title + " has no such sound")
            for path in [book.cover] + book.pages.map(\.art) {
                check(FileManager.default.fileExists(atPath: art.appendingPathComponent(String(path.dropFirst(8))).path), "missing " + path)
            }
            for page in book.pages {
                pages += 1
                let words = page.text.lowercased().split { !$0.isLetter && $0 != "'" }.map { $0.trimmingCharacters(in: ["'"]) }
                check(page.key.map(words.contains) == true, book.title + " cannot ask for a word on: " + page.text)
                check(!page.text.lowercased().contains("helper map"), "the adventure map is gone")
            }
        }

        // Every sound has a story every day, its own, and each book has its turn.
        for sound in sounds {
            let shelf = catalog.shelf(sound: sound, on: start)
            check(!shelf.isEmpty, "no story for " + sound)
            var seen = [String]()
            for n in 0..<(shelf.count * 2) {
                let day = ArcadeCalendar.shift(start, days: n)
                let story = DailyStory.selected(day: day, sound: sound, books: shelf, games: all)!
                check(story.book.sound == sound && story.game != nil, "the wrong story for " + sound)
                check(story == DailyStory.selected(day: day, sound: sound, books: shelf, games: all)!, "it changed during the day")
                seen.append(story.book.id)
            }
            check(Set(seen.prefix(shelf.count)).count == shelf.count, "a book came back early for " + sound)
            check(Array(seen.prefix(shelf.count)) == Array(seen.suffix(shelf.count)), "the turn order changed for " + sound)
        }
        let games = (0..<all.count).map { DailyStory.selected(day: ArcadeCalendar.shift(start, days: $0), sound: "R",
            books: catalog.shelf(sound: "R", on: start), games: all)!.game! }
        check(Set(games) == Set(all), "every game has its turn")

        // Halloween stays in October, and a family only gets what it can open.
        check(!catalog.shelf(sound: "S", on: start).contains { $0.season != nil }, "a Halloween book in January")
        check(catalog.shelf(sound: "s", on: "2026-10-20").contains { $0.season != nil }, "no Halloween book in October")
        let rory = catalog.books.filter { $0.id == "rory-rainbow" }
        for n in 0..<8 {
            let story = DailyStory.selected(day: ArcadeCalendar.shift(start, days: n), sound: "R", books: rory, games: [.slice])!
            check(story.book.id == "rory-rainbow" && story.game == .slice, "a locked book or game")
        }
        check(DailyStory.selected(day: start, sound: "R", books: [], games: all) == nil, "a story with no book")
        check(DailyStory.selected(day: "soon", sound: "R", books: rory, games: all) == nil, "a day that is not a day")

        // Story, then the game, then done. Saved for each child, for one day.
        let suite = "test.sona." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set("old", forKey: "sona.daily-story.bookmarks.v1.first")
        let story = DailyStory.selected(day: start, sound: "R", books: rory, games: all)!
        let first = DailyStoryBookmarks(owner: "first", defaults: prefs), second = DailyStoryBookmarks(owner: "second", defaults: prefs)
        func again() -> DailyStoryProgress.Next { DailyStoryBookmarks(owner: "first", defaults: prefs).next(in: story) }
        check(again() == .read(0), "starts at the cover")
        first.finishGame(story)
        check(again() == .read(0), "the game never comes before the story")
        first.turn(to: 5, in: story)
        check(again() == .read(5) && second.next(in: story) == .read(0), "keeps this child's page")
        check(prefs.object(forKey: "sona.daily-story.bookmarks.v1.first") == nil, "the adventure bookmark is cleared")
        first.finishReading(story)
        first.turn(to: 2, in: story)
        check(again() == .play, "the game comes after the story")
        let cheaper = DailyStory.selected(day: start, sound: "R", books: rory, games: [.slice])!
        check(first.next(in: cheaper) == .play, "a change of game keeps the story read")
        let none = DailyStory.selected(day: start, sound: "R", books: rory, games: [])!
        check(none.game == nil && first.next(in: none) == .finished, "no game to open: the story is the day")
        first.finishGame(story)
        check(again() == .finished, "done for today")
        let tomorrow = DailyStory.selected(day: ArcadeCalendar.shift(start, days: 1), sound: "R", books: rory, games: all)!
        check(first.next(in: tomorrow) == .read(0), "a new day starts again")
        first.erase()
        check(again() == .read(0), "erased with the child")
        print("PASS \(sounds.count) sounds, \(catalog.books.count) books, \(pages) pages with a word to say, story then game")
    }
}
'''
with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    code = tmp / "TodayStory.swift"
    parts = [calendar, game] + [(source / (n + ".swift")).read_text() for n in ("BookCatalog", "DailyStory", "DailyStoryProgress")]
    code.write_text("\n".join(parts) + runner.replace("SOUNDS", sounds))
    swiftc = ["xcrun", "swiftc"] if shutil.which("xcrun") else ["swiftc"]
    subprocess.run([*swiftc, "-parse-as-library", "-module-cache-path", str(tmp / "cache"), str(code), "-o", str(tmp / "run")], check=True)
    subprocess.run([str(tmp / "run"), str(project / "SonaNativePreview/Content/Books.json"), str(project / "Artwork")], check=True)
