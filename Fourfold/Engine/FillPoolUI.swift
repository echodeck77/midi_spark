//  FillPoolUI.swift — FILL POOL ferry (Paul 2026-12-12, `Docs/ferry-fill-pool.md`) §3, §4, §6: the PURE layer of a DRUM lane's row 3 (the POOL
//  tile — a POOL button and four slot tiles — and the LAND tile) and of the POOL pop-up (a header and five rows: label, DRUM | KIT, the note
//  selector). Every frame, look and VoiceOver string; CoreGraphics only (test target). The views (FillPoolViews.swift, EuclideousPage) paint
//  these and nothing else. The pick, the row edits and the template helpers are in Derivations.swift (`// MARK: - FILL POOL`).
//  Sizes are pt at FILL TAB V2's reference (a 360 × 231 content area); GEOMETRY AND LOOKS ARE DEVICE-OWED.

import CoreGraphics

enum EuclideousFillPoolMetrics {
    // §3.2 row 3
    static let landW: CGFloat = 60.5
    // §3.3 / §3.4 inside the tiles
    static let tileInset: CGFloat = 4, tileGap: CGFloat = 3, buttonW: CGFloat = 48
    static let numberFont: CGFloat = 9.5, nameFont: CGFloat = 6, numberNameGap: CGFloat = 1          // §3.3 a slot tile
    static let buttonFont: CGFloat = 6.5, buttonTracking: CGFloat = 0.12, buttonGap: CGFloat = 3, buttonChevron: CGFloat = 6, buttonChevronStroke: CGFloat = 1.4
    static let landLabelFont: CGFloat = 5, landNoteFont: CGFloat = 8.5, landTracking: CGFloat = 0.12, landGap: CGFloat = 1   // §3.4
    /// The off-template dashed line under a number (the KIT tab's treatment, DRUM KIT TAB 3.4, at this tile's size).
    static let dashW: CGFloat = 12, dashStroke: CGFloat = 1
    // §4.1 / §4.2 the pop-up
    static let popInset: CGFloat = 8, popGap: CGFloat = 5, popHeaderH: CGFloat = 20, popRowH: CGFloat = 33, popRadius: CGFloat = 7, popBorder: CGFloat = 0.5
    static let popCloseW: CGFloat = 24, popTitleFont: CGFloat = 7.5, popTitleTracking: CGFloat = 0.14, popCloseStroke: CGFloat = 1.3, popCloseGlyph: CGFloat = 7
    // §4.3 a row
    static let popLabelW: CGFloat = 38, popLabelFont: CGFloat = 7, popLabelTracking: CGFloat = 0.08
    static let popSourceW: CGFloat = 84, popSourceFont: CGFloat = 6, popSourceLess: CGFloat = 9, popNameGap: CGFloat = 2, popNameFont: CGFloat = 5.5, popNameTracking: CGFloat = 0.1
    static let popChevronW: CGFloat = 32, popSelectorGap: CGFloat = 2, popChevron: CGFloat = 11, popChevronStroke: CGFloat = 1.3
    static let popNumberFont: CGFloat = 14, popNoteNameFont: CGFloat = 7, popNumberNameGap: CGFloat = 5
    /// The pop-up's natural height: inset + header + five (gap + row) + inset = 226.
    static var popNaturalH: CGFloat { popInset * 2 + popHeaderH + 5 * (popGap + popRowH) }
}

// MARK: - §3.3 / §3.4 the tiles' inner frames (TILE-local)

/// §3.3 the POOL tile: inset 4, gap 3, the full inner height — the POOL button (48 wide), then four slot tiles of equal widths.
func euclideousFillPoolTileFrames(tileSize: CGSize) -> (button: CGRect, slots: [CGRect]) {
    typealias M = EuclideousFillPoolMetrics
    let h = max(1, tileSize.height - 2 * M.tileInset)
    let button = CGRect(x: M.tileInset, y: M.tileInset, width: M.buttonW, height: h)
    let w = max(1, (tileSize.width - 2 * M.tileInset - M.buttonW - 4 * M.tileGap) / 4)
    let slots = (0..<4).map { CGRect(x: button.maxX + M.tileGap + CGFloat($0) * (w + M.tileGap), y: M.tileInset, width: w, height: h) }
    return (button, slots)
}
/// §3.4 the LAND tile: inset 4, one toggle filling it.
func euclideousFillPoolLandFrame(tileSize: CGSize) -> CGRect {
    let i = EuclideousFillPoolMetrics.tileInset
    return CGRect(x: i, y: i, width: max(1, tileSize.width - 2 * i), height: max(1, tileSize.height - 2 * i))
}

// MARK: - §3.3 / §3.4 / §3.7 looks (only a LIT slot and LAND ON return the lane colour)

enum EuclideousFillPoolLook {
    static let buttonFill: UInt32 = 0x33363D, buttonInk: UInt32 = 0xF2F4F7, buttonChevron: UInt32 = 0xAAB0BA                  // §3.3 the POOL button
    static let unlitFill: UInt32 = 0x22242A                                                                                  // §3.3 / §3.4
    static let litNumber: UInt32 = 0xF2F4F7, litName: UInt32 = 0xC9CDD5, unlitNumber: UInt32 = 0x8A909A, unlitName: UInt32 = 0x6B707A
    static let offNumber: UInt32 = 0x6E7480, offName: UInt32 = 0x55565C                                                      // the KIT tab's off-template inks
    static let litFill: Double = 0.2, litBorderW: CGFloat = 1                                                                // lane20 fill, a 1 pt lane100 inner border
    // §4 the pop-up
    static let popFill: UInt32 = 0x2B2E35, popBorder: UInt32 = 0x3A3D44, popTitle: UInt32 = 0xF2F4F7
    static let popControl: UInt32 = 0x22242A, popGlyph: UInt32 = 0xC9CDD5                                                    // close, ‹ › and the value box
    static let popNumber: UInt32 = 0xF2F4F7, popNoteName: UInt32 = 0x8A909A, popTemplateName: UInt32 = 0x8A909A
}

/// One tile's look: its ground, an inner border, the two inks (a slot: number + name; LAND and a pop-up label: `number` is the note / the
/// label's ink, `name` the small "LAND" word) and whether the dashed off-template line draws under the number.
struct EuclideousFillPoolTileLook: Equatable {
    var fill: EuclideousKitInk
    var border: EuclideousKitInk? = nil
    var borderW: CGFloat = 0
    var number: UInt32
    var name: UInt32
    var dashed = false
}
/// §3.3 a slot tile. Lit: lane20 fill, a 1 pt lane100 inner border, number #F2F4F7, name #C9CDD5. Unlit: #22242A, #8A909A, #6B707A.
/// Off-template (over either look): number #6E7480, name #55565C, the dashed line under the number.
func euclideousFillPoolSlotLook(lit: Bool, offTemplate: Bool) -> EuclideousFillPoolTileLook {
    typealias K = EuclideousFillPoolLook
    var l = lit ? EuclideousFillPoolTileLook(fill: .lane(K.litFill), border: .lane(1), borderW: K.litBorderW, number: K.litNumber, name: K.litName)
                : EuclideousFillPoolTileLook(fill: .hex(K.unlitFill), number: K.unlitNumber, name: K.unlitName)
    if offTemplate { l.number = K.offNumber; l.name = K.offName; l.dashed = true }
    return l
}
/// §3.4 the LAND toggle. On: the selected look, label #C9CDD5, note #F2F4F7. Off: #22242A, label #6B707A, note #8A909A. Off-template as §3.3
/// (the note takes #6E7480 and the dashed line; the word "LAND" keeps its ink — it isn't the note's name).
func euclideousFillPoolLandLook(on: Bool, offTemplate: Bool) -> EuclideousFillPoolTileLook {
    typealias K = EuclideousFillPoolLook
    var l = on ? EuclideousFillPoolTileLook(fill: .lane(K.litFill), border: .lane(1), borderW: K.litBorderW, number: K.litNumber, name: K.litName)
               : EuclideousFillPoolTileLook(fill: .hex(K.unlitFill), number: K.unlitNumber, name: K.unlitName)
    if offTemplate { l.number = K.offNumber; l.dashed = true }
    return l
}
/// §4.3 a pop-up row's label toggle ("1"–"4", "LAND") in §3.3's lit and unlit looks — the lane colour when on. Never the off-template look
/// (the label names the row; its note is in the value box).
func euclideousFillPoolLabelLook(on: Bool) -> EuclideousFillPoolTileLook { euclideousFillPoolSlotLook(lit: on, offTemplate: false) }
/// §4.3 the value box's inks: number #F2F4F7, name #8A909A; off-template as §3.3.
func euclideousFillPoolValueLook(offTemplate: Bool) -> EuclideousFillPoolTileLook {
    typealias K = EuclideousFillPoolLook
    return offTemplate ? EuclideousFillPoolTileLook(fill: .hex(K.popControl), number: K.offNumber, name: K.offName, dashed: true)
                       : EuclideousFillPoolTileLook(fill: .hex(K.popControl), number: K.popNumber, name: K.popNoteName)
}
/// A pop-up row's label text: "1"–"4", "LAND".
func euclideousFillPoolRowTitle(row: Int) -> String { row >= 0 && row < 4 ? "\(row + 1)" : "LAND" }

// MARK: - §4 the pop-up's frames (POP-UP-local; the pop-up itself takes the lane card's body — the frame the RANKS pop-up uses)

struct EuclideousFillPoolPopupRow: Equatable {
    var frame = CGRect.zero
    var label = CGRect.zero                               // §4.3 the on/off label, 38 wide
    var source = CGRect.zero                              // the DRUM | KIT switch (84 wide, the row's height less 9)
    var sourceName = CGRect.zero                          // the effective template's name, 2 under it
    var down = CGRect.zero, value = CGRect.zero, up = CGRect.zero   // ‹ 32 · the value box · › 32, 2 apart
}
struct EuclideousFillPoolPopupLayout: Equatable {
    var size = CGSize.zero
    var title = CGRect.zero, close = CGRect.zero          // §4.2 the header: "POOL" leading, the close button (24 × 20) trailing
    var rows: [EuclideousFillPoolPopupRow] = []           // 1, 2, 3, 4, LAND
    var scale: CGFloat = 1                                // < 1 only if the body is shorter than the natural 226 (no layout today)
    var contentH: CGFloat = 0
}
/// §4.2 / §4.3 — the pop-up inside a body of `size`: inset 8, top to bottom 5 apart — a header 20 tall, then five rows 33 tall. Each row,
/// left to right 5 apart: the label (38), the source (84), the note selector (the rest: ‹ 32, the value box, › 32, 2 apart). A body shorter
/// than 226 scales every vertical size by one factor; a taller one leaves the rest of the body empty under the rows (sizes are the spec's).
func euclideousFillPoolPopupLayout(size: CGSize) -> EuclideousFillPoolPopupLayout {
    typealias M = EuclideousFillPoolMetrics
    var L = EuclideousFillPoolPopupLayout()
    L.size = size
    let k = min(1, max(0.1, size.height / M.popNaturalH))
    L.scale = k
    let inset = M.popInset, gap = M.popGap * k, headerH = M.popHeaderH * k, rowH = M.popRowH * k
    let w = max(1, size.width - 2 * inset)
    L.close = CGRect(x: inset + w - M.popCloseW, y: inset * k, width: M.popCloseW, height: headerH)
    L.title = CGRect(x: inset, y: inset * k, width: max(1, w - M.popCloseW - M.popGap), height: headerH)
    var y = inset * k + headerH
    for _ in 0..<5 {
        y += gap
        var r = EuclideousFillPoolPopupRow()
        r.frame = CGRect(x: inset, y: y, width: w, height: rowH)
        r.label = CGRect(x: inset, y: y, width: M.popLabelW, height: rowH)
        let sx = r.label.maxX + M.popGap
        let switchH = max(1, rowH - M.popSourceLess * k)
        r.source = CGRect(x: sx, y: y, width: M.popSourceW, height: switchH)
        r.sourceName = CGRect(x: sx, y: y + switchH + M.popNameGap * k, width: M.popSourceW, height: max(1, rowH - switchH - M.popNameGap * k))
        let selX = sx + M.popSourceW + M.popGap, selW = max(1, inset + w - selX)
        r.down = CGRect(x: selX, y: y, width: M.popChevronW, height: rowH)
        r.up = CGRect(x: selX + selW - M.popChevronW, y: y, width: M.popChevronW, height: rowH)
        r.value = CGRect(x: r.down.maxX + M.popSelectorGap, y: y, width: max(1, r.up.minX - r.down.maxX - 2 * M.popSelectorGap), height: rowH)
        L.rows.append(r)
        y += rowH
    }
    L.contentH = y + inset * k
    return L
}

/// §4.1 the pop-up opens from POOL and closes on the close button, a tap outside it, or POOL again: the one open/close decision for a POOL tap.
/// (As with the RANKS pop-up the open pop-up covers its own button, so "POOL again" is reachable only where the button shows.)
func euclideousFillPoolPopupToggled(open: Int?, lane: Int) -> Int? { open == lane ? nil : lane }

// MARK: - §5.1 the bar cells' six rows

/// §5.1 a note's height in a DRUM lane's bar cell: 0.4 of its row's height (the row = a sixth of the notes area). FILL TWO §3.9: 1.25 pt at least
/// (was 2 — the half-height cells' rows are 4 pt, so 0.4 of a row is 1.6).
func euclideousFillDrumCellNoteHeight(band: CGFloat) -> CGFloat { max(1.25, band * 0.4) }
/// §5.1 a row's note frame in the cell's notes area: centred in row `row` of six (0 LAND · 1–4 the slots · 5 DRUM).
func euclideousFillDrumCellNoteY(area: CGRect, row: Int) -> CGFloat {
    let band = area.height / CGFloat(EuclideousFillDrumRow.count)
    return area.minY + (CGFloat(max(0, min(EuclideousFillDrumRow.count - 1, row))) + 0.5) * band - euclideousFillDrumCellNoteHeight(band: band) / 2
}

// MARK: - §6 VoiceOver (U+2019 for apostrophes; note names spoken as the page speaks them everywhere — "C sharp 3")

/// §6.2 / §6.3 a slot tile, the LAND tile and a pop-up row's label: a toggle "Fill drum 1, 50, D3" / "Fill land, 49, C sharp 3", adding
/// ", off template" when its note isn't in its side's template; value "on" or "off".
func euclideousFillPoolToggleSpoken(row: Int, note: Int, on: Bool, offTemplate: Bool) -> (label: String, value: String) {
    let n = max(0, min(127, note))
    let who = row >= 0 && row < 4 ? "Fill drum \(row + 1)" : "Fill land"
    return ("\(who), \(n), \(euclideousAccessibleNoteName(UInt8(n), flatKey: false))" + (offTemplate ? ", off template" : ""), on ? "on" : "off")
}
/// §6.1 the POOL button (no hint).
let euclideousFillPoolButtonSpoken = "Fill pool"
/// §6.1 the pop-up's header, where VoiceOver lands when it opens.
let euclideousFillPoolPopupSpoken = "Fill pool"
/// §6.4 the source: a group "Fill drum 1 source" / "Fill land source", buttons "Drum" and "Kit", then the template's name as static text.
func euclideousFillPoolSourceGroupSpoken(row: Int) -> String { row >= 0 && row < 4 ? "Fill drum \(row + 1) source" : "Fill land source" }
func euclideousFillPoolSourceSpoken(_ s: EuclideousFillSource) -> String { s == .drum ? "Drum" : "Kit" }
/// §6.5 the selector: an adjustable "Fill drum 1 note" / "Fill land note", value "50, D3"; the chevrons "Fill drum 1 down" / "Fill drum 1 up".
func euclideousFillPoolNoteSpoken(row: Int, note: Int) -> (label: String, value: String) {
    let n = max(0, min(127, note))
    return ((row >= 0 && row < 4 ? "Fill drum \(row + 1)" : "Fill land") + " note", "\(n), \(euclideousAccessibleNoteName(UInt8(n), flatKey: false))")
}
func euclideousFillPoolChevronSpoken(row: Int, up: Bool) -> String { (row >= 0 && row < 4 ? "Fill drum \(row + 1)" : "Fill land") + (up ? " up" : " down") }
/// §6.6 the close button.
let euclideousFillPoolCloseSpoken = "Close"
