//  InputsV2Tests.swift — INPUTS v2 (2026-11-15) §6: the pure functions (§5.1 rankNoteName — POOL and the STACK grid agree).

import XCTest

final class InputsV2Tests: XCTestCase {
    private func pool(_ notes: [UInt8]) -> EuclideousLanePoolNotes { var p = EuclideousLanePoolNotes(); p.notes = notes; p.count = notes.count; return p }

    // §6.2 — rankNoteName is exactly the STACK grid's note path (euclideousStackCellNote + euclideousDisplayNoteName) for every
    // rank × octave × source; POOL (which now calls rankNoteName) therefore reads the same note as the grid — never disagreeing.
    func testRankNoteNameEqualsTheGridPath() {
        let pools: [[UInt8]] = [[], [60], [60, 64, 67], [55, 57, 59, 60, 62], [36, 48, 60]]
        for notes in pools {
            let p = pool(notes)
            for source in EuclideousLaneSource.allCases {
                for keyRoot in [0, 3, 7] {
                    for octave in -2...2 {
                        for rank in 1...8 {
                            let shared = rankNoteName(rank: rank, pool: p, octave: octave, source: source, keyRoot: keyRoot, keyType: .major)
                            let grid = euclideousStackCellNote(row: .rank(rank), pool: p, notesOct: octave)
                                .map { euclideousDisplayNoteName(UInt8($0), source: source, pool: p.notes, keyRoot: keyRoot, keyType: .major) } ?? "\u{2013}"
                            XCTAssertEqual(shared, grid, "rank \(rank) oct \(octave) src \(source) root \(keyRoot) pool \(notes)")
                        }
                    }
                }
            }
        }
    }

    // §9.2 / §7 — the octave now shows: a rank named at octave +1 differs from octave 0 (the shift NOW used to miss). The letter is unchanged (an octave is 12 semitones); only the digit moves.
    func testOctaveMovesTheName() {
        let p = pool([55, 57, 59, 60, 62])   // G A B C D
        let at0 = rankNoteName(rank: 1, pool: p, octave: 0, source: .chords, keyRoot: 0, keyType: .major)
        let up1 = rankNoteName(rank: 1, pool: p, octave: 1, source: .chords, keyRoot: 0, keyType: .major)
        let up2 = rankNoteName(rank: 1, pool: p, octave: 2, source: .chords, keyRoot: 0, keyType: .major)
        XCTAssertNotEqual(at0, up1, "octave +1 shifts the name")
        XCTAssertNotEqual(up1, up2, "octave +2 shifts it again")
        XCTAssertTrue(at0.first == up1.first, "the letter is unchanged by an octave")   // both start on the same pitch class
    }

    // §5.1 — out-of-range ⇒ "–" / "no note" (matching the grid's drop).
    func testOutOfRangeIsDash() {
        let p = pool([2])   // a very low pool
        XCTAssertEqual(rankNoteName(rank: 1, pool: p, octave: -2, source: .chords, keyRoot: 0, keyType: .major), "\u{2013}")
        XCTAssertEqual(rankNoteNameSpoken(rank: 1, pool: p, octave: -2, source: .chords, keyRoot: 0, keyType: .major), "no note")
        XCTAssertEqual(rankNoteName(rank: 1, pool: pool([]), octave: 0, source: .chords, keyRoot: 0, keyType: .major), "\u{2013}", "empty pool")
    }

    // §6.5 — the card's row heights + fit/scroll. At a comfortable height the four rows are at their ideals (44/30/30/44) and it fits; a very short height scrolls with no row under 30.
    // POOL OUTPUTS test 5 (Paul 2026-12-09): APPLY TO ALL is gone — no button on the page, no copy function in the engine (it had no other caller, §0.1(d)).
    func testApplyToAllIsGone() throws {
        let page = try DrumKitTabCardTests.pageSource()
        XCTAssertFalse(page.contains("Text(\"APPLY TO ALL\")"))
        XCTAssertFalse(page.contains("inputsApplyAllButton("))
        let dv = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Engine/Derivations.swift"), encoding: .utf8)
        XCTAssertFalse(dv.contains("func euclideousApplyInputsToAll"))
        // DELAY CHORD's code stays, switched off (§2.1)
        XCTAssertTrue(page.contains("private func listenCanonRow("))
        XCTAssertFalse(chordDelayEnabled)
    }

    func testInputsLayoutRowsAndFit() {
        let big = euclideousInputsTabLayout(contentAreaH: 400)
        XCTAssertTrue(big.fits)
        XCTAssertEqual(big.nowH, 44, accuracy: 0.5); XCTAssertEqual(big.riffH, 44, accuracy: 0.5); XCTAssertEqual(big.stackH, 44, accuracy: 0.5)
        XCTAssertEqual(big.sourcesH, 30, accuracy: 0.5); XCTAssertEqual(big.midiH, 30, accuracy: 0.5)
        let tiny = euclideousInputsTabLayout(contentAreaH: 80)
        XCTAssertFalse(tiny.fits, "the floors do not fit ⇒ the body scrolls")
        for h in tiny.heights { XCTAssertGreaterThanOrEqual(h, 30 - 0.01, "no row squeezed under 30") }
        // POOL OUTPUTS: "STACK" (the longest label) fits its 50 pt column: 5 mono chars at 10 pt ≈ 5·0.6·10 = 30 pt < 50.
        XCTAssertLessThan(5.0 * 0.6 * 10.0, EuclideousPoolTabMetrics.labelColumn)
    }
}
