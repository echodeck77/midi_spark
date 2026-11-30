//  DrumLadderAmend1Tests.swift — DRUM LADDER AMENDMENT 1 (2026-11-30): the DRUM card fits without scrolling (§1) + SWAP-off dim (§2).

import XCTest

final class DrumLadderAmend1Tests: XCTestCase {

    // §3.1 — the 5 rows fit inside the tab body at the reference card heights (no clip, no scroll), natural when it fits.
    func testFitsAtReference() {
        // reference lane card ≈ 301 tall ⇒ contentAreaH = 301 − 72 = 229 (EuclideousLaneCardMetrics.contentAreaH).
        let bodyH = EuclideousLaneCardMetrics.contentAreaH(cardHeight: 301)
        XCTAssertGreaterThanOrEqual(bodyH, 222, "the reference body holds the 222-pt natural stack")
        let r = euclideousDrumRowHeights(contentAreaH: bodyH)
        XCTAssertEqual(r.heights, [34, 48, 50, 42, 48], "fits ⇒ natural heights")
        XCTAssertFalse(r.below36)
        XCTAssertLessThanOrEqual(r.heights.reduce(0, +), bodyH + 0.01, "the rows never exceed the body (no clip)")
    }

    // §1.3 — a shorter card scales every row proportionally to exactly the body height; never exceeds it.
    func testScalesWhenShort() {
        for bodyH in [120.0, 160.0, 200.0, 221.0] as [CGFloat] {
            let r = euclideousDrumRowHeights(contentAreaH: bodyH)
            XCTAssertEqual(r.heights.reduce(0, +), bodyH, accuracy: 0.01, "body \(bodyH): the scaled rows sum to exactly the body (no clip, no gap)")
            XCTAssertNotEqual(r.heights, [34, 48, 50, 42, 48], "body \(bodyH): scaled, not natural")
        }
        // under 36 on a non-exempt row ⇒ reported
        XCTAssertTrue(euclideousDrumRowHeights(contentAreaH: 160).below36, "a 160-pt body pushes a non-exempt row under 36")
        // a comfortable short body keeps the four non-exempt rows ≥ 36
        let big = euclideousDrumRowHeights(contentAreaH: 221)
        XCTAssertFalse(big.below36, "221 keeps every non-exempt row ≥ 36")
    }

    // §2 — the SWAP off dim factor: 1.0 on, 0.42 off (the selector / boxes / pattern all use it).
    func testSwapOffDim() {
        XCTAssertEqual(euclideousSwapOffDim(on: true), 1.0)
        XCTAssertEqual(euclideousSwapOffDim(on: false), 0.42)
    }
}
