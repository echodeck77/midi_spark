//  ResetsDrumModeTests.swift — RESETS IN DRUM MODE §B/§C (Paul 2026-12-11, plan rev 2): the RESETS tab on a DRUM lane — no RIFF unit, KIT names, and the
//  tile's KIT row draws kit passes with "N OF M" kit notes (the pure functions the view only places).

import XCTest

final class ResetsDrumModeTests: XCTestCase {
    func testDrumRhythmOffersNoRiffUnit() {
        XCTAssertEqual(euclideousRestartUnitChipCount(rhythm: true, drum: true), 2)
        XCTAssertEqual(euclideousRestartUnitChipCount(rhythm: true, drum: false), 3)
        XCTAssertEqual(euclideousRestartUnitChipCount(rhythm: false, drum: true), 3)
        var l = EuclidLine(); l.laneMode = .drum
        _ = euclideousApplyRestartEdit(.unit(rhythm: true, index: 2), to: &l, lane: 0, pin: nil)
        XCTAssertNotEqual(l.restartRhythmUnitResolved, .riff, "a DRUM lane can't pick RIFF")
        _ = euclideousApplyRestartEdit(.unit(rhythm: true, index: 0), to: &l, lane: 0, pin: nil)
        XCTAssertEqual(l.restartRhythmUnitResolved, .pass)
        var m = EuclidLine(); m.laneMode = .melodic
        _ = euclideousApplyRestartEdit(.unit(rhythm: true, index: 2), to: &m, lane: 0, pin: nil)
        XCTAssertEqual(m.restartRhythmUnitResolved, .riff, "a MELODIC lane keeps RIFF")
    }

    func testTileVoiceOverSaysKit() {
        XCTAssertEqual(euclideousResetsTileVoiceOver(rhythmNM: (2, 8), rhythmSet: true, melodyNM: (1, 3), melodySet: true, advStep: true, kit: true),
                       "Rhythm, 2 of 8 steps; kit, 1 of 3 notes")
        XCTAssertEqual(euclideousResetsTileVoiceOver(rhythmNM: nil, rhythmSet: false, melodyNM: nil, melodySet: false, advStep: false),
                       "Rhythm, free; melody, free")
    }

    /// 4 of 8 at 1/8 (hits on ticks 0 2 4 6 of each bar), LAYER · HITS 1/1, three lit kit ranks UP ⇒ a kit pass is 3 notes; KIT restarts every bar.
    /// Bar 1: s = 0 1 2 3 ⇒ passes start at tick 0 (s 0) and tick 6 (s 3); bar 2's KIT restart puts s back to 0 ⇒ the second pass was CUT after one note.
    func testKitRowDrawsKitPasses() {
        var l = EuclidLine(target: 0, pulses: 4, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.notesOn = true; l.swapOn = true; l.swapMode = .layer; l.swapCount = .hits; l.swapHits = 1; l.swapOf = 1
        l.drumPool = [42, 46, 49, 51, 38, 39, 44, 56]; l.drumPoolLit = [true, false, true, false, true, false, false, false]
        l.restartMelodyPasses = [1]; l.restartMelodyUnit = .bar; l.restartMelodyOn = true
        let lines = [l, EuclidLine(enabled: false), EuclidLine(enabled: false), EuclidLine(enabled: false)]
        let set = euclideousRestartScheduleSet(lines: lines, barBeats: 4, defaultRateBeats: 0.5, riffColumns: 8)
        guard let cfg = euclideousWalkLaneConfig(lane: 0, lines: lines, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8, defaultRateBeats: 0.5, beatsPerBar: 4, scheduleSet: set) else { return XCTFail() }
        guard let kit = EuclideousDrumGhostKit(line: l, lane: 0, pool: l.drumPool ?? [], lit: l.drumPoolLit ?? []) else { return XCTFail("kit") }
        XCTAssertEqual(euclideousKitPassLength(kit, lane: 0), 3)
        let blocks = euclideousResetsKitBlocks(cfg: cfg, kit: kit, lane: 0, displayStart: 4, displayLen: 4)   // bar 2
        XCTAssertEqual(blocks.map { $0.start }, [4, 7], "bar 2: passes start at beats 4 and 7")
        XCTAssertEqual(blocks.first?.cut, false)
        XCTAssertEqual(blocks.last?.cut, true, "the pass begun at beat 7 is cut by the KIT restart at beat 8")
        XCTAssertEqual(euclideousResetsKitNOfM(cfg: cfg, kit: kit, lane: 0, beat: 5.1)?.n, 2, "beat 5 played the 2nd kit note of the pass")
        XCTAssertEqual(euclideousResetsKitNOfM(cfg: cfg, kit: kit, lane: 0, beat: 5.1)?.m, 3)
        XCTAssertEqual(euclideousResetsKitNOfM(cfg: cfg, kit: kit, lane: 0, beat: 7.2)?.n, 1, "beat 7 starts the next pass")
    }
}
