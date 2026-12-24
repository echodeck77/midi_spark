//  FourfoldScenesUITests.swift — SCENES capture tab (ferry 2026-12-17): the real app, from a finger on a slot to the document and back. The rules are in the macOS tests; this proves the wiring.

import XCTest

final class FourfoldScenesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false; XCUIDevice.shared.orientation = .landscapeLeft }
    /// OUT GRID §6.4 (Paul 2026-12-24): SEQ is in no build, so these have no way in. Hidden with its code, not deleted: they run against an app built with FOURFOLD_SEQ.
    override func setUpWithError() throws {
        #if !FOURFOLD_SEQ
        let seq = ["testBuildPlaysTheScenesInTurn", "testThePlayingTab", "testAPadJumpWaitsForTheBarLine", "testATakeWithTheEditorClosed", "testRecShowsTheEditorAtOnce", "testTheWaysOutOfSeqMode", "testTheEditorEditsTheRows",
                   "testTheGridPreviewsSetsAndLoads", "testTheInspectorsPlayAndOutputs", "testFromTakesALaneFromAnotherScene", "testClearingARowEndsAFromsChoosingAndTheRibbonShowsItsRow", "testPlayFromHereAndATakeWithTheEditorOpen",
                   "testInsertingAboveThePlayingRowAndUndoingIt", "testPortraitSeqShots"]
        try XCTSkipIf(seq.contains { name.contains(" \($0)]") }, "SEQ is in no build")
        #endif
    }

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

    /// Paul 2026-12-21: SCENES is in every build. Paul 2026-12-24 (OUT GRID §6.4): SEQ is in none — no tab, and none of its controls or marks on SCENES.
    func testNoBuildOffersSeq() {
        let app = open()
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "emitterTab.seq").firstMatch.waitForExistence(timeout: 2), "SCENES and no SEQ")
        slot(app, 1).press(forDuration: 0.9); wait(app, 1, "playing", "…and SCENES still captures")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'seq.' OR identifier == 'scenes.rec'")).count, 0, "nothing of SEQ on SCENES")
        shot(app, "scenes-no-seq")
    }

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
        XCTAssertEqual(now.label, "Playing row 1"); XCTAssertTrue(value(now).hasPrefix("scene 1, bar "), value(now)); XCTAssertTrue(value(now).hasSuffix(" of 4"), value(now))   // SEQ MODE §7.4: the tile counts up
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
    /// SEQ MODE §1.4, §7.2 (the ferry's tests 2 and 3): REC is on the SEQ tab only. It opens the editor and arms a take; closing the editor does not end the take, which is then played from the SCENES
    /// tab with the lanes in view. REC again writes it, turns the sequence on and plays it back; one undo restores the empty sequence.
    func testATakeWithTheEditorClosed() {
        let app = openWithTwoScenes()                                                      // playing; scene 2 is active, as captured
        XCTAssertFalse(el(app, "scenes.rec").exists, "the SCENES tab has no REC")
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let rec = need(el(app, "seq.rec"), "REC in the transport row")
        XCTAssertEqual(value(rec), "off")
        rec.tap(); XCTAssertEqual(value(rec), "on")
        need(el(app, "seq.editor.back"), "REC opens the editor"); XCTAssertEqual(value(el(app, "seq.editor.row")), "none", "…with no row selected")
        XCTAssertEqual(need(el(app, "seq.grid.bar"), "the SCENES grid, in the riff panel's place").label, "Recording scene changes"); XCTAssertFalse(el(app, "seq.grid.close").exists, "no cross during a take")
        let armedSteps = undoSteps(app)
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(undoSteps(app), armedSteps, "undo waits while REC is armed")
        el(app, "seq.editor.back").tap()
        until("closing the editor does not end the take") { !self.el(app, "seq.editor.back").exists && self.value(rec) == "on" }
        need(app.descendants(matching: .any).matching(identifier: "emitterTab.scenes").firstMatch, "the SCENES tab").tap()
        need(slot(app, 1), "the slots, with the lanes in view"); XCTAssertEqual(value(slot(app, 2)), "playing")
        Thread.sleep(forTimeInterval: 2.4)                                                 // a bar line passes: the take starts with scene 2
        shot(app, "scenes-take")
        slot(app, 1).tap(); wait(app, 1, "playing", "a tapped scene lands on the next bar line", timeout: 4)
        Thread.sleep(forTimeInterval: 2.2)
        slot(app, 2).tap(); wait(app, 2, "playing", "…and the next", timeout: 4)
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let steps = undoSteps(app)
        XCTAssertEqual(value(rec), "on", "the take ran throughout")
        rec.tap(); XCTAssertEqual(value(rec), "off")
        until("the take is one undo step") { undoSteps(app) != steps }
        XCTAssertFalse(el(app, "seq.editor.back").exists, "ending a take does not open the editor")
        XCTAssertEqual(value(need(el(app, "seq.run"), "the run button")), "on", "the take turns the sequence on")
        XCTAssertNotEqual(value(el(app, "seq.pad.3")), "empty", "three rows: the scene that was playing, and two tapped"); XCTAssertEqual(value(el(app, "seq.pad.4")), "empty")
        until("…and it plays back from row 1: \(el(app, "seq.now").label)", 4) { el(app, "seq.now").label == "Playing row 1" }
        shot(app, "seq-take")
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        app.buttons["Undo"].tap()
        until("one undo: the sequence as it was — none") { el(app, "seq.build").exists }
        XCTAssertEqual(value(el(app, "seq.run")), "off", "…and the switch as it was")
    }
    /// SEQ MODE §1.1, §7.2: REC on the empty SEQ tab arms the take and opens the editor in the same tap, and the SEQ tab stays in view; a take with no tapped scene changes nothing (D14) and leaves
    /// the editor open; arming again keeps it open; EDIT closes it without ending the take.
    func testRecShowsTheEditorAtOnce() {
        let app = openWithTwoScenes()
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap()
        let before = undoSteps(app)
        XCTAssertFalse(el(app, "seq.editor.back").exists, "no editor before REC")
        need(el(app, "seq.rec.big"), "REC on the empty SEQ tab").tap()
        need(el(app, "seq.editor.back"), "the editor, from one tap on REC")
        let rec = need(el(app, "seq.rec"), "…and the SEQ tab still in view"); XCTAssertEqual(value(rec), "on")
        XCTAssertEqual(value(el(app, "seq.editor.row")), "none"); need(el(app, "seq.grid.1"), "the scenes, in the riff panel's place")
        until("the take's first row shows in the editor on its first line: \(value(el(app, "seq.row.1")))", 5) { self.value(self.el(app, "seq.row.1")).hasSuffix(", recording") }
        shot(app, "seq-mode-rec")
        rec.tap(); XCTAssertEqual(value(rec), "off")
        XCTAssertTrue(el(app, "seq.editor.back").exists, "ending the take leaves the editor open")
        until("no tapped scene: nothing was written (D14): \(value(el(app, "seq.row.1")))") { self.value(self.el(app, "seq.row.1")) == "empty" }
        XCTAssertEqual(undoSteps(app), before, "…and no undo step")
        rec.tap(); XCTAssertEqual(value(rec), "on"); XCTAssertTrue(el(app, "seq.editor.back").exists, "armed again with the editor open: it stays")
        let edit = need(el(app, "seq.edit"), "EDIT"); XCTAssertEqual(value(edit), "on", "EDIT shows that the editor is open")
        edit.tap()
        until("EDIT closes the editor and the take goes on") { !self.el(app, "seq.editor.back").exists && self.value(rec) == "on" && self.value(edit) == "off" }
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
    /// SEQ MODE §1 (the ferry's test 1): EDIT opens the editor over the lanes, the SCENES grid stands in the riff panel's place and the SEQ tab stays; EDIT, the back arrow, and a tap on each of
    /// MUTE, RATCH, CC and SCENES close it, the last four showing their tab.
    func testTheWaysOutOfSeqMode() {
        let app = openWithTwoScenes()
        openEditor(app)
        need(el(app, "seq.grid.1"), "the SCENES grid in the riff panel's place"); need(el(app, "seq.run"), "…and the SEQ tab still in view")
        XCTAssertEqual(el(app, "seq.grid.bar").label, "Scenes"); XCTAssertEqual(value(el(app, "seq.edit")), "on")
        el(app, "seq.edit").tap(); until("EDIT closes it") { !self.el(app, "seq.editor.back").exists && !self.el(app, "seq.grid.1").exists }
        el(app, "seq.edit").tap(); need(el(app, "seq.editor.back"), "EDIT opens it again")
        el(app, "seq.editor.back").tap(); until("the back arrow closes it, and the SEQ tab is still showing") { !self.el(app, "seq.editor.back").exists && self.el(app, "seq.run").exists }
        for tab in ["lanes", "ratch", "cc", "scenes"] {
            need(el(app, "emitterTab.seq"), "the SEQ tab").tap(); need(el(app, "seq.edit"), "EDIT").tap(); need(el(app, "seq.editor.back"), "the editor, before \(tab)")
            need(el(app, "seq.row.1"), "row 1").tap(); until("a row is selected") { self.value(self.el(app, "seq.editor.row")) == "row 1" }
            need(el(app, "emitterTab.\(tab)"), "the \(tab) tab").tap()
            until("a tap on \(tab) closes the editor and shows that tab") { !self.el(app, "seq.editor.back").exists && !self.el(app, "seq.grid.1").exists && !self.el(app, "seq.run").exists }
        }
        need(slot(app, 1), "SCENES is showing, as itself"); XCTAssertFalse(el(app, "scenes.picker").exists, "the SCENES tab is never a picker")
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap(); need(el(app, "seq.edit"), "EDIT").tap()
        until("closing deselected the row") { self.el(app, "seq.editor.row").exists && self.value(self.el(app, "seq.editor.row")) == "none" }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// SEQ MODE §3 (with the page): the list's rows select; a row's length, next, clear, insert and remove are each one undo step; a looping row reads "loops"; the ribbon selects; the cross lets go.
    func testTheEditorEditsTheRows() {
        let app = openWithTwoScenes()
        openEditor(app)
        let row1 = need(el(app, "seq.row.1"), "row 1"), row2 = need(el(app, "seq.row.2"), "row 2"), row3 = need(el(app, "seq.row.3"), "row 3"), sel = need(el(app, "seq.editor.row"), "the inspector's ROW")
        XCTAssertEqual(value(row1), "scene 1, 4 bars, then row 2"); XCTAssertEqual(value(row2), "scene 2, 4 bars, then row 1", "row 3 is empty: the walk goes round to row 1, and the row says so"); XCTAssertEqual(value(row3), "empty"); XCTAssertEqual(value(sel), "none")
        let steps = undoSteps(app)
        el(app, "seq.editor.plus").tap(); XCTAssertEqual(value(row1), "scene 1, 4 bars, then row 2", "with no row selected the inspector does nothing"); XCTAssertEqual(undoSteps(app), steps)
        row1.tap()
        until("row 1 is selected: \(value(sel))") { self.value(sel) == "row 1" && row1.isSelected }
        XCTAssertEqual(el(app, "seq.grid.bar").label, "Choosing a scene for row 1"); need(el(app, "seq.grid.close"), "the cross")
        shot(app, "seq-mode-editor")
        // length: plus, ×2, ÷2, minus — each one undo step
        el(app, "seq.editor.plus").tap(); until("plus: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 5 bars") }
        el(app, "seq.editor.double").tap(); until("×2: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 10 bars") }
        el(app, "seq.editor.half").tap(); until("÷2: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 5 bars") }
        el(app, "seq.editor.minus").tap(); until("minus: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") }
        XCTAssertEqual(value(el(app, "seq.editor.bars")), "4 bars")
        app.buttons["Undo"].tap(); until("undo takes back one press: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 5 bars") }
        app.buttons["Undo"].tap(); app.buttons["Undo"].tap(); app.buttons["Undo"].tap()
        until("four presses, four steps: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") && self.undoSteps(app) == steps }
        // next: the selected row itself is LOOP (amendment 1 A1)
        el(app, "seq.editor.next").tap(); row1.tap()
        until("next = itself: \(value(row1))") { self.value(row1).contains("loops") }
        XCTAssertEqual(value(sel), "row 1", "the row stays selected"); XCTAssertEqual(value(el(app, "seq.editor.next")), "loop")
        app.buttons["Undo"].tap(); until("undo: \(value(row1))") { self.value(row1).contains("then row 2") }
        // insert, remove, clear
        el(app, "seq.editor.insert").tap()
        until("insert at row 1: \(value(row1)) | \(value(row2)) | \(value(row3))") { self.value(row1).hasPrefix("empty") && self.value(row2).hasPrefix("scene 1, 4 bars") && self.value(row3).hasPrefix("scene 2, 4 bars") }
        XCTAssertEqual(value(sel), "row 1", "the same row number stays selected")
        el(app, "seq.editor.remove").tap()
        until("remove puts it back: \(value(row1)) | \(value(row2))") { self.value(row1).hasPrefix("scene 1, 4 bars") && self.value(row2).hasPrefix("scene 2, 4 bars") && self.value(row3) == "empty" }
        app.buttons["Undo"].tap(); app.buttons["Undo"].tap()
        until("two undos: as it was: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") && self.undoSteps(app) == steps }
        el(app, "seq.editor.clear").tap(); until("clear: \(value(row1))") { self.value(row1).hasPrefix("empty") }
        app.buttons["Undo"].tap(); until("undo: \(value(row1))") { self.value(row1).hasPrefix("scene 1, 4 bars") }
        // the ribbon selects; the cross lets go
        need(el(app, "seq.ribbon.2"), "row 2's segment in the ribbon").tap(); until("the ribbon selects row 2") { self.value(sel) == "row 2" }
        need(el(app, "seq.grid.close"), "the cross").tap()
        until("the cross deselects") { self.value(sel) == "none" && self.el(app, "seq.grid.bar").label == "Scenes" && !self.el(app, "seq.grid.close").exists }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// SEQ MODE §4.4 (the ferry's test 14, with the page; playing, BAR, SEQ off): with a row selected a tap on a scene in the grid previews it and a second tap sets it, in one undo step, and the
    /// selection moves on; the cross puts everything back with no undo step; with nothing selected a tap loads the scene.
    func testTheGridPreviewsSetsAndLoads() {
        let app = openWithTwoScenes()
        openEditor(app)
        Thread.sleep(forTimeInterval: 0.5)
        let row3 = need(el(app, "seq.row.3"), "row 3"), sel = need(el(app, "seq.editor.row"), "the inspector's ROW")
        func tile(_ n: Int) -> XCUIElement { el(app, "seq.grid.\(n)") }
        let steps = undoSteps(app)
        row3.tap(); until("row 3 is selected") { self.value(sel) == "row 3" }
        let playing = value(need(tile(1), "the scenes")).contains("active") ? 1 : 2, other = 3 - playing
        tile(other).tap()
        until("the preview loads: \(value(tile(other)))") { self.value(tile(other)).contains("active") && self.value(tile(other)).contains("previewing") }
        shot(app, "seq-mode-preview")
        el(app, "seq.grid.close").tap()                                                     // the cross: leave without changing the row
        until("leaving puts the scene back: \(value(tile(playing)))") { self.value(tile(playing)).contains("active") }
        XCTAssertEqual(value(row3), "empty"); XCTAssertEqual(value(sel), "none")
        probe(app, ["owed=0", "agree=1", "box=1", steps], "nothing of the preview is left, and no undo step")
        row3.tap(); until("row 3 again") { self.value(sel) == "row 3" }
        tile(other).tap()
        until("the preview has landed before it is set: \(value(tile(other)))", 5) { self.value(tile(other)).contains("previewing") && self.value(tile(other)).contains("active") }
        tile(other).tap()                                                                   // the second tap sets
        until("the row has its scene, and the selection has moved on: \(value(row3)) ROW \(value(sel))") { self.value(row3).hasPrefix("scene \(other), 4 bars") && self.value(sel) == "row 4" }
        until("…and the old scene is back: \(value(tile(playing)))") { self.value(tile(playing)).contains("active") }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        XCTAssertNotEqual(undoSteps(app), steps, "setting a scene is an undo step")
        app.buttons["Undo"].tap()
        until("undo takes the row back, and never brings the preview back: \(value(row3))") { self.value(row3).hasPrefix("empty") && self.value(tile(playing)).contains("active") && self.undoSteps(app) == steps }
        // nothing selected: a tap loads the scene, exactly as a tap on the SCENES tab would (one undo step)
        el(app, "seq.grid.close").tap(); until("deselected") { self.value(sel) == "none" }
        tile(other).tap()
        until("with nothing selected a tap loads the scene: \(value(tile(other)))", 5) { self.value(tile(other)) == "active" }
        XCTAssertNotEqual(undoSteps(app), steps, "a load is an undo step"); XCTAssertEqual(value(row3), "empty")
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        // The ferry's test 14 (review 2026-12-21: it had no test): an empty slot does nothing, and a long press captures nothing here — capture is the SCENES tab's
        let loaded = undoSteps(app)
        XCTAssertEqual(value(need(tile(9), "an empty slot")), "empty")
        tile(9).tap(); Thread.sleep(forTimeInterval: 0.3)
        tile(9).press(forDuration: 0.9); Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(value(tile(9)), "empty", "a long press on the grid captures nothing"); XCTAssertEqual(undoSteps(app), loaded); XCTAssertEqual(value(tile(other)), "active")
        row3.tap(); until("row 3 once more") { self.value(sel) == "row 3" }
        tile(9).tap(); Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(value(row3), "empty", "an empty slot is no scene for a row"); XCTAssertFalse(value(tile(9)).contains("previewing")); XCTAssertEqual(undoSteps(app), loaded)
    }
    /// SEQ MODE §5 (the ferry's tests 10 and 11, with the page): the inspector's PLAY buttons and output tokens show the row's values. On the playing row a tap also changes the lane's own button
    /// at once, and one undo restores both; on another row it changes the row only.
    func testTheInspectorsPlayAndOutputs() {
        let app = openWithTwoScenes()                                                      // scene 1: lane 1's riff on; scene 2: off
        buildSequence(app)
        let hold = need(el(app, "seq.hold"), "HOLD"); hold.tap(); XCTAssertEqual(value(hold), "on")
        until("row 1 plays, and HOLD holds it", 6) { self.value(self.el(app, "seq.pad.1")) == "playing" }
        need(el(app, "seq.edit"), "EDIT").tap()
        let row1 = need(el(app, "seq.row.1"), "row 1"), row2 = need(el(app, "seq.row.2"), "row 2"), sel = need(el(app, "seq.editor.row"), "the inspector's ROW")
        let play1 = need(el(app, "seq.play.1"), "lane 1's PLAY RIFF in the inspector"), out = need(el(app, "seq.out.1.2"), "lane 1 riff's output B")
        XCTAssertEqual(play1.label, "Play riff, lane 1")
        row1.tap(); until("the playing row is selected") { self.value(sel) == "row 1" }
        XCTAssertEqual(value(play1), "on", "the row's value is its scene's"); XCTAssertEqual(value(out), "off")
        let steps = undoSteps(app)
        play1.tap()
        until("the row's PLAY is off: \(value(play1))") { self.value(play1) == "off" }
        probe(app, ["owed=0", "agree=1", "box=1"], "the lane's own switch moved with it, and the page, the document and the sound agree")
        XCTAssertNotEqual(undoSteps(app), steps, "one undo step a tap")
        shot(app, "seq-mode-inspector")
        out.tap(); until("output B is routed for the row: \(value(out))") { self.value(out) == "on" }
        app.buttons["Undo"].tap(); until("undo: the token") { self.value(out) == "off" }
        app.buttons["Undo"].tap()
        until("undo: the row's PLAY and the lane's own switch together: \(value(play1))") { self.value(play1) == "on" && self.undoSteps(app) == steps }
        probe(app, ["owed=0", "agree=1", "box=1"], "after the undo the page, the document and the sound agree")
        // another row: the row's value only
        row2.tap(); until("row 2 is selected") { self.value(sel) == "row 2" }
        XCTAssertEqual(value(play1), "off", "row 2's scene has lane 1's riff off")
        play1.tap(); until("row 2's PLAY is on: \(value(play1))") { self.value(play1) == "on" }
        row1.tap(); until("row 1 again") { self.value(sel) == "row 1" }
        XCTAssertEqual(value(play1), "on", "row 1 is as it was")
        probe(app, ["owed=0", "agree=1", "box=1"], "nothing live moved for a row that is not playing")
        el(app, "seq.editor.back").tap(); until("closed") { !self.el(app, "seq.editor.back").exists }
        XCTAssertEqual(value(riff(app, 1)), "on", "the lane card's own PLAY RIFF is as the playing row has it")
    }
    /// SEQ MODE §6.2 (with the page): a lane's FROM button starts choosing its source — the grid's bar says so, a first tap on a scene previews, a second sets, in one undo step; the cross ends the
    /// choosing and keeps the row selected; the row's own scene clears it.
    func testFromTakesALaneFromAnotherScene() {
        let app = openWithTwoScenes()                                                      // scene 1: lane 1's riff on; scene 2: off
        openEditor(app)
        let row1 = need(el(app, "seq.row.1"), "row 1"), sel = need(el(app, "seq.editor.row"), "the inspector's ROW"), from1 = need(el(app, "seq.from.1"), "lane 1's FROM button")
        func tile(_ n: Int) -> XCUIElement { el(app, "seq.grid.\(n)") }
        row1.tap(); until("row 1 is selected") { self.value(sel) == "row 1" }
        XCTAssertEqual(from1.label, "Lane 1 from"); XCTAssertEqual(value(from1), "this scene"); XCTAssertEqual(value(el(app, "seq.play.1")), "on")
        let steps = undoSteps(app)
        from1.tap()
        until("choosing: \(value(from1)) / \(el(app, "seq.grid.bar").label)") { self.value(from1) == "this scene, choosing" && self.el(app, "seq.grid.bar").label == "Choosing a scene for lane 1 of row 1" }
        el(app, "seq.grid.close").tap()
        until("the cross ends the choosing and keeps the row selected") { self.value(from1) == "this scene" && self.value(sel) == "row 1" && self.el(app, "seq.grid.bar").label == "Choosing a scene for row 1" }
        from1.tap(); until("choosing again") { self.value(from1).hasSuffix("choosing") }
        tile(2).tap()
        until("the first tap previews: \(value(tile(2)))", 5) { self.value(tile(2)).contains("previewing") }
        shot(app, "seq-mode-from")
        XCTAssertEqual(value(from1), "this scene, choosing", "nothing is set yet")
        until("the preview is in before it is set", 5) { self.value(self.el(app, "undoProbe")).contains("owed=0") }
        tile(2).tap()
        until("the second tap sets lane 1's source: \(value(from1))", 5) { self.value(from1) == "scene 2" && self.value(sel) == "row 1" }
        XCTAssertEqual(value(el(app, "seq.play.1")), "off", "the row shows the borrowed lane: scene 2 has lane 1's riff off")
        XCTAssertEqual(value(row1), "scene 1, 4 bars, then row 2", "the row's scene is still scene 1")
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
        XCTAssertNotEqual(undoSteps(app), steps, "setting a FROM is an undo step")
        app.buttons["Undo"].tap()
        until("undo: \(value(from1))") { self.value(from1) == "this scene" && self.value(self.el(app, "seq.play.1")) == "on" && self.undoSteps(app) == steps }
        app.buttons["Redo"].tap(); until("redo: \(value(from1))") { self.value(from1) == "scene 2" }
        // Review 2026-12-21: a tap on the borrowed lane's PLAY is worked out against the lane as it plays (off here; it is on in the row's own scene) — so it turns ON, and a second tap off
        let play1 = need(el(app, "seq.play.1"), "lane 1's PLAY RIFF")
        play1.tap(); until("the borrowed lane's RIFF turns on: \(value(play1))") { self.value(play1) == "on" }
        play1.tap(); until("…and off again: \(value(play1))") { self.value(play1) == "off" }
        XCTAssertEqual(el(app, "seq.out.1.1").label, "Output A", "§8.3: a token is spoken by its output; its group names the lane and the part")
        // the row's own scene clears it
        from1.tap(); until("choosing") { self.value(from1) == "scene 2, choosing" }
        tile(1).tap(); until("previewing the row's own scene: \(value(tile(1)))", 5) { self.value(tile(1)).contains("previewing") }
        tile(1).tap(); until("the row's own scene clears the FROM: \(value(from1))", 5) { self.value(from1) == "this scene" }
        probe(app, ["owed=0", "agree=1", "box=1"], "the page, the document and the sound agree")
    }
    /// Review 2026-12-21: clearing the row ends a FROM's choosing (it stayed on, and the next scene taps set a lane's source on whichever row the selection had moved to); and a tap on a
    /// ribbon segment brings that row into view, clear of the list's bottom fade (the ferry's test 6).
    func testClearingARowEndsAFromsChoosingAndTheRibbonShowsItsRow() {
        let app = openWithTwoScenes()
        openEditor(app)
        let row1 = need(el(app, "seq.row.1"), "row 1"), sel = need(el(app, "seq.editor.row"), "the inspector's ROW"), from1 = need(el(app, "seq.from.1"), "lane 1's FROM button")
        func tile(_ n: Int) -> XCUIElement { el(app, "seq.grid.\(n)") }
        func bar() -> String { el(app, "seq.grid.bar").label }
        row1.tap(); until("row 1 is selected") { self.value(sel) == "row 1" }
        from1.tap(); until("choosing: \(bar())") { bar() == "Choosing a scene for lane 1 of row 1" }
        need(el(app, "seq.editor.clear"), "clear").tap()
        until("clearing the row ends the choosing: \(bar()) / \(value(from1))") { bar() == "Choosing a scene for row 1" && !self.value(from1).contains("choosing") }
        tile(2).tap(); until("the first tap previews: \(value(tile(2)))", 5) { self.value(tile(2)).contains("previewing") }
        tile(2).tap()
        until("the second tap sets the ROW's scene and the selection moves on, with no FROM being chosen: \(bar()) / \(value(row1))", 5) { bar() == "Choosing a scene for row 2" && self.value(row1).hasPrefix("scene 2") }
        XCTAssertEqual(value(from1), "this scene")
        // The list (the ferry's test 6). Rows 10 and on start below the list's foot. Setting row 9's scene moves the selection to row 10, which must come into view clear of the 28 pt fade.
        let list = need(el(app, "seq.list"), "the list")
        func row(_ n: Int) -> XCUIElement { el(app, "seq.row.\(n)") }
        func clear(_ n: Int) -> Bool { row(n).exists && row(n).frame.minY >= list.frame.minY - 1 && row(n).frame.maxY <= list.frame.maxY - 27 }
        func set(_ n: Int) {                                                                // the selected row takes scene 1 (two taps), and the selection moves on
            tile(1).tap(); until("row \(n): the first tap previews: \(value(tile(1)))", 5) { self.value(tile(1)).contains("previewing") }
            tile(1).tap(); until("row \(n) has its scene and the selection has moved on: \(value(row(n))) / \(value(sel))", 5) { self.value(row(n)).hasPrefix("scene 1") && self.value(sel) == "row \(n + 1)" }
        }
        XCTAssertFalse(clear(10), "row 10 starts below the list's foot: \(row(10).frame) in \(list.frame)")
        need(row(9), "row 9").tap(); until("row 9 is selected") { self.value(sel) == "row 9" }
        func shown(_ n: Int, _ what: String) { let end = Date().addingTimeInterval(3); while !clear(n), Date() < end { Thread.sleep(forTimeInterval: 0.1) }; XCTAssertTrue(clear(n), "\(what): row \(row(n).frame) in list \(list.frame)") }   // the frames as they are AFTER the wait
        set(9); shown(10, "row 10 is brought into view, clear of the fade")
        set(10); shown(11, "…and row 11 after it")
        // the ribbon: a tap on a segment brings ITS row into view (it brought the row of the request before)
        need(el(app, "seq.ribbon.1"), "row 1's ribbon segment").tap()
        until("row 1 is selected") { self.value(sel) == "row 1" }; shown(1, "row 1 is back in view")
        XCTAssertFalse(clear(10), "…so row 10 is off the foot again: \(row(10).frame)")
        need(el(app, "seq.ribbon.10"), "row 10's ribbon segment").tap()
        until("row 10 is selected") { self.value(sel) == "row 10" }; shown(10, "row 10's segment brings row 10 into view, clear of the fade")
    }
    /// SEQ v2 §1.4, §1.8 (with the page): play from here starts the sequence from the selected row; armed, no row can be selected; a tap on the grid during a take loads the scene and the take
    /// records it; closing the editor does not end the take.
    func testPlayFromHereAndATakeWithTheEditorOpen() {
        let app = openWithTwoScenes()
        openEditor(app)
        let row1 = need(el(app, "seq.row.1"), "row 1"), row2 = need(el(app, "seq.row.2"), "row 2"), sel = need(el(app, "seq.editor.row"), "the inspector's ROW")
        row2.tap(); until("row 2 is selected") { self.value(sel) == "row 2" }
        need(el(app, "seq.editor.play"), "play from here").tap()
        until("SEQ is on and row 2 plays from the next bar line: \(value(row2))", 4) { self.value(self.el(app, "seq.run")) == "on" && self.value(row2).contains(", playing") }
        XCTAssertFalse(value(row1).contains("playing"), value(row1))
        el(app, "seq.grid.close").tap(); until("deselected") { self.value(sel) == "none" }
        let rec = need(el(app, "seq.rec"), "REC, with the editor open and no row selected")
        rec.tap(); XCTAssertEqual(value(rec), "on")
        row1.tap(); Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(value(sel), "none", "armed: no row is selected")
        Thread.sleep(forTimeInterval: 2.4)                                                 // the take's first line
        el(app, "seq.grid.1").tap()
        until("the take's rows show in the editor: \(value(row1)) | \(value(row2))", 5) { self.value(row2).hasSuffix(", recording") && !self.value(row1).contains("recording") && self.value(row1) != "empty" }
        shot(app, "seq-mode-take")
        el(app, "seq.editor.back").tap()
        until("closing the editor does not end the take") { !self.el(app, "seq.editor.back").exists && self.value(rec) == "on" }
        rec.tap(); XCTAssertEqual(value(rec), "off")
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
    /// Portrait shots of SEQ mode (the simulator's landscape screenshot is cut off at the right, where the panels are): the tab with no sequence, playing with a jump waiting, the editor with a row
    /// selected, choosing a next, and a take.
    func testPortraitSeqShots() {
        XCUIDevice.shared.orientation = .portrait
        let app = openWithTwoScenes()
        need(el(app, "emitterTab.seq"), "the SEQ tab").tap(); need(el(app, "seq.build"), "BUILD"); shot(app, "portrait-seq-empty")
        el(app, "seq.build").tap()
        until("row 1 plays", 6) { self.el(app, "seq.now").label == "Playing row 1" }
        el(app, "seq.pad.2").tap(); shot(app, "portrait-seq-playing")
        need(el(app, "seq.edit"), "EDIT").tap()
        need(el(app, "seq.row.1"), "row 1").tap(); Thread.sleep(forTimeInterval: 0.5)
        need(el(app, "seq.play.3"), "lane 2's PLAY").tap(); need(el(app, "seq.out.1.3"), "a token").tap(); Thread.sleep(forTimeInterval: 0.4); shot(app, "portrait-seq-mode")
        need(el(app, "seq.editor.next"), "NEXT").tap(); Thread.sleep(forTimeInterval: 0.3); shot(app, "portrait-seq-mode-next")
        el(app, "seq.editor.next").tap(); el(app, "seq.grid.close").tap()
        need(el(app, "seq.rec"), "REC").tap(); Thread.sleep(forTimeInterval: 2.6); shot(app, "portrait-seq-mode-take")
        el(app, "seq.rec").tap()
    }
    /// Paul 2026-12-21: with REVERT on and the host running, the REVERT button carries the playing slot's countdown bar. The picture is the proof (the bar is not in VoiceOver's tree).
    func testRevertCountsDownOnItsButton() {
        XCUIDevice.shared.orientation = .portrait
        let app = open()
        slot(app, 1).press(forDuration: 0.9); wait(app, 1, "playing", "captured")
        let revert = app.descendants(matching: .any).matching(identifier: "scenes.revert").firstMatch
        for want in ["every bar", "every 2 bars", "every 4 bars"] { revert.tap(); XCTAssertEqual(value(revert), want) }
        shot(app, "scenes-revert-stopped")
        app.buttons["Play"].tap(); need(app.buttons["Stop"], "playing")
        Thread.sleep(forTimeInterval: 3.2); shot(app, "scenes-revert-counting-1")
        Thread.sleep(forTimeInterval: 2.0); shot(app, "scenes-revert-counting-2")
        XCTAssertEqual(value(revert), "every 4 bars", "the bar changes nothing REVERT says")
    }
    func testPortraitShot() { XCUIDevice.shared.orientation = .portrait; let app = open(); slot(app, 1).press(forDuration: 0.9); slot(app, 6).press(forDuration: 0.9); riff(app, 1).tap(); wait(app, 6, "playing, edited", "edited"); shot(app, "scenes-portrait") }
}
