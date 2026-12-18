//  RangeDragTests.swift — RANGE DRAG (Paul 2026-12-10): on the VELOCITY and GATE tabs a drag starting inside a slider's band (away from its own thumb)
//  moves the whole range, keeping its size and stopping at the ends; GRID TILE SHAPE: the grid buttons' tiles take the real grid's proportions.

import XCTest

final class RangeDragTests: XCTestCase {

    func testTheRangeKeepsItsSizeAndStopsAtTheEnds() {
        XCTAssertTrue(euclideousRangeShifted(lo: 40, hi: 80, by: 10, lower: 1, upper: 127) == (50, 90))
        XCTAssertTrue(euclideousRangeShifted(lo: 40, hi: 80, by: 100, lower: 1, upper: 127) == (87, 127), "stops at the top — never shrinks")
        XCTAssertTrue(euclideousRangeShifted(lo: 40, hi: 80, by: -100, lower: 1, upper: 127) == (1, 41), "stops at the bottom")
        XCTAssertTrue(euclideousRangeShifted(lo: 1, hi: 127, by: 30, lower: 1, upper: 127) == (1, 127), "a full range can't move")
        XCTAssertTrue(euclideousRangeShifted(lo: 3, hi: 7, by: 20, lower: 0, upper: 19) == (15, 19), "gate stops")
    }

    func testOnlyATouchInsideTheBandAwayFromTheThumbStartsARangeDrag() {
        let h: CGFloat = 200, band: ClosedRange<CGFloat> = 50...150   // from the bottom: the band spans y 50…150 from the top
        let minThumbY = h - 50   // the MIN slider's thumb sits on the band's bottom edge
        XCTAssertTrue(euclideousRangeDragStarts(y: 100, height: h, band: band, thumbY: minThumbY), "mid-band")
        XCTAssertFalse(euclideousRangeDragStarts(y: minThumbY - 5, height: h, band: band, thumbY: minThumbY), "on the thumb: moves the thumb")
        XCTAssertFalse(euclideousRangeDragStarts(y: 20, height: h, band: band, thumbY: minThumbY), "above the band: jump, as before")
        XCTAssertFalse(euclideousRangeDragStarts(y: 190, height: h, band: band, thumbY: minThumbY), "below the band")
    }

    func testTheRangeIsWrittenTogetherOnEveryPart() {
        var d = EuclidLine(); d.laneMode = .drum
        euclideousDrumVelSetRange(&d, kit: false, level: 30, accent: 90); euclideousDrumVelSetRange(&d, kit: true, level: 10, accent: 20)
        XCTAssertEqual([d.drumVelLevelResolved, d.drumVelAccentResolved, d.kitVelLevelResolved, d.kitVelAccentResolved], [30, 90, 10, 20])
        var m = EuclidLine()
        euclideousDrumVelSetRange(&m, kit: false, level: 50, accent: 60); euclideousDrumVelSetRange(&m, kit: true, level: 70, accent: 80)
        XCTAssertEqual([m.riffVelLevelResolved, m.riffVelAccentResolved, m.stackVelLevelResolved, m.stackVelAccentResolved], [50, 60, 70, 80])
        var g = EuclidLine()
        euclideousGateSetRange(&g, part: .riff, short: .s32, long: .s4)
        XCTAssertEqual(g.gateWalk(.riff).short, .s32); XCTAssertEqual(g.gateWalk(.riff).long, .s4)
        var same = EuclidLine(); euclideousGateSetRange(&same, part: .riff, short: euclideousGateShortDefault, long: euclideousGateLongDefault)
        XCTAssertNil(same.riffGateShort); XCTAssertNil(same.riffGateLong)   // no change ⇒ nothing written (no undo step)
    }

    func testTheGridTileHasTheGridsShape() {
        for w: CGFloat in [300, 361, 420, 560] {
            let t = euclideousVelTabV2Layout(width: w, height: 300).tile
            XCTAssertEqual(t.width / t.height, euclideousVelGateTileAspect, accuracy: 0.001)
            XCTAssertGreaterThan(t.width, 59, "wider than the old 59 × 30")
            XCTAssertLessThanOrEqual(t.height, 30)
        }
        let narrow = euclideousVelTabV2Layout(width: 150, height: 300)
        XCTAssertLessThanOrEqual(narrow.tile.width, narrow.columns[0].width - 16, "shrinks to fit a narrow column")
        XCTAssertEqual(narrow.tile.width / narrow.tile.height, euclideousVelGateTileAspect, accuracy: 0.001)
    }

    // RANGE DRAG AT THE ENDS (Paul 2026-12-18): "they often don't respond on first touch … only when they're set to min or max".

    /// Rule 1: the band spans the whole track (MIN 1 · MAX 127, or SHORT…LONG on the first and last stops): no range drag — every touch jumps the thumb now.
    func testAFullRangeNeverStartsARangeDrag() {
        let h: CGFloat = 200, band = euclideousDrumVelBand(level: 1, accent: 127, width: h)
        XCTAssertEqual(euclideousRangeDragStarts(y: 100, height: h, band: band, thumbY: 0), true, "the old rule: mid-track was a range drag that couldn't move")
        XCTAssertEqual(euclideousRangeTouchBegin(y: 100, height: h, band: band, thumbY: 0, lo: 1, hi: 127, lower: 1, upper: 127), .thumb)
        XCTAssertEqual(euclideousRangeTouchBegin(y: 100, height: h, band: 0...h, thumbY: 0, lo: 0, hi: 19, lower: 0, upper: 19), .thumb, "GATE")
        XCTAssertEqual(euclideousRangeTouchBegin(y: 100, height: h, band: 50...150, thumbY: 150, lo: 40, hi: 80, lower: 1, upper: 127), .pending, "a band touch waits")
        XCTAssertEqual(euclideousRangeTouchBegin(y: 20, height: h, band: 50...150, thumbY: 150, lo: 40, hi: 80, lower: 1, upper: 127), .thumb, "outside the band: as before")
    }

    /// Rule 2: once the finger has moved 6 pt, a band touch moves the range only if the range can move that way; against that end it moves the thumb.
    func testABandDragTowardAnEndTheRangeSitsOnMovesTheThumb() {
        // MIN 1 · MAX 90: down is blocked, up is free (y grows downward).
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 110, lo: 1, hi: 90, lower: 1, upper: 127), .thumb, "down, MIN on the floor: MAX comes down")
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 90, lo: 1, hi: 90, lower: 1, upper: 127), .range, "up: the range moves")
        // MIN 40 · MAX 127: up is blocked.
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 90, lo: 40, hi: 127, lower: 1, upper: 127), .thumb)
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 110, lo: 40, hi: 127, lower: 1, upper: 127), .range)
        // A floating range moves both ways, as before.
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 94, lo: 40, hi: 80, lower: 1, upper: 127), .range)
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 106, lo: 40, hi: 80, lower: 1, upper: 127), .range)
        // GATE stops.
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 120, lo: 0, hi: 12, lower: 0, upper: 19), .thumb)
        XCTAssertEqual(euclideousRangeTouchResolve(startY: 100, y: 80, lo: 0, hi: 12, lower: 0, upper: 19), .range)
    }

    /// Rule 3: under 6 pt of travel it is still a tap (nil = undecided); the page jumps the thumb to it on lift.
    func testABandTouchThatHardlyMovesIsATap() {
        XCTAssertNil(euclideousRangeTouchResolve(startY: 100, y: 100, lo: 40, hi: 80, lower: 1, upper: 127))
        XCTAssertNil(euclideousRangeTouchResolve(startY: 100, y: 105.9, lo: 40, hi: 80, lower: 1, upper: 127))
        XCTAssertNil(euclideousRangeTouchResolve(startY: 100, y: 94.1, lo: 40, hi: 80, lower: 1, upper: 127))
        XCTAssertEqual(euclideousRangeTouchSlop, 6)
    }

    /// The page's sequence on the real VELOCITY geometry: begin, resolve each move, a tap lands on lift; one undo step per touch.
    func testTouchesOnTheVelocitySliderAtTheEnds() {
        let h: CGFloat = 240
        /// Plays a touch from `ys[0]` through the rest on the MAX slider of `lo…hi`; returns the values written, in order, as (newStep, value).
        func play(lo: Int, hi: Int, _ ys: [CGFloat], continuing: Bool = false) -> [(Bool, Int)] {
            let band = euclideousDrumVelBand(level: lo, accent: hi, width: h)
            let thumbY = euclideousVelSliderY(hi, height: h)
            var r = EuclideousRangeTouchDrag(mode: euclideousRangeTouchBegin(y: ys[0], height: h, band: band, thumbY: thumbY, lo: lo, hi: hi, lower: 1, upper: 127),
                                             lo: lo, hi: hi, startY: ys[0], continuing: continuing)
            var out: [(Bool, Int)] = []
            for y in ys {
                if r.mode == .pending, let m = euclideousRangeTouchResolve(startY: r.startY, y: y, lo: r.lo, hi: r.hi, lower: 1, upper: 127) { r.mode = m }
                switch r.mode {
                case .pending: break
                case .range: let d = euclideousVelSliderValue(y: y, height: h) - euclideousVelSliderValue(y: r.startY, height: h)
                    out.append((r.newStep, euclideousRangeShifted(lo: r.lo, hi: r.hi, by: d, lower: 1, upper: 127).hi)); r.edited = true
                case .thumb: out.append((r.newStep, euclideousVelSliderValue(y: y, height: h))); r.edited = true
                }
            }
            if r.mode == .pending { out.append((r.newStep, euclideousVelSliderValue(y: r.startY, height: h))) }   // the lift
            return out
        }
        let mid = euclideousVelSliderValue(y: 120, height: h)
        // Full range: a tap mid-track brings MAX straight down (it used to do nothing).
        let full = play(lo: 1, hi: 127, [120])
        XCTAssertEqual(full.map(\.1), [mid]); XCTAssertEqual(full.first?.0, true, "one new undo step")
        // MIN 1 · MAX 90: a tap below MAX lands on lift; a drag down moves MAX alone.
        XCTAssertEqual(play(lo: 1, hi: 90, [150, 151]).map(\.1), [euclideousVelSliderValue(y: 150, height: h)])
        let down = play(lo: 1, hi: 90, [150, 153, 160, 180])
        XCTAssertEqual(down.map(\.1), [euclideousVelSliderValue(y: 160, height: h), euclideousVelSliderValue(y: 180, height: h)])
        XCTAssertEqual(down.map(\.0), [true, false], "one undo step for the drag")
        // …a drag up carries the range (MAX shown) by the finger's travel.
        let up = play(lo: 1, hi: 90, [150, 140])
        XCTAssertEqual(up.map(\.1), [90 + euclideousVelSliderValue(y: 140, height: h) - euclideousVelSliderValue(y: 150, height: h)])
        // A quick second touch continues the step.
        XCTAssertEqual(play(lo: 1, hi: 127, [120], continuing: true).first?.0, false)
    }
}
