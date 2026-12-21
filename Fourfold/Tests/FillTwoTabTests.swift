//  FillTwoTabTests.swift — FILL TWO (ferry, Paul 2026-12-19) §3–§5, the pure layer: the roll row's frames and hit areas (test 9, 10), the looks (11), the
//  prediction each cell draws (12) and the VoiceOver strings. The views themselves have no unit-test reach — the taps are proven in FourfoldFillTwoUITests.

import XCTest

final class FillTwoTabTests: XCTestCase {
    private let references: [(String, CGFloat, CGFloat)] = [("FILL TAB V2's 360 × 231", 360, 231), ("landscape reference", 360.67, 233), ("portrait reference", 367, 233.67)]
    private var areas: [(String, CGFloat, CGFloat)] { DrumKitTabCardTests.cardAreas() }

    // test 9 — the frames (§3.1, §3.2) at the references
    func testTheRollRowsFramesAtTheReferences() {
        for (name, w, h) in references {
            for loop in [4, 8, 16] {
                for drum in [false, true] {
                    let L = euclideousFillTabV2Layout(box: CGSize(width: w, height: h), loop: loop, drum: drum)
                    XCTAssertFalse(L.shrunkRoll, name)
                    // AMENDMENT 1 test 1: the tabs 52 × 29 at rows 1 and 2; FILL 43 × 33.5 at y 0 and LOOP 43 × 33.5 at y 36; the cells strip where FILL TWO put it
                    XCTAssertEqual(L.labels, [CGRect(x: 0, y: 0, width: 52, height: 29), CGRect(x: 0, y: 40.5, width: 52, height: 29)], name)
                    XCTAssertEqual(L.fillTile, CGRect(x: w - 43, y: 0, width: 43, height: 33.5), name)
                    XCTAssertEqual(L.loopTile, CGRect(x: w - 43, y: 36, width: 43, height: 33.5), name)
                    XCTAssertEqual(L.cellsStrip.minX, 55, name); XCTAssertEqual(L.cellsStrip.width, w - 101, accuracy: 1e-9, name)
                    // AMENDMENT 1 test 3 (§2.5): each row's frame runs from its tab's centre (26) to 1.5 past the strip, 1.5 above the row to 1.5 below (32 tall)
                    XCTAssertEqual(L.rowFrames.count, 2, name)
                    for (f, y) in [(0, CGFloat(0)), (1, CGFloat(40.5))] {
                        XCTAssertEqual(L.rowFrames[f].minX, 26, name); XCTAssertEqual(L.rowFrames[f].maxX, L.cellsStrip.maxX + 1.5, accuracy: 1e-9, name)
                        XCTAssertEqual(L.rowFrames[f].minY, y - 1.5, accuracy: 1e-9, name); XCTAssertEqual(L.rowFrames[f].height, 32, accuracy: 1e-9, name)
                        XCTAssertEqual(L.rowFrames[f].minX, L.labels[f].midX, "the frame starts at the tab's horizontal centre, so it reads as joined to it")
                        XCTAssertLessThan(L.rowFrames[f].maxX, L.fillTile.minX, "\(name): the frame stops short of the right column")
                        // Paul 2026-12-21: the OUTLINE (drawn over the row) is the frame from one corner radius inside the tab's trailing edge — clear of the digit and the mark
                        XCTAssertEqual(L.rowOutlines.count, 2, name)
                        XCTAssertEqual(L.rowOutlines[f].minX, 46, name); XCTAssertEqual(L.rowOutlines[f].minX, L.labels[f].maxX - EuclideousFillV2Metrics.rowFrameRadius, name)
                        XCTAssertEqual(L.rowOutlines[f].maxX, L.rowFrames[f].maxX, accuracy: 1e-9, name); XCTAssertEqual(L.rowOutlines[f].minY, L.rowFrames[f].minY, accuracy: 1e-9, name)
                        XCTAssertEqual(L.rowOutlines[f].height, 32, accuracy: 1e-9, name)
                        XCTAssertGreaterThan(L.rowOutlines[f].minX, L.labels[f].midX + EuclideousFillTwoTabMetrics.markW / 2, "\(name): the outline does not cross the tab's digit or mark")
                    }
                    XCTAssertEqual(L.cells.count, loop); XCTAssertEqual(L.cells2.count, loop); XCTAssertEqual(L.chips.count, loop)
                    let cw = (w - 55 - 3 - 43 - 2 * CGFloat(loop - 1)) / CGFloat(loop)
                    for i in 0..<loop {
                        let x = 55 + CGFloat(i) * (cw + 2)
                        XCTAssertEqual(L.cells[i].minX, x, accuracy: 1e-9); XCTAssertEqual(L.cells[i].width, cw, accuracy: 1e-9)
                        XCTAssertEqual(L.cells[i].minY, 0); XCTAssertEqual(L.cells[i].maxY, 29, accuracy: 1e-9, "\(name): row 1 is y 0–29")
                        XCTAssertEqual(L.chips[i].minY, 30, accuracy: 1e-9); XCTAssertEqual(L.chips[i].maxY, 39.5, accuracy: 1e-9, "\(name): the strip is y 30–39.5")
                        XCTAssertEqual(L.cells2[i].minY, 40.5, accuracy: 1e-9); XCTAssertEqual(L.cells2[i].maxY, 69.5, accuracy: 1e-9, "\(name): row 2 is y 40.5–69.5")
                        XCTAssertEqual(L.chips[i].minX, L.cells[i].minX, accuracy: 1e-9); XCTAssertEqual(L.chips[i].width, cw, accuracy: 1e-9, "the chips sit on the cells' columns")
                        XCTAssertEqual(L.cells2[i].minX, L.cells[i].minX, accuracy: 1e-9); XCTAssertEqual(L.cells2[i].width, cw, accuracy: 1e-9)
                    }
                    XCTAssertEqual(L.cells[loop - 1].maxX, w - 43 - 3, accuracy: 1e-9, "\(name): sp3 before LOOP")
                }
            }
        }
        let L = euclideousFillTabV2Layout(box: CGSize(width: 360, height: 231), loop: 8)
        XCTAssertEqual(L.cells[0].width, 30.625, accuracy: 1e-9); XCTAssertEqual(euclideousFillTabV2Layout(box: CGSize(width: 360, height: 231), loop: 16).cells[0].width, 14.3125, accuracy: 1e-9)
    }
    // test 9 — every frame inside the card at every device layout, nothing shrunk, nothing overlapping
    func testEveryFrameSitsInsideTheCardAtEveryDeviceLayout() {
        XCTAssertGreaterThanOrEqual(areas.count, 10)
        for (name, w, h) in areas {
            for loop in [4, 8, 16] {
                let L = euclideousFillTabV2Layout(box: CGSize(width: w, height: h), loop: loop)
                let box = CGRect(x: 0, y: 0, width: w, height: h)
                XCTAssertFalse(L.shrunkRows, "\(name): nothing shrinks"); XCTAssertFalse(L.shrunkRoll, name); XCTAssertEqual(L.cellH, 29, accuracy: 1e-9, name)
                for f in [L.fillTile, L.loopTile] + L.labels + L.cells + L.cells2 + L.chips + L.cellHits + L.cellHits2 {
                    XCTAssertTrue(box.insetBy(dx: -1e-6, dy: -1e-6).contains(f), "\(name) loop \(loop): \(f) inside the content area")
                }
                // AMENDMENT 1 §2.5: a row frame overhangs its row by 1.5 — row 1's reaches 1.5 above the content area, into the 8 pt gap under the lane header
                // (the card's own inset is 10), so it is inside the CARD; nowhere does it leave the content area by more than that 1.5.
                XCTAssertGreaterThanOrEqual(EuclideousLaneCardMetrics.inset, 1.5)
                for f in L.rowFrames { XCTAssertTrue(box.insetBy(dx: 0, dy: -1.5 - 1e-6).contains(f), "\(name) loop \(loop): row frame \(f) inside the card") }
                XCTAssertEqual(L.fillTile.size, CGSize(width: 43, height: 33.5), name); XCTAssertEqual(L.loopTile.size, CGSize(width: 43, height: 33.5), name)
                XCTAssertEqual(L.loopTile.minY - L.fillTile.maxY, 2.5, accuracy: 1e-9, name)
                XCTAssertEqual(L.labels[0].minX, 0); XCTAssertLessThanOrEqual(L.labels[0].maxX, L.cells[0].minX); XCTAssertLessThanOrEqual(L.cells[loop - 1].maxX, L.loopTile.minX)
                XCTAssertEqual(L.cells[0].minX - L.labels[0].maxX, 3, accuracy: 1e-9, "\(name): sp3 after the tabs"); XCTAssertEqual(L.fillTile.minX - L.cells[loop - 1].maxX, 3, accuracy: 1e-9, "\(name): sp3 before the right column")
                XCTAssertGreaterThanOrEqual(L.cells[0].width, 14, "\(name) loop \(loop): a cell is at least 14 wide")
                XCTAssertLessThanOrEqual(L.cells2[0].maxY, L.speed.minY, "\(name): the roll row ends above the control rows")
                print(String(format: "FILLTWO-FRAMES | %@ | %.2f × %.2f | loop %d | tabs 52 × %.1f at y 0 and %.1f | strip x 55 w %.2f | cell %.2f × %.1f | numbers y %.1f–%.1f | row 2 y %.1f–%.1f | row frame x 26–%.2f, 32 tall | FILL x %.2f y 0 43 × %.1f | LOOP y %.1f 43 × %.1f |",
                             name, w, h, loop, L.labels[0].height, L.labels[1].minY, L.cellsStrip.width, L.cells[0].width, L.cells[0].height, L.chips[0].minY, L.chips[0].maxY, L.cells2[0].minY, L.cells2[0].maxY,
                             L.rowFrames[0].maxX, L.fillTile.minX, L.fillTile.height, L.loopTile.minY, L.loopTile.height))
            }
        }
    }
    // test 9 — §3.11: a short content area shrinks the control rows first, then the roll row to 52; the two rows shrink equally and the strip keeps 9.5
    func testAShortAreaShrinksTheTwoRowsEquallyAndTheStripKeepsItsHeight() {
        for h in [CGFloat(215), 196, 190, 160] {
            let L = euclideousFillTabV2Layout(box: CGSize(width: 360, height: h), loop: 8)
            XCTAssertEqual(L.cells[0].height, L.cells2[0].height, accuracy: 1e-9, "h \(h)"); XCTAssertEqual(L.chips[0].height, 9.5, "h \(h): the strip keeps 9.5")
            XCTAssertEqual(L.cells[0].height * 2 + 9.5 + 2, L.rollH, accuracy: 1e-9, "h \(h): two rows, the strip and 1 either side fill the roll row")
            XCTAssertEqual(L.cells2[0].maxY, L.rollH, accuracy: 1e-9); XCTAssertEqual(L.labels[1].maxY, L.rollH, accuracy: 1e-9); XCTAssertEqual(L.labels[0].height, L.cells[0].height, accuracy: 1e-9)
        }
        XCTAssertEqual(euclideousFillTabV2Layout(box: CGSize(width: 360, height: 215), loop: 8).cells[0].height, 29, "the control rows shrink first")
        // AMENDMENT 1 §3.4: when the roll row shrinks, the tabs follow their rows' heights and FILL and LOOP share the right column equally, 2.5 apart
        for h in [CGFloat(215), 196, 190, 160] {
            let L = euclideousFillTabV2Layout(box: CGSize(width: 360, height: h), loop: 8)
            for f in 0..<2 {
                let row = f == 0 ? L.cells[0] : L.cells2[0]
                XCTAssertEqual(L.labels[f].minY, row.minY, accuracy: 1e-9, "h \(h)"); XCTAssertEqual(L.labels[f].height, row.height, accuracy: 1e-9, "h \(h): a tab is its row's height")
                XCTAssertEqual(L.labels[f].width, 52); XCTAssertEqual(L.rowFrames[f].height, row.height + 3, accuracy: 1e-9); XCTAssertEqual(L.rowFrames[f].minY, row.minY - 1.5, accuracy: 1e-9)
            }
            XCTAssertEqual(L.fillTile.height, L.loopTile.height, accuracy: 1e-9, "h \(h)"); XCTAssertEqual(L.fillTile.height, (L.rollH - 2.5) / 2, accuracy: 1e-9, "h \(h)")
            XCTAssertEqual(L.fillTile.minY, 0); XCTAssertEqual(L.loopTile.minY - L.fillTile.maxY, 2.5, accuracy: 1e-9); XCTAssertEqual(L.loopTile.maxY, L.rollH, accuracy: 1e-9, "h \(h): the right column fills the roll row")
            print(String(format: "FILLTWO-SHRINK | 360 × %.0f | roll %.2f | tabs 52 × %.2f | FILL 43 × %.2f | LOOP y %.2f 43 × %.2f |", h, L.rollH, L.labels[0].height, L.fillTile.height, L.loopTile.minY, L.loopTile.height))
        }
        let short = euclideousFillTabV2Layout(box: CGSize(width: 360, height: 160), loop: 8)
        XCTAssertGreaterThanOrEqual(short.labels[0].height, EuclideousFillTwoTabMetrics.digitSize + EuclideousFillTwoTabMetrics.markGap + EuclideousFillTwoTabMetrics.markH, "at the 52 minimum a tab (20.25) still holds its digit and mark (19.5)")
        XCTAssertEqual(euclideousFillTabV2Layout(box: CGSize(width: 360, height: 160), loop: 8).cells[0].height, (52 - 9.5 - 2) / 2, accuracy: 1e-9, "at the 52 minimum each row is 20.25")
    }
    // test 10 — the hit areas: a row 1 cell's runs from its top to the strip's vertical centre, a row 2 cell's from there to its bottom, each the cell's full width
    func testTheHitAreasMeetAtTheStripsCentre() {
        for (name, w, h) in areas + [("short", 360, 180)] {
            for loop in [4, 8, 16] {
                let L = euclideousFillTabV2Layout(box: CGSize(width: w, height: h), loop: loop)
                for i in 0..<loop {
                    XCTAssertEqual(L.cellHits[i].minY, L.cells[i].minY, accuracy: 1e-9); XCTAssertEqual(L.cellHits[i].maxY, L.chips[i].midY, accuracy: 1e-9, "\(name): row 1's hit area ends at the strip's centre")
                    XCTAssertEqual(L.cellHits2[i].minY, L.chips[i].midY, accuracy: 1e-9); XCTAssertEqual(L.cellHits2[i].maxY, L.cells2[i].maxY, accuracy: 1e-9, "\(name): row 2's starts there")
                    XCTAssertEqual(L.cellHits[i].minX, L.cells[i].minX, accuracy: 1e-9); XCTAssertEqual(L.cellHits[i].width, L.cells[i].width, accuracy: 1e-9)
                    XCTAssertEqual(L.cellHits2[i].minX, L.cells2[i].minX, accuracy: 1e-9); XCTAssertEqual(L.cellHits2[i].width, L.cells2[i].width, accuracy: 1e-9)
                    XCTAssertFalse(L.cellHits[i].insetBy(dx: 0.01, dy: 0.01).intersects(L.cellHits2[i].insetBy(dx: 0.01, dy: 0.01)), "the two never overlap")
                }
            }
        }
    }
    // §3.6 / §3.8 / §3.9 — inside a cell and a chip
    func testCellAndChipInternals() {
        let area = euclideousFillTwoCellNotesArea(cellSize: CGSize(width: 30.625, height: 29))
        XCTAssertEqual(area, CGRect(x: 0, y: 2.5, width: 30.625, height: 24))
        XCTAssertEqual(euclideousFillTwoNoteRow(areaHeight: 24, pitchSpan: 4).row, 3, "a row is at most 3 tall"); XCTAssertEqual(euclideousFillTwoNoteRow(areaHeight: 24, pitchSpan: 4).note, 2.5, "the note 0.5 shorter than its row")
        XCTAssertEqual(euclideousFillTwoNoteRow(areaHeight: 24, pitchSpan: 12).row, 2); XCTAssertEqual(euclideousFillTwoNoteRow(areaHeight: 24, pitchSpan: 12).note, 1.5)
        XCTAssertEqual(euclideousFillTwoNoteRow(areaHeight: 24, pitchSpan: 36).note, 1.25, "1.25 at least")
        XCTAssertEqual(area.height / 6, 4, "a DRUM lane's six rows are 4 tall"); XCTAssertEqual(euclideousFillDrumCellNoteHeight(band: 4), 1.6, accuracy: 1e-9)
        let p = euclideousFillTwoChipProgress(chipSize: CGSize(width: 30.625, height: 9.5), fraction: 0.5)
        XCTAssertEqual(p.minX, 1.5); XCTAssertEqual(p.width, (30.625 - 3) * 0.5, accuracy: 1e-9); XCTAssertEqual(p.height, 1.25); XCTAssertEqual(p.maxY, 9.5 - 0.5, accuracy: 1e-9)
        XCTAssertEqual(euclideousFillTwoChipProgress(chipSize: CGSize(width: 30, height: 9.5), fraction: 2).width, 27); XCTAssertEqual(euclideousFillTwoChipProgress(chipSize: CGSize(width: 30, height: 9.5), fraction: -1).width, 0)
        XCTAssertEqual(EuclideousFillV2Metrics.cellRadius, 3.5); XCTAssertEqual(EuclideousFillV2Metrics.chipRadius, 2.5); XCTAssertEqual(EuclideousFillV2Metrics.labelRadius, 4); XCTAssertEqual(EuclideousFillV2Metrics.numberH, 9.5)
    }
    // test 11 — the looks (§3.4, §3.7, §3.8)
    func testTheCellChipAndLabelLooks() {
        typealias Look = EuclideousFillCellLook
        XCTAssertEqual(euclideousFillCellState(lit: false, owner: 1, fill: 1), .unlit); XCTAssertEqual(euclideousFillCellState(lit: true, owner: 1, fill: 1), .mine)
        XCTAssertEqual(euclideousFillCellState(lit: true, owner: 2, fill: 1), .waiting); XCTAssertEqual(euclideousFillCellState(lit: true, owner: 1, fill: 2), .waiting)
        for on in [false, true] {
            XCTAssertEqual(euclideousFillCellLook(.unlit, fillOn: on, current: false, sounding: false), Look(groundHex: 0x26282D, border: 0))
            XCTAssertEqual(euclideousFillCellLook(.unlit, fillOn: on, current: true, sounding: false), Look(groundHex: 0x30333A, border: 0), "unlit, on the current bar")
        }
        XCTAssertEqual(euclideousFillCellLook(.mine, fillOn: true, current: false, sounding: false), Look(groundHex: 0x2C2427, border: 1), "lit, this fill's bar this cycle")
        XCTAssertEqual(euclideousFillCellLook(.mine, fillOn: true, current: true, sounding: true), Look(groundHex: nil, groundLane: 0.24, border: 1), "sounding: lane100 at 24 % with the border")
        XCTAssertEqual(euclideousFillCellLook(.waiting, fillOn: true, current: false, sounding: false), Look(groundHex: 0x26282D, border: 0.42), "waiting: the unlit fill, the border at 42 %")
        XCTAssertEqual(euclideousFillCellLook(.waiting, fillOn: true, current: true, sounding: false), Look(groundHex: 0x30333A, border: 0.42))
        for s in [EuclideousFillCellState.mine, .waiting] { XCTAssertEqual(euclideousFillCellLook(s, fillOn: false, current: false, sounding: false), Look(groundHex: 0x26282D, border: 1), "lit, FILL off: the unlit fill with the full border") }
        XCTAssertEqual(euclideousFillCellTint(.mine, fillOn: true).tint, 0.14); XCTAssertEqual(euclideousFillCellTint(.mine, fillOn: true).notes, 1)
        XCTAssertEqual(euclideousFillCellTint(.waiting, fillOn: true).tint, 0.07); XCTAssertEqual(euclideousFillCellTint(.waiting, fillOn: true).notes, 0.5, "a waiting cell's fill notes at half their opacity")
        XCTAssertEqual(euclideousFillCellTint(.unlit, fillOn: true).tint, 0); XCTAssertEqual(euclideousFillCellTint(.mine, fillOn: false).tint, 0, "FILL off: the bar as no fill")
        // the number chips
        typealias Chip = EuclideousFillChipLook
        XCTAssertEqual(euclideousFillChipLook(litEither: false, fillOn: true, current: false), Chip(chipHex: 0x33363D, numberHex: 0x8A909A))
        XCTAssertEqual(euclideousFillChipLook(litEither: false, fillOn: true, current: true), Chip(chipHex: 0x4A4D57, numberHex: 0xF2F4F7))
        XCTAssertEqual(euclideousFillChipLook(litEither: true, fillOn: true, current: false), Chip(chipHex: nil, numberHex: 0xF2F4F7), "lit in either row with FILL on: lane100 at 30 %")
        XCTAssertEqual(euclideousFillChipLook(litEither: true, fillOn: false, current: false), Chip(chipHex: 0x33363D, numberHex: 0xF2F4F7), "lit with FILL off: the number only")
        // the row labels: the tile never takes lane colour; the mark does
        typealias Label = EuclideousFillLabelLook
        XCTAssertEqual(euclideousFillLabelLook(editing: true, hasBars: false, sounding: false), Label(tileHex: 0x4A4D57, digitHex: 0xF2F4F7, mark: .hollow))
        XCTAssertEqual(euclideousFillLabelLook(editing: false, hasBars: false, sounding: false), Label(tileHex: 0x2B2E35, digitHex: 0x8A909A, mark: .hollow))
        XCTAssertEqual(euclideousFillLabelLook(editing: false, hasBars: true, sounding: false).mark, .lane); XCTAssertEqual(euclideousFillLabelLook(editing: true, hasBars: true, sounding: true).mark, .sounding)
        // AMENDMENT 1 test 2 (§2.2/§2.3): the editing tab draws the tab strip's selected fill and text TOKENS; the other the value tiles' tile; the mark's three states on each
        typealias Tab = EuclideousFillTabLook
        let pill = EuclideousLaneStripMetrics.selectedFill.hex, pillText = EuclideousLaneStripMetrics.selectedText.hex
        XCTAssertEqual(pill, FourfoldStyle.selectedFill); XCTAssertEqual(pillText, FourfoldStyle.selectedInk, "the tab strip's selected pill reads the same tokens")
        let tile = EuclideousMixV2FieldLook.groundHex
        XCTAssertEqual(euclideousFillTabLook(editing: true, hasBars: false, sounding: false), Tab(editing: true, tileHex: pill, digitHex: pillText, mark: .hollow, markHex: 0x8A909A))
        XCTAssertEqual(euclideousFillTabLook(editing: false, hasBars: false, sounding: false), Tab(editing: false, tileHex: tile, digitHex: 0xAAB0BA, mark: .hollow, markHex: 0x4A4D57))
        XCTAssertEqual(euclideousFillTabLook(editing: true, hasBars: true, sounding: false), Tab(editing: true, tileHex: pill, digitHex: pillText, mark: .lane, markHex: nil), "a bar lit inside the loop: lane100")
        XCTAssertEqual(euclideousFillTabLook(editing: false, hasBars: true, sounding: false), Tab(editing: false, tileHex: tile, digitHex: 0xAAB0BA, mark: .lane, markHex: nil))
        XCTAssertEqual(euclideousFillTabLook(editing: true, hasBars: true, sounding: true), Tab(editing: true, tileHex: pill, digitHex: pillText, mark: .sounding, markHex: pillText), "sounding, editing: the digit's colour")
        XCTAssertEqual(euclideousFillTabLook(editing: false, hasBars: true, sounding: true), Tab(editing: false, tileHex: tile, digitHex: 0xAAB0BA, mark: .sounding, markHex: 0xF2F4F7), "sounding, not editing: #F2F4F7")
        // AMENDMENT 1 test 4 (light mode): every colour of the tabs and the frame resolves through the one theme table — the pill, its text and the tile have NAMED light values
        XCTAssertEqual(fourfoldLightHex(pill), FourfoldStyle.Tone.selectedFill.light); XCTAssertEqual(fourfoldLightHex(pillText), FourfoldStyle.Tone.selectedInk.light)
        XCTAssertEqual(fourfoldLightHex(tile), FourfoldStyle.Tone.control.light); XCTAssertEqual(fourfoldLightHex(0xAAB0BA), FourfoldStyle.Tone.label.light)
        XCTAssertEqual(fourfoldLightHex(0xF2F4F7), FourfoldStyle.Tone.value.light); XCTAssertEqual(fourfoldLightHex(0x8A909A), FourfoldStyle.Tone.key.light)
        // Paul 2026-12-21: the frame is a clear outline (1.5 pt at 90 % of the selected pill's colour) with no wash; the row that is not edited draws at half strength
        XCTAssertEqual(EuclideousFillV2Metrics.rowFrameFillAlpha, 0); XCTAssertEqual(EuclideousFillV2Metrics.rowFrameStrokeAlpha, 0.9); XCTAssertEqual(EuclideousFillV2Metrics.rowFrameStroke, 1.5)
        XCTAssertEqual(EuclideousFillV2Metrics.rowDimAlpha, 0.5)
        XCTAssertFalse(euclideousFillTwoCellDim(editedFill: 1, fill: 1, sounding: false)); XCTAssertTrue(euclideousFillTwoCellDim(editedFill: 1, fill: 2, sounding: false))
        XCTAssertTrue(euclideousFillTwoCellDim(editedFill: 2, fill: 1, sounding: false)); XCTAssertFalse(euclideousFillTwoCellDim(editedFill: 2, fill: 2, sounding: false))
        XCTAssertFalse(euclideousFillTwoCellDim(editedFill: 1, fill: 2, sounding: true), "a cell whose fill sounds now is never dimmed")
        XCTAssertEqual(EuclideousFillV2Metrics.rowFrameRadius, 6); XCTAssertEqual(EuclideousFillV2Metrics.tabRadius, 5)
        print(String(format: "FILLTWO-LIGHT | pill #%06X → #%06X | pill text #%06X → #%06X | tile #%06X → #%06X | digit #AAB0BA → #%06X | sounding mark #F2F4F7 → #%06X | hollow #8A909A → #%06X, #4A4D57 → #%06X |",
                     pill, fourfoldLightHex(pill), pillText, fourfoldLightHex(pillText), tile, fourfoldLightHex(tile), fourfoldLightHex(0xAAB0BA), fourfoldLightHex(0xF2F4F7), fourfoldLightHex(0x8A909A), fourfoldLightHex(0x4A4D57)))
        XCTAssertTrue(euclideousFillHasBars((0..<16).map { $0 == 3 }, loop: 4)); XCTAssertFalse(euclideousFillHasBars((0..<16).map { $0 == 9 }, loop: 8), "a bar lit beyond the loop does not count")
    }

    // test 12 — the prediction: an owner's cell equals the engine's bar; a waiting cell equals what the engine plays there on the next cycle with CHANCE passed; both rows draw an unlit bar alike
    private func cfg() -> EuclideousWalkLaneConfig {
        var c = EuclideousWalkLaneConfig(buf: [Bool](repeating: true, count: 8), n: 8, dir: .fwd, sub: 0.5)
        c.riffDir = .forward; c.length = 8; c.stride = 1; c.rotate = 0; c.every = 1; c.columns = 8; c.gate = 0.5
        return c
    }
    private func lane() -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.rate = .r1_8; l.gate = 0.5; l.velocityAbsolute = 90; l.litNotes = 0; l.notesOn = false
        l.fillOn = true; l.fillLoop = 4; l.fillSpeed = 3; l.fillLength = 1; l.fillOrder = .shuffle; l.fillRanks = 3; l.fillChance = 50   // fill 1: ×2 ½, SHUFFLE (keyed by the absolute bar), 50 %
        l.fillBars = (0..<16).map { $0 == 1 || $0 == 3 }
        l.fillCreate2(); l.fill2!.fillSpeed = 4; l.fill2!.fillLength = 2; l.fill2!.fillOrder = .rev; l.fill2!.fillChance = 25; l.fill2!.fillLand = true   // fill 2: ×4 ¼, REV, 25 %, LAND
        l.fill2!.fillBars = (0..<16).map { $0 == 2 || $0 == 3 }
        return l
    }
    private func predict(_ l: EuclidLine, _ bar: Int, _ mode: EuclideousFillRollAs) -> EuclideousFillRollBar {
        euclideousFillRollBar(cfg: cfg(), line: l, lane: 0, pool: [60, 62, 64, 65, 67, 69, 71], riffOct: 0, baseVel: 90, ranks: [1, 2, 3, 4, 5, 6, 7, 8], bar: bar, beatsPerBar: 4, originBeat: 0, as: mode)
    }
    func testEachCellsPictureIsTheEnginesForThatBarAndFill() {
        let l = lane(), plan = EuclideousFillPlan(line: l, originBeat: 0, beatsPerBar: 4, sub: 0.5)
        var waitingChecked = 0, plays = 0, skips = 0, passed = 0, forced = 0
        for bar in 0..<64 {
            let owner = plan.owner(bar: bar)
            let engine = predict(l, bar, .engine)
            // the owner's cell IS the engine's bar: its region is the owner's own (fill 1 is the bar's second half, fill 2 its last quarter), or a dashed skip
            if owner != 0 {
                let length = owner == 1 ? 2.0 : 1.0
                if let rg = plan.region(bar: bar) {
                    plays += 1
                    XCTAssertEqual(rg.fill, owner); XCTAssertEqual(engine.regionLo, Double(bar + 1) * 4 - length, accuracy: 1e-9, "bar \(bar): fill \(owner)'s region"); XCTAssertFalse(engine.skipped)
                    XCTAssertTrue(engine.notes.contains { $0.fill }, "bar \(bar): the fill's notes are drawn")
                } else { skips += 1; XCTAssertTrue(engine.skipped, "bar \(bar): CHANCE skipped it"); XCTAssertFalse(engine.notes.contains { $0.fill }, "a skipped bar's notes are no fill") }
            }
            // an unlit cell — in either row, whatever the other row does there — is the bar as no fill
            let plain = predict(l, bar, .plain)
            XCTAssertFalse(plain.notes.contains { $0.fill }); XCTAssertEqual(plain.regionLo, plain.regionHi, "no region")
            var solo = l; solo.fill2 = nil; solo.fillBars = nil; solo.fillOn = false
            XCTAssertEqual(plain.notes.map { [$0.onset, Double($0.pitch)] }, predict(solo, bar, .engine).notes.map { [$0.onset, Double($0.pitch)] }, "bar \(bar): as a lane with no fill at all (a LAND accent from the bar before changes a note's weight, not where or what it is)")
            // a waiting cell: lit in both rows (bar 4 of the loop), the other fill's cycle — it draws the NEXT cycle's bar as its own fill, CHANCE passed
            if bar % 4 == 3 {
                let waiting = owner == 1 ? 2 : 1, next = bar + 4
                XCTAssertEqual(plan.owner(bar: next), waiting, "on the next cycle the bar is the waiting fill's")
                let picture = predict(l, next, .fill(waiting))
                // where that fill's own draw passes on the next cycle, the picture IS the engine's bar, note for note; where it would skip, the picture still shows the fill (CHANCE taken as passed)
                let chance = waiting == 1 ? l.fillChanceResolved : l.fill2!.fillChanceResolved
                if euclideousFillChancePlays(lane: 0, bar: next, chance: chance) { XCTAssertEqual(picture, predict(l, next, .engine), "bar \(bar): the waiting cell equals what the engine plays there next cycle"); passed += 1 }
                else { XCTAssertTrue(predict(l, next, .engine).skipped); forced += 1 }
                XCTAssertTrue(picture.notes.contains { $0.fill }); XCTAssertFalse(picture.skipped)
                XCTAssertEqual(picture.regionLo, Double(next + 1) * 4 - (waiting == 1 ? 2 : 1), accuracy: 1e-9, "the waiting fill's own region")
                waitingChecked += 1
            }
        }
        XCTAssertEqual(waitingChecked, 16); XCTAssertGreaterThan(plays, 8); XCTAssertGreaterThan(skips, 8, "both a played and a skipped owner were checked")
        XCTAssertGreaterThan(passed, 0); XCTAssertGreaterThan(forced, 0, "waiting cells were checked both where the next cycle's draw passes and where it would skip")
        // LAND: the bar after fill 2's region carries the LAND accent whoever draws it — the plain picture too (§3.6 "the LAND note at lane100")
        var sure = l; sure.fill2!.fillChance = 100
        XCTAssertTrue(predict(sure, 3, .plain).notes.contains { $0.land }, "bar 3 follows bar 2, fill 2's own bar with LAND")
        XCTAssertFalse(predict(sure, 2, .plain).notes.contains { $0.land }, "bar 2 follows fill 1's bar, which has no LAND")
    }
    // §3.10 — the cost at 16 bars with two rows: at most 32 bar predictions per recompute
    func testThirtyTwoBarPredictionsAreCheap() {
        var l = lane(); l.fillLoop = 16; l.fillBars = [Bool](repeating: true, count: 16); l.fill2!.fillBars = [Bool](repeating: true, count: 16); l.fillLength = 0; l.fillSpeed = 4; l.fillRoll = 2
        let t0 = Date(); var total = 0
        for b in 0..<16 { total += predict(l, b, .engine).notes.count + predict(l, b + 16, .fill(b % 2 == 0 ? 2 : 1)).notes.count }
        let ms = Date().timeIntervalSince(t0) * 1000
        print(String(format: "FILL TWO §3.10: 32 bar predictions (16 bars, two rows) = %.2f ms, %d notes", ms, total))
        XCTAssertGreaterThan(total, 0); XCTAssertLessThan(ms, 100)
    }

    // §5 — VoiceOver's strings
    func testVoiceOverStrings() {
        XCTAssertEqual(euclideousFillTwoCellAX(fill: 1, bar: 3, on: true, current: false), "Fill 1, bar 4, on")
        XCTAssertEqual(euclideousFillTwoCellAX(fill: 2, bar: 7, on: false, current: true), "Fill 2, bar 8, off, current")
        XCTAssertEqual(euclideousFillTwoCellAXValue(.mine, skipped: false), "fill plays"); XCTAssertEqual(euclideousFillTwoCellAXValue(.mine, skipped: true), "skipped")
        XCTAssertEqual(euclideousFillTwoCellAXValue(.waiting, skipped: false), "waiting"); XCTAssertNil(euclideousFillTwoCellAXValue(.unlit, skipped: false))
        XCTAssertEqual(euclideousFillTwoLabelAX(fill: 1), "Edit fill 1"); XCTAssertEqual(euclideousFillTwoLabelAX(fill: 2), "Edit fill 2")
        XCTAssertEqual(euclideousFillTwoLabelAXValue(hasBars: true), "in use"); XCTAssertNil(euclideousFillTwoLabelAXValue(hasBars: false))
        // AMENDMENT 1 §5.3: the order — tab 1, row 1's cells, tab 2, row 2's cells, FILL, LOOP, then the control rows (priority 0, the default)
        typealias E = EuclideousFillTwoAXElement
        let order: [E] = [.tab(1)] + (0..<16).map { E.cell(fill: 1, bar: $0) } + [.tab(2)] + (0..<16).map { E.cell(fill: 2, bar: $0) } + [.fill, .loop]
        let priorities = order.map(euclideousFillTwoAXPriority)
        XCTAssertEqual(priorities, priorities.sorted(by: >), "each element is read after the one before it"); XCTAssertEqual(Set(priorities).count, priorities.count, "no two share a place")
        XCTAssertGreaterThan(priorities.last!, 0, "LOOP is still ahead of the control rows")
        XCTAssertEqual(euclideousFillTwoControlAX("Speed, times four", fill: 2), "Fill 2 speed, times four")
        XCTAssertEqual(euclideousFillTwoControlAX("Fill break, on", fill: 2), "Fill 2 break, on")
        XCTAssertEqual(euclideousFillTwoControlAX("Fill ranks, plus three", fill: 1), "Fill 1 ranks, plus three")
        XCTAssertEqual(euclideousFillTwoControlAX("Fill drum 1, 50, D3", fill: 2), "Fill 2 drum 1, 50, D3")
        XCTAssertEqual(euclideousFillTwoControlAX("Fill land, 49, C sharp 3", fill: 1), "Fill 1 land, 49, C sharp 3")
    }
}
