//  FourfoldFillTwoUITests.swift — FILL TWO (ferry, Paul 2026-12-19) through the glass of the real app: the two rows of bar cells, the 1 / 2 labels and the
//  control rows that follow them (§3–§5; the ferry's tests 2, 10 and 13 where a tap is the thing under test). Elements are found by what VoiceOver speaks.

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
        // a tap in row 2 lights that bar for fill 2 — nothing to switch first, and the edit switch does not move
        el("Fill 2, bar 8, off").tap()
        need(el("Fill 2, bar 8, on"), "bar 8 lit for fill 2"); need(el("Fill 1, bar 8, off"), "row 1 untouched")
        XCTAssertTrue(el("Edit fill 1").isSelected, "a bar tap never changes which fill the controls edit")
        XCTAssertEqual(value(el("Edit fill 2")), "in use"); XCTAssertEqual(value(el("Edit fill 1")), "in use")
        let p2 = probe(); XCTAssertEqual(p2.undo, p1.undo + 1, "the first row 2 tap is ONE step — creating fill 2 is not a step of its own: \(p2.raw)"); XCTAssertTrue(p2.consistent, p2.raw)
        // undo takes back exactly that tap; fill 2 stays (its row keeps working), then the row 1 tap
        app.buttons["Undo"].tap(); need(el("Fill 2, bar 8, off"), "undo unlights the row 2 bar"); need(el("Fill 1, bar 4, on"), "…and only that")
        app.buttons["Undo"].tap(); need(el("Fill 1, bar 4, off"), "a second undo takes the row 1 tap back")
        app.buttons["Redo"].tap(); app.buttons["Redo"].tap()
        need(el("Fill 1, bar 4, on"), "redo"); need(el("Fill 2, bar 8, on"), "redo")
        // two quick taps are two steps (decision B)
        let before = probe()
        el("Fill 1, bar 2, off").tap(); el("Fill 2, bar 2, off").tap()
        let after = probe(); XCTAssertEqual(after.undo, before.undo + 2, "two taps in quick succession are two undo steps: \(after.raw)")
        // a bar lit in both rows: stopped, the cycle is 0 — fill 1 plays it, fill 2 waits
        el("Fill 1, bar 8, off").tap()
        XCTAssertEqual(value(need(el("Fill 1, bar 8, on"), "bar 8 lit in row 1")), "fill plays"); XCTAssertEqual(value(el("Fill 2, bar 8, on")), "waiting")
        XCTAssertEqual(value(el("Fill 1, bar 4, on")), "fill plays"); XCTAssertEqual(value(el("Fill 2, bar 2, on")), "waiting")
        shot("fill-two-2-both-rows")
        // the controls show fill 1 and say so; an edit there leaves fill 2 alone
        need(el("Fill 1 speed, times four"), "fill 1's SPEED ×4 segment").tap()
        XCTAssertTrue(need(el("Fill 1 speed, times four"), "×4").isSelected)
        need(el("Fill 1 break, off"), "fill 1's BREAK").tap(); need(el("Fill 1 break, on"), "BREAK on for fill 1")
        // the label 2 switches every control row to fill 2 — it started as fill 1 was when it was created (×1, no BREAK)
        let switchBefore = probe()
        el("Edit fill 2").tap()
        XCTAssertTrue(need(el("Edit fill 2"), "the label 2").isSelected); XCTAssertFalse(el("Edit fill 1").isSelected)
        XCTAssertEqual(probe().undo, switchBefore.undo, "switching the fill being edited is not an undo step")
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

    /// Playing (the demo's held chord and transport), in portrait: both rows with their predicted notes, a bar that alternates, the playhead and the progress line.
    func testTheTabPlayingInPortrait() {
        openFill(portrait: true, autoplay: true)
        func cell(_ prefix: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch }
        for c in ["Fill 1, bar 3, off", "Fill 2, bar 5, off", "Fill 1, bar 8, off", "Fill 2, bar 8, off"] { need(cell(c), c).tap() }
        need(cell("Fill 1, bar 8, on"), "bar 8 in row 1"); need(cell("Fill 2, bar 8, on"), "bar 8 in row 2")
        need(cell("Fill 1 speed, times four"), "fill 1's SPEED ×4").tap()
        el("Edit fill 2").tap()
        need(cell("Fill 2 speed, times two"), "fill 2's SPEED ×2").tap(); need(cell("Fill 2 order, reverse"), "fill 2's ORDER REV").tap(); need(cell("Fill 2 break, off"), "fill 2's BREAK").tap()
        Thread.sleep(forTimeInterval: 2.5)
        shot("fill-two-playing-portrait")
        let values = Set(["Fill 1, bar 8, on", "Fill 2, bar 8, on"].map { value(cell($0)) })
        XCTAssertTrue(values == ["fill plays", "waiting"] || values.contains("skipped"), "bar 8 is lit in both rows: one fill plays it this cycle and the other waits — \(values)")
    }
}
