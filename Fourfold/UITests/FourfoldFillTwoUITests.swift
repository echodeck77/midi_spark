//  FourfoldFillTwoUITests.swift — FILL TWO (ferry, Paul 2026-12-19) through the glass of the real app: the two rows of bar cells, the 1 / 2 labels and the
//  control rows that follow them (§3–§5; the ferry's tests 2, 10 and 13 where a tap is the thing under test). Elements are found by what VoiceOver speaks.
//  AMENDMENT 1 (2026-12-20): the labels are full-width row TABS, a bar tap also picks its row for editing (§4), FILL sits over LOOP, and the light appearance.

import XCTest

final class FourfoldFillTwoUITests: XCTestCase {
    var app: XCUIApplication!
    override func setUp() { continueAfterFailure = true }

    private func el(_ label: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch }
    private func probe() -> UndoProbeReading {
        Thread.sleep(forTimeInterval: 0.6)
        return UndoProbeReading((app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch.value as? String) ?? "no probe")
    }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func openFill(drum: Bool = false, portrait: Bool = false, autoplay: Bool = false) {
        app = XCUIApplication(); app.launchArguments = ["--fresh", "--undo-probe"] + (autoplay ? ["--autoplay"] : []); app.launch()
        XCUIDevice.shared.orientation = portrait ? .portrait : .landscapeLeft
        Thread.sleep(forTimeInterval: 1.5)
        if drum {
            let mode = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
            let d = mode.waitForExistence(timeout: 3) ? mode.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch
            need(d, "the DRUM mode switch").tap(); Thread.sleep(forTimeInterval: 1.2)
        }
        need(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Fill' OR label BEGINSWITH 'Fill, all' OR label BEGINSWITH 'Fill, lane'")).firstMatch, "the strip's FILL tab").tap()
        Thread.sleep(forTimeInterval: 1.2)
    }

    func testBarTapsInEitherRowTheLabelsAndTheControlsOnAMelodicLane() {
        openFill()
        let p0 = probe()
        // a session with no second fill: row 2 is there and empty, and the controls edit fill 1
        need(el("Fill 1, bar 4, off"), "row 1's cell for bar 4"); need(el("Fill 2, bar 4, off"), "row 2's cell for bar 4")
        XCTAssertTrue(need(el("Edit fill 1"), "the label 1").isSelected); XCTAssertFalse(need(el("Edit fill 2"), "the label 2").isSelected)
        shot("fill-two-1-empty")
        // a tap in row 1 lights that bar for fill 1 only
        el("Fill 1, bar 4, off").tap()
        need(el("Fill 1, bar 4, on"), "bar 4 lit for fill 1"); need(el("Fill 2, bar 4, off"), "row 2 untouched")
        let p1 = probe(); XCTAssertEqual(p1.undo, p0.undo + 1, "a cell tap is one undo step: \(p1.raw)")
        XCTAssertTrue(el("Edit fill 1").isSelected, "a row 1 tap with fill 1 edited leaves fill 1 edited")
        // AMENDMENT 1 §4.1 (test 5): a tap in row 2 lights that bar for fill 2 — nothing to switch first — AND makes fill 2 the edited fill; the controls show it
        el("Fill 2, bar 8, off").tap()
        need(el("Fill 2, bar 8, on"), "bar 8 lit for fill 2"); need(el("Fill 1, bar 8, off"), "row 1 untouched")
        XCTAssertTrue(el("Edit fill 2").isSelected, "a bar tap makes its row the edited fill"); XCTAssertFalse(el("Edit fill 1").isSelected)
        XCTAssertTrue(need(el("Fill 2 speed, times one"), "the control rows now show fill 2").isSelected)
        XCTAssertEqual(value(el("Edit fill 2")), "in use"); XCTAssertEqual(value(el("Edit fill 1")), "in use")
        let p2 = probe(); XCTAssertEqual(p2.undo, p1.undo + 1, "the first row 2 tap is ONE step — neither creating fill 2 nor the switch is a step of its own: \(p2.raw)"); XCTAssertTrue(p2.consistent, p2.raw)
        // AMENDMENT 1 §4.2 (test 6): undo takes back exactly that tap — the bar — and leaves the edited fill where it is; fill 2 stays (its row keeps working); then the row 1 tap
        app.buttons["Undo"].tap(); need(el("Fill 2, bar 8, off"), "undo unlights the row 2 bar"); need(el("Fill 1, bar 4, on"), "…and only that")
        XCTAssertTrue(el("Edit fill 2").isSelected, "undoing the tap leaves the edited fill on 2")
        app.buttons["Undo"].tap(); need(el("Fill 1, bar 4, off"), "a second undo takes the row 1 tap back")
        XCTAssertTrue(el("Edit fill 2").isSelected, "undoing a row 1 tap does not move the edited fill either")
        app.buttons["Redo"].tap(); app.buttons["Redo"].tap()
        need(el("Fill 1, bar 4, on"), "redo"); need(el("Fill 2, bar 8, on"), "redo")
        XCTAssertTrue(el("Edit fill 2").isSelected, "redo likewise")
        // two quick taps are two steps (decision B); the edited fill follows the last one
        let before = probe()
        el("Fill 1, bar 2, off").tap(); el("Fill 2, bar 2, off").tap()
        let after = probe(); XCTAssertEqual(after.undo, before.undo + 2, "two taps in quick succession are two undo steps: \(after.raw)")
        XCTAssertTrue(el("Edit fill 2").isSelected)
        // a bar lit in both rows: stopped, the cycle is 0 — fill 1 plays it, fill 2 waits. The reverse of test 5: a row 1 tap with fill 2 edited edits fill 1
        el("Fill 1, bar 8, off").tap()
        XCTAssertTrue(el("Edit fill 1").isSelected, "a row 1 tap makes fill 1 the edited fill"); XCTAssertFalse(el("Edit fill 2").isSelected)
        XCTAssertEqual(value(need(el("Fill 1, bar 8, on"), "bar 8 lit in row 1")), "fill plays"); XCTAssertEqual(value(el("Fill 2, bar 8, on")), "waiting")
        XCTAssertEqual(value(el("Fill 1, bar 4, on")), "fill plays"); XCTAssertEqual(value(el("Fill 2, bar 2, on")), "waiting")
        shot("fill-two-2-both-rows")
        // the controls show fill 1 and say so; an edit there leaves fill 2 alone
        need(el("Fill 1 speed, times four"), "fill 1's SPEED ×4 segment").tap()
        XCTAssertTrue(need(el("Fill 1 speed, times four"), "×4").isSelected)
        need(el("Fill 1 break, off"), "fill 1's BREAK").tap(); need(el("Fill 1 break, on"), "BREAK on for fill 1")
        // the tab 2 switches every control row to fill 2 — it started as fill 1 was when it was created (×1, no BREAK)
        let switchBefore = probe()
        el("Edit fill 2").tap()
        XCTAssertTrue(need(el("Edit fill 2"), "the tab 2").isSelected); XCTAssertFalse(el("Edit fill 1").isSelected)
        XCTAssertEqual(probe().undo, switchBefore.undo, "switching the fill being edited is not an undo step")
        // AMENDMENT 1 test 7: …and it changes no bar
        for c in ["Fill 1, bar 4, on", "Fill 1, bar 2, on", "Fill 1, bar 8, on", "Fill 2, bar 8, on", "Fill 2, bar 2, on", "Fill 1, bar 1, off", "Fill 2, bar 1, off"] { need(el(c), "\(c) — a tab tap changes no bar") }
        // AMENDMENT 1 test 1, through the glass: two wide tabs at the left of their rows, FILL over LOOP at the right
        let tab1 = el("Edit fill 1").frame, tab2 = el("Edit fill 2").frame, c11 = el("Fill 1, bar 1, off").frame, c21 = el("Fill 2, bar 1, off").frame
        let fillTile = need(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Fill, on' OR label == 'Fill, off'")).firstMatch, "the FILL tile").frame
        let loopTile = need(el("Fill loop, 8 bars"), "the LOOP tile").frame
        XCTAssertLessThan(tab1.maxX, c11.minX); XCTAssertLessThan(tab1.maxY, tab2.minY, "tab 1 is above tab 2"); XCTAssertEqual(tab1.minX, tab2.minX, accuracy: 0.5)
        XCTAssertEqual(tab1.width / loopTile.width, 52.0 / 43.0, accuracy: 0.03, "a tab is 52 wide where LOOP is 43"); XCTAssertEqual(tab1.height / fillTile.height, 29.0 / 33.5, accuracy: 0.03)
        XCTAssertLessThan(fillTile.maxY, loopTile.minY, "FILL sits above LOOP"); XCTAssertEqual(fillTile.minX, loopTile.minX, accuracy: 0.5); XCTAssertEqual(fillTile.height, loopTile.height, accuracy: 0.5)
        XCTAssertGreaterThan(fillTile.minX, el("Fill 1, bar 8, on").frame.maxX, "the right column is past the last bar")
        // AMENDMENT 1 test 3: the edited row's frame takes no touches — "a tap on it between cells reaches nothing new". The gap between tab 2 and row 2's
        // first cell is 3 pt, inside iOS's touch slop for the neighbouring cell, so the proof is the SAME tap with the frame there (fill 2 edited) and
        // without it (fill 1 edited): it does exactly the same thing both times.
        func gapTap() -> (steps: Int, toggledBar1: Bool) {
            let before = probe(), was = el("Fill 2, bar 1, on").exists
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: (tab2.maxX + c21.minX) / 2, dy: tab2.midY)).tap()
            let after = probe()
            return (after.undo - before.undo, el("Fill 2, bar 1, on").exists != was)
        }
        let withFrame = gapTap()
        el("Edit fill 1").tap(); XCTAssertTrue(el("Edit fill 1").isSelected)   // the frame is now behind row 1; row 2 has none
        let withoutFrame = gapTap()
        XCTAssertEqual(withFrame.steps, withoutFrame.steps, "the frame takes no touches: the same tap is the same number of undo steps with and without it")
        XCTAssertEqual(withFrame.toggledBar1, withoutFrame.toggledBar1, "…and does the same to the nearest bar")
        print("FILLTWO-GAPTAP with frame \(withFrame) · without \(withoutFrame)")
        el("Edit fill 2").tap(); XCTAssertTrue(el("Edit fill 2").isSelected)
        XCTAssertTrue(need(el("Fill 2 speed, times one"), "fill 2's SPEED ×1 segment").isSelected, "fill 2 kept the speed it was created with")
        XCTAssertFalse(el("Fill 2 speed, times four").isSelected); need(el("Fill 2 break, off"), "fill 2's BREAK is its own")
        // (the other three lanes' tabs still show — and speak — fill 1: the switch is per lane)
        el("Fill 2 speed, times two").tap(); XCTAssertTrue(el("Fill 2 speed, times two").isSelected)
        need(el("Fill 2 land, off"), "fill 2's LAND").tap(); need(el("Fill 2 land, on"), "LAND on for fill 2")
        shot("fill-two-3-editing-fill-2")
        // …and back: fill 1 is as it was left
        el("Edit fill 1").tap()
        XCTAssertTrue(need(el("Fill 1 speed, times four"), "×4").isSelected); need(el("Fill 1 break, on"), "fill 1's BREAK still on"); need(el("Fill 1 land, off"), "fill 1's LAND still off")
        // the bars did not move while the controls were switched
        need(el("Fill 1, bar 4, on"), "row 1"); need(el("Fill 2, bar 8, on"), "row 2")
        // AMENDMENT 1 test 8: FILL toggles and LOOP cycles from their new frames, each one undo step, as built
        let tiles = probe()
        need(el("Fill, on"), "the FILL tile, on").tap(); need(el("Fill, off"), "FILL off"); XCTAssertEqual(probe().undo, tiles.undo + 1, "FILL is one undo step")
        el("Fill, off").tap(); need(el("Fill, on"), "FILL on again")
        el("Fill loop, 8 bars").tap(); need(el("Fill loop, 16 bars"), "LOOP 16"); need(el("Fill 2, bar 16, off"), "sixteen bars in each row")
        el("Fill loop, 16 bars").tap(); need(el("Fill loop, 4 bars"), "LOOP 4"); XCTAssertFalse(el("Fill 1, bar 8, on").exists, "four bars shown")
        el("Fill loop, 4 bars").tap(); need(el("Fill loop, 8 bars"), "LOOP 8 again"); need(el("Fill 1, bar 8, on"), "bar 8 is still lit")
        XCTAssertTrue(el("Edit fill 1").isSelected, "FILL and LOOP do not move the edited fill")
        let end = probe(); XCTAssertTrue(end.consistent, "the page, the document and the engine agree: \(end.raw)"); XCTAssertEqual(end.resyncs, p0.resyncs, end.raw)
        // a preset loaded: the tab shows fill 1 again
        el("Edit fill 2").tap(); XCTAssertTrue(el("Edit fill 2").isSelected)
        app.buttons["Presets"].tap()
        let row = app.buttons["NEW, factory preset"].exists ? app.buttons["NEW, factory preset"] : app.buttons.matching(NSPredicate(format: "label ENDSWITH ', factory preset'")).firstMatch
        need(row, "a factory preset row").tap(); Thread.sleep(forTimeInterval: 1.0)
        if !el("Edit fill 1").exists { need(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Fill' OR label BEGINSWITH 'Fill, all' OR label BEGINSWITH 'Fill, lane'")).firstMatch, "the FILL tab").tap(); Thread.sleep(forTimeInterval: 0.8) }
        XCTAssertTrue(need(el("Edit fill 1"), "the label 1 after a load").isSelected, "after a load the controls edit fill 1")
    }

    func testADrumLanesLitDrumsAndLandFollowTheShownFill() {
        openFill(drum: true)
        need(el("Fill 1, bar 4, off"), "row 1").tap(); need(el("Fill 2, bar 6, off"), "row 2").tap()
        XCTAssertTrue(need(el("Edit fill 2"), "the tab 2").isSelected, "AMENDMENT 1 §4.1: the row 2 tap made fill 2 the edited fill")
        el("Edit fill 1").tap()
        // fill 1: slot 3 off, LAND on
        need(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Fill 1 drum 3'")).firstMatch, "fill 1's slot 3 tile").tap()
        need(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Fill 1 land'")).firstMatch, "fill 1's LAND tile").tap()
        func tile(_ prefix: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch }
        XCTAssertEqual(value(tile("Fill 1 drum 3")), "off"); XCTAssertEqual(value(tile("Fill 1 land")), "on")
        shot("fill-two-drum-1-fill-1")
        // fill 2 has its own: created before those edits, so every slot lit and LAND off
        el("Edit fill 2").tap()
        XCTAssertEqual(value(need(tile("Fill 2 drum 3"), "fill 2's slot 3 tile")), "on"); XCTAssertEqual(value(tile("Fill 2 land")), "off")
        tile("Fill 2 drum 1").tap(); XCTAssertEqual(value(tile("Fill 2 drum 1")), "off")
        // the POOL pop-up's row labels follow the shown fill; its note selectors are the shared pool's
        need(el("Fill pool"), "the POOL button").tap(); Thread.sleep(forTimeInterval: 1.0)
        need(el("Fill drum 2 source"), "the pop-up's shared source switch")
        shot("fill-two-drum-2-popup-fill-2")
        need(el("Close"), "the pop-up's close button").tap(); Thread.sleep(forTimeInterval: 0.6)
        el("Edit fill 1").tap()
        XCTAssertEqual(value(tile("Fill 1 drum 3")), "off"); XCTAssertEqual(value(tile("Fill 1 drum 1")), "on", "fill 1's lit drums were not touched"); XCTAssertEqual(value(tile("Fill 1 land")), "on")
        XCTAssertTrue(probe().consistent)
    }

    /// AMENDMENT 1 test 4 — the light appearance (a launch argument; dev builds): the tabs and the row frame, with each fill edited in turn. The pictures are
    /// attached; the tokens behind them are pinned in FillTwoTabTests.
    func testTheTabsAndTheRowFrameInTheLightAppearance() {
        app = XCUIApplication(); app.launchArguments = ["--fresh", "-fourfold.appearance", "1"]; app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 1.5)
        need(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Fill' OR label BEGINSWITH 'Fill, all' OR label BEGINSWITH 'Fill, lane'")).firstMatch, "the strip's FILL tab").tap()
        Thread.sleep(forTimeInterval: 1.2)
        need(el("Fill 1, bar 4, off"), "row 1").tap(); need(el("Fill 1, bar 8, off"), "row 1").tap()
        XCTAssertTrue(need(el("Edit fill 1"), "the tab 1").isSelected)
        shot("fill-two-light-1-editing-fill-1")
        need(el("Fill 2, bar 8, off"), "row 2").tap()
        XCTAssertTrue(el("Edit fill 2").isSelected); XCTAssertFalse(el("Edit fill 1").isSelected)
        shot("fill-two-light-2-editing-fill-2")
        el("Edit fill 1").tap(); XCTAssertTrue(el("Edit fill 1").isSelected)
        // AMENDMENT 1 §5.3: the order the accessibility tree lists lane 1's roll row in (recorded; VoiceOver by ear is owed to the device)
        // ONE snapshot of the tree, walked here: asking element by element (a hundred-odd queries) floods the simulator's logger, which then takes the app down.
        func collect(_ node: XCUIElementSnapshot, into out: inout [String]) {
            if node.label.hasPrefix("Fill") || node.label.hasPrefix("Edit fill") { out.append(node.label) }
            for child in node.children { collect(child, into: &out) }
        }
        var all: [String] = []
        if let tree = try? app.snapshot() { collect(tree, into: &all) }
        let order = all.prefix(40).joined(separator: " | ")
        print("FILLTWO-AXORDER \(order)")
        let note = XCTAttachment(string: order); note.name = "fill-two-ax-order"; note.lifetime = .keepAlways; add(note)
        func at(_ prefix: String) -> Int { all.firstIndex { $0.hasPrefix(prefix) } ?? -1 }
        let want = ["Edit fill 1", "Fill 1, bar 1,", "Fill 1, bar 8,", "Edit fill 2", "Fill 2, bar 1,", "Fill 2, bar 8,", "Fill, o", "Fill loop,", "Fill 1 speed,"]
        let places = want.map(at)
        XCTAssertFalse(places.contains(-1), "every roll-row element is in the tree: \(places)")
        XCTAssertEqual(places, places.sorted(), "tab 1, row 1's cells, tab 2, row 2's cells, FILL, LOOP, then the control rows — \(zip(want, places).map { "\($0) @\($1)" })")
    }

    /// Playing (the demo's held chord and transport), in portrait: both rows with their predicted notes, a bar that alternates, the playhead and the progress line.
    func testTheTabPlayingInPortrait() {
        openFill(portrait: true, autoplay: true)
        func cell(_ prefix: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch }
        for c in ["Fill 1, bar 3, off", "Fill 2, bar 5, off", "Fill 1, bar 8, off", "Fill 2, bar 8, off"] { need(cell(c), c).tap() }
        need(cell("Fill 1, bar 8, on"), "bar 8 in row 1"); need(cell("Fill 2, bar 8, on"), "bar 8 in row 2")
        el("Edit fill 1").tap()   // AMENDMENT 1 §4.1: the last bar tap was in row 2, so the controls showed fill 2
        need(cell("Fill 1 speed, times four"), "fill 1's SPEED ×4").tap()
        el("Edit fill 2").tap()
        need(cell("Fill 2 speed, times two"), "fill 2's SPEED ×2").tap(); need(cell("Fill 2 order, reverse"), "fill 2's ORDER REV").tap(); need(cell("Fill 2 break, off"), "fill 2's BREAK").tap()
        Thread.sleep(forTimeInterval: 2.5)
        shot("fill-two-playing-portrait")
        let values = Set(["Fill 1, bar 8, on", "Fill 2, bar 8, on"].map { value(cell($0)) })
        XCTAssertTrue(values == ["fill plays", "waiting"] || values.contains("skipped"), "bar 8 is lit in both rows: one fill plays it this cycle and the other waits — \(values)")
    }
}
