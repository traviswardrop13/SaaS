"""Apple's review prompt is asked for once per install, and only over results.

Runs the shipping rule against a throwaway UserDefaults. It never calls StoreKit.
"""
import subprocess
import tempfile
from pathlib import Path

source = Path(__file__).resolve().parents[1] / "SonaNativePreview/Sources"
runner = r'''
import Foundation

@main struct Check {
    static var count = 0
    static func check(_ value: Bool, _ why: String) {
        count += 1
        if !value { print("FAIL " + why); exit(1) }
    }

    static func main() {
        let suite = "test.sona.review." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        func gate(_ arguments: [String] = ["Sona"], _ environment: [String: String] = [:]) -> ReviewPromptGate {
            ReviewPromptGate(defaults: prefs, arguments: arguments, environment: environment)
        }
        func saved() -> Bool { prefs.object(forKey: "sona.review-prompt.requested.v1") != nil }

        for blocked in [gate(["Sona", "--picture", "read"]), gate(["Sona", "--demo-roster"]),
                        gate(["Sona"], ["XCTestConfigurationFilePath": "/tmp/a.xctestconfiguration"])] {
            check(!blocked.mayAsk && !blocked.claim(), "a test or picture launch asked")
            check(!saved(), "a test or picture launch spent the ask")
        }

        check(gate().mayAsk && gate().mayAsk, "a fresh install may ask")
        check(!saved(), "looking, or leaving before the wait ends, spends nothing")
        let first = gate(), second = gate()
        check(first.claim(), "the first finished game asks")
        check(saved(), "the ask is saved as it is claimed")
        check(!first.claim() && !second.claim() && !gate().mayAsk, "it asked twice")
        check(!gate(["Sona", "-sona.preview.welcome", "YES"]).claim(), "a later launch asked again")
        print("PASS review prompt,", count, "checks")
    }
}
'''

# The prompt is attached to the results and to nothing else.
view = (source / "NativeGuidedArcadeView.swift").read_text()
results = view.split("private var result: some View {", 1)[1].split("\n    }\n}\n", 1)[0]
assert results.count("ReviewPrompt(") == 1 and view.count("ReviewPrompt(offered") == 1
# Saved first, then Apple is asked, after the wait.
ask = view.split("private func askForReview(", 1)[1].split("\n}\n", 1)[0]
assert ask.index("Task.sleep") < ask.index("Task.isCancelled") < ask.index("gate.claim()") < ask.index("request(scene)")
callers = [p.name for p in source.glob("*.swift") if "requestReview" in p.read_text()]
assert callers == ["NativeGuidedArcadeView.swift"], callers

with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    (tmp / "Check.swift").write_text(runner)
    subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-module-cache-path", str(tmp / "cache"),
                    str(source / "ReviewPromptGate.swift"), str(tmp / "Check.swift"), "-o", str(tmp / "run")], check=True)
    subprocess.run([str(tmp / "run")], check=True)
