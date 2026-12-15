#!/usr/bin/env python3
"""Run SwiftUI action and completion checks in an offscreen macOS host.

Only the ephemeral test copy receives in-process action events. This exercises
SwiftUI state transitions and the real callback path, not device hit testing.
"""
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
app = root / "SonaNativePreview"
src = app / "Sources"

def add_event(source, anchor, action):
    assert source.count(anchor) == 1, f"Check action binding for {anchor!r}"
    return source.replace(anchor, anchor + "\n" + action)

with tempfile.TemporaryDirectory(prefix="sona-garden-ui-") as work:
    work = Path(work)
    for file in ["StudioArt.json", "StudioBrief.txt", "StudioCatalog.json"]:
        shutil.copyfile(app / "Content" / file, work / file)
    palette = (src / "HomeView.swift").read_text().split("enum SonaPalette {", 1)[1].split("}", 1)[0]
    (work / "Palette.swift").write_text("import SwiftUI\nenum SonaPalette {" + palette + "}\n")
    # Reuse the same loader and fixtures as the native screenshot gallery.
    gallery = (root / "tests" / "StudioGardenGallery.swift").read_text()
    (work / "Fixtures.swift").write_text(gallery.replace("@MainActor @main", "@MainActor"))

    for path in sorted(src.glob("StudioGarden*.swift")) + [src / "StudioModels.swift", src / "StudioArt.swift"]:
        source = path.read_text()
        if path.name == "StudioGardenBoard.swift":
            source = add_event(source, ".accessibilityAction { action() }",
                               ".onReceive(GardenInput.actions) { if $0 == label { action() } }")
            source = add_event(source, ".shadow(color: Color.orange.opacity(0.7), radius: 0, y: 3)\n        }",
                               ".onReceive(GardenInput.actions) { if $0 == text { action() } }")
        if path.name == "StudioGardenLagoon.swift":
            source = add_event(source, "game.tick(now.timeIntervalSince(previous), still: still)",
                               "GardenInput.frames += 1")
        if path.name == "StudioGardenPastry.swift":
            source = add_event(source, ".accessibilityAddTraits(selected ? .isSelected : [])",
                               '.onReceive(GardenInput.actions) { if $0 == flavor.rawValue { choose(flavor) } }')
        (work / path.name).write_text(source)
    target = work / "check"
    subprocess.run(["xcrun", "swiftc", "-swift-version", "5", "-DSONA_STUDIO", "-parse-as-library",
                    "-suppress-warnings", "-Xfrontend", "-disable-sandbox", "-j", "3",
                    "-module-cache-path", str(work / "cache"), *sorted(work.glob("*.swift")),
                    root / "tests" / "StudioGardenViewChecks.swift", "-o", target], check=True, cwd=root)
    subprocess.run([target], check=True, cwd=root)
