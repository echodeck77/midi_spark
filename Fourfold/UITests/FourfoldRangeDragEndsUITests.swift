//  FourfoldRangeDragEndsUITests.swift — RANGE DRAG AT THE ENDS (Paul 2026-12-18): "the sliders on the velocity and gate tabs often don't respond on
//  first touch … only when they're set to min or max". At full range a touch now jumps the thumb; against one end a drag toward it moves the thumb;
//  a tap in the band jumps the thumb on lift. The rules themselves: `RangeDragTests`.

import XCTest

final class FourfoldRangeDragEndsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func hittable(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
        _ = all.firstMatch.waitForExistence(timeout: 5)
        for i in 0..<all.count where all.element(boundBy: i).isHittable { return all.element(boundBy: i) }
        return all.firstMatch
    }
    private func pageTab(_ app: XCUIApplication, _ name: String) {
        let t = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, "\(name), ")).firstMatch
        need(t, "the \(name) tab").tap(); Thread.sleep(forTimeInterval: 0.8)
    }
    private func int(_ e: XCUIElement) -> Int { Int(value(e)) ?? -1 }
    /// A point on the slider at height fraction `f` (0 top … 1 bottom; past 1 is below the track).
    private func at(_ e: XCUIElement, _ f: Double) -> XCUICoordinate { e.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: f)) }

    func testVelocityAtFullRangeTakesATapAndADragTowardTheFloor() {
        let app = XCUIApplication.fresh()
        pageTab(app, "Velocity")
        let lo = hittable(app, "Riff minimum"), hi = hittable(app, "Riff maximum")
        // MIN to the floor, MAX to the ceiling: the band spans the whole track.
        // GATE ABS | REL AND OFF §3.5 (edit approved by Paul 2026-12-22): the track's lowest 16 pt is MIN's OFF zone, so the drag ends on the lowest value, just above it (was 1.6, below the track: now OFF).
        at(lo, 0.85).press(forDuration: 0.05, thenDragTo: lo.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 1)).withOffset(CGVector(dx: 0, dy: -16)))
        at(hi, 0.15).press(forDuration: 0.05, thenDragTo: at(hi, -0.6))
        XCTAssertEqual(int(lo), 1); XCTAssertEqual(int(hi), 127)
        // Rule 1: a tap mid-track on MAX brings it down (it used to grab a range that couldn't move: nothing happened).
        at(hi, 0.5).tap(); Thread.sleep(forTimeInterval: 0.6)   // past the double-tap window
        let mid = int(hi)
        XCTAssertTrue((40...90).contains(mid), "MAX jumped to the tap: \(mid)"); XCTAssertEqual(int(lo), 1)
        // Rule 2: MIN on the floor, a drag DOWN inside the band (below MAX) moves MAX alone.
        at(hi, 0.65).press(forDuration: 0.05, thenDragTo: at(hi, 0.75)); Thread.sleep(forTimeInterval: 0.6)
        XCTAssertLessThan(int(hi), mid, "MAX came down"); XCTAssertEqual(int(lo), 1, "MIN stayed on the floor")
        // …a drag UP from inside the band still carries the range.
        let before = (int(lo), int(hi))
        at(hi, 0.89).press(forDuration: 0.05, thenDragTo: at(hi, 0.74))   // (was 0.95 → 0.80: 0.95 is in the OFF zone now, under the band); Thread.sleep(forTimeInterval: 0.6)
        XCTAssertGreaterThan(int(lo), before.0, "MIN moved up with the range"); XCTAssertEqual(int(hi) - int(lo), before.1 - before.0, "the range kept its size")
    }

    func testGateAtFullRangeTakesATap() {
        let app = XCUIApplication.fresh()
        pageTab(app, "Gate")
        let short = hittable(app, "Riff short"), long = hittable(app, "Riff long")
        at(short, 0.85).press(forDuration: 0.05, thenDragTo: at(short, 1.6))
        at(long, 0.15).press(forDuration: 0.05, thenDragTo: at(long, -0.6))
        let top = value(long), bottom = value(short)
        at(long, 0.5).tap(); Thread.sleep(forTimeInterval: 0.6)
        XCTAssertNotEqual(value(long), top, "LONG jumped to the tap"); XCTAssertEqual(value(short), bottom)
    }
}
