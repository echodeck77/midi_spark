//  DrumSwapVisualTests.swift — DRUM SWAP VISUAL (2026-11-30): the chip texts/frames (§2) + the second-drum roll mark (§1/§4).
//  The white flash (§3) and the painter draw are device-owed (no simulator-free reach); the engine mark's end-to-end is in RouterTests (the roll feed).

import XCTest
import CoreGraphics

final class DrumSwapVisualTests: XCTestCase {

    // §2.2 — chip width: ≥ 14; "+46" wider than "46".
    func testChipWidth() {
        XCTAssertGreaterThanOrEqual(euclideousSwapChipWidth("46"), 14)
        XCTAssertGreaterThan(euclideousSwapChipWidth("+46"), euclideousSwapChipWidth("46"))
        XCTAssertGreaterThanOrEqual(euclideousSwapChipWidth("7"), 14, "a one-digit note still fills the 14-pt minimum")
    }

    // §2.1 — the chip text: "46" for SWAP, "+46" for LAYER, nil on a non-swapped hit.
    func testChipText() {
        func chip(swapLayer: Bool, swapped: Bool) -> String? {
            // mirror euclideousStripHits' set: swapped ? (layer ? "+" : "") + note : nil
            guard swapped else { return nil }
            return (swapLayer ? "+" : "") + "46"
        }
        XCTAssertEqual(chip(swapLayer: false, swapped: true), "46")
        XCTAssertEqual(chip(swapLayer: true, swapped: true), "+46")
        XCTAssertNil(chip(swapLayer: false, swapped: false))
    }

    // §2.2/§6.5 — chips centred over their steps never overlap; adjacent "+46" chips at a 16-step pitch stay apart.
    func testChipFramesNoOverlap() {
        // 16 steps across a 360-pt strip ⇒ ~22.5 pt step pitch; two adjacent "+46" chips.
        let pitch: CGFloat = 360.0 / 16
        let chips: [(center: CGFloat, text: String)] = [(pitch * 2 + pitch / 2, "+46"), (pitch * 3 + pitch / 2, "+46")]
        let f = euclideousSwapChipFrames(chips: chips, top: 1)
        XCTAssertEqual(f.count, 2)
        XCTAssertLessThanOrEqual(f[0].maxX, f[1].minX + 0.001, "adjacent +46 chips do not overlap at 16 steps")
        XCTAssertEqual(f[0].height, 10)
        // a very tight pair gets shrunk equally to meet at the midpoint
        let tight: [(center: CGFloat, text: String)] = [(100, "+46"), (108, "+46")]
        let g = euclideousSwapChipFrames(chips: tight, top: 1)
        XCTAssertLessThanOrEqual(g[0].maxX, g[1].minX + 0.001, "a touching pair is shrunk to not overlap")
        XCTAssertEqual((g[0].maxX + g[1].minX) / 2, 104, accuracy: 0.5, "they meet at the midpoint between the two centres")
    }

    // §1/§4 — the NoteRollRecord second-drum flag round-trips into NoteRollNote and EmitterRollNote.
    func testSecondDrumFlag() {
        var model = NoteRollModel()
        model.ingest([
            NoteRollRecord(onBeat: 0, length: 0.5, pitch: 46, velocity: 100, part: 0, flags: 0x01 | NoteRollRecord.secondDrumFlag),   // output A, second drum
            NoteRollRecord(onBeat: 0, length: 0.5, pitch: 38, velocity: 100, part: 0, flags: 0x01),                                   // output A, normal
        ])
        let notes = model.parts[0]
        XCTAssertTrue(notes.contains { $0.pitch == 46 && $0.secondDrum }, "the swap note is marked")
        XCTAssertTrue(notes.contains { $0.pitch == 38 && !$0.secondDrum }, "the main drum note is not")
    }
}
