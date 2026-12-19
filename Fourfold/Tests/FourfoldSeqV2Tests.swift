//  FourfoldSeqV2Tests.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §8 — the engine's pure functions: bars 1–64, END lines, skip, insert and remove, and what an undo step carries.

import XCTest

final class FourfoldSeqV2Tests: XCTestCase {
    private func boxes(_ list: [(scene: Int, bars: Int, next: Int?)?]) -> FourfoldSeqBoxes {
        var b = FourfoldSeqBoxes()
        for (i, x) in list.enumerated() { b[i] = x.map { FourfoldSeqBox(scene: $0.scene, bars: $0.bars, next: $0.next) } }
        return b
    }
    private let all = [Bool](repeating: true, count: 16)

    /// Test 1: any whole number 1–64 is kept; anything else reads as 4; a session saved before v2 loads unchanged.
    func testBarsFromOneToSixtyFour() throws {
        var b = FourfoldSeqBoxes()
        for (i, n) in [1, 3, 12, 64, 0, 65, -2].enumerated() { b[i] = FourfoldSeqBox(scene: i, bars: n) }
        XCTAssertEqual((0..<7).map { b[$0]!.bars }, [1, 3, 12, 64, 4, 4, 4])
        var d = PluginState.makeInit(); d.fourfoldSeqBoxes = boxes([(0, 4, nil), (3, 16, 0), nil, (9, 1, 3), (2, 37, nil)])
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        let data = try enc.encode(d), back = try JSONDecoder().decode(PluginState.self, from: data)
        XCTAssertEqual(back.fourfoldSeqBoxes, d.fourfoldSeqBoxes); XCTAssertEqual(try enc.encode(back), data)
        XCTAssertEqual(back.fourfoldSeqJumpWhenResolved, .bar); XCTAssertNil(back.fourfoldSeqJumpWhen)
        d.fourfoldSeqJumpWhen = .end
        XCTAssertEqual(try JSONDecoder().decode(PluginState.self, from: try enc.encode(d)).fourfoldSeqJumpWhenResolved, .end)
    }
    /// Test 6.
    func testHalveDoubleAndStep() {
        XCTAssertEqual([12, 3, 1, 5, 64].map(fourfoldSeqBarsHalved), [6, 2, 1, 3, 32])
        XCTAssertEqual([4, 48, 32, 33, 64, 1].map(fourfoldSeqBarsDoubled), [8, 64, 64, 64, 64, 2])
        XCTAssertEqual(fourfoldSeqBarsStepped(1, by: -1), 1); XCTAssertEqual(fourfoldSeqBarsStepped(64, by: 1), 64); XCTAssertEqual(fourfoldSeqBarsStepped(7, by: 1), 8)
        var b = boxes([(0, 4, nil)])
        XCTAssertTrue(fourfoldSeqApply(.setBars(box: 0, bars: 37), to: &b)); XCTAssertEqual(b[0]?.bars, 37)
        XCTAssertTrue(fourfoldSeqApply(.setBars(box: 0, bars: 99), to: &b)); XCTAssertEqual(b[0]?.bars, 64)
        XCTAssertFalse(fourfoldSeqApply(.setBars(box: 0, bars: 64), to: &b)); XCTAssertFalse(fourfoldSeqApply(.setBars(box: 1, bars: 8), to: &b), "an empty row has no bars")
    }
    /// Test 7: insert at row 3 with a jump from row 8 to row 3 — it reads row 9 to row 4, and row 3 is empty. Refused when row 16 is filled.
    func testInsert() {
        var b = boxes([(0, 4, nil), (1, 2, nil), (2, 8, nil), (3, 4, 3), nil, nil, nil, (7, 4, 2)])
        b[14] = FourfoldSeqBox(scene: 9, bars: 1, next: 15)                                      // points at the empty row 16, which an insert pushes off
        let out = fourfoldSeqMoved(b, by: .insert(2))!
        XCTAssertNil(out[2]); XCTAssertEqual(out[3], FourfoldSeqBox(scene: 2, bars: 8, next: nil)); XCTAssertEqual(out[8], FourfoldSeqBox(scene: 7, bars: 4, next: 3), "row 9 to row 4")
        XCTAssertEqual(out[4], FourfoldSeqBox(scene: 3, bars: 4, next: 4), "a LOOP row still loops"); XCTAssertEqual(out[0], b[0]); XCTAssertEqual(out[1], b[1])
        XCTAssertEqual(out[15], FourfoldSeqBox(scene: 9, bars: 1, next: nil), "a next at the row pushed off is none")
        var full = b; full[15] = FourfoldSeqBox(scene: 1)
        XCTAssertNil(fourfoldSeqMoved(full, by: .insert(2)), "row 16 is filled"); XCTAssertNil(fourfoldSeqMoved(b, by: .insert(16)))
        XCTAssertEqual(fourfoldSeqMoved(out, by: .remove(2)).map { var x = $0; x[14]?.next = 15; return x }, b, "remove undoes it (but for the next that fell off)")
    }
    /// Test 8: remove row 3 with that jump — it reads row 7 to none; the rows below move up and row 16 is empty.
    func testRemove() {
        var b = boxes([(0, 4, nil), (1, 2, nil), (2, 8, nil), (3, 4, 3), nil, nil, nil, (7, 4, 2), (8, 4, 6)])
        b[15] = FourfoldSeqBox(scene: 15, bars: 2, next: 0)
        let out = fourfoldSeqMoved(b, by: .remove(2))!
        XCTAssertEqual(out[2], FourfoldSeqBox(scene: 3, bars: 4, next: 2)); XCTAssertEqual(out[6], FourfoldSeqBox(scene: 7, bars: 4, next: nil), "row 7 to none")
        XCTAssertEqual(out[7], FourfoldSeqBox(scene: 8, bars: 4, next: 5)); XCTAssertEqual(out[14], FourfoldSeqBox(scene: 15, bars: 2, next: 0)); XCTAssertNil(out[15])
        let jumpToFollowing = fourfoldSeqMoved(boxes([(0, 4, 2), (1, 4, nil), (2, 4, nil)]), by: .remove(1))!
        XCTAssertEqual(jumpToFollowing[0], FourfoldSeqBox(scene: 0, bars: 4, next: nil), "a jump that now points at the following row is no jump")
        XCTAssertEqual(fourfoldSeqMoved(boxes([nil, (1, 4, nil)]), by: .remove(0))?[0]?.scene, 1, "an empty row can be removed")
        XCTAssertEqual(FourfoldSeqMove.insert(3).inverse, .remove(3)); XCTAssertEqual(FourfoldSeqMove.remove(3).inverse, .insert(3))
        XCTAssertEqual((0..<16).map { FourfoldSeqMove.insert(2).map($0) }, [0, 1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, nil])
        XCTAssertEqual((0..<5).map { FourfoldSeqMove.remove(2).map($0) }, [0, 1, nil, 2, 3])
    }
    /// §1.7: the playing row goes with its rows, from the bar it started on; if it is the row removed, the row in its place starts on the next bar line.
    func testThePlayingRowMovesWithItsRows() {
        let b = boxes([(0, 4, nil), (1, 4, nil), (2, 8, nil), (3, 4, nil)])
        let w = FourfoldSeqWalk(boxes: b, filled: all)                                              // bar 9: row 3 (index 2), started on bar 8
        XCTAssertEqual(w.at(bar: 9), .init(box: 2, scene: 2, startBar: 8, endBar: 16))
        let ins = FourfoldSeqMove.insert(0), a = w.moved(by: ins, boxes: fourfoldSeqMoved(b, by: ins)!, filled: all, bar: 9)
        XCTAssertEqual(a.at(bar: 9), .init(box: 3, scene: 2, startBar: 8, endBar: 16), "the same row, one place down"); XCTAssertEqual(a.at(bar: 16)?.box, 4)
        let below = FourfoldSeqMove.insert(3), c = w.moved(by: below, boxes: fourfoldSeqMoved(b, by: below)!, filled: all, bar: 9)
        XCTAssertEqual(c.at(bar: 9)?.box, 2); XCTAssertEqual(c.at(bar: 16)?.box, 4, "the empty row takes no time")
        let rem = FourfoldSeqMove.remove(2), d = w.moved(by: rem, boxes: fourfoldSeqMoved(b, by: rem)!, filled: all, bar: 9)
        XCTAssertNil(d.at(bar: 9)); XCTAssertEqual(d.at(bar: 10), .init(box: 2, scene: 3, startBar: 10, endBar: 14), "the row in its place, on the next bar line")
        let up = FourfoldSeqMove.remove(0), e = w.moved(by: up, boxes: fourfoldSeqMoved(b, by: up)!, filled: all, bar: 9)
        XCTAssertEqual(e.at(bar: 9), .init(box: 1, scene: 2, startBar: 8, endBar: 16)); XCTAssertEqual(e.at(bar: 16)?.scene, 3)
    }
    /// Test 4: END — a pad tapped on bar 2 of an 8-bar row lands at that row's end, not at bar 3; under HOLD at the end of the current pass; too late for the line, at the end of the row that then begins.
    func testTheEndLine() {
        let b = boxes([(0, 8, nil), (1, 4, nil), (2, 2, 2)])
        let w = FourfoldSeqWalk(boxes: b, filled: all)
        let e = fourfoldSeqEndLine(walk: w, hold: false, beat: 5.5, barBeats: 4, marginBeats: 0.12)!           // bar 2 (index 1) of row 1
        XCTAssertEqual(e.box, 0); XCTAssertEqual(e.line, 8)
        let j = fourfoldSeqJumpTap(waiting: nil, box: 2, boxes: b, filled: all, beat: 5.5, barBeats: 4, marginBeats: 0.12, endLine: e.line)
        XCTAssertEqual(j?.origin, FourfoldSeqOrigin(box: 2, bar: 8), "not bar 2 (the next bar line)")
        XCTAssertEqual(fourfoldSeqJumpTap(waiting: nil, box: 2, boxes: b, filled: all, beat: 5.5, barBeats: 4, marginBeats: 0.12)?.origin.bar, 2, "BAR: the next bar line")
        XCTAssertNil(fourfoldSeqJumpTap(waiting: j, box: 2, boxes: b, filled: all, beat: 6, barBeats: 4, marginBeats: 0.12, endLine: 8), "the same pad again cancels")
        XCTAssertEqual(fourfoldSeqJumpTap(waiting: j, box: 2, boxes: b, filled: all, beat: 6, barBeats: 4, marginBeats: 0.12, endLine: 8, toggle: false), j, "skip and play from here never cancel")
        XCTAssertEqual(fourfoldSeqJumpTap(waiting: j, box: 1, boxes: b, filled: all, beat: 6, barBeats: 4, marginBeats: 0.12, endLine: 8)?.origin.box, 1, "another pad replaces it")
        XCTAssertEqual(fourfoldSeqJumpTap(waiting: j, box: 1, boxes: b, filled: all, beat: 31.95, barBeats: 4, marginBeats: 0.12, endLine: 12), j, "inside the margin of its line it is on its way")
        // too late for row 1's end: the end of row 2, which then begins
        let late = fourfoldSeqEndLine(walk: w, hold: false, beat: 31.95, barBeats: 4, marginBeats: 0.12)!
        XCTAssertEqual(late.box, 1); XCTAssertEqual(late.line, 12)
        // …and under HOLD the same row begins again
        let held = fourfoldSeqEndLine(walk: w, hold: true, beat: 31.95, barBeats: 4, marginBeats: 0.12)!
        XCTAssertEqual(held.box, 0); XCTAssertEqual(held.line, 16)
        // a LOOP row never ends: its passes are counted from the bar it started on (bar 12, 2 bars each)
        XCTAssertEqual(w.at(bar: 17)?.endBar, nil)
        let loop = fourfoldSeqEndLine(walk: w, hold: false, beat: 17 * 4 + 1, barBeats: 4, marginBeats: 0.12)!
        XCTAssertEqual(loop.box, 2); XCTAssertEqual(loop.line, 18)
        XCTAssertEqual(w.passEnd(bar: 18)?.line, 20)
        // shortening the row while the jump waits moves its line: the walk after the edit gives the new end
        var shorter = b; shorter[0]?.bars = 4
        let edited = w.edited(boxes: shorter, filled: all, bar: 1)
        XCTAssertEqual(fourfoldSeqEndLine(walk: edited, hold: false, beat: 5.5, barBeats: 4, marginBeats: 0.12)?.line, 4)
        XCTAssertNil(fourfoldSeqEndLine(walk: FourfoldSeqWalk(boxes: b, filled: all, origin: FourfoldSeqOrigin(box: 0, bar: 9)), hold: false, beat: 5.5, barBeats: 4, marginBeats: 0.12), "nothing is playing yet")
    }
    /// Test 3 (the target): skip goes to the row's next when that is another row; otherwise to the following playable row.
    func testWhereSkipGoes() {
        var filled = all; filled[5] = false
        let b = boxes([(0, 4, nil), (5, 4, nil), (2, 4, 0), (3, 4, 3), nil, (4, 4, 1)])
        XCTAssertEqual(fourfoldSeqSkipTarget(boxes: b, filled: filled, playing: 0), 2, "row 2's slot is empty: on to row 3")
        XCTAssertEqual(fourfoldSeqSkipTarget(boxes: b, filled: filled, playing: 2), 0, "its next")
        XCTAssertEqual(fourfoldSeqSkipTarget(boxes: b, filled: filled, playing: 3), 5, "a LOOP row: the following playable row")
        XCTAssertEqual(fourfoldSeqSkipTarget(boxes: b, filled: filled, playing: 5), 2, "a next at an unplayable row goes on from it")
        XCTAssertEqual(fourfoldSeqSkipTarget(boxes: boxes([(0, 4, nil)]), filled: all, playing: 0), 0, "one row: itself")
        XCTAssertNil(fourfoldSeqPlayable(boxes: FourfoldSeqBoxes(), filled: all, from: 3))
        let on = FourfoldSeqWalk.turnedOn(boxes: b, filled: filled, beat: 9, barBeats: 4, box: 3)
        XCTAssertEqual(on.origin, FourfoldSeqOrigin(box: 3, bar: 3), "a pad with SEQ off: that row on the next bar line")
    }
    /// §2.10: clear empties the row and sets to none any next that pointed at it.
    func testClearResetsTheNextsThatPointedAtIt() {
        var b = boxes([(0, 4, 2), (1, 4, nil), (2, 4, 2), (3, 4, 2)])
        XCTAssertTrue(fourfoldSeqApply(.clear(box: 2), to: &b))
        XCTAssertNil(b[2]); XCTAssertEqual(b[0]?.next, nil); XCTAssertEqual(b[3]?.next, nil); XCTAssertEqual(b[1], FourfoldSeqBox(scene: 1, bars: 4, next: nil))
        XCTAssertFalse(fourfoldSeqApply(.clear(box: 2), to: &b))
    }
    /// §1.6, §1.7, §4.7: a step that carries the SEQ switch puts it back; a box edit's step with a row move still restores the boxes only.
    func testWhatAStepCarries() {
        var d = PluginState.makeInit(); d.fourfoldSeqBoxes = boxes([(0, 4, nil)]); d.fourfoldSeqOn = nil; d.fourfoldActiveScene = 3
        var step = FourfoldSceneStep(document: d, preset: false); step.boxesOnly = true; step.seqSwitch = false; step.seqMove = .remove(1)
        var now = d; now.fourfoldSeqOn = true; now.fourfoldSeqBoxes = boxes([(0, 4, nil), (1, 4, nil)]); now.fourfoldActiveScene = 5
        step.apply(to: &now)
        XCTAssertNil(now.fourfoldSeqOn); XCTAssertEqual(now.fourfoldSeqBoxes, d.fourfoldSeqBoxes); XCTAssertEqual(now.fourfoldActiveScene, 5, "boxes only: the scene is left alone")
        var plain = FourfoldSceneStep(document: d, preset: false); plain.boxesOnly = true
        var on = d; on.fourfoldSeqOn = true; plain.apply(to: &on)
        XCTAssertEqual(on.fourfoldSeqOn, true, "a step without the switch leaves it alone")
    }
}
