#!/usr/bin/env python3
"""Exercise the live playfields using the same Swift models the app loads."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
sources = root / 'SonaNativePreview' / 'Sources'
suites = {
    'LivePicnicAndBubbleChecks': ['LivePicnicAndBubblePlay'],
    'LiveStackTrainChecks': ['NativeArcadeDifficulty', 'LiveStackRun', 'LiveTrainRun'],
}

with tempfile.TemporaryDirectory(prefix='sona-live-boards-') as folder:
    tmp = Path(folder)
    for check, models in suites.items():
        executable = tmp / check
        swift = [sources / (name + '.swift') for name in ['NativeArcadeMotionClock', *models]]
        subprocess.run(['swiftc', '-parse-as-library', '-module-cache-path', tmp / 'cache',
                        *swift, root / 'tests' / (check + '.swift'), '-o', executable], check=True)
        subprocess.run([executable], check=True, timeout=45)
    subprocess.run(['bash', root / 'tests/run-live-sports.sh'], check=True)
