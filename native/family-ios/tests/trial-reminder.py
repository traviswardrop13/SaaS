#!/usr/bin/env python3
"""Run the real trial reminder rules, store events and question with a fake iPhone.

Never asks for permission, schedules a real notification or contacts a store.
"""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
src = root / 'SonaNativePreview/Sources'
step_view = (src / 'NativeTrialReminderStepView.swift').read_text()
start = '@MainActor final class NativeTrialReminderStepController'
end = '@MainActor struct NativeTrialReminderStepView'
assert step_view.count(start) == 1 and step_view.count(end) == 1

# The price never asks. Setup asks once, for the daily reminder, and only from
# the parent's own tap (Travis, 2 Jan 2027: a notification page before the price).
setup = (src / 'NativeFamilySetupView.swift').read_text()
assert setup.count('enablePracticeReminders()') == 1 and setup.count('askReminders(form)') == 1
assert 'enableTrialReminder' not in setup and 'requestAuthorization' not in setup
for name in ('NativeSetupPreflight.swift', 'NativeStorefrontHost.swift'):
    text = (src / name).read_text()
    assert 'enableTrialReminder' not in text and 'requestAuthorization' not in text, name
assert (src / 'NativeTrialReminderStore.swift').read_text().count('client.requestAuthorization()') == 1
assert step_view.count('controller.turnOn()') == 1 and 'Button { controller.turnOn() }' in step_view

with tempfile.TemporaryDirectory(prefix='sona-trial-reminder-') as tmp:
    package = Path(tmp)
    target = package / 'Sources/TrialReminderChecks'
    target.mkdir(parents=True)
    for name in ('NativeTrialReminderPolicy.swift', 'NativeTrialReminderStore.swift', 'NativeTrialReminderAppBridge.swift'):
        shutil.copy(src / name, target / name)
    (target / 'StepController.swift').write_text(
        'import Combine\nimport Foundation\n' + step_view[step_view.index(start):step_view.index(end)])
    shutil.copy(root / 'tests/TrialReminderChecks.swift', target / 'TrialReminderChecks.swift')
    modules = ('SonaFamilyAccess', 'SonaFamilyMigration', 'SonaFamilyStorefront')
    paths = ', '.join('.package(path: "%s")' % (root / 'modules' / m) for m in modules)
    products = ', '.join('.product(name: "%s", package: "%s")' % (m, m) for m in modules)
    (package / 'Package.swift').write_text('''// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "TrialReminderChecks", platforms: [.macOS(.v13)],
    dependencies: [%s],
    targets: [.executableTarget(name: "TrialReminderChecks", dependencies: [%s])])
''' % (paths, products))
    sys.exit(subprocess.run(['swift', 'run', '--package-path', str(package), 'TrialReminderChecks']).returncode)
