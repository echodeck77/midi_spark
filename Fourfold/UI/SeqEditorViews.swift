//  SeqEditorViews.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §2, §3.2 — the editor over the lane cards, and the picker bar it puts on the SCENES tab. Paints `FourfoldSeqEditorLayout` and reports taps:
//  every frame, word and decision is in `Engine/SeqEditorLayout.swift`. DEV BUILDS ONLY.

import SwiftUI

private func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
private typealias E = FourfoldSeqEditorLayout
private typealias G = FourfoldSeqLayout
private typealias AX = FourfoldSeqEditorAX
private typealias D = FourfoldSeqEditorDim

struct FourfoldSeqEditor: View {
    let state: FourfoldSeqTabState
    let editor: FourfoldSeqEditorState
    let size: CGSize
    let laneColours: [Color]
    let barBeats: Double
    let reduceMotion: Bool
    let beatAt: (Date) -> Double
    let onAction: (FourfoldSeqAction) -> Void

    var body: some View {
        let L = FourfoldSeqEditorLayout(size: size), can = fourfoldSeqEditorCan(editor, state)
        let sel = editor.row.flatMap { state.boxes[$0].filled ? state.boxes[$0] : nil }
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card))
                .contentShape(Rectangle()).onTapGesture { }                                   // the page takes every touch in the lane cards' place, as HARMONY does
                .accessibilityHidden(true)
            // ── line one: back, "SEQ", run, the ribbon
            place(tile(id: "seq.editor.back", label: AX.back, value: "", on: false, enabled: true) { Image(systemName: "chevron.left").font(.system(size: 14, weight: .heavy)) } tap: { onAction(.editorClose) }, L.back)
            place(Text(FourfoldSeqEditorText.title).font(mono(13)).foregroundColor(Color(hex: FourfoldStyle.value)).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader), L.label)
            place(tile(id: "seq.editor.run", label: AX.run, value: FourfoldSeqPlayAX.onOff(state.on), on: state.on, enabled: can.run) { Image(systemName: state.on ? "stop.fill" : "play.fill").font(.system(size: 13, weight: .heavy)) } tap: { onAction(.run(!state.on)) }, L.run)
            place(FourfoldSeqRibbonView(state: state, selected: editor.row, size: L.ribbon.size, enabled: can.rows, barBeats: barBeats, beatAt: beatAt) { onAction(.ribbonTap($0)) }, L.ribbon)
            // ── the row line: every control keeps its place; with no row selected the line is dimmed
            Group {
                place(Text(FourfoldSeqEditorText.chip(editor.row)).font(mono(E.buttonText)).foregroundColor(Color(hex: FourfoldSelect.switchInk(editor.row != nil))).lineLimit(1).fixedSize()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(editor.row != nil))).fourfoldLip())
                    .accessibilityElement(children: .ignore).accessibilityLabel(AX.chip).accessibilityValue(AX.chipValue(editor.row)).accessibilityIdentifier("seq.editor.chip"), L.chip)
                place(tile(id: "seq.editor.play", label: AX.play(editor.row), value: "", on: false, enabled: can.play, opacity: D.control(can, enabled: can.play)) { Image(systemName: "play.fill").font(.system(size: 13, weight: .heavy)) } tap: { onAction(.playFrom) }, L.play)
                place(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control)).fourfoldLip().accessibilityHidden(true), L.bars)
                place(part(id: "seq.editor.half", label: AX.half, enabled: can.edit, opacity: D.control(can, enabled: can.edit)) { Text(FourfoldSeqEditorText.half).font(mono(E.buttonText)) } tap: { onAction(.barsHalve) }, L.half)
                place(FourfoldSeqRepeatTap(enabled: can.edit, opacity: D.control(can, enabled: can.edit), key: editor.row, id: "seq.editor.minus", label: AX.fewer, fire: { onAction(.barsStep(-1, held: $0)) }) { Image(systemName: "minus").font(.system(size: 13, weight: .heavy)) }, L.minus)
                place(Text(FourfoldSeqEditorText.value(sel?.bars)).font(mono(E.valueText)).foregroundColor(Color(hex: FourfoldStyle.value)).lineLimit(1).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .ignore).accessibilityLabel(AX.bars).accessibilityValue(sel.map { FourfoldSeqPlayAX.bars($0.bars) } ?? "none").accessibilityIdentifier("seq.editor.bars"), L.value)
                place(FourfoldSeqRepeatTap(enabled: can.edit, opacity: D.control(can, enabled: can.edit), key: editor.row, id: "seq.editor.plus", label: AX.more, fire: { onAction(.barsStep(1, held: $0)) }) { Image(systemName: "plus").font(.system(size: 13, weight: .heavy)) }, L.plus)
                place(part(id: "seq.editor.double", label: AX.double, enabled: can.edit, opacity: D.control(can, enabled: can.edit)) { Text(FourfoldSeqEditorText.double).font(mono(E.buttonText)) } tap: { onAction(.barsDouble) }, L.double)
            }
            .opacity(D.line(can))
            Group {
                place(tile(id: "seq.editor.next", label: AX.next, value: AX.nextValue(editor.row, state, choosing: editor.choosingNext), on: editor.choosingNext, enabled: can.edit, opacity: D.control(can, enabled: can.edit)) { nextFace(sel) } tap: { onAction(.nextMode) }, L.next)
                place(tile(id: "seq.editor.insert", label: AX.insert, value: "", on: false, enabled: can.insert, opacity: D.control(can, enabled: can.insert)) { Image(systemName: "plus.rectangle").font(.system(size: 15, weight: .bold)) } tap: { onAction(.insertRow) }, L.insert)
                place(tile(id: "seq.editor.remove", label: AX.remove(editor.row), value: "", on: false, enabled: can.remove, opacity: D.control(can, enabled: can.remove)) { Image(systemName: "minus.rectangle").font(.system(size: 15, weight: .bold)) } tap: { onAction(.removeRow) }, L.remove)
                place(tile(id: "seq.editor.clear", label: AX.clear(editor.row), value: "", on: false, enabled: can.edit, opacity: D.control(can, enabled: can.edit)) { Image(systemName: "xmark").font(.system(size: 13, weight: .heavy)) } tap: { onAction(.clearRow) }, L.clear)
            }
            .opacity(D.line(can))
            // ── the sixteen rows
            ForEach(0..<fourfoldSeqBoxCount, id: \.self) { i in
                place(FourfoldSeqEditorRow(index: i, state: state, size: L.rows[i].size, selected: editor.row == i, dashed: editor.choosingNext && editor.row != i, enabled: can.rows,
                                           laneColours: laneColours, barBeats: barBeats, beatAt: beatAt) { onAction(.rowTap(i)) }, L.rows[i])
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seq.editor")
    }
    private func place<V: View>(_ v: V, _ r: CGRect) -> some View { v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
    /// A switch-look tile: the control tone, or the selected look when on. Dimmed, it does nothing.
    private func tile<Face: View>(id: String, label: String, value: String, on: Bool, enabled: Bool, opacity: Double? = nil, @ViewBuilder face: () -> Face, tap: @escaping () -> Void) -> some View {
        face().foregroundColor(Color(hex: FourfoldSelect.switchInk(on))).lineLimit(1).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(on))).fourfoldLip())
            .opacity(opacity ?? (enabled ? 1 : D.off))                                         // a row-line control is given its dim: the line is dimmed once (`FourfoldSeqEditorDim`)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { tap() } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
            .disabled(!enabled)                                                                // VoiceOver reads a control that will do nothing as dimmed
    }
    /// One part of the bars tile (the tile itself is drawn once, behind its five parts).
    private func part<Face: View>(id: String, label: String, enabled: Bool, opacity: Double, @ViewBuilder face: () -> Face, tap: @escaping () -> Void) -> some View {
        face().foregroundColor(Color(hex: FourfoldStyle.label)).lineLimit(1).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(opacity)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { tap() } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
            .disabled(!enabled)
    }
    /// §2.7's words: nothing for the following row (a chevron on the button), "→ 3" for a jump, "LOOP" for itself.
    @ViewBuilder private func nextFace(_ sel: FourfoldSeqBoxLook?) -> some View {
        if let i = editor.row, let b = sel {
            let n = FourfoldSeqText.next(box: i, b.next)
            if n == .following { Image(systemName: "chevron.right").font(.system(size: 11, weight: .heavy)) } else { Text(FourfoldSeqEditorText.next(n)).font(mono(E.buttonText)) }
        } else { Text("–").font(mono(E.buttonText)) }
    }
}

/// §2.6: minus and plus — a press steps once; held, it repeats after 400 ms every 80 ms (the KIT tab's selector and the FILL POOL chevrons do the same). `fire(true)` = a repeat of the same hold.
private struct FourfoldSeqRepeatTap<Face: View>: View {
    let enabled: Bool
    let opacity: Double
    /// What the hold is stepping (the selected row): when it changes under a held finger the hold is over — it never steps another row.
    let key: Int?
    let id: String, label: String
    let fire: (Bool) -> Void
    @ViewBuilder let face: () -> Face
    @State private var task: Task<Void, Never>? = nil
    @State private var spent = false                                    // this touch was stopped (its row went, or the control dimmed): it steps nothing more
    @GestureState private var down = false                              // review 2026-12-20: a touch the system takes away ends the hold too (it never reaches `onEnded`)
    private func stop() { task?.cancel(); task = nil }
    var body: some View {
        face().foregroundColor(Color(hex: FourfoldStyle.label)).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(opacity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($down) { _, d, _ in d = true }
                .onChanged { _ in
                    guard enabled, task == nil, !spent else { return }
                    fire(false)
                    task = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        while !Task.isCancelled { fire(true); try? await Task.sleep(nanoseconds: 80_000_000) }
                    }
                }
                .onEnded { _ in stop(); spent = false })
            .onChange(of: down) { d in if !d { stop(); spent = false } }
            .onChange(of: enabled) { e in if !e { stop(); spent = down } }
            .onChange(of: key) { _ in stop(); spent = down }
            .onDisappear { stop() }
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isButton)
            .accessibilityAction { if enabled { fire(false) } }
            .accessibilityIdentifier(id)
            .disabled(!enabled)
    }
}

/// §2.7, §2.8: one row of the sequence.
private struct FourfoldSeqEditorRow: View {
    let index: Int
    let state: FourfoldSeqTabState
    let size: CGSize
    let selected: Bool, dashed: Bool, enabled: Bool
    let laneColours: [Color]
    let barBeats: Double
    let beatAt: (Date) -> Double
    let onTap: () -> Void
    @Environment(\.fourfoldViewAppeared) private var onScreen

    private var look: FourfoldSeqBoxLook { state.boxes[index] }
    private var recording: Bool { state.rec?.writing == index }
    private var playing: FourfoldSeqWalk.Position? { state.playing?.box == index && !recording ? state.playing : nil }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8), live = playing != nil
        let ink = Color(hex: live ? FourfoldStyle.selectedInk : FourfoldStyle.value), muted = live ? Color(hex: FourfoldStyle.selectedInk).opacity(0.62) : Color(hex: FourfoldStyle.key)
        ZStack(alignment: .topLeading) {
            if live { shape.fill(Color(hex: FourfoldStyle.selectedFill)) }
            else if look.filled { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }
            else { shape.strokeBorder(Color(hex: G.staticMark), lineWidth: 1) }
            let num = E.rowNumber(in: size)
            Text("\(index + 1)").font(.system(size: E.numberSize, weight: .heavy)).foregroundColor(muted).fixedSize().frame(width: num.width, height: num.height).offset(x: num.minX, y: num.minY)
            if look.filled { contents(ink: ink, muted: muted) }
            if dashed { shape.strokeBorder(Color(hex: FourfoldStyle.key), style: StrokeStyle(lineWidth: 2, dash: [5, 4])) }
            if selected { shape.strokeBorder(ink, lineWidth: 2) }
            if recording { shape.strokeBorder(Color(hex: FourfoldStyle.tapeDot), lineWidth: 2) }
            if let p = playing {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                    Rectangle().fill(Color(hex: FourfoldStyle.selectedInk))
                        .frame(width: size.width * CGFloat(fourfoldSeqPassProgress(start: p.startBar, bars: look.bars, beat: beatAt(tl.date), barBeats: barBeats)), height: E.progressH)
                        .frame(width: size.width, height: size.height, alignment: .bottomLeading)
                }
                .clipShape(shape).allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AX.row(index)).accessibilityValue(AX.rowValue(index, state, selected: selected ? index : nil)).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("seq.row.\(index + 1)")
    }
    @ViewBuilder private func contents(ink: Color, muted: Color) -> some View {
        let block = E.rowBlock(in: size), map = E.rowMap(in: size), thumb = E.rowThumb(in: size)
        let bars = "\(look.bars)", num = E.rowBars(bars, in: size), word = E.rowBarsWord(after: num)
        let next = FourfoldSeqEditorText.next(FourfoldSeqText.next(box: index, look.next)), nx = E.rowNext(next, in: size)
        RoundedRectangle(cornerRadius: E.blockRadius).fill(Color(hex: G.ground)).frame(width: block.width, height: block.height).offset(x: block.minX, y: block.minY)
        Canvas { ctx, _ in                                                                     // the painter only fills what the layout returns
            for (i, r) in G.mapSquares(map).enumerated() { ctx.fill(Path(roundedRect: r, cornerRadius: 0.75), with: .color(Color(hex: look.slotFilled && i == look.scene ? FourfoldStyle.value : G.staticMark))) }
            guard look.slotFilled else { return }                                              // a row whose scene slot is empty has no thumbnail
            let m = FourfoldSceneThumbMetrics.large
            for k in fourfoldSceneThumbMarks(look.lanes, in: thumb, metrics: m) {
                let c = k.kind == .track ? Color(hex: FourfoldScenesLayout.thumbTrack) : laneColours[k.lane % max(1, laneColours.count)]
                ctx.fill(k.kind == .dot ? Path(ellipseIn: k.rect) : Path(roundedRect: k.rect, cornerRadius: min(m.radius, k.rect.width / 2)), with: .color(c))
            }
        }
        .frame(width: size.width, height: size.height).allowsHitTesting(false)
        Text(bars).font(mono(E.barsSize)).foregroundColor(recording ? Color(hex: FourfoldStyle.tapeDot) : ink).fixedSize().frame(width: num.width, height: num.height, alignment: .leading).offset(x: num.minX, y: num.minY)
        Text(FourfoldSeqEditorText.bar).font(mono(E.small)).foregroundColor(muted).fixedSize().frame(width: word.width, height: word.height, alignment: .leading).offset(x: word.minX, y: word.minY)
        if !next.isEmpty { Text(next).font(mono(E.nextSize)).foregroundColor(ink).fixedSize().frame(width: nx.width, height: nx.height, alignment: .trailing).offset(x: nx.minX, y: nx.minY) }
    }
}

/// §2.4: the whole sequence by length.
private struct FourfoldSeqRibbonView: View {
    let state: FourfoldSeqTabState
    let selected: Int?
    let size: CGSize
    let enabled: Bool
    let barBeats: Double
    let beatAt: (Date) -> Double
    let onTap: (Int) -> Void
    @Environment(\.fourfoldViewAppeared) private var onScreen

    var body: some View {
        let filled = (0..<fourfoldSeqBoxCount).filter { state.boxes[$0].filled }.map { (row: $0, bars: state.boxes[$0].bars) }
        let blocks = FourfoldSeqRibbon.blocks(filled, width: size.width)
        ZStack(alignment: .topLeading) {
            if blocks.isEmpty { RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: G.staticMark), lineWidth: 1).accessibilityHidden(true) }
            ForEach(blocks, id: \.row) { b in block(b).frame(width: b.width, height: size.height).offset(x: b.x) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    @ViewBuilder private func block(_ b: FourfoldSeqRibbon.Block) -> some View {
        let look = state.boxes[b.row], recording = state.rec?.writing == b.row, playing = state.playing?.box == b.row && !recording ? state.playing : nil
        let shape = RoundedRectangle(cornerRadius: 5), ink = Color(hex: playing != nil ? FourfoldStyle.selectedInk : FourfoldStyle.value)
        let mark = FourfoldSeqRibbon.mark(row: b.row, next: look.next)
        ZStack {
            if playing != nil { shape.fill(Color(hex: FourfoldStyle.selectedFill)) } else { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }
            HStack(spacing: FourfoldSeqRibbon.markGap) {
                Text("\(b.row + 1)").font(mono(FourfoldSeqRibbon.text)).foregroundColor(ink).fixedSize()
                if FourfoldSeqRibbon.markFits(mark, row: b.row, width: b.width) { Text(mark).font(mono(FourfoldSeqRibbon.text)).foregroundColor(ink.opacity(0.7)).fixedSize() }
            }
            if selected == b.row { shape.strokeBorder(ink, lineWidth: 2) }
            if recording { shape.strokeBorder(Color(hex: FourfoldStyle.tapeDot), lineWidth: 2) }
            if let p = playing {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                    Rectangle().fill(Color(hex: FourfoldStyle.selectedInk))
                        .frame(width: b.width * CGFloat(fourfoldSeqPassProgress(start: p.startBar, bars: look.bars, beat: beatAt(tl.date), barBeats: barBeats)), height: 3)
                        .frame(width: b.width, height: size.height, alignment: .bottomLeading)
                }
                .clipShape(shape).allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap(b.row) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(AX.block(b.row)).accessibilityAddTraits(selected == b.row ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("seq.ribbon.\(b.row + 1)")
    }
}

/// §3.2: while a row is selected in the editor the SCENES tab's settings row is this bar — the selected look, "ROW 5" at the left, a cross at the right with a 44-wide target.
struct FourfoldScenePickerBar: View {
    let row: Int
    let onClose: () -> Void
    var body: some View {
        let ink = Color(hex: FourfoldStyle.selectedInk)
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.selectedFill))
            HStack(spacing: 0) {
                Text(FourfoldSeqEditorText.chip(row)).font(mono(FourfoldScenesLayout.settingText)).foregroundColor(ink).fixedSize().padding(.leading, 10)
                    .accessibilityLabel(AX.picker(row)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("scenes.picker")
                Spacer(minLength: 0)
                Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)).foregroundColor(ink)
                    .frame(width: FourfoldScenesLayout.recW).frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onClose)
                    .accessibilityElement(children: .ignore).accessibilityLabel(AX.pickerClose).accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("scenes.picker.close")
            }
        }
    }
}

/// Tells the page when a value changes (never on appear) — a view of nothing, so the page body carries no more state.
struct FourfoldChangeReporter<V: Equatable>: View {
    let value: V
    let onChange: (V) -> Void
    var body: some View { Color.clear.onChange(of: value) { onChange($0) } }
}

/// §3.2: the previewed slot pulses — opacity 1 to 0.3 and back in 0.7 s. Under Reduce Motion it is steady, and the slot carries a 2 pt ring instead.
struct FourfoldScenePulse: ViewModifier {
    let on: Bool
    let reduceMotion: Bool
    @Environment(\.fourfoldViewAppeared) private var onScreen
    func body(content: Content) -> some View {
        // Review 2026-12-20: ONE structure whether it pulses or not. An `if` here gave the slot a new identity when a preview landed or ended, which threw away a touch in flight (a second tap that
        // straddled the bar line never set the row) and VoiceOver's focus.
        let pulsing = on && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !pulsing || !onScreen)) { tl in
            content.opacity(pulsing ? 0.65 + 0.35 * cos(tl.date.timeIntervalSinceReferenceDate * 2 * .pi / 0.7) : 1)
        }
    }
}
