//  LaneRatchetTabTests.swift — DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md) §4 and §6: the RATCH lane tab — the strip's tabs (§7 test 18), the frames (19, 20), the open state's rule (21, as far as the
//  frames say it), the ticks (23) and the words VoiceOver speaks. The views only place and paint what these functions return.

import XCTest

final class LaneRatchetTabTests: XCTestCase {
    private typealias M = LaneRatchetMetrics
    private func near(_ a: CGFloat, _ b: CGFloat, _ msg: String = "", tol: CGFloat = 0.02, file: StaticString = #filePath, line: UInt = #line) { XCTAssertEqual(a, b, accuracy: tol, msg, file: file, line: line) }
    /// Every page size the app lays out: the two references, 11-inch and 13-inch iPads both ways, a narrow split.
    private let pages: [CGSize] = [CGSize(width: 1190, height: 726), CGSize(width: 814, height: 1102), CGSize(width: 1194, height: 834), CGSize(width: 834, height: 1210), CGSize(width: 1366, height: 1024), CGSize(width: 1024, height: 1366), CGSize(width: 1032, height: 1376)]
    private func body(_ page: CGSize) -> CGSize {
        let L = euclideousPageLayout(size: page)
        return euclideousLaneCardFrames(card: L.laneBox, withBadge: false).body.size
    }

    // MARK: 18 — the strip

    func testRatchIsADrumTabAfterGate() {
        XCTAssertEqual(euclideousLaneStripOrder(answerVisible: false, drum: true).map { $0.label(drum: true) }, ["POOL", "EUCLID", "KIT", "VELOCITY", "GATE", "RATCH", "RESETS", "FILL"],
                       "eight tabs: main hides ALT and MIX in DRUM, so the ferry's ten are eight (reading 1)")
        XCTAssertEqual(euclideousLaneStripOrder(answerVisible: false).map { $0.label(drum: false) }, ["POOL", "EUCLID", "RIFF", "STACK", "VELOCITY", "GATE", "RESETS", "FILL", "ALT"], "MELODIC's strip is unchanged")
        XCTAssertEqual(EuclideousPageTab.ratch.rawValue, 11); XCTAssertEqual(EuclideousTabKind.ratch.rawValue, 11); XCTAssertEqual(EuclideousPageTab.ratch.front, .ratch)
        XCTAssertEqual(EuclideousPageTab.ratch.spokenName(drum: true), "Ratch"); XCTAssertEqual(euclideousTabAccessibilityLabel(tab: .ratch, lines: [], lane: 0), "Ratchet")
        // a remembered RATCH in a MELODIC session opens as any tab the mode lacks does: POOL
        XCTAssertEqual(euclideousVisiblePageTab(.ratch, drum: false, order: euclideousLaneStripOrder(drum: false)), .pool)
        XCTAssertEqual(euclideousVisiblePageTab(.ratch, drum: true, order: euclideousLaneStripOrder(drum: true)), .ratch)
        XCTAssertEqual(euclideousRandomStartTab(.ratch), .rhythm, "§4.10: the dice does here what it does on GATE"); XCTAssertEqual(euclideousRandomStartTab(.gate), .rhythm)
    }
    func testNoLabelTruncatesAtAnyLayout() {
        var widths: [String] = []
        for page in pages {
            let L = euclideousPageLayout(size: page)
            for tiles in [false, true] {
                let strip = euclideousLaneStripLayout(width: L.strip.width, tabCount: 8, tilesVisible: tiles)
                XCTAssertEqual(strip.segments.count, 8)
                for t in euclideousLaneStripOrder(drum: true) {
                    XCTAssertLessThanOrEqual(EuclideousLaneStripMetrics.labelWidth(t.label(drum: true).count), strip.segments[0].width - 4, "\(t.label(drum: true)) at \(page), tiles \(tiles)")
                }
                if !tiles { widths.append("\(Int(page.width))×\(Int(page.height)): \(String(format: "%.1f", strip.segments[0].width))") }
            }
        }
        print("RATCH TAB WIDTHS (8 tabs, release) " + widths.joined(separator: " · "))
    }

    // MARK: 19 — frames

    func testTheReferenceFramesAreTheFerrys() {
        let b = body(CGSize(width: 1190, height: 726))
        near(b.width, 360.67); near(b.height, 233)
        // card coordinates = body + (10, 58)
        let none = laneRatchetFrames(body: b, open: .none); XCTAssertTrue(none.fits)
        near(none.frames.drum.part.minY + 58, 65, "DRUM at y 65"); near(none.frames.kit.part.minY + 58, 183, "KIT at y 183")
        for p in [none.frames.drum, none.frames.kit] {
            near(p.part.height, 102); near(p.toggle.width, 44); near(p.toggle.height, 102); near(p.toggle.minX, 0)
            near(p.strip.minX, 48); near(p.strip.width, 264.67, "the lane strip's own width"); near(p.strip.height, 64)
            near(p.settings.minX, 316.67); near(p.settings.width, 44); near(p.settings.height, 102)
            XCTAssertEqual(p.values.count, 4); near(p.values[0].minX, 48); near(p.values[0].minY - p.part.minY, 70); near(p.values[0].height, 32); near(p.values[3].maxX - p.values[0].minX, 136.67)
            near(p.chips!.minX, 190.67); near(p.chips!.width, 122); near(p.chips!.maxX, p.strip.maxX, "the chips end with the strip")
        }
        let drum = laneRatchetFrames(body: b, open: .drum); XCTAssertTrue(drum.fits)
        near(drum.frames.drum.part.minY + 58, 65); near(drum.frames.drum.part.height, 184, "the open part is 184 tall"); near(drum.frames.kit.part.minY + 58, 261, "the slim KIT at y 261"); near(drum.frames.kit.part.height, 26)
        let kit = laneRatchetFrames(body: b, open: .kit); XCTAssertTrue(kit.fits)
        near(kit.frames.drum.part.minY + 58, 65); near(kit.frames.drum.part.height, 26); near(kit.frames.kit.part.minY + 58, 101, "the open KIT at y 101"); near(kit.frames.kit.part.height, 184)
        let o = drum.frames.drum
        near(o.toggle.height, 56); near(o.strip.height, 56); near(o.settings.height, 56)
        XCTAssertEqual(o.values.count, 5); near(o.values[0].minY - o.part.minY, 61); near(o.values[0].height, 32); near(o.values[0].minX, 48); near(o.values[4].maxX, b.width, "five equal cells to the trailing edge")
        XCTAssertEqual(o.rows.map { $0.key.minY - o.part.minY }.map { ($0 * 10).rounded() / 10 }, [98, 128, 158])
        for r in o.rows { near(r.key.height, 26); near(r.key.minX, 0); near(r.segments.minX, 48); near(r.segments.width, 208); near(r.control.minX, 262); near(r.control.maxX, b.width) }
        // a slim part keeps the toggle, the strip and the settings button, at the same x and widths, and nothing else
        let s = drum.frames.kit
        XCTAssertEqual(s.mode, .slim); XCTAssertTrue(s.values.isEmpty); XCTAssertNil(s.chips); XCTAssertTrue(s.rows.isEmpty)
        near(s.toggle.minX, 0); near(s.toggle.width, 44); near(s.strip.minX, 48); near(s.strip.width, o.strip.width); near(s.settings.minX, o.settings.minX)
    }
    func testNothingOverlapsOrLeavesTheCardAtAnyLayout() {
        var report: [String] = []
        for page in pages {
            let b = body(page)
            for open in [LaneRatchetOpen.none, .drum, .kit] {
                let r = laneRatchetFrames(body: b, open: open), name = "\(page) \(open)"
                XCTAssertTrue(r.fits, "\(name): the body \(b) is too short even with the strips at their floors")
                var rects: [CGRect] = []
                for p in [r.frames.drum, r.frames.kit] {
                    rects += [p.toggle, p.strip, p.settings] + p.values + (p.chips.map { [$0] } ?? []) + p.rows.flatMap { [$0.key, $0.segments, $0.control] }
                    XCTAssertGreaterThanOrEqual(p.strip.height, p.mode == .open ? M.openStripFloor : (p.mode == .closed ? M.closedStripFloor : M.slimH), name)
                    // a slim part's touch area reaches no other control and stays in the body
                    if p.mode == .slim { let t = p.part.insetBy(dx: 0, dy: 0).offsetBy(dx: 0, dy: -p.touchUp).union(p.part.offsetBy(dx: 0, dy: p.touchDown))
                        XCTAssertGreaterThanOrEqual(t.minY, -4.01, name); XCTAssertLessThanOrEqual(t.maxY, b.height + 10.01, name)
                        let other = p == r.frames.drum ? r.frames.kit : r.frames.drum; XCTAssertFalse(t.insetBy(dx: 0, dy: 0.01).intersects(other.part), "\(name): the slim touch area reaches the open part") }
                }
                for (i, x) in rects.enumerated() {
                    XCTAssertGreaterThanOrEqual(x.minX, -0.01, name); XCTAssertLessThanOrEqual(x.maxX, b.width + 0.01, name); XCTAssertGreaterThanOrEqual(x.minY, -0.01, name); XCTAssertLessThanOrEqual(x.maxY, b.height + 0.01, "\(name): \(x) leaves the body")
                    for y in rects[(i + 1)...] { XCTAssertFalse(x.insetBy(dx: 0.01, dy: 0.01).intersects(y), "\(name): \(x) overlaps \(y)") }
                }
                if open == .none { report.append("\(Int(page.width))×\(Int(page.height)) body \(String(format: "%.1f×%.1f", b.width, b.height)) closed strip \(String(format: "%.1f", r.frames.drum.strip.height))") }
                if open == .drum { report[report.count - 1] += " open strip \(String(format: "%.1f", r.frames.drum.strip.height))" }
            }
        }
        print("RATCH TAB FRAMES " + report.joined(separator: " · "))
        // the texts the ferry names fit their cells at the reference (10 heavy mono ≈ 6 pt a character at the cells' own sizes; the built cells print the value at 12 pt and shrink no further)
        let o = laneRatchetFrames(body: body(pages[0]), open: .drum).frames.drum
        XCTAssertGreaterThanOrEqual(o.values[3].width, 4 * 12 * 0.62 + 4, "100%"); XCTAssertGreaterThanOrEqual(o.values[4].width, 7 * 7 * 0.66 + 4, "RESTART")
        XCTAssertGreaterThanOrEqual(o.rows[1].control.width, 8 * 12 * 0.62 + 4, "RUSH 100"); XCTAssertGreaterThanOrEqual(o.rows[2].segments.width / 3, 5 * 10 * 0.62 + 4, "SWELL")
        // a short body gives up strip height first and says when that is not enough
        let short = laneRatchetFrames(body: CGSize(width: 360, height: 180), open: .none)
        near(short.frames.drum.strip.height, 37.5); XCTAssertTrue(short.fits)
        XCTAssertFalse(laneRatchetFrames(body: CGSize(width: 360, height: 150), open: .none).fits); XCTAssertFalse(laneRatchetFrames(body: CGSize(width: 360, height: 200), open: .kit).fits)
    }

    // MARK: 20 — the pattern strips line up with the lane strip

    func testThePatternStripsStartAndEndWithTheLaneStripsSteps() {
        for page in pages {
            let card = euclideousPageLayout(size: page).laneBox, c = euclideousLaneCardFrames(card: card, withBadge: false)
            for open in [LaneRatchetOpen.none, .drum, .kit] {
                let f = laneRatchetFrames(body: c.body.size, open: open).frames
                for p in [f.drum, f.kit] {
                    near(p.strip.minX + c.body.minX, c.strip.minX, "\(page)"); near(p.strip.maxX + c.body.minX, c.strip.maxX, "\(page)")
                    near(p.toggle.minX + c.body.minX, c.lead.minX, "under PLAY DRUM"); near(p.toggle.maxX + c.body.minX, c.lead.maxX); near(p.settings.minX + c.body.minX, c.trail.minX, "under PLAY KIT"); near(p.settings.maxX + c.body.minX, c.trail.maxX)
                }
            }
        }
        XCTAssertEqual(M.stripPad(steps: 8), CGSize(width: 4.5, height: 5)); XCTAssertEqual(M.stripPad(steps: 12), CGSize(width: 4.5, height: 5)); XCTAssertEqual(M.stripPad(steps: 13), CGSize(width: 2.5, height: 5))
        // the padding reaches the built strip's marks, and the built strip is untouched without it
        let r = EmitterRatchet(on: true, steps: 8, hits: 3, offset: 0, chance: 100, strikes: 3), size = CGSize(width: 264.67, height: 64)
        let built = euclideousRatchetStripV2(size: size, r: r, current: 2, expanded: false), mine = euclideousRatchetStripV2(size: size, r: r, current: 2, expanded: false, pad: M.stripPad(steps: 8))
        XCTAssertEqual(built.slots.map { $0.rect }, mine.slots.map { $0.rect }); XCTAssertEqual(built.marks.count, mine.marks.count)
        near(mine.marks[0].rect.minX - mine.slots[0].rect.minX, 4.5); near(built.marks[0].rect.minX - built.slots[0].rect.minX, 3); near(size.height - mine.marks[0].rect.maxY, 5)
    }

    // MARK: 23 — ticks

    func testTickRects() {
        let cell = CGRect(x: 100, y: 13, width: 14.67, height: 18)
        XCTAssertTrue(laneRatchetTickRects(count: 0, cell: cell, bandY: 3, bandH: 9).isEmpty); XCTAssertTrue(laneRatchetTickRects(count: 1, cell: cell, bandY: 3, bandH: 9).isEmpty, "a hit that plays once has no tick")
        for n in 2...4 {
            let t = laneRatchetTickRects(count: n, cell: cell, bandY: 3, bandH: 9)
            XCTAssertEqual(t.count, n); for r in t { near(r.width, 2); near(r.height, 5); near(r.minY, 5, "centred in the band") }
            near(t[1].minX - t[0].maxX, 1.5); near((t.first!.minX + t.last!.maxX) / 2, cell.midX, "centred on the step")
            XCTAssertLessThanOrEqual(t.last!.maxX - t.first!.minX, cell.width, "four ticks fit a 16-step lane's cell")
        }
    }
    func testTheStripsTicksAreTheEnginesForecastDrumAboveKitBelow() {
        var line = GateModesAsSavedTests.drum { $0.pulses = 8; $0.steps = 8; $0.swapOn = true; $0.swapMode = .layer; $0.swapOf = 2; $0.swapHits = 1 }
        line.drumRatch = EmitterRatchet(on: true, steps: 8, hits: 1, offset: 1, chance: 100, strikes: 3)          // the pass's last hit
        line.kitRatch = EmitterRatchet(on: true, steps: 2, hits: 1, offset: 0, chance: 100, strikes: 4)           // the kit's every second hit
        let cfg = EuclideousWalkLaneConfig(buf: [Bool](repeating: true, count: 8), n: 8, dir: .fwd, sub: 0.25)
        func ticks(_ l: EuclidLine, state: UInt64 = ~0, lap: Int64 = 0, drum: Bool = true, kit: Bool = true, kitLit: Bool = true) -> (drum: [UInt8], kit: [UInt8]) {
            laneRatchetStripTicks(cfg: cfg, line: l, lane: 1, kitLit: kitLit, state: state, lapStartTick: lap, beatsPerBar: 4, tempo: 120, drumSounds: drum, kitSounds: kit)
        }
        let t = ticks(line)
        XCTAssertEqual(t.drum, [0, 0, 0, 0, 0, 0, 0, 3]); XCTAssertEqual(t.kit, [4, 0, 0, 0, 4, 0, 0, 0], "the kit plays steps 0, 2, 4, 6 and rolls every second one")
        // none for a ratchet that is off, a part that cannot sound, a kit with no second drum, or a MELODIC lane
        var off = line; off.drumRatch?.on = false; XCTAssertEqual(ticks(off).drum, [UInt8](repeating: 0, count: 8)); XCTAssertEqual(ticks(off).kit, t.kit)
        XCTAssertEqual(ticks(line, drum: false).drum, [UInt8](repeating: 0, count: 8)); XCTAssertEqual(ticks(line, kit: false).kit, [UInt8](repeating: 0, count: 8)); XCTAssertEqual(ticks(line, kitLit: false).kit, [UInt8](repeating: 0, count: 8))
        var mel = line; mel.laneMode = .melodic; XCTAssertEqual(ticks(mel).drum, [UInt8](repeating: 0, count: 8))
        // from the engine's place: a FREE 16-step pattern is half-way through when the counter says 8 hits were counted before this pass
        var free = line; free.drumRatch = EmitterRatchet(on: true, steps: 16, hits: 1, offset: 15, chance: 100, strikes: 2); free.kitRatch = nil
        XCTAssertEqual(ticks(free).drum.filter { $0 > 0 }.count, 1); XCTAssertEqual(ticks(free).drum[1], 2, "stopped: the count starts at the pass (OFFSET 15 of 16 as built is the second step)")
        var c = LaneRatchetCounter(); let l = euclideousDrumDueLane(cfg: cfg, line: free, kitLit: true)
        for u in 0..<8 { _ = c.advance(lane: 1, l, to: Int64(u), restartBars: (0, 0), steps: (16, 2), beatsPerBar: 4) }
        XCTAssertEqual(ticks(free, state: c.packed(lane: 1), lap: 8).drum, [UInt8](repeating: 0, count: 8), "the second pass of two: this pattern's hit was in the first")
        XCTAssertEqual(LaneRatchetCounter.seeded(lane: 1, packed: c.packed(lane: 1), near: 8, l, restartBars: (0, 0), beatsPerBar: 4).count[2], 8)
        XCTAssertEqual(LaneRatchetCounter().packed(lane: 1), ~0); XCTAssertEqual(LaneRatchetCounter.seeded(lane: 1, packed: ~0, near: 8, l, restartBars: (0, 0), beatsPerBar: 4), LaneRatchetCounter())
        // none inside a fill region (bar 2 here), and the same ticks outside it
        var filled = line; filled.fillOn = true; filled.fillBars = (0..<8).map { $0 == 1 }; filled.fillSpeed = 3; filled.fillLength = 0
        XCTAssertEqual(ticks(filled, lap: 16).drum, [UInt8](repeating: 0, count: 8)); XCTAssertEqual(ticks(filled, lap: 24).drum, [UInt8](repeating: 0, count: 8)); XCTAssertEqual(ticks(filled).drum, t.drum)
    }

    // MARK: 24 — the bottom-right panel

    func testThePanelsRatchTabInADrumSession() {
        typealias T = EuclideousSeqTab
        XCTAssertEqual(T.visible(fxAvailable: true, scenesVisible: true, seqVisible: false), [.out, .ratch, .cc, .scenes], "as built"); XCTAssertEqual(T.visible(fxAvailable: true, scenesVisible: true, seqVisible: false, ratch: false), [.out, .cc, .scenes], "§5.1")
        XCTAssertEqual(T.visible(fxAvailable: true, scenesVisible: false, ratch: false), [.out, .cc], "Compact")
        // MELODIC always has it
        for on in [false, true] { for latched in [false, true] { XCTAssertTrue(euclideousPanelRatchShown(drum: false, anyEmitterOn: on, latched: latched)) } }
        // a new DRUM session has none; one with an output's ratchet on has it
        XCTAssertFalse(euclideousPanelRatchShown(drum: true, anyEmitterOn: false, latched: false)); XCTAssertTrue(euclideousPanelRatchShown(drum: true, anyEmitterOn: true, latched: false))
        // the page's latch through a session: load 3 opens with a ratchet on (a saved session, a preset, or a scene loaded in it), the last one is turned off, then another session loads
        var latch: Int? = nil
        func shown(drum: Bool, on: Bool, epoch: Int) -> Bool { latch = euclideousPanelRatchLatch(latch, drum: drum, anyEmitterOn: on, loadEpoch: epoch); return euclideousPanelRatchShown(drum: drum, anyEmitterOn: on, latched: latch == epoch) }
        XCTAssertFalse(shown(drum: true, on: false, epoch: 2), "a new DRUM session")
        XCTAssertTrue(shown(drum: true, on: true, epoch: 3), "a saved one with a ratchet on"); XCTAssertTrue(shown(drum: true, on: false, epoch: 3), "kept after the ratchet is turned off"); XCTAssertTrue(shown(drum: true, on: false, epoch: 3))
        XCTAssertFalse(shown(drum: true, on: false, epoch: 4), "until the next load")
        XCTAssertTrue(shown(drum: true, on: true, epoch: 4), "loading a scene with one on shows it"); XCTAssertTrue(shown(drum: true, on: false, epoch: 4))
        // a session switched from MELODIC with one on: shown; a MELODIC session never latches
        latch = nil; XCTAssertTrue(shown(drum: false, on: true, epoch: 5)); XCTAssertNil(latch); XCTAssertTrue(shown(drum: true, on: true, epoch: 5)); XCTAssertEqual(latch, 5)
        var set = EmitterRatchetSet(); XCTAssertFalse(set.anyOn); set[2] = EmitterRatchet(on: true, steps: 8, hits: 3, offset: 0, chance: 100, strikes: 3); XCTAssertTrue(set.anyOn)
        // §5.3 a remembered RATCH that isn't shown opens the strip's first tab
        XCTAssertEqual(euclideousShownSeqTab(.ratch, before: .out, scenes: true, ratch: false), .out); XCTAssertEqual(euclideousShownSeqTab(.ratch, before: .out, scenes: true), .ratch)
        XCTAssertEqual(euclideousShownSeqTab(.cc, before: .out, scenes: true, ratch: false), .cc); XCTAssertEqual(euclideousShownSeqTab(.scenes, before: .out, scenes: true, ratch: false), .scenes)
        XCTAssertEqual(T.visible(fxAvailable: true, scenesVisible: true, seqVisible: false, ratch: false).first, euclideousShownSeqTab(.ratch, before: .cc, scenes: true, ratch: false))
    }

    // MARK: 25 — the two ratchets travel with the lane

    func testUndoScenesPresetsAndLockCarryBothRatchets() throws {
        let a = EmitterRatchet(on: true, steps: 8, hits: 1, offset: 1, chance: 50, strikes: 4), b = EmitterRatchet(on: true, steps: 5, hits: 2, offset: 0, chance: 100, strikes: 2).toggledOn().toggledOn()
        var d = OutGridAsSavedTests.doc(drum: true, { l, i in if i == 1 { l.drumRatch = a }; if i == 2 { l.kitRatch = b } })
        // a scene holds them, and loading it puts them back; a lane with none comes back with none (nil travels as nil)
        fourfoldCaptureScene(2, in: &d)
        var edited = d; edited.euclideousLines?[1].drumRatch = nil; edited.euclideousLines?[2].kitRatch?.strikes = 3; edited.euclideousLines?[0].drumRatch = a
        XCTAssertTrue(fourfoldSceneDiffers(document: edited, from: try XCTUnwrap(edited.fourfoldScenesResolved[2])), "a ratchet edit makes the scene differ")
        XCTAssertFalse(fourfoldSceneDiffers(document: d, from: try XCTUnwrap(d.fourfoldScenesResolved[2])))
        fourfoldLoadScene(2, in: &edited)
        XCTAssertEqual(edited.euclideousLinesResolved[1].drumRatch, a); XCTAssertEqual(edited.euclideousLinesResolved[2].kitRatch, b); XCTAssertNil(edited.euclideousLinesResolved[0].drumRatch); XCTAssertNil(edited.euclideousLinesResolved[1].kitRatch)
        // a session and a user preset (the same document, encoded)
        let back = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d))))
        XCTAssertEqual(back.euclideousLinesResolved.map { $0.drumRatch }, d.euclideousLinesResolved.map { $0.drumRatch }); XCTAssertEqual(back.euclideousLinesResolved.map { $0.kitRatch }, d.euclideousLinesResolved.map { $0.kitRatch })
        XCTAssertEqual(back.fourfoldScenesResolved[2]?.lines.map { $0.drumRatch }, d.fourfoldScenesResolved[2]?.lines.map { $0.drumRatch }, "and its scenes' lanes")
        // undo: the snapshot holds whole lanes
        let undoLanes: KeyPath<EuclideousUndoSnapshot, [EuclidLine]> = \.lines; _ = undoLanes
        XCTAssertTrue(Mirror(reflecting: d.euclideousLinesResolved[1]).children.contains { $0.label == "drumRatch" }); XCTAssertTrue(Mirror(reflecting: d.euclideousLinesResolved[1]).children.contains { $0.label == "kitRatch" })
        // LOCK does not hold them, as it does not hold GATE: a lane that differs only in a ratchet is not deviated, and a locked lane's ratchet stays live through a scene load
        let blank = EuclidLine(); var only = blank; only.drumRatch = a; only.kitRatch = b
        XCTAssertFalse(euclideousLockDeviated(line: only, from: LaneLockFields(line: blank)))
        var w = blank; LaneLockFields(line: only).applied(to: &w); XCTAssertNil(w.drumRatch); XCTAssertNil(w.kitRatch)
        // a session switched to MELODIC keeps them stored, and they are there again in DRUM
        let mel = euclideousSetSessionMode(d.euclideousLinesResolved, drum: false); XCTAssertEqual(mel[1].drumRatch, a)
        XCTAssertEqual(euclideousSetSessionMode(mel, drum: true)[2].kitRatch, b)
    }

    // MARK: §4.11 — light mode

    func testTheNewColoursLightValues() {
        // The toggle's off look and the strip's hit fill are written as DARK hexes through the theme, which gives each its light value: #1D1F24 is in the theme's table; the three new ones take its lightness mirror.
        let want: [(UInt32, UInt32)] = [(0x1D1F24, fourfoldLightHex(0x1D1F24)), (0x33373F, fourfoldLightHex(0x33373F)), (0x9299A4, fourfoldLightHex(0x9299A4)), (0x2B2E36, fourfoldLightHex(0x2B2E36))]
        print("RATCH TAB LIGHT VALUES " + want.map { String(format: "#%06X -> #%06X", $0.0, $0.1) }.joined(separator: " · "))
        func luma(_ h: UInt32) -> Double { (0.2126 * Double((h >> 16) & 0xFF) + 0.7152 * Double((h >> 8) & 0xFF) + 0.0722 * Double(h & 0xFF)) / 255 }
        XCTAssertGreaterThan(luma(want[0].1), 0.8, "the off toggle's fill is a light surface"); XCTAssertGreaterThan(luma(want[3].1), 0.7, "the hit fill is a light surface")
        XCTAssertLessThan(luma(want[2].1), 0.55, "the off toggle's text is dark enough to read on it"); XCTAssertLessThan(luma(want[1].1), luma(want[0].1), "the border is darker than the fill")
        XCTAssertEqual(fourfoldLightHex(FourfoldStyle.card), FourfoldStyle.Tone.card.light, "the on toggle's base is the card")
    }

    // MARK: 22 and §6 — the flare and the words

    func testTheFlareReadsTheLanesOwnFeed() {
        func strike(_ laneRatch: UInt8, at: Double = 10) -> EuclideousPulseStrike { EuclideousPulseStrike(onsetBeat: 0, onsetAt: at, riffVel: 100, notesVel: 100, laneRatch: laneRatch) }
        let ratcheted = laneRatchetFlare(lane: 2, part: 0, strikes: [strike(0b0000_0011)], now: 10.05, scale: 1)
        XCTAssertEqual(ratcheted?.ratcheted, true); XCTAssertEqual(ratcheted?.lane, 2); XCTAssertGreaterThan(ratcheted?.f ?? 0, 0.3)
        XCTAssertNil(laneRatchetFlare(lane: 2, part: 1, strikes: [strike(0b0000_0011)], now: 10.05, scale: 1), "the kit did nothing on that hit")
        XCTAssertEqual(laneRatchetFlare(lane: 2, part: 1, strikes: [strike(0b1000_0000)], now: 10.05, scale: 1)?.ratcheted, false, "CHANCE stopped it: the missed look")
        XCTAssertNil(laneRatchetFlare(lane: 2, part: 0, strikes: [strike(0)], now: 10.05, scale: 1), "a hit that did not ratchet doesn't light")
        XCTAssertNil(laneRatchetFlare(lane: 2, part: 0, strikes: [strike(3)], now: 12, scale: 1), "gone after the built 1.5 s"); XCTAssertNil(laneRatchetFlare(lane: 2, part: 0, strikes: [strike(3)], now: 10.05, scale: 0), "PULSE off")
        XCTAssertEqual(M.offDim, 0.42)
    }
    func testVoiceOverWords() {
        XCTAssertEqual(emitterRatchetToggleLabel(output: 8 + 2), "Lane 2 drum ratchet"); XCTAssertEqual(emitterRatchetToggleLabel(output: 8 + 3), "Lane 2 kit ratchet"); XCTAssertEqual(emitterRatchetToggleValue(on: true), "on")
        XCTAssertEqual(emitterRatchetConfigLabel(output: 8 + 2), "Lane 2 drum ratchet settings"); XCTAssertEqual(emitterRatchetConfigValue(open: true), "open")
        let r = EmitterRatchet(on: true, steps: 8, hits: 3, offset: 0, chance: 75, strikes: 3)
        XCTAssertEqual(emitterRatchetStripLabel(output: 8 + 2, r, counts: nil), emitterRatchetStripLabel(output: 0, r, counts: nil).replacingOccurrences(of: "Emitter A", with: "Lane 2 drum"))
        for f in EmitterRatchetField.allCases { XCTAssertEqual(emitterRatchetCellLabel(output: 8 + 7, f, r), emitterRatchetCellLabel(output: 3, f, r).replacingOccurrences(of: "Emitter D", with: "Lane 4 kit")) }
        // the outputs' own words are what they were
        XCTAssertEqual(emitterRatchetToggleLabel(output: 0), "Ratchet on emitter A"); XCTAssertEqual(emitterRatchetConfigLabel(output: 3), "Configure emitter D"); XCTAssertEqual(emitterRatchetOwner(1), "Emitter B")
        XCTAssertEqual(laneRatchetStepSpoken(drum: 4, kit: 0), "drum ratchets 4 times"); XCTAssertEqual(laneRatchetStepSpoken(drum: 0, kit: 2), "kit ratchets 2 times"); XCTAssertEqual(laneRatchetStepSpoken(drum: 1, kit: 1), "")
        // the built value cell's edit reaches the lane's one ratchet
        let edited = laneRatchetEdited(r, owner: 8 + 5) { $0[8 + 5] = EmitterRatchetField.steps.setting(5, in: $0[8 + 5]) }
        XCTAssertEqual(edited.steps, 5); XCTAssertEqual(edited.chance, 75)
    }
}
