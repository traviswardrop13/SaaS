"""Typecheck the native reader for iOS and exercise real SwiftUI and PDF views on macOS.
Usage: python3 tests/test-journey-reader.py [artifacts-folder]
"""
import argparse
from pathlib import Path
from shutil import copyfile
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("output", nargs="?", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
src = root/"SonaNativePreview/Sources"
output = args.output.resolve() if args.output else None
if output:
    output.mkdir(parents=True, exist_ok=True)

with tempfile.TemporaryDirectory(prefix="sona-review-reader-") as folder:
    scratch = Path(folder)
    for item in (src.parent/"Content").glob("Studio*"):
        copyfile(item,scratch/item.name)
    audio = (src/"StudioQuestBoard.swift").read_text().split("@MainActor struct StudioQuestBoard:",1)[0]
    band = (src/"StudioQuestLogic.swift").read_text().split("struct QuestBand {",1)[1].split("static let capacity",1)[0]
    (scratch/"Audio.swift").write_text(audio+"struct QuestBand {"+band+"\n}\n#endif\n")
    files = [src/name for name in ["StudioModels.swift","StudioQuestSynth.swift","StudioScriptBoard.swift"]]
    files += [scratch/"Audio.swift"] + sorted(src.glob("StudioJourneyDrawing*.swift"))
    files += sorted(src.glob("StudioJourneyReader*.swift"))
    compiler = ["xcrun","swiftc","-swift-version","5","-DDEBUG","-Xfrontend","-disable-sandbox",
                "-parse-as-library","-module-cache-path",str(scratch/"modules")]+[str(p) for p in files]
    sdk = subprocess.check_output(["xcrun","--sdk","iphoneos","--show-sdk-path"],text=True).strip()
    subprocess.run(compiler+["-target","arm64-apple-ios15.0","-sdk",sdk,"-typecheck"],check=True)
    target = scratch/"test"
    subprocess.run(compiler+["-target","arm64-apple-macosx14.0",str(root/"tests/StudioJourneyReaderChecks.swift"),"-o",str(target)],check=True)
    subprocess.run([str(target)]+([str(output)] if output else []),check=True,cwd=root)
