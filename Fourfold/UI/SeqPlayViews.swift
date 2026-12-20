//  SeqPlayViews.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §4 — the SEQ tab for PLAYING: paints `FourfoldSeqPlayLayout` and reports taps. Every frame, word and decision is in `Engine/SeqPlayLayout.swift`.
//  DEV BUILDS ONLY: mounted by the bottom-right panel's SEQ tab, which a release build does not have.

import SwiftUI

private func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
private typealias P = FourfoldSeqPlayLayout
private typealias G = FourfoldSeqLayout
private func blinkOn(_ d: Date) -> Bool { d.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.45) < 0.225 }

struct FourfoldSeqPlayPanel: View {
    let state: FourfoldSeqTabState
    let anySceneFilled: Bool
    let size: CGSize
    let laneColours: [Color]
    let laneOn: [Bool]
    let barBeats: Double
    let reduceMotion: Bool
    let editor: Bool
    let beatAt: (Date) -> Double
    let onAction: (FourfoldSeqAction) -> Void

    var body: some View {
        let L = FourfoldSeqPlayLayout(body: size), can = fourfoldSeqPlayCan(state, anySceneFilled: anySceneFilled, editor: editor)
        ZStack(alignment: .topLeading) {
            if fourfoldSeqShowsBuild(state) {
                place(tile(id: "seq.build", label: FourfoldSeqPlayAX.build, value: "", on: false, enabled: can.build) { Text(FourfoldSeqPlayText.build).font(mono(P.buttonText)) } tap: { onAction(.build) }, L.build)
                place(FourfoldRecButton(rec: state.rec, big: true, enabled: can.rec, id: "seq.rec") { onAction(.rec) }, L.rec)
            } else {
                place(FourfoldSeqNowTile(state: state, shown: fourfoldSeqNowShown(state), size: L.now.size, laneColours: laneColours, laneOn: laneOn, barBeats: barBeats, beatAt: beatAt), L.now)
                place(Image(systemName: "chevron.right").font(.system(size: 10, weight: .heavy)).foregroundColor(Color(hex: FourfoldStyle.key)).accessibilityHidden(true), L.chevron)
                place(FourfoldSeqNextTile(state: state, shown: fourfoldSeqNextShown(state), size: L.next.size, laneColours: laneColours, reduceMotion: reduceMotion), L.next)
                if fourfoldSeqNowShown(state) != nil {                                              // §5: each lane quarter reads on its own — "Lane 2, muted". They take no taps: lanes are muted from their lane cards (D1)
                    ForEach(0..<4, id: \.self) { l in
                        place(Color.clear.accessibilityElement().accessibilityLabel(FourfoldSeqPlayAX.lane(l)).accessibilityValue(FourfoldSeqPlayAX.laneValue(l < laneOn.count ? laneOn[l] : true))
                            .accessibilityIdentifier("seq.lane.\(l + 1)"), P.quarters(in: L.now.size)[l].offsetBy(dx: L.now.minX, dy: L.now.minY))
                    }
                }
            }
            place(tile(id: "seq.run", label: FourfoldSeqPlayAX.run, value: FourfoldSeqPlayAX.onOff(state.on), on: state.on, enabled: can.run) { Image(systemName: state.on ? "stop.fill" : "play.fill").font(.system(size: 13, weight: .heavy)) } tap: { onAction(.run(!state.on)) }, L.run)
            place(tile(id: "seq.hold", label: FourfoldSeqPlayAX.hold, value: FourfoldSeqPlayAX.onOff(state.hold), on: state.hold, enabled: can.hold) { Text(FourfoldSeqPlayText.hold).font(mono(P.buttonText)) } tap: { onAction(.hold(!state.hold)) }, L.hold)
            place(tile(id: "seq.skip", label: FourfoldSeqPlayAX.skip, value: "", on: false, enabled: can.skip, dim: 0.4) { Image(systemName: "forward.end.fill").font(.system(size: 13, weight: .heavy)) } tap: { onAction(.skip) }, L.skip)
            place(FourfoldScenesSegments(options: [FourfoldSeqPlayText.when(.bar), FourfoldSeqPlayText.when(.end)], spoken: ["\(FourfoldSeqPlayAX.when) \(FourfoldSeqPlayAX.whenValue(.bar))", "\(FourfoldSeqPlayAX.when) \(FourfoldSeqPlayAX.whenValue(.end))"],
                                         selected: state.jumpWhen == .bar ? 0 : 1) { onAction(.jumpWhen($0 == 0 ? .bar : .end)) }
                .opacity(can.when ? 1 : 0.38).allowsHitTesting(can.when).accessibilityIdentifier("seq.when"), L.when)
            place(tile(id: "seq.edit", label: FourfoldSeqPlayAX.edit, value: "", on: false, enabled: can.edit) { Text(FourfoldSeqPlayText.edit).font(mono(P.buttonText)) } tap: { onAction(.edit) }, L.edit)
            ForEach(0..<fourfoldSeqBoxCount, id: \.self) { i in
                place(FourfoldSeqPad(index: i, state: state, size: L.pads[i].size, can: can.pad, dimAll: state.first == nil && state.rec == nil, reduceMotion: reduceMotion) { onAction(.jump(box: i)) }, L.pads[i])
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    private func place<V: View>(_ v: V, _ r: CGRect) -> some View { v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
    /// A switch-look tile: the control tone, or the selected look when on. Dimmed, it does nothing.
    private func tile<Face: View>(id: String, label: String, value: String, on: Bool, enabled: Bool, dim: Double = 0.38, @ViewBuilder face: () -> Face, tap: @escaping () -> Void) -> some View {
        face().foregroundColor(Color(hex: FourfoldSelect.switchInk(on))).lineLimit(1).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(on))).fourfoldLip())
            .opacity(enabled ? 1 : dim)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { tap() } }
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
            .disabled(!enabled)
    }
}

/// REC, on the SCENES settings row and on the empty SEQ tab (§3.1, §4.7). Idle: a red dot. Armed: a red fill with a square. Full: the square is replaced by "FULL".
struct FourfoldRecButton: View {
    let rec: FourfoldSeqRecState?
    let big: Bool
    let enabled: Bool
    let id: String
    let onTap: () -> Void
    var body: some View {
        let armed = rec != nil, red = Color(hex: FourfoldStyle.tapeDot), ink = Color(hex: FourfoldStyle.selectedInk)
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(armed ? red : Color(hex: FourfoldStyle.control)).fourfoldLip()
            HStack(spacing: 6) {
                if rec?.full == true { Text(FourfoldSeqPlayText.full).font(mono(9)).foregroundColor(ink).fixedSize() }
                else if armed { RoundedRectangle(cornerRadius: 2).fill(ink).frame(width: 10, height: 10) }
                else { Circle().fill(red).frame(width: 10, height: 10) }
                if big { Text(FourfoldSeqPlayText.rec).font(mono(P.buttonText)).foregroundColor(armed ? ink : Color(hex: FourfoldStyle.label)).fixedSize() }
            }
        }
        .opacity(enabled ? 1 : 0.38)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .accessibilityElement(children: .ignore).accessibilityLabel(FourfoldSeqPlayAX.rec).accessibilityValue(FourfoldSeqPlayAX.recValue(rec)).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(id)
        .disabled(!enabled)                                                                    // VoiceOver reads a control that will do nothing as dimmed
    }
}

/// §4.2: what is playing now.
private struct FourfoldSeqNowTile: View {
    let state: FourfoldSeqTabState
    let shown: FourfoldSeqNowShown?
    let size: CGSize
    let laneColours: [Color]
    let laneOn: [Bool]
    let barBeats: Double
    let beatAt: (Date) -> Double
    @Environment(\.fourfoldViewAppeared) private var onScreen

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8), red = Color(hex: FourfoldStyle.tapeDot)
        let words = FourfoldSeqPlayAX.now(shown, state, left: shown.flatMap { count($0, at: beatAt(Date())) })
        ZStack(alignment: .topLeading) {
            if let n = shown {
                let look = state.boxes[n.row], live = n.live
                let ink = Color(hex: live ? FourfoldStyle.selectedInk : FourfoldStyle.value), muted = live ? Color(hex: FourfoldStyle.selectedInk).opacity(0.62) : Color(hex: FourfoldStyle.key)
                if live { shape.fill(Color(hex: FourfoldStyle.selectedFill)) } else { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }
                let num = P.nowNumber(in: size), map = P.nowMap(in: size)
                Text("\(n.row + 1)").font(.system(size: P.numberSize, weight: .heavy)).foregroundColor(muted).fixedSize().frame(width: num.width, height: num.height, alignment: .leading).offset(x: num.minX, y: num.minY)
                RoundedRectangle(cornerRadius: 4).fill(Color(hex: G.ground)).frame(width: map.width, height: map.height).offset(x: map.minX, y: map.minY)
                Canvas { ctx, _ in                                                                 // the painter only fills what the layout returns
                    for (i, r) in G.mapSquares(map).enumerated() { ctx.fill(Path(roundedRect: r, cornerRadius: 0.75), with: .color(Color(hex: look.slotFilled && i == look.scene ? FourfoldStyle.value : G.staticMark))) }
                    let m = FourfoldSceneThumbMetrics.large
                    for (l, q) in P.quarters(in: size).enumerated() {
                        let on = l < laneOn.count ? laneOn[l] : true, a = on ? 1.0 : 0.38                 // §4.2: a quarter is dimmed while its lane's PLAY is off
                        ctx.fill(Path(roundedRect: q, cornerRadius: P.quarterRadius), with: .color(Color(hex: G.ground).opacity(a)))
                        guard look.slotFilled, l < look.lanes.count else { continue }
                        let rows = P.quarterRows(q)
                        for k in fourfoldSceneThumbLaneMarks(look.lanes[l], lane: l, x0: rows.minX, y0: rows.minY, width: rows.width, metrics: m) {
                            let c = k.kind == .track ? Color(hex: FourfoldScenesLayout.thumbTrack) : laneColours[k.lane % max(1, laneColours.count)]
                            ctx.fill(k.kind == .dot ? Path(ellipseIn: k.rect) : Path(roundedRect: k.rect, cornerRadius: min(m.radius, k.rect.width / 2)), with: .color(c.opacity(a)))
                        }
                    }
                }
                .frame(width: size.width, height: size.height).allowsHitTesting(false)
                if live {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                        let beat = beatAt(tl.date)
                        ZStack(alignment: .topLeading) {
                            counts(left: "\(count(n, at: beat) ?? look.bars)", of: n.recording ? FourfoldSeqPlayText.bar : FourfoldSeqPlayText.of(look.bars), ink: ink, muted: muted)
                            if let p = state.playing, !n.recording {
                                Rectangle().fill(ink).frame(width: size.width * CGFloat(fourfoldSeqPassProgress(start: p.startBar, bars: look.bars, beat: beat, barBeats: barBeats)), height: P.progressH).offset(y: size.height - P.progressH)
                            }
                        }
                        .frame(width: size.width, height: size.height, alignment: .topLeading)
                    }
                    .clipShape(shape).allowsHitTesting(false)
                } else {
                    counts(left: "\(look.bars)", of: FourfoldSeqPlayText.bar, ink: ink, muted: muted)        // §4.6: no bar count running
                }
                if n.recording { shape.strokeBorder(red, lineWidth: 2) }
            } else {
                shape.strokeBorder(state.rec != nil ? red : Color(hex: G.staticMark), lineWidth: state.rec != nil ? 2 : 1)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore).accessibilityLabel(words.label).accessibilityValue(words.value)
        .accessibilityIdentifier("seq.now")
    }
    /// The number the tile shows: bars left in the pass, or for a take's row the bars so far.
    private func count(_ n: FourfoldSeqNowShown, at beat: Double) -> Int? {
        guard n.live, let p = state.playing else { return nil }
        return n.recording ? fourfoldSeqBarsSoFar(start: p.startBar, beat: beat, barBeats: barBeats) : fourfoldSeqBarsLeft(start: p.startBar, bars: state.boxes[n.row].bars, beat: beat, barBeats: barBeats)
    }
    @ViewBuilder private func counts(left: String, of: String, ink: Color, muted: Color) -> some View {
        let o = P.nowOf(of, in: size), l = P.nowLeft(left, of: of, in: size)
        Text(left).font(mono(P.leftSize)).foregroundColor(ink).fixedSize().frame(width: l.width, height: l.height, alignment: .trailing).offset(x: l.minX, y: l.minY)
        Text(of).font(mono(P.small)).foregroundColor(muted).fixedSize().frame(width: o.width, height: o.height, alignment: .trailing).offset(x: o.minX, y: o.minY)
    }
}

/// §4.3: what comes next.
private struct FourfoldSeqNextTile: View {
    let state: FourfoldSeqTabState
    let shown: FourfoldSeqNextShown?
    let size: CGSize
    let laneColours: [Color]
    let reduceMotion: Bool
    @Environment(\.fourfoldViewAppeared) private var onScreen

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8), words = FourfoldSeqPlayAX.next(shown)
        ZStack(alignment: .topLeading) {
            if let n = shown {
                let look = state.boxes[n.row], ink = Color(hex: FourfoldStyle.value), muted = Color(hex: FourfoldStyle.key)
                shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip()
                Text("\(n.row + 1)").font(.system(size: P.numberSize, weight: .heavy)).foregroundColor(muted).fixedSize().offset(x: G.inset, y: G.inset - 2)
                let map = P.nextMap(in: size), thumb = P.nextThumb(in: size), word = G.barsWord(in: size), num = G.barsNumber(look.bars, in: size)
                RoundedRectangle(cornerRadius: 4).fill(Color(hex: G.ground)).frame(width: map.width, height: map.height).offset(x: map.minX, y: map.minY)
                if look.slotFilled { RoundedRectangle(cornerRadius: 4).fill(Color(hex: G.ground)).frame(width: thumb.width, height: thumb.height).offset(x: thumb.minX, y: thumb.minY) }
                Canvas { ctx, _ in
                    for (i, r) in G.mapSquares(map).enumerated() { ctx.fill(Path(roundedRect: r, cornerRadius: 0.75), with: .color(Color(hex: look.slotFilled && i == look.scene ? FourfoldStyle.value : G.staticMark))) }
                    guard look.slotFilled else { return }
                    let m = FourfoldSceneThumbMetrics.large
                    for k in fourfoldSceneThumbMarks(look.lanes, in: FourfoldScenesLayout.thumbBox(thumb), metrics: m) {
                        let c = k.kind == .track ? Color(hex: FourfoldScenesLayout.thumbTrack) : laneColours[k.lane % max(1, laneColours.count)]
                        ctx.fill(k.kind == .dot ? Path(ellipseIn: k.rect) : Path(roundedRect: k.rect, cornerRadius: min(m.radius, k.rect.width / 2)), with: .color(c))
                    }
                }
                .frame(width: size.width, height: size.height).allowsHitTesting(false)
                Text("\(look.bars)").font(mono(G.barsSize)).foregroundColor(ink).fixedSize().frame(width: num.width, height: num.height, alignment: .trailing).offset(x: num.minX, y: num.minY)
                Text(FourfoldSeqPlayText.bar).font(mono(G.small)).foregroundColor(muted).fixedSize().frame(width: word.width, height: word.height, alignment: .trailing).offset(x: word.minX, y: word.minY)
                if n.waiting {                                                                     // the queued ring, blinking (steady under Reduce Motion)
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                        if reduceMotion || blinkOn(tl.date) { shape.strokeBorder(ink, lineWidth: 1.5) }
                    }
                    .allowsHitTesting(false)
                }
            } else {
                shape.strokeBorder(Color(hex: G.staticMark), lineWidth: 1)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore).accessibilityLabel(words.label).accessibilityValue(words.value)
        .accessibilityIdentifier("seq.next")
    }
}

/// §4.5: one jump pad.
private struct FourfoldSeqPad: View {
    let index: Int
    let state: FourfoldSeqTabState
    let size: CGSize
    let can: Bool
    /// §4.7: with no playable row every pad is outlined and dimmed.
    let dimAll: Bool
    let reduceMotion: Bool
    let onTap: () -> Void
    @Environment(\.fourfoldViewAppeared) private var onScreen

    var body: some View {
        let look = fourfoldSeqPadLook(index, state), box = state.boxes[index], shape = RoundedRectangle(cornerRadius: 6)
        let playing = look == .playing, acts = can && (look == .filled || look == .playing)
        let ink = Color(hex: playing ? FourfoldStyle.selectedInk : (look == .empty ? FourfoldStyle.key : FourfoldStyle.value))
        ZStack(alignment: .topLeading) {
            if playing { shape.fill(Color(hex: FourfoldStyle.selectedFill)) }
            else if look == .empty { shape.strokeBorder(Color(hex: G.staticMark), lineWidth: 1) }
            else { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }
            let num = P.padNumberRect(in: size)
            Text("\(index + 1)").font(.system(size: P.padNumber, weight: .heavy)).foregroundColor(ink).fixedSize().frame(width: num.width, height: num.height).offset(x: num.minX, y: num.minY)
            if look != .empty {
                Canvas { ctx, _ in
                    for (i, r) in G.mapSquares(P.padMap(in: size)).enumerated() {
                        let lit = box.slotFilled && i == box.scene
                        ctx.fill(Path(roundedRect: r, cornerRadius: 0.75), with: .color(lit ? ink : (playing ? Color(hex: FourfoldStyle.selectedInk).opacity(0.25) : Color(hex: G.staticMark))))
                    }
                }
                .frame(width: size.width, height: size.height).allowsHitTesting(false)
            }
            if state.jump == index {                                                               // waiting: the queued ring, blinking
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !onScreen)) { tl in
                    if reduceMotion || blinkOn(tl.date) { shape.strokeBorder(ink, lineWidth: 1.5) }
                }
                .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .opacity(dimAll ? 0.4 : (look == .empty || acts ? 1 : 0.4))                                // §4.5: dimmed to 40% while it will not act (the host stopped, REC armed, no scene)
        .contentShape(Rectangle())
        .onTapGesture { if acts { onTap() } }
        .accessibilityElement(children: .ignore).accessibilityLabel(FourfoldSeqPlayAX.pad(index)).accessibilityValue(FourfoldSeqPlayAX.padValue(index, state)).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("seq.pad.\(index + 1)")
        .disabled(!acts)
    }
}
