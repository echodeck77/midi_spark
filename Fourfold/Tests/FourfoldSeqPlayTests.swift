//  FourfoldSeqPlayTests.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §8, tests 18–21: the SEQ tab for playing, and REC on the SCENES tab — frames, what each tile and pad shows, what acts, and the words. Pure functions.

import XCTest

final class FourfoldSeqPlayTests: XCTestCase {
    private typealias P = FourfoldSeqPlayLayout
    private func boxes(_ list: [(scene: Int, bars: Int, next: Int?)?]) -> FourfoldSeqBoxes {
        var b = FourfoldSeqBoxes()
        for (i, x) in list.enumerated() { b[i] = x.map { FourfoldSeqBox(scene: $0.scene, bars: $0.bars, next: $0.next) } }
        return b
    }
    /// The tab's state for a document with these rows and these scene slots filled; `first`, `standing` and `nextRow` as the audio unit gives them for a sequence that is not running.
    private func state(_ b: FourfoldSeqBoxes, filledSlots: Set<Int> = [0, 1, 2, 3], on: Bool = false) -> FourfoldSeqTabState {
        var d = PluginState.makeInit(); d.euclideousLines = d.euclideousLinesResolved
        for s in filledSlots.sorted() { fourfoldCaptureScene(s, in: &d) }
        d.fourfoldSeqBoxes = b; d.fourfoldSeqOn = on ? true : nil
        var t = FourfoldSeqTabState(document: d); t.on = on                           // SEQ is in no build (OUT GRID §6.4), so a document's switch reads off: the hidden tab's own rules are tested with it as given
        let w = FourfoldSeqWalk(boxes: b, filled: d.fourfoldSeqFilled)
        t.first = w.spans.first?.box; t.standing = t.first; t.nextRow = w.next(after: 0)?.box
        return t
    }
    static let sizes: [(String, CGSize)] = [("landscape ref", EuclideousScaleToFit.landscapeRef), ("portrait ref", EuclideousScaleToFit.portraitRef), ("Pro 11", CGSize(width: 1210, height: 834)),
                                                    ("Air 13", CGSize(width: 1366, height: 1024)), ("Pro 13", CGSize(width: 1376, height: 1032)), ("Pro 11 portrait", CGSize(width: 834, height: 1210)),
                                                    ("Air 13 portrait", CGSize(width: 1024, height: 1366)), ("Pro 13 portrait", CGSize(width: 1032, height: 1376))]

    /// Test 21: at every FULL size nothing clips or runs into its neighbour, the transport row is a function of the size alone (so it keeps every frame whatever is selected), and anything under 44 pt is flagged with its size.
    func testFramesAtEveryFullSize() {
        for (name, size) in Self.sizes {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize), body = euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height)
            let L = FourfoldSeqPlayLayout(body: body), area = CGRect(origin: .zero, size: body).insetBy(dx: -0.01, dy: -0.01), pad = L.pads[0].size
            print("SEQ PLAY \(name): panel \(page.seq.size) now \(L.now.size) next \(L.next.size) hold \(L.hold.size) pad \(pad) quarter \(P.quarters(in: L.now.size)[0].size) floors \(L.floors)")
            for r in [L.now, L.chevron, L.next, L.build, L.rec, L.run, L.hold, L.skip, L.when, L.recSmall, L.edit] + L.pads { XCTAssertTrue(area.contains(r), "\(name) \(r)") }
            XCTAssertEqual(L.floors, pad.width < 44 ? [.padUnder44(pad)] : [], "\(name): only the pads' width is under 44 pt (accepted, D4)")
            XCTAssertGreaterThanOrEqual(pad.height, 44, name)
            // the three rows: 100, 8, 44, 8, the pads to 10 above the panel's bottom edge
            XCTAssertEqual(L.now.height, 100); XCTAssertEqual(L.next.size, CGSize(width: 143, height: 100)); XCTAssertEqual(L.run.minY - L.now.maxY, 8, accuracy: 1e-9); XCTAssertEqual(L.pads[0].minY - L.run.maxY, 8, accuracy: 1e-9)
            XCTAssertEqual(L.pads[15].maxY + 8, page.seq.height - 8 - 20 - 4 - 8 + 8 - 2, accuracy: 0.01, "10 above the panel's bottom edge")
            XCTAssertEqual(L.now.minX, L.pads[0].minX, accuracy: 1e-9); XCTAssertEqual(L.next.maxX, L.pads[7].maxX, accuracy: 1e-9); XCTAssertEqual(L.rec.maxX, L.pads[7].maxX, accuracy: 1e-9)
            XCTAssertEqual(L.build.width, L.rec.width, accuracy: 1e-9); XCTAssertEqual(L.build.minX, L.now.minX, accuracy: 1e-9)
            // SEQ MODE §7.1, amendment 1 A5 (test 23): run 44, HOLD the spare width (at least 44), skip 44, BAR | END 96, REC 44, EDIT 58; 5 apart; 44 tall (D17)
            XCTAssertEqual([L.run.width, L.skip.width, L.when.width, L.recSmall.width, L.edit.width], [44, 44, 96, 44, 58]); XCTAssertTrue([L.run, L.hold, L.skip, L.when, L.recSmall, L.edit].allSatisfy { $0.height == 44 && $0.minY == L.run.minY })
            for (a, c) in [(L.run, L.hold), (L.hold, L.skip), (L.skip, L.when), (L.when, L.recSmall), (L.recSmall, L.edit)] { XCTAssertEqual(c.minX - a.maxX, 5, accuracy: 1e-9) }
            XCTAssertEqual(L.run.minX, L.pads[0].minX, accuracy: 1e-9); XCTAssertEqual(L.edit.maxX, L.pads[7].maxX, accuracy: 1e-9); XCTAssertGreaterThanOrEqual(L.hold.width, 44, name)
            // pads: two rows of eight, 4 apart
            XCTAssertEqual(L.pads[1].minX - L.pads[0].maxX, 4, accuracy: 1e-9); XCTAssertEqual(L.pads[8].minY - L.pads[0].maxY, 4, accuracy: 1e-9); XCTAssertEqual(L.pads[8].minX, L.pads[0].minX)
            let pIn = CGRect(origin: .zero, size: pad), sq = FourfoldSeqLayout.mapSquares(P.padMap(in: pad))
            XCTAssertTrue(sq.allSatisfy { pIn.insetBy(dx: 3, dy: 4).contains($0) }, "\(name): the pad's slot map is inside it"); XCTAssertEqual(sq[0].width, 3.5); XCTAssertEqual(sq[1].minX - sq[0].maxX, 1.5, accuracy: 1e-9)
            XCTAssertGreaterThanOrEqual(sq[0].minY - P.padNumberRect(in: pad).maxY, 4 - 1e-9, "\(name): the map is under the number")
            // inside the now tile: number, map, the counts at their widest, four quarters — inside the padding, none over another
            let t = L.now.size, inner = CGRect(origin: .zero, size: t).insetBy(dx: P.tilePad - 0.01, dy: P.tilePad - 0.01)
            // SEQ MODE §7.4: the count reads as one item — BAR, the bar the row is on, "/ 64"; with none running it is the length, "64 BAR"
            let num = P.nowNumber(in: t), map = P.nowMap(in: t), c = P.nowCount("64", of: FourfoldSeqPlayText.outOf(64), in: t), len = P.nowCount("64", of: nil, in: t), q = P.quarters(in: t)
            let of = c.of, left = c.number
            for r in [num, map, of, left, c.key, len.key, len.number] + q { XCTAssertTrue(inner.contains(r), "\(name) \(r) in \(t)") }
            XCTAssertGreaterThanOrEqual(map.minX, num.maxX); XCTAssertGreaterThanOrEqual(c.key.minX, map.maxX + 4); XCTAssertEqual(of.maxX, t.width - P.tilePad, accuracy: 1e-9); XCTAssertEqual(left.maxX, of.minX - 4, accuracy: 1e-9)
            XCTAssertEqual(c.key.maxX, left.minX - 4, accuracy: 1e-9); XCTAssertEqual(len.key.maxX, t.width - P.tilePad, accuracy: 1e-9); XCTAssertEqual(len.number.maxX, len.key.minX - 4, accuracy: 1e-9)
            XCTAssertTrue(q.allSatisfy { $0.minY >= max(num.maxY, map.maxY, left.maxY) }, "\(name): the quarters are under the top line")
            XCTAssertEqual(q[1].minX - q[0].maxX, 4, accuracy: 1e-9); XCTAssertEqual(q[2].minY - q[0].maxY, 4, accuracy: 1e-9); XCTAssertEqual(q[3].maxX, t.width - P.tilePad, accuracy: 1e-9)
            XCTAssertEqual(q[3].maxY, t.height - P.tilePad, accuracy: 1e-9)
            let rows = P.quarterRows(q[0]); XCTAssertTrue(q[0].insetBy(dx: 5.99, dy: 1.99).contains(rows), "\(name): a lane's two rows sit inside its quarter — \(rows) in \(q[0])")
            // inside the next tile: the map, the thumbnail and the bars clear of each other and of the number
            let n = L.next.size, nIn = CGRect(origin: .zero, size: n).insetBy(dx: FourfoldSeqLayout.inset - 0.01, dy: FourfoldSeqLayout.inset - 0.01)
            let nm = P.nextMap(in: n), nt = P.nextThumb(in: n), bn = FourfoldSeqLayout.barsNumber(64, in: n), bw = FourfoldSeqLayout.barsWord(in: n)
            for r in [nm, nt, bn, bw] { XCTAssertTrue(nIn.contains(r), "\(name) \(r) in \(n)") }
            XCTAssertEqual(nt.minX - nm.maxX, 4, accuracy: 1e-9); XCTAssertEqual(nt.width, 60); XCTAssertGreaterThanOrEqual(min(bn.minX, bw.minX), nt.maxX + 2)
        }
        // a size too small is flagged, never clamped
        let tiny = FourfoldSeqPlayLayout(body: CGSize(width: 250, height: 200))
        XCTAssertTrue(tiny.floors.contains(.transportUnder44(tiny.hold.size)) && tiny.floors.contains(.nowTopLine), "\(tiny.floors)")
    }

    /// REC on the SCENES settings row (§3.1): 44 wide at the end, the other three sharing the rest 2 : 3 : 1.5, 5 apart — and every label still fits.
    func testTheScenesSettingsRowWithRec() {
        for (name, size) in Self.sizes {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize), body = euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height)
            let L = FourfoldScenesLayout(body: body)
            print("SCENES+REC \(name): \(L.switchRect.width) \(L.playheadsRect.width) \(L.revertRect.width) rec \(L.recRect.size)")
            XCTAssertEqual(L.floors, [], name)
            XCTAssertEqual(L.recRect.width, 44); XCTAssertEqual(L.recRect.height, 30, "D17: accepted at 44 × 30"); XCTAssertEqual(L.recRect.maxX, L.slots[3].maxX, accuracy: 1e-9); XCTAssertEqual(L.switchRect.minX, L.slots[0].minX, accuracy: 1e-9)
            XCTAssertEqual(L.playheadsRect.width / L.switchRect.width, 1.5, accuracy: 1e-9); XCTAssertEqual(L.revertRect.width / L.switchRect.width, 0.75, accuracy: 1e-9)
            for (a, c) in [(L.switchRect, L.playheadsRect), (L.playheadsRect, L.revertRect), (L.revertRect, L.recRect)] { XCTAssertEqual(c.minX - a.maxX, 5, accuracy: 1e-9) }
            XCTAssertTrue([L.switchRect, L.playheadsRect, L.revertRect, L.recRect].allSatisfy { $0.minY == L.switchRect.minY && $0.height == 30 })
        }
    }

    /// Test 18: the next tile shows a waiting jump's row, then the playing row itself under HOLD (or a LOOP row), then the walk's next — in that order. Nothing while REC is armed.
    func testWhatTheNextTileShows() {
        var s = state(boxes([(0, 4, nil), (1, 4, nil), (2, 4, 2)]), on: true)
        s.playing = .init(box: 0, scene: 0, startBar: 0, endBar: 4); s.nextRow = 1
        XCTAssertEqual(fourfoldSeqNextShown(s), FourfoldSeqNextShown(row: 1, waiting: false), "the row the walk plays next")
        s.hold = true
        XCTAssertEqual(fourfoldSeqNextShown(s), FourfoldSeqNextShown(row: 0, waiting: false), "under HOLD: the playing row itself")
        s.jump = 2
        XCTAssertEqual(fourfoldSeqNextShown(s), FourfoldSeqNextShown(row: 2, waiting: true), "a waiting jump comes first")
        s.hold = false; s.jump = nil; s.playing = .init(box: 2, scene: 2, startBar: 8, endBar: nil); s.nextRow = nil
        XCTAssertEqual(fourfoldSeqNextShown(s), FourfoldSeqNextShown(row: 2, waiting: false), "a LOOP row: itself")
        s.rec = FourfoldSeqRecState()
        XCTAssertNil(fourfoldSeqNextShown(s), "§4.8: empty while REC is armed")
        var off = state(boxes([nil, (1, 4, nil), (2, 8, nil)]))
        XCTAssertEqual(fourfoldSeqNextShown(off), FourfoldSeqNextShown(row: 2, waiting: false), "SEQ off: the row after the first playable one")
        off.nextRow = nil; XCTAssertNil(fourfoldSeqNextShown(off))
    }

    /// Tests 19 and 20: the now tile, the pads and what acts — playing, SEQ off, the host stopped, no playable row, and armed.
    func testWhatShowsAndWhatActs() {
        var s = state(boxes([(0, 4, nil), nil, (2, 8, nil), (9, 4, nil)]), on: true)                       // row 4's scene slot (10) is empty
        s.playing = .init(box: 2, scene: 2, startBar: 4, endBar: 12); s.hostPlaying = true
        XCTAssertEqual(fourfoldSeqNowShown(s), FourfoldSeqNowShown(row: 2, live: true, recording: false))
        XCTAssertEqual((0..<5).map { fourfoldSeqPadLook($0, s) }, [.filled, .empty, .playing, .noScene, .empty])
        XCTAssertEqual(fourfoldSeqPlayCan(s, anySceneFilled: true, editor: true), FourfoldSeqPlayCan(run: true, hold: true, skip: true, when: true, pad: true, build: true, rec: true, edit: true))
        XCTAssertFalse(fourfoldSeqShowsBuild(s))
        // the host stopped: pads and skip do nothing (D9); run, HOLD and BAR | END still act
        s.hostPlaying = false; s.playing = nil
        XCTAssertEqual(fourfoldSeqPlayCan(s, anySceneFilled: true, editor: true), FourfoldSeqPlayCan(run: true, hold: true, skip: false, when: true, pad: false, build: true, rec: true, edit: true))
        // SEQ off (§4.6): the first playable row, not live; no pad is in the selected look; a pad acts while the host plays; skip has nothing to skip
        var off = state(boxes([nil, (1, 4, nil), (2, 8, nil)])); off.hostPlaying = true
        XCTAssertEqual(fourfoldSeqNowShown(off), FourfoldSeqNowShown(row: 1, live: false, recording: false))
        XCTAssertFalse((0..<16).contains { fourfoldSeqPadLook($0, off) == .playing })
        XCTAssertEqual(fourfoldSeqPlayCan(off, anySceneFilled: true, editor: false), FourfoldSeqPlayCan(run: true, hold: true, skip: false, when: true, pad: true, build: true, rec: true, edit: false))
        // no playable row (§4.7): BUILD and REC; run, HOLD, skip, BAR | END and the pads do nothing; BUILD needs a filled scene slot
        let none = state(FourfoldSeqBoxes())
        XCTAssertTrue(fourfoldSeqShowsBuild(none)); XCTAssertNil(fourfoldSeqNowShown(none)); XCTAssertNil(fourfoldSeqNextShown(none))
        XCTAssertEqual(fourfoldSeqPlayCan(none, anySceneFilled: true, editor: true), FourfoldSeqPlayCan(build: true, rec: true, edit: true))
        XCTAssertEqual(fourfoldSeqPlayCan(none, anySceneFilled: false, editor: true), FourfoldSeqPlayCan(rec: true, edit: true), "BUILD is dimmed with no filled slot")
        let unplayable = state(boxes([(9, 4, nil)])); XCTAssertTrue(fourfoldSeqShowsBuild(unplayable), "rows whose scene slots are empty play nothing")
        // BUILD: scenes in slots 1, 2 and 5 give rows 1–3 at 4 bars each, next none
        var filled = [Bool](repeating: false, count: 16); filled[0] = true; filled[1] = true; filled[4] = true
        let built = fourfoldSeqTestBoxes(filled: filled)
        XCTAssertEqual((0..<4).map { built[$0] }, [FourfoldSeqBox(scene: 0, bars: 4, next: nil), FourfoldSeqBox(scene: 1, bars: 4, next: nil), FourfoldSeqBox(scene: 4, bars: 4, next: nil), nil])
        // armed (§4.8): only REC and EDIT act; with no row being written the now tile is empty; once the take runs the tab shows its row
        var armed = s; armed.hostPlaying = true; armed.rec = FourfoldSeqRecState(); armed.on = false
        XCTAssertEqual(fourfoldSeqPlayCan(armed, anySceneFilled: true, editor: true), FourfoldSeqPlayCan(rec: true, edit: true)); XCTAssertNil(fourfoldSeqNowShown(armed)); XCTAssertFalse(fourfoldSeqShowsBuild(armed))
        var emptyArmed = none; emptyArmed.rec = FourfoldSeqRecState()
        XCTAssertTrue(fourfoldSeqShowsBuild(emptyArmed), "armed from the empty tab, before the take starts: BUILD (dimmed) and REC still show")
        emptyArmed.rec = FourfoldSeqRecState(started: true, full: false, rows: boxes([(1, 3, nil)]), writing: 0, startBar: 6)
        XCTAssertFalse(fourfoldSeqShowsBuild(emptyArmed)); XCTAssertEqual(fourfoldSeqNowShown(emptyArmed), FourfoldSeqNowShown(row: 0, live: true, recording: true))
        emptyArmed.rec?.full = true; emptyArmed.rec?.writing = nil
        XCTAssertNil(fourfoldSeqNowShown(emptyArmed), "a full take: no row is being written")
    }

    /// §4.2: the bars left in a pass (the bar the host is in counted), the pass's progress, and a take's row counting up.
    func testTheBarCount() {
        XCTAssertEqual([16.0, 17.9, 20, 60, 63.99].map { fourfoldSeqBarsLeft(start: 4, bars: 12, beat: $0, barBeats: 4) }, [12, 12, 11, 1, 1])
        XCTAssertEqual([64.0, 68, 111.9, 112].map { fourfoldSeqBarsLeft(start: 4, bars: 12, beat: $0, barBeats: 4) }, [12, 11, 1, 12], "a LOOP or HOLD row counts each pass")
        XCTAssertEqual(fourfoldSeqBarsLeft(start: 4, bars: 12, beat: 2, barBeats: 4), 12, "before its line: all of it"); XCTAssertEqual(fourfoldSeqBarsLeft(start: 0, bars: 0, beat: 2, barBeats: 4), 0)
        XCTAssertEqual(fourfoldSeqPassProgress(start: 4, bars: 12, beat: 16, barBeats: 4), 0); XCTAssertEqual(fourfoldSeqPassProgress(start: 4, bars: 12, beat: 40, barBeats: 4), 0.5, accuracy: 1e-9)
        XCTAssertEqual(fourfoldSeqPassProgress(start: 4, bars: 12, beat: 64 + 12, barBeats: 4), 0.25, accuracy: 1e-9, "the second pass")
        XCTAssertEqual([24.0, 27.9, 28, 300].map { fourfoldSeqBarsSoFar(start: 6, beat: $0, barBeats: 4) }, [1, 1, 2, 64], "a take's row counts up, as it will be written")
        var t = FourfoldSeqTake(); t.landed(scene: 0, bar: 6)
        XCTAssertEqual(t.shown(bar: 9)[0]?.bars, fourfoldSeqBarsSoFar(start: 6, beat: 38, barBeats: 4), "the tile shows what the take would write")
    }

    /// One lane's two thumbnail rows across a given width (the now tile's quarters) are the marks the 2 × 2 thumbnail draws for that lane, stretched to that width.
    func testALanesRowsOnTheirOwn() {
        var l = EuclidLine(); l.steps = 16; l.pulses = 8; l.riffOn = true; l.notesOn = true; l.notesLitOrder = [0, 2]
        let lane = FourfoldSceneThumbLane(line: l), m = FourfoldSceneThumbMetrics.large
        let own = fourfoldSceneThumbLaneMarks(lane, lane: 2, x0: 10, y0: 20, width: 76, metrics: m)
        XCTAssertEqual(own.filter { $0.kind == .track }.map { $0.rect }, [CGRect(x: 10, y: 20, width: 76, height: 3), CGRect(x: 10, y: 24, width: 76, height: 3)])
        XCTAssertTrue(own.allSatisfy { $0.lane == 2 && $0.rect.minX >= 10 - 1e-9 && $0.rect.maxX <= 86 + 1e-9 })
        XCTAssertEqual(own.first { $0.kind == .bar }?.rect.width ?? 0, 38, accuracy: 1e-9, "the riff's bar: half the steps, half the width")
        // the 2 × 2 is four of these
        let four = [lane, lane, lane, lane], box = CGRect(x: 0, y: 0, width: 64, height: m.height)
        let grid = fourfoldSceneThumbMarks(four, in: box, metrics: m), qw = (box.width - m.colGap) / 2
        XCTAssertEqual(grid.filter { $0.lane == 3 }, fourfoldSceneThumbLaneMarks(lane, lane: 3, x0: qw + m.colGap, y0: 2 * m.rowH + m.rowGap + m.quarterGap, width: qw, metrics: m))
    }

    /// §5: the words VoiceOver reads on the tab.
    func testWords() {
        var s = state(boxes([(0, 4, nil), (1, 12, nil)]), on: true)
        s.playing = .init(box: 1, scene: 1, startBar: 4, endBar: 16); s.hostPlaying = true
        let now = FourfoldSeqPlayAX.now(fourfoldSeqNowShown(s), s, left: 7)
        XCTAssertEqual(now.label, "Playing row 2"); XCTAssertEqual(now.value, "scene 2, bar 7 of 12")           // SEQ MODE §7.4: the tile counts up
        XCTAssertEqual(FourfoldSeqPlayAX.now(FourfoldSeqNowShown(row: 0, live: true, recording: false), s, left: 1).value, "scene 1, bar 1 of 4")
        XCTAssertEqual((0..<12).map { fourfoldSeqBarOn(start: 4, bars: 12, beat: Double(4 + $0) * 4 + 1, barBeats: 4) }, Array(1...12)); XCTAssertEqual(fourfoldSeqBarOn(start: 4, bars: 12, beat: 16 * 4, barBeats: 4), 1, "a LOOP or HOLD row counts each pass")
        XCTAssertEqual(FourfoldSeqPlayAX.now(nil, s, left: nil).value, "nothing")
        let off = state(boxes([(0, 4, nil)])); XCTAssertEqual(FourfoldSeqPlayAX.now(fourfoldSeqNowShown(off), off, left: nil).value, "scene 1, 4 bars, sequence off")
        XCTAssertEqual(FourfoldSeqPlayAX.next(FourfoldSeqNextShown(row: 2, waiting: true)).label, "Next row 3"); XCTAssertEqual(FourfoldSeqPlayAX.next(FourfoldSeqNextShown(row: 2, waiting: true)).value, "waiting")
        XCTAssertEqual(FourfoldSeqPlayAX.next(nil).value, "none")
        XCTAssertEqual(FourfoldSeqPlayAX.pad(4), "Jump to row 5"); XCTAssertEqual(FourfoldSeqPlayAX.padValue(1, s), "playing"); XCTAssertEqual(FourfoldSeqPlayAX.padValue(2, s), "empty")
        s.jump = 0; XCTAssertEqual(FourfoldSeqPlayAX.padValue(0, s), "waiting")
        XCTAssertEqual(FourfoldSeqPlayAX.lane(1), "Lane 2"); XCTAssertEqual(FourfoldSeqPlayAX.laneValue(false), "muted"); XCTAssertEqual(FourfoldSeqPlayAX.laneValue(true), "sounding")
        XCTAssertEqual(FourfoldSeqPlayAX.whenValue(.end), "end of row"); XCTAssertEqual(FourfoldSeqPlayAX.whenValue(.bar), "next bar")
        XCTAssertEqual(FourfoldSeqPlayAX.recValue(nil), "off"); XCTAssertEqual(FourfoldSeqPlayAX.recValue(FourfoldSeqRecState()), "on"); XCTAssertEqual(FourfoldSeqPlayAX.recValue(FourfoldSeqRecState(started: true, full: true)), "full")
        XCTAssertEqual(FourfoldSeqPlayText.of(12), "/ 12 BAR"); XCTAssertEqual(FourfoldSeqPlayText.when(.end), "END")
    }

    /// Review 2026-12-20: run can always turn a sequence that is on OFF (the editor's run turns it on with nothing to play); REC does not act while a preview shows or its copy is on its way back;
    /// and with SEQ on and the host stopped the now tile's row is not called "first" or "sequence off".
    func testReviewRunRecAndTheStoppedRow() {
        var none = state(boxes([]), on: true)
        XCTAssertTrue(fourfoldSeqPlayCan(none, anySceneFilled: true, editor: true).run, "SEQ on with no playable row: run still turns it off")
        none.on = false
        XCTAssertFalse(fourfoldSeqPlayCan(none, anySceneFilled: true, editor: true).run, "SEQ off with no playable row: run would do nothing")
        var s = state(boxes([(0, 4, nil), (1, 4, nil)]))
        XCTAssertTrue(fourfoldSeqPlayCan(s, anySceneFilled: true, editor: true).rec); XCTAssertFalse(fourfoldSceneCaptureHeld(s))
        s.previewBusy = true
        XCTAssertFalse(fourfoldSeqPlayCan(s, anySceneFilled: true, editor: true).rec, "the copy is on its way back: REC would be refused, so it is dimmed"); XCTAssertFalse(fourfoldSeqRecCan(s))
        XCTAssertTrue(fourfoldSceneCaptureHeld(s), "…and a long press captures nothing (D8): the document still holds the preview")
        s.preview = 1
        XCTAssertTrue(fourfoldSceneCaptureHeld(s)); XCTAssertFalse(fourfoldSeqRecCan(s))
        s.preview = nil; s.previewBusy = false; s.rec = FourfoldSeqRecState()
        XCTAssertTrue(fourfoldSeqRecCan(s), "armed: REC always ends the take")
        var on = state(boxes([(0, 4, nil), (1, 4, nil), (2, 4, nil)]), on: true); on.standing = 2
        let stopped = FourfoldSeqPlayAX.now(fourfoldSeqNowShown(on), on, left: nil)
        XCTAssertEqual(stopped.label, "Row 3"); XCTAssertEqual(stopped.value, "scene 3, 4 bars, stopped")
        on.on = false; on.standing = 0
        XCTAssertEqual(FourfoldSeqPlayAX.now(fourfoldSeqNowShown(on), on, left: nil).label, "First row 1")
    }
}
