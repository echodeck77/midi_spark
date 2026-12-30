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
    /// Amendment 1 §3.5: pictures of the rows, a slot's page and the picker, MELODIC and DRUM, to be LOOKED AT. `FF_CC_WINDOW=730x594` frames the page as a host's window of that size has it (COMPACT: the three
    /// narrowest are 730x594, 800x600 and 834x600); without it the page is the iPad's own. `FF_CC_APPEARANCE=1` is LIGHT. It judges only that what it taps is there.
    func testCCParts_Pictures() {
        let env = ProcessInfo.processInfo.environment, light = env["FF_CC_APPEARANCE"] == "1", window = env["FF_CC_WINDOW"] ?? ""
        let tag = "\(window.isEmpty ? "full" : window)-\(light ? "light" : "dark")"
        func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "ccpic-\(tag)-\(name)"; a.lifetime = .keepAlways; add(a) }
        func need(_ e: XCUIElement, _ what: String) -> Bool { if e.waitForExistence(timeout: 5) { return true }; XCTFail("\(tag): not found: \(what)"); return false }
        for drum in [false, true] {
            app = XCUIApplication()
            app.launchArguments = ["--fresh", "-fourfold.appearance", light ? "1" : "0"] + (window.isEmpty ? [] : ["--window-size=\(window)", "-fourfold.compactMode", "always"])
            app.launch(); XCUIDevice.shared.orientation = .landscapeLeft
            _ = app.buttons["Presets"].waitForExistence(timeout: 15); Thread.sleep(forTimeInterval: 1.5)
            let mode = drum ? "drum" : "melodic"
            if drum { guard need(app.buttons["Drum"].firstMatch, "the DRUM switch") else { continue }; app.buttons["Drum"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.8) }
            let tab = ["C C emitters", "CC"].map { app.buttons[$0].firstMatch }.first { $0.exists }
            guard let tab else { XCTFail("\(tag) \(mode): the CC tab was not found"); continue }
            tab.tap(); Thread.sleep(forTimeInterval: 0.8)
            func slot() -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Output A, CC '")).firstMatch }
            func value(_ word: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "cc.value.\(word)").firstMatch }
            guard need(slot(), "output A's first slot") else { continue }
            slot().tap(); Thread.sleep(forTimeInterval: 0.4)
            slot().press(forDuration: 0.8)
            guard need(app.el("HIGH"), "the slot's page") else { continue }
            if !drum, need(value("RIFF"), "VALUE RIFF") { value("RIFF").tap(); Thread.sleep(forTimeInterval: 0.6) }      // (a slot of the old order on RIFF: the eight rank lines)
            shot("\(mode)-1-page")
            let from = app.descendants(matching: .any).matching(identifier: "cc.from").firstMatch
            guard need(from, "FROM") else { continue }
            from.tap(); Thread.sleep(forTimeInterval: 0.6)
            let tile = app.buttons.matching(NSPredicate(format: "label == %@", drum ? "Lane 1 kit" : "Lane 1 stack")).firstMatch
            guard need(tile, "the picker's tile") else { continue }
            shot("\(mode)-2-picker")
            tile.tap(); Thread.sleep(forTimeInterval: 0.6)
            if need(value("VEL"), "VALUE VEL") { value("VEL").tap(); Thread.sleep(forTimeInterval: 0.6) }                // (the four level lines; on a KIT the drums' note numbers)
            shot("\(mode)-3-page-second-part-vel")
            if need(value("CLIMB"), "VALUE CLIMB") { value("CLIMB").tap(); Thread.sleep(forTimeInterval: 0.6); shot("\(mode)-4-page-climb-all-controls") }   // (HOLD under 100, a ramp, CLIMB: every control shows)
            app.el("Back to CC").tap(); Thread.sleep(forTimeInterval: 1)
            shot("\(mode)-5-rows")
            app.terminate()
        }
    }

    /// CC GRAPH ON THE GRID (Paul 2026-12-29): on the page on its side the graph of a slot's page stands on the eight columns of the grid above it (`euclideousCCPageLayout(columns:)`; the frames are pinned by
    /// `CCPartsPageTests`). Here: the real page with the VEL and GATE grids above a slot on VEL, in a picture, and the graph's frame against the VALUE row's, which keeps the page's own edges.
    func testCCGraphOnTheGrid_Picture() {
        func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "ccgraph-\(name)"; a.lifetime = .keepAlways; add(a) }
        app = XCUIApplication(); app.launchArguments = ["--fresh", "-fourfold.appearance", "0"]
        app.launch(); XCUIDevice.shared.orientation = .landscapeLeft
        _ = app.buttons["Presets"].waitForExistence(timeout: 15); Thread.sleep(forTimeInterval: 1.5)
        let grids = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] 'Velocity and gate' OR label ==[c] 'VEL/GATE'")).firstMatch
        XCTAssertTrue(grids.waitForExistence(timeout: 5), "the grid panel's VEL/GATE tab"); grids.tap(); Thread.sleep(forTimeInterval: 0.6)
        guard let tab = ["C C emitters", "CC"].map({ app.buttons[$0].firstMatch }).first(where: { $0.exists }) else { return XCTFail("the CC tab was not found") }
        tab.tap(); Thread.sleep(forTimeInterval: 0.8)
        let slot = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Output A, CC '")).firstMatch
        XCTAssertTrue(slot.waitForExistence(timeout: 5), "output A's first slot"); slot.tap(); Thread.sleep(forTimeInterval: 0.4); slot.press(forDuration: 0.8)
        XCTAssertTrue(app.el("HIGH").waitForExistence(timeout: 5), "the slot's page")
        func value(_ word: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "cc.value.\(word)").firstMatch }
        XCTAssertTrue(value("VEL").waitForExistence(timeout: 5)); value("VEL").tap(); Thread.sleep(forTimeInterval: 0.8)
        let graph = app.descendants(matching: .any).matching(identifier: "cc.graph").firstMatch
        XCTAssertTrue(graph.waitForExistence(timeout: 5), "the graph")
        let g = graph.frame, first = value("HITS").frame, last = value("CLIMB").frame
        print("CC GRAPH on the page: graph \(g) VALUE row \(first.minX)…\(last.maxX)")
        // the grid's label column is to the graph's left (34 on this page: column 1 at 52 of the tab's body, the tile 6 before it, the page's edge at 12) and its last column ends 12 past the page's controls
        XCTAssertEqual(g.minX - first.minX, 34, accuracy: 1.5, "the graph's leading edge"); XCTAssertEqual(g.maxX - last.maxX, 18, accuracy: 1.5, "the graph's trailing edge")
        shot("1-stopped")
        app.el("Back to CC").tap(); Thread.sleep(forTimeInterval: 0.6)
    }
}
