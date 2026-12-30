//  CCPanelViews.swift — CC tab (ratified Nov 2026): the bottom-right panel's fourth tab.
//
//  Four collapsed emitter rows A–D; touching a row opens that emitter's full page (header · trace · VALUE/TRAVEL · five bar sliders), which fills the panel. Emitters use the neutral emitter token, never lane colours; no explanatory
//  text anywhere — labels and values only. Every edit is one document write + one republish through `onEditEmitterCC` (one undo step per gesture). The TRACE is one bar of the emitter's output (the curve, grid, ticks, hit dots and a playhead; its looks are
//  device-owed, flagged). The model and the engine are in `Models.swift` / `Router.swift` (the CC tab ferry's slice A); this file is only the UI.

import SwiftUI

private typealias P = EmitterRatchetPalette
private typealias PM = EuclideousCCPartsMetrics
private func heavyMonoCC(_ s: CGFloat) -> Font { .system(size: s, weight: .heavy, design: .monospaced) }
private let ccNeutral = Color.fourfoldThemed(red: 0xDF / 255, green: 0xE3 / 255, blue: 0xEA / 255)   // the neutral emitter colour (never a lane colour)

/// CC page v2 §2.2: the power glyph — an open arc (gap at the top) with a vertical stem through the gap; stroke 2, round caps. Drawn in its rect; the caller strokes it. Device-owed look.
struct EuclideousCCPowerIcon: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.07)
        let r = min(rect.width, rect.height) * 0.36
        p.addArc(center: c, radius: r, startAngle: .degrees(-48), endAngle: .degrees(228), clockwise: false)   // everything but a ~96° gap centred on 12 o'clock (SwiftUI y-down)
        p.move(to: CGPoint(x: c.x, y: c.y - r * 1.22))
        p.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.1))
        return p
    }
}

/// One 0…127 (or a custom range) bar slider: label · dark track with a grey fill to the value · value. The whole row is a tall touch target;
/// the drag is RELATIVE (a scrubber anchored at touch-down — it never jumps to the finger), matching the app's other value fields. One undo burst per gesture. `dimmed` greys it.
struct CCBarSlider: View {
    let label: String
    let value: Int
    var lo = 0
    var hi = 127
    var dimmed = false
    var stacked = false                 // CC PARTS amendment 1 §1.5: the name and the value on a line above the bar, which then gets the whole column (a column whose bar would be under 40 wide)
    let onChange: (Int, Bool) -> Void   // (new value, newStep)
    @State private var startValue: Int? = nil
    @State private var burstOpen = false
    private func finish() { startValue = nil; burstOpen = false }

    var body: some View {
        // CC page v2 §4.2: label 44 (10 pt, #9097A1) · bar (the rest, 14 tall, r5, #202329 track, #7C838E fill) · value 26 (12 pt, #F2F4F7), right.
        Group {
            if stacked {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Text(label).font(heavyMonoCC(10)).tracking(0.6).lineLimit(1).fixedSize().foregroundColor(P.muted)
                        Spacer(minLength: 2)
                        Text("\(value)").font(heavyMonoCC(12)).lineLimit(1).fixedSize().foregroundColor(P.text)
                    }
                    .frame(height: EuclideousCCPartsMetrics.stackedLineH)
                    bar
                }
            } else {
                HStack(spacing: 6) {
                    Text(label).font(heavyMonoCC(10)).tracking(0.6).foregroundColor(P.muted).frame(width: 44, alignment: .leading)
                    bar
                    Text("\(value)").font(heavyMonoCC(12)).foregroundColor(P.text).frame(width: 26, alignment: .trailing)
                }
            }
        }
        .opacity(dimmed ? 0.35 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label).accessibilityValue("\(value)")
        .accessibilityAdjustableAction { d in onChange(max(lo, min(hi, value + (d == .increment ? 1 : -1))), true) }
    }
    private var bar: some View {
            GeometryReader { geo in
                let f = CGFloat(max(0, min(hi - lo, value - lo))) / CGFloat(max(1, hi - lo))
                ZStack(alignment: .leading) {   // the visible track sits in the middle of the taller touch area
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x202329)).frame(height: 14)
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x7C838E)).frame(width: max(3, geo.size.width * f), height: 14)
                }
                .frame(maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())   // the whole (tall) row is grabbable
                .modifier(EuclideousHoldDrag(minimum: 1,      // (a touch the system takes away ends it too: the next drag would have begun from this one's start, with no step of its own)
                    onChanged: { g in
                        if startValue == nil { startValue = value }
                        let base = startValue ?? value
                        let delta = Int((g.translation.width / max(1, geo.size.width) * CGFloat(hi - lo)).rounded())   // RELATIVE: a 1-bar-width drag spans the full range; no jump to the finger
                        let v = max(lo, min(hi, base + delta))
                        // The first write of a drag opens its undo step; the rest join it. (Review 2026-12-26: this asked whether a finger was down, which the same event has set just before, so no drag along a bar ever opened a step: it went back together with
                        // whatever had been done before it, and as the first edit of a session it could not be taken back at all. `FourfoldUndoAuditTests.testCC_…`.)
                        if v != value { onChange(v, !burstOpen); burstOpen = true }
                    },
                    onEnd: { _ in finish() }))
            }
            .frame(height: 26)   // a tall, easy touch target
    }
}

/// The CC number as a plate you slide: drag up to raise it, down to lower it (`emitterCCNumberDrag`, relative to where the touch began), the chevrons beside it stay for single steps. One undo step per drag.
struct CCNumberSlider: View {
    let value: Int
    let onChange: (Int, Bool) -> Void   // (new value, newStep)
    // CC page v2 §2.3: `plain` drops the own tile + the up/down glyph, so the number sits inside the stepper's shared tile as "‹ CC n ›" — `width` sets its slot, `colour` its ink (on = #F2F4F7, off = #9097A1).
    var plain = false
    var width: CGFloat = 64
    var colour: Color = P.text
    @State private var start: Int? = nil
    @State private var burstOpen = false

    var body: some View {
        Group {
            if plain {
                Text("\(value)").font(heavyMonoCC(18)).monospacedDigit().foregroundColor(colour).frame(width: width, height: 30)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .heavy)).foregroundColor(P.muted)
                    Text("\(value)").font(heavyMonoCC(16)).foregroundColor(P.text).frame(minWidth: 28)
                }
                .frame(width: width, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(P.slot))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(P.rule, lineWidth: 1))
            }
        }
        .contentShape(Rectangle().inset(by: -4))
        .modifier(EuclideousHoldDrag(minimum: 3,
            onChanged: { g in
                if start == nil { start = value }
                let v = emitterCCNumberDrag(start: start ?? value, travelUp: -g.translation.height)
                guard v != value else { return }
                onChange(v, !burstOpen)   // the first write of a drag opens its undo step; the rest join it
                burstOpen = true
            },
            onEnd: { _ in finish() }))      // lifted, or taken away by the system: the next drag starts fresh
    }   // (VoiceOver: the stepper group around it is the one adjustable "CC number" element)
    private func finish() { start = nil; burstOpen = false }
}

/// One bar of an emitter's output: a dark tile, the step grid's lines, small ticks under each hit (`detailed` only), a light line for the curve, a dot on each hit's value in the colour of the LANE whose hit it is and — while the transport runs — a
/// playhead and a ring riding the drawn curve at the playhead, both in the colour of the lane whose hit is in effect at that position. There is ONE bar clock, so there is one playhead; with several lanes on the emitter it changes colour as the lane
/// driving the value changes. Drawn from the pure `emitterCCTrace`; nothing here keeps time except the playhead, which asks the page's clock.
struct CCTraceView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion   // PERF (2026-11-20): caps the TimelineView frame rate
    let trace: EmitterCCTrace
    var laneColours: [Color] = []
    var playhead: ((Date) -> Double?)? = nil     // the bar position 0…1 at a date, nil while stopped
    var detailed = false
    // CC SLOTS §4.4 — the rows' band trace: the LINE in the driver lane's colour + a faint area under it, faint beat dividers, no dots/ticks. nil ⇒ the edit page's look (white line, lane-coloured dots).
    var lineColour: Color? = nil
    var areaColour: Color? = nil
    var hideDots = false
    var faintDividers = false
    var bgRadius: CGFloat = 6
    var dashed = false   // CC page v2 §3.1: the off-state line is dashed
    /// CC PARTS amendment 1 §1.2: the trace itself (tile, lines, numbers, curve, dots) is drawn when its bar or its settings change (`CCTraceStill`, compared by value); only the playhead and its ring are drawn every frame,
    /// over it, and only while the transport runs.
    var body: some View {
        ZStack {
            CCTraceStill(trace: trace, laneColours: laneColours, detailed: detailed, lineColour: lineColour, areaColour: areaColour, hideDots: hideDots, faintDividers: faintDividers, bgRadius: bgRadius, dashed: dashed).equatable()
            if let playhead {
                TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30, reduceMotion: reduceMotion), paused: false)) { tl in
                    Canvas { ctx, sz in drawHead(&ctx, sz, head: playhead(tl.date)) }
                }
            }
        }
        .accessibilityHidden(true)
    }
    private func colour(_ lane: Int?) -> Color { guard let l = lane, !laneColours.isEmpty else { return P.light }; return laneColours[max(0, min(laneColours.count - 1, l))] }
    private func drawHead(_ ctx: inout GraphicsContext, _ sz: CGSize, head: Double?) {
        guard let h = head else { return }
        let inset = CCTraceStill.inset(detailed: detailed, band: lineColour != nil), w = sz.width - 2 * inset
        let f = max(0, min(1, h))
        let c = colour(emitterCCTraceLane(trace, atBeat: f * trace.barBeats))
        let hx = inset + CGFloat(f) * w
        ctx.fill(Path(CGRect(x: hx - 0.75, y: 0, width: 1.5, height: sz.height)), with: .color(c.opacity(0.9)))
        // The ring rides the DRAWN curve at the playhead, so it lands exactly on each static dot as the playhead reaches it (the engine's own last-sent value arrives a poll behind the page's clock and, after a slider change, used to finish
        // the old ramp until the next hit; the engine now re-plans at once and its stream is proved against this curve by the unit tests).
        if let v = emitterCCTraceValue(trace.points, atBeat: f * trace.barBeats) {
            let y = inset + (1 - CGFloat(v) / 127) * (sz.height - 2 * inset)
            ctx.stroke(Path(ellipseIn: CGRect(x: hx - 3.5, y: y - 3.5, width: 7, height: 7)), with: .color(c), lineWidth: 1.75)
        }
    }
}
/// The part of a trace that stands still: everything but the playhead. Equatable, so SwiftUI draws it again only when the trace (its bar, its slot's settings) or its look changes.
struct CCTraceStill: View, Equatable {
    @Environment(\.colorScheme) private var scheme     // (read so that a change of appearance draws it again: its colours are the app's themed ones, resolved as it draws)
    let trace: EmitterCCTrace
    var laneColours: [Color] = []
    var detailed = false
    var lineColour: Color? = nil
    var areaColour: Color? = nil
    var hideDots = false
    var faintDividers = false
    var bgRadius: CGFloat = 6
    var dashed = false
    static func == (a: CCTraceStill, b: CCTraceStill) -> Bool {
        a.trace == b.trace && a.laneColours == b.laneColours && a.detailed == b.detailed && a.lineColour == b.lineColour && a.areaColour == b.areaColour && a.hideDots == b.hideDots && a.faintDividers == b.faintDividers
            && a.bgRadius == b.bgRadius && a.dashed == b.dashed
    }
    static func inset(detailed: Bool, band: Bool) -> CGFloat { detailed ? EuclideousCCPartsMetrics.traceInset : (band ? 3 : 5) }   // §4.4: 3 pt top/bottom for a band
    var body: some View {
        let _ = scheme
        Canvas { ctx, sz in draw(&ctx, sz) }
    }
    private func colour(_ lane: Int?) -> Color { guard let l = lane, !laneColours.isEmpty else { return P.light }; return laneColours[max(0, min(laneColours.count - 1, l))] }
    private func draw(_ ctx: inout GraphicsContext, _ sz: CGSize) {
        ctx.fill(RoundedRectangle(cornerRadius: bgRadius).path(in: CGRect(origin: .zero, size: sz)), with: .color(P.slot))
        let inset = Self.inset(detailed: detailed, band: lineColour != nil)
        let w = sz.width - 2 * inset
        func x(_ beat: Double) -> CGFloat { inset + CGFloat(beat / max(1e-9, trace.barBeats)) * w }
        let dividerC: Color = faintDividers ? Color.fourfoldOverlay(0.05) : P.rule
        for b in trace.gridBeats { ctx.fill(Path(CGRect(x: x(b) - 0.25, y: 0, width: faintDividers ? 0.5 : 1, height: sz.height)), with: .color(dividerC)) }
        if detailed {
            // CC PARTS §6.4: behind the line, faint lines the width of the trace, 1 thick, at the values the levels give (amendment 1 §2.2: the rank lines have a light value of their own, `lineLight`)
            let lineC = Color.fourfoldThemed(dark: trace.levelRGB, light: EuclideousCCPartsMetrics.lineLight(trace.levelRGB))
            for v in trace.levels { ctx.fill(Path(CGRect(x: inset, y: inset + (1 - CGFloat(v) / 127) * (sz.height - 2 * inset) - 0.5, width: w, height: 1)), with: .color(lineC)) }
            // …and on a KIT the note number of the drum that plays, centred under each hit in place of its tick; one that would touch the number before it isn't drawn, and that hit keeps its tick
            var numbered = [Bool](repeating: false, count: trace.ticks.count)
            if trace.tickNotes.count == trace.ticks.count, !trace.ticks.isEmpty {
                let texts = trace.tickNotes.map { ctx.resolve(Text("\($0)").font(.system(size: EuclideousCCPartsMetrics.kitNoteFont, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: EuclideousCCPartsMetrics.notesRGB))) }
                numbered = euclideousCCTraceNumbersShown(xs: trace.ticks.map { x($0) }, widths: texts.map { $0.measure(in: CGSize(width: 200, height: 40)).width })
                for (i, t) in texts.enumerated() where numbered[i] { ctx.draw(t, at: CGPoint(x: x(trace.ticks[i]), y: sz.height - 6), anchor: .center) }
            }
            for (i, b) in trace.ticks.enumerated() where !numbered[i] { ctx.fill(Path(CGRect(x: x(b) - 0.5, y: sz.height - 6, width: 1, height: 5)), with: .color(P.muted)) }
        }
        let points = trace.points
        if points.count > 1 {
            var path = Path()
            for (i, pt) in points.enumerated() {
                let q = emitterCCTracePoint(pt, barBeats: trace.barBeats, size: sz, inset: inset)
                if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            if let area = areaColour {   // §4.4: fill the area under the curve
                var fill = path
                fill.addLine(to: CGPoint(x: emitterCCTracePoint(points[points.count - 1], barBeats: trace.barBeats, size: sz, inset: inset).x, y: sz.height))
                fill.addLine(to: CGPoint(x: emitterCCTracePoint(points[0], barBeats: trace.barBeats, size: sz, inset: inset).x, y: sz.height))
                fill.closeSubpath()
                ctx.fill(fill, with: .color(area))
            }
            ctx.stroke(path, with: .color(lineColour ?? P.light), style: StrokeStyle(lineWidth: dashed ? 1.2 : (lineColour != nil ? 1.25 : (detailed ? 1.75 : 1.5)), lineCap: .round, lineJoin: .round, dash: dashed ? [3, 3] : []))
        }
        if !hideDots {
            let r: CGFloat = detailed ? 3.5 : 2.75
            for (i, d) in trace.dots.enumerated() {
                let q = emitterCCTracePoint(d, barBeats: trace.barBeats, size: sz, inset: inset)
                ctx.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)), with: .color(colour(i < trace.dotLanes.count ? trace.dotLanes[i] : nil)))
            }
        }
    }
}

// MARK: - the four-cell rows (CC SLOTS §4; widened + spread 2026-11-13)

/// §4: four output rows A–D; each row is a token tile + FOUR cells (slots a/b/c/d) SIDE BY SIDE across the row, each a BIG CC number over
/// its own trace in the slot's DRIVER lane's colour. TAP a cell ⇒ toggle that slot on/off; LONG PRESS ⇒ its edit page (Paul 2026-11-15; was: tap opened the page). No on switch, no chevron (§4.7); the full on/off + edit is also on the page.
struct EuclideousCCRowsPanel: View {
    let bodySize: CGSize
    let ccs: EmitterCCSet
    let traces: [EmitterCCTrace]        // 16, per slot (output×4 + slot)
    let drivers: [Int]                  // 16, 0-based driver lane per slot
    let laneColours: [Color]
    let outputFullyMuted: [Bool]        // 4
    let playhead: (Date) -> Double?
    let playing: Bool
    let onExpand: (Int) -> Void
    let onToggle: (Int) -> Void   // CC tab (Paul 2026-11-15): a TAP on a cell toggles that slot on/off; a LONG PRESS opens the edit page (`onExpand`).
    var drum = false              // CC PARTS §6.6: the session's mode, for the word a slot on a second part shows (STACK or KIT)

    private static let nearWhite = Color.fourfoldThemed(red: 0xF2 / 255, green: 0xF4 / 255, blue: 0xF7 / 255)
    private func driverColour(_ k: Int) -> Color { let d = k < drivers.count ? drivers[k] : 0; return laneColours[max(0, min(laneColours.count - 1, d))] }
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<EuclideousCCRowsMetrics.rows, id: \.self) { o in
                let r = euclideousCCRowRect(o, panel: bodySize)
                row(o, rect: r).frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
            }
        }.frame(width: bodySize.width, height: bodySize.height, alignment: .topLeading)
    }
    @ViewBuilder private func row(_ o: Int, rect: CGRect) -> some View {
        let L = euclideousCCRowLayout(rowWidth: rect.width, rowHeight: rect.height)
        let anyOn = (0..<EuclideousCCRowsMetrics.slots).contains { ccs[output: o, slot: $0].on }
        let muted = o < outputFullyMuted.count && outputFullyMuted[o]
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: EuclideousCCRowsMetrics.tileRadius).fill(Color.fourfoldThemed(red: 0x1D / 255, green: 0x1F / 255, blue: 0x24 / 255))
                .frame(width: L.tile.width, height: L.tile.height)
                .overlay(EuclideousEmitterTokenView(size: .d28, letter: euclideousOutputLetter(o), state: euclideousEmitterTokenEmitterState(muted: muted, activity: 0, anyRouted: anyOn), lane: Color.clear))
                .position(x: L.tile.midX, y: L.tile.midY)
                .accessibilityHidden(true)
            ForEach(0..<EuclideousCCRowsMetrics.slots, id: \.self) { s in cell(o: o, s: s, rect: L.cells[s]) }
        }
    }
    /// CC PARTS §6.6: a slot of the panel shows its part's word. Then the trace is lowered by the same amount in all sixteen cells.
    private var anyWord: Bool { (0..<EmitterCCSet.count).contains { euclideousCCRowWord(ccs[$0], drum: drum) != nil } }
    @ViewBuilder private func cell(o: Int, s: Int, rect: CGRect) -> some View {
        let k = o * EmitterCCSet.slotsPerEmitter + s, cc = ccs[k], dc = driverColour(k)
        let split = euclideousCCCellSplit(cellSize: rect.size, word: anyWord), word = euclideousCCRowWord(cc, drum: drum)
        let fs = euclideousCCNumberFontSize(cellSize: rect.size)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: EuclideousCCRowsMetrics.cellRadius).fill(P.slot)
            CCTraceView(trace: traces[k], laneColours: laneColours, playhead: cc.on && playing ? playhead : nil,
                        lineColour: dc.opacity(cc.on ? 0.85 : 0.3), areaColour: dc.opacity(cc.on ? 0.14 : 0.05), hideDots: true, faintDividers: true, bgRadius: 0)
                .frame(width: split.trace.width, height: split.trace.height)
                .position(x: split.trace.midX, y: split.trace.midY)
            Text("\(cc.ccNumber)").font(heavyMonoCC(fs)).minimumScaleFactor(0.6).lineLimit(1)
                .foregroundColor(cc.on ? Self.nearWhite : P.muted)
                .frame(width: split.number.width, height: split.number.height)
                .position(x: split.number.midX, y: split.number.midY)
            if let word {   // §6.6: STACK or KIT under the number, 9 bold
                Text(word).font(.system(size: EuclideousCCRowsMetrics.wordFont, weight: .bold, design: .monospaced)).lineLimit(1)
                    .foregroundColor(Color(hex: cc.on ? EuclideousCCPartsMetrics.notesRGB : EuclideousCCPartsMetrics.wordOffRGB))
                    .frame(width: split.word.width, height: split.word.height)
                    .position(x: split.word.midX, y: split.word.midY)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .clipShape(RoundedRectangle(cornerRadius: EuclideousCCRowsMetrics.cellRadius))
        .overlay(RoundedRectangle(cornerRadius: EuclideousCCRowsMetrics.cellRadius).strokeBorder(cc.on ? dc.opacity(0.6) : P.rule, lineWidth: 1))
        // the tap + hit shape MUST come before `.position` — `.position` fills the parent, so a gesture after it makes the hit area the whole row and every cell toggles the top-drawn slot (the wrong one).
        .contentShape(Rectangle())
        // CC tab (Paul 2026-11-15): a TAP toggles this slot on/off; a LONG PRESS (0.5 s, the riff-tab idiom) opens the edit page. VoiceOver can't long-press, so the edit is also an explicit "Edit" action.
        .onTapGesture { onToggle(k) }
        .onLongPressGesture(minimumDuration: 0.5) { onExpand(k) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousCCBandAX(output: o, cc: cc.ccNumber, driverLane: (k < drivers.count ? drivers[k] : 0) + 1, word: word, on: cc.on))
        .accessibilityValue(cc.on ? "on" : "off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Edit")) { onExpand(k) }
        .position(x: rect.midX, y: rect.midY)
    }
}

// MARK: - the edit page (one slot) + the lane picker (CC SLOTS §5)

/// One SLOT's full page: a header (token · ON switch · CC stepper · close), the trace in the driver lane's colour (tap ⇒ the lane picker), and two columns — VALUE/TO/CURVE on the left, the six bar sliders on the right. All read/write THIS slot.
struct EuclideousCCExpandedView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion   // PERF (2026-11-20): caps the TimelineView frame rate
    let slot: Int                         // the flat slot index k = output×4 + slot
    let bodySize: CGSize
    let ccs: EmitterCCSet
    let trace: EmitterCCTrace
    let driverLane: Int                   // 0-based
    let laneColours: [Color]
    let laneLines: [EuclidLine]           // the four Euclid lanes, for the picker's real rhythm pictures
    let laneBeat: (Date) -> Double        // the lanes' musical beat at a date (drives the pictures' playheads)
    let playhead: (Date) -> Double?
    let playing: Bool
    var outputMuted: Bool = false          // CC page v2 §2.4: the emitter tile shows a muted look when this slot's output is fully muted
    let onEdit: (Bool, @escaping (inout EmitterCCSet) -> Void) -> Void
    let onCollapse: () -> Void
    // CC PARTS (Docs/ferry-cc-parts.md) §6
    var drum = false                                  // the session's mode: DRUM | KIT, or RIFF | STACK
    var second = false                                // the slot's part, resolved (auto FROM is the first)
    var partLanes: [EuclideousCCLane?] = []           // the four lanes as the walk mirror has them, for the picker's bars (the trace's own functions)
    var tileNotes: [[Int]] = []                       // DRUM mode, per tile (lane × 2 + part): the main drum's note, or the kit's lit ones from the lowest rank up
    var stopped = false                               // §5: the transport is stopped
    var onPreview: (Int, Int) -> Void = { _, _ in }   // §5: (slot, value) — HIGH or LOW moved while stopped
    var gridColumns: EuclideousCCGridColumns? = nil   // CC GRAPH ON THE GRID: the grid's eight columns above the page (nil where no grid stands above it)
    @State private var pickerOpen = false

    private var output: Int { slot / EmitterCCSet.slotsPerEmitter }
    private var slotIndex: Int { slot % EmitterCCSet.slotsPerEmitter }
    private var letter: String { euclideousOutputLetter(output) }
    private func laneColour(_ d: Int) -> Color { laneColours[max(0, min(laneColours.count - 1, d))] }
    private static let valueModes: [EmitterCCValueMode] = [.hits, .riff, .pingPong, .climb]
    /// CC page v2 §1: header · trace · VALUE · a two-column grid of only the VISIBLE controls, each placed at its frame from `euclideousCCPageLayout`. The controls reflow (0.15 s) when the visible set changes (§4.6).
    /// CC PARTS §6.5: the picker, while it is open, fills the page under the header in place of the trace, VALUE and every control.
    var body: some View {
        let cc = ccs[slot]
        let L = euclideousCCPageLayout(box: bodySize, drum: drum, columns: gridColumns)
        let kind = euclideousCCValueKind(mode: cc.valueMode, walk: cc.walkValue, second: second, drum: drum)
        let visible = euclideousCCVisibleControls(kind: kind, hold: cc.hold, ramp: cc.ramp)
        return ZStack(alignment: .topLeading) {
            place(header(cc, euclideousCCHeaderLayout(width: L.header.width), width: L.header.width), L.header)
            if pickerOpen {
                let pk = euclideousCCPartPicker(box: bodySize, layout: L)
                place(AnyView(pickerBody(pk)), pk.frame)
            } else {
                place(AnyView(traceArea(cc)), L.trace)
                place(valueRow(cc, rows: L.valueRows).opacity(cc.on ? 1 : 0.55), L.valueRow)          // §4: the VALUE row + grid draw at 55 % while the slot is off
                ForEach(Array(visible.enumerated()), id: \.element) { i, c in
                    place(AnyView(controlCell(c, cc, stacked: L.stacked).opacity(cc.on ? 1 : 0.55)), L.gridCell(i))
                }
            }
        }
        .frame(width: bodySize.width, height: bodySize.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.15), value: visible)
    }
    /// Place a fully-built leaf at its frame (gesture inside the leaf; `.position` moves the hit area with it).
    private func place<V: View>(_ v: V, _ f: CGRect) -> some View { v.frame(width: f.width, height: f.height).position(x: f.midX, y: f.midY) }
    /// §3: the trace, full width, no lane tag now (the driver is in the header). On = the driver lane's detailed trace; off = a dashed grey line only. Tapping it opens the lane picker (§3.2).
    @ViewBuilder private func traceArea(_ cc: EmitterCC) -> some View {
        let dc = laneColour(driverLane)
        CCTraceView(trace: trace, laneColours: laneColours, playhead: cc.on && playing ? playhead : nil, detailed: cc.on,
                    lineColour: cc.on ? dc : Color(hex: 0x5C626C), areaColour: cc.on ? nil : .clear, hideDots: !cc.on, bgRadius: 8, dashed: !cc.on)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.easeInOut(duration: 0.12)) { pickerOpen = true } }
            .accessibilityElement(children: .ignore).accessibilityLabel(euclideousCCFromAX(lane: driverLane + 1, second: second, drum: drum)).accessibilityAddTraits(.isButton)   // CC PARTS §7.1
            .accessibilityIdentifier("cc.graph")
    }
    /// §4.1 / CC PARTS §6.3: the VALUE row — equal segments across the row: HITS · RIFF · VEL · GATE · PING · CLIMB (RIFF reads STACK while FROM is on a stack), and no RIFF in DRUM mode, where a slot still on RIFF lights none.
    /// Amendment 1 §1.5: where a word doesn't fit its segment, two rows of three (on DRUM three and then two, the second row's segments as wide as the first's).
    @ViewBuilder private func valueRow(_ cc: EmitterCC, rows: Int = 1) -> some View {
        let choices = euclideousCCValueChoices(drum: drum), lit = cc.valueChoice(drum: drum)
        let labels = choices.map { euclideousCCValueLabel($0, second: second) }, spoken = choices.map { euclideousCCValueAX($0, second: second) }, selected = lit.flatMap { choices.firstIndex(of: $0) } ?? -1
        let pick: (Int) -> Void = { i in onEdit(true) { $0[slot].setValue(choices[i]) } }
        if rows > 1 {
            VStack(spacing: EuclideousCCPartsMetrics.valueRowGap) {
                ccSeg(labels, selected: selected, segH: 26, font: 11, spoken: spoken, range: 0..<3, onPick: pick)
                ccSeg(labels, selected: selected, segH: 26, font: 11, spoken: spoken, range: 3..<labels.count, pad: 6 - labels.count, onPick: pick)
            }
        } else {
            ccSeg(labels, selected: selected, segH: 26, font: 11, spoken: spoken, onPick: pick)
        }
    }
    /// CC PARTS §5: with the transport stopped, HIGH or LOW moved sends that value on the slot's output (only while the slot is on and its output isn't muted; the engine holds the same line).
    private func preview(_ cc: EmitterCC, _ v: Int) { if stopped, cc.on, !outputMuted { onPreview(slot, v) } }
    /// §4.2: one grid control — a slider (HIGH/LOW/HOLD/RAMP/PASSES) or a labelled two-segment control (TO/CURVE).
    @ViewBuilder private func controlCell(_ c: EuclideousCCControl, _ cc: EmitterCC, stacked: Bool = false) -> some View {
        switch c {
        case .high:   CCBarSlider(label: "HIGH", value: cc.high, stacked: stacked) { v, s in onEdit(s) { $0[slot].high = v }; preview(cc, v) }
        case .low:    CCBarSlider(label: "LOW", value: cc.low, stacked: stacked) { v, s in onEdit(s) { $0[slot].low = v }; preview(cc, v) }
        case .hold:   CCBarSlider(label: "HOLD", value: cc.hold, lo: 0, hi: 100, stacked: stacked) { v, s in onEdit(s) { $0[slot].hold = v } }
        case .ramp:   CCBarSlider(label: "RAMP", value: cc.effectiveRamp, lo: 0, hi: 100, stacked: stacked) { v, s in onEdit(s) { $0[slot].ramp = v } }   // the readout is the effective ramp; the stored value is kept
        case .passes: CCBarSlider(label: "PASSES", value: cc.passes, lo: 1, hi: EmitterCC.maxPasses, stacked: stacked) { v, s in onEdit(s) { $0[slot].passes = v } }
        case .to:     segCell("TO", ["REST", "NEXT"], cc.to == .rest ? 0 : 1, stacked: stacked) { i in onEdit(true) { $0[slot].to = i == 0 ? .rest : .next } }
        case .curve:  segCell("CURVE", ["LIN", "EXP"], cc.curve == .lin ? 0 : 1, stacked: stacked) { i in onEdit(true) { $0[slot].curve = i == 0 ? .lin : .exp } }
        }
    }
    /// §4.2: a labelled two-segment control (label like a slider's, then the segments 22 tall). Amendment 1 §1.5, `stacked`: its name on a line above, as the sliders' is there, and the segments across the whole column.
    @ViewBuilder private func segCell(_ label: String, _ options: [String], _ selected: Int, stacked: Bool = false, _ onPick: @escaping (Int) -> Void) -> some View {
        if stacked {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(heavyMonoCC(10)).tracking(0.6).lineLimit(1).fixedSize().foregroundColor(P.muted).frame(height: EuclideousCCPartsMetrics.stackedLineH)
                ccSeg(options, selected: selected, segH: 22, font: 10, onPick: onPick).frame(height: EuclideousCCPartsMetrics.controlRowH)
            }
        } else {
            HStack(spacing: 6) {
                Text(label).font(heavyMonoCC(10)).tracking(0.6).foregroundColor(P.muted).frame(width: 44, alignment: .leading)
                ccSeg(options, selected: selected, segH: 22, font: 10, onPick: onPick)
            }
        }
    }
    /// §4.1 colours: active #E8EBF0 fill / #111317 text; others #262930 / #9097A1. 3 pt between segments.
    /// (`range`: the segments of one row, by their place in `options`; `pad`: empty places after them, so that a row of two is laid on the row of three's columns.)
    @ViewBuilder private func ccSeg(_ options: [String], selected: Int, segH: CGFloat, font: CGFloat, spoken: [String]? = nil, range: Range<Int>? = nil, pad: Int = 0, onPick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(options.enumerated()).filter { range?.contains($0.offset) ?? true }, id: \.element) { i, label in
                let on = i == selected
                Text(label).font(heavyMonoCC(font)).tracking(0.6).lineLimit(1).foregroundColor(on ? Color(hex: 0x111317) : P.muted)
                    .frame(maxWidth: .infinity).frame(height: segH)
                    .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color(hex: 0xE8EBF0) : Color(hex: 0x262930)))
                    .contentShape(Rectangle()).onTapGesture { onPick(i) }
                    .accessibilityElement(children: .ignore).accessibilityLabel(spoken.map { $0[i] } ?? label).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier(spoken == nil ? "" : "cc.value.\(label)")   // (the VALUE row's: "Velocity" is also a lane tab's name, so the UI tests ask by this)
            }
            if pad > 0 { ForEach(0..<pad, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity).frame(height: segH).accessibilityHidden(true) } }
        }
    }
    @ViewBuilder private func laneTab(_ d: Int, dc: Color) -> some View {
        Text("\(d + 1)").font(heavyMonoCC(EuclideousCCPickerMetrics.laneTabFontSize)).foregroundColor(P.ink)
            .frame(width: EuclideousCCPickerMetrics.laneTabW, height: EuclideousCCPickerMetrics.laneTabH)
            .background(RoundedRectangle(cornerRadius: EuclideousCCPickerMetrics.laneTabRadius).fill(dc))
    }
    /// CC PARTS §6.5: eight tiles in two columns, lanes 1 to 4 downwards, RIFF or DRUM on the left and STACK or KIT on the right. A tile: the lane chip, the part's name, in DRUM mode its note numbers at the trailing edge, and
    /// along its foot the bar that is playing (one cell for each of the lane's steps: the part's hits lit, the playing step bright). A tap picks that lane and part (one undo step) and closes the picker; FROM or back
    /// closes it and changes nothing. A part with no hits in the bar still shows and can be picked.
    private func pickerBody(_ pk: EuclideousCCPartPicker) -> some View {
        let cache = EuclideousCCTileBars()        // the bars of this evaluation's lanes: worked out once a pass, not once a frame
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !playing)) { tl in
            let beat = playing ? laneBeat(tl.date) : 0
            ZStack(alignment: .topLeading) {
                ForEach(0..<8, id: \.self) { i in tile(lane: i / 2, second: i % 2 == 1, rect: pk.tiles[i].offsetBy(dx: -pk.frame.minX, dy: -pk.frame.minY), pk: pk, bar: cache.bar(i, lanes: partLanes, beat: beat, playing: playing)) }
            }
        }
    }
    @ViewBuilder private func tile(lane: Int, second part: Bool, rect: CGRect, pk: EuclideousCCPartPicker, bar: EuclideousCCTileBar) -> some View {
        let dc = laneColour(lane), current = lane == driverLane && part == second
        let notes = drum && lane * 2 + (part ? 1 : 0) < tileNotes.count ? tileNotes[lane * 2 + (part ? 1 : 0)] : []
        let chip = pk.chip(rect), nameX = pk.nameX(rect), name = euclideousCCPartName(second: part, drum: drum)
        let nf = pk.notes(rect, name: name), notesW = nf.frame.width
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: PM.tileRadius).fill(current ? dc.opacity(0.18) : Color(hex: PM.tileRGB))
            if current { RoundedRectangle(cornerRadius: PM.tileRadius).strokeBorder(dc, lineWidth: PM.ringW) }
            laneTab(lane, dc: dc).position(x: chip.midX, y: chip.midY)
            Text(name).font(heavyMonoCC(PM.tileNameFont)).lineLimit(1).fixedSize().foregroundColor(Color(hex: PM.nameRGB))
                .frame(height: chip.height, alignment: .leading).offset(x: nameX, y: chip.minY)
            if !notes.isEmpty {
                Text(euclideousCCTileNotes(notes, width: notesW, glyphW: PM.tileNotesFont * 0.62)).font(.system(size: PM.tileNotesFont, weight: .bold, design: .monospaced)).lineLimit(1)
                    .foregroundColor(Color(hex: PM.notesRGB))
                    .frame(width: max(1, nf.frame.width), height: nf.frame.height, alignment: nf.below ? .leading : .trailing).offset(x: nf.frame.minX, y: nf.frame.minY)
            }
            Canvas { ctx, _ in
                for i in 0..<bar.hits.count {
                    let c = pk.cell(i, of: bar.hits.count, in: rect), hit = bar.hits[i]
                    let fill: Color = i == bar.playing ? Color(hex: hit ? PM.playRGB : PM.playRestRGB) : (hit ? dc.opacity(0.8) : Color(hex: PM.cellRGB))
                    ctx.fill(RoundedRectangle(cornerRadius: PM.cellRadius).path(in: c), with: .color(fill))
                }
            }
            .allowsHitTesting(false)
        }
        .frame(width: rect.width, height: rect.height)
        // the tap MUST come before `.position` (see the rows' cell): otherwise every tile's hit area is the whole picker
        .contentShape(Rectangle())
        .onTapGesture { onEdit(true) { $0[slot].setFrom(lane: lane, second: part) }; withAnimation(.easeInOut(duration: 0.12)) { pickerOpen = false } }
        .accessibilityElement(children: .ignore).accessibilityLabel(euclideousCCTileAX(lane: lane + 1, second: part, drum: drum)).accessibilityAddTraits(current ? [.isButton, .isSelected] : [.isButton])
        .accessibilityIdentifier("cc.tile.\(lane + 1).\(part ? 2 : 1)")
        .position(x: rect.midX, y: rect.midY)
    }
    /// §2: back · power · CC stepper on the left; right-aligned ON [emitter] FROM [driver]. No close tile, no OFF pill, no token at the left (§2.5).
    /// CC PARTS §6.2: every piece at its frame from `euclideousCCHeaderLayout` (FROM's tile is 91 wide for all four part names; its room comes from the space after the stepper, then the gaps, then the stepper).
    private func header(_ cc: EmitterCC, _ H: EuclideousCCHeaderLayout, width: CGFloat) -> some View {
        let dc = laneColour(driverLane)
        func label(_ t: String, _ f: CGRect) -> some View { Text(t).font(heavyMonoCC(EuclideousCCPartsMetrics.labelFont)).tracking(EuclideousCCPartsMetrics.labelTracking).lineLimit(1).fixedSize().foregroundColor(P.muted).frame(width: f.width, height: f.height).position(x: f.midX, y: f.midY) }
        return ZStack(alignment: .topLeading) {
            backButton.position(x: H.back.midX, y: H.back.midY)
            powerButton(cc, dc: dc).position(x: H.power.midX, y: H.power.midY)
            ccStepper(cc, width: H.stepper.width, chevronW: H.chevronW).position(x: H.stepper.midX, y: H.stepper.midY)
            label("ON", H.onLabel).accessibilityHidden(true)
            emitterTile.position(x: H.emitter.midX, y: H.emitter.midY)
            label("FROM", H.fromLabel).accessibilityHidden(true)
            driverTile(dc: dc, H).position(x: H.from.midX, y: H.from.midY)
        }
        .frame(width: max(H.from.maxX, H.stepper.maxX), height: H.height, alignment: .topLeading)
        .frame(width: width, height: H.height, alignment: .leading)   // (amendment 1 §1.4: a page too narrow for one line has two, both from the leading edge; narrower than either line, it runs past the trailing edge)
    }
    /// §2.1: a left chevron, no tile — back to the CC rows (or just closes the picker when it is open).
    private var backButton: some View {
        Path { p in p.move(to: CGPoint(x: 16, y: 7)); p.addLine(to: CGPoint(x: 8, y: 15)); p.addLine(to: CGPoint(x: 16, y: 23)) }
            .stroke(Color(hex: 0x9097A1), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: 26, height: 30)
            .contentShape(Rectangle().inset(by: -4))
            .onTapGesture { if pickerOpen { withAnimation(.easeInOut(duration: 0.12)) { pickerOpen = false } } else { onCollapse() } }
            .accessibilityElement(children: .ignore).accessibilityLabel("Back to CC").accessibilityAddTraits(.isButton)
    }
    /// §2.2: a power button — lit in the driver lane's colour when on, a grey outline when off. Toggles `on` (the same undo as the old OFF pill). No label.
    @ViewBuilder private func powerButton(_ cc: EmitterCC, dc: Color) -> some View {
        let on = cc.on
        EuclideousCCPowerIcon()
            .stroke(on ? dc : Color(hex: 0x5C626C), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: 16, height: 16)
            .frame(width: 34, height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? dc.opacity(0.18) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? dc : Color(hex: 0x3A3E47), lineWidth: 1.5))
            .contentShape(Rectangle().inset(by: -4))
            .onTapGesture { onEdit(true) { $0[slot].on.toggle() } }
            .accessibilityElement(children: .ignore).accessibilityLabel("CC \(cc.ccNumber)").accessibilityValue(on ? "on" : "off").accessibilityAddTraits(.isButton).ringToggleTrait()
    }
    /// §2.3: ‹ CC n › in one tile — the number is draggable (plain, no own tile / glyph), #F2F4F7 on / #9097A1 off; ‹ › skip to the next free number (§1.4), hold repeats via the drag.
    @ViewBuilder private func ccStepper(_ cc: EmitterCC, width: CGFloat = EuclideousCCPartsMetrics.stepperW, chevronW: CGFloat = EuclideousCCPartsMetrics.stepperChevronW) -> some View {
        HStack(spacing: 2) {
            Text("\u{2039}").font(heavyMonoCC(14)).foregroundColor(P.muted).frame(width: chevronW, height: 30).contentShape(Rectangle()).onTapGesture { onEdit(true) { $0[slot].ccNumber = $0.nextCCNumber(from: $0[slot].ccNumber, output: output, slot: slotIndex, up: false) } }
            Text("CC").font(heavyMonoCC(9)).tracking(0.72).lineLimit(1).fixedSize().foregroundColor(P.muted).frame(width: EuclideousCCPartsMetrics.ccLabelW)
            CCNumberSlider(value: cc.ccNumber, onChange: { v, newStep in onEdit(newStep) { s in var v2 = v; if (0..<EmitterCCSet.slotsPerEmitter).contains(where: { $0 != slotIndex && s[output: output, slot: $0].ccNumber == v }) { v2 = s.nextCCNumber(from: v, output: output, slot: slotIndex, up: true) }; s[slot].ccNumber = v2 } }, plain: true, width: 34, colour: cc.on ? P.text : P.muted)   // §1.4: a drag onto a taken number skips
            Text("\u{203A}").font(heavyMonoCC(14)).foregroundColor(P.muted).frame(width: chevronW, height: 30).contentShape(Rectangle()).onTapGesture { onEdit(true) { $0[slot].ccNumber = $0.nextCCNumber(from: $0[slot].ccNumber, output: output, slot: slotIndex, up: true) } }
        }
        .frame(width: width, height: 30)   // CC PARTS §6.2: its width is the header layout's (as built until FROM's tile needs the room; never under 78)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x262930)))
        .accessibilityElement(children: .ignore).accessibilityLabel("Controller number").accessibilityValue("\(cc.ccNumber)")
        .accessibilityAdjustableAction { d in onEdit(true) { $0[slot].ccNumber = max(0, min(EmitterCC.maxCC, $0[slot].ccNumber + (d == .increment ? 1 : -1))) } }
    }
    /// §2.4: the emitter tile (display only — the output this slot sends on), the token at 22, muted look if the output is muted. No action.
    private var emitterTile: some View {
        EuclideousEmitterTokenView(size: .d22, letter: letter, state: euclideousEmitterTokenEmitterState(muted: outputMuted, activity: 0, anyRouted: true), lane: Color.clear)
            .frame(width: 22, height: 22)
            .padding(.horizontal, 6).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x262930)))
            .accessibilityElement(children: .ignore).accessibilityLabel("Output \(letter)")
    }
    /// §2.4: the driver tile — tap opens the picker (tap again closes it and changes nothing). Lit in the lane colour while the picker is open.
    /// CC PARTS §6.2: the built lane chip, then 5, the part's name (RIFF, STACK, DRUM or KIT, 11.5 heavy), and the built chevron at its trailing edge; 91 wide for all four names, so nothing moves when the part changes.
    @ViewBuilder private func driverTile(dc: Color, _ H: EuclideousCCHeaderLayout) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8).fill(pickerOpen ? dc.opacity(0.18) : Color(hex: 0x262930))
            if pickerOpen { RoundedRectangle(cornerRadius: 8).strokeBorder(dc, lineWidth: 1.5) }
            laneTab(driverLane, dc: dc).position(x: H.chip.midX, y: H.chip.midY)
            Text(euclideousCCPartName(second: second, drum: drum)).font(heavyMonoCC(EuclideousCCPartsMetrics.fromNameFont)).lineLimit(1).fixedSize().foregroundColor(Color(hex: EuclideousCCPartsMetrics.nameRGB))
                .frame(width: H.name.width, height: H.name.height, alignment: .leading).position(x: H.name.midX, y: H.name.midY)
            Path { p in p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: 4, y: 5)); p.addLine(to: CGPoint(x: 8, y: 0)) }
                .stroke(Color(hex: 0x9097A1), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(width: 8, height: 6).position(x: H.chevron.midX, y: H.chevron.midY)
        }
        .frame(width: H.from.width, height: H.from.height)
        .contentShape(Rectangle().inset(by: -4))
        .onTapGesture { withAnimation(.easeInOut(duration: 0.12)) { pickerOpen.toggle() } }
        .accessibilityElement(children: .ignore).accessibilityLabel(euclideousCCFromAX(lane: driverLane + 1, second: second, drum: drum)).accessibilityAddTraits(pickerOpen ? [.isButton, .isSelected] : [.isButton])
        .accessibilityIdentifier("cc.from")
    }
    @ViewBuilder private func leftColumn(_ cc: EmitterCC) -> some View {
        let toInert = emitterCCToIsInert(cc)        // a HOLD of 100 % keeps the hit's value for the whole gap: there is nothing to ramp TO (dimmed, still tappable)
        let curveInert = emitterCCCurveIsInert(cc)  // the curve shapes a ramp that is 0 when HOLD is 100 or RAMP is 0
        VStack(alignment: .leading, spacing: 8) {   // three label-over-segments groups, as tall as the six sliders beside them
            VStack(alignment: .leading, spacing: 3) {
                Text("VALUE").font(heavyMonoCC(9)).foregroundColor(P.muted)
                EmitterRatchetSegmented(options: ["HITS", "RIFF", "PING", "CLIMB"], selected: Self.valueModes.firstIndex(of: cc.valueMode) ?? 0, height: 24, groupLabel: "Value") { i in onEdit(true) { $0[slot].valueMode = Self.valueModes[i] } }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("TO").font(heavyMonoCC(9)).foregroundColor(P.muted)
                EmitterRatchetSegmented(options: ["REST", "NEXT"], selected: cc.to == .rest ? 0 : 1, height: 24, groupLabel: "To") { i in onEdit(true) { $0[slot].to = i == 0 ? .rest : .next } }
            }.opacity(toInert ? 0.35 : 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("CURVE").font(heavyMonoCC(9)).foregroundColor(P.muted)
                EmitterRatchetSegmented(options: ["LIN", "EXP"], selected: cc.curve == .lin ? 0 : 1, height: 24, groupLabel: "Curve") { i in onEdit(true) { $0[slot].curve = i == 0 ? .lin : .exp } }
            }.opacity(curveInert ? 0.35 : 1)
            Spacer(minLength: 0)
        }
    }
    @ViewBuilder private func rightColumn(_ cc: EmitterCC) -> some View {
        VStack(spacing: 6) {
            CCBarSlider(label: "HIGH", value: cc.high) { v, s in onEdit(s) { $0[slot].high = v } }
            CCBarSlider(label: "LOW", value: cc.low) { v, s in onEdit(s) { $0[slot].low = v } }
            CCBarSlider(label: "HOLD", value: cc.hold, lo: 0, hi: 100) { v, s in onEdit(s) { $0[slot].hold = v } }
            // RAMP reads the EFFECTIVE ramp (what HOLD leaves of the gap); the stored value is kept, so lowering HOLD restores it
            CCBarSlider(label: "RAMP", value: cc.effectiveRamp, lo: 0, hi: 100, dimmed: emitterCCFieldIsInert(.ramp, cc)) { v, s in onEdit(s) { $0[slot].ramp = v } }
            CCBarSlider(label: "PASSES", value: cc.passes, lo: 1, hi: EmitterCC.maxPasses, dimmed: emitterCCFieldIsInert(.passes, cc)) { v, s in onEdit(s) { $0[slot].passes = v } }
            // CC page v2 amendment 1 (2026-11-15): the MUTE slider is removed — a muted output parks each CC at its LOW. (The controls block is rebuilt in CC page v2 slice 4.)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - CC PARTS §6.5 — a picker tile's bar

/// One tile's bar: a cell for each step of the lane's pass that is playing (the first while stopped), lit where the part is due, and the step that is playing.
struct EuclideousCCTileBar: Equatable { var hits: [Bool] = []; var playing = -1 }
/// The eight tiles' bars for one evaluation of the picker. A bar's hits change only when the lane begins a new pass, so they are worked out then (by the trace's own `EuclideousCCLane.isDue`) and kept; the playing
/// step is read every frame. Main thread only.
final class EuclideousCCTileBars {
    private var start = [Int64](repeating: Int64.min, count: 8)
    private var hits = [[Bool]](repeating: [], count: 8)
    func bar(_ i: Int, lanes: [EuclideousCCLane?], beat: Double, playing: Bool) -> EuclideousCCTileBar {
        let lane = i / 2, second = i % 2 == 1
        guard lane < lanes.count, let v = lanes[lane], v.cfg.sub > 0, v.cfg.n > 0 else { return EuclideousCCTileBar() }
        let tick = playing ? Int64((max(0, beat) / v.cfg.sub + 1e-6).rounded(.down)) : 0
        let raw = Int64(v.phase(tick).raw), first = tick - raw, n = max(1, min(32, v.cycleLen))
        if start[i] != first || hits[i].count != n {
            let dueLane = euclideousDrumDueLane(cfg: v.cfg, line: v.line, kitLit: v.kitLit), rule = EuclideousNotesRule(line: v.line, ranks: v.ranks, poly: v.poly)
            hits[i] = (0..<n).map { v.isDue(second: second, tick: first + Int64($0), dueLane: dueLane, rule: rule) }
            start[i] = first
        }
        return EuclideousCCTileBar(hits: hits[i], playing: playing ? Int(raw) : -1)
    }
}

/// CC PARTS §6.4: the bar that is playing, for a tab that draws one (a new-order slot's trace). It looks at the bar count ten times a second while `moving`, and draws its content again only when the bar has moved on;
/// the page's own changes build it anew. Not moving: bar 0 (stopped: the first bar), and nothing ticks.
struct EuclideousCCBarClock: View {
    let moving: Bool
    let barAt: (Date) -> Int
    let content: (Int) -> AnyView
    @State private var bar = 0
    var body: some View {
        ZStack(alignment: .topLeading) {
            content(moving ? bar : 0)
            if moving {
                TimelineView(.animation(minimumInterval: 0.1)) { tl in
                    let b = barAt(tl.date)
                    Color.clear.onChange(of: b) { bar = $0 }.onAppear { bar = b }
                }
                .frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
