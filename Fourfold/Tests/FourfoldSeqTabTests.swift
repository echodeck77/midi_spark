//  FourfoldSeqTabTests.swift
//  SEQ ferry 2 (Docs/ferry-seq-tab.md) §6: the SEQ tab's layout, taps, edits and words — pure functions.

import XCTest

final class FourfoldSeqTabTests: XCTestCase {
    private func boxes(_ list: [(scene: Int, bars: Int, next: Int?)?]) -> FourfoldSeqBoxes {
        var b = FourfoldSeqBoxes()
        for (i, x) in list.enumerated() { b[i] = x.map { FourfoldSeqBox(scene: $0.scene, bars: $0.bars, next: $0.next) } }
        return b
    }
    private func state(_ b: FourfoldSeqBoxes, filledSlots: Set<Int> = [0, 1, 2, 3], on: Bool = false, canJump: Bool = false) -> FourfoldSeqTabState {
        var d = PluginState.makeInit(); d.euclideousLines = d.euclideousLinesResolved
        for s in filledSlots.sorted() { fourfoldCaptureScene(s, in: &d) }
        d.fourfoldSeqBoxes = b; d.fourfoldSeqOn = on ? true : nil
        var t = FourfoldSeqTabState(document: d); t.canJump = canJump
        return t
    }

    /// Test 1: at every FULL size nothing clips, every box is 44 pt or flagged, and the top row is the same whatever is selected (it is a function of the size alone). Compact has no SEQ tab.
    func testFramesAtEveryFullSize() {
        for (name, size) in [("landscape ref", EuclideousScaleToFit.landscapeRef), ("portrait ref", EuclideousScaleToFit.portraitRef), ("Pro 11", CGSize(width: 1210, height: 834)), ("Air 13", CGSize(width: 1366, height: 1024)),
                             ("Pro 13", CGSize(width: 1376, height: 1032)), ("Pro 11 portrait", CGSize(width: 834, height: 1210)), ("Air 13 portrait", CGSize(width: 1024, height: 1366)), ("Pro 13 portrait", CGSize(width: 1032, height: 1376))] {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize), body = euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height)
            let L = FourfoldSeqLayout(body: body), area = CGRect(origin: .zero, size: body).insetBy(dx: -0.01, dy: -0.01), b = L.boxes[0].size
            print("SEQ \(name): panel \(page.seq.size) box \(b) buttons \(L.scene.size) bars-number x \(FourfoldSeqLayout.barsNumber(16, in: b).minX) thumb ends \(FourfoldSeqLayout.thumb(in: b).maxX) floors \(L.floors)")
            XCTAssertEqual(L.floors, [], name)
            for r in [L.run, L.scene, L.bars, L.next, L.clear] + L.boxes { XCTAssertTrue(area.contains(r), "\(name) \(r)") }
            XCTAssertEqual(L.run.width, 42); XCTAssertEqual(L.clear.width, 30); XCTAssertEqual(L.run.height, 30)
            XCTAssertEqual(L.scene.width, L.bars.width, accuracy: 1e-9); XCTAssertEqual(L.bars.width, L.next.width, accuracy: 1e-9)
            for (a, c) in [(L.run, L.scene), (L.scene, L.bars), (L.bars, L.next), (L.next, L.clear)] { XCTAssertEqual(c.minX - a.maxX, 5, accuracy: 1e-9) }
            XCTAssertEqual(L.clear.maxX, L.boxes[3].maxX, accuracy: 1e-9); XCTAssertEqual(L.run.minX, L.boxes[0].minX, accuracy: 1e-9)
            XCTAssertEqual(L.boxes[0].minY - L.run.maxY, 8, accuracy: 1e-9)
            XCTAssertEqual(L.boxes, FourfoldScenesLayout(body: body).slots, "the boxes are where the SCENES slots are")
            // inside a box: everything within the inset, the map's sixteen squares inside its block
            let inner = CGRect(origin: .zero, size: b).insetBy(dx: FourfoldSeqLayout.inset - 0.01, dy: FourfoldSeqLayout.inset - 0.01), map = FourfoldSeqLayout.map(in: b)
            for r in [map, FourfoldSeqLayout.thumb(in: b), FourfoldSeqLayout.barsWord(in: b), FourfoldSeqLayout.barsNumber(16, in: b)] { XCTAssertTrue(inner.contains(r), "\(name) \(r) in \(b)") }
            let sq = FourfoldSeqLayout.mapSquares(map)
            XCTAssertEqual(sq.count, 16); XCTAssertTrue(sq.allSatisfy { map.insetBy(dx: 3.49, dy: 3.49).contains($0) }); XCTAssertEqual(sq[1].minX - sq[0].maxX, 1.5, accuracy: 1e-9); XCTAssertEqual(sq[0].width, 3.5)
            XCTAssertEqual(FourfoldSeqLayout.thumb(in: b).width, 24); XCTAssertEqual(FourfoldSeqLayout.thumb(in: b).minX - map.maxX, 4, accuracy: 1e-9)
            XCTAssertGreaterThan(euclideousSeqTabWidth(count: 5, contentWidth: body.width), FourfoldScenesLayout.textW("SCENES", 12) + 8, "\(name): five tabs, the widest label fits")
        }
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true).map { $0.label }, ["MUTE", "RATCH", "CC", "SCENES", "SEQ"])
        XCTAssertFalse(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false).contains(.seq), "Compact, and a release build")
        XCTAssertEqual(fourfoldSceneFallbackTab(previous: .seq), .default); XCTAssertTrue(EuclideousSeqTab.seq.isSceneTab); XCTAssertFalse(EuclideousSeqTab.cc.isSceneTab)
        // a size too small is flagged, never clamped
        XCTAssertTrue(FourfoldSeqLayout(body: CGSize(width: 240, height: 200)).floors.contains(.barsOverThumb))
    }
    /// What a box shows: its scene, bars and next; a box whose slot is empty has no slot lit; an empty box.
    func testLooksAndWords() {
        let s = state(boxes([(0, 4, nil), (1, 8, 0), (9, 2, 2), nil]))
        XCTAssertEqual(s.boxes[0].filled, true); XCTAssertEqual(s.boxes[1].bars, 8); XCTAssertEqual(s.boxes[0].slotFilled, true)
        XCTAssertEqual(s.boxes[2].slotFilled, false, "slot 10 holds nothing"); XCTAssertEqual(s.boxes[3].filled, false)
        XCTAssertEqual(FourfoldSeqText.next(box: 0, nil), .following); XCTAssertEqual(FourfoldSeqText.next(box: 1, 0), .jump(1)); XCTAssertEqual(FourfoldSeqText.next(box: 2, 2), .hold); XCTAssertEqual(FourfoldSeqText.bars(16), "16 BAR")
        var t = s; t.playing = .init(box: 1, scene: 1, startBar: 4, endBar: 12); t.jump = 0
        XCTAssertEqual(FourfoldSeqAX.box(0), "Step 1")
        XCTAssertEqual(FourfoldSeqAX.value(0, t, selected: 0), "scene 1, 4 bars, then step 2, selected, jump waiting")
        XCTAssertEqual(FourfoldSeqAX.value(1, t, selected: 0), "scene 2, 8 bars, then step 1, playing")
        XCTAssertEqual(FourfoldSeqAX.value(2, t, selected: nil), "scene 10, 2 bars, then hold"); XCTAssertEqual(FourfoldSeqAX.value(3, t, selected: nil), "empty")
        XCTAssertEqual(FourfoldSeqAX.value(15, state(boxes([nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, (0, 1, nil)])), selected: nil), "scene 1, 1 bar, then step 1")
        XCTAssertEqual(FourfoldSeqAX.scene(t, selected: 1), "scene 2"); XCTAssertEqual(FourfoldSeqAX.bars(t, selected: 1), "8 bars"); XCTAssertEqual(FourfoldSeqAX.next(t, selected: 2), "hold"); XCTAssertEqual(FourfoldSeqAX.next(t, selected: 3), "none")
    }
    /// §1.5: the playing box's bar grows over its bars from the host position; a HOLD box has none.
    func testThePlayingBar() {
        let p = FourfoldSeqWalk.Position(box: 1, scene: 1, startBar: 4, endBar: 12)
        XCTAssertEqual(fourfoldSeqProgress(p, beat: 16, barBeats: 4), 0); XCTAssertEqual(fourfoldSeqProgress(p, beat: 32, barBeats: 4), 0.5); XCTAssertEqual(fourfoldSeqProgress(p, beat: 99, barBeats: 4), 1); XCTAssertEqual(fourfoldSeqProgress(p, beat: 3, barBeats: 4), 0)
        XCTAssertNil(fourfoldSeqProgress(.init(box: 1, scene: 1, startBar: 4, endBar: nil), beat: 20, barBeats: 4), "HOLD")
    }
    /// Tests 2–4 (the tab's half): a tap selects; a second tap is a jump only while SEQ runs, on a playable box; NEXT's target; what is dimmed.
    func testTaps() {
        let stopped = state(boxes([(0, 4, nil), (9, 4, nil), nil])), running = state(boxes([(0, 4, nil), (9, 4, nil), nil]), on: true, canJump: true)
        var sel = FourfoldSeqSelection()
        XCTAssertEqual(sel.enabled(stopped).scene, false); XCTAssertEqual(sel.enabled(stopped).edit, false)
        XCTAssertNil(sel.tap(0, state: stopped)); XCTAssertEqual(sel.box, 0)
        XCTAssertNil(sel.tap(0, state: stopped), "SEQ is not running: a second tap is nothing")
        XCTAssertEqual(sel.tap(0, state: running), .jump(box: 0))
        XCTAssertNil(sel.tap(1, state: running)); XCTAssertEqual(sel.box, 1); XCTAssertNil(sel.tap(1, state: running), "its slot is empty: the walk cannot start there")
        XCTAssertNil(sel.tap(2, state: running)); XCTAssertNil(sel.tap(2, state: running), "an empty box")
        XCTAssertEqual(sel.enabled(running).scene, true, "an empty box can be given a scene"); XCTAssertEqual(sel.enabled(running).edit, false, "…but not bars, next or clear")
        _ = sel.tap(0, state: running); XCTAssertEqual(sel.enabled(running).edit, true)
        sel.choosingNext = true
        XCTAssertEqual(sel.tap(5, state: running), .next(box: 0, tapped: 5)); XCTAssertFalse(sel.choosingNext); XCTAssertEqual(sel.box, 0, "choosing a target does not move the selection")
        sel.choosingNext = true; XCTAssertEqual(sel.tap(0, state: running), .next(box: 0, tapped: 0), "the selected box itself: HOLD")
        XCTAssertNil(sel.tap(99, state: running))
    }
    /// Tests 3, 4, 8 (the edits): bars steps and wraps; the following box sets none, the box itself HOLD; clear empties; a scene on an empty box creates it with 4 bars.
    func testEdits() {
        XCTAssertEqual([1, 2, 4, 8, 16].map(fourfoldSeqBarsNext), [2, 4, 8, 16, 1])
        var b = boxes([(0, 4, nil), (1, 16, nil)])
        XCTAssertTrue(fourfoldSeqApply(.bars(box: 0), to: &b)); XCTAssertEqual(b[0]?.bars, 8)
        XCTAssertTrue(fourfoldSeqApply(.bars(box: 1), to: &b)); XCTAssertEqual(b[1]?.bars, 1)
        XCTAssertFalse(fourfoldSeqApply(.bars(box: 5), to: &b), "an empty box: nothing, and no undo step")
        XCTAssertTrue(fourfoldSeqApply(.next(box: 0, tapped: 7), to: &b)); XCTAssertEqual(b[0]?.next, 7)
        XCTAssertTrue(fourfoldSeqApply(.next(box: 0, tapped: 1), to: &b)); XCTAssertNil(b[0]?.next, "the following box: none")
        XCTAssertTrue(fourfoldSeqApply(.next(box: 0, tapped: 0), to: &b)); XCTAssertEqual(b[0]?.next, 0, "itself: HOLD")
        XCTAssertEqual(fourfoldSeqNextFor(box: 15, tapped: 0), nil, "box 16 is followed by box 1")
        XCTAssertTrue(fourfoldSeqApply(.scene(box: 0, slot: 3), to: &b)); XCTAssertEqual(b[0], FourfoldSeqBox(scene: 3, bars: 8, next: 0), "only the scene changes")
        XCTAssertTrue(fourfoldSeqApply(.scene(box: 9, slot: 2), to: &b)); XCTAssertEqual(b[9], FourfoldSeqBox(scene: 2, bars: 4, next: nil))
        XCTAssertFalse(fourfoldSeqApply(.scene(box: 9, slot: 2), to: &b)); XCTAssertFalse(fourfoldSeqApply(.scene(box: 9, slot: 99), to: &b))
        XCTAssertTrue(fourfoldSeqApply(.clear(box: 0), to: &b)); XCTAssertNil(b[0]); XCTAssertFalse(fourfoldSeqApply(.clear(box: 0), to: &b))
    }
    /// Test 2 (the walk's half): a jump waits for the next bar line and the walk goes on from that box; the same box again cancels; another box replaces; inside the margin it takes the line after.
    func testTheWaitingJump() {
        typealias D = FourfoldSceneDirector
        let b = boxes([(0, 4, nil), (1, 4, nil), (2, 4, nil), (9, 4, nil), nil]), filled = (0..<16).map { $0 < 4 }
        let walk = FourfoldSeqWalk(boxes: b, filled: filled)
        func tap(_ w: FourfoldSeqWalk?, _ box: Int, at beat: Double) -> FourfoldSeqWalk? { fourfoldSeqJumpTap(waiting: w, box: box, boxes: b, filled: filled, beat: beat, barBeats: 4, marginBeats: 0.12) }
        let j = tap(nil, 2, at: 5)
        XCTAssertEqual(j?.origin, FourfoldSeqOrigin(box: 2, bar: 2), "box 3 on bar 3's line")
        XCTAssertEqual(j?.at(bar: 2), .init(box: 2, scene: 2, startBar: 2, endBar: 6)); XCTAssertEqual(j?.at(bar: 6)?.box, 0, "…and on from there (box 4's slot is empty: round to box 1)")
        XCTAssertNil(tap(j, 2, at: 6), "the same box again: cancelled")
        XCTAssertEqual(tap(j, 1, at: 6)?.origin, FourfoldSeqOrigin(box: 1, bar: 2), "another box: replaced")
        XCTAssertEqual(tap(j, 3, at: 6), j, "a box whose slot is empty, and an empty box: nothing changes"); XCTAssertEqual(tap(j, 4, at: 6), j); XCTAssertNil(tap(nil, 4, at: 6))
        XCTAssertEqual(tap(nil, 2, at: 7.95)?.origin.bar, 3, "inside the margin of bar 3's line: the line after")
        // what the sequence needs: nothing new until the jump's bar is the next one; then the jump's box, exactly on the line; with no jump, nothing mid-box
        let done = FourfoldSeqDone.box(0, startBar: 0)
        XCTAssertNil(fourfoldSeqNeed(walk: walk, done: done, beat: 5, barBeats: 4, running: true))
        XCTAssertEqual(fourfoldSeqNeed(walk: walk, done: done, beat: 5, barBeats: 4, running: true, jump: j), D.Seq(slot: 2, line: 8, late: false, start: 8, box: 2, startBar: 2))
        let far = tap(nil, 2, at: 7.95)
        XCTAssertNil(fourfoldSeqNeed(walk: walk, done: done, beat: 7.95, barBeats: 4, running: true, jump: far), "its line is two bars off: not yet")
        XCTAssertEqual(fourfoldSeqNeed(walk: walk, done: done, beat: 8.5, barBeats: 4, running: true, jump: far)?.line, 12)
        // a jump onto the line where the walk's own next box starts takes that line
        XCTAssertEqual(fourfoldSeqNeed(walk: walk, done: done, beat: 13, barBeats: 4, running: true)?.box, 1)
        XCTAssertEqual(fourfoldSeqNeed(walk: walk, done: done, beat: 13, barBeats: 4, running: true, jump: tap(nil, 2, at: 13))?.box, 2)
        XCTAssertNil(fourfoldSeqNeed(walk: walk, done: .none, beat: 13, barBeats: 4, running: false, jump: j)?.box == 2 ? 1 : nil, "stopped: the box at the host's position, never the jump")
    }
}
