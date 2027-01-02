#!/bin/sh
# Real screenshots of the standalone app for the App Store: a Release simulator build, a prepared session, the transport playing.
#
#   sh Scripts/appstore/capture.sh <Fourfold.app> harmony drum euclid velocity      the four real captures (07 to 10)
#   sh Scripts/appstore/capture.sh <Fourfold.app> overview      the page for picture 01 (then picture01.swift)
#   sh Scripts/appstore/capture.sh <Fourfold.app> like_overview like_riff like_drums like_lanes like_chords like_outputs      what the redrawn images 01 to 06 show, for comparing
#
# Pictures land in build/appstore-capture/shots/<session>-<time>/, the right way up and opaque; pick one by eye. The simulator is the 13-inch iPad Pro (M4) on
# iPadOS 18.6: 2752 × 2064, and no windowed mode, so no resize handle in the corner (iPadOS 26 draws one). Override with SIM=<udid>.
set -e
cd "$(dirname "$0")/../.."; ROOT=$PWD; SRC=$ROOT/Scripts/appstore/capture; W=$ROOT/build/appstore-capture; B=com.paulbarrett.Fourfold
APP=${1:?"give the path of a Release simulator Fourfold.app"}; case "$APP" in /*) ;; *) APP=$ROOT/$APP ;; esac; shift
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
SIM=${SIM:-$(xcrun simctl list devices available | awk '/^-- iOS 18/{on=1;next} /^--/{on=0} on && /iPad Pro 13-inch/' | grep -oE '[0-9A-F-]{36}' | head -1)}
[ -n "$SIM" ] || { echo "no 13-inch iPad Pro on iPadOS 18 here: set SIM"; exit 1; }
mkdir -p "$W/shots" "$W/sessions" "$W/driver"
xcrun swiftc -O "$SRC/session-file.swift" -o "$W/session-file"; xcrun swiftc -O "$SRC/upright.swift" -o "$W/upright"
cp -R "$SRC/project.yml" "$SRC/Host" "$SRC/UI" "$W/driver/"
(cd "$W/driver" && xcodegen generate --quiet && xcodebuild build-for-testing -project Driver.xcodeproj -scheme Driver -destination 'generic/platform=iOS Simulator' -derivedDataPath dd ONLY_ACTIVE_ARCH=NO ARCHS=arm64 > build.log 2>&1) || { tail -5 "$W/driver/build.log"; exit 1; }

BOOTED=$(xcrun simctl list devices | grep "$SIM" | grep -c Booted || true)
[ "$BOOTED" = 1 ] || xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" -b > /dev/null
done_with_sim() { xcrun simctl status_bar "$SIM" clear || true; [ "$BOOTED" = 1 ] || xcrun simctl shutdown "$SIM" || true; }   # only a simulator this script booted is shut down
trap done_with_sim EXIT
xcrun simctl status_bar "$SIM" override --time 09:41 --batteryState discharging --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3
xcrun simctl install "$SIM" "$APP"
xcrun simctl launch "$SIM" $B --fresh > /dev/null; sleep 10; xcrun simctl terminate "$SIM" $B      # the app writes its own new session, which every picture starts from
STATE="$(xcrun simctl get_app_container "$SIM" $B data)/Library/Application Support/Fourfold/session.state"
cp "$STATE" "$W/new.state"; "$W/session-file" unpack "$W/new.state" "$W/new.json"; python3 "$SRC/sessions.py" "$W/new.json" "$W/sessions"

for s in "$@"; do
    out="$W/shots/$s-$(date +%m%d-%H%M%S)"; mkdir -p "$out"; xcrun simctl terminate "$SIM" $B 2> /dev/null || true      # a new folder every time: nothing is deleted
    "$W/session-file" pack "$W/new.state" "$W/sessions/$s.json" "$STATE"
    TEST_RUNNER_STEPS="$SRC/steps/$s.txt" TEST_RUNNER_OUT="$out" xcodebuild test-without-building -xctestrun "$W"/driver/dd/Build/Products/Driver_*.xctestrun -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath "$W/driver/run" > "$out/run.log" 2>&1 || tail -4 "$out/run.log"
    grep -H FAIL "$out/log.txt" || echo "$s: every step ran"
    for f in "$out"/*.png; do "$W/upright" "$f" "$f.tmp" > /dev/null && mv "$f.tmp" "$f"; done
    echo "$s: $(ls "$out" | grep -c 'png$') pictures in $out"
done
