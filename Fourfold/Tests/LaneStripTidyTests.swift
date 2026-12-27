import XCTest

/// LANE STRIP TIDY (ferry 2026-12-26) — the looks as numbers. The expected hexes are the ferry's own text.
final class LaneStripTidyTests: XCTestCase {
    typealias T = LaneStripTidy
    private func hex(_ c: EuclideousRGB) -> String { String(format: "#%02X%02X%02X", c.r, c.g, c.b) }

    /// 2.1, 3.1, 5.1, 5.4, 5.5: the mixed colours on a card, lanes 1 to 4, and the radius rule.
    func testTheFerrysColoursOnACard() {
        XCTAssertEqual((0..<4).map { hex(T.buttonFill(lane: $0)) }, ["#43262A", "#243A48", "#433A25", "#2E3F2F"], "2.1: lane 20 %")
        XCTAssertEqual((0..<4).map { hex(T.rail(lane: $0)) }, ["#733437", "#335F77", "#735F2C", "#486A42"], "3.1: lane 42 %")
        XCTAssertEqual((0..<4).map { hex(T.hit(lane: $0).top) }, ["#B84444", "#4491B8", "#B89131", "#6AA557"], "5.1: lane100 x 0.76")
        XCTAssertEqual((0..<4).map { hex(T.hit(lane: $0).bottom) }, ["#963737", "#377696", "#967628", "#578747"], "5.1: lane100 x 0.62")
        XCTAssertEqual(hex(T.rest), "#212329"); XCTAssertEqual(hex(T.restAtPlayhead), "#3B3F49")
        // on Compact's own ground the mixes are other solids, never the lane colour at an alpha
        XCTAssertNotEqual(T.buttonFill(lane: 0, ground: T.compactGround), T.buttonFill(lane: 0)); XCTAssertEqual(hex(T.compactGround), "#1D1E22"); XCTAssertEqual(hex(T.cardGround), "#17191E")
        XCTAssertEqual(T.cardGround, EuclideousRGB(r: Int(FourfoldStyle.card >> 16 & 0xFF), g: Int(FourfoldStyle.card >> 8 & 0xFF), b: Int(FourfoldStyle.card & 0xFF)), "the card's own token")
        // 5.4: 24 % of the step's width, at least 2 and at most 4
        XCTAssertEqual([4.0, 8.0, 10.0, 12.5, 16.5, 20.0, 40.0].map { T.radius(stepWidth: $0) }, [2, 2, 2.4, 3, 3.96, 4, 4])
        // the hits are the strongest lane colour on the row: stronger than the rail and than an on button's fill
        for l in 0..<4 { XCTAssertGreaterThan(T.contrast(T.hit(lane: l).bottom, T.cardGround), T.contrast(T.rail(lane: l), T.cardGround), "lane \(l + 1)") }
    }
    /// §10 test 3, dark: over all 64 riff colours, the 8 greys and the DRUM and KIT buttons' colours, at rest and sounding, no digit is under 4.1:1; and at rest the riff's ranks 1 and 2 and the stack's 1 to 4 take the light
    /// digits, the rest the dark.
    func testEveryChipsDigitsCanBeRead() {
        var worst = 99.0, said = ""
        func check(_ chip: EuclideousRGB, _ what: String) {
            let d = T.digits(on: chip), c = T.contrast(d, chip)
            if c < worst { worst = c; said = what }
            XCTAssertGreaterThanOrEqual(c, 4.1, "\(what): \(hex(d)) on \(hex(chip)) is \(String(format: "%.2f", c)):1")
            XCTAssertTrue(d == T.digitDark || d == T.digitLight)
        }
        for ground in [T.cardGround, T.compactGround] {
            for column in 1...8 { for rank in 1...8 {
                let c = riffMapColour(column: column, rank: rank)
                check(c, "riff \(column)/\(rank) sounding"); check(T.chipAtRest(c, ground: ground), "riff \(column)/\(rank) at rest on \(hex(ground))")
            } }
            for rank in 1...8 { let c = stackRankColour(rank: rank); check(c, "stack \(rank) sounding"); check(T.chipAtRest(c, ground: ground), "stack \(rank) at rest on \(hex(ground))") }
            for lane in 0..<4 { for f in [0.0, 0.5, 1.0] { check(euclideousDrumPlayChipFill(lane: lane, f: f), "drum button chip, lane \(lane + 1), f \(f)") } }
        }
        print("TIDY digits: the lowest contrast is \(String(format: "%.2f", worst)):1 (\(said))")
        // the split at rest on a card
        let riffLight = (1...8).map { rank in (1...8).allSatisfy { T.digits(on: T.chipAtRest(riffMapColour(column: $0, rank: rank))) == T.digitLight } }
        let riffDark = (1...8).map { rank in (1...8).allSatisfy { T.digits(on: T.chipAtRest(riffMapColour(column: $0, rank: rank))) == T.digitDark } }
        XCTAssertEqual(riffLight, [true, true, false, false, false, false, false, false], "the riff's ranks 1 and 2 take #F2F4F7 in every column")
        XCTAssertEqual(riffDark, [false, false, true, true, true, true, true, true], "…and ranks 3 to 8 #0D0F14 in every column")
        XCTAssertEqual((1...8).map { T.digits(on: T.chipAtRest(stackRankColour(rank: $0))) == T.digitLight }, [true, true, true, true, false, false, false, false], "the stack's ranks 1 to 4 take #F2F4F7")
    }
    /// §10 test 6 (4.4): a lane on NOTE and GAP with ranks 5 and 7 shows 5 7 5 7, with no blank stack chip; a slot that can't be predicted stays blank until it plays.
    func testEveryStackChipCarriesItsNumber() {
        XCTAssertEqual(T.stackChipsLabelled([[5], [7], [5], [7]]), [true, true, true, true])
        XCTAssertEqual(T.stackChipsLabelled([[5], [5], [5], [2, 5], nil, [], [7]]), [true, true, true, true, false, false, true], "whatever the chip before it shows; an unpredicted slot has none")
        XCTAssertEqual(laneStripFooterLabelled(hitRankSets: [[5], [5], [5]]), [true, false, false], "LANE STRIP CLARITY §3's rule, which this replaces on the strip, left a run's second and third chip blank")
        // 4.5: no digit in a segment under 5.5 wide; the ring the digits keep clear of is the built 1 pt
        XCTAssertEqual(T.segmentDigitsMinW, 5.5); XCTAssertEqual(T.ringW, 1); XCTAssertEqual(T.chipRestTowardsGround, 0.26)
    }
}
