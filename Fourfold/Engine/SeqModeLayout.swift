//  SeqModeLayout.swift
//  SEQ MODE (Docs/ferry-seq-mode.md, amendment 1) §2–§4, §8 — the editor as a scrolling row list beside a row inspector, and the SCENES grid that stands in the riff panel's place while it is open:
//  every frame, word, look and decision. Foundation + CoreGraphics only: the views paint these and decide nothing. DEV BUILDS ONLY (`fourfoldScenesEnabled`).
//  Every frame is a function of the size it is given (source wins on every frame: amendment 1 B1).

import Foundation
import CoreGraphics

// MARK: - §2 one form for each kind of number

enum FourfoldSeqModeText {
    /// §2.1: a row is two digits, 01 to 16.
    static func digits(_ row: Int) -> String { row + 1 < 10 ? "0\(row + 1)" : "\(row + 1)" }
    static let noRow = "--", title = "SEQ", row = "ROW", bar = "BAR", length = "LENGTH", next = "NEXT", from = "FROM", play = "PLAY", scenes = "SCENES", rec = "REC", loop = "LOOP"
    /// §6.2: the slot a lane's FROM button shows — its source, or the row's own scene when it has none.
    static func fromSlot(_ look: FourfoldSeqBoxLook, lane: Int) -> Int { look.from.flatMap { $0.lane == lane ? $0.slot : nil } ?? look.scene }
    static let half = "÷2", double = "×2"
    static func arrow(_ row: Int) -> String { "→ \(digits(row))" }
    /// §3.7: a part is named as its lane card's play button names it today.
    static func part(drum: Bool, second: Bool) -> String { drum ? (second ? "KIT" : "DRUM") : (second ? "STACK" : "RIFF") }
}

/// §3.4 / §3.6 — where a row goes, as the editor shows it. `row` is the row the walk really plays (an empty row, or one whose scene slot is empty, is skipped: the reply's 3.5).
enum FourfoldSeqModeNext: Equatable {
    case following(Int?), jump(Int), loop
    /// The list shows nothing for the following row; the NEXT pill names it.
    var listText: String { switch self { case .following: return ""; case .jump(let r): return FourfoldSeqModeText.arrow(r); case .loop: return FourfoldSeqModeText.loop } }
    var pillText: String { switch self { case .following(let r): return r.map(FourfoldSeqModeText.arrow) ?? FourfoldSeqModeText.noRow; case .jump(let r): return FourfoldSeqModeText.arrow(r); case .loop: return FourfoldSeqModeText.loop } }
}
func fourfoldSeqModeNext(_ i: Int, _ s: FourfoldSeqTabState) -> FourfoldSeqModeNext {
    func plays(from k: Int) -> Int? { (0..<fourfoldSeqBoxCount).map { (k + $0) % fourfoldSeqBoxCount }.first { s.boxes[$0].filled && s.boxes[$0].slotFilled } }
    guard let n = s.boxes[i].next else { return .following(plays(from: i + 1)) }
    if n == i { return .loop }
    return .jump(plays(from: n) ?? n)
}

// MARK: - §5 what the inspector shows of a row (built with the row's look, from the row as it will play)

/// One part of a lane in the inspector. `plays`, `mask`: the ROW's value (its override, or the scene's own). `can` false: a STACK with no note lit or a KIT with no second drum — nothing to turn on (A2).
struct FourfoldSeqPartLook: Equatable {
    var drum = false, plays = false, can = true
    var mask: UInt8 = 0, sceneMask: UInt8 = 0
    var density = 0.0
    /// §3.9: the dot under a token marks an output the scene routes this part to, only while the row's mask differs from the scene's.
    func sceneDot(_ output: Int) -> Bool { mask != sceneMask && euclideousJackIsPlugged(mask: sceneMask, output: output) }
}
extension FourfoldSeqTabState {
    /// The eight parts of a row as it will play, and the output mutes of its own scene (the reply's 3.2).
    /// "The scene" is the row's scene with its FROM lane laid over (§6.5: a token's dot then marks the source scene's outputs, and the lane's parts are named as the borrowed lane's are).
    static func parts(_ box: FourfoldSeqBox, bank: FourfoldSceneBank) -> (parts: [FourfoldSeqPartLook], muted: [Bool])? {
        guard let scene = fourfoldSeqRowScene(box, bank: bank), let row = fourfoldSeqRowFields(box, bank: bank) else { return nil }
        let parts: [FourfoldSeqPartLook] = (0..<FourfoldSeqPlay.parts).map { part in
            let lane = part / 2, second = part % 2 == 1
            guard lane < scene.lines.count else { return FourfoldSeqPartLook() }
            let own = scene.lines[lane], thumb = FourfoldSceneThumbLane(line: row.lines[lane])
            return FourfoldSeqPartLook(drum: own.laneModeResolved == .drum, plays: box.play.rowPlays(part, scene: own), can: fourfoldSeqPartCanPlay(own, second: second),
                                       mask: box.play.rowMask(part, scene: own), sceneMask: fourfoldSeqPartMask(own, lane: lane, second: second), density: second ? thumb.bottom.density : thumb.top.density)
        }
        let mutes = scene.outputMutes ?? EuclideousOutputMutes()
        return (parts, (0..<4).map { mutes[$0].isFullyMuted })
    }
}

// MARK: - what acts (§3.10, amendment 1 A2)

struct FourfoldSeqModeCan: Equatable {
    /// Rows can be selected (not during a take); the inspector as a whole acts (a take draws it at 30%).
    var rows = false, inspector = false
    var play = false, edit = false, insert = false, remove = false
    /// The lanes block: a filled row whose scene slot holds a scene.
    var lanes = false
}
func fourfoldSeqModeCan(_ e: FourfoldSeqEditorState, _ s: FourfoldSeqTabState) -> FourfoldSeqModeCan {
    guard s.rec == nil else { return FourfoldSeqModeCan() }
    guard let r = e.row else { return FourfoldSeqModeCan(rows: true, inspector: true) }
    let b = s.boxes[r]
    return FourfoldSeqModeCan(rows: true, inspector: true, play: b.filled && b.slotFilled && s.hostPlaying, edit: b.filled, insert: !s.boxes[fourfoldSeqBoxCount - 1].filled, remove: true, lanes: b.filled && b.slotFilled)
}
enum FourfoldSeqModeDim {
    /// §3.10: an empty or unselected row's lanes block draws at 40%; during a take the whole inspector at 30%. A single control that would do nothing draws at the app's inert dim.
    static let lanes = 0.4, take = 0.3, off = 0.38
}

// MARK: - §3 the editor's frames

struct FourfoldSeqModeLayout: Equatable {
    static let pad: CGFloat = 12, topH: CGFloat = 44, afterTop: CGFloat = 10, radius: CGFloat = 12
    static let backW: CGFloat = 44, titleGap: CGFloat = 8, titleSize: CGFloat = 13
    static let listW: CGFloat = 312, hairline: CGFloat = 1, inspectorPad: CGFloat = 16
    static let rowH: CGFloat = 56, fadeH: CGFloat = 28                              // amendment 1 B1: 56, so a part row shows at the list's foot
    // inside a row (§3.4)
    static let digitsW: CGFloat = 40, itemGap: CGFloat = 10, mapSquare: CGFloat = 6, mapGap: CGFloat = 2, thumbW: CGFloat = 96, rowInset: CGFloat = 12
    static let digitsSize: CGFloat = 13, lengthSize: CGFloat = 17, keySize: CGFloat = 9, nextSize: CGFloat = 10, edgeW: CGFloat = 3, progressH: CGFloat = 2, bandRadius: CGFloat = 10
    static var mapSide: CGFloat { 4 * mapSquare + 3 * mapGap }
    // the inspector (§3.5–§3.8)
    static let line1H: CGFloat = 46, bigDigits: CGFloat = 26, iconW: CGFloat = 44, afterLine1: CGFloat = 6
    static let keyGap: CGFloat = 4, pillH: CGFloat = 44, fieldGap: CGFloat = 10, nextW: CGFloat = 112, halfW: CGFloat = 48, stepW: CGFloat = 44, afterFields: CGFloat = 12
    static let railW: CGFloat = 3, railH: CGFloat = 72, fromW: CGFloat = 56, fromH: CGFloat = 72, partH: CGFloat = 44, partGap: CGFloat = 2, tokenW: CGFloat = 44
    static let playPillH: CGFloat = 38, lamp: CGFloat = 8, playKey: CGFloat = 8, partName: CGFloat = 11, densityH: CGFloat = 6, playInset: CGFloat = 12, tokenDot: CGFloat = 4
    static func lineBox(_ size: CGFloat) -> CGFloat { (size * 1.2).rounded() }
    static func textW(_ s: String, _ size: CGFloat) -> CGFloat { FourfoldScenesLayout.textW(s, size) }
    static var fieldH: CGFloat { lineBox(keySize) + keyGap + pillH }

    var back: CGRect, title: CGRect, ribbon: CGRect
    var list: CGRect, rule: CGRect, inspector: CGRect
    // the inspector, in the editor's space
    var rowKey: CGRect, rowDigits: CGRect, playFrom: CGRect, insert: CGRect, remove: CGRect, clear: CGRect
    var lengthKey: CGRect, lengthPill: CGRect, half: CGRect, minus: CGRect, value: CGRect, plus: CGRect, double: CGRect
    var nextKey: CGRect, nextPill: CGRect
    /// Lanes 1–4 from the top: the strip, and inside it the rail, the FROM button's place and the two part lines (each a PLAY button and four token targets).
    var strips: [CGRect], rails: [CGRect], froms: [CGRect]
    var plays: [CGRect], tokens: [[CGRect]]                                          // by part (2 × lane + second)

    init(size: CGSize) {
        let x0 = Self.pad, y0 = Self.pad, w = max(1, size.width - 2 * Self.pad)
        back = CGRect(x: x0, y: y0, width: Self.backW, height: Self.topH)
        title = CGRect(x: back.maxX + Self.titleGap, y: y0, width: Self.textW(FourfoldSeqModeText.title, Self.titleSize) + 2, height: Self.topH)
        ribbon = CGRect(x: title.maxX + Self.titleGap, y: y0, width: max(1, x0 + w - title.maxX - Self.titleGap), height: Self.topH)
        let y1 = y0 + Self.topH + Self.afterTop, h = max(1, size.height - Self.pad - y1)
        list = CGRect(x: x0, y: y1, width: Self.listW, height: h)
        rule = CGRect(x: list.maxX, y: y1, width: Self.hairline, height: h)
        let ix = rule.maxX + Self.inspectorPad
        inspector = CGRect(x: ix, y: y1, width: max(1, x0 + w - ix), height: h)
        let iw = inspector.width
        // line 1: ROW and its digits; four icon buttons trailing
        let keyW = Self.textW(FourfoldSeqModeText.row, Self.keySize) + 2
        rowKey = CGRect(x: ix, y: y1, width: keyW, height: Self.line1H)
        rowDigits = CGRect(x: rowKey.maxX + 8, y: y1, width: Self.textW("16", Self.bigDigits) + 2, height: Self.line1H)
        let iy = y1 + (Self.line1H - Self.iconW) / 2
        clear = CGRect(x: ix + iw - Self.iconW, y: iy, width: Self.iconW, height: Self.iconW)
        remove = clear.offsetBy(dx: -Self.iconW, dy: 0); insert = remove.offsetBy(dx: -Self.iconW, dy: 0); playFrom = insert.offsetBy(dx: -Self.iconW, dy: 0)
        // line 2: LENGTH (the spare width) and NEXT (112), each a key over a 44-tall pill
        let y2 = y1 + Self.line1H + Self.afterLine1, kh = Self.lineBox(Self.keySize), py = y2 + kh + Self.keyGap
        let lw = max(1, iw - Self.nextW - Self.fieldGap)
        lengthKey = CGRect(x: ix, y: y2, width: lw, height: kh)
        lengthPill = CGRect(x: ix, y: py, width: lw, height: Self.pillH)
        half = CGRect(x: lengthPill.minX, y: py, width: Self.halfW, height: Self.pillH)
        minus = CGRect(x: half.maxX, y: py, width: Self.stepW, height: Self.pillH)
        double = CGRect(x: lengthPill.maxX - Self.halfW, y: py, width: Self.halfW, height: Self.pillH)
        plus = CGRect(x: double.minX - Self.stepW, y: py, width: Self.stepW, height: Self.pillH)
        value = CGRect(x: minus.maxX, y: py, width: max(1, plus.minX - minus.maxX), height: Self.pillH)
        nextKey = CGRect(x: lengthPill.maxX + Self.fieldGap, y: y2, width: Self.nextW, height: kh)
        nextPill = CGRect(x: nextKey.minX, y: py, width: Self.nextW, height: Self.pillH)
        // the lanes block: four equal strips
        let y3 = py + Self.pillH + Self.afterFields, sh = max(1, (y1 + h - y3) / 4)
        var strips: [CGRect] = [], rails: [CGRect] = [], froms: [CGRect] = [], plays: [CGRect] = [], tokens: [[CGRect]] = []
        for lane in 0..<4 {
            let s = CGRect(x: ix, y: y3 + CGFloat(lane) * sh, width: iw, height: sh)
            let rail = CGRect(x: ix, y: s.midY - Self.railH / 2, width: Self.railW, height: Self.railH)
            let from = CGRect(x: rail.maxX + Self.itemGap, y: s.midY - Self.fromH / 2, width: Self.fromW, height: Self.fromH)
            let lx = from.maxX + Self.itemGap, lines = 2 * Self.partH + Self.partGap, ly = s.midY - lines / 2
            strips.append(s); rails.append(rail); froms.append(from)
            for second in 0..<2 {
                let y = ly + CGFloat(second) * (Self.partH + Self.partGap), tx = s.maxX - 4 * Self.tokenW
                plays.append(CGRect(x: lx, y: y, width: max(1, tx - lx), height: Self.partH))
                tokens.append((0..<4).map { CGRect(x: tx + CGFloat($0) * Self.tokenW, y: y, width: Self.tokenW, height: Self.partH) })
            }
        }
        self.strips = strips; self.rails = rails; self.froms = froms; self.plays = plays; self.tokens = tokens
    }

    // ── inside a list row (its own space, `listW` × `rowH`) ──
    static func rowDigitsRect() -> CGRect { CGRect(x: 0, y: 0, width: digitsW, height: rowH) }
    static func rowMap() -> CGRect { CGRect(x: digitsW + itemGap, y: (rowH - mapSide) / 2, width: mapSide, height: mapSide) }
    static func rowMapSquares() -> [CGRect] { let m = rowMap(); return (0..<fourfoldSceneCount).map { CGRect(x: m.minX + CGFloat($0 % 4) * (mapSquare + mapGap), y: m.minY + CGFloat($0 / 4) * (mapSquare + mapGap), width: mapSquare, height: mapSquare) } }
    static func rowThumb() -> CGRect { let h = FourfoldSceneThumbMetrics.seqMode.height; return CGRect(x: rowMap().maxX + itemGap, y: (rowH - h) / 2, width: thumbW, height: h) }
    /// The length (the number, then BAR on its foot), right-aligned; with a next under it the two are centred as a pair.
    static func rowLength(_ bars: String, hasNext: Bool) -> (number: CGRect, word: CGRect) {
        let nh = lineBox(lengthSize), xh = lineBox(nextSize), block = hasNext ? nh + 2 + xh : nh, y = (rowH - block) / 2
        let ww = textW(FourfoldSeqModeText.bar, keySize), nw = textW(bars, lengthSize)
        let word = CGRect(x: listW - rowInset - ww, y: y + nh - lineBox(keySize) - 3, width: ww, height: lineBox(keySize))
        return (CGRect(x: word.minX - 4 - nw, y: y, width: nw, height: nh), word)
    }
    static func rowNext(_ text: String, bars: String) -> CGRect {
        let l = rowLength(bars, hasNext: true), w = textW(text, nextSize) + 2
        return CGRect(x: listW - rowInset - w, y: l.number.maxY + 2, width: w, height: lineBox(nextSize))
    }
    /// The rows of the list in its content's space: sixteen, always.
    static func rowFrame(_ i: Int) -> CGRect { CGRect(x: 0, y: CGFloat(i) * rowH, width: listW, height: rowH) }
    static var contentH: CGFloat { CGFloat(fourfoldSeqBoxCount) * rowH }
    /// Amendment 1 B1: how many rows show in the list (a whole number means no part row shows at its foot).
    var rowsShown: Double { Double(list.height / Self.rowH) }

    /// What is under 44 pt or does not fit — a flag with its size, never a clamp (§9 test 16).
    enum Floor: Equatable { case under44(CGSize), playUnder120(CGFloat), stripTooShort(CGFloat), valueText, rowContents, ribbonTooNarrow, wholeRows }
    var floors: [Floor] {
        var f: [Floor] = []
        if let c = ([back, playFrom, insert, remove, clear, half, minus, plus, double, nextPill] + tokens.flatMap { $0 }).first(where: { $0.width < 44 || $0.height < 44 }) { f.append(.under44(c.size)) }
        if let p = plays.first, p.width < 120 { f.append(.playUnder120(p.width)) }
        if let s = strips.first, s.height < 2 * Self.partH + Self.partGap { f.append(.stripTooShort(s.height)) }
        if Self.textW("64", Self.lengthSize) + 4 + Self.textW(FourfoldSeqModeText.bar, Self.keySize) > value.width - 6 || Self.textW(FourfoldSeqModeText.arrow(15), 13) > nextPill.width - 16 { f.append(.valueText) }
        if Self.rowLength("64", hasNext: true).number.minX < Self.rowThumb().maxX + 6 || Self.rowNext(FourfoldSeqModeText.arrow(15), bars: "64").minX < Self.rowThumb().maxX + 6 { f.append(.rowContents) }
        if ribbon.width < CGFloat(fourfoldSeqBoxCount) * FourfoldSeqModeRibbon.minW + CGFloat(fourfoldSeqBoxCount - 1) * FourfoldSeqModeRibbon.gap { f.append(.ribbonTooNarrow) }
        if abs(rowsShown - rowsShown.rounded()) < 0.05 { f.append(.wholeRows) }
        return f
    }
}
extension FourfoldSceneThumbMetrics {
    /// SEQ MODE §3.4, §4.2: the thumbnail with bars 5 tall (the third size: the reply's 3.3). The same drawing function.
    static let seqMode = FourfoldSceneThumbMetrics(rowH: 5, rowGap: 2, colGap: 6, quarterGap: 4, pitch: 7, block: 5, dot: 5, kitDot: 2.6, radius: 2.5, riffMin: 3)
}

/// §3.8 — a PLAY button's density bar, in the thumbnail's own texture for that part (the same drawing function, one row of it): a solid bar from the left for RIFF, dots from the left for DRUM,
/// blocks from the right for STACK, small dots from the right for KIT. In a `width` × `densityH` space.
func fourfoldSeqDensityMarks(_ p: FourfoldSeqPartLook, second: Bool, width: CGFloat) -> [FourfoldSceneThumbMark] {
    let h = FourfoldSeqModeLayout.densityH, m = FourfoldSceneThumbMetrics(rowH: h, rowGap: 0, colGap: 0, quarterGap: 0, pitch: h + 3, block: h, dot: h, kitDot: h / 2, radius: h / 2, riffMin: h)
    let part = FourfoldSceneThumbPart(plays: true, density: p.density)
    return fourfoldSceneThumbLaneMarks(FourfoldSceneThumbLane(drum: p.drum, top: part, bottom: part), lane: 0, x0: 0, y0: 0, width: width, metrics: m)
        .filter { $0.kind != .track && $0.bottomRow == second }
        .map { var k = $0; if second { k.rect = k.rect.offsetBy(dx: 0, dy: -h) }; return k }
}

// MARK: - §3.2 the ribbon

enum FourfoldSeqModeRibbon {
    static let gap: CGFloat = 3, minW: CGFloat = 18, text: CGFloat = 10, barH: CGFloat = 8, barRadius: CGFloat = 4, afterDigits: CGFloat = 4, ring: CGFloat = 1.5
    /// One segment per filled row, in order, 3 apart, widths in proportion to bars, none under 18 (the same sharing as the built ribbon, at its new minimum).
    static func segments(_ rows: [(row: Int, bars: Int)], width: CGFloat) -> [FourfoldSeqRibbon.Block] { FourfoldSeqRibbon.blocks(rows, width: width, minW: minW) }
    /// After the digits: "↩" for a next that is neither the following row nor itself, "∞" for itself.
    static func mark(row i: Int, next: Int?) -> String {
        guard let n = next else { return "" }
        return n == i ? "∞" : "↩\u{FE0E}"
    }
    /// The mark is left out of a segment too narrow for it; the digits always show (the reply's 3.4).
    static func markFits(_ mark: String, width: CGFloat) -> Bool { !mark.isEmpty && FourfoldScenesLayout.textW("16", text) + 2 + FourfoldScenesLayout.textW(mark, text) <= width }
    /// In a segment's own space (`topH` tall): the digits' line and the bar under it, centred as a pair.
    static func digits(width: CGFloat, height: CGFloat) -> CGRect { let h = FourfoldSeqModeLayout.lineBox(text), block = h + afterDigits + barH; return CGRect(x: 0, y: (height - block) / 2, width: width, height: h) }
    static func bar(width: CGFloat, height: CGFloat) -> CGRect { let d = digits(width: width, height: height); return CGRect(x: 0, y: d.maxY + afterDigits, width: width, height: barH) }
}

// MARK: - §4 the SCENES grid in SEQ mode (the riff panel's frame)

/// §4.1 — what the grid's top bar says.
enum FourfoldSeqGridBar: Equatable { case scenes, row(Int), rec }
struct FourfoldSeqGridLook: Equatable {
    var bar = FourfoldSeqGridBar.scenes
    /// The selected row's scene (the 2 pt inner ring), the previewed slot (the pulse), and whether a take is running (red rings on every filled slot but the active one, until it is full).
    var current: Int? = nil, preview: Int? = nil
    var take = false
    /// §6.2: a FROM is being chosen for this lane of the row — the bar adds the lane's mark and "FROM", its cross ends the choosing (the row stays selected), and `current` is the lane's source.
    var from: Int? = nil
    /// Amendment 1 §C: the panel's picking ring — exactly while a row is selected (or a FROM is being chosen).
    var picking = false
}
func fourfoldSeqGridLook(_ e: FourfoldSeqEditorState, _ s: FourfoldSeqTabState) -> FourfoldSeqGridLook {
    if let r = s.rec { return FourfoldSeqGridLook(bar: .rec, take: !r.full) }
    guard e.open, let r = e.row else { return FourfoldSeqGridLook() }
    let b = s.boxes[r], lane = b.filled ? e.choosingFrom : nil
    return FourfoldSeqGridLook(bar: .row(r), current: b.filled ? lane.map { FourfoldSeqModeText.fromSlot(b, lane: $0) } ?? b.scene : nil, preview: s.preview, from: lane, picking: true)
}
/// §4.4 — what a tap on a filled slot does.
enum FourfoldSeqGridTap: Equatable { case load(Int), pick(slot: Int, row: Int), from(slot: Int, row: Int, lane: Int) }
func fourfoldSeqGridTap(_ slot: Int, _ e: FourfoldSeqEditorState, _ s: FourfoldSeqTabState) -> FourfoldSeqGridTap {
    if s.rec == nil, e.open, let r = e.row, let lane = e.choosingFrom, s.boxes[r].filled { return .from(slot: slot, row: r, lane: lane) }   // §6.2: the first tap previews, the second sets the lane's source
    if s.rec == nil, e.open, let r = e.row { return .pick(slot: slot, row: r) }
    return .load(slot)                                                               // nothing selected, or a take: the scene loads as a tap on the SCENES tab would (a take records it)
}
struct FourfoldSeqGridLayout: Equatable {
    static let pad: CGFloat = 12, barH: CGFloat = 30, afterBar: CGFloat = 8, gap: CGFloat = 6, radius: CGFloat = 10, panelRadius: CGFloat = 12
    static let keySize: CGFloat = 11, pillRadius: CGFloat = 15, crossW: CGFloat = 44, recDot: CGFloat = 9, emptyDot: CGFloat = 4, edgeW: CGFloat = 3, ring: CGFloat = 2, takeRing: CGFloat = 1.5, pickRing: CGFloat = 1.5, tileInset: CGFloat = 8
    var bar: CGRect, cross: CGRect
    var tiles: [CGRect]
    init(size: CGSize) {
        let w = max(1, size.width - 2 * Self.pad)
        bar = CGRect(x: Self.pad, y: Self.pad, width: w, height: Self.barH)
        cross = CGRect(x: bar.maxX - Self.crossW, y: bar.minY, width: Self.crossW, height: Self.barH)
        let top = bar.maxY + Self.afterBar, tw = max(1, (w - 3 * Self.gap) / 4), th = max(1, (size.height - Self.pad - top - 3 * Self.gap) / 4)
        tiles = (0..<fourfoldSceneCount).map { CGRect(x: Self.pad + CGFloat($0 % 4) * (tw + Self.gap), y: top + CGFloat($0 / 4) * (th + Self.gap), width: tw, height: th) }
    }
    /// The thumbnail in a tile's own space: the tile's width less its inset, centred on its height.
    static func thumb(in t: CGSize) -> CGRect { let h = FourfoldSceneThumbMetrics.seqMode.height; return CGRect(x: tileInset, y: (t.height - h) / 2, width: max(1, t.width - 2 * tileInset), height: h) }
    enum Floor: Equatable { case tileUnder44(CGSize), thumbTooTall }
    var floors: [Floor] {
        var f: [Floor] = []
        if let t = tiles.first?.size, t.width < 44 || t.height < 44 { f.append(.tileUnder44(t)) }
        if let t = tiles.first?.size, Self.thumb(in: t).height > t.height - 8 { f.append(.thumbTooTall) }
        return f
    }
}

// MARK: - §8 VoiceOver (numbers are spoken plainly: "Row 7", never "zero seven")

enum FourfoldSeqModeAX {
    static func row(_ i: Int) -> String { "Row \(i + 1)" }
    /// "scene 5, 8 bars, then row 8" (or "loops", or "empty"); ", playing" while it plays; ", recording" while a take writes it.
    static func rowValue(_ i: Int, _ s: FourfoldSeqTabState) -> String {
        let b = s.boxes[i]
        var v = "empty"
        if b.filled {
            let then: String = { switch fourfoldSeqModeNext(i, s) { case .loop: return "loops"; case .jump(let r): return "then row \(r + 1)"; case .following(let r): return r.map { "then row \($0 + 1)" } ?? "then nothing" } }()
            v = "scene \(b.scene + 1), \(FourfoldSeqPlayAX.bars(b.bars)), \(then)"
        }
        if s.rec?.writing == i { v += ", recording" } else if s.playing?.box == i { v += ", playing" }
        return v
    }
    static let back = "Close the sequence editor", ribbon = "Sequence, by length", selected = "Selected row"
    static func selectedValue(_ row: Int?) -> String { row.map { "row \($0 + 1)" } ?? "none" }
    static func segment(_ i: Int) -> String { "Row \(i + 1) in the ribbon" }
    static func playFrom(_ row: Int?) -> String { row.map { "Play from row \($0 + 1)" } ?? "Play from the selected row" }
    static let insert = "Insert row", remove = "Remove row", clear = "Clear row", length = "Length", halve = "Halve", double = "Double", next = "Next"
    static func nextValue(_ row: Int?, _ s: FourfoldSeqTabState, choosing: Bool) -> String {
        if choosing { return "choosing" }
        guard let r = row, s.boxes[r].filled else { return "none" }
        switch fourfoldSeqModeNext(r, s) { case .loop: return "loop"; case .jump(let t): return "row \(t + 1)"; case .following(let t): return t.map { "row \($0 + 1)" } ?? "none" }
    }
    /// §8.3: "Play riff, lane 1", a toggle; its tokens a group "Lane 1 riff outputs" of four toggles "Output A" to "Output D".
    static func play(part: Int, drum: Bool) -> String { "Play \(FourfoldSeqModeText.part(drum: drum, second: part % 2 == 1).lowercased()), lane \(part / 2 + 1)" }
    static func outputs(part: Int, drum: Bool) -> String { "Lane \(part / 2 + 1) \(FourfoldSeqModeText.part(drum: drum, second: part % 2 == 1).lowercased()) outputs" }
    static func output(_ o: Int) -> String { "Output \(euclideousJackLetters[max(0, min(3, o))])" }
    static func onOff(_ on: Bool, held: Bool = false) -> String { (on ? "on" : "off") + (held ? ", held by header" : "") }
    // §8.4: the SCENES grid
    static func scene(_ slot: Int) -> String { "Scene \(slot + 1)" }
    static func sceneValue(_ slot: Int, filled: Bool, active: Bool, look: FourfoldSeqGridLook) -> String {
        guard filled else { return "empty" }
        var v: [String] = []
        if active { v.append("active") }
        if case .row(let r) = look.bar, look.current == slot { v.append(look.from.map { "lane \($0 + 1)'s source" } ?? "row \(r + 1)'s scene") }   // review 2026-12-21: while a FROM is chosen the ring is the lane's source, and is spoken as that
        if look.preview == slot { v.append("previewing") }
        return v.joined(separator: ", ")
    }
    static func picker(_ row: Int) -> String { "Choosing a scene for row \(row + 1)" }
    // §8.5: FROM
    static func from(lane: Int) -> String { "Lane \(lane + 1) from" }
    static func fromValue(_ look: FourfoldSeqBoxLook?, lane: Int) -> String { look?.from.flatMap { $0.lane == lane ? "scene \($0.slot + 1)" : nil } ?? "this scene" }
    static func pickerFrom(_ row: Int, lane: Int) -> String { "Choosing a scene for lane \(lane + 1) of row \(row + 1)" }
    static let pickerClose = "Stop choosing", scenes = "Scenes", recording = "Recording scene changes"
}
