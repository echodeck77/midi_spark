//  FourfoldGateModesUITests.swift — GATE ABS | REL AND OFF (Docs/ferry-gate-relative.md) §3, §5 on the real app: the switch, OFF by drag and back, the words VoiceOver reads, undo, an old part, and pictures of both tabs.

import XCTest

final class FourfoldGateModesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private func hittable(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)); _ = all.firstMatch.waitForExistence(timeout: 5)
        for i in 0..<all.count where all.element(boundBy: i).isHittable { return all.element(boundBy: i) }
        return all.firstMatch
    }
    private func tab(_ app: XCUIApplication, _ name: String) {
        need(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, "\(name), ")).firstMatch, "the \(name) tab").tap(); Thread.sleep(forTimeInterval: 0.8)
    }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func at(_ e: XCUIElement, _ f: Double) -> XCUICoordinate { e.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: f)) }
    private func drag(_ e: XCUIElement, _ a: Double, _ b: Double) { at(e, a).press(forDuration: 0.05, thenDragTo: at(e, b)); Thread.sleep(forTimeInterval: 0.6) }
    /// The switch's two buttons for the first lane's first part.
    private func mode(_ app: XCUIApplication, _ name: String) -> XCUIElement { hittable(app, name) }

    func testANewSessionsGateTab() {
        let app = XCUIApplication.fresh(); tab(app, "Gate")
        XCTAssertTrue(mode(app, "Relative").isSelected); XCTAssertFalse(mode(app, "Absolute").isSelected)
        let short = hittable(app, "Riff short"), long = hittable(app, "Riff long")
        XCTAssertEqual(value(short), "50 percent"); XCTAssertEqual(value(long), "100 percent"); shot("gate-rel")
        // OFF by drag, and back
        drag(short, 0.6, 0.98); XCTAssertEqual(value(short), "off"); XCTAssertEqual(value(long), "100 percent"); shot("gate-rel-off")
        drag(short, 0.95, 0.55); XCTAssertTrue(value(short).hasSuffix("percent"), value(short))
        // LONG at the floor is never OFF
        drag(long, 0.5, 1.4); XCTAssertEqual(value(long), "5 percent"); XCTAssertEqual(value(short), "5 percent", "pushed to the lowest value, not OFF")
        // past the track's bottom edge is OFF too
        drag(short, 0.88, 1.3); XCTAssertEqual(value(short), "off")
        // ABS keeps its own pair; one undo step comes back
        mode(app, "Absolute").tap(); Thread.sleep(forTimeInterval: 0.4)
        XCTAssertTrue(mode(app, "Absolute").isSelected); XCTAssertEqual(value(hittable(app, "Riff short")), "125 milliseconds"); shot("gate-abs")
        app.buttons["Undo"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.5); XCTAssertTrue(mode(app, "Relative").isSelected)
        // the switch answers a touch over the header (its 44 pt)
        mode(app, "Absolute").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap(); Thread.sleep(forTimeInterval: 0.4); XCTAssertTrue(mode(app, "Absolute").isSelected)
    }
    /// Paul 2026-12-22: SHORT at the bottom (OFF), LONG half way; the range touched on EITHER slider and dragged up moves both.
    func testTheRangeDraggedUpFromOffMovesBothSliders() {
        for (name, low, high) in [("Gate", "Riff short", "Riff long"), ("Velocity", "Riff minimum", "Riff maximum")] {
            for onLow in [true, false] {
                let app = XCUIApplication.fresh(); tab(app, name); let lo = hittable(app, low), hi = hittable(app, high)
                at(hi, 0.45).tap(); Thread.sleep(forTimeInterval: 0.6); at(lo, 0.98).tap(); Thread.sleep(forTimeInterval: 0.6)
                XCTAssertEqual(value(lo), "off"); let before = value(hi)
                drag(onLow ? lo : hi, 0.7, 0.45); shot("range-from-off-\(name)-\(onLow ? "low" : "high")")
                XCTAssertNotEqual(value(lo), "off", "\(low) came up with the range"); XCTAssertNotEqual(value(hi), before, "\(high) moved too")
                app.buttons["Undo"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.5); XCTAssertEqual(value(hittable(app, low)), "off", "one undo step"); XCTAssertEqual(value(hittable(app, high)), before)
            }
        }
    }
    /// …and the HANDLE dragged up from OFF moves SHORT / MIN alone: the range gets shorter (Paul 2026-12-22).
    func testTheHandleDraggedUpFromOffShortensTheRange() {
        for (name, low, high) in [("Gate", "Riff short", "Riff long"), ("Velocity", "Riff minimum", "Riff maximum")] {
            let app = XCUIApplication.fresh(); tab(app, name); let lo = hittable(app, low), hi = hittable(app, high)
            at(hi, 0.45).tap(); Thread.sleep(forTimeInterval: 0.6); at(lo, 0.98).tap(); Thread.sleep(forTimeInterval: 0.6)
            XCTAssertEqual(value(lo), "off"); let before = value(hi)
            drag(lo, 0.95, 0.7); shot("handle-from-off-\(name)")
            XCTAssertNotEqual(value(lo), "off", "\(low) came up"); XCTAssertEqual(value(hi), before, "\(high) stayed")
        }
    }
    func testVelocityOff() {
        let app = XCUIApplication.fresh(); tab(app, "Velocity"); let lo = hittable(app, "Riff minimum"); shot("velocity")
        at(lo, 0.5).tap(); Thread.sleep(forTimeInterval: 0.6); let v = value(lo); XCTAssertNotNil(Int(v))
        drag(lo, 0.5, 0.98); XCTAssertEqual(value(lo), "off"); shot("velocity-off")
        app.buttons["Undo"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.5); XCTAssertEqual(value(hittable(app, "Riff minimum")), v, "undo gives MIN back")
    }
    func testAFactoryPresetIsAsSavedUntilTapped() {
        let app = XCUIApplication.fresh(); app.buttons["Presets"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.8); shot("presets")
        need(app.buttons["RIFF LEAD, factory preset"].firstMatch, "a factory preset row").tap(); Thread.sleep(forTimeInterval: 1.2)
        tab(app, "Gate"); shot("gate-as-saved")
        XCTAssertFalse(mode(app, "Absolute").isSelected); XCTAssertFalse(mode(app, "Relative").isSelected, "an old part lights neither side")
        let before = value(hittable(app, "Riff long")); XCTAssertFalse(before.contains("percent") || before.contains("second"), before)
        mode(app, "Relative").tap(); Thread.sleep(forTimeInterval: 0.4); XCTAssertTrue(mode(app, "Relative").isSelected); XCTAssertTrue(value(hittable(app, "Riff long")).hasSuffix("percent"))
        app.buttons["Undo"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.5); XCTAssertFalse(mode(app, "Relative").isSelected); XCTAssertEqual(value(hittable(app, "Riff long")), before)
    }
    /// Pictures of the lane strip with OFF, playing (looked at, not asserted): MIN at OFF with the grid's bottom row on two columns.
    func testTheStripWithOffPlaying() {
        let app = XCUIApplication.fresh(); app.buttons["Presets"].firstMatch.tap(); need(app.buttons["RIFF LEAD, factory preset"].firstMatch, "a preset").tap(); Thread.sleep(forTimeInterval: 1.2)
        tab(app, "Velocity"); drag(hittable(app, "Riff minimum"), 0.5, 0.98); XCTAssertEqual(value(hittable(app, "Riff minimum")), "off")
        bottomRow(app, [1, 4, 6]); shot("strip-panel")
        app.buttons["Play"].firstMatch.tap(); Thread.sleep(forTimeInterval: 2.5); shot("strip-off-1"); Thread.sleep(forTimeInterval: 0.7); shot("strip-off-2"); app.buttons["Stop"].firstMatch.tap()
    }
    /// The panel's VEL half: these columns to the bottom row.
    private func bottomRow(_ app: XCUIApplication, _ columns: [Int]) {
        let t = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] 'Velocity and gate' OR label ==[c] 'VEL/GATE'")).firstMatch; if t.waitForExistence(timeout: 3) { t.tap(); Thread.sleep(forTimeInterval: 0.6) }
        for c in columns { let e = hittable(app, "Velocity column \(c)"); if e.exists { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap(); Thread.sleep(forTimeInterval: 0.2) } }
    }
    func testADrumStripWithOffPlaying() {
        let app = XCUIApplication.fresh()
        let sw = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        need(sw.waitForExistence(timeout: 3) ? sw.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch, "the DRUM mode switch").tap()
        Thread.sleep(forTimeInterval: 1.2); tab(app, "Gate"); shot("drum-gate"); XCTAssertTrue(mode(app, "Absolute").isSelected); XCTAssertEqual(value(hittable(app, "Drum short")), "125 milliseconds")
        tab(app, "Velocity"); drag(hittable(app, "Drum minimum"), 0.5, 0.98); bottomRow(app, [1, 4, 6])
        app.buttons["Play"].firstMatch.tap(); Thread.sleep(forTimeInterval: 2.5); shot("drum-strip-off"); app.buttons["Stop"].firstMatch.tap()
    }
    /// Pictures only: both tabs in landscape and in light mode.
    func testPicturesLandscapeAndLight() {
        for (look, key) in [("dark", "0"), ("light", "1")] {
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "-fourfold.appearance", key]; app.launch(); XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5)
            tab(app, "Gate"); drag(hittable(app, "Riff short"), 0.6, 0.97); XCTAssertEqual(value(hittable(app, "Riff short")), "off"); shot("landscape-gate-\(look)")
            tab(app, "Velocity"); drag(hittable(app, "Riff minimum"), 0.6, 0.97); shot("landscape-velocity-\(look)"); app.terminate()
        }
        XCUIDevice.shared.orientation = .portrait
    }
}
