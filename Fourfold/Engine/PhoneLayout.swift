//  PhoneLayout.swift
//  FOURFOLD MINI MELODIC SEQUENCER 1 (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §3–§6 — the PHONE page as pure functions: which of its two variants is drawn, its scale, every frame, and what the box is
//  showing. Foundation + CoreGraphics only; § numbers are the ferry's. `EuclideousPage.phoneBody` draws from these and nothing else, and `PhoneLayoutTests` sweeps them.
//
//  Only the Mini uses PHONE, at every size; Fourfold never does (§3.1): `fourfoldPageSizing` picks the class from the product. FULL and COMPACT are untouched.

import Foundation
import CoreGraphics

// MARK: - §3 sizes

/// §3.4: TALL has 74 pt lane strips with a count; SHORT has Compact's 50 pt ones.
enum EuclideousPhoneVariant: CaseIterable { case tall, short }

enum EuclideousPhoneMetrics {
    // §3.3 the page: 6 all round, blocks 6 apart. The app's own transport row sits above the page, 6 under the top inset; the page's top padding is the 6 between them.
    static let pad: CGFloat = 6, gap: CGFloat = 6
    static let transportH: CGFloat = 44                                                             // Paul 2026-12-25: one slim row (Fourfold's is 52)
    // §4.1 the header
    static let headerH: CGFloat = 44, headerGap: CGFloat = 4, iconW: CGFloat = 36, masterW: CGFloat = 44
    // §5.2 TALL's panel and strips (SHORT's are `EuclideousCompactMetrics`)
    static let panelPad: CGFloat = 4, stripH: CGFloat = 74, stripGap: CGFloat = 3, stripRadius: CGFloat = 10, stripPad: CGFloat = 3, stripInner: CGFloat = 4
    static let columnW: CGFloat = 44, columnTopH: CGFloat = 24, columnGap: CGFloat = 3
    static let panelRadius: CGFloat = 12                                                            // §5.1
    // §6 the box
    static let boxRadius: CGFloat = 12, boxPad: CGFloat = 6, tabRowH: CGFloat = 40, tabGap: CGFloat = 3, tabToView: CGFloat = 6, laneLine: CGFloat = 2

    // §3.4–§3.6 the smallest sizes at which everything is whole, from the views' own numbers (`PhoneLayoutTests` finds the same ones by sweeping every view)
    /// The tallest grid: the riff grid's eight 24 pt rows and its rails, 269.
    static var gridMinH: CGFloat { typealias R = EuclideousRiffPanelMetrics; return 8 * R.minRowH + 7 * R.rowGap + R.gridToRails + R.railsH }
    /// The tallest lane tab: STACK's seven 28 pt rows, 226.
    static var bodyMinH: CGFloat { typealias S = EuclideousPlayAsRowsLayout; return 7 * S.rowH + 6 * S.gap }
    /// The widest lane tab: RIFF, whose STRIDE box needs 348.
    static let bodyMinW: CGFloat = 348
    static var boxMinH: CGFloat { max(2 * boxPad + tabRowH + tabToView + gridMinH, 2 * boxPad + 2 * tabRowH + tabGap + tabToView + bodyMinH) }   // 327 either way
    static func panelH(_ v: EuclideousPhoneVariant) -> CGFloat { v == .tall ? 4 * stripH + 3 * stripGap + 2 * panelPad : EuclideousCompactMetrics.stripsPanelH }   // 313 · 219
    /// The page's smallest height, less its safe-area insets and less the app's transport row: 708 · 614.
    static func minH(_ v: EuclideousPhoneVariant) -> CGFloat { pad + headerH + gap + panelH(v) + gap + boxMinH + pad }
    static let minW: CGFloat = 372                                                                  // bodyMinW + the box's and the page's padding
    static let maxW: CGFloat = 440                                                                  // §3.6: the page flexes from 375 to 440; a wider view keeps it 440 wide, centred
}

/// §3.3: the page's part of the app's screen (`safe`: the screen less its insets): all of it below the transport row.
func euclideousPhoneAppPage(safe: CGSize) -> CGSize {
    CGSize(width: safe.width, height: max(1, safe.height - EuclideousPhoneMetrics.pad - EuclideousPhoneMetrics.transportH))
}

/// §3.5: how the page is laid out in `safe`, the view less its safe-area insets. Never above 1×. Where SHORT doesn't fit, the page is laid out larger and drawn smaller, whole: its height always fills `safe`, its width as far as 440
/// allows, and what is left over is split between the two sides.
func euclideousPhoneFit(safe: CGSize) -> EuclideousScaleFit {
    typealias M = EuclideousPhoneMetrics
    let byW = safe.width / M.minW, byH = safe.height / M.minH(.short)
    let s = max(0.05, min(1, byW, byH))
    // At the minimum the numbers are the minimum itself, not a division's idea of it: the views' own floors compare exactly.
    let h = s == 1 ? safe.height : s == byH ? M.minH(.short) : max(M.minH(.short), safe.height / s)
    let w = min(M.maxW, s == 1 ? safe.width : s == byW ? M.minW : max(M.minW, safe.width / s))
    return EuclideousScaleFit(renderSize: CGSize(width: w, height: h), scale: s, origin: CGPoint(x: (safe.width - w * s) / 2, y: 0), scaled: s < 1)
}

/// §3.4: TALL where every lane tab and every grid is whole under it. A pure function of the height, so a resize there and back lays out as a fresh page does (§9 test 7).
func euclideousPhoneVariant(height: CGFloat) -> EuclideousPhoneVariant { height >= EuclideousPhoneMetrics.minH(.tall) ? .tall : .short }

// MARK: - §3.3, §4, §5, §6 the frames

/// Every frame of the page, in its own points (0,0 = the page's top-left corner; it is laid out at `euclideousPhoneFit`'s size).
struct EuclideousPhoneLayout: Equatable {
    var variant: EuclideousPhoneVariant
    var size: CGSize
    // §4.1, left to right
    var riffMaster: CGRect, undo: CGRect, redo: CGRect, status: CGRect, load: CGRect, settings: CGRect, stackMaster: CGRect
    // §5
    var lanesPanel: CGRect, strips: [CGRect]
    // §6: GRIDS has one tab row over its view, LANE n two over the tab's card body
    var box: CGRect
    var gridTabs: CGRect, gridView: CGRect
    var laneTabs: CGRect, laneBody: CGRect
    /// §7.1: HARMONY, settings and LOAD fill everything below the header.
    var page: CGRect
    var header: [CGRect] { [riffMaster, undo, redo, status, load, settings, stackMaster] }
}

/// `variant` is for the sweep alone, which looks for each variant's smallest size; the page never passes one.
func euclideousPhoneLayout(size: CGSize, variant: EuclideousPhoneVariant? = nil) -> EuclideousPhoneLayout {
    typealias M = EuclideousPhoneMetrics
    let v = variant ?? euclideousPhoneVariant(height: size.height), w = max(1, size.width - 2 * M.pad)
    // §5 the lanes panel
    let panel = CGRect(x: M.pad, y: M.pad + M.headerH + M.gap, width: w, height: M.panelH(v))
    let inset = v == .tall ? M.panelPad : EuclideousCompactMetrics.panelPad
    let stripH = v == .tall ? M.stripH : EuclideousCompactMetrics.laneStripH, pitch = stripH + (v == .tall ? M.stripGap : EuclideousCompactMetrics.laneStripGap)
    let strips = (0..<4).map { CGRect(x: panel.minX + inset, y: panel.minY + inset + CGFloat($0) * pitch, width: max(1, w - 2 * inset), height: stripH) }
    // §4.2 the masters stand over the strips' PLAY columns
    let parts = euclideousPhoneStripParts(strips[0], variant: v), y = M.pad
    func icon(_ x: CGFloat) -> CGRect { CGRect(x: x, y: y, width: M.iconW, height: M.headerH) }
    let riff = CGRect(x: parts.playRiff.minX, y: y, width: M.masterW, height: M.headerH), stack = CGRect(x: parts.playStack.minX, y: y, width: M.masterW, height: M.headerH)
    let undo = icon(riff.maxX + M.headerGap), redo = icon(undo.maxX + M.headerGap)
    let settings = icon(stack.minX - M.headerGap - M.iconW), load = icon(settings.minX - M.headerGap - M.iconW)
    let statusX = redo.maxX + M.headerGap
    // §6 the box takes the rest
    let top = panel.maxY + M.gap, box = CGRect(x: M.pad, y: top, width: w, height: max(1, size.height - M.pad - top))
    let inner = CGRect(x: box.minX + M.boxPad, y: box.minY + M.boxPad, width: max(1, w - 2 * M.boxPad), height: max(1, box.height - 2 * M.boxPad))
    func rows(_ n: Int) -> (tabs: CGRect, view: CGRect) {
        let h = CGFloat(n) * M.tabRowH + CGFloat(n - 1) * M.tabGap, vy = inner.minY + h + M.tabToView
        return (CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: h), CGRect(x: inner.minX, y: vy, width: inner.width, height: max(1, inner.maxY - vy)))
    }
    let grids = rows(1), lane = rows(2)
    return EuclideousPhoneLayout(variant: v, size: size, riffMaster: riff, undo: undo, redo: redo,
                                 status: CGRect(x: statusX, y: y, width: max(1, load.minX - M.headerGap - statusX), height: M.headerH), load: load, settings: settings, stackMaster: stack,
                                 lanesPanel: panel, strips: strips, box: box, gridTabs: grids.tabs, gridView: grids.view, laneTabs: lane.tabs, laneBody: lane.view,
                                 page: CGRect(x: M.pad, y: panel.minY, width: w, height: max(1, size.height - M.pad - panel.minY)))
}

/// §5.2–§5.5: a strip's parts. TALL: a leading column (the edit button over PLAY RIFF), the steps, a trailing one (the count over PLAY STACK). SHORT: Compact's strip, its lane chip the edit button, and no count (`count` is `.zero`).
/// `editHit`: the column's width by 30 in TALL, up to the strip's top edge and down to PLAY RIFF; Compact's own chip target in SHORT.
struct EuclideousPhoneStripParts: Equatable { var edit: CGRect, editHit: CGRect, playRiff: CGRect, steps: CGRect, count: CGRect, playStack: CGRect }
func euclideousPhoneStripParts(_ r: CGRect, variant: EuclideousPhoneVariant) -> EuclideousPhoneStripParts {
    typealias M = EuclideousPhoneMetrics
    if variant == .short {
        let c = euclideousCompactStripParts(stripRect: r)
        return EuclideousPhoneStripParts(edit: c.chip, editHit: c.chipHit, playRiff: c.playRiff, steps: c.steps, count: .zero, playStack: c.playStack)
    }
    let y = r.minY + M.stripPad, h = r.height - 2 * M.stripPad, lead = r.minX + M.stripPad, trail = r.maxX - M.stripPad - M.columnW
    func top(_ x: CGFloat) -> CGRect { CGRect(x: x, y: y, width: M.columnW, height: M.columnTopH) }
    func play(_ x: CGFloat) -> CGRect { CGRect(x: x, y: y + M.columnTopH + M.columnGap, width: M.columnW, height: max(1, h - M.columnTopH - M.columnGap)) }
    let sx = lead + M.columnW + M.stripInner
    return EuclideousPhoneStripParts(edit: top(lead), editHit: CGRect(x: lead, y: r.minY, width: M.columnW, height: play(lead).minY - r.minY), playRiff: play(lead),
                                     steps: CGRect(x: sx, y: y, width: max(1, trail - M.stripInner - sx), height: h), count: top(trail), playStack: play(trail))
}

/// §5.3 the count, live: "7/16". A lane that takes its rhythm from another counts what it plays.
func euclideousPhoneCount(lane: Int, lines: [EuclidLine]) -> (text: String, spoken: String) {
    let c = euclideousRhythmTabCounts(lane: lane, lines: lines)
    return ("\(c.hits)/\(c.steps)", "\(c.hits) of \(c.steps) hits")
}

// MARK: - §3.3 the app's transport row

/// Paul 2026-12-25: Fourfold's transport row as one slim line, 44 tall, without the slider. Every button is Fourfold's size at every width from 375; the gaps come down first, then the two readouts (the tempo from 56, the position from 84).
/// Local to the row, in its own points; under the page's narrowest width it is laid out there and drawn at `scale`, as the page is.
struct EuclideousPhoneTransport: Equatable {
    var scale: CGFloat
    var play: CGRect, stop: CGRect, minus: CGRect, tempo: CGRect, plus: CGRect, bluetooth: CGRect, position: CGRect
    var all: [CGRect] { [play, stop, minus, tempo, plus, bluetooth, position] }
}
func euclideousPhoneTransport(width: CGFloat) -> EuclideousPhoneTransport {
    typealias M = EuclideousPhoneMetrics
    let scale = min(1, max(0.05, width / M.minW)), w = max(M.minW, width)
    let play = CGSize(width: 52, height: 40), step = CGSize(width: 36, height: 36), blue = CGSize(width: 44, height: 36)   // `FourfoldAppView.transportBar`'s
    let tempoW: CGFloat = 48, positionW: CGFloat = 76, grown: CGFloat = 8                                                  // …whose tempo is 56 wide and whose position is 84
    let room = w - 2 * M.pad - 2 * play.width - 2 * step.width - blue.width - tempoW - positionW
    let gap = min(4, room / 6), afterGaps = room - 6 * gap, more = min(grown, afterGaps / 2)
    let group = gap + min(8, (afterGaps - 2 * more) / 3)                                                                   // between the groups Fourfold has 12
    var x = M.pad
    func put(_ s: CGSize, then g: CGFloat) -> CGRect { defer { x += s.width + g }; return CGRect(x: x, y: (M.transportH - s.height) / 2, width: s.width, height: s.height) }
    let p = put(play, then: gap), s = put(play, then: group), minus = put(step, then: gap)
    let tempo = put(CGSize(width: tempoW + more, height: M.transportH), then: gap), plus = put(step, then: group), bt = put(blue, then: group)
    let position = CGRect(x: w - M.pad - positionW - more, y: 0, width: positionW + more, height: M.transportH)
    return EuclideousPhoneTransport(scale: scale, play: p, stop: s, minus: minus, tempo: tempo, plus: plus, bluetooth: bt, position: position)
}
/// Dragging on the tempo: one beat a minute for every 3 pt to the right or up (the row is at the top of the screen, so up alone would run out of room). Whole numbers, as − and + give.
func euclideousPhoneTempoDrag(from start: Double, dx: CGFloat, dy: CGFloat, range: ClosedRange<Double>) -> Double {
    min(range.upperBound, max(range.lowerBound, (start + Double((dx - dy) / 3)).rounded()))
}

// MARK: - §4.3 what the status button shows in its slot

/// The first of the built fit steps that fits; under the last one (the key alone) the chevron goes, then half the padding, and only then is the scale's name cut. The key always shows.
struct EuclideousPhoneStatusFit: Equatable { var trim: EuclideousHeaderNotesTrim, chevron: Bool, pad: CGFloat, whole: Bool }
/// `widths`: the button's width at each built step, in `EuclideousHeaderNotesTrim.allCases` order.
func euclideousPhoneStatusFit(slot: CGFloat, widths: [CGFloat]) -> EuclideousPhoneStatusFit {
    typealias M = EuclideousHeaderStatusMetrics
    for t in EuclideousHeaderNotesTrim.allCases where t.rawValue < widths.count && widths[t.rawValue] <= slot { return EuclideousPhoneStatusFit(trim: t, chevron: true, pad: M.pad, whole: true) }
    let keyOnly = (widths.last ?? 0) - M.sp6 - M.chevronW, tight = M.pad / 2
    if keyOnly <= slot { return EuclideousPhoneStatusFit(trim: .keyOnly, chevron: false, pad: M.pad, whole: true) }
    return EuclideousPhoneStatusFit(trim: .keyOnly, chevron: false, pad: tight, whole: keyOnly - 2 * (M.pad - tight) <= slot)
}

// MARK: - §6.3–§6.5 the tab rows

/// One cell of a tab row: `fill` is what is drawn (inside the built strip's 3 pt trough), `hit` what a finger gets: the row's whole height, with no dead gap between two cells.
struct EuclideousPhoneTabCell: Equatable { var fill: CGRect, hit: CGRect }
/// §6.3, §6.4: `columns` equal cells to a row, 3 apart, in the built strip's trough; each row is 40 tall with the trough's edge, and two rows are 3 apart. Local to the strip.
func euclideousPhoneTabCells(strip: CGSize, columns: Int, rows: Int) -> [EuclideousPhoneTabCell] {
    typealias M = EuclideousPhoneMetrics
    let edge = EuclideousLaneStripMetrics.containerInset, w = max(1, (strip.width - 2 * edge - CGFloat(columns - 1) * M.tabGap) / CGFloat(columns))
    return (0..<rows).flatMap { r in (0..<columns).map { c in
        let x = edge + CGFloat(c) * (w + M.tabGap), top = CGFloat(r) * (M.tabRowH + M.tabGap)
        let y0 = top + (r == 0 ? edge : 0), y1 = top + M.tabRowH - (r == rows - 1 ? edge : 0)
        let h0 = c == 0 ? 0 : x - M.tabGap / 2, h1 = c == columns - 1 ? strip.width : x + w + M.tabGap / 2
        let v0 = r == 0 ? 0 : top - M.tabGap / 2, v1 = r == rows - 1 ? top + M.tabRowH : top + M.tabRowH + M.tabGap / 2
        return EuclideousPhoneTabCell(fill: CGRect(x: x, y: y0, width: w, height: y1 - y0), hit: CGRect(x: h0, y: v0, width: h1 - h0, height: v1 - v0))
    } }
}

/// §6.3 GRIDS's four views. A fifth takes a place in the same row.
enum EuclideousPhoneGrid: CaseIterable {
    case riff, stack, velocityGate, out
    /// The grid panel's own tab for it; OUT is the lower-right panel's.
    var panelTab: EuclideousRiffPanelTab? { switch self { case .riff: return .riff; case .stack: return .stack; case .velocityGate: return .velocity; case .out: return nil } }
    func label(drum: Bool = false) -> String { panelTab?.label(drum: drum) ?? EuclideousSeqTab.out.label }
    func spoken(drum: Bool = false) -> String { panelTab?.spoken(drum: drum) ?? "Out" }
    /// FOURFOLD MINIS §2.1: Mini Drums has no riff.
    static func list(drum: Bool) -> [EuclideousPhoneGrid] { drum ? [.stack, .velocityGate, .out] : [.riff, .stack, .velocityGate, .out] }
}

/// §6.3 "at the full remaining frame": the grids are drawn by the page's own views, which keep a panel's 8 pt of padding and (RIFF, VEL/GATE) a tab row's room at the top. In PHONE they are laid out for a panel that much larger than
/// `view` and moved up and left by the same, so what they draw fills it. STACK keeps the tab row's room in view: its lane headers fill it (`euclideousStackGridLayout`'s `phone`).
func euclideousPhoneGridPanel(view: CGSize, _ g: EuclideousPhoneGrid) -> (size: CGSize, offset: CGPoint) {
    typealias R = EuclideousRiffPanelMetrics
    let top = g == .out || g == .stack ? R.padding : R.padding + R.tabRowH + R.tabToGrid
    return (CGSize(width: view.width + 2 * R.padding, height: view.height + top + R.padding), CGPoint(x: -R.padding, y: -top))
}

// MARK: - §6.1, §6.2, §6.9 what the box shows

/// GRIDS or one lane, and which grid; and the part of HARMONY that was last open. VIEW STATE: never in the document, never in undo. The lane tab isn't here: it is the page's one shared tab (§6.7).
struct EuclideousPhoneBox: Equatable {
    /// The lane being edited, 0–3; nil is GRIDS, the state on first launch.
    private(set) var lane: Int? = nil
    var grid: EuclideousPhoneGrid = .riff
    var harmony: EuclideousPhoneHarmonyTab = .key
    /// §6.2: a lane's edit button shows that lane; the one that is on goes back to GRIDS.
    mutating func tapEdit(_ n: Int) { lane = lane == n ? nil : n }
    /// §8.3
    var spoken: String { lane.map { "Lane \($0 + 1)" } ?? "Grids" }
}

// MARK: - RESETS in the box

/// The RESETS tab in the box: Fourfold's card with its rows 4 apart instead of 8, so that RHYTHM and MELODY both fit. Nothing on it moves under a finger: the ALL row, which Fourfold's page has above the cards, stands along the bottom
/// edge wherever there is room (over the card it would push every row down each time it came or went), and an open value strip that has no room under its counts takes the place of the PASS · BAR row above them until it closes.
struct EuclideousPhoneResets: Equatable {
    var card: EuclideousResetsCardLayoutV3
    var allRow: CGRect?          // local to the lane body, like the card; nil: no room
    static let gap: CGFloat = 4, allH: CGFloat = 46
}
func euclideousPhoneResets(body: CGSize, rhythmActive: Bool, melodyActive: Bool, withRhythm: Bool, openStrip: EuclideousResetsStripSide? = nil) -> EuclideousPhoneResets {
    typealias P = EuclideousPhoneResets
    func card(_ strip: EuclideousResetsStripSide?, inPlace: Bool = false) -> EuclideousResetsCardLayoutV3 {
        euclideousResetsCardLayoutV3(size: body, rhythmActive: rhythmActive, melodyActive: melodyActive, withRhythm: withRhythm, openStrip: strip, gap: P.gap, stripInPlace: inPlace)
    }
    var c = card(openStrip)
    if openStrip != nil, c.contentBottom > body.height { c = card(openStrip, inPlace: true) }
    let all = c.contentBottom + P.gap + P.allH <= body.height
    return EuclideousPhoneResets(card: c, allRow: all ? CGRect(x: 0, y: body.height - P.allH, width: body.width, height: P.allH) : nil)
}

/// The ALL row at the box's width: Fourfold's (`euclideousAllRowLayout`) with a smaller ALL and value, so that the eight lengths are still a finger wide. The value goes (`.zero`) where a sixth link would touch it.
func euclideousPhoneAllRowLayout(width: CGFloat, height: CGFloat, count: Int) -> EuclideousAllRowLayout {
    let pad: CGFloat = 8, sp6: CGFloat = 6, sp4: CGFloat = 4, allW: CGFloat = 46, chipW: CGFloat = 36, addW: CGFloat = 28, ctrlH: CGFloat = 28, rulerH: CGFloat = 10
    let valueW: CGFloat = count <= 0 ? 36 : 52                                                      // "FREE" · "12 OF 16"
    func centred(_ x: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: (height - h) / 2, width: w, height: h) }
    let all = CGRect(x: pad, y: 0, width: allW, height: height), start = all.maxX + sp6
    var value = CGRect(x: width - pad - valueW, y: 0, width: valueW, height: height)
    if count <= 0 {
        let n = euclideousAllRowSlotValues.count, w = max(0, (value.minX - sp6 - start - CGFloat(n - 1) * sp4) / CGFloat(n))
        return EuclideousAllRowLayout(allLabel: all, free: true, slots: (0..<n).map { centred(start + CGFloat($0) * (w + sp4), w, ctrlH) }, chips: [], addBox: nil, ruler: .zero, value: value, rulerUnder80: false)
    }
    let chips = (0..<count).map { centred(start + CGFloat($0) * (chipW + sp4), chipW, ctrlH) }
    var x = chips[count - 1].maxX + sp4, add: CGRect? = nil
    if count < EuclideousRestartChain.maxLinks { add = centred(x, addW, ctrlH); x += addW + sp4 }
    if x > value.minX { value = .zero }
    let w = max(0, (value == .zero ? width - pad : value.minX - sp6) - x)
    return EuclideousAllRowLayout(allLabel: all, free: false, slots: [], chips: chips, addBox: add, ruler: CGRect(x: x, y: (height - rulerH) / 2, width: w, height: rulerH), value: value, rulerUnder80: w < 80)
}
/// An open chip's value strip on it: over the chips, the + and the ruler, everything after ALL (in Fourfold it has the ruler's place, which is too narrow here).
func euclideousPhoneAllStrip(width: CGFloat, height: CGFloat) -> CGRect {
    let L = euclideousPhoneAllRowLayout(width: width, height: height, count: 1)
    return CGRect(x: L.chips[0].minX, y: (height - 28) / 2, width: max(1, width - 8 - L.chips[0].minX), height: 28)
}

// MARK: - §6.6 the cards' pop-ups

/// The RIFF tab's source picker lies over the tile, the walk and the ADVANCE row, and ends where the LEN row begins: Fourfold's fixed 130 is measured on its own card and cuts the ADVANCE row through the middle in a taller body.
/// (That row's tiles are drawn about 3 pt past their 49 pt band, so the gap under the band is covered too.)
func euclideousPhoneRiffPickerH(body: CGSize) -> CGFloat { euclideousRiffTabLayout(contentAreaH: body.height, fullWidth: body.width).notesBandTop }
/// RANKS and ORDER / VOICES / SPREAD draw themselves over the body of a lane's card on Fourfold's page. Here every lane's card is the box's: this is a page whose four cards have `body` for theirs.
func euclideousPhonePopupPage(body: CGRect, size: CGSize) -> EuclideousPageLayout {
    typealias C = EuclideousLaneCardMetrics
    var page = euclideousPageLayout(size: size, headerKind: .c)
    let card = CGRect(x: body.minX - C.inset, y: body.minY - C.bodyTop, width: body.width + 2 * C.inset, height: body.height + C.chromeH)
    page.lanes = Array(repeating: card, count: 4); page.laneBox = card.size
    return page
}

// MARK: - §7 the pages

/// §7.2: HARMONY's sections in one column would take about 1,130 pt, more than any phone has. So they are in three parts, under a segmented control.
enum EuclideousPhoneHarmonyTab: Int, CaseIterable {
    case key, chords1, chords2
    var label: String { ["KEY", "CHORDS 1", "CHORDS 2"][rawValue] }
    var spoken: String { ["Key", "Chords 1", "Chords 2"][rawValue] }
    /// The chord grid it shows; KEY has none.
    var grid: Int? { self == .key ? nil : rawValue - 1 }
}

/// HARMONY on the phone's page. `sections` holds the built sections' frames for all three parts (each part draws its own; both grids have the same column), relative to its `content`, as on Fourfold's page.
struct EuclideousPhoneHarmonyLayout: Equatable {
    var tabs: CGRect             // the segmented control; the close button (`sections.closeTarget`) is at the end of its row
    var rootRows: [CGRect]       // twelve keys in two rows of six: in one row a key would be 24 wide
    var sections: EuclideousHarmonyLayout
    static let toTabs: CGFloat = 8, scalesPerRow = 5, stripGap: CGFloat = 8, restartGap: CGFloat = 5
}
/// `page` is the page below the header (`EuclideousPhoneLayout.page`). KEY: the key's name, the roots, the scales, and PICK over MIDI IN along the bottom, where Fourfold's band is. CHORDS: the heading, then the grid with all the height that is left.
func euclideousPhoneHarmonyLayout(page: CGSize, scaleCount: Int = 13) -> EuclideousPhoneHarmonyLayout {
    typealias H = EuclideousHarmonyMetrics; typealias P = EuclideousPhoneHarmonyLayout; typealias M = EuclideousPhoneMetrics
    let content = CGRect(x: M.pad, y: M.pad, width: max(1, page.width - 2 * M.pad), height: max(1, page.height - 2 * M.pad)), w = content.width
    let close = CGRect(x: w - H.closeTarget, y: (M.tabRowH - H.closeTarget) / 2, width: H.closeTarget, height: H.closeTarget)
    let tabs = CGRect(x: 0, y: 0, width: max(1, close.minX - M.headerGap), height: M.tabRowH), top = tabs.maxY + P.toTabs
    // KEY
    let title = CGRect(x: 0, y: top, width: w, height: H.titleH)
    let roots = (0..<2).map { CGRect(x: 0, y: title.maxY + H.rootGapAbove + CGFloat($0) * (H.rootH + H.rootKeyGap), width: w, height: H.rootH) }
    let perRow = P.scalesPerRow, chipW = (w - CGFloat(perRow - 1) * H.scaleChipGap) / CGFloat(perRow)
    let scales = (0..<(max(1, scaleCount) + perRow - 1) / perRow).map { CGRect(x: 0, y: roots[1].maxY + H.scaleGapAbove + CGFloat($0) * (H.scaleH + H.scaleChipGap), width: w, height: H.scaleH) }
    let midi = CGRect(x: 0, y: content.height - H.bandH, width: w, height: H.bandH), pick = midi.offsetBy(dx: 0, dy: -P.stripGap - H.bandH)
    // CHORDS 1, CHORDS 2
    let heading = CGRect(x: 0, y: top, width: w, height: H.chordsHeadingH), colY = heading.maxY + H.columnsGapAbove
    let column = CGRect(x: 0, y: colY, width: w, height: max(1, content.height - colY))
    return EuclideousPhoneHarmonyLayout(tabs: tabs, rootRows: roots, sections: EuclideousHarmonyLayout(
        block: page, content: content, titleRow: title, closeTarget: close, rootRow: roots[0].union(roots[1]), rootKeyW: (w - 5 * H.rootKeyGap) / 6, scaleRows: scales, scaleChipW: chipW, scalePerRow: perRow,
        chordsHeading: heading, columnW: w, column0: column, column1: column, gridH: max(0, column.height - (H.gridTitleH + H.stripGapAbove + H.stripH + H.gridGapAbove)), pickStrip: pick, midiStrip: midi))
}
/// A grid's timing popover: its RESTART row's lane squares, narrow enough to leave `restartGap` between EVERY and the switch, which touch at 375.
func euclideousPhoneHarmonyRestartSquareW(innerW: CGFloat) -> CGFloat { euclideousHarmonyPopoverRows(innerW: innerW - EuclideousPhoneHarmonyLayout.restartGap).squareW }

/// §7.4: LOAD on the phone: the page's frame, ending 6 above a keyboard. It is mounted outside the page, by the reader that still sees one (PAGE HEIGHT §2.3): `safe` and `bottomInset` are that reader's, `pageInset` is the page's own
/// bottom inset, which never counts a keyboard. `size` is in the page's points; it is drawn at `scale` with its top-left corner at `origin`.
struct EuclideousPhoneLoad: Equatable { var size: CGSize, origin: CGPoint, scale: CGFloat }
func euclideousPhoneLoad(safe: CGSize, bottomInset: CGFloat, pageInset: CGFloat) -> EuclideousPhoneLoad {
    let fit = fourfoldPageSizing(view: fourfoldPageViewSize(safeSize: safe, bottomInset: bottomInset), bottomInset: pageInset, compactMode: .off, product: .miniMelodic).fit
    let page = euclideousPhoneLayout(size: fit.renderSize).page, shown = (safe.height - fit.origin.y) / fit.scale - EuclideousPhoneMetrics.pad - page.minY
    return EuclideousPhoneLoad(size: CGSize(width: page.width, height: max(1, min(page.height, shown))),
                               origin: CGPoint(x: fit.origin.x + page.minX * fit.scale, y: fit.origin.y + page.minY * fit.scale), scale: fit.scale)
}
