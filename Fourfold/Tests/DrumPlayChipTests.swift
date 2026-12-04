//  DrumPlayChipTests.swift — DRUM PITCH READOUTS (2026-12-04), slice 1: the play-button drum chip's pure helpers
//  (`euclideousDrumPlayPitch` — the live emitted pitch; `euclideousDrumPlayChipFill` — the travel-coloured fill). The render
//  branch, the pulse join and the legibility at the dim floor are device-owed (no simulator-free reach for the Canvas chip).

import XCTest

final class DrumPlayChipTests: XCTestCase {

    private func note(_ onBeat: Double, pitch: UInt8, outs: UInt8 = 1, secondDrum: Bool = false) -> NoteRollNote {
        NoteRollNote(onBeat: onBeat, endBeat: nil, pitch: pitch, velocity: 100, outs: outs, rank: 0, secondDrum: secondDrum)
    }

    // The newest note-on that has HAPPENED (onBeat ≤ now) on this drum wins.
    func testNewestHappenedWins() {
        let held = [note(0, pitch: 36), note(1, pitch: 38), note(2, pitch: 42)]
        XCTAssertEqual(euclideousDrumPlayPitch(held: held, secondDrum: false, now: 1.5), 38, "the newest that has sounded, not a future one")
        XCTAssertEqual(euclideousDrumPlayPitch(held: held, secondDrum: false, now: 5), 42)
    }

    // A silent (VARIATION-dropped) hit — outs == 0 — is never shown.
    func testSilentHitSkipped() {
        let held = [note(0, pitch: 36), note(1, pitch: 60, outs: 0)]
        XCTAssertEqual(euclideousDrumPlayPitch(held: held, secondDrum: false, now: 2), 36, "the outs==0 hit at beat 1 is skipped; the beat-0 hit shows")
    }

    // The second-drum filter: a DRUM-part query ignores SWAP-part notes and vice versa.
    func testSecondDrumFilter() {
        let held = [note(0, pitch: 36, secondDrum: false), note(1, pitch: 46, secondDrum: true)]
        XCTAssertEqual(euclideousDrumPlayPitch(held: held, secondDrum: false, now: 5), 36, "main drum reads its own part only")
        XCTAssertEqual(euclideousDrumPlayPitch(held: held, secondDrum: true, now: 5), 46, "second drum reads the SWAP part only")
    }

    // Nothing sounded yet ⇒ nil ⇒ the word DRUM / SWAP / LAYER.
    func testNothingSounded() {
        XCTAssertNil(euclideousDrumPlayPitch(held: [], secondDrum: false, now: 1))
        XCTAssertNil(euclideousDrumPlayPitch(held: [note(5, pitch: 36)], secondDrum: false, now: 1), "a future-only strike hasn't happened yet")
    }

    // The fill brightens with f but never drops below the dark floor (t 0.55) — the pitch ink must stay legible at idle.
    func testFillBrightensFromFloor() {
        let idle = euclideousDrumPlayChipFill(lane: 0, f: 0)
        let full = euclideousDrumPlayChipFill(lane: 0, f: 1)
        let token = euclideousLaneTokens[0]
        // f=1 reaches toward the lane token (redder/brighter); f=0 sits near the dark rest fill but already lifted 55 %.
        XCTAssertGreaterThan(full.r, idle.r, "a fresh strike is brighter than idle")
        XCTAssertLessThanOrEqual(full.r, token.r + 1, "f=1 never exceeds the lane token")
        // floor: idle is not the bare rest fill — it is lifted 55 % toward the token.
        XCTAssertGreaterThan(idle.r, 0x25, "the floor lifts the rest fill #25 toward the token so ink reads")
    }

    // Lane index wraps into the four tokens (and a negative-safe modulo).
    func testLaneWrap() {
        XCTAssertEqual(euclideousDrumPlayChipFill(lane: 4, f: 0.5), euclideousDrumPlayChipFill(lane: 0, f: 0.5))
        XCTAssertEqual(euclideousDrumPlayChipFill(lane: 7, f: 0.5), euclideousDrumPlayChipFill(lane: 3, f: 0.5))
    }
}
