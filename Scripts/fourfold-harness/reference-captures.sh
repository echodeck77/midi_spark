#!/bin/bash
# FOURFOLD MINI ferry (2026-12-25) §9 test 2: pictures of FOURFOLD at 1190 × 726, 814 × 1102 and in COMPACT at 900 × 600, on every tab, with the transport stopped.
#   SIM="<start of a simulator's name or id>" bash Scripts/fourfold-harness/reference-captures.sh <out-dir> [dark|light]     (default simulator: iPad Pro 11-inch)
# Run it before a change (twice: two runs of one build are not quite the same) and after it, on the SAME simulator, then:  python3 Scripts/fourfold-harness/reference-compare.py <after-dir> <before-dir> <before-dir-2>
# ONLY=<names, comma-separated> takes those pictures alone; TIMES=<n> takes them n times, each from a fresh launch, into <out-dir>/1, /2 … (both ways an edge can land show up only in many launches).
# NOBUILD=1 takes the pictures of the app already built in build/ref-dd (so the "before" set can be taken while the sources are being edited); RUN=<file.xctestrun> takes them of a build kept elsewhere.
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
OUT=$(mkdir -p "$1" && cd "$1" && pwd); MODE=${2:-dark}; A=0; [ "$MODE" = light ] && A=1
UDID=$(xcrun simctl list devices available | grep -m1 -F "${SIM:-iPad Pro 11-inch}" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no simulator matches '${SIM:-iPad Pro 11-inch}'"; exit 1; }
WAS=$(xcrun simctl list devices booted | grep -c "$UDID" || true)
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 > /dev/null 2>&1 || true
find "$OUT" -name '*.png' -delete
TEST_RUNNER_FOURFOLD_REF_CAPTURE_DIR="$OUT" TEST_RUNNER_FOURFOLD_REF_CAPTURE_APPEARANCE="$A" TEST_RUNNER_FOURFOLD_REF_CAPTURE_ONLY="$ONLY" TEST_RUNNER_FOURFOLD_REF_CAPTURE_TIMES="${TIMES:-1}" \
xcodebuild $([ -n "$RUN" ] && echo "test-without-building -xctestrun $RUN" || echo "$([ -n "$NOBUILD" ] && echo test-without-building || echo test) -project MidiSpark.xcodeproj -scheme FourfoldUITests -derivedDataPath build/ref-dd CODE_SIGNING_ALLOWED=NO") \
  -destination "platform=iOS Simulator,id=$UDID" -only-testing:FourfoldUITests/FourfoldReferenceCaptureTests > "$OUT/capture.log" 2>&1 || { grep -E "error:|XCTAssert" "$OUT/capture.log" | head; echo "CAPTURE RUN FAILED (see $OUT/capture.log)"; }
grep -a "REFCAPTURE" "$OUT/capture.log" | tail -1
xcrun simctl status_bar "$UDID" clear > /dev/null 2>&1 || true
[ "$WAS" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
echo "$(find "$OUT" -name '*.png' | wc -l | tr -d ' ') pictures in $OUT ($MODE)"
