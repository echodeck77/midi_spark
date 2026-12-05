//  FillDrumsTests.swift — FILL · DRUMS ferry (Paul 2026-12-04) §6 tests 1,3,4,5,6 (model + the pure drum-pick).
//  The engine/tab/roll tests live elsewhere (slices 3–5). Pure, Foundation-only (macOS test target).

import XCTest

final class FillDrumsTests: XCTestCase {

    // §6.1/§6.6 — defaults + "never empty".
    func testDefaults() {
        let l = EuclidLine(noteSel: .all)
        XCTAssertEqual(l.fillDrumsResolved, [.main], "nil fillDrums ⇒ MAIN only")
        XCTAssertEqual(l.fillDrumOrderResolved, .run, "nil fillDrumOrder ⇒ RUN")
        XCTAssertEqual(l.fillThirdResolved, 49, "nil fillThird ⇒ 49")
        var empty = l; empty.fillDrums = EuclideousFillDrumSet(rawValue: 0)
        XCTAssertEqual(empty.fillDrumsResolved, [.main], "§1.2: an empty set decodes to MAIN")
    }

    // §6.1 — round-trips; a nil-field line decodes to the defaults.
    func testDecodeToDefaults() throws {
        var l = EuclidLine(noteSel: .all)
        l.fillDrums = [.second, .third]; l.fillDrumOrder = .gaps; l.fillThird = 60
        let back = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(l))
        XCTAssertEqual(back.fillDrumsResolved, [.second, .third]); XCTAssertEqual(back.fillDrumOrderResolved, .gaps); XCTAssertEqual(back.fillThirdResolved, 60)
        let bare = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(EuclidLine(noteSel: .all)))
        XCTAssertEqual(bare.fillDrumsResolved, [.main]); XCTAssertEqual(bare.fillDrumOrderResolved, .run); XCTAssertEqual(bare.fillThirdResolved, 49)
    }

    // §1.4 — a drum lane is fill-neutral at MAIN/RUN + the shared no-ops (so `fillRuns(isDrum:true)` is false even with a bar lit).
    func testDrumNeutral() {
        var l = EuclidLine(noteSel: .all)
        l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 8); l.fillHits = .keep   // a bar lit, HITS KEEP (the no-op)
        XCTAssertTrue(l.fillDrumNeutral)
        XCTAssertFalse(l.fillRuns(isDrum: true), "§1.4 neutral ⇒ no fill region on a DRUM lane")
        l.fillDrumOrder = .alt
        XCTAssertFalse(l.fillDrumNeutral); XCTAssertTrue(l.fillRuns(isDrum: true), "a non-neutral order arms the fill")
        l.fillDrumOrder = .run; l.fillDrums = [.main, .second]
        XCTAssertFalse(l.fillDrumNeutral, "a second lit drum is not neutral")
    }

    // helpers for the pure pick
    private func note(_ k: EuclideousFillDrumKind) -> Int { switch k { case .third: return 49; case .second: return 38; case .main: return 36 } }
    /// Drive the pure pick over an 8-slot region (HITS ALL ⇒ every slot sounds), hits at `hitSteps`, in time order.
    private func sequence(order: EuclideousFillDrumOrder, lit: [EuclideousFillDrumKind], hitSteps: Set<Int>, N: Int = 8, shuffleR: [Double] = []) -> [Int] {
        var set: EuclideousFillDrumSet = []
        for k in lit { set.insert(k == .third ? .third : (k == .second ? .second : .main)) }
        var out: [Int] = []; var g = 0
        for k in 0..<N {
            let hit = hitSteps.contains(k)
            let r = k < shuffleR.count ? shuffleR[k] : 0
            out.append(note(euclideousFillDrumPick(k: k, N: N, drums: set, order: order, isRhythmHit: hit, nonHitIndex: g, shuffleR: r)))
            if !hit { g += 1 }
        }
        return out
    }

    // §6.3 — the canvas truth tables: all three lit, E(3,8) hits {0,3,6}, HITS ALL, N 8.
    func testOrderTruthTables() {
        let lit: [EuclideousFillDrumKind] = [.third, .second, .main]   // §2.3 order THIRD, SECOND, MAIN
        let hits: Set<Int> = [0, 3, 6]
        XCTAssertEqual(sequence(order: .run, lit: lit, hitSteps: hits),  [49, 49, 49, 38, 38, 38, 36, 36])
        XCTAssertEqual(sequence(order: .alt, lit: lit, hitSteps: hits),  [49, 38, 36, 49, 38, 36, 49, 38])
        XCTAssertEqual(sequence(order: .gaps, lit: lit, hitSteps: hits), [36, 49, 38, 36, 49, 38, 36, 49])
        XCTAssertEqual(sequence(order: .stutter, lit: lit, hitSteps: hits), Array(repeating: 49, count: 8))
    }

    // §6.3 — SHUFFLE reads its per-slot draw and is deterministic for the same draws.
    func testShuffleDeterministic() {
        let lit: [EuclideousFillDrumKind] = [.third, .second, .main]
        let draws = [0.05, 0.9, 0.5, 0.0, 0.99, 0.34, 0.67, 0.5]
        let a = sequence(order: .shuffle, lit: lit, hitSteps: [], shuffleR: draws)
        XCTAssertEqual(a, sequence(order: .shuffle, lit: lit, hitSteps: [], shuffleR: draws), "same draws ⇒ same sequence")
        // ⌊r·3⌋: 0.05→0(49) 0.9→2(36) 0.5→1(38) 0.0→0(49) 0.99→2(36) 0.34→1(38) 0.67→2(36) 0.5→1(38)
        XCTAssertEqual(a, [49, 36, 38, 49, 36, 38, 36, 38])
    }

    // §6.4 — GAPS with MAIN + 2ND: hits pick MAIN (lit[n−1]), every other slot picks 2ND (the single non-hit drum).
    func testGapsTwoLitPick() {
        let lit: [EuclideousFillDrumKind] = [.second, .main]   // 2ND + MAIN lit ⇒ ordered SECOND, MAIN
        let seq = sequence(order: .gaps, lit: lit, hitSteps: [0, 3, 6])
        XCTAssertEqual(seq, [36, 38, 38, 36, 38, 38, 36, 38], "hits ⇒ 36 (main, lowest); gaps ⇒ 38 (second)")
    }

    // §6.5 — one lit drum: every order gives the same note; (the tab's ORDER tile is inert — slice 4).
    func testOneLitEveryOrderSame() {
        let lit: [EuclideousFillDrumKind] = [.main]
        for o in EuclideousFillDrumOrder.allCases {
            XCTAssertEqual(sequence(order: o, lit: lit, hitSteps: [0, 3, 6]), Array(repeating: 36, count: 8), "order \(o) with one drum")
        }
    }

    // §3.2 (slice 4) — the ORDER tile's index ↔ case round-trips, RUN is neutral, and it's inert with fewer than two drums lit.
    func testTabOrderIndexNeutralInert() {
        for (i, o) in euclideousFillDrumOrderCases.enumerated() {
            XCTAssertEqual(euclideousFillDrumOrderIndex(o), i); XCTAssertEqual(euclideousFillDrumOrderAt(i), o)
        }
        XCTAssertTrue(euclideousFillDrumOrderIsNeutral(0)); XCTAssertFalse(euclideousFillDrumOrderIsNeutral(1))   // RUN neutral
        XCTAssertTrue(euclideousFillDrumOrderInert([.main]), "one drum ⇒ order inert")
        XCTAssertFalse(euclideousFillDrumOrderInert([.main, .second]), "two drums ⇒ order active")
        XCTAssertEqual(euclideousFillDrumOrderAt(99), .stutter, "clamps high"); XCTAssertEqual(euclideousFillDrumOrderAt(-1), .run, "clamps low")
    }

    // §4 (slice 5) — the roll predictor's drum path mirrors the pick: RUN all-3-lit ⇒ rows THIRD×3, SECOND×3, MAIN×2, each
    // carrying its drum's note, at NORMAL(dyn). Shares euclideousFillDrumPick with the Router, so preview == sound by construction.
    private func drumRollCfg(_ l: EuclidLine) -> EuclideousWalkLaneConfig {
        var buf = [Bool](repeating: false, count: 64); var micro = [Double](repeating: 0, count: 64)
        let n = euclideousBuildHitPatternInto(l, cells: &buf, micro: &micro)
        var cfg = EuclideousWalkLaneConfig(buf: Array(buf.prefix(n)), n: n, dir: .fwd, sub: 0.5)
        cfg.riffDir = .forward; cfg.length = 8; cfg.stride = 1; cfg.rotate = 0; cfg.every = 1; cfg.columns = 8; cfg.gate = 0.5
        return cfg
    }
    func testDrumRollBarRunMirrorsPicks() {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.rate = .r1_8; l.gate = 0.5; l.laneMode = .drum; l.drumNote = 36; l.swapNote = 38; l.drumPool = [UInt8](repeating: 38, count: 8); l.fillThird = 49; l.notesOn = false
        l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 8); l.fillDrums = [.main, .second, .third]; l.fillDrumOrder = .run; l.fillHits = .all
        let bar = euclideousFillRollBar(cfg: drumRollCfg(l), line: l, lane: 0, pool: [60, 62, 64], riffOct: 0, baseVel: 90, ranks: [1, 2, 3, 4, 5, 6, 7, 8], bar: 0, beatsPerBar: 4, originBeat: 0)
        let fills = bar.notes.filter { $0.fill }.sorted { $0.onset < $1.onset }
        XCTAssertEqual(fills.map { $0.drumRow ?? -1 }, [0, 0, 0, 1, 1, 1, 2, 2], "RUN: THIRD / SECOND / MAIN rows")
        XCTAssertEqual(fills.map { $0.pitch }, [49, 49, 49, 38, 38, 38, 36, 36], "each row carries its drum's note")
        XCTAssertTrue(fills.allSatisfy { $0.vel == 70 }, "NORMAL(dyn=100) = 70, SWELL off")
    }
    func testDrumRollBarLandAddsThird() {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.rate = .r1_8; l.gate = 0.5; l.laneMode = .drum; l.drumNote = 36; l.swapNote = 38; l.drumPool = [UInt8](repeating: 38, count: 8); l.fillThird = 49; l.notesOn = false
        l.fillOn = true; l.fillBars = [true] + [Bool](repeating: false, count: 7); l.fillDrums = [.main]; l.fillLand = true; l.fillHits = .all
        let bar1 = euclideousFillRollBar(cfg: drumRollCfg(l), line: l, lane: 0, pool: [60], riffOct: 0, baseVel: 90, ranks: [1, 2, 3, 4, 5, 6, 7, 8], bar: 1, beatsPerBar: 4, originBeat: 0)
        let atLand = bar1.notes.filter { abs($0.onset - 4.0) < 1e-6 }
        XCTAssertEqual(Set(atLand.map { $0.drumRow ?? -1 }), [0, 2], "§2.6 LAND: MAIN (row 2) + THIRD (row 0) on the downbeat")
        XCTAssertTrue(atLand.allSatisfy { $0.land && $0.vel == 100 }, "both at ACCENT (100), flagged land")
    }

    // §3.3 (slice 4) — a toggle flips its drum bit; emptying the set stores nil (resolves to MAIN); each toggle reads its own note.
    func testTabDrumToggleSetAndNotes() {
        var l = EuclidLine(noteSel: .all); l.laneMode = .drum; l.drumNote = 40; l.swapNote = 44; l.drumPool = [UInt8](repeating: 44, count: 8); l.fillThird = 51
        XCTAssertEqual(euclideousFillDrumToggleNote(.main, line: l, lane: 0), 40)
        XCTAssertEqual(euclideousFillDrumToggleNote(.second, line: l, lane: 0), 44)
        XCTAssertEqual(euclideousFillDrumToggleNote(.third, line: l, lane: 0), 51)
        euclideousFillDrumToggleSet(.second, &l); XCTAssertEqual(l.fillDrumsResolved, [.main, .second])   // add 2ND
        euclideousFillDrumToggleSet(.main, &l);   XCTAssertEqual(l.fillDrumsResolved, [.second])          // drop MAIN
        euclideousFillDrumToggleSet(.second, &l); XCTAssertNil(l.fillDrums); XCTAssertEqual(l.fillDrumsResolved, [.main], "emptied ⇒ nil ⇒ MAIN")
    }
}
