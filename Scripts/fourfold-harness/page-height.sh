#!/bin/bash
# FOURFOLD page-height test (PAGE HEIGHT ferry 2026-12-24 §3) — the REAL standalone app in a simulator, driving its own page through resizes, rotations,
# hide / show and the on-screen keyboard (Fourfold/App/FourfoldPageHeightTest.swift), and comparing pictures with a page made fresh at the same size.
#   sh Scripts/fourfold-harness/page-height.sh [sequences]         default 500 random sequences after the fixed ones
#   SEED=<n> sh Scripts/fourfold-harness/page-height.sh            replay one failing sequence
#   STEPS="1190x330,hideC,1190x726,show" sh …/page-height.sh       one hand-written sequence: start size, then WxH · rot · hideR · hideC · show · kbU · kbD
#   SIM="<start of a simulator's id, or its name>"                  default: iPad Air 11-inch (M3)
#   MOTION=reduced                                                 iOS's Reduce Motion and Prefer Cross-Fade Transitions both ON for the run (put back OFF after)
# Prints the PAGEHEIGHT lines that matter and exits 1 on any failure. Pictures of failures: build/page-height/pictures/.
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
OUT="$PWD/build/page-height"; mkdir -p "$OUT"; rm -rf "$OUT/pictures" "$OUT/console.log"
N=${1:-500}
UDID=$(xcrun simctl list devices available | grep -i "ipad" | grep -m1 -F "${SIM:-iPad Air 11-inch (M3)}" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no simulator matches '${SIM:-iPad Air 11-inch (M3)}'"; exit 1; }
if [ -z "$NOBUILD" ]; then
  xcodebuild -project MidiSpark.xcodeproj -scheme Fourfold -configuration Debug -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/dd" CODE_SIGNING_ALLOWED=NO build > "$OUT/build.log" 2>&1 \
    || { grep "error:" "$OUT/build.log" | head; echo "BUILD FAILED (see $OUT/build.log)"; exit 1; }
fi
APP="$OUT/dd/Build/Products/Debug-iphonesimulator/Fourfold.app"
WAS_BOOTED=$(xcrun simctl list devices booted | grep -c "$UDID" || true)
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
ON=false; [ "$MOTION" = "reduced" ] && ON=true
xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -bool $ON
xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionReduceSlideTransitionsPreference -bool $ON
xcrun simctl spawn "$UDID" notifyutil -p com.apple.accessibility.cache.reduce.motion 2>/dev/null || true
xcrun simctl terminate "$UDID" com.paulbarrett.Fourfold 2>/dev/null || true
xcrun simctl uninstall "$UDID" com.paulbarrett.Fourfold 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
ARGS="--fresh --page-height-test=$N"; [ -n "$SEED" ] && ARGS="$ARGS --page-height-seed=$SEED"
[ -n "$STEPS" ] && ARGS="$ARGS --page-height-steps=$STEPS"
(xcrun simctl launch --console "$UDID" com.paulbarrett.Fourfold $ARGS > "$OUT/console.log" 2>&1 &)
LIMIT=$(( 300 + N * 6 )); T=0
while [ $T -lt $LIMIT ]; do
  sleep 5; T=$((T + 5))
  grep -aq "^PAGEHEIGHT DONE" "$OUT/console.log" && break
  pgrep -f "simctl launch --console $UDID" > /dev/null || { echo "the app stopped before the test finished"; break; }
done
DATA=$(xcrun simctl get_app_container "$UDID" com.paulbarrett.Fourfold data 2>/dev/null || true)
[ -d "$DATA/Documents/pageheight" ] && cp -R "$DATA/Documents/pageheight" "$OUT/pictures"
xcrun simctl terminate "$UDID" com.paulbarrett.Fourfold 2>/dev/null || true
if [ "$ON" = true ]; then
  xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -bool false
  xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionReduceSlideTransitionsPreference -bool false
fi
[ "$WAS_BOOTED" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
grep -a "^PAGEHEIGHT" "$OUT/console.log" | grep -a -v "^PAGEHEIGHT fresh\|^PAGEHEIGHT random" | cut -c1-400 | head -80
grep -aq "^PAGEHEIGHT DONE checks [0-9]* failed 0$" "$OUT/console.log" || { echo "PAGE HEIGHT: FAILED (or did not finish) — $OUT/console.log"; exit 1; }
echo "PAGE HEIGHT: passed"
