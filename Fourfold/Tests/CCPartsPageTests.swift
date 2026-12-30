//  CCPartsPageTests.swift — CC PARTS (Docs/ferry-cc-parts.md) §8 tests 15 to 18: the page's frames at every layout, the picker, the VALUE row in both modes, the rows' part word, and §7's words.
//  The views only place what these pure functions return (`Engine/CCRows.swift`); what a finger does on the real page is in `FourfoldCCPartsUITests`.

import XCTest
#if canImport(AppKit)
import AppKit
#endif

final class CCPartsPageTests: XCTestCase {
    private typealias M = EuclideousCCPartsMetrics
    /// The width of a word in the page's heavy monospaced face, tracked.
    private func width(_ s: String, _ size: CGFloat, tracking: CGFloat = 0, weight: NSFont.Weight = .heavy) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: size, weight: weight)]).width + tracking * CGFloat(s.count)
    }
    /// Every layout the page has, as OUT's tests list them, with the CC tab's body in each.
    private static var layouts: [(name: String, body: CGSize)] {
        OutGridTests.layouts.map { ($0.name, euclideousSeqTabBodySize(panelWidth: $0.panel.width, panelHeight: $0.panel.height)) }
    }
    /// The three narrowest Compact windows give the CC tab a body 214, 284 and 318 wide (a page 190, 260 and 294 wide). One line of header needs 332 at its least (gaps 5, stepper 78), and the page as built on main
    /// (a header about 322 wide) never fitted them either. AMENDMENT 1 §1.4 / §1.5: there the header takes two lines, and where a word or a bar has no room VALUE takes two rows and a control's name goes above it.
    private static let narrow: Set<String> = ["Compact 730", "Compact 800", "Compact 834"]
    private static let builtHeaderW: CGFloat = 26 + 34 + 100 + 12 + 34 + 25 + 49 + 7 * 6
    private func inside(_ r: CGRect, _ box: CGRect, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(r.minX >= box.minX - 0.01 && r.maxX <= box.maxX + 0.01 && r.minY >= box.minY - 0.01 && r.maxY <= box.maxY + 0.01, "\(what): \(r) runs past \(box)", file: file, line: line)
    }

    // MARK: test 15 — the frames at every layout

    func testTheHeaderAtEveryLayout() {
        var narrowed = 0
        for (name, body) in Self.layouts {
            let L = euclideousCCPageLayout(box: body), H = euclideousCCHeaderLayout(width: L.header.width)
            print("CC \(name): body \(String(format: "%.1f × %.1f", body.width, body.height)) header \(String(format: "%.1f", L.header.width)) \(H.lines == 2 ? "TWO LINES " : "")gap \(String(format: "%.2f", H.gap)) space \(String(format: "%.2f", H.space)) stepper \(String(format: "%.1f", H.stepper.width)) (chevrons \(String(format: "%.1f", H.chevronW))) FROM \(String(format: "%.1f…%.1f", H.from.minX, H.from.maxX))\(H.fits ? "" : " DOES NOT FIT")")
            XCTAssertTrue(H.fits, "\(name): the header has no room")
            // 6.2: 91 wide for all four names; the built pieces keep their sizes; in order, nothing overlaps, gaps never under 5, the stepper never under 78; nothing past an edge
            XCTAssertEqual(H.from.width, 91); XCTAssertEqual(H.back.width, 26); XCTAssertEqual(H.power.width, 34); XCTAssertEqual(H.emitter.width, 34)
            XCTAssertGreaterThanOrEqual(H.stepper.width, 78 - 0.001, name); XCTAssertLessThanOrEqual(H.stepper.width, M.stepperW + 0.001, name)
            let row = [H.back, H.power, H.stepper, H.onLabel, H.emitter, H.fromLabel, H.from]
            for r in row { XCTAssertEqual(r.height, 30); inside(r, CGRect(x: 0, y: 0, width: L.header.width, height: L.header.height), "\(name) header") }
            XCTAssertEqual(L.header.height, H.height); XCTAssertEqual(L.headerLines, H.lines)
            XCTAssertGreaterThanOrEqual(H.chevronW, 8, "\(name): the stepper's chevrons are too narrow to hit")
            // inside FROM's tile: chip, 5, the name, the chevron at the trailing edge; every name fits at 11.5 heavy, none shrunk
            XCTAssertEqual(H.name.minX - H.chip.maxX, 5); XCTAssertEqual(H.chevron.maxX, 91 - 6)
            for n in ["RIFF", "STACK", "DRUM", "KIT"] { XCTAssertLessThanOrEqual(width(n, 11.5), H.name.width, "\(name): \(n) doesn't fit FROM's tile") }
            if Self.narrow.contains(name) {
                // amendment 1 §1.4: two lines, 5 apart, both from the leading edge: back, power and the stepper; then ON, the output's tile and FROM's tile
                XCTAssertEqual(H.lines, 2, name); XCTAssertEqual(H.height, 65); XCTAssertGreaterThan(Self.builtHeaderW, L.header.width, "\(name): the built header fitted here, so one line must")
                for r in [H.back, H.power, H.stepper] { XCTAssertEqual(r.minY, 0) }; for r in [H.onLabel, H.emitter, H.fromLabel, H.from] { XCTAssertEqual(r.minY, 35, "\(name): the second line is 5 under the first") }
                XCTAssertEqual(H.back.minX, 0); XCTAssertEqual(H.onLabel.minX, 0)
                for line in [[H.back, H.power, H.stepper], [H.onLabel, H.emitter, H.fromLabel, H.from]] { for (a, b) in zip(line, line.dropFirst()) { XCTAssertEqual(b.minX - a.maxX, 6, accuracy: 0.001, "\(name): the built gap, where a line has room for it") } }
                XCTAssertEqual(H.stepper.width, 101, "\(name): the stepper is as built on a line of its own")
                continue
            }
            XCTAssertEqual(H.lines, 1, name); XCTAssertEqual(H.height, 30)
            for (a, b) in zip(row, row.dropFirst()) { XCTAssertGreaterThanOrEqual(b.minX - a.maxX, 5 - 0.001, "\(name): a gap under 5") }
            XCTAssertLessThanOrEqual(H.from.maxX, L.header.width + 0.001, "\(name): the header runs past the page"); XCTAssertEqual(H.back.minX, 0)
            for r in row { XCTAssertEqual(r.minY, 0) }
            // the room comes from the space after the stepper first, then the gaps, then the stepper
            if H.stepper.width < M.stepperW - 0.001 { narrowed += 1; XCTAssertEqual(H.gap, 5, accuracy: 0.001, name); XCTAssertEqual(H.space, 5, accuracy: 0.001, name) }
            if H.gap < 6 - 0.001 { XCTAssertEqual(H.space, H.gap, accuracy: 0.001, "\(name): the gaps give only after the space has") }
        }
        // the words' slots hold the words (9 heavy, tracked), and a three-digit CC number its own (18 heavy in 34)
        XCTAssertLessThanOrEqual(width("CC", 9, tracking: 0.72), M.ccLabelW); XCTAssertLessThanOrEqual(width("ON", 9, tracking: 0.72), M.onLabelW); XCTAssertLessThanOrEqual(width("FROM", 9, tracking: 0.72), M.fromLabelW)
        XCTAssertLessThanOrEqual(width("119", 18), M.stepperNumberW + 0.5)
        XCTAssertEqual(M.stepperW, 101)
        print("CC header: the stepper is narrowed in \(narrowed) of \(Self.layouts.count) layouts")
        // wide enough, nothing gives: the built gaps of 6, the room after the stepper is what is left
        let wide = euclideousCCHeaderLayout(width: 500)
        XCTAssertEqual(wide.gap, 6); XCTAssertEqual(wide.stepper.width, 101); XCTAssertEqual(wide.from.maxX, 500, accuracy: 0.001); XCTAssertEqual(wide.space, 500 - 325 - 30, accuracy: 0.001)
        // one line down to 332 (gaps 5, stepper 78), two from there down; a line of the two gives its gaps (5) and then the stepper; under 179 not even two lines fit
        XCTAssertEqual(euclideousCCHeaderLayout(width: 332).lines, 1); XCTAssertEqual(euclideousCCHeaderLayout(width: 331.9).lines, 2); XCTAssertTrue(euclideousCCHeaderLayout(width: 250).fits)
        let tight = euclideousCCHeaderLayout(width: 180); XCTAssertTrue(tight.fits); XCTAssertEqual(tight.from.maxX, 179); XCTAssertEqual(tight.stepper.width, 101)
        let small = euclideousCCHeaderLayout(width: 160); XCTAssertFalse(small.fits); XCTAssertEqual(small.stepper.width, 90, "the stepper gives to keep its line inside (26, 5, 34, 5, 90)")
        XCTAssertFalse(euclideousCCHeaderLayout(width: 178).fits)
    }
    func testTheValueRowAtEveryLayoutInBothModes() {
        XCTAssertEqual(euclideousCCValueChoices(drum: false).map { euclideousCCValueLabel($0, second: false) }, ["HITS", "RIFF", "VEL", "GATE", "PING", "CLIMB"])
        XCTAssertEqual(euclideousCCValueChoices(drum: false).map { euclideousCCValueLabel($0, second: true) }, ["HITS", "STACK", "VEL", "GATE", "PING", "CLIMB"], "the second reads STACK while FROM is on a stack")
        XCTAssertEqual(euclideousCCValueChoices(drum: true).map { euclideousCCValueLabel($0, second: true) }, ["HITS", "VEL", "GATE", "PING", "CLIMB"], "DRUM mode has no RIFF value")
        // the longest word's width, as the layout has it written down
        XCTAssertEqual(max(width("CLIMB", 11, tracking: 0.6), width("STACK", 11, tracking: 0.6)), M.valueWordW, accuracy: 0.5)
        var tightest = CGFloat.infinity
        for (name, body) in Self.layouts {
            for drum in [false, true] {
                let L = euclideousCCPageLayout(box: body, drum: drum)
                let labels = euclideousCCValueChoices(drum: drum).map { euclideousCCValueLabel($0, second: true) }, segs = euclideousCCValueFrames(area: L.valueRow, count: labels.count, rows: L.valueRows)
                XCTAssertEqual(segs.count, drum ? 5 : 6); XCTAssertEqual(segs.first!.minX, L.valueRow.minX, accuracy: 0.001)
                for s in segs { inside(s, L.valueRow, "\(name) VALUE"); XCTAssertEqual(s.height, 26); XCTAssertEqual(s.width, segs[0].width, accuracy: 0.001, "equal segments") }
                for (l, s) in zip(labels, segs) { XCTAssertGreaterThanOrEqual(s.width - width(l, 11, tracking: 0.6), 2 - 0.01, "\(name) \(drum ? "DRUM" : "MELODIC"): \(l) doesn't fit its segment") }
                if L.valueRows == 1 {
                    XCTAssertEqual(segs.last!.maxX, L.valueRow.maxX, accuracy: 0.001); XCTAssertEqual(L.valueRow.height, 26)
                    for (a, b) in zip(segs, segs.dropFirst()) { XCTAssertEqual(b.minX - a.maxX, 3, accuracy: 0.001, "the built gap") }
                    XCTAssertEqual(segs, euclideousCCValueSegments(row: L.valueRow, count: labels.count), "one row is the built row")
                } else {
                    // amendment 1 §1.5: two rows of three; on DRUM three and then two
                    XCTAssertEqual(L.valueRow.height, 55, name); XCTAssertEqual(segs[2].maxX, L.valueRow.maxX, accuracy: 0.001)
                    for i in 0..<3 { XCTAssertEqual(segs[i].minY, L.valueRow.minY) }; for i in 3..<segs.count { XCTAssertEqual(segs[i].minY, L.valueRow.minY + 29); XCTAssertEqual(segs[i].minX, segs[i - 3].minX, accuracy: 0.001) }
                    XCTAssertEqual(segs[1].minX - segs[0].maxX, 3, accuracy: 0.001)
                    XCTAssertLessThan((L.valueRow.width - 3 * CGFloat(labels.count - 1)) / CGFloat(labels.count), width("CLIMB", 11, tracking: 0.6) + 2, "\(name): two rows where one would have held the words")
                }
                if !Self.narrow.contains(name) { XCTAssertEqual(L.valueRows, 1, "\(name): a wider window doesn't change"); for (l, s) in zip(labels, segs) { tightest = min(tightest, s.width - width(l, 11, tracking: 0.6)) } }
                print("CC \(name) \(drum ? "DRUM" : "MELODIC"): VALUE in \(L.valueRows) row\(L.valueRows == 1 ? "" : "s"), a segment \(String(format: "%.1f", segs[0].width)) wide")
            }
        }
        print("CC VALUE: the tightest segment of the wider windows leaves \(String(format: "%.1f", tightest)) pt round its word")
    }
    /// Amendment 1 §1.5 and test 3.1: the controls at every layout, and the whole page inside its box with nothing past an edge.
    func testTheControlsAndTheWholePageAtEveryLayout() {
        for (name, body) in Self.layouts {
            for drum in [false, true] {
                let L = euclideousCCPageLayout(box: body, drum: drum), box = CGRect(origin: .zero, size: body), page = CGRect(x: L.pad, y: 0, width: body.width - 2 * L.pad, height: body.height)
                let bar = euclideousCCSliderBarW(colW: L.colW)
                XCTAssertTrue(L.fits, "\(name): the page doesn't fit (\(L.floors))")
                // a slider's bar is never under 40: where it would be, its name and value are on a line above it and the bar has the whole column
                XCTAssertEqual(L.stacked, bar < 40 - 0.01, name); XCTAssertGreaterThanOrEqual(L.stacked ? L.colW : bar, 40, "\(name): a slider's bar is \(L.stacked ? L.colW : bar) wide")
                XCTAssertEqual(L.gridRowH, L.stacked ? 40 : 26, name)
                if L.stacked {      // its line holds the longest name beside a three-digit value, and TO's and CURVE's words fit their segments across the column
                    XCTAssertLessThanOrEqual(width("PASSES", 10, tracking: 0.6) + 2 + width("127", 12), L.colW, name)
                    for w in ["REST", "NEXT", "LIN", "EXP"] { XCTAssertLessThanOrEqual(width(w, 10, tracking: 0.6) + 2, (L.colW - 3) / 2, "\(name): \(w)") }
                } else {
                    for w in ["REST", "NEXT", "LIN", "EXP"] { XCTAssertLessThanOrEqual(width(w, 10, tracking: 0.6) + 2, (L.colW - 44 - 6 - 3) / 2, "\(name): \(w) doesn't fit its segment beside its name") }
                }
                // nothing past an edge: header, trace, VALUE, four rows of two controls, and the picker
                inside(L.header, page, "\(name) header"); inside(L.trace, page, "\(name) trace"); inside(L.valueRow, page, "\(name) VALUE")
                for i in 0..<8 { inside(L.gridCell(i), CGRect(x: page.minX, y: 0, width: page.width, height: body.height - 4), "\(name) control \(i)") }
                XCTAssertEqual(L.trace.minY, L.header.maxY + 8); XCTAssertEqual(L.valueRow.minY, L.trace.maxY + 8); XCTAssertEqual(L.gridTop, L.valueRow.maxY + 6); XCTAssertEqual(L.gridCell(1).minX - L.gridCell(0).maxX, 12, accuracy: 0.001)
                XCTAssertGreaterThanOrEqual(L.trace.height, 52, name); XCTAssertLessThanOrEqual(L.trace.height, 70, name)
                let P = euclideousCCPartPicker(box: body, layout: L)
                inside(P.frame, box.insetBy(dx: 0, dy: -8), "\(name) picker"); for t in P.tiles { inside(t, P.frame, "\(name) tile") }
                if Self.narrow.contains(name) {
                    print("CC \(name) \(drum ? "DRUM" : "MELODIC"): page \(String(format: "%.0f × %.0f", page.width, body.height)): header \(L.headerLines) line\(L.headerLines == 1 ? "" : "s"), trace \(String(format: "%.0f", L.trace.height)), VALUE \(L.valueRows) row\(L.valueRows == 1 ? "" : "s"), controls \(L.stacked ? "with their names above (bar \(String(format: "%.0f", L.colW)))" : "as built (bar \(String(format: "%.0f", bar)))"), four rows end at \(String(format: "%.0f", L.gridCell(7).maxY)) of \(String(format: "%.0f", body.height))")
                } else {
                    // a wider window doesn't change: the built frames (header 30, trace 70 or 52 from 38, VALUE 26, rows 26)
                    XCTAssertEqual(L.headerLines, 1, name); XCTAssertEqual(L.valueRows, 1, name); XCTAssertFalse(L.stacked, name)
                    XCTAssertEqual(L.header, CGRect(x: 12, y: 0, width: body.width - 24, height: 30)); XCTAssertEqual(L.trace.minY, 38); XCTAssertTrue([52, 70].contains(L.trace.height), name); XCTAssertEqual(L.valueRow.height, 26)
                    XCTAssertEqual(L, euclideousCCPageLayout(box: body, drum: !drum), "\(name): the mode moves nothing")
                }
            }
        }
        // short as well as narrow: the height comes from the trace, never under 52; then the page is reported and left
        let low = euclideousCCPageLayout(box: CGSize(width: 214, height: 390)); XCTAssertTrue(low.fits); XCTAssertEqual(low.trace.height, 66, "what is left of 390: 4 under the rows, header 65, 8, 8, VALUE 55, 6, four rows of 40 and three gaps of 6")
        let lower = euclideousCCPageLayout(box: CGSize(width: 214, height: 360)); XCTAssertFalse(lower.fits); XCTAssertEqual(lower.trace.height, 52); XCTAssertEqual(lower.floors, [EuclideousCCPageLayout.gridRowsFloor])
    }
    func testThePickerAtEveryLayout() {
        for (name, body) in Self.layouts {
            let L = euclideousCCPageLayout(box: body), P = euclideousCCPartPicker(box: body, layout: L)
            print("CC \(name): picker \(String(format: "%.1f × %.1f", P.frame.width, P.frame.height)) tiles \(String(format: "%.1f × %.1f", P.tiles[0].width, P.tiles[0].height))")
            // 6.5: under the header, down to 12 above the panel's bottom edge (the body ends 8 above it), in place of the trace, VALUE and every control
            XCTAssertEqual(P.frame.minY, L.trace.minY); XCTAssertEqual(P.frame.maxY, body.height + 8 - 12, accuracy: 0.001); XCTAssertEqual(P.frame.minX, L.pad); XCTAssertEqual(P.frame.maxX, body.width - L.pad, accuracy: 0.001)
            XCTAssertGreaterThanOrEqual(P.frame.minY, L.header.maxY)
            // eight tiles in two columns 5 apart, lanes 1 to 4 downwards, the first part on the left
            XCTAssertEqual(P.tiles.count, 8)
            for lane in 0..<4 {
                let a = P.tiles[lane * 2], b = P.tiles[lane * 2 + 1]
                XCTAssertEqual(b.minX - a.maxX, 5, accuracy: 0.001); XCTAssertEqual(a.minY, b.minY); XCTAssertEqual(a.size, b.size); XCTAssertEqual(a.minX, P.frame.minX); XCTAssertEqual(b.maxX, P.frame.maxX, accuracy: 0.001)
                if lane > 0 { XCTAssertEqual(a.minY - P.tiles[(lane - 1) * 2].maxY, 5, accuracy: 0.001) }
            }
            XCTAssertEqual(P.tiles[7].maxY, P.frame.maxY, accuracy: 0.001)
            // a tile holds its chip row and its bar without the two touching, inset 8
            let t = P.tiles[0], chip = P.chip(t), cells = P.cells(t)
            XCTAssertEqual(chip.minX, 8); XCTAssertEqual(chip.minY, 8); XCTAssertEqual(cells.minX, 8); XCTAssertEqual(cells.maxX, t.width - 8, accuracy: 0.001); XCTAssertEqual(cells.maxY, t.height - 8, accuracy: 0.001); XCTAssertEqual(cells.height, 9)
            XCTAssertGreaterThanOrEqual(cells.minY - chip.maxY, 1, "\(name): the bar touches the chip row (tile \(t.height) tall)")
            // one cell for each of the lane's steps: 2 apart, 1 above 24 steps, never a sliver
            for n in [2, 8, 16, 24, 25, 32] {
                let first = P.cell(0, of: n, in: t), second = P.cell(1, of: n, in: t), last = P.cell(n - 1, of: n, in: t)
                XCTAssertEqual(first.minX, cells.minX); XCTAssertEqual(last.maxX, cells.maxX, accuracy: 0.001)
                if Self.narrow.contains(name) {      // a narrow tile: 1 apart as soon as 2 would leave the cells under 2 wide; in the narrowest window a lap of 32 steps has cells 1.4 wide (reported)
                    XCTAssertGreaterThanOrEqual(first.width, n > 24 && name == "Compact 730" ? 1.4 : 2, "\(name): \(n) steps make cells \(first.width) wide")
                    if first.width < 2 { print("CC \(name): a lap of \(n) steps has cells \(String(format: "%.1f", first.width)) wide in a picker tile") }
                    continue
                }
                XCTAssertEqual(second.minX - first.maxX, n > 24 ? 1 : 2, accuracy: 0.001)
                XCTAssertGreaterThanOrEqual(first.width, 2, "\(name): \(n) steps make cells under 2 wide")
            }
            // the part's name (12 heavy) and, in DRUM mode, a kit of eight different notes at the trailing edge (10 bold): what doesn't fit is counted
            for n in ["RIFF", "STACK", "DRUM", "KIT"] {
                let nf = P.notes(t, name: n), room = nf.frame.width
                let text = euclideousCCTileNotes([36, 38, 42, 46, 49, 51, 100, 127], width: room, glyphW: 10 * 0.62)
                XCTAssertLessThanOrEqual(width(text, 10, weight: .bold), room + 0.5, "\(name) \(n): the note numbers run past their room"); XCTAssertFalse(text.isEmpty)
                XCTAssertGreaterThanOrEqual(room, width("127", 10, weight: .bold), "\(name): no room for even one note number for \(n)")
                inside(nf.frame, CGRect(origin: .zero, size: t.size), "\(name) \(n) notes")
                if nf.below {      // amendment 1: no room beside the name, so on a line of their own between the chip row and the bar
                    XCTAssertTrue(Self.narrow.contains(name), "\(name): a wider window doesn't change"); XCTAssertGreaterThanOrEqual(nf.frame.minY, chip.maxY); XCTAssertLessThanOrEqual(nf.frame.maxY, cells.minY)
                } else { XCTAssertEqual(nf.frame.minX, P.nameX(t) + CGFloat(n.count) * 12 * 0.62 + 6, accuracy: 0.001); XCTAssertEqual(nf.frame.maxX, t.width - 8, accuracy: 0.001); XCTAssertGreaterThanOrEqual(nf.frame.minX, P.nameX(t) + width(n, 12)) }
                XCTAssertLessThanOrEqual(P.nameX(t) + width(n, 12), t.width - 8, "\(name): \(n) runs past its tile")
            }
        }
    }
    func testNoteNumbersThatDoNotFitAreCounted() {
        let g: CGFloat = 6.2
        XCTAssertEqual(euclideousCCTileNotes([36], width: 100, glyphW: g), "36")
        XCTAssertEqual(euclideousCCTileNotes([38, 40, 42], width: 100, glyphW: g), "38 40 42")
        XCTAssertEqual(euclideousCCTileNotes([38, 40, 38, 42, 40], width: 100, glyphW: g), "38 40 42", "each number once")
        XCTAssertEqual(euclideousCCTileNotes([36, 38, 42, 46, 49, 51, 100, 127], width: 8 * g, glyphW: g), "36 38 +6"); XCTAssertEqual(euclideousCCTileNotes([36, 38, 42, 46, 49, 51, 100, 127], width: 14 * g, glyphW: g), "36 38 42 46 +4")
        XCTAssertEqual(euclideousCCTileNotes([36, 38, 42], width: 2 * g, glyphW: g), "+3"); XCTAssertEqual(euclideousCCTileNotes([], width: 50, glyphW: g), "")
        XCTAssertEqual(euclideousCCKitNotes(pool: [38, 40, 42, 44, 46, 48, 50, 52], lit: [false, true, false, true, true, false, false, false]), [40, 44, 46], "the kit's lit ones from the lowest rank up")
        // 6.4: a kit trace's numbers — one that would touch the one before it isn't drawn
        XCTAssertEqual(euclideousCCTraceNumbersShown(xs: [10, 20, 30, 60, 66, 90], widths: [12, 12, 12, 12, 12, 12]), [true, false, true, true, false, true])
        XCTAssertEqual(euclideousCCTraceNumbersShown(xs: [10, 23.5], widths: [12, 12]), [true, true])
    }
    func testTheTraceKeepsItsBuiltFramesAndGainsItsLevelLines() {
        for (name, body) in Self.layouts {
            let L = euclideousCCPageLayout(box: body)
            XCTAssertEqual(L.header.height, L.headerLines == 2 ? 65 : 30, name); XCTAssertTrue(L.trace.height >= 52 && L.trace.height <= 70, name); XCTAssertEqual(L.valueRow.height, L.valueRows == 2 ? 55 : 26, name)
            if !L.fits { print("CC \(name): four control rows don't fit even with the 52 trace (as built: `ccGridRows`)") }
        }
        let cfg = EmitterCCCfg(EmitterCC(on: true, high: 118, low: 12))
        let vel = emitterCCLevelLines(cfg: cfg, kind: .vel, span: .full), riff = emitterCCLevelLines(cfg: cfg, kind: .riff, span: .full)
        XCTAssertEqual(vel.values, [12, 47, 83, 118]); XCTAssertEqual(vel.rgb, 0x373B44); XCTAssertEqual(emitterCCLevelLines(cfg: cfg, kind: .gate, span: .full).values, [12, 47, 83, 118])
        XCTAssertEqual(riff.values.count, 8); XCTAssertEqual(riff.values.first, 12); XCTAssertEqual(riff.values.last, 118); XCTAssertEqual(riff.rgb, 0x2A2D34)
        for k in [EuclideousCCValueKind.hits, .ping, .climb] { XCTAssertTrue(emitterCCLevelLines(cfg: cfg, kind: k, span: .full).values.isEmpty) }
    }

    // MARK: amendment 1 §1.2 — a trace is worked out again when its bar or its settings change, and only then

    // MARK: CC GRAPH ON THE GRID (Paul 2026-12-29) — on the page on its side the graph's bar spans the grid's eight columns

    func testTheGraphsBarSpansTheGridsEightColumnsOnThePageOnItsSide() {
        let sp8 = EuclideousMixMetrics.sp8
        var onSide = 0
        for (n, w, h) in [("mini", 1133.0, 744.0), ("10.2-inch", 1080, 810), ("Air 11", 1180, 820), ("Pro 11", 1194, 834), ("Pro 11 M4", 1210, 834), ("Air 13", 1366, 1024), ("Pro 13", 1376, 1032)] {
            for (o, s) in [("landscape", CGSize(width: w, height: h)), ("portrait", CGSize(width: h, height: w))] {
                let page = euclideousPageLayout(size: euclideousScaleToFit(s).renderSize), name = "\(n) \(o)"
                let body = euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height)
                for drum in [false, true] {
                    let built = euclideousCCPageLayout(box: body, drum: drum)
                    XCTAssertEqual(built, euclideousCCPageLayout(box: body, drum: drum, columns: nil), "\(name): without the grid's columns the page is as built")
                    guard page.isLandscape else { continue }                                              // on end the two panels stand side by side: the page is given no columns there
                    // the grid panel is right above the lower panel, at its width
                    XCTAssertEqual(page.riff.minX, page.seq.minX, accuracy: 0.001, name); XCTAssertEqual(page.riff.width, page.seq.width, accuracy: 0.001, name); XCTAssertLessThanOrEqual(page.riff.maxY, page.seq.minY + 0.001, name)
                    let cols = euclideousCCGridColumns(panel: page.seq.size), L = euclideousCCPageLayout(box: body, drum: drum, columns: cols)
                    let G = euclideousVelGatePanelLayout(box: page.riff.size, phone: false), R = euclideousRiffPanelLayout(box: page.riff.size, phone: false)
                    // the bar: the tile less its inset, in the page's own space
                    let barX = page.seq.minX + sp8 + L.trace.minX + M.traceInset, barW = L.trace.width - 2 * M.traceInset
                    for half in EuclideousVelGateHalf.allCases {
                        XCTAssertEqual(barX, page.riff.minX + G.cellFrame(half, column: 0, row: 1).minX, accuracy: 0.001, "\(name): the bar begins at column 1's leading edge")
                        XCTAssertEqual(barX + barW, page.riff.minX + G.cellFrame(half, column: 7, row: 1).maxX, accuracy: 0.001, "\(name): and ends at column 8's trailing edge")
                    }
                    XCTAssertEqual(barX, page.riff.minX + R.columnLeft(0), accuracy: 0.001, "\(name): the riff grid's columns are the same ones")
                    // a lane of eight steps to the bar: step k's hit is at its column's leading edge or in the gap before it, never under the column before
                    for k in 0..<8 {
                        let x = barX + barW * CGFloat(k) / 8, col = page.riff.minX + R.columnLeft(k)
                        XCTAssertLessThanOrEqual(x, col + 0.001, "\(name): step \(k + 1) is past its column's leading edge")
                        XCTAssertGreaterThanOrEqual(x, col - R.colGap - 0.001, "\(name): step \(k + 1) is under the column before")
                    }
                    // only the graph's tile moved, and it is inside the panel
                    var same = L; same.trace = built.trace; XCTAssertEqual(same, built, "\(name): nothing but the graph's tile moves")
                    XCTAssertEqual(L.trace.minY, built.trace.minY); XCTAssertEqual(L.trace.height, built.trace.height)
                    let tile = L.trace.offsetBy(dx: sp8, dy: 0)
                    XCTAssertGreaterThanOrEqual(tile.minX, sp8, name); XCTAssertLessThanOrEqual(tile.maxX, page.seq.width - 2 + 0.001, "\(name): the tile reaches the panel's edge")
                    XCTAssertGreaterThanOrEqual(L.trace.width, 0.85 * built.trace.width, "\(name): the graph lost more than a seventh of its width")
                    if !drum { onSide += 1; print("CC GRAPH \(name): panel \(String(format: "%.1f", page.seq.width)) built tile \(String(format: "%.1f…%.1f", built.trace.minX, built.trace.maxX)) now \(String(format: "%.1f…%.1f", L.trace.minX, L.trace.maxX)) of body \(String(format: "%.1f", body.width)), \(String(format: "%.1f", page.seq.width - tile.maxX)) from the panel's edge") }
                }
            }
        }
        XCTAssertEqual(onSide, 7)
        XCTAssertEqual(M.traceInset, 6)
        // a grid too far left for the tile, or none to speak of: as built
        let b = CGSize(width: 364, height: 300)
        XCTAssertEqual(euclideousCCPageLayout(box: b, columns: EuclideousCCGridColumns(x: 3, width: 300)), euclideousCCPageLayout(box: b)); XCTAssertEqual(euclideousCCPageLayout(box: b, columns: EuclideousCCGridColumns(x: 40, width: 4)), euclideousCCPageLayout(box: b))
    }

    func testATraceIsWorkedOutAgainOnlyWhenItsBarOrWhatItReadsChanges() {
        let d = OutGridAsSavedTests.doc(drum: false), cache = EuclideousCCTraceCache()
        var v = CCPartsModelTests.lane(d, 1), cc = EmitterCC(on: true, valueMode: .pingPong, driverLane: 2)
        func ask(_ k: Int = 3, bar: Int = 0, gen: Int = 7) -> EmitterCCTrace {
            cache.trace(slot: k, key: EuclideousCCTraceCache.Key(generation: gen, cc: cc, bar: bar, barBeats: 4, lane: v, span: .full)) { euclideousCCSlotTrace(cc, lane: v, bar: bar, barBeats: 4, riffSpan: .full).trace }
        }
        let first = ask(); XCTAssertEqual(cache.builds, 1); XCTAssertFalse(first.points.isEmpty)
        for _ in 0..<50 { XCTAssertEqual(ask(), first) }
        XCTAssertEqual(cache.builds, 1, "the same bar and settings: not worked out again, however often the page asks")
        _ = ask(bar: 1); XCTAssertEqual(cache.builds, 2, "the next bar"); _ = ask(bar: 1); XCTAssertEqual(cache.builds, 2)
        cc.high = 90; XCTAssertEqual(ask(bar: 1).dots.map { Int($0.y) }.max(), 90); XCTAssertEqual(cache.builds, 3, "a setting of the slot")
        v.line.pulses += 1; _ = ask(bar: 1); XCTAssertEqual(cache.builds, 4, "the lane")
        v.velocityGrid[0] = v.velocityGrid[0] == 1 ? 2 : 1; _ = ask(bar: 1); XCTAssertEqual(cache.builds, 5, "a grid"); v.ranks[0] = v.ranks[0] == 3 ? 4 : 3; _ = ask(bar: 1); XCTAssertEqual(cache.builds, 6, "the riff")
        _ = ask(bar: 1, gen: 8); XCTAssertEqual(cache.builds, 7, "the lane's walk config (its stamp)"); _ = ask(bar: 1, gen: 8); XCTAssertEqual(cache.builds, 7)
        _ = ask(4, bar: 1, gen: 8); XCTAssertEqual(cache.builds, 8, "another slot has its own place"); _ = ask(bar: 1, gen: 8); XCTAssertEqual(cache.builds, 8)
    }

    // MARK: test 16 — the picker's pick (the gestures are the UI test's)

    func testAPickStoresTheLaneAndThePartTogetherAndAutoIsTheFirstPart() {
        var cc = EmitterCC(on: true, ccNumber: 91, valueMode: .pingPong)
        XCTAssertNil(cc.driverLane); XCTAssertEqual(cc.partResolved, .first); XCTAssertFalse(cc.isNewOrder)
        // auto: the tile in use is the lane the routing gives, on the first part
        XCTAssertEqual(euclideousCCDriver(emitter: 1, slot: 2, driverLane: cc.driverLane, laneRoutes: SIMD4<UInt8>(1, 2, 4, 8)), 2); XCTAssertEqual(euclideousCCDriver(emitter: 1, slot: 2, driverLane: nil, laneRoutes: SIMD4<UInt8>(3, 2, 4, 8)), 3)
        cc.setFrom(lane: 2, second: true)
        XCTAssertEqual(cc.driverLane, 3); XCTAssertEqual(cc.part, .second); XCTAssertEqual(cc.partResolved, .second); XCTAssertTrue(cc.isNewOrder); XCTAssertEqual(cc.valueMode, .pingPong, "a pick changes nothing else")
        cc.setFrom(lane: 0, second: false)
        XCTAssertEqual(cc.driverLane, 1); XCTAssertEqual(cc.part, .first, "the first part is stored too: the lane and the part together")
        XCTAssertEqual(cc, EmitterCC(on: true, ccNumber: 91, valueMode: .pingPong, driverLane: 1, part: .first))
    }
    func testAValueTapSetsOrClearsTheWalkValue() {
        var cc = EmitterCC(on: true, valueMode: .riff, driverLane: 2)
        cc.setValue(.vel); XCTAssertEqual(cc.walkValue, .vel); XCTAssertEqual(cc.valueMode, .hits, "§1.2: VEL sets the mode to HITS")
        cc.setValue(.gate); XCTAssertEqual(cc.walkValue, .gate); XCTAssertEqual(cc.valueMode, .hits)
        for (c, m) in [(EmitterCCValueChoice.hits, EmitterCCValueMode.hits), (.riff, .riff), (.ping, .pingPong), (.climb, .climb)] {
            cc.setValue(.gate); cc.setValue(c); XCTAssertNil(cc.walkValue, "any other value clears it"); XCTAssertEqual(cc.valueMode, m)
        }
        XCTAssertNil(cc.part, "a VALUE tap stores no part")
        // what is lit
        for c in EmitterCCValueChoice.allCases { var x = EmitterCC(driverLane: 1); x.setValue(c); XCTAssertEqual(x.valueChoice(drum: false), c) }
        XCTAssertNil(EmitterCC(valueMode: .riff, driverLane: 1).valueChoice(drum: true), "§6.3: a slot still on RIFF in DRUM mode lights none")
        XCTAssertNil(EmitterCC(valueMode: .riff, driverLane: 1, part: .first).valueChoice(drum: true))
        XCTAssertEqual(EmitterCC(valueMode: .riff, driverLane: 1, part: .second).valueChoice(drum: true), .hits, "§3.7: a STACK slot in a DRUM session shows as HITS")
        XCTAssertEqual(EmitterCC(valueMode: .riff, driverLane: 1, part: .second).valueChoice(drum: false), .riff)
        // TO shows for VEL and GATE as it does for RIFF, and not for HITS
        XCTAssertTrue(euclideousCCVisibleControls(kind: .vel, hold: 25, ramp: 50).contains(.to)); XCTAssertTrue(euclideousCCVisibleControls(kind: .gate, hold: 25, ramp: 50).contains(.to))
        XCTAssertFalse(euclideousCCVisibleControls(kind: .hits, hold: 25, ramp: 50).contains(.to)); XCTAssertEqual(euclideousCCVisibleControls(kind: .riff, hold: 25, ramp: 50), euclideousCCVisibleControls(mode: .riff, hold: 25, ramp: 50))
        for m in EmitterCCValueMode.allCases { for h in [0, 25, 100] { XCTAssertEqual(euclideousCCVisibleControls(mode: m, hold: h, ramp: 50), euclideousCCVisibleControls(kind: euclideousCCValueKind(mode: m, walk: nil, second: false, drum: false), hold: h, ramp: 50)) } }
    }

    // MARK: test 17 — MELODIC to DRUM and back

    func testSwitchingTheModeKeepsEverySlotsLanePartAndValue() throws {
        var d = OutGridAsSavedTests.doc(drum: false)
        var set = EmitterCCSet(); var k = 0
        for c in EmitterCCValueChoice.allCases { for second in [false, true] { var cc = EmitterCC(on: true, ccNumber: 20 + k, high: 100, low: 10); cc.setFrom(lane: k % 4, second: second); cc.setValue(c); set[k] = cc; k += 1 } }
        set[12] = EmitterCC(on: true, ccNumber: 60, valueMode: .riff); set[13] = EmitterCC(on: true, ccNumber: 61, valueMode: .hits, walkValue: .gate)     // auto FROM
        d.euclideousEmitterCCs = set
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        let saved = try enc.encode(set)
        d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true)
        XCTAssertTrue(euclideousSessionIsDrum(d.euclideousLinesResolved)); XCTAssertEqual(d.euclideousEmitterCCsResolved, set, "to DRUM: nothing of a slot is touched")
        // in DRUM the same slots read DRUM | KIT, a STACK value plays and shows as HITS, a RIFF value on the first part lights none
        let stack = set[3]; XCTAssertEqual(stack.valueMode, .riff); XCTAssertEqual(stack.part, .second)
        XCTAssertEqual(euclideousCCPartName(second: stack.partResolved == .second, drum: true), "KIT"); XCTAssertEqual(stack.valueChoice(drum: true), .hits); XCTAssertNil(set[2].valueChoice(drum: true))
        XCTAssertEqual(set[5].valueChoice(drum: true), .vel); XCTAssertEqual(set[7].valueChoice(drum: true), .gate); XCTAssertEqual(set[9].valueChoice(drum: true), .ping); XCTAssertEqual(set[11].valueChoice(drum: true), .climb)
        d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: false)
        XCTAssertEqual(d.euclideousEmitterCCsResolved, set); XCTAssertEqual(try enc.encode(d.euclideousEmitterCCsResolved), saved, "and back: the stored form is the same bytes")
        XCTAssertEqual(set[3].valueChoice(drum: false), .riff, "switching back restores STACK as the value"); XCTAssertEqual(euclideousCCValueLabel(.riff, second: true), "STACK")
        // …through a save in DRUM mode too
        var drum = d; drum.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true)
        let reopened = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(drum))))
        XCTAssertEqual(reopened.euclideousEmitterCCsResolved, set)
    }

    // MARK: test 18 — the rows

    func testTheRowsShowTheWordAndAllSixteenTracesShareOneHeight() {
        XCTAssertEqual(euclideousCCRowWord(EmitterCC(driverLane: 2, part: .second), drum: false), "STACK"); XCTAssertEqual(euclideousCCRowWord(EmitterCC(driverLane: 2, part: .second), drum: true), "KIT")
        XCTAssertNil(euclideousCCRowWord(EmitterCC(driverLane: 2, part: .first), drum: false), "RIFF and DRUM add nothing"); XCTAssertNil(euclideousCCRowWord(EmitterCC(driverLane: 2), drum: true)); XCTAssertNil(euclideousCCRowWord(EmitterCC(part: .second), drum: true), "auto FROM is the first part")
        XCTAssertEqual(EuclideousCCRowsMetrics.wordFont, 9)
        for (name, body) in Self.layouts {
            for word in [false, true] {
                var heights = Set<String>(), tops = Set<String>()
                for o in 0..<4 {
                    let row = euclideousCCRowRect(o, panel: body), R = euclideousCCRowLayout(rowWidth: row.width, rowHeight: row.height)
                    for c in R.cells {
                        let s = euclideousCCCellSplit(cellSize: c.size, word: word), built = euclideousCCCellSplit(cellSize: c.size)
                        heights.insert(String(format: "%.3f", s.trace.height)); tops.insert(String(format: "%.3f", s.trace.minY))
                        XCTAssertEqual(s.number, built.number, "\(name): the number keeps its built frame"); XCTAssertEqual(s.trace.maxY, built.trace.maxY, accuracy: 0.001)
                        if word {
                            XCTAssertEqual(s.trace.minY - built.trace.minY, s.word.height, accuracy: 0.001, "the trace is lowered by the word's line"); XCTAssertGreaterThanOrEqual(s.word.minY, built.number.maxY - 0.001, "under the number")
                            XCTAssertGreaterThanOrEqual(s.word.height, 9, "\(name): the word's line is under 9 (row \(row.height) tall)"); XCTAssertGreaterThanOrEqual(s.trace.height, 8, name)
                            XCTAssertLessThanOrEqual(width("STACK", 9, weight: .bold), c.width - 4, "\(name): STACK doesn't fit the cell")
                        } else { XCTAssertEqual(s.trace, built.trace, "\(name): with no word anywhere, the cell is as built"); XCTAssertEqual(s.word, .zero) }
                    }
                }
                XCTAssertEqual(heights.count, 1, "\(name): the sixteen traces don't share one height"); XCTAssertEqual(tops.count, 1, name)
            }
        }
    }

    // MARK: §7 — VoiceOver's words

    func testTheSpokenWords() {
        XCTAssertEqual(euclideousCCFromAX(lane: 3, second: true, drum: true), "From lane 3 kit"); XCTAssertEqual(euclideousCCFromAX(lane: 1, second: false, drum: false), "From lane 1 riff")
        XCTAssertEqual(euclideousCCTileAX(lane: 3, second: true, drum: true), "Lane 3 kit"); XCTAssertEqual(euclideousCCTileAX(lane: 2, second: true, drum: false), "Lane 2 stack"); XCTAssertEqual(euclideousCCTileAX(lane: 4, second: false, drum: true), "Lane 4 drum")
        XCTAssertEqual(euclideousCCValueAX(.vel, second: false), "Velocity"); XCTAssertEqual(euclideousCCValueAX(.gate, second: true), "Gate"); XCTAssertEqual(euclideousCCValueAX(.riff, second: true), "Stack")
        XCTAssertEqual(euclideousCCValueAX(.riff, second: false), "RIFF"); XCTAssertEqual(euclideousCCValueAX(.hits, second: false), "HITS"); XCTAssertEqual(euclideousCCValueAX(.climb, second: true), "CLIMB")
        XCTAssertEqual(euclideousCCBandAX(output: 0, cc: 91, driverLane: 4, word: "KIT", on: true), "Output A, CC 91, lane 4 kit, on")
        XCTAssertEqual(euclideousCCBandAX(output: 2, cc: 7, driverLane: 1, word: "STACK", on: false), "Output C, CC 7, lane 1 stack, off")
        XCTAssertEqual(euclideousCCBandAX(output: 0, cc: 74, driverLane: 1, word: nil, on: true), euclideousCCBandAX(output: 0, cc: 74, driverLane: 1, on: true), "as built for RIFF and DRUM")
    }

    // MARK: §6.7 — the light values (the app's one mapping; printed for the report)

    func testTheNewColoursGoThroughTheThemeAndNothingIsUnderNinePoints() {
        for (n, hex) in [("name", M.nameRGB), ("notes / the rows' word", M.notesRGB), ("the word, slot off", M.wordOffRGB), ("tile", M.tileRGB), ("cell", M.cellRGB), ("playing step on a hit", M.playRGB), ("playing step", M.playRestRGB),
                         ("level lines", M.levelLineRGB)] {
            print("CC light value: \(n) #\(String(hex, radix: 16, uppercase: true)) → #\(String(format: "%06X", fourfoldLightHex(hex)))")
        }
        // amendment 1 §2.2: the eight rank lines are darker than the trace's tile and fainter than the four level lines, in light as in dark (about 40 % of the way from the tile to the level lines)
        print("CC light value: rank lines #\(String(M.rankLineRGB, radix: 16, uppercase: true)) → #\(String(format: "%06X", M.lineLight(M.rankLineRGB))) (its own; the app's mapping gives #\(String(format: "%06X", fourfoldLightHex(M.rankLineRGB))))")
        func lum(_ hex: UInt32) -> Double { (Double((hex >> 16) & 0xFF) * 0.2126 + Double((hex >> 8) & 0xFF) * 0.7152 + Double(hex & 0xFF) * 0.0722) / 255 }
        func share(_ tile: UInt32, _ line: UInt32, _ level: UInt32) -> Double { (lum(line) - lum(tile)) / (lum(level) - lum(tile)) }
        let tileD = M.tileRGB, tileL = fourfoldLightHex(M.tileRGB), levelL = M.lineLight(M.levelLineRGB), rankL = M.lineLight(M.rankLineRGB)
        XCTAssertEqual(tileL, 0xD5D8DF); XCTAssertEqual(levelL, fourfoldLightHex(M.levelLineRGB), "the level lines keep the app's mapping"); XCTAssertEqual(rankL, 0xCACED6)
        XCTAssertLessThan(lum(rankL), lum(tileL), "light: darker than the tile"); XCTAssertGreaterThan(lum(rankL), lum(levelL), "light: fainter than the level lines")
        XCTAssertGreaterThan(lum(M.rankLineRGB), lum(tileD)); XCTAssertLessThan(lum(M.rankLineRGB), lum(M.levelLineRGB), "dark, as built: between the tile and the level lines")
        XCTAssertEqual(share(tileL, rankL, levelL), share(tileD, M.rankLineRGB, M.levelLineRGB), accuracy: 0.06, "the same share of the way in both")
        print("CC rank lines: \(String(format: "%.0f", share(tileD, M.rankLineRGB, M.levelLineRGB) * 100)) % of the way from the tile to the level lines in dark, \(String(format: "%.0f", share(tileL, rankL, levelL) * 100)) % in light")
        for f in [M.labelFont, M.fromNameFont, M.tileNameFont, M.tileNotesFont, M.kitNoteFont, EuclideousCCRowsMetrics.wordFont] { XCTAssertGreaterThanOrEqual(f, 9) }
        XCTAssertEqual(M.fromNameFont, 11.5); XCTAssertEqual(M.tileNameFont, 12); XCTAssertEqual(M.tileNotesFont, 10); XCTAssertEqual(M.kitNoteFont, 9)
        XCTAssertEqual([M.nameRGB, M.notesRGB, M.wordOffRGB, M.tileRGB, M.cellRGB, M.playRGB, M.playRestRGB, M.levelLineRGB, M.rankLineRGB], [0xF2F4F7, 0xB4BAC4, 0x8A909A, 0x20232A, 0x2C2F36, 0xF2F4F7, 0x4A4E57, 0x373B44, 0x2A2D34])
    }
}
