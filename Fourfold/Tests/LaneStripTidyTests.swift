import XCTest

/// LANE STRIP TIDY (ferry 2026-12-26) — the looks as numbers. The expected hexes are the ferry's own text.
final class LaneStripTidyTests: XCTestCase {
    typealias T = LaneStripTidy
    private func hex(_ c: EuclideousRGB) -> String { String(format: "#%02X%02X%02X", c.r, c.g, c.b) }

    /// 3.1 as amended (Paul 2026-12-27, "D"): a rail leaves its button in the band's colour and is the row's "lane 42 %" from 40 % of its length on.
    func testARailLeavesItsButtonInTheBandsColour() {
        func h(_ v: UInt32) -> String { String(format: "#%06X", v) }
        for ground in [T.cardGround, T.compactGround, EuclideousRGB(r: 0x20, g: 0x22, b: 0x28)] {
            for lane in 0..<4 {
                let stops = T.railStops(lane: lane, ground: ground), end = T.railPair(lane: lane, ground: ground), what = "lane \(lane + 1) on \(hex(ground))"
                XCTAssertEqual(stops.count, T.railFadeSteps + 2, what)
                XCTAssertEqual(stops.first?.at, 0); XCTAssertEqual(stops.last?.at, 1)
                XCTAssertEqual(stops.first.map { h($0.colour.dark) }, hex(T.lane(lane)), "\(what): at the button the rail is the band's lane100")
                XCTAssertEqual(stops.first?.colour.light, fourfoldLightHex(T.hex(T.lane(lane))), "\(what): in light, the band's own light colour")
                XCTAssertEqual(stops[T.railFadeSteps], T.RailStop(at: T.railFadeShare, colour: end), "\(what): the row's colour from 40 % on")
                XCTAssertEqual(stops.last?.colour, end, "\(what): and to the far end, as before")
                for (p, q) in zip(stops, stops.dropFirst()) {
                    XCTAssertLessThanOrEqual(p.at, q.at, what)
                    // each step moves every channel towards the row's colour, never past it or back
                    for shift in [16, 8, 0] as [UInt32] {
                        func ch(_ v: UInt32) -> Int { Int((v >> shift) & 0xFF) }
                        for (a, b, e) in [(p.colour.dark, q.colour.dark, end.dark), (p.colour.light, q.colour.light, end.light)] {
                            XCTAssertLessThanOrEqual(abs(ch(b) - ch(e)), abs(ch(a) - ch(e)), what)
                        }
                    }
                }
                XCTAssertTrue(stops.allSatisfy { $0.colour.darkAlpha == 1 && $0.colour.lightAlpha == 1 }, "\(what): opaque")
            }
        }
        // the ease is fastest beside the button: by a quarter of the fade the rail has covered 7/16 of the way (lane 1 on a card: #F25959 towards #733437)
        XCTAssertEqual(T.railStops(lane: 0).map { h($0.colour.dark) }.prefix(3).map { $0 }, ["#F25959", "#D45051", "#BA494A"])
        XCTAssertEqual(T.railStops(lane: 0)[2].at, 0.1, accuracy: 1e-12)
        XCTAssertEqual(T.railStops(lane: 5), T.railStops(lane: 1), "a lane's number wraps as elsewhere")
    }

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
    /// §10 test 4: the marks in an 18-tall hit, measured from its top; and in hits 18 and 31 tall no mark touches the 2 pt cap or leaves the hit.
    func testTheRankMarksSitWhereTheFerrySays() {
        let cell18 = CGRect(x: 100, y: 13, width: 16.5, height: 18)
        func span(_ r: CGRect, _ c: CGRect) -> [CGFloat] { [r.minY - c.minY, r.maxY - c.minY] }
        XCTAssertEqual(span(T.riffMark(rank: 8, cell: cell18, slim: false), cell18), [3.5, 5.5]); XCTAssertEqual(span(T.riffMark(rank: 1, cell: cell18, slim: false), cell18), [14, 16])
        XCTAssertEqual(span(T.stackMarks(ranks: [8], cell: cell18, slim: false)[0].rect, cell18), [2.5, 6.5]); XCTAssertEqual(span(T.stackMarks(ranks: [1], cell: cell18, slim: false)[0].rect, cell18), [13, 17])
        // 6.3 / 6.4: the line is 2.5 in from each side and the stack's mark is centred across the hit; a dot for one voice, a 5 x 2 bar for each of several; slim: no inset, 3 x 3 and 3 x 2
        let line = T.riffMark(rank: 4, cell: cell18, slim: false); XCTAssertEqual(line.minX, 102.5); XCTAssertEqual(line.maxX, 114); XCTAssertEqual(line.height, 2)
        let one = T.stackMarks(ranks: [3], cell: cell18, slim: false), three = T.stackMarks(ranks: [1, 4, 7], cell: cell18, slim: false)
        XCTAssertEqual(one.map(\.rect.size), [CGSize(width: 4, height: 4)]); XCTAssertEqual(one[0].rect.midX, cell18.midX); XCTAssertTrue(one[0].dot)
        XCTAssertEqual(three.map(\.rect.size), [CGSize](repeating: CGSize(width: 5, height: 2), count: 3)); XCTAssertTrue(three.allSatisfy { !$0.dot && $0.rect.midX == cell18.midX }); XCTAssertEqual(three.map(\.rank), [1, 4, 7])
        let slim = CGRect(x: 0, y: 8, width: 9, height: 28)
        XCTAssertEqual(T.riffMark(rank: 5, cell: slim, slim: true).width, 9); XCTAssertEqual(T.stackMarks(ranks: [5], cell: slim, slim: true)[0].rect.size, CGSize(width: 3, height: 3)); XCTAssertEqual(T.stackMarks(ranks: [5, 6], cell: slim, slim: true)[0].rect.size, CGSize(width: 3, height: 2))
        // every mark keeps clear of the cap and inside the hit, at both heights the strip has with a part on, and its top edge is on a half point
        for h in [18.0, 31.0] as [CGFloat] { for k in 1...8 {
            let cell = CGRect(x: 0, y: 0, width: 16.5, height: h)
            for r in [T.riffMark(rank: k, cell: cell, slim: false)] + T.stackMarks(ranks: [k], cell: cell, slim: false).map(\.rect) + T.stackMarks(ranks: [k, k], cell: cell, slim: false).map(\.rect) {
                XCTAssertGreaterThan(r.minY, LaneStripBandMetrics.tickH, "rank \(k) in a hit \(h) tall: clear of the cap"); XCTAssertLessThanOrEqual(r.maxY, h, "rank \(k) in a hit \(h) tall: inside the hit")
                XCTAssertEqual(r.minY * 2, (r.minY * 2).rounded(), "rank \(k): a half point")
            }
        } }
        // the ranks stand in order, a higher rank higher up, 8 at the top
        XCTAssertEqual((1...8).map { T.markCentre(rank: $0, hitHeight: 18) }, (1...8).map { T.markCentre(rank: $0, hitHeight: 18) }.sorted(by: >))
        // 6.6: a stack mark within 3.2 of the riff's line gets its ring: in an 18-tall hit that is the same rank and its two neighbours
        XCTAssertEqual((1...8).map { T.marksNeedSeparating(stack: $0, riff: 4, hitHeight: 18) }, [false, true, true, true, true, true, false, false])
        XCTAssertEqual((1...8).map { T.marksNeedSeparating(stack: $0, riff: 4, hitHeight: 31) }, [false, false, true, true, true, false, false, false])
        XCTAssertEqual(T.ccDot, 2)
    }
    /// §8: the light values, lanes 1 to 4, and §10 test 3 in light: no chip's digit is under 4.1:1.
    func testLightMode() {
        func h(_ v: UInt32) -> String { String(format: "#%06X", v) }
        XCTAssertEqual((0..<4).map { h(T.buttonFillPair(lane: $0).light) }, ["#FFC7C3", "#ADE0FC", "#EBD5A7", "#C3E2B9"], "8.2: an on button is fill 2")
        XCTAssertEqual((0..<4).map { h(T.railPair(lane: $0).light) }, ["#FDB1AB", "#8AD2F9", "#E1C482", "#AAD69D"], "8.3: the rail is fill")
        XCTAssertEqual((0..<4).map { h(T.hitPairs(lane: $0, playing: false).top.light) + " " + h(T.hitPairs(lane: $0, playing: false).bottom.light) }, ["#FCA29C #EF8F89", "#71CAF8 #55BAEC", "#DDB968 #CFA84D", "#9BCF8A #88C075"])
        XCTAssertEqual((0..<4).map { h(T.hitPairs(lane: $0, playing: true).top.light) + " " + h(T.hitPairs(lane: $0, playing: true).bottom.light) }, ["#E97873 #D76964", "#19ACE7 #009CD6", "#C59711 #B58700", "#71B259 #62A34A"])
        XCTAssertEqual(T.lightGlowOpacity, 0, "8.4: no glow")
        // 6.6: the ring is the middle of the hit as drawn — at rest, playing, and dimmed over its ground
        XCTAssertEqual(h(T.markRingPair(lane: 0).dark), h(T.hex(T.hitMid(lane: 0)))); XCTAssertEqual(h(T.markRingPair(lane: 0).light), "#F69993")
        XCTAssertEqual(h(T.markRingPair(lane: 0, playing: true).dark), h(T.hex(T.mix(T.lane(0), share: 0.5, over: stripHitMidColour(lane: 0))))); XCTAssertEqual(h(T.markRingPair(lane: 0, playing: true).light), "#E0716C")
        XCTAssertEqual(h(T.markRingPair(lane: 1, dim: 0.42, ground: T.compactGround).dark), h(T.hex(T.mix(T.hitMid(lane: 1), share: 0.42, over: T.compactGround))))
        XCTAssertEqual(h(T.markRingPair(lane: 1, dim: 0).dark), "#17191E", "a hit at no strength is its ground")
        XCTAssertEqual(h(T.restPair(atPlayhead: false).light), "#DFE2E7", "8.5: rest cell B"); XCTAssertEqual(h(T.restPair(atPlayhead: true).light), "#B9BEC8")
        XCTAssertEqual(h(T.markPair(lane: 2, sounding: true).light), "#15171C", "8.5: a sounding mark is the sounding token")
        let rest = T.markPair(lane: 2, sounding: false); XCTAssertEqual(h(rest.light), "#8C6000", "8.6: the lane's ink"); XCTAssertEqual(rest.lightAlpha, 0.72); XCTAssertEqual(rest.darkAlpha, 0.5); XCTAssertEqual(h(rest.dark), "#0D0F14")
        // 8.4 says the hits are 1.5:1 or more against the rests. Measured (WCAG): each gradient's LOWER colour is; the upper ones are 1.38 to 1.50:1 (reported in the findings; the ferry's values stand)
        let restB = T.rgb(T.restPair(atPlayhead: false).light)
        for lane in 0..<4 {
            XCTAssertGreaterThanOrEqual(T.contrast(T.rgb(T.lightHit[lane].bottom), restB), 1.5, "lane \(lane + 1), the lower colour")
            XCTAssertGreaterThanOrEqual(T.contrast(T.rgb(T.lightHit[lane].top), restB), 1.38, "lane \(lane + 1), the upper colour")
            XCTAssertGreaterThanOrEqual(T.contrast(T.rgb(T.lightHitPlaying[lane].top), restB), 1.5, "lane \(lane + 1), playing")
        }
        // the dark side of each pair is the dark look
        XCTAssertEqual(h(T.hitPairs(lane: 0, playing: false).top.dark), "#B84444"); XCTAssertEqual(h(T.buttonFillPair(lane: 0).dark), "#43262A"); XCTAssertEqual(h(T.railPair(lane: 0).dark), "#733437")
        // test 3 in light
        var worst = 99.0, said = ""
        func check(_ colour: EuclideousRGB, _ what: String) {
            for sounding in [false, true] {
                let p = T.chipPairs(colour, sounding: sounding), c = T.contrast(T.rgb(p.digits.light), T.rgb(p.fill.light))
                if c < worst { worst = c; said = "\(what) \(sounding ? "sounding" : "at rest")" }
                XCTAssertGreaterThanOrEqual(c, 4.1, "\(what) \(sounding ? "sounding" : "at rest"), light: \(h(p.digits.light)) on \(h(p.fill.light)) is \(String(format: "%.2f", c)):1")
                XCTAssertEqual(p.digits.dark, T.hex(T.digits(on: T.rgb(p.fill.dark))), what)
            }
        }
        for column in 1...8 { for rank in 1...8 { check(riffMapColour(column: column, rank: rank), "riff \(column)/\(rank)") } }
        for rank in 1...8 { check(stackRankColour(rank: rank), "stack \(rank)") }
        // the table gives what the rule gives, the second time as the first, and for more colours than it holds
        for round in 0..<2 { for v in stride(from: 0, to: 3 * T.chipMemoLimit, by: 7) {
            let c = EuclideousRGB(r: v & 0xFF, g: (v >> 3) & 0xFF, b: (v * 5) & 0xFF), p = T.chipPairs(c, sounding: v % 2 == 0, ground: T.compactGround)
            let drawn = v % 2 == 0 ? c : T.chipAtRest(c, ground: T.compactGround)
            XCTAssertEqual(p.fill.dark, T.hex(drawn), "round \(round)"); XCTAssertEqual(p.digits.dark, T.hex(T.digits(on: drawn)))
        } }
        print("TIDY digits, light: the lowest contrast is \(String(format: "%.2f", worst)):1 (\(said))")
    }
    /// 4.5: a digit is centred on its segment where there is room, and nowhere touches the ring.
    func testDigitsStandClearOfTheRing() {
        func boxes(chip w: CGFloat, voices n: Int, size: CGFloat) -> [(lo: CGFloat, hi: CGFloat, mid: CGFloat, segMid: CGFloat)] {
            laneStripFooterSegments(frameWidth: w, ranks: Array(1...n)).map { seg in
                let c = T.digitCentre(segmentX: seg.x, segmentWidth: seg.width, chipWidth: w, digitSize: size), half = LaneStripBandMetrics.chipLabelAdvance * size / 2
                return (c - half, c + half, c, seg.x + seg.width / 2)
            }
        }
        // a PLAY button's chip of three voices: 20 wide, 8 pt digits, segments 6 wide. Each box is half a point inside the ring, and the digits keep their order with room between them
        let tight = boxes(chip: 20, voices: 3, size: 8)
        XCTAssertEqual(tight.count, 3)
        XCTAssertGreaterThanOrEqual(tight[0].lo, T.ringW + 0.5 - 1e-9); XCTAssertLessThanOrEqual(tight[2].hi, 20 - T.ringW - 0.5 + 1e-9)
        XCTAssertEqual(tight[1].mid, 10, accuracy: 1e-9, "the middle digit is on its segment")
        XCTAssertLessThan(tight[0].hi, tight[1].lo); XCTAssertLessThan(tight[1].hi, tight[2].lo)
        // the same segments in a row's chip (12 steps on a card)
        for b in boxes(chip: 20, voices: 3, size: 8) + boxes(chip: 20, voices: 2, size: 9) + boxes(chip: 14, voices: 2, size: 8) {
            XCTAssertGreaterThanOrEqual(b.lo, T.ringW + 0.5 - 1e-9); XCTAssertLessThanOrEqual(abs(b.mid - b.segMid), 1.0, "a digit never leaves its segment's middle by more than a point")
        }
        // where there is room a digit is on its segment's middle
        for b in boxes(chip: 42, voices: 3, size: 8) + boxes(chip: 31, voices: 2, size: 8) + boxes(chip: 20, voices: 1, size: 9) { XCTAssertEqual(b.mid, b.segMid, accuracy: 1e-9) }
    }
    /// §7: a DRUM lane's rows (7.4), its number's pill and digits (7.3), its sounding band (7.2).
    func testDrumLanes() {
        for drum in [false, true] { for swap in [false, true] { for kit in [false, true] { for dm in [false, true] { for km in [false, true] {
            var l = EuclidLine(); l.laneMode = .drum; l.riffOn = drum; l.swapOn = swap; l.notesOn = kit
            let rows = T.drumRows(l, drumMaster: dm, kitMaster: km)
            XCTAssertEqual(rows.drum, drum && dm, "PLAY DRUM off, or its master, takes the DRUM's row and rail"); XCTAssertEqual(rows.kit, swap && kit && km, "PLAY KIT off, SWAP | LAYER off or the KIT's master takes the KIT's")
        } } } } }
        XCTAssertEqual([40.0, 20.0, 19.0, 16.5, 9.0].map { T.drumPillWidth(stepWidth: $0) }, [20, 20, 20, 17.5, 10], "20 wide, but never wider than the step plus 1")
        XCTAssertEqual([40.0, 18.0, 17.9, 9.0].map { T.drumDigitSize(stepWidth: $0) }, [11, 11, 10, 10], "10 pt on steps under 18 wide"); XCTAssertEqual(T.drumPillRadius, 3); XCTAssertEqual(T.drumBandH, 3)
        // the frames such a strip gets are the ones a MELODIC lane's part gets (pinned in `LaneStripTidyFramesTests`): the row's place stays, the hits grow into it
        let on = laneStripBandFrames(xs: [0, 20], columnW: 16, T: 44), off = laneStripBandFrames(xs: [0, 20], columnW: 16, T: 44, riffFrac: 1, stackFrac: 0)
        XCTAssertEqual(on.cells[0].height, 18); XCTAssertEqual(off.cells[0].height, 31); XCTAssertEqual(off.cells[0].minY, on.cells[0].minY); XCTAssertEqual(off.cells[0].maxY, 44)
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
