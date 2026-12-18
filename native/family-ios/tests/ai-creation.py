#!/usr/bin/env python3
"""Exercise Studio's parent-to-child loop locally, with HTTP replaced at compile time.

Optional first argument: native/family-ios checkout to test (e.g. the previous commit).
The game launcher and speech plans are extracted from the native views. No UI, camera,
provider, model, account, real transaction, network or microphone is involved.
"""
from pathlib import Path
import subprocess
import tempfile
import sys

tests = Path(__file__).resolve().parent
root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else tests.parent
app = root / "SonaNativePreview"
src = app / "Sources"
rules = root / "modules/SonaFamilyRules/Sources/SonaFamilyRules"


def source(name):
    return (src / (name + ".swift")).read_text()


def between(name, first, end):
    code = source(name)
    start = code.index(first)
    return code[start:code.index(end, start)]


# Keep the app's actual input types, caption/word selection, receipt rules and
# playable target preparation. Substitute only the surrounding SwiftUI lifecycle.
host = """import SwiftUI
extension Bundle { static var module: Bundle { .main } }
""" + between("NativeReadingPlayback", "struct NativeReadingPageInput", "struct NativeReadingAccess") + \
    between("NativeSayPlayRound", "struct NativeSpeechGameSelection", "/// Keeps the game scene") + \
    between("GameSpeechGatePlan", "struct GameSpeechGatePlan", "/// The host must") + \
    between("ReadingSpeechMomentPlan", "enum ReadingSpeechConsent", "/// One reader visit") + \
    between("StudioPlay", "private extension StudioActivity", "/// Captions never") + """
struct NativeReadingAccess {
    let selection: (NativeReadingPageInput) async throws -> NativeReadingSelection
    var isCurrent: () -> Bool = { true }
}
@MainActor final class Launch {
    let activity: StudioActivity
    let loadGame: () async throws -> NativeSpeechGameSelection?
    let useAssignedWords: Bool
    init(_ item: StudioActivity, focus: StudioFocus, load: @escaping () async throws -> NativeSpeechGameSelection?) {
        self.activity = item
        self.loadGame = load
        self.useAssignedWords = """ + between("SonaNativePreviewApp", "useAssignedWords: !focus.", ",\n            initialPaints:").split(": ", 1)[1] + """
    }
    enum Phase { case cover, opening, book, game(NativeSpeechGameSelection), done, age, unavailable }
    var phase: Phase = .cover
""" + between("StudioPlay", "    private func prepare(_ access: NativeReadingAccess)", "    @ViewBuilder private func cover").replace(
    "private func prepare", "func prepare") + """
}
extension NativeReadingPageInput: Encodable {}
extension StudioActivity {
    func cueInput(_ step: StudioStep) -> NativeReadingPageInput { pageInput(step) }
}
"""
sources = ["StudioModels", "StudioPortable", "StudioImagine", "StudioImagineModel",
           "StudioLibrary", "StudioOriginalEditorModel"]
flags = next(line.split("$(inherited)")[1].split() for line in
             (root / "Release.xcconfig").read_text().splitlines()
             if line.startswith("SWIFT_ACTIVE_COMPILATION_CONDITIONS"))
with tempfile.TemporaryDirectory(prefix="sona-ai-creation-") as path:
    tmp = Path(path)
    (tmp / "Rules").symlink_to(rules / "Rules")
    (tmp / "Content").symlink_to(app / "Content")
    (tmp / "Launch.swift").write_text(host)
    subprocess.run(["swiftc", "-swift-version", "5", "-DDEBUG", "-DSTUDIO_LIFECYCLE_FIXTURES",
                    *["-D" + flag for flag in flags], "-module-cache-path", tmp / "cache",
                    *[src / (name + ".swift") for name in sources], rules / "NativeFamilyRules.swift",
                    tmp / "Launch.swift", tests / "AICreationChecks.swift", "-o", tmp / "check"],
                   cwd=root, check=True)
    # Exercise every playable pack (240, up from 37), including each edited copy.
    subprocess.run([tmp / "check"], cwd=root, check=True, timeout=1200)
