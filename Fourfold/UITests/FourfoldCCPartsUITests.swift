//  FourfoldCCPartsUITests.swift — CC PARTS (Docs/ferry-cc-parts.md) §8 test 16 on the real page, with §6.6's rows and §7's words as VoiceOver hears them: the picker opens from FROM and from the trace, the tile in
//  use is the selected one (auto FROM included), a pick is ONE undo step, FROM and back close it and change nothing, a VALUE tap is one step, and a row says its slot's part.
//  It rides on the undo audit's probe (`FourfoldUndoAuditTests`: `launch`, `settled`, `undo`, `redo`). Pictures of the rows, the page and the picker are attached; `FF_CC_APPEARANCE=1` launches the app in LIGHT.

import XCTest

extension FourfoldUndoAuditTests {
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "ccparts-\(name)"; a.lifetime = .keepAlways; add(a)
    }
    func testCCParts_ThePickerPicksInOneStepAndFromAndBackChangeNothing() {
        let light = ProcessInfo.processInfo.environment["FF_CC_APPEARANCE"] == "1"
        app = XCUIApplication(); app.launchArguments = ["--fresh", "--undo-probe", "--poly-control", "-fourfold.appearance", light ? "1" : "0"]; app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let euclid = app.buttons["Euclid"].firstMatch
        if euclid.waitForExistence(timeout: 10) { euclid.tap() }
        let base = settled()
        app.buttons["C C emitters"].firstMatch.tap()
        func slot() -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Output A, CC '")).firstMatch }
        XCTAssertTrue(slot().waitForExistence(timeout: 3), "output A's first slot")
        XCTAssertTrue(slot().label.hasSuffix(", lane 1, off"), "a row is spoken as built until its slot is on a stack or a kit: \(slot().label)")
        slot().tap(); let on = settled(); XCTAssertEqual(on.undo, base.undo + 1)
        slot().press(forDuration: 0.8); XCTAssertTrue(app.el("HIGH").waitForExistence(timeout: 3), "the slot's own page"); let paged = settled()
        XCTAssertEqual(paged.undo, on.undo, "opening its page is not a step")
        shot("page")

        // FROM: the lane chip and the part's name; auto FROM is the first part of the lane the routing gives
        let from = app.descendants(matching: .any).matching(identifier: "cc.from").firstMatch
        XCTAssertTrue(from.waitForExistence(timeout: 3)); XCTAssertEqual(from.label, "From lane 1 riff")
        func tile(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch }
        // the VALUE row: six segments on MELODIC, VEL and GATE spoken in full ("Velocity" is a lane tab's name too, so a segment is asked for by its own identifier)
        func value(_ word: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "cc.value.\(word)").firstMatch }
        for (word, spoken) in [("HITS", "HITS"), ("RIFF", "RIFF"), ("VEL", "Velocity"), ("GATE", "Gate"), ("PING", "PING"), ("CLIMB", "CLIMB")] { XCTAssertTrue(value(word).exists, "VALUE has \(word)"); XCTAssertEqual(value(word).label, spoken) }

        // open from FROM: eight tiles in place of the trace, VALUE and every control; the tile in use is selected
        from.tap(); XCTAssertTrue(tile("Lane 1 riff").waitForExistence(timeout: 3), "the picker")
        for lane in 1...4 { for part in ["riff", "stack"] { XCTAssertTrue(tile("Lane \(lane) \(part)").exists, "tile lane \(lane) \(part)") } }
        XCTAssertTrue(tile("Lane 1 riff").isSelected, "the tile in use is lit, auto included"); XCTAssertFalse(tile("Lane 1 stack").isSelected); XCTAssertFalse(tile("Lane 3 riff").isSelected)
        XCTAssertFalse(app.el("HIGH").exists, "the picker stands in place of the controls"); XCTAssertFalse(value("VEL").exists, "…and of VALUE")
        shot("picker")
        // FROM closes it and changes nothing
        from.tap(); XCTAssertTrue(app.el("HIGH").waitForExistence(timeout: 3)); var s = settled()
        XCTAssertEqual(s.undo, paged.undo, "FROM closed the picker: no step"); XCTAssertEqual(from.label, "From lane 1 riff")
        // open from the trace (spoken as FROM is); back closes it, changes nothing, and stays on the slot's page
        let trace = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'From lane 1 riff' AND identifier != 'cc.from'")).firstMatch
        XCTAssertTrue(trace.exists, "the trace says where the slot's hits come from"); trace.tap()
        XCTAssertTrue(tile("Lane 2 stack").waitForExistence(timeout: 3), "the picker, from the trace")
        app.el("Back to CC").tap(); XCTAssertTrue(app.el("HIGH").waitForExistence(timeout: 3), "back closed the picker and kept the page"); s = settled()
        XCTAssertEqual(s.undo, paged.undo, "back closed the picker: no step"); XCTAssertEqual(from.label, "From lane 1 riff")

        // a pick: that lane and part, the picker closes, ONE undo step
        from.tap(); XCTAssertTrue(tile("Lane 3 stack").waitForExistence(timeout: 3)); tile("Lane 3 stack").tap()
        XCTAssertTrue(app.el("HIGH").waitForExistence(timeout: 3), "a pick closes the picker"); let picked = settled()
        XCTAssertEqual(picked.undo, paged.undo + 1, "a pick is ONE undo step: \(picked.raw)"); XCTAssertTrue(picked.consistent, picked.raw); XCTAssertEqual(from.label, "From lane 3 stack")
        XCTAssertTrue(value("STACK").exists, "RIFF reads STACK while FROM is on a stack"); XCTAssertEqual(value("STACK").label, "Stack"); XCTAssertFalse(value("RIFF").exists)
        from.tap(); XCTAssertTrue(tile("Lane 3 stack").waitForExistence(timeout: 3)); XCTAssertTrue(tile("Lane 3 stack").isSelected); XCTAssertFalse(tile("Lane 1 riff").isSelected); from.tap()
        // a VALUE tap: one step
        XCTAssertTrue(value("VEL").waitForExistence(timeout: 3)); value("VEL").tap(); let vel = settled()
        XCTAssertEqual(vel.undo, picked.undo + 1, "a VALUE tap is ONE undo step: \(vel.raw)"); XCTAssertTrue(value("VEL").isSelected); XCTAssertFalse(value("STACK").isSelected)
        XCTAssertTrue(app.el("TO").exists || app.buttons["REST"].firstMatch.exists, "TO shows for VEL as it does for RIFF")
        shot("page-stack-vel")
        // the rows say the part
        app.el("Back to CC").tap(); XCTAssertTrue(slot().waitForExistence(timeout: 3))
        XCTAssertTrue(slot().label.hasSuffix(", lane 3 stack, on"), "the row: \(slot().label)")
        shot("rows")
        // undo takes the VALUE tap back, then the pick
        undo(); _ = settled(); undo(); let back = settled()
        XCTAssertEqual(back.undo, paged.undo); XCTAssertTrue(slot().label.hasSuffix(", lane 1, on"), "\u{21B6} \u{00D7}2: \(slot().label)")
        redo(); redo(); let again = settled()
        XCTAssertTrue(slot().label.hasSuffix(", lane 3 stack, on"), "\u{21B7} \u{00D7}2: \(slot().label)"); XCTAssertTrue(again.consistent, again.raw); XCTAssertEqual(again.resyncs, 0, again.raw)
    }
}
