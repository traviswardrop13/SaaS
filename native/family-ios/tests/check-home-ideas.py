"""Exercise the Swift Home prompt sequence with both kinds of practice plans."""
from pathlib import Path
import subprocess, tempfile

sources = Path(__file__).resolve().parents[1] / "SonaNativePreview" / "Sources"
home = (sources / "HomeView.swift").read_text()
app = (sources / "SonaNativePreviewApp.swift").read_text()
ideas = (sources / "StudioCatalogIdeas.swift").read_text()
assert 'static func homeExamples(' in ideas, 'Home needs one rotating suggestion instead of static chips'
assert '"What should we play?"' in home and 'Image(buddy.asset)' in home
assert 'home-studio-shuffle' not in home
assert '.studioStarter, request.prompt' in app and 'StudioCatalogGate(entry: entry)' in app
assert 'section == .home && sheet == nil && experience == nil' in app
assert 'accessibilityVoiceOverEnabled' in home and 'accessibilityReduceMotion' in home
check = r'''
import Foundation

struct StudioCatalog { static let shared = StudioCatalog(); let words = ["R":["rocket"], "SH":["shell"]] }

@main enum Check {
    static func main() {
        for sound in ["R", "SH"] {
            for books in [false, true] {
                let cycle = StudioCatalogIdeas.homeExamples(sound:sound, includeBooks:books)
                precondition(cycle.count == (books ? 8 : 4))
                precondition(Set(cycle.map(\.text)).count == cycle.count)
                for (slot, entry) in cycle.enumerated() {
                    let kind = books && !slot.isMultiple(of: 2) ? "book" : "game"
                    precondition(entry.kind == kind && entry.index == (books ? slot/2 : slot))
                    let original = StudioCatalogIdeas.starters(kind:kind, sound:sound)[entry.index]
                    precondition(entry.text.hasSuffix("for " + sound) && original.contains("for " + sound))
                    precondition(entry.text.count <= 32 && entry.text.count < original.count)
                }
                precondition(cycle.first!.text == "Build a dinosaur race for " + sound)
                if books { precondition(cycle[1].text == "Write a puppy story for " + sound) }
                for step in 0...48 {
                    let entry = StudioCatalogIdeas.homeExample(in:cycle, step:step)
                    if step.isMultiple(of:3) { precondition(entry == nil) }
                    else { precondition(entry == cycle[(step - (step/3) - 1) % cycle.count]) }
                }
            }
        }
        precondition(StudioCatalogIdeas.homeExamples(sound:"THV", includeBooks:true).isEmpty)
        precondition(StudioCatalogIdeas.homeExample(in:[], step:1) == nil)
        print("PASS Home, game-only and mixed prompts, repeated cycles, active sound, editing handoff and eligibility")
    }
}
'''
with tempfile.TemporaryDirectory() as temp:
    path = Path(temp)
    # Build the same catalog methods used by the application, without the iOS host.
    (path / "Check.swift").write_text(ideas.split('    static let themes:')[0] + '}\n#endif\n' + check)
    subprocess.run(["xcrun","swiftc","-DSONA_STUDIO","-parse-as-library","-module-cache-path",path/"modules",
                    path/"Check.swift","-o",path/"check"], check=True)
    subprocess.run([path / "check"], check=True)
