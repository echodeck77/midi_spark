//  FourfoldHeldCellUITests.swift — Paul 2026-12-23: "I sometimes see at least two cells lit but only one is sounding. I add a third cell and it starts cycling as normal."
//  A STACK cell under a finger is heard alone (NOTES AUDITION), and so is what the ribbons, the KIT card's selectors and FILL's drums hold. When the SYSTEM takes the finger away no lift is ever reported, and the page has to let go all the same.
//  Each press here is taken away the real way: another app comes forward in the middle of it. The probe says what the engine holds: `held` now ("0" = nothing), `left` = at the moment the app was left, so a test cannot pass on a press that held nothing.

import XCTest

final class FourfoldHeldCellUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func el(_ app: XCUIApplication, _ format: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch }
    private func centre(_ e: XCUIElement) -> XCUICoordinate { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) }
    private func probe(_ app: XCUIApplication, _ key: String) -> String {
        UndoProbeReading(value(app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch)).kv[key] ?? "no \(key)"
    }
    /// A two-second press during which the app is left; back in the app, nothing may be held.
    private func pressAndLeave(_ app: XCUIApplication, _ at: XCUICoordinate, _ what: String, holds: String) {
        XCTAssertEqual(probe(app, "held"), "0", "\(what): nothing held yet")
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.leaveApp" as CFString), nil, nil, true)
        at.press(forDuration: 2)
        Thread.sleep(forTimeInterval: 0.5); XCTAssertNotEqual(app.state, .runningForeground, "\(what): the app was left")
        app.activate(); Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(probe(app, "left").hasPrefix(holds), "\(what): held \(probe(app, "left")) when the finger was taken away")
        XCTAssertEqual(probe(app, "held"), "0", "\(what): let go")
    }
    private func cell(_ app: XCUIApplication, _ rank: Int) -> XCUIElement { el(app, "label BEGINSWITH 'Lane 1, rank \(rank),'") }
    private func lit(_ app: XCUIApplication) -> [Int] { (1...8).filter { value(cell(app, $0)).hasPrefix("on") } }
    /// Playing, with lane 1's ranks 1 and 3 lit.
    private func openStack() -> XCUIApplication {
        let app = XCUIApplication.fresh(["--undo-probe"])
        app.buttons["Stack"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6)
        for r in 1...8 { let want = r == 1 || r == 3, c = need(cell(app, r), "lane 1's rank \(r)"); if value(c).hasPrefix("on") != want { c.tap(); Thread.sleep(forTimeInterval: 0.2) } }
        XCTAssertEqual(lit(app), [1, 3])
        app.buttons["Play"].firstMatch.tap(); need(app.buttons["Stop"].firstMatch, "playing")
        return app
    }

    func testAStackCellWhoseTouchIsTakenAwayIsLetGo() {
        let app = openStack()
        pressAndLeave(app, centre(cell(app, 1)), "lane 1's rank 1", holds: "stack:100")      // 0x100 | lane 0 | position 0
        shot("held-cell-after-the-app-was-left")
        XCTAssertEqual(lit(app), [1, 3], "a touch taken away is not a tap")
        // the next touches are ordinary ones: a hold lets go and toggles nothing, a tap toggles
        cell(app, 3).press(forDuration: 1); Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(probe(app, "held"), "0"); XCTAssertEqual(lit(app), [1, 3], "a hold does not toggle")
        cell(app, 5).tap(); Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(lit(app), [1, 3, 5]); XCTAssertEqual(probe(app, "held"), "0")
        app.buttons["Stop"].firstMatch.tap()
    }

    /// A host may hide the page without taking it away (AUM closing the plug-in's window): the finger is still down, no lift is reported, and nothing may stay held. What is lit does not change, and the late lift is no tap.
    func testNothingStaysHeldWhenTheHostHidesThePage() {
        let app = openStack()
        func pressAndHide(_ at: XCUICoordinate, _ what: String, holds: String) {
            XCTAssertEqual(probe(app, "held"), "0", "\(what): nothing held yet")
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.hidePage" as CFString), nil, nil, true)
            at.press(forDuration: 2.5); Thread.sleep(forTimeInterval: 0.8)
            XCTAssertTrue(probe(app, "left").hasPrefix(holds), "\(what): held \(probe(app, "left")) as the page was hidden")
            XCTAssertEqual(probe(app, "hid"), "0", "\(what): let go with the finger still down")
            XCTAssertEqual(probe(app, "held"), "0", "\(what): …and still after the lift")
        }
        pressAndHide(centre(cell(app, 1)), "lane 1's rank 1", holds: "stack:100"); XCTAssertEqual(lit(app), [1, 3])
        pressAndHide(cell(app, 1).coordinate(withNormalizedOffset: CGVector(dx: -0.4, dy: 0.5)), "the STACK ribbon", holds: "ribbon:1")
        let sw = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        need(sw.waitForExistence(timeout: 3) ? sw.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch, "the DRUM mode switch").tap(); Thread.sleep(forTimeInterval: 1.2)
        pressAndHide(centre(need(el(app, "label == 'Kit 1 up'"), "Kit 1 up")), "the KIT card's Kit 1 up", holds: "kit:")
        let note = value(el(app, "label == 'Kit 1'")); Thread.sleep(forTimeInterval: 0.8)
        XCTAssertEqual(value(el(app, "label == 'Kit 1'")), note, "the stepper stopped")
        app.buttons["Stop"].firstMatch.tap()
    }

    /// The other presses that make one note sound alone, and the steppers that repeat while they are held.
    func testEveryOtherHoldIsLetGoToo() {
        continueAfterFailure = true
        let app = openStack()
        // the ribbons: the numbers left of the STACK cells, the numbers left of the RIFF grid, the four rails under it (held = column << 16 | riff rank << 8 | stack rank)
        pressAndLeave(app, cell(app, 1).coordinate(withNormalizedOffset: CGVector(dx: -0.4, dy: 0.5)), "the STACK ribbon", holds: "ribbon:1")
        app.buttons["Riff"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6)
        pressAndLeave(app, centre(need(el(app, "label == 'Rank 8'"), "the riff grid's rank 8")), "the RIFF rank ribbon", holds: "ribbon:800")
        pressAndLeave(app, el(app, "label == 'Rank 1'").coordinate(withNormalizedOffset: CGVector(dx: 2, dy: 2)), "the RIFF column ribbon", holds: "ribbon:20000")
        let sw = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        need(sw.waitForExistence(timeout: 3) ? sw.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch, "the DRUM mode switch").tap(); Thread.sleep(forTimeInterval: 1.2)
        for (label, field) in [("Kit 1 up", "Kit 1"), ("Kit 1", "Kit 1"), ("Note up", "Drum note"), ("Drum note", "Drum note")] {
            pressAndLeave(app, centre(need(el(app, "label == '\(label)'"), label)), "the KIT card's \(label)", holds: "kit:")
            let note = value(el(app, "label == '\(field)'")); Thread.sleep(forTimeInterval: 0.8)
            XCTAssertEqual(value(el(app, "label == '\(field)'")), note, "\(label): the note stays where it was left")
        }
        shot("kit-card-after-the-app-was-left")
        need(el(app, "label == 'Fill' OR label BEGINSWITH 'Fill, all' OR label BEGINSWITH 'Fill, lane'"), "the strip's FILL tab").tap(); Thread.sleep(forTimeInterval: 1)
        need(el(app, "label == 'Fill pool'"), "FILL's POOL button").tap(); Thread.sleep(forTimeInterval: 1); shot("fill-pool")
        for label in ["Fill drum 1 up", "Fill drum 1 note"] {
            pressAndLeave(app, centre(need(el(app, "label == '\(label)'"), label)), label, holds: "kit:")
            let note = value(el(app, "label == 'Fill drum 1 note'")); Thread.sleep(forTimeInterval: 0.8)
            XCTAssertEqual(value(el(app, "label == 'Fill drum 1 note'")), note, "\(label): the note stays where it was left")
        }
        app.buttons["Stop"].firstMatch.tap()
    }
}
