#!/usr/bin/env python3
"""Run the original game selection and speech controllers offline on macOS.

Pass another project root as argument to run the same checks against an older copy.
Speech input and local transcription are simulated. No microphone is opened.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

TESTS = Path(__file__).resolve().parent
PROJECT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else TESTS.parent
APP = PROJECT / "SonaNativePreview" / "Sources"
CORE = PROJECT / "modules" / "SonaSpeechCore" / "Sources" / "SonaSpeechCore"
SOURCES = [
    "GameSpeechGateController", "GameSpeechGatePlan", "GameSpeechNarration",
    "GuidedPracticePlan", "GuidedPracticeNarration", "PracticeDialogueCatalog",
    "NativeFeedController", "NativeFeedSelection", "NativePracticeOccurrence",
    "ReadingSpeechMomentController", "ReadingSpeechMomentPlan",
]


def main():
    with tempfile.TemporaryDirectory(prefix="sona-game-voice-") as directory:
        host = Path(directory)
        fixtures = host / "turns.json"
        matrix = subprocess.run(["node", TESTS / "game-selections.mjs", PROJECT, fixtures])
        if not fixtures.is_file():
            return matrix.returncode or 1
        # Direct swiftc builds do not provide SwiftPM's generated bundle accessor.
        bundle = host / "Resources.swift"
        bundle.write_text("import Foundation\nextension Bundle { static let module = Bundle.main }\n")
        (host / "PracticeSyllableTables.json").symlink_to(CORE / "Resources/PracticeSyllableTables.json")
        # The host is already sandboxed. Swift's own @TaskLocal macro cannot
        # launch under a second nested sandbox in CI.
        swift = ["swiftc", "-Xfrontend", "-disable-sandbox", "-module-cache-path", host / "module-cache", "-j", "3"]
        subprocess.run([*swift, "-emit-module", "-module-name", "SonaSpeechCore",
                        "-emit-module-path", host / "SonaSpeechCore.swiftmodule",
                        "-emit-library", "-static", *sorted(CORE.glob("*.swift")), bundle,
                        "-o", host / "libSonaSpeechCore.a"], check=True)
        program = host / "check-games"
        subprocess.run([*swift, "-I", host, "-L", host, "-lSonaSpeechCore",
                        *(APP / (name + ".swift") for name in SOURCES), TESTS / "GameVoiceChecks.swift",
                        "-o", program], check=True)
        checks = subprocess.run([program, fixtures], timeout=75)
        return checks.returncode or matrix.returncode


if __name__ == "__main__":
    sys.exit(main())
