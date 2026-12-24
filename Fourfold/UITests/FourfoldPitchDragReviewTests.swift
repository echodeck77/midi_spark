//  FourfoldPitchDragReviewTests.swift — CARD BACKS v2 adversarial review (2026-10-28, reviewer-added), kept for the MIX panel (2026-11-03) and, since MIX has no tab (2026-12-24), for the POOL tab's OCT boxes: a slider drag is ONE undo step however many values it crosses (the pad's burst, now on the sliders).
//  The reviewer's point stands: a tap is trivially one step; only a continuous DRAG proves the burst. This drags the OCT boxes across most of their range in ONE gesture.
//    sh Scripts/fourfold-harness/ui-tests.sh "iPad mini" FourfoldUITests/FourfoldPitchDragReviewTests

import XCTest

final class FourfoldPitchDragReviewTests: XCTestCase {
    var app: XCUIApplication!
    override func setUp() { continueAfterFailure = true }

    @discardableResult func launch(_ extra: [String] = [], orientation: UIDeviceOrientation = .landscapeLeft) -> UndoProbeReading {
        app = XCUIApplication(); app.launchArguments = ["--fresh", "--undo-probe"] + extra; app.launch()
        XCUIDevice.shared.orientation = orientation
        return settled()
    }
    func read() -> UndoProbeReading { UndoProbeReading((app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch.value as? String) ?? "no probe") }
    func settled() -> UndoProbeReading {
        Thread.sleep(forTimeInterval: 0.45)
        var last = read()
        for _ in 0..<8 { Thread.sleep(forTimeInterval: 0.35); let now = read(); if now.raw == last.raw { return now }; last = now }
        return last
    }
    func openPool() { app.els(prefix: "Pool, ").firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6) }

    /// ONE continuous drag across the OCT boxes must be ONE undo step however many boxes it crosses, and a single ↶ must return to exactly the pre-drag document.
    func testADragAcrossASliderIsExactlyOneUndoStep() {
        let p0 = launch(); openPool()
        let oct = need(app.laneCard(1).descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Riff octave")).firstMatch, "the riff's OCT boxes")
        let before = settled()
        oct.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).press(forDuration: 0.1, thenDragTo: oct.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        let after = settled()
        XCTAssertNotEqual(after.snap, before.snap, "the drag wrote nothing: \(after.raw)")
        XCTAssertTrue(after.consistent, after.raw)
        XCTAssertEqual(after.undo, before.undo + 1, "a single slider drag should add EXACTLY ONE undo step, not one per value crossed: \(after.raw)")
        app.buttons["Undo"].tap(); let u = settled()
        XCTAssertEqual(u.snap, p0.snap, "one ↶ should return to the pre-drag document in a single step: \(u.raw)")
    }
}
