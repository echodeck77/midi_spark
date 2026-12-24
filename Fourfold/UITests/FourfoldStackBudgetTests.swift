//  FourfoldStackBudgetTests.swift — the stack budget of the page's eager build chain (Fourfold/Shared/FourfoldStackProbe.swift; crash `FourfoldAU-2026-10-25-213535.ips`).
//  The AU extension's main thread has 1,008 KB of stack, and what sits UNDER the page when it is rebuilt is not small: on the iPad the 2026-10-25 crash had a gesture handler plus SwiftUI's synchronous
//  re-render (≈ 320 KB) beneath a page build that needed ≈ 690 KB, in a Debug build. After `EuclideousStackBreak` the same walk reads well under the budget below; if a change re-nests the build (or one
//  tab gets much heavier) this fails in the simulator instead of crashing in AUM. Debug build (that is what UI tests run); only a sample at a few places on the deep chains, not a continuous watch —
//  so a NEW deep leaf should also call `FourfoldStackProbe.note()`.

import XCTest

final class FourfoldStackBudgetTests: XCTestCase {
    /// 1,008 KB of stack − ≈ 320 KB beneath the page on the device when a gesture triggers a rebuild (the crash) − a margin of ≈ 90 KB. The walk read ≈ 350 KB in Oct, 533 KB by Dec (one `tabContent` switch over every tab took 302 KB — STACK GROWTH 2026-12-14); since that fix 298 KB (Release 286 KB). Before `EuclideousStackBreak` it read 888 KB. "STACK STEP" lines and the app's `tmp/fourfold-stack-chain.txt` say which step and which frames.
    static let budgetKB = 600

    override func setUp() { continueAfterFailure = false }

    private func deepest(_ app: XCUIApplication) -> Int {
        Thread.sleep(forTimeInterval: 0.6)
        let e = app.el("Stack probe")
        XCTAssertTrue(e.waitForExistence(timeout: 5), "the stack probe element")
        let v = value(e)                                         // "deepest=372 KB"
        return Int(v.replacingOccurrences(of: "deepest=", with: "").replacingOccurrences(of: " KB", with: "")) ?? -1
    }

    /// STACK CHAIN (2026-12-14): the running deepest after each step of the walk, so a growth can be pinned to the step (the tab, the lane mode, the pop-up) that made it.
    private func stepReading(_ app: XCUIApplication, _ step: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let e = app.el("Stack probe")
        if e.exists { print("STACK STEP \(step): \(value(e))") }
    }

    func testEveryTabOnEveryLaneStaysUnderTheStackBudgetInBothOrientations() {
        let app = XCUIApplication.fresh(["--stack-probe"])
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            Thread.sleep(forTimeInterval: 1.0)
            // TAB STRIP (2026-10-29): one tab for all four cards — each tab is built on every lane at once
            for tab in ["Riff, ", "Stack, ", "Pool, ", "Euclid"] {   // POOL → INPUTS → LANE MODE (Paul 2026-11-25); ANSWER tab removed (2026-11-25)
                let t = tab == "Euclid" ? app.buttons["Euclid"].firstMatch : app.els(prefix: tab).firstMatch   // (the EUCLID segment has no glyph cluster, so its exact label is "Euclid"; ANSWER's own switches are "Rhythm, lane n")
                if t.waitForExistence(timeout: 3) { t.tap() }
                stepReading(app, "\(orientation.rawValue) tab \(tab)")
            }
            for panel in ["Lanes", "Ratchet", "Mix", "Euclid", "Mix", "Euclid"] where app.buttons[panel].waitForExistence(timeout: 3) { app.buttons[panel].tap(); stepReading(app, "\(orientation.rawValue) panel \(panel)") }
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 1.0)
        let resetsTab = app.buttons["Resets"]; if resetsTab.waitForExistence(timeout: 3) { resetsTab.tap(); Thread.sleep(forTimeInterval: 0.6) }
        stepReading(app, "RESETS tab")   // RESETS (2026-11-11): the restart tiles moved off EUCLID onto the RESETS tab — show it so the editor builds + exists here
        // RESETS (2026-12-14 fix): the restart editor is no longer a modal opened from a tile — the RESETS tab builds each lane's editor inline ("Lane n restarts"
        // cards), so showing the tab IS the walk; a unit-chip tap where one is offered wakes a chain so its source squares and timeline build too.
        let restartCard = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Lane 1 restarts")).firstMatch
        XCTAssertTrue(restartCard.waitForExistence(timeout: 3), "lane 1's restart card on RESETS (the editor is part of the walk)")
        for label in ["Count riffs", "Count hits"] { let c = app.el(label); if c.waitForExistence(timeout: 2) { c.tap(); Thread.sleep(forTimeInterval: 0.4) } }
        stepReading(app, "RESETS unit chips")
        let harmony = app.buttons["Harmony"]                                   // INPUTS + HARMONY (2026-11-06): the page with a pill popover and the PICK editor open is the deepest new build chain
        if harmony.waitForExistence(timeout: 3) {
            harmony.tap()
            for label in ["Grid 1 timing", "Edit pick notes", "Colour rows"] { let c = app.el(label); if c.waitForExistence(timeout: 3) { c.tap(); Thread.sleep(forTimeInterval: 0.4) } }
            stepReading(app, "HARMONY page")
            let close = app.buttons["Close harmony"]; if close.waitForExistence(timeout: 3) { close.tap() }
        }
        // REEL PAGE (2026-12-24): the page with music on it, which mounts over the whole of the one below
        if app.buttons["Play"].waitForExistence(timeout: 3) {
            app.buttons["Play"].tap(); Thread.sleep(forTimeInterval: 5); app.buttons["Stop"].tap(); app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reel'")).firstMatch.tap()
            XCTAssertTrue(app.el("Loop position").waitForExistence(timeout: 5), "the reel"); app.buttons["Follow"].tap(); stepReading(app, "REEL page"); app.buttons["Close the reel"].tap()
        }
        // HOCKET RETIRED (2026-11-17): the pop-up probe is removed (no button to open it; the pop-up is no longer mounted).
        let kb = deepest(app)
        print("STACK PROBE deepest = \(kb) KB (budget \(Self.budgetKB) KB)")
        XCTAssertGreaterThan(kb, 0, "the probe saw nothing — is it wired?")
        XCTAssertLessThan(kb, Self.budgetKB, "the page's build chain reached \(kb) KB of main-thread stack; the extension has 1,008 KB and a rebuild under a gesture needs ≈ 320 KB beneath it. Put a `EuclideousStackBreak` around the heaviest new builder.")
    }
}
