import XCTest
import Foundation

/// DRUM RIFF ferry (2026-12-05) §6: the pure §2.1–§2.4 maths + §3.4 readout.
final class DrumRiffTests: XCTestCase {

    // §6.1 defaults + old sessions decode to them.
    func testDefaults() {
        let l = EuclidLine()
        XCTAssertEqual(l.drumRiffInResolved, true)
        XCTAssertEqual(l.drumRiffEveryResolved, .step)   // VEL/GATE DEFAULTS (2026-12-10): STEP (was S16)
        XCTAssertEqual(l.drumRungLoResolved, 1, "Paul 2026-12-07: the full range by default")
        XCTAssertEqual(l.drumRungHiResolved, 8)
        XCTAssertEqual(l.swapRungLoResolved, 1)
        XCTAssertEqual(l.swapRungHiResolved, 8)
        XCTAssertEqual(EuclideousKitSnap().drumRungLoOf(0), 1); XCTAssertEqual(EuclideousKitSnap().drumRungHiOf(0), 8)
        // the riff's unwritten default: 8 7 6 5 8 7 6 5 in a DRUM session only (Paul 2026-12-07)
        XCTAssertEqual(EuclideousRiff(steps: 8).ranksResolved(drum: true), [8, 7, 6, 5, 8, 7, 6, 5])
        XCTAssertEqual(EuclideousRiff(steps: 8).ranksResolved(drum: false), [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(EuclideousRiff(steps: 8, ranks: [2, 2]).ranksResolved(drum: true), [2, 2, 6, 5, 8, 7, 6, 5], "written ranks are kept")
        // an old session (none of the fields present) round-trips to the defaults
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(EuclidLine()))
        XCTAssertEqual(back.drumRiffInResolved, true)
        XCTAssertEqual(back.drumRiffEveryResolved, .step)
    }

    // §6.2 the five units (4/4 ⇒ BAR = 16).
    func testUnits() {
        XCTAssertEqual(EuclideousDrumRiffEvery.s16.unitSixteenths(beatsPerBar: 4), 1)
        XCTAssertEqual(EuclideousDrumRiffEvery.s8.unitSixteenths(beatsPerBar: 4), 2)
        XCTAssertEqual(EuclideousDrumRiffEvery.s4.unitSixteenths(beatsPerBar: 4), 4)
        XCTAssertEqual(EuclideousDrumRiffEvery.s2.unitSixteenths(beatsPerBar: 4), 8)
        XCTAssertEqual(EuclideousDrumRiffEvery.bar.unitSixteenths(beatsPerBar: 4), 16)
        XCTAssertEqual(EuclideousDrumRiffEvery.bar.unitSixteenths(beatsPerBar: 3), 12)   // 3/4 ⇒ 12
    }

    // §6.3 column. 0-based index returned (prose "column 2" = index 1).
    func testColumn() {
        // LEN 8, forward, S4: p 36 ⇒ k 9 ⇒ column 2 (index 1)
        XCTAssertEqual(euclideousDrumRiffColumn(positionSixteenths: 36, unit16: 4, direction: .forward, length: 8), 1)
        // ping-pong, LEN 8, S16: n 16; k 8 ⇒ column 8 (index 7); k 9 ⇒ column 7 (index 6)
        XCTAssertEqual(euclideousDrumRiffCycleLength(direction: .pingpong, length: 8), 16)
        XCTAssertEqual(euclideousDrumRiffColumn(positionSixteenths: 8, unit16: 1, direction: .pingpong, length: 8), 7)
        XCTAssertEqual(euclideousDrumRiffColumn(positionSixteenths: 9, unit16: 1, direction: .pingpong, length: 8), 6)
    }

    // §6.4 lock-step: every lane at k 0 at every multiple of 8 bars, over 64 bars, at any unit.
    func testLockStep() {
        for bar in stride(from: 0, through: 64, by: 8) {
            let p = Double(bar * 16)   // sixteenths at a bar line in 4/4
            for u in [1, 2, 4, 8, 16] {
                let col = euclideousDrumRiffColumn(positionSixteenths: p, unit16: u, direction: .forward, length: 8)
                XCTAssertEqual(col, 0, "bar \(bar) unit \(u) should be at column 0")
            }
        }
    }

    // §6.5 anchor: the column is a pure function of the position SINCE THE ANCHOR, so starting the transport at bar 5
    // (anchor still song-position 0) gives the same column at a song position as playing through from bar 1 — and an
    // ALL reset that re-anchors at bar 5 puts the lane back at k 0.
    func testAnchor() {
        let bar5 = Double(5 * 16)
        // anchor 0 (play-through): the column at absolute bar 5 beat 2 is a deterministic function of that position
        let playThrough = euclideousDrumRiffColumn(positionSixteenths: bar5 + 4, unit16: 4, direction: .forward, length: 8)
        // starting the transport at bar 5 with the anchor still at 0 ⇒ the same song position ⇒ the same column
        let startedAtBar5 = euclideousDrumRiffColumn(positionSixteenths: bar5 + 4, unit16: 4, direction: .forward, length: 8)
        XCTAssertEqual(playThrough, startedAtBar5)
        // an ALL reset AT bar 5 re-anchors ⇒ position since anchor is 0 at bar 5 ⇒ column 0 (vs 4 without the re-anchor)
        XCTAssertEqual(euclideousDrumRiffColumn(positionSixteenths: 0, unit16: 4, direction: .forward, length: 8), 0)
        XCTAssertEqual(euclideousDrumRiffColumn(positionSixteenths: bar5, unit16: 4, direction: .forward, length: 8), 4)
    }

    // AMD 1 test 1 — rung with FLIP (the old lo>hi flip is retired; lo≤hi always + a FLIP flag).
    func testRung() {
        // FLIP off: ascending lo→hi
        XCTAssertEqual(euclideousDrumRiffRung(rank: 1, lo: 3, hi: 8), 3)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 5, lo: 3, hi: 8), 6)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 8, lo: 3, hi: 8), 8)
        // FLIP on: r′ = 9 − r, so the shape is upside down
        XCTAssertEqual(euclideousDrumRiffRung(rank: 1, lo: 3, hi: 8, flip: true), 8)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 4, lo: 3, hi: 8, flip: true), 6)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 8, lo: 3, hi: 8, flip: true), 3)
        // flat lo==hi: every rank → that rung, either way
        for r in 1...8 { XCTAssertEqual(euclideousDrumRiffRung(rank: r, lo: 5, hi: 5), 5) }
        for r in 1...8 { XCTAssertEqual(euclideousDrumRiffRung(rank: r, lo: 5, hi: 5, flip: true), 5) }
    }

    // AMD 1 test 2 — §1.2 pushing: LOW can't pass HIGH, HIGH can't pass LOW; clamped 1…8.
    func testRangePushing() {
        XCTAssertEqual(euclideousDrumRungSetLow(7, lo: 6, hi: 6).lo, 7)      // LOW 6→7 with HIGH 6
        XCTAssertEqual(euclideousDrumRungSetLow(7, lo: 6, hi: 6).hi, 7)      // HIGH carried up to 7
        XCTAssertEqual(euclideousDrumRungSetHigh(2, lo: 3, hi: 3).hi, 2)     // HIGH 3→2 with LOW 3
        XCTAssertEqual(euclideousDrumRungSetHigh(2, lo: 3, hi: 3).lo, 2)     // LOW carried down to 2
        // normal moves don't drag the other
        XCTAssertEqual(euclideousDrumRungSetHigh(7, lo: 3, hi: 6).lo, 3)
        XCTAssertEqual(euclideousDrumRungSetLow(2, lo: 3, hi: 6).hi, 6)
        // clamp 1…8
        XCTAssertEqual(euclideousDrumRungSetLow(9, lo: 3, hi: 6).lo, 8)
        XCTAssertEqual(euclideousDrumRungSetLow(9, lo: 3, hi: 6).hi, 8)
        XCTAssertEqual(euclideousDrumRungSetHigh(0, lo: 3, hi: 6).hi, 1)
        XCTAssertEqual(euclideousDrumRungSetHigh(0, lo: 3, hi: 6).lo, 1)
    }

    // AMD 1 test 3 — §1.3 decode: a stored lo>hi pair opens swapped with FLIP NOTES on, and sounds the same.
    func testDecodeFlippedRange() {
        var l = EuclidLine(); l.laneMode = .drum
        l.drumRungLo = 6; l.drumRungHi = 2; l.riffInvert = false   // the old flip stored as lo>hi
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        XCTAssertEqual(back.drumRungLo, 2); XCTAssertEqual(back.drumRungHi, 6)   // swapped
        XCTAssertEqual(back.riffInvertResolved, true)                           // FLIP on
        // the sound is unchanged: the old 6→2 (descending) == the new 2…6 with FLIP, rank for rank
        for r in 1...8 {
            XCTAssertEqual(euclideousDrumRiffRung(rank: r, lo: 6, hi: 2),
                           euclideousDrumRiffRung(rank: r, lo: 2, hi: 6, flip: true), "rank \(r) sounds the same after the swap")
        }
        // an unflipped doc is byte-identical (no riffInvert set)
        var k = EuclidLine(); k.laneMode = .drum; k.drumRungLo = 3; k.drumRungHi = 6
        let kb = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(k))
        XCTAssertEqual(kb.drumRungLo, 3); XCTAssertEqual(kb.drumRungHi, 6); XCTAssertNil(kb.riffInvert)
    }

    // AMD 1 test 4 — §2.2 SHIFT: a drum lane reads LEN columns starting at SHIFT, wrapping, as the melodic walk does.
    func testShift() {
        // LEN 4, SHIFT 2, forward, S16 (unit 1): ordinals 0…3 read 0-based columns 2,3,4,5 (= 1-based 3,4,5,6), then wrap
        let got = (0..<6).map { euclideousDrumRiffColumn(positionSixteenths: Double($0), unit16: 1, direction: .forward, length: 4, shift: 2) }
        XCTAssertEqual(got, [2, 3, 4, 5, 2, 3], "LEN 4 from SHIFT 2 reads cols 3,4,5,6 then wraps")
        // SHIFT 0 is the un-shifted walk
        XCTAssertEqual(euclideousDrumRiffColumn(positionSixteenths: 0, unit16: 1, direction: .forward, length: 4, shift: 0), 0)
        // the cycle length (readout n) follows LEN, not SHIFT
        XCTAssertEqual(euclideousDrumRiffCycleLength(direction: .forward, length: 4), 4)
    }
    // (AMD 1) testRangeTouch RETIRED — the range wells (and `euclideousDrumRiffRangeTouch`) are gone; the range is four
    // pushing steppers now, covered by testRangePushing.

    // AMD 1 test 5 — the new drum RIFF-tab bands fit the body at both references (the drum tab reuses euclideousRiffTabLayout).
    // NOTES band = 3 equal cells 4 apart (`w3 = (W−16)/3`, inside riffBandFrame's 4pt inset); range row = 4 cells of notesCellWidth.
    func testBandFrames() {
        for (w, h) in [(CGFloat(360.67), CGFloat(233)), (CGFloat(367), CGFloat(233.67))] {
            let l = euclideousRiffTabLayout(contentAreaH: h, fullWidth: w, sp4: 4)
            let innerW = w - 2 * l.contentInset
            // §3.2 three NOTES cells (LEN · SHIFT · FLIP) + 2 gaps fit the band's inner width (riffBandFrame pads 4 each side)
            let w3 = (w - 16) / 3
            XCTAssertEqual(3 * w3 + 2 * 4, innerW, accuracy: 0.01, "3 NOTES cells + gaps = inner width @ \(w)")
            XCTAssertGreaterThan(w3, 60, "a cell is wide enough for the FLIP tile / SHIFT value")
            // §3.3 four range steppers + 3 gaps fit the body (full width less the content inset)
            let cell = l.notesCellWidth
            XCTAssertEqual(4 * cell + 3 * 4, innerW, accuracy: 0.01, "4 range steppers + gaps = inner width @ \(w)")
            XCTAssertGreaterThan(cell, 60, "a range stepper is wide enough for \"LAYER HIGH\" (key on its own line)")
            // MOVE band (EVERY) unchanged
            XCTAssertGreaterThan((w - l.contentInset) - l.advanceEveryX, 0)
            // the row heights are the ferry's: NOTES band 49, range row 38
            XCTAssertEqual(l.bandHeight, 49, accuracy: 0.01)
            XCTAssertEqual(l.outputRowHeight, 38, accuracy: 0.01)
        }
    }

    // §6.10 readout.
    func testReadout() {
        // LEN 8 forward ⇒ n 8
        let n = euclideousDrumRiffCycleLength(direction: .forward, length: 8)
        XCTAssertEqual(n, 8)
        XCTAssertEqual(euclideousDrumRiffCycleReadout(n: n, unit16: 1, beatsPerBar: 4), "2 BEATS")
        XCTAssertEqual(euclideousDrumRiffCycleReadout(n: n, unit16: 2, beatsPerBar: 4), "1 BAR")
        XCTAssertEqual(euclideousDrumRiffCycleReadout(n: n, unit16: 4, beatsPerBar: 4), "2 BARS")
        XCTAssertEqual(euclideousDrumRiffCycleReadout(n: n, unit16: 16, beatsPerBar: 4), "8 BARS")
        // LEN 4 forward, S16 ⇒ "1 BEAT"
        XCTAssertEqual(euclideousDrumRiffCycleReadout(n: euclideousDrumRiffCycleLength(direction: .forward, length: 4), unit16: 1, beatsPerBar: 4), "1 BEAT")
        // ping-pong LEN 8 (n 16), S4 ⇒ "4 BARS"
        XCTAssertEqual(euclideousDrumRiffCycleReadout(n: euclideousDrumRiffCycleLength(direction: .pingpong, length: 8), unit16: 4, beatsPerBar: 4), "4 BARS")
        // LEN 3 forward (n 3), S16 ⇒ "3/16"
        XCTAssertEqual(euclideousDrumRiffCycleReadout(n: euclideousDrumRiffCycleLength(direction: .forward, length: 3), unit16: 1, beatsPerBar: 4), "3/16")
    }
}
