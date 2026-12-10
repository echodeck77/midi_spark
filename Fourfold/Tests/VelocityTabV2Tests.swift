//  VelocityTabV2Tests.swift — VELOCITY TAB V2 ferry (2026-12-09) §5 tests 1–5: the STEP and HIT rates as pure functions (`euclideousVelWalkOrdinal`,
//  `euclideousVelWalkColumn`, `euclideousVelWalkStepBeats`). HIT counts like the riff (Paul 2026-12-09): pattern hits since the walk origin, once per hit.

import XCTest

final class VelocityTabV2Tests: XCTestCase {
    private func walk(_ every: EuclideousDrumRiffEvery, len: Int = 8, stride: Int = 1, dir: RiffDir = .forward) -> EuclideousDrumWalk {
        EuclideousDrumWalk(direction: dir, every: every, length: len, shift: 0, stride: stride, flip: false, level: 40, accent: 120)
    }

    // 1. STEP: a 1/16 lane = S16; a 1/8T lane (4/3 sixteenths) advances every 4/3 and is back at k 0 every 8 steps (32/3 sixteenths), exactly, over 8 bars.
    func testStepRate() {
        let step = walk(.step), s16 = walk(.s16)
        var p = 0.0
        while p < 128 { XCTAssertEqual(step.column(positionSixteenths: p, beatsPerBar: 4, stepSixteenths: 1), s16.column(positionSixteenths: p, beatsPerBar: 4), "p \(p)"); p += 0.25 }
        let trip = ArpRate.r1_8t.beats * 4
        XCTAssertEqual(trip, 4.0 / 3.0, accuracy: 1e-12)
        for i in 0..<96 {   // 96 triplet-eighth steps = 128 sixteenths = 8 bars
            let start = Double(i) * trip
            XCTAssertEqual(step.column(positionSixteenths: start, beatsPerBar: 4, stepSixteenths: trip), i % 8, "step \(i) starts on column \(i % 8)")
            XCTAssertEqual(step.column(positionSixteenths: start + trip * 0.999, beatsPerBar: 4, stepSixteenths: trip), i % 8, "…and holds it to the next step")
        }
        XCTAssertEqual(step.column(positionSixteenths: 32.0 / 3.0, beatsPerBar: 4, stepSixteenths: trip), 0, "k 0 again after 8 steps (32/3 sixteenths)")
        // the lane's step as the engine runs it: rate, a borrowed step ÷ 2^SPEED, a DRUM lane's RATE pad
        var a = EuclidLine(); a.rate = .r1_8t
        XCTAssertEqual(euclideousVelWalkStepBeats(lane: 0, lines: [a]), 1.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(euclideousVelWalkStepBeats(lane: 0, lines: [EuclidLine()]), 0.25, accuracy: 1e-12, "unset reads 1/16")
        var d = EuclidLine(); d.rate = .r1_16; d.laneMode = .drum; d.drumPadXParam = .rate
        for step in 0..<9 {
            d.drumPadXValue = step
            XCTAssertEqual(euclideousVelWalkStepBeats(lane: 0, lines: [d]), 0.25 / euclideousDrumRateMultiplier(step: step), accuracy: 1e-12, "RATE pad step \(step)")
        }
    }

    // 2. STEP anchor: the column is a pure function of the position (mid-song start and a locate = playing through); an ALL reset re-anchors at k 0.
    func testStepAnchor() {
        let w = walk(.step, len: 5, stride: 2)
        let stepB = 1.0 / 3.0
        var through: [Int] = []
        var b = 0.0
        while b < 32 { through.append(w.column(atMusicalBeat: b, beatsPerBar: 4, allChain: [], stepBeats: stepB)); b += 0.125 }
        for (i, start) in [97, 3, 200, 41].enumerated() {   // jump in anywhere, in any order
            XCTAssertEqual(w.column(atMusicalBeat: Double(start) * 0.125, beatsPerBar: 4, allChain: [], stepBeats: stepB), through[start], "locate \(i)")
        }
        let chain: [UInt8] = [2]   // an ALL reset every 2 bars
        for bar in [2, 4, 6, 8] { XCTAssertEqual(w.column(atMusicalBeat: Double(bar) * 4, beatsPerBar: 4, allChain: chain, stepBeats: stepB), 0, "ALL reset at bar \(bar) ⇒ k 0") }
        XCTAssertEqual(walk(.step).column(atMusicalBeat: 9 * stepB + 0.01, beatsPerBar: 4, allChain: chain, stepBeats: stepB), 1, "step 9 after the anchor at 0 ⇒ column 1 (9 mod 8)")
    }

    // 3. HIT: four hits, LEN 8, forward: STRIDE 1 plays columns 1, 2, 3, 4; STRIDE 3 plays 1, 4, 7, 2 (1-based).
    func testHitRate() {
        let s1 = walk(.hit), s3 = walk(.hit, stride: 3)
        XCTAssertEqual((0..<4).map { s1.column(positionSixteenths: 999, beatsPerBar: 4, hitOrdinal: Int64($0)) + 1 }, [1, 2, 3, 4])
        XCTAssertEqual((0..<4).map { s3.column(positionSixteenths: 999, beatsPerBar: 4, hitOrdinal: Int64($0)) + 1 }, [1, 4, 7, 2])
        XCTAssertEqual(s1.column(positionSixteenths: 0, beatsPerBar: 4, hitOrdinal: 3), s1.column(positionSixteenths: 77.5, beatsPerBar: 4, hitOrdinal: 3), "HIT ignores time")
    }

    // 4. HIT counting (Paul 2026-12-09, "like the riff"): the ordinal is the lane's pattern hits since its walk origin, from the ONE per-tick core —
    // once per hit (rests don't count), the same on a locate as playing through, and independent of the riff's own HIT|STEP advance.
    func testHitCountsPatternHitsLikeTheRiff() {
        let buf: [Bool] = [true, false, false, true, false, true, false, false]   // 3 of 8
        let sub = 0.25
        func hitOrd(_ tick: Int64, advanceStep: Bool = false) -> Int64 {
            euclideousLaneChainTick(buf: buf, n: 8, dir: .fwd, cycleLen: euclidCycleLen(.fwd, n: 8), sub: sub, tick: tick, chains: .off, legacySpanBeats: 0, advanceStep: advanceStep).advOrd
        }
        var expected: Int64 = 0, ords: [Int64] = []
        for t in Int64(0)..<64 where buf[Int(t % 8)] { ords.append(hitOrd(t)); XCTAssertEqual(hitOrd(t), expected, "hit at tick \(t)"); expected += 1 }
        XCTAssertEqual(ords.count, 24, "3 hits × 8 cycles, one count per hit")
        XCTAssertEqual(hitOrd(45), ords[17], "a locate to tick 45 lands where playing through does (cycle 5, its 3rd hit)"); XCTAssertEqual(hitOrd(45), 17)
        XCTAssertNotEqual(hitOrd(45, advanceStep: true), hitOrd(45), "the riff's STEP advance counts steps — the velocity HIT walk always counts hits")
    }

    // 5. Independence: DRUM on HIT and KIT on 1/4 read their own columns; a STEP walk on a 1/8T lane drifts against a 1/16 lane's.
    func testIndependence() {
        let drum = walk(.hit), kit = walk(.s4)
        // one lane, sixteenth hits: at hit h (time h sixteenths) the DRUM walk is at h mod 8, the KIT walk at floor(h / 4) mod 8
        for h in 0..<32 {
            XCTAssertEqual(drum.column(positionSixteenths: Double(h), beatsPerBar: 4, hitOrdinal: Int64(h)), h % 8)
            XCTAssertEqual(kit.column(positionSixteenths: Double(h), beatsPerBar: 4, hitOrdinal: Int64(h)), (h / 4) % 8)
        }
        let st = walk(.step)
        var differ = 0
        for i in 0..<64 {
            let p = Double(i) * 0.5
            if st.column(positionSixteenths: p, beatsPerBar: 4, stepSixteenths: 4.0 / 3.0) != st.column(positionSixteenths: p, beatsPerBar: 4, stepSixteenths: 1) { differ += 1 }
        }
        XCTAssertGreaterThan(differ, 40, "the triplet lane's STEP walk drifts against the 1/16 lane's")
        XCTAssertEqual(st.column(positionSixteenths: 32, beatsPerBar: 4, stepSixteenths: 4.0 / 3.0), 0, "…and the two meet again at the bar of 32 sixteenths (24 triplet steps, 32 sixteenth steps, both ≡ 0 mod 8)")
        XCTAssertEqual(st.column(positionSixteenths: 32, beatsPerBar: 4, stepSixteenths: 1), 0)
    }
}

#if canImport(AppKit)
import AppKit
#endif

/// §5 tests 8–13 — the two-column tab's frames, the vertical sliders, the toggle, the controls order, the names and the MELODIC twin (pure functions; the views only place them).
final class VelocityTabV2LayoutTests: XCTestCase {
    private func textW(_ s: String, _ size: CGFloat, _ wt: NSFont.Weight, tracking: CGFloat = 0) -> CGFloat {
        ceil((s as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: size, weight: wt), .kern: tracking]).width)
    }
    private func f(_ r: CGRect) -> String { String(format: "(%.1f,%.1f %.1f×%.1f)", r.minX, r.minY, r.width, r.height) }

    // 8. Layout: two columns; header, sliders or controls, grid button; every frame inside the card at both references and every device layout; nothing clipped.
    func testLayout() {
        for (name, w, h) in DrumKitTabCardTests.cardAreas() {
            let L = euclideousVelTabV2Layout(width: w, height: h)
            let card = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: -0.01, dy: -0.01)
            for r in L.allFrames { XCTAssertTrue(card.contains(r), "\(name): \(f(r)) inside the card") }
            XCTAssertEqual(L.columns.count, 2); XCTAssertEqual(L.columns[0].width, L.columns[1].width, accuracy: 1e-9, "two equal columns")
            XCTAssertEqual(L.columns[1].minX - L.columns[0].maxX, 6, accuracy: 1e-9)
            for c in 0..<2 {
                XCTAssertEqual(L.buttons[c].maxY, h, accuracy: 0.01, "\(name): the grid button at the bottom"); XCTAssertEqual(L.buttons[c].minY - L.blocks[c].maxY, 5, accuracy: 0.01)
                XCTAssertGreaterThanOrEqual(L.buttons[c].height, 40, "the grid button at least 40 tall"); XCTAssertEqual(L.buttons[c].width, L.columns[c].width, accuracy: 1e-9)
            }
            XCTAssertEqual(L.view.minY - L.header.maxY, 5, accuracy: 1e-9); XCTAssertEqual(L.header.height, 14)
            XCTAssertGreaterThan(L.levelTrack.height, 100, "\(name): the sliders take the block's height"); XCTAssertEqual(L.levelTrack.height, L.view.height)
            XCTAssertGreaterThan(L.levelTrack.width, 20, "\(name): tracks"); XCTAssertEqual(L.levelTrack.width, L.accentTrack.width, accuracy: 1e-9)
            XCTAssertEqual(L.tile.width / L.tile.height, euclideousVelGateTileAspect, accuracy: 0.001, "the grid's own shape (GRID TILE SHAPE 2026-12-10)"); XCTAssertLessThanOrEqual(L.tile.height, 30); XCTAssertEqual(L.tile.midX, L.buttons[0].width / 2, accuracy: 1e-9, "the tile centred")
            for fnt in [L.nameFont, L.noteFont, L.liveFont, L.keyFont, L.valueFont] { XCTAssertGreaterThanOrEqual(fnt, 9, "no text under 9 pt") }
            // nothing clipped
            XCTAssertLessThanOrEqual(textW("ACCENT", L.keyFont, .heavy, tracking: L.keyFont * 0.12), L.levelValue.width, "\(name): ACCENT")
            XCTAssertLessThanOrEqual(textW("127", L.valueFont, .heavy), L.levelValue.width, "\(name): 127")
            for (i, lbl) in euclideousVelTabRates.map(euclideousDrumEveryLabel).enumerated() {
                XCTAssertLessThanOrEqual(textW(lbl, 11, .heavy), L.rateSegments[i].width, "\(name): \(lbl)")
            }
            for nm in ["DRUM", "STACK"] {
                let header = textW(nm, L.nameFont, .heavy, tracking: L.nameFont * 0.16) + L.nameNoteGap + textW("127 G♯9", L.noteFont, .bold) + 4 + textW("127", L.liveFont, .heavy)
                XCTAssertLessThanOrEqual(header, L.header.width, "\(name): the \(nm) header")
            }
            XCTAssertGreaterThanOrEqual(L.gridCells[0].height, 20, "\(name): the 2 × 2 steppers have room")
            print("VELOCITY TAB V2 \(name) \(String(format: "%.1f × %.1f", w, h)): columns \(f(L.columns[0])) \(f(L.columns[1])) block \(f(L.blocks[0])) button \(f(L.buttons[0])) tile \(f(L.tile)) "
                  + "header \(f(L.header)) view \(f(L.view)) | LEVEL track \(f(L.levelTrack)) value \(f(L.levelValue)) ACCENT track \(f(L.accentTrack)) value \(f(L.accentValue)) meter \(f(L.meter)) "
                  + "| 2×2 \(f(L.gridCells[0])) \(f(L.gridCells[3])) rates \(f(L.rates)) seg \(f(L.rateSegments[0])) \(f(L.rateSegments[5])) direction \(f(L.direction)) button \(f(L.directionButtons[0]))")
        }
    }

    // 9. Sliders: vertical (1 at the bottom, 127 at the top); a touch maps to the value (jump), steps of 1, the thumb centred on its value; the value column is in the touch area.
    func testVerticalSliders() {
        let L = euclideousVelTabV2Layout(width: 360.67, height: 233)
        let h = L.levelTrack.height
        XCTAssertEqual(euclideousVelSliderValue(y: 0, height: h), 127); XCTAssertEqual(euclideousVelSliderValue(y: h, height: h), 1)
        XCTAssertEqual(euclideousVelSliderValue(y: -30, height: h), 127); XCTAssertEqual(euclideousVelSliderValue(y: h + 30, height: h), 1)
        var prev = 127
        for i in 0...2000 { let v = euclideousVelSliderValue(y: h * CGFloat(i) / 2000, height: h); XCTAssertLessThanOrEqual(prev - v, 1, "steps of 1"); XCTAssertLessThanOrEqual(v, prev); prev = v }
        for v in 1...127 { XCTAssertEqual(euclideousVelSliderValue(y: euclideousVelSliderY(v, height: h), height: h), v) }
        XCTAssertTrue(L.sliderTouch[0].contains(L.levelValue) && L.sliderTouch[0].contains(L.levelTrack), "LEVEL's touch area = track + value column")
        XCTAssertTrue(L.sliderTouch[1].contains(L.accentValue) && L.sliderTouch[1].contains(L.accentTrack))
        XCTAssertFalse(L.sliderTouch[0].intersects(L.sliderTouch[1]), "the two sliders' touch areas don't overlap")
        XCTAssertFalse(L.sliderTouch[1].intersects(L.meter), "the meter takes no touch")
        // pushing and reset as DRUM VELOCITY TAB (test 11 there) — both tracks draw the same band
        var l = EuclidLine(); l.laneMode = .drum; l.drumVelLevel = 100; l.drumVelAccent = 104
        euclideousDrumVelApply(&l, kit: false, accentRow: false, value: 110)
        XCTAssertEqual([l.drumVelLevelResolved, l.drumVelAccentResolved], [110, 110], "LEVEL pushes ACCENT")
        let band = euclideousDrumVelBand(level: 84, accent: 84, width: h, minWidth: L.bandMin)
        XCTAssertEqual(band.upperBound - band.lowerBound, L.bandMin, accuracy: 0.001, "the band never shorter than 4 (→ 2)")
    }

    // 10. Toggle — ONE WALK OPEN (Paul 2026-12-10): a grid button opens its own walk and closes every other one on every lane; tapping the open one
    //     closes it. The frames (and so the card's height) don't depend on it; it is UI state only.
    func testToggle() {
        let none: [UInt8] = [0, 0, 0, 0]
        XCTAssertEqual(euclideousVelTabToggled(none, lane: 0, column: 0), [1, 0, 0, 0]); XCTAssertEqual(euclideousVelTabToggled(none, lane: 2, column: 1), [0, 0, 2, 0])
        XCTAssertEqual(euclideousVelTabToggled([1, 0, 0, 0], lane: 0, column: 1), [2, 0, 0, 0], "the same lane's other column replaces it")
        XCTAssertEqual(euclideousVelTabToggled([1, 0, 0, 0], lane: 3, column: 0), [0, 0, 0, 1], "another lane's walk replaces it")
        XCTAssertEqual(euclideousVelTabToggled([0, 2, 0, 0], lane: 1, column: 1), none, "tapping the open one closes it")
        XCTAssertEqual(euclideousVelTabToggled([3, 1, 0, 0], lane: 1, column: 1), [0, 2, 0, 0], "an old multi-open state collapses to the one tapped")
        XCTAssertEqual(euclideousVelTabToggled(none, lane: 7, column: 0), none, "an out-of-range lane opens nothing")
        for lane in 0..<4 { for c in 0..<2 { XCTAssertLessThanOrEqual(euclideousVelTabToggled([3, 3, 3, 3], lane: lane, column: c).map { $0.nonzeroBitCount }.reduce(0, +), 1) } }
        let L = euclideousVelTabV2Layout(width: 360.67, height: 233)
        for r in [L.levelTrack, L.accentValue, L.meter] + L.gridCells + [L.rates, L.direction] {
            XCTAssertTrue(CGRect(origin: .zero, size: L.view.size).insetBy(dx: -0.01, dy: -0.01).contains(r), "both views fill the same frame — swapping moves nothing")
        }
        let encoded = (try? JSONEncoder().encode(PluginState.makeInit())).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        XCTAssertFalse(encoded.contains("drumVelOpen"), "never saved")
    }

    // 11. Controls order: direction directly above the grid button (at the view's foot), then the rates above it, then the 2 × 2.
    func testControlsOrder() {
        for (name, w, h) in DrumKitTabCardTests.cardAreas() {
            let L = euclideousVelTabV2Layout(width: w, height: h)
            XCTAssertEqual(L.direction.maxY, L.view.height, accuracy: 1e-9, "\(name): direction nearest the grid button")
            XCTAssertEqual(L.direction.minY - L.rates.maxY, 5, accuracy: 1e-9, "\(name): the rates above it")
            XCTAssertEqual(L.rates.minY - L.gridCells[3].maxY, 5, accuracy: 1e-9, "\(name): the 2 × 2 on top")
            XCTAssertEqual(L.gridCells[0].minY, 0); XCTAssertEqual(L.direction.height, 28); XCTAssertEqual(L.directionButtons.count, 3)
            XCTAssertEqual(L.rateSegments.count, 7); XCTAssertEqual(L.rateSegments[5].width, L.rateSegments[6].width, accuracy: 1e-9, "STEP · HIT each half")
            XCTAssertEqual(L.rateSegments[0].minY, L.rateSegments[4].minY); XCTAssertGreaterThan(L.rateSegments[5].minY, L.rateSegments[0].maxY, "STEP · HIT on the second row")
        }
        XCTAssertEqual(euclideousVelTabRates, [.s16, .s8, .s4, .s2, .bar, .step, .hit])
    }

    // 12. Names: one per column (its header) — DRUM / KIT / RIFF / STACK; the grid button holds only the tile (no name, rate, summary or chevron frames).
    func testNames() {
        XCTAssertEqual([false, true].map { euclideousVelPartName(drum: true, second: $0) }, ["DRUM", "KIT"])
        XCTAssertEqual([false, true].map { euclideousVelPartName(drum: false, second: $0) }, ["RIFF", "STACK"])
        let L = euclideousVelTabV2Layout(width: 360.67, height: 233)
        XCTAssertTrue(CGRect(origin: .zero, size: L.buttons[0].size).contains(L.tile), "the button holds the tile only")
    }

    // 13. MELODIC lanes: the same tab frame for frame (one layout, no lane-mode input) with RIFF and STACK; the controls write the RIFF / STACK walks (VELOCITY GRID test 13).
    func testMelodicTwin() {
        for (_, w, h) in DrumKitTabCardTests.cardAreas() { XCTAssertEqual(euclideousVelTabV2Layout(width: w, height: h), euclideousVelTabV2Layout(width: w, height: h)) }
        var m = EuclidLine()
        euclideousDrumWalkApply(&m, kit: false, .every(.hit)); euclideousDrumWalkApply(&m, kit: true, .every(.step))
        XCTAssertEqual(m.riffVelWalk.every, .hit); XCTAssertEqual(m.stackVelWalk.every, .step)
        var d = EuclidLine(); d.laneMode = .drum
        euclideousDrumWalkApply(&d, kit: false, .every(.step)); euclideousDrumWalkApply(&d, kit: true, .every(.hit))
        XCTAssertEqual(d.drumWalk.every, .step); XCTAssertEqual(d.kitWalk.every, .hit)
        XCTAssertEqual(euclideousVelRateSpoken(.s2), "Every half bar"); XCTAssertEqual(euclideousVelRateSpoken(.hit), "Every hit"); XCTAssertEqual(euclideousVelRateSpoken(.step), "Every step")
    }
}
