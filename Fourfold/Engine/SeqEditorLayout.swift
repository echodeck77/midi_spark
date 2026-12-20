//  SeqEditorLayout.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §2, §3.2 — the editor over the lane cards: its state, frames, ribbon, what a tap does, what acts, and the VoiceOver words.
//  Foundation + CoreGraphics only: the view paints these and decides nothing. DEV BUILDS ONLY (`fourfoldScenesEnabled`).
//  The state is ONE page-level value and every frame is a function of the size it is given, so a second surface can show the same editor (§10).

import Foundation
import CoreGraphics

// MARK: - the editor's state (page level; view state — never saved, never an undo step: §2.12)

struct FourfoldSeqEditorState: Equatable {
    var open = false
    /// The selected row. While one is selected (and the editor is open) the SCENES tab is a picker (§3.2).
    var row: Int? = nil
    /// §2.9: NEXT is waiting for the row it points at.
    var choosingNext = false
    /// SEQ MODE §6.2: FROM is waiting for the scene a lane (0–3) of the selected row is taken from.
    var choosingFrom: Int? = nil
    /// SEQ MODE §3.4: a row the list must bring fully into view (a ribbon tap, the move after a scene is set, a take's new row). `revealTick` moves with each request, so the same row can be asked for twice.
    var reveal: Int? = nil, revealTick = 0
    mutating func show(_ row: Int) { reveal = row; revealTick &+= 1 }
    /// The SCENES tab is a picker: §3.2.
    var picking: Bool { open && row != nil }
}

/// What a tap on a row asks the page to do, beyond the state changing.
enum FourfoldSeqEditorDo: Equatable { case none, select(Int), deselect, setNext(box: Int, tapped: Int) }
/// §2.8, §2.9, §2.11 — a tap on a row (`toggles` false: a tap on its block in the ribbon, which only selects). While REC is armed nothing is selected.
func fourfoldSeqEditorRowTap(_ e: inout FourfoldSeqEditorState, row i: Int, state s: FourfoldSeqTabState, toggles: Bool = true) -> FourfoldSeqEditorDo {
    guard e.open, s.rec == nil, (0..<fourfoldSeqBoxCount).contains(i) else { return .none }
    if e.choosingNext, let b = e.row { e.choosingNext = false; return s.boxes[b].filled ? .setNext(box: b, tapped: i) : .none }
    if e.row == i { guard toggles else { return .none }; e.row = nil; return .deselect }
    e.row = i; return .select(i)
}
/// §3.2 — after a second tap sets a row's scene the selection moves to the following row; at row 16 it stays.
func fourfoldSeqEditorAfterSet(_ row: Int) -> Int { min(fourfoldSeqBoxCount - 1, row + 1) }

/// §3.2 — the SCENES tab as a picker: the row being given a scene, the slot it has now (which carries the ring) and the slot previewing. nil: the tab is itself — the editor is closed, no row is
/// selected, or REC is armed.
struct FourfoldScenePickerLook: Equatable { var row: Int, current: Int?, preview: Int? }
/// D8 — a long press on a scene slot captures nothing (and shows no wash) while a preview shows OR its copy is still on its way back: until then the document holds the preview, and a capture would
/// write the preview into a slot (review 2026-12-20). True with the picker closed too (the cross was tapped a moment ago).
func fourfoldSceneCaptureHeld(_ s: FourfoldSeqTabState) -> Bool { s.preview != nil || s.previewBusy }
/// The editor's row line (§2.5) is dimmed ONCE: with no row selected, or REC armed, the whole line is at 38% and its controls are not dimmed again inside it (review 2026-12-20: they were, to 14%).
enum FourfoldSeqEditorDim {
    static let off = 0.38
    static func line(_ can: FourfoldSeqEditorCan) -> Double { can.line ? 1 : off }
    static func control(_ can: FourfoldSeqEditorCan, enabled: Bool) -> Double { !can.line || enabled ? 1 : off }
    /// What the eye gets: the line's dim times the control's.
    static func seen(_ can: FourfoldSeqEditorCan, enabled: Bool) -> Double { line(can) * control(can, enabled: enabled) }
}
func fourfoldScenePickerLook(_ e: FourfoldSeqEditorState, _ s: FourfoldSeqTabState) -> FourfoldScenePickerLook? {
    guard e.picking, s.rec == nil, let r = e.row else { return nil }
    return FourfoldScenePickerLook(row: r, current: s.boxes[r].filled ? s.boxes[r].scene : nil, preview: s.preview)
}

/// What acts in the editor now (§2.5, §2.11): a control that would do nothing is dimmed, and does nothing.
struct FourfoldSeqEditorCan: Equatable { var run = false, rows = false, line = false, play = false, edit = false, insert = false, remove = false }
func fourfoldSeqEditorCan(_ e: FourfoldSeqEditorState, _ s: FourfoldSeqTabState) -> FourfoldSeqEditorCan {
    let armed = s.rec != nil
    guard !armed, let r = e.row else { return FourfoldSeqEditorCan(run: !armed, rows: !armed) }
    let b = s.boxes[r]
    return FourfoldSeqEditorCan(run: true, rows: true, line: true, play: b.filled && b.slotFilled && s.hostPlaying, edit: b.filled,
                                insert: !s.boxes[fourfoldSeqBoxCount - 1].filled, remove: true)
}

// MARK: - §2.2, §2.3, §2.5 frames

struct FourfoldSeqEditorLayout: Equatable {
    static let pad: CGFloat = 12, lineH: CGFloat = 44, lineGap: CGFloat = 10
    static let gap1: CGFloat = 8, backW: CGFloat = 44, labelW: CGFloat = 36, runW: CGFloat = 60
    static let gap2: CGFloat = 6, chipW: CGFloat = 76, playW: CGFloat = 52, halfW: CGFloat = 46, stepW: CGFloat = 44, valueW: CGFloat = 78, nextW: CGFloat = 92, toolW: CGFloat = 48
    static let colGap: CGFloat = 8, rowGap: CGFloat = 6
    // inside a row
    static let numberW: CGFloat = 34, blockPadX: CGFloat = 9, blockPadY: CGFloat = 7, blockRadius: CGFloat = 6, afterMap: CGFloat = 8, thumbW: CGFloat = 104
    static let barsSize: CGFloat = 22, small: CGFloat = 9, afterBlock: CGFloat = 12, afterBars: CGFloat = 4, nextSize: CGFloat = 11, rowInset: CGFloat = 12, numberSize: CGFloat = 12, progressH: CGFloat = 3
    static let buttonText: CGFloat = 12, valueText: CGFloat = 13
    static var mapSquares: CGFloat { 4 * FourfoldSeqLayout.mapSquare + 3 * FourfoldSeqLayout.mapGap }
    static func lineBox(_ size: CGFloat) -> CGFloat { (size * 1.2).rounded() }
    static func textW(_ s: String, _ size: CGFloat) -> CGFloat { FourfoldScenesLayout.textW(s, size) }

    // line one
    var back: CGRect, label: CGRect, run: CGRect, ribbon: CGRect
    // the row line; `bars` is the one tile its five parts sit in
    var chip: CGRect, play: CGRect, bars: CGRect, half: CGRect, minus: CGRect, value: CGRect, plus: CGRect, double: CGRect, next: CGRect, insert: CGRect, remove: CGRect, clear: CGRect
    /// Rows 1–8 are the left column, 9–16 the right. A row never moves.
    var rows: [CGRect]

    init(size: CGSize) {
        let x0 = Self.pad, w = max(1, size.width - 2 * Self.pad), y1 = Self.pad, h = Self.lineH
        back = CGRect(x: x0, y: y1, width: Self.backW, height: h)
        label = CGRect(x: back.maxX + Self.gap1, y: y1, width: Self.labelW, height: h)
        run = CGRect(x: label.maxX + Self.gap1, y: y1, width: Self.runW, height: h)
        ribbon = CGRect(x: run.maxX + Self.gap1, y: y1, width: max(1, x0 + w - run.maxX - Self.gap1), height: h)
        let y2 = y1 + h + Self.lineGap, g = Self.gap2
        let barsW = 2 * Self.halfW + 2 * Self.stepW + Self.valueW
        let fixed = Self.chipW + Self.playW + barsW + Self.nextW + 3 * Self.toolW, spare = max(0, w - fixed - 8 * g) / 2          // the two gaps share the spare width
        chip = CGRect(x: x0, y: y2, width: Self.chipW, height: h)
        play = CGRect(x: chip.maxX + g, y: y2, width: Self.playW, height: h)
        bars = CGRect(x: play.maxX + g + spare + g, y: y2, width: barsW, height: h)
        half = CGRect(x: bars.minX, y: y2, width: Self.halfW, height: h)
        minus = CGRect(x: half.maxX, y: y2, width: Self.stepW, height: h)
        value = CGRect(x: minus.maxX, y: y2, width: Self.valueW, height: h)
        plus = CGRect(x: value.maxX, y: y2, width: Self.stepW, height: h)
        double = CGRect(x: plus.maxX, y: y2, width: Self.halfW, height: h)
        next = CGRect(x: bars.maxX + g, y: y2, width: Self.nextW, height: h)
        insert = CGRect(x: next.maxX + g + spare + g, y: y2, width: Self.toolW, height: h)
        remove = CGRect(x: insert.maxX + g, y: y2, width: Self.toolW, height: h)
        clear = CGRect(x: remove.maxX + g, y: y2, width: Self.toolW, height: h)
        let y3 = y2 + h + Self.lineGap, colW = max(1, (w - Self.colGap) / 2), rowH = max(1, (size.height - Self.pad - y3 - 7 * Self.rowGap) / 8)
        rows = (0..<fourfoldSeqBoxCount).map { CGRect(x: x0 + CGFloat($0 / 8) * (colW + Self.colGap), y: y3 + CGFloat($0 % 8) * (rowH + Self.rowGap), width: colW, height: rowH) }
    }

    // ── inside a row (its own space): §2.7 ──
    static func rowNumber(in r: CGSize) -> CGRect { CGRect(x: 0, y: 0, width: numberW, height: r.height) }
    /// The ground block: the slot map, then the thumbnail, inside 7 × 9 of padding; centred on the row's height.
    static func rowBlock(in r: CGSize) -> CGRect {
        let h = mapSquares + 2 * blockPadY, w = blockPadX + mapSquares + afterMap + thumbW + blockPadX
        return CGRect(x: numberW, y: (r.height - h) / 2, width: w, height: h)
    }
    /// The slot map's block as `FourfoldSeqLayout.mapSquares` reads it (its squares start at the block's padding).
    static func rowMap(in r: CGSize) -> CGRect {
        let b = rowBlock(in: r), p = FourfoldSeqLayout.mapPad
        return CGRect(x: b.minX + blockPadX - p, y: b.minY + blockPadY - p, width: FourfoldSeqLayout.mapSide, height: FourfoldSeqLayout.mapSide)
    }
    /// The thumbnail's 2 × 2 (the large marks), 104 wide, centred on the block's height.
    static func rowThumb(in r: CGSize) -> CGRect {
        let b = rowBlock(in: r), h = FourfoldSceneThumbMetrics.large.height
        return CGRect(x: b.minX + blockPadX + mapSquares + afterMap, y: b.midY - h / 2, width: thumbW, height: h)
    }
    /// The bars number (22 pt), after the block; "BAR" after it, on its foot.
    static func rowBars(_ bars: String, in r: CGSize) -> CGRect {
        let b = rowBlock(in: r), h = lineBox(barsSize)
        return CGRect(x: b.maxX + afterBlock, y: (r.height - h) / 2, width: textW(bars, barsSize), height: h)
    }
    static func rowBarsWord(after n: CGRect) -> CGRect { let h = lineBox(small); return CGRect(x: n.maxX + afterBars, y: n.maxY - h - 4, width: textW("BAR", small), height: h) }
    /// The row's next, at its right edge.
    static func rowNext(_ text: String, in r: CGSize) -> CGRect {
        let w = textW(text, nextSize) + (text.isEmpty ? 0 : 2), h = lineBox(nextSize)
        return CGRect(x: r.width - rowInset - w, y: (r.height - h) / 2, width: w, height: h)
    }

    /// What is under 44 pt or does not fit — a flag with its size, never a clamp (§8 test 22).
    enum Floor: Equatable { case rowUnder44(CGSize), lineUnder44(CGSize), rowLineOverflow, ribbonTooNarrow, rowContents, buttonText }
    var floors: [Floor] {
        var f: [Floor] = []
        if let r = rows.first?.size, r.height < 44 || r.width < 44 { f.append(.rowUnder44(r)) }
        if let c = [back, run, chip, play, half, minus, value, plus, double, next, insert, remove, clear].first(where: { $0.width < 44 || $0.height < 44 }) { f.append(.lineUnder44(c.size)) }
        if clear.maxX > ribbon.maxX + 0.01 || insert.minX < next.maxX + Self.gap2 - 0.01 || bars.minX < play.maxX + Self.gap2 - 0.01 { f.append(.rowLineOverflow) }
        if ribbon.width < CGFloat(fourfoldSeqBoxCount) * FourfoldSeqRibbon.minW + CGFloat(fourfoldSeqBoxCount - 1) * FourfoldSeqRibbon.gap { f.append(.ribbonTooNarrow) }
        if let r = rows.first?.size {
            let n = Self.rowBars("64", in: r), word = Self.rowBarsWord(after: n), nx = Self.rowNext(FourfoldSeqEditorText.next(.jump(16)), in: r), b = Self.rowBlock(in: r)
            if nx.minX < word.maxX + 6 || b.minY < 2 || b.maxY > r.height - 2 { f.append(.rowContents) }
        }
        if Self.textW("64 BAR", Self.valueText) > value.width - 6 || Self.textW("ROW 16", Self.buttonText) > chip.width - 8 || Self.textW(FourfoldSeqEditorText.next(.jump(16)), Self.buttonText) > next.width - 8 { f.append(.buttonText) }
        return f
    }
}

// MARK: - §2.4 the ribbon

enum FourfoldSeqRibbon {
    static let gap: CGFloat = 3, minW: CGFloat = 16, text: CGFloat = 10, markGap: CGFloat = 3, inset: CGFloat = 4
    struct Block: Equatable { var row: Int, x: CGFloat, width: CGFloat }
    /// One block per filled row, in row order, 3 apart, widths in proportion to bars, none under 16 — and together exactly the ribbon's width (where sixteen fit at all).
    /// Blocks that the proportion would leave under 16 take 16; the rest share what remains in proportion, and so on until none is under.
    static func blocks(_ rows: [(row: Int, bars: Int)], width: CGFloat, minW: CGFloat = FourfoldSeqRibbon.minW) -> [Block] {
        guard !rows.isEmpty else { return [] }
        let avail = max(0, width - CGFloat(rows.count - 1) * gap)
        var w = [CGFloat](repeating: 0, count: rows.count), pinned = [Bool](repeating: false, count: rows.count)
        while true {
            let free = avail - CGFloat(pinned.filter { $0 }.count) * minW, total = zip(rows, pinned).reduce(0) { $0 + ($1.1 ? 0 : max(1, $1.0.bars)) }
            var again = false
            for i in rows.indices where !pinned[i] {
                w[i] = total > 0 ? max(0, free) * CGFloat(max(1, rows[i].bars)) / CGFloat(total) : 0
                if w[i] < minW { pinned[i] = true; w[i] = minW; again = true }
            }
            if !again { break }
        }
        var x: CGFloat = 0, out: [Block] = []
        for i in rows.indices { out.append(Block(row: rows[i].row, x: x, width: w[i])); x += w[i] + gap }
        return out
    }
    /// What a block shows beside its number, where it fits: a jump, or the loop mark.
    static func mark(row i: Int, next: Int?) -> String {
        switch FourfoldSeqText.next(box: i, next) { case .following: return ""; case .hold: return "∞"; case .jump(let n): return "↩\u{FE0E}\(n)" }   // U+FE0E: the text form, never the colour emoji
    }
    /// The mark is left out of a block too narrow for it; the number always shows.
    static func markFits(_ mark: String, row i: Int, width: CGFloat) -> Bool {
        !mark.isEmpty && FourfoldScenesLayout.textW("\(i + 1)", text) + markGap + FourfoldScenesLayout.textW(mark, text) + 2 * inset <= width
    }
}

// MARK: - the words

enum FourfoldSeqEditorText {
    static let title = "SEQ", row = "ROW", bar = "BAR", loop = "LOOP", half = "÷2", double = "×2"
    static func chip(_ row: Int?) -> String { row.map { "ROW \($0 + 1)" } ?? "ROW" }
    static func value(_ bars: Int?) -> String { bars.map { "\($0) BAR" } ?? "– BAR" }
    /// §2.7: nothing for the following row, "→ 3" for a jump, "LOOP" for itself (D5).
    static func next(_ n: FourfoldSeqText.Next) -> String { switch n { case .following: return ""; case .hold: return loop; case .jump(let k): return "→ \(k)" } }
}

// MARK: - §5 VoiceOver

enum FourfoldSeqEditorAX {
    static func row(_ i: Int) -> String { "Row \(i + 1)" }
    /// "empty", or "scene s, b bars, then row t" (or "then loop"), plus ", playing", ", selected", ", recording".
    static func rowValue(_ i: Int, _ s: FourfoldSeqTabState, selected: Int?) -> String {
        let b = s.boxes[i]
        var v = "empty"
        if b.filled {
            // Review 2026-12-20: the row the walk really plays next — an empty row, or one whose scene slot is empty, takes no time (it is skipped), as in `FourfoldSeqWalk`.
            func plays(from k: Int) -> Int { (0..<fourfoldSeqBoxCount).map { (k + $0) % fourfoldSeqBoxCount }.first { s.boxes[$0].filled && s.boxes[$0].slotFilled } ?? k % fourfoldSeqBoxCount }
            let then: String = { switch FourfoldSeqText.next(box: i, b.next) { case .hold: return "then loop"; case .jump(let n): return "then row \(plays(from: n - 1) + 1)"; case .following: return "then row \(plays(from: i + 1) + 1)" } }()
            v = "scene \(b.scene + 1), \(FourfoldSeqPlayAX.bars(b.bars)), \(then)"
        }
        if s.rec?.writing == i { v += ", recording" } else if s.playing?.box == i { v += ", playing" }
        if selected == i { v += ", selected" }
        return v
    }
    static let back = "Close the sequence editor", run = "Sequence", chip = "Selected row", ribbon = "Sequence, by length"
    static func chipValue(_ row: Int?) -> String { row.map { "row \($0 + 1)" } ?? "none" }
    static func play(_ row: Int?) -> String { row.map { "Play from row \($0 + 1)" } ?? "Play from the selected row" }
    static let bars = "Bars", half = "Halve bars", double = "Double bars", fewer = "One bar fewer", more = "One bar more", next = "Next", insert = "Insert a row"
    static func remove(_ row: Int?) -> String { row.map { "Remove row \($0 + 1)" } ?? "Remove the selected row" }
    static func clear(_ row: Int?) -> String { row.map { "Clear row \($0 + 1)" } ?? "Clear the selected row" }
    static func nextValue(_ row: Int?, _ s: FourfoldSeqTabState, choosing: Bool) -> String {
        if choosing { return "choosing" }
        guard let r = row, s.boxes[r].filled else { return "none" }
        switch FourfoldSeqText.next(box: r, s.boxes[r].next) { case .hold: return "loop"; case .jump(let n): return "row \(n)"; case .following: return "the following row" }
    }
    static func block(_ i: Int) -> String { "Row \(i + 1) in the ribbon" }
    // §3.2: the picker bar on the SCENES tab
    static func picker(_ row: Int) -> String { "Choosing a scene for row \(row + 1)" }
    static let pickerClose = "Stop choosing"
}
