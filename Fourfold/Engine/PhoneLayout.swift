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
    var label: String { panelTab?.label ?? EuclideousSeqTab.out.label }
    var spoken: String { panelTab?.spoken ?? "Out" }
}

/// §6.3 "at the full remaining frame": the grids are drawn by the page's own views, which keep a panel's 8 pt of padding and (the three grids) a tab row's room at the top. In PHONE they are laid out for a panel that much larger than
/// `view` and moved up and left by the same, so what they draw fills it.
func euclideousPhoneGridPanel(view: CGSize, _ g: EuclideousPhoneGrid) -> (size: CGSize, offset: CGPoint) {
    typealias R = EuclideousRiffPanelMetrics
    let top = g == .out ? R.padding : R.padding + R.tabRowH + R.tabToGrid
    return (CGSize(width: view.width + 2 * R.padding, height: view.height + top + R.padding), CGPoint(x: -R.padding, y: -top))
}

// MARK: - §6.1, §6.2, §6.9 what the box shows

/// GRIDS or one lane, and which grid. VIEW STATE: never in the document, never in undo. The lane tab isn't here: it is the page's one shared tab (§6.7).
struct EuclideousPhoneBox: Equatable {
    /// The lane being edited, 0–3; nil is GRIDS, the state on first launch.
    private(set) var lane: Int? = nil
    var grid: EuclideousPhoneGrid = .riff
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
