//  KitCardRows.swift — KIT CARD AND RANK ROLES ferry (Paul 2026-12-10, board J "KIT tab · J · lane card revision"): the DRUM lane's KIT card
//  below the (unchanged) strip, as PURE frames + looks so the layout and the colour rule are unit-tested (§12 tests 6–11, 14). The view
//  (`EuclideousPage.drumKitCardRows`) only paints what these return. Top to bottom (§3.1): SWAP | LAYER (§4) · ON (§5) · PICK · OFFSET · DELAY (§6)
//  · the pattern (§7) · RANKS (§8) · ORDER (§9) · spare height. Colour (§3.3): below the strip the lane colour appears ONLY on lit / sounding RANKS
//  tiles — every other look here is a neutral hex, and `EuclideousKitInk.lane` is returned by the tile look alone.

import CoreGraphics

// MARK: - metrics (as built where the spec says "as built")

enum EuclideousKitCardMetrics {
    /// §3.1 the label column, as built (`EuclideousPoolTabMetrics.labelColumn`).
    static let labelW: CGFloat = 50
    /// §3.1 natural row heights: switch 34 (the built COUNT row) · ON 34 · PICK/OFFSET/DELAY 42 (the built boxes' height — the 50 slot was the
    /// retired pill stack's) · pattern 42 (as built) · RANKS 48 (as built) · ORDER 30 (as built) = 230 ≤ 233 at both references. No gaps (as built).
    static let rowH: [CGFloat] = [34, 34, 42, 42, 48, 30]
    static var naturalHeight: CGFloat { rowH.reduce(0, +) }
    /// §4.1 / §5.2 the segmented controls' height — the built COUNT segments' (24), centred in their row.
    static let segH: CGFloat = 24
    /// §5.3 units ↔ sub-options gap and share (3 : 2).
    static let unitSubGap: CGFloat = 8
    /// §5.4 the sub-option track: 83 % of the units' height (24 → 19.92, the built sub-toggles' 20), centred.
    static let subTrackFrac: CGFloat = 0.83
    /// §6.1 the three boxes: widths 1.6 : 1 : 1, 8 apart, the built boxes' height (42).
    static let boxGap: CGFloat = 8, boxH: CGFloat = 42, boxWeights: [CGFloat] = [1.6, 1, 1]
    /// §6.2 the PICK value line: numbers in the built value style (15 pt heavy monospaced ⇒ 0.6 em advance), the unit word 6 after the of count in a
    /// small heavy type (7 pt).
    static let valueFont: CGFloat = 15, unitFont: CGFloat = 7, unitGap: CGFloat = 6, monoAdvance: CGFloat = 0.6
    /// §8 RANKS tiles: 6 apart (as built).
    static let tileGap: CGFloat = 6
    /// §9.1 the ORDER chip: 22 % of the card's inner width, the built chip's height (23) and radius (4); §9.2 the "+" chip 23 × 23, 6 after.
    static let orderChipFrac: CGFloat = 0.22, chipH: CGFloat = 23, plusGap: CGFloat = 6
    /// MAX SELECTOR (Paul 2026-12-12 — "the max button … is difficult to use … a horizontal select control instead showing all 8 options"; replaces
    /// KIT GRID PLAY §4.1's drag chip): "MAX" in the built small box-label type (6.5 pt, 0.04 em tracking — PICK / OFFSET / DELAY's label), 6, then a
    /// track of eight segments 1 · 2 · … · 7 · ALL, trailing-aligned to the card's content edge. A segment is as wide as the row allows after the "+"
    /// (at least 8 clear of it), never more than 22; the track is the ORDER chip's height, and each segment's touch area is the row's full height.
    static let maxLabelFont: CGFloat = 6.5, maxLabelTracking: CGFloat = 0.04, maxLabelGap: CGFloat = 6, maxLeadGap: CGFloat = 8
    static let maxSegMaxW: CGFloat = 22, maxSegFont: CGFloat = 9
    static var maxLabelW: CGFloat { 3 * (maxLabelFont * monoAdvance + maxLabelTracking * maxLabelFont) }
    /// MAX SELECTOR: the selector takes the row's trailing space, so the SHIFT badge (70 wide left of the MAX chip until now) becomes a small tag
    /// under the ORDER label, in the label column: 44 wide (6 clear of the ORDER chip), 12 tall, in the row's lower half.
    static let shiftTagW: CGFloat = 44, shiftTagH: CGFloat = 12, shiftTagFont: CGFloat = 6.5
}

/// Every frame of the DRUM KIT card's rows in BODY coordinates (origin = the card body's top-left; the strip and PLAY buttons are above it, untouched).
struct EuclideousKitCardLayout: Equatable {
    var rows: [CGRect] = []                 // the six row slots
    var switchFrame: CGRect = .zero         // §4.1 full card width (label column included)
    var onLabel: CGRect = .zero
    var units: CGRect = .zero               // §5.2 (HITS fills the row; with sub-options the 3 share)
    var subs: CGRect = .zero                // §5.3 (zero width when HITS)
    var pick: CGRect = .zero, offset: CGRect = .zero, delay: CGRect = .zero
    var pattern: CGRect = .zero             // the pattern's cell area's row (cells from `euclideousSwapPatternCells`)
    var ranksLabel: CGRect = .zero
    var tiles: [CGRect] = []
    var orderLabel: CGRect = .zero, orderChip: CGRect = .zero, plusChip: CGRect = .zero
    var maxLabel: CGRect = .zero            // MAX SELECTOR: the "MAX" label, 6 before the track
    var maxTrack: CGRect = .zero            // …the eight segments' track, trailing at the card's content edge, the ORDER chip's height
    var maxSegs: [CGRect] = []              // …the eight segments' TOUCH areas (1 … 7, ALL): the track's columns at the row's full height
    var maxControl: CGRect { maxLabel.union(maxTrack) }
    var orderLabelWithShift: CGRect = .zero // the ORDER label's slot while the SHIFT tag shows: the row's upper half
    var shiftBadge: CGRect = .zero          // the SHIFT tag's slot: under the ORDER label, in the label column (MAX SELECTOR 2026-12-12)
    var scale: CGFloat = 1                  // < 1 when the body is shorter than the natural 230 (one factor on every row)
    var playButton: CGRect = .zero          // MINI SPLIT: PLAY KIT, at the end of the switch's row in Mini Drums' open lane; `.zero` elsewhere
    var gridButton: CGRect = .zero          // GRIDS OVER THE LANES: Mini Drums' grid button, at the end of the switch's row; `.zero` elsewhere
}

/// §3.1 — the rows' frames for a body `width × height`. `subOptions` = the selected ON unit shows sub-options (MISSES / PASSES).
/// `grow` (FOURFOLD MINIS §6.8): a taller body scales every row up by one factor, type as it is. Fourfold's rows stay as built, the height left below them.
/// `split` (MINI SPLIT, Mini Drums' open lane): the switch's row ends with PLAY KIT (`euclideousPhoneKitPlayButton`), and the switch is that and 6 narrower.
/// `gridButton` (GRIDS OVER THE LANES, no product now): the switch's row ends with the grid button (`euclideousPhoneKitGridButton`), and the switch is that and 6 narrower.
func euclideousKitCardLayout(width W: CGFloat, height H: CGFloat, subOptions: Bool, grow: Bool = FourfoldProduct.current.isMini, gridButton: Bool = FourfoldFeatures.current.gridsOverLanes, split: Bool = FourfoldFeatures.current.split) -> EuclideousKitCardLayout {
    typealias M = EuclideousKitCardMetrics
    var L = EuclideousKitCardLayout()
    let k = H < M.naturalHeight || grow ? max(0, H) / M.naturalHeight : 1
    L.scale = k
    var y: CGFloat = 0
    for h in M.rowH { L.rows.append(CGRect(x: 0, y: y, width: W, height: h * k)); y += h * k }
    let labelW = M.labelW, contentX = labelW, contentW = max(1, W - labelW)
    func centred(_ r: CGRect, _ h: CGFloat) -> CGRect { let hh = min(r.height, h); return CGRect(x: r.minX, y: r.midY - hh / 2, width: r.width, height: hh) }
    // §4.1 the switch: full width, the COUNT segments' height
    L.switchFrame = centred(L.rows[0], M.segH * k)
    if split {
        L.playButton = euclideousPhoneKitPlayButton(row: L.rows[0])
        L.switchFrame.size.width = max(1, L.playButton.minX - EuclideousSplitTabMetrics.stackPlayGap - L.switchFrame.minX)
    } else if gridButton {
        L.gridButton = euclideousPhoneKitGridButton(row: L.rows[0])
        L.switchFrame.size.width = max(1, L.gridButton.minX - 6 - L.switchFrame.minX)
    }
    // §5 ON: label, then units (+ sub-options 3 : 2, 8 apart)
    L.onLabel = CGRect(x: 0, y: L.rows[1].minY, width: labelW, height: L.rows[1].height)
    let seg = centred(CGRect(x: contentX, y: L.rows[1].minY, width: contentW, height: L.rows[1].height), M.segH * k)
    if subOptions {
        let share = (contentW - M.unitSubGap) / 5
        L.units = CGRect(x: contentX, y: seg.minY, width: share * 3, height: seg.height)
        let subH = seg.height * M.subTrackFrac
        L.subs = CGRect(x: contentX + share * 3 + M.unitSubGap, y: seg.midY - subH / 2, width: share * 2, height: subH)
    } else {
        L.units = seg
        L.subs = CGRect(x: seg.maxX, y: seg.minY, width: 0, height: seg.height)
    }
    // §6 PICK · OFFSET · DELAY: after the (empty) label column, 1.6 : 1 : 1, 8 apart
    let br = centred(CGRect(x: contentX, y: L.rows[2].minY, width: contentW, height: L.rows[2].height), M.boxH * k)
    let unit = (contentW - 2 * M.boxGap) / M.boxWeights.reduce(0, +)
    L.pick = CGRect(x: contentX, y: br.minY, width: unit * M.boxWeights[0], height: br.height)
    L.offset = CGRect(x: L.pick.maxX + M.boxGap, y: br.minY, width: unit * M.boxWeights[1], height: br.height)
    L.delay = CGRect(x: L.offset.maxX + M.boxGap, y: br.minY, width: unit * M.boxWeights[2], height: br.height)
    // §7 the pattern: the row (cells inside it from `euclideousSwapPatternCells`, as built, past the label column)
    L.pattern = L.rows[3]
    // §8 RANKS: the label (the RANKS button) + eight tiles, 6 apart, full row height
    L.ranksLabel = CGRect(x: 0, y: L.rows[4].minY, width: labelW, height: L.rows[4].height)
    let tw = max(1, (contentW - 7 * M.tileGap) / 8)
    L.tiles = (0..<8).map { CGRect(x: contentX + CGFloat($0) * (tw + M.tileGap), y: L.rows[4].minY, width: tw, height: L.rows[4].height) }
    // §9 ORDER: label, the chip (22 % of the inner width), the "+" 6 after
    L.orderLabel = CGRect(x: 0, y: L.rows[5].minY, width: labelW, height: L.rows[5].height)
    let ch = min(L.rows[5].height, M.chipH * k)
    L.orderChip = CGRect(x: contentX, y: L.rows[5].midY - ch / 2, width: W * M.orderChipFrac, height: ch)
    L.plusChip = CGRect(x: L.orderChip.maxX + M.plusGap, y: L.orderChip.minY, width: ch, height: ch)
    // MAX SELECTOR: label + eight segments, trailing; as wide as the row allows after the "+" (8 clear of it), a segment ≤ 22
    let segW = max(1, min(M.maxSegMaxW, (W - L.plusChip.maxX - M.maxLeadGap - M.maxLabelW - M.maxLabelGap) / 8))
    L.maxTrack = CGRect(x: W - 8 * segW, y: L.orderChip.minY, width: 8 * segW, height: ch)
    L.maxLabel = CGRect(x: L.maxTrack.minX - M.maxLabelGap - M.maxLabelW, y: L.orderChip.minY, width: M.maxLabelW, height: ch)
    L.maxSegs = (0..<8).map { CGRect(x: L.maxTrack.minX + CGFloat($0) * segW, y: L.rows[5].minY, width: segW, height: L.rows[5].height) }
    // the SHIFT tag: the label column's lower half, the ORDER label above it
    let half = L.rows[5].height / 2, th = min(M.shiftTagH * k, half)
    L.orderLabelWithShift = CGRect(x: 0, y: L.rows[5].minY, width: labelW, height: half)
    L.shiftBadge = CGRect(x: 0, y: L.rows[5].midY + (half - th) / 2, width: M.shiftTagW, height: th)
    return L
}

/// §6.3 — where PICK's touch area splits between its two numbers: the x (in body coordinates) of the "/"'s centre, with the value line centred
/// in the box as built. Left of it drags the pick count, right of it the of count.
func euclideousKitPickSplitX(box: CGRect, pick: Int, of: Int, unitWord: String) -> CGFloat {
    typealias M = EuclideousKitCardMetrics
    let adv = M.valueFont * M.monoAdvance, uAdv = M.unitFont * M.monoAdvance
    let nP = CGFloat(String(pick).count), nO = CGFloat(String(of).count)
    let lineW = (nP + 1 + nO) * adv + M.unitGap + CGFloat(unitWord.count) * uAdv
    let x0 = box.midX - lineW / 2
    return x0 + nP * adv + adv / 2
}

// MARK: - looks (§3.3: only the tile look may return `.lane`)

enum EuclideousKitInk: Equatable {
    case hex(UInt32)
    case lane(Double)   // the lane colour at this opacity
    case clear
}

/// §3.4 the neutral selection (switch + ON units).
enum EuclideousKitCardLook {
    static let track: UInt32 = 0x202125
    static let selFill: UInt32 = 0xECECEE, selLabel: UInt32 = 0x151518, unselLabel: UInt32 = 0xA3A4AA
    // §5.4 sub-options
    static let subTrack: UInt32 = 0x202125, subSelFill: UInt32 = 0x3A3C42, subSelLabel: UInt32 = 0xF2F4F7, subUnselLabel: UInt32 = 0xA3A4AA
    // §6.2 PICK
    static let slash: UInt32 = 0x6E7480, unitWord: UInt32 = 0xA3A4AA
    // §7 pattern
    static let picked: UInt32 = 0xC9CAD0, unpicked: UInt32 = 0x202125, missUnpickedBorder: UInt32 = 0x3A3C42
    static let passNumPicked: UInt32 = 0x151518, passNumUnpicked: UInt32 = 0x55565C, playhead: UInt32 = 0xFFFFFF
    static let playheadW: CGFloat = 2, playheadOut: CGFloat = 2
    // §8 tiles
    static let tileUnlit: UInt32 = 0x202125, tileUnlitNote: UInt32 = 0xD8DADE, tileUnlitName: UInt32 = 0x8A909A
    static let tileLitNote: UInt32 = 0xF2F4F7, tileLitName: UInt32 = 0xC9CAD0, tileLitFill: Double = 0.18, tileLitBorder: CGFloat = 2
    static let tileSoundNote: UInt32 = 0x151518, tileSoundName: UInt32 = 0x2A2B30
    static let duplicateOpacity: Double = 0.40   // RETIRED by KIT GRID PLAY §2.3 (a duplicate tile draws like any other); kept, unread
    /// KIT GRID PLAY §3.4: the next-to-drop rank's lit fill and border at this share of their opacity (grid and tiles). Tunable.
    static let nextToDropOpacity: Double = 0.55
    /// KIT GRID PLAY §5.3: the matching outline — a 1.5 pt inner stroke, #F2F4F7 at 45 % (grid and tiles). Tunable.
    static let matchStroke: UInt32 = 0xF2F4F7, matchAlpha: Double = 0.45, matchW: CGFloat = 1.5
    /// KIT GRID PLAY §4.1: the MAX chip's inks (fill = `orderChipFill`).
    static let maxLabel: UInt32 = 0xA3A4AA, maxValue: UInt32 = 0xECECEE
    // §9 ORDER
    static let orderChipFill: UInt32 = 0x202125, orderInk: UInt32 = 0xECECEE, plusBorder: UInt32 = 0x3A3C42, plusBorderW: CGFloat = 1.5, plusInk: UInt32 = 0xA3A4AA
    /// §4.2 / §7.3 / §9.4 the 42 % dim (the built `EuclideousLaneDimStyle.opacity`).
    static let dim: Double = 0.42
}

/// §3.4 one segment of the switch / ON units.
struct EuclideousKitSegLook: Equatable { var fill: EuclideousKitInk; var label: UInt32 }
func euclideousKitSegLook(selected: Bool) -> EuclideousKitSegLook {
    selected ? .init(fill: .hex(EuclideousKitCardLook.selFill), label: EuclideousKitCardLook.selLabel) : .init(fill: .clear, label: EuclideousKitCardLook.unselLabel)
}
/// §5.4 one sub-option.
func euclideousKitSubLook(selected: Bool) -> EuclideousKitSegLook {
    selected ? .init(fill: .hex(EuclideousKitCardLook.subSelFill), label: EuclideousKitCardLook.subSelLabel) : .init(fill: .clear, label: EuclideousKitCardLook.subUnselLabel)
}

/// §7.1 one pattern cell, by the ON unit.
struct EuclideousKitPatternCellLook: Equatable {
    var fill: EuclideousKitInk
    var border: UInt32? = nil, borderW: CGFloat = 0     // an INNER border
    var number: UInt32? = nil                           // PASSES: the pass number's ink
}
func euclideousKitPatternCellLook(count: EuclideousSwapCount, picked: Bool) -> EuclideousKitPatternCellLook {
    typealias C = EuclideousKitCardLook
    switch count {
    case .hits:   return .init(fill: .hex(picked ? C.picked : C.unpicked))
    case .misses: return picked ? .init(fill: .clear, border: C.picked, borderW: 2) : .init(fill: .clear, border: C.missUnpickedBorder, borderW: 1.5)
    case .passes: return .init(fill: .hex(picked ? C.picked : C.unpicked), number: picked ? C.passNumPicked : C.passNumUnpicked)
    }
}
/// §7.1 PASSES: the pass numbers hide when a cell is narrower than this (a 2-digit number at the small heavy type no longer fits — reported).
let euclideousKitPassNumberMinCellW: CGFloat = 12

/// §8.2 one RANKS tile; KIT GRID PLAY §2.3/§3.4/§5.3 (Paul 2026-12-12): a duplicate draws like any other tile (8.3 withdrawn — `opacity` stays 1); the
/// next-to-drop rank's lit fill and border at `nextToDropOpacity`; `match` = the 1.5 pt #F2F4F7 @45 % inner outline, drawn over any look (5.5: both show).
struct EuclideousDrumRankTileLook: Equatable {
    var fill: EuclideousKitInk
    var border: EuclideousKitInk? = nil, borderW: CGFloat = 0
    var note: UInt32, name: UInt32
    var opacity: Double = 1
    var match: Bool = false
}
func euclideousDrumRankTileLook(lit: Bool, sounding: Bool, nextToDrop: Bool = false, matching: Bool = false) -> EuclideousDrumRankTileLook {
    typealias C = EuclideousKitCardLook
    var look: EuclideousDrumRankTileLook
    if sounding { look = .init(fill: .lane(1), note: C.tileSoundNote, name: C.tileSoundName) }   // §8.2 lane100 fill (replaces the ring); sounding wins over next-to-drop
    else if lit {
        let k = nextToDrop ? C.nextToDropOpacity : 1   // §3.4 the fill and border fade; the text is unchanged
        look = .init(fill: .lane(C.tileLitFill * k), border: .lane(k), borderW: C.tileLitBorder, note: C.tileLitNote, name: C.tileLitName)
    } else { look = .init(fill: .hex(C.tileUnlit), note: C.tileUnlitNote, name: C.tileUnlitName) }
    look.match = matching
    return look
}
/// §8.3 — rank `rank` (1…8)'s note equals a lower-numbered rank's note.
func euclideousDrumRankDuplicate(pool: [UInt8], rank: Int) -> Bool {
    guard rank >= 2, rank - 1 < pool.count else { return false }
    let n = pool[rank - 1]
    return pool.prefix(rank - 1).contains(n)
}

/// §6.2 the ON unit's word (PICK's value line, VoiceOver).
func euclideousKitUnitWord(_ c: EuclideousSwapCount) -> String { c == .hits ? "HITS" : (c == .misses ? "MISSES" : "PASSES") }
/// §6.5 DELAY's value: "+n".
func euclideousKitDelayText(_ n: Int) -> String { "+\(max(0, n))" }

// MARK: - §11 VoiceOver (labels and values; pure so they're tested)

/// §11.1 the SWAP | LAYER switch: "Second drum", value "swap" / "layer" / "off".
func euclideousKitSwitchSpoken(on: Bool, layer: Bool) -> (label: String, value: String) { ("Second drum", on ? (layer ? "layer" : "swap") : "off") }
/// §11.2 ON: "On", value the unit.
func euclideousKitOnSpoken(_ c: EuclideousSwapCount) -> (label: String, value: String) { ("On", euclideousKitUnitWord(c).lowercased()) }
/// §11.3 PICK: two adjustable elements, "Pick" and "Of", value "5 passes" / "7 passes".
func euclideousKitPickSpoken(pick: Int, of: Int, count: EuclideousSwapCount) -> (pick: String, of: String) {
    let w = euclideousKitUnitWord(count).lowercased()
    return ("\(pick) \(w)", "\(of) \(w)")
}
/// §11.4 DELAY: "Delay", value "2 steps".
func euclideousKitDelaySpoken(_ n: Int) -> String { n == 1 ? "1 step" : "\(max(0, n)) steps" }
/// §11.5, re-ruled by KIT GRID PLAY §6.3 (Paul 2026-12-12): a RANKS tile on a DRUM lane — "Note 54", value "on" / "off" as built, no role any more,
/// plus ", next to drop" while §3.4 marks it.
func euclideousDrumRankTileSpoken(note: Int, lit: Bool, nextToDrop: Bool = false) -> (label: String, value: String) {
    ("Note \(note)", euclideousKitRankSpokenValue(lit: lit, nextToDrop: nextToDrop))
}
/// KIT GRID PLAY §6.3: the value a DRUM lane's KIT grid cell and RANKS tile read — "on" / "off" (as built), ", next to drop" added while §3.4 applies.
func euclideousKitRankSpokenValue(lit: Bool, nextToDrop: Bool) -> String { (lit ? "on" : "off") + (nextToDrop ? ", next to drop" : "") }
/// KIT GRID PLAY §6.1: the MAX chip — "Maximum ranks", adjustable, value "4" or "all".
func euclideousKitMaxSpoken(_ m: Int) -> (label: String, value: String) { ("Maximum ranks", m >= 8 ? "all" : "\(max(1, m))") }
/// MAX SELECTOR (Paul 2026-12-12): the eight segments, 1 … 7 then ALL (8) — the title each draws and what VoiceOver calls it ("Maximum ranks 3", "Maximum ranks all").
func euclideousKitMaxSegTitle(_ m: Int) -> String { m >= 8 ? "ALL" : "\(max(1, m))" }
func euclideousKitMaxSegSpoken(_ m: Int) -> String { "Maximum ranks " + (m >= 8 ? "all" : "\(max(1, m))") }
/// §11.6 a pop-up cell: "Rank 3, repeat" (MELODIC) or "Note 54, repeat" (DRUM), value "times 3" when it is the selected REPEAT cell.
func euclideousRanksPopupCellSpoken(drumNote: Int?, rank: Int, role: EuclideousRankRole, lit: Bool, selected: Bool, repeatCount: Int) -> (label: String, value: String) {
    let head = drumNote.map { "Note \($0)" } ?? "Rank \(rank)"
    let value: String = !lit ? "off" : ((selected && role == .repeats) ? "times \(max(2, min(4, repeatCount)))" : "")
    return ("\(head), \(role.spoken)", value)
}
/// §11.7 the ORDER chip: "Order", value the order's name.
func euclideousKitOrderSpoken(_ m: EuclideousOrderMode) -> (label: String, value: String) { ("Order", euclideousOrderModeName(m).lowercased()) }

// MARK: - §10 the RANKS pop-up (both modes; board K)

/// §10.1 one role cell: selected #C9CAD0 (on a lit rank's REPEAT cell, "×n" in #151518 heavy); unselected in a lit column #24262C; an unlit column
/// #1E2025 (C2.2 stands). No lane colour.
struct EuclideousRanksPopupCellLook: Equatable { var fill: UInt32; var label: String?; var labelInk: UInt32 }
func euclideousRanksPopupCellLook(lit: Bool, selected: Bool, role: EuclideousRankRole, repeatCount: Int) -> EuclideousRanksPopupCellLook {
    if !lit { return .init(fill: 0x1E2025, label: nil, labelInk: 0x151518) }
    if selected { return .init(fill: 0xC9CAD0, label: role == .repeats ? "×\(max(2, min(4, repeatCount)))" : nil, labelInk: 0x151518) }
    return .init(fill: 0x24262C, label: nil, labelInk: 0x151518)
}
/// §10.2 a DRUM column header: the kit note (big) over its name (small); lit: note lane100 (`nil` here = the lane colour), name #C9CAD0;
/// unlit: note #5A5E66, name #4A4D55. MELODIC headers stay the rank numbers as built.
struct EuclideousRanksPopupHeaderLook: Equatable { var noteInk: UInt32?; var nameInk: UInt32 }
func euclideousRanksPopupDrumHeaderLook(lit: Bool) -> EuclideousRanksPopupHeaderLook {
    lit ? .init(noteInk: nil, nameInk: 0xC9CAD0) : .init(noteInk: 0x5A5E66, nameInk: 0x4A4D55)
}
/// §10.4 a PASS chip: filled `stackRankColour(rank)`, ink #151518 on ranks 6–8 and #ECECEE on 1–5; a pedal entry #24262C / #AAB0BA (B3.2).
struct EuclideousPassChipLook: Equatable { var rankFill: Int?; var fill: UInt32?; var ink: UInt32 }   // rankFill = draw stackRankColour(rankFill)
func euclideousPassChipLook(rank: Int, pedal: Bool) -> EuclideousPassChipLook {
    if pedal { return .init(rankFill: nil, fill: 0x24262C, ink: 0xAAB0BA) }
    return .init(rankFill: max(1, min(8, rank)), fill: nil, ink: rank >= 6 ? 0x151518 : 0xECECEE)
}
/// §10.4 the chip's label: the rank number (MELODIC) or the kit note (DRUM).
func euclideousPassChipLabel(rank: Int, drumPool: [UInt8]?) -> String {
    guard let p = drumPool else { return "\(rank)" }
    return rank >= 1 && rank - 1 < p.count ? "\(p[rank - 1])" : "\(rank)"
}
/// §10.4 / §2.3 the pass the PASS row shows — the builder's pass for ORDER entry `order`, before SHIFT. DRUM lanes: the lit kit ranks (rank order, no
/// BASS), every rank ONCE (KIT GRID PLAY §1.1); MELODIC: the lit order (+ BASS) with the melodic roles — both through `euclideousRowsDisplayPass`.
func euclideousRanksPopupPass(line: EuclidLine, lane: Int, drumLit: [Bool]?, order: EuclideousOrderMode) -> [Int] {
    if let lit = drumLit {
        var o = EuclideousLitOrder(); for k in 0..<min(8, lit.count) where lit[k] { o.append(k) }
        return euclideousRowsDisplayPass(litOrder: o, bassOn: false, order: order, roles: 0, repeats: 0, lane: lane, passIndex: 0).array   // KIT GRID PLAY §1.1: no roles on a DRUM lane
    }
    return euclideousRowsDisplayPass(litOrder: line.litOrderResolved, bassOn: line.notesBassOnResolved, order: order,
                                     roles: line.notesRankRolesResolved, repeats: line.notesRankRepeats ?? 0, lane: lane, passIndex: 0).array
}
/// The pedal rank in play (0 = none) for the PASS row's neutral chips — the builder's pick (the lowest PEDAL in play).
func euclideousRanksPopupPedal(line: EuclidLine, drumLit: [Bool]?) -> Int {
    if drumLit != nil { return 0 }   // KIT GRID PLAY §1.1: no roles (so no PEDAL) on a DRUM lane
    let rip = euclideousRowsRanksInPlay(litOrder: line.litOrderResolved, bassOn: line.notesBassOnResolved)
    for r in 1...8 where line.notesRankRole(r) == .pedal && rip.asc.contains(r) { return r }
    return 0
}
