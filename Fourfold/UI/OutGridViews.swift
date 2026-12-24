//  OutGridViews.swift — OUT GRID (Docs/ferry-out-grid.md, 2026-12-24): the lower-right panel's OUT tab. What it shows, what a tap writes and every number are in `Engine/OutGrid.swift`; every frame, the light and the gate line in
//  `Derivations.swift` §7. This file paints them — one Canvas on one timeline (§3.7) — with the lane headers and one invisible touch area per button, tile and header on top.

import SwiftUI

/// What a finger can be on.
enum OutGridTarget: Hashable { case button(part: Int, output: Int), tile(Int), cells(Int), header(Int) }

struct OutGridView: View {
    let frames: OutGridFrames
    let state: OutGridState
    let live: OutGridLive
    let accents: [Color]
    /// The page is on screen and playing, or the last light is still going out.
    let isLive: Bool
    /// The painted cell an output's mute is on at a moment; nil while the transport is stopped.
    let cellAt: (_ output: Int, _ at: Date) -> Int?
    let onRoute: (_ lane: Int, _ second: Bool, _ output: Int) -> Void
    let onOutput: (Int) -> Void
    let onClear: (Int) -> Void
    let onLane: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressed: Set<OutGridTarget> = []
    /// Room round the grid for the glow of the outermost buttons.
    private static let bleed: CGFloat = 8

    var body: some View {
        let f = frames, s = state, live = live, accents = accents, isLive = isLive, pressed = pressed, cellAt = cellAt
        ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !isLive)) { tl in
                Canvas { ctx, _ in
                    var c = ctx; c.translateBy(x: Self.bleed, y: Self.bleed)
                    OutGridPainter(f: f, s: s, m: live.model, accents: accents, t: tl.date.timeIntervalSinceReferenceDate, lit: isLive, pressed: pressed, cells: (0..<4).map { s.painted(output: $0) ? cellAt($0, tl.date) : nil }).draw(c)
                }
            }
            .frame(width: f.size.width + 2 * Self.bleed, height: f.size.height + 2 * Self.bleed)
            .offset(x: -Self.bleed, y: -Self.bleed)
            .allowsHitTesting(false).accessibilityHidden(true)
            ForEach(0..<4, id: \.self) { lane in
                place(EuclideousStackHeaderView(lane: lane, accent: accents[lane % accents.count], size: f.header(lane: lane).size, fontSize: OutGridStyle.headerSize, muted: s.laneMuted[lane]).accessibilityHidden(true), at: f.header(lane: lane))
                touch(.header(lane), f.header(lane: lane)) { onLane(lane) }
                spoken(OutGridAX.header(lane), OutGridAX.muted(s.laneMuted[lane]), "out.lane.\(lane + 1)", f.header(lane: lane)) { onLane(lane) }
            }
            ForEach(0..<4, id: \.self) { o in
                let tile = f.tile(output: o), clear = s.painted(output: o) ? f.clearZone(output: o).height : 0
                touch(.tile(o), CGRect(x: tile.minX, y: tile.minY, width: tile.width, height: tile.height - clear)) { onOutput(o) }
                if clear > 0 { touch(.cells(o), f.clearZone(output: o)) { onClear(o) } }   // §5.3
                spoken(OutGridAX.tile(o), OutGridAX.muted(s.mutes[o].isFullyMuted), "out.output.\(o + 1)", f.tile(output: o), clears: clear > 0 ? { onClear(o) } : nil) { onOutput(o) }
                ForEach(0..<8, id: \.self) { p in
                    touch(.button(part: p, output: o), f.button(output: o, lane: p / 2, second: p % 2 == 1)) { onRoute(p / 2, p % 2 == 1, o) }
                    spoken(OutGridAX.button(lane: p / 2, second: p % 2 == 1, drum: s.drum[p / 2], output: o), OutGridAX.on(s.routed[p] & (UInt8(1) << UInt8(o)) != 0), "out.part.\(p + 1).\(o + 1)",
                           f.button(output: o, lane: p / 2, second: p % 2 == 1)) { onRoute(p / 2, p % 2 == 1, o) }
                }
            }
        }
        .frame(width: f.size.width, height: f.size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }
    private func place<V: View>(_ v: V, at r: CGRect) -> some View { v.offset(x: r.minX, y: r.minY) }
    private func touch(_ target: OutGridTarget, _ r: CGRect, _ tap: @escaping () -> Void) -> some View {
        place(OutGridTouch(size: r.size, onPress: { if $0 { pressed.insert(target) } else { pressed.remove(target) } }, onTap: tap), at: r)
    }
    /// §8 — a toggle for VoiceOver over each touch area; the notes and the light say nothing. `clears`: the tile's second action, while there are painted cells to clear (§8.2).
    @ViewBuilder private func spoken(_ label: String, _ value: String, _ id: String, _ r: CGRect, clears: (() -> Void)? = nil, _ tap: @escaping () -> Void) -> some View {
        let e = Color.clear.frame(width: r.width, height: r.height).allowsHitTesting(false).accessibilityElement()
            .accessibilityLabel(label).accessibilityValue(value).accessibilityAddTraits(.isButton).ringToggleTrait().accessibilityIdentifier(id).accessibilityAction { tap() }
        if let clears { place(e.accessibilityAction(named: Text(OutGridAX.clear)) { clears() }, at: r) } else { place(e, at: r) }
    }
}

/// §4.1–§4.4 — one tap, on release inside, however long it was held. A finger that slides off lets the key up and does nothing.
private struct OutGridTouch: View {
    let size: CGSize
    let onPress: (Bool) -> Void
    let onTap: () -> Void
    @GestureState private var inside = false
    var body: some View {
        let area = CGRect(origin: .zero, size: size)
        Color.clear.frame(width: size.width, height: size.height).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($inside) { v, s, _ in s = area.contains(v.location) }
                .onEnded { v in if area.contains(v.location) { onTap() } })
            .onChange(of: inside) { onPress($0) }
            .onDisappear { if inside { onPress(false) } }
            .accessibilityHidden(true)
    }
}

/// One frame of the grid. No two keys touch, so each layer of all of them is one fill.
private struct OutGridPainter {
    typealias S = OutGridStyle
    let f: OutGridFrames, s: OutGridState, m: OutGridModel, accents: [Color], t: Double, lit: Bool, pressed: Set<OutGridTarget>, cells: [Int?]

    private struct Key {
        let k: Int, part: Int, output: Int, b: CGRect, kind: OutButtonKind, look: OutButtonLook, light: Double, notes: [OutGridNote]
        var lane: Int { part / 2 }
        var second: Bool { part % 2 == 1 }
    }
    func draw(_ ctx: GraphicsContext) {
        let keys: [Key] = (0..<32).map { k in
            let part = k / 4, o = k % 4, kind = outButtonKind(s, part: part, output: o), dark = !lit || s.soloSilenced[part]     // §4.6: no light on a part MIX's solo silences
            var b = f.button(output: o, lane: part / 2, second: part % 2 == 1)
            if pressed.contains(.button(part: part, output: o)) { b.origin.y += S.press }
            return Key(k: k, part: part, output: o, b: b, kind: kind, look: outButtonLook(kind, soloSilenced: s.soloSilenced[part]), light: dark ? 0 : m.light(part: part, output: o, at: t),
                       notes: dark ? [] : m.notes[k].filter { $0.light(at: t) > 0 && !($0.silenced && kind == .notRouted) })
        }
        let glowing = keys.filter { $0.light > 0 }
        if !glowing.isEmpty {   // §3.3, under every key
            ctx.drawLayer { g in
                g.addFilter(.blur(radius: S.glowReach / 2))
                for k in glowing { g.fill(shape(k.b), with: .color(Color.fourfoldLaneThemed(k.lane, .ink, darkAlpha: S.glow.dark, lightAlpha: S.glow.light).opacity(k.light))) }
            }
        }
        for o in 0..<4 { tile(o, ctx) }
        paint(keys.filter { $0.look.opacity == 1 }, ctx)
        let dimmed = keys.filter { $0.look.opacity < 1 }
        if !dimmed.isEmpty { ctx.drawLayer { l in l.opacity = EuclideousLaneDimStyle.opacity; paint(dimmed, l) } }
    }

    // MARK: §1.4, §3.5, §5.2 — an output's tile
    private func tile(_ o: Int, _ ctx: GraphicsContext) {
        ctx.fill(Path(roundedRect: f.tile(output: o), cornerRadius: S.tileRadius), with: .color(EuclideousMutePalette.tileBG))
        let now = lit ? m.token(output: o, at: t) : (light: 0, lane: -1)
        let look = euclideousEmitterTokenEmitterState(muted: s.mutes[o].isFullyMuted, activity: now.light, anyRouted: s.used(output: o))
        let painted = s.painted(output: o)
        drawEuclideousEmitterToken(ctx, rect: f.token(output: o, painted: painted), size: .d28, letter: euclideousJackLetters[o], paint: euclideousEmitterTokenPaint(look, size: .d28), lane: now.lane < 0 ? .clear : accents[now.lane % accents.count])
        guard painted else { return }
        for i in 0..<16 { ctx.fill(Path(f.segment(i, output: o)), with: .color(Color(tone: i == cells[o] ? S.cellNow : s.mutes[o].sounds(i) ? S.cellSounds : S.cellMuted))) }
    }

    // MARK: §2, §3 — the keys
    private func paint(_ keys: [Key], _ ctx: GraphicsContext) {
        for kind in [OutButtonKind.notRouted, .routed, .cannotSound] {
            let of = keys.filter { $0.kind == kind }
            guard let look = of.first?.look else { continue }
            ctx.fill(joined(of) { shape($0.b) }, with: .color(Color(tone: look.fill)))
            for l in 0..<4 where look.lane > 0 { ctx.fill(joined(of.filter { $0.lane == l }) { shape($0.b) }, with: .color(accents[l].opacity(look.lane))) }
            for l in 0..<4 where look.border > 0 { ctx.stroke(joined(of.filter { $0.lane == l }) { Path(roundedRect: $0.b.insetBy(dx: 0.5, dy: 0.5), cornerRadius: S.keyRadius - 0.5) }, with: .color(accents[l].opacity(look.border)), lineWidth: 1) }
            let hi = kind == .notRouted ? S.highlightNotRouted : S.highlight
            ctx.fill(joined(of) { edge($0.b, top: true) }, with: .color(.fourfoldThemed(dark: 0xFFFFFF, light: 0xFFFFFF, darkAlpha: hi.dark, lightAlpha: hi.light)))
        }
        for k in keys where k.light > 0 { ctx.fill(shape(k.b), with: .color(accents[k.lane].opacity(S.body * k.light))) }
        ctx.fill(joined(keys) { edge($0.b, top: false) }, with: shade(S.lip))
        // §2.5, §2.6 — a recess for every rank in play, and for any other while it sounds
        ctx.fill(joined(keys) { recesses($0) }, with: shade(S.recess))
        for k in keys { for n in k.notes { slot(n, k, ctx) } }
        for k in keys { words(k, ctx) }
    }
    private func isDrum(_ k: Key) -> Bool { s.drum[k.lane] && !k.second }
    private func recesses(_ k: Key) -> Path {
        if isDrum(k) { return k.kind != .notRouted || !k.notes.isEmpty ? Path(roundedRect: f.drumSlot(in: k.b), cornerRadius: S.drumRadius) : Path() }
        var ranks = k.kind == .notRouted ? 0 : s.ranks[k.part]
        for n in k.notes where (1...8).contains(n.rank) { ranks |= UInt8(1) << (n.rank - 1) }
        var p = Path()
        for r in 1...8 where ranks & (UInt8(1) << UInt8(r - 1)) != 0 { p.addRoundedRect(in: f.slot(rank: r, in: k.b), cornerSize: CGSize(width: S.slotRadius, height: S.slotRadius)) }
        return p
    }
    /// §3.2 — the sounding slot, filled to the note's velocity: the first part from the leading edge, the second from the trailing one. §4.6: a note the output held back fills it grey.
    private func slot(_ n: OutGridNote, _ k: Key, _ ctx: GraphicsContext) {
        let drum = isDrum(k)
        guard drum || (1...8).contains(n.rank) else { return }
        let r = drum ? f.drumSlot(in: k.b) : f.slot(rank: Int(n.rank), in: k.b), radius = drum ? S.drumRadius : S.slotRadius, w = r.width * CGFloat(min(127, n.velocity)) / 127, l = n.light(at: t)
        // the theme's colours are cached per alpha for ever, so what changes every frame is an `opacity` on top
        let full: Color = n.silenced ? Color(tone: S.heldBack, alpha: S.heldBackAlpha) : drum ? accents[k.lane].opacity(S.drumFill) : .fourfoldThemed(dark: S.whitened(FourfoldLaneTone.dark[k.lane]), light: FourfoldLaneTone.lightHex(lane: k.lane, role: .ink))
        var c = ctx; c.clip(to: Path(roundedRect: r, cornerRadius: radius))
        c.fill(Path(CGRect(x: k.second ? r.maxX - w : r.minX, y: r.minY, width: w, height: r.height)), with: .color(full.opacity(l)))
    }
    /// §2.7, §2.8, §3.6 — the label and the gate line. A button that isn't routed shows only the label, and only while an ALT note lights it.
    private func words(_ k: Key, _ ctx: GraphicsContext) {
        guard let l = m.labels[k.k] else { return }
        var c = ctx; c.clip(to: shape(k.b))
        let at = f.label(in: k.b), text = Text(s.drum[k.lane] ? "\(l.pitch)" : l.name).font(.system(size: S.labelSize, weight: .heavy, design: .monospaced))
        func write(_ tone: FourfoldTone, _ alpha: Double) { c.draw(text.foregroundColor(Color(tone: tone).opacity(alpha)), at: CGPoint(x: at.midX, y: at.midY), anchor: .center) }
        guard let rest = k.look.label else { if k.light > 0 { write(S.labelLit, k.light) }; return }
        write(rest, 1)
        if k.light > 0 { write(S.labelLit, k.light) }
        let sounding = lit && t < l.off, line = f.gateLine(in: k.b, length: outGateLineLength(ms: l.gateMs(at: lit ? t : .infinity), width: f.slotW))
        c.fill(Path(line), with: .color(sounding ? Color(tone: S.line) : .fourfoldOverlay(S.lineAfter)))
    }

    // MARK: shapes and inks
    private func shape(_ b: CGRect) -> Path { Path(roundedRect: b, cornerRadius: S.keyRadius) }
    private func joined(_ keys: [Key], _ path: (Key) -> Path) -> Path { var p = Path(); for k in keys { p.addPath(path(k)) }; return p }
    private func shade(_ a: (dark: Double, light: Double)) -> GraphicsContext.Shading { .color(.fourfoldThemed(dark: 0x000000, light: FourfoldStyle.Tone.value.light, darkAlpha: a.dark, lightAlpha: a.light)) }
    /// §2.2 — what shows between the key's edge and the same edge moved: 1 pt down at the top, 2.5 up at the bottom.
    private func edge(_ b: CGRect, top: Bool) -> Path {
        let r = min(S.keyRadius, b.width / 2, b.height / 2), d: CGFloat = top ? 1 : -OutGridFrames.lip, y = top ? b.minY : b.maxY, s: CGFloat = top ? 1 : -1      // s points into the key
        guard r > 0 else { return Path() }
        var p = Path()
        p.move(to: CGPoint(x: b.minX, y: y + s * r))
        p.addArc(tangent1End: CGPoint(x: b.minX, y: y), tangent2End: CGPoint(x: b.minX + r, y: y), radius: r)
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: y), tangent2End: CGPoint(x: b.maxX, y: y + s * r), radius: r)
        p.addLine(to: CGPoint(x: b.maxX, y: y + s * r + d))
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: y + d), tangent2End: CGPoint(x: b.maxX - r, y: y + d), radius: r)
        p.addArc(tangent1End: CGPoint(x: b.minX, y: y + d), tangent2End: CGPoint(x: b.minX, y: y + s * r + d), radius: r)
        p.closeSubpath()
        return p
    }
}
