#!/bin/bash
# One notice makes one alert, however often SwiftUI updates the presenter before the queue clears it (Fourfold/Shared/FourfoldNoticePresenter.swift, `once`; FOURFOLD MINI, 2026-12-25). `notice-test.swift` with the real file, on an iPhone simulator.
#   SIM=<a simulator's id or name> bash Scripts/fourfold-harness/notice-test.sh      default: iPhone 17
# Prints the alerts made by a notice sent once, twice, five times, and by two notices with the same words. FAILS unless the Mini's (`once`) are 1 1 1 2. "As released" is Fourfold's, 1 2 2 2 until Paul says otherwise (Docs/pending-tasks.md).
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
UDID=$(xcrun simctl list devices available | grep -m1 -F "${SIM:-iPhone 17}" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no simulator matches '${SIM:-iPhone 17}'"; exit 1; }
OUT="$PWD/build/notice-test"; APP="$OUT/NoticeTest.app"; ID=com.example.NoticeTest; mkdir -p "$APP"
xcrun -sdk iphonesimulator swiftc -parse-as-library -target "$(uname -m)-apple-ios15.0-simulator" -o "$APP/NoticeTest" Scripts/fourfold-harness/notice-test.swift Fourfold/Shared/FourfoldNoticePresenter.swift 2> "$OUT/build.log" \
  || { cat "$OUT/build.log"; echo "BUILD FAILED"; exit 1; }
plutil -create xml1 "$APP/Info.plist"
for kv in "CFBundleIdentifier $ID" "CFBundleExecutable NoticeTest" "CFBundleName NoticeTest" "CFBundlePackageType APPL"; do plutil -insert ${kv% *} -string "${kv#* }" "$APP/Info.plist"; done
plutil -insert UILaunchScreen -dictionary "$APP/Info.plist"
WAS_BOOTED=$(xcrun simctl list devices booted | grep -c "$UDID" || true)
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APP"
LOG="$OUT/run.log"; : > "$LOG"; (xcrun simctl launch --console "$UDID" $ID > "$LOG" 2>&1 &)
for i in $(seq 1 120); do grep -q "NOTICE DONE" "$LOG" && break; sleep 0.5; done
xcrun simctl terminate "$UDID" $ID 2>/dev/null || true
xcrun simctl uninstall "$UDID" $ID 2>/dev/null || true
[ "$WAS_BOOTED" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
grep "^NOTICE [oa]" "$LOG" || true
grep -qF "NOTICE once: [1, 1, 1, 2]" "$LOG" && echo "NOTICE TEST: PASS" || { echo "NOTICE TEST: FAIL (see $LOG)"; exit 1; }
