//  FourfoldGuideScreenshotTests.swift
//  The pictures for the bundled user guide (Docs/manual/fourfold-guide). Run by Scripts/fourfold-harness/guide-screens.sh on ONE iPad in the
//  RELEASE configuration, so the pictures show the tabs the shipping app shows (the DEBUG build adds MIX, REEL, the DRUM pads and more).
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
        tap("label == 'Mute'", settle: 1.4); shot("m-out-mute")
        tap("label == 'Ratchet'", settle: 1.0); tap("label BEGINSWITH 'Ratchet on emitter A'", settle: 1.4); shot("m-out-ratch", tree: true)
        tap("label == 'C C emitters'", settle: 1.0)
        tap("label BEGINSWITH 'Output A, CC 74'", settle: 1.4); shot("m-out-cc")
        let slot = find("label BEGINSWITH 'Output A, CC 74'")
        if slot.exists { slot.press(forDuration: 1.0); Thread.sleep(forTimeInterval: 1.4); shot("m-out-cc-edit", tree: true) }
        if tap("label == 'Harmony'", settle: 1.5) { shot("m-harmony") }
        flushLog("m-log")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A DRUM session: four drums with hits, kit drums lit on three lanes, then every lane tab, the KIT and VEL/GATE grids and the FILL pool.
    func testDrumTour() {
        launch()
        toDrum()
        shot("d-fresh")
        pageTab("Euclid")
        tapNth("label BEGINSWITH 'More hits'", 0)             // lane 1: 4 of 8
        tapNth("label BEGINSWITH 'More hits'", 2, times: 5)   // lane 3: 5 of 8
        tapNth("label BEGINSWITH 'More hits'", 3, times: 2)   // lane 4: 2 of 8
        for cell in ["Lane 1, rank 3", "Lane 1, rank 5", "Lane 2, rank 4", "Lane 2, rank 8", "Lane 3, rank 6"] { tap("label BEGINSWITH '\(cell),'", settle: 0.4) }
        Thread.sleep(forTimeInterval: 2)
        pageTabs("d", ["Pool", "Euclid", "Kit"], trees: ["Kit"])
        let second = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Second drum'"))
        if second.count > 1 { let layer = second.element(boundBy: 1).descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'layer'")).firstMatch; if layer.exists { layer.tap() } else { tapNth("label ==[c] 'layer'", 1) } }
        else { tapNth("label ==[c] 'layer'", 1) }
        let maxChip = find("label == 'Maximum ranks'")   // lane 1: MAX ALL → 3 (the chip takes a vertical drag, 16 pt a step, down lowers), so its oldest lit rank is next to drop
        if maxChip.waitForExistence(timeout: 2) {
            let from = maxChip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.15, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 84)))
        }
        Thread.sleep(forTimeInterval: 2.5); shot("d-tab-kit-layer", tree: true)
        shot("d-overview")
        pageTabs("d", ["Velocity", "Gate", "Resets", "Fill"], trees: ["Velocity", "Resets"])
        tap("label BEGINSWITH 'Fill bar 4'", settle: 0.4); tap("label BEGINSWITH 'Fill bar 8'", settle: 0.4); tap("label BEGINSWITH 'Fill land'", settle: 1.5)
        shot("d-tab-fill-set")
        if tap("label == 'Fill pool'", settle: 1.4) { shot("d-fill-pool", tree: true); tap("label == 'Close'") }
        pageTab("Velocity"); tap("label BEGINSWITH 'Drum walk' OR label BEGINSWITH 'Drum riff'", settle: 1.2); shot("d-tab-velocity-walk", tree: true)
        pageTab("Kit")
        tap("label == 'Velocity and gate'", settle: 1.4); shot("d-grid-velgate")
        tap("label == 'Kit'", settle: 1.4); shot("d-grid-kit")
        pageTab("Pool"); tap("label == 'Kit velocities' OR label == 'VEL'", settle: 1.2); shot("d-tab-pool-vel", tree: true)
        flushLog("d-log")
        XCUIDevice.shared.orientation = .portrait
    }
}
