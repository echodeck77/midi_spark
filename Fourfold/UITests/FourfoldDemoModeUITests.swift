//  FourfoldDemoModeUITests.swift — DEMO MODE ferry (Paul 2026-12-18): the real app with TOUCH MARKS on. The marks are a bare layer
//  (no accessibility element), so this test only drives the fingers and attaches screenshots; the look is judged from them
//  (and from a host-side `simctl io screenshot` loop while it runs). The settings blocks are checked by their VoiceOver labels.

import XCTest

final class FourfoldDemoModeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false; XCUIDevice.shared.orientation = .landscapeLeft }
    private func shot(_ app: XCUIApplication, _ name: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    /// The block as shown. The sheet also renders an invisible copy of the tab to measure its height, and that copy's elements
    /// are still in the accessibility tree (not hittable) — so take the hittable match.
    private func block(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
        for i in 0..<all.count where all.element(boundBy: i).isHittable { return all.element(boundBy: i) }
        return all.firstMatch
    }
    /// Each block is ONE VoiceOver element over a two-segment control: tap the segment that is NOT selected, found from the block's
    /// frame (its control sits at the foot: 8 pad + 4 inset from the left, 8 pad + 16 from the bottom; segments 40 / 48 / 56 wide).
    private func flip(_ app: XCUIApplication, _ label: String, widths: (Double, Double)) {
        let e = block(app, label), f = e.frame
        let first = ["OFF", "FREE"].contains(value(e))
        let x = f.minX + 12 + (first ? widths.0 + widths.1 / 2 : widths.0 / 2)
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: f.maxY - 24)).tap()
    }

    /// TOUCH MARKS switched on in the sheet, then a hold, a slow drag and a lane drag on the page and a hold on the sheet — paced
    /// so a screenshot loop catches each — then OFF at once, and RANDOM flips FIXED / FREE. Ends with both as it found them.
    func testTouchMarksFollowAHoldADragAndAHoldOnTheSettingsSheet() {
        let app = XCUIApplication.fresh()
        let win = app.windows.firstMatch
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { win.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        need(app.buttons["Settings"].firstMatch, "the settings button").tap()
        need(app.el("Touch marks"), "the TOUCH MARKS block")
        shot(app, "settings-sheet-blocks")
        // Start from OFF / FREE (the defaults are proven in DemoModeTests; a killed app can lose a last write, so normalise here).
        if value(block(app, "Random")) != "FREE" { flip(app, "Random", widths: (48, 56)) }
        XCTAssertEqual(value(block(app, "Random")), "FREE")
        if value(block(app, "Touch marks")) == "ON" { flip(app, "Touch marks", widths: (40, 40)) }
        XCTAssertEqual(value(block(app, "Touch marks")), "OFF")
        flip(app, "Touch marks", widths: (40, 40))
        XCTAssertEqual(value(block(app, "Touch marks")), "ON")
        app.el("Close settings").tap()
        Thread.sleep(forTimeInterval: 0.5)
        at(0.80, 0.30).press(forDuration: 2.0)                                                                   // a hold on the riff grid
        at(0.70, 0.25).press(forDuration: 0.2, thenDragTo: at(0.92, 0.45), withVelocity: 400, thenHoldForDuration: 1.0)   // a drag across it
        at(0.25, 0.45).press(forDuration: 0.2, thenDragTo: at(0.25, 0.20), withVelocity: 400, thenHoldForDuration: 1.0)   // a lane drag
        need(app.buttons["Settings"].firstMatch, "the settings button").tap()
        let onCard = app.el("Close settings").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -120, dy: 0))   // the card's title row
        onCard.press(forDuration: 2.0)                                                                           // a hold on the sheet
        shot(app, "settings-sheet")
        flip(app, "Touch marks", widths: (40, 40))
        XCTAssertEqual(value(block(app, "Touch marks")), "OFF", "switched off at once")
        onCard.press(forDuration: 1.0)                                                                           // no mark now
        shot(app, "settings-sheet-marks-off")
        flip(app, "Random", widths: (48, 56))
        XCTAssertEqual(value(block(app, "Random")), "FIXED")
        flip(app, "Random", widths: (48, 56))
        XCTAssertEqual(value(block(app, "Random")), "FREE")
    }

    /// The light appearance (dev builds): the marks take the light theme's ink. Launch arguments set both (read-only for the run).
    func testTouchMarksOnTheLightAppearance() {
        let app = XCUIApplication.fresh(["-fourfold.appearance", "1", "-fourfold.demo.touchMarks", "YES"])
        let win = app.windows.firstMatch
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { win.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        Thread.sleep(forTimeInterval: 0.5)
        at(0.80, 0.30).press(forDuration: 1.5)
        at(0.70, 0.25).press(forDuration: 0.2, thenDragTo: at(0.92, 0.45), withVelocity: 400, thenHoldForDuration: 1.0)
        shot(app, "light")
    }
}
