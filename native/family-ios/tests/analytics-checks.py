#!/usr/bin/env python3
"""Pin the native analytics allow-list. A name, age or free-text field must not compile into a payload."""
from pathlib import Path
import plistlib
import re
import sys

root = Path(__file__).resolve().parents[1]
analytics = (root / "SonaNativePreview/Sources/NativeFamilyAnalytics.swift").read_text()
setup = (root / "SonaNativePreview/Sources/NativeFamilySetupView.swift").read_text()
app = (root / "SonaNativePreview/Sources/SonaNativePreviewApp.swift").read_text()
host = (root / "SonaNativePreview/Sources/NativeStorefrontHost.swift").read_text()
paywall = (root / "SonaNativePreview/Sources/NativePaywallAnalytics.swift").read_text()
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
    "paywall shown", "plan offered", "plan selected",
    "paywall dismissed", "purchase started", "purchase completed",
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
def allowed(name):
    """The strings in one of the analytics file's allow-list sets."""
    return set(re.findall(r'"([^"]+)"', re.search(rf"static let {name}: Set<String> = \[(.*?)\]", analytics, re.S).group(1)))

ok("the therapy question says exactly that the answer stays on this phone",
   'Text("Your answer stays on this phone.")' in setup and "yes-or-no choice" not in setup)
notes = setup.split("private func noteSetupAnswers", 1)[1].split("private func back()", 1)[0]
ok("setup never sends the therapy answer",
   'question: "therapy"' not in setup and "draft.therapy" not in notes and "case .therapy" not in notes)
ok("a skip is counted only for an allow-listed question, so a skipped therapy question is not",
   "if NativeFamilyAnalytics.questions.contains(question) {" in setup)
ok("the allow-list refuses the therapy question", "therapy" not in allowed("questions"))
ok("the allow-list refuses every therapy answer", not allowed("choices") & {"t_yes", "t_none", "t_no"})
ok("the chosen sounds and speech or play are still counted",
   "NativeFamilyAnalytics.noteSounds(draft.focusSounds, mode: draft.mode" in notes
   and {"sounds", "mode"} <= allowed("questions") and {"R", "S", "speech", "play", "skipped"} <= allowed("choices"))
ok("the privacy manifest declares analytics usage and a device id, not tracking",
   "NSPrivacyCollectedDataTypeProductInteraction" in privacy
   and "NSPrivacyCollectedDataTypeDeviceID" in privacy
   and "<key>NSPrivacyTracking</key>" in privacy
   and "<false/>" in privacy)
history = [row for row in plistlib.loads(privacy.encode())["NSPrivacyCollectedDataTypes"]
           if row["NSPrivacyCollectedDataType"] == "NSPrivacyCollectedDataTypePurchaseHistory"]
ok("the privacy manifest declares purchase history once, for analytics, not linked and not tracking",
   len(history) == 1 and not history[0]["NSPrivacyCollectedDataTypeLinked"]
   and not history[0]["NSPrivacyCollectedDataTypeTracking"]
   and history[0]["NSPrivacyCollectedDataTypePurposes"] == ["NSPrivacyCollectedDataTypePurposeAnalytics"])
ok("debug and production are distinguished (analytics-environment.py runs it)",
   "#if DEBUG || targetEnvironment(simulator)" in analytics and 'lastPathComponent == "sandboxReceipt"' in analytics
   and analytics.count('return "production"') == 1 and 'payload["environment"] = environment()' in analytics)
ok("native events are marked ios-native",
   'payload["platform"] = "ios-native"' in analytics and 'payload["source"] = "family-ios"' in analytics)

# sanitize() is the last gate on the phone. These strings must be refused.
ok("sanitize refuses a name-shaped choice",
   'case "choice": if choices.contains(value)' in analytics)
ok("capture never throws into the caller",
   "URLSession.shared.dataTask" in analytics and "try!" not in analytics)
ok("paywall counts wait until the storefront has loaded offers",
   "NativeFamilyAnalytics.paywallLoaded" in paywall and "store.phase == .ready" in paywall
   and "NativePaywallAnalytics.offersChanged(store" in host)
ok("plan, price and trial come from the loaded offer, and free only when Apple confirmed it",
   '"monthly"' in analytics and '"free"' in analytics and "trial_days" in analytics
   and "offer.localizedPrice" in paywall and paywall.count('"free",') == 1
   and "case .freeTrial(let period, confirmedEligible: true):" in paywall)
ok("purchase completed is only the store's confirmed sale, not restore, cancel or pending",
   "guard case .purchased(_, let offer) = event else { return }" in paywall
   and paywall.count("purchaseCompleted") == 1 and "purchaseCompleted" not in host
   and "NativePaywallAnalytics.received(event" in host)
ok("a setup visit is labeled from the sheet, not from optional display copy",
   'analyticsSurface: destination == .setupStore ? "setup" : "store"' in app
   and "setupPlan == nil" not in app)
ok("localized storefront prices keep their currency sign",
   "currencySymbol" in analytics and "decimalDigits" in analytics)
ok("paywall events stay off the storefront view and store",
   "NativeFamilyAnalytics" not in (root / "modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/FamilyStorefrontView.swift").read_text()
   and "NativeFamilyAnalytics" not in (root / "modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/FamilyStorefrontStore.swift").read_text())
ok("the allow-list has no receipt, transaction or customer id",
   not re.search(r'"(receipt|transaction|customer|revenuecat|email)"', analytics.split("static let props", 1)[1].split("]", 1)[0]))

print(fails and f"{fails} FAILURES" or "ALL GREEN")
sys.exit(1 if fails else 0)
