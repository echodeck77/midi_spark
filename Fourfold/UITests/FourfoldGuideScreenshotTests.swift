//  FourfoldGuideScreenshotTests.swift
//  The pictures for the bundled user guide (Docs/manual/fourfold-guide). Run by Scripts/fourfold-harness/guide-screens.sh on ONE iPad in the
//  RELEASE configuration, so the pictures show the tabs the shipping app shows (the DEBUG build adds REEL and more).
//  Each step attaches a landscape screenshot; `tree` attachments carry the accessibility tree (the labels the guide's wording is checked
//  against) and the `-log` attachment says which page-tab taps found their target. Scripts/fourfold-harness/guide-crop.py cuts the guide's
//  pictures out of the screenshots (its frames belong to the 11-inch iPad Air). Like FourfoldScreenshotTests it judges nothing.

import XCTest

final class FourfoldGuideScreenshotTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private var app: XCUIApplication!

    private func shot(_ name: String, tree: Bool = false) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
        var lines: [String] = []
        for label in ["Lane view", "Instrument mode"] { let e = find("label == '\(label)' OR identifier == '\(label)'"); if e.exists { lines.append("\(label)|\(e.frame)") } }
        let cards = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Lane 1 ' OR label BEGINSWITH 'Lane 2 ' OR label BEGINSWITH 'Lane 3 ' OR label BEGINSWITH 'Lane 4 '"))
        for i in 0..<min(cards.count, 12) { let e = cards.element(boundBy: i); lines.append("\(e.label)|\(e.frame)") }
        let f = XCTAttachment(string: lines.joined(separator: "\n")); f.name = name + "-frames"; f.lifetime = .keepAlways; add(f)
        if tree { let t = XCTAttachment(string: app.debugDescription); t.name = name + "-tree"; t.lifetime = .keepAlways; add(t) }
    }
    private func find(_ format: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch }
    @discardableResult private func tap(_ format: String, settle: TimeInterval = 0.8) -> Bool {
        let e = find(format)
        guard e.waitForExistence(timeout: 3) else { return false }
        e.tap(); Thread.sleep(forTimeInterval: settle); return true
    }
    /// A lane-strip tab by its spoken name ("Riff, all on" / "Euclid"). RIFF, STACK and KIT are also grid-panel tabs (labelled exactly "Riff" …),
    /// so those three match the strip's longer label only.
    private func pageTab(_ name: String) {
        let format = ["Riff", "Stack", "Kit"].contains(name) ? "label BEGINSWITH '\(name), '" : "label == '\(name)' OR label BEGINSWITH '\(name), '"
        let ok = tap(format, settle: 1.6)
        tabLog.append("\(name): tapped \(ok)")
    }
    private var tabLog: [String] = []
    private func flushLog(_ name: String) { let a = XCTAttachment(string: tabLog.joined(separator: "\n")); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func launch() {
        app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2.5)
    }
    private func toDrum() {
        let mode = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        let drum = mode.waitForExistence(timeout: 3) ? mode.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch
        if drum.waitForExistence(timeout: 3) { drum.tap() }
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func pageTabs(_ prefix: String, _ names: [String], trees: Set<String> = [], each: ((String) -> Void)? = nil) {
        for name in names { pageTab(name); each?(name); shot("\(prefix)-tab-\(name.lowercased())", tree: trees.contains(name)) }
    }
    private func nth(_ format: String, _ i: Int) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: format)).element(boundBy: i) }
    private func tapNth(_ format: String, _ i: Int, times: Int = 1) {
        for _ in 0..<times { let e = nth(format, i); guard e.waitForExistence(timeout: 2) else { return }; e.tap(); Thread.sleep(forTimeInterval: 0.25) }
    }

    /// A MELODIC session on a factory preset: every lane tab, every grid view, every output tab, the CC editor and the HARMONY page.
    func testMelodicTour() {
        launch()
        if tap("label == 'Presets'", settle: 1.2) {
            shot("m-presets")
            tap("label == 'RIFF LEAD'", settle: 1.5)
            if find("label == 'PRESETS'").exists { tap("label == 'Close'") }
        }
        tap("label == 'Riff'", settle: 1.0)   // the grid panel on RIFF
        Thread.sleep(forTimeInterval: 2)
        pageTabs("m", ["Pool", "Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Alt"], trees: ["Stack", "Fill", "Gate"])
        pageTab("Velocity"); tap("label == 'Riff walk'", settle: 1.2); shot("m-tab-velocity-walk", tree: true)
        pageTab("Riff")
        shot("m-overview")
        tap("label == 'Stack'", settle: 1.4); shot("m-grid-stack")
        tap("label == 'Velocity and gate'", settle: 1.0)
        for (col, level) in [(2, 1), (4, 2), (6, 1), (8, 3)] { let e = find("label == 'Velocity column \(col)'"); if e.exists { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.125 + 0.25 * Double(level))).tap() } }
        for (col, level) in [(1, 2), (3, 3), (5, 2), (7, 3)] { let e = find("label == 'Gate column \(col)'"); if e.exists { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.125 + 0.25 * Double(level))).tap() } }
        Thread.sleep(forTimeInterval: 1.2); shot("m-grid-velgate", tree: true)
        tap("label == 'Riff'", settle: 1.2)
        tap("label == 'Out'", settle: 1.4); Thread.sleep(forTimeInterval: 1.5); shot("m-out-grid", tree: true)   // OUT GRID (2026-12-24): OUT took MUTE's place
        tap("label == 'Ratchet'", settle: 1.0); tap("label BEGINSWITH 'Ratchet on emitter A'", settle: 1.4); shot("m-out-ratch", tree: true)
        tap("label == 'C C emitters'", settle: 1.0)
        tap("label BEGINSWITH 'Output A, CC 74'", settle: 1.4); shot("m-out-cc")
        let slot = find("label BEGINSWITH 'Output A, CC 74'")
        if slot.exists { slot.press(forDuration: 1.0); Thread.sleep(forTimeInterval: 1.4); shot("m-out-cc-edit", tree: true) }
        if tap("label == 'Harmony'", settle: 1.5) { shot("m-harmony") }
        if tap("label == 'Close harmony'", settle: 1), tap("label BEGINSWITH 'Reel'", settle: 7) { shot("m-reel", tree: true) }      // the tour has played for a minute or two by now; 7 s: the loop's count and a bar or more of it
        flushLog("m-log")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A touch at `f` of a slider's height (0 = the top) puts its handle there. The first match is lane 1's. (Look elements up with `find`, once each: comparing the frames of every match
    /// crashed the app inside XCTest's own library, `runtime_issue_os_log_fault_callback`, 2026-12-23 — too many queries, nothing of Fourfold's.)
    private func slide(_ label: String, _ f: Double) { find("label == '\(label)'").coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: f)).tap(); Thread.sleep(forTimeInterval: 0.5) }

    /// The MELODIC pictures that need a prepared session: velocity MIN on OFF beside the walk settings, REL beside ABS, two fills, and seven scenes with REVERT counting.
    func testMelodicPreparedTour() {
        launch()
        if tap("label == 'Presets'", settle: 1.2) { tap("label == 'RIFF LEAD'", settle: 1.5); if find("label == 'PRESETS'").exists { tap("label == 'Close'") } }
        // lane 1 plays both parts, and the VEL and GATE grids use every row
        tap("label == 'Stack'", settle: 0.8)
        for r in [3, 5, 8] { let cell = find("label BEGINSWITH 'Lane 1, rank \(r),'"); if cell.exists, !((cell.value as? String) ?? "").hasPrefix("on") { cell.tap(); Thread.sleep(forTimeInterval: 0.4) } }
        let stack = find("label == 'Play stack, lane 1'"); if stack.exists, (stack.value as? String) != "on" { stack.tap() }
        tap("label == 'Velocity and gate'", settle: 0.8)
        for (grid, levels) in [("Velocity", [0, 2, 1, 3, 0, 2, 1, 2]), ("Gate", [2, 3, 0, 3, 1, 3, 0, 2])] {
            for (i, level) in levels.enumerated() { let e = find("label == '\(grid) column \(i + 1)'"); if e.exists { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.125 + 0.25 * Double(level))).tap() } }
        }
        tap("label == 'Riff'", settle: 0.8)
        pageTab("Velocity"); slide("Stack maximum", 0.12); slide("Stack minimum", 0.98); find("label == 'Riff walk'").tap(); Thread.sleep(forTimeInterval: 2); shot("m-velocity-off", tree: true)
        find("label == 'Riff walk'").tap()
        pageTab("Gate")
        find("label == 'Riff gate length'").buttons["Relative"].firstMatch.tap(); find("label == 'Stack gate length'").buttons["Absolute"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6)
        slide("Riff long", 0.30); slide("Riff short", 0.69); slide("Stack long", 0.13); slide("Stack short", 0.98)
        Thread.sleep(forTimeInterval: 1.5); shot("m-gate-rel-abs", tree: true)
        pageTab("Fill")
        for cell in ["Fill 1, bar 4,", "Fill 1, bar 8,", "Fill 2, bar 8,"] { find("label BEGINSWITH '\(cell)'").tap(); Thread.sleep(forTimeInterval: 0.5) }
        for c in ["Fill 2 speed, times four", "Fill 2 hits, build", "Edit fill 1", "Fill 1 speed, times two", "Fill 1 length, half"] { let e = find("label ==[c] '\(c)'"); tabLog.append("\(c): \(e.exists)"); if e.exists { e.tap() }; Thread.sleep(forTimeInterval: 0.5) }
        Thread.sleep(forTimeInterval: 1); shot("m-fill-two", tree: true)
        // seven scenes, each a few moves away from the one before, then back to the first with REVERT on 4 bars
        pageTab("Euclid"); tap("identifier == 'emitterTab.scenes'", settle: 1)
        func slot(_ n: Int) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "scenes.slot.\(n)").firstMatch }
        func more(_ lane: Int, _ times: Int) { tapNth("label BEGINSWITH 'More hits'", lane - 1, times: times) }
        func fewer(_ lane: Int, _ times: Int) { tapNth("label BEGINSWITH 'Fewer hits'", lane - 1, times: times) }
        func part(_ name: String, _ lane: Int) { tap("label == 'Play \(name), lane \(lane)'", settle: 0.4) }
        let moves: [() -> Void] = [
            { more(2, 3); more(3, 2); more(4, 2) }, { part("stack", 1); fewer(1, 2); part("riff", 2) }, { part("stack", 1); more(1, 3); part("riff", 3); part("stack", 2) }, { part("riff", 1); more(4, 2); part("stack", 2) },
            { part("riff", 1); part("stack", 1); fewer(1, 1); more(2, 2) }, { part("stack", 3); fewer(3, 2); part("riff", 4); part("stack", 1) }, { part("riff", 4); more(3, 3); part("stack", 3); fewer(2, 4) }]
        for (i, move) in moves.enumerated() { move(); slot(i + 1).press(forDuration: 0.9); Thread.sleep(forTimeInterval: 0.6); tabLog.append("scene \(i + 1): \((slot(i + 1).value as? String) ?? "-")") }
        slot(1).tap(); for _ in 0..<3 { tap("identifier == 'scenes.revert'", settle: 0.3) }
        Thread.sleep(forTimeInterval: 3)
        for n in 1...4 { shot("m-out-scenes-\(n)", tree: n == 1); Thread.sleep(forTimeInterval: 1.2) }
        flushLog("m-prepared-log")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A DRUM session: four drums with hits, kit drums lit on three lanes, then every lane tab, the KIT and VEL/GATE grids, the FILL pool and the RATCH tab.
    func testDrumTour() {
        launch()
        toDrum()
        shot("d-fresh")
        pageTab("Euclid")
        tapNth("label BEGINSWITH 'More hits'", 0)             // lane 1: 4 of 8
        tapNth("label BEGINSWITH 'More hits'", 2, times: 5)   // lane 3: 5 of 8
        tapNth("label BEGINSWITH 'More hits'", 3, times: 2)   // lane 4: 2 of 8
        for cell in ["Lane 1, rank 1", "Lane 1, rank 3", "Lane 1, rank 5", "Lane 2, rank 2", "Lane 2, rank 4", "Lane 2, rank 8", "Lane 3, rank 7", "Lane 3, rank 6", "Lane 4, rank 3"] { tap("label BEGINSWITH '\(cell),'", settle: 0.4) }
        Thread.sleep(forTimeInterval: 2)
        pageTabs("d", ["Pool", "Euclid", "Kit"], trees: ["Kit"])
        // what the captions say: lanes 1 and 3 SWAP, lane 2 LAYER, lane 4's kit off; lanes 1 and 2 take 1 hit in every 7
        tap("label == 'Hits'", settle: 0.4)                   // lane 1 counts its hits (a new session's lane 1 counts MISSES)
        for lane in [1, 3] { let sw = nth("label == 'Swap'", lane - 1); if sw.exists, !sw.isSelected { sw.tap(); Thread.sleep(forTimeInterval: 0.4) } }
        for lane in [1, 2] { let c = nth("label == 'Pick'", lane - 1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: 0, dy: 120))); Thread.sleep(forTimeInterval: 0.4) }
        tap("label == 'Play kit, lane 4'", settle: 0.4)
        tap("label == 'Maximum ranks 3'", settle: 0.4)   // lane 1: MAX 3 (the default since MAX SELECTOR 2026-12-12 — the tap is a no-op kept so the picture holds if the default moves), so its oldest lit rank is next to drop
        Thread.sleep(forTimeInterval: 2.5); shot("d-tab-kit-layer", tree: true)
        shot("d-overview")
        pageTabs("d", ["Velocity", "Gate", "Resets", "Fill"], trees: ["Velocity", "Resets"])
        tap("label BEGINSWITH 'Fill 1, bar 4,'", settle: 0.4); tap("label BEGINSWITH 'Fill 1, bar 8,'", settle: 0.4); tap("label BEGINSWITH 'Fill 1 land'", settle: 1.5)   // FILL TWO: the cells and the per-fill controls speak their fill
        shot("d-tab-fill-set")
        if tap("label == 'Fill pool'", settle: 1.4) { shot("d-fill-pool", tree: true); tap("label == 'Close'") }
        pageTab("Velocity"); tap("label BEGINSWITH 'Drum walk' OR label BEGINSWITH 'Drum riff'", settle: 1.2); shot("d-tab-velocity-walk", tree: true)
        pageTab("Kit")
        tap("label == 'Velocity and gate'", settle: 1.4); shot("d-grid-velgate")
        tap("label == 'Kit'", settle: 1.4); shot("d-grid-kit")
        pageTab("Pool"); tap("label == 'Kit velocities' OR label == 'VEL'", settle: 1.2); shot("d-tab-pool-vel", tree: true)
        // DRUM RATCH ON THE LANES (2026-12-25): the RATCH tab comes last, so every picture above is of a session with no ratchet in it. Lane 1: the drum's ratchet on and the kit's off, both closed.
        // Lane 2: the drum's on with its settings open, which leaves the kit's as a slim strip.
        pageTab("Ratch")
        for id in ["laneRatch.toggle.0.0", "laneRatch.toggle.1.0", "laneRatch.settings.1.0"] { let ok = tap("identifier == '\(id)'", settle: 0.6); tabLog.append("\(id): tapped \(ok)") }
        Thread.sleep(forTimeInterval: 2.5); shot("d-tab-ratch", tree: true)
        flushLog("d-log")
        XCUIDevice.shared.orientation = .portrait
    }
}
