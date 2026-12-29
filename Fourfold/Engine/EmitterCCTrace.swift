//  EmitterCCTrace.swift — CC tab: the one-bar picture of what an emitter sends (pure; Foundation + CoreGraphics only, in the test target).
//
//  The page gathers the hits of every lane routed to an emitter (a beat inside the bar and the riff's WRITTEN rank at that hit), `emitterCCMergeHits` makes them the emitter's ONE hit stream, and `emitterCCTrace` turns that into the curve the engine's
//  hold-then-ramp shape would draw — through the SAME `EmitterCCCfg.value` and `emitterCCShape` the Router uses, so the picture and the Router's `ccOnHit` agree on what a hit sends and where a ramp goes. The painter (`CCPanelViews.swift`) only draws
//  what comes back.

import Foundation
import CoreGraphics

// MARK: - the trace: one bar of the emitter's output

/// A hit of a lane routed to the emitter, at a beat inside the bar; `rank` is the riff grid's WRITTEN rank (1…8) at the riff playhead of the lane whose hit it is, 0 for a column with no note (a RIFF rest: no new value, the current shape continues).
/// `lane` is the lane (0…3) whose hit it is (the dots and the playhead wear its colour); `ordinal` is that lane's riff ordinal at the hit (PING-PONG reads its parity, CLIMB its place in the span — the Router's `advOrd`); `passHits` is the lane's hits per
/// pass (CLIMB's span unit); `barHits` is how many hits the lane has in the bar (its ordinal advances by that each bar; 0 ⇒ counted from the events); `count` / `routed` are the merged event's lane count (HITS).
struct EmitterCCTraceHit: Equatable { var beat: Double; var rank: Int; var lane: Int = 0; var ordinal: Int64 = 0; var passHits: Int = 1; var barHits: Int = 0; var count: Int = 1; var routed: Int = 1 }
/// Several lanes routed to one emitter hit as ONE stream (amendment 1): hits on the same step (the same beat, within 1e-6) are ONE event, read from the first of them in lane order, whose `count` is how many lanes hit and whose `routed` is the number of lanes
/// routed here and not stopped or muted. Sorted by beat.
func emitterCCMergeHits(_ raw: [EmitterCCTraceHit], routed: Int) -> [EmitterCCTraceHit] {
    let sorted = raw.sorted { $0.beat != $1.beat ? $0.beat < $1.beat : $0.lane < $1.lane }
    var out: [EmitterCCTraceHit] = []
    for h in sorted {
        if var last = out.last, abs(last.beat - h.beat) < 1e-6 { last.count += 1; out[out.count - 1] = last; continue }
        var e = h; e.count = 1; e.routed = max(1, routed); out.append(e)
    }
    return out
}
struct EmitterCCTrace: Equatable {
    /// The output sampled on the 1/96-note grid across the bar: `(beat, value)`, value 0…127 (what the engine would send, rounded). Empty when no hit lands in the bar (the emitter would be silent).
    var points: [CGPoint]
    /// The lane whose hit is in effect at each point (parallel to `points`) — the lane that set the value being drawn.
    var pointLanes: [Int] = []
    /// A dot on each hit that carries a value: `(beat, value)`, and the lane each belongs to (parallel).
    var dots: [CGPoint]
    var dotLanes: [Int] = []
    /// Every hit's beat (the ticks under the trace), rests included.
    var ticks: [Double]
    /// The step grid's lines (beats).
    var gridBeats: [Double]
    var barBeats: Double
    // CC PARTS §6.4 (the edit page's trace alone draws these)
    /// The values the levels give, as faint lines behind the curve: four for VEL and GATE, eight for RIFF and STACK, none for HITS, PING and CLIMB. `levelRGB` = their dark colour.
    var levels: [Int] = []
    var levelRGB: UInt32 = 0
    /// On a KIT: the note number of the drum that plays on each hit (parallel to `ticks`; empty off a kit).
    var tickNotes: [Int] = []
}
/// §6.4 — the faint lines of a slot's trace: the values its levels give. VEL and GATE: levels 1 to 4. RIFF and STACK: ranks 1 to 8 through the built formula over `span`.
func emitterCCLevelLines(cfg: EmitterCCCfg, kind: EuclideousCCValueKind, span: EmitterCCRiffSpan) -> (values: [Int], rgb: UInt32) {
    switch kind {
    case .vel, .gate: return ((1...4).map { euclideousCCLevelValue(level: $0, low: cfg.low, high: cfg.high) }, EuclideousCCPartsMetrics.levelLineRGB)
    case .riff: return ((1...8).map { cfg.riffValue(rank: $0, span: span) }, EuclideousCCPartsMetrics.rankLineRGB)
    case .hits, .ping, .climb: return ([], 0)
    }
}
/// The CC value a hit carries — the engine's own `EmitterCCCfg.value(rank:ordinal:span:passHits:count:routed:)`: HITS LOW + count/routed × (HIGH − LOW); RIFF the rank's value over the riff's span, nil for a rest (rank 0); PING-PONG LOW on an even ordinal,
/// HIGH on an odd one; CLIMB the hit's place in the span.
func emitterCCHitValue(_ cfg: EmitterCCCfg, rank: Int, ordinal: Int64 = 0, span: EmitterCCRiffSpan = .full, passHits: Int = 1, count: Int = 1, routed: Int = 1) -> Int? {
    cfg.value(rank: rank, ordinal: ordinal, span: span, passHits: passHits, count: count, routed: routed)
}
/// The emitter's output over one bar from its merged, time-ordered hit events (`emitterCCMergeHits`), mirroring the Router's shape (amendment 1): at each hit the value jumps to the hit value, HOLDs it for `hold` % of the gap, RAMPs over the effective ramp
/// (`min(ramp, 100 − hold)` % of the gap; 0 ⇒ jump to the target at the end of the hold) along the curve to the target — LOW (REST) or the next event's value (NEXT; the hit's own value when the next is a RIFF rest) — and sits at the target until the next
/// hit. gap = the time to the next hit (the first hit of the next bar after the last). The bar repeats, so a position before the first hit reads the last hit's shape from the previous bar. A RIFF rest carries no value: the previous shape continues.
func emitterCCTrace(cfg: EmitterCCCfg, hits rawHits: [EmitterCCTraceHit], barBeats: Double, gridBeats step: Double = 1, span: EmitterCCRiffSpan = .full) -> EmitterCCTrace {
    let bar = max(0.25, barBeats)
    let hits = rawHits.filter { $0.beat >= 0 && $0.beat < bar }.sorted { $0.beat < $1.beat }
    var grid: [Double] = []
    var g = 0.0
    while g < bar - 1e-9 { grid.append(g); g += max(0.125, step) }
    guard !hits.isEmpty else { return EmitterCCTrace(points: [], dots: [], ticks: [], gridBeats: grid, barBeats: bar) }
    let n = hits.count
    let holdF = Double(cfg.hold) / 100, rampF = Double(cfg.effectiveRamp) / 100
    // hit k's absolute time on the unrolled timeline (k may run past n or below 0 for the neighbouring bars)
    func at(_ k: Int) -> Double { let lap = Int((Double(k) / Double(n)).rounded(.down)); return hits[k - lap * n].beat + Double(lap) * bar }
    // A lane's riff ordinal advances by the number of its hits in a bar, so the bar before / after this one carries each hit's ordinal ∓ that — which matters to PING-PONG (an odd count flips the parity every bar: the segment that glides on into
    // the next bar aims at the OTHER value, and the one before the first hit was left by the previous bar's opposite parity) and to CLIMB.
    var perBar: [Int: Int64] = [:]
    for h in hits { perBar[h.lane, default: 0] += 1 }
    func value(_ k: Int) -> Int? {
        let lap = Int((Double(k) / Double(n)).rounded(.down)); let h = hits[k - lap * n]
        let adv = Int64(h.barHits > 0 ? h.barHits : Int(perBar[h.lane] ?? 0))
        return emitterCCHitValue(cfg, rank: h.rank, ordinal: h.ordinal &+ Int64(lap) &* adv, span: span, passHits: h.passHits, count: h.count, routed: h.routed)
    }
    func laneOf(_ k: Int) -> Int { let lap = Int((Double(k) / Double(n)).rounded(.down)); return hits[k - lap * n].lane }
    // the latest hit that carries a value at or before beat b (searching backwards across bars), or nil when none carries one
    func lastEvent(atOrBefore b: Double) -> Int? {
        var k = n - 1
        // the latest k with at(k) <= b, on the unrolled timeline
        while k >= 0 && at(k) > b + 1e-9 { k -= 1 }
        var tries = 0
        while tries <= n {
            let kk = k - tries
            if value(kk) != nil { return kk }
            tries += 1
        }
        return nil
    }
    func output(at b: Double) -> (value: Int, lane: Int)? {
        guard let e = lastEvent(atOrBefore: b), let v = value(e) else { return nil }
        let lane = laneOf(e)
        let te = at(e), gap = max(1e-9, at(e + 1) - te), el = b - te
        let holdT = gap * holdF, rampT = gap * rampF
        if el < holdT - 1e-9 { return (v, lane) }
        let target = cfg.hold >= 100 ? v : (cfg.effectiveTo == .rest ? cfg.low : (value(e + 1) ?? v))   // HOLD 100 % = steps: the value stays until a new one arrives; §4.4: HITS reads TO as REST
        if rampT <= 1e-9 || el >= holdT + rampT - 1e-9 { return (target, lane) }   // no ramp: it jumps to the target at the end of the hold; after the ramp it sits there
        let f = (el - holdT) / rampT
        return (Int((Double(v) + (Double(target) - Double(v)) * emitterCCShape(f, curve: cfg.curve)).rounded()), lane)
    }
    var pts: [CGPoint] = [], ptLanes: [Int] = []
    let steps = Int((bar * 24).rounded())
    for i in 0...steps {
        let b = Double(i) / 24
        guard let o = output(at: min(b, bar - 1e-9)) else { continue }
        pts.append(CGPoint(x: b, y: Double(max(0, min(127, o.value))))); ptLanes.append(o.lane)
    }
    var dots: [CGPoint] = [], dotLanes: [Int] = []
    for h in hits { if let v = emitterCCHitValue(cfg, rank: h.rank, ordinal: h.ordinal, span: span, passHits: h.passHits, count: h.count, routed: h.routed) { dots.append(CGPoint(x: h.beat, y: Double(v))); dotLanes.append(h.lane) } }
    return EmitterCCTrace(points: pts, pointLanes: ptLanes, dots: dots, dotLanes: dotLanes, ticks: hits.map { $0.beat }, gridBeats: grid, barBeats: bar)
}
/// The lane whose hit is in effect at bar position `beat` (the nearest drawn point at or before it), nil when the trace is empty.
func emitterCCTraceLane(_ t: EmitterCCTrace, atBeat beat: Double) -> Int? {
    var best: Int? = nil
    for (i, p) in t.points.enumerated() where Double(p.x) <= beat + 1e-9 && i < t.pointLanes.count { best = t.pointLanes[i] }
    return best ?? t.pointLanes.first
}

// MARK: - which controls matter

/// The bar sliders of an emitter's page (MUTE removed — amendment 1). CC page v2's own visibility is `euclideousCCVisibleControls`; this is kept for the legacy callers still compiled.
enum EmitterCCField: Int, CaseIterable { case high, low, hold, ramp, passes }
/// True when a control changes nothing in the emitter's current settings (legacy CC-slots helper): RAMP has nothing to work with when HOLD is 100 (the hit's value is held for the whole gap); PASSES is CLIMB's span; HIGH, LOW and HOLD are always read (LOW is also the REST target).
func emitterCCFieldIsInert(_ f: EmitterCCField, _ cc: EmitterCC) -> Bool {
    switch f {
    case .ramp: return cc.hold >= 100
    case .passes: return cc.valueMode != .climb
    case .high, .low, .hold: return false
    }
}
func emitterCCToIsInert(_ cc: EmitterCC) -> Bool { cc.hold >= 100 }
func emitterCCCurveIsInert(_ cc: EmitterCC) -> Bool { cc.effectiveRamp == 0 }

/// Sliding the CC NUMBER on an emitter's page: up raises it, `emitterCCNumberDragPointsPerStep` points a step, pinned to 0…`EmitterCC.maxCC`. Relative to where the touch began, so the first touch never jumps the value.
let emitterCCNumberDragPointsPerStep: CGFloat = 3
func emitterCCNumberDrag(start: Int, travelUp: CGFloat) -> Int {
    let steps = Int((travelUp / emitterCCNumberDragPointsPerStep).rounded())
    return max(0, min(EmitterCC.maxCC, start + steps))
}

/// The drawn curve's value (0…127) at bar position `beat`, interpolated along the same polyline the page strokes — so a marker riding it lands exactly on the static dots when the playhead reaches them. nil with fewer than two points.
func emitterCCTraceValue(_ points: [CGPoint], atBeat beat: Double) -> Double? {
    guard points.count > 1 else { return nil }
    if beat <= Double(points[0].x) { return Double(points[0].y) }
    var i = 1
    while i < points.count && Double(points[i].x) < beat { i += 1 }
    if i >= points.count { return Double(points[points.count - 1].y) }
    let a = points[i - 1], b = points[i]
    let w = Double(b.x - a.x)
    return w > 1e-12 ? Double(a.y) + (Double(b.y) - Double(a.y)) * (beat - Double(a.x)) / w : Double(b.y)
}

/// A trace point in a tile `size` (value 127 at the top, 0 at the bottom; beat 0 at the left, the bar's end at the right).
func emitterCCTracePoint(_ p: CGPoint, barBeats: Double, size: CGSize, inset: CGFloat = 0) -> CGPoint {
    CGPoint(x: inset + CGFloat(p.x / max(1e-9, barBeats)) * (size.width - 2 * inset), y: inset + (1 - CGFloat(p.y) / 127) * (size.height - 2 * inset))
}

// MARK: - CC PARTS (Docs/ferry-cc-parts.md) — the trace of a slot that follows a PART, over a real bar

/// One hit of the slot's part on the timeline (beats): the value it carries (nil: a riff rest, or a stack that strikes nothing: no new value), and the time HOLD and RAMP are shares of (§2.5).
struct EmitterCCPartEvent: Equatable { var beat: Double; var value: Int?; var gap: Double; var lane = 0 }
/// The events of a part's hits for a slot: each hit at the time its note sounds (`beat + shift`), with the value the slot's kind reads from it.
func emitterCCPartEvents(cfg: EmitterCCCfg, kind: EuclideousCCValueKind, hits: [EuclideousCCPartHit], lane: Int, span: EmitterCCRiffSpan) -> [EmitterCCPartEvent] {
    hits.map { EmitterCCPartEvent(beat: $0.beat + $0.shift, value: cfg.value(kind: kind, $0.input(kind), span: span), gap: $0.gap, lane: lane) }
}
/// What the slot's output is at `b` (the Router's shape, `ccBuildSegment`): the latest hit that carries a value at or before `b` jumps to it, HOLDs it for `hold` % of its gap, RAMPs over the effective ramp along the curve to the
/// target and sits there until the next value. The target is LOW (REST), or the NEXT hit's value (its own where that hit carries none); at HOLD 100 the value stays. nil before the first value.
func emitterCCPartOutput(cfg: EmitterCCCfg, kind: EuclideousCCValueKind, events: [EmitterCCPartEvent], at b: Double) -> (value: Int, lane: Int)? {
    var e = -1
    for (i, ev) in events.enumerated() { if ev.beat > b + 1e-9 { break }; if ev.value != nil { e = i } }
    guard e >= 0, let v = events[e].value else { return nil }
    let ev = events[e], el = b - ev.beat
    let holdT = ev.gap * Double(cfg.hold) / 100, rampT = ev.gap * Double(cfg.effectiveRamp) / 100
    if el < holdT - 1e-9 { return (v, ev.lane) }
    let next: Int? = e + 1 < events.count ? events[e + 1].value : nil
    let target = cfg.hold >= 100 ? v : (cfg.effectiveTo(kind: kind) == .rest ? cfg.low : (next ?? v))
    if rampT <= 1e-9 || el >= holdT + rampT - 1e-9 { return (target, ev.lane) }
    return (Int((Double(v) + (Double(target) - Double(v)) * emitterCCShape((el - holdT) / rampT, curve: cfg.curve)).rounded()), ev.lane)
}
/// §6.4: the trace of the bar that begins at `barStart`, from the part's events around it (those before it shape its start, the one after it is the last one's NEXT). Sampled on the 1/96-note grid as the built trace is;
/// a dot on each hit of the bar that carries a value, a tick on every hit of the bar.
func emitterCCPartTrace(cfg: EmitterCCCfg, kind: EuclideousCCValueKind, events: [EmitterCCPartEvent], barStart: Double, barBeats: Double, gridBeats step: Double = 1) -> EmitterCCTrace {
    let bar = max(0.25, barBeats)
    var grid: [Double] = [], g = 0.0
    while g < bar - 1e-9 { grid.append(g); g += max(0.125, step) }
    var pts: [CGPoint] = [], ptLanes: [Int] = []
    for i in 0...Int((bar * 24).rounded()) {
        let b = Double(i) / 24
        // (the bar's last point is read just inside it: a hit on the next bar's first beat belongs to the next bar's trace. Amendment 1: it was read 1e-9 inside, which the hit test's own tolerance took for the bar line,
        // so every trace ended in a stroke up to the next bar's first value.)
        guard let o = emitterCCPartOutput(cfg: cfg, kind: kind, events: events, at: barStart + min(b, bar - 1e-6)) else { continue }
        pts.append(CGPoint(x: b, y: Double(max(0, min(127, o.value))))); ptLanes.append(o.lane)
    }
    let inBar = events.filter { $0.beat >= barStart - 1e-9 && $0.beat < barStart + bar - 1e-9 }
    var dots: [CGPoint] = [], dotLanes: [Int] = []
    for e in inBar { if let v = e.value { dots.append(CGPoint(x: e.beat - barStart, y: Double(v))); dotLanes.append(e.lane) } }
    return EmitterCCTrace(points: pts, pointLanes: ptLanes, dots: dots, dotLanes: dotLanes, ticks: inBar.map { $0.beat - barStart }, gridBeats: grid, barBeats: bar)
}

// MARK: - CC PARTS AMENDMENT 1 (Docs/ferry-cc-parts-amendment-1.md) §1.2 — every slot's trace is the bar that is playing

/// The trace of slot `cc` over bar `bar` (0-based; the page asks for the bar that is playing, the first while stopped), from the hits of the part it follows on lane `v`. It is drawing only, and for every slot:
/// - a slot that stores a part or a walk value (the new order): its part's hits at the time their note sounds (FEEL and NUDGE in), as before;
/// - a slot that stores neither: the lane's own hits at the step's own time (the built slot's CC does not move with FEEL or NUDGE), with the value its stored mode gives. Until this amendment its trace was the lane's
///   lap laid end to end from beat 0, the same stopped or playing.
/// The hits before the bar shape its start and the one after it is the last one's NEXT: four passes each way are looked at for a stack or a kit (which may play one pass in several), one for the lane's own hits.
/// `riffSpan` = the riff grid's own span (RIFF on the first part). Returns the bar's hits too (a KIT's note numbers are read from them).
func euclideousCCSlotTrace(_ cc: EmitterCC, lane v: EuclideousCCLane, bar: Int, barBeats: Double, riffSpan: EmitterCCRiffSpan) -> (trace: EmitterCCTrace, hits: [EuclideousCCPartHit]) {
    let cfg = EmitterCCCfg(cc), second = cfg.second
    let kind = euclideousCCValueKind(mode: cfg.valueMode, walk: cfg.walkValue, second: second, drum: v.isDrum)
    let bb = max(0.25, barBeats), start = Double(max(0, bar)) * bb, sub = v.cfg.sub > 0 ? v.cfg.sub : 0.25      // the lane's own step: the hits are on its ticks
    let pad = Int64(min(160, v.cycleLen * (second ? 4 : 1) + 2))
    let t0 = Int64((start / sub).rounded(.down)), t1 = Int64(((start + bb) / sub).rounded(.up))
    var hits = euclideousCCPartHits(v, second: second, ticks: max(0, t0 - pad)...(t1 + pad))
    if !cfg.newOrder { for i in hits.indices { hits[i].shift = 0 } }
    let span: EmitterCCRiffSpan = second ? .full : riffSpan
    var tr = emitterCCPartTrace(cfg: cfg, kind: kind, events: emitterCCPartEvents(cfg: cfg, kind: kind, hits: hits, lane: v.lane, span: span), barStart: start, barBeats: bb)
    let lines = emitterCCLevelLines(cfg: cfg, kind: kind, span: span); tr.levels = lines.values; tr.levelRGB = lines.rgb
    return (tr, hits.filter { $0.beat + $0.shift >= start - 1e-9 && $0.beat + $0.shift < start + bb - 1e-9 })
}

/// Amendment 1 §1.2 ("Redraw a trace when its bar or its settings change, not on every frame"): the sixteen slots' traces as last worked out, each kept until its bar or anything it was read from changes. The key
/// holds what `euclideousCCSlotTrace` reads, value for value, so a kept trace is exactly the one that would be worked out again; the lane's walk config, which can't be compared, is stood for by the stamp of the
/// page's holder of them (`EuclideousWalkConfigHolder.generation`: it moves whenever a config's inputs do). Main thread only.
final class EuclideousCCTraceCache {
    struct Key: Equatable {
        var generation: Int
        var cc: EmitterCC, bar: Int, barBeats: Double
        var line: EuclidLine, lane: Int, ranks: [Int], poly: PolyRiffSnap?, kitLit: Bool, velocityGrid: [Int], gateGrid: [Int], beatsPerBar: Double, allChain: [UInt8], sceneStart: Double, tempo: Double, stackColumns: Int
        var span: EmitterCCRiffSpan
        var kit: [UInt8], lit: [Bool]          // a KIT slot's note numbers: the kit's notes and which are lit (empty for every other slot)
        init(generation: Int, cc: EmitterCC, bar: Int, barBeats: Double, lane v: EuclideousCCLane, span: EmitterCCRiffSpan, kit: [UInt8] = [], lit: [Bool] = []) {
            self.generation = generation; self.cc = cc; self.bar = bar; self.barBeats = barBeats
            line = v.line; lane = v.lane; ranks = v.ranks; poly = v.poly; kitLit = v.kitLit; velocityGrid = v.velocityGrid; gateGrid = v.gateGrid; beatsPerBar = v.beatsPerBar; allChain = v.allChain
            sceneStart = v.sceneStart; tempo = v.tempo; stackColumns = v.stackColumns.key
            self.span = span; self.kit = kit; self.lit = lit
        }
    }
    private var keys = [Key?](repeating: nil, count: EmitterCCSet.count)
    private var traces = [EmitterCCTrace?](repeating: nil, count: EmitterCCSet.count)
    private(set) var builds = 0
    func trace(slot k: Int, key: Key, build: () -> EmitterCCTrace) -> EmitterCCTrace {
        guard k >= 0, k < keys.count else { builds += 1; return build() }
        if let t = traces[k], keys[k] == key { return t }
        builds += 1
        let t = build()
        keys[k] = key; traces[k] = t
        return t
    }
}
