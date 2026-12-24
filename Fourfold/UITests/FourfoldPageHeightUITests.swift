//  FourfoldPageHeightUITests.swift
//  PAGE HEIGHT (ferry 2026-12-24) §3 tests 7 and 9, in the REAL standalone app's own window: every text field stays above the on-screen keyboard while
//  typing, and the page under it keeps its size — in landscape and in portrait. (The resize / hide / show sequences are `page-height.sh`.)

import XCTest

final class FourfoldPageHeightUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private func keyboard(_ app: XCUIApplication) throws -> XCUIElement {
        let k = app.keyboards.firstMatch
        guard k.waitForExistence(timeout: 5) else { throw XCTSkip("no on-screen keyboard in this simulator (a hardware keyboard is connected): nothing to prove here") }
        Thread.sleep(forTimeInterval: 0.6)
        return k
    }
    /// The frames of things at the foot of the page: they move if the page is squashed.
    private func pageFrames(_ app: XCUIApplication) -> [CGRect] {
        [app.laneCard(3).frame, app.laneCard(4).frame, app.buttons["Scenes"].firstMatch.frame, app.buttons["Presets"].frame]
    }
    private func same(_ a: [CGRect], _ b: [CGRect], _ what: String) {
        for (x, y) in zip(a, b) { XCTAssertTrue(abs(x.minY - y.minY) < 1 && abs(x.height - y.height) < 1 && abs(x.minX - y.minX) < 1 && abs(x.width - y.width) < 1, "\(what): \(x) became \(y)") }
    }

    private func presetName(_ o: UIDeviceOrientation, _ name: String) throws {
        XCUIDevice.shared.orientation = o
        let app = XCUIApplication.fresh()
        need(app.laneCard(4), "lane 4's card")
        let before = pageFrames(app)
        XCTAssertGreaterThan(before[1].maxY, app.frame.height * 0.75, "\(name): lane 4's card reaches the lower part of the window to begin with")
        app.buttons["Presets"].tap()
        let field = need(app.textFields.firstMatch, "the preset name field")
        field.tap()
        let k = try keyboard(app)
        XCTAssertLessThanOrEqual(field.frame.maxY, k.frame.minY, "\(name): the preset name field is above the keyboard")
        XCTAssertTrue(field.isHittable, "\(name): the preset name field can be touched while typing")
        field.typeText("Page Height")
        XCTAssertEqual(value(field), "Page Height", "\(name): the typing shows in the field")
        XCTAssertLessThanOrEqual(field.frame.maxY, k.frame.minY, "\(name): …and it is still above the keyboard")
        same(before, pageFrames(app), "\(name): the page under the keyboard keeps its size")
        field.typeText("\n")
        gone(app.keyboards.firstMatch, "the keyboard after return")
        Thread.sleep(forTimeInterval: 0.6)
        same(before, pageFrames(app), "\(name): the page after the keyboard has gone")
        app.buttons["Close presets"].tap()
        same(before, pageFrames(app), "\(name): the page after the presets close")
    }
    func testThePresetNameFieldStaysAboveTheKeyboardAndThePageKeepsItsSizeInLandscape() throws { try presetName(.landscapeLeft, "landscape") }
    func testThePresetNameFieldStaysAboveTheKeyboardAndThePageKeepsItsSizeInPortrait() throws { try presetName(.portrait, "portrait") }

    /// SAVE KIT's name prompt (a system alert with a text field): the alert keeps itself above the keyboard, and the page behind it keeps its size.
    private func kitName(_ o: UIDeviceOrientation, _ name: String) throws {
        XCUIDevice.shared.orientation = o
        let app = XCUIApplication.fresh()
        need(app.buttons["Drum"].firstMatch, "the DRUM mode switch").tap()
        need(app.buttons["Kit"].firstMatch, "the KIT tab").tap()
        need(app.laneCard(4), "lane 4's card")
        let before = pageFrames(app)
        need(app.buttons["Save kit"].firstMatch, "a lane's SAVE (kit) button").tap()
        let alert = need(app.alerts.firstMatch, "the SAVE KIT prompt")
        let field = need(alert.textFields.firstMatch, "the kit name field")
        let k = try keyboard(app)
        XCTAssertLessThanOrEqual(field.frame.maxY, k.frame.minY, "\(name): the kit name field is above the keyboard")
        field.typeText("X")
        XCTAssertLessThanOrEqual(field.frame.maxY, k.frame.minY, "\(name): …and while typing")
        same(before, pageFrames(app), "\(name): the page behind the prompt keeps its size")
        alert.buttons["Cancel"].tap()
        gone(app.keyboards.firstMatch, "the keyboard after Cancel")
        Thread.sleep(forTimeInterval: 0.6)
        same(before, pageFrames(app), "\(name): the page after the prompt has gone")
    }
    func testTheKitNamePromptStaysAboveTheKeyboardInLandscape() throws { try kitName(.landscapeLeft, "landscape") }
    func testTheKitNamePromptStaysAboveTheKeyboardInPortrait() throws { try kitName(.portrait, "portrait") }
}
