//  RatchPanelPainter.swift
//  The RATCH tab of the bottom-right panel (ferry "RATCH tab: a Euclid ratchet per emitter A–D", ratified 2026-10-28).
//
//  SwiftUI-only on purpose (GridUI seam rule: no UIKit, no AU frameworks), like `FXPanelPainter.swift`: every number — the layout, the strip's marks, the cells' text and bar, what a drag means, the VoiceOver words — comes from the pure
//  functions in `EmitterRatchetUI.swift` / Derivations.swift, so the drawing, the touch and the tests cannot disagree. This file paints what those return and routes the touches. The page owns the data (the document's
//  `EmitterRatchetSet`) and the edits (one undo step per toggle tap, value drag, double-tap reset and VoiceOver swipe); nothing here keeps state beyond the finger in flight.
//
//  The emitter-circle view the ferry says to reuse (`outCircle`, the lane cards' output circle) was deleted with the nine ports (2026-10-27, commit e054469); `EmitterRatchetDisc` is that look — the 28 pt disc, the 2 pt ring, the
//  11 pt heavy letter, the PULSE-timed flare — rebuilt as one small view from the deleted code and the ferry's numbers.

import SwiftUI

enum EmitterRatchetPalette {
    static let card = Color(hex: FourfoldStyle.card), cardEdge = Color(hex: FourfoldStyle.control), slot = Color(hex: 0x20232A), current = Color(hex: 0x2A2D34)
    static let disc = Color(hex: 0x2A2D34), restDot = Color(hex: 0x3A3E47), offRing = Color(hex: 0x3A3E47), rule = Color(hex: 0x262930)
    static let light = Color(hex: 0xDFE3EA), text = Color(hex: 0xF2F4F7), muted = Color(hex: 0x8A909A), ink = Color(hex: 0x0D0F14), pressedLabel = Color(hex: 0x2A2D34)
    // STEP-COUNT CLARITY (2026-11-03, device-owed): the "too gray" slots were #20232A, barely above the #1B1D23 card. The active steps now read as countable cells — a brighter two-tone beat shading (groups of four, A / B),
    // a brighter still current step, a clearer rest mark, and a 1 pt baseline under exactly the active length so you can see at a glance how many steps the pattern has.
    static let slotA = Color(hex: 0x31353F), slotB = Color(hex: 0x272B33), slotCurrent = Color(hex: 0x4A5262), restMark = Color(hex: 0x5B616D), baseline = Color(hex: 0x474D59)
}
private func heavyMono(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }

// MARK: - the toggle's disc (§4.3, §5.1–§5.3)

/// EMITTER TOKEN ferry (2026-11-07) §6.1: the RATCH toggle IS the token at 28 — ratchet ON → live, OFF → unused, its RATCHED flare (`f`) → playing (the token's playing look reproduces the old lane40 glow / lane20 wash / lane100 ring+1
/// this view used to draw by hand), output muted → the muted look whatever the ratchet state. The tap (at the call site) still toggles the ratchet. The old by-hand drawing is replaced by the shared token; `discSize` is still 28.
struct EmitterRatchetDisc: View {
    let letter: String
    let on: Bool
    let accent: Color
    let f: Double
    var outputMuted: Bool = false
    var body: some View {
        EuclideousEmitterTokenView(size: .d28, letter: letter,
                                   state: euclideousEmitterTokenEmitterState(muted: outputMuted, activity: f, anyRouted: on),
                                   lane: accent)
    }
}

// MARK: - the strip (§4.5, §5.3, §5.4)

/// The static layer of one strip: the 16 slots (those past STEPS draw nothing), the current slot's lighter fill, and each slot's bars (a hit) or dot (a rest). No time in here — the flare is its own layer.
private struct EmitterRatchetStripBase: View, Equatable {
    let slots: [CGRect]            // strip-local
    let r: EmitterRatchet
    let mask: UInt16
    let current: Int               // −1 = none
    var body: some View {
        Canvas { ctx, _ in
            typealias P = EmitterRatchetPalette
            typealias M = EmitterRatchetMetrics
            let last = min(slots.count, M.slotCount, max(0, r.steps)) - 1       // STEP-COUNT CLARITY: the index of the last active step
            guard last >= 0 else { return }
            // the baseline under exactly the active steps — a 1 pt ruler showing the pattern's length at a glance (the "too gray" fix: you can see how many steps there are even before reading the number)
            let base = CGRect(x: slots[0].minX, y: slots[0].maxY - 1, width: slots[last].maxX - slots[0].minX, height: 1)
            ctx.fill(RoundedRectangle(cornerRadius: 0.5).path(in: base), with: .color(P.baseline))
            // RATCH EXPAND §4.4: the bars reflect the STRIKES mode — FIX draws `strikes`, RANGE draws MAX with the MIN-onward faint, HIT draws each slot's own count (by its pre-OFFSET ordinal)
            let maskNoOffset = emitterRatchetEffectiveMaskNoOffset(r)   // EMITTER STRIP GESTURES: a hand-edited pattern bakes offset in
            let baseAlpha = emitterRatchetBarAlpha(chance: r.chance)
            for i in 0...last {
                let rect = slots[i]
                // beat shading in groups of four (A, B, A, B) so the steps are countable cells, not one gray smear; the current step is brighter still
                let tone = i == current ? P.slotCurrent : ((i / 4) % 2 == 0 ? P.slotA : P.slotB)
                ctx.fill(RoundedRectangle(cornerRadius: M.slotRadius).path(in: rect), with: .color(tone))
                if (mask >> UInt16(i)) & 1 != 0 {
                    let ord = emitterRatchetHitOrdinal(index: i, steps: r.steps, offset: r.offset, patternMaskNoOffset: maskNoOffset)
                    let bars = emitterRatchetStripBars(r, ordinal: ord)
                    for (k, b) in emitterRatchetBarRects(in: rect, strikes: bars.count).enumerated() {
                        ctx.fill(RoundedRectangle(cornerRadius: M.barRadius).path(in: b), with: .color(P.light.opacity(baseAlpha * (k >= bars.faintFrom ? 0.3 : 1))))   // §4.4: RANGE's MIN-onward bars read faint
                    }
                } else {
                    // a clearer rest mark than the old 2 × 2 #3A3E47 dot: a 3 pt dot in #5B616D, centred (the pure `emitterRatchetRestDot` stays 2 × 2 — test-pinned — so draw it here)
                    let d: CGFloat = 3
                    ctx.fill(Path(ellipseIn: CGRect(x: rect.midX - d / 2, y: rect.midY - d / 2, width: d, height: d)), with: .color(P.restMark))
                }
            }
        }
    }
}
/// The flare layer: the current slot's bars again in the striking lane's colour — lane100 on a RATCHED hit, lane100 at 35 % on a MISSED one — fading on the PULSE flash timing.
private struct EmitterRatchetStripFlare: View {
    let slots: [CGRect]
    let r: EmitterRatchet
    let mask: UInt16
    let current: Int
    let flare: EmitterRatchetFlare?
    let accent: Color
    var body: some View {
        Canvas { ctx, _ in
            guard let fl = flare, current >= 0, current < slots.count, current < r.steps, (mask >> UInt16(current)) & 1 != 0 else { return }
            let alpha = fl.ratcheted ? fl.f : 0.35 * fl.f
            // RATCH EXPAND §4.4: flash the same bar count the base drew for this slot (RANGE = MAX, HIT = this slot's count)
            let maskNoOffset = emitterRatchetEffectiveMaskNoOffset(r)   // EMITTER STRIP GESTURES: a hand-edited pattern bakes offset in
            let ord = emitterRatchetHitOrdinal(index: current, steps: r.steps, offset: r.offset, patternMaskNoOffset: maskNoOffset)
            for b in emitterRatchetBarRects(in: slots[current], strikes: emitterRatchetStripBars(r, ordinal: ord).count) {
                ctx.fill(RoundedRectangle(cornerRadius: EmitterRatchetMetrics.barRadius).path(in: b), with: .color(accent.opacity(alpha)))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - RATCH v2 ferry (2026-11-15) §4 — the redrawn strip (one view, collapsed + expanded)

/// §4.2 the slot fills · §4.3 the current outline · §4.4 the in-cell strike marks · §4.5 the RATCHED/MISSED flare recolouring the flaring hit's marks · §4.6 the PER HIT count row. All geometry from `euclideousRatchetStripV2` — this only paints.
struct EmitterRatchetStripV2View: View {
    let size: CGSize
    let r: EmitterRatchet
    let current: Int
    let expanded: Bool
    let flare: EmitterRatchetFlare?
    let flareSlot: Int
    let accent: Color
    var hitFill: Color? = nil    // DRUM RATCH ON THE LANES §4.6: the lane tab's own hit-slot fill (mixed 24 % towards `hitTint`) and mark padding (nil = as built)
    var hitTint: Color? = nil
    var pad: CGSize? = nil
    var body: some View {
        let s = euclideousRatchetStripV2(size: size, r: r, current: current, expanded: expanded, pad: pad)
        let bodyH = size.height - s.countRowH
        return Canvas { ctx, _ in
            for slot in s.slots {
                let cell = CGRect(x: slot.rect.minX, y: 0, width: slot.rect.width, height: bodyH)
                ctx.fill(RoundedRectangle(cornerRadius: s.radius).path(in: cell), with: .color(slot.isHit ? (hitFill ?? Color(hex: 0x383C46)) : Color(hex: 0x1F2228)))   // §4.2
                if slot.isHit, let hitTint { ctx.fill(RoundedRectangle(cornerRadius: s.radius).path(in: cell), with: .color(hitTint.opacity(0.24))) }
                if slot.isCurrent {   // §4.3 a 1.5 pt inner outline on top of the base fill
                    ctx.stroke(RoundedRectangle(cornerRadius: s.radius).path(in: cell.insetBy(dx: 0.75, dy: 0.75)), with: .color(Color(hex: 0xF2F4F7)), lineWidth: 1.5)
                }
                if s.countRowH > 0 && slot.isHit && slot.count > 0 {   // §4.6 the PER HIT count, centred in the bottom row
                    ctx.draw(Text("\(slot.count)").font(heavyMono(10)).foregroundColor(Color(hex: 0xF2F4F7)), at: CGPoint(x: cell.midX, y: bodyH + s.countRowH / 2))
                }
            }
            for mark in s.marks {   // §4.4 the strike marks (#F2F4F7 at the computed alpha)
                ctx.fill(RoundedRectangle(cornerRadius: 1).path(in: mark.rect), with: .color(Color(hex: 0xF2F4F7).opacity(mark.alpha)))
            }
            if let fl = flare, fl.f > 0.001 {   // §4.5 recolour the flaring hit's marks (spilled ones included) in the lane colour
                let a = (fl.ratcheted ? fl.f : 0.35 * fl.f)
                for mark in s.marks where mark.slot == flareSlot {
                    ctx.fill(RoundedRectangle(cornerRadius: 1).path(in: mark.rect), with: .color(accent.opacity(a)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - EMITTER STRIP GESTURES (2026-11-18) — the main Euclid lanes' gestures on the RATCH / VEL strips

/// Overlays `EuclidGesturePad` on one emitter output's 16-slot strip so it takes the SAME gestures the lane cards'
/// comet rows do (Paul: "ensure they allow the same gestures as the main Euclid lanes"): a one-finger VERTICAL drag
/// changes HITS (up adds, down thins), a HORIZONTAL drag moves OFFSET, a PINCH changes STEPS — each snapshot-relative,
/// so one finger-drag is one undo step and the finger maps to an absolute value (the `euclideousApplyRhythm*` pattern).
/// Paul's "Simpler" model (2026-11-18): a hits/offset/steps gesture just REGENERATES the Euclidean pattern — there are
/// no modes, no inert sliders, no revert control; a single TAP toggles a step (`onTapStep`; nil installs no tap
/// recognizer, so slice 1 has drag/pinch only). Type-agnostic (it was shared with the emitter VEL tab, removed 2026-12-17):
/// the caller passes the field's current value and commits the clamped target through its own
/// `onEdit(newStep:)` funnel (the same `EmitterRatchetField.setting` the cells use).
struct EmitterStripGesturePad: View {
    let hits: Int                 // the output's current HITS / OFFSET — the snapshot taken at a gesture's first tick
    let offset: Int
    let slotPitch: CGFloat        // one slot's width, so a drag of one slot moves OFFSET by one step (Paul 2026-10-06)
    let slotRects: [CGRect]       // the 16 strip-local slots — a tap's x picks the step
    let onHitsTarget: (Bool, Int) -> Void     // (first-of-gesture, absolute target HITS)
    let onOffsetTarget: (Bool, Int) -> Void   // (first-of-gesture, absolute target OFFSET)
    let onSteps: (Bool, Int) -> Void          // (first-of-gesture, incremental STEPS delta — pinch)
    let onDragEnd: () -> Void
    var onTapStep: ((Int) -> Void)? = nil
    @State private var hitsBase = 0        // @State applies to ONE var per declaration (not `var a = 0, b = 0`)
    @State private var offsetBase = 0
    @State private var hitsAccum = 0
    @State private var offsetAccum = 0
    @State private var firstOfGesture = true
    @State private var active = false
    // An EXPLICIT internal init: the `@State private var`s above would otherwise make the synthesized memberwise
    // initializer PRIVATE (the SwiftUI gotcha), and this view may be constructed from another file.
    init(hits: Int, offset: Int, slotPitch: CGFloat, slotRects: [CGRect],
         onHitsTarget: @escaping (Bool, Int) -> Void, onOffsetTarget: @escaping (Bool, Int) -> Void,
         onSteps: @escaping (Bool, Int) -> Void, onDragEnd: @escaping () -> Void, onTapStep: ((Int) -> Void)? = nil) {
        self.hits = hits; self.offset = offset; self.slotPitch = slotPitch; self.slotRects = slotRects
        self.onHitsTarget = onHitsTarget; self.onOffsetTarget = onOffsetTarget; self.onSteps = onSteps
        self.onDragEnd = onDragEnd; self.onTapStep = onTapStep
    }
    private func begin() {
        guard !active else { return }
        active = true; hitsBase = hits; offsetBase = offset; hitsAccum = 0; offsetAccum = 0; firstOfGesture = true
    }
    /// ONE undo burst per GESTURE, not per axis: the first delta of any kind opens the step (`newStep` true), the rest coalesce.
    private func mark() -> Bool { let f = firstOfGesture; firstOfGesture = false; return f }
    var body: some View {
        EuclidGesturePad(
            // DRAG DIRECTION (Paul 2026-11-19): negate like the main Euclid lanes' own rotate handler
            // (`euclideousApplyAllRhythmX`: `rotate - d`). `offset` here IS the raw `euclideousHitPatternInto(rotate:)`
            // value, which LEFT-rotates for a positive offset — so to make the hits move the SAME way as the finger
            // (slide LEFT → hits move left), a rightward drag (`d > 0`) must DECREASE offset. Was `+= d`, which moved
            // the hits opposite the finger (the reported bug).
            onRotateDelta: { d in begin(); offsetAccum -= d; onOffsetTarget(mark(), offsetBase + offsetAccum) },
            onHitsDelta:   { d in begin(); hitsAccum += d;  onHitsTarget(mark(), hitsBase + hitsAccum) },
            onStepsDelta:  { d in begin(); onSteps(mark(), d) },
            onAllRotateDelta: { _ in },   // no "every output" gesture for the emitters (each A–D is independent)
            onAllHitsDelta:   { _ in },
            onDragState: { point, _ in if point != nil { begin() } else { active = false; onDragEnd() } },
            rotateStepPt: slotPitch,
            onTap: onTapStep.map { cb in { (p: CGPoint) in
                // NEAREST slot centre by x (like the lane strip's `euclideousStripStepAtX`): the 2–3 pt gaps between
                // slots belong to their neighbours, so a tap never lands in a dead zone.
                var best: Int? = nil; var bestD = CGFloat.greatestFiniteMagnitude
                for (i, rect) in slotRects.enumerated() { let d = abs(p.x - rect.midX); if d < bestD { bestD = d; best = i } }
                if let i = best { cb(i) }
            } }
        )
    }
}

// MARK: - RATCH v2 §5.4/§6.6 — the ×2 ×3 ×4 strike-count chips (collapsed + expanded)

/// Three chips; a tap toggles a count in/out of COUNTS (one undo step). When PER HIT is on the group shows a single lit "PER HIT" chip (the collapsed one opens the expanded view via `onPerHitChip`, §8.1).
struct EmitterRatchetChipGroup: View {
    let r: EmitterRatchet
    let size: CGSize
    let output: Int
    var chipH: CGFloat = 22
    var fontSize: CGFloat = 12
    let onChip: (Int) -> Void
    var onPerHitChip: (() -> Void)? = nil
    private var owner: String { emitterRatchetOwner(output) }
    var body: some View {
        Group {
            if r.perHitResolved {
                Text("PER HIT").font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(10 * 0.04).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundColor(Color(hex: 0x0D0F14))
                    .frame(width: size.width > 0 ? size.width : nil, height: chipH).frame(maxWidth: size.width > 0 ? nil : .infinity)   // width 0 = a flexible group (the expanded row sizes it via maxWidth); a real width pins the collapsed group
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xDFE3EA)))
                    .contentShape(Rectangle()).onTapGesture { onPerHitChip?() }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(owner) strikes per hit" + (onPerHitChip != nil ? ", open settings" : ""))
                    .accessibilityAddTraits(.isButton)
            } else {
                HStack(spacing: 3) {
                    ForEach([2, 3, 4], id: \.self) { c in
                        let lit = r.countLit(c)
                        Text("\u{00D7}\(c)").font(.system(size: fontSize, weight: .heavy, design: .monospaced)).monospacedDigit()
                            .foregroundColor(lit ? Color(hex: 0x0D0F14) : Color(hex: 0x6E737C))
                            .frame(maxWidth: .infinity).frame(height: chipH)
                            .background(RoundedRectangle(cornerRadius: 6).fill(lit ? Color(hex: 0xDFE3EA) : Color(hex: 0x20232A)))
                            .contentShape(Rectangle()).onTapGesture { onChip(c) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(owner), \(c) strikes").accessibilityValue(lit ? "on" : "off")
                            .accessibilityAddTraits(lit ? [.isButton, .isSelected] : [.isButton])
                    }
                }
                .frame(width: size.width > 0 ? size.width : nil, height: chipH).frame(maxWidth: size.width > 0 ? nil : .infinity)   // RATCH v2 review fix: width 0 (the expanded STRIKES row) ⇒ a flexible group that fills via the outer maxWidth, instead of collapsing to 0
            }
        }
    }
}

/// §6.6 the PER HIT switch: 72 × 26, off #20232A/#AAB0BA, on #DFE3EA/#0D0F14. One undo step (§8.2).
struct EmitterRatchetPerHitSwitch: View {
    let on: Bool
    let output: Int
    let onTap: () -> Void
    var body: some View {
        Text("PER HIT").font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(8 * 0.04).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundColor(on ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA))
            .frame(width: 72, height: 26)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color(hex: 0xDFE3EA) : Color(hex: 0x20232A)))
            .contentShape(Rectangle()).onTapGesture(perform: onTap)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(emitterRatchetOwner(output)) strikes per hit").accessibilityValue(on ? "on" : "off")
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
    }
}

/// §6.9/§8.4/§8.5 a BEND / DEPTH value cell: fill #20232A, label over the value; a relative vertical drag maps through `map`, a double tap resets. One undo step per gesture.
struct EmitterRatchetValueDragCell: View {
    let label: String
    let value: Int
    let valueText: String
    let map: (Int, CGFloat) -> Int
    let resetValue: Int
    let a11y: String
    let a11yValue: String
    let step: Int
    let onSet: (Bool, Int) -> Void   // (isFirstOfGesture, newValue)
    let onDragEnd: () -> Void
    @State private var start: Int? = nil
    @GestureState private var gestureLive = false            // false again when the system CANCELS the touch: `onEnded` never runs then (as on the value cells beside it)
    private func finish() { if start != nil { start = nil; onDragEnd() } }
    var body: some View {
        VStack(spacing: 4) {
            Text(label).font(.system(size: 7, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
            Text(valueText).font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x20232A)))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .updating($gestureLive) { _, live, _ in live = true }
            .onChanged { v in let s = start ?? value; let first = start == nil; start = s; onSet(first, map(s, v.translation.height)) }
            .onEnded { _ in finish() })
        .onChange(of: gestureLive) { live in if !live { finish() } }   // a cancelled touch (review 2026-12-26): the next drag began from this one's start, so the value jumped, and it had no undo step of its own
        .simultaneousGesture(TapGesture(count: 2).onEnded { onSet(true, resetValue) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11y).accessibilityValue(a11yValue)
        .accessibilityAdjustableAction { dir in onSet(true, value + (dir == .increment ? step : -step)) }   // §9.5 a swipe = one step, one undo step (the setter clamps)
    }
}

// MARK: - one value cell (§4.6, §5.5, §6.2)

/// One of the six readout cells: a label, the value, a bar showing the value's share of its range. Dragging up raises the value and down lowers it (starting once the touch has moved 6 pt); a double tap resets it; a single tap does
/// nothing. While a finger is down the cell fills #DFE3EA and draws in ink.
struct EmitterRatchetCell: View {   // (not private: the DRUM lanes' RATCH tab uses it, DRUM RATCH ON THE LANES §4.3)
    let output: Int
    let field: EmitterRatchetField
    let r: EmitterRatchet
    let size: CGSize
    let leadingRule: Bool
    let onEdit: (Bool, @escaping (inout EmitterRatchetSet) -> Void) -> Void
    let onDragEnd: () -> Void                                     // the page drops the drag's undo step when it ended where it began
    @State private var pressed = false
    @State private var drag: EmitterRatchetCellDrag? = nil
    @State private var dragEdited = false
    @GestureState private var gestureLive = false            // false again when the system CANCELS the touch (a call, a Control Center swipe): `onEnded` never runs then, so this is what closes the drag (as on the card backs' pads)

    private func finishDrag() {
        let edited = dragEdited
        pressed = false; drag = nil; dragEdited = false
        if edited { onDragEnd() }
    }

    var body: some View {
        typealias P = EmitterRatchetPalette
        typealias M = EmitterRatchetMetrics
        let label = Text(field.label).font(heavyMono(7)).tracking(7 * 0.06).foregroundColor(pressed ? P.pressedLabel : P.muted)
        let value = Text(emitterRatchetValueText(field, r)).font(heavyMono(12)).monospacedDigit().foregroundColor(pressed ? P.ink : P.text)   // STACKED (2026-11-03): a bigger number now that it has its own line
        let trackW = max(0, size.width - 2 * M.progressInset)
        let fillW = trackW * CGFloat(emitterRatchetBarShare(field, r))
        let i = output, f = field
        return ZStack(alignment: .topLeading) {
            if pressed { RoundedRectangle(cornerRadius: M.cellPressedRadius).fill(P.light) }
            if leadingRule && !pressed { Rectangle().fill(P.rule).frame(width: 1, height: size.height) }
            // STACKED (2026-11-03): label over value, each on its own full-width line — so six cells fit and the number reads big. The LABEL truncates on a narrow cell, never the value ("RESTART" → "RESTA…", never "FRE…"; §4.9: truncate, never shrink).
            VStack(spacing: 0) {
                label.lineLimit(1)
                value.lineLimit(1).fixedSize()
            }
                .frame(width: size.width, alignment: .center)
                .padding(.top, 0)   // the number ends above the bar (2026-12-16: the bar was drawn through it)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: M.progressHeight / 2).fill(pressed ? P.ink.opacity(0.18) : P.rule).frame(width: trackW, height: M.progressHeight)
                RoundedRectangle(cornerRadius: M.progressHeight / 2).fill(pressed ? P.ink : P.muted).frame(width: fillW, height: M.progressHeight)
            }
            .padding(.leading, M.progressInset)
            .padding(.top, size.height - M.progressBottom - M.progressHeight)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        // The drag FIRST, the double tap after it (2026-12-26). With the double tap first, iPadOS 17.5 kept the drag waiting until the touch could no longer be a tap, which the gesture system before iPadOS 18 decides at about 45 pt of travel:
        // a shorter drag did nothing at all, a longer one began with a jump (four steps of HITS). iPadOS 18.6 and 26.5 take either order (`FourfoldUndoAuditTests.testRatch_…` on each; the order is held by `EmitterRatchetTests`).
        .gesture(
            DragGesture(minimumDistance: emitterRatchetDragActivation)
                .updating($gestureLive) { _, live, _ in live = true }
                .onChanged { v in
                    pressed = true
                    var d = drag ?? EmitterRatchetCellDrag(r)
                    if drag == nil { drag = d; dragEdited = false }
                    // compare the WHOLE ratchet, not just this field's value: STRIKES is a MASTER drag (§7.5) that in RANGE moves MIN and MAX together, which `f.value(of:)` (= strikes) would not see
                    let up = -v.translation.height
                    if d.reached(f, travelUp: up) != r {
                        // written into the ratchet as it is when the write is made, which may no longer be the one the drag began on (`EmitterRatchetCellDrag`)
                        onEdit(!dragEdited) { set in set[i] = d.write(f, travelUp: up, into: set[i]) }
                        drag = d; dragEdited = true   // one undo step per drag
                    }
                }
                .onEnded { _ in finishDrag() }
        )
        .onTapGesture(count: 2) { onEdit(true) { $0[i] = f.reset(in: $0[i]) } }          // §6.2: a double tap resets the cell (HITS and OFFSET clamped by STEPS)
        .onChange(of: gestureLive) { live in
            if !live { finishDrag() }   // a cancelled touch: no stale fill, no stale start value, and the next drag is its own undo step
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(emitterRatchetCellLabel(output: output, field, r))
        .accessibilityAdjustableAction { dir in
            let delta = dir == .increment ? f.step : -f.step
            onEdit(true) { $0[i] = f.setting(f.value(of: $0[i]) + delta, in: $0[i]) }    // §8.4: each swipe changes the value by one step (CHANCE 5), one undo step
        }
        .accessibilityAction { onEdit(true) { $0[i] = f.reset(in: $0[i]) } }   // §8.4 "Double-tap resets": a VoiceOver double-tap ACTIVATES the element (it never fires a count-2 tap gesture), so the default action is the reset
    }
}

// MARK: - the config button (RATCH EXPAND §4)

/// The collapsed card's config button: a sliders glyph in a 44-wide full-height target on the card's right edge. Tapping it expands that one emitter across the whole panel. OPEN: the plate fills #DFE3EA and the glyph inks dark; CLOSED: a hairline plate, a muted glyph.
struct EmitterRatchetConfigButton: View {
    let output: Int
    let open: Bool
    let onTap: () -> Void
    var body: some View {
        typealias P = EmitterRatchetPalette
        return ZStack {
            RoundedRectangle(cornerRadius: 8).fill(open ? P.light : P.slot)
            RoundedRectangle(cornerRadius: 8).strokeBorder(open ? Color.clear : P.offRing, lineWidth: 1)
            Image(systemName: "slider.horizontal.3").font(.system(size: 16, weight: .semibold))
                .foregroundColor(open ? P.ink : P.muted)
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(emitterRatchetConfigLabel(output: output))
        .accessibilityValue(emitterRatchetConfigValue(open: open))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - the tab

/// The RATCH tab: four cards A–D (toggle · strip · four cells · config button), laid out by `emitterRatchetLayout`. `playing` keeps the flare layers animating (and for the 1.5 s after a stop).
struct EuclideousRatchetPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion   // PERF (2026-11-20): caps the TimelineView frame rate
    let layout: EmitterRatchetLayout
    let ratchets: EmitterRatchetSet
    let accents: [Color]
    /// EMITTER TOKEN §6.1: is output A–D muted (its MUTE-tab gate has any cell cleared) — the toggle shows the muted look.
    var outputMuted: [Bool] = [false, false, false, false]
    let counts: String?                          // "hits" / "steps" in a dev build (FX COUNTS), nil in release — read by the strip's VoiceOver label
    let playing: Bool
    let pulseScale: Double
    let strikes: () -> [[EuclideousPulseStrike]] // the PULSE feed's strikes per lane
    @ObservedObject var live: EmitterRatchetLive
    let onEdit: (Bool, @escaping (inout EmitterRatchetSet) -> Void) -> Void
    let onDragEnd: () -> Void
    var expandedOutput: Int? = nil                 // RATCH EXPAND §4: which emitter's config button reads OPEN (nil = all collapsed)
    var onConfig: (Int) -> Void = { _ in }         // tap a config button → expand that emitter (view-state only, never an undo step; §7.8)

    var body: some View {
        typealias P = EmitterRatchetPalette
        typealias M = EmitterRatchetMetrics
        let innerH = max(0, layout.cardHeight - 2 * M.padVertical)
        let stripW = layout.strip.width
        return VStack(alignment: .leading, spacing: M.gap) {
            ForEach(0..<4, id: \.self) { x in card(x, innerH: innerH, stripW: stripW) }
        }
        .padding(.top, M.top)
    }

    private func card(_ x: Int, innerH: CGFloat, stripW: CGFloat) -> some View {
        typealias P = EmitterRatchetPalette
        typealias M = EmitterRatchetMetrics
        let r = ratchets[x]
        // EMITTER STRIP GESTURES (2026-11-18): the RATCH v2 strip's OWN `n`-slot rects (strip-local) — the gesture pad's
        // offset pitch + tap hit-test read these, so a drag of one VISIBLE slot moves OFFSET one step (not the old
        // fixed-16 `layout.slots`, which the redrawn strip no longer uses).
        let stripSlots = euclideousRatchetStripV2(size: CGSize(width: stripW, height: M.stripHeight), r: r, current: -1, expanded: false).slots.map { $0.rect }
        let current = live.index(x) ?? -1
        let flareSlot = live.flareIndex(x) ?? current       // the flare outlives a stop (its 1.5 s afterglow) though the highlighted slot clears
        let accentOf: (Int) -> Color = { accents[max(0, min(accents.count - 1, $0))] }
        return HStack(alignment: .top, spacing: 0) {
            // the toggle target: 44 × the card's inner height, the disc centred in it (§4.3)
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60, reduceMotion: reduceMotion), paused: !playing)) { tl in
                let now = tl.date.timeIntervalSinceReferenceDate
                let fl = emitterRatchetFlare(output: x, strikes: strikes(), now: now, scale: pulseScale)
                let ratcheted = fl?.ratcheted == true ? fl : nil
                EmitterRatchetDisc(letter: emitterRatchetLetters[x], on: r.on, accent: ratcheted.map { accentOf($0.lane) } ?? .clear, f: ratcheted?.f ?? 0, outputMuted: x < outputMuted.count && outputMuted[x])
            }
            .frame(width: M.toggleWidth, height: innerH)
            .contentShape(Rectangle())
            .onTapGesture { onEdit(true) { $0[x] = $0[x].toggledOn() } }   // RATCH LENGTH: arming an untouched ratchet stamps the always-sounds default (AUTO + light FADE)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(emitterRatchetToggleLabel(output: x))
            .accessibilityValue(emitterRatchetToggleValue(on: r.on) + ((x < outputMuted.count && outputMuted[x]) ? ", output muted" : ""))   // EMITTER TOKEN §8.2
            .accessibilityAddTraits(.isButton)
            .ringToggleTrait()
            Spacer().frame(width: M.toggleGap)
            // the right column (§4.4): the strip, 4 below it the readout row; 42 % while the emitter is off but still live (§5.2)
            VStack(spacing: M.stripGap) {
                // RATCH v2 (2026-11-15): the redrawn strip (STEPS slots, in-cell marks, the current outline, the flare recolouring the flaring hit's marks).
                TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60, reduceMotion: reduceMotion), paused: !playing)) { tl in
                    let fl = emitterRatchetFlare(output: x, strikes: strikes(), now: tl.date.timeIntervalSinceReferenceDate, scale: pulseScale)
                    EmitterRatchetStripV2View(size: CGSize(width: stripW, height: M.stripHeight), r: r, current: current, expanded: false, flare: fl, flareSlot: flareSlot, accent: fl.map { accentOf($0.lane) } ?? .clear)
                }
                .frame(width: stripW, height: M.stripHeight, alignment: .topLeading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(emitterRatchetStripLabel(output: x, r, counts: counts))
                // EMITTER STRIP GESTURES (2026-11-18): the lane-card gestures on this output's strip — up/down = HITS,
                // left/right = OFFSET, pinch = STEPS (the "Simpler" model: each regenerates the Euclidean pattern).
                .overlay(
                    EmitterStripGesturePad(
                        hits: r.hits, offset: r.offset,
                        slotPitch: stripSlots.count >= 2 ? stripSlots[1].minX - stripSlots[0].minX : stripW / CGFloat(max(1, r.steps)),
                        slotRects: stripSlots,
                        onHitsTarget:   { first, t in onEdit(first) { $0[x] = EmitterRatchetField.hits.setting(t, in: $0[x]) } },
                        onOffsetTarget: { first, t in onEdit(first) { $0[x] = EmitterRatchetField.offset.setting(t, in: $0[x]) } },
                        onSteps:        { first, d in onEdit(first) { $0[x] = EmitterRatchetField.steps.setting($0[x].steps + d, in: $0[x]) } },
                        onDragEnd: onDragEnd,
                        onTapStep:      { i in onEdit(true) { $0[x] = emitterRatchetToggleStep($0[x], step: i) } }   // a TAP toggles one step (hand-edit)
                    )
                    .frame(width: stripW, height: M.stripHeight)
                )
                HStack(spacing: 0) {
                    // RATCH v2 §5.4: STEPS · HITS · OFFSET, then the ×2 ×3 ×4 chip group (the old STRIKES master-drag cell is retired).
                    ForEach(Array(emitterRatchetCollapsedFields.enumerated()), id: \.offset) { c, field in
                        EmitterRatchetCell(output: x, field: field, r: r, size: layout.cells[min(c, layout.cells.count - 1)].size, leadingRule: c > 0, onEdit: onEdit, onDragEnd: onDragEnd)
                    }
                    if let cg = layout.chipGroup {
                        Spacer().frame(width: M.toggleGap)
                        EmitterRatchetChipGroup(r: r, size: cg.size, output: x, chipH: 22, fontSize: 12,
                                                onChip: { c in onEdit(true) { $0[x] = $0[x].togglingCount(c) } },
                                                onPerHitChip: { onConfig(x) })   // §8.1: the collapsed PER HIT chip opens the expanded view
                    }
                }
            }
            .frame(width: stripW)
            .opacity(r.on ? 1 : 0.42)
            // RATCH EXPAND §4: the config button on the card's right edge (full strength even when the emitter is off — it opens the editor, it is not part of the emitter's own state)
            if layout.config != nil {
                Spacer().frame(width: M.toggleGap)
                EmitterRatchetConfigButton(output: x, open: expandedOutput == x, onTap: { onConfig(x) })
                    .frame(width: M.configWidth, height: innerH)
            }
        }
        .padding(EdgeInsets(top: M.padVertical, leading: 0, bottom: M.padVertical, trailing: M.padRight))
        .frame(width: layout.cards.first?.width ?? 0, height: layout.cardHeight, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: M.cardRadius).fill(P.card))
    }
}

// MARK: - a reusable segmented control (RATCH EXPAND §5)

/// A row of equal pill buttons; the selected one fills #DFE3EA and inks dark. Used for STRIKES mode (FIX · RANGE · HIT) and GAP (FIT · 1/8 · 1/16 · 1/16T · 1/32).
struct EmitterRatchetSegmented: View {
    let options: [String]
    let selected: Int
    let height: CGFloat
    let groupLabel: String            // VoiceOver: the control's name ("Strikes mode" / "Strike gap")
    let onSelect: (Int) -> Void
    var body: some View {
        typealias P = EmitterRatchetPalette
        return HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let sel = i == selected
                Text(options[i]).font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(sel ? P.ink : P.light)
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 6).fill(sel ? P.light : P.slot))
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(i) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(groupLabel) \(options[i])")
                    .accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(height: height)
    }
}

// MARK: - a +/- stepper for RANGE's MIN / MAX (RATCH EXPAND §5)

private struct EmitterRatchetMiniStepper: View {
    let label: String
    let value: Int
    let a11y: String
    let onStep: (Int) -> Void
    var body: some View {
        typealias P = EmitterRatchetPalette
        return VStack(spacing: 3) {
            Text(label).font(.system(size: 7, weight: .heavy, design: .monospaced)).tracking(7 * 0.06).foregroundColor(P.muted).lineLimit(1)
            HStack(spacing: 6) {
                glyph("minus") { onStep(-1) }
                Text("\(value)").font(.system(size: 14, weight: .heavy, design: .monospaced)).monospacedDigit().foregroundColor(P.text).frame(minWidth: 16)
                glyph("plus") { onStep(1) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11y)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { d in onStep(d == .increment ? 1 : -1) }
    }
    private func glyph(_ name: String, _ tap: @escaping () -> Void) -> some View {
        Image(systemName: name).font(.system(size: 11, weight: .bold)).foregroundColor(EmitterRatchetPalette.light)
            .frame(width: 26, height: 26).background(RoundedRectangle(cornerRadius: 6).fill(EmitterRatchetPalette.slot))
            .contentShape(Rectangle()).onTapGesture(perform: tap)
    }
}

// MARK: - the expanded view (RATCH EXPAND §5)

/// One emitter fills the whole panel: an A–D disc column on the left to switch which emitter is open, then the editor — a big strip, the value row (STEPS · HITS · OFFSET · CHANCE · RESTART + a collapse button), the STRIKES block
/// (FIX · RANGE · HIT and its count / MIN·MAX / per-hit editing) and the GAP block. CUT · SPILL is hidden (§0.2 — SPILL falls back to CUT this build). Every data edit is one undo step through `onEdit`; opening / switching / collapsing is view-state only (§7.8).
struct EmitterRatchetExpandedView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion   // PERF (2026-11-20): caps the TimelineView frame rate
    let output: Int
    let bodySize: CGSize
    let portrait: Bool
    let ratchets: EmitterRatchetSet
    let accents: [Color]
    var outputMuted: [Bool] = [false, false, false, false]   // EMITTER TOKEN §6.1
    let counts: String?
    let playing: Bool
    let pulseScale: Double
    let strikes: () -> [[EuclideousPulseStrike]]
    @ObservedObject var live: EmitterRatchetLive
    let onEdit: (Bool, @escaping (inout EmitterRatchetSet) -> Void) -> Void
    let onDragEnd: () -> Void
    let onSwitch: (Int) -> Void
    let onCollapse: () -> Void

    private let discW: CGFloat = 44, gap: CGFloat = 8

    var body: some View {
        typealias P = EmitterRatchetPalette
        let r = ratchets[output]
        let editorW = max(0, bodySize.width - discW - gap)
        return HStack(alignment: .top, spacing: gap) {
            discColumn
            editor(r: r, editorW: editorW).frame(width: editorW, alignment: .topLeading)
        }
        .frame(width: bodySize.width, height: bodySize.height, alignment: .topLeading)
    }

    private var discColumn: some View {
        typealias P = EmitterRatchetPalette
        return VStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                let sel = i == output
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(sel ? P.current : Color.clear)
                    RoundedRectangle(cornerRadius: 10).strokeBorder(sel ? P.light.opacity(0.6) : Color.clear, lineWidth: 1)
                    EmitterRatchetDisc(letter: emitterRatchetLetters[i], on: ratchets[i].on, accent: .clear, f: 0, outputMuted: i < outputMuted.count && outputMuted[i])
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                // Paul 2026-11-20: the expanded ("settings") view had NO on/off control — tapping the
                // already-open emitter's disc was a dead no-op switch. The disc shows the on/off state and
                // looks exactly like the collapsed card's toggle, so a tap on the SELECTED emitter now toggles
                // it on/off (the same `toggledOn()` the collapsed card uses); a tap on ANOTHER emitter still
                // switches which one is open.
                .onTapGesture { if sel { onEdit(true) { $0[i] = $0[i].toggledOn() } } else { onSwitch(i) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(sel ? emitterRatchetToggleLabel(output: i) : "Edit emitter \(emitterRatchetLetters[i])")
                .accessibilityValue(sel ? emitterRatchetToggleValue(on: ratchets[i].on) : "")
                .accessibilityAddTraits(.isButton)
            }
        }
        .frame(width: discW)
    }

    // RATCH v2 §6: the strip card (grows to fill), the values card, then the STRIKES · SPREAD · VEL rows. §6.2 card style on every block.
    private func editor(r: EmitterRatchet, editorW: CGFloat) -> some View {
        let rowsBelow: CGFloat = 40 + 34 * 3 + 6 * 4   // values card (40) + three 34-tall rows + four 6 gaps
        return VStack(alignment: .leading, spacing: 6) {
            ratchCard(width: editorW, height: max(60, bodySize.height - rowsBelow)) { h in bigStrip(r: r, width: editorW - 12, height: h - 12) }   // §6.4 inner pad 6; grows to fill (§6.10)
            valueRow(r: r, width: editorW)
            strikesRow(r: r, width: editorW)
            spreadRow(r: r, width: editorW)
            velRow(r: r, width: editorW)
        }
    }
    /// §6.2 the block card: fill #1B1D23, 1 pt #23262D, radius 8. `content` is handed the card's height so the strip can fill it.
    private func ratchCard<V: View>(width: CGFloat, height: CGFloat, @ViewBuilder _ content: @escaping (CGFloat) -> V) -> some View {
        content(height)
            .frame(width: width, height: height, alignment: .center)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1B1D23)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: FourfoldStyle.control), lineWidth: 1))
    }

    // the big strip (same base/flare the collapsed card draws, taller) — in HIT mode a tap on a hit cycles its count 1 → 2 → 3 → 4 (§5)
    private func bigStrip(r: EmitterRatchet, width: CGFloat, height: CGFloat = 76) -> some View {   // RATCH v2 §6.4: the strip card's strip (grows; 76 default)
        let maskNoOffset = emitterRatchetEffectiveMaskNoOffset(r)   // EMITTER STRIP GESTURES: a hand-edited pattern bakes offset in
        let current = live.index(output) ?? -1
        let flareSlot = live.flareIndex(output) ?? current
        let accentOf: (Int) -> Color = { accents[max(0, min(accents.count - 1, $0))] }
        let s = euclideousRatchetStripV2(size: CGSize(width: width, height: height), r: r, current: current, expanded: true)
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60, reduceMotion: reduceMotion), paused: !playing)) { tl in
            let fl = emitterRatchetFlare(output: output, strikes: strikes(), now: tl.date.timeIntervalSinceReferenceDate, scale: pulseScale)
            EmitterRatchetStripV2View(size: CGSize(width: width, height: height), r: r, current: current, expanded: true, flare: fl, flareSlot: flareSlot, accent: fl.map { accentOf($0.lane) } ?? .clear)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onEnded { v in
            guard r.perHitResolved else { return }   // §8.7: per-hit counts are edited only under PER HIT
            guard let slot = s.slots.firstIndex(where: { v.location.x >= $0.rect.minX && v.location.x <= $0.rect.maxX }), s.slots[slot].isHit else { return }
            let ord = emitterRatchetHitOrdinal(index: slot, steps: r.steps, offset: r.offset, patternMaskNoOffset: maskNoOffset)
            let next = r.hitCount(ord) % 4 + 1
            onEdit(true) { $0[output] = $0[output].settingHitCount(ord, next) }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(emitterRatchetStripLabel(output: output, r, counts: counts))
    }

    // STEPS · HITS · OFFSET · CHANCE · RESTART, then the collapse (config) button
    private func valueRow(r: EmitterRatchet, width: CGFloat) -> some View {
        let fields: [EmitterRatchetField] = [.steps, .hits, .offset, .chance, .restart]
        let cellW = max(0, (width - EmitterRatchetMetrics.configWidth - gap) / CGFloat(fields.count))
        let h: CGFloat = 42
        return HStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(fields.enumerated()), id: \.offset) { c, field in
                    EmitterRatchetCell(output: output, field: field, r: r, size: CGSize(width: cellW, height: h), leadingRule: c > 0, onEdit: onEdit, onDragEnd: onDragEnd)
                }
            }
            Spacer().frame(width: gap)
            EmitterRatchetConfigButton(output: output, open: true, onTap: onCollapse).frame(width: EmitterRatchetMetrics.configWidth, height: h)
        }
        .frame(width: width, height: h, alignment: .leading)
    }

    private func blockLabel(_ s: String) -> some View {
        Text(s).font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(8 * 0.08).foregroundColor(EmitterRatchetPalette.muted)
    }

    // STRIKES: the mode segmented control, then the count (FIX) / MIN·MAX (RANGE) / hint (HIT)
    /// §6.5 a block row: a label in a 46-wide slot, 6, then the controls — 34 tall, inner pad 10 left / 6 right, the §6.2 card style.
    private func row<V: View>(_ label: String, width: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        HStack(spacing: 6) {
            blockLabel(label).frame(width: 46, alignment: .leading)
            content()
        }
        .padding(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 6))
        .frame(width: width, height: 34, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1B1D23)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: FourfoldStyle.control), lineWidth: 1))
    }

    // §6.6 STRIKES: the ×2 ×3 ×4 chips (dim + inert while PER HIT is on) + the PER HIT switch.
    private func strikesRow(r: EmitterRatchet, width: CGFloat) -> some View {
        row("STRIKES", width: width) {
            EmitterRatchetChipGroup(r: r, size: CGSize(width: 0, height: 26), output: output, chipH: 26, fontSize: 14,
                                    onChip: { c in onEdit(true) { $0[output] = $0[output].togglingCount(c) } })
                .frame(maxWidth: .infinity).opacity(r.perHitResolved ? 0.38 : 1).allowsHitTesting(!r.perHitResolved)
            EmitterRatchetPerHitSwitch(on: r.perHitResolved, output: output) { onEdit(true) { $0[output] = $0[output].togglingPerHit() } }
        }
    }
    // §6.7 SPREAD: LENGTH (AUTO · ½ · 1 · 2 · 3 · 4 — RATCH LENGTH ferry, the per-output choke makes 2/3/4 safe) segmented + the BEND value cell. AUTO is the always-sounds default.
    private func spreadRow(r: EmitterRatchet, width: CGFloat) -> some View {
        let lengths: [EmitterStrikeLength] = [.auto, .half, .one, .two, .three, .four]
        let sel = lengths.firstIndex(of: r.lengthResolved) ?? 2
        return row("SPREAD", width: width) {
            EmitterRatchetSegmented(options: ["AUTO", "\u{00BD}", "1", "2", "3", "4"], selected: sel, height: 26, groupLabel: "Strike length") { idx in
                onEdit(true) { $0[output].length = lengths[idx] }
            }
            .frame(width: 168)   // six segments; device-owed fit
            EmitterRatchetValueDragCell(label: "BEND", value: r.bendResolved, valueText: emitterRatchetBendText(r.bendResolved),
                                        map: emitterRatchetBendFromDrag, resetValue: 0, a11y: "Emitter \(emitterRatchetLetters[output]) bend", a11yValue: emitterRatchetBendText(r.bendResolved).lowercased(), step: EmitterRatchet.bendStep,
                                        onSet: { first, v in onEdit(first) { $0[output].bend = v } }, onDragEnd: onDragEnd)
                .frame(maxWidth: .infinity)
        }
    }
    // §6.8 VEL: FLAT · FADE · SWELL segmented + the DEPTH value cell (dim at FLAT, still live).
    private func velRow(r: EmitterRatchet, width: CGFloat) -> some View {
        let vels: [EmitterStrikeVel] = [.flat, .fade, .swell]
        let sel = vels.firstIndex(of: r.velResolved) ?? 0
        return row("VEL", width: width) {
            EmitterRatchetSegmented(options: ["FLAT", "FADE", "SWELL"], selected: sel, height: 26, groupLabel: "Strike velocity") { idx in
                onEdit(true) { $0[output].vel = vels[idx] }
            }
            .frame(width: 132)
            EmitterRatchetValueDragCell(label: "DEPTH", value: r.depthResolved, valueText: emitterRatchetDepthText(r.depthResolved),
                                        map: emitterRatchetDepthFromDrag, resetValue: 50, a11y: "Emitter \(emitterRatchetLetters[output]) velocity depth", a11yValue: "\(r.depthResolved) percent", step: EmitterRatchet.depthStep,
                                        onSet: { first, v in onEdit(first) { $0[output].depth = v } }, onDragEnd: onDragEnd)
                .frame(maxWidth: .infinity).opacity(r.velResolved == .flat ? 0.38 : 1)   // §6.8 FLAT dims DEPTH (still live)
        }
    }
}
