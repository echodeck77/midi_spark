//  StripOutputTests.swift — STRIP OUTPUT (Paul 2026-12-09; adversarial review 2026-12-10): a DRUM lane's strip shows what the DRUM and KIT parts SENT, each
//  strike filed under its hit (`laneStripDrumOutput`), in the cell its hit started in (`laneStripHitCell`). Here: 1/16 steps, 8 per pass, a forward sweep.
//  The end-to-end check over the real feed is `NoteRollRankTests.testTheStripCountsARealRatchetAtAnyTempoAndSwing`.

import XCTest

final class StripOutputTests: XCTestCase {
    private let sub = 0.25, n = 8
    private var pass: Double { Double(n) * sub }
    private func cellOf(_ b: Double) -> Int { laneStripHitCell(raw: (b / sub).truncatingRemainder(dividingBy: Double(n)), n: n, dir: .fwd) }
    private func note(_ on: Double, _ pitch: UInt8, len: Double = 0.1, outs: UInt8 = 1, lag: Double = 0, kit: Bool = false) -> NoteRollNote {
        NoteRollNote(onBeat: on, endBeat: on + len, pitch: pitch, velocity: 100, outs: outs, rank: 1, secondDrum: kit, hitLag: lag)
    }
    private func run(drum: [NoteRollNote], kit: [NoteRollNote], now: Double) -> LaneStripDrumOutput {
        laneStripDrumOutput(drumHeld: drum, kitHeld: kit, n: n, now: now, passBeats: pass, stepBeats: sub, cellOf: cellOf)
    }

    // the four cases: drum only, kit only (SWAP), both (LAYER), kit on a miss — and nothing where nothing was sent
    func testDrumKitBothAndKitOnAMiss() {
        let o = run(drum: [note(0, 36), note(1.5, 36)], kit: [note(0.75, 38, kit: true), note(1.5, 38, kit: true), note(0.25, 42, kit: true)], now: 1.95)
        XCTAssertEqual(o.drumPitch, [36, nil, nil, nil, nil, nil, 36, nil], "DRUM at steps 0 and 6")
        XCTAssertEqual(o.kitPitch, [nil, 42, nil, 38, nil, nil, 38, nil], "KIT on hit 3 (SWAP), hit 6 (LAYER) and rest 1 (a miss)")
    }

    func testARoutedNowhereNoteIsNotShown() {
        XCTAssertNil(run(drum: [note(0, 36, outs: 0)], kit: [], now: 0.5).drumPitch[0])
    }

    func testADroppedHitLeavesItsCellUnmarked() {
        XCTAssertEqual(run(drum: [note(0, 36)], kit: [], now: 1.9).drumPitch.compactMap { $0 }.count, 1)
    }

    // a ratchet's strikes are filed under their hit, even when they spill into the next steps; a chord at the hit's own onset is not a repeat
    func testRatchetSpillStaysOnItsHit() {
        let hit = 0.75   // step 3
        let o = run(drum: [note(hit, 36), note(hit, 49), note(hit + 0.25, 36, lag: 0.25), note(hit + 0.5, 36, lag: 0.5)], kit: [], now: hit + 0.55)
        XCTAssertEqual(o.drumPitch[3], 36); XCTAssertNil(o.drumPitch[4]); XCTAssertNil(o.drumPitch[5])
        XCTAssertEqual(o.drumRepeats[3], 2, "two extra strikes; the chord note is not one")
        XCTAssertTrue(o.drumSounding[3], "the spilled strike sounding now flashes its hit's cell")
    }

    // review finding 1: the feed's onsets are sample-truncated (and swing-warped), so one hit's strikes agree only roughly — still one hit
    func testJitteredHitBeatsAreStillOneHit() {
        let hit = 0.75
        let strikes = [note(hit - 4e-5, 36), note(hit + 0.25 + 3e-5, 36, lag: 0.25), note(hit + 0.5 - 2e-5, 36, lag: 0.5 - 0.03)]   // the last as if swing moved it
        for order in [strikes, strikes.reversed()] {
            let o = run(drum: Array(order), kit: [], now: hit + 0.6)
            XCTAssertEqual(o.drumRepeats[3], 2); XCTAssertEqual(o.drumPitch[3], 36)
        }
    }

    // review finding 2: a FEEL / NUDGE-shifted hit — its own strike's lag is the shift (immediate or deferred), so every strike points at one hit; the own
    // strike is the earliest onset, never counted as a repeat
    func testAShiftedHitIsOneHitWithNoPhantomRepeat() {
        let hit = 0.75, shift = 0.04
        let o = run(drum: [note(hit + shift, 36, lag: shift)], kit: [note(hit + shift, 38, lag: shift, kit: true), note(hit + shift + 0.25, 38, lag: shift + 0.25, kit: true)], now: hit + 0.35)
        XCTAssertEqual(o.drumRepeats[3], 0, "no phantom repeat from the shift"); XCTAssertEqual(o.drumPitch[3], 36)
        XCTAssertEqual(o.kitRepeats[3], 1); XCTAssertEqual(o.kitPitch[3], 38)
    }

    // review finding 3: an OFFSET / TILT-delayed hit (0.6 of a step) keeps DRUM and KIT on its own cell; a FILL drum on a rest stays on the rest
    func testADelayedHitStaysInItsCellForBothParts() {
        let hit = 0.75 + 0.6 * sub
        let o = run(drum: [note(hit, 36), note(0.25, 37)], kit: [note(hit, 38, kit: true)], now: 1.3)
        XCTAssertEqual(o.drumPitch[3], 36); XCTAssertEqual(o.kitPitch[3], 38, "LAYER stays together")
        XCTAssertNil(o.kitPitch[4], "…not split onto the next rest")
        XCTAssertEqual(o.drumPitch[1], 37, "a drum on a rest (FILL) is drawn on that rest, not snapped onto a hit")
    }

    // review finding 5: the trail — a mark holds a step past the pass (no blink) until the next pass's strike replaces it; then it is gone
    func testTrailHoldsUntilReplaced() {
        XCTAssertEqual(run(drum: [note(0.75, 37)], kit: [], now: 0.75 + pass + 0.1).drumPitch[3], 37, "held while the next pass's strike is due")
        XCTAssertEqual(run(drum: [note(0.75, 37), note(0.75 + pass, 40)], kit: [], now: 0.8 + pass).drumPitch[3], 40, "replaced")
        XCTAssertNil(run(drum: [note(0.75, 37)], kit: [], now: 0.75 + pass + sub + 0.01).drumPitch[3], "gone once that strike never came (CHANCE dropped it)")
    }

    func testSoundingOnlyWhileTheNoteSounds() {
        let k = [note(0.25, 42, len: 0.1, kit: true)]
        XCTAssertTrue(run(drum: [], kit: k, now: 0.3).kitSounding[1])
        let later = run(drum: [], kit: k, now: 0.6)
        XCTAssertFalse(later.kitSounding[1]); XCTAssertEqual(later.kitPitch[1], 42)
    }

    // the cell rule follows the sweep: BKW mirrors the box; PING-PONG's return leg mirrors it; the slack absorbs a sample-early onset
    func testHitCellFollowsTheSweep() {
        XCTAssertEqual(laneStripHitCell(raw: 2.6, n: 8, dir: .fwd), 2)
        XCTAssertEqual(laneStripHitCell(raw: 2.9999, n: 8, dir: .fwd), 3, "a sample early is still its own cell")
        XCTAssertEqual(laneStripHitCell(raw: 2.6, n: 8, dir: .bkw), 5)
        XCTAssertEqual(laneStripHitCell(raw: 9.3, n: 8, dir: .pingpong), 6, "the return leg's second tick is box 6")
        XCTAssertEqual(laneStripHitCell(raw: 15.999, n: 8, dir: .pingpong), 0, "a sample before the wrap is the next lap's first tick (box 0)")
    }
}
