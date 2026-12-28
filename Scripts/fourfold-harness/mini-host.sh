#!/bin/bash
# FOURFOLD MINI (ferry 2026-12-25, §1, §2.6, §10) — the REAL extension under a real host on an iPhone simulator: listed by itself, loaded out of process, its page at sizes a host may give, played, saved and opened again, and given a session of the other mode.
#   SIM=<a simulator's id or name> bash Scripts/fourfold-harness/mini-host.sh      default: iPhone 17      NOBUILD=1: use what is built already      APP=<FourfoldMini.app>: use that one
#   PRODUCT=FourfoldMiniDrums bash Scripts/fourfold-harness/mini-host.sh          the same for Mini Drums
#   PRODUCT=Fourfold SIM=<an iPad's> bash Scripts/fourfold-harness/mini-host.sh    Fourfold's own plug-in: its page while nothing plays, and nothing else (2026-12-26): its window opened eight times, and the song moved four times with it open. Its pictures: build/mini-host-fourfold
#   DRAG=1 PRODUCT=Fourfold SIM=<…> bash Scripts/fourfold-harness/mini-host.sh     the same host held open for a finger (FourfoldHeldCellUITests/testAKitDragInAHostKeepsItsValue, 2026-12-26): a value dragged in the plug-in's window as another app comes forward. DRAG=5: five times
# Prints the MHOST lines and exits 1 on any failure. LOOK at the pictures, build/mini-host/<n>-….png (again/ and redrawn/ hold a stopped page, each time drawn twice: the last four after the song was moved with the window open, the others as the window opened; the script compares those). The host is mini-host/Host.swift; AUM on a phone decides (Docs/euclideous-device-verification-debt.md). It takes both apps away again.
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
PRODUCT=${PRODUCT:-FourfoldMini}; N=8; WHAT="MINI IN A HOST"; DIR=mini-host; IOS="iPhone 17"
[ "$PRODUCT" = FourfoldMiniDrums ] && { WHAT="MINI DRUMS IN A HOST"; DIR=mini-host-drums; }
[ "$PRODUCT" = Fourfold ] && { N=12; WHAT="FOURFOLD IN A HOST"; DIR=mini-host-fourfold; IOS="iPad Pro 11-inch"; }
OUT="${OUT:-$PWD/build/$DIR}"; mkdir -p "$OUT/again" "$OUT/redrawn"; rm -f "${OUT:?}/again"/*.png "${OUT:?}/redrawn"/*.png
UDID=$(xcrun simctl list devices available | grep -m1 -F "${SIM:-$IOS}" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no simulator matches '${SIM:-$IOS}'"; exit 1; }
if [ -z "$NOBUILD" ]; then
  if [ -z "$APP" ]; then
    xcodebuild -project MidiSpark.xcodeproj -scheme "$PRODUCT" -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$OUT/app" CODE_SIGNING_ALLOWED=NO build > "$OUT/build-app.log" 2>&1 \
      || { grep "error:" "$OUT/build-app.log" | head; echo "BUILD FAILED (see $OUT/build-app.log)"; exit 1; }
  fi
  printf 'name: MiniHost\noptions: { bundleIdPrefix: com.example, deploymentTarget: { iOS: "16.0" } }\nsettings: { base: { SWIFT_VERSION: "5.9", TARGETED_DEVICE_FAMILY: "1,2" } }\ntargets:\n  MiniHost:\n    type: application\n    platform: iOS\n    sources: [%s/Scripts/fourfold-harness/mini-host]\n    info: { path: %s/MiniHost.plist, properties: { UILaunchScreen: {}, UIRequiresFullScreen: true, UISupportedInterfaceOrientations: [UIInterfaceOrientationPortrait] } }\n    settings: { base: { PRODUCT_BUNDLE_IDENTIFIER: com.example.MiniHost } }\n' "$PWD" "$OUT" > "$OUT/project.yml"
  ( cd "$OUT" && xcodegen generate > /dev/null )
  xcodebuild -project "$OUT/MiniHost.xcodeproj" -scheme MiniHost -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$OUT/host" CODE_SIGNING_ALLOWED=NO build > "$OUT/build-host.log" 2>&1 \
    || { grep "error:" "$OUT/build-host.log" | head; echo "BUILD FAILED (see $OUT/build-host.log)"; exit 1; }
fi
WAS_BOOTED=$(xcrun simctl list devices booted | grep -c "$UDID" || true)
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcrun simctl uninstall "$UDID" com.example.MiniHost 2>/dev/null || true
for P in $PRODUCT FourfoldMini FourfoldMiniDrums; do xcrun simctl uninstall "$UDID" com.paulbarrett.$P 2>/dev/null || true; done      # (a Mini left there by the UI tests is a second plug-in in the system's list)
xcrun simctl install "$UDID" "${APP:-$OUT/app/Build/Products/Debug-iphonesimulator/$PRODUCT.app}"
xcrun simctl install "$UDID" "$OUT/host/Build/Products/Debug-iphonesimulator/MiniHost.app"
xcrun simctl status_bar "$UDID" override --time "9:41" 2>/dev/null || true      # (the pictures that are compared must not differ by a minute)
if [ -n "$DRAG" ]; then
  [ -n "$NOBUILD" ] || xcodebuild build-for-testing -project MidiSpark.xcodeproj -scheme FourfoldUITests -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/app" CODE_SIGNING_ALLOWED=NO > "$OUT/build-test.log" 2>&1 \
    || { grep "error:" "$OUT/build-test.log" | head; echo "BUILD FAILED (see $OUT/build-test.log)"; exit 1; }
  TIMES=""; [ "$DRAG" -gt 1 ] && TIMES="-test-iterations $DRAG"
  TEST_RUNNER_FOURFOLD_HOST_STAGE=1 xcodebuild test-without-building -project MidiSpark.xcodeproj -scheme FourfoldUITests -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/app" $TIMES \
    -only-testing:FourfoldUITests/FourfoldHeldCellUITests/testAKitDragInAHostKeepsItsValue CODE_SIGNING_ALLOWED=NO > "$OUT/drag.log" 2>&1 || true
  grep -E "error: " "$OUT/drag.log" | sort | uniq -c | cut -c1-300 | head -8 || true
  for a in com.example.MiniHost com.paulbarrett.$PRODUCT; do xcrun simctl uninstall "$UDID" $a 2>/dev/null || true; done
  xcrun simctl status_bar "$UDID" clear 2>/dev/null || true; [ "$WAS_BOOTED" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
  P=$(grep -cE "^Test Case .* passed" "$OUT/drag.log" || true); [ "$P" -ge "$DRAG" ] && echo "A DRAG IN A HOST: PASS ($P of $DRAG)" || { echo "A DRAG IN A HOST: FAIL ($P of $DRAG passed; see $OUT/drag.log)"; exit 1; }
  exit 0
fi
LOG="$OUT/host.log"; : > "$LOG"
(SIMCTL_CHILD_HOST_PRODUCT=$PRODUCT xcrun simctl launch --console "$UDID" com.example.MiniHost > "$LOG" 2>&1 &)
DATA=$(xcrun simctl get_app_container "$UDID" com.example.MiniHost data); TAKEN=0
for i in $(seq 1 900); do
  for s in $(grep -a "^MHOST SHOT " "$LOG" | tail -n +$((TAKEN + 1)) | cut -d' ' -f3 | tr -d '\r'); do
    xcrun simctl io "$UDID" screenshot "$OUT/$s.png" > /dev/null 2>&1 || true; mkdir -p "$DATA/Documents"; touch "$DATA/Documents/$s"; TAKEN=$((TAKEN + 1))
  done
  grep -aq "MHOST DONE" "$LOG" && break; sleep 0.2
done
grep -a "^MHOST" "$LOG" | grep -av "MHOST DONE\|MHOST SHOT" || true
xcrun simctl terminate "$UDID" com.example.MiniHost 2>/dev/null || true
xcrun simctl uninstall "$UDID" com.example.MiniHost 2>/dev/null || true
xcrun simctl uninstall "$UDID" com.paulbarrett.$PRODUCT 2>/dev/null || true
xcrun simctl status_bar "$UDID" clear 2>/dev/null || true
[ "$WAS_BOOTED" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
for d in again redrawn; do for i in $(seq 1 $N); do mv "$OUT/$d-$i.png" "$OUT/$d/$i.png" || { echo "$WHAT: FAIL (picture $d-$i is missing; see $LOG)"; exit 1; }; done; done
python3 Scripts/fourfold-harness/reference-compare.py "$OUT/again" "$OUT/redrawn" || { echo "$WHAT: FAIL (a page isn't drawn as it is while nothing plays)"; exit 1; }
grep -aq "MHOST PASS" "$LOG" && echo "$WHAT: PASS ($TAKEN pictures in $OUT)" || { echo "$WHAT: FAIL (see $LOG)"; exit 1; }
