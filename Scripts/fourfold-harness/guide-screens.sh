#!/bin/bash
# FOURFOLD user-guide pictures (Scripts/fourfold-harness/guide-screens.sh).
# Runs FourfoldUITests/FourfoldGuideScreenshotTests on ONE iPad simulator in the RELEASE configuration — the tabs the shipping app shows (the
# DEBUG build adds REEL and more) — and exports every attachment to build/guide/shots/ (pictures as .png, frames / trees as .txt).
# Then look at them and crop with Scripts/fourfold-harness/guide-crop.py into Docs/manual/fourfold-guide/img/.
#   sh Scripts/fourfold-harness/guide-screens.sh [test]      e.g.  … FourfoldGuideScreenshotTests/testDrumTour
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
OUT="$PWD/build/guide"; mkdir -p "$OUT"; rm -rf "$OUT/shots" "$OUT/run.xcresult"; mkdir -p "$OUT/shots"
NAME=${GUIDE_IPAD:-iPad Air 11-inch (M4)}      # the one the frames in guide-crop.py were measured on (iPadOS 26.5); an older iPadOS puts the page 4 pt higher
UDID=$(xcrun simctl list devices available | grep -m1 "$NAME" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no '$NAME' simulator found"; exit 1; }
# For this Mac's processor only and with no dSYM: half the build and under half the disk. (Both processors and a dSYM ran the iMac's disk out, 2026-12-26.)
xcodebuild build-for-testing -project MidiSpark.xcodeproj -scheme FourfoldUITests -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath "$OUT/dd" CODE_SIGNING_ALLOWED=NO \
    ARCHS=$(uname -m) DEBUG_INFORMATION_FORMAT=dwarf > "$OUT/build.log" 2>&1 \
  || { grep "error:" "$OUT/build.log" | head; echo "BUILD FAILED (see $OUT/build.log)"; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcodebuild test-without-building -project MidiSpark.xcodeproj -scheme FourfoldUITests -configuration Release -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/dd" \
    -only-testing:FourfoldUITests/${1:-FourfoldGuideScreenshotTests} -resultBundlePath "$OUT/run.xcresult" CODE_SIGNING_ALLOWED=NO > "$OUT/run.log" 2>&1 || echo "tests reported FAILURES (see $OUT/run.log)"
xcrun xcresulttool export attachments --path "$OUT/run.xcresult" --output-path "$OUT/shots" > /dev/null 2>&1 || echo "could not export attachments"
python3 - "$OUT/shots" <<'PY'
import json, os, sys, shutil, subprocess
d = sys.argv[1]
m = json.load(open(os.path.join(d, 'manifest.json')))
n = 0
for t in m:
    for a in t.get('attachments', []):
        src = os.path.join(d, a['exportedFileName']); name = a.get('suggestedHumanReadableName', a['exportedFileName']).split('_0_')[0]
        ext = os.path.splitext(src)[1] or '.png'
        dst = os.path.join(d, name.replace('/', '-').replace(' ', '-') + ext)
        shutil.move(src, dst); n += 1

print(n, 'attachments in', d)
PY
xcrun simctl shutdown "$UDID" 2>/dev/null || true
