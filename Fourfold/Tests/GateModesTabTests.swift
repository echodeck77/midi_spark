//  GateModesTabTests.swift — GATE ABS | REL AND OFF (Docs/ferry-gate-relative.md) §6 tests 20–22: the tabs' frames, tracks, tiles and words. The views only place these.

import XCTest

final class GateModesTabTests: XCTestCase {
    /// The ten card areas VELOCITY TAB V2's own layout test uses, and Compact with its real header.
    private var areas: [(String, CGSize)] { DrumKitTabCardTests.cardAreas().map { ($0.0, CGSize(width: $0.1, height: $0.2)) } + [("compact, real header", CGSize(width: 456, height: 192))] }
    /// Heavy monospaced glyphs are ≈ 0.62 em wide (the built rule, `euclideousGateValueFont`).
    private func fits(_ t: String, _ font: CGFloat, _ w: CGFloat) -> Bool { CGFloat(t.count) * 0.62 * font <= w + 0.01 }

    // MARK: 20 — layout

    func testNothingClipsAndNothingElseMoves() {
        var heights = ""
        for (name, a) in areas {
            let L = euclideousVelTabV2Layout(width: a.width, height: a.height), G = euclideousGateModeLayout(L), S = G.sliders
            // the switch: the column's width, over the sliders, under the header
            XCTAssertEqual(G.modeSwitch.width, L.view.width); XCTAssertGreaterThanOrEqual(G.modeSwitch.minY, L.header.maxY); XCTAssertEqual(G.modeSwitch.height, 23)
            XCTAssertEqual(G.touch.height, 44, name); XCTAssertEqual(G.touch.maxY, G.modeSwitch.maxY); XCTAssertGreaterThanOrEqual(G.touch.minY, 0, "inside the block")
            for t in S.sliderTouch { XCTAssertGreaterThanOrEqual(t.minY + L.view.minY, G.touch.maxY, "\(name): the switch's touch never covers a slider"); XCTAssertLessThanOrEqual(t.maxY, L.view.height + 0.01) }
            // the sliders take what is left; controls, buttons and blocks are the built frames
            XCTAssertEqual(S.levelTrack.height, L.levelTrack.height - 28, accuracy: 0.01); XCTAssertEqual(S.levelTrack.maxY, L.levelTrack.maxY, accuracy: 0.01)
            XCTAssertEqual([S.levelTrack.height, S.accentTrack.height, S.meter.height, S.levelValue.height], [CGFloat](repeating: S.levelTrack.height, count: 4))
            XCTAssertEqual(S.gridCells + [S.rates, S.direction, S.header, S.view, S.tile] + S.blocks + S.buttons, L.gridCells + [L.rates, L.direction, L.header, L.view, L.tile] + L.blocks + L.buttons)
            for s in G.segments { XCTAssertTrue(fits("ABS", 11, s.width)) }
            // words in the value column and the header
            let vf = euclideousGateValueFont(columnWidth: S.levelValue.width, base: S.valueFont); XCTAssertGreaterThanOrEqual(vf, 9)
            for m in EuclideousGateMode.allCases { for v in euclideousGateModeSteps(m) { XCTAssertTrue(fits(euclideousGateModeText(m, v), vf, S.levelValue.width), "\(name): \(euclideousGateModeText(m, v))") } }
            XCTAssertTrue(fits("OFF", L.valueFont, L.levelValue.width))
            let name5 = 5 * 0.62 * L.nameFont * 1.3 + L.nameNoteGap + 7 * 0.62 * L.noteFont   // "STACK" with its tracking, "127 G9"-long notes
            XCTAssertLessThanOrEqual(name5 + 5 * 0.62 * L.liveFont, L.header.width, "\(name): a five-glyph live value beside the name and note")
            // §3.5: under a fifth of every track
            for h in [L.levelTrack.height, S.levelTrack.height] { XCTAssertLessThan(euclideousOffZone / h, 0.2, "\(name): the zone is \(Int(100 * euclideousOffZone / h)) % of \(h)") }
            heights += ("GATE TAB \(name): track \(Int(L.levelTrack.height)) -> \(Int(S.levelTrack.height)) pt\n")
        }
        try? heights.write(to: GateModesRouterTests.dbgURL.deletingLastPathComponent().appendingPathComponent("gm-heights.txt"), atomically: true, encoding: .utf8)
    }

    // MARK: 21 — tracks

    private let scales: [EuclideousPairScale] = [.velocity, .mode(.abs), .mode(.rel)]
    func testEveryStepIsReachableAndThumbsStayInside() {
        for (_, a) in areas { let L = euclideousVelTabV2Layout(width: a.width, height: a.height), h = euclideousGateModeLayout(L).sliders.levelTrack.height
            for sc in scales {
                var last = CGFloat.infinity
                for i in 0...sc.top { let v = sc.value(i), y = sc.thumbY(v, height: h)
                    XCTAssertEqual(sc.step(v), i); XCTAssertGreaterThanOrEqual(y, 0); XCTAssertLessThanOrEqual(y, h - euclideousOffZone + 0.01, "a value's thumb is never in the zone"); XCTAssertLessThan(y, last, "\(sc) \(v)"); last = y }
                XCTAssertEqual(sc.thumbY(sc.value(0), height: h), h - euclideousOffZone, accuracy: 0.01, "the lowest value sits directly above the zone"); XCTAssertEqual(sc.thumbY(sc.value(sc.top), height: h), 0, accuracy: 0.01)
                // a touch: the two ends, OFF and back; LONG and MAX never go OFF
                XCTAssertEqual(sc.step(y: -50, height: h, high: false), sc.top); XCTAssertEqual(sc.step(y: h - euclideousOffZone, height: h, high: false), 0)
                for y in [h - 14, h - 8, h, h + 90] { XCTAssertNil(sc.step(y: y, height: h, high: false)); XCTAssertEqual(sc.step(y: y, height: h, high: true), 0) }
                XCTAssertEqual(sc.thumbY(0, height: h), h - euclideousOffZone / 2)
            }
        }
        // on a tall track every step can be landed on
        for sc in scales { var seen = Set<Int>(); for y in stride(from: 0.0, through: 1984, by: 0.5) { if let s = sc.step(y: CGFloat(y), height: 2000, high: true) { seen.insert(s) } }; XCTAssertEqual(seen.count, sc.top + 1, "\(sc)") }
    }
    func testTheScales() {
        let rel = EuclideousPairScale.mode(.rel), abs = EuclideousPairScale.mode(.abs)
        XCTAssertEqual(rel.fraction(100), 0.5); XCTAssertEqual(rel.fraction(52.5), 0.25, accuracy: 1e-9); XCTAssertEqual(rel.fraction(250), 0.75); XCTAssertEqual(rel.y(100, height: 116), 50, accuracy: 0.01, "100 % in the middle of the range")
        XCTAssertEqual(abs.fraction(1), 0); XCTAssertEqual(abs.fraction(5000), 1); XCTAssertEqual(abs.fraction(sqrt(5000)), 0.5, accuracy: 1e-9)
    }
    func testBandAndMeter() {
        for sc in scales { let h: CGFloat = 128, lo = sc.value(sc.top / 4), hi = sc.value(sc.top / 2), b = sc.band(low: lo, high: hi, height: h)
            XCTAssertEqual(b.lowerBound, h - sc.y(Double(lo), height: h), accuracy: 0.01); XCTAssertEqual(b.upperBound, h - sc.y(Double(hi), height: h), accuracy: 0.01)
            let o = sc.band(low: 0, high: hi, height: h); XCTAssertEqual(o.lowerBound, 0, "OFF: from the track's bottom"); XCTAssertEqual(o.upperBound, b.upperBound, accuracy: 0.01)
            let f = sc.band(low: hi, high: hi, height: h); XCTAssertEqual(f.upperBound - f.lowerBound, 2, accuracy: 0.01)
            XCTAssertEqual(sc.meterHeight(Double(hi), height: h), b.upperBound, accuracy: 0.01, "the meter reaches the value's own place"); XCTAssertEqual(sc.meterHeight(0, height: h), 0) }
    }

    // MARK: 22 — tiles

    func testTilesWithOff() {
        for flip in [false, true] { for g in 1...4 {
            XCTAssertEqual(euclideousTileLevel(g, flip: flip, off: false), g); let row = flip ? 5 - g : g, l = euclideousTileLevel(g, flip: flip, off: true); XCTAssertEqual(l, row == 1 ? 0 : g)
            if row == 1 { for r in 1...4 { for gate in [false, true] { XCTAssertEqual(euclideousVelGateCellLook(row: r, level: l, gate: gate).rgb, EuclideousVelGatePanelMetrics.unlit); XCTAssertNil(euclideousGateLengthLine(row: r, level: l, cell: CGSize(width: 10, height: 6))) } } }
        } }
    }

    // MARK: 23 — the strip

    func testTheStripDimsOnlyTheWithheldPart() {
        typealias O = EuclideousStripOff
        let r = O(riffDue: true, riffOff: true, stackDue: true, stackOff: false); XCTAssertTrue(r.riff); XCTAssertFalse(r.stack); XCTAssertFalse(r.silent, "the stack plays: the hit stays lit")
        let k = O(riffDue: true, riffOff: false, stackDue: true, stackOff: true, drumPitch: 36, kitPitch: 42); XCTAssertNil(k.drumPitch); XCTAssertEqual(k.kitPitch, 42); XCTAssertFalse(k.silent)
        XCTAssertTrue(O(riffDue: true, riffOff: true, stackDue: true, stackOff: true).silent); XCTAssertTrue(O(riffDue: true, riffOff: true).silent, "nothing else is due there")
        let rest = O(riffDue: false, riffOff: true, stackDue: false, stackOff: true); XCTAssertEqual(rest, O(), "no note there: nothing is withheld")
    }

    // MARK: words and live values

    func testWords() {
        XCTAssertEqual([30, 125, 975, 1000, 1500, 5000, 0].map { euclideousGateModeText(.abs, $0) }, ["30ms", "125ms", "975ms", "1s", "1.5s", "5s", "OFF"]); XCTAssertEqual([50, 400, 0].map { euclideousGateModeText(.rel, $0) }, ["50%", "400%", "OFF"])
        XCTAssertEqual([1, 125, 1000, 1500, 0].map { euclideousGateModeSpoken(.abs, $0) }, ["1 millisecond", "125 milliseconds", "1 second", "1.5 seconds", "off"]); XCTAssertEqual(euclideousGateModeSpoken(.rel, 50), "50 percent")
        var w = SIMD8<UInt32>(repeating: 0); w[0] = 2 << 24 | 83; w[1] = 3 << 24 | 83; w[2] = 1 << 24 | 1500
        func say(_ lane: Int, _ second: Bool, off: UInt8 = 0, gate: Bool = true) -> String? { let l = EuclideousLivePart(length: w, offParts: off, lane: lane, second: second); return euclideousLiveSpoken(part: second ? "Stack" : "Riff", gate: gate, live: l, ring: l.ring) }
        XCTAssertEqual(say(0, false), "Riff gate 83 percent"); XCTAssertEqual(say(0, true), "Stack gate let ring"); XCTAssertEqual(say(1, false), "Riff gate 1.5 seconds"); XCTAssertNil(say(2, false))
        XCTAssertEqual(say(0, false, off: 1), "Riff gate off"); XCTAssertEqual(say(0, false, off: 1, gate: false), "Riff velocity off")
    }
    /// The rolls' coming notes use the engine's gap.
    func testTheDisplayGapIsTheEnginesGap() {
        let l = GateModesAsSavedTests.melodic { $0.pulses = 5; $0.steps = 8; $0.riffOnRest = .tie }
        let c = euclideousWalkLaneConfig(lane: 0, lines: [l], cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8)
        guard let c else { return XCTFail() }
        let hits: [Double] = (0..<8).filter { c.buf[$0] }.map { Double($0) } + [8.0]
        for (a, b) in zip(hits, hits.dropFirst()) { let g = euclideousDisplayPartGap(cfg: c, line: l, lane: 0, second: false, onset: a * 0.25, ranks: [1, 2, 3, 4, 5, 6, 7, 8], poly: nil, kitLit: false); XCTAssertEqual(g.tied, 0); XCTAssertEqual(g.gap, (b - a) * 0.25, accuracy: 1e-9) }
    }

    /// Paul 2026-12-22: SHORT / MIN at the very bottom (OFF), LONG / MAX half way, the range dragged up: both move. (The ferry's §3.6 moved the high one alone.)
    func testARangeDraggedUpFromOffLiftsBothEnds() {
        for m in EuclideousGateMode.allCases {
            let a = euclideousGateModeSteps(m), mid = a.count / 2
            func shifted(_ d: Int) -> (short: Int, long: Int) { euclideousGateModeShifted(m, short: 0, long: a[mid], bySteps: d) }
            XCTAssertTrue(shifted(1) == (a[0], a[mid + 1]), "the first step leaves OFF"); XCTAssertTrue(shifted(4) == (a[3], a[mid + 4]))
            XCTAssertTrue(shifted(0) == (0, a[mid]), "back where it began: OFF again"); XCTAssertTrue(shifted(-3) == (0, a[mid - 3]), "down: the high one alone")
            let top = shifted(999), room = a.count - 1 - mid; XCTAssertTrue(top == (a[room - 1], a[a.count - 1]), "stops at the top, its size kept")
        }
        for drum in [false, true] { for kit in [false, true] {
            var l = EuclidLine(); l.laneMode = drum ? .drum : .melodic
            let p = EuclideousGatePart.of(drum: drum, second: kit)
            func now() -> [Int] { let w = drum ? (kit ? (l.kitVelLevelResolved, l.kitVelAccentResolved) : (l.drumVelLevelResolved, l.drumVelAccentResolved)) : (kit ? (l.stackVelLevelResolved, l.stackVelAccentResolved) : (l.riffVelLevelResolved, l.riffVelAccentResolved))
                return [l.velOff(p) ? 0 : w.0, w.1] }
            euclideousDrumVelSetRange(&l, kit: kit, level: 30, accent: 64); euclideousVelSliderApply(&l, kit: kit, accentRow: false, value: 0); XCTAssertEqual(now(), [0, 64])
            // one drag: up, past the top, back to the start, below it
            for (d, want) in [(1, [1, 65]), (20, [20, 84]), (500, [63, 127]), (0, [0, 64]), (-10, [0, 54]), (5, [5, 69])] { euclideousDrumVelShift(&l, kit: kit, lo: 0, hi: 64, by: d); XCTAssertEqual(now(), want, "drum \(drum) kit \(kit) by \(d)") }
        } }
    }
}
