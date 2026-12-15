#!/usr/bin/env python3
"""Exercise the protected child-play drawing lookup with disposable passport seats."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

src = Path(__file__).resolve().parents[1]/"SonaNativePreview/Sources"
play = (src/"StudioPlay.swift").read_text()
turn = (src/"StudioWorldTurn.swift").read_text()
assert ".studioPlayCasting(activity, at: index)" in turn
assert ".studioPlayCasting(activity, at: index)" in play
assert ".studioPlayCasting(activity, at: active)" in play
assert ".studioPlayCasting(activity, at: i)" in play
# Run the first-open gate for a book, a normal game and a journey game.
# Substitute strings for views while retaining the actual switch patterns.
opening = play.split("switch phase {", 1)[1].split("VStack(spacing: 18)", 1)[0]
opening = opening.replace("cover(done: false)", 'return "cover"')
casting = play.split("// MARK: - Child play casting\n", 1)[1].split("// MARK: - Child play screens\n", 1)[0]
# Real StudioActivity.reading(alternate:) removes the fork from the selected branch.
fixture = """
import SwiftUI
enum InitialPhase { case cover, opening }
struct ActivityRoute { let kind: String, hasJourney: Bool }
func firstScreen(_ activity: ActivityRoute) -> String {
    let phase = InitialPhase.cover
    switch phase {
    """ + opening + """
        return "opening"
    }
}
struct StudioStep: Equatable { let script: String? }
struct StudioActivity: Equatable {
    var title: String
    let steps: [StudioStep]
    var alternate: [StudioStep]?
    func reading(alternate right: Bool) -> Self {
        Self(title:title, steps:right ? alternate ?? steps : steps, alternate:nil)
    }
}
#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
struct Seat { var activity:StudioActivity; var borrowed = false; var token = 1 }
struct Scope { let owner:Int }
@MainActor final class Library {
    var context:Scope? = Scope(owner:7)
    var queries = 0
    func page(for seat:Seat) -> Int? { seat.token == context?.owner ? 1 : nil }
    func journeyCasting(_ item:StudioActivity, owner:Int, step:StudioStep) -> (png:Data,actorID:String?)? {
        queries += 1
        guard item.title == "Game" || item.alternate != nil else { fatalError("Lost original fork") }
        return (Data([UInt8(owner)]),step.script)
    }
}
struct StudioPassportShortcut { let library:Library; var seat:Seat }
enum SeatKey:EnvironmentKey { static let defaultValue: StudioPassportShortcut? = nil }
extension EnvironmentValues {
    var studioIslandShortcut:StudioPassportShortcut? { self[SeatKey.self] }
}
extension View { func studioScriptDrawing(png:Data?,actorID:String?) -> some View { self } }
#endif
"""
checks = """
@main enum Checks {
    @MainActor static func main() {
        precondition(firstScreen(ActivityRoute(kind:"book",hasJourney:false)) == "cover")
        for map in [false,true] {
            precondition(firstScreen(ActivityRoute(kind:"game",hasJourney:map)) == "opening",
                         "Opening a Studio game should not require a second start tap")
        }
        let game = StudioActivity(title:"Game", steps:[.init(script:"pilot"),.init(script:"driver")])
        _ = Text("Scene").studioPlayCasting(game, at:0)
#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        let library = Library()
        var shortcut = StudioPassportShortcut(library:library,seat:Seat(activity:game,token:7))
        let round = StudioPlayCasting(activity:game,index:1)
        precondition(round.resolve(nil) == nil)
        precondition(round.resolve(shortcut)?.actorID == "driver")
        shortcut.seat.borrowed = true
        precondition(round.resolve(shortcut) == nil)
        shortcut.seat.borrowed = false
        library.context = Scope(owner:8)
        precondition(round.resolve(shortcut) == nil)
        library.context = Scope(owner:7)
        shortcut.seat.activity.title = "New edition"
        precondition(round.resolve(shortcut) == nil)
        let story = StudioActivity(title:"Book", steps:[.init(script:"hero")], alternate:[.init(script:"alternate")])
        shortcut.seat.activity = story
        for right in [false,true] {
            let page = StudioPlayCasting(activity:story.reading(alternate:right),index:0)
            precondition(page.resolve(shortcut)?.actorID == (right ? "alternate" : "hero"))
        }
        precondition(StudioPlayCasting(activity:story,index:1).resolve(shortcut) == nil)
        precondition(library.queries == 3)
#endif
    }
}
"""
with TemporaryDirectory() as temp:
    path = Path(temp)
    code = path/"Play.swift"
    code.write_text(fixture + casting + checks)
    for flags in [["DEBUG"], ["SONA_STUDIO","SONA_STUDIO_SALES"], ["SONA_STUDIO","SONA_STUDIO_SALES","SONA_STUDIO_JOURNEYS"]]:
        subprocess.run(["swiftc","-module-cache-path",str(path/"cache"),"-parse-as-library","-swift-version","5", *["-D"+f for f in flags], str(code),"-o",str(path/"test")],check=True)
        subprocess.run([str(path/"test")], check=True)
print("PASS child casting in review and Journey builds, no-op in standard sales, both book branches, changed edition/owner and shared seat guards")
