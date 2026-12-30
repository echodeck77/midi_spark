#!/bin/bash
# FOURFOLD simulator harness — builds a throwaway host app around the FourfoldAU sources, runs it on an iPad simulator, and prints what the AU sent per MIDI cable.
#   sh Scripts/fourfold-harness/run.sh            # the Fourfold page, ~20 s of emulated host playing, then the console summary + a screenshot
#   sh Scripts/fourfold-harness/run.sh --reel     # the page for 15 s, then the REEL pass browser (screenshot at ~25 s)
#   sh Scripts/fourfold-harness/run.sh --alloc    # the render-thread allocation audit: counts every malloc/free the AU's render block makes over the default doc + every factory preset (32 bars each); exits 1 and lists the call stacks if any
#                                                 #   CONFIG=Release sh Scripts/fourfold-harness/run.sh --alloc     (Debug is the default; Release is what ships, and Debug allocates more — run both)
#   sh Scripts/fourfold-harness/run.sh --seq      # SEQ ferry 1: the scene sequence on the real audio unit with no page (PASS / FAIL lines). SEQ is in no build since 2026-12-24 (OUT GRID §6.4): this run alone compiles it back in
#   sh Scripts/fourfold-harness/run.sh --restore  # SOUND FOLLOWS THE DOCUMENT: a host session restore, host presets, a reset, host parameter writes, both solo words and a locked lane on the real audio unit with NO page (PASS / FAIL lines)
#   sh Scripts/fourfold-harness/run.sh --controller 1190x726 [--menu left|right] [--alone]   # the Controller's window on four real Fourfolds: a picture
#   sh Scripts/fourfold-harness/run.sh --outkeys states1|states2|minis-drums|minis-melodic [--drum] [--light]   # OUT GRID amendment 1: the OUT tab's M and S keys in set states, and their layout at the Minis' sizes: a picture
#   sh Scripts/fourfold-harness/run.sh --instances # FOURFOLD CONTROLLER: which instances are on the list, their saved IDs, old sessions opened and saved again, and the Controller's silent unit (PASS / FAIL lines)
#   sh Scripts/fourfold-harness/run.sh --grids    # FOURFOLD CONTROLLER §4: scenes worked from the Controller against the same touches on the instance's own tab: documents and every MIDI byte (PASS / FAIL lines)
#   sh Scripts/fourfold-harness/run.sh --history  # FOURFOLD CONTROLLER: capture, undo and redo from the Controller against the same on the instance's own page: documents, undo steps and every MIDI byte (PASS / FAIL lines)
#   sh Scripts/fourfold-harness/run.sh --pagechecks     # LOADED LANES PLAY: a loaded session with its window never opened, open, closed or opened mid-run sends the same (PASS / FAIL lines); --docs=N for more random sessions, --from=joins|locks|scenes to begin with a later part
#   sh Scripts/fourfold-harness/run.sh --golden   # the sound oracle: default doc + every factory preset, 32 bars each, a hash of every MIDI byte (diff against golden.txt after an engine change)
#   sh Scripts/fourfold-harness/run.sh --golden --frames 64   # the same documents asked for in buffers of 64 (256, 1024 …): no baseline is kept, compare with another commit's run at the same size
#   sh Scripts/fourfold-harness/run.sh --golden --octaves-keep   # the same with MIDI IN OCTAVES forced to KEEP (the pre-2026-11-01 sound): diff against golden-keep.txt — the proof that KEEP is byte-for-byte what the engine always did
#   MINI=melodic|drums sh Scripts/fourfold-harness/run.sh …   # FOURFOLD MINIS (2026-12-27): the same run through that Mini's build, in its own folder, build/fourfold-harness-mini-melodic or -drums
#   sh Scripts/fourfold-harness/run.sh --mini [--as=melodic|drums]   # what the audio unit lists, opens, refuses, sounds and writes back (Harness/MiniChecks.swift). `--as=`: Fourfold playing each document as that Mini takes it in.
#                                                 #   Run Fourfold's `--as=<mode>` first, then `MINI=<mode> … --mini`: the Mini's notes and saved bytes are compared with it
#   sh Scripts/fourfold-harness/run.sh --mini-presets   # §9.5: which factory presets sound the same as a Mini takes them in as they do in Fourfold with no keys held
#   bash Scripts/fourfold-harness/mini-golden.sh  # test 2: every golden document in each Mini against Fourfold
# The harness compiles Fourfold/Engine + Fourfold/UI + Fourfold/Shared + Fourfold/Controller — the folders the extension does, but for its view controller. Output: build/fourfold-harness/ (gitignored).
set -e
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
CONFIG=${CONFIG:-Debug}
[ -z "$MINI" ] || [ "$MINI" = drums ] || MINI=melodic
OUT="$PWD/build/fourfold-harness${MINI:+-mini-$MINI}"; mkdir -p "$OUT"
AS=$(printf '%s\n' "$@" | sed -n 's/^--as=//p')
rm -f "$OUT/golden.txt" "$OUT/console.log" "$OUT/alloc.txt"   # never diff a stale result against the baseline
SIM=${SIM:-iPad Pro 11-inch}   # SIM="iPad Air 11-inch" … picks another simulator (one another session is not using), as in soak.sh; UDID=… one by its id
UDID=${UDID:-$(xcrun simctl list devices available | grep -m1 "$SIM" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')}
[ -n "$UDID" ] || { echo "no '$SIM' simulator found"; exit 1; }
SEQ=""; [ "$1" = "--seq" ] && SEQ=" FOURFOLD_SEQ"
[ -n "$MINI" ] && SEQ="$SEQ FOURFOLD_MINI_$(echo $MINI | tr a-z A-Z)"
python3 - "$PWD" "$OUT" "$SEQ" <<'PY'
import sys
root, out, seq = sys.argv[1], sys.argv[2], sys.argv[3]
open(out + '/project.yml', 'w').write(f'''name: FFHarness
options:
  bundleIdPrefix: com.example
  deploymentTarget:
    iOS: "16.0"
packages:
  Atomics:
    url: https://github.com/apple/swift-atomics
    from: 1.2.0
settings:
  base:
    SWIFT_VERSION: "5.9"
    TARGETED_DEVICE_FAMILY: "2"
targets:
  FFHarness:
    type: application
    platform: iOS
    sources:
      - path: {root}/Fourfold/Engine
      - path: {root}/Fourfold/UI
      - path: {root}/Fourfold/Shared
      - path: {root}/Fourfold/Controller
      - path: {root}/Scripts/fourfold-harness/Harness
      - path: {root}/Fourfold/AU/FourfoldViewController.swift   # --pagechecks: the extension's own view controller makes the audio unit and its page
      - path: {root}/Fourfold/Tests/SessionLoadSupport.swift    # --pagechecks: the emulated host, the reference engine and the random sessions of the session-load tests
    dependencies:
      - package: Atomics
        product: Atomics
    info:
      path: {out}/Info.plist
      properties:
        UILaunchScreen: {{}}
        "UISupportedInterfaceOrientations~ipad": [UIInterfaceOrientationLandscapeLeft, UIInterfaceOrientationLandscapeRight]
        UISupportedInterfaceOrientations: [UIInterfaceOrientationLandscapeLeft, UIInterfaceOrientationLandscapeRight]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.example.FFHarness
        SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) FOURFOLD{seq}"
''')
PY
# NOBUILD=1: run the app this script built last (several checks on one build, or while the sources are being edited)
if [ -z "$NOBUILD" ]; then
( cd "$OUT" && xcodegen generate >/dev/null && xcodebuild -project FFHarness.xcodeproj -scheme FFHarness -configuration "$CONFIG" -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$OUT/dd-$CONFIG" CODE_SIGNING_ALLOWED=NO build > "$OUT/build.log" 2>&1 ) || { grep "error:" "$OUT/build.log" | head; echo "BUILD FAILED (see $OUT/build.log)"; exit 1; }
fi
xcrun simctl boot "$UDID" 2>/dev/null || true
sleep 4
APP=$(find "$OUT/dd-$CONFIG" -name FFHarness.app -path "*iphonesimulator*" | head -1)
xcrun simctl terminate "$UDID" com.example.FFHarness 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
DOCS=""; [ "$1" = "--mini" ] && DOCS="--mini-docs=$PWD/Scripts/fourfold-harness"
(xcrun simctl launch --console "$UDID" com.example.FFHarness "$@" $DOCS > "$OUT/console.log" 2>&1 &)
if [ "$1" = "--golden" ]; then
  # ENGINE HARDENING 1 (2026-11-21): the chain now ends with the GOLDEN HARDENING group (per-feature +
  # combination documents) and every document also writes an EVENT-LIST golden (one text file per document,
  # readable as music) into the app container; they are copied out below. --capture adopts the run as the
  # checked-in baseline (golden.txt + golden-events/, or golden-keep.txt under --octaves-keep).
  for i in $(seq 1 2400); do grep -aq "GOLDEN HARDENING ALL" "$OUT/console.log" && break; sleep 1; done
  grep -a "^GOLDEN" "$OUT/console.log" | tee "$OUT/golden.txt"
  CONTAINER=$(xcrun simctl get_app_container "$UDID" com.example.FFHarness data 2>/dev/null || true)
  rm -rf "$OUT/golden-events"
  if [ -n "$CONTAINER" ] && [ -d "$CONTAINER/Documents/golden-events" ]; then
    cp -R "$CONTAINER/Documents/golden-events" "$OUT/golden-events"
    echo "event lists: $OUT/golden-events ($(ls "$OUT/golden-events" | wc -l | tr -d ' ') files)"
  fi
  if printf '%s\n' "$@" | grep -q -- '^--capture$'; then
    if printf '%s\n' "$@" | grep -q -- '^--octaves-keep$'; then
      cp "$OUT/golden.txt" Scripts/fourfold-harness/golden-keep.txt && echo "CAPTURED golden-keep.txt"
    else
      cp "$OUT/golden.txt" Scripts/fourfold-harness/golden.txt
      rm -rf Scripts/fourfold-harness/golden-events
      [ -d "$OUT/golden-events" ] && cp -R "$OUT/golden-events" Scripts/fourfold-harness/golden-events
      echo "CAPTURED golden.txt + golden-events/"
    fi
  else
    echo "(compare: diff Scripts/fourfold-harness/golden.txt $OUT/golden.txt — golden-keep.txt after --octaves-keep; diff -r Scripts/fourfold-harness/golden-events $OUT/golden-events for the event lists)"
  fi
  exit 0
fi
if [ "$1" = "--seq" ]; then
  # SEQ ferry 1 (2026-12-18): the scene sequence against the REAL audio unit with NO page — play from stopped, seek, loop, box starts, priority, pauses (Harness/SeqChecks.swift)
  for i in $(seq 1 600); do grep -aqE "^SEQ CHECKS|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "Fatal error" "$OUT/console.log" || true
  grep -a "^SEQ" "$OUT/console.log" | tee "$OUT/seq.txt"
  grep -aq "^SEQ CHECKS: PASS" "$OUT/seq.txt" && exit 0 || { echo "SEQ CHECKS: FAIL (or did not finish)"; exit 1; }
fi
if [ "$1" = "--controller" ]; then
  # FOURFOLD CONTROLLER (2026-12-24): the Controller's window on four real Fourfolds (Harness/ControllerStage.swift). A picture: build/fourfold-harness/controller.png
  for i in $(seq 1 60); do grep -aq "^CONTROLLER on stage" "$OUT/console.log" && break; sleep 1; done; sleep 2
  xcrun simctl io "$UDID" screenshot "$OUT/controller.png" >/dev/null 2>&1; grep -a "^CONTROLLER\|Fatal error" "$OUT/console.log"; exit 0
fi
if [ "$1" = "--strips" ]; then
  # LANE STRIP TIDY (2026-12-27): the lane strip in set states (Harness/StripStage.swift): --strips m8|m12|m16|drum|x [--light]. A picture: build/fourfold-harness/strips-<page>[-light].png
  for i in $(seq 1 60); do grep -aq "^STRIPS on stage" "$OUT/console.log" && break; sleep 1; done; sleep 2
  NAME="strips-${2:-m8}"; case " $* " in *" --light "*) NAME="$NAME-light";; esac
  # the stage writes its own picture at the screen's own pixels and says where; the simulator's screenshot (1.39 px a point for this landscape app on an upright iPad) is the fallback
  rm -f "$OUT/$NAME.png"
  if [ "$2" != "cost" ]; then
    for i in $(seq 1 20); do grep -aq "^STRIPS png:" "$OUT/console.log" && break; sleep 1; done
    PNG=$(grep -a "^STRIPS png: /" "$OUT/console.log" | tail -1 | sed 's/^STRIPS png: //')
    [ -n "$PNG" ] && [ -f "$PNG" ] && cp "$PNG" "$OUT/$NAME.png"
  fi
  [ -f "$OUT/$NAME.png" ] || { xcrun simctl io "$UDID" screenshot "$OUT/$NAME.png" >/dev/null 2>&1; echo "STRIPS: the simulator's own screenshot (the stage wrote none)"; }
  # `--strips cost --strip-probe` (test 7): the mean time of a strip's draw over 20 s goes to the console
  if [ "$2" = "cost" ]; then for i in $(seq 1 60); do grep -aq "^STRIPS cost" "$OUT/console.log" && break; sleep 1; done; fi
  grep -a "^STRIPS\|Fatal error" "$OUT/console.log"; exit 0
fi
if [ "$1" = "--outkeys" ]; then
  # OUT GRID amendment 1 (2026-12-30): the OUT tab's keys layout in set states (Harness/OutStage.swift): --outkeys states1|states2|minis-drums|minis-melodic [--drum] [--light]. A picture: build/fourfold-harness/outkeys-<page>[-drum][-light].png
  for i in $(seq 1 60); do grep -aq "^OUTKEYS on stage" "$OUT/console.log" && break; sleep 1; done
  NAME="outkeys-${2:-states1}"; case " $* " in *" --drum "*) NAME="$NAME-drum";; esac; case " $* " in *" --light "*) NAME="$NAME-light";; esac
  rm -f "$OUT/$NAME.png"
  for i in $(seq 1 20); do grep -aq "^OUTKEYS png:" "$OUT/console.log" && break; sleep 1; done
  PNG=$(grep -a "^OUTKEYS png: /" "$OUT/console.log" | tail -1 | sed 's/^OUTKEYS png: //')
  [ -n "$PNG" ] && [ -f "$PNG" ] && cp "$PNG" "$OUT/$NAME.png"
  [ -f "$OUT/$NAME.png" ] || echo "OUTKEYS: the stage wrote no picture"
  # `--outkeys cost` (test 16): the mean time of the moving layer's draw, in the layout there was and in the keys' layout, over 20 s
  if [ "$2" = "cost" ]; then for i in $(seq 1 60); do grep -aq "^OUTKEYS cost done" "$OUT/console.log" && break; sleep 1; done; fi
  grep -a "^OUTKEYS\|Fatal error" "$OUT/console.log"; exit 0
fi
if [ "$1" = "--instances" ]; then
  # FOURFOLD CONTROLLER (2026-12-24): the list of live instances, the ID a host saves beside the session, and the Controller's silent unit, on the REAL audio units (Harness/InstanceChecks.swift)
  for i in $(seq 1 300); do grep -aqE "^INSTANCE CHECKS|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "Fatal error" "$OUT/console.log" || true
  grep -a "^INSTANCE" "$OUT/console.log" | tee "$OUT/instances.txt"
  grep -aq "^INSTANCE CHECKS: PASS" "$OUT/instances.txt" && exit 0 || { echo "INSTANCE CHECKS: FAIL (or did not finish)"; exit 1; }
fi
if [ "$1" = "--grids" ]; then
  # FOURFOLD CONTROLLER (2026-12-24) §4: an instance worked from the Controller against one worked by its own tab's calls, byte for byte (Harness/GridChecks.swift)
  for i in $(seq 1 600); do grep -aqE "^GRID CHECKS|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "Fatal error" "$OUT/console.log" || true
  grep -a "^GRID" "$OUT/console.log" | tee "$OUT/grids.txt"
  grep -aq "^GRID CHECKS: PASS" "$OUT/grids.txt" && exit 0 || { echo "GRID CHECKS: FAIL (or did not finish)"; exit 1; }
fi
if [ "$1" = "--history" ]; then
  # FOURFOLD CONTROLLER (2026-12-26): capture, undo and redo asked of an instance whose page may be shown nowhere, against the page's own buttons (Harness/HistoryChecks.swift)
  for i in $(seq 1 1800); do grep -aqE "^HISTORY CHECKS|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "Fatal error" "$OUT/console.log" || true
  grep -a "^HISTORY" "$OUT/console.log" | tee "$OUT/history.txt"
  grep -aq "^HISTORY CHECKS: PASS" "$OUT/history.txt" && exit 0 || { echo "HISTORY CHECKS: FAIL (or did not finish)"; exit 1; }
fi
if [ "$1" = "--pagechecks" ]; then
  # LOADED LANES PLAY (2026-12-24): the real page round the real audio unit, its window open, closed or never made (Harness/PageChecks.swift)
  for i in $(seq 1 900); do grep -aqE "^PAGE CHECKS|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "Fatal error" "$OUT/console.log" || true
  grep -a "^PAGE" "$OUT/console.log" | tee "$OUT/page.txt"
  grep -aq "^PAGE CHECKS: PASS" "$OUT/page.txt" && exit 0 || { echo "PAGE CHECKS: FAIL (or did not finish)"; exit 1; }
fi
if [ "$1" = "--restore" ]; then
  # SOUND FOLLOWS THE DOCUMENT (2026-12-19): what the REAL audio unit sounds when the document arrives with no page to compose it (Harness/RestoreChecks.swift)
  for i in $(seq 1 300); do grep -aqE "^RESTORE CHECKS|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "Fatal error" "$OUT/console.log" || true
  grep -a "^RESTORE" "$OUT/console.log" | tee "$OUT/restore.txt"
  grep -aq "^RESTORE CHECKS: PASS" "$OUT/restore.txt" && exit 0 || { echo "RESTORE CHECKS: FAIL (or did not finish)"; exit 1; }
fi
if [ "$1" = "--mini" ]; then
  # FOURFOLD MINIS §12 tests 2, 3, 4, 6 and 14 on the REAL audio unit with no page (Harness/MiniChecks.swift)
  R="$OUT/mini${AS:+-as-$AS}.txt"; rm -f "$R"
  for i in $(seq 1 3000); do grep -aqE "^MINI CHECKS|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "Fatal error" "$OUT/console.log" || true
  grep -a "^MINI" "$OUT/console.log" | tee "$R"
  grep -aq "^MINI CHECKS: PASS" "$R" || { echo "MINI CHECKS: FAIL (or did not finish)"; exit 1; }
  if [ -n "$MINI" ]; then
    F="$PWD/build/fourfold-harness/mini-as-$MINI.txt"
    [ -f "$F" ] || { echo "nothing to compare with: run  sh Scripts/fourfold-harness/run.sh --mini --as=$MINI  first"; exit 1; }
    grep "^MINI DOC" "$F" > "$OUT/mini-docs-fourfold.txt"; grep "^MINI DOC" "$R" > "$OUT/mini-docs-mini.txt"
    if [ -s "$OUT/mini-docs-mini.txt" ] && diff "$OUT/mini-docs-fourfold.txt" "$OUT/mini-docs-mini.txt" > "$OUT/mini.diff"; then echo "SAME IN BOTH PRODUCTS: $(grep -c . "$OUT/mini-docs-mini.txt") documents, notes and saved bytes"
    else echo "THE TWO PRODUCTS DIFFER: see $OUT/mini.diff"; exit 1; fi
  fi
  exit 0
fi
if [ "$1" = "--mini-presets" ]; then
  for i in $(seq 1 2700); do grep -aqE "^MINI PRESETS DONE|Fatal error" "$OUT/console.log" && break; sleep 1; done
  grep -a "^MINI PRESET\|Fatal error" "$OUT/console.log" | tee "$OUT/mini-presets.txt"; grep -aq "^MINI PRESETS DONE" "$OUT/mini-presets.txt" || { echo "MINI PRESETS: did not finish"; exit 1; }
  exit 0
fi
if [ "$1" = "--alloc" ]; then
  for i in $(seq 1 900); do grep -aqE "ALLOC (ALL|UNAVAILABLE)" "$OUT/console.log" && break; sleep 1; done
  grep -a "^ALLOC" "$OUT/console.log" | xcrun swift-demangle --simplified | tee "$OUT/alloc.txt"
  grep -aq "ALLOC ALL: .* allocations=0 .*documentsNotPlayed=0" "$OUT/alloc.txt" && echo "ALLOC AUDIT: PASS ($CONFIG)" || { echo "ALLOC AUDIT: FAIL ($CONFIG)"; exit 1; }
  exit 0
fi
if [ "$1" = "--reel" ]; then sleep 26; else sleep 20; fi
xcrun simctl io "$UDID" screenshot "$OUT/shot.png" >/dev/null 2>&1
xcrun simctl terminate "$UDID" com.example.FFHarness 2>/dev/null || true
echo "---- last host line (notes the AU sent per cable [All, A, B, C, D]) ----"
grep "^HOST beat" "$OUT/console.log" | tail -1
echo "screenshot: $OUT/shot.png"
