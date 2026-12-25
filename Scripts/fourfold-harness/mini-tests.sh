#!/bin/bash
# FOURFOLD MINI ferry (2026-12-25) §9: the Mini's own UI tests, on an iPhone simulator.
#   SIM="<start of a simulator's name or id>" bash Scripts/fourfold-harness/mini-tests.sh                                  the tests
#   SIM="…" bash Scripts/fourfold-harness/mini-tests.sh pictures <out-dir> [dark|light]                                    the pictures of test 12 (PART=grids|lanes|cards|pages|music|rest|held: only those, into the same folder)
# 402 × 874 (iPhone 17) is TALL, 375 × 667 (iPhone SE) SHORT. NOBUILD=1 uses the build of the last run, so that two simulators can run at once; LOG=<file> is where the tests' log goes.
set +e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
UDID=$(xcrun simctl list devices available | grep -m1 -F "${SIM:-iPhone 17}" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no simulator matches '${SIM:-iPhone 17}'"; exit 1; }
WAS=$(xcrun simctl list devices booted | grep -c "$UDID" || true)
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
ACT=$([ -n "$NOBUILD" ] && echo test-without-building || echo test)
if [ "$1" = pictures ]; then
  OUT=$(mkdir -p "$2" && cd "$2" && pwd); A=0; [ "${3:-dark}" = light ] && A=1; LOG="$OUT/capture.log"; [ -n "$PART" ] || rm -f "$OUT"/*.png
  xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 > /dev/null 2>&1 || true
  export TEST_RUNNER_FOURFOLD_MINI_CAPTURE_DIR="$OUT" TEST_RUNNER_FOURFOLD_MINI_CAPTURE_APPEARANCE="$A" TEST_RUNNER_FOURFOLD_MINI_CAPTURE_ONLY="$PART"
  WHAT="-only-testing:FourfoldMiniUITests/FourfoldMiniCaptureTests"
else
  LOG=${LOG:-build/mini-tests.log}; WHAT="-skip-testing:FourfoldMiniUITests/FourfoldMiniCaptureTests"; mkdir -p build
fi
xcodebuild $ACT -project MidiSpark.xcodeproj -scheme FourfoldMiniUITests -derivedDataPath build/mini-dd CODE_SIGNING_ALLOWED=NO -destination "platform=iOS Simulator,id=$UDID" $WHAT > "$LOG" 2>&1; CODE=$?
grep -aE "error:|MINICAPTURE|Executed .* tests|TEST (SUCC|FAIL)" "$LOG" | tail -12 | cut -c1-400
[ "$1" = pictures ] && { xcrun simctl status_bar "$UDID" clear > /dev/null 2>&1 || true; echo "$(ls "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ') pictures in $OUT"; }
[ "$WAS" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
exit $CODE
