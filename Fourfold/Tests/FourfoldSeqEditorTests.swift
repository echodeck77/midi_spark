//  FourfoldSeqEditorTests.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §8, tests 22–26 as far as they are pure: the editor's frames, the ribbon, what a tap does, what acts, the picker, and the words.

import XCTest

final class FourfoldSeqEditorTests: XCTestCase {
    private typealias E = FourfoldSeqEditorLayout
    private func boxes(_ list: [(scene: Int, bars: Int, next: Int?)?]) -> FourfoldSeqBoxes {
        var b = FourfoldSeqBoxes()
        for (i, x) in list.enumerated() { b[i] = x.map { FourfoldSeqBox(scene: $0.scene, bars: $0.bars, next: $0.next) } }
        return b
    }
    private func state(_ b: FourfoldSeqBoxes, filledSlots: Set<Int> = [0, 1, 2, 3]) -> FourfoldSeqTabState {
        var d = PluginState.makeInit(); d.euclideousLines = d.euclideousLinesResolved
        for s in filledSlots.sorted() { fourfoldCaptureScene(s, in: &d) }
        d.fourfoldSeqBoxes = b
        var t = FourfoldSeqTabState(document: d); t.hostPlaying = true
        return t
    }
    private static let sizes: [(String, CGSize)] = [("landscape ref", EuclideousScaleToFit.landscapeRef), ("portrait ref", EuclideousScaleToFit.portraitRef), ("Pro 11", CGSize(width: 1210, height: 834)),
                                                    ("Air 13", CGSize(width: 1366, height: 1024)), ("Pro 13", CGSize(width: 1376, height: 1032)), ("Pro 11 portrait", CGSize(width: 834, height: 1210)),
                                                    ("Air 13 portrait", CGSize(width: 1024, height: 1366)), ("Pro 13 portrait", CGSize(width: 1032, height: 1376))]

    /// Test 22: at every FULL size the sixteen rows show without scrolling, each at least 44 tall; line one and the row line are functions of the size alone, so every control keeps its frame whatever is selected.
    func testFramesAtEveryFullSize() {
        for (name, size) in Self.sizes {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize), block = page.lanes[0].union(page.lanes[3]).size
            let L = FourfoldSeqEditorLayout(size: block), area = CGRect(origin: .zero, size: block).insetBy(dx: E.pad - 0.01, dy: E.pad - 0.01), row = L.rows[0].size
            print("SEQ EDITOR \(name): block \(block) row \(row) ribbon \(L.ribbon.width) gaps \(L.bars.minX - L.play.maxX - 12) floors \(L.floors)")
            XCTAssertEqual(L.floors, [], name)
            let line1 = [L.back, L.label, L.run, L.ribbon], line2 = [L.chip, L.play, L.bars, L.next, L.insert, L.remove, L.clear]
            for r in line1 + line2 + [L.half, L.minus, L.value, L.plus, L.double] + L.rows { XCTAssertTrue(area.contains(r), "\(name) \(r)") }
            // padding 12; line one 44; 10; the row line 44; 10; the rows
            XCTAssertTrue(line1.allSatisfy { $0.minY == 12 && $0.height == 44 }); XCTAssertTrue(line2.allSatisfy { $0.minY == 66 && $0.height == 44 }); XCTAssertEqual(L.rows[0].minY, 120); XCTAssertEqual(L.rows[7].maxY, block.height - 12, accuracy: 1e-6)
            // line one, 8 apart: back 44, "SEQ", run 60, the ribbon taking the rest
            XCTAssertEqual(L.back.width, 44); XCTAssertEqual(L.run.width, 60); XCTAssertEqual(L.ribbon.maxX, block.width - 12, accuracy: 1e-9)
            for (a, c) in [(L.back, L.label), (L.label, L.run), (L.run, L.ribbon)] { XCTAssertEqual(c.minX - a.maxX, 8, accuracy: 1e-9) }
            // the row line, 6 apart, the two gaps sharing the spare width
            XCTAssertEqual([L.chip.width, L.play.width, L.half.width, L.minus.width, L.value.width, L.plus.width, L.double.width, L.next.width, L.insert.width, L.remove.width, L.clear.width], [76, 52, 46, 44, 78, 44, 46, 92, 48, 48, 48])
            XCTAssertEqual(L.bars.minX, L.half.minX); XCTAssertEqual(L.bars.maxX, L.double.maxX, accuracy: 1e-9, "the bars group is one tile"); XCTAssertEqual(L.minus.minX, L.half.maxX); XCTAssertEqual(L.value.minX, L.minus.maxX); XCTAssertEqual(L.plus.minX, L.value.maxX); XCTAssertEqual(L.double.minX, L.plus.maxX)
            XCTAssertEqual(L.play.minX - L.chip.maxX, 6, accuracy: 1e-9); XCTAssertEqual(L.next.minX - L.bars.maxX, 6, accuracy: 1e-9); XCTAssertEqual(L.remove.minX - L.insert.maxX, 6, accuracy: 1e-9); XCTAssertEqual(L.clear.minX - L.remove.maxX, 6, accuracy: 1e-9)
            XCTAssertEqual(L.bars.minX - L.play.maxX, L.insert.minX - L.next.maxX, accuracy: 1e-6, "the two gaps are equal"); XCTAssertGreaterThanOrEqual(L.bars.minX - L.play.maxX, 12)
            XCTAssertEqual(L.chip.minX, 12); XCTAssertEqual(L.clear.maxX, block.width - 12, accuracy: 1e-6)
            // the rows: two columns 8 apart, eight each 6 apart, 1–8 left and 9–16 right
            XCTAssertGreaterThanOrEqual(row.height, 44, name)
            XCTAssertEqual(L.rows[8].minX - L.rows[0].maxX, 8, accuracy: 1e-9); XCTAssertEqual(L.rows[1].minY - L.rows[0].maxY, 6, accuracy: 1e-9); XCTAssertEqual(L.rows[8].minY, L.rows[0].minY); XCTAssertEqual(L.rows[15].maxX, block.width - 12, accuracy: 1e-6)
            // inside a row: the number, the block with its map and thumbnail, the bars, the next — none over another
            let inRow = CGRect(origin: .zero, size: row), num = E.rowNumber(in: row), b = E.rowBlock(in: row), map = FourfoldSeqLayout.mapSquares(E.rowMap(in: row)), th = E.rowThumb(in: row)
            let bars = E.rowBars("64", in: row), word = E.rowBarsWord(after: bars), nx = E.rowNext("→ 16", in: row)
            for r in [num, b, th, bars, word, nx] + map { XCTAssertTrue(inRow.contains(r), "\(name) \(r) in \(row)") }
            XCTAssertEqual(num.width, 34); XCTAssertEqual(b.minX, 34); XCTAssertEqual(th.width, 104)
            XCTAssertEqual(map[0].minX - b.minX, 9, accuracy: 1e-9); XCTAssertEqual(map[0].minY - b.minY, 7, accuracy: 1e-9); XCTAssertEqual(b.maxX - th.maxX, 9, accuracy: 1e-9); XCTAssertEqual(b.maxY - map[15].maxY, 7, accuracy: 1e-9)
            XCTAssertTrue(b.insetBy(dx: 8.99, dy: 6.99).contains(th)); XCTAssertGreaterThan(th.minX, map[3].maxX)
            XCTAssertGreaterThanOrEqual(bars.minX, b.maxX + 12 - 1e-9); XCTAssertGreaterThanOrEqual(word.minX, bars.maxX); XCTAssertGreaterThanOrEqual(nx.minX, word.maxX + 6)
        }
        let tiny = FourfoldSeqEditorLayout(size: CGSize(width: 500, height: 300))
        XCTAssertTrue(tiny.floors.contains(.rowLineOverflow) && tiny.floors.contains { if case .rowUnder44 = $0 { return true }; return false }, "a size too small is flagged, never clamped: \(tiny.floors)")
    }

    /// Test 23: the ribbon — widths in proportion to bars, none under 16, 3 apart, fitting its width for sixteen rows of any lengths.
    func testTheRibbon() {
        typealias R = FourfoldSeqRibbon
        let even = R.blocks([(0, 4), (1, 4), (2, 8)], width: 326)                                 // 320 to share: 80, 80, 160
        XCTAssertEqual(even.map { $0.width }, [80, 80, 160]); XCTAssertEqual(even.map { $0.x }, [0, 83, 166]); XCTAssertEqual(even.map { $0.row }, [0, 1, 2])
        XCTAssertEqual(R.blocks([], width: 300), [])
        XCTAssertEqual(R.blocks([(5, 12)], width: 300).first, R.Block(row: 5, x: 0, width: 300), "one row takes the whole ribbon")
        // fifteen one-bar rows and one of 64: the short ones take the floor, the long one the rest
        let lop = R.blocks((0..<15).map { ($0, 1) } + [(15, 64)], width: 587)
        XCTAssertTrue(lop.prefix(15).allSatisfy { $0.width == 16 }); XCTAssertEqual(lop[15].width, 587 - 45 - 15 * 16, accuracy: 1e-9); XCTAssertEqual(lop[15].x + lop[15].width, 587, accuracy: 1e-9)
        // any lengths: none under 16, 3 apart, exactly the width, and in proportion among those above the floor
        var seed: UInt64 = 0xED17_2026
        func r(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        for trial in 0..<300 {
            let n = 1 + r(16), rows = (0..<n).map { (row: $0, bars: 1 + r(64)) }, width = CGFloat(420 + r(400))
            let b = R.blocks(rows, width: width)
            XCTAssertEqual(b.count, n); XCTAssertTrue(b.allSatisfy { $0.width >= 16 - 1e-9 }, "trial \(trial)")
            XCTAssertEqual(b.last!.x + b.last!.width, width, accuracy: 1e-6, "trial \(trial): the blocks fill the ribbon")
            for i in 1..<max(1, n) { XCTAssertEqual(b[i].x - (b[i - 1].x + b[i - 1].width), 3, accuracy: 1e-9) }
            let free = zip(rows, b).filter { $0.1.width > 16 + 1e-6 }
            if let f = free.first { for (row, blk) in free { XCTAssertEqual(blk.width / CGFloat(row.bars), f.1.width / CGFloat(f.0.bars), accuracy: 1e-6, "trial \(trial): in proportion") } }
            for i in 1..<max(1, n) where rows[i].bars >= rows[i - 1].bars { XCTAssertGreaterThanOrEqual(b[i].width, b[i - 1].width - 1e-9, "a longer row is never the narrower block") }
        }
        // the mark: a jump or the loop sign, where it fits; the number always shows
        XCTAssertEqual(R.mark(row: 2, next: nil), ""); XCTAssertEqual(R.mark(row: 2, next: 2), "∞"); XCTAssertEqual(R.mark(row: 7, next: 2), "↩\u{FE0E}3")
        XCTAssertFalse(R.markFits("↩12", row: 15, width: 16)); XCTAssertTrue(R.markFits("↩12", row: 15, width: 60)); XCTAssertFalse(R.markFits("", row: 0, width: 200))
    }

    /// Tests 24–26 (the pure half): a tap on a row selects it, a second tap deselects; NEXT's next tap sets the next; nothing is selected while REC is armed; a set moves the selection on.
    func testTapsOnRows() {
        let s = state(boxes([(0, 4, nil), (1, 4, nil), nil]))
        var e = FourfoldSeqEditorState(open: true)
        XCTAssertFalse(e.picking)
        XCTAssertEqual(fourfoldSeqEditorRowTap(&e, row: 1, state: s), .select(1)); XCTAssertEqual(e.row, 1); XCTAssertTrue(e.picking, "a row is selected: SCENES is a picker")
        XCTAssertEqual(fourfoldSeqEditorRowTap(&e, row: 2, state: s), .select(2)); XCTAssertEqual(e.row, 2, "an empty row can be selected (a scene creates it)")
        XCTAssertEqual(fourfoldSeqEditorRowTap(&e, row: 2, state: s), .deselect); XCTAssertNil(e.row); XCTAssertFalse(e.picking)
        XCTAssertEqual(fourfoldSeqEditorRowTap(&e, row: 0, state: s, toggles: false), .select(0)); XCTAssertEqual(fourfoldSeqEditorRowTap(&e, row: 0, state: s, toggles: false), .none); XCTAssertEqual(e.row, 0, "the ribbon only selects")
        // §2.9: NEXT, then a row
        e.choosingNext = true
        XCTAssertEqual(fourfoldSeqEditorRowTap(&e, row: 0, state: s), .setNext(box: 0, tapped: 0)); XCTAssertFalse(e.choosingNext); XCTAssertEqual(e.row, 0, "the selection stays")
        XCTAssertEqual(fourfoldSeqNextFor(box: 0, tapped: 0), 0, "the selected row itself: LOOP"); XCTAssertNil(fourfoldSeqNextFor(box: 0, tapped: 1), "the following row: none"); XCTAssertEqual(fourfoldSeqNextFor(box: 0, tapped: 5), 5)
        e.row = 2; e.choosingNext = true
        XCTAssertEqual(fourfoldSeqEditorRowTap(&e, row: 0, state: s), .none, "an empty row has no next"); XCTAssertFalse(e.choosingNext)
        // §2.11: armed, nothing is selected
        var armed = s; armed.rec = FourfoldSeqRecState()
        var a = FourfoldSeqEditorState(open: true)
        XCTAssertEqual(fourfoldSeqEditorRowTap(&a, row: 1, state: armed), .none); XCTAssertNil(a.row)
        var closed = FourfoldSeqEditorState()
        XCTAssertEqual(fourfoldSeqEditorRowTap(&closed, row: 1, state: s), .none, "the editor is closed")
        // §3.2: after a set the selection moves on; at row 16 it stays
        XCTAssertEqual(fourfoldSeqEditorAfterSet(3), 4); XCTAssertEqual(fourfoldSeqEditorAfterSet(15), 15)
    }

    /// §2.5, §2.11: what acts — with no row, an empty row, a filled row, row 16 filled, the host stopped, and armed.
    func testWhatActs() {
        var b = boxes([(0, 4, nil), (9, 4, nil), nil])                                              // row 2's scene slot (10) is empty
        let s = state(b)
        XCTAssertEqual(fourfoldSeqEditorCan(FourfoldSeqEditorState(open: true), s), FourfoldSeqEditorCan(run: true, rows: true), "no row selected: the row line is dimmed")
        XCTAssertEqual(fourfoldSeqEditorCan(FourfoldSeqEditorState(open: true, row: 0), s), FourfoldSeqEditorCan(run: true, rows: true, line: true, play: true, edit: true, insert: true, remove: true))
        XCTAssertEqual(fourfoldSeqEditorCan(FourfoldSeqEditorState(open: true, row: 2), s), FourfoldSeqEditorCan(run: true, rows: true, line: true, play: false, edit: false, insert: true, remove: true), "an empty row: play, bars, next and clear are dimmed")
        XCTAssertFalse(fourfoldSeqEditorCan(FourfoldSeqEditorState(open: true, row: 1), s).play, "a row whose scene slot is empty cannot be played from")
        var stopped = s; stopped.hostPlaying = false
        XCTAssertFalse(fourfoldSeqEditorCan(FourfoldSeqEditorState(open: true, row: 0), stopped).play, "play from here needs the host playing (D9)")
        b[15] = FourfoldSeqBox(scene: 1)
        XCTAssertFalse(fourfoldSeqEditorCan(FourfoldSeqEditorState(open: true, row: 0), state(b)).insert, "insert is dimmed when row 16 is filled")
        var armed = s; armed.rec = FourfoldSeqRecState()
        XCTAssertEqual(fourfoldSeqEditorCan(FourfoldSeqEditorState(open: true, row: 0), armed), FourfoldSeqEditorCan(), "armed: run, the row line and row selection do nothing")
    }

    /// §3.2 (test 25): the SCENES tab is a picker only while the editor is open and a row is selected, and never while REC is armed.
    func testWhenScenesIsAPicker() {
        var s = state(boxes([(2, 4, nil), nil]))
        XCTAssertNil(fourfoldScenePickerLook(FourfoldSeqEditorState(), s)); XCTAssertNil(fourfoldScenePickerLook(FourfoldSeqEditorState(open: true), s), "open with no row selected: the tab behaves as today")
        XCTAssertNil(fourfoldScenePickerLook(FourfoldSeqEditorState(open: false, row: 0), s), "the editor is closed")
        XCTAssertEqual(fourfoldScenePickerLook(FourfoldSeqEditorState(open: true, row: 0), s), FourfoldScenePickerLook(row: 0, current: 2, preview: nil), "the row's current slot carries the ring")
        XCTAssertEqual(fourfoldScenePickerLook(FourfoldSeqEditorState(open: true, row: 1), s), FourfoldScenePickerLook(row: 1, current: nil, preview: nil), "an empty row has none")
        s.preview = 3
        XCTAssertEqual(fourfoldScenePickerLook(FourfoldSeqEditorState(open: true, row: 0), s)?.preview, 3)
        s.rec = FourfoldSeqRecState()
        XCTAssertNil(fourfoldScenePickerLook(FourfoldSeqEditorState(open: true, row: 0), s))
        // the picker bar takes the whole settings row; its cross has a 44-wide target
        let L = FourfoldScenesLayout(body: CGSize(width: 364.7, height: 279))
        XCTAssertEqual(L.pickerBar, L.switchRect.union(L.recRect)); XCTAssertEqual(L.pickerBar.maxX, L.slots[3].maxX, accuracy: 1e-9); XCTAssertEqual(FourfoldScenesLayout.recW, 44)
    }

    /// §5: the words.
    func testWords() {
        var s = state(boxes([(0, 4, nil), (1, 12, 0), (2, 8, 2), nil]))
        XCTAssertEqual(FourfoldSeqEditorAX.row(4), "Row 5")
        XCTAssertEqual(FourfoldSeqEditorAX.rowValue(0, s, selected: nil), "scene 1, 4 bars, then row 2"); XCTAssertEqual(FourfoldSeqEditorAX.rowValue(1, s, selected: 1), "scene 2, 12 bars, then row 1, selected")
        XCTAssertEqual(FourfoldSeqEditorAX.rowValue(2, s, selected: nil), "scene 3, 8 bars, then loop"); XCTAssertEqual(FourfoldSeqEditorAX.rowValue(3, s, selected: nil), "empty")
        s.playing = .init(box: 0, scene: 0, startBar: 0, endBar: 4)
        XCTAssertEqual(FourfoldSeqEditorAX.rowValue(0, s, selected: 0), "scene 1, 4 bars, then row 2, playing, selected")
        s.rec = FourfoldSeqRecState(started: true, full: false, rows: boxes([(0, 1, nil)]), writing: 0, startBar: 3)
        XCTAssertTrue(FourfoldSeqEditorAX.rowValue(0, s, selected: nil).hasSuffix(", recording"))
        XCTAssertEqual(FourfoldSeqEditorText.chip(nil), "ROW"); XCTAssertEqual(FourfoldSeqEditorText.chip(4), "ROW 5"); XCTAssertEqual(FourfoldSeqEditorText.value(12), "12 BAR")
        XCTAssertEqual(FourfoldSeqEditorText.next(.following), ""); XCTAssertEqual(FourfoldSeqEditorText.next(.hold), "LOOP"); XCTAssertEqual(FourfoldSeqEditorText.next(.jump(3)), "→ 3")
        s.rec = nil
        XCTAssertEqual(FourfoldSeqEditorAX.nextValue(1, s, choosing: false), "row 1"); XCTAssertEqual(FourfoldSeqEditorAX.nextValue(2, s, choosing: false), "loop"); XCTAssertEqual(FourfoldSeqEditorAX.nextValue(0, s, choosing: false), "the following row")
        XCTAssertEqual(FourfoldSeqEditorAX.nextValue(0, s, choosing: true), "choosing"); XCTAssertEqual(FourfoldSeqEditorAX.nextValue(nil, s, choosing: false), "none")
        XCTAssertEqual(FourfoldSeqEditorAX.play(4), "Play from row 5"); XCTAssertEqual(FourfoldSeqEditorAX.remove(4), "Remove row 5"); XCTAssertEqual(FourfoldSeqEditorAX.clear(4), "Clear row 5")
        XCTAssertEqual(FourfoldSeqEditorAX.picker(4), "Choosing a scene for row 5"); XCTAssertEqual(FourfoldSeqEditorAX.pickerClose, "Stop choosing")
    }

    /// Review 2026-12-20: the row line is dimmed ONCE — with no row selected (or REC armed) nothing on it is under 38%; with a row selected only a control that would do nothing is dimmed.
    func testTheRowLineIsDimmedOnce() {
        var e = FourfoldSeqEditorState(open: true)
        var s = state(boxes([(0, 4, nil), nil, (1, 8, nil)]))
        for armed in [false, true] {
            s.rec = armed ? FourfoldSeqRecState() : nil
            let can = fourfoldSeqEditorCan(e, s)
            XCTAssertFalse(can.line)
            for flag in [can.play, can.edit, can.insert, can.remove] { XCTAssertEqual(FourfoldSeqEditorDim.seen(can, enabled: flag), 0.38, accuracy: 1e-9, "armed \(armed)") }
        }
        s.rec = nil; e.row = 1                                                              // an empty row: the line is live; play, bars, next and clear would do nothing
        let can = fourfoldSeqEditorCan(e, s)
        XCTAssertTrue(can.line); XCTAssertEqual(FourfoldSeqEditorDim.line(can), 1)
        XCTAssertEqual(FourfoldSeqEditorDim.seen(can, enabled: can.edit), 0.38, accuracy: 1e-9); XCTAssertEqual(FourfoldSeqEditorDim.seen(can, enabled: can.insert), 1); XCTAssertEqual(FourfoldSeqEditorDim.seen(can, enabled: can.remove), 1)
    }
    /// Review 2026-12-20: a row's spoken "then row n" is the row the walk really plays next — empty rows, and rows whose scene slot is empty, are skipped, as the engine skips them.
    func testTheSpokenNextRowIsTheOneThatPlays() {
        let b = boxes([(0, 4, nil), (1, 4, nil), (2, 4, nil), nil, nil, (3, 2, 3), (9, 4, nil)])     // row 6 jumps to the empty row 4; row 7's scene slot is empty
        let s = state(b), w = FourfoldSeqWalk(boxes: b, filled: (0..<fourfoldSceneCount).map { $0 < 4 })
        XCTAssertEqual(FourfoldSeqEditorAX.rowValue(0, s, selected: nil), "scene 1, 4 bars, then row 2")
        XCTAssertEqual(FourfoldSeqEditorAX.rowValue(2, s, selected: nil), "scene 3, 4 bars, then row 6", "rows 4 and 5 are empty")
        XCTAssertEqual(FourfoldSeqEditorAX.rowValue(5, s, selected: nil), "scene 4, 2 bars, then row 6", "its next is an empty row: the walk goes on to the first row that can play — itself")
        XCTAssertEqual(w.spans.map { $0.box }, [0, 1, 2, 5], "…which is what the walk does")
        var last = FourfoldSeqBoxes(); last[15] = FourfoldSeqBox(scene: 0, bars: 4); last[2] = FourfoldSeqBox(scene: 1, bars: 4)
        XCTAssertEqual(FourfoldSeqEditorAX.rowValue(15, state(last), selected: nil), "scene 1, 4 bars, then row 3", "row 16 wraps to the first row that can play")
        XCTAssertEqual(FourfoldSeqRibbon.mark(row: 5, next: 3), "↩\u{FE0E}4", "the jump mark is the text form of the arrow")
    }
}
