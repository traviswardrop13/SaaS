"""Check local Daily Adventure stories, illustrations, words and calendar rotation."""
import re
import subprocess
import tempfile
from pathlib import Path

project = Path(__file__).resolve().parents[1]
source = project / "SonaNativePreview/Sources"
game = (source / "GamesView.swift").read_text()
game = game[game.index("enum NativeGame:"):game.index("    var cover:")] + "}\n"
sounds = (source / "GrownUpsView.swift").read_text()
sounds = re.search(r"static let sounds = \[.*?\]", sounds).group()
calendar = (source / "DailyArcade.swift").read_text().split("struct ArcadeStanding:")[0]
runner = r'''
import ImageIO
@main struct Check {
    // Reviewed against the sound, rather than just checking the first letter.
    static let targets: [String: String] = [
        "P": "pip peach puzzle plan perfect place",
        "B": "ben boat boy bright bravo back",
        "M": "mia moon my moment magic morning",
        "N": "nell nest no nod nice night",
        "T": "tess tree twist try time tomorrow",
        "D": "dot duck dear do did dreams",
        "K": "kit kite clue can cool called",
        "G": "gus goat goodness great good got",
        "F": "finn fish funny fix fantastic friend",
        "V": "val vine very brave victory visit",
        "S": "sam sun surprise see super soon",
        "Z": "zoe zebra puzzling zip amazing snooze",
        "SH": "shelly shell shock share show shuteye",
        "CH": "chip cherry challenge chance cheers champ",
        "J": "jack jewel joke just job journey",
        "L": "lou leaf look little lovely later",
        "R": "ruby rose really ready right rest",
        "TH": "theo thumb earth think thank path",
        "THV": "heather feather that together there another"
    ]

    static func main() {
        let inventory = Set([NativeGame.glide, .sprint, .rise, .dino, .tiles, .slice])
        let root = URL(fileURLWithPath:CommandLine.arguments[1])
        precondition(Set(sounds) == Set(targets.keys))
        precondition(Set(DailyStory.games) == inventory && DailyStory.games.count == inventory.count)
        for day in ["2026-12-28","2024-02-27","2027-03-13","2027-11-06"] {
            let cycle = (0..<inventory.count).map { DailyStory(day:ArcadeCalendar.shift(day,days:$0),sound:"R").game }
            precondition(Set(cycle) == inventory)
        }
        let day = "2026-12-17"
        let normal = DailyStory(day: day, sound:"R")
        precondition(normal == DailyStory(day: day, sound:" r "))
        precondition(normal == DailyStory(day: day, sound:""))
        precondition(normal == DailyStory(day: day, sound:"R", game:.soccer))
        precondition(normal.id != DailyStory(day:day,sound:"S").id)
        precondition(DailyStory(day:day,sound:"R",game:.rise).game == .rise)
        precondition(DailyStory.selected(day:day,sound:"R",available:[.rise])?.game == .rise)
        precondition(DailyStory.selected(day:day,sound:"R",available:[.rise,.soccer])?.game == .rise)
        let next = ArcadeCalendar.shift(day,days:1)
        precondition(normal.id != DailyStory(day:next,sound:"R").id)
        // Include every active subset and the real day-selection code.
        for mask in 1..<(1 << inventory.count) {
            let eligible = DailyStory.games.enumerated().compactMap { i, game in
                mask & (1 << i) != 0 ? game : nil
            }
            let count = eligible.count
            var history = [DailyStory]()
            for offset in -12...12 {
                let date = ArcadeCalendar.shift(day, days:offset)
                let book = DailyStory.selected(day:date,sound:"R",available:eligible)!
                precondition(eligible.contains(book.game))
                if history.count >= count {
                    let prior = history[history.count-count]
                    precondition(prior.game == book.game && prior.title != book.title)
                }
                if history.count >= count*2 {
                    precondition(history[history.count-count*2].title == book.title)
                }
                let alternative = DailyStory(day:date,sound:"R",game:book.game)
                precondition((book.title == alternative.title) == (book.id == alternative.id))
                history.append(book)
            }
        }
        var paths = Set<String>()
        var ids = Set<String>()
        var longest = 0
        for sound in sounds {
            let expected = Set(targets[sound]!.split(separator:" ").map(String.init))
            var used = Set<String>()
            var plots = Set<String>()
            for offset in 0..<(2 * inventory.count) {
                let day = ArcadeCalendar.shift(day,days:offset)
                let story = DailyStory(day:day,sound:sound)
                let other = DailyStory(day:day,sound:sound == "R" ? "S" : "R")
                precondition(story.game == other.game && story.sound == sound)
                precondition(DailyStory(day:day,sound:sound,game:.tiles).game == .tiles)
                precondition(ids.insert(story.id).inserted)
                precondition(!story.title.isEmpty && !story.mission.isEmpty)
                precondition(plots.insert(story.title).inserted)
                precondition(DailyStory.gameBreak == 8 && story.pages.count == 12)
                precondition(Set(story.pages.map(\.art)).count == 12)
                precondition(Set(story.pages.map(\.word)).count >= 5)
                for (i,page) in story.pages.enumerated() {
                    precondition(page.id == i && page.text != other.pages[i].text)
                    precondition(!page.text.contains("#") && !page.word.isEmpty)
                    precondition(expected.contains(page.word), "\(sound) \(page.word)")
                    let words = page.text.lowercased().split { !$0.isLetter }
                    precondition(words.contains(Substring(page.word)), page.text)
                    used.insert(page.word)
                    longest = max(longest,words.count)
                    precondition(words.count <= 23, page.text)
                    let suffix = i < 8 ? "s0\(i+1)" : "e0\(i-7)"
                    precondition(page.art.hasPrefix("/assets/adventure/") && page.art.hasSuffix("/\(suffix).webp"))
                    if paths.insert(page.art).inserted {
                        let url = root.appendingPathComponent(String(page.art.dropFirst("/assets/".count)))
                        guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
                              let art = CGImageSourceCreateImageAtIndex(src,0,nil),
                              art.width >= 500, art.height > art.width else {
                            fatalError("Missing or invalid portrait " + page.art)
                        }
                    }
                }
            }
            precondition(used == expected)
        }
        print("Daily Adventure • \(ids.count) stories • \(ids.count * 12) pages • \(paths.count) local pictures • longest page \(longest) words")
    }
}
'''
with tempfile.TemporaryDirectory() as output:
    tmp = Path(output)
    file = tmp / "DailyStories.swift"
    file.write_text(calendar + game + (source / "DailyStory.swift").read_text()
                    + (source / "DailyStoryProgress.swift").read_text() + runner.replace(
        "@main struct Check {", "@main struct Check {\n    " + sounds))
    subprocess.run(["xcrun","swiftc","-parse-as-library","-module-cache-path",str(tmp / "modules"),
                    str(file),"-o",str(tmp / "stories")],check=True)
    subprocess.run([str(tmp / "stories"),str(project / "Artwork")],check=True)
