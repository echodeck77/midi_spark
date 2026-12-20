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
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private func until(_ what: String, _ timeout: TimeInterval = 4, file: StaticString = #filePath, line: UInt = #line, _ ok: () -> Bool) {
        let end = Date().addingTimeInterval(timeout); while Date() < end, !ok() { Thread.sleep(forTimeInterval: 0.05) }; XCTAssertTrue(ok(), what, file: file, line: line)
    }
    private func undoSteps(_ app: XCUIApplication) -> String { value(el(app, "undoProbe")).split(separator: " ").first { $0.hasPrefix("undo=") }.map(String.init) ?? "?" }
    /// The SEQ tab → BUILD: one row per filled slot, SEQ on (SEQ v2 §4.7; the cog's SEQ TEST is gone).
    private func buildSequence(_ app: XCUIApplication) {
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        need(el(app, "seq.build"), "BUILD").tap()
    }
    /// SEQ v2 §4.7 (test 20; ferry 1's test 17 undo half): with no sequence the SEQ tab offers BUILD and REC. BUILD makes one row per filled slot and turns the sequence on; the rows then load their
    /// scenes in turn, an edit is taken away by the next row, and undo does not bring it back.
    func testBuildPlaysTheScenesInTurn() {
        let app = openWithTwoScenes()
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let build = need(el(app, "seq.build"), "BUILD"); need(el(app, "seq.rec"), "REC on the empty tab")
        XCTAssertEqual(value(need(el(app, "seq.run"), "the run button")), "off"); XCTAssertEqual(value(el(app, "seq.pad.1")), "empty")
        shot(app, "seq-empty")
        build.tap()
        XCTAssertEqual(value(el(app, "seq.run")), "on", "BUILD turns the sequence on")
        until("the tab shows what plays") { !el(app, "seq.build").exists && el(app, "seq.now").exists }
        need(app.descendants(matching: .any).matching(identifier: "emitterTab.scenes").firstMatch, "the SCENES tab").tap()
        wait(app, 1, "playing", "row 1 on the next bar line", timeout: 4)
        wait(app, 2, "playing", "row 2 four bars later", timeout: 10)
        let lane2 = value(riff(app, 2)), steps = undoSteps(app)
        riff(app, 2).tap()
        XCTAssertNotEqual(value(riff(app, 2)), lane2, "the edit shows")
        wait(app, 1, "playing", "row 1 again: the sequence goes round", timeout: 10)
        probe(app, ["owed=0", "agree=1", "box=1", steps], "the page, the document and the sound agree, and the edit a row start took away is no undo step")
        XCTAssertEqual(value(riff(app, 2)), lane2, "the row start took the edit away")
    }
    /// SEQ v2 §4 (tests 18–20 with the page): the now and next tiles, the pads, HOLD, BAR | END, the run button — and undoing BUILD, which also puts the switch back.
    func testThePlayingTab() {
        let app = openWithTwoScenes()
        let before = undoSteps(app)
        buildSequence(app)
        let run = need(el(app, "seq.run"), "the run button"), now = need(el(app, "seq.now"), "the now tile"), next = need(el(app, "seq.next"), "the next tile")
        until("row 1 plays: \(now.label)", 6) { now.label == "Playing row 1" }
        // HOLD goes on first: row 1 then stays the playing row however long this test's own queries take (each is about a second; the row is four bars)
        let hold = need(el(app, "seq.hold"), "HOLD"); hold.tap(); XCTAssertEqual(value(hold), "on")
        until("under HOLD the next tile is the playing row: \(next.label)") { next.label == "Next row 1" }
        XCTAssertEqual(now.label, "Playing row 1"); XCTAssertTrue(value(now).hasPrefix("scene 1, "), value(now)); XCTAssertTrue(value(now).hasSuffix(" left"), value(now))
        XCTAssertEqual(value(el(app, "seq.pad.1")), "playing"); XCTAssertEqual(value(el(app, "seq.pad.2")), ""); XCTAssertEqual(value(el(app, "seq.pad.3")), "empty")
        XCTAssertEqual(need(el(app, "seq.lane.2"), "the now tile's lane quarters read on their own").label, "Lane 2"); XCTAssertEqual(value(el(app, "seq.lane.2")), "sounding")
        shot(app, "seq-playing")
        hold.tap(); XCTAssertEqual(value(hold), "off")
        until("…released: the walk's next again, or the row has already gone on to it: \(next.label) / \(now.label)", 10) { next.label == "Next row 2" || now.label == "Playing row 2" }
        let end = need(app.el("Jump on end of row"), "BAR | END's END"), steps = undoSteps(app)
        end.tap(); until("END is selected") { app.el("Jump on end of row").isSelected }
        XCTAssertEqual(undoSteps(app), steps, "BAR | END is not an undo step")
        app.el("Jump on next bar").tap(); until("BAR again") { app.el("Jump on next bar").isSelected }
        run.tap(); XCTAssertEqual(value(run), "off")
        until("SEQ off: the first row, with no count running: \(now.label)") { now.label == "First row 1" }
        XCTAssertEqual(value(el(app, "seq.pad.1")), "", "no pad is in the selected look")
        XCTAssertEqual(undoSteps(app), steps, "the run button is not an undo step")
        // BUILD was one undo step, and the first load after it another (v2 §1.6): two undos give the empty tab back, the switch off
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.3); app.buttons["Undo"].tap()
        until("undo: no sequence — BUILD and REC again") { el(app, "seq.build").exists && el(app, "seq.rec").exists }
        XCTAssertEqual(value(run), "off"); XCTAssertEqual(undoSteps(app), before)
        probe(app, ["agree=1", "box=1"], "the page and the document agree")
    }
    /// SEQ v2 §1.4, §4.5 (test 19 with the page): a pad's jump waits for the next bar line, then that row plays; a second tap cancels.
    func testAPadJumpWaitsForTheBarLine() {
        let app = openWithTwoScenes()
        buildSequence(app)
        let pad1 = need(el(app, "seq.pad.1"), "pad 1"), pad2 = need(el(app, "seq.pad.2"), "pad 2")
        until("row 2 plays", 20) { value(pad2) == "playing" }
        until("row 1 has just begun: its own change to row 2 is four bars (8 s) off", 12) { value(pad1) == "playing" }
        pad2.tap()
        until("the jump waits: \(value(pad2))", 1.5) { value(pad2) == "waiting" }
        XCTAssertEqual(el(app, "seq.next").label, "Next row 2"); XCTAssertEqual(value(el(app, "seq.next")), "waiting")
        XCTAssertTrue(value(pad1).hasPrefix("playing"), "row 1 plays on until the line: \(value(pad1))")
        until("row 2 plays from the next bar line: \(value(pad2))", 3.5) { value(pad2) == "playing" }
        XCTAssertEqual(value(pad1), "")
        pad1.tap(); until("another jump waits") { value(pad1) == "waiting" }
        pad1.tap(); until("a second tap cancels it: \(value(pad1))", 1.5) { value(pad1) == "" }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// SEQ v2 §1.8, §3.1 (tests 13 and 17 with the page): REC on the SCENES tab arms a take with no editor open; the scene playing is row 1 and each tapped scene a row; REC again writes the take, turns the
    /// sequence on and plays it back; one undo restores the empty sequence.
    func testATakeFromTheScenesTab() {
        let app = openWithTwoScenes()                                                      // playing; scene 2 is active, as captured
        let rec = need(el(app, "scenes.rec"), "REC on the SCENES tab")
        XCTAssertEqual(value(rec), "off")
        rec.tap(); XCTAssertEqual(value(rec), "on")
        need(el(app, "seq.editor.back"), "arming REC shows the editor at once (Paul 20 Dec 2026)"); XCTAssertEqual(value(el(app, "seq.editor.chip")), "none", "…with no row selected")
        XCTAssertTrue(rec.exists && slot(app, 1).exists, "…and SCENES stays beside it, REC still on it")
        let armedSteps = undoSteps(app)
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(undoSteps(app), armedSteps, "undo waits while REC is armed"); XCTAssertEqual(value(slot(app, 2)), "playing", "…and nothing was undone")
        Thread.sleep(forTimeInterval: 2.4)                                                 // a bar line passes: the take starts with scene 2
        shot(app, "scenes-rec")
        slot(app, 1).tap(); wait(app, 1, "playing", "a tapped scene lands on the next bar line", timeout: 4)
        Thread.sleep(forTimeInterval: 2.2)
        slot(app, 2).tap(); wait(app, 2, "playing", "…and the next", timeout: 4)
        until("the editor shows the take being written: \(value(el(app, "seq.row.3")))", 4) { self.value(self.el(app, "seq.row.3")).hasSuffix(", recording") }
        let steps = undoSteps(app)
        rec.tap(); XCTAssertEqual(value(rec), "off")
        until("the take is one undo step") { undoSteps(app) != steps }
        XCTAssertTrue(el(app, "seq.editor.back").exists, "the editor stays open on the written take")
        XCTAssertFalse(value(el(app, "seq.row.3")).contains("recording"), value(el(app, "seq.row.3")))
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        XCTAssertEqual(value(need(el(app, "seq.run"), "the run button")), "on", "the take turns the sequence on")
        XCTAssertNotEqual(value(el(app, "seq.pad.3")), "empty", "three rows: the scene that was playing, and two tapped"); XCTAssertEqual(value(el(app, "seq.pad.4")), "empty")
        until("…and it plays back from row 1: \(el(app, "seq.now").label)", 4) { el(app, "seq.now").label == "Playing row 1" }
        shot(app, "seq-take")
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        app.buttons["Undo"].tap()
        until("one undo: the sequence as it was — none") { el(app, "seq.build").exists }
        XCTAssertEqual(value(el(app, "seq.run")), "off", "…and the switch as it was")
    }
    /// Paul 20 Dec 2026: REC on the empty SEQ tab arms the take, shows SCENES and opens the editor in the same tap; a take with no tapped scene changes nothing (D14) and leaves the editor open; a
    /// second arming with the editor already open keeps it open; the back arrow closes it without ending the take.
    func testRecShowsTheEditorAtOnce() {
        let app = openWithTwoScenes()
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let before = undoSteps(app)
        XCTAssertFalse(el(app, "seq.editor.back").exists, "no editor before REC")
        need(el(app, "seq.rec"), "REC on the empty SEQ tab").tap()
        need(el(app, "seq.editor.back"), "the editor, from one tap on REC")
        let rec = need(el(app, "scenes.rec"), "…and the SCENES tab beside it"); XCTAssertEqual(value(rec), "on")
        XCTAssertEqual(value(el(app, "seq.editor.chip")), "none"); XCTAssertFalse(el(app, "scenes.picker").exists, "armed: SCENES is not a picker")
        until("the take's first row shows in the editor on its first line: \(value(el(app, "seq.row.1")))", 5) { self.value(self.el(app, "seq.row.1")).hasSuffix(", recording") }
        rec.tap(); XCTAssertEqual(value(rec), "off")
        XCTAssertTrue(el(app, "seq.editor.back").exists, "ending the take leaves the editor open")
        until("no tapped scene: nothing was written (D14): \(value(el(app, "seq.row.1")))") { self.value(self.el(app, "seq.row.1")) == "empty" }
        XCTAssertEqual(undoSteps(app), before, "…and no undo step")
        rec.tap(); XCTAssertEqual(value(rec), "on"); XCTAssertTrue(el(app, "seq.editor.back").exists, "armed again with the editor open: it stays")
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap(); XCTAssertFalse(el(app, "scenes.rec").exists)
        need(el(app, "seq.edit"), "EDIT, with the editor already open").tap()
        until("…shows SCENES beside it again (review 2026-12-20)") { self.el(app, "scenes.rec").exists }
        el(app, "seq.editor.back").tap()
        until("the back arrow closes the editor and the take goes on") { !self.el(app, "seq.editor.back").exists && self.value(rec) == "on" }
        rec.tap(); XCTAssertEqual(value(rec), "off")
        XCTAssertFalse(el(app, "seq.editor.back").exists, "ending a take does not open the editor")
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// BUILD, the run button off, then EDIT: the editor is open with rows 1 and 2 (scenes 1 and 2, 4 bars each) and nothing running under it.
    private func openEditor(_ app: XCUIApplication) {
        buildSequence(app)
        let run = need(el(app, "seq.run"), "the run button"); run.tap(); XCTAssertEqual(value(run), "off")
        need(el(app, "seq.edit"), "EDIT").tap()
        need(el(app, "seq.editor.back"), "the editor")
    }
    /// SEQ v2 §2 (tests 22, 25, 27 with the page): EDIT opens the editor over the lanes and shows SCENES beside it; a row's bars, next, clear, insert and remove are each one undo step; the cross and the
    /// back arrow let go; closing shows SEQ again.
    func testTheEditorEditsTheRows() {
        let app = openWithTwoScenes()
        openEditor(app)
        let row1 = need(el(app, "seq.row.1"), "row 1"), row2 = need(el(app, "seq.row.2"), "row 2"), row3 = need(el(app, "seq.row.3"), "row 3"), chip = need(el(app, "seq.editor.chip"), "the ROW chip")
        need(slot(app, 1), "opening the editor shows the SCENES tab"); need(el(app, "scenes.rec"), "…as it is with no row selected")
        XCTAssertEqual(value(row1), "scene 1, 4 bars, then row 2"); XCTAssertEqual(value(row2), "scene 2, 4 bars, then row 1", "row 3 is empty: the walk goes round to row 1, and the row says so"); XCTAssertEqual(value(row3), "empty"); XCTAssertEqual(value(chip), "none")
        let steps = undoSteps(app)
        el(app, "seq.editor.plus").tap(); XCTAssertEqual(value(row1), "scene 1, 4 bars, then row 2", "with no row selected the row line does nothing"); XCTAssertEqual(undoSteps(app), steps)
        row1.tap()
        until("row 1 is selected: \(value(row1))") { self.value(row1).hasSuffix(", selected") && self.value(chip) == "row 1" }
        need(el(app, "scenes.picker"), "with a row selected the SCENES tab is a picker"); XCTAssertFalse(el(app, "scenes.rec").exists, "…and its settings row is hidden")
        shot(app, "seq-editor")
        // bars: plus, ×2, ÷2, minus — each one undo step
        el(app, "seq.editor.plus").tap(); until("plus: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 5 bars") }
        el(app, "seq.editor.double").tap(); until("×2: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 10 bars") }
        el(app, "seq.editor.half").tap(); until("÷2: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 5 bars") }
        el(app, "seq.editor.minus").tap(); until("minus: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") }
        XCTAssertEqual(value(el(app, "seq.editor.bars")), "4 bars")
        app.buttons["Undo"].tap(); until("undo takes back one press: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 5 bars") }
        app.buttons["Undo"].tap(); app.buttons["Undo"].tap(); app.buttons["Undo"].tap()
        until("four presses, four steps: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") && self.undoSteps(app) == steps }
        // next: the selected row itself is LOOP
        el(app, "seq.editor.next").tap(); row1.tap()
        until("next = itself: \(value(row1))") { self.value(row1).contains("then loop") }
        XCTAssertTrue(value(row1).hasSuffix(", selected"), "the row stays selected: \(value(row1))")
        app.buttons["Undo"].tap(); until("undo: \(value(row1))") { self.value(row1).contains("then row 2") }
        // insert, remove, clear
        el(app, "seq.editor.insert").tap()
        until("insert at row 1: \(value(row1)) | \(value(row2)) | \(value(row3))") { self.value(row1).hasPrefix("empty") && self.value(row2).hasPrefix("scene 1, 4 bars") && self.value(row3).hasPrefix("scene 2, 4 bars") }
        XCTAssertEqual(value(chip), "row 1", "the same row number stays selected")
        el(app, "seq.editor.remove").tap()
        until("remove puts it back: \(value(row1)) | \(value(row2))") { self.value(row1).hasPrefix("scene 1, 4 bars") && self.value(row2).hasPrefix("scene 2, 4 bars") && self.value(row3) == "empty" }
        app.buttons["Undo"].tap(); app.buttons["Undo"].tap()
        until("two undos: as it was: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") && self.undoSteps(app) == steps }
        el(app, "seq.editor.clear").tap(); until("clear: \(value(row1))") { self.value(row1).hasPrefix("empty") }
        app.buttons["Undo"].tap(); until("undo: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") }
        // the ribbon selects; the cross lets go; the back arrow closes and shows SEQ
        need(el(app, "seq.ribbon.2"), "row 2's block in the ribbon").tap(); until("the ribbon selects row 2") { self.value(chip) == "row 2" }
        need(el(app, "scenes.picker.close"), "the picker's cross").tap()
        until("the cross deselects") { self.value(chip) == "none" && self.el(app, "scenes.rec").exists && !self.el(app, "scenes.picker").exists }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        el(app, "seq.editor.back").tap()
        until("closing shows the SEQ tab") { !self.el(app, "seq.editor.back").exists && self.el(app, "seq.now").exists }
    }
    /// SEQ v2 §3.2 (test 24, with the page; playing, BAR, SEQ off — the other cases are in `run.sh --seq`): with a row selected a tap on a scene previews it and a second tap sets it, in one undo step, and
    /// the selection moves on; the cross puts everything back with no undo step.
    func testThePickerPreviewsAndSets() {
        let app = openWithTwoScenes()
        openEditor(app)
        Thread.sleep(forTimeInterval: 0.5)
        let row3 = need(el(app, "seq.row.3"), "row 3"), chip = need(el(app, "seq.editor.chip"), "the ROW chip")
        let lane1 = value(riff(app, 1)), steps = undoSteps(app)
        row3.tap(); until("row 3 is selected") { self.value(chip) == "row 3" }
        let playing = value(need(slot(app, 1), "the scene slots")).contains("playing") ? 1 : 2, other = 3 - playing
        slot(app, other).tap()
        until("the preview loads: \(value(slot(app, other)))") { self.value(self.slot(app, other)).contains("playing") && self.value(self.slot(app, other)).contains("previewing") }
        XCTAssertNotEqual(value(riff(app, 1)), lane1, "the lanes show the previewed scene")
        shot(app, "seq-picker")
        el(app, "scenes.picker.close").tap()                                               // the cross: leave without changing the row
        until("leaving puts the scene back: \(value(riff(app, 1)))") { self.value(self.riff(app, 1)) == lane1 }
        XCTAssertEqual(value(row3), "empty"); XCTAssertEqual(value(chip), "none")
        probe(app, ["owed=0", "agree=1", "box=1", steps], "nothing of the preview is left, and no undo step")
        row3.tap(); until("row 3 again") { self.value(chip) == "row 3" }
        slot(app, other).tap()
        until("the preview has landed before it is set: \(value(slot(app, other)))", 5) { self.value(self.slot(app, other)).contains("previewing") && self.value(self.slot(app, other)).contains("playing") && self.value(self.riff(app, 1)) != lane1 }
        slot(app, other).tap()                                                             // the second tap sets (review 2026-12-20: a preview that LANDED — the kept copy has to come back, and undo must not bring the preview back)
        until("the row has its scene, and the selection has moved on: \(value(row3)) chip \(value(chip))") { self.value(row3).hasPrefix("scene \(other), 4 bars") && self.value(chip) == "row 4" }
        until("…and the old scene is back: \(value(riff(app, 1)))") { self.value(self.riff(app, 1)) == lane1 }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        XCTAssertNotEqual(undoSteps(app), steps, "setting a scene is an undo step")
        app.buttons["Undo"].tap()
        until("undo takes the row back, and never brings the preview back: \(value(row3))") { self.value(row3).hasPrefix("empty") && self.value(self.riff(app, 1)) == lane1 && self.undoSteps(app) == steps }
    }
    /// SEQ v2 §1.4, §1.8, §2.11 (tests 9, 17 and 26 with the page): play from here starts the sequence from the selected row; REC armed with the editor open dims its rows; closing the editor does not end the
    /// take, and SCENES stays beside it.
    func testPlayFromHereAndATakeWithTheEditorOpen() {
        let app = openWithTwoScenes()
        openEditor(app)
        let row1 = need(el(app, "seq.row.1"), "row 1"), row2 = need(el(app, "seq.row.2"), "row 2"), chip = need(el(app, "seq.editor.chip"), "the ROW chip")
        row2.tap(); until("row 2 is selected") { self.value(chip) == "row 2" }
        need(el(app, "seq.editor.play"), "play from here").tap()
        until("SEQ is on and row 2 plays from the next bar line: \(value(row2))", 4) { self.value(self.el(app, "seq.editor.run")) == "on" && self.value(row2).contains(", playing") }
        XCTAssertFalse(value(row1).contains("playing"), value(row1))
        el(app, "scenes.picker.close").tap(); until("deselected") { self.value(chip) == "none" }
        let rec = need(el(app, "scenes.rec"), "REC, with the editor open and no row selected")
        rec.tap(); XCTAssertEqual(value(rec), "on")
        row1.tap(); Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(value(chip), "none", "armed: no row is selected")
        Thread.sleep(forTimeInterval: 2.4)                                                 // the take's first line
        slot(app, 1).tap()
        until("the take's rows show in the editor: \(value(row1)) | \(value(row2))", 5) { self.value(row2).hasSuffix(", recording") && !self.value(row1).contains("recording") && self.value(row1) != "empty" }
        shot(app, "seq-editor-rec")
        el(app, "seq.editor.back").tap()
        until("closing the editor does not end the take; SCENES stays beside it") { !self.el(app, "seq.editor.back").exists && self.value(rec) == "on" && self.slot(app, 1).exists }
        rec.tap(); XCTAssertEqual(value(rec), "off")
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        XCTAssertEqual(value(need(el(app, "seq.run"), "the run button")), "on"); XCTAssertNotEqual(value(el(app, "seq.pad.2")), "empty", "the take was written")
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// SEQ v2 §1.3, §1.7 (tests 2 and 8 with the page): a row inserted above the playing row moves it down one — it is still the row playing, and HOLD still holds it — and undo moves it back.
    /// (HOLD keeps the row playing however long the test's own queries take.)
    func testInsertingAboveThePlayingRowAndUndoingIt() {
        let app = openWithTwoScenes()
        buildSequence(app)
        let hold = need(el(app, "seq.hold"), "HOLD"); hold.tap(); XCTAssertEqual(value(hold), "on")
        until("row 1 plays, and HOLD holds it", 6) { self.value(self.el(app, "seq.pad.1")) == "playing" }
        need(el(app, "seq.edit"), "EDIT").tap()
        let row1 = need(el(app, "seq.row.1"), "row 1"), row2 = need(el(app, "seq.row.2"), "row 2"), row3 = need(el(app, "seq.row.3"), "row 3")
        XCTAssertTrue(value(row1).contains(", playing"), value(row1))
        row1.tap(); need(el(app, "seq.editor.insert"), "insert").tap()
        until("the playing row moved down with its rows", 8) { self.value(row1).hasPrefix("empty") && self.value(row2).hasPrefix("scene 1, 4 bars") && self.value(row2).contains(", playing") }
        XCTAssertTrue(value(row3).hasPrefix("scene 2, 4 bars") && !value(row3).contains("playing"), value(row3))
        Thread.sleep(forTimeInterval: 9)                                                   // more than one pass of four bars
        XCTAssertTrue(value(row2).contains(", playing") && !value(row3).contains("playing"), "HOLD went with its row: \(value(row2)) | \(value(row3))")
        app.buttons["Undo"].tap()
        until("undo moves it back", 8) { self.value(row1).hasPrefix("scene 1, 4 bars") && self.value(row1).contains(", playing") && self.value(row2).hasPrefix("scene 2, 4 bars") }
        Thread.sleep(forTimeInterval: 9)
        XCTAssertTrue(value(row1).contains(", playing") && !value(row2).contains("playing"), "…and HOLD with it: \(value(row1)) | \(value(row2))")
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// Portrait shots of the SEQ tab and of REC on the SCENES tab (the simulator's landscape screenshot is cut off at the right, where the panel is): with no sequence, playing with a jump waiting, and armed.
    func testPortraitSeqShots() {
        XCUIDevice.shared.orientation = .portrait
        let app = openWithTwoScenes()
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap(); need(el(app, "seq.build"), "BUILD"); shot(app, "portrait-seq-empty")
        el(app, "seq.build").tap()
        until("row 1 plays", 6) { self.el(app, "seq.now").label == "Playing row 1" }
        el(app, "seq.pad.2").tap(); shot(app, "portrait-seq-playing")
        need(app.descendants(matching: .any).matching(identifier: "emitterTab.scenes").firstMatch, "the SCENES tab").tap()
        need(el(app, "scenes.rec"), "REC").tap(); Thread.sleep(forTimeInterval: 2.4); shot(app, "portrait-scenes-rec")
        el(app, "scenes.rec").tap()
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap(); need(el(app, "seq.edit"), "EDIT").tap()
        need(el(app, "seq.row.1"), "row 1").tap(); Thread.sleep(forTimeInterval: 0.5); shot(app, "portrait-seq-editor")
        need(el(app, "seq.editor.next"), "NEXT").tap(); Thread.sleep(forTimeInterval: 0.3); shot(app, "portrait-seq-editor-next")
    }
    func testPortraitShot() { XCUIDevice.shared.orientation = .portrait; let app = open(); slot(app, 1).press(forDuration: 0.9); slot(app, 6).press(forDuration: 0.9); riff(app, 1).tap(); wait(app, 6, "playing, edited", "edited"); shot(app, "scenes-portrait") }
}
