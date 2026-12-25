//  ScenesPanelLayout.swift
//  SCENES capture tab (ferry 2026-12-17) §4, §5 — the tab's frames, looks, press state machine and VoiceOver words. Foundation + CoreGraphics only: the view paints these and decides nothing.

import Foundation
import CoreGraphics

// MARK: - what the tab shows (one value, built from the document; the page compares it and redraws only on a change)

struct FourfoldSceneSlotLook: Equatable {
    var filled = false
    /// SEQ ferry 1 §1: what each lane's quarter of the thumbnail shows, lanes 1–4.
    var lanes = [FourfoldSceneThumbLane](repeating: FourfoldSceneThumbLane(), count: 4)
}

// MARK: - SEQ ferry 1 §1: the thumbnail (one drawing function, two sizes)

/// One of a lane's two parts as the thumbnail shows it: does it play, and on what share of the lane's steps (0…1).
struct FourfoldSceneThumbPart: Equatable { var plays = false, density = 0.0 }
/// §1.3: top = RIFF (a drum lane: its DRUM); bottom = STACK (a drum lane: its second drum — SWAP in code, "kit" in the ferry).
struct FourfoldSceneThumbLane: Equatable {
    var drum = false
    var top = FourfoldSceneThumbPart(), bottom = FourfoldSceneThumbPart()
    init() {}
    init(drum: Bool, top: FourfoldSceneThumbPart, bottom: FourfoldSceneThumbPart) { self.drum = drum; self.top = top; self.bottom = bottom }
    /// §1.5 / §1.6 — the ONE read of a captured lane. The header's PLAY masters are not in a scene and are not read.
    /// RIFF and DRUM: hits ÷ steps (a DRUM that SWAP replaces loses those hits). STACK: the rhythm's hits, every step with GAP, one step a pass with FIRST. SWAP: its own share of the lane's hits
    /// (MISSES: of its rests) — for PASSES and a hand-drawn pattern that fraction is an estimate (§1.6 allows it).
    init(line l: EuclidLine) {
        let steps = Double(max(1, l.steps)), h = min(1, Double(max(0, l.pulses)) / steps)
        drum = l.laneModeResolved == .drum
        if drum {
            let f: Double = { if let c = l.swapCustomResolved { return Double(c.filter { $0 }.count) / Double(max(1, c.count)) }; return Double(l.swapHitsResolved) / Double(l.swapOfResolved) }()
            let on = l.swapOnResolved, second = (l.swapCountResolved == .misses ? 1 - h : h) * f
            let taken = on && l.swapModeResolved == .swap && l.swapCountResolved != .misses ? h * f : 0
            top = FourfoldSceneThumbPart(plays: l.riffOnResolved, density: max(0, h - taken))
            bottom = FourfoldSceneThumbPart(plays: on, density: second)
        } else {
            top = FourfoldSceneThumbPart(plays: l.riffOnResolved, density: h)
            let d = l.notesFirstResolved ? min(h, 1 / steps) : (l.notesGapsResolved ? 1 : h)
            bottom = FourfoldSceneThumbPart(plays: l.notesOnResolved && l.litNotesResolved != 0, density: d)
        }
    }
}
/// §1.2–§1.4, §1.7: the sizes. `large` is the SCENES slot; `small` is for the SEQ tab (ferry 2).
struct FourfoldSceneThumbMetrics: Equatable {
    var rowH: CGFloat, rowGap: CGFloat, colGap: CGFloat, quarterGap: CGFloat, pitch: CGFloat, block: CGFloat, dot: CGFloat, kitDot: CGFloat, radius: CGFloat, riffMin: CGFloat
    static let large = FourfoldSceneThumbMetrics(rowH: 3, rowGap: 1, colGap: 4, quarterGap: 3, pitch: 4.5, block: 3, dot: 3, kitDot: 1.6, radius: 1.5, riffMin: 2)
    static let small = FourfoldSceneThumbMetrics(rowH: 2, rowGap: 1, colGap: 3, quarterGap: 2, pitch: 3, block: 2, dot: 2, kitDot: 1.2, radius: 1, riffMin: 2)
    /// The height of the 2 × 2 itself (no padding).
    var height: CGFloat { 4 * rowH + 2 * rowGap + quarterGap }
}
struct FourfoldSceneThumbMark: Equatable {
    enum Kind: Equatable { case track, bar, block, dot }
    var lane: Int, kind: Kind, rect: CGRect
    var bottomRow = false
}
/// §1 — everything the thumbnail draws, in `box`'s space (`box` = the block inside its padding). The painter fills each rect: `track` in the track colour, the rest in the lane's colour; `dot` as an ellipse, the others with `radius`.
func fourfoldSceneThumbMarks(_ lanes: [FourfoldSceneThumbLane], in box: CGRect, metrics m: FourfoldSceneThumbMetrics = .large) -> [FourfoldSceneThumbMark] {
    let qw = max(0, (box.width - m.colGap) / 2), qh = 2 * m.rowH + m.rowGap
    var out: [FourfoldSceneThumbMark] = []
    for l in 0..<min(4, lanes.count) {
        out += fourfoldSceneThumbLaneMarks(lanes[l], lane: l, x0: box.minX + CGFloat(l % 2) * (qw + m.colGap), y0: box.minY + CGFloat(l / 2) * (qh + m.quarterGap), width: qw, metrics: m)
    }
    return out
}
/// One lane's two rows across `width`, from (x0, y0) — a quarter of the thumbnail, and (SEQ v2 §4.2) a lane quarter of the SEQ tab's now tile at its own width.
func fourfoldSceneThumbLaneMarks(_ lane: FourfoldSceneThumbLane, lane l: Int, x0: CGFloat, y0: CGFloat, width qw: CGFloat, metrics m: FourfoldSceneThumbMetrics = .large) -> [FourfoldSceneThumbMark] {
    var out: [FourfoldSceneThumbMark] = []
    for (row, part) in [lane.top, lane.bottom].enumerated() {
        let y = y0 + CGFloat(row) * (m.rowH + m.rowGap), bottom = row == 1
        out.append(FourfoldSceneThumbMark(lane: l, kind: .track, rect: CGRect(x: x0, y: y, width: qw, height: m.rowH), bottomRow: bottom))
        guard part.plays, part.density > 0, qw > 0 else { continue }
        let want = CGFloat(min(1, part.density)) * qw
        if !bottom && !lane.drum {                                                    // RIFF: a solid bar from the left
            out.append(FourfoldSceneThumbMark(lane: l, kind: .bar, rect: CGRect(x: x0, y: y, width: min(qw, max(m.riffMin, want)), height: m.rowH)))
            continue
        }
        // blocks and dots sit on whole pitches: the top row from the left edge, the bottom row from the right
        let fits = max(1, Int(((qw + (m.pitch - m.block)) / m.pitch + 1e-6).rounded(.down)))
        let n = max(1, min(fits, Int((want / m.pitch).rounded())))
        let size = lane.drum ? (bottom ? m.kitDot : m.dot) : m.block, kind: FourfoldSceneThumbMark.Kind = lane.drum ? .dot : .block
        for i in 0..<n {
            let cell = bottom ? x0 + qw - m.block - CGFloat(i) * m.pitch : x0 + CGFloat(i) * m.pitch          // the 3-wide (small: 2) cell the mark is centred in
            let h = lane.drum ? size : m.rowH
            out.append(FourfoldSceneThumbMark(lane: l, kind: kind, rect: CGRect(x: cell + (m.block - size) / 2, y: y + (m.rowH - h) / 2, width: size, height: h), bottomRow: bottom))
        }
    }
    return out
}
struct FourfoldSceneTabState: Equatable {
    var slots = [FourfoldSceneSlotLook](repeating: FourfoldSceneSlotLook(), count: fourfoldSceneCount)
    var active: Int? = nil
    var edited = false
    var queued: Int? = nil
    var sw: FourfoldSceneSwitch = .bar
    var playheads: FourfoldScenePlayheads = .restart
    var revert = 0
    var seqOn = false                 // SEQ ferry 1 §5.2
}
extension FourfoldSceneTabState {
    init(document d: PluginState) {
        let bank = d.fourfoldScenesResolved
        slots = (0..<fourfoldSceneCount).map { i in
            guard let s = bank[i] else { return FourfoldSceneSlotLook() }
            return FourfoldSceneSlotLook(filled: true, lanes: (0..<4).map { $0 < s.lines.count ? FourfoldSceneThumbLane(line: s.lines[$0]) : FourfoldSceneThumbLane() })
        }
        active = d.fourfoldActiveSceneResolved; edited = fourfoldSceneEdited(document: d); seqOn = d.fourfoldSeqOnResolved
        sw = d.fourfoldSceneSwitchResolved; playheads = d.fourfoldScenePlayheadsResolved; revert = d.fourfoldSceneRevertResolved
    }
}

// MARK: - §4.2–§4.5 frames

/// Every frame in the tab BODY's own space (below the strip, inside the panel's 8 pt padding — `euclideousSeqTabBodySize`). The ferry measures from the strip and the panel's edges: 12 at the sides, 10 under the strip, 10 above the bottom.
struct FourfoldScenesLayout: Equatable {
    static let panelPad: CGFloat = 8, stripGap: CGFloat = 4
    static let side: CGFloat = 12, top: CGFloat = 10, settingsH: CGFloat = 30, settingsGap: CGFloat = 8, bottom: CGFloat = 10, gap: CGFloat = 5
    static let ratio: [CGFloat] = [2, 3, 1.5]                  // SEQ v2 §3.1: REC is the row's fourth item, 44 wide; the other three share the rest 2 : 3 : 1.5 (they were 2 : 3 : 1.7 across the whole row)
    static let recW: CGFloat = 44
    static let slotInset: CGFloat = 6, numberSize: CGFloat = 12, settingText: CGFloat = 11, glyph: CGFloat = 14, glyphGap: CGFloat = 5
    static let thumbPad: CGFloat = 4
    static var thumbH: CGFloat { thumbPad * 2 + FourfoldSceneThumbMetrics.large.height }
    /// SEQ ferry 1 §1.3: the rows' faint track — one step darker than the control fill (#23262D), on the block's #111318.
    static let thumbTrack: UInt32 = 0x1A1D22
    /// SF Mono heavy advances 0.6 em and a little; 0.62 is the page's own estimate elsewhere.
    static func textW(_ s: String, _ size: CGFloat) -> CGFloat { CGFloat(s.count) * size * 0.62 }

    var switchRect: CGRect, playheadsRect: CGRect, revertRect: CGRect, recRect: CGRect
    /// SEQ v2 §3.2: while a row is selected in the editor the settings row is one bar — "ROW 5" at the left, a cross at the right (its target `recW` wide).
    var pickerBar: CGRect { switchRect.union(recRect) }
    var slots: [CGRect]
    /// The three settings without REC (SEQ MODE §1.4: the row is its three items again), 2 : 3 : 1.7 across the whole row as before SEQ v2.
    static let ratioNoRec: [CGFloat] = [2, 3, 1.7]
    init(body: CGSize, rec: Bool = true) {
        let x0 = Self.side - Self.panelPad, w = max(1, body.width - 2 * x0), y0 = Self.top - Self.stripGap
        let ratio = rec ? Self.ratio : Self.ratioNoRec
        let unit = max(0, w - (rec ? 3 * Self.gap + Self.recW : 2 * Self.gap)) / ratio.reduce(0, +)
        switchRect = CGRect(x: x0, y: y0, width: unit * ratio[0], height: Self.settingsH)
        playheadsRect = CGRect(x: switchRect.maxX + Self.gap, y: y0, width: unit * ratio[1], height: Self.settingsH)
        revertRect = CGRect(x: playheadsRect.maxX + Self.gap, y: y0, width: unit * ratio[2], height: Self.settingsH)
        recRect = rec ? CGRect(x: revertRect.maxX + Self.gap, y: y0, width: Self.recW, height: Self.settingsH) : CGRect(x: revertRect.maxX, y: y0, width: 0, height: Self.settingsH)
        let top = switchRect.maxY + Self.settingsGap, foot = body.height - (Self.bottom - Self.panelPad)
        let sw = max(1, (w - 3 * Self.gap) / 4), sh = max(1, (foot - top - 3 * Self.gap) / 4)
        slots = (0..<fourfoldSceneCount).map { CGRect(x: x0 + CGFloat($0 % 4) * (sw + Self.gap), y: top + CGFloat($0 / 4) * (sh + Self.gap), width: sw, height: sh) }
    }
    /// In a slot's own space.
    static func thumb(in slot: CGSize) -> CGRect { CGRect(x: slotInset, y: slot.height - slotInset - thumbH, width: max(1, slot.width - 2 * slotInset), height: thumbH) }
    /// The 2 × 2 inside the block's padding.
    static func thumbBox(_ thumb: CGRect) -> CGRect { thumb.insetBy(dx: min(thumbPad, thumb.width / 2), dy: min(thumbPad, thumb.height / 2)) }
    /// What does not fit (a flag, never a clamp).
    enum Floor: Equatable { case slotUnder44, settingsText, thumbOverNumber }
    var floors: [Floor] {
        var f: [Floor] = []
        if let s = slots.first, s.width < 44 || s.height < 44 { f.append(.slotUnder44) }
        let seg = Self.settingText
        if Self.textW("RESTART", seg) > (playheadsRect.width - 2) / 2 || Self.textW("NOW", seg) > (switchRect.width - 2) / 2 || Self.glyph + Self.glyphGap + Self.textW("8 BAR", seg) > revertRect.width { f.append(.settingsText) }
        if let s = slots.first, Self.thumb(in: s.size).minY < Self.slotInset + Self.numberSize { f.append(.thumbOverNumber) }
        return f
    }
}

/// §4.13's five control values.
func fourfoldSceneRevertText(_ bars: Int) -> String { bars == 0 ? "OFF" : "\(bars) BAR" }
/// §4.12 — the countdown bar's height: along the bottom of the active slot and (Paul 2026-12-21) of the REVERT button, filling toward the next revert line.
let fourfoldSceneCountdownHeight: CGFloat = 3
/// The ONE rule for when a countdown bar shows — the active slot's and REVERT's own, so the two never disagree: a scene is active, the host is running,
/// nothing pauses the scenes (random mode, lock mode), and REVERT is on. Its fraction is `fourfoldSceneRevertProgress`.
func fourfoldSceneCountdownShows(active: Int?, running: Bool, paused: Bool, revert: Int) -> Bool { active != nil && running && !paused && revert > 0 }

// MARK: - §2.1 / §2.2 the press

/// One finger on one slot. Fires the capture at 0.6 s, not on lift; a lift before that is a tap; a move past 10 pt is neither.
struct FourfoldScenePress: Equatable {
    static let hold: Double = 0.6, slop: CGFloat = 10
    enum Phase: Equatable { case idle, down(since: Double), captured, moved }
    private(set) var phase: Phase = .idle
    mutating func touch(at t: Double, movedBy d: CGFloat) -> Bool {          // → true: a new press began
        if phase == .idle { phase = .down(since: t); return true }
        if case .down = phase, d > Self.slop { phase = .moved }
        return false
    }
    mutating func check(at t: Double) -> Bool {                              // → true: capture now
        guard case .down(let s) = phase, t - s >= Self.hold - 1e-6 else { return false }
        phase = .captured; return true
    }
    mutating func lift(at t: Double) -> Bool {                               // → true: it was a tap
        defer { phase = .idle }
        if case .down(let s) = phase { return t - s < Self.hold }
        return false
    }
    mutating func cancel() { phase = .idle }
    var isDown: Bool { if case .down = phase { return true }; return false }
    /// §4.10: how much of the wash is drawn.
    func progress(at t: Double) -> Double { if case .down(let s) = phase { return max(0, min(1, (t - s) / Self.hold)) }; return 0 }
}

// MARK: - §3.4 which fingers hold a revert off

/// `touches` = fingers that went down on the page below the header. `performance` = how many of them are holding something that writes no scene field: a ribbon, a solo, an audition, a held drum selector.
func fourfoldSceneHeld(touches: Int, performance: Int) -> Bool { touches > max(0, performance) }

// MARK: - §4.2 the tab list, and the tab Compact falls back to

/// The tab a layout without SCENES shows when SCENES was selected.
func fourfoldSceneFallbackTab(previous: EuclideousSeqTab) -> EuclideousSeqTab { previous.isSceneTab ? .default : previous }
extension EuclideousSeqTab {
    /// SCENES and SEQ (ferry 2 §1.1): the tabs Compact never shows.
    var isSceneTab: Bool { self == .scenes || self == .seq }
}
/// OUT GRID §6.5 — the ONE answer to which tab the lower-right panel shows. `remembered` is the page's choice, `before` the tab chosen before SCENES, which a layout without SCENES (Compact) goes back to; RATCH and CC need the
/// `wide` panel. A tab no build offers any more (MUTE, SEQ, and the older MIX and FX) opens OUT.
/// DRUM RATCH ON THE LANES §5.3: a remembered RATCH that isn't shown (`ratch` false) opens the strip's first tab, OUT.
/// FOURFOLD MINI §2.2: RATCH, CC and SCENES also need the product's feature.
func euclideousShownSeqTab(_ remembered: EuclideousSeqTab, before: EuclideousSeqTab, scenes: Bool, wide: Bool = true, seqEnabled: Bool = fourfoldSeqEnabled, ratch: Bool = true, features: FourfoldFeatures = .current) -> EuclideousSeqTab {
    let t = fourfoldSeqFallbackTab(scenes && features.scenes ? remembered : fourfoldSceneFallbackTab(previous: remembered.isSceneTab ? before : remembered), seqEnabled: seqEnabled)
    switch t {
    case .mix, .lanes, .fx: return .out
    case .ratch: return wide && ratch && features.ratch ? t : .out
    case .cc: return wide && features.cc ? t : .out
    case .riffs, .scenes, .seq, .out: return t
    }
}

// MARK: - §5 VoiceOver

enum FourfoldScenesAX {
    static func slot(_ i: Int) -> String { "Scene \(i + 1)" }
    static func value(_ i: Int, _ s: FourfoldSceneTabState) -> String {
        var v = s.active == i ? "playing" : (s.slots[i].filled ? "stored" : "empty")
        if s.active == i, s.edited { v += ", edited" }
        if s.queued == i { v += ", queued" }
        return v
    }
    static func sw(_ v: FourfoldSceneSwitch) -> String { v == .now ? "Now" : "Bar" }
    static func playheads(_ v: FourfoldScenePlayheads) -> String { v == .restart ? "Restart" : "Carry" }
    static func revert(_ bars: Int) -> String { bars == 0 ? "off" : (bars == 1 ? "every bar" : "every \(bars) bars") }
}
