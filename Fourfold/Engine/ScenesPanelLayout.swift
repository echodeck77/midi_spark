//  ScenesPanelLayout.swift
//  SCENES capture tab (ferry 2026-12-17) §4, §5 — the tab's frames, looks, press state machine and VoiceOver words. Foundation + CoreGraphics only: the view paints these and decides nothing.

import Foundation
import CoreGraphics

// MARK: - what the tab shows (one value, built from the document; the page compares it and redraws only on a change)

struct FourfoldSceneSlotLook: Equatable {
    var filled = false
    /// §4.7: each lane's captured hits ÷ steps, lanes 1–4.
    var share: [Double] = [0, 0, 0, 0]
}
struct FourfoldSceneTabState: Equatable {
    var slots = [FourfoldSceneSlotLook](repeating: FourfoldSceneSlotLook(), count: fourfoldSceneCount)
    var active: Int? = nil
    var edited = false
    var queued: Int? = nil
    var sw: FourfoldSceneSwitch = .bar
    var playheads: FourfoldScenePlayheads = .restart
    var revert = 0
}
extension FourfoldSceneTabState {
    init(document d: PluginState) {
        let bank = d.fourfoldScenesResolved
        slots = (0..<fourfoldSceneCount).map { i in
            guard let s = bank[i] else { return FourfoldSceneSlotLook() }
            return FourfoldSceneSlotLook(filled: true, share: (0..<4).map { $0 < s.lines.count ? min(1, Double(max(0, s.lines[$0].pulses)) / Double(max(1, s.lines[$0].steps))) : 0 })
        }
        active = d.fourfoldActiveSceneResolved; edited = fourfoldSceneEdited(document: d)
        sw = d.fourfoldSceneSwitchResolved; playheads = d.fourfoldScenePlayheadsResolved; revert = d.fourfoldSceneRevertResolved
    }
}

// MARK: - §4.2–§4.5 frames

/// Every frame in the tab BODY's own space (below the strip, inside the panel's 8 pt padding — `euclideousSeqTabBodySize`). The ferry measures from the strip and the panel's edges: 12 at the sides, 10 under the strip, 10 above the bottom.
struct FourfoldScenesLayout: Equatable {
    static let panelPad: CGFloat = 8, stripGap: CGFloat = 4
    static let side: CGFloat = 12, top: CGFloat = 10, settingsH: CGFloat = 30, settingsGap: CGFloat = 8, bottom: CGFloat = 10, gap: CGFloat = 5
    static let ratio: [CGFloat] = [2, 3, 1.7]
    static let slotInset: CGFloat = 6, numberSize: CGFloat = 12, settingText: CGFloat = 11, glyph: CGFloat = 14, glyphGap: CGFloat = 5
    static let thumbPad: CGFloat = 4, barH: CGFloat = 3, barGap: CGFloat = 2
    static var thumbH: CGFloat { thumbPad * 2 + barH * 4 + barGap * 3 }
    /// SF Mono heavy advances 0.6 em and a little; 0.62 is the page's own estimate elsewhere.
    static func textW(_ s: String, _ size: CGFloat) -> CGFloat { CGFloat(s.count) * size * 0.62 }

    var switchRect: CGRect, playheadsRect: CGRect, revertRect: CGRect
    var slots: [CGRect]
    init(body: CGSize) {
        let x0 = Self.side - Self.panelPad, w = max(1, body.width - 2 * x0), y0 = Self.top - Self.stripGap
        let unit = max(0, w - 2 * Self.gap) / Self.ratio.reduce(0, +)
        switchRect = CGRect(x: x0, y: y0, width: unit * Self.ratio[0], height: Self.settingsH)
        playheadsRect = CGRect(x: switchRect.maxX + Self.gap, y: y0, width: unit * Self.ratio[1], height: Self.settingsH)
        revertRect = CGRect(x: playheadsRect.maxX + Self.gap, y: y0, width: unit * Self.ratio[2], height: Self.settingsH)
        let top = switchRect.maxY + Self.settingsGap, foot = body.height - (Self.bottom - Self.panelPad)
        let sw = max(1, (w - 3 * Self.gap) / 4), sh = max(1, (foot - top - 3 * Self.gap) / 4)
        slots = (0..<fourfoldSceneCount).map { CGRect(x: x0 + CGFloat($0 % 4) * (sw + Self.gap), y: top + CGFloat($0 / 4) * (sh + Self.gap), width: sw, height: sh) }
    }
    /// In a slot's own space.
    static func thumb(in slot: CGSize) -> CGRect { CGRect(x: slotInset, y: slot.height - slotInset - thumbH, width: max(1, slot.width - 2 * slotInset), height: thumbH) }
    static func bar(lane: Int, share: Double, in thumb: CGRect) -> (track: CGRect, fill: CGRect) {
        let t = CGRect(x: thumb.minX + thumbPad, y: thumb.minY + thumbPad + CGFloat(lane) * (barH + barGap), width: max(0, thumb.width - 2 * thumbPad), height: barH)
        return (t, CGRect(x: t.minX, y: t.minY, width: t.width * CGFloat(max(0, min(1, share))), height: barH))
    }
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
func fourfoldSceneFallbackTab(previous: EuclideousSeqTab) -> EuclideousSeqTab { previous == .scenes ? .default : previous }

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
