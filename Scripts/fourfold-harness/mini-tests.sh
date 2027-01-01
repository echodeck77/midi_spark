#!/bin/bash
# FOURFOLD MINI ferry (2026-12-25) §9: the Mini's own UI tests, on an iPhone simulator.
#   SIM="<start of a simulator's name or id>" bash Scripts/fourfold-harness/mini-tests.sh                                  the tests (PRODUCT=drums: Mini Drums; SHAPE=side: on its side; ONLY="testTheBox testVoiceOver": only those)
#   SIM="…" bash Scripts/fourfold-harness/mini-tests.sh pictures <out-dir> [dark|light]                                    the pictures of test 12 (PART=grids|lanes|cards|pages|music|rest|held|split: only those, into the same folder;
#                                                                                                                          PART=split takes SHAPE=side too)
# 402 × 874 (iPhone 17) is TALL, 375 × 667 (iPhone SE) SHORT. NOBUILD=1 uses the build of the last run, so that two simulators can run at once; LOG=<file> is where the tests' log goes.
#   bash Scripts/fourfold-harness/mini-tests.sh shapes <out-dir> [dark|light]        FOURFOLD MINIS: both Minis in all three shapes, every grid tab and lane tab: UPRIGHT and SIDE on an iPhone 17, STRIP as a 1194 × 270 plug-in window
#                                                                                    (PRODUCTS="melodic drums", SHAPES="upright side strip": only those; PHONE="iPhone SE (3rd": another phone)
set +e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
if [ "$1" = shapes ]; then
  OUT=$(mkdir -p "$2" && cd "$2" && pwd); A=0; [ "${3:-dark}" = light ] && A=1; BUILT=""
  for S in ${SHAPES:-upright side strip}; do
    N="${PHONE:-iPhone 17 (}"; ARGS=""; [ $S = strip ] && { N="iPad Pro 11-inch (M5)"; ARGS="--as-plug-in --window-size=1194x270"; }
    U=$(xcrun simctl list devices available | grep -m1 -F "$N" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/'); W=$(xcrun simctl list devices booted | grep -c "$U"); xcrun simctl boot "$U" 2>/dev/null; xcrun simctl bootstatus "$U" -b > /dev/null 2>&1
    D="platform=iOS Simulator,id=$U"; X="-project MidiSpark.xcodeproj -derivedDataPath build/mini-dd CODE_SIGNING_ALLOWED=NO"
    if [ -z "$BUILT$NOBUILD" ]; then
      for T in FourfoldMiniDrums FourfoldMiniUITests; do xcodebuild $([ $T = FourfoldMiniUITests ] && echo build-for-testing || echo build) $X -scheme $T -destination "$D" > "$OUT/build-$T.log" 2>&1 || { grep -E "error:" "$OUT/build-$T.log" | sort -u | head; echo "BUILD FAILED: $T"; exit 1; }; done; BUILT=1
    fi
    xcrun simctl uninstall "$U" com.paulbarrett.FourfoldMiniUITests.xctrunner 2>/dev/null      # (an old copy of the test app can stay on a simulator and run in place of the new one: 2027-01-01)
    xcrun simctl install "$U" build/mini-dd/Build/Products/Debug-iphonesimulator/FourfoldMiniDrums.app
    for P in ${PRODUCTS:-melodic drums}; do
      TEST_RUNNER_FOURFOLD_MINI_CAPTURE_DIR="$OUT/$P-$S" TEST_RUNNER_FOURFOLD_MINI_CAPTURE_APPEARANCE=$A TEST_RUNNER_FOURFOLD_MINI_CAPTURE_ONLY=shape TEST_RUNNER_FOURFOLD_MINI_PRODUCT=$P TEST_RUNNER_FOURFOLD_MINI_SHAPE=$S TEST_RUNNER_FOURFOLD_MINI_ARGS="$ARGS" \
        xcodebuild test-without-building $X -scheme FourfoldMiniUITests -destination "$D" -only-testing:FourfoldMiniUITests/FourfoldMiniCaptureTests > "$OUT/$P-$S.log" 2>&1
      echo "$P $S: $(ls "$OUT/$P-$S"/*.png 2>/dev/null | wc -l | tr -d ' ') pictures; $(grep -a MINICAPTURE "$OUT/$P-$S.log" | tail -1) $(grep -aE 'TEST EXECUTE (SUCC|FAIL)' "$OUT/$P-$S.log" | tail -1)"
    done
    [ "$W" = 0 ] && xcrun simctl shutdown "$U" 2>/dev/null
  done
  exit 0
fi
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
  export TEST_RUNNER_FOURFOLD_MINI_PRODUCT="${PRODUCT:-melodic}" TEST_RUNNER_FOURFOLD_MINI_SHAPE="${SHAPE:-upright}"
  WHAT="-only-testing:FourfoldMiniUITests/FourfoldMiniCaptureTests"
else
  LOG=${LOG:-build/mini-tests.log}; WHAT=""; mkdir -p build; [ -n "$ONLY" ] || WHAT="-skip-testing:FourfoldMiniUITests/FourfoldMiniCaptureTests"
  for t in $ONLY; do WHAT="$WHAT -only-testing:FourfoldMiniUITests/FourfoldMiniUITests/$t"; done
  export TEST_RUNNER_FOURFOLD_MINI_PRODUCT="${PRODUCT:-melodic}" TEST_RUNNER_FOURFOLD_MINI_SHAPE="${SHAPE:-upright}"
fi
xcrun simctl uninstall "$UDID" com.paulbarrett.FourfoldMiniUITests.xctrunner 2>/dev/null      # an old copy of the test app can run in place of the new one
if [ "$PRODUCT" = drums ]; then
  mkdir -p build
  [ -n "$NOBUILD" ] || xcodebuild build -project MidiSpark.xcodeproj -scheme FourfoldMiniDrums -derivedDataPath build/mini-dd CODE_SIGNING_ALLOWED=NO -destination "platform=iOS Simulator,id=$UDID" > build/mini-drums.log 2>&1 || { grep "error:" build/mini-drums.log | head; exit 1; }
  xcrun simctl install "$UDID" build/mini-dd/Build/Products/Debug-iphonesimulator/FourfoldMiniDrums.app
fi
xcodebuild $ACT -project MidiSpark.xcodeproj -scheme FourfoldMiniUITests -derivedDataPath build/mini-dd CODE_SIGNING_ALLOWED=NO -destination "platform=iOS Simulator,id=$UDID" $WHAT > "$LOG" 2>&1; CODE=$?
grep -aE "error:|MINICAPTURE|Executed .* tests|TEST (SUCC|FAIL)" "$LOG" | tail -12 | cut -c1-400
[ "$1" = pictures ] && { xcrun simctl status_bar "$UDID" clear > /dev/null 2>&1 || true; echo "$(ls "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ') pictures in $OUT"; }
[ "$WAS" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
exit $CODE
