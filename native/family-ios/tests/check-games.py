#!/usr/bin/env python3
"""Run every native offline game check. Run render-games.py separately for snapshots."""
from pathlib import Path
import subprocess
import sys

tests = Path(__file__).resolve().parent
failures = []
suites = ("curated-arcade", "daily-arcade", "daily-progress", "daily-story", "daily-story-voice", "settings-checks", "setup-preview", "echo-actions", "first-game-route", "arcade-session", "live-boards", "piano-medley", "check-model-assets", "run-setup-continuation-tests", "fruit-checks", "turn-checks",
               "arcade-checks", "play-checks", "story-checks", "voice-checks", "arcade-voice-checks",
               "voice-preview", "voice-catalog", "voice-power-checks", "voice-journey", "voice-sports", "voice-stories", "voice-makers",
               "DiscoveryChecks", "DiscoveryMeadowChecks", "MeadowSceneChecks", "StackWorkshopChecks",
               "charge-stage", "motion-arcade-checks", "pizza-drag", "reader-lookahead")
for script in suites:
    print(f"\n=== {script} ===", flush=True)
    result = subprocess.run([sys.executable, str(tests / (script + ".py"))], cwd=tests.parent)
    if result.returncode:
        failures.append((script, result.returncode))
if failures:
    sys.exit(f"Failed checks {failures}")
print(f"All {len(suites)} native game, speech, power and audio suites passed.")
