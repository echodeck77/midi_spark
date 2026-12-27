//  PartPlayButton.swift — PLAY RIFF / PLAY STACK ferry (2026-11-07): the lane card's two part-switch buttons.
//
//  The play tile becomes PLAY RIFF and the SOLO tile becomes PLAY STACK (the notes part). A neutral tile with "PLAY" over the part name and a small lane-colour triangle LAMP that lights when the part is on and flashes as it plays —
//  "a hint of the play button they replace, without claiming to start or stop anything" (Paul). Every colour, the lamp geometry and the flash come from the pure functions in Derivations.swift (`euclideousPartPlay*`), so the drawing,
//  the tests and the flash decision cannot disagree. A tap switches the part through the page's `cardBackToggle` funnel (one undo step). Lane PLAY and lane SOLO leave the card — MIX keeps the strip play and the per-part solo.

import SwiftUI

/// §2.3 the lamp triangle, mapped from the 8×9 box's path bounds to the frame (a test shares the points via `EuclideousPartPlayLamp`).
struct EuclideousPartPlayLampShape: Shape {
    func path(in rect: CGRect) -> Path {
        let b = EuclideousPartPlayLamp.pathBounds
        func p(_ q: CGPoint) -> CGPoint { CGPoint(x: rect.minX + (q.x - b.minX) / b.width * rect.width, y: rect.minY + (q.y - b.minY) / b.height * rect.height) }
        var path = Path()
        let pts = EuclideousPartPlayLamp.points
        path.move(to: p(pts[0])); path.addLine(to: p(pts[1])); path.addLine(to: p(pts[2])); path.closeSubpath()
        return path
    }
}

/// PLAY BUTTONS RAIL+NOTE §2.2: which edge the running-part rail runs along — the tile squares those two corners and omits
/// that edge's stroke (the rail IS the edge). nil = off / the BUILD page ⇒ a full rounded-rect stroke on all four sides.
enum EuclideousTileRailEdge { case top, bottom }

/// LANE STRIP TIDY 2.1 (ferry 2026-12-26): a PLAY button's tile — radius `radius` on its corners, but square on the two along `square`, the edge its rail runs on (nil: all four round).
struct EuclideousTidyTile: Shape {
    var radius: CGFloat
    var square: EuclideousTileRailEdge?
    func path(in r: CGRect) -> Path {
        let rr = max(0, min(radius, min(r.width, r.height) / 2))
        guard let square else { return RoundedRectangle(cornerRadius: rr).path(in: r) }
        let far = square == .top ? r.maxY : r.minY, near = square == .top ? r.minY : r.maxY
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: near)); p.addLine(to: CGPoint(x: r.maxX, y: near))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: far), tangent2End: CGPoint(x: r.minX, y: far), radius: rr)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: far), tangent2End: CGPoint(x: r.minX, y: near), radius: rr)
        p.closeSubpath()
        return p
    }
}

/// §2 the button. `isNotes` picks RIFF vs STACK; `accent` is the lane colour; `on` is the part's state; `sounding` (§1.4) is
/// whether the part's held set is non-empty (the triangle 100 % vs 55 %); `railEdge` (§2.2) squares the rail-edge corners.
/// Frame defaults to the card's 44 × 44 (the play / SOLO tile).
struct EuclideousPartPlayButton: View {
    let isNotes: Bool
    let accent: Color
    let on: Bool
    var sounding: Bool = false
    var noteChip: EuclideousPartNoteChip? = nil   // §4: nil ⇒ the word PLAY; non-nil ⇒ a chip of the part's most recent note-on hit
    var drumNoteChip: EuclideousDrumPlayChip? = nil   // DRUM PITCH READOUTS (2026-12-04): a DRUM lane's own chip — the live emitted pitch, travel-coloured (comet afterglow). nil ⇒ the word PLAY (part off / stopped / nothing sounded).
    var railEdge: EuclideousTileRailEdge? = nil
    var tile = CGSize(width: EuclideousLaneCardMetrics.playButtonW, height: EuclideousLaneCardMetrics.cometRowH)
    var target: CGSize? = nil
    var axLabel: String = ""
    var heldByHeader: Bool = false   // HEADER v2 §3.5: this part's master is off while the lane's own part is on — the on-look button fades to 40 % (still tappable; nothing sounds) and VoiceOver says ", held by header"
    var riffSourceTab: Int? = nil    // RIFF SOURCE ferry §5.1: on the RIFF button of a READER, the source lane (0-based) shown as a small tab after "RIFF". Own ⇒ nil ⇒ unchanged.
    var riffSourceTabColor: Color = .clear
    var nameOverride: String? = nil  // DRUM LANE STRIP (2026-12-01, §2): a drum lane names the buttons PLAY DRUM / PLAY SWAP|LAYER instead of RIFF / STACK. nil ⇒ RIFF / STACK as built.
    var inert: Bool = false          // §2.2: the right (PLAY SWAP) button when swapOn is false — drawn at 42 % and takes no tap (the stored mode still shows).
    /// LANE STRIP TIDY (ferry 2026-12-26) §2: the lane this button is a strip's (0-based) and the ground the strip sits on. Set ⇒ the tidy look: an opaque "lane 20 %" fill with no outline when on, a lane100 band along its rail's
    /// edge with square corners there, radius 8 elsewhere, one name size, the 20 × 10 note chip. nil (the FILL tab's and MIX's own buttons, ferry 9.3) ⇒ as built.
    var lane: Int? = nil
    var ground = LaneStripTidy.cardGround
    // MOMENTARY PART SOLO (Paul 2026-12-03): press-and-hold this button past the project's 0.3 s hold to momentary-solo its part
    // (the lane card passes it; it is NOT the tap). `true` at the hold crossing, `false` on release; a hold never also toggles the
    // part (Paul: "should not affect the tap on/off behaviour"). nil (MIX's PLAY buttons — MIX has its own S buttons —, the BUILD
    // page) ⇒ no hold at all: tap-only, byte-identical to before.
    var onHold: ((Bool) -> Void)? = nil
    let onTap: () -> Void

    @GestureState private var pressed = false   // §1.5: filled #2B2D33 while a touch is down, cleared at once on release
    // MOMENTARY PART SOLO (Paul 2026-12-03): the tap-vs-hold machine (the SOLO button / header master / MIX emitter pattern — a
    // DragGesture(minimumDistance: 0) + a Task.sleep(holdSeconds), NOT a LongPressGesture). Only armed when `onHold` is set.
    @State private var press = EuclideousRingPress()
    @State private var holdTask: Task<Void, Never>? = nil

    private var type: EuclideousPartPlayType { lane == nil ? euclideousPartPlayType(height: tile.height, isNotes: isNotes) : euclideousPartPlayTidyType(height: tile.height, isNotes: isNotes) }   // COMPACT+STRIP STYLE §4.2: fixed sizes, name by part · TIDY 2.4: one size

    var body: some View {
        content
            .frame(width: tile.width, height: tile.height)
            .background(tileBackground)   // §1.1/§1.2/§1.5 no fill, a 1 pt #5B606A stroke, #2B2D33 while pressed
            .frame(width: target?.width ?? tile.width, height: target?.height ?? tile.height, alignment: .top)
            .contentShape(Rectangle())
            // §1.5/§1.6: ONE min-0 drag does the touch-down #2B2D33 highlight (updating) and the tap (onEnded, when the release is
            // within the tile). The earlier `.simultaneousGesture(DragGesture) + .onTapGesture` pair swallowed the tap — the
            // riff/stack toggle stopped working, so it all stays on this ONE gesture.
            // MOMENTARY PART SOLO (Paul 2026-12-03): when `onHold` is set, the SAME gesture also arms a 0.3 s hold timer on
            // touch-down; if it fires while still down the part momentary-solos (`onHold(true)`) and the release is a HOLD, not a
            // TAP — so a hold never toggles the part. `onHold == nil` ⇒ the timer is never armed and this is exactly the old tap.
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($pressed) { _, s, _ in s = true }
                    .onChanged { _ in
                        guard !inert, !press.down else { return }
                        press.touchDown()
                        guard onHold != nil else { return }   // tap-only callers arm no timer
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: UInt64(EuclideousRingPress.holdSeconds * 1_000_000_000))
                            guard !Task.isCancelled else { return }
                            if case .holdBegan = press.holdTimerFired() { onHold?(true) }   // held past 0.3 s → momentary-solo this part
                        }
                    }
                    .onEnded { v in
                        guard !inert else { return }   // §2.2: the inert PLAY SWAP button (swapOn false) takes no tap
                        finishPartPlay(ended: true, releaseIn: v.location)
                    }
            )
            // backstop: a touch cancelled without `.onEnded` (system gesture, scroll steal) still ends a started hold — the
            // deferred `if press.down` means a normal release (handled by onEnded first) makes this a no-op (the SOLO button's rule).
            .onChange(of: pressed) { p in
                guard !p else { return }
                Task { @MainActor in if press.down { finishPartPlay(ended: false, releaseIn: nil) } }
            }
            .onDisappear { if press.down { finishPartPlay(ended: false, releaseIn: nil) } }
            .opacity(inert ? 0.42 : (heldByHeader ? 0.4 : 1))   // §2.2 inert (swapOn off) 42 %; HEADER v2 §3.5: a part-on button under an off master fades
            .transaction { $0.animation = nil }   // §A4.6 looks change at once, with no ease
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(axLabel)
            .accessibilityValue((on ? "on" : "off") + (heldByHeader ? ", held by header" : "") + (riffSourceTab.map { ", reading lane \($0 + 1)" } ?? ""))   // §6.2 / §7.1 · HEADER v2 §10.4 · RIFF SOURCE §10.4
            .accessibilityAddTraits(.isButton)
            .ringToggleTrait()
    }

    /// MOMENTARY PART SOLO (Paul 2026-12-03): end the press. `.onEnded` (ended: true) resolves TAP vs HOLD by elapsed time
    /// (`EuclideousRingPress`): a HOLD (the 0.3 s timer fired) → `onHold(false)` and NEVER a tap; a TAP → `onTap()` only if the
    /// release was inside the tile (the original rule). The cancel backstop (ended: false) only unwinds a started hold — it never
    /// taps. `press.touchEnded()`/`touchCancelled()` reset `press.down`, so if onEnded ran first the deferred backstop is a no-op.
    private func finishPartPlay(ended: Bool, releaseIn loc: CGPoint?) {
        holdTask?.cancel(); holdTask = nil
        switch ended ? press.touchEnded() : press.touchCancelled() {
        case .tap:
            guard let loc else { break }   // a tap only comes from onEnded, which always carries the release point
            let w = target?.width ?? tile.width, h = target?.height ?? tile.height
            if (0...w).contains(loc.x) && (0...h).contains(loc.y) { onTap() }
        case .holdEnded, .holdBegan: onHold?(false)   // release of a momentary solo
        case .none: break
        }
    }

    private var content: some View {
        // COMPACT+STRIP STYLE §4.2: leading-aligned, 7 in from the leading edge (6 for STACK).
        VStack(alignment: .leading, spacing: type.lineGap) {
            topLine
            nameText
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, lane != nil ? LaneStripTidy.nameLead : (isNotes ? EuclideousPartPlayLook.leadInsetStack : EuclideousPartPlayLook.leadInsetRiff))   // TIDY 2.4: 7 for both
    }
    /// §4.1: line 1 is the triangle, then the word PLAY — or, while the part is running and has started a note, a chip of its
    /// most recent note-on hit (§4.2: 3 pt right of the triangle, filling to 3 pt inside the tile's right edge).
    @ViewBuilder private var topLine: some View {
        if lane != nil, drumNoteChip != nil || noteChip != nil {
            // TIDY 2.3: the chip is 20 × 10 and ends 6.5 before the button's trailing edge, centred on the triangle's height; the line keeps PLAY's height
            HStack(spacing: 0) {
                lamp
                Spacer(minLength: 0)
                if let drumNoteChip { drumChipView(drumNoteChip) } else if let noteChip { noteChipView(noteChip) }
            }
            .frame(maxWidth: .infinity).frame(height: type.playLineH)
            .padding(.trailing, LaneStripTidy.noteChipTrail)
        } else if let drumNoteChip {
            HStack(spacing: 3) { lamp; drumChipView(drumNoteChip) }   // DRUM PITCH READOUTS (2026-12-04): the drum's live pitch, travel-coloured
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 3)
        } else if let noteChip {
            HStack(spacing: 3) { lamp; noteChipView(noteChip) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 3)   // COMPACT+STRIP STYLE §4.2: the content leading inset handles the left; the chip fills to 3 pt from the right
        } else {
            HStack(spacing: type.lampGap) { lamp; playText }   // §A3.1 the lamp, then PLAY — centred as a group
        }
    }
    /// §4.3: the chip, drawn by the strip's OWN shared chip function into this frame — riff = the header chip (riff-map fill +
    /// its column label), stack = the footer split (one grey segment per voice). `sounding` gives 100 % + strokes, else 78 %.
    @ViewBuilder private func noteChipView(_ nc: EuclideousPartNoteChip) -> some View {
        let hH = LaneStripBandMetrics.bandH(T: tile.height)   // §4.2 the band height, as if the part were on (review B1: the one formula, no inline copy)
        Canvas { ctx, size in
            let slot = CGRect(origin: .zero, size: size)
            if isNotes {
                laneStripDrawFooterChip(&ctx, slot: slot, steps: 8, ranks: nc.ranks, sounding: nc.sounding, ground: ground, labelSize: tidyDigits(voices: nc.ranks.count))
            } else if let chip = nc.chip {
                laneStripDrawChip(&ctx, slot: slot, steps: 8, fill: .map(riffMapColour(column: chip.column, rank: chip.rank)), label: "\(chip.column)", hollow: chip.hollow, sounding: nc.sounding, ground: ground, labelSize: tidyDigits(voices: 1))
            }
        }
        .frame(maxWidth: lane == nil ? .infinity : LaneStripTidy.noteChipSize.width).frame(height: lane == nil ? hH : LaneStripTidy.noteChipSize.height)   // TIDY 2.3: 20 × 10
        .allowsHitTesting(false)   // §4.8: the chip never takes touches — a tap on it is a tap on the tile (it was eating the toggle)
    }
    /// DRUM PITCH READOUTS (2026-12-04): the drum lane's own chip — the live emitted pitch number on the travel-coloured fill,
    /// drawn by the SAME `laneStripDrawChip` the riff tile uses (identical radius / ink / sound-stroke). The brightness is already
    /// in `fill` (comet afterglow); opacity stays 1 so the number never fades. Non-interactive, like the melodic chip.
    @ViewBuilder private func drumChipView(_ nc: EuclideousDrumPlayChip) -> some View {
        let hH = LaneStripBandMetrics.bandH(T: tile.height)
        Canvas { ctx, size in
            laneStripDrawChip(&ctx, slot: CGRect(origin: .zero, size: size), steps: 8, fill: .rgb(nc.fill), label: nc.label, hollow: false, sounding: nc.sounding, ground: ground, labelSize: tidyDigits(voices: 1))
        }
        .frame(maxWidth: lane == nil ? .infinity : LaneStripTidy.noteChipSize.width).frame(height: lane == nil ? hH : LaneStripTidy.noteChipSize.height)   // TIDY 2.3: 20 × 10
        .allowsHitTesting(false)   // §4.8: a tap on the chip is a tap on the tile
    }
    /// TIDY 2.3: a lane strip's button chip has digits of 9 pt, or 8 pt for three voices or more; nil (the FILL tab's and MIX's buttons): the rows' own size.
    private func tidyDigits(voices: Int) -> CGFloat? { lane == nil ? nil : (voices >= LaneStripTidy.noteChipManyVoices ? LaneStripTidy.noteChipDigitsMany : LaneStripTidy.noteChipDigits) }
    private var playText: some View {
        Text("PLAY").font(.system(size: type.playSize, weight: .heavy, design: .monospaced)).tracking(type.playTracking).foregroundColor(Color(hex: EuclideousPartPlayLook.playInkHex))   // §4.2: #AAB0BA
            .lineLimit(1).frame(height: type.playLineH)
    }
    private var nameText: some View {
        let name = Text(nameOverride ?? (isNotes ? "STACK" : "RIFF")).font(.system(size: type.nameSize, weight: .heavy, design: .monospaced)).tracking(type.nameTracking)
            .foregroundColor(Color(hex: EuclideousPartPlayLook.nameInkHex)).lineLimit(1).truncationMode(.tail)   // §4.2: #F2F4F7 · §A3.4 truncate, never shrink
            .fixedSize(horizontal: false, vertical: true).frame(height: type.nameLineH)
        // RIFF SOURCE ferry §5.1: a reader's RIFF button carries the source lane as a small tab after the word, centred as a pair. (§5.2's top-trailing fallback at a tight width is device-owed — flagged.)
        if let src = riffSourceTab {
            return AnyView(HStack(spacing: 3) {
                name
                Text("\(src + 1)").font(.system(size: 7, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x0D0F14))
                    .frame(width: 11, height: 9).background(RoundedRectangle(cornerRadius: 2).fill(riffSourceTabColor))
            }.fixedSize())
        }
        return AnyView(name)
    }
    private var tileBackground: AnyView {
        // COMPACT+STRIP STYLE §4.2 (2026-11-26): no outline stroke. Fill #25272C at rest; while the part plays, lane100 @ 14 %
        // with a 1 pt inner lane100 @ 50 % stroke. (Replaces §1.1/§1.2's no-fill + #5B606A stroke; the rail-edge squaring is
        // dropped with the stroke — the 2 pt rail sits on the tile's edge. A tap still fills #2B2D33 while pressed.)
        if let lane {
            // LANE STRIP TIDY 2.1 / 2.2: no outline. On: "lane 20 %", opaque on the strip's ground, and a lane100 band 2 tall across the button along its rail's edge, whose two corners are square. Off: the resting fill, as
            // built. Radius 8 on every other corner. Pressed as built (2.5).
            // (The edge is the part's own, RIFF's the top and STACK's the bottom, whether or not a rail runs on from it: a card in random mode shows the buttons alone.)
            let edge: EuclideousTileRailEdge = isNotes ? .bottom : .top
            let shape = EuclideousTidyTile(radius: LaneStripTidy.buttonRadius, square: on ? edge : nil), fill = LaneStripTidy.buttonFill(lane: lane, ground: ground)
            return AnyView(ZStack(alignment: edge == .bottom ? .bottom : .top) {
                shape.fill(on ? Color.fourfoldThemed(red: Double(fill.r) / 255, green: Double(fill.g) / 255, blue: Double(fill.b) / 255) : Color(hex: EuclideousPartPlayLook.tileRestFillHex))
                if pressed { shape.fill(Color(hex: EuclideousPartPlayLook.tilePressedFillHex)) }
                if on { Rectangle().fill(accent).frame(height: LaneStripTidy.buttonBandH) }
            })
        }
        let radius = EuclideousPartPlayLook.tileRadius
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: radius).fill(on ? accent.opacity(EuclideousPartPlayLook.runFillAlpha) : Color(hex: EuclideousPartPlayLook.tileRestFillHex))
            if pressed { RoundedRectangle(cornerRadius: radius).fill(Color(hex: EuclideousPartPlayLook.tilePressedFillHex)) }
            if on { RoundedRectangle(cornerRadius: radius).inset(by: 0.5).stroke(accent.opacity(EuclideousPartPlayLook.runStrokeAlpha), lineWidth: 1) }
        })
    }

    /// §2.2: the tile stroke — a full rounded rect (nil), or an open 3-sided path with the rail edge omitted and its two
    /// corners square. `addArc(tangent1End:tangent2End:radius:)` rounds each far corner regardless of winding.
    private func tileStrokePath(_ r: CGRect, radius: CGFloat, open: EuclideousTileRailEdge?) -> Path {
        let rr = max(0, min(radius, min(r.width, r.height) / 2))
        guard let open else { return RoundedRectangle(cornerRadius: rr).path(in: r) }
        var p = Path()
        switch open {
        case .top:      // riff: the rail is on top — start at the square top-left, round the two bottom corners, end at the square top-right
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: rr)
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: rr)
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        case .bottom:   // stack: the rail is on the bottom — start at the square bottom-left, round the two top corners, end at the square bottom-right
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: rr)
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: rr)
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        }
        return p
    }

    /// §1.4 the lamp: the §2.3 triangle. ON = the lane colour (filled + a lane100 stroke), at 100 % while the part's held set
    /// is non-empty and `lampRestOpacity` (55 %) otherwise — no glow, no ease. OFF = no fill, a 1 pt #C9CDD4 outline.
    /// COMPACT+STRIP STYLE §4.2: the triangle lamp. ON (the part plays) = filled lane100, 100 % while the held set is non-empty
    /// and `lampRestOpacity` (55 %) otherwise. OFF (stopped) = a 1.1 pt #AAB0BA outline, rounded joins. No glow, no ease.
    private var lamp: some View {
        let sz = CGSize(width: type.lampW, height: type.lampH)
        return Group {
            if on {
                EuclideousPartPlayLampShape().fill(accent)
                    .frame(width: sz.width, height: sz.height)
                    .opacity(sounding ? 1 : EuclideousPartPlayLook.lampRestOpacity)
            } else {
                EuclideousPartPlayLampShape().stroke(Color(hex: EuclideousPartPlayLook.playInkHex), style: StrokeStyle(lineWidth: EuclideousPartPlayLook.lampOffStroke, lineJoin: .round))
                    .frame(width: sz.width, height: sz.height)
            }
        }
        .frame(width: sz.width, height: sz.height)
    }
}
