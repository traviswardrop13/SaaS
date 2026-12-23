"""Check the production progress model using isolated preferences and mock IDs."""
import subprocess
import tempfile
from pathlib import Path

base = Path(__file__).resolve().parents[1]
src = base / "SonaNativePreview/Sources"
test = r"""
import Foundation

enum NativeGame: String, CaseIterable { case glide, sprint, rise, tiles, slice, dino }
struct DailyStory {
    static let gameBreak = 8
    static let games = NativeGame.allCases
    let day, sound: String
    let game: NativeGame
    var id: String { day + "/" + sound + "/" + game.rawValue }
    init(day: String, sound: String, game: NativeGame? = nil, cycleLength: Int? = nil) {
        self.day = day; self.sound = sound; self.game = game ?? .glide
    }
}

@main struct DailyStoryProgressChecks {
    static func main() {
        let key = "test.sona.bookmarks." + UUID().uuidString
        let prefs = UserDefaults(suiteName: key)!
        defer { prefs.removePersistentDomain(forName: key) }
        let a = DailyStoryBookmarks(owner: "first", defaults: prefs)
        let b = DailyStoryBookmarks(owner: "second", defaults: prefs)
        let day = "2026-12-17"
        let other = DailyStory(day: day, sound: "L")
        let story = DailyStory(day: day, sound: "R")
        func restored() -> DailyStoryProgress.Next {
            DailyStoryBookmarks(owner: "first", defaults: prefs).progress(in: story).next
        }
        precondition(restored() == .read(0))
        a.win(story)
        a.accept(7, in: story)
        a.accept(-1, in: story)
        precondition(restored() == .read(0))
        for i in 0..<8 {
            precondition(restored() == .read(i))
            a.accept(i, in: story)
            a.accept(i, in: story)
        }
        precondition(restored() == .play)
        for _ in 0..<3 {
            a.accept(8, in: story)
            precondition(restored() == .play)
        }
        precondition(b.progress(in: story).next == .read(0))
        b.accept(0, in: story)
        precondition(a.progress(in: other).next == .read(0))
        a.win(story)
        a.win(story)
        for i in 8..<12 {
            precondition(restored() == .read(i))
            a.accept(i, in: story)
        }
        a.accept(12, in: story)
        precondition(restored() == .finished)
        precondition(a.progress(in: DailyStory(day: "2026-12-18", sound: "R")).next == .read(0))
        a.erase()
        precondition(restored() == .read(0) && b.progress(in: story).next == .read(1))
        precondition(DailyStory.selected(day: day, sound: "R", available: []) == nil)
        for allowed in [[NativeGame.sprint], [.rise, .tiles], [.dino, .glide, .slice]] {
            let chosen = (10..<(10 + allowed.count)).map {
                DailyStory.selected(day: "2026-03-\($0)", sound: "R", available: allowed)!.game
            }
            precondition(Set(chosen) == Set(allowed))
        }
        print("PASS twelve spoken pages, mission gate, duplicate callbacks, loss, restore, profile and sound isolation, eligibility and reset.")
    }
}
"""
with tempfile.TemporaryDirectory() as folder:
    path = Path(folder)
    (path/"checks.swift").write_text(test)
    subprocess.run(["swiftc", "-module-cache-path", str(path/"cache"), "-parse-as-library", str(src/"DailyStoryProgress.swift"),
                    str(path/"checks.swift"), "-o", str(path/"test")], check=True)
    subprocess.run([str(path/"test")], check=True)
