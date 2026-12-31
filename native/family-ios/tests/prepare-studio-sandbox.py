"""Make a disposable Xcode project for sandbox purchases. No build, credentials or network."""
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SRC = Path("SonaNativePreview/Sources")
SCHEME = Path("SonaNativePreview.xcodeproj/xcshareddata/xcschemes/SonaNativePreview.xcscheme")


def edited(path, replacements):
    text = (ROOT / path).read_text()
    for old, new in replacements:
        if text.count(old) != 1:
            raise ValueError(f"{path} changed. Review the sandbox setup before using it.")
        text = text.replace(old, new)
    return text


def sandbox_files():
    # The app's synchronized source folder only receives this extra file in
    # the generated copy. Neither the original scheme nor Release is writable here.
    guards = ROOT / "tests/StudioSandbox.swift.in"
    return {
        SRC / "StudioSandbox.swift": guards.read_text(),
        Path("Release.xcconfig"): edited("Release.xcconfig", [
            ("INFOPLIST_KEY_CFBundleDisplayName = Sona\n", "INFOPLIST_KEY_CFBundleDisplayName = Sona Sandbox\n"),
            ("SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited)\n", "SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) SONA_STUDIO SONA_STUDIO_SALES SONA_STUDIO_JOURNEYS SONA_STUDIO_SANDBOX $(STUDIO_ACTION_$(ACTION))\n"),
        ]) + "\nSTUDIO_ACTION_install = SONA_STUDIO_ARCHIVE\nSKIP_INSTALL = YES\nCODE_SIGN_IDENTITY = Apple Development\n",
        SCHEME: edited(SCHEME, [
            ('buildForArchiving="YES"', 'buildForArchiving="NO"'),
            ('LaunchAction buildConfiguration="Debug"', 'LaunchAction buildConfiguration="Release"'),
            ('  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>\n', ''),
        ]),
        SRC / "StudioPurchase.swift": edited(SRC / "StudioPurchase.swift", [
            ('let url = URL(string: "https://app.speaksona.com/api/studio")!',
             'guard try await StudioSandbox.isTestApp() else { return false }\n        let url = StudioSandbox.endpoint'),
            ('session.data(for: request)', 'session.data(for: request, delegate: StudioSandbox.NoRedirect())'),
            ('let remoteAllowed = Self.isProduction(value)', 'let remoteAllowed = StudioSandbox.accepts(value)'),
            ('guard case .verified(let value) = evidence else',
             'guard case .verified(let value) = evidence, StudioSandbox.accepts(value) else'),
        ]),
        SRC / "StudioLibrary.swift": edited(SRC / "StudioLibrary.swift", [
            ('private static let host = "https://app.speaksona.com"', 'private static let host = StudioSandbox.origin'),
            ('var request = URLRequest(url: URL(string: host + path)!)',
             'guard path == "/api/studio", body is ParentBody || body is OriginalBody else { throw StudioFailure.unavailable }\n'
             '        var request = URLRequest(url: URL(string: host + path)!)'),
            ('(data, response) = try await Self.session.data(for: request, delegate: NoRedirect())',
             'guard !family, await StudioSandbox.permits(request) else { throw StudioFailure.subscription }\n'
             '            (data, response) = try await Self.session.data(for: request, delegate: NoRedirect())'),
        ]),
    }


def prepare():
    changes = sandbox_files()
    # Omit local Xcode state, secrets, fixture binaries and developer builds.
    listing = subprocess.check_output([
        "git", "ls-files", "-z", "--", "Artwork", "SonaNativePreview", "SonaNativePreview.xcodeproj",
        "Vendor", "adapters", "modules", "Preview.xcconfig", "Release.xcconfig", "StageStoreInfo.plist",
        "tests/Sona Live Pricing Verification.storekit", "tests/Sona Annual Weekly.storekit",
    ], cwd=ROOT)
    paths = {Path(name) for name in listing.decode().split("\0") if name}
    if set(changes) - paths != {SRC / "StudioSandbox.swift"}:
        raise ValueError("Expected the tracked family project and an isolated test-only helper.")
    work = Path(tempfile.mkdtemp(prefix="Sona-Studio-Sandbox-"))
    try:
        for path in paths | set(changes):
            dest = work / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            if path in changes:
                dest.write_text(changes[path])
            else:
                shutil.copyfile(ROOT / path, dest)
    except BaseException:
        shutil.rmtree(work)
        raise
    return work / "SonaNativePreview.xcodeproj"


if __name__ == "__main__":
    print(prepare())
