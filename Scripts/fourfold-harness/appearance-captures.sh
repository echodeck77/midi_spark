#!/bin/bash
# LIGHT MODE PASS 1 test 1 (Scripts/fourfold-harness/appearance-captures.sh): pictures of every tab with the transport stopped.
#   sh Scripts/fourfold-harness/appearance-captures.sh <out-dir> [dark|light]        (default dark; iPad Pro 11-inch simulator)
# Run it before a change and after it, then:  sh Scripts/fourfold-harness/appearance-compare.sh <before-dir> <after-dir>
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
OUT=$(mkdir -p "$1" && cd "$1" && pwd); MODE=${2:-dark}; A=0; [ "$MODE" = light ] && A=1
UDID=$(xcrun simctl list devices available | grep "iPad Pro 11-inch" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no iPad Pro 11-inch simulator"; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcrun simctl ui "$UDID" appearance light > /dev/null 2>&1 || true
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 > /dev/null 2>&1 || true
rm -f "$OUT"/*.png
TEST_RUNNER_FOURFOLD_CAPTURE_DIR="$OUT" TEST_RUNNER_FOURFOLD_CAPTURE_APPEARANCE="$A" \
xcodebuild test -project MidiSpark.xcodeproj -scheme FourfoldUITests -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build/light-dd \
  -only-testing:FourfoldUITests/FourfoldAppearanceCaptureTests CODE_SIGNING_ALLOWED=NO > "$OUT/capture.log" 2>&1 || { grep -E "error:|XCTAssert" "$OUT/capture.log" | head; echo "CAPTURE RUN FAILED (see $OUT/capture.log)"; }
xcrun simctl status_bar "$UDID" clear > /dev/null 2>&1 || true
xcrun simctl shutdown "$UDID" 2>/dev/null || true
echo "$(ls "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ') pictures in $OUT ($MODE)"
