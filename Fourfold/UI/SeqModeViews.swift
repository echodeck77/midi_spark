//  SeqModeViews.swift
//  SEQ MODE (Docs/ferry-seq-mode.md, amendment 1) §3, §4 — the editor over the lane cards (a scrolling row list beside a row inspector) and the SCENES grid that stands in the riff panel's place while
//  it is open. They paint `Engine/SeqModeLayout.swift` and report taps: every frame, word and decision is there. DEV BUILDS ONLY.

import SwiftUI

private func heavy(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
private func medium(_ size: CGFloat) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
private typealias M = FourfoldSeqModeLayout
private typealias T = FourfoldSeqModeText
private typealias AX = FourfoldSeqModeAX
private typealias G = FourfoldSeqLayout
private let seqText = Color(hex: FourfoldStyle.value), seqKey = Color(hex: FourfoldStyle.key), seqControl = Color(hex: FourfoldStyle.control), seqCard = Color(hex: FourfoldStyle.card)
private let seqRed = Color(hex: FourfoldStyle.tapeDot), seqGround = Color(hex: G.ground), seqMark = Color(hex: G.staticMark), seqMuted = Color(hex: 0x5C626C)
private func blinkOn(_ d: Date) -> Bool { d.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.45) < 0.225 }
private func place<V: View>(_ v: V, _ r: CGRect) -> some View { v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }

// MARK: - §3 the editor

struct FourfoldSeqModeEditor: View {
    let state: FourfoldSeqTabState
    let editor: FourfoldSeqEditorState
    let size: CGSize
    let laneColours: [Color]
    /// The header's PLAY masters — RIFF, STACK, DRUM, KIT: a part under an off master shows the card's "held by the header" look (amendment 1 A2).
    let masters: [Bool]
    let barBeats: Double
    let reduceMotion: Bool
    let beatAt: (Date) -> Double
    let onAction: (FourfoldSeqAction) -> Void

    var body: some View {
        let L = FourfoldSeqModeLayout(size: size), can = fourfoldSeqModeCan(editor, state)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: M.radius).fill(seqCard)
                .contentShape(Rectangle()).onTapGesture { }                                    // the page takes every touch in the lane cards' place, as HARMONY does
                .accessibilityHidden(true)
            place(Image(systemName: "chevron.left").font(.system(size: 15, weight: .heavy)).foregroundColor(seqText)
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()).onTapGesture { onAction(.editorClose) }
                .accessibilityElement(children: .ignore).accessibilityLabel(AX.back).accessibilityAddTraits(.isButton).accessibilityIdentifier("seq.editor.back"), L.back)
            place(Text(T.title).font(heavy(M.titleSize)).foregroundColor(seqText).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader), L.title)
            place(FourfoldSeqModeRibbonView(state: state, selected: editor.row, size: L.ribbon.size, enabled: can.rows, barBeats: barBeats, beatAt: beatAt) { onAction(.ribbonTap($0)) }, L.ribbon)
            place(FourfoldSeqModeList(state: state, editor: editor, size: L.list.size, enabled: can.rows, laneColours: laneColours, barBeats: barBeats, beatAt: beatAt) { onAction(.rowTap($0)) }, L.list)
            place(Rectangle().fill(seqControl).accessibilityHidden(true), L.rule)
            FourfoldSeqModeInspector(state: state, editor: editor, layout: L, can: can, laneColours: laneColours, masters: masters, onAction: onAction)
                .opacity(state.rec != nil ? FourfoldSeqModeDim.take : 1)                       // §3.10: during a take the whole inspector draws at 30% and is inert
                .allowsHitTesting(can.inspector)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seq.editor")
    }
}

// MARK: §3.2 the ribbon

private struct FourfoldSeqModeRibbonView: View {
    let state: FourfoldSeqTabState
    let selected: Int?
    let size: CGSize
    let enabled: Bool
    let barBeats: Double
    let beatAt: (Date) -> Double
    let onTap: (Int) -> Void
    @Environment(\.fourfoldViewAppeared) private var onScreen
    private typealias R = FourfoldSeqModeRibbon

    var body: some View {
        let filled = (0..<fourfoldSeqBoxCount).filter { state.boxes[$0].filled }.map { (row: $0, bars: state.boxes[$0].bars) }
        let segs = R.segments(filled, width: size.width)
        ZStack(alignment: .topLeading) {
            ForEach(segs, id: \.row) { s in segment(s).frame(width: s.width, height: size.height).offset(x: s.x) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain).accessibilityLabel(AX.ribbon)
    }
    @ViewBuilder private func segment(_ s: FourfoldSeqRibbon.Block) -> some View {
        let look = state.boxes[s.row], recording = state.rec?.writing == s.row, playing = state.playing?.box == s.row && !recording ? state.playing : nil
        let lit = playing != nil || selected == s.row
        let mark = R.mark(row: s.row, next: look.next), d = R.digits(width: s.width, height: size.height), bar = R.bar(width: s.width, height: size.height)
        ZStack(alignment: .topLeading) {
            place(HStack(spacing: 2) {
                Text(T.digits(s.row)).font(lit ? heavy(R.text) : medium(R.text)).foregroundColor(lit ? seqText : seqKey).fixedSize()
                if R.markFits(mark, width: s.width) { Text(mark).font(medium(R.text)).foregroundColor(seqKey).fixedSize() }
            }.frame(maxWidth: .infinity, maxHeight: .infinity), d)
            place(RoundedRectangle(cornerRadius: R.barRadius).fill(recording ? seqRed : seqMark), bar)
            if let p = playing {
                place(TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                    Rectangle().fill(seqText)
                        .frame(width: s.width * CGFloat(fourfoldSeqPassProgress(start: p.startBar, bars: look.bars, beat: beatAt(tl.date), barBeats: barBeats)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }.clipShape(RoundedRectangle(cornerRadius: R.barRadius)).allowsHitTesting(false), bar)
            }
            if selected == s.row { place(RoundedRectangle(cornerRadius: R.barRadius + 2).strokeBorder(seqText, lineWidth: R.ring), bar.insetBy(dx: -2.5, dy: -2.5)) }
        }
        .frame(width: s.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap(s.row) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(AX.segment(s.row)).accessibilityAddTraits(selected == s.row ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("seq.ribbon.\(s.row + 1)")
        .disabled(!enabled)
    }
}

// MARK: §3.4 the row list

/// Sixteen rows, always, in a list that scrolls. Rows only select. The list moves on its own only to bring a row fully into view when the page asks (a ribbon tap, the move after a scene is set,
/// a take's new row) — never while it is being touched or is still moving (held until it is at rest), and never to follow playback.
private struct FourfoldSeqModeList: View {
    let state: FourfoldSeqTabState
    let editor: FourfoldSeqEditorState
    let size: CGSize
    let enabled: Bool
    let laneColours: [Color]
    let barBeats: Double
    let beatAt: (Date) -> Double
    let onTap: (Int) -> Void
    @State private var busy = false                                     // a finger is on the list, or it is still moving
    @State private var waiting: Int? = nil

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(0..<fourfoldSeqBoxCount, id: \.self) { i in
                        FourfoldSeqModeRow(index: i, state: state, selected: editor.row == i, dashed: editor.choosingNext && editor.row != nil && editor.row != i, enabled: enabled,
                                           laneColours: laneColours, barBeats: barBeats, beatAt: beatAt) { onTap(i) }
                            .frame(width: M.listW, height: M.rowH)
                            .id(i)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: M.fadeH).allowsHitTesting(false).accessibilityHidden(true) }   // review 2026-12-21: the fade's 28 pt are an inset of the list — rows still show under it, a row brought into view rests above it, and row 16 can come clear of it
            .modifier(FourfoldSeqScrollBusy(busy: $busy))
            // Review 2026-12-21: the request is read from the closure's value. `onChange`'s one-value form runs the closure of the body BEFORE the change, so `editor.reveal` read there was the previous request.
            .onChange(of: [editor.revealTick, editor.reveal ?? -1]) { v in if v[1] >= 0 { show(v[1], proxy) } }
            .onChange(of: state.rec?.writing) { w in if let w { show(w, proxy) } }               // §3.10: during a take the list follows the row being written
            .onChange(of: busy) { b in if !b, let r = waiting { waiting = nil; move(r, proxy) } }
            .onAppear { if let w = state.rec?.writing { DispatchQueue.main.async { proxy.scrollTo(w) } } }   // review 2026-12-21: opened in the middle of a take, the list starts at the row being written
        }
        .frame(width: size.width, height: size.height)
        .overlay(LinearGradient(colors: [seqCard.opacity(0), seqCard], startPoint: .top, endPoint: .bottom).frame(height: M.fadeH).allowsHitTesting(false).accessibilityHidden(true), alignment: .bottom)   // the bottom 28 fade to the card
        .accessibilityIdentifier("seq.list")
    }
    private func show(_ row: Int, _ proxy: ScrollViewProxy) { if busy { waiting = row } else { move(row, proxy) } }
    /// No anchor: the least movement that brings the row fully into view — and clear of the bottom fade (review 2026-12-21: a row brought up from below stopped half under it).
    private func move(_ row: Int, _ proxy: ScrollViewProxy) { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(row) } }
}
/// Is the list being touched or still moving? (iOS 18 says; before it nothing does, and a row is shown at once.)
private struct FourfoldSeqScrollBusy: ViewModifier {
    @Binding var busy: Bool
    func body(content: Content) -> some View {
        // Review 2026-12-21: only the FINGER's phases are "busy". The list's own move reports `.animating`, and one that had nowhere to go (its row already in view) never reports `.idle` after it —
        // read as busy, that held every later request for good.
        if #available(iOS 18.0, *) { content.onScrollPhaseChange { _, phase in busy = phase == .tracking || phase == .interacting || phase == .decelerating } } else { content }
    }
}

private struct FourfoldSeqModeRow: View {
    let index: Int
    let state: FourfoldSeqTabState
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
        let lit = playing != nil || selected, edge = recording ? seqRed : seqText, d = M.rowDigitsRect()
        ZStack(alignment: .topLeading) {
            if selected { FourfoldLeadingRounded(radius: M.bandRadius).fill(seqControl) }        // the band runs to the hairline, so it reads as joined to the inspector
            Rectangle().fill(seqControl).frame(height: M.hairline).frame(maxHeight: .infinity, alignment: .top)
            if playing != nil || recording { Rectangle().fill(edge).frame(width: M.edgeW).frame(maxWidth: .infinity, alignment: .leading) }
            Text(T.digits(index)).font(lit || recording ? heavy(M.digitsSize) : medium(M.digitsSize)).foregroundColor(recording ? seqRed : (lit ? seqText : seqKey))
                .opacity(look.filled ? 1 : 0.5).fixedSize()
                .frame(width: d.width - 4, height: d.height, alignment: .trailing)
            if look.filled { contents }
            if dashed { RoundedRectangle(cornerRadius: 6).strokeBorder(seqKey, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).padding(2) }
            if let p = playing {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                    Rectangle().fill(seqText)
                        .frame(width: M.listW * CGFloat(fourfoldSeqPassProgress(start: p.startBar, bars: look.bars, beat: beatAt(tl.date), barBeats: barBeats)), height: M.progressH)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(width: M.listW, height: M.rowH, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AX.row(index)).accessibilityValue(AX.rowValue(index, state)).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("seq.row.\(index + 1)")
    }
    @ViewBuilder private var contents: some View {
        let next = fourfoldSeqModeNext(index, state).listText, bars = "\(look.bars)", len = M.rowLength(bars, hasNext: !next.isEmpty)
        Canvas { ctx, _ in                                                                     // the painter only fills what the layout returns
            for (i, r) in M.rowMapSquares().enumerated() { ctx.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(look.slotFilled && i == look.scene ? seqText : seqMark)) }
            guard look.slotFilled else { return }                                              // a row whose scene slot is empty has no thumbnail
            let m = FourfoldSceneThumbMetrics.seqMode
            for k in fourfoldSceneThumbMarks(look.lanes, in: M.rowThumb(), metrics: m) {       // drawn straight on the row: ground-tone tracks, no chip
                let c = k.kind == .track ? seqGround : laneColours[k.lane % max(1, laneColours.count)]
                ctx.fill(k.kind == .dot ? Path(ellipseIn: k.rect) : Path(roundedRect: k.rect, cornerRadius: min(m.radius, k.rect.width / 2)), with: .color(c))
            }
        }
        .frame(width: M.listW, height: M.rowH).allowsHitTesting(false)
        place(Text(bars).font(heavy(M.lengthSize)).foregroundColor(recording ? seqRed : seqText).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing), len.number)
        place(Text(T.bar).font(medium(M.keySize)).foregroundColor(seqKey).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing), len.word)
        if !next.isEmpty { place(Text(next).font(medium(M.nextSize)).foregroundColor(seqKey).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing), M.rowNext(next, bars: bars)) }
    }
}
/// A rectangle whose leading corners are rounded (the selected row's band).
private struct FourfoldLeadingRounded: Shape {
    let radius: CGFloat
    func path(in r: CGRect) -> Path {
        let k = min(radius, r.height / 2, r.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + k, y: r.minY))
        p.addArc(center: CGPoint(x: r.minX + k, y: r.minY + k), radius: k, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - k))
        p.addArc(center: CGPoint(x: r.minX + k, y: r.maxY - k), radius: k, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath()
        return p
    }
}

// MARK: §3.5–§3.9 the inspector

private struct FourfoldSeqModeInspector: View {
    let state: FourfoldSeqTabState
    let editor: FourfoldSeqEditorState
    let layout: FourfoldSeqModeLayout
    let can: FourfoldSeqModeCan
    let laneColours: [Color]
    let masters: [Bool]
    let onAction: (FourfoldSeqAction) -> Void

    private var sel: FourfoldSeqBoxLook? { editor.row.flatMap { state.boxes[$0].filled ? state.boxes[$0] : nil } }
    /// During a take the whole inspector is dimmed ONCE, by its owner (§3.10): nothing inside it dims again.
    private var take: Bool { state.rec != nil }
    var body: some View {
        let L = layout
        ZStack(alignment: .topLeading) {
            line1(L)
            fields(L)
            Group { ForEach(0..<4, id: \.self) { lane in strip(lane, L) } }
                .opacity(can.lanes || take ? 1 : FourfoldSeqModeDim.lanes)                       // §3.10: with no row selected, or an empty row, the lanes block draws at 40% and is inert
                .allowsHitTesting(can.lanes)
        }
        .frame(width: L.inspector.maxX, height: L.inspector.maxY, alignment: .topLeading)
    }
    @ViewBuilder private func line1(_ L: FourfoldSeqModeLayout) -> some View {
        place(Text(T.row).font(medium(M.keySize)).foregroundColor(seqKey).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).accessibilityHidden(true), L.rowKey)
        place(Text(editor.row.map(T.digits) ?? T.noRow).font(heavy(M.bigDigits)).foregroundColor(editor.row == nil ? seqKey : seqText).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore).accessibilityLabel(AX.selected).accessibilityValue(AX.selectedValue(editor.row)).accessibilityIdentifier("seq.editor.row"), L.rowDigits)
        place(icon("play.fill", id: "seq.editor.play", label: AX.playFrom(editor.row), enabled: can.play) { onAction(.playFrom) }, L.playFrom)
        place(icon("plus.rectangle", id: "seq.editor.insert", label: AX.insert, enabled: can.insert) { onAction(.insertRow) }, L.insert)
        place(icon("minus.rectangle", id: "seq.editor.remove", label: AX.remove, enabled: can.remove) { onAction(.removeRow) }, L.remove)
        place(icon("xmark", id: "seq.editor.clear", label: AX.clear, enabled: can.edit) { onAction(.clearRow) }, L.clear)
    }
    /// §3.5: an icon button, 44 × 44, no fill. Dimmed, it does nothing.
    private func icon(_ name: String, id: String, label: String, enabled: Bool, tap: @escaping () -> Void) -> some View {
        Image(systemName: name).font(.system(size: 15, weight: .bold)).foregroundColor(seqText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(enabled || take ? 1 : FourfoldSeqModeDim.off)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { tap() } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
            .disabled(!enabled)
    }
    @ViewBuilder private func fields(_ L: FourfoldSeqModeLayout) -> some View {
        let dim = can.edit || take ? 1.0 : FourfoldSeqModeDim.off, choosing = editor.choosingNext
        place(Text(T.length).font(medium(M.keySize)).foregroundColor(seqKey).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).accessibilityHidden(true), L.lengthKey)
        place(RoundedRectangle(cornerRadius: M.pillH / 2).fill(seqControl).accessibilityHidden(true), L.lengthPill)
        Group {
            place(word(T.half, id: "seq.editor.half", label: AX.halve, enabled: can.edit) { onAction(.barsHalve) }, L.half)
            place(FourfoldSeqRepeatTap(enabled: can.edit, opacity: 1, key: editor.row, id: "seq.editor.minus", label: FourfoldSeqEditorAX.fewer, fire: { onAction(.barsStep(-1, held: $0)) }) { Image(systemName: "minus").font(.system(size: 13, weight: .heavy)) }, L.minus)
            place(HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(sel.map { "\($0.bars)" } ?? "–").font(heavy(M.lengthSize)).foregroundColor(seqText).fixedSize()
                Text(T.bar).font(medium(M.keySize)).foregroundColor(seqKey).fixedSize()
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .ignore).accessibilityLabel(AX.length).accessibilityValue(sel.map { FourfoldSeqPlayAX.bars($0.bars) } ?? "none").accessibilityIdentifier("seq.editor.bars")
                .accessibilityAdjustableAction { d in                                          // §8.2: "Length", adjustable, with the actions "Halve" and "Double"
                    guard can.edit else { return }
                    switch d { case .increment: onAction(.barsStep(1, held: false)); case .decrement: onAction(.barsStep(-1, held: false)); @unknown default: break }
                }
                .accessibilityAction(named: AX.halve) { if can.edit { onAction(.barsHalve) } }
                .accessibilityAction(named: AX.double) { if can.edit { onAction(.barsDouble) } }, L.value)
            place(FourfoldSeqRepeatTap(enabled: can.edit, opacity: 1, key: editor.row, id: "seq.editor.plus", label: FourfoldSeqEditorAX.more, fire: { onAction(.barsStep(1, held: $0)) }) { Image(systemName: "plus").font(.system(size: 13, weight: .heavy)) }, L.plus)
            place(word(T.double, id: "seq.editor.double", label: AX.double, enabled: can.edit) { onAction(.barsDouble) }, L.double)
        }
        .opacity(dim)
        place(Text(T.next).font(medium(M.keySize)).foregroundColor(seqKey).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).accessibilityHidden(true), L.nextKey)
        place(Text(editor.row.flatMap { state.boxes[$0].filled ? fourfoldSeqModeNext($0, state).pillText : nil } ?? T.noRow).font(heavy(13))
            .foregroundColor(Color(hex: choosing ? FourfoldStyle.selectedInk : FourfoldStyle.value)).lineLimit(1).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: M.pillH / 2).fill(Color(hex: choosing ? FourfoldStyle.selectedFill : FourfoldStyle.control)))   // the selected look while choosing
            .opacity(dim)
            .contentShape(Rectangle())
            .onTapGesture { if can.edit { onAction(.nextMode) } }
            .accessibilityElement(children: .ignore).accessibilityLabel(AX.next).accessibilityValue(AX.nextValue(editor.row, state, choosing: choosing)).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("seq.editor.next")
            .disabled(!can.edit), L.nextPill)
    }
    private func word(_ text: String, id: String, label: String, enabled: Bool, tap: @escaping () -> Void) -> some View {
        Text(text).font(heavy(12)).foregroundColor(Color(hex: FourfoldStyle.label)).lineLimit(1).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { tap() } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
            .disabled(!enabled)
    }
    /// §3.7: one lane — a hairline above, its rail, the FROM button's place, and its two part lines.
    @ViewBuilder private func strip(_ lane: Int, _ L: FourfoldSeqModeLayout) -> some View {
        let colour = laneColours[lane % max(1, laneColours.count)], s = L.strips[lane]
        place(Rectangle().fill(seqControl).accessibilityHidden(true), CGRect(x: s.minX, y: s.minY, width: s.width, height: M.hairline))
        place(RoundedRectangle(cornerRadius: M.railW / 2).fill(colour).accessibilityHidden(true), L.rails[lane])
        place(FourfoldSeqModeFrom(lane: lane, look: sel, choosing: editor.choosingFrom == lane, enabled: can.lanes) { onAction(.fromTap(lane)) }, L.froms[lane])
        ForEach(0..<2, id: \.self) { second in
            let part = 2 * lane + second, p = sel?.parts[part] ?? FourfoldSeqPartLook()
            let master = masters.indices.contains((p.drum ? 2 : 0) + second) ? masters[(p.drum ? 2 : 0) + second] : true
            place(FourfoldSeqModePlay(part: part, look: p, shown: sel != nil, colour: colour, held: p.plays && !master) { onAction(.partPlay(part)) }, L.plays[part])
            ZStack(alignment: .topLeading) {                                                       // §8.3: the part's four tokens are one group, "Lane 1 riff outputs"
                ForEach(0..<4, id: \.self) { o in
                    place(FourfoldSeqModeToken(part: part, output: o, look: p, muted: sel?.muted[o] ?? false, colour: colour, enabled: can.lanes) { onAction(.partOut(part: part, output: o)) }, L.tokens[part][o])
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .contain).accessibilityLabel(AX.outputs(part: part, drum: p.drum))
        }
    }
}

/// §3.8: a part's PLAY button — a pill 38 tall in the 44-tall line: a lamp, "PLAY" over the part's name, then the part's density bar.
private struct FourfoldSeqModePlay: View {
    let part: Int
    let look: FourfoldSeqPartLook
    /// A filled row is selected (otherwise the button is a placeholder, drawn off).
    let shown: Bool
    let colour: Color
    let held: Bool
    let onTap: () -> Void
    var body: some View {
        let second = part % 2 == 1, on = shown && look.plays, can = !shown || look.can
        let pill = RoundedRectangle(cornerRadius: M.playPillH / 2)
        HStack(spacing: 8) {
            ZStack {                                                                           // the lamp: lit in the lane's colour with a soft glow; hollow when off; none when there is nothing to play (A2)
                if on { Circle().fill(colour).shadow(color: colour.opacity(0.7), radius: 3) } else if can { Circle().strokeBorder(seqMuted, lineWidth: 1.5) }
            }
            .frame(width: M.lamp, height: M.lamp)
            VStack(alignment: .leading, spacing: 0) {
                Text(T.play).font(medium(M.playKey)).foregroundColor(seqKey).fixedSize()
                Text(T.part(drum: look.drum, second: second)).font(heavy(M.partName)).foregroundColor(on ? seqText : seqKey).fixedSize()
            }
            Canvas { ctx, sz in                                                                // the density bar, in the thumbnail's texture for this part, on a ground-tone track
                let y = (sz.height - M.densityH) / 2
                ctx.fill(Path(roundedRect: CGRect(x: 0, y: y, width: sz.width, height: M.densityH), cornerRadius: M.densityH / 2), with: .color(seqGround))
                guard on else { return }                                                       // off: the bar is empty
                for k in fourfoldSeqDensityMarks(look, second: second, width: sz.width) {
                    let r = k.rect.offsetBy(dx: 0, dy: y)
                    ctx.fill(k.kind == .dot ? Path(ellipseIn: r) : Path(roundedRect: r, cornerRadius: min(M.densityH / 2, r.width / 2)), with: .color(colour))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, M.playInset)
        .frame(maxWidth: .infinity).frame(height: M.playPillH)
        .background(Group { if on { pill.fill(seqControl) } else { pill.strokeBorder(seqMuted, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) } })
        .opacity(can ? (held ? 0.4 : 1) : 0.42)                                                // the app's inert dim; under an off header master the on look fades, as the card's button does
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.trailing, 6)
        .contentShape(Rectangle())
        .onTapGesture { if shown && look.can { onTap() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AX.play(part: part, drum: look.drum)).accessibilityValue(AX.onOff(on, held: held)).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("seq.play.\(part + 1)")
        .disabled(!(shown && look.can))
    }
}
/// §6.2: a lane's FROM button — the source's slot map (the row's own scene when the lane has none) over the key FROM. With a FROM set it takes the selected look; while its source is being
/// chosen it carries a 2 pt ring in text colour, and pulses.
private struct FourfoldSeqModeFrom: View {
    let lane: Int
    let look: FourfoldSeqBoxLook?
    let choosing: Bool, enabled: Bool
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let set = look?.from?.lane == lane, slot = look.map { T.fromSlot($0, lane: lane) }
        let ink = Color(hex: set ? FourfoldStyle.selectedInk : FourfoldStyle.value), dim = set ? Color(hex: FourfoldStyle.selectedInk).opacity(0.28) : seqMark
        let shape = RoundedRectangle(cornerRadius: 12)
        VStack(spacing: 6) {
            Canvas { ctx, sz in
                let q: CGFloat = 6, g: CGFloat = 2, side = 4 * q + 3 * g, x0 = (sz.width - side) / 2, y0 = (sz.height - side) / 2
                for i in 0..<fourfoldSceneCount {
                    let r = CGRect(x: x0 + CGFloat(i % 4) * (q + g), y: y0 + CGFloat(i / 4) * (q + g), width: q, height: q)
                    ctx.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(i == slot ? ink : dim))
                }
            }
            .frame(width: 30, height: 30)
            Text(T.from).font(medium(M.keySize)).foregroundColor(set ? ink.opacity(0.75) : seqKey).fixedSize()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(Color(hex: set ? FourfoldStyle.selectedFill : FourfoldStyle.control)))
        .overlay(Group { if choosing { shape.strokeBorder(seqText, lineWidth: 2) } })
        .modifier(FourfoldScenePulse(on: choosing, reduceMotion: reduceMotion))
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AX.from(lane: lane)).accessibilityValue(AX.fromValue(look, lane: lane) + (choosing ? ", choosing" : "")).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("seq.from.\(lane + 1)")
        .disabled(!enabled)
    }
}
/// §3.9: one output token — the emitter token at 36 in its routing looks, a toggle; under it the dot that marks an output the scene routes this part to while the row's mask differs.
private struct FourfoldSeqModeToken: View {
    let part: Int, output: Int
    let look: FourfoldSeqPartLook
    let muted: Bool
    let colour: Color
    let enabled: Bool
    let onTap: () -> Void
    var body: some View {
        let routed = euclideousJackIsPlugged(mask: look.mask, output: output), d = euclideousEmitterTokenGeom(.d36).diameter
        ZStack(alignment: .top) {
            EuclideousEmitterTokenView(size: .d36, letter: euclideousJackLetters[output], state: euclideousEmitterTokenRoutingState(routed: routed, outputMuted: muted), lane: colour)
                .padding(.top, 1)
            if look.sceneDot(output) { Circle().fill(seqKey).frame(width: M.tokenDot, height: M.tokenDot).padding(.top, d + 3) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AX.output(output)).accessibilityValue(AX.onOff(routed)).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("seq.out.\(part + 1).\(output + 1)")
        .disabled(!enabled)                                                                        // review 2026-12-21: with no row, an empty row or a take, VoiceOver read the tokens as live
    }
}

// MARK: - §4 the SCENES grid in SEQ mode

struct FourfoldSeqSceneGrid: View {
    let scenes: FourfoldSceneTabState
    let state: FourfoldSeqTabState
    let editor: FourfoldSeqEditorState
    let size: CGSize
    let laneColours: [Color]
    let reduceMotion: Bool
    let onAction: (FourfoldSeqAction) -> Void
    private typealias GL = FourfoldSeqGridLayout

    var body: some View {
        let L = FourfoldSeqGridLayout(size: size), look = fourfoldSeqGridLook(editor, state)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: GL.panelRadius).fill(seqCard).contentShape(Rectangle()).onTapGesture { }.accessibilityHidden(true)
            bar(L, look)
            ForEach(0..<fourfoldSceneCount, id: \.self) { i in place(tile(i, L, look), L.tiles[i]) }
            if look.picking {                                                                  // amendment 1 §C: the panel's ring, exactly while a row is selected
                RoundedRectangle(cornerRadius: GL.panelRadius).strokeBorder(seqText, lineWidth: GL.pickRing).allowsHitTesting(false).accessibilityHidden(true)
                    .accessibilityIdentifier("seq.grid.ring")
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seq.grid")
    }
    /// §4.1: the top bar — the key SCENES; a row's pill with its cross; or REC during a take.
    @ViewBuilder private func bar(_ L: FourfoldSeqGridLayout, _ look: FourfoldSeqGridLook) -> some View {
        switch look.bar {
        case .scenes:
            place(Text(T.scenes).font(medium(GL.keySize)).foregroundColor(seqKey).fixedSize().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .accessibilityLabel(AX.scenes).accessibilityAddTraits(.isHeader).accessibilityIdentifier("seq.grid.bar"), L.bar)
        case .row(let r):
            let ink = Color(hex: FourfoldStyle.selectedInk)
            place(HStack(spacing: 6) {
                Text(T.row).font(medium(GL.keySize)).foregroundColor(ink.opacity(0.7)).fixedSize()
                Text(T.digits(r)).font(heavy(GL.keySize + 2)).foregroundColor(ink).fixedSize()
                if let lane = look.from {                                                      // §6.2: choosing a FROM — a 4 × 14 mark in the lane's colour, and "FROM"
                    RoundedRectangle(cornerRadius: 2).fill(laneColours[lane % max(1, laneColours.count)]).frame(width: 4, height: 14).padding(.leading, 4)
                    Text(T.from).font(heavy(GL.keySize)).foregroundColor(ink).fixedSize()
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: GL.pillRadius).fill(Color(hex: FourfoldStyle.selectedFill)))
            .accessibilityElement(children: .ignore).accessibilityLabel(look.from.map { AX.pickerFrom(r, lane: $0) } ?? AX.picker(r)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("seq.grid.bar"), L.bar)
            place(Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)).foregroundColor(ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                .onTapGesture { onAction(.deselect) }
                .accessibilityElement(children: .ignore).accessibilityLabel(AX.pickerClose).accessibilityAddTraits(.isButton).accessibilityIdentifier("seq.grid.close"), L.cross)
        case .rec:
            place(HStack(spacing: 6) {
                Circle().fill(seqRed).frame(width: GL.recDot, height: GL.recDot)
                Text(T.rec).font(heavy(GL.keySize)).foregroundColor(seqRed).fixedSize()
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore).accessibilityLabel(AX.recording).accessibilityAddTraits(.isHeader).accessibilityIdentifier("seq.grid.bar"), L.bar)
        }
    }
    /// §4.2, §4.3: one slot — a tile holding the scene's thumbnail and no number; an empty slot is a dot, and inert.
    @ViewBuilder private func tile(_ i: Int, _ L: FourfoldSeqGridLayout, _ look: FourfoldSeqGridLook) -> some View {
        let slot = scenes.slots[i], active = scenes.active == i, shape = RoundedRectangle(cornerRadius: GL.radius), t = L.tiles[i].size
        let previewing = look.preview == i, landed = previewing && state.previewLanded
        if slot.filled {
            ZStack(alignment: .topLeading) {
                shape.fill(seqGround)
                Canvas { ctx, _ in
                    let m = FourfoldSceneThumbMetrics.seqMode
                    for k in fourfoldSceneThumbMarks(slot.lanes, in: GL.thumb(in: t), metrics: m) {
                        let c = k.kind == .track ? Color(hex: FourfoldScenesLayout.thumbTrack) : laneColours[k.lane % max(1, laneColours.count)]
                        ctx.fill(k.kind == .dot ? Path(ellipseIn: k.rect) : Path(roundedRect: k.rect, cornerRadius: min(m.radius, k.rect.width / 2)), with: .color(c))
                    }
                }
                .allowsHitTesting(false)
                if active { Rectangle().fill(seqText).frame(width: GL.edgeW).frame(maxWidth: .infinity, alignment: .leading) }   // the active scene: a 3 pt leading edge
                if look.current == i || (landed && reduceMotion) { shape.strokeBorder(seqText, lineWidth: GL.ring) }              // the selected row's scene (and, under Reduce Motion, the preview's ring)
                if look.take, !active { shape.strokeBorder(seqRed, lineWidth: GL.takeRing) }                                     // during a take: every filled slot but the active one
                if scenes.queued == i { FourfoldSeqBlinkRing(shape: shape, reduceMotion: reduceMotion) }                         // waiting for its bar line, as a queued scene does
            }
            .clipShape(shape)
            .modifier(FourfoldScenePulse(on: landed, reduceMotion: reduceMotion))
            .contentShape(Rectangle())
            .onTapGesture { onAction(.gridTap(i)) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AX.scene(i)).accessibilityValue(AX.sceneValue(i, filled: true, active: active, look: look)).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("seq.grid.\(i + 1)")
        } else {
            Circle().fill(seqMark).frame(width: GL.emptyDot, height: GL.emptyDot).frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(AX.scene(i)).accessibilityValue(AX.sceneValue(i, filled: false, active: false, look: look))
                .accessibilityIdentifier("seq.grid.\(i + 1)")
                .disabled(true)
        }
    }
}
private struct FourfoldSeqBlinkRing: View {
    let shape: RoundedRectangle
    let reduceMotion: Bool
    @Environment(\.fourfoldViewAppeared) private var onScreen
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
            if reduceMotion || blinkOn(tl.date) { shape.strokeBorder(seqText, lineWidth: 1.5) }
        }
        .allowsHitTesting(false)
    }
}
