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
    /// MINI MELODIC 2 §2: the page with the grids' buttons in a bar of their own (`euclideousPhoneBarLayout`). Mini Melodic's; Mini Drums keeps the page above until it takes this one.
    var bar = false
    /// MINI SPLIT §2: the page with one row of eight tabs (`euclideousPhoneSplitLayout`). Mini Melodic's since 2026-12-31; it has `bar` too, for the looks the two pages share (the numbers, the header).
    var split = false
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
    /// §3.8 what the page grows to. BIG ROOMS (Paul 2026-12-30, on pictures of Mini Melodic in AUM on his iPad) took the rest of 3.8 away: past the largest iPhone's room the page is drawn larger (`euclideousPhoneZoom`); it no
    /// longer sits centred with its box stretched to 600.
    static let columnMaxW: CGFloat = 600, boxMaxH: CGFloat = 600
    /// BIG ROOMS: the tallest room a shape is laid out in, which is the largest iPhone's (440 × 956 less its safe area: 860 upright, 420 on its side). So every iPhone's page is as it was, and a taller room has that page, larger.
    static let fullUprightH: CGFloat = 860, fullSideH: CGFloat = 420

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
    let need = euclideousPhoneNeed(.side, r)
    if !r.app, r.size.height / min(1, r.size.width / need.width) < need.height { return .strip }
    // BIG ROOMS: a room a little wider than tall (AUM's window on an upright iPad, 834 × 777) is UPRIGHT where that covers more of it than SIDE does. No iPhone's room is one: on its side a phone is SIDE's own shape.
    return euclideousPhoneCover(.upright, r) > euclideousPhoneCover(.side, r) + 1e-9 ? .upright : .side
}

// MARK: - BIG ROOMS (Paul 2026-12-30): past a phone's size the page is drawn larger

/// The room a shape is FULL at, its padding included: past it nothing on the page grows. STRIP has none (it is chosen for a room too short for SIDE).
func euclideousPhoneFullSize(_ s: EuclideousPhoneShape, split: Bool = false) -> CGSize {
    typealias M = EuclideousPhoneMetrics
    let pad = M.pad(s)
    if split, s != .strip { return CGSize(width: (s == .side ? 2 * M.columnMaxW + M.columnGap2 : M.columnMaxW) + 2 * pad, height: s == .side ? EuclideousPhoneSplitMetrics.fullSideH : EuclideousPhoneSplitMetrics.fullUprightH) }
    switch s {
    case .upright: return CGSize(width: M.columnMaxW + 2 * pad, height: M.fullUprightH)      // 612 × 860
    case .side: return CGSize(width: 2 * M.columnMaxW + M.columnGap2 + 2 * pad, height: M.fullSideH)      // 1218 × 420
    case .strip: return CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    }
}
/// How much larger than life the page is drawn: 1 in every room up to the shape's full size, so on every iPhone. Past it, what makes the page fill the room's width or its height, whichever asks for more, and never so much that
/// the room, in the page's own points, would be under the shape's smallest size (there the page keeps its full size in the other direction and sits centred, as it always did).
func euclideousPhoneZoom(_ s: EuclideousPhoneShape, _ r: EuclideousPhoneRoom) -> CGFloat {
    guard s != .strip else { return 1 }
    let need = euclideousPhoneNeed(s, r), full = euclideousPhoneFullSize(s, split: r.split), most = min(r.size.width / need.width, r.size.height / need.height)
    return most > 1 ? max(1, min(most, max(r.size.width / full.width, r.size.height / full.height))) : 1
}
/// How much of a room a shape's page covers, 0 to 1: the page fills its room up to the shape's full size, at the scale it is drawn at.
func euclideousPhoneCover(_ s: EuclideousPhoneShape, _ r: EuclideousPhoneRoom) -> CGFloat {
    let need = euclideousPhoneNeed(s, r), full = euclideousPhoneFullSize(s, split: r.split), most = min(r.size.width / need.width, r.size.height / need.height)
    let scale = most < 1 ? max(0.05, most) : euclideousPhoneZoom(s, r), w = max(need.width, r.size.width / scale), h = max(need.height, r.size.height / scale)
    return min(w, full.width) * min(h, full.height) / (w * h)
}
/// The page's scale in a room and the room in the page's own points. Under the shape's smallest size the page is laid out at that size and drawn smaller (3.7); past its full size it is drawn larger (BIG ROOMS).
/// At a limit the numbers are the limit itself, not a division's idea of it: the views' own floors compare exactly.
func euclideousPhoneScale(_ s: EuclideousPhoneShape, _ r: EuclideousPhoneRoom) -> (scale: CGFloat, size: CGSize) {
    let need = euclideousPhoneNeed(s, r), byW = r.size.width / need.width, byH = r.size.height / need.height, zoom = euclideousPhoneZoom(s, r)
    let scale = zoom > 1 ? zoom : max(0.05, min(1, byW, byH))
    return (scale, CGSize(width: scale == 1 ? r.size.width : scale == byW ? need.width : max(need.width, r.size.width / scale), height: scale == 1 ? r.size.height : scale == byH ? need.height : max(need.height, r.size.height / scale)))
}
/// The shape's smallest size in this room: no padding on a side that has a safe-area inset (UPRIGHT keeps its own).
private func euclideousPhoneNeed(_ s: EuclideousPhoneShape, _ r: EuclideousPhoneRoom) -> CGSize {
    typealias M = EuclideousPhoneMetrics
    var z = euclideousPhoneMinSize(s, app: r.app, bar: r.bar, split: r.split)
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
    /// MINI MELODIC 2 §2, §4: the grid bar; `.zero` on a page without one. MINI SPLIT §2: the tab bar.
    var bar: CGRect = .zero
    /// MINI SPLIT: the page with one row of eight tabs. `tabs` is then `.zero` and `view` the whole inside of the box.
    var split = false
    /// MINI SPLIT §4.1: an open lane, in the lanes panel: from 5 after the numbers to the panel's padding on the other three sides; its view is 6 in. `.zero` on another page.
    var openLane: CGRect {
        guard split, let first = strips.first, let last = strips.last else { return .zero }
        let x = euclideousPhoneStripParts(first, variant: .short, bar: true).edit.maxX + EuclideousPhoneSplitMetrics.openGap
        return CGRect(x: x, y: first.minY, width: max(1, first.maxX - x), height: max(1, last.maxY - first.minY))
    }
    var openView: CGRect { openLane == .zero ? .zero : openLane.insetBy(dx: EuclideousPhoneSplitMetrics.openPad, dy: EuclideousPhoneSplitMetrics.openPad) }
    /// What a grid has of the box. With the grid bar a grid has no tabs over it and takes the whole inside (§5.2); `view` is then a lane tab's alone.
    var gridView: CGRect { bar == .zero ? view : box.insetBy(dx: EuclideousPhoneMetrics.boxPad, dy: EuclideousPhoneMetrics.boxPad) }
    /// MINI MELODIC 2 §6.1, §6.5: the key block has the lanes' place, drawn as the box is.
    var keyView: CGRect { lanesPanel.insetBy(dx: EuclideousPhoneMetrics.boxPad, dy: EuclideousPhoneMetrics.boxPad) }
    /// GRIDS OVER THE LANES: the block a grid has over the lanes, drawn as the box is: from where the edit buttons' touch ends to the strips' far edge, the strips' own height. The edit buttons stay in view, and work;
    /// in a TALL strip (Mini Drums' page, 5.3) so does the PLAY button over each, which shares their column.
    var overPanel: CGRect {
        guard let first = strips.first, let last = strips.last else { return .zero }
        let x = euclideousPhoneStripParts(first, variant: variant, bar: bar != .zero).editHit.maxX
        return CGRect(x: x, y: first.minY, width: max(1, first.maxX - x), height: max(1, last.maxY - first.minY))
    }
    var overView: CGRect { overPanel == .zero ? .zero : overPanel.insetBy(dx: EuclideousPhoneMetrics.boxPad, dy: EuclideousPhoneMetrics.boxPad) }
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
    if r.split { return euclideousPhoneSplitLayout(r) }      // MINI SPLIT §2
    if r.bar { return euclideousPhoneBarLayout(r) }      // MINI MELODIC 2 §2
    let shape = euclideousPhoneShape(r), fit = euclideousPhoneScale(shape, r), scale = fit.scale, w = fit.size.width, h = fit.size.height
    let pad = M.pad(shape), top = M.topH(app: r.app, shape), hh = min(h, euclideousPhoneFullSize(shape).height)      // BIG ROOMS: laid out in no more than the full height, centred in the rest

    var lead: CGRect, box: CGRect, variant = EuclideousPhoneVariant.short, stripH: CGFloat      // `lead`: the column with the header and the lanes
    if shape == .upright {
        let cw = min(M.columnMaxW, w - 2 * pad), room = hh - 2 * pad - top - pad                     // what the lanes and the box share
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
        stripH = min(M.stripMaxH, (hh - 2 * pad - top - 2 * M.panelPad(shape) - 3 * M.stripGap) / 4)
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
/// `editHit` (5.5): 44 × 30 in TALL, down to the strip's edge; 27 by the strip's height in SHORT. `bar`: Mini Melodic's page, whose edit button is 34 wide (`EuclideousPhoneBarMetrics.editW`) and its `editHit` 39.
struct EuclideousPhoneStripParts: Equatable { var edit: CGRect, editHit: CGRect, playRiff: CGRect, steps: CGRect, count: CGRect, playStack: CGRect }
func euclideousPhoneStripParts(_ r: CGRect, variant: EuclideousPhoneVariant, bar: Bool = false) -> EuclideousPhoneStripParts {
    typealias M = EuclideousPhoneMetrics
    if variant == .short {
        let y = r.minY + M.shortPadV, h = max(1, r.height - 2 * M.shortPadV), edit = CGRect(x: r.minX + M.stripPadH, y: y, width: bar ? EuclideousPhoneBarMetrics.editW : M.editW, height: h)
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
    /// `chords`: CHORDS is one of them (FOURFOLD MINIS 2.1). Without it (MINI MELODIC 2) the key button opens the key and the chords together.
    static func list(drum: Bool, chords: Bool = true) -> [EuclideousPhoneGrid] { drum ? [.stack, .velocityGate, .out] : (chords ? [.chords] : []) + [.riff, .stack, .velocityGate, .out] }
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
/// `only` (GRIDS OVER THE LANES): that half alone, with its footer, in the whole of the height.
/// `split` (MINI SPLIT §2.9, VEL's and GATE's own tabs): four rows 3 apart sharing the height over a footer 5 below them, four bars 4 tall and 2.5 apart.
func euclideousPhoneVelGatePanel(box: CGSize, only: EuclideousVelGateHalf? = nil, split: Bool = FourfoldFeatures.current.split) -> EuclideousVelGatePanelLayout {
    if split, only != nil {
        let riff = euclideousPhoneRiffPanel(box: box), h = box.height - EuclideousRiffPanelMetrics.padding - riff.gridTop, bar: CGFloat = 4, gap: CGFloat = 2.5, above: CGFloat = 5, foot = 4 * bar + 3 * gap, half = max(1, h - above - foot), rows = EuclideousPhoneGridMetrics.gap
        return EuclideousVelGatePanelLayout(riff: riff, halfH: half, cellH: max(1, (half - 3 * rows) / 4), rowGap: rows, halfToFooter: above, footerH: foot, footerToHalf: 0, barH: bar, barGap: gap, only: only)
    }
    typealias R = EuclideousRiffPanelMetrics; typealias G = EuclideousPhoneGridMetrics
    let riff = euclideousPhoneRiffPanel(box: box), h = box.height - R.padding - riff.gridTop, f = G.footer(low: h <= G.lowView), foot = 4 * f.bar + 3 * f.gap
    let half = max(1, only == nil ? (h - 2 * (f.above + foot) - f.below) / 2 : h - f.above - foot)
    return EuclideousVelGatePanelLayout(riff: riff, halfH: half, cellH: max(1, (half - 3 * G.gap) / 4), rowGap: G.gap, halfToFooter: f.above, footerH: foot, footerToHalf: f.below, barH: f.bar, barGap: f.gap, only: only)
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
/// MINI MELODIC 2 §3.5, §4.4, §5, §6.3 (`bar`): the grids' buttons are in a bar of their own, so a grid button is the way back from a lane and a second tap on an edit button does nothing; the key button opens the key and the chords
/// over the lanes and the box, and closes onto what was there.
struct EuclideousPhoneBox: Equatable {
    /// The lane whose tabs are in the box, 0–3; nil is the grids, the state on first launch.
    private(set) var lane: Int? = nil
    private(set) var grid: EuclideousPhoneGrid
    /// §7.7: the key panel is in the view, and no tab is selected. What was there before is kept under it.
    private(set) var key = false
    private(set) var bar = false
    /// GRIDS OVER THE LANES (Paul 2026-12-30): the grid a lane's tab has put over the lanes; nil is none. Only a Mini has one (`overs`), and only while a lane is in the box.
    private(set) var over: EuclideousPhoneOver? = nil
    private(set) var overs = false
    init(product: FourfoldProduct = .current) { self.init(features: product.features, drums: product == .miniDrums) }
    /// A page by its features (a test's way to the grid bar's page with its grids over the lanes, which Mini Melodic had until MINI SPLIT).
    init(features: FourfoldFeatures, drums: Bool) { bar = features.gridBar; overs = features.gridsOverLanes; grid = drums ? .stack : features.chordsTab ? .chords : .riff }      // 6.5; MINI MELODIC 2 §5.3: RIFF
    /// The lane whose strip and edit button are lit (5.5, 5.6): none while the key panel is open.
    var edited: Int? { key ? nil : lane }
    /// GRIDS OVER THE LANES: another lane's button leaves the grid over the lanes where it is.
    mutating func tapEdit(_ n: Int) { lane = bar || edited != n ? n : nil; key = false; if lane == nil { over = nil } }
    mutating func tapGrid(_ g: EuclideousPhoneGrid) { grid = g; key = false; if bar { lane = nil }; over = nil }
    mutating func tapKey() { key.toggle(); over = nil }
    mutating func closeKey() { key = false }
    /// GRIDS OVER THE LANES: a lane tab's own control shows its grid over the lanes, or (nil) takes it away. Nothing happens in Fourfold, with no lane in the box, or under the key and the chords.
    mutating func setOver(_ o: EuclideousPhoneOver?) { over = overs && lane != nil && !key ? o : nil }
    /// The control on RIFF and on STACK: a tap shows the grid, a second tap takes it away.
    mutating func tapOver(_ o: EuclideousPhoneOver) { setOver(over == o ? nil : o) }
    /// The grid that is over the lanes while the lanes' one tab is `tab`: its own, and no other tab's. (The page also takes it away when the tab changes, so that it isn't there on the way back.)
    func overShown(tab: EuclideousPageTab, drum: Bool = false) -> EuclideousPhoneOver? { over.flatMap { lane != nil && !key && $0.tab(drum: drum) == tab ? $0 : nil } }
    /// §11.2
    var spoken: String { key ? "Key" : lane.map { "Lane \($0 + 1)" } ?? "Grids" }
    /// MINI MELODIC 2 §10.4: what the page changed to. `showing`: the grid in view (the page's, which follows the panel's own tab).
    func spoken(showing g: EuclideousPhoneGrid) -> String { !bar ? spoken : key ? "Key and chords" : lane.map { "Lane \($0 + 1)" } ?? "\(g.spoken()) grid" }
    /// MINI MELODIC 2 §5.1, §6.3, §4.5: the ONE thing that is lit: the key button, an edit button or a grid button; none of them while LOAD or settings is open (`covered`).
    func lit(covered: Bool, showing g: EuclideousPhoneGrid) -> EuclideousPhoneLit { covered ? .none : key ? .key : lane.map { .lane($0) } ?? .grid(g) }
}
enum EuclideousPhoneLit: Equatable { case none, grid(EuclideousPhoneGrid), lane(Int), key }

// MARK: - GRIDS OVER THE LANES (Paul 2026-12-30): on RIFF, STACK, VELOCITY and GATE a lane's tab can show its grid over the lanes

/// "When on velocity, gate, riff or stack it makes sense to be able to see and edit the grid … overlaying the Euclid lanes." The Minis' pages, where the box shows a grid or a lane's tab and never both; Mini Drums since
/// "Same in mini drums, please" the same day, where the tabs are KIT (its grid is `.stack`), VELOCITY and GATE. RIFF's riff picture and STACK's or KIT's grid button show and take away their grid; on VELOCITY and GATE a
/// grid button opens its walk and the grid together ("walk and grid"). A change of the lanes' tab, a grid bar button, and the key and the chords take it away; another lane's button leaves it; in Mini Drums, whose page
/// has no grid bar, the lit lane's own button goes back to the grids and takes it away (`EuclideousPhoneBox`). VIEW STATE, as the box's.
enum EuclideousPhoneOver: String, CaseIterable, Equatable {
    case riff, stack, vel, gate
    /// The lane tab it belongs to (STACK's tab is `.notes`).
    var tab: EuclideousPageTab { switch self { case .riff: return .riff; case .stack: return .notes; case .vel: return .velocity; case .gate: return .gate } }
    /// …in a DRUM session, where VELOCITY is the tab MELODIC calls RIFF (`euclideousLaneStripOrder`) and there is no riff grid.
    func tab(drum: Bool) -> EuclideousPageTab? { !drum ? tab : self == .riff ? nil : self == .vel ? .riff : tab }
    /// The grid panel's tab that draws it.
    var panelTab: EuclideousRiffPanelTab { switch self { case .riff: return .riff; case .stack: return .stack; case .vel, .gate: return .velocity } }
    var grid: EuclideousPhoneGrid { switch self { case .riff: return .riff; case .stack: return .stack; case .vel, .gate: return .velocityGate } }
    /// VELOCITY has the VEL grid alone and GATE the GATE grid alone, at twice the cells' height.
    var half: EuclideousVelGateHalf? { switch self { case .vel: return .vel; case .gate: return .gate; default: return nil } }
    var spoken: String { spoken() }
    /// In DRUM the STACK grid is the KIT grid.
    func spoken(drum: Bool = false) -> String { switch self { case .riff: return "Riff grid"; case .stack: return drum ? "Kit grid" : "Stack grid"; case .vel: return "Velocity grid"; case .gate: return "Gate grid" } }
}
/// The looks of the controls that show a grid over the lanes: the VELOCITY tab's grid button's (radius 6, a 1 pt line of the lane colour while open). The riff picture's line stands 2 outside it; STACK's picture is the
/// grid bar's, half as large again.
enum EuclideousPhoneOverMetrics {
    static let buttonRadius: CGFloat = 6, openBorder: CGFloat = 1, pictureRing: CGFloat = 2, pictureScale: CGFloat = 1.5
}
/// STACK's grid button: at the end of the BASS row, in what the row's own controls leave (`used`: the label, the switch and HOLD | FIRST with their gaps), 6 from them, no wider than 96 and no narrower than 44; 1 in at the
/// top and the bottom, as HOLD | FIRST is.
func euclideousPhoneStackGridButton(row: CGSize, used: CGFloat) -> CGRect {
    let w = max(44, min(96, row.width - used - 6))
    return CGRect(x: row.width - w, y: 1, width: w, height: max(1, row.height - 2))
}
/// MINI SPLIT in Mini Drums: EUCLID's HITS and STEPS with − and + beside the number: where the number's box would be under its 52 between them (STRIP's short box).
func euclideousPhoneEuclidSideways(_ L: EuclideousEuclidTabLayout) -> Bool { L.floors.contains("valueBox") }
/// MINI SPLIT in Mini Drums: EARLY and LATE are under TILT's own words, so a slider too short for both lines leaves them out.
func euclideousPhoneTiltEnds(height h: CGFloat) -> Bool { h >= 44 }
/// MINI SPLIT in Mini Drums: a POOL cell too short for its three lines (the rank, the note, its name: 1.2 of each size and 1 between them) has them on one. STRIP's alone.
func euclideousPhonePoolCellShort(_ L: EuclideousDrumKitCardLayout) -> Bool { (L.cells.first?.height ?? .infinity) < 1.2 * (L.cellRankFont + L.cellNoteFont + L.cellNameFont) + 2 }
/// MINI SPLIT: PLAY KIT in an open lane (Mini Drums' KIT), where that button was: as wide as PLAY STACK in Mini Melodic's, and the row's height.
func euclideousPhoneKitPlayButton(row: CGRect) -> CGRect { CGRect(x: row.maxX - EuclideousSplitTabMetrics.playW, y: row.minY, width: EuclideousSplitTabMetrics.playW, height: row.height) }
/// KIT's grid button (Mini Drums): at the end of the SWAP | LAYER row, a quarter of the row wide, no wider than 96 and no narrower than 44; 1 in at the top and the bottom. The switch gives up that and 6 more.
func euclideousPhoneKitGridButton(row: CGRect) -> CGRect {
    let w = max(44, min(96, row.width / 4))
    return CGRect(x: row.maxX - w, y: row.minY + 1, width: w, height: max(1, row.height - 2))
}

// MARK: - §7.1–§7.6 CHORDS

/// The two parts of HARMONY a Mini Melodic's box shows.
/// MINI MELODIC 2 §6: `keyBlock` is the roots, the scales and CHORDS' TIME and STEPS, over the lanes; `chordsWhole` the chord grid alone, in the whole of the box's view.
enum EuclideousPhoneHarmonyPart { case chords, key, keyBlock, chordsWhole }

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

// MARK: - MINI MELODIC 2 (ferry 2026-12-29, `Docs/ferry-mini-melodic-2.md`) §2 the page with the grid bar

/// §2: five blocks: the transport row (app only), the header, the lanes panel, the box and the grid bar. § numbers from here on are that ferry's.
enum EuclideousPhoneBarMetrics {
    /// §2.2 the bar in a row; §2.3 as a column in STRIP.
    static let barH: CGFloat = 38, columnW: CGFloat = 66
    /// §2.5: the lanes panel's padding in every shape.
    static let panelPad: CGFloat = 4
    /// §2.4 UPRIGHT: the box, and the least it gives up to (a lane tab's view of 250: `EuclideousPhoneMetrics.viewMinH`).
    static let boxH: CGFloat = 342, boxMinH: CGFloat = 308
    /// §2.4: a strip in SIDE and STRIP is never under this.
    static let stripMinH: CGFloat = 44
    /// LANE BUTTONS (Paul 2026-12-29, over §3.2's 22; 34 is his pick of 22, 34 and 44 on 2026-12-30): a lane's edit button is 34 wide. The steps give up the 12; the header keeps §2.5's lines, settings over the edit
    /// buttons and the masters over the PLAY buttons, so the key button gives up the same, and under a page 378 wide, where it is at its 98, the three icons do (33.3 in AUM on a 402-wide phone, 28.3 on a 375-wide one).
    static let editW: CGFloat = 34
    /// §2.4: the smallest UPRIGHT page is 343 wide, which leaves a view 319. §2.3: in STRIP a lane tab's view and the leading column go down to 346.
    static let viewMinW: CGFloat = 319, stripViewW: CGFloat = 346, stripLeadMin: CGFloat = 346
    static func panelH(strip h: CGFloat) -> CGFloat { 4 * h + 3 * EuclideousPhoneMetrics.stripGap + 2 * panelPad }
    /// STRIP's trailing column: the box with a lane's tabs down its side, 4, the bar.
    static var stripTrailMin: CGFloat { typealias M = EuclideousPhoneMetrics; return stripViewW + M.tabColumnW + M.tabToView + 2 * M.boxPad + M.stripColumnGap + columnW }
    /// The smallest size each shape is whole at, its padding included (the Minis ferry's 3.7).
    static func minSize(_ s: EuclideousPhoneShape, app: Bool) -> CGSize {
        typealias M = EuclideousPhoneMetrics
        let pad = M.pad(s), top = M.topH(app: app, s)
        switch s {
        case .upright: return CGSize(width: viewMinW + 2 * M.boxPad + 2 * pad, height: 2 * pad + top + panelH(strip: M.shortH) + pad + boxMinH + pad + barH)      // 343 × 637, 687 in the app
        case .side: return CGSize(width: 2 * (viewMinW + 2 * M.boxPad) + M.columnGap2 + 2 * pad, height: 2 * pad + max(M.boxH(s, view: M.viewMinH), top + panelH(strip: stripMinH) + pad + barH))      // 680 × 320, 349 in the app
        case .strip: return CGSize(width: stripLeadMin + M.stripColumnGap + stripTrailMin + 2 * pad, height: 2 * pad + 2 * M.boxPad + M.viewMinH)      // 876 × 270
        }
    }
}
/// The smallest size of a shape on either page.
func euclideousPhoneMinSize(_ s: EuclideousPhoneShape, app: Bool, bar: Bool, split: Bool = false) -> CGSize { split ? EuclideousPhoneSplitMetrics.minSize(s, app: app) : bar ? EuclideousPhoneBarMetrics.minSize(s, app: app) : EuclideousPhoneMetrics.minSize(s, app: app) }

/// §2.2–§2.5: the page with the grid bar, at every size. UPRIGHT: one column, the bar at its foot. SIDE: the bar under the lanes, the box beside them at full height. STRIP: the box, then the bar as a column at the far edge.
/// The strips are the SHORT ones at every height (§3.1) and the header has one arrangement, settings over the edit buttons (§2.5).
private func euclideousPhoneBarLayout(_ r: EuclideousPhoneRoom) -> EuclideousPhoneLayout {
    typealias M = EuclideousPhoneMetrics; typealias B = EuclideousPhoneBarMetrics
    let shape = euclideousPhoneShape(r), fit = euclideousPhoneScale(shape, r), scale = fit.scale, w = fit.size.width, h = fit.size.height
    let pad = M.pad(shape), top = M.topH(app: r.app, shape), rows = 2 * B.panelPad + 3 * M.stripGap, hh = min(h, euclideousPhoneFullSize(shape).height)      // BIG ROOMS, as above

    var lead: CGRect, box: CGRect, bar: CGRect, stripH: CGFloat      // `lead`: the transport row, the header and the lanes
    if shape == .upright {
        let cw = min(M.columnMaxW, w - 2 * pad), room = hh - 2 * pad - top - 2 * pad - B.barH            // what the lanes and the box share (§2.4)
        var bh = B.boxH
        stripH = (room - bh - rows) / 4
        if stripH < M.shortH { stripH = M.shortH; bh = room - B.panelH(strip: stripH) }
        else if stripH > M.stripMaxH { stripH = M.stripMaxH; bh = min(M.boxMaxH, room - B.panelH(strip: stripH)) }
        let ph = B.panelH(strip: stripH), y = (h - (top + ph + pad + bh + pad + B.barH)) / 2
        lead = CGRect(x: (w - cw) / 2, y: y, width: cw, height: top + ph)
        box = CGRect(x: lead.minX, y: lead.maxY + pad, width: cw, height: bh)
        bar = CGRect(x: lead.minX, y: box.maxY + pad, width: cw, height: B.barH)
    } else {
        let l = r.insetLeading ? 0 : pad, t = r.insetTrailing ? 0 : pad, both = w - l - t
        if shape == .side {
            let cw = min(M.columnMaxW, (both - M.columnGap2) / 2)
            stripH = min(M.stripMaxH, (hh - 2 * pad - top - pad - B.barH - rows) / 4)
            let ph = B.panelH(strip: stripH), lh = top + ph + pad + B.barH, x = l + (both - 2 * cw - M.columnGap2) / 2, y = (h - lh) / 2
            lead = CGRect(x: x, y: y, width: cw, height: top + ph)
            bar = CGRect(x: x, y: lead.maxY + pad, width: cw, height: B.barH)
            box = CGRect(x: lead.maxX + M.columnGap2, y: y, width: cw, height: min(M.boxMaxH, lh))
        } else {
            let gap = M.stripColumnGap
            var tw = (both - gap - M.stripLead) / 2, lw = tw + M.stripLead                             // the trailing column: the box, 4, the bar
            if tw < B.stripTrailMin { tw = B.stripTrailMin; lw = both - gap - tw }                     // §2.3: the leading column gives up width, down to 346
            lw = min(M.columnMaxW, lw)
            let bw = min(M.columnMaxW, tw - gap - B.columnW)
            stripH = min(M.stripMaxH, (hh - 2 * pad - top - rows) / 4)
            let lh = top + B.panelH(strip: stripH), bh = min(M.boxMaxH, lh), x = l + (both - lw - gap - bw - gap - B.columnW) / 2, y = (h - lh) / 2
            lead = CGRect(x: x, y: y, width: lw, height: lh)
            box = CGRect(x: lead.maxX + gap, y: y, width: bw, height: bh)
            bar = CGRect(x: box.maxX + gap, y: y, width: B.columnW, height: bh)
        }
    }

    let panel = CGRect(x: lead.minX, y: lead.minY + top, width: lead.width, height: lead.height - top)
    let strips = (0..<4).map { CGRect(x: panel.minX + B.panelPad, y: panel.minY + B.panelPad + CGFloat($0) * (stripH + M.stripGap), width: max(1, panel.width - 2 * B.panelPad), height: stripH) }

    // §2.5 the header: settings over the edit buttons, the masters over the PLAY buttons, in every shape
    let y = lead.minY + top - pad - M.headerH, parts = euclideousPhoneStripParts(strips[0], variant: .short, bar: true), g = M.headerGap
    func item(_ x0: CGFloat, _ x1: CGFloat) -> CGRect { CGRect(x: x0, y: y, width: max(1, x1 - x0), height: M.headerH) }
    let settings = item(panel.minX, parts.edit.maxX), riff = item(parts.playRiff.minX, parts.playRiff.minX + M.masterW), stack = item(parts.playStack.minX, panel.maxX)
    let free = stack.minX - riff.maxX, icons: CGFloat = 3
    let iw = r.key ? min(M.iconW(shape), (free - (icons + 2) * g - M.keyMinW) / icons) : min(M.drumIconMax, (free - (icons + 1) * g) / icons)
    let undo = item(riff.maxX + g, riff.maxX + g + iw), redo = item(undo.maxX + g, undo.maxX + g + iw), load = item(stack.minX - g - iw, stack.minX - g), key = r.key ? item(redo.maxX + g, load.minX - g) : .zero

    // §5.2: a lane's tabs are as built, in a row over its view or down its side in STRIP; a grid has the whole inside (`gridView`)
    let inner = box.insetBy(dx: M.boxPad, dy: M.boxPad), side = shape == .strip
    let tabs = CGRect(x: inner.minX, y: inner.minY, width: side ? M.tabColumnW : inner.width, height: side ? inner.height : M.tabRowH)
    let view = side ? CGRect(x: tabs.maxX + M.tabToView, y: inner.minY, width: max(1, inner.maxX - tabs.maxX - M.tabToView), height: inner.height)
                    : CGRect(x: inner.minX, y: tabs.maxY + M.tabToView, width: inner.width, height: max(1, inner.maxY - tabs.maxY - M.tabToView))
    return EuclideousPhoneLayout(shape: shape, variant: .short, size: CGSize(width: w, height: h), scale: scale,
                                 transport: r.app ? CGRect(x: lead.minX, y: lead.minY, width: lead.width, height: M.transportH) : .zero,
                                 riffMaster: riff, undo: undo, redo: redo, key: key, load: load, settings: settings, stackMaster: stack,
                                 lanesPanel: panel, strips: strips, box: box, tabs: tabs, view: view,
                                 // §4.5: LOAD and settings end above the bar in UPRIGHT, and fill the box beside it otherwise
                                 page: shape == .upright ? CGRect(x: panel.minX, y: panel.minY, width: panel.width, height: box.maxY - panel.minY) : box,
                                 bar: bar)
}

// MARK: - MINI SPLIT (ferry 2026-12-31, `Docs/ferry-mini-split.md`) §2 the page with one row of tabs: six since Paul's word the same day ("The tabs look a little too small"), RESETS and FILL gone

enum EuclideousPhoneSplitMetrics {
    /// §2.2 the tab bar, a row in every shape; in STRIP it is the header's height, beside it (Paul 2026-12-31: "I wanted these on the top"; the ferry had a column there).
    static let barH: CGFloat = 50, stripBarH: CGFloat = EuclideousPhoneMetrics.headerH      // (the ferry's was 38)
    /// §2.3 UPRIGHT: the lanes panel and the box share the height that is left 3 to 4; the panel is never over 401 (four strips of 96) and the box never over 600.
    static let panelShare: CGFloat = 3.0 / 7.0, panelMaxH: CGFloat = 401, boxMaxH: CGFloat = 600
    /// §2.6 the least a strip is: 50 in UPRIGHT, 44 in SIDE and STRIP; the least the box's view is, 250 tall in SIDE (under it a plug-in window is STRIP) and 346 wide in STRIP; UPRIGHT's column 343 and SIDE's columns 324.
    static let uprightStripMin: CGFloat = 50, stripMin: CGFloat = 44, sideViewMinH: CGFloat = 250, stripViewMinW: CGFloat = 346, stripLeadMin: CGFloat = 346, uprightMinW: CGFloat = 343, sideColumnMinW: CGFloat = 324
    /// §4.1 an open lane: 5 after the numbers, radius 10, padding 6; its number runs 5.5 wider.
    static let openGap: CGFloat = 5, openRadius: CGFloat = 10, openPad: CGFloat = 6, numberRuns: CGFloat = 5.5
    /// §4.7: the least an open lane's view must be for a pop-up to open in it with its controls at their Fourfold sizes (RANKS: 214 of content and 12 of padding).
    static let popupMinH: CGFloat = 226
    /// §2.7 the tabs: a tile 1.5 in from its cell's sides and 2.5 from its top and bottom, radius 7 in a container of radius 9; labels 13 heavy, 12 where the longest word would not fit its tile at 13.
    static let tileSide: CGFloat = 1.5, tileEnd: CGFloat = 2.5, radius: CGFloat = 9, tileRadius: CGFloat = 7, font: CGFloat = 13, tightFont: CGFloat = 12, smallFont: CGFloat = 11, leastFont: CGFloat = 10
    static func panelH(strip h: CGFloat) -> CGFloat { EuclideousPhoneBarMetrics.panelH(strip: h) }
    /// BIG ROOMS: the room each shape is full at. UPRIGHT: the panel at 401 and the box at 600. SIDE: the panel at 401.
    static var fullUprightH: CGFloat { typealias M = EuclideousPhoneMetrics; let pad = M.pad(.upright); return 2 * pad + M.topH(app: false, .upright) + panelMaxH + pad + boxMaxH + pad + barH }      // 1125
    static var fullSideH: CGFloat { typealias M = EuclideousPhoneMetrics; return 2 * M.pad(.side) + M.topH(app: false, .side) + panelMaxH }      // 463
    /// §2.6 the smallest size each shape is whole at, its padding included.
    static func minSize(_ s: EuclideousPhoneShape, app: Bool) -> CGSize {
        typealias M = EuclideousPhoneMetrics
        let pad = M.pad(s), top = M.topH(app: app, s)
        switch s {
        case .upright:      // a column 343 wide in a room 630 tall, 680 in the app: the panel at four strips of 50 is three sevenths of what the two share
            let panel = panelH(strip: uprightStripMin)
            return CGSize(width: uprightMinW, height: 2 * pad + top + (panel / panelShare).rounded(.down) + 2 * pad + barH)
        case .side:         // columns 324 wide in a room 330 tall: the box's view 250, or four strips of 44 under the app's transport
            return CGSize(width: 2 * sideColumnMinW + M.columnGap2 + 2 * pad, height: 2 * pad + max(sideViewMinH + 2 * M.boxPad + pad + barH, top + panelH(strip: stripMin)))
        case .strip:        // 716 × 249
            return CGSize(width: stripLeadMin + M.stripColumnGap + stripViewMinW + 2 * M.boxPad + 2 * pad, height: 2 * pad + top + panelH(strip: stripMin))
        }
    }
}

/// §2.1–§2.6: Mini Melodic's page since MINI SPLIT. Five blocks: the transport row (the app's), the header, the lanes panel, the box and the tab bar. UPRIGHT: one column, the panel and the box sharing the height 3 to 4,
/// the tab bar between the header and the panel (Paul 2026-12-31; the ferry had it at the foot). SIDE: two equal columns, the lanes panel taking the rest of the leading one, the tab bar over the box in the trailing one. STRIP: the same, the bar as tall as the header, so that the box starts where the lanes panel does.
/// The header, the panel's padding and the strips are MM2's (the SHORT strips, the 34-wide numbers); `view` is the box's view, 6 in.
private func euclideousPhoneSplitLayout(_ r: EuclideousPhoneRoom) -> EuclideousPhoneLayout {
    typealias M = EuclideousPhoneMetrics; typealias B = EuclideousPhoneBarMetrics; typealias S = EuclideousPhoneSplitMetrics
    let shape = euclideousPhoneShape(r), fit = euclideousPhoneScale(shape, r), scale = fit.scale, w = fit.size.width, h = fit.size.height
    let pad = M.pad(shape), top = M.topH(app: r.app, shape), rows = 2 * B.panelPad + 3 * M.stripGap

    // The tabs are at the top (Paul 2026-12-31): in UPRIGHT between the header and the lanes, in SIDE and STRIP over the box
    let over = shape == .upright ? S.barH + pad : 0
    var lead: CGRect, box: CGRect, bar: CGRect      // `lead`: the transport row, the header, UPRIGHT's tabs and the lanes
    if shape == .upright {
        let cw = min(M.columnMaxW, w - 2 * pad), room = h - 2 * pad - top - 2 * pad - S.barH             // what the lanes and the box share (§2.3)
        let ph = min(S.panelMaxH, (room * S.panelShare).rounded()), bh = min(S.boxMaxH, room - ph), y = max(pad, (h - (top + ph + pad + bh + pad + S.barH)) / 2)
        lead = CGRect(x: (w - cw) / 2, y: y, width: cw, height: top + over + ph)
        box = CGRect(x: lead.minX, y: lead.maxY + pad, width: cw, height: bh)
        bar = CGRect(x: lead.minX, y: lead.minY + top, width: cw, height: S.barH)
    } else {
        let l = r.insetLeading ? 0 : pad, t = r.insetTrailing ? 0 : pad, both = w - l - t
        if shape == .side {
            let cw = min(M.columnMaxW, (both - M.columnGap2) / 2), lh = min(h - 2 * pad, top + S.panelMaxH), x = l + (both - 2 * cw - M.columnGap2) / 2, y = (h - lh) / 2
            lead = CGRect(x: x, y: y, width: cw, height: lh)
            bar = CGRect(x: lead.maxX + M.columnGap2, y: y, width: cw, height: S.barH)
            box = CGRect(x: bar.minX, y: bar.maxY + pad, width: cw, height: max(1, lh - pad - S.barH))
        } else {
            let gap = M.stripColumnGap, trailMin = S.stripViewMinW + 2 * M.boxPad
            var tw = (both - gap - M.stripLead) / 2, lw = tw + M.stripLead                             // the trailing column: the tab bar, 4, the box
            if tw < trailMin { tw = trailMin; lw = both - gap - tw }                                   // §2.5: the leading column gives up width, down to 346
            lw = min(M.columnMaxW, lw)
            let bw = min(M.columnMaxW, tw), lh = min(h - 2 * pad, top + S.panelMaxH), x = l + (both - lw - gap - bw) / 2, y = (h - lh) / 2
            lead = CGRect(x: x, y: y, width: lw, height: lh)
            bar = CGRect(x: lead.maxX + gap, y: y, width: bw, height: S.stripBarH)
            box = CGRect(x: bar.minX, y: bar.maxY + pad, width: bw, height: max(1, lh - pad - S.stripBarH))
        }
    }

    let panel = CGRect(x: lead.minX, y: lead.minY + top + over, width: lead.width, height: lead.height - top - over), stripH = max(1, (panel.height - rows) / 4)
    let strips = (0..<4).map { CGRect(x: panel.minX + B.panelPad, y: panel.minY + B.panelPad + CGFloat($0) * (stripH + M.stripGap), width: max(1, panel.width - 2 * B.panelPad), height: stripH) }

    // MM2 §2.5 the header: settings over the numbers, the masters over the PLAY buttons, in every shape
    let y = lead.minY + top - pad - M.headerH, parts = euclideousPhoneStripParts(strips[0], variant: .short, bar: true), g = M.headerGap
    func item(_ x0: CGFloat, _ x1: CGFloat) -> CGRect { CGRect(x: x0, y: y, width: max(1, x1 - x0), height: M.headerH) }
    let settings = item(panel.minX, parts.edit.maxX), riff = item(parts.playRiff.minX, parts.playRiff.minX + M.masterW), stack = item(parts.playStack.minX, panel.maxX)
    let free = stack.minX - riff.maxX, icons: CGFloat = 3
    let iw = r.key ? min(M.iconW(shape), (free - (icons + 2) * g - M.keyMinW) / icons) : min(M.drumIconMax, (free - (icons + 1) * g) / icons)
    let undo = item(riff.maxX + g, riff.maxX + g + iw), redo = item(undo.maxX + g, undo.maxX + g + iw), load = item(stack.minX - g - iw, stack.minX - g), key = r.key ? item(redo.maxX + g, load.minX - g) : .zero

    var L = EuclideousPhoneLayout(shape: shape, variant: .short, size: CGSize(width: w, height: h), scale: scale,
                                  transport: r.app ? CGRect(x: lead.minX, y: lead.minY, width: lead.width, height: M.transportH) : .zero,
                                  riffMaster: riff, undo: undo, redo: redo, key: key, load: load, settings: settings, stackMaster: stack,
                                  lanesPanel: panel, strips: strips, box: box, tabs: .zero, view: box.insetBy(dx: M.boxPad, dy: M.boxPad),
                                  // §2.11: LOAD and settings start under the tab bar in UPRIGHT, and fill the box otherwise, the four lanes beside them
                                  page: shape == .upright ? CGRect(x: panel.minX, y: panel.minY, width: panel.width, height: box.maxY - panel.minY) : box,
                                  bar: bar)
    L.split = true
    return L
}

/// §2.7 the tab bar's equal cells, from the leading end. `fill` is the lit tile (1.5 in from the cell's sides, 2.5 from its top and bottom); `hit` the whole cell. Local to the bar.
func euclideousPhoneSplitTabs(size: CGSize, count: Int = EuclideousPhoneTab.list().count) -> [EuclideousPhoneTabCell] {
    typealias S = EuclideousPhoneSplitMetrics
    let n = max(1, count), each = size.width / CGFloat(n)
    return (0..<n).map { i in
        let cell = CGRect(x: CGFloat(i) * each, y: 0, width: each, height: size.height)
        return EuclideousPhoneTabCell(fill: cell.insetBy(dx: S.tileSide, dy: S.tileEnd), hit: cell)
    }
}
/// §2.7: one size for every tab: 13 heavy, or 12 or 11 where the longest word (EUCLID, in both Minis) is wider than the lit tile. Mini Melodic's six: 13, and 12 on a page under about 354. Mini Drums' seven: 12 on a phone, 11 under about 367, 10 under about 354 (the smallest plug-in windows alone).
func euclideousPhoneSplitTabFont(cellWidth w: CGFloat) -> CGFloat {
    typealias S = EuclideousPhoneSplitMetrics
    let longest = EuclideousPhoneTab.allCases.map(\.label.count).max() ?? 0
    return [S.font, S.tightFont, S.smallFont].first { EuclideousHeaderStatusMetrics.statusTextWidth(longest, size: $0, tracking: EuclideousPhoneTabMetrics.tracking) <= w - 2 * S.tileSide } ?? S.leastFont
}

/// §2.7, §2.8 the tabs of both Minis; `list` is the bar's order: Mini Melodic's six, and Mini Drums' seven (Paul 2027-01-01, his pick B).
enum EuclideousPhoneTab: String, CaseIterable, Equatable {
    case pool, euclid, riff, stack, kit, vel, gate, fill, out
    static func list(_ features: FourfoldFeatures = .current) -> [EuclideousPhoneTab] {
        features.melodicMode ? [.euclid, .riff, .stack, .vel, .gate, .out] : [.pool, .euclid, .kit, .vel, .gate] + (features.fill ? [.fill] : []) + [.out]
    }
    /// The tab the page opens on, with lane 1 open: RIFF, or KIT.
    static func opening(_ features: FourfoldFeatures = .current) -> EuclideousPhoneTab { features.melodicMode ? .riff : .kit }
    var label: String { switch self { case .pool: return "POOL"; case .kit: return "KIT"; case .fill: return "FILL"; case .euclid: return "EUCLID"; case .riff: return "RIFF"; case .stack: return "STACK"; case .vel: return "VEL"; case .gate: return "GATE"; case .out: return "OUT" } }
    /// §9.3
    var spoken: String { switch self { case .pool: return "Pool"; case .kit: return "Kit"; case .fill: return "Fill"; case .euclid: return "Euclid"; case .riff: return "Riff"; case .stack: return "Stack"; case .vel: return "Velocity"; case .gate: return "Gate"; case .out: return "Outputs" } }
    /// §2.8: on RIFF, STACK (KIT), VEL and GATE the box is that grid, and a lane's number opens the lane in the lanes panel.
    var grid: Bool { self == .riff || self == .stack || self == .kit || self == .vel || self == .gate }
    /// The lane tab whose body this tab shows: in the box (POOL, EUCLID, FILL) or in an open lane (the grid tabs). OUT has none. `drum`: a DRUM session's VELOCITY is the tab MELODIC calls RIFF (`euclideousLaneStripOrder`).
    func laneTab(drum: Bool) -> EuclideousPageTab? { switch self { case .pool: return .pool; case .fill: return .fill; case .euclid: return .rhythm; case .riff: return .riff; case .stack, .kit: return .notes; case .vel: return drum ? .riff : .velocity; case .gate: return .gate; case .out: return nil } }
    /// The grid in the box on a grid tab, and on OUT.
    var phoneGrid: EuclideousPhoneGrid? { switch self { case .riff: return .riff; case .stack, .kit: return .stack; case .vel, .gate: return .velocityGate; case .out: return .out; default: return nil } }
    /// §2.9: VEL and GATE are the two halves of the velocity and gate grid, one on each tab.
    var half: EuclideousVelGateHalf? { self == .vel ? .vel : self == .gate ? .gate : nil }
}

/// §2.10–§2.12, §3, §7.2: what a Mini's page shows. The tab, the chosen lane and whether it is open: VIEW STATE, never in the document, never in undo. LOAD and settings are the page's own (`covered`).
struct EuclideousPhoneSplit: Equatable {
    /// §2.12, as Paul changed it (2026-12-31): first launch opens on RIFF (Mini Drums: KIT) with lane 1 open.
    private(set) var tab: EuclideousPhoneTab
    init(features: FourfoldFeatures = .current) { tab = .opening(features) }
    /// §3.1: one lane is the chosen one, and every tab uses it.
    private(set) var lane = 0
    /// §3.3: one value for the grid tabs (RIFF, STACK or KIT, VEL and GATE); the others don't show it and don't change it.
    private(set) var open = true
    /// §7: the key and the chords are over the lanes panel and the box.
    private(set) var key = false
    /// §2.10, as Paul changed it (2026-12-31): a tap on a tab shows it, and RIFF, STACK, VEL and GATE open on the chosen lane: the one last picked on any tab, or lane 1. A tap on the lit one of those shows the four
    /// lanes, and the next opens the lane again. §7.2: with the key and the chords open no tab is lit, and a tap on any closes them and shows that tab.
    /// `covered` (§2.11): LOAD or settings was open (the page closes it first); no tab was lit, so the tap shows its tab.
    mutating func tapTab(_ t: EuclideousPhoneTab, covered: Bool = false) {
        if key || covered || t != tab { key = false; tab = t; if t.grid { open = true } } else if t.grid { open.toggle() }
    }
    /// §3.2: on EUCLID a number chooses that lane; on RIFF, STACK, VEL or GATE it opens that lane, which becomes the chosen one, and on the open lane's own number closes it. On OUT the
    /// numbers are dimmed and do nothing (Paul 2026-12-31; the ferry had them go to EUCLID). With the key and the chords open (the numbers are under them) nothing can be tapped.
    mutating func tapNumber(_ n: Int) {
        guard (0..<4).contains(n), !key else { return }
        switch tab {
        case .out: break
        case .pool, .euclid, .fill: lane = n
        default: if open && lane == n { open = false } else { lane = n; open = true }
        }
    }
    mutating func tapKey() { key.toggle() }
    mutating func closeKey() { key = false }
    /// The lane open in the lanes panel now: on the four grid tabs alone, and not under the key and the chords.
    var openLane: Int? { tab.grid && open && !key ? lane : nil }
    /// §3.4, §5.4: the lane picked out on EUCLID (its strip's look, the 2 pt line along the box's top edge).
    var chosenLane: Int? { !tab.grid && tab != .out && !key ? lane : nil }
    /// §3.4 the number that is lit: the open lane's, or the chosen lane's on EUCLID. None while LOAD or settings is open (§2.11).
    func litNumber(covered: Bool) -> Int? { covered ? nil : openLane ?? chosenLane }
    /// §2.11, §7.2 the tab that is lit: none while LOAD, settings or the key and the chords is open.
    func litTab(covered: Bool) -> EuclideousPhoneTab? { covered || key ? nil : tab }
    /// Paul 2026-12-31: on OUT, which is about no one lane, the four numbers are drawn at `dim` and take no tap.
    var numbersOff: Bool { tab == .out }
    static let dim = 0.42
    /// The lane whose tab body is drawn, and where: in the box on EUCLID, in the open lane on the grid tabs.
    var bodyLane: Int? { openLane ?? chosenLane }
    /// §9.4 what the page changed to: "Riff grid", "Lane 2, riff", "Lane 2, Euclid", "Outputs", "Key and chords".
    var spoken: String {
        if key { return "Key and chords" }
        if tab == .out { return "Outputs" }
        if tab.grid { return open ? "Lane \(lane + 1), \(tab.spoken.lowercased())" : "\(tab.spoken) grid" }
        return "Lane \(lane + 1), \(tab.spoken)"
    }
}

/// §4.8: while a lane is open its grid picks it out: how strongly another lane's marks are drawn (RIFF's arrows 50 %, its rails 55 %, VEL's and GATE's footer bars 50 %; STACK's headers are the lane's colour at 20 %).
/// It multiplies with a muted lane's own dim. `open` nil (no lane open; Fourfold and Mini Drums always): everything is drawn as built.
enum EuclideousOpenLaneMarks {
    static let arrow = 0.5, rail = 0.55, footer = 0.5, header = 0.2
    static func strength(_ lane: Int, open: Int?, _ dim: Double) -> Double { open == nil || open == lane ? 1 : dim }
    /// An arrow the open lane shares takes the open lane's colour, whole; one it isn't in draws at half strength.
    static func arrow(_ spec: EuclideousArrowSpec, open: Int?) -> EuclideousArrowSpec {
        guard let open else { return spec }
        var s = spec
        if !spec.lanes.contains(open) { s.opacity *= arrow } else if spec.lanes.count > 1 { s.fill = .single(colour: euclideousLaneRGB[open % euclideousLaneRGB.count], topAlpha: EuclideousArrowStyle.topAlpha, bottomAlpha: EuclideousArrowStyle.bottomAlpha) }
        return s
    }
}

// MARK: - §3.2, §3.3 the rate on the edit button

/// The lane's rate under its number: the division, with a full stop for DOT and a T for TRIP ("1/16", "1/16.", "1/16T"), 8 pt at every length on the 34-wide button (LANE BUTTONS; it was 7 for the five-character ones, to fit 22). `spoken` (§10.2): "1/16", "1/16 dotted", "1/16 triplet".
func euclideousPhoneRateText(_ rate: ArpRate?) -> (text: String, spoken: String, size: CGFloat) {
    let r = euclideousRateDivisionFeel(rate ?? euclideousUnsetLaneRate), division = ["1/1", "1/2", "1/4", "1/8", "1/16", "1/32"][max(0, min(5, r.division))], feel = max(0, min(2, r.feel))
    let text = division + ["", ".", "T"][feel]
    return (text, division + ["", " dotted", " triplet"][feel], EuclideousPhoneEditMetrics.rateSize)
}
enum EuclideousPhoneEditMetrics {
    /// §3.2: the number, heavy, over the rate, the pair centred down the button. LANE BUTTONS (Paul 2026-12-30, the 34 he picked from the sheet): on the 34-wide button the number is 14 (was 13), the rate 8, their centres 16.5 apart (was 15.5).
    static let numberSize: CGFloat = 14, rateSize: CGFloat = 8, centres: CGFloat = 16.5
}

// MARK: - §4 the grid bar

enum EuclideousPhoneBarButtons {
    /// §4.1: the lit tile is 2.5 in from the container's edges. §4.2: the picture, 6, the label (9.6 heavy in a row; 9 in STRIP's column, the picture above it).
    static let edge: CGFloat = 2.5, radius: CGFloat = 9, tileRadius: CGFloat = 7, pictureGap: CGFloat = 6, rowFont: CGFloat = 9.6, columnFont: CGFloat = 9, columnGap: CGFloat = 4
    static func font(_ s: EuclideousPhoneShape) -> CGFloat { s == .strip ? columnFont : rowFont }
    static func word(_ t: String, _ font: CGFloat) -> CGFloat { EuclideousHeaderStatusMetrics.statusTextWidth(t.count, size: font, tracking: EuclideousPhoneTabMetrics.tracking) }
}
/// §4.2: in a row each button is as wide as its word plus the same amount for all; in STRIP's column the four are equal. `fill` is the lit tile's frame, `hit` what a finger gets, with no dead gap between two. Local to the bar.
func euclideousPhoneBarCells(size: CGSize, words: [String], shape: EuclideousPhoneShape) -> [EuclideousPhoneTabCell] {
    typealias K = EuclideousPhoneBarButtons
    let n = words.count, down = shape == .strip
    guard n > 0 else { return [] }
    let room = (down ? size.height : size.width) - 2 * K.edge
    var parts = [CGFloat](repeating: room / CGFloat(n), count: n)
    if !down { let w = words.map { K.word($0, K.rowFont) }, more = (room - w.reduce(0, +)) / CGFloat(n); for i in 0..<n { parts[i] = w[i] + more } }
    var at = K.edge
    return (0..<n).map { i in
        let from = i == 0 ? 0 : at, to = i == n - 1 ? (down ? size.height : size.width) : at + parts[i]
        defer { at += parts[i] }
        return down ? EuclideousPhoneTabCell(fill: CGRect(x: K.edge, y: at, width: size.width - 2 * K.edge, height: parts[i]), hit: CGRect(x: 0, y: from, width: size.width, height: to - from))
                    : EuclideousPhoneTabCell(fill: CGRect(x: at, y: K.edge, width: parts[i], height: size.height - 2 * K.edge), hit: CGRect(x: from, y: 0, width: to - from, height: size.height))
    }
}

/// §4.3 the buttons' pictures, about 17 × 14, from the grids' own data. Local to the picture; a rank's row counts from the bottom.
enum EuclideousPhoneBarPicture {
    static let size = CGSize(width: 17.1, height: 14.05)
    /// RIFF: eight columns 2.2 apart, each with one mark, 1.7 × 1.8, at its rank (1–8), 1.75 a rank. A rest (0) has none.
    static func riff(ranks: [Int]) -> [CGRect] {
        (0..<8).compactMap { c in
            let r = c < ranks.count ? ranks[c] : 0
            return (1...8).contains(r) ? CGRect(x: CGFloat(c) * 2.2, y: CGFloat(8 - r) * 1.75, width: 1.7, height: 1.8) : nil
        }
    }
    /// STACK: four lanes 4.5 apart, each with eight lines, 3.6 × 1.2, 1.75 apart; `lit[lane]` is its rank mask, bit 0 rank 1. Lit ranks at full strength, the rest at 22 %.
    static func stack(lit: [UInt8]) -> [(rect: CGRect, lit: Bool)] {
        (0..<4).flatMap { lane in (0..<8).map { rank in
            (CGRect(x: CGFloat(lane) * 4.5, y: CGFloat(7 - rank) * 1.75, width: 3.6, height: 1.2), lane < lit.count && (lit[lane] >> UInt8(rank)) & 1 != 0)
        } }
    }
    static let dim = 0.22
    /// Velocity and gate: eight bars 1.7 wide, 2.2 apart, 3.5 tall for each level (0–4) of the velocity grid, standing on the picture's foot.
    static func velocity(levels: [Int]) -> [CGRect] {
        (0..<8).compactMap { c in
            let v = max(0, min(4, c < levels.count ? levels[c] : 0))
            return v > 0 ? CGRect(x: CGFloat(c) * 2.2, y: 14 - 3.5 * CGFloat(v), width: 1.7, height: 3.5 * CGFloat(v)) : nil
        }
    }
    /// OUT: the emitter token's ring, 12 across.
    static let ring: CGFloat = 12
}

// MARK: - §7 EUCLID

/// §7.1, §7.2: Mini Melodic's EUCLID tab in a view W × H. Four rows, A to D, 6 apart, each in two halves 4 apart. At H 284 row B is 42 tall, C 36, D 40 and the keys in A's top and bottom lines 36; all of those scale by
/// H ÷ 284, held between 0.85 and 1.25, and A takes the rest.
///  A  HITS, 4, STEPS (each: +, 4, the value, 4, −)  |  three columns 4 apart, three lines 4 apart: 1/1 1/2 1/4 · 1/8 1/16 1/32 · EVEN DOT TRIP, level with the − keys
///  B  OFFSET                                         |  backward, both ways, forward, in the rate's three columns
///  C  RIFF OCT: a label 33 wide, then the five boxes  |  STACK OCT
///  D  RIFF OUT: the label, then A to D in four equal targets the row's height  |  STACK OUT
/// `floors`: what comes out under its Fourfold size, to be listed (in STRIP the 36 keys are 31.7).
struct EuclideousPhoneEuclidLayout: Equatable {
    var scale: CGFloat, rowA: CGFloat, keyH: CGFloat
    /// MINI SPLIT, STRIP with the tabs over the box: row A is too short for +, the value and − over each other (a value box under 34, its number's height): the keys are beside the value, as tall as the row, and the rate's three lines share it equally.
    var sideways: Bool
    var hits: CGRect, steps: CGRect, rates: [CGRect], feels: [CGRect]
    var offset: CGRect, directions: [CGRect]
    /// 0 the riff's, 1 the stack's.
    var octLabel: [CGRect], octBoxes: [CGRect], outLabel: [CGRect], outs: [[CGRect]]
    var floors: [String]
    static let gap: CGFloat = 6, inner: CGFloat = 4, labelW: CGFloat = 33, reference: CGFloat = 284
    /// §7.7: the emitter token, 31 across (the one routine draws it at any size).
    static let token: CGFloat = 31
}
/// A stepper's − and + beside its value: a third of what is left of the two gaps, and never over 44.
func euclideousStepperSideKeyW(_ width: CGFloat) -> CGFloat { min(44, max(1, (width - 2 * EuclideousPhoneEuclidLayout.inner) / 3)) }
func euclideousPhoneEuclidLayout(W: CGFloat, H: CGFloat) -> EuclideousPhoneEuclidLayout {
    typealias L = EuclideousPhoneEuclidLayout
    let k = max(0.85, min(1.25, H / L.reference)), bH = 42 * k, cH = 36 * k, dH = 40 * k
    let aH = max(1, H - bH - cH - dH - 3 * L.gap), sideways = aH - 72 * k - 2 * L.inner < 34, keyH = sideways ? max(1, (aH - 2 * L.inner) / 3) : 36 * k, half = max(1, (W - L.inner) / 2), x2 = half + L.inner
    let column = max(1, (half - L.inner) / 2), third = max(1, (half - 2 * L.inner) / 3), rateH = max(1, (aH - keyH - 2 * L.inner) / 2)
    func x3(_ i: Int) -> CGFloat { x2 + CGFloat(i) * (third + L.inner) }
    let bY = aH + L.gap, cY = bY + bH + L.gap, dY = cY + cH + L.gap
    func label(_ p: Int, _ y: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: p == 0 ? 0 : x2, y: y, width: L.labelW, height: h) }
    func rest(_ p: Int, _ y: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: (p == 0 ? 0 : x2) + L.labelW, y: y, width: max(1, half - L.labelW), height: h) }
    var floors: [String] = []
    if keyH < 36 - 0.01 { floors.append("the +, − and EVEN / DOT / TRIP keys \(keyH)") }
    if cH < 36 - 0.01 { floors.append("the OCT boxes \(cH)") }
    if sideways { floors.append("+ and − beside the value, \(euclideousStepperSideKeyW(column)) × \(aH)") } else if aH - 2 * keyH - 2 * L.inner < 52 { floors.append("the value boxes \(aH - 2 * keyH - 2 * L.inner)") }
    if third < 34 { floors.append("a rate key \(third) wide") }
    return EuclideousPhoneEuclidLayout(scale: k, rowA: aH, keyH: keyH, sideways: sideways,
                                       hits: CGRect(x: 0, y: 0, width: column, height: aH), steps: CGRect(x: column + L.inner, y: 0, width: column, height: aH),
                                       rates: (0..<6).map { CGRect(x: x3($0 % 3), y: CGFloat($0 / 3) * (rateH + L.inner), width: third, height: rateH) },
                                       feels: (0..<3).map { CGRect(x: x3($0), y: aH - keyH, width: third, height: keyH) },
                                       offset: CGRect(x: 0, y: bY, width: half, height: bH), directions: (0..<3).map { CGRect(x: x3($0), y: bY, width: third, height: bH) },
                                       octLabel: [label(0, cY, cH), label(1, cY, cH)], octBoxes: [rest(0, cY, cH), rest(1, cY, cH)], outLabel: [label(0, dY, dH), label(1, dY, dH)],
                                       outs: (0..<2).map { p in let r = rest(p, dY, dH); return (0..<4).map { CGRect(x: r.minX + CGFloat($0) * r.width / 4, y: r.minY, width: r.width / 4, height: r.height) } },
                                       floors: floors)
}

// MARK: - §6 the key and the chords, over the lanes and the box

/// §6.6 the key block at its full width: two rows of six roots, 8, two rows of four scales, 8, TIME and STEPS; 4 between keys, tiles and the two rows of each; the height less those gaps shared 40 : 40 : 32 : 32 : 37.
struct EuclideousPhoneKeyBlock: Equatable { var roots: [CGRect], scales: [CGRect], time: CGRect, steps: CGRect }
func euclideousPhoneKeyBlock(view: CGSize) -> EuclideousPhoneKeyBlock {
    let g: CGFloat = 4, between: CGFloat = 8, unit = max(1, view.height - 2 * g - 2 * between) / 181
    let rootH = 40 * unit, scaleH = 32 * unit, tileH = 37 * unit, rw = (view.width - 5 * g) / 6, sw = (view.width - 3 * g) / 4, tw = (view.width - g) / 2
    let scalesY = 2 * rootH + g + between, tilesY = scalesY + 2 * scaleH + g + between
    return EuclideousPhoneKeyBlock(roots: (0..<12).map { CGRect(x: CGFloat($0 % 6) * (rw + g), y: CGFloat($0 / 6) * (rootH + g), width: rw, height: rootH) },
                                   scales: (0..<8).map { CGRect(x: CGFloat($0 % 4) * (sw + g), y: scalesY + CGFloat($0 / 4) * (scaleH + g), width: sw, height: scaleH) },
                                   time: CGRect(x: 0, y: tilesY, width: tw, height: tileH), steps: CGRect(x: tw + g, y: tilesY, width: tw, height: tileH))
}
/// §6.7 the chord grid in the whole of the box's view, nothing under it: row labels 36 wide, 4, the columns, eight equal rows 3 apart. Columns as the Minis ferry's 7.2. (TIME and STEPS are in the key block: `.zero` here.)
func euclideousPhoneChordsWhole(view: CGSize, steps: Int) -> EuclideousPhoneChordsLayout {
    typealias G = EuclideousPhoneGridMetrics
    let n = max(1, min(16, steps)), left = G.labelW + EuclideousRiffPanelMetrics.labelGap, gap: CGFloat = n > 10 ? 2 : G.gap
    return EuclideousPhoneChordsLayout(steps: n, labelW: G.labelW, rowH: max(1, (view.height - 7 * EuclideousPhoneChordsLayout.rowGap) / 8), cellW: max(1, (view.width - left - CGFloat(n - 1) * gap) / CGFloat(n)), gap: gap, colsLeft: left,
                                       time: .zero, stepsTile: .zero)
}
