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
        var t = FourfoldSeqTabState(document: d); t.canJump = canJump; t.on = on      // SEQ is in no build (OUT GRID §6.4), so a document's switch reads off: the hidden tab's own rules are tested with it as given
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
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true).map { $0.label }, ["OUT", "RATCH", "CC", "SCENES"])
        XCTAssertFalse(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false).contains(.seq), "Compact")
        // Paul 2026-12-24 (OUT GRID §6.4): SEQ is in no build (`fourfoldSeqEnabled`)
        XCTAssertFalse(fourfoldSeqEnabled)
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, seqVisible: true).map { $0.label }, ["OUT", "RATCH", "CC", "SCENES", "SEQ"], "the harness's own checks")
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false, seqVisible: true), [.out, .ratch, .cc], "no SEQ tab without SCENES")
        XCTAssertEqual(fourfoldSeqFallbackTab(.seq, seqEnabled: false), .out, "a SEQ selection shows OUT"); XCTAssertEqual(fourfoldSeqFallbackTab(.seq, seqEnabled: true), .seq)
        XCTAssertEqual(fourfoldSeqFallbackTab(.cc, seqEnabled: false), .cc)
        XCTAssertFalse(fourfoldSeqSwitchRead(stored: true, enabled: false), "a stored SEQ switch reads off in a build without SEQ: a saved sequence never plays unseen")
        XCTAssertTrue(fourfoldSeqSwitchRead(stored: true, enabled: true)); XCTAssertFalse(fourfoldSeqSwitchRead(stored: nil, enabled: true)); XCTAssertFalse(fourfoldSeqSwitchRead(stored: false, enabled: true))
        var doc = PluginState.makeInit(); doc.fourfoldSeqOn = true
        XCTAssertEqual(doc.fourfoldSeqOnResolved, fourfoldSeqEnabled, "the document reads its switch through the flag"); XCTAssertEqual(doc.fourfoldSeqOn, true, "…and the stored value is not touched")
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
        XCTAssertEqual(fourfoldSeqNeed(walk: walk, done: .none, beat: 13, barBeats: 4, running: false, jump: j)?.box, 0, "stopped: the box at the host's position, never the jump")
    }
    // MARK: §3 the picker's copy (tests 6, 9, 10 — the pure halves; the audio unit's are in `run.sh --seq`)
    private func twoScenes() -> PluginState {
        var d = PluginState.makeInit(); d.euclideousLines = d.euclideousLinesResolved
        var ls = d.euclideousLinesResolved; ls[0].riffOn = true; ls[1].riffOn = false; d.euclideousLines = ls; fourfoldCaptureScene(0, in: &d)
        ls[0].riffOn = false; ls[1].riffOn = true; d.euclideousLines = ls; fourfoldCaptureScene(1, in: &d)
        return d
    }
    /// Tests 6 and 9: the copy holds every scene field, the active scene and (through them) the edited state; putting it back restores them exactly, whatever was previewed or edited since. A save holds the copy.
    func testTheKeptCopyComesBackExactly() {
        var d = twoScenes()
        d.euclideousKeyRoot = (d.euclideousKeyRootResolved + 5) % 12                      // an uncaptured edit: scene 2 is active and EDITED
        XCTAssertTrue(fourfoldSceneEdited(document: d)); XCTAssertEqual(d.fourfoldActiveSceneResolved, 1)
        let before = d, pv = FourfoldScenePreview(document: d, slot: 0)
        XCTAssertTrue(pv.isRestored(d))
        fourfoldLoadScene(0, in: &d)                                                      // the preview
        XCTAssertFalse(fourfoldSceneEdited(document: d)); XCTAssertEqual(d.fourfoldActiveSceneResolved, 0); XCTAssertFalse(pv.isRestored(d))
        var ls = d.euclideousLinesResolved; ls[2].pulses = (ls[2].pulses + 3) % 8; d.euclideousLines = ls   // an edit made during the preview goes with it (Paul)
        let back = pv.restored(d)
        XCTAssertEqual(FourfoldSceneFields(document: back), FourfoldSceneFields(document: before), "every scene field: what a save holds during the preview, and what leaving lands")
        XCTAssertEqual(back.fourfoldActiveScene, before.fourfoldActiveScene); XCTAssertEqual(back.fourfoldScenes, before.fourfoldScenes)
        XCTAssertEqual(back, pv.restored(before), "…and nothing else moves (an unset chord grid comes back spelled out, which reads the same)")
        XCTAssertTrue(fourfoldSceneEdited(document: pv.restored(d)), "the edited state comes back with it")
        var none = PluginState.makeInit(); none.euclideousLines = none.euclideousLinesResolved; fourfoldCaptureScene(3, in: &none); none.fourfoldActiveScene = nil
        let pn = FourfoldScenePreview(document: none, slot: 3); var x = none; fourfoldLoadScene(3, in: &x)
        XCTAssertNil(pn.restored(x).fourfoldActiveScene, "no scene was active: none is, again")
        // a box edit made while the preview shows is NOT a scene field: it stays
        var b = FourfoldSeqBoxes(); b[0] = FourfoldSeqBox(scene: 0); d.fourfoldSeqBoxes = b
        XCTAssertEqual(pv.restored(d).fourfoldSeqBoxes, b)
    }
    /// §3.6 the director's half: the copy lands back on the next bar line while playing — NOW or BAR — and at once when stopped; it waits as a tap does and survives a jump of the transport; a stop applies it.
    func testTheCopyLandsBackOnTheNextBarLine() {
        typealias D = FourfoldSceneDirector
        func clock(_ beat: Double, running: Bool = true) -> D.Clock { .init(beat: beat, barBeats: 4, tempo: 120, running: running) }
        func page(landed: UInt64 = 0, run: UInt32 = 0, seq: D.Seq? = nil) -> D.Page { .init(active: 0, edited: false, held: false, settled: true, rev: 1, revertBars: 0, paused: false, landedToken: landed, run: run, seq: seq) }
        var d = D()
        XCTAssertEqual(d.restore(clock: clock(5, running: false), rev: 1, run: 0), .applyNow(slot: D.restoreSlot), "stopped: at once")
        guard case .stage(let s) = d.restore(clock: clock(5), rev: 1, run: 0) else { return XCTFail() }
        XCTAssertEqual(s.kind, .restore); XCTAssertEqual(s.slot, D.restoreSlot); XCTAssertEqual(s.landingBeat, 8); XCTAssertFalse(s.lateOK); XCTAssertEqual(d.queued, D.restoreSlot)
        XCTAssertEqual(d.tick(clock: clock(6), page: page()), .none)
        guard case .stage(let again) = d.tick(clock: clock(1), page: page(run: 1)) else { return XCTFail("a jump: prepared again") }
        XCTAssertEqual(again.kind, .restore); XCTAssertEqual(again.landingBeat, 4)
        var stop = d; XCTAssertEqual(stop.tick(clock: clock(2, running: false), page: page(run: 1)), .applyNow(slot: D.restoreSlot)); XCTAssertNil(stop.queued)
        guard case .commit(let c) = d.tick(clock: clock(4.1), page: page(landed: again.token, run: 1)) else { return XCTFail() }
        XCTAssertEqual(c.kind, .restore); XCTAssertNil(d.queued, "landed: nothing waits")
        // a preview still waiting when the picker is left is called off; a box start standing ready is withdrawn when a preview begins
        var w = D(); _ = w.tap(slot: 2, sw: .bar, clock: clock(5), rev: 1, run: 0)
        XCTAssertEqual(w.dropQueue(), .clear); XCTAssertNil(w.queued); XCTAssertNil(w.staged); XCTAssertEqual(w.dropQueue(), .none)
        var q = D(); _ = q.tick(clock: clock(13), page: page(seq: D.Seq(slot: 7, line: 16, late: false, start: 16, box: 1, startBar: 4)))
        XCTAssertEqual(q.dropSeqStage(), .clear); XCTAssertEqual(q.dropSeqStage(), .none)
        XCTAssertEqual({ if case .stage(let t) = q.tap(slot: 2, sw: .bar, clock: clock(13.5), rev: 1, run: 0) { return t.landingBeat }; return -1 }(), 16, "…so the preview keeps its own line")
    }
    /// §3.9: previews and the copy landing back are logged apart from loads (undo steps) and from reverts and box starts (which rewrite the history); two in a row fold into one.
    func testPreviewsAreLoggedApart() {
        let f = FourfoldSceneFields(document: twoScenes())
        var log: [FourfoldSceneLanding] = []
        func add(_ k: FourfoldSceneDirector.Kind) { fourfoldSceneLog(&log, add: FourfoldSceneLanding(kind: k, before: nil, fields: f)) }
        add(.seq); add(.preview); add(.preview); add(.restore); add(.seq); add(.revert); add(.load); add(.preview)
        XCTAssertEqual(log.map { $0.kind }, [.seq, .restore, .revert, .load, .preview], "a preview never swallows a box start's rewrite, nor the other way round")
    }
    // MARK: review 2026-12-19
    /// A landing written down before the clock has crossed its line (the clock reads the start of the last render window) is not a missed line: nothing is due, with or without a jump still held.
    func testALandingAheadOfTheClockIsNotAMissedLine() {
        let b = boxes([(0, 4, nil), (1, 4, nil), (2, 2, nil)]), filled = (0..<16).map { $0 < 4 }, walk = FourfoldSeqWalk(boxes: b, filled: filled)
        XCTAssertNil(fourfoldSeqNeed(walk: walk, done: .box(1, startBar: 4), beat: 15.97, barBeats: 4, running: true), "box 2 is written down for bar 5; the clock still reads bar 4: box 1 is NOT due again")
        XCTAssertNil(fourfoldSeqNeed(walk: walk, done: .box(1, startBar: 4), beat: 16.01, barBeats: 4, running: true), "…and once the clock is there, nothing is due either")
        let j = fourfoldSeqJumpTap(waiting: nil, box: 2, boxes: b, filled: filled, beat: 5, barBeats: 4, marginBeats: 0.12)
        XCTAssertNil(fourfoldSeqNeed(walk: walk, done: .box(2, startBar: 2), beat: 7.97, barBeats: 4, running: true, jump: j), "the same with a jump's landing")
        XCTAssertEqual(fourfoldSeqNeed(walk: walk, done: .box(0, startBar: 0), beat: 17, barBeats: 4, running: true)?.late, true, "a line really missed is still caught up")
        // a jump cannot be cancelled or replaced once its landing is on its way (inside the margin of its line, or past it)
        XCTAssertEqual(fourfoldSeqJumpTap(waiting: j, box: 2, boxes: b, filled: filled, beat: 7.95, barBeats: 4, marginBeats: 0.12), j)
        XCTAssertEqual(fourfoldSeqJumpTap(waiting: j, box: 1, boxes: b, filled: filled, beat: 7.95, barBeats: 4, marginBeats: 0.12), j)
        XCTAssertEqual(fourfoldSeqJumpTap(waiting: j, box: 2, boxes: b, filled: filled, beat: 8.01, barBeats: 4, marginBeats: 0.12), j, "just past the line, before the clock has handed the walk over: not a cancel")
        XCTAssertNil(fourfoldSeqJumpTap(waiting: j, box: 2, boxes: b, filled: filled, beat: 7.5, barBeats: 4, marginBeats: 0.12), "with time to spare it is")
        // a jump whose box has been cleared is no jump
        XCTAssertEqual(j?.startsOnItsOrigin, true)
        var cleared = b; cleared[2] = nil
        XCTAssertEqual(FourfoldSeqWalk(boxes: cleared, filled: filled, origin: j!.origin).startsOnItsOrigin, false)
        XCTAssertEqual(FourfoldSeqWalk(boxes: FourfoldSeqBoxes(), filled: filled, origin: j!.origin).startsOnItsOrigin, false)
    }
    /// Review 2026-12-20: a preview's history marker that no longer matches the history (it was left standing by a preview that ended with no copy landing) rewrites nothing.
    func testAStalePreviewMarkerLeavesTheHistoryAlone() {
        var d = PluginState.makeInit(); d.euclideousLines = d.euclideousLinesResolved
        fourfoldCaptureScene(0, in: &d); fourfoldCaptureScene(1, in: &d)
        let copy = FourfoldSceneFields(document: d)
        let a = snap(d) { $0.keyRoot = 1 }, b = snap(d) { $0.keyRoot = 2 }, b2 = snap(d) { $0.keyRoot = 5 }, c = snap(d) { $0.keyRoot = 3 }, cur = snap(d) { $0.keyRoot = 4 }
        XCTAssertEqual(fourfoldPreviewHistory(before: [a, b], now: [a, b2, c], current: cur, scene: copy, active: 1), [a, b2, c], "nothing of the marker is in the history: no step is rewritten or dropped")
        XCTAssertEqual(fourfoldPreviewHistory(before: [a], now: [a, c], current: cur, scene: copy, active: 1).first, a, "a marker that matches still works")
    }
    private func snap(_ d: PluginState, change: (inout EuclideousUndoSnapshot) -> Void = { _ in }) -> EuclideousUndoSnapshot {
        var s = EuclideousUndoSnapshot(lines: d.euclideousLinesResolved, riff: d.euclideousRiffResolved, resetSpanBars: 0, keyRoot: d.euclideousKeyRootResolved, keyType: d.euclideousKeyTypeResolved,
                               chordSets: d.euclideousChordSetsResolved, activeChordSet: d.activeChordSetResolved, noteSource: d.euclideousNoteSourceResolved, sourcePlan: d.euclideousSourcePlan,
                               riffs: d.riffsResolved, activeRiff: d.activeRiffResolved, lanesSeq: EuclideousLanesSeq(), riffsSeq: EuclideousRiffsSeq(),
                               emitterRatchets: d.euclideousEmitterRatchetsResolved, emitterCCs: d.euclideousEmitterCCsResolved, outputMutes: d.euclideousOutputMutesResolved,
                               riffPoly: d.riffPolyResolved, polyRiff: d.polyRiff, stackMaster: d.stackMasterResolved, gridChance: d.euclideousGridChanceResolved, gateGrid: d.gateGridResolved, minNoteMs: d.minNoteMsResolved,
                               velocityGrid: d.velocityGridResolved, allChain: d.allChainResolved)
        change(&s); return s
    }
    /// A box edit's undo step is no scene boundary: a box start rewrites the scene inside it, and undoing it puts back the boxes and nothing else.
    func testABoxEditStepCarriesTheBoxesOnly() {
        var d = twoScenes()                                                              // scene 2 active
        var b = FourfoldSeqBoxes(); b[0] = FourfoldSeqBox(scene: 0); d.fourfoldSeqBoxes = b
        var step = FourfoldSceneStep(document: d, preset: false); step.boxesOnly = true
        var later = d; fourfoldLoadScene(0, in: &later); later.fourfoldSeqBoxes = nil     // the sequence has moved on to scene 1, and the boxes were edited
        var back = later; step.apply(to: &back)
        XCTAssertEqual(back.fourfoldSeqBoxes, b, "the boxes come back"); XCTAssertEqual(back.fourfoldActiveScene, later.fourfoldActiveScene, "…and the active scene is left alone"); XCTAssertEqual(back.fourfoldScenes, later.fourfoldScenes)
        var whole = later; FourfoldSceneStep(document: d, preset: false).apply(to: &whole); XCTAssertEqual(whole.fourfoldActiveScene, d.fourfoldActiveScene, "a capture or load step still puts everything back")
        // the history: [an edit] [a box edit] — then scene 1 lands as a box start
        let scene1 = FourfoldSceneFields(document: later)
        let edit = snap(d) { $0.keyRoot = ($0.keyRoot + 1) % 12 }, boxEdit = snap(d) { $0.sceneStep = step }
        let h = fourfoldSceneRewriteHistory(past: [edit, boxEdit], future: [], current: snap(d), scene: scene1)
        XCTAssertEqual(h.past.count, 1, "the edit the box start took away is gone; the box edit's step stays")
        XCTAssertEqual(h.past.last?.sceneStep, step); XCTAssertEqual(h.past.last?.withSceneFields(scene1), h.past.last, "…holding the scene that sounds now, so undoing it changes no scene")
        var capture = boxEdit; capture.sceneStep?.boxesOnly = false
        XCTAssertEqual(fourfoldSceneRewriteHistory(past: [edit, capture], future: [], current: snap(d), scene: scene1).past, [edit, capture], "a capture's step is still a boundary: nothing behind it is touched")
    }
    /// When the picker's copy lands back, the steps recorded during the preview stay — with the copy's scene inside them — and only an edit to the previewed scene itself is dropped.
    func testStepsRecordedDuringAPreviewSurviveIt() {
        let d = twoScenes()                                                              // scene 2 active: the copy
        let copy = FourfoldSceneFields(document: d)
        var p = d; fourfoldLoadScene(0, in: &p)                                           // previewing scene 1
        let old = snap(d) { $0.keyRoot = ($0.keyRoot + 2) % 12 }                           // a step from before the preview
        let master = snap(p) { $0.riffMaster.toggle() }                                   // a header master, switched during the preview (no scene field): its step holds the page before the switch
        let laneEdit = master                                                            // before that, an edit to the previewed scene's lanes: its step differs from the next only in the scene
        var captureStep = snap(p); captureStep.sceneStep = FourfoldSceneStep(document: p, preset: false)   // a capture made during the preview
        var boxStep = snap(p); boxStep.sceneStep = FourfoldSceneStep(document: p, preset: false); boxStep.sceneStep?.boxesOnly = true
        var current = snap(p); current.riffMaster = master.riffMaster; current.riffMaster.toggle()
        let out = fourfoldPreviewHistory(before: [old], now: [old, laneEdit, master, captureStep, boxStep], current: current, scene: copy, active: 1)
        XCTAssertEqual(out.first, old, "what was there before is untouched")
        XCTAssertEqual(out.count, 4, "the lane edit went with the preview; the master, the capture and the box edit keep their steps — \(out.count)")
        XCTAssertTrue(out.dropFirst().allSatisfy { $0.withSceneFields(copy) == $0 }, "every step recorded during the preview holds the copy's scene: undoing one never brings the preview back")
        XCTAssertEqual(out[1].riffMaster, master.riffMaster)
        XCTAssertEqual(out[2].sceneStep?.active, 1, "the capture's step puts the COPY's active scene back, not the previewed one"); XCTAssertEqual(out[2].sceneStep?.bank, captureStep.sceneStep?.bank)
        XCTAssertEqual(out[3].sceneStep?.boxesOnly, true)
        XCTAssertEqual(fourfoldPreviewHistory(before: [old], now: [old], current: snap(p), scene: copy, active: 1), [old], "nothing recorded: nothing changes")
        XCTAssertEqual(fourfoldPreviewHistory(before: [old, old], now: [old, master], current: current, scene: copy, active: 1).count, 2, "the history's cap dropped a step from the front: the tail is still found")
    }
}
