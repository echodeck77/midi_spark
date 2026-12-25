#!/bin/bash
# FOURFOLD CONTROLLER (ferry 2026-12-24) §3, §4, §7 with real fingers: the Controller's window over an instance's own page, in the harness app (Fourfold/UITests/FourfoldControllerUITests.swift).
#   SIM=<simulator id> sh Scripts/fourfold-harness/controller-ui.sh [testName …]        pictures: build/controller-ui/
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
UDID=${SIM:?give SIM=<simulator id>}; OUT="$PWD/build/controller-ui"; mkdir -p "$OUT"
SIM=$UDID sh Scripts/fourfold-harness/run.sh --controller 1190x726 --page > "$OUT/stage.log" 2>&1 || { tail -4 "$OUT/stage.log"; exit 1; }      # builds the harness app and installs it
tail -1 "$OUT/stage.log"
xcrun simctl terminate "$UDID" com.example.FFHarness 2>/dev/null || true
xcodebuild build-for-testing -project MidiSpark.xcodeproj -scheme FourfoldUITests -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/dd" CODE_SIGNING_ALLOWED=NO > "$OUT/build.log" 2>&1 || { grep "error:" "$OUT/build.log" | head; echo "BUILD FAILED"; exit 1; }
ONLY=""; for t in "$@"; do ONLY="$ONLY -only-testing:FourfoldUITests/FourfoldControllerUITests/$t"; done; [ -n "$ONLY" ] || ONLY="-only-testing:FourfoldUITests/FourfoldControllerUITests"
RESULT="$OUT/$(date +%H%M%S)"
TEST_RUNNER_FOURFOLD_CONTROLLER_STAGE=1 xcodebuild test-without-building -project MidiSpark.xcodeproj -scheme FourfoldUITests -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/dd" $ONLY -resultBundlePath "$RESULT.xcresult" CODE_SIGNING_ALLOWED=NO > "$OUT/test.log" 2>&1 || true
grep -E "^Test Case .* (passed|failed|skipped)" "$OUT/test.log" | sed -E "s/.*FourfoldControllerUITests ([A-Za-z0-9_]+)\]' (passed|failed|skipped) \(([0-9.]+) seconds\)\./CONTROLLER-UI \2  \1 (\3 s)/"
grep -E "error: " "$OUT/test.log" | sort -u | cut -c1-300 | head -12
xcrun xcresulttool export attachments --path "$RESULT.xcresult" --output-path "$RESULT" > /dev/null 2>&1 || true
echo "pictures: $RESULT"
N=$(grep -cE "^Test Case .* passed" "$OUT/test.log" || true); F=$(grep -cE "^Test Case .* (failed|skipped)" "$OUT/test.log" || true)
[ "$F" = 0 ] && [ "$N" -gt 0 ] && echo "CONTROLLER UI: PASS — $N tests" || { echo "CONTROLLER UI: FAIL ($F of $((N + F)))"; exit 1; }
