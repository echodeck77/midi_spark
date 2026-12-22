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
    /// frame (its control sits under the name, above any description: 8 pad + 4 inset from the left, 8 pad + 16 name + 8 gap + 16 from the top; segments 40 / 48 / 56 wide).
    private func flip(_ app: XCUIApplication, _ label: String, widths: (Double, Double)) {
        let e = block(app, label), f = e.frame
        let first = ["OFF", "FREE"].contains(value(e))
        let x = f.minX + 12 + (first ? widths.0 + widths.1 / 2 : widths.0 / 2)
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: f.minY + 48)).tap()
    }

    /// TOUCH MARKS switched on in the sheet, then a hold, a slow drag and a lane drag on the page and a hold on the sheet — paced
    /// so a screenshot loop catches each — then OFF at once, and RANDOM flips FIXED / FREE. Ends with both as it found them.
    func testTouchMarksFollowAHoldADragAndAHoldOnTheSettingsSheet() {
        let app = XCUIApplication.fresh()
        let win = app.windows.firstMatch
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { win.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        need(app.buttons["Settings"].firstMatch, "the settings button").tap()
        need(app.el("Touch marks"), "the TOUCH MARKS block")
        func sheetTab(_ n: String) { app.buttons.matching(NSPredicate(format: "label ==[c] %@", n)).allElementsBoundByIndex.first { $0.isHittable }?.tap(); Thread.sleep(forTimeInterval: 0.4) }
        shot(app, "settings-sheet-blocks")
        /// CLOCK is taller than the card in dev builds: scroll until the whole block is inside it.
        func scrollToTouchMarks() {
            for _ in 0..<6 {
                let f = block(app, "Touch marks").frame
                if f.maxY < app.el("Close settings").frame.minY + 600 && f.maxY < win.frame.maxY - 90 { return }
                let from = win.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + 3, dy: win.frame.height * 0.7))
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -250))); Thread.sleep(forTimeInterval: 0.6)
            }
        }
        // Start from OFF / FREE (the defaults are proven in DemoModeTests; a killed app can lose a last write, so normalise here).
        if value(block(app, "Random")) != "FREE" { flip(app, "Random", widths: (48, 56)) }
        XCTAssertEqual(value(block(app, "Random")), "FREE")
        sheetTab("Clock")   // TOUCH MARKS sits on CLOCK (2026-12-22)
        scrollToTouchMarks()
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
        sheetTab("Clock")
        let onCard = app.el("Close settings").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -120, dy: 0))   // the card's title row
        onCard.press(forDuration: 2.0)                                                                           // a hold on the sheet
        scrollToTouchMarks()
        shot(app, "settings-sheet")
        flip(app, "Touch marks", widths: (40, 40))
        XCTAssertEqual(value(block(app, "Touch marks")), "OFF", "switched off at once")
        onCard.press(forDuration: 1.0)                                                                           // no mark now
        shot(app, "settings-sheet-marks-off")
        sheetTab("MIDI in")
        flip(app, "Random", widths: (48, 56))
        XCTAssertEqual(value(block(app, "Random")), "FIXED")
        flip(app, "Random", widths: (48, 56))
        XCTAssertEqual(value(block(app, "Random")), "FREE")
    }

    /// The light appearance (dev builds): the marks take the light theme's ink. Launch arguments set both (read-only for the run).
    func testTouchMarksOnTheLightAppearance() {
        let app = XCUIApplication.fresh(["-fourfold.appearance", "1", "-fourfold.touchMarks", "YES"])
        let win = app.windows.firstMatch
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { win.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        Thread.sleep(forTimeInterval: 0.5)
        at(0.80, 0.30).press(forDuration: 1.5)
        at(0.70, 0.25).press(forDuration: 0.2, thenDragTo: at(0.92, 0.45), withVelocity: 400, thenHoldForDuration: 1.0)
        shot(app, "light")
    }

    #if !DEBUG
    /// The RELEASE build (run with `-configuration Release`; Paul 2026-12-22): TOUCH MARKS is on CLOCK, OFF, in reach without scrolling, and switches; RANDOM and SEQ are not there.
    func testReleaseHasTouchMarksOffAndNoSeq() {
        let app = XCUIApplication.fresh()
        need(app.buttons["Settings"].firstMatch, "the settings button")
        need(app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'Scenes'")).firstMatch, "the SCENES tab")   // so a missing SEQ means hidden, not a page that failed to load
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'Seq' OR label ==[c] 'Sequence' OR label ==[c] 'Sequencer'")).count, 0, "no SEQ")
        shot(app, "release-page")
        app.buttons["Settings"].firstMatch.tap()
        need(app.el("Close settings"), "the settings sheet")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Random' AND (value == 'FREE' OR value == 'FIXED')")).count, 0, "RANDOM FREE | FIXED stays in dev builds")
        app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'Clock'")).allElementsBoundByIndex.first { $0.isHittable }?.tap()
        Thread.sleep(forTimeInterval: 0.5)
        shot(app, "release-clock")
        XCTAssertLessThan(block(app, "Touch marks").frame.maxY, app.windows.firstMatch.frame.maxY, "in reach")
        XCTAssertEqual(value(block(app, "Touch marks")), "OFF")
        flip(app, "Touch marks", widths: (40, 40)); XCTAssertEqual(value(block(app, "Touch marks")), "ON")
        shot(app, "release-clock-on")
        flip(app, "Touch marks", widths: (40, 40)); XCTAssertEqual(value(block(app, "Touch marks")), "OFF")
    }
    #endif
}
