//  FourfoldMiniUITests.swift
//  FOURFOLD MINI (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §9: the real Mini app on an iPhone simulator. `sh Scripts/fourfold-harness/mini-tests.sh` runs these; the pictures are `FourfoldMiniCaptureTests`.

import XCTest

final class FourfoldMiniUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--fresh"] + extra
        app.launch()
        return app
    }

    func testTheMiniOpens() {
        let app = launch()
        XCTAssertTrue(app.buttons["Presets"].waitForExistence(timeout: 20))
    }
}
