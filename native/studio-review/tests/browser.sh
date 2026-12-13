#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/sona-pairs.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
html="$work/review.html"
python3 Browser/build.py "$html"
node tests/compatibility.cjs
for check in paired-trial paired-play workshop-music workshop-pointer-unit workshop-safety workshop-touch; do
  node "tests/$check.cjs" "$html"
done
