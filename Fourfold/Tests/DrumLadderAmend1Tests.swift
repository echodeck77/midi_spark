//  DrumLadderAmend1Tests.swift — DRUM LADDER AMENDMENT 1 (2026-11-30): the DRUM card fits without scrolling (§1) + SWAP-off dim (§2).

import XCTest

final class DrumLadderAmend1Tests: XCTestCase {

    // §3.1 / DRUM COUNT §3.1 — the 5 rows (MODE·DRUM·SWAP·pattern·COUNT) fit inside the tab body at the reference card heights (no clip, no scroll), natural when it fits. The natural total is 208 (COUNT 34 replaced LADDER 48).
    func testFitsAtReference() {
        let bodyH = EuclideousLaneCardMetrics.contentAreaH(cardHeight: 301)
        XCTAssertGreaterThanOrEqual(bodyH, 208, "the reference body holds the 208-pt natural stack")
        let r = euclideousDrumRowHeights(contentAreaH: bodyH)
        XCTAssertEqual(r.heights, [34, 48, 50, 42, 34], "fits ⇒ natural heights")
        XCTAssertFalse(r.below36)
        XCTAssertLessThanOrEqual(r.heights.reduce(0, +), bodyH + 0.01, "the rows never exceed the body (no clip)")
    }

    // §1.3 — a shorter card (body < the 208 natural total) scales every row proportionally to exactly the body height; never exceeds it.
    func testScalesWhenShort() {
        for bodyH in [120.0, 160.0, 200.0, 207.0] as [CGFloat] {
            let r = euclideousDrumRowHeights(contentAreaH: bodyH)
            XCTAssertEqual(r.heights.reduce(0, +), bodyH, accuracy: 0.01, "body \(bodyH): the scaled rows sum to exactly the body (no clip, no gap)")
            XCTAssertNotEqual(r.heights, [34, 48, 50, 42, 34], "body \(bodyH): scaled, not natural")
        }
        // a scaled body always pushes a non-exempt row under 36 (COUNT's natural 34 is already below the threshold)
        XCTAssertTrue(euclideousDrumRowHeights(contentAreaH: 160).below36, "a 160-pt body pushes a non-exempt row under 36")
    }

    // §2 — the SWAP off dim factor: 1.0 on, 0.42 off (the selector / boxes / pattern all use it).
    func testSwapOffDim() {
        XCTAssertEqual(euclideousSwapOffDim(on: true), 1.0)
        XCTAssertEqual(euclideousSwapOffDim(on: false), 0.42)
    }
}
