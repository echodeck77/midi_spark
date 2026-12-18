//  SeqPanelViews.swift
//  SEQ ferry 2 (2026-12-18) §1–§4 — paints `FourfoldSeqLayout` and reports taps. Every frame, word and decision is in `Engine/SeqPanelLayout.swift`.
//  DEV BUILDS ONLY: mounted by the bottom-right panel's SEQ tab, which a release build does not have.

import SwiftUI

private func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
private typealias M = FourfoldSeqLayout

struct FourfoldSeqPanel: View {
    let state: FourfoldSeqTabState
    let scenes: FourfoldSceneTabState
    let size: CGSize
    let laneColours: [Color]
    let barBeats: Double
    let reduceMotion: Bool
    let beatAt: (Date) -> Double
    let onAction: (FourfoldSeqAction) -> Void
    @State private var sel = FourfoldSeqSelection()

    var body: some View {
        let L = FourfoldSeqLayout(body: size), can = sel.enabled(state)
        ZStack(alignment: .topLeading) {
            place(runButton, L.run)
            place(button(open: state.picker, enabled: can.scene, id: "seq.scene", label: "Scene", value: FourfoldSeqAX.scene(state, selected: sel.box)) { sceneFace } tap: {
                sel.choosingNext = false; onAction(state.picker ? .pickerLeave : .pickerOpen) }, L.scene)
            place(button(open: false, enabled: can.edit && !state.picker, id: "seq.bars", label: "Bars", value: FourfoldSeqAX.bars(state, selected: sel.box)) { barsFace } tap: {
                sel.choosingNext = false; if let b = sel.box { onAction(.bars(box: b)) } }, L.bars)
            place(button(open: sel.choosingNext, enabled: can.edit && !state.picker, id: "seq.next", label: "Next", value: FourfoldSeqAX.next(state, selected: sel.box)) { nextFace } tap: { sel.choosingNext.toggle() }, L.next)
            place(button(open: false, enabled: can.edit && !state.picker, id: "seq.clear", label: "Clear step", value: "") { Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)) } tap: {
                sel.choosingNext = false; if let b = sel.box { onAction(.clear(box: b)) } }, L.clear)
            if state.picker, let box = sel.box {
                ForEach(0..<fourfoldSceneCount, id: \.self) { i in
                    place(FourfoldSceneSlotView(index: i, state: scenes, size: L.boxes[i].size, laneColours: laneColours, countdown: false, barBeats: barBeats, reduceMotion: reduceMotion, beatAt: beatAt,
                                                onTap: { if scenes.slots[i].filled { onAction(.pickerTap(slot: i, box: box)) } }, onCapture: nil,
                                                ring: state.boxes[box].filled && state.boxes[box].scene == i, spokenExtra: state.preview == i ? ", previewing" : ""), L.boxes[i])
                }
            } else {
                ForEach(0..<fourfoldSeqBoxCount, id: \.self) { i in
                    place(FourfoldSeqBoxView(index: i, state: state, size: L.boxes[i].size, selected: sel.box == i, dashed: sel.choosingNext && sel.box != i, laneColours: laneColours, barBeats: barBeats,
                                             reduceMotion: reduceMotion, beatAt: beatAt, spoken: FourfoldSeqAX.value(i, state, selected: sel.box),
                                             onTap: { if let a = sel.tap(i, state: state) { onAction(a) } }, onJump: { onAction(.jump(box: i)) }), L.boxes[i])
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onChange(of: state.picker) { open in if !open { sel.choosingNext = false } }
        .onDisappear { if state.picker { onAction(.pickerLeave) } }                 // §3.6: a tab change, Compact, the page closing — all leave as 3.4
    }
    private func place<V: View>(_ v: V, _ r: CGRect) -> some View { v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }

    /// §1.7: a play triangle when off; a stop square and the selected look when on.
    private var runButton: some View {
        Image(systemName: state.on ? "stop.fill" : "play.fill").font(.system(size: 12, weight: .heavy)).foregroundColor(Color(hex: FourfoldSelect.switchInk(state.on)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(state.on))).fourfoldLip())
            .contentShape(Rectangle())
            .onTapGesture { onAction(.run(!state.on)) }
            .accessibilityElement(children: .ignore).accessibilityLabel("Sequence").accessibilityValue(state.on ? "on" : "off").accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("seq.run")
    }
    private func button<Face: View>(open: Bool, enabled: Bool, id: String, label: String, value: String, @ViewBuilder face: () -> Face, tap: @escaping () -> Void) -> some View {
        face().font(mono(M.buttonText)).foregroundColor(Color(hex: FourfoldSelect.switchInk(open))).lineLimit(1).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(open))).fourfoldLip())
            .opacity(enabled ? 1 : 0.38)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { tap() } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
    }
    private var selectedBox: FourfoldSeqBoxLook? { sel.box.flatMap { state.boxes[$0].filled ? state.boxes[$0] : nil } }
    /// §1.7: a small filled square then the slot number, or a dash.
    @ViewBuilder private var sceneFace: some View {
        if let b = selectedBox { HStack(spacing: 5) { RoundedRectangle(cornerRadius: 1.5).frame(width: 8, height: 8); Text("\(b.scene + 1)") } } else { Text("–") }
    }
    @ViewBuilder private var barsFace: some View { Text(selectedBox.map { FourfoldSeqText.bars($0.bars) } ?? "–") }
    @ViewBuilder private var nextFace: some View {
        if let i = sel.box, let b = selectedBox {
            switch FourfoldSeqText.next(box: i, b.next) {
            case .hold: Text("HOLD")
            case .jump(let n): HStack(spacing: 4) { Image(systemName: "arrow.right").font(.system(size: 10, weight: .heavy)); Text("\(n)") }
            case .following: Image(systemName: "chevron.right").font(.system(size: 10, weight: .heavy))
            }
        } else { Text("–") }
    }
}

private struct FourfoldSeqBoxView: View {
    let index: Int
    let state: FourfoldSeqTabState
    let size: CGSize
    let selected: Bool, dashed: Bool
    let laneColours: [Color]
    let barBeats: Double
    let reduceMotion: Bool
    let beatAt: (Date) -> Double
    let spoken: String
    let onTap: () -> Void
    let onJump: () -> Void
    @Environment(\.fourfoldViewAppeared) private var onScreen

    private var look: FourfoldSeqBoxLook { state.boxes[index] }
    private var playing: FourfoldSeqWalk.Position? { state.playing?.box == index ? state.playing : nil }
    /// §1.5, §1.6: ink on the playing box, primary text on the others; the muted words likewise.
    private var ink: Color { Color(hex: playing != nil ? FourfoldStyle.selectedInk : FourfoldStyle.value) }
    private var muted: Color { playing != nil ? Color(hex: FourfoldStyle.selectedInk).opacity(0.62) : Color(hex: FourfoldStyle.key) }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8), jump = state.jump == index
        ZStack(alignment: .topLeading) {
            if playing != nil { shape.fill(Color(hex: FourfoldStyle.selectedFill)) }
            else if look.filled { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }
            else { shape.strokeBorder(Color(hex: M.staticMark), lineWidth: 1) }
            Text("\(index + 1)").font(.system(size: M.small, weight: .heavy)).foregroundColor(muted).fixedSize().offset(x: M.inset, y: M.inset - 1)
            if look.filled { contents }
            if dashed { shape.strokeBorder(Color(hex: FourfoldStyle.key), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
            if selected { shape.strokeBorder(ink, lineWidth: 1.5) }
            if playing != nil || jump {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                    ZStack(alignment: .topLeading) {
                        if let p = playing, let f = fourfoldSeqProgress(p, beat: beatAt(tl.date), barBeats: barBeats) {
                            Rectangle().fill(Color(hex: FourfoldStyle.selectedInk)).frame(width: size.width * CGFloat(f), height: 3).offset(y: size.height - 3)
                        }
                        if jump, !selected || reduceMotion || tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.45) < 0.225 { shape.strokeBorder(ink, lineWidth: 1.5) }
                        if jump, selected, !reduceMotion, tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.45) >= 0.225 { shape.strokeBorder(Color(hex: playing != nil ? FourfoldStyle.selectedFill : FourfoldStyle.control), lineWidth: 1.5) }
                    }
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                }
                .clipShape(shape).allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FourfoldSeqAX.box(index)).accessibilityValue(spoken).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onTap() }
        .modifier(FourfoldSeqJumpAction(on: state.canJump && look.filled && look.slotFilled, jump: onJump))
        .accessibilityIdentifier("seq.box.\(index + 1)")
    }
    /// §1.3: next (top right), the slot map and the small thumbnail (bottom left), the bars (bottom right).
    @ViewBuilder private var contents: some View {
        let map = M.map(in: size), thumb = M.thumb(in: size), word = M.barsWord(in: size), num = M.barsNumber(look.bars, in: size)
        nextMark.frame(width: size.width - M.inset, height: (M.small * 1.2).rounded(), alignment: .trailing).offset(y: M.inset - 1)
        RoundedRectangle(cornerRadius: 4).fill(Color(hex: M.ground)).frame(width: map.width, height: map.height).offset(x: map.minX, y: map.minY)
        Canvas { ctx, _ in                                                                      // the painter only fills what the layout returns
            for (i, r) in M.mapSquares(map).enumerated() {
                ctx.fill(Path(roundedRect: r, cornerRadius: 0.75), with: .color(Color(hex: look.slotFilled && i == look.scene ? FourfoldStyle.value : M.staticMark)))
            }
            guard look.slotFilled else { return }                                               // §1.4: a box whose slot is empty has no thumbnail
            let m = FourfoldSceneThumbMetrics.small
            for k in fourfoldSceneThumbMarks(look.lanes, in: thumb, metrics: m) {
                let c = k.kind == .track ? Color(hex: playing != nil ? 0xC3C8D0 : FourfoldScenesLayout.thumbTrack) : laneColours[k.lane % max(1, laneColours.count)]
                ctx.fill(k.kind == .dot ? Path(ellipseIn: k.rect) : Path(roundedRect: k.rect, cornerRadius: min(m.radius, k.rect.width / 2)), with: .color(c))
            }
        }
        .frame(width: size.width, height: size.height).allowsHitTesting(false)
        Text("\(look.bars)").font(mono(M.barsSize)).foregroundColor(ink).fixedSize().frame(width: num.width, height: num.height, alignment: .trailing).offset(x: num.minX, y: num.minY)
        Text("BAR").font(mono(M.small)).foregroundColor(muted).fixedSize().frame(width: word.width, height: word.height, alignment: .trailing).offset(x: word.minX, y: word.minY)
    }
    @ViewBuilder private var nextMark: some View {
        switch FourfoldSeqText.next(box: index, look.next) {
        case .following: Image(systemName: "chevron.right").font(.system(size: M.small, weight: .heavy)).foregroundColor(muted)
        case .hold: Text("HOLD").font(mono(M.small)).foregroundColor(ink).fixedSize()
        case .jump(let n): HStack(spacing: 2) { Image(systemName: "arrow.right").font(.system(size: M.small, weight: .heavy)); Text("\(n)").font(mono(M.small)).fixedSize() }.foregroundColor(ink)
        }
    }
}
/// §4.1: "Jump here" only while SEQ runs, on a box the walk can start from.
private struct FourfoldSeqJumpAction: ViewModifier {
    let on: Bool, jump: () -> Void
    func body(content: Content) -> some View { if on { content.accessibilityAction(named: Text("Jump here")) { jump() } } else { content } }
}
