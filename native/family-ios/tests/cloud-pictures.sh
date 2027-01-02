#!/bin/bash
# Opens the built app on a pretend iPhone or iPad and takes pictures.
#   cloud-pictures.sh <app> <folder> <iPhone|iPad> open|<page>...
# "open" is an ordinary launch that must still be running 20 seconds later.
# Every simulator command has a time limit: on 31 Dec 2026 two of them hung for
# half an hour, and the run ended with no picture and no log.
# Everything said also goes to <folder>/log.txt,
# because GitHub throws a job's own log away when it loses the Mac.
set -u
app=$1; out=$2; kind=$3; shift 3
mkdir -p "$out"
exec > >(tee -a "$out/log.txt") 2>&1
say() { echo "$(date +%H:%M:%S) $*"; }
limit() { local s=$1; shift; perl -e 'alarm shift; exec @ARGV or exit 127' "$s" "$@"; }
sim() { local s=$1; shift; limit "$s" xcrun simctl "$@"; }

# Who is using the Mac, so a slow run says whether it was our app.
busy() {
  uptime | sed 's/.*load/  load/'
  ps -Ao pcpu,rss,comm -r | sed -n 2,7p | awk '{printf "  %5s%% %6d MB  ", $1, $2/1024; $1=$2=""; n=split($0,a,"/"); print a[n]}'
}
# Every 5 seconds: what our app is using. A page that runs away is written down
# (what it was doing, too) and stopped before it takes the Mac with it.
guard() {
  local pid cpu rss hot=0
  while sleep 5; do
    pid=$(pgrep -f "/$(basename "$app")/" | head -1); [ -n "$pid" ] || continue
    read -r cpu rss < <(ps -o pcpu=,rss= -p "$pid") || continue
    echo "  $(date +%H:%M:%S) app ${cpu}% $((rss/1024)) MB"
    if [ "${cpu%.*}" -gt 90 ]; then hot=$((hot+1)); else hot=0; fi
    [ $hot = 4 ] && limit 30 sample "$pid" 2 -file "$out/busy-$(cat "$out/now").txt" >/dev/null 2>&1
    if [ "$rss" -gt 1800000 ]; then
      echo "::error::the app reached $((rss/1024)) MB on $(cat "$out/now" 2>/dev/null)"
      limit 30 sample "$pid" 2 -file "$out/runaway.txt" >/dev/null 2>&1
      kill -9 "$pid"; touch "$out/runaway"
    fi
  done
}
# A pretend phone left running can starve the upload that follows.
finish() {
  [ -n "${watch:-}" ] && kill "$watch" 2>/dev/null
  sim 40 shutdown "$device" || { pkill -9 -f launchd_sim; pkill -9 -f CoreSimulatorService; }
  busy
}

id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
device=$(xcrun simctl list devices available | grep -E "^ +$kind" | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}' | head -1)
# The small phone is not always set up on a fresh Mac, so make one.
[ -n "$device" ] || device=$(xcrun simctl create "$kind" "$(xcrun simctl list devicetypes | grep -F "$kind" | tail -1 | grep -oE 'com\.apple[^)]*')")
[ -n "$device" ] || { echo "::error::no $kind here"; exit 1; }

xcrun simctl list devices available | grep -E "^--|$device" | grep -B1 "$device"
ready=0
for try in 1 2; do
  say "starting the $kind, try $try"
  sim 420 bootstatus "$device" -b >/dev/null && { ready=1; break; }
  sim 60 shutdown "$device"; sim 60 erase "$device"
done
[ $ready = 1 ] || { echo "::error::the $kind never started"; finish; exit 1; }
# A phone that has just started is busy with its own chores for minutes, and
# putting the app on it before they end is what kept timing out.
for wait in $(seq 1 24); do
  load=$(sysctl -n vm.loadavg | awk '{print int($2)}')
  [ "$load" -lt 25 ] && break
  sleep 15
done
say "settled"; busy
sim 420 install "$device" "$app" || sim 420 install "$device" "$app" || {
  echo "::error::the app would not go on the $kind"; finish; exit 1; }
say "installed"
on=$SECONDS
guard & watch=$!
# Stopped from outside (GitHub's time limit): take the app down too, or it goes
# on using the Mac and the pictures never upload.
trap 'kill $watch; pkill -9 -f "/$(basename "$app")/"; exit 1' INT TERM

failed=0
for page in "$@"; do
  [ $SECONDS -lt $(( on + 1200 )) ] || { echo "::error::no time left for $page"; failed=1; break; }
  name="$kind-$(echo "$page" | tr ':' '-')"
  say "$name"; echo "$name" > "$out/now"
  sim 30 terminate "$device" "$id" 2>/dev/null
  if [ "$page" = open ]; then args=(--demo-roster); wait=20
  else args=(--demo-roster --picture "$page" -sona.preview.welcome YES); wait=9; fi
  # The setup and price pages are flat colour, so their files are small.
  case $page in setup:*|store:*) full=120000;; *) full=400000;; esac
  taken=0
  for try in 1 2; do
    sim 150 launch "$device" "$id" "${args[@]}" || continue
    sleep $wait
    # A blank page is a small file: the app is still opening, so look again.
    for look in 1 2 3 4; do
      sim 90 io "$device" screenshot "$out/$name.png" && taken=1
      [ "$(stat -f %z "$out/$name.png" 2>/dev/null || echo 0)" -gt $full ] && break
      sleep 12
    done
    [ $taken = 1 ] && break
  done
  busy
  [ $taken = 1 ] || { echo "::error::no picture of $name"; failed=1; }
  sim 60 spawn "$device" launchctl list | grep "$id" || { echo "::error::the app closed by itself on $name"; failed=1; }
done
[ -e "$out/runaway" ] && failed=1
# The app closing by itself leaves Apple's crash report behind; say why here.
sleep 10
for report in $(find ~/Library/Logs/DiagnosticReports -name 'SonaNative*' 2>/dev/null | head -4); do
  cp "$report" "$out/"; echo "::error::the app crashed: $(basename "$report")"; failed=1
  python3 - "$report" <<'PY'
import json, sys
head, body = open(sys.argv[1]).read().split("\n", 1)
r = json.loads(body)
print(json.dumps({k: r.get(k) for k in ("exception", "termination", "asi", "osVersion")}, indent=1)[:3000])
images = r.get("usedImages", [])
for t in r.get("threads", []):
    if t.get("triggered"):
        for f in t["frames"][:25]:
            print("  ", images[f["imageIndex"]].get("name"), f.get("symbol"), f.get("sourceFile"), f.get("sourceLine"))
PY
done
finish
exit $failed
