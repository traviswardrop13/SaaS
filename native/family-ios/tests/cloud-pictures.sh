#!/bin/bash
# Opens the built app on a pretend iPhone or iPad and takes pictures.
#   cloud-pictures.sh <app> <folder> <iPhone|iPad> open|<page>...
# "open" is an ordinary launch that must still be running 20 seconds later.
# Every simulator command has a time limit: on 31 Dec 2026 two of them hung for
# half an hour, and the run ended with no picture and no log.
set -u
app=$1; out=$2; kind=$3; shift 3
mkdir -p "$out"
say() { echo "$(date +%H:%M:%S) $*"; }
limit() { local s=$1; shift; perl -e 'alarm shift; exec @ARGV or exit 127' "$s" "$@"; }
sim() { local s=$1; shift; limit "$s" xcrun simctl "$@"; }

id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
device=$(xcrun simctl list devices available | grep -E "^ +$kind" | grep -oE '[0-9A-F-]{36}' | head -1)
[ -n "$device" ] || { echo "::error::no $kind here"; exit 1; }

ready=0
for try in 1 2 3; do
  say "starting the $kind, try $try"
  if sim 360 bootstatus "$device" -b && sim 180 install "$device" "$app"; then ready=1; break; fi
  sim 60 shutdown "$device"; sim 60 erase "$device"
done
[ $ready = 1 ] || { echo "::error::the $kind never started"; exit 1; }

failed=0
for page in "$@"; do
  name="$kind-$(echo "$page" | tr ':' '-')"
  say "$name"
  sim 30 terminate "$device" "$id" 2>/dev/null
  if [ "$page" = open ]; then args=(--demo-roster); wait=20
  else args=(--demo-roster --picture "$page" -sona.preview.welcome YES); wait=9; fi
  taken=0
  for try in 1 2; do
    sim 90 launch "$device" "$id" "${args[@]}" || continue
    sleep $wait
    sim 60 io "$device" screenshot "$out/$name.png" && { taken=1; break; }
  done
  [ $taken = 1 ] || { echo "::error::no picture of $name"; failed=1; }
  if [ "$page" = open ]; then
    sim 60 spawn "$device" launchctl list | grep "$id" || { echo "::error::the app closed by itself"; failed=1; }
  fi
done
sim 60 shutdown "$device"
exit $failed
