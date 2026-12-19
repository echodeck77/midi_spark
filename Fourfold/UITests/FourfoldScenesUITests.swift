//  FourfoldScenesUITests.swift — SCENES capture tab (ferry 2026-12-17): the real app, from a finger on a slot to the document and back. The rules are in the macOS tests; this proves the wiring.

import XCTest

final class FourfoldScenesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false; XCUIDevice.shared.orientation = .landscapeLeft }

    private func slot(_ app: XCUIApplication, _ n: Int) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "scenes.slot.\(n)").firstMatch }
    private func wait(_ app: XCUIApplication, _ n: Int, _ want: String, _ what: String, timeout: TimeInterval = 4, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while value(slot(app, n)) != want && Date() < end { Thread.sleep(forTimeInterval: 0.05) }
        XCTAssertEqual(value(slot(app, n)), want, what, file: file, line: line)
    }
    private func open() -> XCUIApplication {
        let app = XCUIApplication.fresh()
        need(app.descendants(matching: .any).matching(identifier: "emitterTab.scenes").firstMatch, "the SCENES tab").tap()
        need(slot(app, 1), "slot 1")
        return app
    }
    private func shot(_ app: XCUIApplication, _ name: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func riff(_ app: XCUIApplication, _ lane: Int) -> XCUIElement { app.el("Play riff, lane \(lane)") }

    func testCaptureEditReloadAndUndoWhileStopped() {
        let app = open()
        XCTAssertEqual(value(slot(app, 1)), "empty")
        slot(app, 1).tap(); XCTAssertEqual(value(slot(app, 1)), "empty", "a tap on an empty slot does nothing")
        slot(app, 1).press(forDuration: 0.9); wait(app, 1, "playing", "a hold captures")
        riff(app, 1).tap(); wait(app, 1, "playing, edited", "an edit shows")
        slot(app, 3).press(forDuration: 0.9); wait(app, 3, "playing", "the edited state into slot 3"); XCTAssertEqual(value(slot(app, 1)), "stored")
        XCTAssertEqual(value(riff(app, 1)), "off")
        shot(app, "scenes-stopped")
        slot(app, 1).tap(); wait(app, 1, "playing", "stopped: the load is at once"); XCTAssertEqual(value(riff(app, 1)), "on", "…and the page shows it")
        app.buttons["Undo"].tap(); wait(app, 3, "playing", "one undo step takes the load back"); XCTAssertEqual(value(riff(app, 1)), "off")
        app.buttons["Undo"].tap(); wait(app, 3, "empty", "the next takes the capture back"); wait(app, 1, "playing, edited", "…and its active scene")
        app.buttons["Redo"].tap(); wait(app, 3, "playing", "redo brings the capture back")
        Thread.sleep(forTimeInterval: 0.7)
        app.buttons["Undo"].tap(); app.buttons["Undo"].tap(); wait(app, 1, "playing", "the history survived the resync: the edit itself is undone")
    }
    func testAQueuedSceneLandsAndRevertTakesAnEditBack() {
        let app = open()
        slot(app, 1).press(forDuration: 0.9); wait(app, 1, "playing", "captured")
        riff(app, 1).tap(); slot(app, 2).press(forDuration: 0.9); wait(app, 2, "playing", "captured")
        app.buttons["Play"].tap(); need(app.buttons["Stop"], "playing")
        slot(app, 1).tap()
        wait(app, 1, "playing", "BAR: on the next bar line", timeout: 5); XCTAssertEqual(value(riff(app, 1)), "on")
        let revert = app.descendants(matching: .any).matching(identifier: "scenes.revert").firstMatch
        XCTAssertEqual(value(revert), "off"); revert.tap(); XCTAssertEqual(value(revert), "every bar")
        riff(app, 1).tap()
        wait(app, 1, "playing", "REVERT puts the edit back", timeout: 6)
        let end = Date().addingTimeInterval(5); while value(riff(app, 1)) != "on" && Date() < end { Thread.sleep(forTimeInterval: 0.05) }
        XCTAssertEqual(value(riff(app, 1)), "on")
        shot(app, "scenes-playing")
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(value(slot(app, 2)), "playing", "the reverted edit is not a step any more: undo goes to the load")
        for want in ["every 2 bars", "every 4 bars", "every 8 bars", "off"] { revert.tap(); XCTAssertEqual(value(revert), want) }
    }
    /// Amendment 1: a chord is a scene field — it shows as an edit, comes back with a load and with REVERT, and undo does not bring the reverted one back.
    func testAChordEditComesBackWithItsScene() {
        let app = open()
        slot(app, 1).press(forDuration: 0.9); wait(app, 1, "playing", "captured")
        app.buttons["Harmony"].tap()
        let cell = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Column 2, V")).element(boundBy: 0)
        need(cell, "a chord cell"); let was = value(cell)
        cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        wait(app, 1, "playing, edited", "a chord edit shows"); XCTAssertNotEqual(value(cell), was); shot(app, "scenes-chord-edited")
        slot(app, 1).tap(); wait(app, 1, "playing", "the load takes it back"); XCTAssertEqual(value(cell), was, "…and the grid shows it")
        app.descendants(matching: .any).matching(identifier: "scenes.revert").firstMatch.tap()
        app.buttons["Play"].tap(); need(app.buttons["Stop"], "playing")
        cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let end = Date().addingTimeInterval(6); Thread.sleep(forTimeInterval: 0.3)
        while (value(cell) != was || value(slot(app, 1)) != "playing") && Date() < end { Thread.sleep(forTimeInterval: 0.05) }
        XCTAssertEqual(value(cell), was, "REVERT takes the chord back"); XCTAssertEqual(value(slot(app, 1)), "playing")
    }
    private func post(_ what: String) { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.\(what)" as CFString), nil, nil, true) }
    private func probe(_ app: XCUIApplication, _ want: [String], _ what: String, timeout: TimeInterval = 4, file: StaticString = #filePath, line: UInt = #line) {
        let e = app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch, end = Date().addingTimeInterval(timeout)
        func missing() -> [String] { let v = " " + value(e) + " "; return want.filter { !v.contains(" \($0) ") } }
        while !missing().isEmpty && Date() < end { Thread.sleep(forTimeInterval: 0.1) }
        XCTAssertEqual(missing(), [], "\(what): \(value(e))", file: file, line: line)
    }
    /// Two scenes: slot 1 with lane 1's riff on, slot 2 (active) with it off. Playing.
    private func openWithTwoScenes() -> XCUIApplication {
        let app = XCUIApplication.fresh(["--undo-probe"])
        need(app.descendants(matching: .any).matching(identifier: "emitterTab.scenes").firstMatch, "the SCENES tab").tap()
        slot(app, 1).press(forDuration: 0.9); wait(app, 1, "playing", "captured")
        riff(app, 1).tap(); slot(app, 2).press(forDuration: 0.9); wait(app, 2, "playing", "captured")
        app.buttons["Play"].tap(); need(app.buttons["Stop"], "playing")
        return app
    }
    /// Host automation while a scene waits for its line: the scene still lands, the page knows it, and edits made after it reach the sound (the review's defect 1: they did not, until another landing).
    func testHostAutomationWhileASceneIsQueuedLosesNothing() {
        let app = openWithTwoScenes()
        for (slotNo, want) in [(1, "on"), (2, "off"), (1, "on")] {
            slot(app, slotNo).tap()
            for _ in 0..<14 { post("hostWriteParam"); Thread.sleep(forTimeInterval: 0.2) }                 // past the next bar line
            let end = Date().addingTimeInterval(4); while value(riff(app, 1)) != want && Date() < end { Thread.sleep(forTimeInterval: 0.1) }
            XCTAssertEqual(value(riff(app, 1)), want, "scene \(slotNo) landed")
            probe(app, ["owed=0", "agree=1", "box=1", "stage=1"], "the sound follows the page again after scene \(slotNo)")
        }
        riff(app, 2).tap(); probe(app, ["owed=0", "agree=1", "box=1", "stage=1"], "an edit after it is heard")
    }
    /// A scene lands while the window is closed and its timers are stopped: opened again, the page has it, and one undo takes all of it back.
    func testASceneThatLandsWithTheWindowClosedIsOneWholeUndoStep() {
        let app = openWithTwoScenes()
        slot(app, 1).tap(); post("hostStopPage"); XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 5)
        app.activate(); Thread.sleep(forTimeInterval: 1); post("hostRunPage")
        wait(app, 1, "playing", "it landed meanwhile"); XCTAssertEqual(value(riff(app, 1)), "on")
        probe(app, ["owed=0", "agree=1", "box=1"], "…and is written down")
        app.buttons["Undo"].tap()
        wait(app, 2, "playing", "undo: the scene before it"); XCTAssertEqual(value(riff(app, 1)), "off", "…with its lanes"); probe(app, ["owed=0", "agree=1", "box=1"], "after the undo")
    }
    /// SEQ ferry 1 §4.1 (tests 2–3): REVERT is the audio unit's. With the page's timers stopped, an edit the host makes is taken back on the line; the page has it when it runs again, and undo finds nothing of it.
    func testRevertLandsWithThePageStopped() {
        let app = openWithTwoScenes()
        let revert = app.descendants(matching: .any).matching(identifier: "scenes.revert").firstMatch
        revert.tap(); XCTAssertEqual(value(revert), "every bar")
        post("hostStopPage"); Thread.sleep(forTimeInterval: 0.4)
        post("hostWriteParam")                                                       // the key root: a scene field, edited behind the stopped page
        Thread.sleep(forTimeInterval: 4.5)                                           // two bar lines pass
        post("hostRunPage")
        wait(app, 2, "playing", "the revert landed without the page (it would say edited)"); probe(app, ["owed=0", "agree=1", "box=1"], "…and the page, the document and the sound agree")
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.4)
        XCTAssertEqual(value(slot(app, 2)), "empty", "undo takes the capture before it back: the reverted edit is no step")
    }
    /// SEQ ferry 1 §5 (and test 17's undo half): SEQ TEST in the cog builds a sequence from the filled slots and turns it on; the boxes then load their scenes in turn, an edit is taken away by the next box, and undo does not bring it back.
    func testSeqTestPlaysTheScenesInTurn() {
        let app = openWithTwoScenes()
        need(app.buttons["Settings"].firstMatch, "the settings button").tap()
        func block(_ label: String) -> XCUIElement {
            let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
            for i in 0..<all.count where all.element(boundBy: i).isHittable { return all.element(boundBy: i) }
            return all.firstMatch
        }
        block("Touch marks").swipeUp()                                                   // the dev blocks run past the foot of the sheet: it scrolls
        let build = need(block("Build test sequence"), "the SEQ TEST block")
        shot(app, "seq-settings")
        XCTAssertTrue(build.isHittable, "the SEQ TEST block is on screen: \(build.frame)")
        build.tap()
        app.buttons["Settings"].firstMatch.tap()
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        XCTAssertEqual(value(need(el(app, "seq.run"), "the run button")), "on", "SEQ TEST turns the sequence on")
        need(app.descendants(matching: .any).matching(identifier: "emitterTab.scenes").firstMatch, "the SCENES tab").tap()
        wait(app, 1, "playing", "box 1 on the next bar line", timeout: 4)
        wait(app, 2, "playing", "box 2 four bars later", timeout: 10)
        func undoSteps() -> String { value(app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch).split(separator: " ").first { $0.hasPrefix("undo=") }.map(String.init) ?? "?" }
        let lane2 = value(riff(app, 2)), steps = undoSteps()
        riff(app, 2).tap()
        XCTAssertNotEqual(value(riff(app, 2)), lane2, "the edit shows")
        wait(app, 1, "playing", "box 1 again: the sequence goes round", timeout: 10)
        probe(app, ["owed=0", "agree=1", "box=1", steps], "the page, the document and the sound agree, and the edit a box start took away is no undo step")
        XCTAssertEqual(value(riff(app, 2)), lane2, "the box start took the edit away")
    }
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    /// Cog → scroll → SEQ TEST → BUILD → close: one box per filled slot, SEQ on.
    private func buildTestSequence(_ app: XCUIApplication) {
        need(app.buttons["Settings"].firstMatch, "the settings button").tap()
        func block(_ label: String) -> XCUIElement {
            let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
            for i in 0..<all.count where all.element(boundBy: i).isHittable { return all.element(boundBy: i) }
            return all.firstMatch
        }
        block("Touch marks").swipeUp()
        need(block("Build test sequence"), "the SEQ TEST block").tap()
        app.buttons["Settings"].firstMatch.tap()
    }
    /// SEQ ferry 2 §1, §2.3–§2.6: the SEQ tab shows the boxes; bars, next and clear each change the selected box in one undo step; the run button is the switch.
    func testTheSeqTabShowsAndEditsTheBoxes() {
        let app = openWithTwoScenes()
        buildTestSequence(app)
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let box1 = need(el(app, "seq.box.1"), "box 1"), run = need(el(app, "seq.run"), "the run button")
        XCTAssertEqual(value(run), "on")
        XCTAssertTrue(value(box1).hasPrefix("scene 1, 4 bars, then step 2"), value(box1)); XCTAssertEqual(value(el(app, "seq.box.3")), "empty")
        run.tap(); XCTAssertEqual(value(run), "off")
        box1.tap(); XCTAssertTrue(value(box1).contains("selected"), value(box1))
        shot(app, "seq-tab")
        el(app, "seq.bars").tap(); XCTAssertTrue(value(box1).hasPrefix("scene 1, 8 bars"), value(box1))
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.3); XCTAssertTrue(value(box1).hasPrefix("scene 1, 4 bars"), "BARS is one undo step: \(value(box1))")
        el(app, "seq.bars").tap(); XCTAssertTrue(value(box1).hasPrefix("scene 1, 8 bars"), value(box1))
        el(app, "seq.next").tap(); box1.tap(); XCTAssertTrue(value(box1).contains("then hold"), value(box1))
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.3); XCTAssertTrue(value(box1).contains("8 bars, then step 2"), "undo takes back one edit: \(value(box1))")
        el(app, "seq.clear").tap(); XCTAssertTrue(value(box1).hasPrefix("empty"), value(box1))
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.3); XCTAssertTrue(value(box1).hasPrefix("scene 1, 8 bars"), value(box1))
        probe(app, ["agree=1", "box=1"], "the page and the document agree")
    }
    /// SEQ ferry 2 §2.2: a second tap on the selected box while SEQ runs waits for the next bar line, then that box plays.
    func testAJumpWaitsForTheBarLine() {
        let app = openWithTwoScenes()
        buildTestSequence(app)
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let box1 = need(el(app, "seq.box.1"), "box 1"), box2 = need(el(app, "seq.box.2"), "box 2")
        func until(_ e: XCUIElement, _ want: String, _ timeout: TimeInterval, _ what: String, not: String? = nil) {
            let end = Date().addingTimeInterval(timeout)
            while Date() < end, !(value(e).contains(want) && (not.map { !value(e).contains($0) } ?? true)) { Thread.sleep(forTimeInterval: 0.05) }
            XCTAssertTrue(value(e).contains(want) && (not.map { !value(e).contains($0) } ?? true), "\(what): \(value(e))")
        }
        until(box2, "playing", 20, "box 2 plays")
        until(box1, "playing", 12, "box 1 has just begun: its own change to box 2 is four bars (8 s) off")
        box2.tap(); box2.tap()
        until(box2, "jump waiting", 1.5, "the jump waits")
        XCTAssertTrue(value(box1).contains("playing"), "box 1 plays on until the line: \(value(box1))")
        until(box2, "playing", 3.5, "box 2 plays from the next bar line", not: "jump waiting")
        XCTAssertFalse(value(box1).contains("playing"), value(box1))
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// SEQ ferry 2 §3 (tests 6 and 8, with the page; playing, BAR, SEQ off, ONE preview — the other cases are in `run.sh --seq`): a preview loads the scene and leaving puts everything back with no undo step; a second tap sets the box's scene in one undo step.
    func testThePickerPreviewsAndSets() {
        let app = openWithTwoScenes()
        buildTestSequence(app)
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let run = need(el(app, "seq.run"), "the run button"); run.tap(); XCTAssertEqual(value(run), "off")
        Thread.sleep(forTimeInterval: 0.5)
        func undoSteps() -> String { value(el(app, "undoProbe")).split(separator: " ").first { $0.hasPrefix("undo=") }.map(String.init) ?? "?" }
        func until(_ what: String, _ timeout: TimeInterval = 4, _ ok: () -> Bool) { let end = Date().addingTimeInterval(timeout); while Date() < end, !ok() { Thread.sleep(forTimeInterval: 0.05) }; XCTAssertTrue(ok(), what) }
        let lane1 = value(riff(app, 1)), steps = undoSteps(), box3 = need(el(app, "seq.box.3"), "box 3"), scene = need(el(app, "seq.scene"), "the scene button")
        XCTAssertEqual(value(box3), "empty")
        box3.tap(); scene.tap()
        let playing = value(need(slot(app, 1), "the picker shows the scene slots")).contains("playing") ? 1 : 2, other = 3 - playing
        slot(app, other).tap()
        until("the preview loads: \(value(slot(app, other)))") { value(slot(app, other)).contains("playing") && value(slot(app, other)).contains("previewing") }
        XCTAssertNotEqual(value(riff(app, 1)), lane1, "the lanes show the previewed scene")
        shot(app, "seq-picker")
        scene.tap()                                                                        // §3.4: leave without changing the box
        until("leaving puts the scene back: \(value(riff(app, 1)))") { value(riff(app, 1)) == lane1 && el(app, "seq.box.3").exists }
        XCTAssertEqual(value(box3).hasPrefix("empty"), true, value(box3))
        probe(app, ["owed=0", "agree=1", "box=1", steps], "nothing of the preview is left, and no undo step")
        scene.tap(); slot(app, other).tap(); slot(app, other).tap()                         // §3.3: the second tap sets
        until("the box has its scene: \(value(box3))") { value(box3).hasPrefix("scene \(other), 4 bars") }
        until("…and the old scene is back: \(value(riff(app, 1)))") { value(riff(app, 1)) == lane1 }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        XCTAssertNotEqual(undoSteps(), steps, "setting a scene is an undo step")
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.4)
        XCTAssertTrue(value(box3).hasPrefix("empty"), "undo takes the box back: \(value(box3))"); XCTAssertEqual(value(riff(app, 1)), lane1, "…and never brings the preview back")
        XCTAssertEqual(undoSteps(), steps)
    }
    func testPortraitShot() { XCUIDevice.shared.orientation = .portrait; let app = open(); slot(app, 1).press(forDuration: 0.9); slot(app, 6).press(forDuration: 0.9); riff(app, 1).tap(); wait(app, 6, "playing, edited", "edited"); shot(app, "scenes-portrait") }
}
