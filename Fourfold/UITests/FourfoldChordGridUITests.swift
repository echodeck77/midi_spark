//  FourfoldChordGridUITests.swift — Paul 2026-12-23: "the lower options on the chord grid don't light up. They sound, but not light up."
//  Every row of both HARMONY grids is touched where a finger would touch it; the cell it sets, and no other in its column, must read as set. A picture of each grid is kept.

import XCTest

final class FourfoldChordGridUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func column(_ grid: XCUIElement, _ c: Int) -> [XCUIElement] {
        grid.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Column \(c), '")).allElementsBoundByIndex
    }
    private func touch(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); Thread.sleep(forTimeInterval: 0.25) }

    func testEveryRowOfBothChordGridsLightsWhenItIsTouched() {
        let app = XCUIApplication.fresh([])
        app.buttons["Harmony"].firstMatch.tap()
        let page = need(app.descendants(matching: .alert)["Harmony"], "the HARMONY page"); Thread.sleep(forTimeInterval: 0.8)
        for n in 1...2 {
            let grid = need(page.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Grid \(n), '")).firstMatch, "chord grid \(n)")
            // the twelve rows across the eight columns, the lower eight (V in a minor key or its like, the borrowed chords, REST) last so that they are what the picture shows
            for row in Array(0..<4) + Array(4..<12) {
                let c = row % 8 + 1, cells = column(grid, c)
                XCTAssertEqual(cells.count, 12, "grid \(n), column \(c): twelve rows")
                guard cells.count == 12 else { return }
                touch(cells[row])
                XCTAssertEqual(cells.indices.filter { value(cells[$0]) == "selected" }, [row], "grid \(n), \(cells[row].label): the cell that was set is the one that is lit")
            }
            shot("chord-grid-\(n)")
        }
        need(page.descendants(matching: .any).matching(NSPredicate(format: "label == 'Colour rows'")).firstMatch, "the COLOUR switch").tap(); Thread.sleep(forTimeInterval: 0.6)
        let grid = page.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Grid 1, '")).firstMatch
        for row in column(grid, 1).indices {
            let cells = column(grid, row + 1)
            touch(cells[row])
            XCTAssertEqual(cells.indices.filter { value(cells[$0]) == "on" }, [row], "\(cells[row].label): the colour that was set is the one that is lit")
        }
        shot("chord-grid-1-colours")
    }
}
