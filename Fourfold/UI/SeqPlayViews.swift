//  SeqPlayViews.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §4 — the SEQ tab for PLAYING: paints `FourfoldSeqPlayLayout` and reports taps. Every frame, word and decision is in `Engine/SeqPlayLayout.swift`.
//  DEV BUILDS ONLY: mounted by the bottom-right panel's SEQ tab, which a release build does not have.

import SwiftUI

private func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }
private func medium(_ size: CGFloat) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
private typealias T = FourfoldSeqModeText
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
    /// SEQ MODE §7.3: EDIT takes the selected look while the editor is open.
    var editorOpen = false
    let beatAt: (Date) -> Double
    let onAction: (FourfoldSeqAction) -> Void

    var body: some View {
        let L = FourfoldSeqPlayLayout(body: size), can = fourfoldSeqPlayCan(state, anySceneFilled: anySceneFilled, editor: editor)
        ZStack(alignment: .topLeading) {
            if fourfoldSeqShowsBuild(state) {
                place(tile(id: "seq.build", label: FourfoldSeqPlayAX.build, value: "", on: false, enabled: can.build) { Text(FourfoldSeqPlayText.build).font(mono(P.buttonText)) } tap: { onAction(.build) }, L.build)
                place(FourfoldRecButton(rec: state.rec, big: true, enabled: can.rec, id: "seq.rec.big") { onAction(.rec) }, L.rec)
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
            // SEQ MODE §7.1: run (a circle; the selected look while running), HOLD (a pill), skip (no fill), BAR | END, REC (a circle), EDIT (a pill; the selected look while the editor is open)
            place(tile(id: "seq.run", label: FourfoldSeqPlayAX.run, value: FourfoldSeqPlayAX.onOff(state.on), on: state.on, enabled: can.run, radius: P.transportH / 2) { Image(systemName: state.on ? "stop.fill" : "play.fill").font(.system(size: 13, weight: .heavy)) } tap: { onAction(.run(!state.on)) }, L.run)
            place(tile(id: "seq.hold", label: FourfoldSeqPlayAX.hold, value: FourfoldSeqPlayAX.onOff(state.hold), on: state.hold, enabled: can.hold, radius: P.transportH / 2) { Text(FourfoldSeqPlayText.hold).font(mono(P.buttonText)) } tap: { onAction(.hold(!state.hold)) }, L.hold)
            place(tile(id: "seq.skip", label: FourfoldSeqPlayAX.skip, value: "", on: false, enabled: can.skip, dim: 0.4, radius: 0, bare: true) { Image(systemName: "forward.end.fill").font(.system(size: 14, weight: .heavy)) } tap: { onAction(.skip) }, L.skip)
            place(FourfoldScenesSegments(options: [FourfoldSeqPlayText.when(.bar), FourfoldSeqPlayText.when(.end)], spoken: ["\(FourfoldSeqPlayAX.when) \(FourfoldSeqPlayAX.whenValue(.bar))", "\(FourfoldSeqPlayAX.when) \(FourfoldSeqPlayAX.whenValue(.end))"],
                                         selected: state.jumpWhen == .bar ? 0 : 1, radius: P.transportH / 2, innerRadius: P.transportH / 2 - 3, inset: 3) { onAction(.jumpWhen($0 == 0 ? .bar : .end)) }
                .opacity(can.when ? 1 : 0.38).allowsHitTesting(can.when).accessibilityIdentifier("seq.when"), L.when)
            place(FourfoldRecButton(rec: state.rec, big: false, enabled: can.rec, id: "seq.rec", round: true) { onAction(.rec) }, L.recSmall)
            place(tile(id: "seq.edit", label: FourfoldSeqPlayAX.edit, value: FourfoldSeqPlayAX.onOff(editorOpen), on: editorOpen, enabled: can.edit, radius: P.transportH / 2) { Text(FourfoldSeqPlayText.edit).font(mono(P.buttonText)) } tap: { onAction(.editToggle) }, L.edit)
            ForEach(0..<fourfoldSeqBoxCount, id: \.self) { i in
                place(FourfoldSeqPad(index: i, state: state, size: L.pads[i].size, can: can.pad, dimAll: state.first == nil && state.rec == nil, reduceMotion: reduceMotion) { onAction(.jump(box: i)) }, L.pads[i])
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    private func place<V: View>(_ v: V, _ r: CGRect) -> some View { v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
    /// A switch-look tile: the control tone, or the selected look when on. Dimmed, it does nothing.
    private func tile<Face: View>(id: String, label: String, value: String, on: Bool, enabled: Bool, dim: Double = 0.38, radius: CGFloat = 6, bare: Bool = false, @ViewBuilder face: () -> Face, tap: @escaping () -> Void) -> some View {
        face().foregroundColor(Color(hex: bare ? FourfoldStyle.value : FourfoldSelect.switchInk(on))).lineLimit(1).fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Group { if !bare { RoundedRectangle(cornerRadius: radius).fill(Color(hex: FourfoldSelect.switchFill(on))).fourfoldLip() } })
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
    /// SEQ MODE §7.2: the transport row's REC — a 44 circle: the control fill with a 14 pt red dot; armed, a red fill with a 14 pt ink square (radius 3).
    var round = false
    let onTap: () -> Void
    var body: some View {
        let armed = rec != nil, red = Color(hex: FourfoldStyle.tapeDot), ink = Color(hex: FourfoldStyle.selectedInk), mark: CGFloat = round ? P.recMark : 10
        ZStack {
            RoundedRectangle(cornerRadius: round ? P.transportH / 2 : 6).fill(armed ? red : Color(hex: FourfoldStyle.control)).fourfoldLip()
            HStack(spacing: 6) {
                if rec?.full == true { Text(FourfoldSeqPlayText.full).font(mono(round ? 8 : 9)).foregroundColor(ink).fixedSize() }
                else if armed { RoundedRectangle(cornerRadius: round ? 3 : 2).fill(ink).frame(width: mark, height: mark) }
                else { Circle().fill(red).frame(width: mark, height: mark) }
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
        let shape = RoundedRectangle(cornerRadius: P.tileRadius), red = Color(hex: FourfoldStyle.tapeDot)
        let words = FourfoldSeqPlayAX.now(shown, state, left: shown.flatMap { count($0, at: beatAt(Date())) })
        ZStack(alignment: .topLeading) {
            if let n = shown {
                let look = state.boxes[n.row], live = n.live
                let ink = Color(hex: live ? FourfoldStyle.selectedInk : FourfoldStyle.value), muted = live ? Color(hex: FourfoldStyle.selectedInk).opacity(0.62) : Color(hex: FourfoldStyle.key)
                if live { shape.fill(Color(hex: FourfoldStyle.selectedFill)) } else { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }
                let num = P.nowNumber(in: size), map = P.nowMap(in: size)
                Text(T.digits(n.row)).font(live ? mono(P.numberSize) : medium(P.numberSize)).foregroundColor(live ? ink : muted).fixedSize().frame(width: num.width, height: num.height, alignment: .leading).offset(x: num.minX, y: num.minY)   // SEQ MODE §2.1: two digits; heavy while the row plays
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
                            counts("\(count(n, at: beat) ?? 1)", of: n.recording ? "" : FourfoldSeqPlayText.outOf(look.bars), ink: ink, muted: muted)   // SEQ MODE §7.4: BAR, the bar the row is on, "/ 12" (a take's row: its bars so far)
                            if let p = state.playing, !n.recording {
                                Rectangle().fill(ink).frame(width: size.width * CGFloat(fourfoldSeqPassProgress(start: p.startBar, bars: look.bars, beat: beat, barBeats: barBeats)), height: P.progressH).offset(y: size.height - P.progressH)
                            }
                        }
                        .frame(width: size.width, height: size.height, alignment: .topLeading)
                    }
                    .clipShape(shape).allowsHitTesting(false)
                } else {
                    counts("\(look.bars)", of: nil, ink: ink, muted: muted)                                   // §4.6: no bar count running — the row's length, "12 BAR"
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
    /// The number the tile shows: the bar the row is on in its pass (counted from 1), or for a take's row the bars so far.
    private func count(_ n: FourfoldSeqNowShown, at beat: Double) -> Int? {
        guard n.live, let p = state.playing else { return nil }
        return n.recording ? fourfoldSeqBarsSoFar(start: p.startBar, beat: beat, barBeats: barBeats) : fourfoldSeqBarOn(start: p.startBar, bars: state.boxes[n.row].bars, beat: beat, barBeats: barBeats)
    }
    /// `of` nil: a length ("12 BAR"). Otherwise the count, read as one item: BAR, the number, then `of` ("/ 12"; empty for a take's row).
    @ViewBuilder private func counts(_ number: String, of: String?, ink: Color, muted: Color) -> some View {
        let c = P.nowCount(number, of: of, in: size)
        Text(FourfoldSeqPlayText.bar).font(medium(P.small)).foregroundColor(muted).fixedSize().frame(width: c.key.width, height: c.key.height, alignment: .trailing).offset(x: c.key.minX, y: c.key.minY)
        Text(number).font(mono(P.countSize)).foregroundColor(ink).fixedSize().frame(width: c.number.width, height: c.number.height, alignment: .trailing).offset(x: c.number.minX, y: c.number.minY)
        if let of, !of.isEmpty { Text(of).font(medium(P.small)).foregroundColor(muted).fixedSize().frame(width: c.of.width, height: c.of.height, alignment: .trailing).offset(x: c.of.minX, y: c.of.minY) }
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
        let shape = RoundedRectangle(cornerRadius: P.tileRadius), words = FourfoldSeqPlayAX.next(shown)
        ZStack(alignment: .topLeading) {
            if let n = shown {
                let look = state.boxes[n.row], ink = Color(hex: FourfoldStyle.value), muted = Color(hex: FourfoldStyle.key)
                shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip()
                HStack(spacing: 5) {                                                                // SEQ MODE §7.5: the key NEXT and the row's digits
                    Text(T.next).font(medium(P.small)).foregroundColor(muted).fixedSize()
                    Text(T.digits(n.row)).font(medium(P.numberSize)).foregroundColor(muted).fixedSize()
                }
                .offset(x: G.inset + 2, y: G.inset)
                let map = P.nextMap(in: size), thumb = P.nextThumb(in: size), word = G.barsWord(in: size), num = G.barsNumber(look.bars, in: size)
                Canvas { ctx, _ in                                                                  // the slot map and the thumbnail are drawn on the tile, with no chip
                    for (i, r) in G.mapSquares(map).enumerated() { ctx.fill(Path(roundedRect: r, cornerRadius: 0.75), with: .color(Color(hex: look.slotFilled && i == look.scene ? FourfoldStyle.value : G.staticMark))) }
                    guard look.slotFilled else { return }
                    let m = FourfoldSceneThumbMetrics.large
                    for k in fourfoldSceneThumbMarks(look.lanes, in: FourfoldScenesLayout.thumbBox(thumb), metrics: m) {
                        let c = k.kind == .track ? Color(hex: G.ground) : laneColours[k.lane % max(1, laneColours.count)]
                        ctx.fill(k.kind == .dot ? Path(ellipseIn: k.rect) : Path(roundedRect: k.rect, cornerRadius: min(m.radius, k.rect.width / 2)), with: .color(c))
                    }
                }
                .frame(width: size.width, height: size.height).allowsHitTesting(false)
                Text("\(look.bars)").font(mono(G.barsSize)).foregroundColor(ink).fixedSize().frame(width: num.width, height: num.height, alignment: .trailing).offset(x: num.minX, y: num.minY)
                Text(FourfoldSeqPlayText.bar).font(medium(G.small)).foregroundColor(muted).fixedSize().frame(width: word.width, height: word.height, alignment: .trailing).offset(x: word.minX, y: word.minY)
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
        let look = fourfoldSeqPadLook(index, state), box = state.boxes[index], shape = RoundedRectangle(cornerRadius: P.padRadius)
        let playing = look == .playing, acts = can && (look == .filled || look == .playing)
        let ink = Color(hex: playing ? FourfoldStyle.selectedInk : (look == .empty ? FourfoldStyle.key : FourfoldStyle.value))
        ZStack(alignment: .topLeading) {
            if playing { shape.fill(Color(hex: FourfoldStyle.selectedFill)) }
            else if look != .empty { shape.fill(Color(hex: FourfoldStyle.control)).fourfoldLip() }       // SEQ MODE §7.6: an empty pad is its digits alone, dim, with no outline
            let num = look == .empty ? CGRect(origin: .zero, size: size) : P.padNumberRect(in: size)
            Text(T.digits(index)).font(playing ? mono(P.padNumber) : medium(P.padNumber)).foregroundColor(ink).opacity(look == .empty ? 0.5 : 1).fixedSize().frame(width: num.width, height: num.height).offset(x: num.minX, y: num.minY)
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
