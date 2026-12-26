//  ScenesPanelViews.swift
//  SCENES capture tab (ferry 2026-12-17) §4, §5 — paints `FourfoldScenesLayout` and reports taps and captures. Every frame, word and decision is in `Engine/ScenesPanelLayout.swift`.
//  DEV BUILDS ONLY: mounted by the bottom-right panel's SCENES tab, which a release build does not have.

import SwiftUI

private func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }

struct FourfoldScenesPanel: View {
    let state: FourfoldSceneTabState
    let size: CGSize
    let laneColours: [Color]
    let running: Bool
    let barBeats: Double
    let paused: Bool
    let reduceMotion: Bool
    let beatAt: (Date) -> Double
    let onTap: (Int) -> Void
    let onCapture: (Int) -> Void
    let onSwitch: (FourfoldSceneSwitch) -> Void
    let onPlayheads: (FourfoldScenePlayheads) -> Void
    let onRevert: (Int) -> Void
    /// SEQ v2 §3.1: REC is armed (nil: it is not), and its tap.
    var rec: FourfoldSeqRecState? = nil
    var onRec: () -> Void = { }
    /// SEQ v2 §3.2: the tab is a PICKER for a row of the sequence (nil: it is itself) — a tap on a filled slot previews it, a second tap sets it; the cross stops choosing.
    var picker: FourfoldScenePickerLook? = nil
    var onPick: (Int) -> Void = { _ in }
    var onPickerClose: () -> Void = { }
    /// Review 2026-12-20: a preview shows, or its copy is still on its way back (`fourfoldSceneCaptureHeld`) — a long press captures nothing (D8), with the picker open or just closed.
    var captureHeld = false
    /// REC acts (`fourfoldSeqRecCan`): not while the audio unit would refuse to arm.
    var recCan = true
    /// SEQ MODE §1.4: REC is on the SEQ tab only — the settings row is its three items again.
    var showsRec = true
    /// FOURFOLD CONTROLLER §4.12: how far above and below the settings row (30 tall as drawn) a finger is still on it. Fourfold's own tab: no further.
    var reach: CGFloat = 0
    @Environment(\.fourfoldViewAppeared) private var onScreen

    var body: some View {
        let L = FourfoldScenesLayout(body: size, rec: showsRec), armed = rec != nil
        ZStack(alignment: .topLeading) {
            if let pk = picker {
                // §3.2: the settings row is replaced by the picker bar; the settings keep their values
                FourfoldScenePickerBar(row: pk.row, onClose: onPickerClose)
                    .frame(width: L.pickerBar.width, height: L.pickerBar.height).offset(x: L.pickerBar.minX, y: L.pickerBar.minY)
            } else {
                settings(L, armed: armed)
            }
            ForEach(0..<fourfoldSceneCount, id: \.self) { i in
                slot(i, L, armed: armed)
                    .frame(width: L.slots[i].width, height: L.slots[i].height)
                    .offset(x: L.slots[i].minX, y: L.slots[i].minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    @ViewBuilder private func settings(_ L: FourfoldScenesLayout, armed: Bool) -> some View {
        // §3.1: while armed a tap lands on a bar line whatever this says — it shows BAR, dimmed, and keeps its saved value
        FourfoldScenesSegments(options: FourfoldSceneSwitch.allCases.map { $0.rawValue }, spoken: FourfoldSceneSwitch.allCases.map { FourfoldScenesAX.sw($0) }, selected: armed ? 1 : (state.sw == .now ? 0 : 1), reach: reach) { onSwitch($0 == 0 ? .now : .bar) }
            .opacity(armed ? 0.38 : 1).allowsHitTesting(!armed)
            .frame(width: L.switchRect.width, height: L.switchRect.height).offset(x: L.switchRect.minX, y: L.switchRect.minY)
            .accessibilityIdentifier("scenes.switch")
        FourfoldScenesSegments(options: FourfoldScenePlayheads.allCases.map { $0.rawValue }, spoken: FourfoldScenePlayheads.allCases.map { FourfoldScenesAX.playheads($0) }, selected: state.playheads == .restart ? 0 : 1, reach: reach) { onPlayheads($0 == 0 ? .restart : .carry) }
            .frame(width: L.playheadsRect.width, height: L.playheadsRect.height).offset(x: L.playheadsRect.minX, y: L.playheadsRect.minY)
            .accessibilityIdentifier("scenes.playheads")
        revert(L.revertRect.size).frame(width: L.revertRect.width, height: L.revertRect.height).offset(x: L.revertRect.minX, y: L.revertRect.minY)
        if showsRec {
            FourfoldRecButton(rec: rec, big: false, enabled: !paused && recCan, id: "scenes.rec", onTap: onRec)
                .frame(width: L.recRect.width, height: L.recRect.height).offset(x: L.recRect.minX, y: L.recRect.minY)
        }
    }
    /// One slot. As a picker (§3.2): a tap is the picker's; the row's current slot carries the ring; the previewed slot pulses once it has landed (waiting for its bar line it blinks, as a queued
    /// scene does); a long press does nothing while a preview shows (D8) and captures as normal otherwise.
    private func slot(_ i: Int, _ L: FourfoldScenesLayout, armed: Bool) -> some View {
        let previewing = picker?.preview == i, landed = previewing && state.active == i && state.queued != i
        let capture: (() -> Void)? = captureHeld ? { } : { onCapture(i) }
        return FourfoldSceneSlotView(index: i, state: state, size: L.slots[i].size, laneColours: laneColours, countdown: state.active == i && fourfoldSceneCountdownShows(active: state.active, running: running, paused: paused, revert: state.revert), barBeats: barBeats, reduceMotion: reduceMotion, beatAt: beatAt,
                                     onTap: { if picker != nil { if state.slots[i].filled { onPick(i) } } else { onTap(i) } }, onCapture: capture,
                                     ring: picker?.current == i, spokenExtra: previewing ? ", previewing" : "",
                                     recRing: armed && rec?.full != true && state.slots[i].filled && state.active != i,   // §3.1: armed, the filled slots except the one playing — until the take is full
                                     washes: !captureHeld, strongRing: landed && reduceMotion)
            .modifier(FourfoldScenePulse(on: landed, reduceMotion: reduceMotion))
    }
    /// §4.4: the glyph, then the value. A tap steps on and wraps.
    /// Paul 2026-12-21: while a revert is counting, the button carries the active slot's own countdown bar — the same rule, the same fraction, the same 3 pt in the same ink.
    private func revert(_ box: CGSize) -> some View {
        let on = state.revert > 0, ink = Color(hex: on ? FourfoldStyle.selectedInk : FourfoldStyle.key)
        let counting = fourfoldSceneCountdownShows(active: state.active, running: running, paused: paused, revert: state.revert)
        let shape = RoundedRectangle(cornerRadius: 6)
        return HStack(spacing: FourfoldScenesLayout.glyphGap) {
            FourfoldRevertGlyph().stroke(ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: FourfoldScenesLayout.glyph, height: FourfoldScenesLayout.glyph)
            Text(fourfoldSceneRevertText(state.revert)).font(mono(FourfoldScenesLayout.settingText)).foregroundColor(ink).lineLimit(1).fixedSize()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(Color(hex: FourfoldSelect.switchFill(on))).fourfoldLip())
        .overlay(counting ? AnyView(TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
            ZStack(alignment: .topLeading) {
                if let f = fourfoldSceneRevertProgress(beat: beatAt(tl.date), barBeats: barBeats, bars: state.revert) {
                    Rectangle().fill(Color(hex: FourfoldStyle.selectedInk)).frame(width: box.width * CGFloat(f), height: fourfoldSceneCountdownHeight).offset(y: box.height - fourfoldSceneCountdownHeight)
                }
            }
            .frame(width: box.width, height: box.height, alignment: .topLeading)
        }.clipShape(shape).allowsHitTesting(false).accessibilityHidden(true)) : AnyView(EmptyView()))
        .contentShape(FourfoldReach(dx: 0, dy: reach))
        .onTapGesture { onRevert(fourfoldSceneRevertNext(state.revert)) }
        .accessibilityElement(children: .ignore).accessibilityLabel("Revert").accessibilityValue(FourfoldScenesAX.revert(state.revert)).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("scenes.revert")
    }
}

/// An anticlockwise arrow: three quarters of a ring, open at the top left, with its head there.
private struct FourfoldRevertGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), rad = min(r.width, r.height) / 2 - 1
        p.addArc(center: c, radius: rad, startAngle: .degrees(215), endAngle: .degrees(150), clockwise: false)
        let tip = CGPoint(x: c.x + rad * cos(215 * .pi / 180), y: c.y + rad * sin(215 * .pi / 180))
        p.move(to: CGPoint(x: tip.x, y: tip.y - 4)); p.addLine(to: tip); p.addLine(to: CGPoint(x: tip.x + 4, y: tip.y))
        return p
    }
}

/// The app's segmented look (`FourfoldSelect`): a control-tone container, the selected segment in the light fill. (SEQ v2 §4.4: the SEQ tab's BAR | END is one too.)
struct FourfoldScenesSegments: View {
    let options: [String], spoken: [String]
    let selected: Int
    /// SEQ MODE §7.1: the SEQ tab's BAR | END is a radius-22 container with radius-19 segments.
    var radius: CGFloat = 6, innerRadius: CGFloat = 6, inset: CGFloat = 0
    /// How far above and below the row a finger is still on it.
    var reach: CGFloat = 0
    let onSelect: (Int) -> Void
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                Text(options[i]).font(mono(FourfoldScenesLayout.settingText)).foregroundColor(Color(hex: FourfoldSelect.segmentInk(i == selected))).lineLimit(1).fixedSize()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(i == selected ? AnyView(RoundedRectangle(cornerRadius: innerRadius).fill(Color(hex: FourfoldStyle.selectedFill))) : AnyView(EmptyView()))
                    .contentShape(FourfoldReach(dx: inset, dy: inset + reach))                  // (the rim round the segments is theirs to a finger: REEL PAGE §6.7. SCENES has none)
                    .onTapGesture { if i != selected { onSelect(i) } }
                    .accessibilityElement(children: .ignore).accessibilityLabel(spoken[i]).accessibilityAddTraits(i == selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(inset)
        .background(RoundedRectangle(cornerRadius: radius).fill(Color(hex: FourfoldStyle.control)).fourfoldLip())
        .accessibilityElement(children: .contain)
    }
}

/// Where a finger is on a control: `dx` and `dy` beyond what is drawn, or so far `up` and `down`.
struct FourfoldReach: Shape {
    var dx: CGFloat, up: CGFloat, down: CGFloat
    init(dx: CGFloat, dy: CGFloat) { self.dx = dx; up = dy; down = dy }
    init(up: CGFloat, down: CGFloat) { dx = 0; self.up = up; self.down = down }
    func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX - dx, y: r.minY - up, width: r.width + 2 * dx, height: r.height + up + down)) }
}

/// One scene slot. SEQ ferry 2 §3.1 draws its picker with this same view: `onCapture` nil = taps only; `ring` = the selected box's current slot; `spokenExtra` = ", previewing".
struct FourfoldSceneSlotView: View {
    let index: Int
    let state: FourfoldSceneTabState
    let size: CGSize
    let laneColours: [Color]
    let countdown: Bool
    let barBeats: Double
    let reduceMotion: Bool
    let beatAt: (Date) -> Double
    let onTap: () -> Void
    let onCapture: (() -> Void)?
    var ring = false
    var spokenExtra = ""
    /// SEQ v2 §3.1: a 1.5 pt red inner ring — REC is armed and a tap on this slot goes into the take.
    var recRing = false
    /// SEQ v2 §3.2 (D8): false = a long press shows no wash (it will capture nothing: a preview is showing).
    var washes = true
    /// SEQ v2 §3.2: under Reduce Motion the previewed slot carries a 2 pt ring instead of pulsing.
    var strongRing = false
    @State private var press = FourfoldScenePress()
    @State private var pressSerial = 0
    @GestureState private var fingerDown = false
    @Environment(\.fourfoldViewAppeared) private var onScreen

    private static func now() -> Double { Date().timeIntervalSinceReferenceDate }
    private var active: Bool { state.active == index }
    private var queued: Bool { state.queued == index }
    /// Ink on the active slot, primary text on the others (§4.10, §4.11).
    private var mark: Color { Color(hex: active ? FourfoldStyle.selectedInk : FourfoldStyle.value) }
    private typealias M = FourfoldScenesLayout
    var body: some View {
        let look = state.slots[index], shape = RoundedRectangle(cornerRadius: 8)
        let pressing = press.isDown
        ZStack(alignment: .topLeading) {
            if active { shape.fill(Color(hex: FourfoldStyle.selectedFill)) }
            else if look.filled { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }
            else { shape.strokeBorder(Color(hex: 0x3A3E47), lineWidth: 1) }
            if look.filled { thumbnail(look) }
            if countdown || pressing || queued {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                    ZStack(alignment: .topLeading) {
                        if countdown, let f = fourfoldSceneRevertProgress(beat: beatAt(tl.date), barBeats: barBeats, bars: state.revert) {
                            Rectangle().fill(Color(hex: FourfoldStyle.selectedInk)).frame(width: size.width * CGFloat(f), height: fourfoldSceneCountdownHeight).offset(y: size.height - fourfoldSceneCountdownHeight)
                        }
                        if pressing, onCapture != nil, washes { Rectangle().fill(mark.opacity(0.28)).frame(width: size.width * CGFloat(press.progress(at: tl.date.timeIntervalSinceReferenceDate)), height: size.height) }
                        if queued, reduceMotion || tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.45) < 0.225 { shape.strokeBorder(mark, lineWidth: 1.5) }
                    }
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                }
                .clipShape(shape).allowsHitTesting(false)
            }
            Text("\(index + 1)").font(.system(size: M.numberSize, weight: .heavy)).foregroundColor(Color(hex: active ? FourfoldStyle.selectedInk : (look.filled ? FourfoldStyle.value : FourfoldStyle.key)))
                .fixedSize().offset(x: M.slotInset, y: M.slotInset - 2)          // the 12 pt line box starts about 2 above the digit
            if ring { shape.strokeBorder(mark, lineWidth: 2) }                                     // §3.2: the row's current slot — a 2 pt inner ring
            if recRing { shape.strokeBorder(Color(hex: FourfoldStyle.tapeDot), lineWidth: 1.5) }
            if strongRing { shape.strokeBorder(mark, lineWidth: 2) }
            if active, state.edited { Circle().fill(Color(hex: FourfoldStyle.selectedInk)).frame(width: 6, height: 6).offset(x: size.width - M.slotInset - 6, y: M.slotInset) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($fingerDown) { _, down, _ in down = true }
            .onChanged { v in
                if press.touch(at: Self.now(), movedBy: hypot(v.translation.width, v.translation.height)) {
                    pressSerial &+= 1
                    let mine = pressSerial
                    if let onCapture { DispatchQueue.main.asyncAfter(deadline: .now() + FourfoldScenePress.hold) { if mine == pressSerial, press.check(at: Self.now()) { onCapture() } } }   // §2.1: at 0.6 s, not on lift
                }
            }
            .onEnded { _ in pressSerial &+= 1; let moved = press.phase == .moved, tap = press.lift(at: Self.now()); if tap || (onCapture == nil && !moved) { onTap() } })   // taps only (the picker): however long the finger stays
        .onChange(of: fingerDown) { d in if !d, press.phase != .idle { DispatchQueue.main.async { if !fingerDown { pressSerial &+= 1; press.cancel() } } } }   // a touch the system took away is neither a tap nor a capture
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FourfoldScenesAX.slot(index)).accessibilityValue(FourfoldScenesAX.value(index, state) + spokenExtra).accessibilityAddTraits(.isButton)
        .accessibilityAction { if look.filled { onTap() } }
        .modifier(FourfoldSceneCaptureAction(capture: washes ? onCapture : nil))
        .modifier(FourfoldScenePlayAction(filled: look.filled, play: onTap))
        .accessibilityIdentifier("scenes.slot.\(index + 1)")
    }
    /// SCENE PICTURES (Paul 2026-12-26): the scene's four lanes, each its steps with a PLAY triangle at either end. The painter only draws what `fourfoldScenePictureMarks` returns.
    private func thumbnail(_ look: FourfoldSceneSlotLook) -> some View {
        let t = FourfoldScenesLayout.picture(in: size)
        typealias P = FourfoldScenePictureMetrics
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x111318)).frame(width: t.width, height: t.height).offset(x: t.minX, y: t.minY)
            Canvas { ctx, _ in
                let rest = Color(hex: FourfoldScenesLayout.pictureRest)
                for k in fourfoldScenePictureMarks(look.rows, in: FourfoldScenesLayout.pictureBox(t)) {
                    let lane = laneColours[k.lane % max(1, laneColours.count)]
                    switch k.kind {
                    case .rest: ctx.fill(Path(roundedRect: k.rect, cornerRadius: P.radius(k.rect.width)), with: .color(rest))
                    case .hit: ctx.fill(Path(roundedRect: k.rect, cornerRadius: P.radius(k.rect.width)), with: .color(lane.opacity(k.dim ? EuclideousLaneDimStyle.opacity : 1)))
                    case .lamp(let on):
                        if on { ctx.fill(Self.playTriangle(k.rect), with: .color(lane)) }
                        else { ctx.stroke(Self.playTriangle(k.rect.insetBy(dx: P.lampStroke / 2, dy: P.lampStroke / 2)), with: .color(lane.opacity(P.unlitOpacity)), style: StrokeStyle(lineWidth: P.lampStroke, lineJoin: .round)) }
                    }
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(false)
    }
    /// A PLAY triangle in `r`, pointing right.
    private static func playTriangle(_ r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        return p
    }
}
private struct FourfoldSceneCaptureAction: ViewModifier {
    let capture: (() -> Void)?
    func body(content: Content) -> some View { if let capture { content.accessibilityAction(named: Text("Capture")) { capture() } } else { content } }
}
/// §5.1: "Play" only on a filled slot.
private struct FourfoldScenePlayAction: ViewModifier {
    let filled: Bool, play: () -> Void
    func body(content: Content) -> some View { if filled { content.accessibilityAction(named: Text("Play")) { play() } } else { content } }
}

/// §3.1: tells the root when REVERT has to pause. A view of nothing, so the page body carries no more state.
struct FourfoldScenesPauseReporter: View {
    let paused: Bool
    let onChange: (Bool) -> Void
    var body: some View { Color.clear.onAppear { onChange(paused) }.onChange(of: paused) { onChange($0) } }
}
