//  OutGridViews.swift — OUT GRID (Docs/ferry-out-grid.md, 2026-12-24): the lower-right panel's OUT tab. What it shows, what a tap writes and every number are in `Engine/OutGrid.swift`; every frame, the light and the gate line in
//  `Derivations.swift` §7. This file paints them.
//
//  Three layers, because Paul found the tab slow and restless on the iPad (2026-12-24): the keys, which only a tap or the document redraws; the names, each part's redrawn when its own note changes; and on the one timeline (§3.7) only
//  what moves — the bars, the gate lines and the output tokens. One view under every finger is on top.

import SwiftUI

struct OutGridView: View {
    let frames: OutGridFrames
    let state: OutGridState
    let live: OutGridLive
    let accents: [Color]
    /// The page is on screen and playing, or the last light is still going out.
    let isLive: Bool
    /// The painted cell an output's mute is on at a moment; nil while the transport is stopped.
    let cellAt: (_ output: Int, _ at: Date) -> Int?
    /// What a tap would leave behind, and the tap.
    let want: (OutGridTarget) -> OutGridWant?
    let tap: (OutGridTarget) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// False while the host hides the page, or the app is away.
    @Environment(\.fourfoldViewAppeared) private var onScreen
    /// The targets under a finger, each with what its lift will write: the grid shows it from the moment the finger lands.
    @State private var down: [OutGridTarget: OutGridWant] = [:]

    var body: some View {
        let f = frames, s = state.showing(down.values), kinds = outButtonKinds(s), stored = outButtonKinds(state), live = live, accents = accents, isLive = isLive, pressed = Set(down.keys), cellAt = cellAt
        ZStack(alignment: .topLeading) {
            OutGridKeys(f: f, s: s, kinds: kinds, accents: accents, pressed: pressed).equatable()
            OutGridNamesLayer(names: live.names, f: f, s: s, kinds: kinds, pressed: pressed)
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !isLive)) { tl in
                Canvas { ctx, _ in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    live.offWatch.follow(kinds, stored: stored, at: t)
                    OutGridLights(f: f, s: s, kinds: kinds, m: live.model, watch: live.offWatch, accents: accents, t: t, lit: isLive, pressed: pressed, cells: (0..<4).map { s.painted(output: $0) ? cellAt($0, tl.date) : nil }).draw(ctx)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            OutGridTouches(targets: targets, onScreen: onScreen, press: { t, on in down[t] = on ? want(t) : nil }, tap: tap).accessibilityHidden(true)
            OutGridSpoken(f: f, s: state, tap: tap).equatable()
        }
        .frame(width: f.size.width, height: f.size.height, alignment: .topLeading)
        .onChange(of: onScreen) { on in if !on { down = [:] } }
        .accessibilityElement(children: .contain)
    }
    private var targets: [(OutGridTarget, CGRect)] {
        (0..<4).flatMap { o -> [(OutGridTarget, CGRect)] in
            let tile = frames.tile(output: o), clear = state.painted(output: o) ? frames.clearZone(output: o) : nil      // §5.3
            return [(.header(o), frames.header(lane: o)), (.tile(o), CGRect(x: tile.minX, y: tile.minY, width: tile.width, height: tile.height - (clear?.height ?? 0)))] + (clear.map { [(.cells(o), $0)] } ?? [])
                + (0..<8).map { (.button(part: $0, output: o), frames.button(output: o, lane: $0 / 2, second: $0 % 2 == 1)) }
        }
    }
}

// MARK: - the fingers

/// §4.1–§4.4 — one tap, on release inside, however long it was held; every finger is its own. A finger that slides off, or that the system takes, puts back what was there. So does one that is down as the host hides the page: its lift
/// may never be reported, and if it is it's no tap.
private struct OutGridTouches: UIViewRepresentable {
    let targets: [(target: OutGridTarget, frame: CGRect)], onScreen: Bool
    let press: (OutGridTarget, Bool) -> Void
    let tap: (OutGridTarget) -> Void
    /// A finger that rolls a little as it lifts is still inside.
    static let slop: CGFloat = 10

    func makeUIView(context: Context) -> Pad { let v = Pad(); v.isMultipleTouchEnabled = true; v.backgroundColor = .clear; v.accessibilityElementsHidden = true; return v }
    func updateUIView(_ v: Pad, context: Context) {
        if v.owner?.onScreen == true, !onScreen { v.letGo() }      // as it goes, and only then: what the view shows is let go at the same moment
        v.owner = self
    }

    final class Pad: UIView {
        var owner: OutGridTouches?
        private var fingers: [ObjectIdentifier: (target: OutGridTarget, frame: CGRect, inside: Bool)] = [:]
        override func point(inside p: CGPoint, with event: UIEvent?) -> Bool { owner?.targets.contains { $0.frame.contains(p) } ?? false }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches {
                let p = t.location(in: self)
                guard let hit = owner?.targets.first(where: { $0.frame.contains(p) }), !fingers.values.contains(where: { $0.target == hit.target }) else { continue }
                fingers[ObjectIdentifier(t)] = (hit.target, hit.frame, true); owner?.press(hit.target, true)
            }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches {
                guard var f = fingers[ObjectIdentifier(t)] else { continue }
                let inside = isInside(t, f.frame)
                if inside != f.inside { f.inside = inside; fingers[ObjectIdentifier(t)] = f; owner?.press(f.target, inside) }
            }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { for t in touches { lift(t, taps: true) } }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { for t in touches { lift(t, taps: false) } }
        func letGo() { fingers = [:] }
        private func isInside(_ t: UITouch, _ frame: CGRect) -> Bool { frame.insetBy(dx: -OutGridTouches.slop, dy: -OutGridTouches.slop).contains(t.location(in: self)) }
        private func lift(_ t: UITouch, taps: Bool) {
            guard let f = fingers.removeValue(forKey: ObjectIdentifier(t)) else { return }
            if taps, window != nil, isInside(t, f.frame) { owner?.tap(f.target) }
            owner?.press(f.target, false)
        }
    }
}

/// §8 — a toggle for VoiceOver over each touch area; the notes and the light say nothing. An output's tile has a second action while there are painted cells to clear (§8.2). `tap` isn't compared: it reaches the document through the page's
/// own objects, so an older one writes the same.
private struct OutGridSpoken: View, Equatable {
    let f: OutGridFrames, s: OutGridState, tap: (OutGridTarget) -> Void
    static func == (a: Self, b: Self) -> Bool { a.f == b.f && a.s == b.s }
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<4, id: \.self) { lane in toggle(OutGridAX.header(lane), OutGridAX.muted(s.laneMuted[lane]), "out.lane.\(lane + 1)", f.header(lane: lane), .header(lane)) }
            ForEach(0..<4, id: \.self) { o in
                toggle(OutGridAX.tile(o), OutGridAX.muted(s.mutes[o].isFullyMuted), "out.output.\(o + 1)", f.tile(output: o), .tile(o), clears: s.painted(output: o) ? .cells(o) : nil)
                ForEach(0..<8, id: \.self) { p in
                    toggle(OutGridAX.button(lane: p / 2, second: p % 2 == 1, drum: s.drum[p / 2], output: o), OutGridAX.on(s.routed[p] & (UInt8(1) << UInt8(o)) != 0), "out.part.\(p + 1).\(o + 1)",
                           f.button(output: o, lane: p / 2, second: p % 2 == 1), .button(part: p, output: o))
                }
            }
        }
    }
    @ViewBuilder private func toggle(_ label: String, _ value: String, _ id: String, _ r: CGRect, _ target: OutGridTarget, clears: OutGridTarget? = nil) -> some View {
        let e = Color.clear.frame(width: r.width, height: r.height).allowsHitTesting(false).accessibilityElement()
            .accessibilityLabel(label).accessibilityValue(value).accessibilityAddTraits(.isButton).ringToggleTrait().accessibilityIdentifier(id).accessibilityAction { tap(target) }
        if let clears { e.accessibilityAction(named: Text(OutGridAX.clear)) { tap(clears) }.offset(x: r.minX, y: r.minY) } else { e.offset(x: r.minX, y: r.minY) }
    }
}

// MARK: - the layer that stands still

/// §1, §2 — the lane headers, the output tiles with their painted cells, and the 32 keys with a recess for every rank in play. No two keys touch, so each part of all of them is one fill.
private struct OutGridKeys: View, Equatable {
    typealias S = OutGridStyle
    let f: OutGridFrames, s: OutGridState, kinds: [OutButtonKind], accents: [Color], pressed: Set<OutGridTarget>

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                for o in 0..<4 {
                    ctx.fill(Path(roundedRect: f.tile(output: o), cornerRadius: S.tileRadius), with: .color(EuclideousMutePalette.tileBG))
                    if s.painted(output: o) { for i in 0..<16 { ctx.fill(Path(f.segment(i, output: o)), with: .color(Color(tone: s.mutes[o].sounds(i) ? S.cellSounds : S.cellMuted))) } }      // §5.2
                }
                paint((0..<32).filter { !s.soloSilenced[$0 / 4] }, ctx)
                if s.soloSilenced.contains(true) { ctx.drawLayer { l in l.opacity = EuclideousLaneDimStyle.opacity; paint((0..<32).filter { s.soloSilenced[$0 / 4] }, l) } }
            }
            ForEach(0..<4, id: \.self) { lane in
                let r = f.header(lane: lane)
                EuclideousStackHeaderView(lane: lane, accent: accents[lane % accents.count], size: r.size, fontSize: S.headerSize, muted: s.laneMuted[lane]).offset(x: r.minX, y: r.minY)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func paint(_ keys: [Int], _ ctx: GraphicsContext) {
        func box(_ k: Int) -> CGRect { f.key(k, pressed: pressed) }
        func joined(_ of: [Int], _ path: (Int) -> Path) -> Path { var p = Path(); for k in of { p.addPath(path(k)) }; return p }
        for kind in [OutButtonKind.notRouted, .routed, .cannotSound] {
            let of = keys.filter { kinds[$0] == kind }, look = outButtonLook(kind, soloSilenced: false)
            guard !of.isEmpty else { continue }
            ctx.fill(joined(of) { Path(roundedRect: box($0), cornerRadius: S.keyRadius) }, with: .color(Color(tone: look.fill)))
            for l in 0..<4 {
                let its = of.filter { $0 / 8 == l }
                if look.lane > 0 { ctx.fill(joined(its) { Path(roundedRect: box($0), cornerRadius: S.keyRadius) }, with: .color(accents[l].opacity(look.lane))) }
                if look.border > 0 { ctx.stroke(joined(its) { Path(roundedRect: box($0).insetBy(dx: 0.5, dy: 0.5), cornerRadius: S.keyRadius - 0.5) }, with: .color(accents[l].opacity(look.border)), lineWidth: 1) }
            }
            let hi = kind == .notRouted ? S.highlightNotRouted : S.highlight
            ctx.fill(joined(of) { edge(box($0), top: true) }, with: .color(.fourfoldThemed(dark: 0xFFFFFF, light: 0xFFFFFF, darkAlpha: hi.dark, lightAlpha: hi.light)))
        }
        ctx.fill(joined(keys) { edge(box($0), top: false) }, with: S.shade(S.lip))
        ctx.fill(joined(keys.filter { kinds[$0] != .notRouted }) { k in      // §2.5, §2.6
            let part = k / 4, b = box(k)
            if s.drum[part / 2] && part % 2 == 0 { return Path(roundedRect: f.drumSlot(in: b), cornerRadius: S.drumRadius) }
            var p = Path()
            for r in 1...8 where s.ranks[part] & (UInt8(1) << UInt8(r - 1)) != 0 { p.addRoundedRect(in: f.slot(rank: r, in: b), cornerSize: CGSize(width: S.slotRadius, height: S.slotRadius)) }
            return p
        }, with: S.shade(S.recess))
    }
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

// MARK: - the names

/// §2.7 — the name of the last note each part sent out of each output.
private struct OutGridNamesLayer: View {
    @ObservedObject var names: OutGridNames
    let f: OutGridFrames, s: OutGridState, kinds: [OutButtonKind], pressed: Set<OutGridTarget>
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<8, id: \.self) { p in
                let k = p * 4..<p * 4 + 4
                OutGridPartNames(f: f, part: p, names: k.map { i in names.names[i].map { s.drum[p / 2] ? "\($0.pitch)" : $0.text } }, kinds: Array(kinds[k]), dimmed: s.soloSilenced[p], pressed: k.map { pressed.contains(.button(part: p, output: $0 % 4)) }).equatable()
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct OutGridPartNames: View, Equatable {
    typealias S = OutGridStyle
    let f: OutGridFrames, part: Int, names: [String?], kinds: [OutButtonKind], dimmed: Bool, pressed: [Bool]
    var body: some View {
        let x = f.button(output: 0, lane: part / 2, second: part % 2 == 1).minX
        Canvas { ctx, _ in
            for o in 0..<4 {
                let look = outButtonLook(kinds[o], soloSilenced: dimmed)
                guard let name = names[o], let ink = look.label else { continue }      // §2.3: a button that isn't routed has nothing inside
                let b = f.button(output: o, lane: part / 2, second: part % 2 == 1).offsetBy(dx: -x, dy: pressed[o] ? S.press : 0), at = f.label(in: b)
                var c = ctx; c.clip(to: Path(roundedRect: b, cornerRadius: S.keyRadius)); c.opacity = look.opacity
                c.draw(Text(name).font(.system(size: S.labelSize, weight: .heavy, design: .monospaced)).foregroundColor(Color(tone: ink)), at: CGPoint(x: at.midX, y: at.midY), anchor: .center)
            }
        }
        .frame(width: f.buttonW, height: f.size.height).offset(x: x)
    }
}

// MARK: - the layer that moves

/// One frame of what the notes do: the bars, the gate lines and the outputs' tokens.
private struct OutGridLights {
    typealias S = OutGridStyle
    let f: OutGridFrames, s: OutGridState, kinds: [OutButtonKind], m: OutGridModel, watch: OutGridOffWatch, accents: [Color], t: Double, lit: Bool, pressed: Set<OutGridTarget>, cells: [Int?]

    func draw(_ ctx: GraphicsContext) {
        for o in 0..<4 { token(o, ctx) }
        var lines = Path(), dimmed = Path()
        for k in 0..<32 {
            let part = k / 4, b = f.key(k, pressed: pressed)
            if kinds[k] != .notRouted, let l = m.labels[k] {      // §2.8: it grows with the note and then stays
                let line = f.gateLine(in: b, length: outGateLineLength(ms: l.gateMs(at: lit ? t : .infinity), width: f.slotW))
                if s.soloSilenced[part] { dimmed.addRect(line) } else { lines.addRect(line) }
            }
            guard lit, !s.soloSilenced[part] else { continue }      // §4.6: no light on a part MIX's solo silences
            for n in m.notes[k] where !(n.silenced && kinds[k] == .notRouted) && !watch.hides(n, button: k) { bar(n, k, b, ctx) }
        }
        let ink = Color.fourfoldOverlay(S.line)
        ctx.fill(lines, with: .color(ink))
        if !dimmed.isEmpty { ctx.fill(dimmed, with: .color(ink.opacity(EuclideousLaneDimStyle.opacity))) }
    }
    /// §3.2 — the sounding slot, filled to the note's velocity: the first part from the leading edge, the second from the trailing one. §4.6: a note the output held back fills it grey.
    private func bar(_ n: OutGridNote, _ k: Int, _ b: CGRect, _ ctx: GraphicsContext) {
        let l = n.light(at: t), part = k / 4, lane = part / 2, second = part % 2 == 1, whole = !(1...8).contains(n.rank)      // `whole`: the main drum's one bar, and that of a FILL's drum from outside the kit
        guard l > 0 else { return }
        let r = f.bar(rank: Int(n.rank), in: b), slot = Path(roundedRect: r, cornerRadius: whole ? S.drumRadius : S.slotRadius), w = r.width * CGFloat(min(127, n.velocity)) / 127
        let inPlay = kinds[k] != .notRouted && (whole ? s.drum[lane] && !second : s.ranks[part] & (UInt8(1) << (n.rank - 1)) != 0)
        if !inPlay { ctx.fill(slot, with: S.shade(S.recess)) }      // §2.5: a rank that isn't in play has its recess while it sounds
        // the theme's colours are cached per alpha for ever, so what changes every frame is an `opacity` on top
        let ink: Color = n.silenced ? Color(tone: S.heldBack, alpha: S.heldBackAlpha) : whole ? accents[lane].opacity(S.drumFill) : .fourfoldThemed(dark: S.whitened(FourfoldLaneTone.dark[lane]), light: FourfoldLaneTone.lightHex(lane: lane, role: .ink))
        var c = ctx; c.clip(to: slot)
        c.fill(Path(CGRect(x: second ? r.maxX - w : r.minX, y: r.minY, width: w, height: r.height)), with: .color(ink.opacity(l)))
    }
    /// §1.4, §3.5 — an output's token, in its playing look for the latest note leaving there; §5.2: and the painted cell its mute is on now.
    private func token(_ o: Int, _ ctx: GraphicsContext) {
        let now = lit ? m.token(output: o, at: t) : (light: 0, lane: -1), look = euclideousEmitterTokenEmitterState(muted: s.mutes[o].isFullyMuted, activity: now.light, anyRouted: s.used(output: o))
        drawEuclideousEmitterToken(ctx, rect: f.token(output: o, painted: s.painted(output: o)), size: .d28, letter: euclideousJackLetters[o], paint: euclideousEmitterTokenPaint(look, size: .d28), lane: now.lane < 0 ? .clear : accents[now.lane % accents.count])
        if let i = cells[o] { ctx.fill(Path(f.segment(i, output: o)), with: .color(Color(tone: S.cellNow))) }
    }
}

private extension OutGridFrames {
    /// A button's key (part × 4 + output). §2.2: one under a finger sits 1.5 lower.
    func key(_ k: Int, pressed: Set<OutGridTarget>) -> CGRect {
        let b = button(output: k % 4, lane: k / 8, second: k / 4 % 2 == 1)
        return pressed.contains(.button(part: k / 4, output: k % 4)) ? b.offsetBy(dx: 0, dy: OutGridStyle.press) : b
    }
}
private extension OutGridStyle {
    static func shade(_ a: (dark: Double, light: Double)) -> GraphicsContext.Shading { .color(.fourfoldThemed(dark: 0x000000, light: FourfoldStyle.Tone.value.light, darkAlpha: a.dark, lightAlpha: a.light)) }
}
