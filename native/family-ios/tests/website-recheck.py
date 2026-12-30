#!/usr/bin/env python3
"""The app's own rule for "the child is playing", which holds a website access removal. No UI or network."""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
app = (root / "SonaNativePreview/Sources/SonaNativePreviewApp.swift").read_text()
state = (root / "SonaNativePreview/Sources/NativeFamilyState.swift").read_text()
start = app.index("    private var playing: Bool {")
rule = app[start:app.index("\n    }\n", start) + 7].replace("private ", "")

# Every way in passes that rule: launch, coming back to the front, a game or story closing, leaving Books.
assert app.count("records.refreshWebsiteAccess(mayRemove: { !playing })") == 2
assert app.count("records.applyHeldWebsiteRemoval(mayRemove: { !playing })") == 2
assert app.count("refreshWebsiteAccess") == 2 and app.count("applyHeldWebsiteRemoval") == 2
for opening in [".task {\n                NativeFamilyAnalytics.sessionBecameActive()\n                await openRecords()", "if phase == .active {"]:
    after = app[app.index(opening):]
    assert after.index("records.refreshAppleAccess()") < after.index("records.refreshWebsiteAccess(") < after.index("records.refreshAppleAccess()") + 500
for change in [".onChange(of: experience?.id) { id in", ".onChange(of: section) { destination in"]:
    after = app[app.index(change):]
    assert after.index("applyHeldWebsiteRemoval") < after.index("            .onChange(of:", 20)
assert "refresher.refreshIfDue(origin: origin, mayRemove: mayRemove)" in state

code = """
import Foundation
enum Section { case home, games, books }
enum Sheet { case grownUps, contentStore, setupStore, arcadeLevels }
struct App {
    var experience: String?, practiceLoad: UUID?, arcadeLevelLoad: UUID?, sheet: Sheet?, queuedSetupPractice: String?
    var section = Section.home
""" + rule + """
}
@main struct Check {
    static func main() {
        for section in [Section.home, .games] { precondition(!App(section: section).playing) }
        for sheet in [Sheet.grownUps, .contentStore, .setupStore] { precondition(!App(sheet: sheet).playing) }
        precondition(App(experience: "a game or story").playing, "a game or story is open")
        precondition(App(practiceLoad: UUID()).playing && App(arcadeLevelLoad: UUID()).playing, "a game is opening")
        precondition(App(sheet: .arcadeLevels).playing && App(queuedSetupPractice: "first game").playing, "a game is next")
        precondition(App(section: .books).playing, "a book may be open")
        print("PASS website access is never removed while a game, book or story is open or opening")
    }
}
"""
with tempfile.TemporaryDirectory() as folder:
    source = Path(folder) / "Check.swift"
    source.write_text(code)
    subprocess.run(["swiftc", "-parse-as-library", "-module-cache-path", folder + "/cache", source, "-o", folder + "/check"], check=True)
    subprocess.run([folder + "/check"], check=True)
