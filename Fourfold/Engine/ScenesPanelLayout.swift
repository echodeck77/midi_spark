//  ScenesPanelLayout.swift
//  SCENES capture tab (ferry 2026-12-17) §4, §5 — the tab's frames, looks, press state machine and VoiceOver words. Foundation + CoreGraphics only: the view paints these and decides nothing.

import Foundation
import CoreGraphics

// MARK: - what the tab shows (one value, built from the document; the page compares it and redraws only on a change)

struct FourfoldSceneSlotLook: Equatable {
    var filled = false
    /// SCENE PICTURES (Paul 2026-12-26): the scene's four lanes as its picture draws them, lanes 1–4. It replaces SEQ ferry 1's densities on the slots.
    var picture = [FourfoldSceneLaneLook](repeating: FourfoldSceneLaneLook(), count: 4)
    /// SEQ ferry 1 §1: what each lane's quarter of the 2 × 2 shows. Read only by SEQ MODE's own scene grid, which no build mounts (`fourfoldSeqEnabled`).
    var lanes = [FourfoldSceneThumbLane](repeating: FourfoldSceneThumbLane(), count: 4)
}

// MARK: - SCENE PICTURES (Paul 2026-12-26): a slot shows its scene's four lanes as the page's strips show them, in the lane cards' 2 × 2

/// One lane of a scene's picture: the boxes of its strip that hold a hit (`euclideousLaneStripBoxes`) and its two parts' PLAY state, RIFF then STACK (a drum lane: DRUM then KIT), as the header's masters read it
/// (`euclideousLanePartPips`): filled = the part will play.
struct FourfoldSceneLaneLook: Equatable {
    var boxes: [Bool] = []
    var first = EuclideousMasterPip.empty, second = EuclideousMasterPip.empty
    var drum = false
    /// Neither part will play: the lane's hits draw dimmed (`EuclideousLaneDimStyle.opacity`), as the strip dims a lane with both parts off.
    var silent: Bool { !first.lit && !second.lit }
    init() {}
    init(boxes: [Bool], first: EuclideousMasterPip, second: EuclideousMasterPip, drum: Bool = false) { self.boxes = boxes; self.first = first; self.second = second; self.drum = drum }
    /// The ONE read of a lane among its four (a lane's pattern can be another's: EUCLID FROM, a borrowed RHYTHM).
    init(lane: Int, lines: [EuclidLine], silenced: UInt8 = 0) {
        guard lane >= 0, lane < lines.count else { return }
        let pips = euclideousLanePartPips(lines, lane: lane, silenced: (silenced & (UInt8(1) << UInt8(2 * lane)) != 0, silenced & (UInt8(2) << UInt8(2 * lane)) != 0))
        boxes = euclideousLaneStripBoxes(lane: lane, lines: lines); first = pips[0]; second = pips[1]; drum = lines[lane].laneModeResolved == .drum
    }
    /// A stored scene's four lanes. `enabled` is the retired lane switch and stays the live lane's when a scene lands (`fourfoldSceneLineFieldsKeptLive`), so the live one is read. The header's PLAY masters are not in a scene and
    /// are not read.
    /// `silenced` (OUT GRID amendment 1, revised 2026-12-30, §3.14): the parts the scene's own Ms and Ss leave silent on every output (`fourfoldSceneSilencedParts`); each draws as a part that is off.
    static func four(scene: [EuclidLine], live: [EuclidLine], silenced: UInt8 = 0) -> [FourfoldSceneLaneLook] {
        var lines = scene
        for i in lines.indices where i < live.count { lines[i].enabled = live[i].enabled }
        return (0..<4).map { FourfoldSceneLaneLook(lane: $0, lines: lines, silenced: silenced) }
    }
}
/// Each slot's four lanes, kept for as long as its scene's lanes (and the live lanes' retired switches) stay as they are: a scene's picture is worked out when the scene changes, not at every edit of the page. One per audio
/// unit, read on the main thread like every `ui…` call.
struct FourfoldScenePictureMemo {
    private var kept = [(scene: [EuclidLine], enabled: [Bool?], silenced: UInt8, four: [FourfoldSceneLaneLook])?](repeating: nil, count: fourfoldSceneCount)
    mutating func four(slot i: Int, scene: [EuclidLine], live: [EuclidLine], silenced: UInt8 = 0) -> [FourfoldSceneLaneLook] {
        let enabled = live.map(\.enabled)
        if kept.indices.contains(i), let k = kept[i], k.enabled == enabled, k.silenced == silenced, k.scene == scene { return k.four }
        let four = FourfoldSceneLaneLook.four(scene: scene, live: live, silenced: silenced)
        if kept.indices.contains(i) { kept[i] = (scene, enabled, silenced, four) }
        return four
    }
}
extension EuclideousMasterPip {
    /// Filled at all: the part will play.
    var lit: Bool { if case .filled = self { return true }; return false }
}
/// The picture's sizes, from the space it is given (`box` = the block inside its padding): a 2 × 2 of lane quarters, each a strip in small — a rail, the steps, a rail.
struct FourfoldScenePictureMetrics: Equatable {
    /// Between the two columns of quarters; the tallest and the shortest a quarter is drawn (the shortest leaves steps 3 tall).
    static let colGap: CGFloat = 4, maxQuarterH: CGFloat = 22, minQuarterH: CGFloat = 8
    /// One lane's quarter, and the gap between the two rows of quarters.
    var quarter: CGSize, rowGap: CGFloat
    /// A rail's thickness, and the gap between a rail and the steps.
    var rail: CGFloat, railGap: CGFloat
    /// Where the first quarters start below the box's top (quarters at their tallest leave room: they are centred).
    var inset: CGFloat
    var stepH: CGFloat { quarter.height - 2 * (rail + railGap) }
    init(box: CGSize) {
        rowGap = Self.rowGap(boxHeight: box.height)
        let h = max(1, min(Self.maxQuarterH, (box.height - rowGap) / 2))
        quarter = CGSize(width: max(0, (box.width - Self.colGap) / 2), height: h)
        rail = max(1.5, min(2, h * 0.13)); railGap = max(1, min(1.5, h * 0.09))
        inset = max(0, (box.height - 2 * h - rowGap) / 2)
    }
    /// 3 between the two rows of quarters in a small picture, growing to 4.
    static func rowGap(boxHeight h: CGFloat) -> CGFloat { max(3, min(4, h * 0.12)) }
    /// The block's height (padding included) that gives quarters `quarterH` tall.
    static func blockHeight(quarterH h: CGFloat, pad: CGFloat) -> CGFloat { 2 * pad + 2 * h + (h <= minQuarterH ? 3 : 4) }
    /// `n` steps across `width`, the first from its left edge and the last to its right: from one step's left edge to the next (`pitch`), the gap between two, and a step's width.
    static func steps(width: CGFloat, count n: Int) -> (pitch: CGFloat, gap: CGFloat, step: CGFloat) {
        let n = CGFloat(max(1, n)), gap = max(0.5, min(1.5, width / n * 0.22)), pitch = (width + gap) / n
        return (pitch, gap, pitch - gap)
    }
    /// A step's corner radius, by its width.
    static func radius(_ w: CGFloat) -> CGFloat { max(0, min(1.5, w / 3)) }
}
struct FourfoldScenePictureMark: Equatable {
    /// `rest` and `hit` are a step's box; `rail` is the line that says a part will play.
    enum Kind: Equatable { case rest, hit, rail }
    var lane: Int, kind: Kind, rect: CGRect
    /// A hit of a lane neither of whose parts will play.
    var dim = false
    /// A rail: the lower one (STACK; a drum lane: KIT).
    var second = false
}
/// Everything a scene's picture draws, in `box`'s space: a 2 × 2 of lane quarters in the lane cards' places (lane 1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right). A quarter is the lane's strip in small: its steps
/// across the quarter's whole width, sharing it equally whatever their number, with a rail along the top when its RIFF will play (a drum lane: its DRUM) and one along the bottom when its STACK will (its KIT) — where the
/// strip itself has the running part's rail. A part that will not play has no rail. The painter fills `rest` in the strip's rest colour and the others in the lane's colour (a dim hit at `EuclideousLaneDimStyle.opacity`).
func fourfoldScenePictureMarks(_ lanes: [FourfoldSceneLaneLook], in box: CGRect) -> [FourfoldScenePictureMark] {
    let m = FourfoldScenePictureMetrics(box: box.size), q = m.quarter
    var out: [FourfoldScenePictureMark] = []
    guard q.width > 0, m.stepH > 0 else { return out }
    for l in 0..<min(4, lanes.count) {
        let lane = lanes[l], x = box.minX + CGFloat(l % 2) * (q.width + FourfoldScenePictureMetrics.colGap), y = box.minY + m.inset + CGFloat(l / 2) * (q.height + m.rowGap)
        if lane.first.lit { out.append(FourfoldScenePictureMark(lane: l, kind: .rail, rect: CGRect(x: x, y: y, width: q.width, height: m.rail))) }
        if lane.second.lit { out.append(FourfoldScenePictureMark(lane: l, kind: .rail, rect: CGRect(x: x, y: y + q.height - m.rail, width: q.width, height: m.rail), second: true)) }
        let n = lane.boxes.count, s = FourfoldScenePictureMetrics.steps(width: q.width, count: n)
        for i in 0..<n {
            out.append(FourfoldScenePictureMark(lane: l, kind: lane.boxes[i] ? .hit : .rest, rect: CGRect(x: x + CGFloat(i) * s.pitch, y: y + m.rail + m.railGap, width: s.step, height: m.stepH), dim: lane.boxes[i] && lane.silent))
        }
    }
    return out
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
    /// `silenced` (OUT GRID amendment 1 §3.14): the top and the bottom part as the scene's own Ms and Ss leave them; a silenced one draws only its track, as one that is off.
    init(line l: EuclidLine, silenced: (top: Bool, bottom: Bool)) { self.init(line: l); if silenced.top { top.plays = false }; if silenced.bottom { bottom.plays = false } }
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
    init(document d: PluginState) { var none = FourfoldScenePictureMemo(); self.init(document: d, memo: &none) }
    /// `memo`: the audio unit's own, so that the pictures are not worked out again while their scenes stand.
    init(document d: PluginState, memo: inout FourfoldScenePictureMemo) {
        let bank = d.fourfoldScenesResolved
        let live = d.euclideousLinesResolved
        slots = (0..<fourfoldSceneCount).map { i in
            guard let s = bank[i] else { return FourfoldSceneSlotLook() }
            let silenced = fourfoldSceneSilencedParts(s, before: d.euclideousSolosBefore)            // OUT GRID amendment 1 §3.14
            return FourfoldSceneSlotLook(filled: true, picture: memo.four(slot: i, scene: s.lines, live: live, silenced: silenced),
                                         lanes: (0..<4).map { $0 < s.lines.count ? FourfoldSceneThumbLane(line: s.lines[$0], silenced: (silenced & (UInt8(1) << UInt8(2 * $0)) != 0, silenced & (UInt8(2) << UInt8(2 * $0)) != 0)) : FourfoldSceneThumbLane() })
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
    /// SCENE PICTURES (Paul 2026-12-26): the block's padding; its rest cell, the lane strip's own (`LaneStripBandMetrics.stepFill`); and the heights it may have (25, the block's height before the change, to 54).
    static let picturePad: CGFloat = 3
    static let pictureRest: UInt32 = 0x27292E
    static var pictureMinH: CGFloat { FourfoldScenePictureMetrics.blockHeight(quarterH: FourfoldScenePictureMetrics.minQuarterH, pad: picturePad) }
    static var pictureMaxH: CGFloat { FourfoldScenePictureMetrics.blockHeight(quarterH: FourfoldScenePictureMetrics.maxQuarterH, pad: picturePad) }
    /// The picture's block in a slot's own space: along the bottom, inset 6 (capture ferry 4.7: its place, fill and radius are kept), and as tall as the slot leaves under its number. A slot that leaves less than the smallest
    /// picture needs still gets that one, over its number (`Floor.thumbOverNumber`).
    static func picture(in slot: CGSize) -> CGRect {
        let h = max(pictureMinH, min(pictureMaxH, slot.height - 2 * slotInset - numberSize))
        return CGRect(x: slotInset, y: slot.height - slotInset - h, width: max(1, slot.width - 2 * slotInset), height: h)
    }
    /// The 2 × 2 inside the block's padding.
    static func pictureBox(_ block: CGRect) -> CGRect { block.insetBy(dx: min(picturePad, block.width / 2), dy: min(picturePad, block.height / 2)) }
    /// The 2 × 2 inside the block's padding (the SEQ views' drawing).
    static func thumbBox(_ thumb: CGRect) -> CGRect { thumb.insetBy(dx: min(thumbPad, thumb.width / 2), dy: min(thumbPad, thumb.height / 2)) }
    /// What does not fit (a flag, never a clamp).
    enum Floor: Equatable { case slotUnder44, settingsText, thumbOverNumber }
    var floors: [Floor] {
        var f: [Floor] = []
        if let s = slots.first, s.width < 44 || s.height < 44 { f.append(.slotUnder44) }
        let seg = Self.settingText
        if Self.textW("RESTART", seg) > (playheadsRect.width - 2) / 2 || Self.textW("NOW", seg) > (switchRect.width - 2) / 2 || Self.glyph + Self.glyphGap + Self.textW("8 BAR", seg) > revertRect.width { f.append(.settingsText) }
        if let s = slots.first, Self.picture(in: s.size).minY < Self.slotInset + Self.numberSize - 1e-9 { f.append(.thumbOverNumber) }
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
