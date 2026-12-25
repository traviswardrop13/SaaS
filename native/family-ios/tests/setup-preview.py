"""Run from native/family-ios with python3 tests/setup-preview.py on macOS."""
from pathlib import Path
import subprocess
import tempfile

tests = Path(__file__).resolve().parent
src = tests.parent / "SonaNativePreview" / "Sources"
assert 'NativeSetupDemoView(kind: .fruit, compact: compact)' in (src / "NativeFamilySetupView.swift").read_text(), "Use the original two-speed comparison"
assert '/assets/crafted/fruit-market-v3.webp' in (src / "NativeSetupDemoView.swift").read_text()
assert (tests.parent / "Artwork/crafted/fruit-market-v3.webp").is_file()
sources = ["NativeSetupFlow", "NativeSetupDemoClock", "NativeSetupDemoScene", "NativeArcadeRun"]
with tempfile.TemporaryDirectory(prefix="sona-setup-preview-") as folder:
    exe = Path(folder) / "preview-checks"
    subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-module-cache-path", str(Path(folder) / "cache"),
                    *(str(src / (name + ".swift")) for name in sources),
                    str(tests / "SetupPreviewChecks.swift"), "-o", str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
    subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-module-cache-path", str(Path(folder) / "cache"),
                    str(src / "NativeSetupFlow.swift"), str(tests / "SetupFlowChecks.swift"), "-o", str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
