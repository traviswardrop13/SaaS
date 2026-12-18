#!/usr/bin/env python3
"""Offline iOS model integration test. Pass a folder of exported Sona project JSON files.

On macOS run python3 tests/test-imagine-family.py path/to/exports
Use --check-guard to prove a disposable copy without adult approval fails.
"""
import argparse
from pathlib import Path
from shutil import copyfile, copytree
import subprocess
from tempfile import TemporaryDirectory

project = Path(__file__).resolve().parents[1]
src = project / "SonaNativePreview/Sources"


def between(source, start, end):
    if source.count(start) != 1:
        raise ValueError("Recheck the Sona test adapter at " + start)
    first = source.index(start)
    return source[first:source.index(end, first)]


def play_adapter():
    # Same app preparation as the child play screen. Only the UI and its
    # device callbacks are omitted. Rules load from the disposable bundle.
    play = (src / "StudioPlay.swift").read_text()
    reading = (src / "NativeReadingPlayback.swift").read_text()
    say = (src / "NativeSayPlayRound.swift").read_text()
    prep = between(play, "private func prepare(_ access: NativeReadingAccess)", "@ViewBuilder private func cover(")
    inputs = between(reading, "struct NativeReadingPageInput:", "struct NativeReadingAccess {")
    selection = between(say, "struct NativeSpeechGameSelection:", "/// Keeps the game scene")
    page = between(play, "private extension StudioActivity {", "/// Captions never enter")
    phase = between(play, "private enum Phase {", "@State private var phase")
    return """
import SwiftUI
extension Bundle { static var module: Bundle { .main } }
""" + inputs + selection + page.replace("private extension", "extension") + """
extension NativeReadingPageInput: Encodable {}
struct NativeReadingAccess {
    let selection: @MainActor (NativeReadingPageInput) async throws -> NativeReadingSelection
    let isCurrent: @MainActor () -> Bool
}
@MainActor final class PlayProbe {
    let activity: StudioActivity
    let loadGame: @MainActor () async throws -> NativeSpeechGameSelection?
    var useAssignedWords = false
    var phase = Phase.cover
    init(_ item: StudioActivity, _ game: NativeSpeechGameSelection) {
        activity = item
        loadGame = { game }
    }
""" + phase.replace("private enum", "enum") + prep.replace("private func", "func") + """
}
"""


def adapter():
    # Compile the actual editor save action, host save gate and child's shelf
    # selectors without the surrounding SwiftUI layout, StoreKit or microphone.
    editor = (src / "StudioOriginalEditor.swift").read_text()
    app = (src / "SonaNativePreviewApp.swift").read_text()
    host = (src / "StudioShelf.swift").read_text()
    policy = between(editor, "private var compatible:", "private var paid:")
    action = between(editor, "private func saveButton(", "private var waiting:")
    action = between(action, "project.run {", "\n                    }\n                } label:")[len("project.run {"):]
    save = between(host, "save: { activity, offlinePlan in", "}, remove: {")[len("save: { activity, offlinePlan in"):]
    gate = between((src / "StudioEditor.swift").read_text(), "private func saveOriginal(", "private func prepareShelfDraft(")
    gate = gate.replace("private func reopen(", "func reopen(")
    items = between(app, "private var studioActivities:", "private var studioEntry:")
    seats = between(app, "private var studioSeats:", "private var studioShelf:")
    return """
import Foundation
enum FamilyHomework {
    static func localDay(_ day:String) -> String {day}
}
@MainActor final class FamilyProbe {
    let project = StudioOriginalDocument()
    let studio: StudioLibrary
    let studioContext: StudioContext?
    var studioFocus: StudioFocus
    var choices: [String]
    var today = "2026-12-01"
    var checkSound: @MainActor (String) async throws -> Bool = { _ in true }
    var focus: StudioFocus {studioFocus}
    var draft: StudioActivity? {project.current}
    var kind: String {draft?.kind ?? project.kind}
    var book: Bool {kind == "book"}
    var sound: String {project.current!.sound}
    init(_ library:StudioLibrary, _ context:StudioContext, _ target:String) {
        studio = library
        studioContext = context
        choices = [target]
        studioFocus = StudioFocus(sound:target,position:"i",assignedWords:[])
    }
    struct Scope {
        var start: (kind: String, focus: StudioFocus)
        var isCurrent: () -> Bool
    }
    var catalogSession: Scope?
    var passport: (library: StudioLibrary, owner: StudioOwner)? { (studio, studioContext!.owner) }
    var isCurrent = true
    var canCreate = true
    var paid: Bool { canCreate }
    let childLabel = "FictionalFamilySlot"
    var original: StudioOriginalDocument { project }
""" + gate + """
    func save(_ activity:StudioActivity) throws { try saveOriginal(activity) }
    func save(_ activity:StudioActivity, _ offlinePlan: String?) throws {
        let library = studio, owner = studioContext!.owner, sounds = choices
""" + save + """
    }
    func add(_ item:StudioActivity) async throws {
""" + action + """
    }
    var active: [StudioPassportSeat] {studioSeats}
""" + policy + items + seats + """
}
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exports", type=Path)
    parser.add_argument("--check-guard", action="store_true")
    options = parser.parse_args()
    folder = options.exports.resolve()
    if not folder.is_dir() or not any(folder.glob("*.json")):
        parser.error("Choose a nonempty directory of portable Sona .json files.")
    with TemporaryDirectory(prefix="sona-family-flow-") as tmp:
        out = Path(tmp)
        for filename in ("StudioCatalog.json", "StudioOriginal.txt", "StudioScript.txt", "StudioBrief.txt", "StudioImagine.txt"):
            copyfile(src.parent / "Content" / filename, out / filename)
        rules = project / "modules/SonaFamilyRules/Sources/SonaFamilyRules"
        copytree(rules / "Rules", out / "Rules")
        swift = [src / ("Studio" + name + ".swift") for name in
                 ("Models", "Portable", "Library", "OriginalEditorModel", "Imagine", "ImagineModel")]
        swift += [rules / "NativeFamilyRules.swift", project / "tests/StudioImagineFamily.swift", out / "Probe.swift"]
        compile_args = ["xcrun", "swiftc", "-DDEBUG", "-DSONA_STUDIO", "-DSONA_STUDIO_SALES", "-DSONA_STUDIO_JOURNEYS",
                        "-DSTUDIO_LIFECYCLE_FIXTURES", "-Xfrontend", "-disable-sandbox",
                        "-swift-version", "5", "-module-cache-path", out / "modules",
                        *swift, "-o", out / "check"]
        code = adapter() + play_adapter()
        if options.check_guard:
            mutant = code.replace("project.reviewed", "true")
            if mutant == code:
                raise ValueError("Missing review gate in the extracted action.")
            swift[-1].write_text(mutant)
            subprocess.run(compile_args, check=True)
            result = subprocess.run([out / "check", folder], capture_output=True, text=True)
            if result.returncode == 0 or "unreviewed draft was saved" not in result.stderr:
                raise RuntimeError("The removed approval guard was not detected. " + result.stderr[:500])
            print("RED. The disposable app omitted both adult review checks and the test rejected it.", flush=True)
        swift[-1].write_text(code)
        subprocess.run(compile_args, check=True)
        raise SystemExit(subprocess.run([out / "check", folder]).returncode)


if __name__ == "__main__":
    main()
