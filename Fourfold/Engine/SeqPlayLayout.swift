//  SeqPlayLayout.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §4 — the SEQ tab for PLAYING: its frames, what each tile and pad shows, what each control does now, and the VoiceOver words.
//  Foundation + CoreGraphics only: the view paints these and decides nothing. DEV BUILDS ONLY (`fourfoldScenesEnabled`).
//  Every frame is a function of the size it is given (the tab's body today; any other surface tomorrow — §10).

import Foundation
import CoreGraphics

// MARK: - §4.1 frames

/// Every frame in the tab BODY's own space (below the strip, inside the panel's 8 pt padding — `euclideousSeqTabBodySize`), measured as SCENES is: 12 at the sides, 10 under the strip, 10 above the bottom.
struct FourfoldSeqPlayLayout: Equatable {
    static let side: CGFloat = 12, top: CGFloat = 10, bottom: CGFloat = 10
    static let nowH: CGFloat = 100, rowGap: CGFloat = 8, transportH: CGFloat = 44                       // D17: the transport row is 44 tall
    static let nextW: CGFloat = 143, chevronW: CGFloat = 10, chevronGap: CGFloat = 4
    // SEQ MODE §7.1 (amendment 1 A5): run a 44 circle, HOLD the spare width, skip 44, BAR | END 96, REC a 44 circle, EDIT 58; 5 apart
    static let gap: CGFloat = 5, runW: CGFloat = 44, skipW: CGFloat = 44, whenW: CGFloat = 96, recW: CGFloat = 44, editW: CGFloat = 58
    static let tileRadius: CGFloat = 12, padRadius: CGFloat = 10, countSize: CGFloat = 22, recMark: CGFloat = 14
    static let padGap: CGFloat = 4
    // inside the tiles and pads
    static let tilePad: CGFloat = 8, numberSize: CGFloat = 12, leftSize: CGFloat = 25, small: CGFloat = 9, topLineH: CGFloat = 30, afterNumber: CGFloat = 6, afterLeft: CGFloat = 4, afterTop: CGFloat = 6
    static let quarterGap: CGFloat = 4, quarterPad: CGFloat = 6, quarterRadius: CGFloat = 5, progressH: CGFloat = 3
    static let padNumber: CGFloat = 11, padTop: CGFloat = 6, padAfterNumber: CGFloat = 4
    static let nextThumbW: CGFloat = 60, buttonText: CGFloat = 12
    static func lineH(_ size: CGFloat) -> CGFloat { (size * 1.2).rounded() }
    static func textW(_ s: String, _ size: CGFloat) -> CGFloat { FourfoldScenesLayout.textW(s, size) }

    var now: CGRect, chevron: CGRect, next: CGRect
    /// §4.7: with no playable row the now-and-next row is two equal buttons.
    var build: CGRect, rec: CGRect
    var run: CGRect, hold: CGRect, skip: CGRect, when: CGRect, edit: CGRect
    /// SEQ MODE §7.1: REC in the transport row (`rec` is the empty sequence's big button).
    var recSmall: CGRect
    var pads: [CGRect]

    init(body: CGSize) {
        let x0 = Self.side - FourfoldScenesLayout.panelPad, w = max(1, body.width - 2 * x0), y0 = Self.top - FourfoldScenesLayout.stripGap
        let foot = body.height - (Self.bottom - FourfoldScenesLayout.panelPad)
        let nowW = max(1, w - Self.nextW - Self.chevronW - 2 * Self.chevronGap)
        now = CGRect(x: x0, y: y0, width: nowW, height: Self.nowH)
        chevron = CGRect(x: now.maxX + Self.chevronGap, y: y0, width: Self.chevronW, height: Self.nowH)
        next = CGRect(x: chevron.maxX + Self.chevronGap, y: y0, width: Self.nextW, height: Self.nowH)
        let half = max(1, (w - Self.rowGap) / 2)
        build = CGRect(x: x0, y: y0, width: half, height: Self.nowH)
        rec = CGRect(x: build.maxX + Self.rowGap, y: y0, width: half, height: Self.nowH)
        let ty = y0 + Self.nowH + Self.rowGap, holdW = max(1, w - Self.runW - Self.skipW - Self.whenW - Self.recW - Self.editW - 5 * Self.gap)
        run = CGRect(x: x0, y: ty, width: Self.runW, height: Self.transportH)
        hold = CGRect(x: run.maxX + Self.gap, y: ty, width: holdW, height: Self.transportH)
        skip = CGRect(x: hold.maxX + Self.gap, y: ty, width: Self.skipW, height: Self.transportH)
        when = CGRect(x: skip.maxX + Self.gap, y: ty, width: Self.whenW, height: Self.transportH)
        recSmall = CGRect(x: when.maxX + Self.gap, y: ty, width: Self.recW, height: Self.transportH)
        edit = CGRect(x: recSmall.maxX + Self.gap, y: ty, width: Self.editW, height: Self.transportH)
        let py = ty + Self.transportH + Self.rowGap
        let pw = max(1, (w - 7 * Self.padGap) / 8), ph = max(1, (foot - py - Self.padGap) / 2)
        pads = (0..<fourfoldSeqBoxCount).map { CGRect(x: x0 + CGFloat($0 % 8) * (pw + Self.padGap), y: py + CGFloat($0 / 8) * (ph + Self.padGap), width: pw, height: ph) }
    }

    // ── inside the now tile (its own space) ──
    /// The row's number, top left.
    static func nowNumber(in t: CGSize) -> CGRect { CGRect(x: tilePad, y: tilePad, width: textW("16", numberSize), height: topLineH) }
    /// The 4 × 4 slot map on its chip, after the number, centred on the top line.
    static func nowMap(in t: CGSize) -> CGRect {
        let n = nowNumber(in: t), s = FourfoldSeqLayout.mapSide
        return CGRect(x: n.maxX + afterNumber, y: tilePad + (topLineH - s) / 2, width: s, height: s)
    }
    /// "/ 12 BAR", at the right of the top line, its foot on the big number's.
    static func nowOf(_ text: String, in t: CGSize) -> CGRect {
        let w = textW(text, small), h = lineH(small)
        return CGRect(x: t.width - tilePad - w, y: tilePad + topLineH - h - 3, width: w, height: h)
    }
    /// The bars left, 25 pt, ending where "/ 12 BAR" begins.
    static func nowLeft(_ left: String, of text: String, in t: CGSize) -> CGRect {
        let w = textW(left, leftSize), o = nowOf(text, in: t)
        return CGRect(x: o.minX - afterLeft - w, y: tilePad, width: w, height: topLineH)
    }
    /// SEQ MODE §7.4 — the count at the right of the top line, read as one item: the key BAR, the bar the row is on (22 pt), then "/ 12". With no count running it is a length: the number, then BAR.
    static func nowCount(_ number: String, of: String?, in t: CGSize) -> (key: CGRect, number: CGRect, of: CGRect) {
        let kw = textW(FourfoldSeqPlayText.bar, small), nw = textW(number, countSize), kh = lineH(small), foot = tilePad + topLineH - 4
        guard let of else {                                                                      // a length: "12 BAR"
            let key = CGRect(x: t.width - tilePad - kw, y: foot - kh, width: kw, height: kh)
            return (key, CGRect(x: key.minX - afterLeft - nw, y: tilePad, width: nw, height: topLineH), .zero)
        }
        let ow = of.isEmpty ? 0 : textW(of, small)
        let o = CGRect(x: t.width - tilePad - ow, y: foot - kh, width: ow, height: kh)
        let n = CGRect(x: o.minX - (of.isEmpty ? 0 : afterLeft) - nw, y: tilePad, width: nw, height: topLineH)
        return (CGRect(x: n.minX - afterLeft - kw, y: foot - kh, width: kw, height: kh), n, o)
    }
    /// The four lane quarters, in lane-card positions (1 2 over 3 4), between the top line and the progress bar.
    static func quarters(in t: CGSize) -> [CGRect] {
        let y = tilePad + topLineH + afterTop, h = max(1, (t.height - tilePad - y - quarterGap) / 2), w = max(1, (t.width - 2 * tilePad - quarterGap) / 2)
        return (0..<4).map { CGRect(x: tilePad + CGFloat($0 % 2) * (w + quarterGap), y: y + CGFloat($0 / 2) * (h + quarterGap), width: w, height: h) }
    }
    /// A lane's two thumbnail rows inside its quarter: the quarter's width less its padding, centred on its height.
    static func quarterRows(_ q: CGRect) -> CGRect {
        let m = FourfoldSceneThumbMetrics.large, h = 2 * m.rowH + m.rowGap
        return CGRect(x: q.minX + quarterPad, y: q.midY - h / 2, width: max(1, q.width - 2 * quarterPad), height: h)
    }

    // ── inside the next tile (its own space): the number top left, the map and the thumbnail bottom left, the bars bottom right — as a row of the sequence was drawn in the grid ──
    static func nextMap(in t: CGSize) -> CGRect { FourfoldSeqLayout.map(in: t) }
    /// The scene's thumbnail (the large marks) on its ground block, beside the map.
    static func nextThumb(in t: CGSize) -> CGRect {
        let m = nextMap(in: t), h = FourfoldScenesLayout.thumbH
        return CGRect(x: m.maxX + FourfoldSeqLayout.afterMap, y: m.maxY - h, width: nextThumbW, height: h)
    }

    // ── inside a pad (its own space): the number, and under it the slot map (no chip) ──
    static func padNumberRect(in p: CGSize) -> CGRect {
        let h = lineH(padNumber), block = h + padAfterNumber + FourfoldSeqLayout.mapSide - 2 * FourfoldSeqLayout.mapPad       // the number and the map's squares, centred in a pad taller than they need
        return CGRect(x: 0, y: max(padTop, (p.height - block) / 2), width: p.width, height: h)
    }
    /// The map's block (`FourfoldSeqLayout.mapSquares` reads it): its squares begin `padAfterNumber` under the number.
    static func padMap(in p: CGSize) -> CGRect {
        let s = FourfoldSeqLayout.mapSide, n = padNumberRect(in: p)
        return CGRect(x: (p.width - s) / 2, y: n.maxY + padAfterNumber - FourfoldSeqLayout.mapPad, width: s, height: s)
    }

    /// What is under 44 pt or does not fit — a flag with its size, never a clamp (§8 test 21).
    enum Floor: Equatable { case padUnder44(CGSize), transportUnder44(CGSize), transportText, nowTopLine, quarterRows, nextContents, padContents }
    var floors: [Floor] {
        var f: [Floor] = []
        if let p = pads.first?.size, p.width < 44 || p.height < 44 { f.append(.padUnder44(p)) }
        if let t = [run, hold, skip, recSmall, edit].first(where: { $0.width < 44 || $0.height < 44 }) { f.append(.transportUnder44(t.size)) }
        if Self.textW("HOLD", Self.buttonText) > hold.width - 8 || Self.textW("EDIT", Self.buttonText) > edit.width - 8 || Self.textW("END", FourfoldScenesLayout.settingText) > (when.width - 2) / 2 - 4 { f.append(.transportText) }
        let t = now.size
        if Self.nowCount("64", of: FourfoldSeqPlayText.outOf(64), in: t).key.minX < Self.nowMap(in: t).maxX + 4 { f.append(.nowTopLine) }
        if let q = Self.quarters(in: t).first, Self.quarterRows(q).height > q.height - 4 || Self.quarterRows(q).width < 24 { f.append(.quarterRows) }
        let n = next.size
        if FourfoldSeqLayout.barsNumber(64, in: n).minX < Self.nextThumb(in: n).maxX + 2 || FourfoldSeqLayout.barsWord(in: n).minX < Self.nextThumb(in: n).maxX + 2
            || min(Self.nextThumb(in: n).minY, FourfoldSeqLayout.barsNumber(64, in: n).minY) < FourfoldSeqLayout.inset + Self.lineH(Self.numberSize) { f.append(.nextContents) }
        if let p = pads.first?.size, Self.padMap(in: p).maxY - FourfoldSeqLayout.mapPad > p.height - 4 || FourfoldSeqLayout.mapSide - 2 * FourfoldSeqLayout.mapPad > p.width - 6 { f.append(.padContents) }
        return f
    }
}

// MARK: - §4.2, §4.3, §4.5 what the tab shows

/// §4.2 — the row the now tile shows (nil: none — no playable row, or REC armed with no row being written). `live`: it is playing (the selected look, the bar count running).
struct FourfoldSeqNowShown: Equatable { var row: Int, live: Bool, recording: Bool }
func fourfoldSeqNowShown(_ s: FourfoldSeqTabState) -> FourfoldSeqNowShown? {
    if let r = s.rec { return r.writing.map { FourfoldSeqNowShown(row: $0, live: true, recording: true) } }          // §4.8
    if let p = s.playing { return FourfoldSeqNowShown(row: p.box, live: true, recording: false) }
    return (s.standing ?? s.first).map { FourfoldSeqNowShown(row: $0, live: false, recording: false) }               // §4.6: SEQ off (or the host stopped) — no bar count running
}
/// §4.3 — the row the next tile shows, in this order: a waiting jump's row; the playing row itself while HOLD is on or it is a LOOP row; otherwise the row the walk plays next. Empty while REC is armed (§4.8).
struct FourfoldSeqNextShown: Equatable { var row: Int, waiting: Bool }
func fourfoldSeqNextShown(_ s: FourfoldSeqTabState) -> FourfoldSeqNextShown? {
    guard s.rec == nil else { return nil }
    if let j = s.jump { return FourfoldSeqNextShown(row: j, waiting: true) }
    if let p = s.playing, s.hold || s.boxes[p.box].next == p.box { return FourfoldSeqNextShown(row: p.box, waiting: false) }
    return s.nextRow.map { FourfoldSeqNextShown(row: $0, waiting: false) }
}
/// §4.7 — no playable row, and no take filling the rows: the now-and-next row is BUILD and REC.
func fourfoldSeqShowsBuild(_ s: FourfoldSeqTabState) -> Bool { s.first == nil && !(s.rec?.started ?? false) }

/// §4.5 — a pad as drawn. `noScene`: the row is filled but its scene slot is empty (dimmed, no action — D9).
enum FourfoldSeqPadLook: Equatable { case empty, noScene, filled, playing }
func fourfoldSeqPadLook(_ i: Int, _ s: FourfoldSeqTabState) -> FourfoldSeqPadLook {
    let b = s.boxes[i]
    guard b.filled else { return .empty }
    if s.playing?.box == i { return .playing }                                                                      // §4.6: with SEQ off nothing is playing, so no pad is in the selected look
    return b.slotFilled ? .filled : .noScene
}
/// REC acts (both REC buttons): always, except while a preview shows or the picker's copy is still on its way back (up to a bar) — the take would have no scene of its own to start from.
func fourfoldSeqRecCan(_ s: FourfoldSeqTabState) -> Bool { s.rec != nil || !s.previewBusy }
/// What acts now (§4.5–§4.8): a control that would do nothing is dimmed, and does nothing. `pad`: a filled pad with a scene.
struct FourfoldSeqPlayCan: Equatable { var run = false, hold = false, skip = false, when = false, pad = false, build = false, rec = false, edit = false }
func fourfoldSeqPlayCan(_ s: FourfoldSeqTabState, anySceneFilled: Bool, editor: Bool) -> FourfoldSeqPlayCan {
    let armed = s.rec != nil, any = s.first != nil
    // Review 2026-12-20: run can always turn a sequence that is ON off (the editor's run turns it on with nothing to play); REC waits while a preview shows or its copy is on its way back
    // (the audio unit refuses to arm then — the button must not look as if it would).
    return FourfoldSeqPlayCan(run: (any || s.on) && !armed, hold: any && !armed, skip: any && !armed && s.on && s.hostPlaying, when: any && !armed,
                              pad: any && !armed && s.hostPlaying, build: !armed && anySceneFilled, rec: fourfoldSeqRecCan(s), edit: editor)
}

// MARK: - §4.2 the bar count and the progress bar (ONE read of the walk's own position; nothing here decides which row plays)

/// The bars left in the pass of a row that began on `start` and is `bars` long, counting the bar the host is in: `bars` at its first bar, 1 in its last. A LOOP or HOLD row counts each pass.
func fourfoldSeqBarsLeft(start: Int, bars: Int, beat: Double, barBeats: Double) -> Int {
    guard bars > 0, barBeats > 0 else { return 0 }
    let k = max(0, fourfoldSeqBar(beat: beat, barBeats: barBeats) - start)
    return bars - k % bars
}
/// SEQ MODE §7.4 — the bar the row is ON in its pass, counted from 1 (a LOOP or HOLD row counts each pass).
func fourfoldSeqBarOn(start: Int, bars: Int, beat: Double, barBeats: Double) -> Int { bars > 0 ? bars - fourfoldSeqBarsLeft(start: start, bars: bars, beat: beat, barBeats: barBeats) + 1 : 0 }
/// How much of the pass has gone, 0…1.
func fourfoldSeqPassProgress(start: Int, bars: Int, beat: Double, barBeats: Double) -> Double {
    guard bars > 0, barBeats > 0 else { return 0 }
    let span = Double(bars) * barBeats, into = max(0, beat - Double(start) * barBeats)
    return max(0, min(1, into.truncatingRemainder(dividingBy: span) / span))
}
/// A take's row counts UP: the bars it has had, the one the host is in included (what `FourfoldSeqTake.shown` writes).
func fourfoldSeqBarsSoFar(start: Int, beat: Double, barBeats: Double) -> Int { FourfoldSeqTake.clamp(fourfoldSeqBar(beat: beat, barBeats: barBeats) - start + 1) }

// MARK: - the words

enum FourfoldSeqPlayText {
    static func of(_ bars: Int) -> String { "/ \(bars) BAR" }
    /// SEQ MODE §7.4: "/ 12", after the bar the row is on.
    static func outOf(_ bars: Int) -> String { "/ \(bars)" }
    static let bar = "BAR", hold = "HOLD", edit = "EDIT", build = "BUILD", rec = "REC", full = "FULL"
    static func when(_ w: FourfoldSeqJumpWhen) -> String { w == .bar ? "BAR" : "END" }
}

// MARK: - §5 VoiceOver

enum FourfoldSeqPlayAX {
    static func now(_ n: FourfoldSeqNowShown?, _ s: FourfoldSeqTabState, left: Int?) -> (label: String, value: String) {
        guard let n else { return ("Playing", s.rec != nil ? "waiting to record" : "nothing") }
        let b = s.boxes[n.row], scene = "scene \(b.scene + 1)"
        if n.recording { return ("Recording row \(n.row + 1)", "\(scene), \(bars(left ?? b.bars)) so far") }
        if n.live { return ("Playing row \(n.row + 1)", "\(scene), bar \(left ?? 1) of \(b.bars)") }        // SEQ MODE §7.4: `left` is here the bar the row is on (it counts up)
        if s.on { return ("Row \(n.row + 1)", "\(scene), \(bars(b.bars)), stopped") }             // review 2026-12-20: SEQ on with the host stopped — the row at the host's position, not "first", and the sequence is not off
        return ("First row \(n.row + 1)", "\(scene), \(bars(b.bars)), sequence off")
    }
    static func next(_ n: FourfoldSeqNextShown?) -> (label: String, value: String) {
        guard let n else { return ("Next row", "none") }
        return ("Next row \(n.row + 1)", n.waiting ? "waiting" : "")
    }
    static func bars(_ b: Int) -> String { "\(b) \(b == 1 ? "bar" : "bars")" }
    static func lane(_ i: Int) -> String { "Lane \(i + 1)" }
    static func laneValue(_ on: Bool) -> String { on ? "sounding" : "muted" }
    static func pad(_ i: Int) -> String { "Jump to row \(i + 1)" }
    static func padValue(_ i: Int, _ s: FourfoldSeqTabState) -> String {
        switch fourfoldSeqPadLook(i, s) {
        case .empty: return "empty"
        case .noScene: return "no scene"
        case .playing: return s.jump == i ? "playing, waiting" : "playing"
        case .filled: return s.jump == i ? "waiting" : ""
        }
    }
    static let run = "Sequence", hold = "Hold this row", skip = "Skip to the next row", when = "Jump on", edit = "Edit the sequence", build = "Build a sequence from the scenes", rec = "Record scene changes"
    static func onOff(_ on: Bool) -> String { on ? "on" : "off" }
    static func whenValue(_ w: FourfoldSeqJumpWhen) -> String { w == .bar ? "next bar" : "end of row" }
    static func recValue(_ r: FourfoldSeqRecState?) -> String { r == nil ? "off" : (r?.full == true ? "full" : "on") }
}
