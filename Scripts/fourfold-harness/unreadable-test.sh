#!/bin/bash
# KEEP UNREADABLE STATE (2026-12-13), end to end in the iOS simulator: hand the REAL standalone app a last session it cannot read and check that the
# session is kept, not replaced by an empty one. Three cases, each judged PASS/FAIL:
#   A  the document inside the session file will not decode (what a NEWER build's session looks like to this one)
#        → the session file still holds those bytes after several autosaves; a copy is in Documents/Unreadable sessions; a message is on screen
#   B  after A, the user changes something → the session file is now their new document; the copy is still there
#   C  the session file itself is damaged (will not unarchive) → a copy of the file is kept; the app carries on and saves a readable session
#   sh Scripts/fourfold-harness/unreadable-test.sh        SIM=<a simulator's name or id>: another than the first iPad Pro 11-inch, which other sessions use too
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
OUT="$PWD/build/fourfold-harness"; mkdir -p "$OUT"
ID=com.paulbarrett.Fourfold
UDID=$(xcrun simctl list devices available | grep -m1 -F "${SIM:-iPad Pro 11-inch}" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no simulator matches '${SIM:-iPad Pro 11-inch}'"; exit 1; }
xcodebuild -project MidiSpark.xcodeproj -scheme Fourfold -configuration Debug -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/appdd" CODE_SIGNING_ALLOWED=NO build > "$OUT/app-build.log" 2>&1 \
  || { grep "error:" "$OUT/app-build.log" | head; echo "BUILD FAILED (see $OUT/app-build.log)"; exit 1; }
xcrun swiftc -O -o "$OUT/unreadable-archive" Scripts/fourfold-harness/unreadable-archive.swift 2> "$OUT/unreadable-archive-build.log" \
  || { cat "$OUT/unreadable-archive-build.log"; echo "HELPER BUILD FAILED"; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
sleep 3
APP="$OUT/appdd/Build/Products/Debug-iphonesimulator/Fourfold.app"
xcrun simctl terminate "$UDID" $ID 2>/dev/null || true
xcrun simctl uninstall "$UDID" $ID 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
run() { (xcrun simctl launch --console "$UDID" $ID "$@" > "$OUT/unreadable-run.log" 2>&1 &); sleep "${WAIT:-10}"; }
stop() { xcrun simctl terminate "$UDID" $ID 2>/dev/null || true; sleep 1; }
FAILS=0
readable() { if [ "$1" = "$PAYLOAD" ] || [ "$1" = "NOT AN ARCHIVE" ] || [ "$1" = "NO DOCUMENT" ]; then echo no; else echo yes; fi; }
check() { if [ "$2" = "$3" ]; then echo "  PASS  $1"; else echo "  FAIL  $1 — expected '$3', got '$2'"; FAILS=$((FAILS + 1)); fi; }

WAIT=6 run; stop                                   # a first launch, so the container and its folders exist
DATA=$(xcrun simctl get_app_container "$UDID" $ID data)
STATE="$DATA/Library/Application Support/Fourfold/session.state"
KEPT="$DATA/Documents/Unreadable sessions"
mkdir -p "$(dirname "$STATE")"; rm -rf "$KEPT"

echo "A  a document this build cannot decode"
PAYLOAD='{"formatVersion":99,"this is":"a session from a newer Fourfold"}'
printf '%s' "$PAYLOAD" > "$OUT/unreadable-payload.json"
"$OUT/unreadable-archive" make "$STATE" "$OUT/unreadable-payload.json"
run                                                 # ten seconds = three autosaves
xcrun simctl io "$UDID" screenshot "$OUT/unreadable-A.png" >/dev/null 2>&1
stop
check "the session file still holds the unreadable document" "$("$OUT/unreadable-archive" read "$STATE")" "$PAYLOAD"
check "one copy kept" "$(ls "$KEPT" 2>/dev/null | wc -l | tr -d ' ')" "1"
check "the copy is the document, byte for byte" "$(cat "$KEPT"/*.fourfold 2>/dev/null)" "$PAYLOAD"
run; stop                                           # opened again, still untouched
check "still held after a second launch" "$("$OUT/unreadable-archive" read "$STATE")" "$PAYLOAD"
check "still one copy (the same session is kept once)" "$(ls "$KEPT" 2>/dev/null | wc -l | tr -d ' ')" "1"

echo "B  the user then changes something"
run --state-test-write; stop                        # sets the key root a second after launch
AFTER=$("$OUT/unreadable-archive" read "$STATE")
check "the session file is now a readable document" "$(readable "$AFTER")" "yes"
check "the copy of the old session is still there" "$(cat "$KEPT"/*.fourfold 2>/dev/null)" "$PAYLOAD"
(xcrun simctl launch --console "$UDID" $ID --state-test-read > "$OUT/unreadable-read.log" 2>&1 &); sleep 5; stop
check "and it comes back on the next launch" "$(grep -ah "^SELFTEST STATE" "$OUT/unreadable-read.log" | head -1)" "SELFTEST STATE: key root after launch = 7"

echo "C  a session file that is damaged"
rm -rf "$KEPT"
printf 'this is not a session file' > "$STATE"
run
xcrun simctl io "$UDID" screenshot "$OUT/unreadable-C.png" >/dev/null 2>&1
stop
check "a copy of the damaged file is kept" "$(cat "$KEPT"/*.state 2>/dev/null)" "this is not a session file"
check "the app carried on and saved a readable session" "$(readable "$("$OUT/unreadable-archive" read "$STATE")")" "yes"

xcrun simctl shutdown "$UDID" 2>/dev/null || true
echo "screenshots: $OUT/unreadable-A.png  $OUT/unreadable-C.png (each should show the 'could not be opened' message)"
[ "$FAILS" = 0 ] && echo "UNREADABLE STATE: ALL PASS" || { echo "UNREADABLE STATE: $FAILS FAILED"; exit 1; }
