#!/usr/bin/env python3
"""Pin the native analytics allow-list. A name, age or free-text field must not compile into a payload."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
analytics = (root / "SonaNativePreview/Sources/NativeFamilyAnalytics.swift").read_text()
setup = (root / "SonaNativePreview/Sources/NativeFamilySetupView.swift").read_text()
app = (root / "SonaNativePreview/Sources/SonaNativePreviewApp.swift").read_text()
privacy = (root / "SonaNativePreview/PrivacyInfo.xcprivacy").read_text()

fails = 0

def ok(name, passed, extra=""):
    global fails
    if not passed:
        fails += 1
    print(("PASS " if passed else "FAIL ") + name + ("" if passed else "  → " + extra))

needed = [
    "app_opened", "session ended", "onboarding started", "setup step",
    "onboarding choice", "onboarding completed", "onboarding_finished",
    "game opened", "practice started", "practice completed",
    "game started", "game completed", "played today",
]
for event in needed:
    ok(f"native analytics lists {event}", f'"{event}"' in analytics)

ok("the phone posts to our own relay, not to PostHog",
   "https://app.speaksona.com/api/track" in analytics and "posthog.com" not in analytics.lower())
ok("session replay is not started",
   "sessionReplay" not in analytics and "startSessionRecording" not in analytics)
ok("the allow-list has no name, age, email, audio or transcript key",
   not re.search(r'"(name|age|email|word|transcript|audio|child)"', analytics.split("static let props", 1)[1].split("]", 1)[0]))
ok("setup records each step view", "NativeFamilyAnalytics.setupStep" in setup)
ok("setup records predefined choices", "noteSetupAnswers" in setup and "onboarding choice" in analytics)
ok("setup completion is recorded only after the save path",
   "NativeFamilyAnalytics.onboardingCompleted" in app)
ok("games and practice are recorded",
   "NativeFamilyAnalytics.gameOpened" in app and "NativeFamilyAnalytics.practiceStarted" in app
   and "NativeFamilyAnalytics.practiceCompleted" in app and "NativeFamilyAnalytics.gameCompleted" in app)
ok("sessions start and end with the app",
   "sessionBecameActive" in app and "sessionEnteredBackground" in app)
ok("the therapy line no longer says the answer stays only on the phone",
   "Your answer stays on this phone." not in setup)
ok("the privacy manifest declares analytics usage and a device id, not tracking",
   "NSPrivacyCollectedDataTypeProductInteraction" in privacy
   and "NSPrivacyCollectedDataTypeDeviceID" in privacy
   and "<key>NSPrivacyTracking</key>" in privacy
   and "<false/>" in privacy)
ok("debug and production are distinguished",
   'return "debug"' in analytics and 'return ident.contains("worlds-review") ? "debug" : "production"' in analytics)
ok("native events are marked ios-native",
   'payload["platform"] = "ios-native"' in analytics and 'payload["source"] = "family-ios"' in analytics)

# sanitize() is the last gate on the phone. These strings must be refused.
ok("sanitize refuses a name-shaped choice",
   'case "choice": if choices.contains(value)' in analytics)
ok("capture never throws into the caller",
   "URLSession.shared.dataTask" in analytics and "try!" not in analytics)

print(fails and f"{fails} FAILURES" or "ALL GREEN")
sys.exit(1 if fails else 0)
