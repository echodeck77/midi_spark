//  FourfoldSeqTests.swift
//  SEQ ferry 1 (Docs/ferry-seq-engine.md) §7, tests 4–9: the sequence model and the walk — pure functions.

import XCTest

final class FourfoldSeqTests: XCTestCase {
    private func boxes(_ list: [(scene: Int, bars: Int, next: Int?)?]) -> FourfoldSeqBoxes {
        var b = FourfoldSeqBoxes()
        for (i, x) in list.enumerated() { b[i] = x.map { FourfoldSeqBox(scene: $0.scene, bars: $0.bars, next: $0.next) } }
        return b
    }
    private let all = [Bool](repeating: true, count: 16)

    /// Test 4: boxes of 4, 4 and 8 bars, box 3's next set to box 2.
    func testTheWalkWithAJumpBack() {
        let w = FourfoldSeqWalk(boxes: boxes([(0, 4, nil), (1, 4, nil), (2, 8, 1)]), filled: all)
        XCTAssertEqual([0, 3, 4, 8, 15, 16, 19, 20].map { w.at(bar: $0)!.box + 1 }, [1, 1, 2, 3, 3, 2, 2, 3])
        XCTAssertEqual(w.leadInBars, 4); XCTAssertEqual(w.cycleBars, 12)
        XCTAssertEqual(w.at(bar: 19), .init(box: 1, scene: 1, startBar: 16, endBar: 20)); XCTAssertEqual(w.next(after: 19)?.startBar, 20); XCTAssertEqual(w.next(after: 19)?.box, 2)
        XCTAssertEqual(w.at(bar: 1_000_003)?.box, [1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2][(1_000_003 - 4) % 12])
    }
    /// Test 5: empty boxes and boxes on empty slots are passed through; 16 is followed by 1; a HOLD never ends; sixteen unplayable boxes play nothing.
    func testUnplayableBoxesWrapHoldAndNothing() {
        var filled = all; filled[5] = false
        var b = boxes([(0, 2, nil), nil, (5, 4, 9), (3, 1, nil)])                    // box 2 is empty; box 3's slot is empty (its `next` to box 10 is not followed)
        b[15] = FourfoldSeqBox(scene: 7, bars: 2, next: nil)
        let w = FourfoldSeqWalk(boxes: b, filled: filled)
        XCTAssertEqual(w.spans.map(\.box), [0, 3, 15]); XCTAssertEqual(w.cycleStart, 0)
        XCTAssertEqual((0..<12).map { w.at(bar: $0)!.box }, [0, 0, 3, 15, 15, 0, 0, 3, 15, 15, 0, 0], "box 16 is followed by box 1")
        b[3] = FourfoldSeqBox(scene: 3, bars: 1, next: 3)                             // HOLD
        let h = FourfoldSeqWalk(boxes: b, filled: filled)
        XCTAssertTrue(h.holds); XCTAssertEqual(h.at(bar: 2), .init(box: 3, scene: 3, startBar: 2, endBar: nil)); XCTAssertEqual(h.at(bar: 5_000_000)?.box, 3); XCTAssertNil(h.next(after: 40))
        XCTAssertEqual(h.next(after: 0)?.startBar, 2)
        let none = FourfoldSeqWalk(boxes: boxes([(5, 4, nil), (5, 4, 0)]), filled: filled)
        XCTAssertTrue(none.playsNothing); XCTAssertNil(none.at(bar: 0)); XCTAssertNil(none.next(after: 3))
        XCTAssertTrue(FourfoldSeqWalk(boxes: FourfoldSeqBoxes(), filled: all).playsNothing)
        // a `next` that points at an unplayable box goes on to the box after it
        let via = FourfoldSeqWalk(boxes: boxes([(0, 1, 2), (1, 1, nil), (5, 1, nil), (2, 1, 0)]), filled: filled)
        XCTAssertEqual((0..<4).map { via.at(bar: $0)!.box }, [0, 3, 0, 3])
    }
    /// Test 6: the stored lead-in and cycle give the same box as stepping bar by bar — 500 random sequences and origins over 2,000 bars.
    func testTheStoredWalkAgainstSteppingBarByBar() {
        var seed: UInt64 = 0x5E9_2026
        func r(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        for trial in 0..<500 {
            var b = FourfoldSeqBoxes(), filled = [Bool](repeating: false, count: 16)
            for i in 0..<16 { filled[i] = r(4) > 0 }
            for i in 0..<16 where r(5) > 0 { b[i] = FourfoldSeqBox(scene: r(16), bars: fourfoldSeqBarValues[r(5)], next: r(3) == 0 ? r(16) : nil) }
            let origin = FourfoldSeqOrigin(box: r(16), bar: r(40))
            let w = FourfoldSeqWalk(boxes: b, filled: filled, origin: origin)
            // the slow way: step one bar at a time
            func playable(_ i: Int) -> FourfoldSeqBox? { b[i].flatMap { filled[$0.scene] ? $0 : nil } }
            func resolve(_ i: Int) -> Int? { (0..<16).map { (i + $0) % 16 }.first { playable($0) != nil } }
            var cur = resolve(origin.box), left = cur.flatMap { playable($0)?.bars } ?? 0, started = origin.bar
            for bar in 0..<2000 {
                guard bar >= origin.bar, let c = cur, let box = playable(c) else { XCTAssertNil(w.at(bar: bar), "trial \(trial) bar \(bar)"); continue }
                let got = w.at(bar: bar)
                XCTAssertEqual(got?.box, c, "trial \(trial) bar \(bar)"); XCTAssertEqual(got?.startBar, started, "trial \(trial) bar \(bar)"); XCTAssertEqual(got?.scene, box.scene)
                if got?.box != c { break }
                if box.next == c { continue }                                           // HOLD
                left -= 1
                if left == 0 { cur = resolve(box.next ?? c + 1); left = cur.flatMap { playable($0)?.bars } ?? 0; started = bar + 1 }
            }
        }
    }
    /// Test 7: a sequence with jumps and a HOLD saves and loads unchanged; unreadable boxes come back empty and nothing else is lost.
    func testTheSequenceRoundTrips() throws {
        var d = PluginState.makeInit()
        var b = boxes([(0, 4, nil), (3, 16, 0), nil, (9, 1, 3)])
        b[15] = FourfoldSeqBox(scene: 15, bars: 8, next: 2)
        d.fourfoldSeqBoxes = b; d.fourfoldSeqOn = true
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        let data = try enc.encode(d), back = try JSONDecoder().decode(PluginState.self, from: data)
        XCTAssertEqual(back.fourfoldSeqBoxes, b); XCTAssertEqual(back.fourfoldSeqOn, true); XCTAssertEqual(back.fourfoldSeqBoxesResolved[3], FourfoldSeqBox(scene: 9, bars: 1, next: 3))
        XCTAssertEqual(try enc.encode(back), data, "written back unchanged")
        let plain = try JSONDecoder().decode(PluginState.self, from: try JSONEncoder().encode(PluginState.makeInit()))
        XCTAssertNil(plain.fourfoldSeqBoxes); XCTAssertNil(plain.fourfoldSeqOn); XCTAssertFalse(plain.fourfoldSeqOnResolved); XCTAssertTrue(plain.fourfoldSeqBoxesResolved.isEmpty)
        let odd = try JSONDecoder().decode(FourfoldSeqBoxes.self, from: Data(#"[{"scene":2,"bars":3,"next":99},{"scene":40},"x",{},{"scene":1,"bars":16,"next":0}]"#.utf8))
        XCTAssertEqual(odd[0], FourfoldSeqBox(scene: 2, bars: 4, next: nil)); XCTAssertNil(odd[1]); XCTAssertNil(odd[2]); XCTAssertNil(odd[3]); XCTAssertEqual(odd[4], FourfoldSeqBox(scene: 1, bars: 16, next: 0)); XCTAssertNil(odd[15])
    }
    /// Test 8: SEQ turned on at bar 21.5 gives box 1 from bar 22; the plain walk is box 1 on bar 0.
    func testOrigins() {
        let b = boxes([(0, 4, nil), (1, 4, nil)])
        let on = FourfoldSeqWalk.turnedOn(boxes: b, filled: all, beat: 21.5 * 4, barBeats: 4)
        XCTAssertEqual(on.origin, FourfoldSeqOrigin(box: 0, bar: 22)); XCTAssertNil(on.at(bar: 21)); XCTAssertEqual(on.at(bar: 22), .init(box: 0, scene: 0, startBar: 22, endBar: 26)); XCTAssertEqual(on.at(bar: 26)?.box, 1)
        XCTAssertEqual(on.next(after: 21)?.startBar, 22)
        let plain = FourfoldSeqWalk(boxes: b, filled: all)                              // after a stop or a seek
        XCTAssertEqual(plain.origin, FourfoldSeqOrigin()); XCTAssertEqual(plain.at(bar: 22)?.box, 1); XCTAssertEqual(plain.at(bar: 22)?.startBar, 20)
        XCTAssertEqual(fourfoldSeqBar(beat: 86, barBeats: 4), 21); XCTAssertEqual(fourfoldSeqBar(beat: 88, barBeats: 4), 22); XCTAssertEqual(fourfoldSeqBar(beat: -3, barBeats: 4), 0); XCTAssertEqual(fourfoldSeqBar(beat: 9, barBeats: 3), 3)
    }
    /// Test 9: with box 3 playing since bar 8, changing box 1 from 4 bars to 8 leaves box 3 playing until its own end; the walk from there uses the edited boxes. Clearing box 3 moves on at the next bar line.
    func testAnEditWhileRunningKeepsTheBoxPlaying() {
        var b = boxes([(0, 4, nil), (1, 4, nil), (2, 8, nil)])
        let w = FourfoldSeqWalk(boxes: b, filled: all)
        XCTAssertEqual(w.at(bar: 11), .init(box: 2, scene: 2, startBar: 8, endBar: 16))
        b[0] = FourfoldSeqBox(scene: 0, bars: 8)
        let e = w.edited(boxes: b, filled: all, bar: 11)
        XCTAssertEqual(e.at(bar: 11), .init(box: 2, scene: 2, startBar: 8, endBar: 16), "box 3 plays to its own end")
        XCTAssertEqual(e.at(bar: 16), .init(box: 0, scene: 0, startBar: 16, endBar: 24), "…then the edited box 1"); XCTAssertEqual(e.at(bar: 24)?.box, 1)
        XCTAssertEqual(FourfoldSeqWalk(boxes: b, filled: all).at(bar: 11)?.box, 1, "a walk from bar 0 with the edited boxes would have thrown the song to box 2")
        b[2] = nil
        let c = e.edited(boxes: b, filled: all, bar: 11)
        XCTAssertNil(c.at(bar: 11), "nothing new until the next bar line"); XCTAssertEqual(c.at(bar: 12), .init(box: 0, scene: 0, startBar: 12, endBar: 20)); XCTAssertEqual(c.next(after: 11)?.startBar, 12)
        // shorter than the bars already played: on at the next bar line, to where it would have gone
        var s = boxes([(0, 4, nil), (1, 4, nil), (2, 8, 0)]); let w2 = FourfoldSeqWalk(boxes: s, filled: all)
        s[2] = FourfoldSeqBox(scene: 2, bars: 2, next: 1)
        let short = w2.edited(boxes: s, filled: all, bar: 13)
        XCTAssertEqual(short.at(bar: 14), .init(box: 1, scene: 1, startBar: 14, endBar: 18))
        // a slot emptied under the playing box is the same as the box cleared
        var filled = all; filled[2] = false
        XCTAssertEqual(w.edited(boxes: boxes([(0, 4, nil), (1, 4, nil), (2, 8, nil)]), filled: filled, bar: 9).at(bar: 10)?.box, 0)
    }
}
