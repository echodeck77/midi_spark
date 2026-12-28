//  PhoneLayout.swift
//  FOURFOLD MINIS (ferry 2026-12-27, `Docs/ferry-minis.md`) §3–§7 — the Minis' page as pure functions: its shape, its scale, every frame, and what the box is showing. Foundation + CoreGraphics only; § numbers are that
//  ferry's unless they say FOURFOLD MINI (the first one's, `Docs/ferry-mini-melodic.md`). `EuclideousPage.phoneBody` draws from these and nothing else, and `PhoneLayoutTests` sweeps them.
//
//  Only the Minis use it, at every size; Fourfold never does (§3.1): `fourfoldPageSizing` picks the class (`.phone`) from the product. FULL and COMPACT are untouched.

import Foundation
import CoreGraphics

// MARK: - §3 the room, the shape, the scale

/// §3.3. UPRIGHT: one column. SIDE: two equal ones, the box beside the lanes. STRIP: SIDE for a short, wide plug-in window, with the box's tabs down its side.
enum EuclideousPhoneShape: String, CaseIterable { case upright, side, strip }
/// The strips: TALL (5.3) has the edit button and the count in columns with the PLAY buttons; SHORT (5.4) is one row.
enum EuclideousPhoneVariant: CaseIterable { case tall, short }

/// §3.1 the room: the view's bounds less its safe area, which sides of it have an inset (the page's padding goes there, 3.3), and what it is laid out for.
struct EuclideousPhoneRoom: Equatable {
    var size: CGSize
    var insetLeading = false, insetTrailing = false
    /// The app has a transport row of its own; a plug-in's host has one.
    var app = false
    /// Mini Melodic has the key button (4.5), Mini Drums has not (4.6).
    var key = true
}

enum EuclideousPhoneMetrics {
    // §3.3: 6 round the page and between blocks, 4 in STRIP
    static func pad(_ s: EuclideousPhoneShape) -> CGFloat { s == .strip ? 4 : 6 }
    static let columnGap2: CGFloat = 6, stripColumnGap: CGFloat = 4, stripLead: CGFloat = 18        // SIDE's two columns; STRIP's, whose leading one is 18 wider
    static let transportH: CGFloat = 44
    // §4 the header
    static let headerH: CGFloat = 44, headerGap: CGFloat = 4, masterW: CGFloat = 44, drumIconMax: CGFloat = 76
    static func iconW(_ s: EuclideousPhoneShape) -> CGFloat { s == .strip ? 44 : 36 }
    /// The longest key there is ("C# CHROMATIC") and the longest chord name, one over the other (`EuclideousPhoneKeyFit`), with 2 to spare on both sides. Where a narrow header would leave the button less, its icons give up what is missing (36 to 34.4 at the least, 44 to 38).
    static let keyMinW: CGFloat = 98
    // §5 the lanes: the panel, its strips, a strip's parts
    static let stripGap: CGFloat = 3, stripRadius: CGFloat = 10, panelRadius: CGFloat = 12
    static func panelPad(_ s: EuclideousPhoneShape) -> CGFloat { s == .side ? 5 : 4 }
    static let tallH: CGFloat = 74, shortH: CGFloat = 50, stripMinH: CGFloat = 49.25, stripMaxH: CGFloat = 96       // `stripMinH`: 3.10's STRIP, the shortest drawn
    static let stripPadH: CGFloat = 3, tallPadV: CGFloat = 3, shortPadV: CGFloat = 2, toSteps: CGFloat = 4.5, fromSteps: CGFloat = 4, inner: CGFloat = 4
    static let columnW: CGFloat = 44, smallH: CGFloat = 24, columnGap: CGFloat = 3, editW: CGFloat = 22, playW: CGFloat = 44
    // §6 the box
    static let boxRadius: CGFloat = 12, boxPad: CGFloat = 6, tabRowH: CGFloat = 40, tabColumnW: CGFloat = 84, tabToView: CGFloat = 6, laneLine: CGFloat = 2

    /// §3.5: the least the box's view may be: eight rows at the 24 floor with their gaps and RIFF's rails. The tallest lane tab without RESETS' ALL row, STACK's seven 28 pt rows, needs less: 226.
    static let viewMinH: CGFloat = 250
    /// The widest lane tab: RIFF, whose STRIDE box needs 348. STRIP keeps its own 360 (3.3).
    static let viewMinW: CGFloat = 348, stripViewW: CGFloat = 360, stripLeadMin: CGFloat = 360
    /// §3.8 what the page grows to; past it, it sits centred.
    static let columnMaxW: CGFloat = 600, boxMaxH: CGFloat = 600

    static func panelH(_ s: EuclideousPhoneShape, strip h: CGFloat) -> CGFloat { 4 * h + 3 * stripGap + 2 * panelPad(s) }     // UPRIGHT 313 TALL, 217 SHORT
    /// A box whose view is `h` tall, with its tabs above it, or beside it in STRIP.
    static func boxH(_ s: EuclideousPhoneShape, view h: CGFloat) -> CGFloat { 2 * boxPad + (s == .strip ? 0 : tabRowH + tabToView) + h }
    static func topH(app: Bool, _ s: EuclideousPhoneShape) -> CGFloat { (app ? transportH + pad(s) : 0) + headerH + pad(s) }      // everything over the lanes, with the space under it
    /// §3.7 the smallest size each shape is whole at, its padding included.
    static func minSize(_ s: EuclideousPhoneShape, app: Bool) -> CGSize {
        switch s {
        case .upright: return CGSize(width: viewMinW + 2 * boxPad + 2 * pad(s), height: 2 * pad(s) + topH(app: app, s) + panelH(s, strip: shortH) + pad(s) + boxH(s, view: viewMinH))      // 372 × 643, 593 as a plug-in
        case .side: return CGSize(width: 2 * (viewMinW + 2 * boxPad) + columnGap2 + 2 * pad(s), height: 2 * pad(s) + max(boxH(s, view: viewMinH), topH(app: app, s) + panelH(s, strip: stripMinH)))      // 738 × 328, 320 as a plug-in
        case .strip: return CGSize(width: stripLeadMin + stripColumnGap + stripViewW + tabColumnW + tabToView + 2 * boxPad + 2 * pad(s), height: 2 * pad(s) + boxH(s, view: viewMinH))      // 834 × 270
        }
    }
}

/// §3.3, §3.4: the shape for a room. STRIP is a plug-in's alone, where SIDE, laid out in this room, would leave the box's view under 250.
func euclideousPhoneShape(_ r: EuclideousPhoneRoom) -> EuclideousPhoneShape {
    if r.size.height >= r.size.width { return .upright }
    guard !r.app else { return .side }
    let need = euclideousPhoneNeed(.side, r)
    return r.size.height / min(1, r.size.width / need.width) < need.height ? .strip : .side
}
/// The shape's smallest size in this room: no padding on a side that has a safe-area inset (UPRIGHT keeps its own).
private func euclideousPhoneNeed(_ s: EuclideousPhoneShape, _ r: EuclideousPhoneRoom) -> CGSize {
    typealias M = EuclideousPhoneMetrics
    var z = M.minSize(s, app: r.app)
    if s != .upright { z.width -= (r.insetLeading ? M.pad(s) : 0) + (r.insetTrailing ? M.pad(s) : 0) }
    return z
}

// MARK: - §3.3, §4, §5, §6 the frames

/// Every frame of the page, in its own points: (0, 0) is the room's top-left corner, and `size` is the room at the page's scale.
struct EuclideousPhoneLayout: Equatable {
    var shape: EuclideousPhoneShape
    var variant: EuclideousPhoneVariant
    var size: CGSize
    /// §3.7: never above 1.
    var scale: CGFloat
    /// The app's own row; `.zero` in a plug-in.
    var transport: CGRect
    // §4. `key` is `.zero` in Mini Drums
    var riffMaster: CGRect, undo: CGRect, redo: CGRect, key: CGRect, load: CGRect, settings: CGRect, stackMaster: CGRect
    // §5
    var lanesPanel: CGRect, strips: [CGRect]
    // §6
    var box: CGRect, tabs: CGRect, view: CGRect
    /// §10.2: LOAD and settings: everything below the header in UPRIGHT, the box in SIDE and STRIP.
    var page: CGRect
    /// In the order they are drawn, and read (11.1).
    var header: [CGRect] {
        let all = euclideousPhoneSettingsLeads(shape, variant) ? [settings, riffMaster, undo, redo, key, load, stackMaster] : [riffMaster, undo, redo, key, load, settings, stackMaster]
        return all.filter { $0 != .zero }
    }
    var fit: EuclideousScaleFit { EuclideousScaleFit(renderSize: size, scale: scale, origin: .zero, scaled: scale < 1) }
}
/// §4.1: settings stands over the edit buttons wherever these have a column of their own: SIDE, STRIP and (a DECISION: 4.1 says at the end) UPRIGHT with SHORT strips, where the PLAY column begins 33 in and a master that
/// ran from the panel's edge to it (4.2) would leave the key 67 wide.
func euclideousPhoneSettingsLeads(_ s: EuclideousPhoneShape, _ v: EuclideousPhoneVariant) -> Bool { s != .upright || v == .short }

/// §3.1: the one function. Laid out in `room` at a scale that makes the shape's smallest size fit (3.7), grown to 3.8's limits and no further, centred in what is left.
func euclideousPhoneLayout(_ r: EuclideousPhoneRoom) -> EuclideousPhoneLayout {
    typealias M = EuclideousPhoneMetrics
    let shape = euclideousPhoneShape(r), need = euclideousPhoneNeed(shape, r), byW = r.size.width / need.width, byH = r.size.height / need.height, scale = max(0.05, min(1, byW, byH))
    // At the minimum the numbers are the minimum itself, not a division's idea of it: the views' own floors compare exactly.
    let w = scale == 1 ? r.size.width : scale == byW ? need.width : max(need.width, r.size.width / scale), h = scale == 1 ? r.size.height : scale == byH ? need.height : max(need.height, r.size.height / scale)
    let pad = M.pad(shape), top = M.topH(app: r.app, shape)

    var lead: CGRect, box: CGRect, variant = EuclideousPhoneVariant.short, stripH: CGFloat      // `lead`: the column with the header and the lanes
    if shape == .upright {
        let cw = min(M.columnMaxW, w - 2 * pad), room = h - 2 * pad - top - pad                      // what the lanes and the box share
        variant = room - M.panelH(shape, strip: M.tallH) >= M.boxH(shape, view: M.viewMinH) ? .tall : .short      // §3.6
        stripH = variant == .tall ? M.tallH : M.shortH
        var bh = room - M.panelH(shape, strip: stripH)
        if bh > M.boxMaxH { stripH = min(M.stripMaxH, stripH + (bh - M.boxMaxH) / 4); bh = M.boxMaxH }
        let ph = M.panelH(shape, strip: stripH), all = top + ph + pad + bh, y = (h - all) / 2
        lead = CGRect(x: (w - cw) / 2, y: y, width: cw, height: top + ph)
        box = CGRect(x: lead.minX, y: lead.maxY + pad, width: cw, height: bh)
    } else {
        let l = r.insetLeading ? 0 : pad, t = r.insetTrailing ? 0 : pad, both = w - l - t, strip = shape == .strip
        let gap = strip ? M.stripColumnGap : M.columnGap2, extra = strip ? M.stripLead : 0
        var bw = (both - gap - extra) / 2, lw = bw + extra
        let boxMin = M.stripViewW + M.tabColumnW + M.tabToView + 2 * M.boxPad
        if strip, bw < boxMin { bw = boxMin; lw = both - gap - bw }                                   // §3.3: the leading column gives up width, down to 360
        lw = min(M.columnMaxW, lw); bw = min(M.columnMaxW, bw)                                         // §3.8
        stripH = min(M.stripMaxH, (h - 2 * pad - top - 2 * M.panelPad(shape) - 3 * M.stripGap) / 4)
        let lh = top + M.panelH(shape, strip: stripH), bh = min(M.boxMaxH, lh), x = l + (both - lw - gap - bw) / 2, y = (h - lh) / 2
        lead = CGRect(x: x, y: y, width: lw, height: lh)
        box = CGRect(x: lead.maxX + gap, y: y, width: bw, height: bh)
    }

    // §5.1 the lanes panel: under the header, its strips sharing it equally
    let panel = CGRect(x: lead.minX, y: lead.minY + top, width: lead.width, height: lead.height - top), inset = M.panelPad(shape)
    let strips = (0..<4).map { CGRect(x: panel.minX + inset, y: panel.minY + inset + CGFloat($0) * (stripH + M.stripGap), width: max(1, panel.width - 2 * inset), height: stripH) }

    // §4 the header, over the strips' columns
    let y = lead.minY + top - pad - M.headerH, parts = euclideousPhoneStripParts(strips[0], variant: variant), g = M.headerGap
    func item(_ x0: CGFloat, _ x1: CGFloat) -> CGRect { CGRect(x: x0, y: y, width: max(1, x1 - x0), height: M.headerH) }
    let leads = euclideousPhoneSettingsLeads(shape, variant), icons: CGFloat = leads ? 3 : 4
    var settings = leads ? item(panel.minX, parts.edit.maxX) : .zero
    let riff = leads ? item(parts.playRiff.minX, parts.playRiff.minX + M.masterW) : item(panel.minX, parts.playRiff.maxX), stack = item(parts.playStack.minX, panel.maxX)
    let free = stack.minX - riff.maxX                                                                 // the masters' own gaps included
    let iw = r.key ? min(M.iconW(shape), (free - (icons + 2) * g - M.keyMinW) / icons) : min(M.drumIconMax, (free - (icons + 1) * g) / icons)            // §4.4, §4.6
    let undo = item(riff.maxX + g, riff.maxX + g + iw), redo = item(undo.maxX + g, undo.maxX + g + iw)
    var x = stack.minX
    if !leads { settings = item(x - g - iw, x - g); x = settings.minX }
    let load = item(x - g - iw, x - g), key = r.key ? item(redo.maxX + g, load.minX - g) : .zero

    // §6.2 the box's tabs and its view
    let inner = box.insetBy(dx: M.boxPad, dy: M.boxPad), side = shape == .strip
    let tabs = CGRect(x: inner.minX, y: inner.minY, width: side ? M.tabColumnW : inner.width, height: side ? inner.height : M.tabRowH)
    let view = side ? CGRect(x: tabs.maxX + M.tabToView, y: inner.minY, width: max(1, inner.maxX - tabs.maxX - M.tabToView), height: inner.height)
                    : CGRect(x: inner.minX, y: tabs.maxY + M.tabToView, width: inner.width, height: max(1, inner.maxY - tabs.maxY - M.tabToView))
    return EuclideousPhoneLayout(shape: shape, variant: variant, size: CGSize(width: w, height: h), scale: scale,
                                 transport: r.app ? CGRect(x: lead.minX, y: lead.minY, width: lead.width, height: M.transportH) : .zero,
                                 riffMaster: riff, undo: undo, redo: redo, key: key, load: load, settings: settings, stackMaster: stack,
                                 lanesPanel: panel, strips: strips, box: box, tabs: tabs, view: view,
                                 page: shape == .upright ? CGRect(x: panel.minX, y: panel.minY, width: panel.width, height: box.maxY - panel.minY) : box)
}

/// §5.3, §5.4: a strip's parts. TALL: PLAY RIFF at the top of the leading column with the edit button under it, the count at the top of the trailing one with PLAY STACK under it, so that each PLAY button touches its own rail; the PLAY
/// buttons take what a taller strip has to spare. SHORT: the edit button, PLAY RIFF, the steps, PLAY STACK, the strip's full height, and no count (`.zero`).
/// `editHit` (5.5): 44 × 30 in TALL, down to the strip's edge; 27 by the strip's height in SHORT.
struct EuclideousPhoneStripParts: Equatable { var edit: CGRect, editHit: CGRect, playRiff: CGRect, steps: CGRect, count: CGRect, playStack: CGRect }
func euclideousPhoneStripParts(_ r: CGRect, variant: EuclideousPhoneVariant) -> EuclideousPhoneStripParts {
    typealias M = EuclideousPhoneMetrics
    if variant == .short {
        let y = r.minY + M.shortPadV, h = max(1, r.height - 2 * M.shortPadV), edit = CGRect(x: r.minX + M.stripPadH, y: y, width: M.editW, height: h)
        let riff = CGRect(x: edit.maxX + M.inner, y: y, width: M.playW, height: h), stack = CGRect(x: r.maxX - M.stripPadH - M.playW, y: y, width: M.playW, height: h), sx = riff.maxX + M.toSteps
        return EuclideousPhoneStripParts(edit: edit, editHit: CGRect(x: r.minX, y: r.minY, width: edit.maxX + M.inner / 2 - r.minX, height: r.height), playRiff: riff,
                                         steps: CGRect(x: sx, y: y, width: max(1, stack.minX - M.fromSteps - sx), height: h), count: .zero, playStack: stack)
    }
    let y = r.minY + M.tallPadV, h = max(1, r.height - 2 * M.tallPadV), lead = r.minX + M.stripPadH, trail = r.maxX - M.stripPadH - M.columnW, playH = max(1, h - M.smallH - M.columnGap)
    let riff = CGRect(x: lead, y: y, width: M.columnW, height: playH), edit = CGRect(x: lead, y: riff.maxY + M.columnGap, width: M.columnW, height: M.smallH), sx = lead + M.columnW + M.toSteps
    return EuclideousPhoneStripParts(edit: edit, editHit: CGRect(x: lead, y: riff.maxY, width: M.columnW, height: r.maxY - riff.maxY), playRiff: riff,
                                     steps: CGRect(x: sx, y: y, width: max(1, trail - M.fromSteps - sx), height: h), count: CGRect(x: trail, y: y, width: M.columnW, height: M.smallH),
                                     playStack: CGRect(x: trail, y: y + M.smallH + M.columnGap, width: M.columnW, height: playH))
}

/// §5.3 the count, live: "7/16". A lane that takes its rhythm from another counts what it plays.
func euclideousPhoneCount(lane: Int, lines: [EuclidLine]) -> (text: String, spoken: String) {
    let c = euclideousRhythmTabCounts(lane: lane, lines: lines)
    return ("\(c.hits)/\(c.steps)", "\(c.hits) of \(c.steps) hits")
}

// MARK: - §3.3 the app's transport row

/// §4.7: play 44, 4, stop 44, 10, the tempo with 44-wide − and + taking the rest, 10, bar · beat in 76. Local to the row. The ferry's metronome isn't there (Fourfold's app has none) and neither is Fourfold's Bluetooth button
/// (Paul 2026-12-28: "No Bluetooth": a Mini has no input for a paired device to play into); the tempo has their room.
struct EuclideousPhoneTransport: Equatable {
    var play: CGRect, stop: CGRect, minus: CGRect, tempo: CGRect, plus: CGRect, position: CGRect
    var all: [CGRect] { [play, stop, minus, tempo, plus, position] }
}
func euclideousPhoneTransport(width: CGFloat) -> EuclideousPhoneTransport {
    let h = EuclideousPhoneMetrics.transportH, b: CGFloat = 44, g: CGFloat = 10
    func at(_ x: CGFloat, _ w: CGFloat) -> CGRect { CGRect(x: x, y: 0, width: max(1, w), height: h) }
    let play = at(0, b), stop = at(play.maxX + 4, b), position = at(width - 76, 76), minus = at(stop.maxX + g, b), plus = at(position.minX - g - b, b)
    return EuclideousPhoneTransport(play: play, stop: stop, minus: minus, tempo: at(minus.maxX, plus.minX - minus.maxX), plus: plus, position: position)
}
/// Dragging on the tempo: one beat a minute for every 3 pt to the right or up (the row is at the top of the screen, so up alone would run out of room). Whole numbers, as − and + give.
func euclideousPhoneTempoDrag(from start: Double, dx: CGFloat, dy: CGFloat, range: ClosedRange<Double>) -> Double {
    min(range.upperBound, max(range.lowerBound, (start + Double((dx - dy) / 3)).rounded()))
}

// MARK: - §4.5 what the key button shows

/// The key and the chord playing now, both in full, always (Paul 2026-12-28: "The playing chord is essential"; the ferry's 4.5 let the chord go). A slot that holds the longest key beside the longest chord name shows them on one line, in
/// STRIP with the next chord where that fits too; a narrower one shows the key small over the chord. Which of the two is the slot's alone, so the button doesn't change its look with the key or the progression.
/// `chordW` and `nextW` are the widest names the progression holds, so nothing moves as it plays.
struct EuclideousPhoneKeyFit: Equatable { var stacked = false, next = false, pad: CGFloat = 8 }
func euclideousPhoneKeyFit(slot: CGFloat, key: String, chordW: CGFloat, nextW: CGFloat, shape: EuclideousPhoneShape) -> EuclideousPhoneKeyFit {
    typealias M = EuclideousHeaderStatusMetrics; typealias F = EuclideousPhoneKeyFit
    let more = 2 * F.divider + M.dividerW, chevron = M.sp6 + M.chevronW
    if slot >= F.lineMinW { return F(next: shape == .strip && M.keyWidth(key) + 16 + chevron + more + chordW + M.sp6 + nextW <= slot) }
    return F(stacked: true, pad: max(2, min(8, (slot - chevron - max(F.smallKeyWidth(key), M.statusTextWidth(F.longestChord, size: F.chordSize))) / 2)))
}
extension EuclideousPhoneKeyFit {
    static let divider: CGFloat = 6
    /// Stacked: the key at 9 pt, the chord at 15 under it. The namer's longest chord is six characters ("C♯maj9").
    static let smallKeySize: CGFloat = 9, chordSize: CGFloat = 15, lineGap: CGFloat = 1, longestChord = 6
    static func smallKeyWidth(_ key: String) -> CGFloat { EuclideousHeaderStatusMetrics.statusTextWidth(key.count, size: smallKeySize, tracking: EuclideousHeaderStatusMetrics.keyTracking) }
    /// "C# CHROMATIC", the divider, six characters and the chevron on one line, 8 in from both ends.
    static var lineMinW: CGFloat { typealias M = EuclideousHeaderStatusMetrics; return M.keyWidth("C# CHROMATIC") + 16 + M.sp6 + M.chevronW + 2 * divider + M.dividerW + M.nameW }
}

// MARK: - §6.2, §6.3 the box's tabs

/// One cell of a tab row: `fill` is what is drawn (inside the container), `hit` what a finger gets, with no dead gap between two cells.
struct EuclideousPhoneTabCell: Equatable { var fill: CGRect, hit: CGRect }
enum EuclideousPhoneTabMetrics {
    static let radius: CGFloat = 9, tileRadius: CGFloat = 7, edge: CGFloat = 3, minW: CGFloat = 44
    static let gridFont: CGFloat = 10, laneFont: CGFloat = 9, columnFont: CGFloat = 10, tracking: CGFloat = 0.06          // em
    static func font(lane: Bool, _ s: EuclideousPhoneShape) -> CGFloat { s == .strip ? columnFont : lane ? laneFont : gridFont }
    static func word(_ t: String, _ font: CGFloat) -> CGFloat { EuclideousHeaderStatusMetrics.statusTextWidth(t.count, size: font, tracking: tracking) }
}
/// UPRIGHT and SIDE: a row; the grids' tabs share it equally, a lane's are as wide as their words with the same padding for all, and never under 44 to a finger. STRIP: a column of equal cells. Local to the container.
func euclideousPhoneTabs(size: CGSize, words: [String], lane: Bool, shape: EuclideousPhoneShape) -> [EuclideousPhoneTabCell] {
    typealias T = EuclideousPhoneTabMetrics
    let n = words.count, down = shape == .strip
    guard n > 0 else { return [] }
    let room = (down ? size.height : size.width) - 2 * T.edge
    var parts = [CGFloat](repeating: room / CGFloat(n), count: n)
    if lane, !down {
        let w = words.map { T.word($0, T.laneFont) }
        var narrow = Set<Int>()                                                                       // those the 44 holds up; the others share what these leave
        while narrow.count < n {
            let rest = (0..<n).filter { !narrow.contains($0) }, pad = (room - CGFloat(narrow.count) * T.minW - rest.reduce(0) { $0 + w[$1] }) / CGFloat(rest.count)
            for i in 0..<n { parts[i] = narrow.contains(i) ? T.minW : w[i] + pad }
            let more = rest.filter { parts[$0] < T.minW - 0.001 }
            if more.isEmpty { break }
            narrow.formUnion(more)
        }
    }
    var at = T.edge
    return (0..<n).map { i in
        let from = i == 0 ? 0 : at, to = i == n - 1 ? (down ? size.height : size.width) : at + parts[i]
        defer { at += parts[i] }
        return down ? EuclideousPhoneTabCell(fill: CGRect(x: T.edge, y: at, width: size.width - 2 * T.edge, height: parts[i]), hit: CGRect(x: 0, y: from, width: size.width, height: to - from))
                    : EuclideousPhoneTabCell(fill: CGRect(x: at, y: T.edge, width: parts[i], height: size.height - 2 * T.edge), hit: CGRect(x: from, y: 0, width: to - from, height: size.height))
    }
}
/// §2.1 the grid tabs. A sixth takes a place in the same row.
enum EuclideousPhoneGrid: CaseIterable {
    case chords, riff, stack, velocityGate, out
    /// The grid panel's own tab for it. OUT is the lower-right panel's, and CHORDS is HARMONY's grid 1.
    var panelTab: EuclideousRiffPanelTab? { switch self { case .riff: return .riff; case .stack: return .stack; case .velocityGate: return .velocity; case .out, .chords: return nil } }
    func label(drum: Bool = false) -> String { self == .chords ? "CHORDS" : panelTab?.label(drum: drum) ?? EuclideousSeqTab.out.label }
    func spoken(drum: Bool = false) -> String { self == .chords ? "Chords" : panelTab?.spoken(drum: drum) ?? "Out" }
    static func list(drum: Bool) -> [EuclideousPhoneGrid] { drum ? [.stack, .velocityGate, .out] : [.chords, .riff, .stack, .velocityGate, .out] }
}

// MARK: - §6.7, §7.1 the grids at the view's frame

/// §6.7, and 3.10's table. The grids' own numbers in a Mini: labels 36 wide, 4, then the columns; every gap 3. A view 270 tall or less has the smaller rails and footers. In a panel's coordinates the view starts 8 in and `top` down
/// (`euclideousPhoneGridPanel`).
enum EuclideousPhoneGridMetrics {
    static let labelW: CGFloat = 36, gap: CGFloat = 3, lowView: CGFloat = 270
    /// RIFF's % button and its rails: 41 tall together, or 32.
    static func rails(low: Bool) -> (h: CGFloat, gap: CGFloat) { low ? (6.5, 2) : (8, 3) }
    /// VEL and GATE: a footer of four bars, 16.5 tall or 14.5; the space over it, and under the first.
    static func footer(low: Bool) -> (bar: CGFloat, gap: CGFloat, above: CGFloat, below: CGFloat) { low ? (2.5, 1.5, 3, 4) : (3, 1.5, 4, 6) }
}
func euclideousPhoneRiffPanel(box: CGSize) -> EuclideousRiffPanelLayout {
    typealias R = EuclideousRiffPanelMetrics; typealias G = EuclideousPhoneGridMetrics
    let view = CGSize(width: box.width - 2 * R.padding, height: box.height - 2 * R.padding - R.tabRowH - R.tabToGrid), rail = G.rails(low: view.height <= G.lowView)
    let cellW = max(1, (view.width - G.labelW - R.labelGap - 7 * G.gap) / 8), rowH = (view.height - 4 * rail.h - 3 * rail.gap - G.gap - 7 * G.gap) / 8
    return EuclideousRiffPanelLayout(box: box, cellW: cellW, rowH: rowH, cellH: max(1, rowH), labelW: G.labelW, tabRowH: R.tabRowH, colGap: G.gap, rowGap: G.gap, gridToRails: G.gap, railH: rail.h, railGap: rail.gap)
}
func euclideousPhoneVelGatePanel(box: CGSize) -> EuclideousVelGatePanelLayout {
    typealias R = EuclideousRiffPanelMetrics; typealias G = EuclideousPhoneGridMetrics
    let riff = euclideousPhoneRiffPanel(box: box), h = box.height - R.padding - riff.gridTop, f = G.footer(low: h <= G.lowView), foot = 4 * f.bar + 3 * f.gap
    let half = max(1, (h - 2 * (f.above + foot) - f.below) / 2)
    return EuclideousVelGatePanelLayout(riff: riff, halfH: half, cellH: max(1, (half - 3 * G.gap) / 4), rowGap: G.gap, halfToFooter: f.above, footerH: foot, footerToHalf: f.below, barH: f.bar, barGap: f.gap)
}
/// The grids are drawn by the page's own views, which keep a panel's 8 pt of padding and (RIFF, VEL/GATE) a tab row's room at the top. In a Mini they are laid out for a panel that much larger than `view` and moved up and left by the
/// same, so what they draw fills it.
func euclideousPhoneGridPanel(view: CGSize, _ g: EuclideousPhoneGrid) -> (size: CGSize, offset: CGPoint) {
    typealias R = EuclideousRiffPanelMetrics
    guard g != .chords else { return (view, .zero) }                                                  // drawn at the view's own size
    let top = g == .out || g == .stack ? R.padding : R.padding + R.tabRowH + R.tabToGrid
    return (CGSize(width: view.width + 2 * R.padding, height: view.height + top + R.padding), CGPoint(x: -R.padding, y: -top))
}

// MARK: - §6.1, §6.4, §6.5, §7.9 what the box shows

/// A grid, one lane, or the key panel over either. VIEW STATE: never in the document, never in undo. The lane tab isn't here: it is the page's one shared tab (6.4).
struct EuclideousPhoneBox: Equatable {
    /// The lane whose tabs are in the box, 0–3; nil is the grids, the state on first launch.
    private(set) var lane: Int? = nil
    private(set) var grid: EuclideousPhoneGrid
    /// §7.7: the key panel is in the view, and no tab is selected. What was there before is kept under it.
    private(set) var key = false
    init(product: FourfoldProduct = .current) { grid = product == .miniDrums ? .stack : .chords }      // 6.5
    /// The lane whose strip and edit button are lit (5.5, 5.6): none while the key panel is open.
    var edited: Int? { key ? nil : lane }
    mutating func tapEdit(_ n: Int) { lane = edited == n ? nil : n; key = false }
    mutating func tapGrid(_ g: EuclideousPhoneGrid) { grid = g; key = false }
    mutating func tapKey() { key.toggle() }
    mutating func closeKey() { key = false }
    /// §11.2
    var spoken: String { key ? "Key" : lane.map { "Lane \($0 + 1)" } ?? "Grids" }
}

// MARK: - §7.1–§7.6 CHORDS

/// The two parts of HARMONY a Mini Melodic's box shows.
enum EuclideousPhoneHarmonyPart { case chords, key }

/// CHORDS on exactly RIFF's frame. Local to the box's view.
struct EuclideousPhoneChordsLayout: Equatable {
    var steps: Int
    var labelW: CGFloat, rowH: CGFloat, cellW: CGFloat, gap: CGFloat, colsLeft: CGFloat
    var time: CGRect, stepsTile: CGRect                                                              // 7.5 the foot
    static let rows = 8, rowGap: CGFloat = 3, footGap: CGFloat = 4, target: CGFloat = 44
    func label(_ row: Int) -> CGRect { CGRect(x: 0, y: CGFloat(row) * (rowH + Self.rowGap), width: labelW, height: rowH) }
    func cell(_ c: Int, _ row: Int) -> CGRect { CGRect(x: colsLeft + CGFloat(c) * (cellW + gap), y: CGFloat(row) * (rowH + Self.rowGap), width: cellW, height: rowH) }
    var gridH: CGFloat { 8 * rowH + 7 * Self.rowGap }
    /// 7.4: a chord's name in a lit cell; nil: it doesn't fit, and is left out.
    var nameSize: CGFloat { cellW < 28 ? 9 : 12.5 }
    func nameFits(_ name: String) -> Bool { CGFloat(name.count) * nameSize * EuclideousHeaderStatusMetrics.statusAdvance <= cellW - 0.5 }
    /// The cell under a finger, clamped to the grid once a drag is in it; nil over the labels.
    func cell(at p: CGPoint) -> (column: Int, row: Int)? {
        guard p.x >= colsLeft - EuclideousRiffPanelMetrics.labelGap / 2 else { return nil }
        return (max(0, min(steps - 1, Int((p.x - colsLeft + gap / 2) / (cellW + gap)))), max(0, min(7, Int((p.y + Self.rowGap / 2) / (rowH + Self.rowGap)))))
    }
}
func euclideousPhoneChords(view: CGSize, steps: Int) -> EuclideousPhoneChordsLayout {
    let riff = euclideousPhoneRiffPanel(box: euclideousPhoneGridPanel(view: view, .riff).size), n = max(1, min(16, steps)), left = riff.labelW + EuclideousRiffPanelMetrics.labelGap
    let gap: CGFloat = n > 10 ? 2 : EuclideousPhoneGridMetrics.gap, w = max(1, (view.width - left - CGFloat(n - 1) * gap) / CGFloat(n)), footH = riff.railsH, y = view.height - footH
    let half = (view.width - EuclideousPhoneChordsLayout.footGap) / 2
    return EuclideousPhoneChordsLayout(steps: n, labelW: riff.labelW, rowH: riff.rowH, cellW: w, gap: gap, colsLeft: left, time: CGRect(x: 0, y: y, width: half, height: footH),
                                       stepsTile: CGRect(x: half + EuclideousPhoneChordsLayout.footGap, y: y, width: half, height: footH))
}
/// §7.6: the row that shows a column's chord: 0–6 the key's own, 7 REST. A borrowed chord stands on the row with its number (V on v, ♭VI on vi), in outline. nil: nothing is set there (it carries the chord before it), as built.
func euclideousPhoneChordRow(degree: Int, minorKey: Bool) -> (row: Int, borrowed: Bool)? {
    switch degree {
    case 0...7: return (degree, false)
    case 8...11: return ((minorKey ? [4, 3, 1, 6] : [6, 3, 5, 1])[degree - 8], true)                    // V · IV · ♭II · vii°, and ♭VII · iv · ♭VI · II (`euclideousBorrowedTriad`)
    default: return nil
    }
}
/// §7.6: a tap sets that row's plain chord and clears the rest of the column. The columns not shown keep what they hold (7.2).
func euclideousPhoneSetChord(_ p: inout MachineParams, column c: Int, row: Int) {
    var degrees = p.chordsDegreesResolved16(), colours = p.chordsColoursResolved16()
    guard degrees.indices.contains(c), (0...7).contains(row) else { return }
    degrees[c] = row; p.chordsDegrees = degrees
    if colours[c] != 0 { colours[c] = 0; p.chordsColours = colours }                                 // (a document without colours keeps none)
}

// MARK: - §7.7, §7.8 the key panel

/// Two rows of six roots, 12, two rows of four scales. Local to the box's view.
struct EuclideousPhoneKeyLayout: Equatable { var roots: [CGRect], scales: [CGRect] }
/// Seven-note scales only: CHORDS needs seven chords.
let euclideousPhoneScales: [ScaleType] = [.major, .naturalMinor, .harmonicMinor, .melodicMinor, .dorian, .phrygian, .lydian, .mixolydian]
func euclideousPhoneKeyLayout(view: CGSize) -> EuclideousPhoneKeyLayout {
    let g: CGFloat = 4, left = max(1, view.height - 2 * g - 12), rootH = left * 0.27, scaleH = left * 0.23, rw = (view.width - 5 * g) / 6, sw = (view.width - 3 * g) / 4, below = 2 * rootH + g + 12
    return EuclideousPhoneKeyLayout(roots: (0..<12).map { CGRect(x: CGFloat($0 % 6) * (rw + g), y: CGFloat($0 / 6) * (rootH + g), width: rw, height: rootH) },
                                    scales: (0..<8).map { CGRect(x: CGFloat($0 % 4) * (sw + g), y: below + CGFloat($0 / 4) * (scaleH + g), width: sw, height: scaleH) })
}

// MARK: - §6.9 RESETS in a lane's box

/// Fourfold's RESETS card with its rows 4 apart instead of 8, so that RHYTHM and MELODY both fit. Nothing on it moves under a finger: an open value strip that has no room under its counts takes the place of the PASS · BAR row above
/// them until it closes, and the ALL row, which Fourfold's page has above the cards, is there or not by the box's height alone.
/// `allOnTop`: a Mini (6.9): ALL, 46 tall, then 6, then the card, where the view holds the card at its tallest (both its parts on) under it. Otherwise a Controller's window, as built: ALL along the bottom edge wherever there is room.
struct EuclideousPhoneResets: Equatable {
    var card: EuclideousResetsCardLayoutV3                                                            // local to the card, `cardY` down
    var allRow: CGRect?                                                                               // nil: no room
    var cardY: CGFloat = 0
    static let gap: CGFloat = 4, allH: CGFloat = 46, under: CGFloat = 6
    /// The card with both its parts on, its rows `gap` apart.
    static let tallest = euclideousResetsCardLayoutV3(size: CGSize(width: 360, height: 300), rhythmActive: true, melodyActive: true, withRhythm: false, gap: 4).contentBottom
}
func euclideousPhoneResets(body: CGSize, rhythmActive: Bool, melodyActive: Bool, withRhythm: Bool, openStrip: EuclideousResetsStripSide? = nil, allOnTop: Bool = false, grow: Bool = FourfoldProduct.current.isMini) -> EuclideousPhoneResets {
    typealias P = EuclideousPhoneResets
    let y = allOnTop ? euclideousPhoneResetsCardY(viewH: body.height) : 0, size = CGSize(width: body.width, height: body.height - y)
    // 6.8, a Mini: what the view has over the card at its tallest (both parts on) goes to its five gaps, up to 12 each, then to the buttons and the four rows, up to 12 taller. By the view alone, so nothing moves as a part goes on or off.
    let spare = grow ? max(0, size.height - P.tallest) : 0, gap = min(12, P.gap + spare / 5), taller = min(12, max(0, spare - 5 * (gap - P.gap)) / 5)
    func card(_ strip: EuclideousResetsStripSide?, inPlace: Bool = false) -> EuclideousResetsCardLayoutV3 {
        euclideousResetsCardLayoutV3(size: size, rhythmActive: rhythmActive, melodyActive: melodyActive, withRhythm: withRhythm, openStrip: strip, gap: gap, stripInPlace: inPlace, taller: taller)
    }
    var c = card(openStrip)
    if openStrip != nil, c.contentBottom > size.height + 0.01 { c = card(openStrip, inPlace: true) }
    if allOnTop { return EuclideousPhoneResets(card: c, allRow: y > 0 ? CGRect(x: 0, y: 0, width: body.width, height: P.allH) : nil, cardY: y) }
    let all = c.contentBottom + P.gap + P.allH <= body.height
    return EuclideousPhoneResets(card: c, allRow: all ? CGRect(x: 0, y: body.height - P.allH, width: body.width, height: P.allH) : nil)
}
/// Where the card starts in a Mini's view: under the ALL row, or at the top where there is no room for one.
func euclideousPhoneResetsCardY(viewH: CGFloat) -> CGFloat {
    let y = EuclideousPhoneResets.allH + EuclideousPhoneResets.under, room = viewH - y
    return EuclideousPhoneResets.tallest <= room + 0.01 ? y : 0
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

// MARK: - §10 LOAD

/// §10.2, §10.4: LOAD's frame, ending 6 above a keyboard. It is mounted outside the page, by the reader that still sees one (PAGE HEIGHT §2.3): the layout is the page's own, which never counts a keyboard, and `shown` is how much of the
/// room a keyboard leaves. `size` is in the page's points; it is drawn at `scale` with its top-left corner at `origin`.
struct EuclideousPhoneLoad: Equatable { var size: CGSize, origin: CGPoint, scale: CGFloat }
func euclideousPhoneLoad(_ L: EuclideousPhoneLayout, shown: CGFloat) -> EuclideousPhoneLoad {
    let page = L.page, room = shown / L.scale - EuclideousPhoneMetrics.pad(L.shape) - page.minY
    return EuclideousPhoneLoad(size: CGSize(width: page.width, height: max(1, min(page.height, room))), origin: CGPoint(x: page.minX * L.scale, y: page.minY * L.scale), scale: L.scale)
}
