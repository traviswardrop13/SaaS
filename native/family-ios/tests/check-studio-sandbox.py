"""Offline. Inspect the actual files the sandbox copy would contain, without building it."""
from pathlib import Path
import runpy
import sys
from xml.etree import ElementTree

root = Path(__file__).resolve().parents[1]
src = Path("SonaNativePreview/Sources")
scheme = Path("SonaNativePreview.xcodeproj/xcshareddata/xcschemes/SonaNativePreview.xcscheme")
config = Path("Release.xcconfig")
library = src / "StudioLibrary.swift"
purchase = src / "StudioPurchase.swift"
helper = src / "StudioSandbox.swift"
files = {p: (root / p).read_text() for p in [config, scheme, library, purchase]}
stage = "https://studio-staging.speaksona.com"
live = "https://app.speaksona.com"

assert not (root / helper).exists()
assert all(stage not in text and "SONA_STUDIO_SANDBOX" not in text for text in files.values())
assert live in files[library] and live in files[purchase]
if sys.argv[1:] == ["--baseline"]:
    adapted = files
else:
    adapted = runpy.run_path(str(root / "tests/prepare-studio-sandbox.py"))["sandbox_files"]()

assert "SONA_STUDIO_SANDBOX" in adapted[config] and "SKIP_INSTALL = YES" in adapted[config]
assert set(adapted) == set(files) | {helper}
xml = ElementTree.fromstring(adapted[scheme])
assert xml.find("LaunchAction").attrib["buildConfiguration"] == "Release"
assert xml.find("ArchiveAction") is None
assert xml.find(".//BuildActionEntry").attrib["buildForArchiving"] == "NO"
guard = adapted[helper]
assert guard.count(stage) == 1 and "case .verified(let app)" in guard
assert "app.environment == .sandbox" in guard and "value.environment == .sandbox" in guard
assert "evidence.jwsRepresentation == proof" in guard and 'request.url == endpoint' in guard
assert "StudioCreatorProof(verified: value, signed: evidence.jwsRepresentation)?.transaction() == proof" in guard
assert all(live not in adapted[p] for p in [helper, purchase, library])
store = adapted[purchase]
assert "StudioSandbox.endpoint" in store and "guard try await StudioSandbox.isTestApp()" in store
assert "delegate: StudioSandbox.NoRedirect()" in store and "StudioSandbox.accepts(value)" in store
assert "let remoteAllowed = StudioSandbox.accepts(value)" in store and "Self.isProduction(value)" not in store
assert "let remoteAllowed = Self.isProduction(value)" in files[purchase]
api = adapted[library]
assert 'guard path == "/api/studio", body is ParentBody || body is OriginalBody' in api
assert api.index("guard !family, await StudioSandbox.permits(request)") < api.index("Self.session.data(for:")
assert "private static let host = StudioSandbox.origin" in api and "delegate: NoRedirect()" in api
assert all((root / p).read_text() == text for p, text in files.items())
print("PASS sandbox-only Studio test copy, pinned requests, verified Apple sandbox receipts, no family requests or release edits")
