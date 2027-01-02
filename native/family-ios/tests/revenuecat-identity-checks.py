#!/usr/bin/env python3
"""Pin RevenueCat identity, offering purchase, and plan-screen counts."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
IDENTITY = (ROOT / "SonaNativePreview/Sources/NativeRevenueCatIdentity.swift").read_text()
ANALYTICS = (ROOT / "SonaNativePreview/Sources/NativeFamilyPaywallAnalytics.swift").read_text()
CATALOG = (ROOT / "adapters/RevenueCatFamilyStorefrontClient.swift").read_text()
PURCHASE = (ROOT / "adapters/RevenueCatFamilyPurchaseClient.swift").read_text()
OFFERS = (ROOT / "modules/SonaFamilyAccess/Sources/SonaFamilyAccess/FamilyStoreCompatibility.swift").read_text()
FEEDBACK = (ROOT / "SonaNativePreview/Sources/NativeFamilyFeedbackView.swift").read_text()

failed = 0

def ok(name, cond):
    global failed
    print(("PASS" if cond else "FAIL"), name)
    if not cond:
        failed += 1

ok("sets $posthogUserId", "setPostHogUserID(id)" in IDENTITY)
ok("sets $email", "setEmail(address)" in IDENTITY)
ok("sets sona_fid", 'attributes["sona_fid"] = id' in IDENTITY)
ok("never logs in", ".logIn(" not in IDENTITY and ".logOut(" not in IDENTITY)
ok("does not send a child name", "childName" not in IDENTITY)
ok("feedback email stays off RevenueCat", "NativeRevenueCatIdentity" not in FEEDBACK)
ok("catalog reads offerings.current", "offerings.current" in CATALOG)
ok("catalog falls back to default", 'offerings.offering(identifier: "default")' in CATALOG)
ok("catalog no longer hardcodes family_annual_weekly", "family_annual_weekly" not in CATALOG)
ok("purchase uses the offering package", "purchase(package: package)" in PURCHASE)
ok("offers follow the offering, not sellWeekly", "configuration.sellWeekly" not in OFFERS)
ok("paywall shown carries the offering", '"paywall shown"' in ANALYTICS and "offering" in ANALYTICS)
ok("purchase completed is sent", '"purchase completed"' in ANALYTICS)
ok("counts use the same analytics id", "NativeRevenueCatIdentity.analyticsID()" in ANALYTICS)

if failed:
    sys.exit(1)
print("all checks passed")
