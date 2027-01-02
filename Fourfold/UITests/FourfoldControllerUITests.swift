//  FourfoldControllerUITests.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §3, §4 and §7 with real fingers. The standalone app has no Controller (§1.5), so this drives the harness app: `sh Scripts/fourfold-harness/controller-ui.sh`. On its stage the Controller's window stands over the
//  SECOND instance's own page; the FIRST never has a page. The two begin with one session, and one line between the windows says what each holds.

import XCTest

final class FourfoldControllerUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.example.FFHarness")
    private enum Place { case left, right, page }

    override func setUpWithError() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["FOURFOLD_CONTROLLER_STAGE"] == nil, "controller-ui.sh runs these, on the harness app")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft                       // the stage is a landscape one: on an upright iPad the system shows it at 69 %, and no size here would mean anything
    }
    private func open(_ more: String...) {
        app.launchArguments = ["--controller", "1190x726", "--page"] + more; app.launch()
        need(line, "the stage's line"); need(app.descendants(matching: .any).matching(identifier: "emitterTab.scenes").firstMatch, "the page's SCENES tab").tap()
        until("the stage at its full size") { self.app.windows.firstMatch.frame.width > 1190 }
        until("three sets of slots") { self.app.descendants(matching: .any).matching(identifier: "scenes.slot.1").count == 3 }
    }
    private var line: XCUIElement { app.descendants(matching: .any).matching(identifier: "stage.line").firstMatch }
    private func says(_ i: Int) -> String { let p = line.label.components(separatedBy: " | "); return p.count > i ? p[i] : line.label }
    private func until(_ what: String, _ seconds: TimeInterval = 5, file: StaticString = #filePath, line l: UInt = #line, _ ok: () -> Bool) {
        let end = Date().addingTimeInterval(seconds); while !ok() { if Date() > end { return XCTFail("\(what): \(line.label)", file: file, line: l) }; Thread.sleep(forTimeInterval: 0.05) }
    }
    /// The same control in one of the three places.
    private func at(_ place: Place, _ id: String) -> XCUIElement {
        let y = line.frame.midY, x = app.windows.firstMatch.frame.midX
        let all = app.descendants(matching: .any).matching(identifier: id).allElementsBoundByIndex.filter { e in let f = e.frame; return place == .page ? f.minY > y : f.maxY < y && (place == .left) == (f.midX < x) }
        XCTAssertFalse(all.isEmpty, "\(id) \(place)"); return all.first ?? app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func slot(_ p: Place, _ n: Int) -> XCUIElement { at(p, "scenes.slot.\(n)") }
    /// One part of a row by its spoken name.
    private func part(_ p: Place, _ row: String, _ name: String) -> XCUIElement { at(p, row).descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch }
    /// ↶ or ↷ in the header of the second instance's own page. (The Controller's have the same glyph, and a UI test finds a glyph by the name the system gives it, "Undo", though VoiceOver doesn't.)
    private func pageButton(_ name: String) -> XCUIElement { cell(.page, name) }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    /// §4.2, stopped: the first instance by the Controller, the second by its own tab; then the second by the Controller, with its own page looking on (§4.5) and taking the undo step.
    func testATouchHereIsATouchThere() {
        open("--stopped")
        XCTAssertEqual(says(0).replacingOccurrences(of: "left ", with: ""), says(1).replacingOccurrences(of: "right ", with: "")); XCTAssertEqual(says(2), "same", "they begin alike")
        slot(.left, 2).tap(); until("the first instance plays scene 2") { self.says(0).contains("active 2 ") }; XCTAssertTrue(says(1).contains("active 6 "), "…and only that one"); XCTAssertEqual(value(slot(.left, 2)), "playing")
        slot(.page, 2).tap(); until("the same tap on the second one's own tab: the same document") { self.says(2) == "same" }
        shot("both-play-2")

        // the page's own tab, and its undo; then the same from the Controller: one step in that page's history, and the same document in the end
        slot(.page, 4).tap(); until("its own tab: 4") { self.says(1).contains("active 4 ") }; pageButton("Undo").tap(); until("its own undo: 2") { self.says(1).contains("active 2 ") && !self.says(1).contains("edited") }; let own = says(1)
        slot(.right, 4).tap(); until("from the Controller, the second instance plays 4") { self.says(1).contains("active 4 ") }
        until("…its own page shows it") { self.value(self.slot(.page, 4)) == "playing" }; until("…and the Controller") { self.value(self.slot(.right, 4)) == "playing" }
        pageButton("Undo").tap(); until("its page takes that back: one undo step, its own") { self.says(1) == own }
        until("…and the Controller follows the page") { self.value(self.slot(.right, 2)) == "playing" }

        let first = says(0); slot(.left, 9).tap(); Thread.sleep(forTimeInterval: 0.4); XCTAssertEqual(says(0), first, "a tap on an empty slot does nothing"); XCTAssertEqual(value(slot(.left, 9)), "empty"); XCTAssertTrue(first.contains("active 2 "))
        slot(.page, 9).press(forDuration: 0.9); until("a capture on the instance's own tab shows on the Controller") { self.value(self.slot(.right, 9)) == "playing" && self.value(self.slot(.page, 9)) == "playing" }
    }

    /// Capture, \u{21B6} and \u{21B7} (2026-12-26). The first instance by the Controller, though no window has ever shown its page; the second on its own page, by its own slots and its own header: after each the two are the same. Then the second by the Controller, its page looking on.
    func testCaptureAndTheArrows() {
        open("--stopped"); XCTAssertEqual(says(2), "same")
        let back = app.el("Undo, left instance"), again = app.el("Redo, left instance")
        for e in [back, again, app.el("Undo, right instance"), app.el("Redo, right instance")] { XCTAssertEqual(e.frame.size, CGSize(width: 44, height: 44)); XCTAssertFalse(e.isEnabled, "nothing to go back to yet") }
        func both(_ what: String, _ here: () -> Void, _ there: () -> Void) { let was = says(0); here(); until("\(what), from the Controller") { self.says(0) != was }; there(); until("\(what): the same as on its own page") { self.says(2) == "same" } }
        both("a capture on an empty slot", { self.slot(.left, 9).press(forDuration: 0.9) }, { self.slot(.page, 9).press(forDuration: 0.9) }); XCTAssertTrue(says(0).contains("active 9 ")); XCTAssertFalse(says(0).contains("edited")); XCTAssertEqual(value(slot(.left, 9)), "playing")
        both("a scene", { self.slot(.left, 2).tap() }, { self.slot(.page, 2).tap() }); both("a capture over another", { self.slot(.left, 5).press(forDuration: 0.9) }, { self.slot(.page, 5).press(forDuration: 0.9) }); XCTAssertTrue(says(0).contains("active 5 ")); XCTAssertTrue(back.isEnabled); shot("captured")
        for n in 1...3 { both("back, \(n)", { back.tap() }, { self.pageButton("Undo").tap() }) }; until("nothing more to go back to") { !back.isEnabled && again.isEnabled }; XCTAssertTrue(says(0).contains("active 6 ")); XCTAssertEqual(value(slot(.left, 9)), "empty")
        for n in 1...3 { both("again, \(n)", { again.tap() }, { self.pageButton("Redo").tap() }) }; until("nothing more to do again") { !again.isEnabled && back.isEnabled }; XCTAssertEqual(value(slot(.left, 9)), "stored")
        // the second one's page is on screen: the Controller's arrows are its own
        let now = says(1); app.el("Undo, right instance").tap(); until("the Controller takes the second one's capture back") { self.says(1).contains("active 2 ") }; until("…its own page follows") { self.value(self.slot(.page, 2)) == "playing" }
        pageButton("Redo").tap(); until("…and does it again") { self.says(1) == now }; until("the Controller follows") { !self.app.el("Redo, right instance").isEnabled }
    }

    /// §4.4 with the instance's own window closed as a host closes it (its page has been open and lives on): everything works, and its undo, when the window is open again, takes back each scene loaded meanwhile, one at a time.
    func testItsOwnWindowClosedAndOpenedAgain() {
        open("--stopped")
        XCTAssertTrue(says(1).contains("active 6 ")); line.tap(); until("its own window is closed") { self.app.descendants(matching: .any).matching(identifier: "scenes.slot.1").count == 2 }
        let played = [2, 4, 1, 3, 5, 2, 6, 1]
        for n in played { slot(.right, n).tap(); until("the Controller plays \(n)") { self.says(1).contains("active \(n) ") }; XCTAssertFalse(says(1).contains("edited")) }
        until("…and shows it") { self.value(self.slot(.right, 1)) == "playing" }; shot("closed")
        line.tap(); until("its own window again") { self.app.descendants(matching: .any).matching(identifier: "scenes.slot.1").count == 3 }; until("…shows what plays") { self.value(self.slot(.page, 1)) == "playing" }
        for n in ([6] + played.dropLast()).reversed() { pageButton("Undo").tap(); until("undo goes back to \(n)") { self.says(1).contains("active \(n) ") && !self.says(1).contains("edited") } }
        until("both windows follow") { self.value(self.slot(.page, 6)) == "playing" && self.value(self.slot(.right, 6)) == "playing" }
    }

    /// The settings row: every part does here what it does there. It is drawn 30 tall as on the tab, and to a finger (and to VoiceOver, which is what an element's frame is) it is 44 (§4.12); the instance's own tab keeps its 30.
    func testTheSettingsRowAndItsReach() {
        open("--stopped")
        enum Edge { case top, middle, bottom }
        func tap(_ e: XCUIElement, _ at: Edge = .middle) { let f = e.frame; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: at == .top ? f.minY + 1.5 : at == .bottom ? f.maxY - 1.5 : f.midY)).tap() }
        let now = part(.left, "scenes.switch", "Now"), bar = part(.left, "scenes.switch", "Bar"), carry = part(.left, "scenes.playheads", "Carry"), revert = at(.left, "scenes.revert")
        for e in [now, bar, carry, revert] { XCTAssertEqual(e.frame.height, 44, accuracy: 0.5, "\(e.label)"); XCTAssertGreaterThanOrEqual(e.frame.width, 44) }
        let own = part(.page, "scenes.switch", "Bar").frame, ownSlot = slot(.page, 1).frame, there = slot(.left, 1).frame
        XCTAssertLessThan(own.maxY, ownSlot.minY, "on the instance's own tab the row ends where it is drawn"); XCTAssertLessThanOrEqual(bar.frame.maxY, there.minY + 0.5, "the reach stops short of the slots")
        tap(now, .top); until("the top edge of NOW") { self.says(0).contains(" NOW ") }; tap(bar, .bottom); until("the bottom edge of BAR") { self.says(0).contains(" BAR ") }; tap(now, .bottom); until("the bottom edge of NOW") { self.says(0).contains(" NOW ") }
        tap(carry, .bottom); until("CARRY") { self.says(0).contains(" CARRY ") }; tap(revert, .top); until("REVERT") { self.says(0).contains("revert 1") }; tap(revert, .bottom); until("REVERT again") { self.says(0).contains("revert 2") }
        XCTAssertTrue(says(0).contains("active 6 "), "no slot was touched")
        XCTAssertEqual(says(2), "different"); tap(part(.page, "scenes.switch", "Now")); tap(part(.page, "scenes.playheads", "Carry")); at(.page, "scenes.revert").tap(); at(.page, "scenes.revert").tap()
        until("the same on its own tab: the same document") { self.says(2) == "same" }
        tap(part(.right, "scenes.switch", "Bar"), .bottom); until("the second one's page follows") { self.part(.page, "scenes.switch", "Bar").isSelected }; tap(part(.page, "scenes.playheads", "Restart")); until("…and leads") { self.part(.right, "scenes.playheads", "Restart").isSelected }
        shot("settings")
    }

    /// Playing: a scene waits for its line in both windows, and lands in both.
    func testPlayingASceneWaitsInBothWindowsAndLands() {
        open()
        until("it plays") { self.says(3) == "playing" }
        slot(.right, 1).tap(); until("it waits") { self.says(1).contains("waiting 1") || self.says(1).contains("active 1 ") }; until("…and lands") { self.says(1).contains("active 1 ") && self.says(1).contains("waiting none") }
        until("the page shows it") { self.value(self.slot(.page, 1)) == "playing" }; until("the Controller shows it") { self.value(self.slot(.right, 1)) == "playing" }
        slot(.left, 1).tap(); until("the first one too, and they are the same") { self.says(0).contains("active 1 ") && self.says(2) == "same" }
        shot("playing")
    }

    // MARK: the grids (Paul 2026-12-25)

    /// A cell of a grid in one of the three places, by the beginning of its spoken name ("Step 3, rank 5" · "Lane 2, rank 3").
    private func cell(_ place: Place, _ name: String) -> XCUIElement {
        let y = line.frame.midY, x = app.windows.firstMatch.frame.midX
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).allElementsBoundByIndex.filter { e in let f = e.frame; return place == .page ? f.minY > y : f.maxY < y && (place == .left) == (f.midX < x) }
        XCTAssertFalse(all.isEmpty, "\(name) \(place)"); return all.first ?? app.descendants(matching: .any)[name].firstMatch
    }
    private func tap(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }       // (by its place: a finger lands on what lies over the cell)
    /// One of a side's own tabs (a lane's card has tabs called Riff and Stack too), or of the page's grid panel.
    private func tabOf(_ p: Place, _ name: String) -> XCUIElement {
        let side = ["Scenes": "scenes", "Lanes": "lanes", "Riff": "riff", "Stack": "stack", "Kit": "stack", "Velocity and gate": "velocity", "Outputs": "out"]; return p == .page ? cell(p, name) : at(p, "controller.tab.\(side[name] ?? name)")
    }
    private func tab(_ p: Place, _ name: String) { let t = need(tabOf(p, name), "\(name) \(p)"); tap(t); until("\(name) \(p) is shown") { self.tabOf(p, name).isSelected } }
    /// Both instances begin with one session, the first without a page. What is done to a grid of the first from the Controller, and to the second on its own page, must leave them the same.
    private func onBoth(_ what: String, _ act: (Place) -> Void) { act(.left); until("\(what), from the Controller, is an edit") { self.says(2) == "different" }; act(.page); until("\(what): the same as on its own page") { self.says(2) == "same" } }

    func testTheRiffGridIsThePagesOwn() {
        open("--stopped")
        tab(.left, "Riff"); tab(.right, "Riff")
        onBoth("a cell") { self.tap(self.cell($0, "Step 3, rank 7")) }; XCTAssertEqual(value(cell(.left, "Step 3, rank 7")), "on"); XCTAssertEqual(value(cell(.page, "Step 3, rank 7")), "on"); XCTAssertEqual(value(cell(.right, "Step 3, rank 7")), "on", "the second one's side follows its page")
        onBoth("the same cell again: off") { self.tap(self.cell($0, "Step 3, rank 7")) }; XCTAssertEqual(value(cell(.left, "Step 3, rank 7")), "off")
        onBoth("a stroke along a rank") { p in self.cell(p, "Step 1, rank 2").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: self.cell(p, "Step 8, rank 2").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.1) }
        shot("riff")
        // the second from the Controller: its page shows it at once, and its undo takes it back as it takes back an edit of the page's own
        func shows(_ v: String) -> Bool { value(cell(.page, "Step 5, rank 6")) == v && value(cell(.right, "Step 5, rank 6")) == v }
        var edited = "", own = ""; for _ in 0..<2 { tap(cell(.page, "Step 5, rank 6")); until("on its own page") { shows("on") }; edited = says(1); pageButton("Undo").tap(); until("undone") { shows("off") }; own = says(1) }; XCTAssertNotEqual(edited, own)      // (twice: a first undo writes out what the session had left at its default)
        tap(cell(.right, "Step 5, rank 6")); until("from the Controller: the same edit, in both windows") { shows("on") && self.says(1) == edited }
        pageButton("Undo").tap(); until("its own undo takes it back, and only that") { shows("off") && self.says(1) == own }; pageButton("Redo").tap(); until("redo") { shows("on") && self.says(1) == edited }
    }
    func testTheStackGridIsThePagesOwnAndItsChance() {
        open("--stopped")
        tab(.left, "Stack"); tab(.right, "Stack"); tab(.page, "Stack")
        onBoth("a cell") { self.tap(self.cell($0, "Lane 2, rank 5")) }; let on = value(cell(.left, "Lane 2, rank 5")); XCTAssertEqual(value(cell(.page, "Lane 2, rank 5")), on)
        onBoth("a cell of another lane") { self.tap(self.cell($0, "Lane 4, rank 8")) }
        // the chance editor: the toggle beside the tabs; its band of lanes stands where they do
        tap(cell(.left, "Stack chance")); until("the band takes the tabs' place") { !self.app.descendants(matching: .any).matching(identifier: "controller.tab.stack").allElementsBoundByIndex.contains { $0.frame.midX < self.app.windows.firstMatch.frame.midX } }; shot("stack-chance")
        tap(cell(.left, "Chance by lane")); until("the tabs are back") { self.cell(.left, "Riff").exists }; tap(cell(.left, "Lane 2 chance")); until("a lane's chance is an edit") { self.says(2) == "different" }; shot("stack-chance-lane")
        tab(.left, "Scenes"); tab(.left, "Stack"); XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Lane 2 chance'")).allElementsBoundByIndex.contains { $0.frame.maxY < line.frame.midY }, "another tab closes the editor")
    }
    func testTheKitGridIsThePagesOwn() {
        open("--stopped", "--drum")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "controller.tab.riff").firstMatch.exists, "a DRUM session has no RIFF")
        tab(.left, "Kit"); tab(.right, "Kit")
        onBoth("a cell") { self.tap(self.cell($0, "Lane 3, rank 2")) }; XCTAssertEqual(value(cell(.left, "Lane 3, rank 2")), value(cell(.page, "Lane 3, rank 2"))); shot("kit")
        var edited = "", own = says(1); for _ in 0..<2 { tap(cell(.page, "Lane 1, rank 6")); until("on its own page") { self.says(1) != own }; edited = says(1); pageButton("Undo").tap(); until("undone") { self.says(1) != edited }; own = says(1) }
        tap(cell(.right, "Lane 1, rank 6")); until("the same edit from the Controller") { self.says(1) == edited }; pageButton("Undo").tap(); until("…and its own undo takes that back") { self.says(1) == own }
    }
    /// The grids live as long as one window shows them: with the instance's own window closed they still move, take edits, and leave its undo whole.
    func testTheGridsWithItsOwnWindowClosed() {
        open()
        until("it plays") { self.says(3) == "playing" }; tab(.right, "Riff"); line.tap(); until("its own window is closed") { self.app.descendants(matching: .any).matching(identifier: "scenes.slot.1").count == 1 }
        func rails() -> [String] { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Lane ' AND label CONTAINS 'plays column'")).allElementsBoundByIndex.map { $0.label } }
        let then = rails(); XCTAssertFalse(then.isEmpty); until("the walk goes on") { rails() != then }
        let grid = app                                                                          // (with keys held a cell is called by its note: found by its column, and its place in it)
            .descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Step 6'")).allElementsBoundByIndex; XCTAssertEqual(grid.count, 8, "one grid, eight ranks")
        let top = grid.min { $0.frame.minY < $1.frame.minY }!; let was = value(top); tap(top); until("a cell") { self.value(self.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Step 6'")).allElementsBoundByIndex.min { $0.frame.minY < $1.frame.minY }!) != was }
        line.tap(); until("its own window again") { self.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Step 6'")).count == 16 }
        pageButton("Undo").tap(); until("its undo takes the cell back, in both windows") { let g = self.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Step 6'")).allElementsBoundByIndex, y = self.line.frame.midY
            return self.value(g.filter { $0.frame.maxY < y }.min { $0.frame.minY < $1.frame.minY }!) == was && self.value(g.filter { $0.frame.minY > y }.min { $0.frame.minY < $1.frame.minY }!) == was }
        let live = rails(); until("and both go on") { rails() != live }; shot("riff-playing")
    }
    /// INVISIBLE = FROZEN: a page that its host has put away and left where it is costs the main thread nothing while the music plays, whatever it was left on. All Fourfolds and the Controller share that thread; and in a layer nobody shows, drawing waits for
    /// pictures to be taken that nobody takes, and everything else with it (2026-12-25: four turns a second).
    func testAPagePutAwayCostsNothing() { putAway(["Pool", "Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Alt"], grids: ["Stack", "Velocity and gate"]) }
    func testADrumPagePutAwayCostsNothing() { putAway(["Pool", "Euclid", "Kit", "Velocity", "Gate", "Ratch", "Resets", "Fill"], grids: ["Kit", "Velocity and gate"], "--drum") }
    /// …and beside a grid or the lanes of that same page on the Controller, which keep its state moving. (The adversarial review of 2026-12-26 found leaf views of OUT, RATCH and CC that went on for them. What they cost is too little to show here, with the fix or without; this is for anything bigger.)
    func testAPagePutAwayCostsNothingBesideItsOwnGrid() { putAway(["Pool", "Euclid", "Riff"], grids: [], beside: "Riff") }
    func testADrumPagePutAwayCostsNothingBesideItsOwnLanes() { putAway(["Pool", "Ratch"], grids: [], beside: "Lanes", "--drum") }
    /// …and beside that page's OUT or RATCH on the Controller (2026-12-26): the names of the one and the steps of the other each view of the page has for itself, so that what moves for the Controller's draws nothing in a page that is away.
    func testAPagePutAwayCostsNothingBesideItsOwnOutputs() { putAway(["Pool"], grids: [], beside: "Outputs") }
    func testAPagePutAwayCostsNothingBesideItsOwnRatchets() { putAway(["Pool"], grids: [], beside: "Outputs", panel: "ratch") }
    private func putAway(_ tabs: [String], grids: [String], beside: String? = nil, panel: String? = nil, _ more: String...) {
        if more.isEmpty { open() } else { open(more[0]) }; if let b = beside { tab(.right, b) }; let load = app.descendants(matching: .any).matching(identifier: "stage.busy").firstMatch
        if let t = panel { tap(panelTab(.right, t)); until("\(t) on the Controller") { self.panelTab(.right, t).isSelected } }
        /// The main thread's load in a second in which nothing was asked of the app (to read the screen is work for it too).
        func busy(_ seconds: TimeInterval = 2.2) -> Int { Thread.sleep(forTimeInterval: seconds); let n = Int(load.label.replacingOccurrences(of: "busy ", with: "")); XCTAssertNotNil(n, load.label); return n ?? 100 }
        /// A button in the page's row of lane tabs, or in the grid panel's: by where the row is, for the Controller's tabs and some rows of the cards have the same names.
        func button(_ name: String, in row: CGRect) -> XCUIElement? { app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).allElementsBoundByIndex.first { abs($0.frame.midY - row.midY) < 3 && $0.frame.height == row.height } }
        until("it plays") { self.says(3) == "playing" }; line.tap(); _ = busy(); let closed = min(busy(), busy(1.1)); if beside == nil { XCTAssertLessThan(closed, 20, "with its window closed") }; line.tap()
        until("its window again") { self.app.descendants(matching: .any).matching(identifier: "scenes.slot.1").count == (beside == nil ? 3 : 2) }
        var said = ["closed \(closed)"], over: [String] = []
        func leaves(_ what: String) {
            let open = busy(); load.tap(); let b = min(busy(), busy(1.1)); load.tap(); said.append("\(what) \(open) > \(b)"); if b > closed + (beside == nil ? 6 : 12) { over.append(what) }
        }
        let lanes = need(cell(.page, "Euclid"), "the lane tabs").frame, panel = need(cell(.page, "Velocity and gate"), "the grid panel's tabs").frame
        for (names, row, what) in [(tabs, lanes, "lanes"), (grids, panel, "grid")] {
            for t in names {
                guard let e = button(t, in: row) else { XCTFail("no tab \(t), \(what)"); continue }
                tap(e); until("\(t), \(what), is open") { button(t, in: row)?.isSelected == true }; leaves("\(what) \(t)")
            }
        }
        for id in ["emitterTab.out", "emitterTab.ratch", "emitterTab.cc"] { let e = app.descendants(matching: .any).matching(identifier: id).firstMatch; if e.exists { tap(e); until("\(id) is open") { e.isSelected }; leaves(id) } }
        print("AWAY \(said.joined(separator: ", "))"); XCTAssertEqual(over, [], "these go on: \(said)")
    }
    // MARK: the lanes (2026-12-26)

    private func strip(_ p: Place, _ lane: Int) -> XCUIElement { cell(p, "Lane \(lane) step strip") }
    /// LANES: the four strips take the strokes of the page's own, and one lane's card its touches. (The stage's Controller is low: the strips or one lane, not both.)
    func testTheLanesAreThePagesOwn() {
        open("--stopped", "--tall"); tab(.left, "Lanes"); tab(.right, "Lanes"); tap(cell(.page, "Euclid")); until("the page's own EUCLID") { self.cell(.page, "More hits").exists }
        for n in 1...4 { let b = cell(.left, "Edit lane \(n)"); XCTAssertGreaterThanOrEqual(min(b.frame.width, b.frame.height), 43.5, "\(b.frame)"); XCTAssertTrue(strip(.left, n).exists) }; shot("lanes")
        onBoth("a tap on a step") { self.strip($0, 1).coordinate(withNormalizedOffset: CGVector(dx: 3.5 / 16, dy: 0.5)).tap() }; XCTAssertEqual(value(strip(.left, 1)), value(strip(.page, 1)))
        onBoth("PLAY STACK of lane 3") { self.tap(self.cell($0, "Play stack, lane 3")) }
        // lane 1's card, by its number; the numbers stay, and one tap goes to another lane
        func rows() -> Int { app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH ' step strip'")).allElementsBoundByIndex.filter { $0.frame.maxY < line.frame.midY && $0.frame.midX < app.windows.firstMatch.frame.midX }.count }
        let places = (1...4).map { cell(.left, "Edit lane \($0)").frame }; tap(cell(.left, "Edit lane 1")); until("lane 1's card") { self.cell(.left, "Edit lane 1").isSelected && self.cell(.left, "More hits").exists }
        XCTAssertEqual(rows(), 1, "its row over its card"); XCTAssertEqual((1...4).map { cell(.left, "Edit lane \($0)").frame }, places); shot("lane-1")
        onBoth("HITS +") { self.tap(self.cell($0, "More hits")) }; onBoth("HITS \u{2212}, twice") { for _ in 0..<2 { self.tap(self.cell($0, "Fewer hits")) } }
        tap(cell(.left, "Edit lane 4")); until("lane 4's, in one tap") { self.cell(.left, "Edit lane 4").isSelected && !self.cell(.left, "Edit lane 1").isSelected && rows() == 1 }
        tap(cell(.left, "Edit lane 4")); until("the lit number: the four rows are back") { rows() == 4 && !self.cell(.left, "Edit lane 4").isSelected }
        // the second one's page follows, and its undo takes the edit back
        func plays(_ p: Place) -> String { value(cell(p, "Play riff, lane 4")) }; let was = plays(.right); XCTAssertEqual(plays(.page), was)
        tap(cell(.right, "Play riff, lane 4")); until("an edit of the second one from the Controller: its page shows it") { plays(.right) != was && plays(.page) == plays(.right) }; app.el("Undo, right instance").tap(); until("\u{21B6} beside its selector takes it back, in both") { plays(.right) == was && plays(.page) == was }
        // it goes with its instance, and is there when the side is on another tab and back
        tap(cell(.left, "Edit lane 3")); until("lane 3's card") { self.cell(.left, "Edit lane 3").isSelected }; tab(.left, "Scenes"); tab(.left, "Lanes"); until("still lane 3") { self.cell(.left, "Edit lane 3").isSelected && rows() == 1 }
        // a stroke up gives more hits, in one step. (It can't be held against one on the page here, which is drawn at half its size: a finger's first few points count for more there; nor its document after an undo, which writes out what the session had left at its default)
        let hits = value(strip(.left, 3)), at = strip(.left, 3).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); at.press(forDuration: 0.05, thenDragTo: at.withOffset(CGVector(dx: 0, dy: -44)), withVelocity: .slow, thenHoldForDuration: 0.1)
        until("a stroke up: more hits") { self.value(self.strip(.left, 3)) != hits }; app.el("Undo, left instance").tap(); until("…taken back in one step") { self.value(self.strip(.left, 3)) == hits }
    }

    // MARK: the lanes' own tabs (2026-12-26)

    /// A lane tab over a side's card, by the page's code name for it.
    private func laneTab(_ p: Place, _ id: String) -> XCUIElement { at(p, "lanes.tab.\(id)") }
    /// The same tab of a side's card and of the page, by its name there.
    private func showLaneTab(_ id: String, _ name: String) {
        laneTab(.left, id).tap(); until("\(name) on the Controller") { self.laneTab(.left, id).isSelected }
        let row = cell(.page, "Euclid").frame, t = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).allElementsBoundByIndex.filter { abs($0.frame.midY - row.midY) < 3 }.min { $0.frame.minX < $1.frame.minX }      // (the grid panel, at the same height, has a Riff and a Stack too)
        guard let t else { return XCTFail("no \(name) on the page") }; tap(t); Thread.sleep(forTimeInterval: 0.7)                     // (its cards turn over)
    }
    /// One thing after another on lane 1's card, on the Controller and on the page; each leaves the two alike. Then all of it back by each one's own \u{21B6}, and still alike.
    private func work(_ id: String, _ name: String, _ steps: [(String, (Place) -> Void)]) {
        showLaneTab(id, name); for (what, act) in steps { onBoth("\(name): \(what)", act) }; shot("lane-\(id)")
        for n in steps.indices { let was = says(0), own = says(1); app.el("Undo, left instance").tap(); until("\(name): back, \(n + 1)") { self.says(0) != was }; pageButton("Undo").tap(); until("\(name): back on its own page, \(n + 1)") { self.says(1) != own }; until("\(name): alike, \(n + 1) back") { self.says(2) == "same" } }
    }
    private func inside(_ e: XCUIElement, _ what: String) { let f = e.frame; XCTAssertTrue(f.maxX <= app.windows.firstMatch.frame.midX && f.maxY <= line.frame.minY, "\(what) stays on its side: \(f)") }

    func testTheLaneTabsAreThePagesOwn() {
        open("--stopped", "--tall"); tab(.left, "Lanes"); tap(cell(.left, "Edit lane 1")); until("lane 1's card, on EUCLID") { self.laneTab(.left, "rhythm").isSelected && self.cell(.left, "More hits").exists }
        for t in ["pool", "rhythm", "riff", "notes", "velocity", "gate", "resets", "fill", "alt"] { let f = laneTab(.left, t).frame; XCTAssertGreaterThanOrEqual(min(f.width, f.height), 43.5, "\(t): \(f)"); XCTAssertTrue(laneTab(.left, t).isHittable, t) }
        work("pool", "Pool", [("RIFF to output B too", { self.tap(self.cell($0, "Output B")) })])
        work("riff", "Riff", [("backward", { self.tap(self.cell($0, "Backward")) })])
        work("velocity", "Velocity", [("STACK's walk steps with every hit", { self.tap(self.cell($0, "Stack walk")); self.tap(self.need(self.cell($0, "Every hit"), "its controls")) })])
        work("gate", "Gate", [("ABS", { self.tap(self.cell($0, "Absolute")) })])
        work("resets", "Resets", [("all lanes every 4 bars", { self.tap(self.cell($0, "Reset all lanes every 4 bars")) }), ("RESET RHYTHM", { self.tap(self.cell($0, "Reset rhythm")) })])
        work("fill", "Fill", [("a bar", { self.tap(self.cell($0, "Fill 1, bar 3")) }), ("the second fill's", { self.tap(self.cell($0, "Fill 2, bar 5")) })])
        work("alt", "Alt", [("RIFF's own VEL", { self.tap(self.cell($0, "Riff velocity override")) })])
        // it stays with the side, and with the lane next to it
        tap(cell(.left, "Edit lane 2")); until("lane 2, on the same tab") { self.cell(.left, "Edit lane 2").isSelected && self.laneTab(.left, "alt").isSelected }
        tab(.left, "Riff"); tab(.left, "Lanes"); until("ALT still") { self.laneTab(.left, "alt").isSelected }
    }
    /// STACK's pop-ups: over the card and nowhere else, closed by their cross, by a tap beside them, and by going away.
    func testTheStackCardsPopUps() {
        open("--stopped", "--tall"); tab(.left, "Lanes"); tap(cell(.left, "Edit lane 1")); showLaneTab("notes", "Stack")
        func popUp(_ p: Place, _ name: String) { tap(cell(p, name)); until("the pop-up on \(p)") { self.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.contains { p == .page ? $0.frame.minY > self.line.frame.midY : $0.frame.maxY < self.line.frame.midY } } }
        func closed() -> Bool { !app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.contains { $0.frame.maxY < line.frame.midY } }
        popUp(.left, "Ranks"); inside(cell(.left, "Close"), "RANKS"); shot("ranks")
        let role = need(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Rank 3' AND label CONTAINS[c] 'return'")).firstMatch, "a role").label
        popUp(.page, "Ranks"); onBoth("rank 3 returns") { self.tap(self.cell($0, role)) }
        tap(cell(.left, "Edit lane 2")); until("a tap beside it closes it, and does nothing else") { closed() && self.cell(.left, "Edit lane 1").isSelected }
        // (2026-12-30) The page's own pop-up is closed by its cross too, a fifth of the way in from its left edge. On the iPadOS 18.6 simulator a pop-up on a page drawn small takes touches over less than it shows, from the right:
        // on this stage's page (0.44) a tap between 0.45 and 0.65 of the cross's width reaches no control at all, and one further right reaches the "tap outside" layer under the card. The cross is drawn where its frame says.
        // At 0.64, the smallest AUM draws, only the last twentieth of the cross is lost, and at 0.76 one corner. iPadOS 26.5 has none of it. Which part of the system does it is not known: `Docs/pending-tasks.md`.
        cell(.page, "Close").coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        until("the page's pop-up is closed by its cross") { !self.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.contains { $0.frame.minY > self.line.frame.midY } }
        let order = need(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Order, 1 of'")).firstMatch, "ORDER's chip").label
        popUp(.left, order); inside(cell(.left, "Close"), "ORDER"); shot("order"); popUp(.page, order); onBoth("DOWN") { self.tap(self.cell($0, "DOWN")) }; until("chosen: it closes") { closed() }
        popUp(.left, "Ranks"); tab(.left, "Riff"); tab(.left, "Lanes"); until("another tab of the side closes it") { closed() && self.laneTab(.left, "notes").isSelected }
        laneTab(.left, "riff").tap(); until("RIFF") { self.laneTab(.left, "riff").isSelected }; tap(need(cell(.left, "Riff source"), "whose riff it plays")); shot("riff-source")
    }
    func testTheDrumLaneTabsAreThePagesOwn() {
        open("--stopped", "--tall", "--drum"); tab(.left, "Lanes"); tap(cell(.left, "Edit lane 1")); until("lane 1's card") { self.laneTab(.left, "rhythm").isSelected }
        for t in ["pool", "rhythm", "notes", "riff", "gate", "ratch", "resets", "fill"] { let f = laneTab(.left, t).frame; XCTAssertGreaterThanOrEqual(min(f.width, f.height), 43.5, "\(t): \(f)") }
        work("pool", "Pool", [("the drum a note up", { self.tap(self.cell($0, "Note up")) }), ("lane 2's template", { p in let d = self.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Drum template'")).allElementsBoundByIndex.first { p == .page ? $0.frame.minY > self.line.frame.midY : $0.frame.maxY < self.line.frame.midY }!; self.tap(d); self.tap(self.need(self.cell(p, "LANE 2"), "the list")) })])
        work("notes", "Kit", [("LAYER", { self.tap(self.cell($0, "Layer")) }), ("ORDER, in its pop-up", { p in self.tap(self.cell(p, "Order")); self.tap(self.need(self.cell(p, "DOWN"), "ORDER's tiles")) })])
        work("riff", "Velocity", [("KIT's walk steps with every hit", { self.tap(self.cell($0, "Kit walk")); self.tap(self.need(self.cell($0, "Every hit"), "its controls")) })])
        work("ratch", "Ratch", [("DRUM on", { p in self.tap(self.at(p, "laneRatch.toggle.0.0")) })])
        work("fill", "Fill", [("a drum of its POOL off, in the pop-up", { p in self.tap(self.cell(p, "Fill pool")); let row = self.need(self.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Fill drum 2'")).allElementsBoundByIndex.last { p == .page ? $0.frame.minY > self.line.frame.midY : $0.frame.maxY < self.line.frame.midY }!, "its rows"); if p == .left { self.inside(row, "POOL"); self.shot("fill-pool") }; self.tap(row); self.tap(self.cell(p, "Close")) })])
        shot("drum")
    }
    // MARK: OUT, RATCH and CC (2026-12-26)

    /// A tab of a side's OUT, or of the page's own lower-right panel.
    private func panelTab(_ p: Place, _ id: String) -> XCUIElement { p == .page ? app.descendants(matching: .any).matching(identifier: "emitterTab.\(id)").firstMatch : at(p, "panel.tab.\(id)") }
    /// What answers to a predicate in one of the three places, from the left.
    private func those(_ p: Place, _ format: String, _ arg: String = "") -> [XCUIElement] {
        let y = line.frame.midY, x = app.windows.firstMatch.frame.midX
        return app.descendants(matching: .any).matching(NSPredicate(format: format, arg)).allElementsBoundByIndex.filter { e in let f = e.frame; return p == .page ? f.minY > y : f.maxY < y && (p == .left) == (f.midX < x) }.sorted { $0.frame.minX < $1.frame.minX }
    }
    /// A CC slot of an output, by its place in the output's row (its name says whether it is on).
    private func ccSlot(_ p: Place, _ output: String, _ n: Int) -> XCUIElement { let all = those(p, "label BEGINSWITH %@", "Output \(output), CC "); XCTAssertGreaterThan(all.count, n, "output \(output)'s slots \(p)"); return all.count > n ? all[n] : app.el("no such slot") }
    /// One thing after another on a tab of the panel, on the Controller's left side and on the second instance's own page; each leaves the two alike. Then all of it back by each one's own \u{21B6}, and still alike.
    private func workPanel(_ id: String, _ steps: [(String, (Place) -> Void)]) {
        // (The page's own tab is tapped near its top. On iPadOS 17.5, on this stage's small page with its panel on OUT, the rest of RATCH's and CC's tabs takes no tap: main's too, `Docs/pending-tasks.md`.)
        for p in [Place.left, .page] { need(panelTab(p, id), "\(id) \(p)").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: p == .page ? 0.2 : 0.5)).tap(); until("\(id) \(p) is shown") { self.panelTab(p, id).isSelected } }
        for (what, act) in steps { onBoth("\(id): \(what)", act) }; shot("panel-\(id)")
        for n in steps.indices { let was = says(0), own = says(1); app.el("Undo, left instance").tap(); until("\(id): back, \(n + 1)") { self.says(0) != was }; pageButton("Undo").tap(); until("\(id): back on its own page, \(n + 1)") { self.says(1) != own }; until("\(id): alike, \(n + 1) back") { self.says(2) == "same" } }
    }
    /// OUT: what the page's lower-right panel has beside its SCENES, under that panel's own tabs. Each of the three is the page's own view: what a finger does to the first instance's on the Controller, and to the second one's on its own page, leaves the two alike, and each one's own \u{21B6} takes it back.
    func testOutRatchAndCCAreThePagesOwn() {
        open("--stopped", "--tall"); tab(.left, "Outputs"); XCTAssertTrue(panelTab(.left, "out").isSelected, "it opens on OUT")
        for t in ["out", "ratch", "cc"] { let f = panelTab(.left, t).frame; XCTAssertGreaterThanOrEqual(min(f.width, f.height), 43.5, "\(t): \(f)"); XCTAssertTrue(panelTab(.left, t).isHittable, t) }
        for (t, edge) in [("ratch", CGFloat(1.5)), ("cc", -1.5)] {      // the whole of its 44, from its top edge (over the row) to its foot (under it)
            let f = panelTab(.left, t).frame; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: (edge > 0 ? f.minY : f.maxY) + edge)).tap(); until("\(t), by its \(edge > 0 ? "top edge" : "foot")") { self.panelTab(.left, t).isSelected }
        }
        workPanel("out", [("lane 1's riff to output B too", { self.tap(self.at($0, "out.part.1.2")) }), ("output C muted", { self.tap(self.at($0, "out.out.m.3")) }), ("lane 2's riff muted", { self.tap(self.at($0, "out.key.p.3")) })])      // OUT GRID amendment 1: the Controller's side has the keys (each of these is one undo step, which the walk back below counts; a solo is none)
        workPanel("ratch", [("output A ratchets", { self.tap(self.cell($0, "Ratchet on emitter A")) }),
                            ("B's strikes swell, on its own page", { p in self.tap(self.cell(p, "Configure emitter B")); self.until("B's own page") { !self.those(p, "label == %@", "Strike velocity SWELL").isEmpty }; self.tap(self.cell(p, "Strike velocity SWELL")); self.tap(self.cell(p, "Configure emitter B")) })])
        workPanel("cc", [("output A's first slot on", { self.tap(self.ccSlot($0, "A", 0)) }),
                         ("D's second, on its own page", { p in
                             self.ccSlot(p, "D", 1).press(forDuration: 0.8); self.until("the slot's own page") { !self.those(p, "label == %@", "Back to CC").isEmpty }
                             self.tap(self.need(self.those(p, "label MATCHES %@", "CC [0-9]+").first ?? self.app.el("no switch"), "its switch")); self.tap(self.cell(p, "Back to CC")) })])
        // the side keeps its tab; what a tab had open goes as the page's own does, or with the panel
        tab(.left, "Scenes"); tab(.left, "Outputs"); until("still on CC") { self.panelTab(.left, "cc").isSelected }
        ccSlot(.left, "B", 0).press(forDuration: 0.8); until("B's first slot's own page") { !self.those(.left, "label == %@", "Back to CC").isEmpty }; inside(cell(.left, "Back to CC"), "CC's own page"); shot("cc-page")
        tap(panelTab(.left, "out")); until("OUT") { self.panelTab(.left, "out").isSelected }; tap(panelTab(.left, "cc")); until("leaving CC has closed it, as on the page") { self.panelTab(.left, "cc").isSelected && self.those(.left, "label == %@", "Back to CC").isEmpty }
        tap(panelTab(.left, "ratch")); until("RATCH") { self.panelTab(.left, "ratch").isSelected }; tap(cell(.left, "Configure emitter C")); until("C's own page") { !self.those(.left, "label == %@", "Edit emitter D").isEmpty }; inside(cell(.left, "Edit emitter D"), "RATCH's own page"); shot("ratch-page")
        tap(panelTab(.left, "out")); tap(panelTab(.left, "ratch")); until("another tab of the panel leaves it open, as on the page") { self.panelTab(.left, "ratch").isSelected && !self.those(.left, "label == %@", "Edit emitter D").isEmpty }
        tab(.left, "Riff"); tab(.left, "Outputs"); until("another tab of the side closes it") { self.panelTab(.left, "ratch").isSelected && self.those(.left, "label == %@", "Edit emitter D").isEmpty }
        // the second instance from the Controller: its own page shows it at once, and its own \u{21B6} takes it back
        tab(.right, "Outputs"); for p in [Place.right, .page] { panelTab(p, "out").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: p == .page ? 0.2 : 0.5)).tap(); until("OUT \(p)") { self.panelTab(p, "out").isSelected } }
        func routed(_ p: Place) -> String { value(at(p, "out.part.5.4")) }; let was = routed(.page); XCTAssertEqual(routed(.right), was)
        tap(at(.right, "out.part.5.4")); until("lane 3's riff to output D, from the Controller: its page shows it") { routed(.page) != was && routed(.right) == routed(.page) }
        pageButton("Undo").tap(); until("its own undo takes that back, in both") { routed(.page) == was && routed(.right) == was }
        // the panel's tab goes with its instance when the sides swap
        let left = app.el("Left instance"); left.tap(); need(app.el("m5:1, melodic"), "the menu").tap(); until("swapped") { self.value(left) == "m5:1, melodic" }
        until("m1:1 is on the right now, still on RATCH; m5:1 on OUT") { self.panelTab(.right, "ratch").isSelected && self.panelTab(.left, "out").isSelected }; shot("out-swapped")
    }
    /// A DRUM session ratchets on its lanes: OUT has no RATCH there while no output ratchets, as the page's own panel has none.
    func testADrumSessionsOut() {
        open("--stopped", "--tall", "--drum"); tab(.left, "Outputs")
        for id in ["panel.tab.ratch", "emitterTab.ratch"] { XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).firstMatch.exists, id) }
        for t in ["out", "cc"] { let f = panelTab(.left, t).frame; XCTAssertGreaterThanOrEqual(min(f.width, f.height), 43.5, "\(t): \(f)") }
        workPanel("out", [("lane 3's kit to output A too", { self.tap(self.at($0, "out.part.6.1")) }), ("lane 4's drum stopped", { self.tap(self.at($0, "out.key.p.7")) })])
        workPanel("cc", [("output C's first slot on", { self.tap(self.ccSlot($0, "C", 0)) })]); shot("drum-out")
    }
    func testTheVelocityAndGateGridIsThePagesOwn() {
        open("--stopped"); tab(.left, "Velocity and gate"); tab(.right, "Velocity and gate"); tab(.page, "Velocity and gate")
        for what in ["Velocity column 3", "Gate column 6"] {                                     // (both stand at their highest: a tap near the foot)
            onBoth(what) { self.cell($0, what).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap() }; XCTAssertEqual(value(cell(.left, what)), value(cell(.page, what))); XCTAssertEqual(value(cell(.right, what)), value(cell(.page, what)), "the second one's side follows its page")
        }
        shot("vel-gate")
    }
    /// §4.10: a side whose instance is in random or lock mode is dimmed and takes no touch. Not on its scenes, and not on the parts of its page that take their touches themselves and never ask whether they are enabled: OUT's grid and the strips of LANES
    /// (review 2026-12-26). Out of the mode, the same touches are edits.
    func testADimmedSideTakesNoTouch() {
        open("--stopped", "--tall"); let mode = need(app.descendants(matching: .any).matching(identifier: "stage.mode").firstMatch, "the stage's mode")
        func touches() { tab(.left, "Outputs"); tap(at(.left, "out.part.1.2")); tap(at(.left, "out.key.p.5")); tab(.left, "Lanes"); strip(.left, 1).coordinate(withNormalizedOffset: CGVector(dx: 3.5 / 16, dy: 0.5)).tap(); tap(cell(.left, "Play stack, lane 3")); tab(.left, "Scenes"); slot(.left, 3).tap() }
        let was = says(0); mode.tap(); until("in the mode") { mode.label == "mode" }; Thread.sleep(forTimeInterval: 0.4)
        touches(); Thread.sleep(forTimeInterval: 0.8); XCTAssertEqual(says(0), was, "a dimmed side: nothing of it is changed")
        mode.tap(); until("out of it") { mode.label == "free" }; Thread.sleep(forTimeInterval: 0.4)
        touches(); until("the same touches, now that it is not: edits") { self.says(0) != was }
    }
    /// The tabs: 44 to a finger; they go with their instance when the sides swap; a side opens on SCENES.
    func testTheTabs() {
        open("--stopped")
        for p in [Place.left, .right] { XCTAssertTrue(cell(p, "Scenes").isSelected); for n in ["Scenes", "Lanes", "Riff", "Stack", "Velocity and gate", "Outputs"] { let f = cell(p, n).frame; XCTAssertEqual(f.height, 44, accuracy: 0.5, n); XCTAssertGreaterThanOrEqual(f.width, 44, n) } }
        let f = cell(.left, "Riff").frame; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.minY + 1.5)).tap(); until("its top edge") { self.cell(.left, "Riff").isSelected }
        let left = app.el("Left instance"); left.tap(); need(app.el("m5:1, melodic"), "the menu").tap(); until("swapped") { self.value(left) == "m5:1, melodic" }
        XCTAssertTrue(cell(.right, "Riff").isSelected, "m1:1 is on the right now, still on RIFF"); XCTAssertTrue(cell(.left, "Scenes").isSelected); shot("swapped")
    }

    /// §3.3, §7: the selectors and what VoiceOver hears of a side.
    func testChoosingTheOtherSidesInstanceSwapsThem() {
        open("--stopped")
        let left = app.el("Left instance"), right = app.el("Right instance")
        XCTAssertEqual(value(left), "m1:1, melodic"); XCTAssertEqual(value(right), "m5:1, melodic"); XCTAssertGreaterThanOrEqual(left.frame.height, 44)
        XCTAssertTrue(app.otherElements["m1:1"].descendants(matching: .any).matching(identifier: "scenes.slot.16").firstMatch.exists, "a side's slots are a group named by its instance")
        left.tap(); let row = need(app.el("m5:1, melodic"), "the menu's rows"); XCTAssertGreaterThanOrEqual(row.frame.height, 44); shot("menu"); row.tap()
        until("swapped") { self.value(left) == "m5:1, melodic" && self.value(right) == "m1:1, melodic" }
        slot(.left, 3).tap(); until("the left is the second instance now") { self.says(1).contains("active 3 ") && self.says(0).contains("active 6 ") }; until("…as its page shows") { self.value(self.slot(.page, 3)) == "playing" }
        right.tap(); need(app.el("m1:1, melodic"), "the menu again"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.3)).tap(); gone(app.el("Instances"), "the menu (a tap beside it closes it)")
        XCTAssertTrue(says(1).contains("active 3 "), "…and does nothing else")
    }

    // MARK: EMITTER TOGGLES (ferry 2027-01-02)

    private func toggle(_ side: String, _ n: Int) -> XCUIElement { need(app.descendants(matching: .any).matching(identifier: "controller.emitter.\(side).\(n)").firstMatch, "the \(side) side's toggle \(n)") }
    /// §4, §3.3, §3.4, §3.8, §5: stopped, a tap lands at once, with nothing written into the session; the instance's own OUT follows, its M unlit; the M is the ordinary mute; random and lock mode, which dim the side, leave the toggles alone; and they go with their
    /// instance when the sides swap.
    func testTheEmitterToggles() {
        open("--stopped")
        for side in ["left", "right"] { for n in 1...4 { let t = toggle(side, n); XCTAssertEqual(t.label, "\(side.capitalized) output \(["A", "B", "C", "D"][n - 1])"); XCTAssertEqual(value(t), "in"); XCTAssertEqual(t.frame.height, 44, accuracy: 0.5); XCTAssertGreaterThanOrEqual(t.frame.width, 44) } }
        let was = says(1), first = says(0)
        toggle("right", 2).tap(); until("out at once") { self.value(self.toggle("right", 2)) == "out" }; XCTAssertEqual(says(1), was + " out 2", "the session is what it was"); XCTAssertEqual(says(0), first, "the other side's is its own"); XCTAssertEqual(value(toggle("right", 1)), "in")
        panelTab(.page, "out").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap(); until("its own OUT") { self.panelTab(.page, "out").isSelected }; shot("toggle-out-b")
        let m = at(.page, "out.out.m.2"); XCTAssertEqual(value(m), "off", "its M isn't lit"); tap(m); until("with a Controller, M is the ordinary mute") { self.value(self.at(.page, "out.out.m.2")) == "on" }; XCTAssertTrue(says(1).hasSuffix(" out 2")); XCTAssertNotEqual(says(1), was + " out 2")
        tap(at(.page, "out.out.m.2")); until("…and its mute off") { self.value(self.at(.page, "out.out.m.2")) == "off" }
        toggle("right", 2).tap(); until("in again") { self.value(self.toggle("right", 2)) == "in" }; until("the session it was") { self.says(1) == was }
        let mode = need(app.descendants(matching: .any).matching(identifier: "stage.mode").firstMatch, "the stage's mode"); mode.tap(); until("in the mode") { mode.label == "mode" }
        toggle("left", 4).tap(); until("a dimmed side's toggle") { self.value(self.toggle("left", 4)) == "out" }; shot("toggle-dimmed"); mode.tap()
        let left = app.el("Left instance"); left.tap(); need(app.el("m5:1, melodic"), "the menu").tap(); until("swapped") { self.value(left) == "m5:1, melodic" }; until("the toggle goes with its instance") { self.value(self.toggle("right", 4)) == "out" && self.value(self.toggle("left", 4)) == "in" }
    }
    /// §3.1, §3.6, §5.3: playing, a tap waits for the bar; an instance its last Controller has let go keeps what is out, and its own M lets it in, and stays unlit.
    func testACuedToggleLandsAndAnMLetsALeftOneIn() {
        open("--three"); panelTab(.page, "out").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap(); until("its own OUT") { self.panelTab(.page, "out").isSelected }; let was = says(1)
        toggle("right", 1).tap(); until("out on the bar") { self.value(self.toggle("right", 1)) == "out" }; XCTAssertEqual(says(1), was + " out 1"); XCTAssertEqual(value(at(.page, "out.out.m.1")), "off")
        app.el("Right instance").tap(); need(app.el("m9:1, melodic"), "the menu").tap(); until("another instance") { self.value(self.app.el("Right instance")) == "m9:1, melodic" }; XCTAssertEqual(value(toggle("right", 1)), "in", "which has all four in")
        Thread.sleep(forTimeInterval: 2.5); XCTAssertEqual(says(1), was + " out 1", "let go, and still out"); shot("toggle-left-out")
        tap(at(.page, "out.out.m.1")); until("its M lets it in") { self.says(1) == was }; XCTAssertEqual(value(at(.page, "out.out.m.1")), "off"); tap(at(.page, "out.out.m.1")); until("and from there on M is the mute") { self.value(self.at(.page, "out.out.m.1")) == "on" }
        // left out AND muted: one tap undoes both, and the letter says that it was out
        app.el("Right instance").tap(); need(app.el("m5:1, melodic"), "the menu").tap(); until("the page's own again") { self.value(self.app.el("Right instance")) == "m5:1, melodic" }; let muted = says(1)
        toggle("right", 1).tap(); until("out on the bar") { self.value(self.toggle("right", 1)) == "out" }; XCTAssertEqual(says(1), muted + " out 1"); XCTAssertEqual(value(at(.page, "out.out.m.1")), "on", "the mute is the session's")
        app.el("Right instance").tap(); need(app.el("m9:1, melodic"), "the menu").tap(); until("another instance") { self.value(self.app.el("Right instance")) == "m9:1, melodic" }; Thread.sleep(forTimeInterval: 2.5)
        tap(at(.page, "out.out.m.1")); until("one tap: in, and not muted") { self.says(1) == was && self.value(self.at(.page, "out.out.m.1")) == "off" }
    }
}
