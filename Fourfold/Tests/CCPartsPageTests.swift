//  CCPartsPageTests.swift — CC PARTS (Docs/ferry-cc-parts.md) §8 tests 15 to 18: the page's frames at every layout, the picker, the VALUE row in both modes, the rows' part word, and §7's words.
//  The views only place what these pure functions return (`Engine/CCRows.swift`); what a finger does on the real page is in `FourfoldCCPartsUITests`.

import XCTest
#if canImport(AppKit)
import AppKit
#endif

final class CCPartsPageTests: XCTestCase {
    private typealias M = EuclideousCCPartsMetrics
    /// The width of a word in the page's heavy monospaced face, tracked.
    private func width(_ s: String, _ size: CGFloat, tracking: CGFloat = 0, weight: NSFont.Weight = .heavy) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: size, weight: weight)]).width + tracking * CGFloat(s.count)
    }
    /// Every layout the page has, as OUT's tests list them, with the CC tab's body in each.
    private static var layouts: [(name: String, body: CGSize)] {
        OutGridTests.layouts.map { ($0.name, euclideousSeqTabBodySize(panelWidth: $0.panel.width, panelHeight: $0.panel.height)) }
    }
    /// The three narrowest Compact windows give the CC tab a body 214, 284 and 318 wide. The page as built on main doesn't fit them either: its header alone is about 322 wide (back 26, power 34, the stepper 100,
    /// "ON", the emitter tile 34, "FROM", the driver tile 49 and seven gaps of 6) in a page 190, 260 and 294 wide. The new header needs 332 at its least (gaps 5, stepper 78). Reported, not solved here: §6.2 allows
    /// no smaller text, gap or stepper. Every other layout must fit.
    private static let tooNarrowAsBuilt: Set<String> = ["Compact 730", "Compact 800", "Compact 834"]
    private static let builtHeaderW: CGFloat = 26 + 34 + 100 + 12 + 34 + 25 + 49 + 7 * 6

    // MARK: test 15 — the frames at every layout

    func testTheHeaderAtEveryLayout() {
        var narrowed = 0
        for (name, body) in Self.layouts {
            let L = euclideousCCPageLayout(box: body), H = euclideousCCHeaderLayout(width: L.header.width)
            print("CC \(name): body \(String(format: "%.1f × %.1f", body.width, body.height)) header \(String(format: "%.1f", L.header.width)) gap \(String(format: "%.2f", H.gap)) space \(String(format: "%.2f", H.space)) stepper \(String(format: "%.1f", H.stepper.width)) (chevrons \(String(format: "%.1f", H.chevronW))) FROM \(String(format: "%.1f…%.1f", H.from.minX, H.from.maxX))\(H.fits ? "" : " DOES NOT FIT")")
            if Self.tooNarrowAsBuilt.contains(name) {
                XCTAssertFalse(H.fits, name); XCTAssertGreaterThan(Self.builtHeaderW, L.header.width, "\(name): the built header fitted here, so the new one must")
                XCTAssertEqual(H.stepper.width, 78); XCTAssertEqual(H.gap, 5); XCTAssertEqual(H.from.width, 91); XCTAssertEqual(H.back.minX, 0, "what doesn't fit runs past the trailing edge: back, power and the stepper stay in reach")
                continue
            }
            XCTAssertTrue(H.fits, "\(name): FROM's tile has no room even with the stepper at 78")
            // 6.2: 91 wide for all four names; the built pieces keep their sizes; in order, nothing overlaps, gaps never under 5, the stepper never under 78
            XCTAssertEqual(H.from.width, 91); XCTAssertEqual(H.back.width, 26); XCTAssertEqual(H.power.width, 34); XCTAssertEqual(H.emitter.width, 34)
            let row = [H.back, H.power, H.stepper, H.onLabel, H.emitter, H.fromLabel, H.from]
            for (a, b) in zip(row, row.dropFirst()) { XCTAssertGreaterThanOrEqual(b.minX - a.maxX, 5 - 0.001, "\(name): a gap under 5") }
            XCTAssertGreaterThanOrEqual(H.stepper.width, 78 - 0.001, name); XCTAssertLessThanOrEqual(H.stepper.width, M.stepperW + 0.001, name)
            XCTAssertLessThanOrEqual(H.from.maxX, L.header.width + 0.001, "\(name): the header runs past the page"); XCTAssertEqual(H.back.minX, 0)
            for r in row { XCTAssertEqual(r.height, 30); XCTAssertEqual(r.minY, 0) }
            // the room comes from the space after the stepper first, then the gaps, then the stepper
            if H.stepper.width < M.stepperW - 0.001 { narrowed += 1; XCTAssertEqual(H.gap, 5, accuracy: 0.001, name); XCTAssertEqual(H.space, 5, accuracy: 0.001, name) }
            if H.gap < 6 - 0.001 { XCTAssertEqual(H.space, H.gap, accuracy: 0.001, "\(name): the gaps give only after the space has") }
            XCTAssertGreaterThanOrEqual(H.chevronW, 8, "\(name): the stepper's chevrons are too narrow to hit")
            // inside FROM's tile: chip, 5, the name, the chevron at the trailing edge; every name fits at 11.5 heavy, none shrunk
            XCTAssertEqual(H.name.minX - H.chip.maxX, 5); XCTAssertEqual(H.chevron.maxX, 91 - 6)
            for n in ["RIFF", "STACK", "DRUM", "KIT"] { XCTAssertLessThanOrEqual(width(n, 11.5), H.name.width, "\(name): \(n) doesn't fit FROM's tile") }
        }
        // the words' slots hold the words (9 heavy, tracked), and a three-digit CC number its own (18 heavy in 34)
        XCTAssertLessThanOrEqual(width("CC", 9, tracking: 0.72), M.ccLabelW); XCTAssertLessThanOrEqual(width("ON", 9, tracking: 0.72), M.onLabelW); XCTAssertLessThanOrEqual(width("FROM", 9, tracking: 0.72), M.fromLabelW)
        XCTAssertLessThanOrEqual(width("119", 18), M.stepperNumberW + 0.5)
        XCTAssertEqual(M.stepperW, 101)
        print("CC header: the stepper is narrowed in \(narrowed) of \(Self.layouts.count) layouts")
        // wide enough, nothing gives: the built gaps of 6, the room after the stepper is what is left
        let wide = euclideousCCHeaderLayout(width: 500)
        XCTAssertEqual(wide.gap, 6); XCTAssertEqual(wide.stepper.width, 101); XCTAssertEqual(wide.from.maxX, 500, accuracy: 0.001); XCTAssertEqual(wide.space, 500 - 325 - 30, accuracy: 0.001)
        XCTAssertFalse(euclideousCCHeaderLayout(width: 250).fits)
    }
    func testTheValueRowAtEveryLayoutInBothModes() {
        XCTAssertEqual(euclideousCCValueChoices(drum: false).map { euclideousCCValueLabel($0, second: false) }, ["HITS", "RIFF", "VEL", "GATE", "PING", "CLIMB"])
        XCTAssertEqual(euclideousCCValueChoices(drum: false).map { euclideousCCValueLabel($0, second: true) }, ["HITS", "STACK", "VEL", "GATE", "PING", "CLIMB"], "the second reads STACK while FROM is on a stack")
        XCTAssertEqual(euclideousCCValueChoices(drum: true).map { euclideousCCValueLabel($0, second: true) }, ["HITS", "VEL", "GATE", "PING", "CLIMB"], "DRUM mode has no RIFF value")
        var tightest = CGFloat.infinity
        for (name, body) in Self.layouts where !Self.tooNarrowAsBuilt.contains(name) {
            let L = euclideousCCPageLayout(box: body)
            for drum in [false, true] {
                let labels = euclideousCCValueChoices(drum: drum).map { euclideousCCValueLabel($0, second: true) }, segs = euclideousCCValueSegments(row: L.valueRow, count: labels.count)
                XCTAssertEqual(segs.count, drum ? 5 : 6); XCTAssertEqual(segs.first!.minX, L.valueRow.minX, accuracy: 0.001); XCTAssertEqual(segs.last!.maxX, L.valueRow.maxX, accuracy: 0.001)
                for (a, b) in zip(segs, segs.dropFirst()) { XCTAssertEqual(b.minX - a.maxX, 3, accuracy: 0.001, "the built gap"); XCTAssertEqual(a.width, b.width, accuracy: 0.001, "equal segments") }
                for (l, s) in zip(labels, segs) { let room = s.width - width(l, 11, tracking: 0.6); tightest = min(tightest, room); XCTAssertGreaterThanOrEqual(room, 4, "\(name) \(drum ? "DRUM" : "MELODIC"): \(l) is cramped in its segment") }
            }
        }
        print("CC VALUE: the tightest segment leaves \(String(format: "%.1f", tightest)) pt round its word")
    }
    func testThePickerAtEveryLayout() {
        for (name, body) in Self.layouts {
            let L = euclideousCCPageLayout(box: body), P = euclideousCCPartPicker(box: body, layout: L)
            print("CC \(name): picker \(String(format: "%.1f × %.1f", P.frame.width, P.frame.height)) tiles \(String(format: "%.1f × %.1f", P.tiles[0].width, P.tiles[0].height))")
            // 6.5: under the header, down to 12 above the panel's bottom edge (the body ends 8 above it), in place of the trace, VALUE and every control
            XCTAssertEqual(P.frame.minY, L.trace.minY); XCTAssertEqual(P.frame.maxY, body.height + 8 - 12, accuracy: 0.001); XCTAssertEqual(P.frame.minX, L.pad); XCTAssertEqual(P.frame.maxX, body.width - L.pad, accuracy: 0.001)
            XCTAssertGreaterThanOrEqual(P.frame.minY, L.header.maxY)
            // eight tiles in two columns 5 apart, lanes 1 to 4 downwards, the first part on the left
            XCTAssertEqual(P.tiles.count, 8)
            for lane in 0..<4 {
                let a = P.tiles[lane * 2], b = P.tiles[lane * 2 + 1]
                XCTAssertEqual(b.minX - a.maxX, 5, accuracy: 0.001); XCTAssertEqual(a.minY, b.minY); XCTAssertEqual(a.size, b.size); XCTAssertEqual(a.minX, P.frame.minX); XCTAssertEqual(b.maxX, P.frame.maxX, accuracy: 0.001)
                if lane > 0 { XCTAssertEqual(a.minY - P.tiles[(lane - 1) * 2].maxY, 5, accuracy: 0.001) }
            }
            XCTAssertEqual(P.tiles[7].maxY, P.frame.maxY, accuracy: 0.001)
            // a tile holds its chip row and its bar without the two touching, inset 8
            let t = P.tiles[0], chip = P.chip(t), cells = P.cells(t)
            XCTAssertEqual(chip.minX, 8); XCTAssertEqual(chip.minY, 8); XCTAssertEqual(cells.minX, 8); XCTAssertEqual(cells.maxX, t.width - 8, accuracy: 0.001); XCTAssertEqual(cells.maxY, t.height - 8, accuracy: 0.001); XCTAssertEqual(cells.height, 9)
            XCTAssertGreaterThanOrEqual(cells.minY - chip.maxY, 1, "\(name): the bar touches the chip row (tile \(t.height) tall)")
            if Self.tooNarrowAsBuilt.contains(name) { continue }
            // one cell for each of the lane's steps: 2 apart, 1 above 24 steps, never a sliver
            for n in [2, 8, 16, 24, 25, 32] {
                let first = P.cell(0, of: n, in: t), second = P.cell(1, of: n, in: t), last = P.cell(n - 1, of: n, in: t)
                XCTAssertEqual(second.minX - first.maxX, n > 24 ? 1 : 2, accuracy: 0.001); XCTAssertEqual(first.minX, cells.minX); XCTAssertEqual(last.maxX, cells.maxX, accuracy: 0.001)
                XCTAssertGreaterThanOrEqual(first.width, 2, "\(name): \(n) steps make cells under 2 wide")
            }
            // the part's name (12 heavy) and, in DRUM mode, a kit of eight different notes at the trailing edge (10 bold): what doesn't fit is counted
            for n in ["RIFF", "STACK", "DRUM", "KIT"] {
                let room = t.width - 8 - (P.nameX(t) + width(n, 12) + 6)
                let text = euclideousCCTileNotes([36, 38, 42, 46, 49, 51, 100, 127], width: room, glyphW: 10 * 0.62)
                XCTAssertLessThanOrEqual(width(text, 10, weight: .bold), room + 0.5, "\(name) \(n): the note numbers run into the name"); XCTAssertFalse(text.isEmpty)
                XCTAssertGreaterThanOrEqual(room, width("36", 10, weight: .bold), "\(name): no room for even one note number beside \(n)")
            }
        }
    }
    func testNoteNumbersThatDoNotFitAreCounted() {
        let g: CGFloat = 6.2
        XCTAssertEqual(euclideousCCTileNotes([36], width: 100, glyphW: g), "36")
        XCTAssertEqual(euclideousCCTileNotes([38, 40, 42], width: 100, glyphW: g), "38 40 42")
        XCTAssertEqual(euclideousCCTileNotes([38, 40, 38, 42, 40], width: 100, glyphW: g), "38 40 42", "each number once")
        XCTAssertEqual(euclideousCCTileNotes([36, 38, 42, 46, 49, 51, 100, 127], width: 8 * g, glyphW: g), "36 38 +6"); XCTAssertEqual(euclideousCCTileNotes([36, 38, 42, 46, 49, 51, 100, 127], width: 14 * g, glyphW: g), "36 38 42 46 +4")
        XCTAssertEqual(euclideousCCTileNotes([36, 38, 42], width: 2 * g, glyphW: g), "+3"); XCTAssertEqual(euclideousCCTileNotes([], width: 50, glyphW: g), "")
        XCTAssertEqual(euclideousCCKitNotes(pool: [38, 40, 42, 44, 46, 48, 50, 52], lit: [false, true, false, true, true, false, false, false]), [40, 44, 46], "the kit's lit ones from the lowest rank up")
        // 6.4: a kit trace's numbers — one that would touch the one before it isn't drawn
        XCTAssertEqual(euclideousCCTraceNumbersShown(xs: [10, 20, 30, 60, 66, 90], widths: [12, 12, 12, 12, 12, 12]), [true, false, true, true, false, true])
        XCTAssertEqual(euclideousCCTraceNumbersShown(xs: [10, 23.5], widths: [12, 12]), [true, true])
    }
    func testTheTraceKeepsItsBuiltFramesAndGainsItsLevelLines() {
        for (name, body) in Self.layouts {
            let L = euclideousCCPageLayout(box: body)
            XCTAssertEqual(L.header.height, 30, name); XCTAssertTrue([52, 70].contains(L.trace.height), name); XCTAssertEqual(L.valueRow.height, 26, name)
            if !L.fits { print("CC \(name): four control rows don't fit even with the 52 trace (as built: `ccGridRows`)") }
        }
        let cfg = EmitterCCCfg(EmitterCC(on: true, high: 118, low: 12))
        let vel = emitterCCLevelLines(cfg: cfg, kind: .vel, span: .full), riff = emitterCCLevelLines(cfg: cfg, kind: .riff, span: .full)
        XCTAssertEqual(vel.values, [12, 47, 83, 118]); XCTAssertEqual(vel.rgb, 0x373B44); XCTAssertEqual(emitterCCLevelLines(cfg: cfg, kind: .gate, span: .full).values, [12, 47, 83, 118])
        XCTAssertEqual(riff.values.count, 8); XCTAssertEqual(riff.values.first, 12); XCTAssertEqual(riff.values.last, 118); XCTAssertEqual(riff.rgb, 0x2A2D34)
        for k in [EuclideousCCValueKind.hits, .ping, .climb] { XCTAssertTrue(emitterCCLevelLines(cfg: cfg, kind: k, span: .full).values.isEmpty) }
    }

    // MARK: test 16 — the picker's pick (the gestures are the UI test's)

    func testAPickStoresTheLaneAndThePartTogetherAndAutoIsTheFirstPart() {
        var cc = EmitterCC(on: true, ccNumber: 91, valueMode: .pingPong)
        XCTAssertNil(cc.driverLane); XCTAssertEqual(cc.partResolved, .first); XCTAssertFalse(cc.isNewOrder)
        // auto: the tile in use is the lane the routing gives, on the first part
        XCTAssertEqual(euclideousCCDriver(emitter: 1, slot: 2, driverLane: cc.driverLane, laneRoutes: SIMD4<UInt8>(1, 2, 4, 8)), 2); XCTAssertEqual(euclideousCCDriver(emitter: 1, slot: 2, driverLane: nil, laneRoutes: SIMD4<UInt8>(3, 2, 4, 8)), 3)
        cc.setFrom(lane: 2, second: true)
        XCTAssertEqual(cc.driverLane, 3); XCTAssertEqual(cc.part, .second); XCTAssertEqual(cc.partResolved, .second); XCTAssertTrue(cc.isNewOrder); XCTAssertEqual(cc.valueMode, .pingPong, "a pick changes nothing else")
        cc.setFrom(lane: 0, second: false)
        XCTAssertEqual(cc.driverLane, 1); XCTAssertEqual(cc.part, .first, "the first part is stored too: the lane and the part together")
        XCTAssertEqual(cc, EmitterCC(on: true, ccNumber: 91, valueMode: .pingPong, driverLane: 1, part: .first))
    }
    func testAValueTapSetsOrClearsTheWalkValue() {
        var cc = EmitterCC(on: true, valueMode: .riff, driverLane: 2)
        cc.setValue(.vel); XCTAssertEqual(cc.walkValue, .vel); XCTAssertEqual(cc.valueMode, .hits, "§1.2: VEL sets the mode to HITS")
        cc.setValue(.gate); XCTAssertEqual(cc.walkValue, .gate); XCTAssertEqual(cc.valueMode, .hits)
        for (c, m) in [(EmitterCCValueChoice.hits, EmitterCCValueMode.hits), (.riff, .riff), (.ping, .pingPong), (.climb, .climb)] {
            cc.setValue(.gate); cc.setValue(c); XCTAssertNil(cc.walkValue, "any other value clears it"); XCTAssertEqual(cc.valueMode, m)
        }
        XCTAssertNil(cc.part, "a VALUE tap stores no part")
        // what is lit
        for c in EmitterCCValueChoice.allCases { var x = EmitterCC(driverLane: 1); x.setValue(c); XCTAssertEqual(x.valueChoice(drum: false), c) }
        XCTAssertNil(EmitterCC(valueMode: .riff, driverLane: 1).valueChoice(drum: true), "§6.3: a slot still on RIFF in DRUM mode lights none")
        XCTAssertNil(EmitterCC(valueMode: .riff, driverLane: 1, part: .first).valueChoice(drum: true))
        XCTAssertEqual(EmitterCC(valueMode: .riff, driverLane: 1, part: .second).valueChoice(drum: true), .hits, "§3.7: a STACK slot in a DRUM session shows as HITS")
        XCTAssertEqual(EmitterCC(valueMode: .riff, driverLane: 1, part: .second).valueChoice(drum: false), .riff)
        // TO shows for VEL and GATE as it does for RIFF, and not for HITS
        XCTAssertTrue(euclideousCCVisibleControls(kind: .vel, hold: 25, ramp: 50).contains(.to)); XCTAssertTrue(euclideousCCVisibleControls(kind: .gate, hold: 25, ramp: 50).contains(.to))
        XCTAssertFalse(euclideousCCVisibleControls(kind: .hits, hold: 25, ramp: 50).contains(.to)); XCTAssertEqual(euclideousCCVisibleControls(kind: .riff, hold: 25, ramp: 50), euclideousCCVisibleControls(mode: .riff, hold: 25, ramp: 50))
        for m in EmitterCCValueMode.allCases { for h in [0, 25, 100] { XCTAssertEqual(euclideousCCVisibleControls(mode: m, hold: h, ramp: 50), euclideousCCVisibleControls(kind: euclideousCCValueKind(mode: m, walk: nil, second: false, drum: false), hold: h, ramp: 50)) } }
    }

    // MARK: test 17 — MELODIC to DRUM and back

    func testSwitchingTheModeKeepsEverySlotsLanePartAndValue() throws {
        var d = OutGridAsSavedTests.doc(drum: false)
        var set = EmitterCCSet(); var k = 0
        for c in EmitterCCValueChoice.allCases { for second in [false, true] { var cc = EmitterCC(on: true, ccNumber: 20 + k, high: 100, low: 10); cc.setFrom(lane: k % 4, second: second); cc.setValue(c); set[k] = cc; k += 1 } }
        set[12] = EmitterCC(on: true, ccNumber: 60, valueMode: .riff); set[13] = EmitterCC(on: true, ccNumber: 61, valueMode: .hits, walkValue: .gate)     // auto FROM
        d.euclideousEmitterCCs = set
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        let saved = try enc.encode(set)
        d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true)
        XCTAssertTrue(euclideousSessionIsDrum(d.euclideousLinesResolved)); XCTAssertEqual(d.euclideousEmitterCCsResolved, set, "to DRUM: nothing of a slot is touched")
        // in DRUM the same slots read DRUM | KIT, a STACK value plays and shows as HITS, a RIFF value on the first part lights none
        let stack = set[3]; XCTAssertEqual(stack.valueMode, .riff); XCTAssertEqual(stack.part, .second)
        XCTAssertEqual(euclideousCCPartName(second: stack.partResolved == .second, drum: true), "KIT"); XCTAssertEqual(stack.valueChoice(drum: true), .hits); XCTAssertNil(set[2].valueChoice(drum: true))
        XCTAssertEqual(set[5].valueChoice(drum: true), .vel); XCTAssertEqual(set[7].valueChoice(drum: true), .gate); XCTAssertEqual(set[9].valueChoice(drum: true), .ping); XCTAssertEqual(set[11].valueChoice(drum: true), .climb)
        d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: false)
        XCTAssertEqual(d.euclideousEmitterCCsResolved, set); XCTAssertEqual(try enc.encode(d.euclideousEmitterCCsResolved), saved, "and back: the stored form is the same bytes")
        XCTAssertEqual(set[3].valueChoice(drum: false), .riff, "switching back restores STACK as the value"); XCTAssertEqual(euclideousCCValueLabel(.riff, second: true), "STACK")
        // …through a save in DRUM mode too
        var drum = d; drum.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true)
        let reopened = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(drum))))
        XCTAssertEqual(reopened.euclideousEmitterCCsResolved, set)
    }

    // MARK: test 18 — the rows

    func testTheRowsShowTheWordAndAllSixteenTracesShareOneHeight() {
        XCTAssertEqual(euclideousCCRowWord(EmitterCC(driverLane: 2, part: .second), drum: false), "STACK"); XCTAssertEqual(euclideousCCRowWord(EmitterCC(driverLane: 2, part: .second), drum: true), "KIT")
        XCTAssertNil(euclideousCCRowWord(EmitterCC(driverLane: 2, part: .first), drum: false), "RIFF and DRUM add nothing"); XCTAssertNil(euclideousCCRowWord(EmitterCC(driverLane: 2), drum: true)); XCTAssertNil(euclideousCCRowWord(EmitterCC(part: .second), drum: true), "auto FROM is the first part")
        XCTAssertEqual(EuclideousCCRowsMetrics.wordFont, 9)
        for (name, body) in Self.layouts {
            for word in [false, true] {
                var heights = Set<String>(), tops = Set<String>()
                for o in 0..<4 {
                    let row = euclideousCCRowRect(o, panel: body), R = euclideousCCRowLayout(rowWidth: row.width, rowHeight: row.height)
                    for c in R.cells {
                        let s = euclideousCCCellSplit(cellSize: c.size, word: word), built = euclideousCCCellSplit(cellSize: c.size)
                        heights.insert(String(format: "%.3f", s.trace.height)); tops.insert(String(format: "%.3f", s.trace.minY))
                        XCTAssertEqual(s.number, built.number, "\(name): the number keeps its built frame"); XCTAssertEqual(s.trace.maxY, built.trace.maxY, accuracy: 0.001)
                        if word {
                            XCTAssertEqual(s.trace.minY - built.trace.minY, s.word.height, accuracy: 0.001, "the trace is lowered by the word's line"); XCTAssertGreaterThanOrEqual(s.word.minY, built.number.maxY - 0.001, "under the number")
                            XCTAssertGreaterThanOrEqual(s.word.height, 9, "\(name): the word's line is under 9 (row \(row.height) tall)"); XCTAssertGreaterThanOrEqual(s.trace.height, 8, name)
                            XCTAssertLessThanOrEqual(width("STACK", 9, weight: .bold), c.width - 4, "\(name): STACK doesn't fit the cell")
                        } else { XCTAssertEqual(s.trace, built.trace, "\(name): with no word anywhere, the cell is as built"); XCTAssertEqual(s.word, .zero) }
                    }
                }
                XCTAssertEqual(heights.count, 1, "\(name): the sixteen traces don't share one height"); XCTAssertEqual(tops.count, 1, name)
            }
        }
    }

    // MARK: §7 — VoiceOver's words

    func testTheSpokenWords() {
        XCTAssertEqual(euclideousCCFromAX(lane: 3, second: true, drum: true), "From lane 3 kit"); XCTAssertEqual(euclideousCCFromAX(lane: 1, second: false, drum: false), "From lane 1 riff")
        XCTAssertEqual(euclideousCCTileAX(lane: 3, second: true, drum: true), "Lane 3 kit"); XCTAssertEqual(euclideousCCTileAX(lane: 2, second: true, drum: false), "Lane 2 stack"); XCTAssertEqual(euclideousCCTileAX(lane: 4, second: false, drum: true), "Lane 4 drum")
        XCTAssertEqual(euclideousCCValueAX(.vel, second: false), "Velocity"); XCTAssertEqual(euclideousCCValueAX(.gate, second: true), "Gate"); XCTAssertEqual(euclideousCCValueAX(.riff, second: true), "Stack")
        XCTAssertEqual(euclideousCCValueAX(.riff, second: false), "RIFF"); XCTAssertEqual(euclideousCCValueAX(.hits, second: false), "HITS"); XCTAssertEqual(euclideousCCValueAX(.climb, second: true), "CLIMB")
        XCTAssertEqual(euclideousCCBandAX(output: 0, cc: 91, driverLane: 4, word: "KIT", on: true), "Output A, CC 91, lane 4 kit, on")
        XCTAssertEqual(euclideousCCBandAX(output: 2, cc: 7, driverLane: 1, word: "STACK", on: false), "Output C, CC 7, lane 1 stack, off")
        XCTAssertEqual(euclideousCCBandAX(output: 0, cc: 74, driverLane: 1, word: nil, on: true), euclideousCCBandAX(output: 0, cc: 74, driverLane: 1, on: true), "as built for RIFF and DRUM")
    }

    // MARK: §6.7 — the light values (the app's one mapping; printed for the report)

    func testTheNewColoursGoThroughTheThemeAndNothingIsUnderNinePoints() {
        for (n, hex) in [("name", M.nameRGB), ("notes / the rows' word", M.notesRGB), ("the word, slot off", M.wordOffRGB), ("tile", M.tileRGB), ("cell", M.cellRGB), ("playing step on a hit", M.playRGB), ("playing step", M.playRestRGB),
                         ("level lines", M.levelLineRGB), ("rank lines", M.rankLineRGB)] {
            print("CC light value: \(n) #\(String(hex, radix: 16, uppercase: true)) → #\(String(format: "%06X", fourfoldLightHex(hex)))")
        }
        for f in [M.labelFont, M.fromNameFont, M.tileNameFont, M.tileNotesFont, M.kitNoteFont, EuclideousCCRowsMetrics.wordFont] { XCTAssertGreaterThanOrEqual(f, 9) }
        XCTAssertEqual(M.fromNameFont, 11.5); XCTAssertEqual(M.tileNameFont, 12); XCTAssertEqual(M.tileNotesFont, 10); XCTAssertEqual(M.kitNoteFont, 9)
        XCTAssertEqual([M.nameRGB, M.notesRGB, M.wordOffRGB, M.tileRGB, M.cellRGB, M.playRGB, M.playRestRGB, M.levelLineRGB, M.rankLineRGB], [0xF2F4F7, 0xB4BAC4, 0x8A909A, 0x20232A, 0x2C2F36, 0xF2F4F7, 0x4A4E57, 0x373B44, 0x2A2D34])
    }
}
