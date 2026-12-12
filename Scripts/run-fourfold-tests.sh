#!/bin/sh
# Fourfold's own off-device tests: the FourfoldTests target (macOS, host-less) compiles Fourfold's engine COPY (Fourfold/Engine) and Fourfold/Tests — nothing from 8x8 State's AUExtension/ or Tests/.
# Membership is by FILE, so there is no classifier and no list to rot. Pass xcodebuild args to narrow it, e.g.:   sh Scripts/run-fourfold-tests.sh -only-testing:FourfoldTests/RouterTests
# The sound oracle for engine changes is separate (it needs the simulator): sh Scripts/fourfold-harness/run.sh --golden   and   diff Scripts/fourfold-harness/golden.txt build/fourfold-harness/golden.txt
# FASTER TESTS (2026-12-12): the target compiles at -O (project.yml) and classes run on parallel workers — the full suite ≈5 min on the iMac
# (was ≈2 h serial at -Onone). XCTest splits work by CLASS, so the wall time is bounded by the slowest class (PortsStressTests ≈4.7 min).
# Pass `-parallel-testing-enabled NO` to force a serial run (one readable log); passing either parallel flag replaces both defaults (xcodebuild rejects a repeat).
set -e
cd "$(dirname "$0")/.."
PAR="-parallel-testing-enabled YES -parallel-testing-worker-count 6"
for a in "$@"; do case "$a" in -parallel-testing-enabled|-parallel-testing-worker-count) PAR="" ;; esac; done
# shellcheck disable=SC2086
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild test \
    -project MidiSpark.xcodeproj -scheme FourfoldTests \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/FourfoldDD \
    $PAR "$@"
