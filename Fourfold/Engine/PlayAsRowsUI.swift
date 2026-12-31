//  PlayAsRowsUI.swift — PLAY AS ROWS ferry (2026-11-11): the NOTES tab's layout (§5, §6) and the pop-up tile pictures (§7), as PURE functions of the content size. The tab is seven rows — RANKS · WHEN RIFF · ORDER · VOICES · SPREAD ·
//  BASS · EMIT+OCT — 28 tall, sp6 apart (§5.2: 7×28 + 6×6 = 232 ≤ the 233 content area, so they fit at both references). The × mode (§6.5) grows the RANKS row to tiles + 2ND + 3RD (92) and pushes the rows below past the card's bottom,
//  where they are hidden, not compressed. Frames are in the tab's content coordinates; the views draw the row content (labels, chips, tiles) inside these frames. Testable in FourfoldTests (Foundation + CoreGraphics only).

import CoreGraphics

// Amendment 1 (2026-11-13) §A10: seven rows — RANKS · WHEN RIFF · ORDER · VOICES · SPREAD · BASS · EMIT+OCT — 28 tall, 5 apart (7×28 + 6×5 = 226 ≤ the ≈229 content area), label column 55. The × mode is gone (§A2.4): the RANKS row is
// just the eight tiles + a REPEAT button, and counts/timings are edited in the REPEAT pop-up (§A3), so no row ever grows the card or is hidden. Frames are in the tab's content coordinates.
struct EuclideousPlayAsRowsLayout: Equatable {
    static let rowH: CGFloat = 28, gap: CGFloat = 5, subGap: CGFloat = 4
    static let labelW: CGFloat = 55, chanceW: CGFloat = 88
    static let tile: CGFloat = 26, tileGap: CGFloat = 3          // §A2.2: 26 pt TALL tiles, 3 apart (amend 3 §C1.3 widens them to fill; height stays 26)
    static let bassSwitchW: CGFloat = 30, bassPillW: CGFloat = 44

    var rowHeight: CGFloat = Self.rowH              // a row's own height: `rowH`, and more in a Mini whose box has room to spare
    var content: CGRect = .zero
    var ranks: CGRect = .zero                       // the RANKS row
    var rankLabel: CGRect = .zero                   // amend 3 §C1.1: the RANKS button in the label column
    var rankTiles: [CGRect] = []                    // the eight 1…8 tiles — amend 3 §C1.3: they fill from the label column to the row's end (REPEAT removed)
    var whenRow: CGRect = .zero, orderRow: CGRect = .zero, voicesRow: CGRect = .zero, spreadRow: CGRect = .zero, bassRow: CGRect = .zero, emitRow: CGRect = .zero
    var fits: Bool = true

    /// A row's label column (the leading `labelW`) in its own coordinates offset by the row's origin.
    static func labelFrame(_ row: CGRect) -> CGRect { CGRect(x: row.minX, y: row.minY, width: labelW, height: row.height) }
    /// The control area after the label.
    static func controlFrame(_ row: CGRect, trailingInset: CGFloat = 0) -> CGRect {
        CGRect(x: row.minX + labelW + subGap, y: row.minY, width: max(1, row.width - labelW - subGap - trailingInset), height: row.height)
    }
}

/// §A10: the NOTES tab's seven row frames. No × mode (Amendment 1 §A2.4), so nothing is hidden and every row is present. `fits` is false only if the seven rows overflow `contentAreaH` (the page scales rather than reflows, so at
/// the reference they fit; the flag is for reporting).
/// `grow` (FOURFOLD MINIS §6.8): height to spare goes to the rows, seven tenths of it, and to the gaps between them. Fourfold's rows stay 28, 5 apart, at every size.
/// `emit` (MINI MELODIC 2 §8.1): the EMIT and OCT row. Where it isn't drawn (Mini Melodic has both on EUCLID) there are six rows, which share its height.
/// `split` (MINI SPLIT §4.4): STACK in an open lane: six equal rows, 5 apart, labels 52 wide; PLAY STACK, 44 wide, at the trailing end of the last three, 6 from them and as tall as all three.
func euclideousPlayAsRowsSplitLayout(contentAreaH: CGFloat, fullWidth: CGFloat) -> (rows: EuclideousPlayAsRowsLayout, play: CGRect) {
    typealias L = EuclideousPlayAsRowsLayout
    let w = max(1, fullWidth), h = max(1, (contentAreaH - 5 * L.gap) / 6), short = max(1, w - EuclideousSplitTabMetrics.playW - EuclideousSplitTabMetrics.stackPlayGap)
    var out = L(rowHeight: h, content: CGRect(x: 0, y: 0, width: w, height: contentAreaH))
    func row(_ i: Int, _ width: CGFloat) -> CGRect { CGRect(x: 0, y: CGFloat(i) * (h + L.gap), width: width, height: h) }
    out.ranks = row(0, w); out.rankLabel = CGRect(x: 0, y: 0, width: EuclideousSplitTabMetrics.stackLabelW, height: h)
    let x0 = EuclideousSplitTabMetrics.stackLabelW + L.subGap, tw = max(1, (w - x0 - 7 * L.tileGap) / 8)
    out.rankTiles = (0..<8).map { CGRect(x: x0 + CGFloat($0) * (tw + L.tileGap), y: 1, width: tw, height: max(1, h - 2)) }
    out.whenRow = row(1, w); out.orderRow = row(2, w); out.voicesRow = row(3, short); out.spreadRow = row(4, short); out.bassRow = row(5, short)
    out.fits = h >= L.rowH - 0.001
    return (out, CGRect(x: w - EuclideousSplitTabMetrics.playW, y: out.voicesRow.minY, width: EuclideousSplitTabMetrics.playW, height: out.bassRow.maxY - out.voicesRow.minY))
}
/// MINI SPLIT §4.3 to §4.5: the open lane's own sizes.
enum EuclideousSplitTabMetrics {
    static let playW: CGFloat = 44, stackPlayGap: CGFloat = 6, stackLabelW: CGFloat = 52
    /// RIFF: rows 5 apart, the last two 23.5 % of the height between 42 and 60; the walk 8 after PLAY RIFF, its columns up to 40 wide, cells 1.6 apart, the numbers in the bottom 14. The source label under PLAY RIFF (Paul 2026-12-31).
    static let rowGap: CGFloat = 5, bandShare: CGFloat = 0.235, bandMin: CGFloat = 42, bandMax: CGFloat = 60, walkGap: CGFloat = 8, walkColumnMax: CGFloat = 40, walkCellGap: CGFloat = 1.6, numbersH: CGFloat = 14, sourceH: CGFloat = 20
    static let directionShare: CGFloat = 0.305, directionMax: CGFloat = 118, strideShare: CGFloat = 0.185, strideMin: CGFloat = 54, tileGap: CGFloat = 4
    /// VEL and GATE: the block, 6, its grid button 44 tall; PLAY in the block's header, 26 tall and up to 90 wide to the touch.
    static let velButtonGap: CGFloat = 6, velButtonH: CGFloat = 44, velPlay = CGSize(width: 90, height: 26)
}
/// MINI SPLIT §4.3 RIFF in an open lane, W × H.
struct EuclideousSplitRiffLayout: Equatable {
    var play: CGRect, source: CGRect, walk: CGRect, directions: CGRect, every: CGRect, stride: CGRect, steppers: [CGRect]
    /// The walk's own sizes, in the painter's words (`riffDrawWalk`).
    var walkCell: CGFloat
    static func directionKey(_ d: CGRect) -> CGSize { CGSize(width: (d.width - 6 - 4) / 3, height: d.height - 6) }
}
func euclideousSplitRiffLayout(width W: CGFloat, height H: CGFloat) -> EuclideousSplitRiffLayout {
    typealias M = EuclideousSplitTabMetrics
    let band = min(M.bandMax, max(M.bandMin, M.bandShare * H)), first = max(1, H - 2 * band - 2 * M.rowGap), y2 = first + M.rowGap, y3 = y2 + band + M.rowGap
    let dw = min(M.directionMax, M.directionShare * W), sw = max(M.strideMin, M.strideShare * W), ew = max(1, W - dw - sw - 2 * M.tileGap), cell = max(1, (W - 3 * M.tileGap) / 4)
    return EuclideousSplitRiffLayout(play: CGRect(x: 0, y: 0, width: M.playW, height: max(1, first - M.sourceH)), source: CGRect(x: 0, y: first - M.sourceH, width: M.playW, height: M.sourceH),
                                     walk: CGRect(x: M.playW + M.walkGap, y: 0, width: max(1, W - M.playW - M.walkGap), height: first),
                                     directions: CGRect(x: 0, y: y2, width: dw, height: band), every: CGRect(x: dw + M.tileGap, y: y2, width: ew, height: band), stride: CGRect(x: W - sw, y: y2, width: sw, height: band),
                                     steppers: (0..<4).map { CGRect(x: CGFloat($0) * (cell + M.tileGap), y: y3, width: cell, height: band) },
                                     walkCell: max(1, (first - M.numbersH - 2 - 7 * M.walkCellGap) / 8))
}
func euclideousPlayAsRowsLayout(contentAreaH: CGFloat, fullWidth: CGFloat, grow: Bool = FourfoldProduct.current.isMini, emit: Bool = FourfoldFeatures.current.partRowsOnTabs) -> EuclideousPlayAsRowsLayout {
    typealias L = EuclideousPlayAsRowsLayout
    let rows: CGFloat = emit ? 7 : 6
    let spare = grow ? max(0, contentAreaH - rows * L.rowH - (rows - 1) * L.gap) : 0
    let rowH = L.rowH + 0.7 * spare / rows, gap = L.gap + 0.3 * spare / (rows - 1), tileH = L.tile + rowH - L.rowH
    let w = max(1, fullWidth)
    var out = EuclideousPlayAsRowsLayout(rowHeight: rowH, content: CGRect(x: 0, y: 0, width: w, height: contentAreaH))

    // RANKS row (amend 3 §C1): the RANKS button in the label column, then eight tiles that FILL to the row's end (no REPEAT). Tiles 26 TALL, centred; width grows to fill, gap 3 unchanged.
    out.ranks = CGRect(x: 0, y: 0, width: w, height: rowH)
    out.rankLabel = CGRect(x: 0, y: 0, width: L.labelW, height: rowH)
    let tilesX = L.labelW + L.subGap
    let tileY = (rowH - tileH) / 2
    let tileW = max(1, (w - tilesX - CGFloat(7) * L.tileGap) / 8)   // §C1.3: fill from the label column to w
    var tiles: [CGRect] = []
    for i in 0..<8 { tiles.append(CGRect(x: tilesX + CGFloat(i) * (tileW + L.tileGap), y: tileY, width: tileW, height: tileH)) }
    out.rankTiles = tiles

    // The six rows below, 28 tall, 5 apart.
    var y: CGFloat = rowH
    func nextRow() -> CGRect { y += gap; let r = CGRect(x: 0, y: y, width: w, height: rowH); y += rowH; return r }
    out.whenRow = nextRow(); out.orderRow = nextRow(); out.voicesRow = nextRow()
    out.spreadRow = nextRow(); out.bassRow = nextRow(); out.emitRow = emit ? nextRow() : .zero
    out.fits = (rows * L.rowH + (rows - 1) * L.gap) <= contentAreaH + 0.5
    return out
}

// MARK: - Amendment 1 §A3 — the REPEAT pop-up's grid (card-body scoped)

/// §B3.1 (PLAY AS ROWS amend 2, replaces §A3.2): the REPEAT pop-up grid — a label column (`labelW`) then eight equal rank columns 4 apart, each cell `cellH` (26) tall. The pop-up body is `bodyW × bodyH` (the card's tab-body size less the
/// pop-up's own 6 pt inset + title + PASS band). Rows top→bottom: header (rank numbers), ONCE, DOUBLE, RETURN, PEDAL. At the references ch = 221 / 221.67 and the grid needs 30 + 5·(26+4) + 8 + 26 = 214 — it fits (§B3.3). The frames are in the
/// grid's own coordinates (the view offsets the whole grid below the title). `pass`/`passLabel` is the §B3.2 PASS band under a divider.
struct EuclideousRepeatPopupLayout: Equatable {
    static let labelW: CGFloat = 48, colGap: CGFloat = 4, cellH: CGFloat = 26, rowGap: CGFloat = 4   // §B3.1: 26 tall (was 32)
    static let titleH: CGFloat = 30, passH: CGFloat = 26, dividerGap: CGFloat = 8
    var gridLabel: [CGRect] = []       // the five row labels (header has none → index 0 unused/zero)
    var cells: [[CGRect]] = []         // [row 0…4][rank 0…7]; row 0 header, 1 ONCE, 2 DOUBLE, 3 RETURN, 4 PEDAL
    var passLabel: CGRect = .zero
    var passArea: CGRect = .zero
    var divider: CGRect = .zero
}

/// `fit` (MINI SPLIT): in a body too short for it the five rows give up what is missing, equally; without it, and in every body that holds the grid, the rows are 26.
func euclideousRepeatPopupLayout(bodyW: CGFloat, bodyH: CGFloat, fit: Bool = false) -> EuclideousRepeatPopupLayout {
    typealias R = EuclideousRepeatPopupLayout
    let cellH = fit ? max(1, min(R.cellH, (bodyH - R.titleH - R.dividerGap - R.passH) / 5 - R.rowGap)) : R.cellH
    var out = EuclideousRepeatPopupLayout()
    let w = max(1, bodyW)
    let colsX = R.labelW + R.colGap
    let colW = max(1, (w - colsX - 7 * R.colGap) / 8)
    var y = R.titleH
    for row in 0..<5 {
        var rowCells: [CGRect] = []
        for c in 0..<8 { rowCells.append(CGRect(x: colsX + CGFloat(c) * (colW + R.colGap), y: y, width: colW, height: cellH)) }
        out.cells.append(rowCells)
        out.gridLabel.append(CGRect(x: 0, y: y, width: R.labelW, height: cellH))
        y += cellH + R.rowGap
    }
    out.divider = CGRect(x: 0, y: y + R.dividerGap / 2, width: w, height: 1)
    let passY = y + R.dividerGap
    out.passLabel = CGRect(x: 0, y: passY, width: R.labelW, height: R.passH)
    out.passArea = CGRect(x: colsX, y: passY, width: max(1, w - colsX), height: R.passH)
    return out
}

// (PLAY AS ROWS amend 2 §B3: `euclideousRepeatCellLive` is retired — a role column is simply editable when its rank is lit; an unlit column's four cells were dead #131518 — since amend 3 §C2.2 they are live #1E2025; KIT CARD AND RANK ROLES §10.1 keeps that.)

// MARK: - §7 the row pop-ups' tile pictures (no numbers on any picture)

/// §7.1: the ORDER pop-up's tiles, in order (four columns: UP, DOWN, BOUNCE, SHUFFLE, OUTSIDE IN, INSIDE OUT, AS ADDED).
let euclideousOrderTileOrder: [EuclideousOrderMode] = [.up, .down, .bounce, .shuffle, .outsideIn, .insideOut, .asAdded]
/// §7.1: a tile's picture — dots on four faint lines (the bottom line lowest = level 1), at these levels left to right. The view places dot i at x = (i + 0.5) / count, y from `level` (1 = bottom, 4 = top).
func euclideousOrderTileLevels(_ m: EuclideousOrderMode) -> [Int] {
    switch m {
    case .up:        return [1, 2, 3, 4, 1, 2]
    case .down:      return [4, 3, 2, 1, 4, 3]
    case .bounce:    return [1, 2, 3, 4, 3, 2]
    case .shuffle:   return [3, 1, 4, 2, 4, 1]
    case .outsideIn: return [1, 4, 2, 3, 1, 4]
    case .insideOut: return [3, 2, 4, 1, 3, 2]
    case .asAdded:   return [2, 4, 1, 3]
    }
}
/// §7.2: the VOICES pop-up's tiles, in order (1, 2, 3, ALL, GROW).
let euclideousVoicesTileOrder: [EuclideousVoicesMode] = [.one, .two, .three, .all, .grow]
/// §7.2: a tile's picture as columns, each a stack of four dots with the lowest `n` lit (so the view draws four dots per column and fills the bottom `n`). 1/2/3/ALL are one column lit 1/2/3/4; GROW is four columns lit 1, 2, 3, 4.
func euclideousVoicesTileColumns(_ m: EuclideousVoicesMode) -> [Int] {
    switch m {
    case .one:   return [1]
    case .two:   return [2]
    case .three: return [3]
    case .all:   return [4]
    case .grow:  return [1, 2, 3, 4]
    }
}
/// §7.3: the SPREAD pop-up's tiles, in order (TOGETHER, STRUM, RUN).
let euclideousSpreadTileOrder: [EuclideousSpreadMode] = [.together, .strum, .run]
/// §7.3: three dots' (x, y) positions in the unit square (x left→right = time, y top). TOGETHER stacks them on one beat (x 0.5), STRUM steps each a little later, RUN spreads them across the tile.
func euclideousSpreadTileDots(_ m: EuclideousSpreadMode) -> [(x: Double, y: Double)] {
    switch m {
    case .together: return [(0.5, 0.25), (0.5, 0.5), (0.5, 0.75)]
    case .strum:    return [(0.35, 0.25), (0.5, 0.5), (0.65, 0.75)]
    case .run:      return [(0.2, 0.5), (0.5, 0.5), (0.8, 0.5)]
    }
}

// MARK: - §9 VoiceOver / value text

func euclideousOrderModeName(_ m: EuclideousOrderMode) -> String { m.rawValue }
func euclideousVoicesModeName(_ m: EuclideousVoicesMode) -> String { m == .one ? "1" : m == .two ? "2" : m == .three ? "3" : m.rawValue }
func euclideousSpreadModeName(_ m: EuclideousSpreadMode) -> String { m.rawValue }
/// §5.4: the SHIFT button's value text — the start, or (with drift on) start and step ("1 · +1").
func euclideousShiftValueText(start: Int, driftOn: Bool, step: Int) -> String { driftOn ? "\(start) · \(step >= 0 ? "+" : "")\(step)" : "\(start)" }

// MARK: - Amendment 1 (2026-11-13) §A1 — the ONE selection colour rule (the whole NOTES tab + its pop-ups)

/// §A1: a selected control's FILL — either the lane accent (A1.1) or a fixed hex (A1.2/A1.4). The lane colour is applied at draw time; the pure rule only says WHICH.
enum EuclideousNotesSelFill: Equatable { case lane; case hex(UInt32) }

/// §A1: fill + label colour + the lane-colour outline for any control on the NOTES tab, from (selected, switched on, playing). The one rule §A1.5 demands every control use.
struct EuclideousNotesSelLook: Equatable {
    var fill: EuclideousNotesSelFill
    var labelHex: UInt32
    var laneOutline: Bool   // §A1.3: the 1 pt lane-colour outline — only the control playing now (callers pass playing only for that one)
}

/// §A1.1-§A1.5: ONE function. Selected + on ⇒ lane fill, #1B1D22 ink (A1.1). Selected + off ⇒ #33363D, #AAB0BA (A1.4, "idle-selected" — e.g. BASS's chosen mode while its switch is off). Unselected ⇒ #24262C, #8D939D (A1.2);
/// a segment control draws "no fill" over its #24262C container, which is identical. The lane outline is drawn only when `playing` (A1.3).
func euclideousNotesSelLook(selected: Bool, switchedOn: Bool, playing: Bool) -> EuclideousNotesSelLook {
    let look: EuclideousNotesSelLook
    if selected && switchedOn {
        look = EuclideousNotesSelLook(fill: .lane, labelHex: 0x1B1D22, laneOutline: playing)          // A1.1
    } else if selected {
        look = EuclideousNotesSelLook(fill: .hex(0x33363D), labelHex: 0xAAB0BA, laneOutline: playing) // A1.4 idle-selected
    } else {
        look = EuclideousNotesSelLook(fill: .hex(0x24262C), labelHex: 0x8D939D, laneOutline: playing) // A1.2
    }
    return look
}

// MARK: - Amendment 1 §A3.3 — the REPEAT pop-up's PASS row (what the current ORDER chip will play)

/// §A3.3: the pass of ranks the current ORDER chip plays, BEFORE SHIFT — exactly the §2 builder (`euclideousRowsBuildPass`) with shift/drift off. The PASS row draws one chip per entry, with a centred dot at each round break
/// (`euclideousRowsRoundBreaks`). `passIndex` only matters for SHUFFLE (a fresh per-pass permutation); non-SHUFFLE is static, so the caller passes 0 while stopped and the live pass index while playing a SHUFFLE chip.
func euclideousRowsDisplayPass(litOrder: EuclideousLitOrder, bassOn: Bool, order: EuclideousOrderMode,
                               roles: UInt16, repeats: UInt16 = 0, lane: Int, passIndex: Int) -> EuclideousRowsPass {
    let rip = euclideousRowsRanksInPlay(litOrder: litOrder, bassOn: bassOn)
    return euclideousRowsBuildPass(asc: rip.asc, added: rip.added, order: order, roles: roles, repeats: repeats,
                                   passIndex: passIndex, lane: lane, shiftStart: 0, driftOn: false, driftStep: 0)
}
// (PLAY AS ROWS amend 2 §B3.2: `euclideousRowsRoundBreaks` is retired — the PASS row has no round separators now.)

// MARK: - Amendment 1 §A6 — the SHIFT badge

/// §A6.2: the SHIFT badge shows only while start ≠ 0 or drift is on; otherwise the ORDER row's right end is empty. Its text is "SHIFT " + `euclideousShiftValueText`.
func euclideousShiftBadgeShown(start: Int, driftOn: Bool) -> Bool { start != 0 || driftOn }

/// §A4.1 / §A1.3: a chip wears the 1 pt lane outline only when it is the chip playing now (and the transport runs). `activeChip` comes from `euclideousRowsActiveChip` on the live hit ordinal.
func euclideousNotesChipOutlined(chipIndex: Int, activeChip: Int, playing: Bool) -> Bool { playing && chipIndex == activeChip }

/// §A9: the ONE opacity of the NOTES tab body — PLAY STACK off is 42 % and never stacks with another dim (§A9.2); if only ANSWER-pause applies it keeps its own `shadowDim`; otherwise full. The PLAY buttons live outside the body and never dim.
func euclideousNotesTabBodyOpacity(notesOn: Bool, shadowing: Bool, shadowDim: Double) -> Double {
    if !notesOn { return 0.42 }
    if shadowing { return shadowDim }
    return 1.0
}
