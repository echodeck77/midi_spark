//  FourfoldUIHelpers.swift — shared lookups for the Fourfold UI tests. The page has no accessibilityIdentifiers (and needs none): every control a VoiceOver user can reach carries a label, so the tests find things the way VoiceOver does,
//  by label — which also means a control that loses its label fails a test here.

import XCTest

extension XCUIApplication {
    /// The first element (any type) whose accessibility label is exactly `label`.
    func el(_ label: String) -> XCUIElement { descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch }
    /// Lane N's card. OUT GRID (2026-12-24): the OUT tab's lane headers are spoken "Lane N" as well (Docs/ferry-out-grid.md §8.2) and come first on the page, so the label alone no longer means the card.
    func laneCard(_ n: Int) -> XCUIElement { otherElements.matching(NSPredicate(format: "label == %@", "Lane \(n)")).firstMatch }
    /// Every element whose label starts with `prefix` (lane tabs: "Riff, ", "Notes, " …; four lanes → four matches, in lane order).
    func els(prefix: String) -> XCUIElementQuery { descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)) }
    /// A fresh launch on the factory document (the app restores its last session otherwise).
    /// OPENING VIEW (2026-12-12): the grid panel opens on RIFF again (it opened on STACK from HEADER MODE 2026-12-06 until then);
    /// `riffGrid` (default true) still taps RIFF after launch — a no-op now — so the tests keep their starting state whatever the
    /// opening view becomes. Pass false to see the real opening view.
    static func fresh(_ extra: [String] = [], riffGrid: Bool = true) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["--fresh"] + extra; app.launch()
        if riffGrid { let r = app.buttons["Riff"].firstMatch; if r.waitForExistence(timeout: 5) { r.tap() } }
        return app
    }
    /// MIX has no tab in any build since 2026-12-24 (`euclideousMixTabVisible`), but its panel stays compiled: a test of the panel skips here, and runs again the day the tab is turned on.
    func openMix() throws {
        guard buttons["Mix"].waitForExistence(timeout: 3) else { throw XCTSkip("MIX has no tab in this build") }
        buttons["Mix"].tap()
    }
}

extension XCTestCase {
    /// Fails (with the label) unless the element shows up.
    @discardableResult func need(_ e: XCUIElement, _ what: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(e.waitForExistence(timeout: timeout), "expected \(what) on screen", file: file, line: line)
        return e
    }
    func gone(_ e: XCUIElement, _ what: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while e.exists && Date() < end { Thread.sleep(forTimeInterval: 0.1) }
        XCTAssertFalse(e.exists, "expected \(what) to be gone", file: file, line: line)
    }
    func value(_ e: XCUIElement) -> String { (e.value as? String) ?? "\(e.value ?? "")" }
}
