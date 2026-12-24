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
        [app.el("Lane 3 step strip").frame, app.el("Lane 4 step strip").frame, app.buttons["Scenes"].firstMatch.frame, app.buttons["Presets"].frame]
    }
    private func same(_ a: [CGRect], _ b: [CGRect], _ what: String) {
        for (x, y) in zip(a, b) { XCTAssertTrue(abs(x.minY - y.minY) < 1 && abs(x.height - y.height) < 1 && abs(x.minX - y.minX) < 1 && abs(x.width - y.width) < 1, "\(what): \(x) became \(y)") }
    }

    /// §3 test 8: pictures of the page at Paul's two reference sizes and in COMPACT at 900 × 600, for comparing a build with the one before it
    /// (run it on both commits on one simulator and compare the attachments: the status log of 2026-12-24 says how). It judges nothing itself.
    func testReferencePictures() {
        for (name, size, o, extra) in [("ref-landscape-1190x726", "1190x726", UIDeviceOrientation.landscapeLeft, [String]()),
                                       ("ref-portrait-814x1102", "814x1102", .portrait, []),
                                       ("ref-compact-900x600", "900x600", .landscapeLeft, ["-fourfold.compactMode", "auto"])] {
            XCUIDevice.shared.orientation = o
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--window-size=\(size)"] + extra; app.launch()
            need(app.buttons["Presets"], "the page (\(name))")
            Thread.sleep(forTimeInterval: 2.5)
            let a = XCTAttachment(screenshot: app.windows.firstMatch.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
            let k = app.windows.firstMatch.frame
            print("PAGEHEIGHT picture \(name) window \(k)")
            app.terminate()
        }
    }

    /// §2.7: a change of size keeps the selected tab and an open overlay.
    func testRotatingKeepsTheSelectedTabAndAnOpenOverlay() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication.fresh()
        need(app.buttons["Euclid"].firstMatch, "the EUCLID tab").tap()
        XCTAssertTrue(app.buttons["Euclid"].firstMatch.isSelected, "EUCLID is selected")
        app.buttons["Presets"].tap()
        need(app.buttons["Close presets"], "the preset browser")
        for o in [UIDeviceOrientation.portrait, .landscapeRight, .portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = o; Thread.sleep(forTimeInterval: 1.2)
            XCTAssertTrue(app.buttons["Close presets"].exists, "the preset browser is still open after turning to \(o.rawValue)")
        }
        app.buttons["Close presets"].tap()
        XCTAssertTrue(need(app.buttons["Euclid"].firstMatch, "the EUCLID tab").isSelected, "EUCLID is still selected")
    }

    private func presetName(_ o: UIDeviceOrientation, _ name: String) throws {
        XCUIDevice.shared.orientation = o
        let app = XCUIApplication.fresh()
        need(app.el("Lane 4 step strip"), "lane 4's step strip")
        let before = pageFrames(app)
        XCTAssertGreaterThan(before[1].minY, app.frame.height * 0.4, "\(name): lane 4's card is in the lower part of the window to begin with")
        app.buttons["Presets"].tap()
        let field = need(app.textFields.firstMatch, "the preset name field")
        field.tap()
        let k = try keyboard(app)
        print("PAGEHEIGHT keyboard \(name): frame \(k.frame) in a window of \(app.windows.firstMatch.frame.size)")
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

    // The other two text fields in the source are not tested here because this build cannot reach them: SAVE KIT's name prompt belongs to the KIT lane
    // mode's card, which no lane resolves to since HEADER MODE (2026-12-06), and the kit editor's NAME field is in a view that is never mounted.
    // (RENAME on a user kit is the same system alert; iOS keeps its own alerts above the keyboard.)
}
