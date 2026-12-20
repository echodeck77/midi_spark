//  FourfoldSeqModeLayoutTests.swift
//  SEQ MODE (Docs/ferry-seq-mode.md, amendment 1) §2–§4, §8 — the editor's frames, the ribbon, the SCENES grid in the riff panel's place, what a tap does, and the words. Test numbers are the ferry's
//  §9 and the amendment's §E.

import XCTest

final class FourfoldSeqModeLayoutTests: XCTestCase {
    private typealias M = FourfoldSeqModeLayout
    private typealias T = FourfoldSeqModeText
    private static let sizes = FourfoldSeqPlayTests.sizes
    private func state(_ rows: [(scene: Int, bars: Int, next: Int?)?], filled: [Int] = Array(0..<16)) -> FourfoldSeqTabState {
        var d = FourfoldScenesTests.fresh()
        for s in filled { fourfoldCaptureScene(s, in: &d) }
        var b = FourfoldSeqBoxes()
        for (i, x) in rows.enumerated() { b[i] = x.map { FourfoldSeqBox(scene: $0.scene, bars: $0.bars, next: $0.next) } }
        d.fourfoldSeqBoxes = b
        return FourfoldSeqTabState(document: d)
    }

    /// Test 4: rows are two digits everywhere; a next reads "→ 03".
    func testDigits() {
        XCTAssertEqual([0, 8, 15].map(T.digits), ["01", "09", "16"]); XCTAssertEqual(T.arrow(2), "→ 03"); XCTAssertEqual(T.noRow, "--")
        XCTAssertEqual([T.part(drum: false, second: false), T.part(drum: false, second: true), T.part(drum: true, second: false), T.part(drum: true, second: true)], ["RIFF", "STACK", "DRUM", "KIT"])
    }
    /// Test 5: rows of 8, 6 and 4 bars in a 600-wide ribbon draw 264, 198 and 132 wide; none is under 18; sixteen fit the ribbon at every FULL size.
    func testRibbon() {
        let seg = FourfoldSeqModeRibbon.segments([(0, 8), (1, 6), (2, 4)], width: 600)
        XCTAssertEqual(seg.map { $0.width }, [264, 198, 132]); XCTAssertEqual(seg.map { $0.x }, [0, 267, 468])
        let many = FourfoldSeqModeRibbon.segments((0..<16).map { ($0, $0 == 0 ? 64 : 1) }, width: 400)
        XCTAssertTrue(many.allSatisfy { $0.width >= 18 - 1e-9 }); XCTAssertEqual(many.last!.x + many.last!.width, 400, accuracy: 1e-6)
        XCTAssertEqual(FourfoldSeqModeRibbon.mark(row: 3, next: nil), ""); XCTAssertEqual(FourfoldSeqModeRibbon.mark(row: 3, next: 3), "∞"); XCTAssertEqual(FourfoldSeqModeRibbon.mark(row: 3, next: 0), "↩\u{FE0E}")
        XCTAssertFalse(FourfoldSeqModeRibbon.markFits("↩\u{FE0E}", width: 18), "a mark is left out of a segment too narrow for it"); XCTAssertTrue(FourfoldSeqModeRibbon.markFits("∞", width: 40))
        let d = FourfoldSeqModeRibbon.digits(width: 30, height: 44), bar = FourfoldSeqModeRibbon.bar(width: 30, height: 44)
        XCTAssertEqual(bar.height, 8); XCTAssertGreaterThanOrEqual(bar.minY, d.maxY); XCTAssertEqual(d.minY, 44 - bar.maxY, accuracy: 1e-9, "the pair is centred")
    }
    /// Tests 6 and 16: every frame at every FULL size — nothing clipped, nothing under 44 pt, the PLAY button at least 120 wide; sixteen rows of 56, with a part row at the list's foot.
    func testFramesAtEveryFullSize() {
        for (name, size) in Self.sizes {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize), block = page.lanes[0].union(page.lanes[3]).size
            let L = FourfoldSeqModeLayout(size: block), area = CGRect(origin: .zero, size: block).insetBy(dx: 12 - 0.01, dy: 12 - 0.01)
            print("SEQ MODE \(name): block \(block) list \(L.list.size) rows shown \(L.rowsShown) inspector \(L.inspector.width) length \(L.lengthPill.width) value \(L.value.width) strip \(L.strips[0].height) play \(L.plays[0].width) ribbon \(L.ribbon.width) floors \(L.floors)")
            // Amendment 1 B1 asks that a part row shows at the list's foot. It does at both references (9.5 and 9.52 rows); on the 13-inch Air in portrait the list shows 9.96 rows — flagged, never clamped.
            XCTAssertEqual(L.floors.filter { $0 != .wholeRows }, [], name); XCTAssertEqual(L.floors.contains(.wholeRows), name == "Air 13 portrait", "\(name): \(L.rowsShown) rows show")
            for r in [L.back, L.title, L.ribbon, L.list, L.rule, L.inspector, L.rowKey, L.rowDigits, L.playFrom, L.insert, L.remove, L.clear, L.lengthKey, L.lengthPill, L.nextKey, L.nextPill] + L.strips + L.rails + L.froms + L.plays + L.tokens.flatMap({ $0 }) {
                XCTAssertTrue(area.contains(r), "\(name) \(r)")
            }
            // §3.1, §3.3: a 44-tall top line; 10 down, the list 312 wide, a hairline, the inspector with 16 of leading padding
            XCTAssertEqual(L.back, CGRect(x: 12, y: 12, width: 44, height: 44)); XCTAssertEqual(L.ribbon.maxX, block.width - 12, accuracy: 1e-9)
            XCTAssertEqual(L.list.minY, 66); XCTAssertEqual(L.list.width, 312); XCTAssertEqual(L.rule.width, 1); XCTAssertEqual(L.inspector.minX - L.rule.maxX, 16); XCTAssertEqual(L.list.maxY, block.height - 12, accuracy: 1e-9)
            // §3.4, amendment 1 B1: sixteen rows of 56 (content 896); the list shows a part row at its foot
            XCTAssertEqual(M.rowH, 56); XCTAssertEqual(M.contentH, 896); XCTAssertEqual(M.rowFrame(15).maxY, 896)
            // §3.5: line 1 is 46 tall, four 44 × 44 icons trailing
            XCTAssertEqual([L.playFrom, L.insert, L.remove, L.clear].map { $0.size }, Array(repeating: CGSize(width: 44, height: 44), count: 4)); XCTAssertEqual(L.clear.maxX, L.inspector.maxX, accuracy: 1e-9)
            XCTAssertEqual(L.insert.minX, L.playFrom.maxX, accuracy: 1e-9); XCTAssertGreaterThanOrEqual(L.playFrom.minX, L.rowDigits.maxX)
            // §3.6: 6 below, LENGTH taking the spare width and NEXT 112, 10 apart, each a key over a 44-tall pill
            XCTAssertEqual(L.lengthKey.minY - (L.list.minY + 46), 6, accuracy: 1e-9); XCTAssertEqual(L.nextPill.size, CGSize(width: 112, height: 44)); XCTAssertEqual(L.nextPill.minX - L.lengthPill.maxX, 10, accuracy: 1e-9)
            XCTAssertEqual([L.half.width, L.minus.width, L.plus.width, L.double.width], [48, 44, 44, 48]); XCTAssertEqual(L.half.minX, L.lengthPill.minX); XCTAssertEqual(L.double.maxX, L.lengthPill.maxX, accuracy: 1e-9)
            XCTAssertEqual(L.minus.minX, L.half.maxX); XCTAssertEqual(L.value.minX, L.minus.maxX); XCTAssertEqual(L.plus.minX, L.value.maxX, accuracy: 1e-9); XCTAssertGreaterThanOrEqual(L.lengthPill.minY, L.lengthKey.maxY)
            // §3.7: 12 below, four equal strips; a rail 3 × 72, 10, the FROM place 56 × 72, 10, two part lines 44 tall and 2 apart, each a PLAY button and four 44 × 44 token targets
            XCTAssertEqual(L.strips[0].minY - L.lengthPill.maxY, 12, accuracy: 1e-9); XCTAssertEqual(L.strips[3].maxY, L.inspector.maxY, accuracy: 1e-6)
            for lane in 0..<4 {
                let s = L.strips[lane], a = L.plays[2 * lane], b = L.plays[2 * lane + 1]
                XCTAssertEqual(s.height, L.strips[0].height, accuracy: 1e-9); XCTAssertEqual(L.rails[lane].size, CGSize(width: 3, height: 72)); XCTAssertEqual(L.froms[lane].size, CGSize(width: 56, height: 72))
                XCTAssertEqual(L.froms[lane].minX - L.rails[lane].maxX, 10); XCTAssertEqual(a.minX - L.froms[lane].maxX, 10); XCTAssertEqual(b.minY - a.maxY, 2, accuracy: 1e-9); XCTAssertEqual(a.height, 44)
                XCTAssertTrue(s.insetBy(dx: -0.01, dy: -0.01).contains(a.union(b)), "\(name): lane \(lane + 1)'s two lines sit inside its strip")
                XCTAssertEqual(L.tokens[2 * lane].map { $0.size }, Array(repeating: CGSize(width: 44, height: 44), count: 4)); XCTAssertEqual(L.tokens[2 * lane][0].minX, a.maxX, accuracy: 1e-9)
                XCTAssertEqual(L.tokens[2 * lane][3].maxX, s.maxX, accuracy: 1e-9); XCTAssertGreaterThanOrEqual(a.width, 120, "\(name): the PLAY button")
            }
            // inside a row: the digits right-aligned in 40; the slot map (squares 6, gaps 2); the thumbnail 96 wide; the length at the right with a next under it — none over another
            let map = M.rowMap(), thumb = M.rowThumb(), len = M.rowLength("64", hasNext: true), nx = M.rowNext(T.arrow(15), bars: "64"), rowIn = CGRect(x: 0, y: 0, width: 312, height: 56)
            for r in [map, thumb, len.number, len.word, nx] { XCTAssertTrue(rowIn.insetBy(dx: 0, dy: 3).contains(r), "\(name) \(r)") }
            XCTAssertEqual(map.minX, 50); XCTAssertEqual(map.width, 30); XCTAssertEqual(thumb.minX - map.maxX, 10); XCTAssertEqual(thumb.width, 96); XCTAssertEqual(len.word.maxX, 300); XCTAssertEqual(nx.maxX, 300)
            XCTAssertGreaterThanOrEqual(min(len.number.minX, nx.minX), thumb.maxX + 6); XCTAssertGreaterThanOrEqual(nx.minY, len.number.maxY)
            XCTAssertEqual(M.rowMapSquares()[1].minX - M.rowMapSquares()[0].maxX, 2, accuracy: 1e-9); XCTAssertEqual(M.rowMapSquares()[0].width, 6); XCTAssertEqual(FourfoldSceneThumbMetrics.seqMode.rowH, 5, "bars 5 tall")
            // §4: the SCENES grid in the riff panel's frame — a 30-tall bar, 8, a 4 × 4 of tiles 6 apart, filling the panel inside 12 of padding
            let g = FourfoldSeqGridLayout(size: page.riff.size), gIn = CGRect(origin: .zero, size: page.riff.size).insetBy(dx: 12 - 0.01, dy: 12 - 0.01)
            print("SEQ GRID \(name): panel \(page.riff.size) tile \(g.tiles[0].size)")
            XCTAssertEqual(g.floors, [], name)
            for r in [g.bar, g.cross] + g.tiles { XCTAssertTrue(gIn.contains(r), "\(name) \(r)") }
            XCTAssertEqual(g.bar.height, 30); XCTAssertEqual(g.cross.size, CGSize(width: 44, height: 30), "44 × 30, accepted (D17)"); XCTAssertEqual(g.tiles[0].minY - g.bar.maxY, 8)
            XCTAssertEqual(g.tiles[1].minX - g.tiles[0].maxX, 6, accuracy: 1e-9); XCTAssertEqual(g.tiles[4].minY - g.tiles[0].maxY, 6, accuracy: 1e-9); XCTAssertEqual(g.tiles[15].maxX, page.riff.width - 12, accuracy: 1e-9)
            XCTAssertEqual(g.tiles[15].maxY, page.riff.height - 12, accuracy: 1e-9)
            let th = FourfoldSeqGridLayout.thumb(in: g.tiles[0].size); XCTAssertTrue(CGRect(origin: .zero, size: g.tiles[0].size).insetBy(dx: 4, dy: 4).contains(th), "\(name): the tile's thumbnail")
            // SEQ MODE §1.4: the SCENES tab's settings row is its three items again, across the whole row
            let body = euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height), sc = FourfoldScenesLayout(body: body, rec: false)
            XCTAssertEqual(sc.floors, [], name); XCTAssertEqual(sc.revertRect.maxX, sc.slots[3].maxX, accuracy: 1e-9); XCTAssertEqual(sc.recRect.width, 0); XCTAssertEqual(sc.slots, FourfoldScenesLayout(body: body).slots)
        }
        // the reference frames (the reply, section 3; amendment 1 B1): the list is 532 tall and shows nine and a half rows
        let ref = FourfoldSeqModeLayout(size: CGSize(width: 2 * (1190.0 - 48) / 3 + 8, height: 610))
        XCTAssertEqual(ref.list.height, 532); XCTAssertEqual(ref.rowsShown, 9.5); XCTAssertEqual(ref.inspector.width, 416.33, accuracy: 0.01); XCTAssertEqual(ref.plays[0].width, 161.33, accuracy: 0.01)
        // too small is flagged, never clamped
        XCTAssertTrue(FourfoldSeqModeLayout(size: CGSize(width: 560, height: 420)).floors.contains { if case .playUnder120 = $0 { return true }; return false })
    }
    /// Test 19 (A1) and the reply's 3.5: a row whose next is itself reads LOOP; the list shows nothing for the following row; NEXT names the row the walk really plays.
    func testNextAndLoop() {
        let s = state([(0, 4, nil), (1, 8, 1), (2, 4, 0), nil, (3, 2, nil), (9, 2, nil), (4, 2, 3)], filled: Array(0..<8))
        XCTAssertEqual(fourfoldSeqModeNext(1, s), .loop); XCTAssertEqual(fourfoldSeqModeNext(1, s).listText, "LOOP"); XCTAssertEqual(fourfoldSeqModeNext(1, s).pillText, "LOOP")
        XCTAssertEqual(fourfoldSeqModeNext(0, s).listText, ""); XCTAssertEqual(fourfoldSeqModeNext(0, s).pillText, "→ 02")
        XCTAssertEqual(fourfoldSeqModeNext(2, s).listText, "→ 01"); XCTAssertEqual(fourfoldSeqModeNext(2, s).pillText, "→ 01")
        XCTAssertEqual(fourfoldSeqModeNext(4, s).pillText, "→ 07", "row 6's scene slot is empty: it is skipped"); XCTAssertEqual(fourfoldSeqModeNext(6, s).pillText, "→ 05", "a jump to an empty row lands on the next that plays")
        XCTAssertEqual(fourfoldSeqModeNext(6, s).listText, "→ 05")
        let last = state([(0, 4, nil), (1, 4, nil)]); XCTAssertEqual(fourfoldSeqModeNext(1, last).pillText, "→ 01", "after the last filled row the walk goes back to the first")
        XCTAssertFalse([s, last].flatMap { st in (0..<16).map { fourfoldSeqModeNext($0, st).listText + fourfoldSeqModeNext($0, st).pillText } }.contains { $0.contains("HOLD") }, "HOLD is the latch button only")
        // §8.1, §8.2
        XCTAssertEqual(FourfoldSeqModeAX.row(6), "Row 7"); XCTAssertEqual(FourfoldSeqModeAX.rowValue(0, s), "scene 1, 4 bars, then row 2"); XCTAssertEqual(FourfoldSeqModeAX.rowValue(1, s), "scene 2, 8 bars, loops")
        XCTAssertEqual(FourfoldSeqModeAX.rowValue(3, s), "empty"); XCTAssertEqual(FourfoldSeqModeAX.nextValue(1, s, choosing: false), "loop"); XCTAssertEqual(FourfoldSeqModeAX.nextValue(0, s, choosing: false), "row 2")
        var p = s; p.playing = .init(box: 0, scene: 0, startBar: 0, endBar: 4); XCTAssertEqual(FourfoldSeqModeAX.rowValue(0, p), "scene 1, 4 bars, then row 2, playing")
        XCTAssertEqual(FourfoldSeqModeAX.playFrom(6), "Play from row 7"); XCTAssertEqual([FourfoldSeqModeAX.insert, FourfoldSeqModeAX.remove, FourfoldSeqModeAX.clear, FourfoldSeqModeAX.length, FourfoldSeqModeAX.halve, FourfoldSeqModeAX.double],
                                                                                         ["Insert row", "Remove row", "Clear row", "Length", "Halve", "Double"])
        XCTAssertEqual(FourfoldSeqModeAX.play(part: 0, drum: false), "Play riff, lane 1"); XCTAssertEqual(FourfoldSeqModeAX.play(part: 3, drum: true), "Play kit, lane 2")
        XCTAssertEqual(FourfoldSeqModeAX.outputs(part: 0, drum: false), "Lane 1 riff outputs"); XCTAssertEqual(FourfoldSeqModeAX.output(3), "Output D"); XCTAssertEqual(FourfoldSeqModeAX.onOff(true, held: true), "on, held by header")
    }
    /// Tests 13 and 20, as the inspector shows them: a row's parts — its value, whether it has anything to play, the scene's routing, and the dot under a token.
    func testTheInspectorsParts() {
        var d = FourfoldScenesTests.fresh()
        var lines = d.euclideousLinesResolved
        for i in lines.indices { lines[i].laneMode = .melodic; lines[i].riffOn = true; lines[i].notesOn = true; lines[i].riffOutMask = nil; lines[i].notesOutMask = nil; lines[i].litNotes = i == 3 ? 0 : 0b11; lines[i].topLit = false; lines[i].top2Lit = false }
        d.euclideousLines = lines
        var mutes = EuclideousOutputMutes(); mutes[2] = mutes[2].toggledFull(); d.euclideousOutputMutes = mutes
        fourfoldCaptureScene(0, in: &d)
        var box = FourfoldSeqBox(scene: 0); box.play.setPlays(0, false); box.play.setMask(3, 0b0110)
        var b = FourfoldSeqBoxes(); b[0] = box; d.fourfoldSeqBoxes = b
        let look = FourfoldSeqTabState(document: d).boxes[0]
        XCTAssertEqual(look.play, box.play); XCTAssertEqual(look.muted, [false, false, true, false], "the row's own scene's muted outputs")
        XCTAssertFalse(look.parts[0].plays); XCTAssertTrue(look.parts[1].plays); XCTAssertTrue(look.parts[2].plays); XCTAssertTrue(look.parts[0].can)
        XCTAssertFalse(look.parts[7].can, "lane 4's STACK has no note lit: nothing to turn on"); XCTAssertFalse(look.parts[7].plays)
        XCTAssertEqual(look.parts[3].mask, 0b0110); XCTAssertEqual(look.parts[3].sceneMask, 0b0010); XCTAssertEqual(look.parts[2].mask, 0b0010)
        XCTAssertEqual((0..<4).map { look.parts[3].sceneDot($0) }, [false, true, false, false], "test 13: the dot marks the scene's own output while the row's mask differs")
        XCTAssertEqual((0..<4).map { look.parts[2].sceneDot($0) }, [false, false, false, false], "…and never while it does not")
        XCTAssertFalse(look.lanes[0].top.plays, "§3.4: the thumbnail draws the row as it will play"); XCTAssertTrue(look.lanes[1].top.plays)
        // the density bar: a solid bar from the left for RIFF, blocks from the right for STACK
        var p = FourfoldSeqPartLook(); p.density = 0.5
        let riff = fourfoldSeqDensityMarks(p, second: false, width: 100), stack = fourfoldSeqDensityMarks(p, second: true, width: 100)
        XCTAssertEqual(riff.map { $0.rect }, [CGRect(x: 0, y: 0, width: 50, height: 6)]); XCTAssertEqual(riff.first?.kind, .bar)
        XCTAssertFalse(stack.isEmpty); XCTAssertTrue(stack.allSatisfy { $0.kind == .block && $0.rect.minY == 0 }); XCTAssertEqual(stack.map { $0.rect.maxX }.max()!, 100, accuracy: 1e-9, "STACK grows from the right")
    }
    /// Tests 14 and 28, and §3.10: what a tap on the grid does, the grid's bar, the picking ring, and what acts in the editor.
    func testTheGridAndWhatActs() {
        var s = state([(2, 4, nil), nil]), e = FourfoldSeqEditorState(open: true)
        XCTAssertEqual(fourfoldSeqGridTap(5, e, s), .load(5), "nothing selected: a tap loads the scene, as on the SCENES tab")
        XCTAssertEqual(fourfoldSeqGridLook(e, s), FourfoldSeqGridLook()); XCTAssertFalse(fourfoldSeqGridLook(e, s).picking)
        e.row = 0; s.preview = 5
        XCTAssertEqual(fourfoldSeqGridTap(5, e, s), .pick(slot: 5, row: 0))
        XCTAssertEqual(fourfoldSeqGridLook(e, s), FourfoldSeqGridLook(bar: .row(0), current: 2, preview: 5, take: false, picking: true), "test 28: the ring shows exactly while a row is selected")
        e.row = 1; XCTAssertNil(fourfoldSeqGridLook(e, s).current, "an empty row has no scene to ring"); XCTAssertTrue(fourfoldSeqGridLook(e, s).picking)
        s.rec = FourfoldSeqRecState(started: true, full: false)
        XCTAssertEqual(fourfoldSeqGridTap(5, e, s), .load(5), "during a take a tap loads the scene, and the take records it")
        XCTAssertEqual(fourfoldSeqGridLook(e, s), FourfoldSeqGridLook(bar: .rec, take: true)); XCTAssertFalse(fourfoldSeqGridLook(e, s).picking, "never during a take")
        s.rec?.full = true; XCTAssertFalse(fourfoldSeqGridLook(e, s).take, "a full take rings nothing")
        XCTAssertEqual(fourfoldSeqGridLook(FourfoldSeqEditorState(), state([(2, 4, nil)])), FourfoldSeqGridLook())
        // §6.2: choosing a FROM — the bar names the lane, the ringed tile is the lane's current source, and a tap is the FROM's
        var fs = state([(2, 4, nil), (3, 4, nil)]), fe = FourfoldSeqEditorState(open: true); fe.row = 0; fe.choosingFrom = 1
        XCTAssertEqual(fourfoldSeqGridTap(5, fe, fs), .from(slot: 5, row: 0, lane: 1)); XCTAssertEqual(fourfoldSeqGridLook(fe, fs), FourfoldSeqGridLook(bar: .row(0), current: 2, preview: nil, take: false, from: 1, picking: true))
        fs.boxes[0].from = FourfoldSeqFrom(lane: 1, slot: 7); XCTAssertEqual(fourfoldSeqGridLook(fe, fs).current, 7, "the lane's current source")
        fe.choosingFrom = 2; XCTAssertEqual(fourfoldSeqGridLook(fe, fs).current, 2, "another lane takes nothing: the row's own scene")
        fe.row = 5; XCTAssertEqual(fourfoldSeqGridTap(5, fe, fs), .pick(slot: 5, row: 5), "an empty row has no lane to give a source"); XCTAssertNil(fourfoldSeqGridLook(fe, fs).from)
        XCTAssertEqual(FourfoldSeqModeAX.pickerFrom(6, lane: 1), "Choosing a scene for lane 2 of row 7")
        // §8.4
        XCTAssertEqual(FourfoldSeqModeAX.scene(4), "Scene 5"); XCTAssertEqual(FourfoldSeqModeAX.sceneValue(7, filled: false, active: false, look: FourfoldSeqGridLook()), "empty")
        XCTAssertEqual(FourfoldSeqModeAX.sceneValue(2, filled: true, active: true, look: FourfoldSeqGridLook(bar: .row(6), current: 2, preview: 2, picking: true)), "active, row 7's scene, previewing")
        XCTAssertEqual(FourfoldSeqModeAX.picker(6), "Choosing a scene for row 7"); XCTAssertEqual(FourfoldSeqModeAX.pickerClose, "Stop choosing")
        // §3.10
        var st = state([(2, 4, nil), nil, (12, 4, nil)], filled: Array(0..<8)); st.hostPlaying = true
        var ed = FourfoldSeqEditorState(open: true)
        XCTAssertEqual(fourfoldSeqModeCan(ed, st), FourfoldSeqModeCan(rows: true, inspector: true), "no row selected: the lanes block is inert, and so are play, clear, LENGTH and NEXT")
        ed.row = 0; XCTAssertEqual(fourfoldSeqModeCan(ed, st), FourfoldSeqModeCan(rows: true, inspector: true, play: true, edit: true, insert: true, remove: true, lanes: true))
        ed.row = 1; XCTAssertEqual(fourfoldSeqModeCan(ed, st), FourfoldSeqModeCan(rows: true, inspector: true, insert: true, remove: true), "an empty row")
        ed.row = 2; XCTAssertFalse(fourfoldSeqModeCan(ed, st).lanes, "a row whose scene slot is empty has no lanes to show"); XCTAssertTrue(fourfoldSeqModeCan(ed, st).edit)
        st.rec = FourfoldSeqRecState(started: false, full: false); XCTAssertEqual(fourfoldSeqModeCan(ed, st), FourfoldSeqModeCan(), "during a take nothing in the editor acts")
        // §3.4: a row the list must show
        var ev = FourfoldSeqEditorState(open: true); ev.show(11); let t = ev.revealTick; ev.show(11)
        XCTAssertEqual(ev.reveal, 11); XCTAssertNotEqual(ev.revealTick, t, "the same row can be asked for twice")
    }
}
