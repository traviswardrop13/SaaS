#!/usr/bin/env python3
"""Run the real store and the real plan-screen counts with a fake App Store.

The one line that posts is replaced with a recorder, so nothing is ever sent.
"""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
src = root / 'SonaNativePreview/Sources'
analytics = (src / 'NativeFamilyAnalytics.swift').read_text()
post = 'URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()'
assert analytics.count(post) == 1 and analytics.count('URLSession') == 1, 'The counts must have exactly one way out'
analytics = analytics.replace(post, 'recordInsteadOfSending(request)')
assert 'URLSession' not in analytics

# The screen must pass on exactly what this check drives.
host = (src / 'NativeStorefrontHost.swift').read_text()
for call in ('offersChanged', 'selectionChanged', 'operationChanged', 'received'):
    assert 'NativePaywallAnalytics.' + call + '(' in host, call
# The trial question comes after the sale. It is not a setup step or a count.
assert 'Analytics' not in (src / 'NativeTrialReminderStepView.swift').read_text()

with tempfile.TemporaryDirectory(prefix='sona-paywall-analytics-') as tmp:
    package = Path(tmp)
    target = package / 'Sources/PaywallAnalyticsChecks'
    target.mkdir(parents=True)
    (target / 'NativeFamilyAnalytics.swift').write_text(analytics)
    shutil.copy(src / 'NativePaywallAnalytics.swift', target)
    shutil.copy(root / 'tests/PaywallAnalyticsChecks.swift', target)
    modules = ('SonaFamilyAccess', 'SonaFamilyMigration', 'SonaFamilyStorefront')
    paths = ', '.join('.package(path: "%s")' % (root / 'modules' / m) for m in modules)
    products = ', '.join('.product(name: "%s", package: "%s")' % (m, m) for m in modules)
    (package / 'Package.swift').write_text('''// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PaywallAnalyticsChecks", platforms: [.macOS(.v13)],
    dependencies: [%s],
    targets: [.executableTarget(name: "PaywallAnalyticsChecks", dependencies: [%s])])
''' % (paths, products))
    sys.exit(subprocess.run(['swift', 'run', '--package-path', str(package), 'PaywallAnalyticsChecks']).returncode)
