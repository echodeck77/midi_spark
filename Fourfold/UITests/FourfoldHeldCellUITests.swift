//  FourfoldHeldCellUITests.swift — Paul 2026-12-23: "I sometimes see at least two cells lit but only one is sounding. I add a third cell and it starts cycling as normal."
//  A STACK cell under a finger is heard alone (NOTES AUDITION), and so is what the ribbons, the KIT card's selectors and FILL's drums hold. When the SYSTEM takes the finger away no lift is ever reported, and the page has to let go all the same.
//  Each press here is taken away the real way: another app comes forward in the middle of it. The probe says what the engine holds: `held` now ("0" = nothing), `left` = at the moment the app was left, so a test cannot pass on a press that held nothing.

import XCTest

final class FourfoldHeldCellUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func el(_ app: XCUIApplication, _ format: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch }
    private func kitTab(_ app: XCUIApplication) -> XCUIElement { el(app, "label BEGINSWITH 'Kit, all' OR label BEGINSWITH 'Kit, lanes'") }      // (not "Kit, lane 1": a card's button, for a lane that uses another's kit)
    private func centre(_ e: XCUIElement) -> XCUICoordinate { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) }
    /// With the test's own launch arguments. A simulator that was slow to come back from Settings has started the app without them: no probe to hear the events, the saved session on the page, and every check after it failing for the wrong reason.
    private func launched() -> XCUIApplication {
        let app = XCUIApplication.fresh(["--undo-probe"]); need(app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch, "the probe"); return app
    }
    private func probe(_ app: XCUIApplication, _ key: String) -> String {
        UndoProbeReading(value(app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch)).kv[key] ?? "no \(key)"
    }
    /// Settings has come forward (`app.state` can still say "in front" seconds later on iPadOS 17).
    private func assertLeft(_ what: String) { XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.Preferences").wait(for: .runningForeground, timeout: 10), "\(what): the app was left") }
    /// A two-second press during which the app is left; back in the app, nothing may be held.
    private func pressAndLeave(_ app: XCUIApplication, _ at: XCUICoordinate, _ what: String, holds: String) {
        XCTAssertEqual(probe(app, "held"), "0", "\(what): nothing held yet")
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.leaveApp" as CFString), nil, nil, true)
        at.press(forDuration: 2)
        assertLeft(what)
        app.activate(); Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(probe(app, "left").hasPrefix(holds), "\(what): held \(probe(app, "left")) when the finger was taken away")
        XCTAssertEqual(probe(app, "held"), "0", "\(what): let go")
    }
    private func cell(_ app: XCUIApplication, _ rank: Int) -> XCUIElement { el(app, "label BEGINSWITH 'Lane 1, rank \(rank),'") }
    private func lit(_ app: XCUIApplication) -> [Int] { (1...8).filter { value(cell(app, $0)).hasPrefix("on") } }
    /// Playing, with lane 1's ranks 1 and 3 lit.
    private func openStack() -> XCUIApplication {
        let app = launched()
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

    private func post(_ what: String) { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.\(what)" as CFString), nil, nil, true) }
    private func openKit() -> XCUIApplication {
        let app = launched(), sw = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        need(sw.waitForExistence(timeout: 3) ? sw.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch, "the DRUM mode switch").tap(); Thread.sleep(forTimeInterval: 1.2)
        need(el(app, "label == 'Kit 4 up'"), "the KIT card"); return app
    }
    /// Review 2026-12-24: a tab change, a mode change, an undo and another session all end what is held through one reset. The KIT card's ‹ and › went on stepping after it, to the end of the set. (Kit 4: on iPadOS 17.5 a touch dead
    /// centre on some of the others is not heard, see Docs/pending-tasks.md.)
    func testAKitStepperStopsWhenItsHoldIsReset() {
        let app = openKit(), up = centre(el(app, "label == 'Kit 4 up'"))
        func note() -> Int { Int(value(el(app, "label == 'Kit 4'")).prefix { $0.isNumber }) ?? -1 }
        let first = note(); XCTAssertGreaterThan(first, 0)
        up.press(forDuration: 2.5); Thread.sleep(forTimeInterval: 0.6); let held = note()
        app.buttons["Undo"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(note(), first, "one press, one step back")
        post("hostMuteAtEdit"); up.press(forDuration: 2.5); Thread.sleep(forTimeInterval: 0.6); let cut = note()      // the host writes 0.7 s in, which the page takes for another session
        XCTAssertGreaterThan(cut, first); XCTAssertLessThan(cut, held - 5, "it stopped at the reset, not at the lift")
        up.tap(); Thread.sleep(forTimeInterval: 0.6); XCTAssertGreaterThan(note(), cut, "and it is not deaf afterwards")
    }
    /// Settings has to be started: it comes slowly, and SwiftUI tells the drag of one more move as the app goes (`EuclideousFront`). With Settings still open from the test before, it mostly doesn't.
    private func closeSettings() { XCUIApplication(bundleIdentifier: "com.apple.Preferences").terminate(); Thread.sleep(forTimeInterval: 0.5) }
    /// The KIT card's boxes and its pattern: a drag that the system takes away is over, so the next one starts from the value it left. It used to go on from where the lost one had begun.
    func testAKitDragThatIsTakenAwayIsOver() {
        closeSettings()
        let app = openKit(); need(kitTab(app), "the strip's KIT tab").tap(); Thread.sleep(forTimeInterval: 1)
        let box = need(el(app, "label == 'Delay'"), "DELAY"), row = need(el(app, "label == 'Second drum pattern'"), "the pattern")
        func drag(_ from: XCUICoordinate, up: CGFloat, hold: Double) { from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -up)), withVelocity: .fast, thenHoldForDuration: hold) }
        func steps(_ e: XCUIElement) -> Int { Int(value(e).prefix { $0.isNumber }) ?? 0 }
        let was = steps(box)
        post("leaveAtEdit"); drag(centre(box), up: 56, hold: 2); assertLeft("with the finger down")
        app.activate(); Thread.sleep(forTimeInterval: 1.5); let left = steps(box); XCTAssertEqual(left, was + 3, "three steps up")
        drag(centre(box), up: 24, hold: 0.1); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(steps(box), left + 1, "one more from there")
        let pattern = value(row); centre(row).tap(); Thread.sleep(forTimeInterval: 0.6); XCTAssertNotEqual(value(row), pattern, "a tap on the pattern is still a tap")
    }

    /// The card's values that are dragged, one of each kind: when another app takes the finger away, each keeps what the same drag gives with a lift, in one undo step, and the next drag goes on from there. They used to jump far down (Paul 2026-12-26).
    func testAKitDragThatIsTakenAwayKeepsItsValue() {
        let app = openKit()
        func keeps(_ label: String, on card: String? = nil) {
            func show() { if let card { need(el(app, "label == '\(card)'"), card).tap() }; Thread.sleep(forTimeInterval: 0.6) }
            func undoTwice() { for _ in 1...2 { app.buttons["Undo"].firstMatch.tap() }; show() }      // (an undo puts the card back on its notes)
            show(); let e = need(el(app, "label == '\(label)'"), label), from = centre(e), was = value(e)
            func drag(_ up: CGFloat, hold: Double) { from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -up)), withVelocity: .fast, thenHoldForDuration: hold) }
            drag(56, hold: 0.1); Thread.sleep(forTimeInterval: 0.6); let lifted = value(e); XCTAssertNotEqual(lifted, was, "\(label): dragged")
            drag(56, hold: 0.1); Thread.sleep(forTimeInterval: 0.6); let twice = value(e); XCTAssertNotEqual(twice, lifted, "\(label): …and again")
            undoTwice(); XCTAssertEqual(value(e), was, "\(label): two steps back")
            closeSettings(); post("leaveAtEdit"); drag(56, hold: 2); assertLeft("\(label) under the finger")
            app.activate(); Thread.sleep(forTimeInterval: 1.5); XCTAssertEqual(value(e), lifted, "\(label): the finger was taken away")
            drag(56, hold: 0.1); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(value(e), twice, "\(label): the next drag goes on from there")
            undoTwice(); XCTAssertEqual(value(e), was, "\(label): one step each")
        }
        keeps("Drum note"); keeps("Kit 2"); keeps("Kit drum 2 velocity trim", on: "Kit velocities")
        let trim = el(app, "label == 'Kit drum 2 velocity trim'"), at = centre(trim), none = value(trim)
        at.press(forDuration: 0.1, thenDragTo: at.withOffset(CGVector(dx: 0, dy: -56)), withVelocity: .fast, thenHoldForDuration: 0.1); Thread.sleep(forTimeInterval: 0.6); XCTAssertNotEqual(value(trim), none)
        at.doubleTap(); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(value(trim), none, "a double tap still puts a trim back to 0")
        need(kitTab(app), "the strip's KIT tab").tap(); Thread.sleep(forTimeInterval: 1); keeps("Delay"); shot("kit-drags-kept")
    }

    /// The same in the real plug-in, in a host's window: `DRAG=1 PRODUCT=Fourfold … mini-host.sh`. The page there has no word yet that the host is going when the move comes that isn't one, and the drag is still the same drag.
    func testAKitDragInAHostKeepsItsValue() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["FOURFOLD_HOST_STAGE"] == nil, "mini-host.sh runs this, on its host")
        closeSettings(); let host = XCUIApplication(bundleIdentifier: "com.example.MiniHost"); host.launchArguments = ["--drag"]; host.launchEnvironment = ["HOST_PRODUCT": "Fourfold"]; host.launch()
        need(kitTab(host), "the strip's KIT tab", timeout: 30).tap(); Thread.sleep(forTimeInterval: 1)
        let line = need(host.staticTexts["stage.line"], "what the plug-in's document holds")      // "delay 0 hits 4"
        func says(_ what: String) -> Int { Thread.sleep(forTimeInterval: 1); let w = line.label.split(separator: " ").map(String.init); return w.firstIndex(of: what).flatMap { Int(w[$0 + 1]) } ?? -1 }
        func keeps(_ what: String, _ from: XCUICoordinate, _ first: (up: CGFloat, by: Int), then next: (up: CGFloat, by: Int)) {
            func drag(_ up: CGFloat, hold: Double) { from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -up)), withVelocity: .fast, thenHoldForDuration: hold) }
            let was = says(what); XCTAssertGreaterThanOrEqual(was, 0); closeSettings()
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.example.MiniHost.leaveAtEdit" as CFString), nil, nil, true)
            drag(first.up, hold: 3); assertLeft("the host, with the finger down"); host.activate(); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(says(what), was + first.by, "\(what): the finger was taken away")
            drag(next.up, hold: 0.1); XCTAssertEqual(says(what), was + first.by + next.by, "\(what): the next drag goes on from there")
        }
        XCTAssertEqual(says("delay"), 0); keeps("delay", centre(need(el(host, "label == 'Delay'"), "DELAY")), (56, 3), then: (24, 1))
        need(el(host, "label == 'Euclid' OR label BEGINSWITH 'Euclid, '"), "the strip's EUCLID tab").tap(); Thread.sleep(forTimeInterval: 1)      // one of the lanes' own, which every session has
        keeps("hits", centre(need(el(host, "label BEGINSWITH 'Hits, '"), "HITS")), (36, 3), then: (14, 1))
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
