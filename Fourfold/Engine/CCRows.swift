//  CCRows.swift — CC SLOTS ferry (2026-11-12) §4/§5: the pure layout of the CC tab's rows and the edit page's lane
//  picker. Foundation + CoreGraphics only (test target). WIDENED 2026-11-13 (Paul): FOUR slots per emitter, laid
//  SIDE BY SIDE across the row (not stacked), each a BIG CC number over its own trace. Rows fill the panel height;
//  widths follow the real panel (12 pt side padding; token tile 36 wide, 6 gap, then the four cells 6 apart).

import CoreGraphics

enum EuclideousCCRowsMetrics {
    static let rows = 4, slots = 4
    static let rowGap: CGFloat = 8, topInset: CGFloat = 10, sidePad: CGFloat = 12, minRowH: CGFloat = 54
    static let tileW: CGFloat = 36, tileRadius: CGFloat = 8, tokenSize: CGFloat = 28, tileGap: CGFloat = 6
    static let cellGap: CGFloat = 6, cellRadius: CGFloat = 6
    // the big number sits in the top `numberHeightFraction` of a cell; the trace fills below it.
    static let numberHeightFraction: CGFloat = 0.5, numberTopPad: CGFloat = 2, traceTopGap: CGFloat = 1
    static let numberMinFont: CGFloat = 14, numberMaxFont: CGFloat = 30
}

/// §4.1 — one output row's outer rect in the panel (0-based A…D). The four rows fill the panel height (so the numbers get the most room).
func euclideousCCRowRect(_ i: Int, panel size: CGSize) -> CGRect {
    typealias M = EuclideousCCRowsMetrics
    let w = max(1, size.width - M.sidePad * 2)
    let avail = max(1, size.height - M.topInset * 2 - M.rowGap * CGFloat(M.rows - 1))
    let rowH = max(M.minRowH, avail / CGFloat(M.rows))
    return CGRect(x: M.sidePad, y: M.topInset + CGFloat(i) * (rowH + M.rowGap), width: w, height: rowH)
}

/// §4.1 — within a row (origin at the row's top-left): the token tile (left, full height), and the four cell rects (slots a…d, left→right).
struct EuclideousCCRowLayout: Equatable {
    var tile = CGRect.zero
    var cells: [CGRect] = []     // 4, slot a…d left to right
}
func euclideousCCRowLayout(rowWidth w: CGFloat, rowHeight h: CGFloat) -> EuclideousCCRowLayout {
    typealias M = EuclideousCCRowsMetrics
    var L = EuclideousCCRowLayout()
    L.tile = CGRect(x: 0, y: 0, width: M.tileW, height: h)
    let x0 = M.tileW + M.tileGap
    let total = max(1, w - x0)
    let cellW = max(1, (total - M.cellGap * CGFloat(M.slots - 1)) / CGFloat(M.slots))
    L.cells = (0..<M.slots).map { CGRect(x: x0 + CGFloat($0) * (cellW + M.cellGap), y: 0, width: cellW, height: h) }
    return L
}

/// §4.5 — within a cell (origin at the cell's top-left): the big CC number (top) and the trace (below).
func euclideousCCCellSplit(cellSize sz: CGSize) -> (number: CGRect, trace: CGRect) {
    typealias M = EuclideousCCRowsMetrics
    let numH = max(16, (sz.height * M.numberHeightFraction).rounded())
    let number = CGRect(x: 0, y: M.numberTopPad, width: sz.width, height: max(1, numH - M.numberTopPad))
    let traceY = numH + M.traceTopGap
    return (number, CGRect(x: 0, y: traceY, width: sz.width, height: max(1, sz.height - traceY)))
}

/// CC PARTS §6.6 — the same cell when a slot of the panel shows its part's word (STACK or KIT) under its number: the word's line (`wordH` tall, starting where the number's band ends), and the trace lowered by that much.
/// The page asks for it in ALL sixteen cells or in none, so the sixteen traces always share one height.
func euclideousCCCellSplit(cellSize sz: CGSize, word: Bool) -> (number: CGRect, word: CGRect, trace: CGRect) {
    typealias M = EuclideousCCRowsMetrics
    let b = euclideousCCCellSplit(cellSize: sz)
    guard word else { return (b.number, .zero, b.trace) }
    let lower = min(M.wordH, max(0, b.trace.height - M.minTraceH))                 // never under a trace worth drawing
    return (b.number, CGRect(x: 0, y: b.trace.minY - M.traceTopGap, width: sz.width, height: lower),
            CGRect(x: 0, y: b.trace.minY + lower, width: sz.width, height: max(1, b.trace.height - lower)))
}
extension EuclideousCCRowsMetrics { static let wordH: CGFloat = 11, wordFont: CGFloat = 9, minTraceH: CGFloat = 8 }
/// §6.6: the word a row's cell shows under its number: STACK or KIT for a slot on a second part, nothing for RIFF and DRUM.
func euclideousCCRowWord(_ cc: EmitterCC, drum: Bool) -> String? { cc.partResolved == .second ? euclideousCCPartName(second: true, drum: drum) : nil }

/// §4.5 — the big number's font size, fitting a 3-digit CC number ("119") in the cell (heavy monospaced ≈ 0.62 em per glyph), capped by the number band's height.
func euclideousCCNumberFontSize(cellSize sz: CGSize) -> CGFloat {
    typealias M = EuclideousCCRowsMetrics
    let byWidth = (sz.width - 6) / (3 * 0.62)
    let byHeight = sz.height * M.numberHeightFraction * 0.82
    return max(M.numberMinFont, min(M.numberMaxFont, min(byWidth, byHeight).rounded()))
}

// MARK: - §5.4/§5.5 the edit page's lane tab + picker

enum EuclideousCCPickerMetrics {
    static let laneTabW: CGFloat = 24, laneTabH: CGFloat = 20, laneTabRadius: CGFloat = 4, laneTabInset: CGFloat = 6, laneTabFontSize: CGFloat = 13
    static let gap: CGFloat = 8, cellRadius: CGFloat = 10, stripMaxH: CGFloat = 36
}

/// §5.5 (rebuilt 2026-11-13) — the lane picker FILLS the panel body as FOUR stacked, FULL-WIDTH rows (the Euclid lanes as the
/// user knows them: horizontal step strips), lanes 1…4 top to bottom, `gap` pt apart. Returns the four row rects in `size`.
func euclideousCCPickerRows(size: CGSize) -> [CGRect] {
    typealias M = EuclideousCCPickerMetrics
    let h = max(1, (size.height - M.gap * 3) / 4)
    return (0..<4).map { CGRect(x: 0, y: CGFloat($0) * (h + M.gap), width: size.width, height: h) }
}

// MARK: - CC PARTS (Docs/ferry-cc-parts.md) §6 — the header with FROM's part, the VALUE row, and the eight-tile picker

enum EuclideousCCPartsMetrics {
    // §6.2 the header: the built pieces' sizes (back 26, power 34, the emitter tile 34, all 30 tall), the stepper as built (its two chevrons 20 each) and how far it may narrow, FROM's tile
    static let headerH: CGFloat = 30, backW: CGFloat = 26, powerW: CGFloat = 34, emitterW: CGFloat = 34
    static let stepperPad: CGFloat = 4, stepperGap: CGFloat = 2, stepperNumberW: CGFloat = 34, stepperChevronW: CGFloat = 20, stepperMinW: CGFloat = 78
    static let labelFont: CGFloat = 9, labelTracking: CGFloat = 0.72
    static let ccLabelW: CGFloat = 13, onLabelW: CGFloat = 13, fromLabelW: CGFloat = 26          // "CC", "ON", "FROM" at 9 heavy, tracked: a slot each, so the header's frames are numbers
    static let gap: CGFloat = 6, minGap: CGFloat = 5
    /// The open page's graph: from its tile's edge to its bar's, at each end and above and below (`CCTraceStill.inset`, as built). `euclideousCCPageLayout` reads it to stand the bar on the grid's columns.
    static let traceInset: CGFloat = 6
    static let fromW: CGFloat = 91, fromPad: CGFloat = 6, fromNameGap: CGFloat = 5, fromNameFont: CGFloat = 11.5, chevronW: CGFloat = 8
    static var stepperW: CGFloat { 2 * stepperPad + 2 * stepperChevronW + ccLabelW + stepperNumberW + 3 * stepperGap }   // 101
    // §6.5 the picker
    static let pickerGap: CGFloat = 5, pickerBottom: CGFloat = 12, panelPad: CGFloat = 8, tileRadius: CGFloat = 8, tileInset: CGFloat = 8
    static let tileNameGap: CGFloat = 6, tileNameFont: CGFloat = 12, tileNotesFont: CGFloat = 10, cellH: CGFloat = 9, cellRadius: CGFloat = 2, cellGap: CGFloat = 2, cellGapDense: CGFloat = 1, denseAbove = 24
    static let ringW: CGFloat = 1.5
    // §6.4 the trace
    static let kitNoteFont: CGFloat = 9
    // the dark colours (§6.7: each goes through the app's one theme switch)
    static let nameRGB: UInt32 = 0xF2F4F7, notesRGB: UInt32 = 0xB4BAC4, wordOffRGB: UInt32 = 0x8A909A, tileRGB: UInt32 = 0x20232A, cellRGB: UInt32 = 0x2C2F36, playRGB: UInt32 = 0xF2F4F7, playRestRGB: UInt32 = 0x4A4E57
    static let levelLineRGB: UInt32 = 0x373B44, rankLineRGB: UInt32 = 0x2A2D34
    // AMENDMENT 1 (Docs/ferry-cc-parts-amendment-1.md) §2.2: in light the eight rank lines are darker than the trace's tile (#D5D8DF) and fainter than the four level lines (#BBBFC8), about 40 % of the way from the
    // one to the other, as they sit in dark. The app's mapping makes #2A2D34 white (it is the control token's dark value), so this one line has its light value written out.
    static let rankLineLightRGB: UInt32 = 0xCACED6
    /// A trace line's light value: the rank lines' own, every other through the app's mapping.
    static func lineLight(_ dark: UInt32) -> UInt32 { dark == rankLineRGB ? rankLineLightRGB : fourfoldLightHex(dark) }
    // AMENDMENT 1 §1.4 / §1.5: the narrow windows
    static let headerLineGap: CGFloat = 5                                   // between the header's two lines
    static let valueWordW: CGFloat = 37, valueWordPad: CGFloat = 1          // CLIMB or STACK at 11 heavy, tracked 0.6 (measured in `CCPartsPageTests`); a word fits its segment with 1 to spare each side
    static let valueRowH: CGFloat = 26, valueRowGap: CGFloat = 3            // VALUE's rows, and the gap between two of them (the segments' own gap)
    static let sliderLabelW: CGFloat = 44, sliderValueW: CGFloat = 26, sliderGap: CGFloat = 6, sliderMinBar: CGFloat = 40      // a slider as built: name 44 · 6 · bar · 6 · value 26
    static let stackedLineH: CGFloat = 14, controlRowH: CGFloat = 26        // a control whose name and value are on a line above it: that line, then the built row
}

/// §6.2 — the header's frames across `width` (the page's width inside its side padding), all `headerH` tall: back · power · the CC stepper · the room · "ON" · the emitter tile · "FROM" · FROM's tile, 91 wide for all four
/// part names. The room FROM's tile needs comes from the space between the stepper and ON, then from the header's gaps (never under 5), and only then from the stepper (never under 78).
/// AMENDMENT 1 §1.4: where even that isn't enough the header takes TWO lines, 5 apart, both from the leading edge: back, power and the stepper; then ON, the output's tile and FROM's tile (`lines` 2, `height` 65). `fits` is
/// false only where a line of the two doesn't fit either (under 179 wide: the tile then runs past the trailing edge, and the page's tests name the layout).
struct EuclideousCCHeaderLayout: Equatable {
    var back = CGRect.zero, power = CGRect.zero, stepper = CGRect.zero, onLabel = CGRect.zero, emitter = CGRect.zero, fromLabel = CGRect.zero, from = CGRect.zero
    var gap: CGFloat = 6             // between neighbours
    var space: CGFloat = 6           // between the stepper and "ON" (one line)
    var chevronW: CGFloat = 20       // the stepper's ‹ and ›
    var fits = true
    var lines = 1
    var height: CGFloat = 30
    // inside FROM's tile (tile-local)
    var chip = CGRect.zero, name = CGRect.zero, chevron = CGRect.zero
}
func euclideousCCHeaderLayout(width: CGFloat) -> EuclideousCCHeaderLayout {
    typealias M = EuclideousCCPartsMetrics
    var L = EuclideousCCHeaderLayout()
    let others = M.backW + M.powerW + M.onLabelW + M.emitterW + M.fromLabelW + M.fromW
    var stepperW = M.stepperW
    let free = width - others - stepperW                      // what the five gaps and the space share
    var oneLine = true
    if free >= 6 * M.gap { L.gap = M.gap; L.space = free - 5 * M.gap }
    else if free >= 6 * M.minGap { L.gap = free / 6; L.space = L.gap }
    else if width - others - 6 * M.minGap >= M.stepperMinW - 0.01 { L.gap = M.minGap; L.space = M.minGap; stepperW = max(M.stepperMinW, width - others - 6 * M.minGap) }
    else { oneLine = false }
    var x: CGFloat = 0, y: CGFloat = 0
    func take(_ w: CGFloat, _ after: CGFloat) -> CGRect { let r = CGRect(x: x, y: y, width: w, height: M.headerH); x += w + after; return r }
    if oneLine {
        L.back = take(M.backW, L.gap); L.power = take(M.powerW, L.gap); L.stepper = take(stepperW, L.space)
        L.onLabel = take(M.onLabelW, L.gap); L.emitter = take(M.emitterW, L.gap); L.fromLabel = take(M.fromLabelW, L.gap); L.from = take(M.fromW, 0)
    } else {
        // two lines: each keeps the built gap of 6 while it fits, then 5; the stepper gives only after the gaps have (never under 78)
        let first = M.backW + M.powerW, second = M.onLabelW + M.emitterW + M.fromLabelW + M.fromW
        let g1: CGFloat = width - first - M.stepperW >= 2 * M.gap ? M.gap : M.minGap
        stepperW = max(M.stepperMinW, min(M.stepperW, width - first - 2 * g1))
        let g2: CGFloat = width - second >= 3 * M.gap ? M.gap : M.minGap
        L.lines = 2; L.height = 2 * M.headerH + M.headerLineGap; L.gap = min(g1, g2); L.space = 0
        L.fits = first + stepperW + 2 * g1 <= width + 0.01 && second + 3 * g2 <= width + 0.01
        L.back = take(M.backW, g1); L.power = take(M.powerW, g1); L.stepper = take(stepperW, 0)
        x = 0; y = M.headerH + M.headerLineGap
        L.onLabel = take(M.onLabelW, g2); L.emitter = take(M.emitterW, g2); L.fromLabel = take(M.fromLabelW, g2); L.from = take(M.fromW, 0)
    }
    L.chevronW = max(0, (stepperW - 2 * M.stepperPad - M.ccLabelW - M.stepperNumberW - 3 * M.stepperGap) / 2)
    // FROM's tile: the built lane chip, 5, the part's name, the built chevron at the trailing edge
    let chipW = EuclideousCCPickerMetrics.laneTabW, chipH = EuclideousCCPickerMetrics.laneTabH
    L.chip = CGRect(x: M.fromPad, y: (M.headerH - chipH) / 2, width: chipW, height: chipH)
    L.chevron = CGRect(x: M.fromW - M.fromPad - M.chevronW, y: (M.headerH - 6) / 2, width: M.chevronW, height: 6)
    L.name = CGRect(x: L.chip.maxX + M.fromNameGap, y: 0, width: L.chevron.minX - (L.chip.maxX + M.fromNameGap), height: M.headerH)
    return L
}

/// §6.3 — the VALUE row's segments: HITS · RIFF · VEL · GATE · PING · CLIMB on MELODIC, HITS · VEL · GATE · PING · CLIMB on DRUM (DRUM mode has no RIFF value).
func euclideousCCValueChoices(drum: Bool) -> [EmitterCCValueChoice] { drum ? [.hits, .vel, .gate, .ping, .climb] : [.hits, .riff, .vel, .gate, .ping, .climb] }
/// The segment's word. `second` = FROM is on a stack: RIFF then reads STACK.
func euclideousCCValueLabel(_ c: EmitterCCValueChoice, second: Bool) -> String {
    switch c { case .hits: return "HITS"; case .riff: return second ? "STACK" : "RIFF"; case .vel: return "VEL"; case .gate: return "GATE"; case .ping: return "PING"; case .climb: return "CLIMB" }
}
/// §7.2: "Velocity" and "Gate" for VEL and GATE, "Stack" where it reads STACK; the others as built (the segment's own word).
func euclideousCCValueAX(_ c: EmitterCCValueChoice, second: Bool) -> String {
    switch c { case .vel: return "Velocity"; case .gate: return "Gate"; case .riff: return second ? "Stack" : "RIFF"; default: return euclideousCCValueLabel(c, second: second) }
}
/// Equal segments across the built row, with the built gap (3).
func euclideousCCValueSegments(row: CGRect, count: Int, gap: CGFloat = 3) -> [CGRect] {
    let n = max(1, count), w = max(1, (row.width - gap * CGFloat(n - 1)) / CGFloat(n))
    return (0..<n).map { CGRect(x: row.minX + CGFloat($0) * (w + gap), y: row.minY, width: w, height: row.height) }
}
/// AMENDMENT 1 §1.5 — how many rows VALUE takes across `width`: one while its longest word (CLIMB, STACK) fits a segment of `count` across; else two, of three segments each (on DRUM three and then two).
func euclideousCCValueRows(width: CGFloat, count: Int) -> Int {
    typealias M = EuclideousCCPartsMetrics
    let n = max(1, count), w = (width - M.valueRowGap * CGFloat(n - 1)) / CGFloat(n)
    return w >= M.valueWordW + 2 * M.valueWordPad - 0.01 ? 1 : 2
}
/// VALUE's segments in its area (`area` is `rows` rows of 26, 3 apart): one row of `count` equal segments, or two rows on a grid of three columns, filled from the leading edge (the DRUM row of two leaves its third place empty).
func euclideousCCValueFrames(area: CGRect, count: Int, rows: Int) -> [CGRect] {
    typealias M = EuclideousCCPartsMetrics
    guard rows > 1 else { return euclideousCCValueSegments(row: area, count: count, gap: M.valueRowGap) }
    let w = max(1, (area.width - 2 * M.valueRowGap) / 3)
    return (0..<max(1, count)).map { CGRect(x: area.minX + CGFloat($0 % 3) * (w + M.valueRowGap), y: area.minY + CGFloat($0 / 3) * (M.valueRowH + M.valueRowGap), width: w, height: M.valueRowH) }
}
/// AMENDMENT 1 §1.5 — a slider in a column `colW` wide: its bar (as built the column less the name's 44, the value's 26 and two gaps of 6). Under 40 the name and the value go on a line above it and the bar gets the whole column.
func euclideousCCSliderBarW(colW: CGFloat) -> CGFloat { typealias M = EuclideousCCPartsMetrics; return colW - M.sliderLabelW - M.sliderValueW - 2 * M.sliderGap }
func euclideousCCControlsStacked(colW: CGFloat) -> Bool { euclideousCCSliderBarW(colW: colW) < EuclideousCCPartsMetrics.sliderMinBar - 0.01 }

/// §6.5 — the picker fills the page under the header, down to 12 above the panel's bottom edge (the page's box ends `panelPad` above it), in place of the trace, VALUE and every control: eight tiles in two columns,
/// 5 apart, lanes 1 to 4 downwards, RIFF or DRUM on the left and STACK or KIT on the right. `tiles[lane * 2 + (second ? 1 : 0)]`, in the page's box.
struct EuclideousCCPartPicker: Equatable {
    var frame = CGRect.zero
    var tiles: [CGRect] = []
    /// One tile's inside (tile-local): the lane chip, the part's name from `nameX` on, and the bar of step cells along its foot.
    func chip(_ t: CGRect) -> CGRect {
        typealias M = EuclideousCCPartsMetrics
        return CGRect(x: M.tileInset, y: M.tileInset, width: EuclideousCCPickerMetrics.laneTabW, height: EuclideousCCPickerMetrics.laneTabH)
    }
    func nameX(_ t: CGRect) -> CGFloat { chip(t).maxX + EuclideousCCPartsMetrics.tileNameGap }
    func cells(_ t: CGRect) -> CGRect {
        typealias M = EuclideousCCPartsMetrics
        return CGRect(x: M.tileInset, y: t.height - M.tileInset - M.cellH, width: max(1, t.width - 2 * M.tileInset), height: M.cellH)
    }
    /// A DRUM tile's note numbers (10 bold): beside the name, up to the trailing inset, as built. AMENDMENT 1 (the narrow windows): where not even one number of three digits has room there, on a line of their own
    /// between the chip row and the bar, if the tile is tall enough for one; else beside the name as before (and counted, `euclideousCCTileNotes`).
    func notes(_ t: CGRect, name: String) -> (frame: CGRect, below: Bool) {
        typealias M = EuclideousCCPartsMetrics
        let c = chip(t), x = nameX(t) + CGFloat(name.count) * M.tileNameFont * 0.62 + M.tileNameGap
        let beside = CGRect(x: x, y: c.minY, width: max(0, t.width - M.tileInset - x), height: c.height)
        let lineH = M.tileNotesFont + 2, top = c.maxY + 2
        if beside.width < 3 * M.tileNotesFont * 0.62, top + lineH + 2 <= cells(t).minY { return (CGRect(x: M.tileInset, y: top, width: max(1, t.width - 2 * M.tileInset), height: lineH), true) }
        return (beside, false)
    }
    /// The `n` step cells across the foot: 2 apart, 1 above 24 steps (amendment 1, a narrow tile: and 1 wherever 2 would leave the cells under 2 wide).
    func cell(_ i: Int, of n: Int, in t: CGRect) -> CGRect {
        typealias M = EuclideousCCPartsMetrics
        let r = cells(t), wide = (r.width - M.cellGap * CGFloat(max(0, n - 1))) / CGFloat(max(1, n))
        let g = n > M.denseAbove || wide < 2 ? M.cellGapDense : M.cellGap, w = max(0.5, (r.width - g * CGFloat(max(0, n - 1))) / CGFloat(max(1, n)))
        return CGRect(x: r.minX + CGFloat(i) * (w + g), y: r.minY, width: w, height: r.height)
    }
}
func euclideousCCPartPicker(box: CGSize, layout L: EuclideousCCPageLayout) -> EuclideousCCPartPicker {
    typealias M = EuclideousCCPartsMetrics
    let top = L.trace.minY, bottom = box.height + M.panelPad - M.pickerBottom
    let f = CGRect(x: L.pad, y: top, width: max(1, box.width - 2 * L.pad), height: max(1, bottom - top))
    let w = max(1, (f.width - M.pickerGap) / 2), h = max(1, (f.height - 3 * M.pickerGap) / 4)
    var p = EuclideousCCPartPicker(frame: f)
    for lane in 0..<4 { for part in 0..<2 { p.tiles.append(CGRect(x: f.minX + CGFloat(part) * (w + M.pickerGap), y: f.minY + CGFloat(lane) * (h + M.pickerGap), width: w, height: h)) } }
    return p
}
/// §6.5 — a DRUM tile's note numbers at its trailing edge: the main drum's, or the kit's lit ones from the lowest rank up, each number once. If they don't all fit in `width`: as many as fit, then "+" and how many are left.
/// `glyphW` = one character's advance at the numbers' font (10 bold).
func euclideousCCTileNotes(_ notes: [Int], width: CGFloat, glyphW: CGFloat) -> String {
    var seen = Set<Int>(), list: [Int] = []
    for n in notes where seen.insert(n).inserted { list.append(n) }
    guard !list.isEmpty else { return "" }
    func fits(_ s: String) -> Bool { CGFloat(s.count) * glyphW <= width + 0.01 }
    let all = list.map(String.init).joined(separator: " ")
    if fits(all) { return all }
    var k = list.count - 1
    while k >= 1 {
        let s = list.prefix(k).map(String.init).joined(separator: " ") + " +\(list.count - k)"
        if fits(s) { return s }
        k -= 1
    }
    return "+\(list.count)"
}
/// §6.5 — the kit's lit drums' notes from the lowest rank up.
func euclideousCCKitNotes(pool: [UInt8], lit: [Bool]) -> [Int] { (0..<min(pool.count, lit.count)).filter { lit[$0] }.map { Int(pool[$0]) } }
/// §6.4 — which of a KIT trace's hits carry their drum's note number under them (centred on the hit, `width` each): a number that would touch the one drawn before it isn't drawn, and that hit keeps its tick.
func euclideousCCTraceNumbersShown(xs: [CGFloat], widths: [CGFloat], minGap: CGFloat = 1) -> [Bool] {
    var out: [Bool] = [], lastMaxX = -CGFloat.infinity
    for (x, w) in zip(xs, widths) {
        let lo = x - w / 2
        if lo >= lastMaxX + minGap { out.append(true); lastMaxX = x + w / 2 } else { out.append(false) }
    }
    return out
}

// MARK: - §6 VoiceOver
private let euclideousCCOutputLetters = ["A", "B", "C", "D"]
/// §6.1: a band button, "Output A, CC 74, lane 1, on".
func euclideousCCBandAX(output o: Int, cc: Int, driverLane: Int, on: Bool) -> String {
    "Output \(euclideousCCOutputLetters[max(0, min(3, o))]), CC \(cc), lane \(driverLane), \(on ? "on" : "off")"
}
/// §6.2: the edit page's trace button, "Driver, lane 1".
func euclideousCCDriverAX(lane: Int) -> String { "Driver, lane \(lane)" }
// CC PARTS §7
/// §7.1: FROM and the trace, "From lane 3 kit".
func euclideousCCFromAX(lane: Int, second: Bool, drum: Bool) -> String { "From lane \(lane) \(euclideousCCPartName(second: second, drum: drum).lowercased())" }
/// §7.1: a picker tile, "Lane 3 kit".
func euclideousCCTileAX(lane: Int, second: Bool, drum: Bool) -> String { "Lane \(lane) \(euclideousCCPartName(second: second, drum: drum).lowercased())" }
/// §7.3: a row's cell, as built, with the part where the slot is on a stack or a kit: "Output A, CC 91, lane 4 kit, on".
func euclideousCCBandAX(output o: Int, cc: Int, driverLane: Int, word: String?, on: Bool) -> String {
    guard let word else { return euclideousCCBandAX(output: o, cc: cc, driverLane: driverLane, on: on) }
    return "Output \(euclideousCCOutputLetters[max(0, min(3, o))]), CC \(cc), lane \(driverLane) \(word.lowercased()), \(on ? "on" : "off")"
}
