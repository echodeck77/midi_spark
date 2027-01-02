//  OutGridViews.swift — OUT GRID (Docs/ferry-out-grid.md, 2026-12-24): the lower-right panel's OUT tab. What it shows, what a tap writes and every number are in `Engine/OutGrid.swift`; every frame, the light and the gate line in
//  `Derivations.swift` §7. This file paints them.
//
//  Three layers, because Paul found the tab slow and restless on the iPad (2026-12-24): the keys, which only a tap or the document redraws; the names, each part's redrawn when its own note changes; and on the one timeline (§3.7) only
//  what moves — the bars, the gate lines and the output tokens. One view under every finger is on top.
//
//  OUT GRID, AMENDMENT 1 (Docs/ferry-out-grid-amend-1.md, 2026-12-29): two layouts from the one view. `.headers` is the first ferry's, as built, which Compact alone keeps (§6.2; the Minis took the keys on 2026-12-31). `.keys` has an M and an S over each lane half
//  and, at the trailing edge, an M, an S and a plain letter for each output; no lane headers and no tiles (§5). The 24 keys are `OutKeyCaps`; what they do is in `Engine/OutKeys.swift`.

import SwiftUI

#if DEBUG
/// OUT GRID amendment 1, test 16 ("four busy outputs cost no more to draw than before"): the time the moving layer's drawing code takes a frame, by layout (0: the headers' layout with its tokens, 1: the keys' with its letters).
/// `run.sh --outkeys cost` turns it on and prints the means. Main thread.
enum OutGridDrawProbe { static var enabled = false, seconds = [0.0, 0.0], draws = [0, 0] }
#endif

struct OutGridView: View {
    let frames: OutGridFrames
    let state: OutGridState
    let live: OutGridLive
    /// This view's own: the names, and the buttons it has seen go off.
    let names: OutGridNames
    let accents: [Color]
    /// The page is on screen and playing, or the last light is still going out.
    let isLive: Bool
    /// The painted cell an output's mute is on at a moment; nil while the transport is stopped.
    let cellAt: (_ output: Int, _ at: Date) -> Int?
    /// What a tap would leave behind, and the tap, with what the grid has shown for it since the finger landed (nil: VoiceOver).
    let want: (OutGridTarget) -> OutGridWant?
    let tap: (OutGridTarget, OutGridWant?) -> Void
    /// A finger that swept along a row or a column has lifted: what the grid has shown for every button it passed (`OutGridFingers`).
    var sweep: ([OutGridWant]) -> Void = { _ in }
    // Amendment 1 §4 — the M and S keys (the keys' layout). `state` already shows the keys under fingers, in this window and any other. A finger lands: the key shows `lit` from then on. It lifts: `keeps` is what the key showed, for a
    // tap, which stores it; nil for a hold or a touch that was taken away, which stores nothing. `keyTap`: VoiceOver's double tap, a tap with no finger. `epoch` moves, and `covered` goes true, when every press must end (§4.5).
    var keyDown: (OutKey, Bool) -> Void = { _, _ in }
    var keyUp: (OutKey, Bool?) -> Void = { _, _ in }
    var keyTap: (OutKey) -> Void = { _ in }
    var epoch = 0
    var covered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// False while the host hides the page, or the app is away.
    @Environment(\.fourfoldViewAppeared) private var onScreen
    /// The targets under a finger, each with what its lift will write: the grid shows it from the moment the finger lands.
    @State private var down: [OutGridTarget: OutGridWant] = [:]
    /// Amendment 1: the keys under this view's own fingers, so that what ends every press (§4.5) can let each of them go.
    @State private var keysDown: [OutKey] = []

    var body: some View {
        let f = frames, s = state.showing(down.values), kinds = outButtonKinds(s), stored = outButtonKinds(state), live = live, names = names, accents = accents, isLive = isLive, pressed = Set(down.keys), cellAt = cellAt
        ZStack(alignment: .topLeading) {
            if f.layout == .keys { OutKeyCaps(f: f, s: s, accents: accents).equatable() }
            OutGridKeys(f: f, s: s, kinds: kinds, accents: accents, pressed: pressed).equatable()
            OutGridNamesLayer(names: names, f: f, s: s, kinds: kinds, pressed: pressed)
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !isLive)) { tl in
                Canvas { ctx, _ in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    #if DEBUG
                    let began = OutGridDrawProbe.enabled ? ProcessInfo.processInfo.systemUptime : 0
                    #endif
                    names.offWatch.follow(kinds, stored: stored, at: t)
                    OutGridLights(f: f, s: s, kinds: kinds, m: live.model, watch: names.offWatch, accents: accents, t: t, lit: isLive, pressed: pressed, cells: (0..<4).map { s.painted(output: $0) ? cellAt($0, tl.date) : nil }).draw(ctx)
                    #if DEBUG
                    if OutGridDrawProbe.enabled { let i = f.layout == .keys ? 1 : 0; OutGridDrawProbe.seconds[i] += ProcessInfo.processInfo.systemUptime - began; OutGridDrawProbe.draws[i] += 1 }
                    #endif
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            OutGridTouches(targets: targets, keys: f.layout == .keys ? OutKey.all.map { ($0, f.touch($0)) } : [], onScreen: onScreen && !covered, epoch: epoch, press: { t, on in down[t] = on ? want(t) : nil }, tap: { tap($0, down[$0]) },
                           take: { t, from in down[t] = down[from]?.carried(to: t) }, swept: { sweep($0.compactMap { down[$0] }) },
                           isLit: { s.isLit($0) }, keyDown: { k, lit in keysDown.append(k); keyDown(k, lit) }, keyUp: { k, keeps in keysDown.removeAll { $0 == k }; keyUp(k, keeps) }).accessibilityHidden(true)
            OutGridSpoken(f: f, s: state, tap: { tap($0, nil) }, keyTap: keyTap).equatable()
        }
        .frame(width: f.size.width, height: f.size.height, alignment: .topLeading)
        // amendment 1 §4.5: every press on a key ends, and nothing is stored, when the page is hidden or the app goes away, when a page opens over the panel, and when this tab gives way to another (the view goes); another session
        // or preset has let them go already (`epoch`)
        .onChange(of: onScreen && !covered) { on in if !on { down = [:]; endKeys() } }      // (`down`: what the buttons show goes with the fingers, here and below; until 2027-01-02 it stayed when a page opened over them or another session came)
        .onChange(of: epoch) { _ in keysDown = []; down = [:] }
        .onDisappear { endKeys() }
        .accessibilityElement(children: .contain)
    }
    private func endKeys() { let keys = keysDown; keysDown = []; for k in keys { keyUp(k, nil) } }
    private var targets: [(OutGridTarget, CGRect)] {
        if frames.layout == .keys {      // amendment 1 §5.3: the letter is a button only while its output has painted cells
            return (0..<4).flatMap { o in (state.painted(output: o) ? [(OutGridTarget.cells(o), frames.letterZone(output: o))] : []) + (0..<8).map { (.button(part: $0, output: o), frames.button(output: o, lane: $0 / 2, second: $0 % 2 == 1)) } }
        }
        return (0..<4).flatMap { o -> [(OutGridTarget, CGRect)] in
            let tile = frames.tile(output: o), clear = state.painted(output: o) ? frames.clearZone(output: o) : nil      // §5.3
            return [(.header(o), frames.header(lane: o)), (.tile(o), CGRect(x: tile.minX, y: tile.minY, width: tile.width, height: tile.height - (clear?.height ?? 0)))] + (clear.map { [(.cells(o), $0)] } ?? [])
                + (0..<8).map { (.button(part: $0, output: o), frames.button(output: o, lane: $0 / 2, second: $0 % 2 == 1)) }
        }
    }
}

// MARK: - the fingers

/// The touches of the whole grid, handed to `OutGridFingers`, which decides what is a tap. A finger that is down as the host hides the page is let go: its lift may never be reported, and if it is it's no tap.
private struct OutGridTouches: UIViewRepresentable {
    let targets: [(target: OutGridTarget, frame: CGRect)]
    /// Amendment 1: the 24 keys' touch areas (§1.8); none in the headers' layout.
    let keys: [(key: OutKey, frame: CGRect)]
    let onScreen: Bool, epoch: Int
    let press: (OutGridTarget, Bool) -> Void
    let tap: (OutGridTarget) -> Void
    let take: (OutGridTarget, _ from: OutGridTarget) -> Void
    let swept: ([OutGridTarget]) -> Void
    let isLit: (OutKey) -> Bool
    let keyDown: (OutKey, Bool) -> Void
    let keyUp: (OutKey, Bool?) -> Void

    func makeUIView(context: Context) -> Pad { let v = Pad(); v.isMultipleTouchEnabled = true; v.backgroundColor = .clear; v.accessibilityElementsHidden = true; return v }
    func updateUIView(_ v: Pad, context: Context) {
        if v.owner?.onScreen == true, !onScreen { v.letGo() }      // as it goes, and only then: what the view shows is let go at the same moment
        if let was = v.owner, was.epoch != epoch { v.letGo() }     // amendment 1 §4.5: another session or preset, or a page of the root's opening: the page has let every key go already
        v.owner = self
    }

    final class Pad: UIView {
        var owner: OutGridTouches?
        private var fingers = OutGridFingers<ObjectIdentifier>()
        private var keyFingers = OutKeyFingers<ObjectIdentifier>()
        override func point(inside p: CGPoint, with event: UIEvent?) -> Bool { owner.map { o in o.keys.contains { $0.frame.contains(p) } || OutGridFingers<ObjectIdentifier>.hit(p, o.targets) != nil } ?? false }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let touching = event?.allTouches.map { Set($0.map { ObjectIdentifier($0) }) }
            for t in touches {
                let p = t.location(in: self), id = ObjectIdentifier(t)
                if let k = owner?.keys.first(where: { $0.frame.contains(p) })?.key { say(keyFingers.began(id, on: k, storedLit: owner?.isLit(k) ?? false, at: t.timestamp, touching: touching)) }
                else { say(fingers.began(id, at: p, on: owner?.targets ?? [], touching: touching)) }
            }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { for t in touches { say(fingers.moved(ObjectIdentifier(t), to: t.location(in: self))) } }      // a finger that slides off a key still belongs to it (§4.5)
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches {
                let id = ObjectIdentifier(t)
                say(window != nil ? keyFingers.lifted(id, at: t.timestamp) : keyFingers.cancelled(id))
                say(fingers.lifted(id, at: t.location(in: self), taps: window != nil))
            }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { say(keyFingers.cancelled(ObjectIdentifier(t))); say(fingers.lifted(ObjectIdentifier(t), at: t.location(in: self), taps: false)) }
        }
        /// The fingers are forgotten, and their late lifts are nothing. Nothing is said here (a view is being updated): the view itself lets the page know which keys it held (`endKeys`).
        func letGo() { fingers.letGo(); _ = keyFingers.endAll() }
        private func say(_ says: [OutGridFingers<ObjectIdentifier>.Says]) {
            for s in says { switch s { case let .press(t, on): owner?.press(t, on); case let .tap(t): owner?.tap(t); case let .take(t, from): owner?.take(t, from); case let .swept(all): owner?.swept(all) } }
        }
        private func say(_ says: [OutKeyFingers<ObjectIdentifier>.Says]) {
            for s in says { switch s { case let .down(k, lit): owner?.keyDown(k, lit); case let .up(k, keeps): owner?.keyUp(k, keeps) } }
        }
    }
}

/// §8 — a toggle for VoiceOver over each touch area; the notes and the light say nothing. An output's tile has a second action while there are painted cells to clear (§8.2). `tap` isn't compared: it reaches the document through the page's
/// own objects, so an older one writes the same.
/// Amendment 1 §7, the keys' layout: the lane keys first, lane by lane, each half's M then its S; then row by row its eight routing buttons, its M, its S and its letter. The letter is static text, or a button while it has painted
/// cells to clear; the corner says nothing.
private struct OutGridSpoken: View, Equatable {
    let f: OutGridFrames, s: OutGridState, tap: (OutGridTarget) -> Void, keyTap: (OutKey) -> Void
    static func == (a: Self, b: Self) -> Bool { a.f == b.f && a.s == b.s }
    var body: some View {
        if f.layout == .keys { keysBody } else { headersBody }
    }
    private var headersBody: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<4, id: \.self) { lane in toggle(OutGridAX.header(lane), OutGridAX.muted(s.laneMuted[lane]), "out.lane.\(lane + 1)", f.header(lane: lane), .header(lane)) }
            ForEach(0..<4, id: \.self) { o in
                toggle(OutGridAX.tile(o), OutGridAX.muted(s.heard[o].isFullyMuted), "out.output.\(o + 1)", f.tile(output: o), .tile(o), clears: s.painted(output: o) ? .cells(o) : nil)
                ForEach(0..<8, id: \.self) { p in
                    toggle(OutGridAX.button(lane: p / 2, second: p % 2 == 1, drum: s.drum[p / 2], output: o), OutGridAX.on(s.routed[p] & (UInt8(1) << UInt8(o)) != 0), "out.part.\(p + 1).\(o + 1)",
                           f.button(output: o, lane: p / 2, second: p % 2 == 1), .button(part: p, output: o))
                }
            }
        }
    }
    private var keysBody: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<8, id: \.self) { p in
                key(.halfPlay(p), "out.key.p.\(p + 1)", order: 4 * p)
                key(.halfSolo(p), "out.key.s.\(p + 1)", order: 4 * p + 1)
            }
            ForEach(0..<4, id: \.self) { o in
                ForEach(0..<8, id: \.self) { p in
                    toggle(OutGridAX.button(lane: p / 2, second: p % 2 == 1, drum: s.drum[p / 2], output: o), OutGridAX.on(s.routed[p] & (UInt8(1) << UInt8(o)) != 0), "out.part.\(p + 1).\(o + 1)",
                           f.button(output: o, lane: p / 2, second: p % 2 == 1), .button(part: p, output: o), order: 100 + 20 * o + p)
                }
                key(.outMute(o), "out.out.m.\(o + 1)", order: 100 + 20 * o + 8)
                key(.outSolo(o), "out.out.s.\(o + 1)", order: 100 + 20 * o + 9)
                letter(o, order: 100 + 20 * o + 10)
            }
        }
    }
    @ViewBuilder private func toggle(_ label: String, _ value: String, _ id: String, _ r: CGRect, _ target: OutGridTarget, clears: OutGridTarget? = nil, order: Int? = nil) -> some View {
        let e = Color.clear.frame(width: r.width, height: r.height).allowsHitTesting(false).accessibilityElement()
            .accessibilityLabel(label).accessibilityValue(value).accessibilityAddTraits(.isButton).ringToggleTrait().accessibilityIdentifier(id).accessibilityAction { tap(target) }
            .accessibilitySortPriority(order.map { Double(1000 - $0) } ?? 0)
        if let clears { e.accessibilityAction(named: Text(OutGridAX.clear)) { tap(clears) }.offset(x: r.minX, y: r.minY) } else { e.offset(x: r.minX, y: r.minY) }
    }
    /// §7.1 — a key: a toggle, "on" or "off"; a double tap is a tap. No hint.
    private func key(_ k: OutKey, _ id: String, order: Int) -> some View {
        let r = f.key(k)
        return Color.clear.frame(width: r.width, height: r.height).allowsHitTesting(false).accessibilityElement()
            .accessibilityLabel(OutGridAX.key(k) { s.drum[$0] }).accessibilityValue(OutGridAX.value(k, s)).accessibilityAddTraits(.isButton).ringToggleTrait().accessibilityIdentifier(id).accessibilityAction { keyTap(k) }
            .accessibilitySortPriority(Double(1000 - order)).offset(x: r.minX, y: r.minY)
    }
    /// §7.3 — the letter.
    @ViewBuilder private func letter(_ o: Int, order: Int) -> some View {
        let r = f.letterColumn(output: o), painted = s.painted(output: o)
        let e = Color.clear.frame(width: r.width, height: r.height).allowsHitTesting(false).accessibilityElement().accessibilityLabel(OutGridAX.letter(o, painted: painted)).accessibilityValue(s.isShut(o) ? OutGridAX.shut : "").accessibilityIdentifier("out.output.\(o + 1)")
            .accessibilitySortPriority(Double(1000 - order))
        if painted { e.accessibilityAddTraits(.isButton).accessibilityAction { tap(.cells(o)) }.offset(x: r.minX, y: r.minY) } else { e.accessibilityAddTraits(.isStaticText).offset(x: r.minX, y: r.minY) }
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
                    if f.layout == .headers { ctx.fill(Path(roundedRect: f.tile(output: o), cornerRadius: S.tileRadius), with: .color(EuclideousMutePalette.tileBG)) }
                    if s.painted(output: o) { for i in 0..<16 { ctx.fill(Path(f.segment(i, output: o)), with: .color(Color(tone: s.mutes[o].sounds(i) ? S.cellSounds : S.cellMuted))) } }      // §5.2; amendment 1 §5.3: under the letter
                }
                let dimmed = (0..<32).filter { s.dims(button: $0, kind: kinds[$0]) }      // §4.6; amendment 1 §2.9
                paint((0..<32).filter { !dimmed.contains($0) }, ctx)
                if !dimmed.isEmpty { ctx.drawLayer { l in l.opacity = EuclideousLaneDimStyle.opacity; paint(dimmed, l) } }
            }
            if f.layout == .headers {
                ForEach(0..<4, id: \.self) { lane in
                    let r = f.header(lane: lane)
                    EuclideousStackHeaderView(lane: lane, accent: accents[lane % accents.count], size: r.size, fontSize: S.headerSize, muted: s.laneMuted[lane]).offset(x: r.minX, y: r.minY)
                }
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
                OutGridPartNames(f: f, part: p, names: k.map { i in names.names[i].map { s.drum[p / 2] ? "\($0.pitch)" : $0.text } }, kinds: Array(kinds[k]), dimmed: k.map { s.dims(button: $0, kind: kinds[$0]) }, pressed: k.map { pressed.contains(.button(part: p, output: $0 % 4)) }).equatable()
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct OutGridPartNames: View, Equatable {
    typealias S = OutGridStyle
    let f: OutGridFrames, part: Int, names: [String?], kinds: [OutButtonKind], dimmed: [Bool], pressed: [Bool]
    var body: some View {
        let x = f.button(output: 0, lane: part / 2, second: part % 2 == 1).minX
        Canvas { ctx, _ in
            for o in 0..<4 {
                let look = outButtonLook(kinds[o], soloSilenced: dimmed[o])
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
        for o in 0..<4 { if f.layout == .keys { letter(o, ctx) } else { token(o, ctx) } }
        var lines = Path(), dimmed = Path()
        for k in 0..<32 {
            let b = f.key(k, pressed: pressed), dim = s.dims(button: k, kind: kinds[k])
            if kinds[k] != .notRouted, let l = m.labels[k] {      // §2.8: it grows with the note and then stays
                let line = f.gateLine(in: b, length: outGateLineLength(ms: l.gateMs(at: lit ? t : .infinity), width: f.slotW))
                if dim { dimmed.addRect(line) } else { lines.addRect(line) }
            }
            guard lit, !dim else { continue }      // §4.6: no light on a part MIX's solo silences; amendment 1 §2.9: nor on a button an output's solo silences
            for n in m.notes[k] where outNoteShows(n, button: k, kind: kinds[k], state: s) && !watch.hides(n, button: k) { bar(n, k, b, ctx) }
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
        let now = lit ? m.token(output: o, at: t) : (light: 0, lane: -1), look = euclideousEmitterTokenEmitterState(muted: s.heard[o].isFullyMuted, activity: now.light, anyRouted: s.used(output: o))      // (amendment 1 §6.1: an output a solo silences takes its muted look)
        drawEuclideousEmitterToken(ctx, rect: f.token(output: o, painted: s.painted(output: o)), size: .d28, letter: euclideousJackLetters[o], paint: euclideousEmitterTokenPaint(look, size: .d28), lane: now.lane < 0 ? .clear : accents[now.lane % accents.count])
        if let i = cells[o] { ctx.fill(Path(f.segment(i, output: o)), with: .color(Color(tone: S.cellNow))) }
    }
    /// Amendment 1 §2.5 — an output's plain letter. While a note leaves there it goes to white with a soft glow, on the light its token followed (`outGlow`); it never takes a lane's colour. With no half routed there, or muted, it is
    /// grey and still; while another output is soloed and this one isn't, at 42 %. §5.3: and the painted cell its mute is on now.
    private func letter(_ o: Int, _ ctx: GraphicsContext) {
        let off = !s.used(output: o) || s.isGrey(o), light = lit && !off ? m.token(output: o, at: t).light : 0, r = f.letter(output: o, painted: s.painted(output: o)), at = CGPoint(x: r.midX, y: r.midY)
        func text(_ tone: FourfoldTone) -> Text { Text(euclideousJackLetters[o]).font(.system(size: S.letterSize, weight: .heavy)).foregroundColor(Color(tone: tone)) }
        var c = ctx
        if s.outSoloSilenced(o) { c.opacity = EuclideousLaneDimStyle.opacity }
        c.draw(text(off ? S.letterOff : S.letter), at: at, anchor: .center)
        if light > 0 {
            c.drawLayer { l in
                l.opacity = light
                l.addFilter(.shadow(color: .fourfoldThemed(dark: 0xFFFFFF, light: 0xFFFFFF, darkAlpha: S.letterGlow, lightAlpha: 0), radius: S.letterGlowRadius))
                l.draw(text(S.letterLit), at: at, anchor: .center)
            }
        }
        if let i = cells[o] { ctx.fill(Path(f.segment(i, output: o)), with: .color(Color(tone: S.cellNow))) }
    }
}

// MARK: - amendment 1: the 24 keys

/// §1, §2 — the OUT column's ground, the corner, and the M and S keys: over each lane's two halves a block of four in the lane's colour, beside each output a block of two with no colour. They stand still: only a tap, a finger or the
/// session redraws them. ONE PLAY (Paul 2027-01-01): over a half is its lane's own PLAY, the triangle on the button's ground, in the looks that button has; while the half has nothing to play, it and its S are dim.
private struct OutKeyCaps: View, Equatable {
    typealias S = OutGridStyle
    let f: OutGridFrames, s: OutGridState, accents: [Color]

    var body: some View {
        Canvas { ctx, _ in
            ctx.fill(rounded(f.ground, tl: OutGridFrames.groundRadius, tr: 0, bl: OutGridFrames.groundRadius, br: 0), with: .color(Color(tone: S.ground)))      // §1.7, §2.7
            corner(ctx)
            for p in 0..<8 {      // §2.1: a lane's four keys read as one block: its four outer corners have radius 6, every other corner 2. The lane's colour is the band along the top of its PLAYs
                let lane = p / 2, second = p % 2 == 1, o = S.blockRadius, i = S.innerRadius
                play(p, tl: second ? i : o, tr: second ? o : i, accent: accents[lane % accents.count], ctx)
                cap(.halfSolo(p), "S", S.laneKeySize, tl: i, tr: i, bl: second ? i : o, br: second ? o : i, band: nil, ctx)
            }
            for out in 0..<4 {    // §2.2: an output's two keys, the same with no lane colour anywhere
                let o = S.blockRadius, i = S.innerRadius
                cap(.outMute(out), "M", S.outKeySize, tl: o, tr: o, bl: i, br: i, band: nil, ctx)
                cap(.outSolo(out), "S", S.outKeySize, tl: i, tr: i, bl: o, br: o, band: nil, ctx)
            }
        }
        .frame(width: f.size.width + f.trailing, height: f.size.height, alignment: .topLeading)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// ONE PLAY — a half's PLAY: the lane button's ground ("lane 20 %" while it plays, held or not), its triangle (filled in the lane's colour, or an outline) and its fading (`euclideousHalfOpacity`). The band stays as it was.
    private func play(_ p: Int, tl: CGFloat, tr: CGFloat, accent: Color, _ ctx: GraphicsContext) {
        let show = s.shows[p], r = f.key(.halfPlay(p)), i = S.innerRadius, shape = rounded(r, tl: tl, tr: tr, bl: i, br: i), dim = euclideousHalfOpacity(show)
        ctx.fill(shape, with: .color(Color(tone: S.mKey)))
        if show.on { ctx.fill(shape, with: .color(accent.opacity(S.playFill * dim))) }
        var c = ctx; c.clip(to: shape); c.fill(Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: S.band)), with: .color(accent))
        let z = S.playTriangle, t = EuclideousPartPlayLampShape().path(in: CGRect(x: r.midX - z.width / 2, y: r.midY + S.band / 2 - z.height / 2, width: z.width, height: z.height))
        if show.on { ctx.fill(t, with: .color(accent.opacity(dim))) } else { ctx.stroke(t, with: .color(Color(tone: S.playOff).opacity(dim)), style: StrokeStyle(lineWidth: S.playStroke, lineJoin: .round)) }
    }
    /// §2.1–§2.3 — one key. M is red and S is yellow (Paul 2026-12-30): at rest the letter, lit the key, with dark ink. Its band or highlight and its lip stay.
    private func cap(_ k: OutKey, _ letter: String, _ size: CGFloat, tl: CGFloat, tr: CGFloat, bl: CGFloat, br: CGFloat, band: Color?, _ ctx: GraphicsContext) {
        let r = f.key(k), lit = s.isLit(k), shape = rounded(r, tl: tl, tr: tr, bl: bl, br: br), dim = s.dims(key: k) ? euclideousHalfOpacity(.empty) : 1, ink = Color(tone: k.isSolo ? S.solo : S.mute).opacity(dim)
        ctx.fill(shape, with: .color(lit ? ink : Color(tone: S.mKey)))
        var c = ctx; c.clip(to: shape)
        if k.isSolo { c.fill(Path(CGRect(x: r.minX, y: r.maxY - OutGridFrames.lip, width: r.width, height: OutGridFrames.lip)), with: S.shade(S.lip)) }      // the raised-key lip the routing buttons have
        else if let band { c.fill(Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: S.band)), with: .color(band)) }                                    // §2.1: a band 3 tall in the lane's colour, inside its shape
        else { c.fill(Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: 1)), with: .color(.fourfoldThemed(dark: 0xFFFFFF, light: 0xFFFFFF, darkAlpha: S.outKeyHighlight, lightAlpha: S.outKeyHighlight))) }   // §2.2
        ctx.draw(Text(letter).font(.system(size: size, weight: .heavy)).foregroundColor(lit ? Color(tone: S.litInk) : ink), at: CGPoint(x: r.midX, y: r.midY + (k.isSolo ? -OutGridFrames.lip / 2 : (band == nil ? 0 : S.band / 2))), anchor: .center)
    }
    /// §2.6 — "OUT", 4, and a right arrow 10 long and 7 tall with round ends, centred in the corner.
    private func corner(_ ctx: GraphicsContext) {
        let word = ctx.resolve(Text("OUT").font(.system(size: S.cornerSize, weight: .heavy)).foregroundColor(Color(tone: S.corner))), w = word.measure(in: CGSize(width: 200, height: 40)).width
        let c = f.corner, x = c.midX - (w + S.cornerGap + S.arrow.width) / 2
        ctx.draw(word, at: CGPoint(x: x, y: c.midY), anchor: .leading)
        let ax = x + w + S.cornerGap, tip = CGPoint(x: ax + S.arrow.width, y: c.midY)
        var a = Path()
        a.move(to: CGPoint(x: ax, y: c.midY)); a.addLine(to: tip)
        a.move(to: CGPoint(x: tip.x - S.arrow.height / 2, y: c.midY - S.arrow.height / 2)); a.addLine(to: tip); a.addLine(to: CGPoint(x: tip.x - S.arrow.height / 2, y: c.midY + S.arrow.height / 2))
        ctx.stroke(a, with: .color(Color(tone: S.corner)), style: StrokeStyle(lineWidth: S.arrowStroke, lineCap: .round, lineJoin: .round))
    }
    /// A rectangle with a radius of its own at each corner.
    private func rounded(_ r: CGRect, tl: CGFloat, tr: CGFloat, bl: CGFloat, br: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + tl, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - tr, y: r.minY)); p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + tr), radius: tr)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - br)); p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - br, y: r.maxY), radius: br)
        p.addLine(to: CGPoint(x: r.minX + bl, y: r.maxY)); p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - bl), radius: bl)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + tl)); p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + tl, y: r.minY), radius: tl)
        p.closeSubpath()
        return p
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
