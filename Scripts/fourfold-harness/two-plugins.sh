#!/bin/bash
# FOURFOLD CONTROLLER (ferry 2026-12-24, §6) — the REAL extension under a real host in a simulator: both plug-ins listed, two Fourfolds and a Controller in one process, a third added and taken away, the session saved, everything killed and the
# session opened again with no window opened, and a second host beside the first. The host is two-plugins/Host.swift; AUM on the iPad decides (Docs/euclideous-device-verification-debt.md).
#   SIM=<a simulator's id or name> sh Scripts/fourfold-harness/two-plugins.sh       default: iPad (A16)        NOBUILD=1: use what is built already
# Prints the TWO lines and exits 1 on any failure. A picture of both windows: build/two-plugins/windows.png. It takes the simulator's Fourfold away again at the end.
set -e
cd "$(dirname "$0")/../.."
sh Scripts/controller-switch.sh | grep -q "is ON" || { echo "Fourfold Controller is out of the extension: sh Scripts/controller-switch.sh on, and off again afterwards"; exit 1; }
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
OUT="$PWD/build/two-plugins"; mkdir -p "$OUT"
UDID=$(xcrun simctl list devices available | grep -m1 -F "${SIM:-iPad (A16)}" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$UDID" ] || { echo "no simulator matches '${SIM:-iPad (A16)}'"; exit 1; }
if [ -z "$NOBUILD" ]; then
  xcodebuild -project MidiSpark.xcodeproj -scheme Fourfold -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$OUT/app" CODE_SIGNING_ALLOWED=NO ARCHS=$(uname -m) build > "$OUT/build-app.log" 2>&1 \
    || { grep "error:" "$OUT/build-app.log" | head; echo "BUILD FAILED (see $OUT/build-app.log)"; exit 1; }
  host_target() { printf '  %s:\n    type: application\n    platform: iOS\n    sources: [%s/Scripts/fourfold-harness/two-plugins]\n    info: { path: %s/%s.plist, properties: { UILaunchScreen: {} } }\n    settings: { base: { PRODUCT_BUNDLE_IDENTIFIER: com.example.%s } }\n' "$1" "$PWD" "$OUT" "$1" "$1"; }
  { printf 'name: TwoPlugins\noptions: { bundleIdPrefix: com.example, deploymentTarget: { iOS: "16.0" } }\nsettings: { base: { SWIFT_VERSION: "5.9", TARGETED_DEVICE_FAMILY: "2" } }\ntargets:\n'; host_target TwoPlugins; host_target TwoPluginsB; } > "$OUT/project.yml"
  ( cd "$OUT" && xcodegen generate > /dev/null )
  for s in TwoPlugins TwoPluginsB; do
    xcodebuild -project "$OUT/TwoPlugins.xcodeproj" -scheme $s -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$OUT/host" CODE_SIGNING_ALLOWED=NO ARCHS=$(uname -m) build > "$OUT/build-$s.log" 2>&1 \
      || { grep "error:" "$OUT/build-$s.log" | head; echo "BUILD FAILED (see $OUT/build-$s.log)"; exit 1; }
  done
fi
WAS_BOOTED=$(xcrun simctl list devices booted | grep -c "$UDID" || true)
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcrun simctl uninstall "$UDID" com.paulbarrett.Fourfold 2>/dev/null || true
xcrun simctl install "$UDID" "$OUT/app/Build/Products/Debug-iphonesimulator/Fourfold.app"
for h in TwoPlugins TwoPluginsB; do
  xcrun simctl uninstall "$UDID" com.example.$h 2>/dev/null || true
  xcrun simctl install "$UDID" "$OUT/host/Build/Products/Debug-iphonesimulator/$h.app"
done
FAILED=0
extension_pids() { pgrep -f "$UDID.*FourfoldAU.appex" | sort -n | tr '\n' ' ' || true; }
run_host() {   # <host> <argument> <log name> <what to call it>: launch it and wait for its last line
  : > "$OUT/$3.log"
  (xcrun simctl launch --console "$UDID" com.example.$1 $2 > "$OUT/$3.log" 2>&1 &)
  for i in $(seq 1 120); do grep -aq "TWO DONE" "$OUT/$3.log" && break; sleep 1; done
  grep -a "^TWO" "$OUT/$3.log" | grep -av "TWO DONE" | sed "s/^TWO/TWO [$4]/" || true
  grep -aq "TWO PASS" "$OUT/$3.log" || { echo "TWO FAIL [$4] (see $OUT/$3.log)"; FAILED=1; }
}
run_host TwoPlugins --first first "a new session"
xcrun simctl terminate "$UDID" com.example.TwoPlugins 2>/dev/null || true      # the host killed, and its plug-ins' process with it
for p in $(extension_pids); do kill -9 "$p" 2>/dev/null || true; done
sleep 2
run_host TwoPlugins --again again "opened again"
xcrun simctl io "$UDID" screenshot "$OUT/windows.png" > /dev/null 2>&1 || true
ONE=$(extension_pids)
run_host TwoPluginsB --first second "a second host, the first still open"
BOTH=$(extension_pids)
if [ "$(echo $BOTH | wc -w)" -gt "$(echo $ONE | wc -w)" ]; then echo "TWO ok   the second host's plug-ins have a process of their own (${ONE}then ${BOTH})"; else echo "TWO FAIL one process for two hosts (${ONE}then ${BOTH})"; FAILED=1; fi
for h in TwoPlugins TwoPluginsB; do
  xcrun simctl terminate "$UDID" com.example.$h 2>/dev/null || true
  xcrun simctl uninstall "$UDID" com.example.$h 2>/dev/null || true
done
xcrun simctl uninstall "$UDID" com.paulbarrett.Fourfold 2>/dev/null || true
[ "$WAS_BOOTED" = "0" ] && xcrun simctl shutdown "$UDID" 2>/dev/null || true
[ "$FAILED" = "0" ] && echo "TWO PLUG-INS: PASS" || { echo "TWO PLUG-INS: FAIL"; exit 1; }
