#!/usr/bin/env python3
"""Run offscreen macOS SwiftUI action tests. Optional argument: directory for PNGs.

This compiles temporary copies of the production boards. Only the image loaders
and a deterministic in-process source of control events differ. This verifies
view state and completion, not touch delivery or speaker output on an iPhone.
"""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("snapshots", nargs="?", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
app = root / "SonaNativePreview"
sources = app / "Sources"
inputs = sorted(sources.glob("StudioQuest*.swift")) + [sources / "StudioModels.swift", sources / "StudioArt.swift"]
if args.snapshots:
    args.snapshots.mkdir(parents=True, exist_ok=True)

with tempfile.TemporaryDirectory(prefix="sona-quest-ui-") as scratch:
    temp = Path(scratch)
    for name in ["StudioArt.json", "StudioBrief.txt", "StudioCatalog.json"]:
        shutil.copyfile(app / "Content" / name, temp / name)
    palette = (sources / "HomeView.swift").read_text().split("enum SonaPalette {", 1)[1].split("}", 1)[0]
    (temp / "Palette.swift").write_text("import SwiftUI\nenum SonaPalette {" + palette + "}\n")
    for path in inputs:
        text = path.read_text().replace("Image(theme.backdrop)", "art(theme.backdrop)")
        if path.name == "StudioQuestBoard.swift":
            anchor = ".buttonStyle(QuestPress())"
            assert text.count(anchor) == 1
            text = text.replace(anchor, anchor + ".onReceive(Controls.send) { if $0 == title { action() } }")
        if path.name == "StudioQuestBand.swift":
            anchor = ".onDisappear { cancel() }"
            assert text.count(anchor) == 1
            text = text.replace(anchor, anchor + ".onReceive(Controls.note) { strike($0) }")
        (temp / path.name).write_text(text)
    executable = temp / "quest-ui"
    subprocess.run([
        "xcrun", "swiftc", "-swift-version", "5", "-DSONA_STUDIO", "-parse-as-library",
        "-suppress-warnings", "-Xfrontend", "-disable-sandbox", "-j", "3", "-module-cache-path", str(temp / "modules"),
        *[str(t) for t in sorted(temp.glob("*.swift"))],
        str(root / "tests" / "StudioQuestViewChecks.swift"), "-o", str(executable)
    ], check=True, cwd=root)
    command = [str(executable)]
    if args.snapshots:
        command.append(str(args.snapshots.resolve()))
    subprocess.run(command, check=True, cwd=root)
