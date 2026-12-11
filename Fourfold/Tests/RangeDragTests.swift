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
}
