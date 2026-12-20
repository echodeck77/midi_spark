//  SeqPanelLayout.swift
//  SEQ ferry 2 (2026-12-18, Docs/ferry-seq-tab.md) §1, §2, §4 — the SEQ tab's frames, looks, taps and VoiceOver words. Foundation + CoreGraphics only: the view paints these and decides nothing.
//  DEV BUILDS ONLY (`fourfoldScenesEnabled`).

import Foundation
import CoreGraphics

// MARK: - what the tab shows (one value, built from the document and the audio unit's walk; the page compares it and redraws only on a change)

/// One box as drawn. `slotFilled` false = its scene slot holds nothing (§1.4: no slot lit, no thumbnail).
struct FourfoldSeqBoxLook: Equatable {
    var filled = false
    var scene = 0, bars = 4
    var next: Int? = nil
    var slotFilled = false
    var lanes = [FourfoldSceneThumbLane](repeating: FourfoldSceneThumbLane(), count: 4)
    /// SEQ MODE §5: the row's overrides, its eight parts as the inspector shows them, and its own scene's muted outputs. `lanes` is the row as it will play (§3.4).
    var play = FourfoldSeqPlay()
    /// SEQ MODE §6: the lane the row takes from another scene, as it stands now (nil: none, or its source slot is empty).
    var from: FourfoldSeqFrom? = nil
    var parts = [FourfoldSeqPartLook](repeating: FourfoldSeqPartLook(), count: FourfoldSeqPlay.parts)
    var muted = [false, false, false, false]
}
struct FourfoldSeqTabState: Equatable {
    var boxes = [FourfoldSeqBoxLook](repeating: FourfoldSeqBoxLook(), count: fourfoldSeqBoxCount)
    var on = false
    /// The box the walk is playing (SEQ on, transport running): §1.5.
    var playing: FourfoldSeqWalk.Position? = nil
    /// §2.2: the box a jump is waiting for.
    var jump: Int? = nil
    /// §3: the picker is open; the slot it is previewing.
    var picker = false
    var preview: Int? = nil
    /// A preview is showing, or its copy is still on its way back: undo and redo wait (Paul 2026-12-18).
    var previewBusy = false
    /// The preview has landed (it is not waiting for its bar line): the previewed tile pulses. (A FROM's preview keeps the row's own scene active, so "active" cannot say this.)
    var previewLanded = false
    /// SEQ on and the transport playing: a second tap on the selected box is a jump (§2.2).
    var canJump = false
    /// SEQ v2 §1.3, §1.4: the HOLD latch, and when a pad's jump lands.
    var hold = false
    var jumpWhen = FourfoldSeqJumpWhen.bar
    /// SEQ v2 §1.8: REC is armed (nil: it is not). While a take runs, `boxes` and `playing` are the take's.
    var rec: FourfoldSeqRecState? = nil
    /// SEQ v2 §4 — for the playing tab. `hostPlaying`: pads and skip act. `first`: the first playable row of the saved sequence (nil: none — the tab offers BUILD and REC).
    /// `standing`: with nothing playing, the row the now tile shows (SEQ on and the host stopped: the row at the host's position; SEQ off: `first`). `nextRow`: the row the walk plays next
    /// (nil: a LOOP row, or nothing).
    var hostPlaying = false
    var first: Int? = nil, standing: Int? = nil, nextRow: Int? = nil
}
extension FourfoldSeqTabState {
    init(document d: PluginState) {
        boxes = Self.looks(d.fourfoldSeqBoxesResolved, document: d)
        on = d.fourfoldSeqOnResolved
    }
    /// The sixteen rows as drawn, for the document's own rows or for a take's.
    static func looks(_ b: FourfoldSeqBoxes, document d: PluginState) -> [FourfoldSeqBoxLook] {
        let bank = d.fourfoldScenesResolved
        return (0..<fourfoldSeqBoxCount).map { i in
            guard let x = b[i] else { return FourfoldSeqBoxLook() }
            let s = bank[x.scene], row = fourfoldSeqRowFields(x, bank: bank)               // SEQ MODE §3.4: the thumbnail shows the row as it will play — a part the row switches off draws empty, a lane taken FROM another scene draws that scene's lane
            var look = FourfoldSeqBoxLook(filled: true, scene: x.scene, bars: x.bars, next: x.next, slotFilled: s != nil,
                                          lanes: (0..<4).map { l in row.flatMap { l < $0.lines.count ? FourfoldSceneThumbLane(line: $0.lines[l]) : nil } ?? FourfoldSceneThumbLane() })
            look.play = x.play; look.from = fourfoldSeqFromNow(x, bank: bank)
            if let p = FourfoldSeqTabState.parts(x, bank: bank) { look.parts = p.parts; look.muted = p.muted }
            return look
        }
    }
}

/// What the tab asks the page to do. The page decides nothing about the boxes: each is one pure edit (`FourfoldSeq.swift`) or one call into the audio unit.
enum FourfoldSeqAction: Equatable {
    case run(Bool)
    case bars(box: Int), next(box: Int, tapped: Int), clear(box: Int)
    case jump(box: Int)
    case pickerOpen, pickerLeave, pickerTap(slot: Int, box: Int)
    // SEQ v2 §4: the playing tab, and REC (also on the SCENES tab)
    case hold(Bool), skip, jumpWhen(FourfoldSeqJumpWhen), build, rec, edit
    // SEQ v2 §2: the editor. These act on the page-level selection (`FourfoldSeqEditorState`); `barsStep`'s `held` is a repeat of the same hold (one undo step for the run)
    case editorClose, rowTap(Int), ribbonTap(Int), deselect, nextMode, playFrom, barsStep(Int, held: Bool), barsHalve, barsDouble, insertRow, removeRow, clearRow
    // SEQ MODE: EDIT opens and closes the editor (§1.1); a tap on a scene in the grid that stands in the riff panel's place (§4.4); a part's PLAY and one of its output tokens in the inspector (§5.6)
    case editToggle, gridTap(Int), partPlay(Int), partOut(part: Int, output: Int)
    /// SEQ MODE §6.2: a tap on a lane's FROM button starts (or ends) choosing that lane's source
    case fromTap(Int)
}

// MARK: - §1.2, §1.7 frames

/// Every frame in the tab BODY's own space, as `FourfoldScenesLayout` (§1.2 "layout as SCENES"): the boxes ARE its slots, the top row is its settings row.
struct FourfoldSeqLayout: Equatable {
    static let gap: CGFloat = 5, runW: CGFloat = 42, clearW: CGFloat = 30
    static let inset: CGFloat = 6, small: CGFloat = 9, barsSize: CGFloat = 15, buttonText: CGFloat = 11
    static let mapSquare: CGFloat = 3.5, mapGap: CGFloat = 1.5, mapPad: CGFloat = 3.5, afterMap: CGFloat = 4, thumbW: CGFloat = 24
    static var mapSide: CGFloat { 4 * mapSquare + 3 * mapGap + 2 * mapPad }
    static let staticMark: UInt32 = 0x3A3E47, ground: UInt32 = 0x111318

    var run: CGRect, scene: CGRect, bars: CGRect, next: CGRect, clear: CGRect
    var boxes: [CGRect]
    init(body: CGSize) {
        let s = FourfoldScenesLayout(body: body)
        boxes = s.slots
        let x0 = s.switchRect.minX, y = s.switchRect.minY, h = s.switchRect.height, w = s.recRect.maxX - x0      // the whole settings row (SEQ v2 put REC at its end)
        let each = max(1, (w - Self.runW - Self.clearW - 4 * Self.gap) / 3)
        run = CGRect(x: x0, y: y, width: Self.runW, height: h)
        scene = CGRect(x: run.maxX + Self.gap, y: y, width: each, height: h)
        bars = CGRect(x: scene.maxX + Self.gap, y: y, width: each, height: h)
        next = CGRect(x: bars.maxX + Self.gap, y: y, width: each, height: h)
        clear = CGRect(x: next.maxX + Self.gap, y: y, width: Self.clearW, height: h)
    }
    // ── inside a box (its own space) ──
    /// §1.3: the block holding the 4 × 4 map of scene slots, bottom left.
    static func map(in box: CGSize) -> CGRect { CGRect(x: inset, y: box.height - inset - mapSide, width: mapSide, height: mapSide) }
    /// The sixteen squares of the map, slot 1 top left.
    static func mapSquares(_ map: CGRect) -> [CGRect] {
        (0..<fourfoldSceneCount).map { CGRect(x: map.minX + mapPad + CGFloat($0 % 4) * (mapSquare + mapGap), y: map.minY + mapPad + CGFloat($0 / 4) * (mapSquare + mapGap), width: mapSquare, height: mapSquare) }
    }
    /// §1.3: the small thumbnail (ferry 1 §1.7), 24 wide, centred on the map's height.
    static func thumb(in box: CGSize) -> CGRect {
        let m = map(in: box), h = FourfoldSceneThumbMetrics.small.height
        return CGRect(x: m.maxX + afterMap, y: m.midY - h / 2, width: thumbW, height: h)
    }
    /// §1.3: the bars number's right edge and the "BAR" word under it, bottom right. The number's text box is `barsSize` × 1.2 tall, the word's `small` × 1.2.
    static func barsWord(in box: CGSize) -> CGRect { let h = (small * 1.2).rounded(); return CGRect(x: box.width - inset - FourfoldScenesLayout.textW("BAR", small), y: box.height - inset - h, width: FourfoldScenesLayout.textW("BAR", small), height: h) }
    static func barsNumber(_ bars: Int, in box: CGSize) -> CGRect {
        let w = FourfoldScenesLayout.textW("\(bars)", barsSize), h = (barsSize * 1.2).rounded(), word = barsWord(in: box)
        return CGRect(x: box.width - inset - w, y: word.minY - h + 2, width: w, height: h)
    }
    /// What does not fit (a flag, never a clamp).
    enum Floor: Equatable { case boxUnder44, barsOverThumb, barsOverNumber, buttonText }
    var floors: [Floor] {
        var f: [Floor] = []
        guard let b = boxes.first?.size else { return f }
        if b.width < 44 || b.height < 44 { f.append(.boxUnder44) }
        if Self.barsNumber(16, in: b).minX < Self.thumb(in: b).maxX + 1 || Self.barsWord(in: b).minX < Self.thumb(in: b).maxX + 1 { f.append(.barsOverThumb) }   // 1 pt clear at least: at the 380.7 pt landscape panel "16" starts 1.3 pt after the thumbnail (reported to Paul)
        if min(Self.barsNumber(16, in: b).minY, Self.map(in: b).minY) < Self.inset + (Self.small * 1.2).rounded() { f.append(.barsOverNumber) }
        if FourfoldScenesLayout.textW("16 BAR", Self.buttonText) > scene.width - 8 { f.append(.buttonText) }
        return f
    }
}

// MARK: - §1.3, §1.7 the words

enum FourfoldSeqText {
    /// §1.3, top right of a box: nil = the chevron (the following box); "HOLD"; or the target's number after an arrow.
    enum Next: Equatable { case following, hold, jump(Int) }
    static func next(box i: Int, _ next: Int?) -> Next { guard let n = next else { return .following }; return n == i ? .hold : .jump(n + 1) }
    static func bars(_ b: Int) -> String { "\(b) BAR" }
}

// MARK: - §1.5 the playing box's bar

/// How much of the playing box has gone, 0…1, from the host position (nil: a HOLD box, or not in it). ONE function: the bar never re-derives which box plays — it is given the walk's own answer.
func fourfoldSeqProgress(_ p: FourfoldSeqWalk.Position, beat: Double, barBeats: Double) -> Double? {
    guard let end = p.endBar, end > p.startBar, barBeats > 0 else { return nil }
    let a = Double(p.startBar) * barBeats, b = Double(end) * barBeats
    return max(0, min(1, (beat - a) / (b - a)))
}

// MARK: - §2.1, §2.2, §2.4 a tap on a box

/// The tab's own state: the selected box and whether NEXT is choosing its target. (The picker's open state is the audio unit's — `FourfoldSeqTabState.picker`.)
struct FourfoldSeqSelection: Equatable {
    var box: Int? = nil
    var choosingNext = false
    /// A tap on box `i` → what the page is asked to do (nil = nothing beyond the selection changing).
    mutating func tap(_ i: Int, state s: FourfoldSeqTabState) -> FourfoldSeqAction? {
        guard (0..<fourfoldSeqBoxCount).contains(i) else { return nil }
        if choosingNext, let b = box { choosingNext = false; return s.boxes[b].filled ? .next(box: b, tapped: i) : nil }   // §2.4
        if box == i { return s.canJump && s.boxes[i].filled && s.boxes[i].slotFilled ? .jump(box: i) : nil }                  // §2.2 (an empty or unplayable box: the walk cannot start there)
        box = i; return nil                                                                                                // §2.1
    }
    /// §1.7: scene works on any selected box (it creates an empty one, §3.3); bars and next need a filled one; clear too.
    func enabled(_ s: FourfoldSeqTabState) -> (scene: Bool, edit: Bool) { guard let b = box else { return (false, false) }; return (true, s.boxes[b].filled) }
}

// MARK: - §4 VoiceOver

enum FourfoldSeqAX {
    static func box(_ i: Int) -> String { "Step \(i + 1)" }
    static func value(_ i: Int, _ s: FourfoldSeqTabState, selected: Int?) -> String {
        let b = s.boxes[i]
        var v = "empty"
        if b.filled {
            let then: String = { switch FourfoldSeqText.next(box: i, b.next) { case .hold: return "then hold"; case .jump(let n): return "then step \(n)"; case .following: return "then step \(i == fourfoldSeqBoxCount - 1 ? 1 : i + 2)" } }()
            v = "scene \(b.scene + 1), \(b.bars) \(b.bars == 1 ? "bar" : "bars"), \(then)"
        }
        if s.playing?.box == i { v += ", playing" }
        if selected == i { v += ", selected" }
        if s.jump == i { v += ", jump waiting" }
        return v
    }
    static func scene(_ s: FourfoldSeqTabState, selected: Int?) -> String { selected.flatMap { s.boxes[$0].filled ? "scene \(s.boxes[$0].scene + 1)" : nil } ?? "none" }
    static func bars(_ s: FourfoldSeqTabState, selected: Int?) -> String { selected.flatMap { s.boxes[$0].filled ? "\(s.boxes[$0].bars) \(s.boxes[$0].bars == 1 ? "bar" : "bars")" : nil } ?? "none" }
    static func next(_ s: FourfoldSeqTabState, selected: Int?) -> String {
        guard let i = selected, s.boxes[i].filled else { return "none" }
        switch FourfoldSeqText.next(box: i, s.boxes[i].next) { case .hold: return "hold"; case .jump(let n): return "step \(n)"; case .following: return "the following step" }
    }
}
