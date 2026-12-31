//  FillTabV2.swift — FILL TAB V2 (2026-11-17) §3/§4/§5/§8: the paged tab's PURE layer. The roll row (FILL · one cell per
//  bar · LOOP), four control rows of one-tap segments / steppers / toggles, every frame, text, look-state and VoiceOver
//  string. Foundation + CoreGraphics only (test target). The views in FillTabV2Views.swift / EuclideousPage paint these
//  and nothing else. Reference: a 360 × 231 content area (the landscape lane card); GEOMETRY IS DEVICE-OWED.

import CoreGraphics

// MARK: - §3.1/§4.1 the frames

enum EuclideousFillV2Metrics {
    static let rollH: CGFloat = 69.5, rollMinH: CGFloat = 52      // §3.1 / §4.1 shrink floor
    static let fillW: CGFloat = 52, loopW: CGFloat = 43, rollGap: CGFloat = 3
    static let cellGap: CGFloat = 2, cellRadius: CGFloat = 3.5   // FILL TWO §3.5 (was 4)
    // FILL TWO (2026-12-20) §3.1/§3.2: the built FILL tile's 52 is now FILL 28 · sp2 · the row labels 22; the row is two rows of cells with one number strip between (1 apart).
    static let fillTileW: CGFloat = 28, labelGap: CGFloat = 2, labelW: CGFloat = 22
    static let numberH: CGFloat = 9.5, numberGap: CGFloat = 1, chipRadius: CGFloat = 2.5, labelRadius: CGFloat = 4
    // FILL TWO · AMENDMENT 1 (2026-12-20) §1–§3: the leading column is the two row TABS (52 wide — the 52 the FILL tile first had), the trailing column is
    // FILL over LOOP (43 wide, 2.5 apart), and the edited row's frame runs from its tab's centre to 1.5 past the cells. `fillTileW` / `labelGap` / `labelW` /
    // `labelRadius` above are the retired narrow FILL tile and the small labels (kept, unread by the layout).
    static let tabW: CGFloat = 52, tabRadius: CGFloat = 5, rightGap: CGFloat = 2.5
    static let rowFramePad: CGFloat = 1.5, rowFrameRadius: CGFloat = 6, rowFrameStroke: CGFloat = 1.5    // §2.5; the stroke 0.75 → 1.5 (Paul 2026-12-21: a clear outline, drawn OVER the cells and the number strip)
    static let rowFrameFillAlpha = 0.0, rowFrameStrokeAlpha = 0.9                                        // §2.5: the selected pill's fill, 13 % → none (the wash lifted the gaps to the cells' own tone, so the edited row's cells merged into one band; at 0 the fill layer is not mounted); its stroke 34 % → 90 % (Paul 2026-12-21)
    static let rowDimAlpha = 0.5                                                                         // Paul 2026-12-21: the row that is NOT edited — its cells' ground and notes at half strength (a lit bar's border, a sounding cell and the row's tab stay full)
    static let rowH: CGFloat = 36, rowMinH: CGFloat = 30          // §4.1
    static let rowGap: CGFloat = 4.5, colGap: CGFloat = 4.5, belowRoll: CGFloat = 4
    static let segRowInset: CGFloat = 4, segRowH: CGFloat = 19, segGap: CGFloat = 2, segRadius: CGFloat = 3   // §4.3
    static let stepBtnW: CGFloat = 20, ranksStepBtnW: CGFloat = 22, shapeSegW: CGFloat = 28, ranksShapeGap: CGFloat = 3   // §4.4
    static let breakLandGap: CGFloat = 2.5                        // §4.1 row 4 col 4
    // MINI SPLIT (ferry 2026-12-31) §8.4–§8.6: a Mini's one fill. The roll row is FILL TAB V2's again (FILL · one bar each · LOOP), 22 % of the view's height between 56 and 84; FILL 44, LOOP 38, 3 between them and the
    // bars, the bars 3 apart (2 at LOOP 16). Four equal control rows share the rest, 6 apart and 6 below the bars, tiles 4 apart; a tile's keys run from 18 below its top to 4 above its foot; LENGTH has 62 % of its half.
    static let oneRollShare: CGFloat = 0.22, oneRollMinH: CGFloat = 56, oneRollMaxH: CGFloat = 84, oneFillW: CGFloat = 44, oneLoopW: CGFloat = 38, oneBarGap: CGFloat = 3, oneBarGap16: CGFloat = 2
    static let oneRowGap: CGFloat = 6, oneColGap: CGFloat = 4, oneKeysTop: CGFloat = 18, oneLengthShare: CGFloat = 0.62
    // §8.5 notes in a bar: a rank up to 5.5 tall, a note 0.6 shorter than its rank, never under 2.2 tall or 1.8 wide
    static let oneRankMaxH: CGFloat = 5.5, oneNoteLess: CGFloat = 0.6, oneNoteMinH: CGFloat = 2.2, oneNoteMinW: CGFloat = 1.8
}

struct EuclideousFillTabV2Layout: Equatable {
    var fillTile = CGRect.zero        // AMENDMENT 1 §3.1: FILL, the top of the right column (was the leading tile)
    var cellsStrip = CGRect.zero
    var cells: [CGRect] = []          // FILL TWO §3.5: row 1 (fill 1), one per bar of the loop
    var cells2: [CGRect] = []         // …row 2 (fill 2), on the same columns
    var chips: [CGRect] = []          // §3.8 the number strip between the rows, on the cells' columns
    var cellHits: [CGRect] = [], cellHits2: [CGRect] = []   // §3.5 the hit areas: each row's reaches the strip's vertical centre
    var labels: [CGRect] = []         // AMENDMENT 1 §2.1: the two row TABS ("1", "2") — the whole leading column, one beside each row
    var rowFrames: [CGRect] = []      // AMENDMENT 1 §2.5: the frame behind row 1 / row 2 — only the edited fill's is drawn
    var rowOutlines: [CGRect] = []    // Paul 2026-12-21: the frame's OUTLINE, drawn over the row — it starts one corner radius inside the tab's trailing edge, clear of the digit and the mark
    var cellH: CGFloat = 0            // one row's height (29 at the reference; the two rows shrink equally, the strip keeps 9.5 — §3.11)
    var loopTile = CGRect.zero        // AMENDMENT 1 §3.2: LOOP, the bottom of the right column
    var speed = CGRect.zero, length = CGRect.zero, rush = CGRect.zero                  // row 1
    var order = CGRect.zero, hits = CGRect.zero                                        // row 2
    var notes = CGRect.zero, ranks = CGRect.zero                                       // row 3
    var swell = CGRect.zero, roll = CGRect.zero, chance = CGRect.zero                  // row 4
    var brk = CGRect.zero, land = CGRect.zero                                          //   (col 4, split)
    // FILL POOL (2026-12-12) §3.2/§3.5 — a DRUM lane's row 3: the POOL tile and the LAND tile (`drum: true`; then `notes` / `ranks` / `land`
    // are zero — no DRUMS, no 3RD, no row-4 LAND — and `brk` is the whole of column 4).
    var pool = CGRect.zero, poolLand = CGRect.zero
    var rollH: CGFloat = 0, rowH: CGFloat = 0, colW: CGFloat = 0, twoColW: CGFloat = 0
    var shrunkRows = false, shrunkRoll = false   // §4.1: report every layout that shrank
    var one = false   // MINI SPLIT §8: a Mini's one row of bars (no tabs, no second row, no number strip, no row frame; each bar has its own number chip)
}

/// §3.1/§4.1 — the whole tab from the content area's size. If the area is shorter than the 231 reference, the control
/// rows shrink first (to 30), then the roll row (to 52); everything is drawn at the formula's values either way.
/// `grow` (FOURFOLD MINIS §6.8): height to spare goes to the four control rows, three fifths of it, and to the roll. Fourfold's never pass 36 and 69.5.
/// `one` (MINI SPLIT §8): a Mini's tab with one fill, `euclideousFillTabOneLayout`.
func euclideousFillTabV2Layout(box: CGSize, loop: Int, drum: Bool = false, grow: Bool = FourfoldProduct.current.isMini, one: Bool = !FourfoldFeatures.current.secondFill) -> EuclideousFillTabV2Layout {
    typealias M = EuclideousFillV2Metrics
    if one { return euclideousFillTabOneLayout(box: box, loop: loop, drum: drum) }
    var L = EuclideousFillTabV2Layout()
    let fixed = M.belowRoll + 3 * M.rowGap
    var rowH = M.rowH, rollH = M.rollH
    let need = M.rollH + fixed + 4 * M.rowH
    if box.height < need {
        rowH = max(M.rowMinH, (box.height - M.rollH - fixed) / 4)
        L.shrunkRows = true
        if rowH <= M.rowMinH + 1e-9 {
            rowH = M.rowMinH
            rollH = max(M.rollMinH, box.height - fixed - 4 * M.rowMinH)
            L.shrunkRoll = rollH < M.rollH - 1e-9
        }
    } else if grow {
        let spare = box.height - need
        rowH += 0.6 * spare / 4; rollH += 0.4 * spare
    }
    L.rollH = rollH; L.rowH = rowH
    // §3.1 the roll row
    // FILL TWO §3.2: rows y 0…cellH, the strip cellH+1…+9.5, row 2 below it. (§3.1's FILL 28 · sp2 · labels 22 was replaced by AMENDMENT 1, below.)
    let cellH = max(1, (rollH - M.numberH - 2 * M.numberGap) / 2)
    let stripY = cellH + M.numberGap, row2Y = stripY + M.numberH + M.numberGap, hitMid = stripY + M.numberH / 2
    L.cellH = cellH
    // AMENDMENT 1 §1.1: tabs 52 · sp3 · cells · sp3 · the right column 43. §2.1: a tab is its row's height. §3: FILL over LOOP share the right column
    // equally, 2.5 apart (33.5 each at the reference, LOOP at y 36); §3.4: a shrunk roll row shrinks both alike and the tabs follow their rows.
    L.labels = [CGRect(x: 0, y: 0, width: M.tabW, height: cellH), CGRect(x: 0, y: row2Y, width: M.tabW, height: cellH)]
    let rightH = max(1, (rollH - M.rightGap) / 2)
    L.fillTile = CGRect(x: box.width - M.loopW, y: 0, width: M.loopW, height: rightH)
    L.loopTile = CGRect(x: box.width - M.loopW, y: rightH + M.rightGap, width: M.loopW, height: rightH)
    let stripX = M.fillW + M.rollGap
    let stripW = max(1, box.width - M.fillW - M.loopW - 2 * M.rollGap)
    // §2.5 the row frame: from the tab's horizontal centre to 1.5 past the cells strip, 1.5 above the row to 1.5 below it (32 tall at the reference)
    L.rowFrames = [CGFloat(0), row2Y].map { CGRect(x: M.tabW / 2, y: $0 - M.rowFramePad, width: stripX + stripW + M.rowFramePad - M.tabW / 2, height: cellH + 2 * M.rowFramePad) }
    L.rowOutlines = L.rowFrames.map { CGRect(x: M.tabW - M.rowFrameRadius, y: $0.minY, width: $0.maxX - (M.tabW - M.rowFrameRadius), height: $0.height) }
    L.cellsStrip = CGRect(x: stripX, y: 0, width: stripW, height: rollH)
    let n = max(1, loop)
    let cellW = max(1, (stripW - M.cellGap * CGFloat(n - 1)) / CGFloat(n))
    func colX(_ i: Int) -> CGFloat { stripX + CGFloat(i) * (cellW + M.cellGap) }
    L.cells = (0..<n).map { CGRect(x: colX($0), y: 0, width: cellW, height: cellH) }
    L.cells2 = (0..<n).map { CGRect(x: colX($0), y: row2Y, width: cellW, height: cellH) }
    L.chips = (0..<n).map { CGRect(x: colX($0), y: stripY, width: cellW, height: M.numberH) }
    L.cellHits = (0..<n).map { CGRect(x: colX($0), y: 0, width: cellW, height: hitMid) }
    L.cellHits2 = (0..<n).map { CGRect(x: colX($0), y: hitMid, width: cellW, height: rollH - hitMid) }
    // §4.1 the four control rows
    let colW = max(1, (box.width - 3 * M.colGap) / 4)
    let twoColW = colW * 2 + M.colGap
    L.colW = colW; L.twoColW = twoColW
    func rowY(_ i: Int) -> CGFloat { rollH + M.belowRoll + CGFloat(i) * (rowH + M.rowGap) }
    func cell(_ c: Int, _ r: Int, span2: Bool = false) -> CGRect { CGRect(x: CGFloat(c) * (colW + M.colGap), y: rowY(r), width: span2 ? twoColW : colW, height: rowH) }
    L.speed = cell(0, 0, span2: true); L.length = cell(2, 0); L.rush = cell(3, 0)
    L.order = cell(0, 1, span2: true); L.hits = cell(2, 1, span2: true)
    L.notes = cell(0, 2, span2: true); L.ranks = cell(2, 2, span2: true)
    L.swell = cell(0, 3); L.roll = cell(1, 3); L.chance = cell(2, 3)
    let halfW = (colW - M.breakLandGap) / 2
    let c4 = cell(3, 3)
    L.brk = CGRect(x: c4.minX, y: c4.minY, width: halfW, height: rowH)
    L.land = CGRect(x: c4.minX + halfW + M.breakLandGap, y: c4.minY, width: halfW, height: rowH)
    if drum {
        // FILL POOL §3.2: row 3 holds two tiles 4.5 apart — POOL (the row's width less LAND and the gap) and LAND (60.5). §3.5: BREAK takes column 4.
        let landW = min(EuclideousFillPoolMetrics.landW, max(1, box.width / 4))
        L.pool = CGRect(x: 0, y: rowY(2), width: max(1, box.width - landW - M.colGap), height: rowH)
        L.poolLand = CGRect(x: box.width - landW, y: rowY(2), width: landW, height: rowH)
        L.notes = .zero; L.ranks = .zero; L.land = .zero
        L.brk = c4
    }
    return L
}

/// MINI SPLIT §8.4–§8.6: the tab with ONE fill, in both Minis. The roll row: FILL (44, the lamp over its word) · one bar for each bar of the loop, its number chip inside it · LOOP (38). Then four equal control rows.
/// The same tiles as Fourfold's in the same places; row 1 is SPEED on its half, then LENGTH with 62 % of the other half and RUSH with the rest, so that LENGTH's keys are as wide as SPEED's.
func euclideousFillTabOneLayout(box: CGSize, loop: Int, drum: Bool = false) -> EuclideousFillTabV2Layout {
    typealias M = EuclideousFillV2Metrics
    var L = EuclideousFillTabV2Layout(); L.one = true
    let rollH = min(M.oneRollMaxH, max(M.oneRollMinH, M.oneRollShare * box.height)), rowH = max(1, (box.height - rollH - 4 * M.oneRowGap) / 4)
    L.rollH = rollH; L.rowH = rowH; L.cellH = rollH
    L.fillTile = CGRect(x: 0, y: 0, width: M.oneFillW, height: rollH)
    L.loopTile = CGRect(x: box.width - M.oneLoopW, y: 0, width: M.oneLoopW, height: rollH)
    let n = max(1, loop), gap = n >= 16 ? M.oneBarGap16 : M.oneBarGap, x0 = M.oneFillW + M.rollGap, w = max(1, box.width - M.oneFillW - M.oneLoopW - 2 * M.rollGap), barW = max(1, (w - gap * CGFloat(n - 1)) / CGFloat(n))
    L.cellsStrip = CGRect(x: x0, y: 0, width: w, height: rollH)
    L.cells = (0..<n).map { CGRect(x: x0 + CGFloat($0) * (barW + gap), y: 0, width: barW, height: rollH) }
    L.cellHits = L.cells
    let half = max(1, (box.width - M.oneColGap) / 2), colW = max(1, (half - M.oneColGap) / 2)
    L.colW = colW; L.twoColW = half
    func rowY(_ i: Int) -> CGFloat { rollH + M.oneRowGap + CGFloat(i) * (rowH + M.oneRowGap) }
    func tile(_ x: CGFloat, _ r: Int, _ w: CGFloat) -> CGRect { CGRect(x: x, y: rowY(r), width: max(1, w), height: rowH) }
    let x2 = half + M.oneColGap, lengthW = (half - M.oneColGap) * M.oneLengthShare
    L.speed = tile(0, 0, half); L.length = tile(x2, 0, lengthW); L.rush = tile(x2 + lengthW + M.oneColGap, 0, half - lengthW - M.oneColGap)
    L.order = tile(0, 1, half); L.hits = tile(x2, 1, half)
    L.notes = tile(0, 2, half); L.ranks = tile(x2, 2, half)
    L.swell = tile(0, 3, colW); L.roll = tile(colW + M.oneColGap, 3, colW); L.chance = tile(x2, 3, colW)
    let c4 = tile(x2 + colW + M.oneColGap, 3, colW), halfW = (colW - M.breakLandGap) / 2
    L.brk = CGRect(x: c4.minX, y: c4.minY, width: halfW, height: rowH)
    L.land = CGRect(x: c4.minX + halfW + M.breakLandGap, y: c4.minY, width: halfW, height: rowH)
    if drum {      // FILL POOL §3.2, §3.5, as built: row 3 is POOL and LAND, and BREAK has column 4
        let landW = min(EuclideousFillPoolMetrics.landW, max(1, box.width / 4))
        L.pool = tile(0, 2, box.width - landW - M.oneColGap); L.poolLand = tile(box.width - landW, 2, landW)
        L.notes = .zero; L.ranks = .zero; L.land = .zero; L.brk = c4
    }
    return L
}
/// §8.5 a melodic note in a Mini's one-row bar: its rank's row up to 5.5 tall, the note 0.6 shorter, 2.2 at least.
func euclideousFillOneNoteRow(areaHeight: CGFloat, pitchSpan: Int) -> (row: CGFloat, note: CGFloat) {
    typealias M = EuclideousFillV2Metrics
    let row = min(M.oneRankMaxH, areaHeight / CGFloat(max(1, pitchSpan)))
    return (row, max(M.oneNoteMinH, row - M.oneNoteLess))
}

// MARK: - §3.4 the cell's internals (in CELL-LOCAL coordinates)

/// The number chip: inset 2 at each side, 12 tall, 3 above the cell's bottom, radius 3.
func euclideousFillV2CellChip(cellSize: CGSize) -> CGRect { CGRect(x: 2, y: cellSize.height - 3 - 12, width: max(0, cellSize.width - 4), height: 12) }
/// The notes area: from 3.5 below the top to 2 above the number chip.
func euclideousFillV2CellNotesArea(cellSize: CGSize) -> CGRect {
    let chip = euclideousFillV2CellChip(cellSize: cellSize)
    return CGRect(x: 0, y: 3.5, width: cellSize.width, height: max(0, chip.minY - 2 - 3.5))
}
/// The progress line (current bar): 1.5 tall, 0.5 above the bottom, from 3 in, width (cellW − 6) × the bar's elapsed fraction.
func euclideousFillV2CellProgress(cellSize: CGSize, fraction: Double) -> CGRect {
    CGRect(x: 3, y: cellSize.height - 0.5 - 1.5, width: max(0, (cellSize.width - 6) * CGFloat(max(0, min(1, fraction)))), height: 1.5)
}

// MARK: - FILL TWO (2026-12-20) §3.4–§3.8: the two-row roll's internals and looks (pure, so the tests pin them)

/// §3.6 the notes area of a half-height cell: the cell inset 2.5 at top and bottom (24 tall at the reference). The chip and the progress line left the cell (§3.8).
func euclideousFillTwoCellNotesArea(cellSize: CGSize) -> CGRect { CGRect(x: 0, y: 2.5, width: cellSize.width, height: max(0, cellSize.height - 5)) }
/// §3.6 a melodic note's row: at most 3 tall, the note 0.5 shorter than its row, 1.25 at least.
func euclideousFillTwoNoteRow(areaHeight: CGFloat, pitchSpan: Int) -> (row: CGFloat, note: CGFloat) {
    let row = min(3, areaHeight / CGFloat(max(1, pitchSpan)))
    return (row, max(1.25, row - 0.5))
}
/// §3.8 the progress line in a number chip (current bar): 1.25 tall, 0.5 above the chip's bottom, from 1.5 in, (chip width − 3) × the bar's elapsed fraction.
func euclideousFillTwoChipProgress(chipSize: CGSize, fraction: Double) -> CGRect {
    CGRect(x: 1.5, y: chipSize.height - 0.5 - 1.25, width: max(0, (chipSize.width - 3) * CGFloat(max(0, min(1, fraction)))), height: 1.25)
}
/// §3.4 the label's digit and mark, as one centred group: the digit (10 pt heavy — a 12 pt line), 2.5 below it the mark 7 × 2.5.
enum EuclideousFillTwoLabelMetrics { static let digitSize: CGFloat = 10, markGap: CGFloat = 2.5, markW: CGFloat = 7, markH: CGFloat = 2.5, markRadius: CGFloat = 1.25 }

/// §3.6/§3.7 what a cell is, for its row's fill: unlit · lit and this fill's bar this cycle · lit and waiting (lit in both rows, the other fill's cycle).
enum EuclideousFillCellState: Equatable { case unlit, mine, waiting }
func euclideousFillCellState(lit: Bool, owner: Int, fill: Int) -> EuclideousFillCellState { !lit ? .unlit : (owner == fill ? .mine : .waiting) }

/// §3.7 a cell's look. `groundHex` nil ⇒ the ground is lane100 at `groundLane`; `border` = the 1 pt inner border's lane100 opacity (0 = none).
struct EuclideousFillCellLook: Equatable { var groundHex: UInt32? = 0x26282D; var groundLane = 0.0; var border = 0.0 }
func euclideousFillCellLook(_ state: EuclideousFillCellState, fillOn: Bool, current: Bool, sounding: Bool) -> EuclideousFillCellLook {
    let unlit: UInt32 = current ? 0x30333A : 0x26282D
    switch state {
    case .unlit: return EuclideousFillCellLook(groundHex: unlit)
    case .mine where !fillOn, .waiting where !fillOn: return EuclideousFillCellLook(groundHex: unlit, border: 1)   // lit, FILL off: the unlit fill with the border
    case .mine: return sounding ? EuclideousFillCellLook(groundHex: nil, groundLane: 0.24, border: 1) : EuclideousFillCellLook(groundHex: 0x2C2427, border: 1)
    case .waiting: return EuclideousFillCellLook(groundHex: unlit, border: 0.42)
    }
}
/// §3.6 inside a cell: the region tint's lane100 opacity (0 = none) and what a fill note's opacity is multiplied by.
func euclideousFillCellTint(_ state: EuclideousFillCellState, fillOn: Bool) -> (tint: Double, notes: Double) {
    guard fillOn else { return (0, 1) }
    switch state { case .unlit: return (0, 1); case .mine: return (0.14, 1); case .waiting: return (0.07, 0.5) }
}
/// §3.8 a number chip: `chipHex` nil ⇒ lane100 at 30 %.
struct EuclideousFillChipLook: Equatable { var chipHex: UInt32? = 0x33363D; var numberHex: UInt32 = 0x8A909A }
func euclideousFillChipLook(litEither: Bool, fillOn: Bool, current: Bool) -> EuclideousFillChipLook {
    let plain: UInt32 = current ? 0x4A4D57 : 0x33363D
    if !litEither { return EuclideousFillChipLook(chipHex: plain, numberHex: current ? 0xF2F4F7 : 0x8A909A) }
    return EuclideousFillChipLook(chipHex: fillOn ? nil : plain, numberHex: 0xF2F4F7)
}
/// §3.4 a row label. The tile never takes lane colour; the mark does: lane100 when the fill has a bar lit inside the loop, #F2F4F7 while its region
/// sounds, else hollow with a 0.5 pt #4A4D57 inner stroke.
enum EuclideousFillLabelMark: Equatable { case hollow, lane, sounding }
struct EuclideousFillLabelLook: Equatable { var tileHex: UInt32; var digitHex: UInt32; var mark: EuclideousFillLabelMark }
func euclideousFillLabelLook(editing: Bool, hasBars: Bool, sounding: Bool) -> EuclideousFillLabelLook {
    EuclideousFillLabelLook(tileHex: editing ? 0x4A4D57 : 0x2B2E35, digitHex: editing ? 0xF2F4F7 : 0x8A909A, mark: sounding ? .sounding : (hasBars ? .lane : .hollow))
}
// FILL TWO · AMENDMENT 1 (2026-12-20) §2: the row TABS. The digit (14 pt heavy, line height 1), 3 below it the mark 11 × 2.5, the pair centred.
enum EuclideousFillTwoTabMetrics { static let digitSize: CGFloat = 14, markGap: CGFloat = 3, markW: CGFloat = 11, markH: CGFloat = 2.5, markRadius: CGFloat = 1.25, hollowStroke: CGFloat = 0.5 }
/// §2.2/§2.3 a tab's look. EDITING: the tab strip's selected pill — `FourfoldStyle.selectedFill` with `selectedInk` (the tokens, so light mode follows).
/// NOT editing: the value tiles' tile and label tone. Neither takes lane colour on the tile. The mark: lane100 (`markHex` nil) when the fill has a bar lit
/// inside the loop; while its region sounds, the digit's colour on the editing tab and the value tone on the other; with no bars, hollow — a 0.5 pt
/// inner stroke of `markHex`.
struct EuclideousFillTabLook: Equatable { var editing: Bool; var tileHex: UInt32; var digitHex: UInt32; var mark: EuclideousFillLabelMark; var markHex: UInt32? }
func euclideousFillTabLook(editing: Bool, hasBars: Bool, sounding: Bool) -> EuclideousFillTabLook {
    let tile = editing ? FourfoldStyle.selectedFill : EuclideousMixV2FieldLook.groundHex
    let digit = editing ? FourfoldStyle.selectedInk : EuclideousMixV2FieldLook.labelHex
    if sounding { return EuclideousFillTabLook(editing: editing, tileHex: tile, digitHex: digit, mark: .sounding, markHex: editing ? digit : EuclideousMixV2FieldLook.valueHex) }
    if hasBars { return EuclideousFillTabLook(editing: editing, tileHex: tile, digitHex: digit, mark: .lane, markHex: nil) }
    return EuclideousFillTabLook(editing: editing, tileHex: tile, digitHex: digit, mark: .hollow, markHex: editing ? 0x8A909A : 0x4A4D57)
}
/// Does fill `f`'s row have a bar lit INSIDE the loop (§3.4 — a bar lit beyond a shortened loop does not count)?
func euclideousFillHasBars(_ bars: [Bool], loop: Int) -> Bool { bars.prefix(max(0, loop)).contains(true) }

// MARK: FILL TWO §5 VoiceOver

/// §5.1 a cell: "Fill 1, bar 4, on" (+ ", current"); its value when lit: "fill plays" · "waiting" · "skipped".
/// Paul 2026-12-21 — a cell is drawn at `rowDimAlpha` when its row is NOT the edited fill's, unless its fill sounds in it now (playing always shows at full strength).
func euclideousFillTwoCellDim(editedFill: Int, fill: Int, sounding: Bool) -> Bool { editedFill != fill && !sounding }
func euclideousFillTwoCellAX(fill: Int, bar: Int, on: Bool, current: Bool) -> String { "Fill \(fill), bar \(bar + 1), \(on ? "on" : "off")" + (current ? ", current" : "") }
func euclideousFillTwoCellAXValue(_ state: EuclideousFillCellState, skipped: Bool) -> String? {
    switch state { case .unlit: return nil; case .waiting: return "waiting"; case .mine: return skipped ? "skipped" : "fill plays" }
}
/// §5.2 a row label: "Edit fill 1" (selected while it is the fill the controls edit); value "in use" when the fill has a bar lit.
func euclideousFillTwoLabelAX(fill: Int) -> String { "Edit fill \(fill)" }
func euclideousFillTwoLabelAXValue(hasBars: Bool) -> String? { hasBars ? "in use" : nil }
/// AMENDMENT 1 §5.3 — VoiceOver's order through the roll row: tab 1, row 1's cells, tab 2, row 2's cells, FILL, LOOP, then the control rows. Position alone
/// would read FILL (top right) before tab 2, so each element carries this sort priority (higher is read first) inside the FILL block's own container; the
/// control rows keep the default 0 and so follow, in their own reading order.
enum EuclideousFillTwoAXElement: Equatable { case tab(Int), cell(fill: Int, bar: Int), fill, loop }
func euclideousFillTwoAXPriority(_ e: EuclideousFillTwoAXElement) -> Double {
    switch e {
    case .tab(let f): return f == 1 ? 400 : 200
    case .cell(let f, let bar): return (f == 1 ? 399 : 199) - Double(min(max(0, bar), 15))
    case .fill: return 100
    case .loop: return 99
    }
}
/// §5.4 a control's label, prefixed by the shown fill: "Speed, times four" → "Fill 2 speed, times four"; "Fill break, on" → "Fill 2 break, on".
func euclideousFillTwoControlAX(_ built: String, fill: Int) -> String {
    guard fill > 0 else { return built }      // MINI SPLIT §8.1: a Mini's one fill has no number to say
    var rest = built
    if rest.hasPrefix("Fill ") { rest.removeFirst(5) }
    guard let first = rest.first else { return "Fill \(fill)" }
    return "Fill \(fill) " + first.lowercased() + rest.dropFirst()
}

// MARK: - §4.3/§4.4 the controls' inner frames

/// §4.3 — the inset control row: 4 from the leading, trailing and bottom edges, 19 tall.
/// `one` (MINI SPLIT §8.6, a Mini's one-fill tab): the keys run from 18 below the tile's top to 4 above its foot.
func euclideousFillV2SegRow(tileSize: CGSize, one: Bool = !FourfoldFeatures.current.secondFill) -> CGRect {
    typealias M = EuclideousFillV2Metrics
    if one { return CGRect(x: M.segRowInset, y: M.oneKeysTop, width: max(1, tileSize.width - 2 * M.segRowInset), height: max(1, tileSize.height - M.oneKeysTop - M.segRowInset)) }
    let h = M.segRowH + max(0, tileSize.height - M.rowH)      // FOURFOLD MINIS §6.8: a tile taller than Fourfold's 36 gives the height to its buttons
    return CGRect(x: M.segRowInset, y: tileSize.height - M.segRowInset - h, width: max(1, tileSize.width - 2 * M.segRowInset), height: h)
}
/// §4.3 — `count` segments sharing the row's width, 2 apart (row-local x offsets inside the seg row).
func euclideousFillV2SegFrames(row: CGRect, count: Int) -> [CGRect] {
    typealias M = EuclideousFillV2Metrics
    let n = max(1, count)
    let w = max(1, (row.width - M.segGap * CGFloat(n - 1)) / CGFloat(n))
    return (0..<n).map { CGRect(x: row.minX + CGFloat($0) * (w + M.segGap), y: row.minY, width: w, height: row.height) }
}
/// §4.4 — a stepper's − / value / + inside the row (RANKS passes 22-wide buttons, the rest 20).
func euclideousFillV2StepperFrames(row: CGRect, buttonW: CGFloat = EuclideousFillV2Metrics.stepBtnW) -> (minus: CGRect, value: CGRect, plus: CGRect) {
    typealias M = EuclideousFillV2Metrics
    let minus = CGRect(x: row.minX, y: row.minY, width: buttonW, height: row.height)
    let plus = CGRect(x: row.maxX - buttonW, y: row.minY, width: buttonW, height: row.height)
    let value = CGRect(x: minus.maxX + M.segGap, y: row.minY, width: max(1, plus.minX - minus.maxX - 2 * M.segGap), height: row.height)
    return (minus, value, plus)
}
/// §4.3/§4.4 — RANKS's row: two 28-wide shape segments (2 apart), sp3, then the stepper in the rest (22-wide buttons).
func euclideousFillV2RanksFrames(row: CGRect) -> (climb: CGRect, arch: CGRect, minus: CGRect, value: CGRect, plus: CGRect) {
    typealias M = EuclideousFillV2Metrics
    let climb = CGRect(x: row.minX, y: row.minY, width: M.shapeSegW, height: row.height)
    let arch = CGRect(x: climb.maxX + M.segGap, y: row.minY, width: M.shapeSegW, height: row.height)
    let rest = CGRect(x: arch.maxX + M.ranksShapeGap, y: row.minY, width: max(1, row.maxX - arch.maxX - M.ranksShapeGap), height: row.height)
    let s = euclideousFillV2StepperFrames(row: rest, buttonW: M.ranksStepBtnW)
    return (climb, arch, s.minus, s.value, s.plus)
}

// MARK: - the controls' identity, values, texts and neutrality (§4.3/§4.4/§5)

/// The six segmented controls. SPEED/LENGTH/HITS/NOTES label segments; ORDER draws glyphs; RANKS's shapes are their own pair.
enum EuclideousFillV2Seg: CaseIterable {
    case speed, length, order, hits, notes
    var label: String { switch self { case .speed: return "SPEED"; case .length: return "LENGTH"; case .order: return "ORDER"; case .hits: return "HITS"; case .notes: return "NOTES" } }
    var count: Int { switch self { case .speed: return 5; case .length: return 3; case .order: return 5; case .hits: return 4; case .notes: return 5 } }
    /// §4.3 the segment labels (ORDER's are glyphs — these are its VoiceOver names).
    var segTexts: [String] {
        switch self {
        case .speed: return ["\u{00D7}\u{00BD}", "\u{00D7}1", "\u{00D7}1\u{00BD}", "\u{00D7}2", "\u{00D7}4"]
        case .length: return ["\u{00BC}", "\u{00BD}", "BAR"]
        case .order: return ["FWD", "REV", "BOUNCE", "SHUFFLE", "STUTTER"]
        case .hits: return ["KEEP", "ALL", "FLIP", "BUILD"]
        case .notes: return ["RIFF", "FLAT", "PEDAL", "OCT", "CHORD"]
        }
    }
    var textSize: CGFloat { self == .notes ? 6.5 : 7.5 }   // §4.3: NOTES 6.5 pt, the rest 7.5
    /// §8.2 spoken segment names.
    var spoken: [String] {
        switch self {
        case .speed: return ["times one half", "times one", "times one and a half", "times two", "times four"]
        case .length: return ["quarter", "half", "bar"]
        case .order: return ["forward", "reverse", "bounce", "shuffle", "stutter"]
        case .hits: return ["keep", "all", "flip", "build"]
        case .notes: return ["riff", "flat", "pedal", "octave", "chord"]
        }
    }
    var spokenGroup: String { switch self { case .speed: return "Speed"; case .length: return "Length"; case .order: return "Order"; case .hits: return "Hits"; case .notes: return "Notes" } }
}

/// The selected index of a segmented control (leading → trailing, §4.3's orders).
func euclideousFillV2SegIndex(_ s: EuclideousFillV2Seg, _ line: EuclidLine) -> Int {
    switch s {
    case .speed: return line.fillSpeedResolved
    case .length: return 2 - line.fillLengthResolved                                  // stored 0=BAR,1=½,2=¼ → leading ¼
    case .order: switch line.fillOrderResolved { case .fwd: return 0; case .rev: return 1; case .bounce: return 2; case .shuffle: return 3; case .stutter: return 4 }
    case .hits: switch line.fillHitsResolved { case .keep: return 0; case .all: return 1; case .flip: return 2; case .build: return 3 }
    case .notes: switch line.fillNotesResolved { case .riff: return 0; case .flat: return 1; case .pedal: return 2; case .oct: return 3; case .chord: return 4 }
    }
}
/// Write a tapped segment back (the ONE setter; a tap on the selected segment is a no-op — the caller checks).
func euclideousFillV2SegSet(_ s: EuclideousFillV2Seg, _ idx: Int, _ line: inout EuclidLine) {
    let i = max(0, min(s.count - 1, idx))
    switch s {
    case .speed: line.fillSpeed = UInt8(i)
    case .length: line.fillLength = UInt8(2 - i)
    case .order: line.fillOrder = [EuclideousFillOrder.fwd, .rev, .bounce, .shuffle, .stutter][i]; line.fillReverse = nil
    case .hits: line.fillHits = [EuclideousFillHits.keep, .all, .flip, .build][i]
    case .notes: line.fillNotes = [EuclideousFillNotes.riff, .flat, .pedal, .oct, .chord][i]
    }
}
/// §5.1 — is the SELECTED segment a NEUTRAL value (grey #4A4D57, no lane colour)? LENGTH always is (it says where, not how).
func euclideousFillV2SegIsNeutral(_ s: EuclideousFillV2Seg, index: Int) -> Bool {
    switch s {
    case .speed: return index == 1          // ×1
    case .length: return true
    case .order: return index == 0          // FWD
    case .hits: return index == 0           // KEEP
    case .notes: return index == 0          // RIFF
    }
}

/// The four steppers. Ranges and labels per §4.4; the default is the double-tap reset's target.
enum EuclideousFillV2Step: CaseIterable {
    case ranks, swell, roll, chance
    var label: String { switch self { case .ranks: return "RANKS"; case .swell: return "SWELL"; case .roll: return "ROLL"; case .chance: return "CHANCE" } }
    var range: ClosedRange<Int> { switch self { case .ranks: return -7...7; case .swell: return -3...3; case .roll: return 0...4; case .chance: return 0...3 } }
    var defaultValue: Int { switch self { case .ranks, .swell, .roll: return 0; case .chance: return 3 } }
    var spokenName: String { switch self { case .ranks: return "Fill ranks"; case .swell: return "Fill swell"; case .roll: return "Fill roll"; case .chance: return "Fill chance" } }
}
private let euclideousFillV2ChanceSteps = [25, 50, 75, 100]

func euclideousFillV2StepValue(_ f: EuclideousFillV2Step, _ line: EuclidLine) -> Int {
    switch f {
    case .ranks: return line.fillRanksResolved
    case .swell: return line.fillSwellResolved
    case .roll: return line.fillRollResolved
    case .chance: return euclideousFillV2ChanceSteps.firstIndex(of: line.fillChanceResolved) ?? 3
    }
}
func euclideousFillV2StepSet(_ f: EuclideousFillV2Step, _ v: Int, _ line: inout EuclidLine) {
    let c = max(f.range.lowerBound, min(f.range.upperBound, v))
    switch f {
    case .ranks: line.fillRanks = Int8(c)
    case .swell: line.fillSwell = Int8(c)
    case .roll: line.fillRoll = UInt8(c)
    case .chance: line.fillChance = UInt8(euclideousFillV2ChanceSteps[c])
    }
}
/// §4.4 the value text ("−3"…"+3", "OFF"/"1"…"4", "25%"…"100%"; U+2212 minus).
func euclideousFillV2StepText(_ f: EuclideousFillV2Step, _ line: EuclidLine) -> String {
    let v = euclideousFillV2StepValue(f, line)
    switch f {
    case .ranks, .swell: return v == 0 ? "0" : (v > 0 ? "+\(v)" : "\u{2212}\(abs(v))")
    case .roll: return v == 0 ? "OFF" : "\(v)"
    case .chance: return "\(euclideousFillV2ChanceSteps[v])%"
    }
}
/// §5.2 — the value box at its NEUTRAL value draws plain (#22242A / #C9CDD5); otherwise lane colour.
func euclideousFillV2StepIsNeutral(_ f: EuclideousFillV2Step, _ line: EuclidLine) -> Bool { euclideousFillV2StepValue(f, line) == f.defaultValue }

/// §5.1 — RANKS's shape segments draw the NEUTRAL selected look while RANKS is 0.
func euclideousFillV2ShapeIsNeutral(_ line: EuclidLine) -> Bool { line.fillRanksResolved == 0 }

// MARK: - §4.3 the ORDER / RANKS glyph paths (a 24-unit box; FWD/REV/BOUNCE reuse EUCLID's own direction icons in the view)

/// SHUFFLE / STUTTER / CLIMB / ARCH as 24-box path commands: (move-to, line-to…) tuples a Shape scales. FWD and REV also
/// provided for completeness (the view prefers `RiffDirectionIcon` where it exists, per the spec's reuse clause).
enum EuclideousFillV2Glyph {
    case fwd, rev, shuffle, stutter, climb, arch
    /// Each subpath as its points (in the 24-unit box); straight-line polylines only.
    var subpaths: [[CGPoint]] {
        switch self {
        case .fwd: return [[CGPoint(x: 5, y: 12), CGPoint(x: 19, y: 12)], [CGPoint(x: 13, y: 6), CGPoint(x: 19, y: 12), CGPoint(x: 13, y: 18)]]
        case .rev: return [[CGPoint(x: 19, y: 12), CGPoint(x: 5, y: 12)], [CGPoint(x: 11, y: 6), CGPoint(x: 5, y: 12), CGPoint(x: 11, y: 18)]]
        case .shuffle: return [[CGPoint(x: 4, y: 7), CGPoint(x: 8, y: 7), CGPoint(x: 16, y: 17), CGPoint(x: 20, y: 17)],
                               [CGPoint(x: 17, y: 14), CGPoint(x: 20, y: 17), CGPoint(x: 17, y: 20)],
                               [CGPoint(x: 4, y: 17), CGPoint(x: 8, y: 17), CGPoint(x: 10.5, y: 14)],
                               [CGPoint(x: 13.5, y: 10), CGPoint(x: 16, y: 7), CGPoint(x: 20, y: 7)],
                               [CGPoint(x: 17, y: 4), CGPoint(x: 20, y: 7), CGPoint(x: 17, y: 10)]]
        case .stutter: return [[CGPoint(x: 6, y: 6), CGPoint(x: 6, y: 18)], [CGPoint(x: 12, y: 6), CGPoint(x: 12, y: 18)], [CGPoint(x: 18, y: 6), CGPoint(x: 18, y: 18)]]
        case .climb: return [[CGPoint(x: 4, y: 18), CGPoint(x: 20, y: 6)], [CGPoint(x: 13, y: 6), CGPoint(x: 20, y: 6), CGPoint(x: 20, y: 13)]]
        case .arch: return [[CGPoint(x: 3, y: 18), CGPoint(x: 12, y: 6), CGPoint(x: 21, y: 18)]]
        }
    }
}

// MARK: - §8 VoiceOver

func euclideousFillV2CellAX(bar: Int, on: Bool, current: Bool, plays: Bool?) -> String {
    var s = "Fill bar \(bar + 1), \(on ? "on" : "off")" + (current ? ", current" : "")
    if on, let p = plays { s += p ? ", fill plays" : ", skipped" }   // §8.1 the hint-free value when the bar is lit
    return s
}
func euclideousFillV2SegAX(_ s: EuclideousFillV2Seg, index: Int) -> String { "\(s.spokenGroup), \(s.spoken[max(0, min(s.spoken.count - 1, index))])" }
func euclideousFillV2StepAX(_ f: EuclideousFillV2Step, _ line: EuclidLine) -> String {
    let v = euclideousFillV2StepValue(f, line)
    switch f {
    case .ranks, .swell:
        let words = ["zero", "one", "two", "three", "four", "five", "six", "seven"]
        let w = words[min(words.count - 1, abs(v))]
        return "\(f.spokenName), \(v == 0 ? "zero" : (v > 0 ? "plus \(w)" : "minus \(w)"))"
    case .roll: return "\(f.spokenName), \(v == 0 ? "off" : "\(v)")"
    case .chance: return "\(f.spokenName), \(euclideousFillV2ChanceSteps[v]) percent"
    }
}
func euclideousFillV2ToggleAX(_ which: String, on: Bool) -> String { "Fill \(which), \(on ? "on" : "off")" }   // rush / break / land
func euclideousFillV2LoopAX(_ loop: Int) -> String { "Fill loop, \(loop) bars" }
func euclideousFillV2ShapeAX(climb: Bool) -> String { "Fill shape, \(climb ? "climb" : "arch")" }

// MARK: - FILL · DRUMS ferry (Paul 2026-12-04) §3 — the DRUM-lane tab (ORDER → drum move, DRUMS toggles, 3RD note, LAND +note).
// Pure layer only (test target): texts, indices, frames, neutrality, VoiceOver. DRUM lanes replace §4.3's ORDER + row 3
// (NOTES/RANKS); the other controls (SPEED/LENGTH/HITS/SWELL/ROLL/CHANCE/BREAK/LAND) stay. MELODIC/KIT keep FILL TAB V2.

/// §3.2 ORDER on a DRUM lane: how the fill moves between the lit drums. Text segments (like HITS), not glyphs.
let euclideousFillDrumOrderTexts = ["RUN", "ALT", "GAPS", "SHUF", "STUT"]   // SHUFFLE/STUTTER abbreviated to fit 5 text segments
let euclideousFillDrumOrderSpoken = ["run", "alternate", "gaps", "shuffle", "stutter"]
let euclideousFillDrumOrderCases: [EuclideousFillDrumOrder] = [.run, .alt, .gaps, .shuffle, .stutter]
func euclideousFillDrumOrderIndex(_ o: EuclideousFillDrumOrder) -> Int { euclideousFillDrumOrderCases.firstIndex(of: o) ?? 0 }
func euclideousFillDrumOrderAt(_ i: Int) -> EuclideousFillDrumOrder { euclideousFillDrumOrderCases[max(0, min(euclideousFillDrumOrderCases.count - 1, i))] }
/// §5.1 — RUN (index 0) is the neutral drum order (draws grey, no lane colour), like FWD/KEEP.
func euclideousFillDrumOrderIsNeutral(_ i: Int) -> Bool { i == 0 }
/// §3.2 — ORDER is INERT (whole tile dims, taps do nothing) when fewer than two drums are lit (one drum ⇒ order has no meaning, §6.5).
func euclideousFillDrumOrderInert(_ set: EuclideousFillDrumSet) -> Bool { euclideousFillLitCount(set) < 2 }

/// §3.3 DRUMS — the three combinable drum toggles, drawn leading→trailing MAIN · 2ND · 3RD in a shared seg row.
enum EuclideousFillDrumToggle: Int, CaseIterable { case main = 0, second = 1, third = 2
    var label: String { switch self { case .main: return "MAIN"; case .second: return "2ND"; case .third: return "3RD" } }
    var kind: EuclideousFillDrumKind { switch self { case .main: return .main; case .second: return .second; case .third: return .third } }
    var bit: EuclideousFillDrumSet { switch self { case .main: return .main; case .second: return .second; case .third: return .third } }
}
/// The drum note each toggle displays: MAIN = the lane's drum note, 2ND = its swap note, 3RD = the fill-only third. Read-only for MAIN/2ND (set elsewhere); 3RD is edited in its own field.
func euclideousFillDrumToggleNote(_ t: EuclideousFillDrumToggle, line: EuclidLine, lane: Int, template: String? = nil) -> Int {
    switch t { case .main: return Int(euclideousDrumNote(line, lane: lane)); case .second: return Int(euclideousDrumStackDisplayNote(line: line, lane: lane, template: template)); case .third: return Int(line.fillThirdResolved) }   // DRUM POOL §6.1: 2ND shows the §2.3 note (template-aware, Paul 2026-12-06)
}
/// Toggle a drum bit (§1.2: the set may go empty here; `fillDrumsResolved` then reads MAIN — the UI shows MAIN lit again).
func euclideousFillDrumToggleSet(_ t: EuclideousFillDrumToggle, _ line: inout EuclidLine) {
    var s = line.fillDrumsResolved
    if s.contains(t.bit) { s.remove(t.bit) } else { s.insert(t.bit) }
    line.fillDrums = s.isEmpty ? nil : s   // empty ⇒ nil ⇒ resolves to MAIN (stored compactly, §1.2)
}
/// §8 VoiceOver for a drum toggle: "Main drum, on, note 36" etc.
func euclideousFillDrumToggleAX(_ t: EuclideousFillDrumToggle, lit: Bool, noteName: String) -> String {
    "\(t == .main ? "Main" : (t == .second ? "Second" : "Third")) drum, \(lit ? "on" : "off"), \(noteName)"
}
func euclideousFillDrumOrderAX(index i: Int) -> String { "Fill order, \(euclideousFillDrumOrderSpoken[max(0, min(euclideousFillDrumOrderSpoken.count - 1, i))])" }
