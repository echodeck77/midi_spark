//  StripOutputTests.swift — STRIP OUTPUT (Paul 2026-12-09): a DRUM lane's strip shows what the DRUM and KIT parts SENT, each strike filed
//  under its hit (`laneStripDrumOutput`). The step map here is the plain grid: step = round(beat ÷ 0.25) mod 8 (1/16 steps, 8 per pass).

import XCTest

final class StripOutputTests: XCTestCase {
    private let sub = 0.25, n = 8
    private var pass: Double { Double(n) * sub }
    private func stepOf(_ b: Double) -> Int { ((Int((b / sub).rounded()) % n) + n) % n }
    private func note(_ on: Double, _ pitch: UInt8, len: Double = 0.1, outs: UInt8 = 1, lag: Double = 0, kit: Bool = false) -> NoteRollNote {
        NoteRollNote(onBeat: on, endBeat: on + len, pitch: pitch, velocity: 100, outs: outs, rank: 1, secondDrum: kit, hitLag: lag)
    }
    private func run(drum: [NoteRollNote], kit: [NoteRollNote], now: Double, hits: [Int] = [0, 3, 6]) -> LaneStripDrumOutput {
        laneStripDrumOutput(drumHeld: drum, kitHeld: kit, n: n, now: now, passBeats: pass, stepOf: stepOf, hitSteps: hits)
    }

    // the four cases: drum only, kit only (SWAP), both (LAYER), kit on a miss — and nothing where nothing was sent
    func testDrumKitBothAndKitOnAMiss() {
        let o = run(drum: [note(0, 36), note(1.5, 36)], kit: [note(0.75, 38, kit: true), note(1.5, 38, kit: true), note(0.25, 42, kit: true)], now: 1.95)
        XCTAssertEqual(o.drumPitch, [36, nil, nil, nil, nil, nil, 36, nil], "DRUM at steps 0 and 6")
        XCTAssertEqual(o.kitPitch, [nil, 42, nil, 38, nil, nil, 38, nil], "KIT on hit 3 (SWAP), hit 6 (LAYER) and rest 1 (a miss)")
        XCTAssertNil(o.drumPitch[3], "a SWAP hit has no DRUM mark — nothing of the drum was sent there")
    }

    // a note routed nowhere was not sent: no mark
    func testARoutedNowhereNoteIsNotShown() {
        let o = run(drum: [note(0, 36, outs: 0)], kit: [], now: 0.5)
        XCTAssertNil(o.drumPitch[0])
    }

    // CHANCE / VARIATION: a dropped hit has no record ⇒ the selected cell stays unmarked
    func testADroppedHitLeavesItsCellUnmarked() {
        let o = run(drum: [note(0, 36)], kit: [], now: 1.9)   // hits 3 and 6 were dropped
        XCTAssertEqual(o.drumPitch.compactMap { $0 }.count, 1)
    }

    // a ratchet's strikes are filed under their hit, even when they spill into the next steps; a chord at the hit's own time is not a repeat
    func testRatchetSpillStaysOnItsHit() {
        let hit = 0.75   // step 3
        let strikes = [note(hit, 36), note(hit + 0.25, 36, lag: 0.25), note(hit + 0.5, 36, lag: 0.5)]   // RATCH LENGTH 3: steps 3, 4, 5
        let o = run(drum: strikes + [note(hit, 49)], kit: [], now: hit + 0.55)
        XCTAssertEqual(o.drumPitch[3], 36, "the hit's own strike names the pitch (the chord's 49 shares its time — either is the hit's)")
        XCTAssertNil(o.drumPitch[4]); XCTAssertNil(o.drumPitch[5])
        XCTAssertEqual(o.drumRepeats[3], 2, "two extra strikes; the chord note is not one")
        XCTAssertTrue(o.drumSounding[3], "the spilled strike sounding now flashes its hit's cell")
    }

    // the trail: a step keeps the last pass's mark until the playhead plays it again; the newest hit wins; older than a pass is gone
    func testTrailAndNewestPassWins() {
        let o1 = run(drum: [note(0, 36), note(0.75, 37)], kit: [], now: 1.9)
        XCTAssertEqual(o1.drumPitch[3], 37, "step 3 kept from this pass")
        let o2 = run(drum: [note(0.75, 37), note(0.75 + pass, 40)], kit: [], now: 0.8 + pass)
        XCTAssertEqual(o2.drumPitch[3], 40, "the newer pass's strike replaces it")
        let o3 = run(drum: [note(0, 36)], kit: [], now: 0.1 + pass)
        XCTAssertNil(o3.drumPitch[0], "a strike more than a pass old is gone (step 0 is about to play again)")
    }

    // sounding is transitory: only while the note sounds
    func testSoundingOnlyWhileTheNoteSounds() {
        let k = [note(0.25, 42, len: 0.1, kit: true)]
        XCTAssertTrue(run(drum: [], kit: k, now: 0.3).kitSounding[1])
        let later = run(drum: [], kit: k, now: 0.6)
        XCTAssertFalse(later.kitSounding[1]); XCTAssertEqual(later.kitPitch[1], 42, "…the mark stays for the rest of the pass")
    }

    // the DRUM part snaps to the nearest pattern hit (OFFSET moves a hit off its line); the KIT keeps its own step
    func testDrumSnapsToItsHitKitKeepsItsStep() {
        let o = run(drum: [note(0.75 + 0.15, 36)], kit: [note(0.25, 42, kit: true)], now: 1.0)   // 0.6 of a step late: rounds to step 4, a rest
        XCTAssertEqual(o.drumPitch[3], 36); XCTAssertNil(o.drumPitch[4])
        XCTAssertEqual(o.kitPitch[1], 42, "the kit on rest 1 stays there (it is not snapped to hit 0)")
    }
}
