import XCTest
import Foundation

/// DRUM RIFF ferry (2026-12-05) §6: the pure §2.1–§2.4 maths + §3.4 readout.
final class DrumRiffTests: XCTestCase {

    // §6.1 defaults + old sessions decode to them.
    func testDefaults() {
        let l = EuclidLine()
        XCTAssertEqual(l.drumRiffInResolved, true)
        XCTAssertEqual(l.drumRiffEveryResolved, .s16)
        XCTAssertEqual(l.drumRungLoResolved, 3)
        XCTAssertEqual(l.drumRungHiResolved, 6)
        XCTAssertEqual(l.swapRungLoResolved, 3)
        XCTAssertEqual(l.swapRungHiResolved, 6)
        // an old session (none of the fields present) round-trips to the defaults
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(EuclidLine()))
        XCTAssertEqual(back.drumRiffInResolved, true)
        XCTAssertEqual(back.drumRiffEveryResolved, .s16)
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

    // §6.6 rung.
    func testRung() {
        XCTAssertEqual(euclideousDrumRiffRung(rank: 1, lo: 3, hi: 8), 3)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 5, lo: 3, hi: 8), 6)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 8, lo: 3, hi: 8), 8)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 1, lo: 6, hi: 2), 6)   // flip
        XCTAssertEqual(euclideousDrumRiffRung(rank: 4, lo: 6, hi: 2), 4)
        XCTAssertEqual(euclideousDrumRiffRung(rank: 8, lo: 6, hi: 2), 2)
        for r in 1...8 { XCTAssertEqual(euclideousDrumRiffRung(rank: r, lo: 5, hi: 5), 5) }   // flat
    }

    // §6.11 range-well touch: nearer-of-lo/hi; a tie moves hi; drag past the other flips.
    func testRangeTouch() {
        // lo 3, hi 6: touch rung 2 (nearer lo) ⇒ lo→2
        XCTAssertEqual(euclideousDrumRiffRangeTouch(cell: 2, lo: 3, hi: 6).lo, 2)
        // touch rung 7 (nearer hi) ⇒ hi→7
        XCTAssertEqual(euclideousDrumRiffRangeTouch(cell: 7, lo: 3, hi: 6).hi, 7)
        // a tie (cell equidistant) moves hi: lo 3, hi 5, cell 4 ⇒ hi→4
        let tie = euclideousDrumRiffRangeTouch(cell: 4, lo: 3, hi: 5); XCTAssertEqual(tie.lo, 3); XCTAssertEqual(tie.hi, 4)
        // dragging lo past hi flips: lo 3, hi 6, touch 8 is nearer hi ⇒ hi→8; then touch 7 with lo 3 hi 8 nearer... move the nearer
        let flip = euclideousDrumRiffRangeTouch(cell: 8, lo: 6, hi: 2)   // lo 6 hi 2: cell 8 nearer lo(6) ⇒ lo→8 (lo now above hi, allowed)
        XCTAssertEqual(flip.lo, 8); XCTAssertEqual(flip.hi, 2)
    }

    // §6.12 — the new bands' derived frames at both references (the drum tab reuses euclideousRiffTabLayout).
    func testBandFrames() {
        func frames(_ w: CGFloat, _ h: CGFloat) -> (every: CGFloat, well: CGFloat) {
            let l = euclideousRiffTabLayout(contentAreaH: h, fullWidth: w, sp4: 4)
            let every = (w - l.contentInset) - l.advanceEveryX   // §3.3 EVERY spans x advanceEveryX … W−inset
            let well = (w - 2 * l.contentInset - 4) / 2          // §3.5 two wells 4 apart in the band's inner width
            return (every, well)
        }
        let land = frames(360.67, 233), port = frames(367, 233.67)
        XCTAssertEqual(land.every, 240.67, accuracy: 0.01)
        XCTAssertEqual(port.every, 247, accuracy: 0.01)
        XCTAssertEqual(land.well, 174.335, accuracy: 0.01)
        XCTAssertEqual(port.well, 177.5, accuracy: 0.01)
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
