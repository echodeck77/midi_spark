//  FourfoldLinkUITests.swift
//  ABLETON LINK (2026-12-22): the transport bar's control and Ableton's own pane behind it. SKIPPED in the ordinary build, which has no Link; run it after `sh Scripts/link-switch.sh on`.

import XCTest

final class FourfoldLinkUITests: XCTestCase {
    func testTheControlOpensAbletonsPaneAndShowsItsSwitch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--fresh"]
        app.launch()
        let control = app.buttons["Ableton Link"]
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 20))
        try XCTSkipUnless(control.exists, "Link is switched off in this build")
        let before = (control.value as? String ?? "").hasPrefix("Enabled")
        shoot(app, "link-bar")
        for want in [!before, before] {
            control.tap()
            XCTAssertTrue(app.navigationBars["Ableton Link"].waitForExistence(timeout: 5))
            let sw = app.switches["Ableton Link"]   // (the page's own switches are still in the tree behind the sheet)
            XCTAssertTrue(sw.waitForExistence(timeout: 5), "Ableton's own switch")
            sw.tap()
            Thread.sleep(forTimeInterval: 0.5)
            allowLocalNetworkIfAsked()
            shoot(app, "link-pane-\(want ? "on" : "off")")
            app.buttons["Done"].tap()
            let p = NSPredicate { c, _ in ((c as? XCUIElement)?.value as? String ?? "").hasPrefix(want ? "Enabled" : "Disabled") }
            wait(for: [expectation(for: p, evaluatedWith: control)], timeout: 5)
            shoot(app, "link-bar-\(want ? "on" : "off")")
        }
    }
    private func allowLocalNetworkIfAsked() {
        let b = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if b.waitForExistence(timeout: 2) { b.tap() }
    }
    private func shoot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}
