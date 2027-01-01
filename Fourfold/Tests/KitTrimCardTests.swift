import XCTest
import Foundation
import CoreGraphics

/// DRUM HOLD AND KIT TRIM ferry (2026-12-10) §5 tests 10–12 — the KIT card's NOTE | VEL switch and trim selectors: frames at every
/// layout (nothing clipped), the trim gestures' pure arithmetic, and the view wiring (source checks: SwiftUI view state has no unit reach).
final class KitTrimCardTests: XCTestCase {

    private static func pageSource() throws -> String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("UI/EuclideousPage.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }
    private static func body(of fn: String, in src: String) -> String {
        guard let r = src.range(of: "private func \(fn)(") else { return "" }
        let rest = src[r.lowerBound...]
        let end = rest.dropFirst().range(of: "\n    private func ")?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }

    // 10. Card: NOTE | VEL in the KIT section's trailing half; VEL shows trims with the note small under them; NOTE restores the note
    // view; the view resets to NOTE on a tab change (and a mode change / load).
    func testCardWiring() throws {
        let src = try Self.pageSource()
        let card = Self.body(of: "drumKitCard", in: src)
        XCTAssertTrue(card.contains("pos(L.kitSwitch, kitTrimSwitch(idx, L: L))"), "the switch sits in the trailing half")
        let cell = Self.body(of: "drumKitCell", in: src)
        XCTAssertTrue(cell.contains("kitTrimLit[idx]") && cell.contains("kitTrimCellBody") && cell.contains("kitNoteCellBody"), "VEL ⇒ trims, NOTE ⇒ the notes as built")
        let reset = Self.body(of: "drumHoldResetAll", in: src)
        XCTAssertTrue(reset.contains("kitTrimLit = [false, false, false, false]"), "back to NOTE")
        // review 2026-12-24: a ‹ › held as its tab goes stops there, and a drag that the system takes away is over
        XCTAssertTrue(reset.contains("Array(kitTrimTask.values) + Array(kitCellTask.values) { t.cancel() }") && reset.contains("kitTrimTask = [:]") && reset.contains("kitCellTask = [:]"), "nothing goes on stepping")
        XCTAssertTrue(Self.body(of: "kitBoxDrag", in: src).contains("EuclideousHoldDrag(")); XCTAssertFalse(Self.body(of: "kitPatternRow", in: src).contains("DragGesture("))
        XCTAssertTrue(Self.body(of: "closeTabScopedPickers", in: src).contains("drumHoldResetAll()"), "tab change")
        XCTAssertTrue(src.contains(".onChange(of: euclideousSessionIsDrum(lines)) { drum in\n                        drumHoldResetAll()"), "mode change")   // OPENING VIEW (2026-12-12) moved the line's comment; the call is what matters
        XCTAssertTrue(src.contains("euclideousRandomHistoryMoved(); drumHoldResetAll()"), "session load")
        let sw = Self.body(of: "kitTrimSwitch", in: src)
        XCTAssertTrue(sw.contains("\"NOTE\"") && sw.contains("\"VEL\"") && sw.contains("0xECECEE") && sw.contains("0x151518") && sw.contains("0xC9CAD0") && sw.contains("0x202125"))
        XCTAssertTrue(sw.contains("\"Kit notes\"") && sw.contains("\"Kit velocities\"") && sw.contains(".isSelected"), "§4.1")
        // §3.2 the VEL look
        let vel = Self.body(of: "kitTrimCellBody", in: src)
        XCTAssertTrue(vel.contains("kitCellLines(slot, L: L)") && Self.body(of: "kitCellLines<V: View>", in: src).contains("0x55565C"), "the rank, drawn by the one helper both looks share (MINI SPLIT in Mini Drums)")
        XCTAssertTrue(vel.contains("shown == 0 ? 0x6E7480 : 0xF2F4F7") && vel.contains("0xA3A4AA"))
        XCTAssertFalse(vel.contains("drumNoteStack"), "no off-template treatment in VEL")
        XCTAssertEqual(euclideousKitTrimText(0), "0"); XCTAssertEqual(euclideousKitTrimText(3), "+3"); XCTAssertEqual(euclideousKitTrimText(-2), "\u{2212}2")
        XCTAssertEqual(euclideousKitTrimNoteLine(49), "49 C♯3", "the app names 60 C4 (DRUM CARD V2 §2.1), so 49 is C♯3 — the spec's \"49 C♯2\" is reported as a difference")
        XCTAssertEqual(euclideousKitTrimNoteLine(127), "127 G9")
    }

    // 11. Trim gestures: step, hold-repeat, scrub and double-tap; clamps at ±40 with dimmed steppers; one undo step each; VEL touches set no hold.
    func testTrimGestures() throws {
        XCTAssertEqual(euclideousKitTrimScrub(start: 0, startY: 100, y: 88), 1, "12 pt up raises one")
        XCTAssertEqual(euclideousKitTrimScrub(start: 0, startY: 100, y: 124), -2)
        XCTAssertEqual(euclideousKitTrimScrub(start: 35, startY: 500, y: 0), 40, "clamped")
        XCTAssertEqual(euclideousKitTrimScrub(start: -35, startY: 0, y: 500), -40)
        let src = try Self.pageSource()
        let vel = Self.body(of: "kitTrimCellBody", in: src)
        XCTAssertTrue(vel.contains("shown <= -euclideousKitTrimMax : shown >= euclideousKitTrimMax") && src.contains("opacity(dimmed ? 0.42 : 1)"), "steppers dim at the ends")
        XCTAssertTrue(vel.contains("TapGesture(count: 2)") && vel.contains("trim: 0, newStep: true"), "double-tap ⇒ 0, one step")
        XCTAssertTrue(vel.contains("400_000_000") && vel.contains("80_000_000"), "hold repeats as the note steppers")
        XCTAssertFalse(vel.contains("drumHoldBegin"), "§1.5 VEL touches set no hold")
        XCTAssertTrue(vel.contains("onEditStepEnded()"), "§1.6 a gesture that ends where it began records nothing")
        let write = Self.body(of: "kitTrimWrite", in: src)
        XCTAssertTrue(write.contains("!= t else { return }"), "a no-op step writes nothing (and does nothing at ±40)")
        // one undo step per burst, dropped when it ended where it began
        var u = UndoStack<Int>(cap: 10)
        u.record(5); XCTAssertTrue(u.dropLastStepIfUnchanged(current: 5)); XCTAssertFalse(u.canUndo)
        u.record(5); XCTAssertFalse(u.dropLastStepIfUnchanged(current: 6)); XCTAssertTrue(u.canUndo)
        // NOTE: the kit ‹ › no longer writes a step that changes nothing (it pinned a following kit to CUSTOM)
        XCTAssertTrue(Self.body(of: "kitNoteCellBody", in: src).contains("guard nn != from else { return }") && Self.body(of: "kitNoteCellBody", in: src).contains("kitNoteRepeat[idx] = nn"), "a no-op step writes nothing; a repeat counts from live state")
    }

    // 12. Layout: every frame inside the card at both references and every device layout; nothing clipped ("−40", "127 G9", NOTE / VEL).
    func testLayout() {
        for (name, w, h) in DrumKitTabCardTests.cardAreas() {
            let L = euclideousDrumKitCardLayout(width: w, height: h)
            print(String(format: "KIT TRIM CARD %@ (%.2f × %.2f): ", name, w, h)
                  + "kit \(L.kit) switch \(L.kitSwitch) NOTE \(L.kitSegments[0]) VEL \(L.kitSegments[1]) cell0 \(L.cells[0]) cell7 \(L.cells[7]) chevron \(L.chevron) fonts switch \(L.switchFont) rank \(L.cellRankFont) trim \(L.cellNoteFont) note \(L.cellNameFont) radii \(L.switchRadius)/\(L.segmentRadius) floors \(L.floors)")
            let card = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: -0.01, dy: -0.01)
            for r in [L.kitSwitch] + L.kitSegments { XCTAssertTrue(card.contains(r) && L.well.contains(r), "\(name): \(r) inside the well") }
            XCTAssertEqual(L.kitSwitch.width, L.kit.width, accuracy: 0.01, "\(name): the trailing half")
            XCTAssertEqual(L.kitSwitch.minY, L.kit.minY); XCTAssertEqual(L.kitSwitch.height, L.kit.height)
            XCTAssertGreaterThan(L.kitSwitch.minX, L.kit.maxX)
            XCTAssertEqual(L.kitSwitch.maxX, L.well.maxX - EuclideousDrumKitCardMetrics.wellPad * L.k, accuracy: 0.01)
            XCTAssertEqual(L.kitSegments[0].width, L.kitSegments[1].width, accuracy: 0.01, "equal segments")
            XCTAssertFalse(L.kitSegments[0].intersects(L.kitSegments[1]))
            XCTAssertFalse(L.kit.intersects(L.kitSwitch))
            XCTAssertFalse(L.floors.contains { $0.contains("clips") }, "\(name): \(L.floors)")
        }
        // the real reference card areas (the DRUM KIT TAB test's 229 / 229.67 are 4 pt short): the natural layout fits unscaled
        for (w, h) in [(CGFloat(360.67), CGFloat(233)), (367, 233.67)] {
            XCTAssertLessThanOrEqual(euclideousDrumKitCardLayout(width: w, height: h).naturalHeight, h)
        }
    }

    // §4.2 VoiceOver strings.
    func testSpoken() {
        XCTAssertEqual(euclideousKitTrimSpokenLabel(slot: 7), "Kit drum 8 velocity trim")
        XCTAssertEqual(euclideousKitTrimSpokenValue(trim: 3, note: 49), "plus 3, note 49, " + euclideousAccessibleNoteName(49, flatKey: false))
        XCTAssertEqual(euclideousKitTrimSpokenValue(trim: -2, note: 49), "minus 2, note 49, " + euclideousAccessibleNoteName(49, flatKey: false))
        XCTAssertTrue(euclideousAccessibleNoteName(49, flatKey: false).lowercased().contains("c sharp 3"), euclideousAccessibleNoteName(49, flatKey: false))
    }
}
