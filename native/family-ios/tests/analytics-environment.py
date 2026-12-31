#!/usr/bin/env python3
"""Run the real environment check as a Release and as a DEBUG build, with fake receipts."""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
source = root / 'SonaNativePreview/Sources/NativeFamilyAnalytics.swift'
checks = r'''
import Foundation

final class FakeBundle: Bundle {
    var receipt: URL?
    var ident = "com.speaksona.app"
    override var appStoreReceiptURL: URL? { receipt }
    override var bundleIdentifier: String? { ident }
}

@main struct EnvironmentChecks {
    static func main() throws {
        #if DEBUG
        let shipped = "debug"
        #else
        let shipped = "production"
        #endif
        var failures = 0
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }

        func check(_ name: String, receipt: String?, onDisk: Bool = false, profile: Bool = false,
                   ident: String = "com.speaksona.app", expect: String) throws {
            let app = root.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
            if profile { try Data("x".utf8).write(to: app.appendingPathComponent("embedded.mobileprovision")) }
            guard let bundle = FakeBundle(path: app.path) else { fatalError("No bundle") }
            bundle.ident = ident
            bundle.receipt = receipt.map { app.appendingPathComponent($0) }
            if onDisk, let url = bundle.receipt { try Data("x".utf8).write(to: url) }
            let got = NativeFamilyAnalytics.environment(bundle: bundle)
            let sent = NativeFamilyAnalytics.sanitize(event: "app_opened", properties: ["environment": got])?["environment"] as? String
            if got != expect || sent != expect { failures += 1; print("FAIL \(name): \(got), sent \(sent ?? "nothing")") }
        }
        try check("App Store receipt", receipt: "receipt", onDisk: true, expect: shipped)
        try check("App Store receipt not on the phone yet", receipt: "receipt", expect: shipped)
        try check("App Store with no receipt address", receipt: nil, expect: shipped)
        try check("sandbox receipt", receipt: "sandboxReceipt", onDisk: true, expect: "debug")
        try check("sandbox receipt not on the phone yet", receipt: "sandboxReceipt", expect: "debug")
        try check("development build with no receipt address", receipt: nil, profile: true, expect: "debug")
        try check("development build over an App Store install", receipt: "receipt", onDisk: true, profile: true, expect: "debug")
        try check("review app", receipt: "receipt", ident: "com.speaksona.family.worlds-review", expect: "debug")
        for other in ["testflight", "sandbox", ""] {
            let clean = NativeFamilyAnalytics.sanitize(event: "app_opened", properties: ["environment": other])
            if clean == nil || clean?["environment"] != nil { failures += 1; print("FAIL \(other) was not dropped") }
        }
        if failures > 0 { exit(1) }
        print("PASS environment: an App Store receipt says \(shipped), a sandbox receipt says debug")
    }
}
'''
with tempfile.TemporaryDirectory(prefix='sona-environment-') as tmp:
    main = Path(tmp) / 'EnvironmentChecks.swift'
    main.write_text(checks)
    for flags in ([], ['-D', 'DEBUG']):
        tool = Path(tmp) / 'checks'
        subprocess.run(['xcrun', 'swiftc', *flags, str(source), str(main), '-o', str(tool)], check=True)
        if subprocess.run([str(tool)]).returncode:
            sys.exit(1)
