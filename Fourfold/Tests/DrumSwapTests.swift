//  DrumSwapTests.swift — DRUM SWAP ferry (2026-11-29): the model, the pure swap pattern/active fns, §1.3/§1.4/§1.6 (§7.1/2/6/7/8).
//  The engine tests (§7.3/4/5: counting, swapped notes, note-offs) live in RouterTests / PortsStressTests (slice 3).

import XCTest

final class DrumSwapTests: XCTestCase {

    private func litCells(_ mask: UInt32, of: Int) -> [Int] { (0..<of).filter { (mask >> UInt32($0)) & 1 == 1 } }

    // §7.1 — defaults: swap off, 1 of 7, offset 0; the per-lane swap notes 35, 37, 46, 38.
    func testDefaults() {
        let l = EuclidLine(noteSel: .all)
        XCTAssertFalse(l.swapOnResolved)
        XCTAssertEqual(l.swapHitsResolved, 1)
        XCTAssertEqual(l.swapOfResolved, 7)
        XCTAssertEqual(l.swapOffsetResolved, 0)
        XCTAssertNil(l.swapCustomResolved)
        XCTAssertEqual((0..<4).map { l.swapNoteResolved(lane: $0) }, [35, 37, 46, 38])
    }

    // §7.2 — pattern: 1 of 7 lights cell 0; 3 of 8 lights 0, 3, 6; offset 2 rotates later by 2; custom used only while its length == OF.
    func testPattern() {
        XCTAssertEqual(litCells(euclideousSwapPattern(hits: 1, of: 7, offset: 0, custom: nil), of: 7), [0])
        XCTAssertEqual(litCells(euclideousSwapPattern(hits: 3, of: 8, offset: 0, custom: nil), of: 8), [0, 3, 6])
        // offset 2 ⇒ each lit cell moves 2 later (cell j takes unrotated (j−2) mod of): {0,3,6} → {2,5,0} → sorted {0,2,5}
        XCTAssertEqual(litCells(euclideousSwapPattern(hits: 3, of: 8, offset: 2, custom: nil), of: 8), [0, 2, 5])
        // a custom of the right length IS the pattern…
        let custom = [true, false, false, true, false, false, false]   // length 7
        XCTAssertEqual(litCells(euclideousSwapPattern(hits: 1, of: 7, offset: 0, custom: custom), of: 7), [0, 3])
        // …but a custom of the wrong length is ignored (falls back to Euclid 1 of 7 = {0}).
        XCTAssertEqual(litCells(euclideousSwapPattern(hits: 1, of: 7, offset: 0, custom: [true, true]), of: 7), [0])
    }

    // §7.2 (active) — the index→cell test: 1 of 7 swaps hits 0, 7, 14, 21… (every (i mod 7)==0).
    func testActive() {
        let mask = euclideousSwapPattern(hits: 1, of: 7, offset: 0, custom: nil)
        for i: Int64 in [0, 7, 14, 21] { XCTAssertTrue(euclideousSwapActive(index: i, on: true, mask: mask, of: 7)) }
        for i: Int64 in [1, 2, 6, 8, 13] { XCTAssertFalse(euclideousSwapActive(index: i, on: true, mask: mask, of: 7)) }
        XCTAssertFalse(euclideousSwapActive(index: 0, on: false, mask: mask, of: 7), "off ⇒ never active")
    }

    // §7.6 — edits: the §1.3 constraints; changing OF clamps hits+offset and clears custom.
    func testConstraints() {
        var l = EuclidLine(noteSel: .all)
        l.swapOf = 4; l.swapHits = 9; l.swapOffset = 9; l.swapCustom = [true, false, true, false]
        EuclidLine.swapClamp(&l, ofChanged: true)
        XCTAssertEqual(l.swapOfResolved, 4)
        XCTAssertEqual(l.swapHitsResolved, 4, "hits clamped to OF")
        XCTAssertEqual(l.swapOffsetResolved, 3, "offset clamped to OF−1")
        XCTAssertNil(l.swapCustom, "OF change clears custom")
        // a non-OF edit (ofChanged false) keeps a valid custom.
        l.swapCustom = [true, false, true, false]
        EuclidLine.swapClamp(&l, ofChanged: false)
        XCTAssertEqual(l.swapCustom?.count, 4)
    }

    // §7.7 — KIT: a stored KIT lane decodes as DRUM on its kit's rank-1 note; no KIT mode survives.
    func testKitDecodesAsDrum() throws {
        var kitLane = EuclidLine(noteSel: .all)
        kitLane.laneMode = .kit
        kitLane.kitNotes = [41, 43, 45, 47, 48, 50, 52, 53]   // rank 1 = 41
        kitLane.drumNote = nil
        let data = try JSONEncoder().encode(kitLane)
        let back = try JSONDecoder().decode(EuclidLine.self, from: data)
        XCTAssertEqual(back.laneModeResolved, .drum)
        XCTAssertNotEqual(back.laneModeResolved, .kit)
        XCTAssertEqual(back.drumNote, 41, "DRUM note = the kit's rank-1 note")
        // a KIT lane with no kit notes falls back to the per-lane DRUM default (drumNote stays nil).
        var bare = EuclidLine(noteSel: .all); bare.laneMode = .kit; bare.kitNotes = nil; bare.drumNote = nil
        let bareBack = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(bare))
        XCTAssertEqual(bareBack.laneModeResolved, .drum)
        XCTAssertNil(bareBack.drumNote)
    }

    // §7.7 (round-trip) — the six swap fields survive encode→decode.
    func testSwapRoundTrip() throws {
        var l = EuclidLine(noteSel: .all)
        l.swapOn = true; l.swapNote = 46; l.swapHits = 2; l.swapOf = 9; l.swapOffset = 3; l.swapCustom = nil
        let back = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(l))
        XCTAssertEqual(back.swapOn, true); XCTAssertEqual(back.swapNote, 46)
        XCTAssertEqual(back.swapHits, 2); XCTAssertEqual(back.swapOf, 9); XCTAssertEqual(back.swapOffset, 3)
    }

    // DRUM COUNT AMENDMENT 2 — the MISSES region picks survive encode→decode; a pre-amendment lane (both nil) resolves to both (every rest, = today).
    func testMissRegionRoundTrip() throws {
        var l = EuclidLine(noteSel: .all)
        l.swapMissInner = true; l.swapMissOuter = false
        let back = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(l))
        XCTAssertEqual(back.swapMissInner, true); XCTAssertEqual(back.swapMissOuter, false)
        XCTAssertTrue(back.swapMissInnerResolved); XCTAssertFalse(back.swapMissOuterResolved)
        // both nil ⇒ both resolve true (byte-identical to today's MISSES).
        let bare = EuclidLine(noteSel: .all)
        XCTAssertTrue(bare.swapMissInnerResolved); XCTAssertTrue(bare.swapMissOuterResolved)
    }

    // §3.5 — toggle a cell: flips from the current resolved pattern; a flip that would clear the LAST lit cell is a no-op (nil).
    func testToggleCell() {
        // 1 of 7 lights cell 0; toggling cell 3 adds it → {0,3}.
        let c = euclideousSwapToggleCell(hits: 1, of: 7, offset: 0, custom: nil, cell: 3)
        XCTAssertEqual(c?.enumerated().filter { $0.element }.map { $0.offset }, [0, 3])
        // toggling the ONLY lit cell (0) off would clear everything → nil (no change).
        XCTAssertNil(euclideousSwapToggleCell(hits: 1, of: 7, offset: 0, custom: nil, cell: 0))
    }

    // §3.5 — rotate a custom pattern (mirrors an OFFSET change).
    func testRotateCustom() {
        let c = [true, false, false, false]
        XCTAssertEqual(euclideousSwapRotateCustom(c, by: 1), [false, true, false, false])
        XCTAssertEqual(euclideousSwapRotateCustom(c, by: -1), [false, false, false, true])
    }

    // §9 / DRUM COUNT §3.3 — the SWAP row frames: FOUR equal boxes (HITS·OF·OFFSET·DELAY) inside the row width, after the 124 selector.
    func testSwapRowFrames() {
        let f = euclideousSwapRowFrames(rowWidth: 363, rowHeight: 50, labelW: 50)
        XCTAssertEqual(f.selector.width, 124)
        XCTAssertEqual(f.boxes.count, 4)
        XCTAssertEqual(f.boxes[0].width, f.boxes[3].width, accuracy: 0.01)
        XCTAssertLessThanOrEqual(f.boxes[3].maxX, 363.01, "the last box lies inside the row")
    }

    // §9 — 32 cells fit the pattern row (all inside the width).
    func testSwapPatternCells() {
        for of in [7, 16, 32] {
            let cells = euclideousSwapPatternCells(width: 363, height: 56, labelW: 50, of: of)
            XCTAssertEqual(cells.count, of)
            XCTAssertGreaterThan(cells[0].width, 0, "of \(of): cells have positive width")
            XCTAssertLessThanOrEqual(cells[of - 1].maxX, 363.01, "of \(of): the last cell lies inside the row")
        }
    }

    // §4 — the lane strip marks the hits the swap takes (`swapped`), using the SAME index as the engine.
    func testStripSwappedHits() {
        var l = EuclidLine(pulses: 8, steps: 8, noteSel: .all); l.rate = .r1_16; l.useRiff = true; l.riffOn = true; l.sourceMode = .midi
        l.laneMode = .drum; l.swapOn = true; l.swapOf = 2; l.swapHits = 1; l.swapOffset = 0   // cell 0 lit ⇒ every other hit index
        let cfg = euclideousWalkLaneConfig(lane: 0, lines: [l], cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8)!
        let hitSteps = euclideousLapHitSteps(pulses: 8, steps: 8, rotate: 0, tilt: 0, patternMiss: false, customHits: nil)
        var pattern = [Bool](repeating: false, count: 8); for h in hitSteps { pattern[h.bufIdx] = true }
        let sts = euclideousFooterStates(hitSteps: hitSteps, lapSteps: 8, prediction: nil, riffRanksResolved: [1, 2, 3, 4, 5, 6, 7, 8], anyLit: true)
        let mask = euclideousSwapPattern(hits: 1, of: 2, offset: 0, custom: nil)
        let strip = euclideousStripHits(pattern: pattern, hitSteps: hitSteps, states: sts, ranks: [1, 2, 3, 4, 5, 6, 7, 8], riffPlays: true, grey: false, onRest: .skip,
                                        cfg: cfg, lapStartTick: 0, notes: nil, keyLabels: false, swapOn: true, swapMask: mask, swapOf: 2, name: { _ in "" })
        XCTAssertEqual(strip.indices.filter { strip[$0].swapped }, [0, 2, 4, 6], "1 of 2 ⇒ every other rhythm hit drawn hollow")
    }

    // AMENDMENT 1 §6.1 — swapMode defaults to SWAP; an old session (nil) decodes as SWAP.
    func testSwapModeDefault() throws {
        XCTAssertEqual(EuclidLine(noteSel: .all).swapModeResolved, .swap)
        var l = EuclidLine(noteSel: .all); l.swapMode = nil
        let back = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(l))
        XCTAssertEqual(back.swapModeResolved, .swap)
        var layer = EuclidLine(noteSel: .all); layer.swapMode = .layer
        XCTAssertEqual(try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(layer)).swapModeResolved, .layer)
    }

    // DRUM LANE STRIP (ferry 2026-12-01, Paul) — the swap-pattern playhead: the live OF-cell advances one per rhythm hit (cell = hit ordinal mod OF), wrapping at OF, matching the engine's swap index. nil while stopped.
    func testSwapLiveCell() {
        let buf = [Bool](repeating: true, count: 8)   // 8-of-8 ⇒ every tick is a hit ⇒ hit ordinal == tick
        func cell(_ beat: Double) -> Int? { euclideousSwapLiveCell(beat: beat, playing: true, chains: .off, buf: buf, n: 8, dir: .fwd, sub: 1.0, of: 4) }
        XCTAssertEqual(cell(0.0), 0)
        XCTAssertEqual(cell(1.0), 1)
        XCTAssertEqual(cell(3.0), 3)
        XCTAssertEqual(cell(4.0), 0, "wraps at OF = 4")
        XCTAssertEqual(cell(6.0), 2)
        XCTAssertNil(euclideousSwapLiveCell(beat: 2.0, playing: false, chains: .off, buf: buf, n: 8, dir: .fwd, sub: 1.0, of: 4), "no playhead while stopped")
        XCTAssertNil(euclideousSwapLiveCell(beat: 2.0, playing: true, chains: .off, buf: buf, n: 8, dir: .fwd, sub: 1.0, of: 0), "OF 0 ⇒ nil")
    }

    /// Paul 2026-12-27: a KIT box written with the value it already shows is left as it is (a touch that has not moved made an undo step that showed nothing), and every other write is what it was.
    func testAKitBoxIsWrittenOnlyWhenItsValueChanges() {
        let fresh = EuclidLine(noteSel: .all)
        func set(_ l: EuclidLine, _ field: Int, _ raw: Int) -> EuclidLine { var m = l; m.setSwapBox(field, to: raw); return m }
        func shown(_ l: EuclidLine, _ field: Int) -> Int { [l.swapPickShown, l.swapOfResolved, l.swapOffsetResolved, l.swapDelayResolved][field] }
        for f in 0...3 { XCTAssertEqual(set(fresh, f, shown(fresh, f)), fresh, "box \(f), never set, touched") }
        XCTAssertEqual(set(fresh, 3, -4), fresh, "dragged down at its lowest"); XCTAssertEqual(set(fresh, 0, 0), fresh); XCTAssertEqual(set(fresh, 2, -1), fresh)
        for f in 0...3 { for raw in -2...40 {
            let l = set(fresh, f, raw), range = [1...fresh.swapOfResolved, 1...32, 0...(fresh.swapOfResolved - 1), 0...15][f]
            XCTAssertEqual(shown(l, f), min(range.upperBound, max(range.lowerBound, raw)), "box \(f) to \(raw)")
            XCTAssertEqual(shown(set(l, f, shown(fresh, f)), f), shown(fresh, f), "box \(f): and back")
        } }
        // a pattern made by hand: a touch on PICK leaves it, a new count replaces it, and so does a new length
        var hand = fresh; hand.swapOf = 7; hand.swapHits = 1; hand.swapCustom = [true, false, true, true, false, false, false]
        XCTAssertEqual(hand.swapPickShown, 3); XCTAssertEqual(set(hand, 0, 3), hand)
        XCTAssertNil(set(hand, 0, 4).swapCustom); XCTAssertEqual(set(hand, 0, 4).swapPickShown, 4); XCTAssertNil(set(hand, 1, 9).swapCustom); XCTAssertNotNil(set(hand, 3, 2).swapCustom)
    }
}
