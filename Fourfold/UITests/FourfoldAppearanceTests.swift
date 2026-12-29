//  FourfoldAppearanceTests.swift — LIGHT MODE SPIKE (2026-12-13): the APPEARANCE row changes a RUNNING page.
import XCTest

final class FourfoldAppearanceTests: XCTestCase {
    private func brightness(_ app: XCUIApplication) -> Double {
        guard let cg = app.screenshot().image.cgImage else { return -1 }
        var px = [UInt8](repeating: 0, count: 32 * 32 * 4)
        let ctx = CGContext(data: &px, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        var sum = 0; for i in 0..<(32 * 32) { sum += Int(px[i * 4]) + Int(px[i * 4 + 1]) + Int(px[i * 4 + 2]) }
        return Double(sum) / Double(32 * 32 * 3)
    }
    func testAppearanceRowSwitchesTheRunningPage() {
        let app = XCUIApplication.fresh()
        app.buttons["Settings"].tap(); need(app.buttons["CLOCK"].firstMatch, "the CLOCK tab").tap()
        let row = need(app.el("Appearance"), "the APPEARANCE row")
        // Debug builds add developer rows above it, so the row starts below the fold: drag the sheet up until it is clear of the footer
        let win = app.windows.firstMatch
        for _ in 0..<6 where row.frame.maxY > win.frame.maxY - 60 { win.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7)).press(forDuration: 0.05, thenDragTo: win.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.4))) }
        // each step taps the next word along: DARK → LIGHT → SYSTEM
        var tries = 0
        while value(row) != "DARK" && tries < 4 { row.accessibilityIncrementCompat(); tries += 1 }
        Thread.sleep(forTimeInterval: 1)
        let dark = brightness(app)
        tries = 0
        while value(row) != "LIGHT" && tries < 4 { row.accessibilityIncrementCompat(); tries += 1 }
        XCTAssertEqual(value(row), "LIGHT", "the row is at \(row.frame) in a window of \(win.frame)")
        Thread.sleep(forTimeInterval: 1.5)
        let light = brightness(app)
        XCTAssertLessThan(dark, 90, "the page starts dark")
        XCTAssertGreaterThan(light, 150, "the page turned light without a relaunch (dark \(dark), light \(light))")
        tries = 0
        while value(row) != "DARK" && tries < 4 { row.accessibilityIncrementCompat(); tries += 1 }
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertLessThan(brightness(app), 90, "and back to dark")
    }
}
private extension XCUIElement {
    /// The row answers the adjustable action; a tap on its LIGHT/DARK words is the sighted route. Here: tap the next segment.
    func accessibilityIncrementCompat() {
        // segments are DARK 48 · LIGHT 56 · SYSTEM 64 wide, left-aligned in the row's control area; tap by scanning
        let order = ["DARK", "LIGHT", "SYSTEM"]
        let cur = (value as? String) ?? "DARK"; let next = order[((order.firstIndex(of: cur) ?? 0) + 1) % 3]
        // (The words sit in the lower half of the row. But at the foot of the sheet, where Debug builds put this row, the frame VoiceOver is given for it lies about 44 pt below the row as drawn: 2026-12-29, pending tasks. So the upper heights are tried as well.)
        for fy in [0.75, 0.6, 0.9, 0.45, 0.25, 0.1] {
            for fx in stride(from: 0.02, through: 0.98, by: 0.04) {
                coordinate(withNormalizedOffset: CGVector(dx: fx, dy: fy)).tap()
                if ((value as? String) ?? "") == next { return }
            }
        }
    }
}
