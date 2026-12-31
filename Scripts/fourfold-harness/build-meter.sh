#!/bin/sh
# PAGE BUILDS (2026-12-31, Docs/plan-page-builds.md): how often the page is built while it plays, what for, and what the main thread pays. Reads what the app writes when started with `--build-meter`.
#   UDID=<simulator> APP=<a built .app> sh Scripts/fourfold-harness/build-meter.sh <label> [launch arguments…]
# STATE=<file>: play that session (as `Application Support/Fourfold/session.state`) instead of the opening one. SECONDS_RUN (default 27). NOINSTALL=1: the app is in the simulator already. BUNDLE: a Mini's bundle ID.
# The first window (launch) is left out; the last line printed is the median of the others. Compare on one simulator, with nothing else running.
set -e
: "${UDID:?set UDID to a booted simulator}"
label=$1; shift || true
bundle=${BUNDLE:-com.paulbarrett.Fourfold}
xcrun simctl terminate "$UDID" "$bundle" 2>/dev/null || true
[ -n "$NOINSTALL" ] || xcrun simctl install "$UDID" "${APP:?set APP to a built app, or NOINSTALL=1}"
box=$(xcrun simctl get_app_container "$UDID" "$bundle" data)
rm -f "$box/tmp/fourfold-build-meter.txt"
if [ -n "$STATE" ]; then mkdir -p "$box/Library/Application Support/Fourfold"; cp "$STATE" "$box/Library/Application Support/Fourfold/session.state"; else set -- --fresh "$@"; fi
xcrun simctl launch "$UDID" "$bundle" --autoplay --build-meter "$@" >/dev/null
sleep "${SECONDS_RUN:-27}"
python3 -I - "$label" "$box/tmp/fourfold-build-meter.txt" <<'PY'
import re, sys, statistics as st
label, path = sys.argv[1:3]
lines = open(path).read().strip().split("\n")[1:]
if not lines: sys.exit("no readings after the first window")
num = lambda k, t: float(re.search(k + r"([\d.]+)", t).group(1)) if re.search(k + r"([\d.]+)", t) else 0.0
def med(k): return st.median(num(k, l) for l in lines)
print(lines[-1])
print(f"{label}: main thread {med('main'):.1f} %, {med('builds'):.2f} builds/s of {med(r'build ms n[0-9]+ mean'):.1f} ms, {med('leaves'):.1f} leaves/s, other turns {med(r'other ms n[0-9]+ mean'):.2f} ms, {med('late'):.1f} late turns/s ({len(lines)} windows)")
PY
xcrun simctl terminate "$UDID" "$bundle" 2>/dev/null || true
