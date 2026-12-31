//  Snapshot.swift
//  MidiSpark — the snapshot bridge (spec v2.8 §7).
//
//  The render thread NEVER reads the document. It reads a SnapshotBox: flat, fixed-size,
//  immutable after construction, published by atomic pointer swap. The UI thread builds
//  boxes (SnapshotBuilder) and publishes them (SnapshotStore.publish, MAIN THREAD ONLY).
//  Reads on the render thread are lock-free and allocation-free (acquire = one atomic load).

import Foundation
// Foundation-only on purpose: the effective-parameter functions below (§3.2 morph interpolation +
// quantization) are pure and unit-tested off-device. SnapshotStore — the one piece needing
// swift-atomics — lives in SnapshotStore.swift so this file can join the test target.

// MARK: - Fixed geometry

enum Snap {
    // FERRY ROW UNIFICATION (Paul 2026-09-27): rows = ferries × rowsPerFerry. Every one of the 8 play ferries — the
    // one currently open on the bench or playing quietly in the background, no distinction — owns a FIXED, DEDICATED
    // block of `rowsPerFerry` engine rows (`ferryRowBase(t)..<ferryRowBase(t)+rowsPerFerry`), always live. This
    // replaces the old model (rows 0–7 shared by whichever ferry was on the bench + a dead pre-ferry "PIECE"
    // arrangement grid, rows 8–15 one mono row per background ferry via `playLayerRowBase`, now gone) — see
    // Docs status log "FERRY ROW UNIFICATION" and the plan it landed from. Cell index stays `col * Snap.rows + row`.
    // §E 16-STEP FLIP (Paul 2026-09-02): `cols` is the DEFAULT/uniform BAR width (8 — one bar = 8 steps; the whole cycle
    // math + uniform fast path key on it, so it STAYS 8 and the default part is byte-identical). `maxCols` is the
    // ALLOCATION ceiling — the widest a part's loop can be (16). Cell storage + column loops + per-row loop-length CLAMPS
    // use maxCols; a part whose rowLength > cols is non-uniform → the proven multi-clock per-row path plays its 16 columns.
    static let cols = 8, machines = 16, maxCols = 16
    static let ferries = 8, rowsPerFerry = 4
    // EUCLIDEOUS (Paul 2026-10-05): ONE further reserved row, past the last ferry's own block — the standalone
    // 4-lane instrument page's one EuclidMachine cell lives here, PINNED (its rowLane set to a single-column lap
    // mask), always live, independent of which ferry is open on the BUILD-page bench. Deliberately NOT reused
    // from the existing "chain audition" squat-in-whichever-ferry-row-is-empty mechanism — that's singular,
    // fragile, and coupled to unrelated BUILD-page bench state, the wrong foundation for "a reliable, always-on
    // instrument." The render engine itself is confirmed ferry-agnostic (every `for r in 0..<Snap.rows` loop in
    // Router.swift/Kernel.swift/SnapshotBuilder.swift treats every row identically; ferry/row-block semantics
    // live entirely in BUILD-page authoring code, which derives a row range FROM a ferry index via
    // `ferryRowBase(t)`, never a ferry index FROM a row via reverse division) — so one extra non-ferry row is
    // safe to add without touching render-path logic at all.
    static let euclideousRow = ferries * rowsPerFerry   // = 32, the first index beyond the last ferry's own block
    static let rows = ferries * rowsPerFerry + 1   // 33 = 32 ferry rows + Euclideous's own reserved row
    static var cells: Int { maxCols * rows }   // the per-cell array/feed size (index = col*rows + row, col 0…15)
    // delta §9 item 11: a source filter ≥17 matches no held note (NotePool.matches never sees chan ≥16),
    // so it is the render-free way to express a MUTED receiver — its subscribers read an empty pool.
    static let mutedSourceFilter: UInt8 = 17
    // §E 16-step: pad a per-COLUMN array up to maxCols (an old 8-col save decodes short) so 16-wide indexing is safe.
    static func padCols<T>(_ a: [T], _ fill: T) -> [T] { a.count >= maxCols ? a : a + Array(repeating: fill, count: maxCols - a.count) }
    // Ladders shared by builder and kernel. Order MUST match the enums' allCases (§8: stable).
    static let stepRateBeats: [Double] = StepRate.allCases.map(\.beats)
}

// MARK: - Flat cell (one per grid position; machineIndex < 0 = empty)

struct SnapCell {
    var machineIndex: Int16 = -1   // CR-13a: Int16 (was Int8) — with the 16-machine cap gone, a document machine index can exceed 127; Int8(index) trapped at ≥128
    var alt = false
    var bypassed = false
    var passthrough = false     // NO-MACHINE chain (Paul 2026-08-23): a LIVE WIRE — its input passes straight through in
                                // realtime via the bypass monitor (reconcileBypass), NOT the grid's step clock; skipped in emitColumnHolds.
    var muted = false
    var dormant = false        // LADDER: a non-active rung while LADDER mode is on — silent (skipped at the emit
                               // guards, like `muted`) but present/visible; resolved in the builder so the render
                               // thread stays LADDER-unaware. Default false → identical to pre-LADDER behaviour.
    var busMask: UInt8 = 0     // the cell's exits (non-zero ⇒ it emits); a Euclideous lane's real port is chosen per note (`FourfoldPorts`)
    var runStartColumn: Int8 = -1   // LEGATO precompute (§7 v2.4) — UI-thread work, render just reads
    // v3.0 graph routing (delta §1, precomputed here so render never scans):
    var resolvedParent: Int8 = -1   // referenced row IF occupied & ≠ self, else −1 (= MIDI IN)
    var inputChannel: UInt8 = 0     // delta §7: source filter, 0 = OMNI, 1–16 channel, ≥17 = match-nothing
                                    // (a muted receiver; Snap.mutedSourceFilter). Resolved from the cell's
                                    // receiver at build time — MIDI-IN cells only; render just reads it.
    var inputChanMask: UInt16 = 0xFFFF   // MULTI-CHANNEL (Paul 2026-08-21): the cell's channel bitmask (bit c = channel c+1); 0xFFFF = OMNI. The render filters on THIS; `inputChannel` above stays for metering/compat.
    var resolvedReceiver: Int8 = -1 // delta §9 item 11: the receiver a MIDI-IN cell reads (0–3), else −1
    var inputCableMask: UInt8 = 0b1111  // §item 11 INPUT CABLES: the receiver's cable bitmask (ANY = all); render just reads it
    var chordSplit = ChordSplit()   // §cell-edit D: which held source notes this cell takes (ALL default); render reads via srcCount/srcAscending(for:)
    var velFloor: UInt8 = 1         // §cell-edit D VELOCITY WINDOW: admit source notes with velocity in [floor, ceil]
    var velCeil: UInt8 = 127        // (1…127 default = admit all); applied in srcCount/srcAscending(for:) before the split
    var inputRangeLo: UInt8 = 0     // RANGE (§2): the receiver's note WINDOW — admit source notes with note ∈ [lo, hi]
    var inputRangeHi: UInt8 = 127   // (0…127 default = admit all); applied in srcCount/srcAscending(for:) with the vel window
    var chopMain: UInt8 = 0xFF       // §cell-edit F: per-slice → the cell's own emitters (bit i = slice i)
    var chopAlt: UInt8 = 0           // §cell-edit F: per-slice → ALSO the shared ALT destination
    var chopMute: UInt8 = 0          // §cell-edit F: per-slice → silenced (overrides)
    var chopAltMask: UInt8 = 0       // §cell-edit F: the shared ALT destination as a bus bitmask
    var chopActive = false           // fast-path: any slice deviates from all-MAIN
    // CELL MACHINE (feat/EditPageSpike): the resolved processor CHAIN — one SnapParams per slot, head first,
    // resolved from the cell's `processors` (or a 1-slot head from the Machine's A face when the cell has none).
    // `slotBypass[k]` = slot k's true-bypass. (Morph removed — SnapMachine carries only the single A face.) The
    // head-only stage-1 reads `proc` (== procs[0]) and `bypassed` (== slotBypass[0]); stage-2 runs the whole
    // chain in series (Router pipeline) with only the TAIL emitting.
    var procs: [SnapParams] = [SnapParams()]
    var slotBypass: [Bool] = [false]
    var proc: SnapParams { procs.first ?? SnapParams() }   // the head treatment (stage-1 read path)
}

// MARK: - Resolved per-state params (the single resolved param bag — the A/B morph layer was removed; paramsB/typeB are decode-only legacy)

// MARK: - EMITTER RATCHET (RATCH tab ferry 2026-10-28) — the four output ratchets as the render thread reads them
// Fixed-size VALUE storage only (four named members, no array): copying a snapshot never touches the heap. `patternMask` is built on the MAIN thread, by the page's own Euclid function (`emitterRatchetPatternMask`), so the
// render thread never runs it: bit i set ⇔ pattern step i is a hit (§1.7).
struct EmitterRatchetCfg: Equatable {
    var on = false
    var steps = 8, hits = 3, offset = 0, chance = 100, strikes = 3
    var restartBars = 0     // RESTART (2026-11-03): 0 = FREE; else the Router restarts this output's count every N host bars (read on the render thread to compute the restart block)
    /// The default 8 / 3 / 0 pattern as a literal: `init()` runs on the RENDER thread too (the Router's inert default for a cell with no ratchets), and building the mask needs a heap array — `EmitterRatchetTests` pins this
    /// literal to `emitterRatchetPatternMask(steps: 8, hits: 3, offset: 0)`.
    static let defaultPatternMask: UInt16 = 0b0100_1001
    var patternMask: UInt16 = EmitterRatchetCfg.defaultPatternMask
    // RATCH EXPAND ferry (2026-11-04): the strike MODE / GAP / END and the RANGE and HIT values, read on the render
    // thread. `patternMaskNoOffset` is the OFFSET-0 Euclid mask, built on the main thread, so the decision can map a
    // hitting slot to its pre-OFFSET hit ordinal (§1.4) without rebuilding the pattern on the render thread.
    var mode: EmitterStrikeMode = .fix
    var rangeMin = 2, rangeMax = 4
    var hitCountBits: UInt32 = 0xAAAA_AAAA
    var gap: EmitterStrikeGap = .fit
    var end: EmitterStrikeEnd = .cut
    var patternMaskNoOffset: UInt16 = EmitterRatchetCfg.defaultPatternMask
    // RATCH v2 ferry (2026-11-15): the RESOLVED strike-count set / per-hit / SPREAD / VEL, read on the render thread (nil-deriving done on the main thread in `init`). Defaults = {3} / off / 1 / 0 / FLAT / 50 ⇒ the FIX ×3 FIT path, byte-identical.
    var countsBits: UInt8 = 0b010          // §1.1 {3}
    var perHit = false                     // §1.2
    var length: EmitterStrikeLength = .one // §1.3
    var bend = 0                           // §1.4
    var vel: EmitterStrikeVel = .flat      // §1.5
    var depth = 50                         // §1.5
    init() {}
    init(_ r: EmitterRatchet) {
        let n = r.normalized()
        on = n.on; steps = n.steps; hits = n.hits; offset = n.offset; chance = n.chance; strikes = n.strikes; restartBars = n.restartBars
        // EMITTER STRIP GESTURES (2026-11-18): a hand-edited `customMask` wins over the Euclidean pattern (nil ⇒ byte-identical).
        patternMask = emitterRatchetEffectiveMask(n)
        mode = n.mode; rangeMin = n.rangeMin; rangeMax = n.rangeMax; hitCountBits = n.hitCountBits; gap = n.gap; end = n.end
        patternMaskNoOffset = emitterRatchetEffectiveMaskNoOffset(n)
        countsBits = n.countsBitsResolved; perHit = n.perHitResolved; length = n.lengthResolved; bend = n.bendResolved; vel = n.velResolved; depth = n.depthResolved   // RATCH v2 §1.7 resolve
    }
    @inline(__always) func isHit(_ i: Int) -> Bool { i >= 0 && i < 16 && (patternMask >> UInt16(i)) & 1 != 0 }
    /// §1.4: the HIT count (1…4) for pre-OFFSET hit ordinal `h`.
    @inline(__always) func hitCount(_ h: Int) -> Int { guard h >= 0 && h < 16 else { return 3 }; return Int((hitCountBits >> UInt32(2 * h)) & 0b11) + 1 }
    /// RATCH LENGTH ferry (2026-11-15) §2.3: the most strikes a hit can ratchet to (PER HIT ⇒ 4; else the largest COUNTS member) — the worst-case count AUTO spaces for, so AUTO's resolved length is stable across hits.
    @inline(__always) var maxCount: Int { perHit ? 4 : emitterCountMemberMax(countsBits) }
}
struct EmitterRatchetSnap: Equatable {
    var e0 = EmitterRatchetCfg(), e1 = EmitterRatchetCfg(), e2 = EmitterRatchetCfg(), e3 = EmitterRatchetCfg()
    /// FX COUNTS (dev builds only, RATCH tab ferry §7): false = count the hits that leave on the emitter (the default, and always in release); true = index by the striking lane's pattern step `s`.
    var countsSteps = false
    init() {}
    init(_ set: EmitterRatchetSet, countsSteps: Bool = false) {
        for i in 0..<EmitterRatchetSet.count { self[i] = EmitterRatchetCfg(set[i]) }
        self.countsSteps = countsSteps
    }
    subscript(i: Int) -> EmitterRatchetCfg {
        get { switch i { case 0: return e0; case 1: return e1; case 2: return e2; default: return e3 } }
        set { switch i { case 0: e0 = newValue; case 1: e1 = newValue; case 2: e2 = newValue; default: e3 = newValue } }
    }
    /// At least one emitter is ON (the Router's whole ratchet path is skipped otherwise, bit for bit).
    var anyOn: Bool { e0.on || e1.on || e2.on || e3.on }
    /// RATCH LENGTH ferry (2026-11-15): at least one ON emitter has a LENGTH that can spill past its own step (2/3/4 or AUTO) — the ONLY case the per-output choke runs. False for every ½/1 (and pre-ferry nil⇒1) document, so the choke never fires and the engine is byte-identical.
    var spillAny: Bool { (e0.on && e0.length.spills) || (e1.on && e1.length.spills) || (e2.on && e2.length.spills) || (e3.on && e3.length.spills) }
}
/// DRUM RATCH ON THE LANES §1.7: the eight lane ratchets, slot = lane·2 + part (0 the drum, 1 the kit), as the gate snap. Fixed-size value storage (two sets of four named members). Only a DRUM lane's ratchets are
/// baked; a MELODIC lane's slots stay at the default, off (§1.3). `anyOn` false (every document saved before this ferry) ⇒ the Router skips the whole lane-ratchet path, bit for bit.
struct LaneRatchetSnap: Equatable {
    var drum = EmitterRatchetSnap(), kit = EmitterRatchetSnap()
    subscript(slot: Int) -> EmitterRatchetCfg {
        get { slot & 1 == 0 ? drum[(slot >> 1) & 3] : kit[(slot >> 1) & 3] }
        set { if slot & 1 == 0 { drum[(slot >> 1) & 3] = newValue } else { kit[(slot >> 1) & 3] = newValue } }
    }
    var anyOn: Bool { drum.anyOn || kit.anyOn }
    /// Lane `lane` has a ratchet on.
    @inline(__always) func laneOn(_ lane: Int) -> Bool { drum[lane & 3].on || kit[lane & 3].on }
}

// MARK: - EMITTER CC (CC tab, Nov 2026) — the four per-output CC emitters as the render thread reads them. No Euclid pattern of its own (it rides the lanes' hits), so no mask — just the fields.
struct EmitterCCCfg: Equatable {
    var on = false
    var ccNumber = 74
    var valueMode: EmitterCCValueMode = .hits
    var high = 127, low = 0, hold = 25, ramp = 50, passes = 1   // amendment 1 (2026-11-15): `muteValue` removed — a muted output parks at LOW
    var to: EmitterCCTo = .rest
    var curve: EmitterCCCurve = .exp
    var driverLane: Int? = nil   // CC SLOTS (2026-11-12): the slot's driver lane (1…4), nil = AUTO (§2)
    // CC PARTS (Docs/ferry-cc-parts.md) §1: the part followed (resolved: auto FROM is FIRST), the walk value, and whether the slot stores either (§4.3: only then the new order). Plain values, no heap.
    var second = false
    var walkValue: EmitterCCWalkValue? = nil
    var newOrder = false
    init() {}
    init(_ e: EmitterCC) { let n = e.normalized(); on = n.on; ccNumber = n.ccNumber; valueMode = n.valueMode; high = n.high; low = n.low; hold = n.hold; ramp = n.ramp; to = n.to; curve = n.curve; passes = n.passes; driverLane = n.driverLane
        second = n.partResolved == .second; walkValue = n.walkValue; newOrder = n.isNewOrder }
    /// §4.4: the ramp TARGET's TO the engine reads — HITS always REST (mirrors `EmitterCC.effectiveTo`).
    var effectiveTo: EmitterCCTo { valueMode == .hits ? .rest : to }
    /// The ramp that plays: the stored RAMP, limited to what HOLD leaves of the gap.
    var effectiveRamp: Int { max(0, min(ramp, 100 - hold)) }
    /// The hit value for a riff rank r (1…8): LOW + (r−1)/7 × (HIGH − LOW), rounded, clamped 0…127. LOW may exceed HIGH (inverts). This is the literal rank map over 1…8 (`span` `.full`).
    @inline(__always) func riffValue(rank r: Int) -> Int { riffValue(rank: r, span: .full) }
    /// The hit value for a riff rank within the riff's own `span`: the riff's lowest note is LOW and its highest is HIGH (CC tab, 2026-11-09: a riff 1 2 3 5 4 3 2 1 peaked at 57 % of HIGH under the literal map and could never reach it).
    @inline(__always) func riffValue(rank r: Int, span: EmitterCCRiffSpan) -> Int {
        let f = span.hi > span.lo ? Double(r - span.lo) / Double(span.hi - span.lo) : Double(r - 1) / 7.0   // one distinct note: nothing to span, so its literal height
        return max(0, min(127, Int((Double(low) + max(0, min(1, f)) * Double(high - low)).rounded())))
    }
    /// The ONE decision of what a hit sends — the Router and the trace both call it. HITS: LOW + count/routed × (HIGH − LOW), count = the routed lanes hitting on this step, routed = the lanes routed here that are not stopped or muted (one routed lane: every hit is HIGH).
    /// RIFF: the rank's value within the riff's `span`, nil on a rest (rank 0 / out of range: no new value, the current shape continues). PING-PONG: LOW on an even riff ordinal (the FIRST hit), HIGH on an odd one. CLIMB: the hit's place in a span of
    /// `passes × passHits` hits — LOW on the first, HIGH on the last, evenly between, then it starts again (`passHits` is the lane's hits per pass; a one-hit span is just LOW). The ordinal is the riff walk's own, `advOrd`, so PING-PONG and CLIMB restart
    /// with the lane's melody; any rank, rest included, sends in those two.
    @inline(__always) func value(rank: Int, ordinal: Int64, span: EmitterCCRiffSpan = .full, passHits: Int = 1, count: Int = 1, routed: Int = 1) -> Int? {
        switch valueMode {
        case .hits:
            let r = max(1, routed), c = max(0, min(count, r))
            return max(0, min(127, Int((Double(low) + Double(c) / Double(r) * Double(high - low)).rounded())))
        case .riff: return rank >= 1 && rank <= 8 ? riffValue(rank: rank, span: span) : nil
        case .pingPong: return max(0, min(127, ordinal & 1 == 0 ? low : high))
        case .climb:
            let total = Int64(max(1, passHits)) * Int64(max(1, passes))
            guard total > 1 else { return max(0, min(127, low)) }
            let idx = ((ordinal % total) + total) % total
            return max(0, min(127, Int((Double(low) + Double(idx) / Double(total - 1) * Double(high - low)).rounded())))
        }
    }
}
// MARK: CC PARTS (Docs/ferry-cc-parts.md) §3 — what a hit of a slot's PART sends. The Router, the trace and the picker all read these.

/// What a slot's value is read from, once its part and its lane's mode are known.
enum EuclideousCCValueKind: Equatable { case hits, riff, vel, gate, ping, climb }
/// §1.2 / §3.7: VEL or GATE while the walk value is set; a stored RIFF on the SECOND part of a DRUM lane (a STACK slot whose session went to DRUM) plays as HITS, its stored value untouched; else the stored mode
/// (a RIFF slot on a DRUM lane's first part keeps reading the stored riff, as it did before the ferry).
@inline(__always) func euclideousCCValueKind(mode: EmitterCCValueMode, walk: EmitterCCWalkValue?, second: Bool, drum: Bool) -> EuclideousCCValueKind {
    if let walk { return walk == .vel ? .vel : .gate }
    switch mode { case .hits: return .hits; case .riff: return drum && second ? .hits : .riff; case .pingPong: return .ping; case .climb: return .climb }
}
/// §3.1: the level (1…4) a walk gives, after FLIP, from the grid's level at the walk's column (0 = no such column: row 1, as the velocity walk reads it).
@inline(__always) func euclideousCCLevel(gridLevel g: Int, flip: Bool) -> Int { let r = max(1, min(4, g)); return flip ? 5 - r : r }
/// §3.2: value = LOW + (level − 1) ÷ 3 × (HIGH − LOW), rounded as RIFF rounds. Level 1 is LOW and level 4 is HIGH; LOW may be above HIGH.
@inline(__always) func euclideousCCLevelValue(level: Int, low: Int, high: Int) -> Int {
    max(0, min(127, Int((Double(low) + Double(max(1, min(4, level)) - 1) / 3.0 * Double(high - low)).rounded())))
}
/// What one hit of a part carries: the rank (RIFF: the riff's written rank at the hit, 0 a rest · STACK: the highest rank the stack strikes, 0 none), the walk level after FLIP (VEL, GATE; 0 = not read),
/// PING / CLIMB's count and the part's hits in the pass.
struct EmitterCCPartIn: Equatable { var rank = 0, level = 0, passHits = 1; var ordinal: Int64 = 0 }
extension EmitterCCCfg {
    /// The ONE decision of what a hit of a new-order slot sends (§3). HITS: HIGH. RIFF: the rank through the built formula over `span` (nil on a rest, or where the stack strikes nothing: no new value).
    /// VEL / GATE: the level's share of LOW…HIGH. PING and CLIMB: as built, on the part's own count.
    @inline(__always) func value(kind: EuclideousCCValueKind, _ h: EmitterCCPartIn, span: EmitterCCRiffSpan) -> Int? {
        switch kind {
        case .hits: return max(0, min(127, high))
        case .riff: return h.rank >= 1 && h.rank <= 8 ? riffValue(rank: h.rank, span: span) : nil
        case .vel, .gate: return h.level >= 1 ? euclideousCCLevelValue(level: h.level, low: low, high: high) : nil
        case .ping: return max(0, min(127, h.ordinal & 1 == 0 ? low : high))
        case .climb:
            let total = Int64(max(1, h.passHits)) * Int64(max(1, passes))
            guard total > 1 else { return max(0, min(127, low)) }
            let idx = ((h.ordinal % total) + total) % total
            return max(0, min(127, Int((Double(low) + Double(idx) / Double(total - 1) * Double(high - low)).rounded())))
        }
    }
    /// §3.6: TO as the engine reads it for a kind. HITS is always REST, as built; VEL and GATE read the stored TO as RIFF does.
    @inline(__always) func effectiveTo(kind: EuclideousCCValueKind) -> EmitterCCTo { kind == .hits ? .rest : to }
}
/// §2.5: HOLD and RAMP are shares of this time. The first part: the lane's next hit, as built. The second: its own next hit, or one pass of the lane if that is shorter.
@inline(__always) func euclideousCCPartGap(second: Bool, gap: Double, passBeats: Double) -> Double { second ? min(gap, max(1e-9, passBeats)) : gap }

/// The ramp's curve (amendment 1): LIN is the elapsed share of the ramp; EXP starts fast and settles — (1 − e^(−4f)) / (1 − e^(−4)). `f` is clamped to 0…1. The Router and the trace both call it.
@inline(__always) func emitterCCShape(_ f: Double, curve: EmitterCCCurve) -> Double {
    let x = max(0, min(1, f))
    return curve == .lin ? x : (1 - exp(-4 * x)) / (1 - exp(-4))
}
/// The ranks (1…8) a riff actually uses: its lowest and highest non-rest note. RIFF mode maps THIS range onto LOW…HIGH, so a riff always sweeps the whole window whatever notes it sits on. `.full` (1…8) is the literal rank map.
struct EmitterCCRiffSpan: Equatable {
    var lo: Int, hi: Int
    static let full = EmitterCCRiffSpan(lo: 1, hi: 8)
}
/// The span of the first `count` entries of a riff's rank array (0 = a rest, ignored); `.full` when there is no note at all. Allocation-free — the Router calls it per CC hit.
func emitterCCRiffSpan(ranks: [Int], count: Int) -> EmitterCCRiffSpan {
    var lo = Int.max, hi = Int.min
    var i = 0
    let n = min(count, ranks.count)
    while i < n { let r = ranks[i]; if r >= 1 && r <= 8 { if r < lo { lo = r }; if r > hi { hi = r } }; i += 1 }
    return hi >= lo ? EmitterCCRiffSpan(lo: lo, hi: hi) : .full
}
/// CC SLOTS (2026-11-12; 16 slots 2026-11-13): the render-thread copy — 16 fixed cfgs (4 outputs × 4 slots), no heap. `subscript(output:slot:)` is the primary access; the flat `subscript(i:)` (i = output×4 + slot) matches `EmitterCCSet`.
struct EmitterCCSnap: Equatable {
    var e0 = EmitterCCCfg(), e1 = EmitterCCCfg(), e2 = EmitterCCCfg(), e3 = EmitterCCCfg(), e4 = EmitterCCCfg(), e5 = EmitterCCCfg(), e6 = EmitterCCCfg(), e7 = EmitterCCCfg()
    var e8 = EmitterCCCfg(), e9 = EmitterCCCfg(), e10 = EmitterCCCfg(), e11 = EmitterCCCfg(), e12 = EmitterCCCfg(), e13 = EmitterCCCfg(), e14 = EmitterCCCfg(), e15 = EmitterCCCfg()
    init() {}
    init(_ set: EmitterCCSet) { for i in 0..<EmitterCCSet.count { self[i] = EmitterCCCfg(set[i]) } }
    subscript(i: Int) -> EmitterCCCfg {
        get { switch i { case 0: return e0; case 1: return e1; case 2: return e2; case 3: return e3; case 4: return e4; case 5: return e5; case 6: return e6; case 7: return e7; case 8: return e8; case 9: return e9; case 10: return e10; case 11: return e11; case 12: return e12; case 13: return e13; case 14: return e14; default: return e15 } }
        set { switch i { case 0: e0 = newValue; case 1: e1 = newValue; case 2: e2 = newValue; case 3: e3 = newValue; case 4: e4 = newValue; case 5: e5 = newValue; case 6: e6 = newValue; case 7: e7 = newValue; case 8: e8 = newValue; case 9: e9 = newValue; case 10: e10 = newValue; case 11: e11 = newValue; case 12: e12 = newValue; case 13: e13 = newValue; case 14: e14 = newValue; default: e15 = newValue } }
    }
    subscript(output o: Int, slot s: Int) -> EmitterCCCfg {
        get { self[o * EmitterCCSet.slotsPerEmitter + s] }
        set { self[o * EmitterCCSet.slotsPerEmitter + s] = newValue }
    }
    var anyOn: Bool { for i in 0..<EmitterCCSet.count where self[i].on { return true }; return false }
    /// CC PARTS §4.3: a slot that stores a part or a walk value is on (only then the Router stages a window's messages and asks the parts for their hits).
    var anyNewOrder: Bool { for i in 0..<EmitterCCSet.count where self[i].on && self[i].newOrder { return true }; return false }
}

/// KIT SOURCE (ferry 2026-11-23): the render-ready drum kit for the 4 Euclideous lanes. Built once per publish in
/// `SnapshotBuilder` from each lane's `kit*Resolved`; the Router reads it (pool build + per-rank velocity). `notes`/`vel`
/// are empty when NO lane has KIT on (then `anyOn` is false and the Router's KIT branches are all skipped, byte-identical);
/// otherwise they are 32 long (4 lanes × 8 ranks). A fixed `[Bool]`/`[UInt8]` is read element-wise on the render thread
/// (no allocation, like `EuclideousGridChance`). kitNames are UI-only and not carried here.
/// VELOCITY GRID ferry (2026-12-08) §2.3 MELODIC: each MELODIC lane's RIFF (part 0) and STACK (part 1) velocity walk, baked on the main thread —
/// fixed 8-entry arrays indexed lane·2 + part (render reads only). `active` is false on DRUM lanes and on a walk that is flat 127 (LEVEL = ACCENT = 127,
/// the decision-A default): × MIX ÷ 127 then returns MIX exactly, so the Router skips it — every pre-feature session is byte-identical.
struct EuclideousMelVelSnap: Equatable {
    var active: [Bool] = [Bool](repeating: false, count: 8)
    var dir:    [RiffDir] = [RiffDir](repeating: .forward, count: 8)
    var every:  [EuclideousDrumRiffEvery] = [EuclideousDrumRiffEvery](repeating: euclideousWalkEveryDefault, count: 8)
    var len:    [Int] = [Int](repeating: 8, count: 8)
    var shift:  [Int] = [Int](repeating: 0, count: 8)
    var stride: [Int] = [Int](repeating: 1, count: 8)
    var flip:   [Bool] = [Bool](repeating: false, count: 8)
    var level:  [Int] = [Int](repeating: 127, count: 8)
    var accent: [Int] = [Int](repeating: 127, count: 8)
    var anyActive: Bool = false
    /// `off`: MIN at OFF (GATE ABS | REL AND OFF §1.3) — the walk is read even at a flat 127.
    mutating func set(_ i: Int, _ w: EuclideousDrumWalk, off: Bool = false) {
        let on = off || !(w.level == 127 && w.accent == 127)
        active[i] = on; dir[i] = w.direction; every[i] = w.every; len[i] = w.length; shift[i] = w.shift; stride[i] = w.stride; flip[i] = w.flip
        level[i] = w.level; accent[i] = w.accent; if on { anyActive = true }
    }
}

/// GATE TAB ferry (2026-12-09) §2.3: every part's gate walk and SHORT/LONG, baked on the main thread — fixed 8-entry arrays indexed lane·2 + part
/// (part 0 = DRUM on a DRUM lane / RIFF on a MELODIC one, 1 = KIT / STACK). SHORT/LONG are stored as beats with BAR = −1 (the render thread resolves it
/// with the host's beatsPerBar) and NEXT = +∞. Render reads only, element-wise (no allocation).
struct EuclideousGateSnap: Equatable {
    var dir:    [RiffDir] = [RiffDir](repeating: .forward, count: 8)
    var every:  [EuclideousDrumRiffEvery] = [EuclideousDrumRiffEvery](repeating: euclideousWalkEveryDefault, count: 8)
    var len:    [Int] = [Int](repeating: 8, count: 8)
    var shift:  [Int] = [Int](repeating: 0, count: 8)
    var stride: [Int] = [Int](repeating: 1, count: 8)
    var flip:   [Bool] = [Bool](repeating: false, count: 8)
    var shortBeats: [Double] = [Double](repeating: EuclideousGateSnap.beats(euclideousGateShortDefault), count: 8)   // GATE FULL RANGE: the resolved defaults (1/64T, NEXT = +∞)
    var longBeats:  [Double] = [Double](repeating: EuclideousGateSnap.beats(euclideousGateLongDefault), count: 8)
    var hitLanes: UInt8 = 0   // lanes with a HIT gate walk (only those pay for the hit ordinal)
    // GATE ABS | REL AND OFF: 0 = AS SAVED (the stops above), 1 = ABS, 2 = REL; the pair of the mode in use (ms or %, SHORT 0 = OFF); velocity MIN at OFF. `modeParts` / `velOffParts`
    // are the same as bits (lane·2 + part): 0 ⇒ no part has one and the Router never leaves the built path.
    var modeRaw: [UInt8] = [UInt8](repeating: 0, count: 8)
    var modeShort: [Double] = [Double](repeating: 0, count: 8)
    var modeLong: [Double] = [Double](repeating: 0, count: 8)
    var modeParts: UInt8 = 0
    var velOffParts: UInt8 = 0
    mutating func setMode(_ i: Int, _ l: EuclidLine, _ p: EuclideousGatePart) {
        if let m = l.gateMode(p) { let w = l.gatePair(p, m); modeRaw[i] = m == .abs ? 1 : 2; modeShort[i] = Double(w.short); modeLong[i] = Double(w.long); modeParts |= UInt8(1) << UInt8(i & 7) }
        if l.velOff(p) { velOffParts |= UInt8(1) << UInt8(i & 7) }
    }
    static func beats(_ s: EuclideousGateStop) -> Double { s == .bar ? -1 : s.beats(beatsPerBar: 4) }
    mutating func set(_ i: Int, _ g: EuclideousGateWalk) {
        dir[i] = g.walk.direction; every[i] = g.walk.every; len[i] = g.walk.length; shift[i] = g.walk.shift; stride[i] = g.walk.stride; flip[i] = g.walk.flip
        shortBeats[i] = EuclideousGateSnap.beats(g.short); longBeats[i] = EuclideousGateSnap.beats(g.long)
        if g.walk.every == .hit { hitLanes |= UInt8(1) << UInt8((i >> 1) & 7) }
    }
}

/// CHEAP READS (2026-12-31): a value the render thread only reads, kept once behind a reference that never changes. A copy of a big struct counts a reference for every array in it, and the render thread made such copies
/// several times a window, whatever the music did: that was two thirds of what a playing window cost. Read a FIELD of `value` (in place, no copy); don't put the whole of it in a `let` on the render path.
final class SnapShared<T> {
    let value: T
    init(_ value: T) { self.value = value }
}

/// A class since 2026-12-31 (CHEAP READS), because it has about sixty arrays and was copied whole a dozen times a window, KIT lane or not. `SnapshotBuilder` makes one, fills it and puts it in the snapshot; from then on NOBODY
/// WRITES TO IT (the render thread reads it with no lock), and `none` is everybody's. `@exclusivity(unchecked)`: a read of a class's field is otherwise checked at run time, each time.
final class EuclideousKitSnap {
    /// The kit of a row that has none. Made once, on the main thread, by the first `SnapParams` there is; never written to.
    static let none = EuclideousKitSnap()
    @exclusivity(unchecked) var on: [Bool] = [false, false, false, false]
    @exclusivity(unchecked) var notes: [UInt8] = []   // lane*8 + rank; empty ⇒ no KIT lane
    @exclusivity(unchecked) var vel: [UInt8] = []
    // DRUM SWAP (ferry 2026-11-29, §1.7): the per-lane second drum — all off ⇒ the Router skips every swap branch, byte-identical.
    @exclusivity(unchecked) var swapOn: [Bool] = [false, false, false, false]
    @exclusivity(unchecked) var swapNote: [UInt8] = [0, 0, 0, 0]
    @exclusivity(unchecked) var swapOf: [Int] = [1, 1, 1, 1]        // the modulus the hit count is taken mod (1…32)
    @exclusivity(unchecked) var swapMask: [UInt32] = [0, 0, 0, 0]   // the final rotated / custom pattern (bit j = cell j lit)
    @exclusivity(unchecked) var swapLayer: [Bool] = [false, false, false, false]   // AMENDMENT 1: this lane's second drum is LAYER (sound both) rather than SWAP (replace)
    // DRUM COUNT (ferry 2026-12-02): the second drum's COUNT (what its pattern counts), FIRST/LAST (PASSES), and DELAY (lane steps). All defaults (HITS/FIRST/0) ⇒ today's second drum ⇒ byte-identical.
    @exclusivity(unchecked) var swapCountRaw: [UInt8] = [0, 0, 0, 0]               // 0 HITS · 1 MISSES · 2 PASSES
    // DRUM COUNT AMENDMENT 1 (§1.1): the combinable PASSES picks — FIRST · MID · LAST. Default (first only) ⇒ today's second drum.
    @exclusivity(unchecked) var swapPassFirst: [Bool] = [true, true, true, true]
    @exclusivity(unchecked) var swapPassMid: [Bool] = [false, false, false, false]
    @exclusivity(unchecked) var swapPassLast: [Bool] = [false, false, false, false]
    // DRUM COUNT AMENDMENT 2 (2026-12-06): the combinable MISSES region picks — INNER (gaps between first and last hit) · OUTER (lead-in + tail). Default (both on) ⇒ every rest ⇒ today's MISSES.
    @exclusivity(unchecked) var swapMissInner: [Bool] = [true, true, true, true]
    @exclusivity(unchecked) var swapMissOuter: [Bool] = [true, true, true, true]
    @exclusivity(unchecked) var swapDelaySteps: [Int] = [0, 0, 0, 0]              // 0…15 of the lane's steps
    @inline(__always) func swapCountOf(_ lane: Int) -> EuclideousSwapCount {
        switch (lane >= 0 && lane < 4) ? swapCountRaw[lane] : 0 { case 1: return .misses; case 2: return .passes; default: return .hits }
    }
    @inline(__always) func swapPasses(_ lane: Int) -> (first: Bool, mid: Bool, last: Bool) {
        (lane >= 0 && lane < 4) ? (swapPassFirst[lane], swapPassMid[lane], swapPassLast[lane]) : (true, false, false)
    }
    @inline(__always) func swapMisses(_ lane: Int) -> (inner: Bool, outer: Bool) {
        (lane >= 0 && lane < 4) ? (swapMissInner[lane], swapMissOuter[lane]) : (true, true)
    }
    @inline(__always) func swapDelay(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(0, min(15, swapDelaySteps[lane])) : 0 }
    @exclusivity(unchecked) var roles: [UInt8] = []   // DRUM LADDER: lane*8 + rank → EuclideousDrumRole.rawValue index; empty ⇒ no DRUM lane (GHOST default via the accessor)
    @inline(__always) func role(lane: Int, rank: Int) -> UInt8 { let i = lane * 8 + rank; return i >= 0 && i < roles.count ? roles[i] : 0 }
    // DRUM LANE STRIP (ferry 2026-12-01, §1.3): the Y-axis INTENSITY ladder shift (−3…+3) baked per lane in SnapshotBuilder — the ONE drum-grid value the render thread reads. A drum hit plays rank clamp(4 + this). 0 (the default, and any non-INTENSITY Y axis) ⇒ rank 4 ⇒ byte-identical. (VARIATION is deferred to the DRUM GRID engine slice.)
    @exclusivity(unchecked) var intensityShift: [Int] = [0, 0, 0, 0]
    @inline(__always) func intensityShift(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? intensityShift[lane] : 0 }
    // MIX DRUMS (ferry 2026-12-03, §1.1): the per-part NUDGE in ms (−20…+20) — the DRUM (riff) and SECOND DRUM (stack)
    // timing offset. Baked per lane in SnapshotBuilder's DRUM case. Both 0 (the default) ⇒ no shift ⇒ byte-identical.
    @exclusivity(unchecked) var riffNudgeMs:  [Int] = [0, 0, 0, 0]
    @exclusivity(unchecked) var stackNudgeMs: [Int] = [0, 0, 0, 0]
    @inline(__always) func riffNudge(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(-20, min(20, riffNudgeMs[lane])) : 0 }
    @inline(__always) func stackNudge(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(-20, min(20, stackNudgeMs[lane])) : 0 }
    // DRUM GRID (ferry 2026-12-01, §3): the per-lane RESOLVED pad effects for the OTHER params (INTENSITY is `intensityShift` above), baked axis-aware in SnapshotBuilder. All-neutral ⇒ the Router adds nothing ⇒ byte-identical.
    @exclusivity(unchecked) var padRateMult:       [Double] = [1, 1, 1, 1]       // §3.3 the lane's step-rate multiplier (×¼ … ×4; 1 = ×1)
    @inline(__always) func padRate(_ lane: Int) -> Double { lane >= 0 && lane < 4 ? padRateMult[lane] : 1 }
    @exclusivity(unchecked) var padRepeatDivBeats: [Double] = [0, 0, 0, 0]       // §3.4 0 = OFF; else the REPEAT host-grid division in beats (1/8 = 0.5, 1/16 = 0.25, 1/32 = 0.125)
    @inline(__always) func padRepeat(_ lane: Int) -> Double { lane >= 0 && lane < 4 ? padRepeatDivBeats[lane] : 0 }
    @exclusivity(unchecked) var padVariationLevel: [Int]    = [0, 0, 0, 0]       // §3.2 0 … 6 (0 = off)
    @exclusivity(unchecked) var padFeelBeats:      [Double] = [0, 0, 0, 0]       // §3.5 signed onset offset in beats (step × 1/96 note)
    // DRUM GRID AMD 2 (ferry 2026-12-02, §7): the per-lane main/second drum CHANCE (0…100). 100 (the default) ⇒ the Router rolls nothing (euclideousGridChanceAllows short-circuits with no RNG) ⇒ byte-identical. (TONE was removed this ferry — the padTone* fields are gone.)
    @exclusivity(unchecked) var drumChance:        [Int]    = [100, 100, 100, 100]   // §7.1 the main drum's probability
    @exclusivity(unchecked) var secondChance:      [Int]    = [100, 100, 100, 100]   // §7.1 the SWAP/LAYER second drum's probability
    @exclusivity(unchecked) var dyn:               [Int]    = [100, 100, 100, 100]   // §3.2 the lane's resolved DYN — the VARIATION ghost velocity reads it
    @inline(__always) func padVariation(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? padVariationLevel[lane] : 0 }
    @inline(__always) func padFeel(_ lane: Int) -> Double { lane >= 0 && lane < 4 ? padFeelBeats[lane] : 0 }
    @inline(__always) func drumChanceOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(0, min(100, drumChance[lane])) : 100 }
    @inline(__always) func secondChanceOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(0, min(100, secondChance[lane])) : 100 }
    @inline(__always) func dynOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? dyn[lane] : 100 }
    // FILL · DRUMS (ferry 2026-12-04, §1.1): the per-lane fill-only THIRD drum note, baked in SnapshotBuilder's DRUM case. The fill reads it at emit when the third drum is picked, and on LAND's downbeat. Default 49 ⇒ unused unless 3RD is lit / LAND is on.
    @exclusivity(unchecked) var fillThirdNote: [UInt8] = [49, 49, 49, 49]
    @inline(__always) func fillThird(_ lane: Int) -> UInt8 { lane >= 0 && lane < 4 ? fillThirdNote[lane] : 49 }
    // FILL POOL (ferry 2026-12-12, §1.1/§1.8): each DRUM lane's four fill-pool notes (lane·4 + slot), which of them play through the KIT side
    // (bit s of the lane's byte; clear ⇒ the DRUM side), and its LAND note + side. Baked in SnapshotBuilder's DRUM case; fixed-size, read at emit.
    // (Which slots are LIT rides the lane itself — `EuclideousFillPlan.poolLit`.) `fillThirdNote` above is no longer read.
    @exclusivity(unchecked) var fillPoolNotes: [UInt8] = [50, 48, 45, 41, 50, 48, 45, 41, 50, 48, 45, 41, 50, 48, 45, 41]
    @exclusivity(unchecked) var fillPoolKitBits: [UInt8] = [0x0F, 0x0F, 0x0F, 0x0F]
    @exclusivity(unchecked) var fillLandNotes: [UInt8] = [49, 49, 49, 49]
    @exclusivity(unchecked) var fillLandKit: [Bool] = [true, true, true, true]
    @inline(__always) func fillPoolNote(_ lane: Int, slot: Int) -> UInt8 { let i = lane * 4 + slot; return lane >= 0 && lane < 4 && slot >= 0 && slot < 4 && i < fillPoolNotes.count ? fillPoolNotes[i] : 50 }
    @inline(__always) func fillPoolSlotIsKit(_ lane: Int, slot: Int) -> Bool { lane >= 0 && lane < 4 && slot >= 0 && slot < 4 ? fillPoolKitBits[lane] & (UInt8(1) << UInt8(slot)) != 0 : true }
    @inline(__always) func fillLandNote(_ lane: Int) -> UInt8 { lane >= 0 && lane < 4 ? fillLandNotes[lane] : 49 }
    @inline(__always) func fillLandIsKit(_ lane: Int) -> Bool { lane >= 0 && lane < 4 ? fillLandKit[lane] : true }
    // DRUM POOL (ferry 2026-12-05 §1.1): each DRUM lane's 8-drum pool + which are lit; the second drum's note is ORDER's pick
    // over the lit ranks (replaces swapNote). Baked in SnapshotBuilder's DRUM case. Read at emit via `euclideousDrumStackNote`.
    @exclusivity(unchecked) var drumPool:    [[UInt8]] = [[], [], [], []]
    @exclusivity(unchecked) var drumPoolLit: [[Bool]]  = [[], [], [], []]
    @inline(__always) func drumPoolOf(_ lane: Int) -> [UInt8] { lane >= 0 && lane < 4 ? drumPool[lane] : [] }
    @inline(__always) func drumPoolLitOf(_ lane: Int) -> [Bool] { lane >= 0 && lane < 4 ? drumPoolLit[lane] : [] }
    // DRUM HOLD AND KIT TRIM (2026-12-10) §1.7/§2.1: each DRUM lane's EFFECTIVE eight kit trims (lane*8 + slot, −40…+40), baked with the
    // effective kit in SnapshotBuilder's DRUM case. Empty ⇒ every trim 0 (byte-identical).
    @exclusivity(unchecked) var kitTrim: [Int8] = []
    @inline(__always) func kitTrimOf(_ lane: Int, slot: Int) -> Int {
        let i = lane * 8 + slot
        return (lane >= 0 && lane < 4 && slot >= 0 && slot < 8 && i < kitTrim.count) ? Int(kitTrim[i]) : 0
    }
    // DRUM RIFF (ferry 2026-12-05): per DRUM lane the riff is a host-clock dynamics track. Baked in SnapshotBuilder's DRUM case.
    // `drumRiffIn` default true ⇒ the lane reads the riff; OUT (false) ⇒ the INTENSITY/VARIATION path exactly as before.
    @exclusivity(unchecked) var drumRiffIn:    [Bool] = [true, true, true, true]
    @exclusivity(unchecked) var drumRiffEvery: [EuclideousDrumRiffEvery] = [EuclideousDrumRiffEvery](repeating: euclideousWalkEveryDefault, count: 4)   // §2.1 the EVERY division; the BAR unit needs the render thread's beatsPerBar, so the unit is derived there, not baked
    @exclusivity(unchecked) var drumRungLo:    [Int]  = [1, 1, 1, 1]         // §1.2 the DRUM range (rung for riff rank 1 / rank 8)
    @exclusivity(unchecked) var drumRungHi:    [Int]  = [8, 8, 8, 8]
    @exclusivity(unchecked) var swapRungLo:    [Int]  = [1, 1, 1, 1]         // §1.2 the SECOND drum's range
    @exclusivity(unchecked) var swapRungHi:    [Int]  = [8, 8, 8, 8]
    // AMD 1 §1.1/§2: the riff's own SHIFT (`riffRotate`) + FLIP NOTES (`riffInvert`) read on a DRUM lane — baked here (not a new lane field).
    @exclusivity(unchecked) var drumRiffShift: [Int]  = [0, 0, 0, 0]
    @exclusivity(unchecked) var drumRiffFlip:  [Bool] = [false, false, false, false]
    // DRUM VELOCITY TAB (ferry 2026-12-08) §1.6: LEVEL/ACCENT per drum, the DRUM walk's STRIDE, and the KIT walk — fixed 4-entry arrays (main thread builds, render reads).
    @exclusivity(unchecked) var drumRiffStride: [Int] = [1, 1, 1, 1]
    @exclusivity(unchecked) var drumVelLevel:  [Int]  = [70, 70, 70, 70]
    @exclusivity(unchecked) var drumVelAccent: [Int]  = [100, 100, 100, 100]
    @exclusivity(unchecked) var kitVelLevel:   [Int]  = [60, 60, 60, 60]
    @exclusivity(unchecked) var kitVelAccent:  [Int]  = [90, 90, 90, 90]
    @exclusivity(unchecked) var kitDir:        [RiffDir] = [.forward, .forward, .forward, .forward]
    @exclusivity(unchecked) var kitEvery:      [EuclideousDrumRiffEvery] = [EuclideousDrumRiffEvery](repeating: euclideousWalkEveryDefault, count: 4)
    @exclusivity(unchecked) var kitLen:        [Int]  = [8, 8, 8, 8]
    @exclusivity(unchecked) var kitShift:      [Int]  = [0, 0, 0, 0]
    @exclusivity(unchecked) var kitStride:     [Int]  = [1, 1, 1, 1]
    @exclusivity(unchecked) var kitFlip:       [Bool] = [false, false, false, false]
    // VELOCITY GRID ferry (2026-12-08) §1.2: the DRUM walk's OWN direction and LEN (SHIFT/FLIP/STRIDE ride drumRiffShift/Flip/Stride, now baked from the walk's own fields).
    @exclusivity(unchecked) var drumDir:       [RiffDir] = [.forward, .forward, .forward, .forward]
    @exclusivity(unchecked) var drumLen:       [Int]  = [8, 8, 8, 8]
    @inline(__always) func drumDirOf(_ lane: Int) -> RiffDir { lane >= 0 && lane < 4 ? drumDir[lane] : .forward }
    @inline(__always) func drumLenOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, min(8, drumLen[lane])) : 8 }
    @inline(__always) func drumRiffStrideOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, drumRiffStride[lane]) : 1 }
    @inline(__always) func drumVelLevelOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? drumVelLevel[lane] : 70 }
    @inline(__always) func drumVelAccentOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? drumVelAccent[lane] : 100 }
    @inline(__always) func kitVelLevelOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? kitVelLevel[lane] : 60 }
    @inline(__always) func kitVelAccentOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? kitVelAccent[lane] : 90 }
    @inline(__always) func kitDirOf(_ lane: Int) -> RiffDir { lane >= 0 && lane < 4 ? kitDir[lane] : .forward }
    @inline(__always) func kitEveryOf(_ lane: Int) -> EuclideousDrumRiffEvery { lane >= 0 && lane < 4 ? kitEvery[lane] : euclideousWalkEveryDefault }
    @inline(__always) func kitLenOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, min(8, kitLen[lane])) : 8 }
    @inline(__always) func kitShiftOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? kitShift[lane] : 0 }
    @inline(__always) func kitStrideOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, kitStride[lane]) : 1 }
    @inline(__always) func kitFlipOf(_ lane: Int) -> Bool { lane >= 0 && lane < 4 ? kitFlip[lane] : false }
    @inline(__always) func drumRiffShiftOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? drumRiffShift[lane] : 0 }
    @inline(__always) func drumRiffFlipOf(_ lane: Int) -> Bool { lane >= 0 && lane < 4 ? drumRiffFlip[lane] : false }
    @inline(__always) func drumRiffInOf(_ lane: Int) -> Bool { lane >= 0 && lane < 4 ? drumRiffIn[lane] : true }
    @inline(__always) func drumRiffEveryOf(_ lane: Int) -> EuclideousDrumRiffEvery { lane >= 0 && lane < 4 ? drumRiffEvery[lane] : euclideousWalkEveryDefault }
    @inline(__always) func drumRungLoOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, min(8, drumRungLo[lane])) : 1 }
    @inline(__always) func drumRungHiOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, min(8, drumRungHi[lane])) : 8 }
    @inline(__always) func swapRungLoOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, min(8, swapRungLo[lane])) : 1 }
    @inline(__always) func swapRungHiOf(_ lane: Int) -> Int { lane >= 0 && lane < 4 ? max(1, min(8, swapRungHi[lane])) : 8 }
    var anyOn: Bool { on.contains(true) }
    func kitOn(_ lane: Int) -> Bool { lane >= 0 && lane < 4 && on[lane] }
    @inline(__always) func note(lane: Int, rank: Int) -> UInt8 { let i = lane * 8 + rank; return i >= 0 && i < notes.count ? notes[i] : 0 }
    @inline(__always) func vel(lane: Int, rank: Int) -> UInt8 { let i = lane * 8 + rank; return i >= 0 && i < vel.count ? vel[i] : 100 }
    @inline(__always) func swapActiveLane(_ lane: Int) -> Bool { lane >= 0 && lane < 4 && swapOn[lane] }
}

struct SnapParams {
    var type: ProcessorType = .arp
    var octaves: UInt8 = 1
    var gate: Double = 0.6
    var phase: ArpPhase = .legato   // arp FLOW default (Paul 2026-09-14): LEGATO (was RETRIG) — matches MachineParams so a nil-phase arp reads + plays legato
    var count: UInt8 = 3             // ratchet
    var ramp: Double = 0.5
    var spread: Double = 0.1         // strum stagger, beats
    // EUCLID MASK, standalone processor (Paul 2026-09-27): the resolved shape for the downstream-fold processor type
    // (§ isModifierFoldable) — gates ANY driver, not just ARP (the arp's own embedded version is removed, Paul
    // 2026-09-28). No WALK field: WAIT was dropped (a downstream fold can't reach the driver's own phase-index).
    var maskN: Int = 8
    var maskK: Int = 8
    var euclidPulsesFromPool: Bool = false   // POOL mode: K = the held-note count
    var euclidRateBeats: Double = 0.25       // GRID: the step grain (resolved from euclidRate; 1/16 = 0.25 beat)
    var euclidSpanN: Int = 0                  // SPAN re-anchor: 0 = FREE (free-run) · >0 = re-sync the pattern every N columns
    var euclidLines: [EuclidLine] = []       // EUCLID LINES (§10): up to 8 lines; EMPTY ⇒ the single euclid above (byte-identical)
    var euclideousRiff: EuclideousRiff = EuclideousRiff()   // EUCLIDEOUS's own shared riff pattern (Paul 2026-10-06), pre-resolved
    // LANE SOLO (2026-10-21): bit i = Euclideous lane i is soloed (latched | held). 0 (the default, and every non-Euclideous cell) = no solo ⇒ the Router's output is unchanged.
    var soloMask: UInt8 = 0
    // PER-PART SOLO (MIX v2, 2026-11-05): bit 2n = lane n's riff part, 2n + 1 = its notes part (latched | held). 0 = no part solo ⇒ the Router's output is unchanged.
    var partSoloMask: UInt8 = 0
    // LANE LOCK (2026-10-21): per Euclideous lane — on, snap-back grid, the locked state L — and the document revisions this snapshot was built from. Empty / 0 (the default, and every non-Euclideous cell) ⇒ the Router's
    // output is unchanged, bit for bit.
    var euclideousLocks: [EuclideousLockSnap] = []
    var lockRevs: UInt32 = 0
    // ONE GLOBAL RIFF/NOTE SOURCE (Paul 2026-10-12, second same-day ferry) — SUPERSEDES the old per-lane
    // (Paul 2026-10-08) `laneSrcChanMasks: [UInt16]` entirely: one resolved channel mask for the WHOLE page
    // when the global source is MIDI (0xFFFF default — "any live input"; irrelevant for KEY/CHORDS, which
    // read elsewhere — see Router.swift's `.euclid` case). `globalSrcChanMaskSet` mirrors the old array's
    // own empty-vs-populated distinction (Router.swift's legacy-pool fallback check) — false for every
    // non-Euclideous `.euclid` cell.
    var globalSrcChanMask: UInt16 = 0xFFFF
    var globalSrcChanMaskSet: Bool = false
    var euclideousNoteSourceResolved: EuclideousLaneSource = .key
    // SOURCES STACK ferry (2026-10-26): the resolved stacking plan + the dev-only clash policy, threaded from
    // `doc.sourcePlanResolved` / `doc.clashPolicyResolved`. Only the Euclideous row's cell reads them (Router's
    // `.euclid` stacked-pool build). Defaults keep every non-Euclideous cell and a pre-thread build inert.
    var euclideousSourcePlan: SourcePlan = SourcePlan()
    var euclideousClashPolicy: ClashPolicy = .allow
    // CHORD CANON ferry (2026-10-31): the page's DELAY unit and the dev-only ENTRY setting (`doc.canonUnitResolved` / `doc.canonEntryResolved`). Only the Euclideous row's lanes read them, and only a lane whose
    // `chordDelay` / `chordSlip` is above 0 (Router: `canonLane`); the defaults keep every other cell and every undelayed lane on the shared pool.
    var canonUnit: CanonUnit = .passes
    var canonEntry: CanonEntry = .wrap
    // RIBBON SETTINGS ferry (2026-11-16): the riff-panel ribbon settings (§1), carried for the PARTS gate / TUTTI / LOOP the
    // later slices read. The defaults (SCRUB, both parts, all lanes, no marks) make every reader a no-op ⇒ golden byte-identical.
    var ribbon: RibbonSettings = .defaults
    // SAME-NOTE GAP GUARD (2026-10-31): when the NEXT riff hit on a lane is the same written rank (⇒ the same pitch),
    // shorten this note's tail so a host that delivers MIDI at buffer granularity (AUM at a large buffer) cannot merge
    // the note-off with the identical next note-on — which downstream reads as a clipped or stuck note. Shorten only,
    // never a stuck note. Default ON; the settings sheet toggles it. Only the Euclideous row's MONO riff reads it.
    var euclideousSameNoteGuard: Bool = true
    // HOLD/LATCH (Paul 2026-10-20): nil = off (plain live MIDI, today's behaviour). Only consulted by
    // Router.swift's `.euclid` `case .midi:` branch — inert for CHORDS/KEY and every non-Euclideous `.euclid` cell.
    var euclideousHoldLatchMode: EuclideousHoldLatchMode? = nil
    // HEADER v2 (§1.1): the two global PLAY-part masters, resolved (default ON). The Router ANDs each into the
    // lane's own PLAY gate via `laneSounds` (Derivations). Both true ⇒ byte-identical to pre-ferry (golden).
    var riffMaster: Bool = true
    var stackMaster: Bool = true
    // DRUM MASTERS (Paul 2026-12-03): the drum pair (PLAY DRUM / PLAY SWAP), resolved. The Router ANDs these into a DRUM lane's
    // PLAY gate (instead of riff/stack) via `laneSounds`. Both true ⇒ byte-identical (a drum lane plays as it did when it rode riff/stack).
    var drumMaster: Bool = true
    var swapMaster: Bool = true
    // EUCLIDEOUS CHORDS (Paul 2026-10-08): the page's own self-contained chord progression reuses the SHARED
    // chords* fields directly (chordsMode/chordsDegrees/chordsSteps/chordsRateBeats/chordsRotate/chordsVoicing/
    // chordsSpread, already present on SnapParams for the regular CHORDS processor) rather than a parallel
    // field set — chordSeqNotes (Derivations.swift) is EXPLICITLY designed to take any SnapParams, by its own
    // doc comment: "SHARED by the CHORDS PROCESSOR stage AND the chord DOOR pool-fill... the 'future processor
    // work reflects on the door' contract in one function." Safe: Router.swift's `.euclid` switch arm never
    // reads chordsMode/chordsDegrees/etc itself — those fields are inert on an EUCLID-typed SnapParams except
    // where THIS feature explicitly reads them for its own CHORDS-mode lanes. keyRoot/keyTones are the two
    // things chordSeqNotes needs that AREN'T part of the shared chords* fields (it takes them as explicit
    // params, resolved by whichever caller owns a key) — Euclideous's own page-level KEY, not a receiver door.
    var euclideousChordKeyRoot: Int = 0
    var euclideousChordKeyTones: [Int] = [0, 2, 4, 5, 7, 9, 11]   // natural minor's own intervals would be more apt as a default, but this is overwritten every render for Euclideous's row regardless — harmless placeholder
    var euclideousResetSpanBars: Int = 0   // 0 = OFF; resolved straight from doc.euclideousResetSpanBarsResolved, gated to Snap.euclideousRow
    // SEQUENCER PANEL (2026-10-14 ferry): four independently-stored riffs (replacing the single shared
    // `euclideousRiff` above for Euclideous's own row — see Router.swift's `playingRiffIdx` in the unified
    // "lit notes plus the riff" pipeline) + two 1-bar-default step clocks (LANES: which lanes sound each
    // step; RIFFS: which of the four riffs plays each step), both gated to `Snap.euclideousRow` exactly
    // like `euclideousResetSpanBars` above — inert (all-default) for every other `.euclid` cell in the grid.
    var euclideousRiffs: [EuclideousRiff] = [EuclideousRiff(), EuclideousRiff(), EuclideousRiff(), EuclideousRiff()]
    var activeRiff: Int = 0   // which riff plays when RIFFS seq is off (and which tab the editor shows)
    // FX TAB (2026-10-18): the page-level FX rows, resolved/clamped by `PluginState.euclideousFXResolved`, gated to `Snap.euclideousRow` — fixed-size flat arrays, only ever READ on the render thread.
    var euclideousFX: EuclideousFX = EuclideousFX()
    // RESTART UNITS (2026-11-04): the four lanes' simulated restart schedules (built on the MAIN thread by `SnapshotBuilder`; the render thread only READS the immutable tables — it never simulates and never allocates), gated to `Snap.euclideousRow`.
    // nil (every other row, and a snapshot built without one) ⇒ the Router reads the closed-form restart functions, exactly as before.
    var restartSchedule: EuclideousRestartScheduleSet? = nil
    // DRUM RIFF (ferry 2026-12-05) §2.3: the document's ALL-reset chain (host-bar counts), so a DRUM lane's host-clock riff
    // re-anchors at the latest ALL reset (via the alloc-free `euclideousAllRestartAtOrBeforeNoAlloc`). Empty ⇒ anchor at
    // song position 0. An immutable array only READ on the render thread (no alloc on read). RESETS V3 already builds it.
    var euclideousAllChain: [UInt8] = []
    /// VELOCITY GRID ferry (2026-12-08) §2.1: the session velocity grid (eight levels 1…8) every velocity walk reads — eight bytes, no heap.
    var euclideousVelocityGrid: SIMD8<UInt8> = euclideousVelocityGridSnap(euclideousVelocityGridDefault)
    /// The schedule each chord grid counts LOOP / RIFF events in (`chordsScheduleAsk`: without ALL unless the grid honours restarts); nil when it counts none.
    var chordSchedule1: EuclideousRestartScheduleSet? = nil, chordSchedule2: EuclideousRestartScheduleSet? = nil
    /// …and without the stored start point (SCENES), for the moment it dies. nil ⇒ there is none and the two above are it.
    var chordSchedule1NoStart: EuclideousRestartScheduleSet? = nil, chordSchedule2NoStart: EuclideousRestartScheduleSet? = nil
    /// SCENES §2.6 / §2.7: the lanes' schedule without the stored start point — what every lane falls back to the moment the start point dies (stop, loop, seek). nil ⇒ there is no start point and `restartSchedule` is it.
    var restartScheduleNoStart: EuclideousRestartScheduleSet? = nil
    // POLY RIFF (2026-10-29): the page-level POLY riff and its mode flag, gated to `Snap.euclideousRow` — fixed-size flat arrays, only ever READ on the render thread. `on` false (the default) ⇒ the Router takes its MONO path, bit for bit.
    var polyRiff: PolyRiffSnap = PolyRiffSnap()
    // EMITTER RATCHET (2026-10-28): the page-level output ratchets, gated to `Snap.euclideousRow`; all OFF (the default) ⇒ the Router's output is unchanged, bit for bit.
    var emitterRatchets: EmitterRatchetSnap = EmitterRatchetSnap()
    // EMITTER CC (CC tab, Nov 2026): the page-level per-output CC emitters, gated to `Snap.euclideousRow`; all OFF (the default) ⇒ the Router's CC path is skipped, bit for bit.
    var emitterCCs: EmitterCCSnap = EmitterCCSnap()
    // MUTE TAB (output mute, 2026-11-02): the page-level per-output mute, gated to `Snap.euclideousRow`; no muted cell anywhere (the default) ⇒ the Router's output-mute gate is skipped, bit for bit. A plain value struct
    // (four UInt16 + four UInt8), so it is allocation-free on the render path.
    var outputMutes: EuclideousOutputMutes = EuclideousOutputMutes()
    // GRID CHANCE (ferry 2026-11-22): the page-level per-grid chance, gated to `Snap.euclideousRow`. Plain value struct (four small `[Int]`); all 100 (the default) ⇒ every hit path returns exactly today's result, bit for bit.
    var gridChance: EuclideousGridChance = EuclideousGridChance()
    // KIT SOURCE (ferry 2026-11-23): the render-ready per-lane drum kit, gated to `Snap.euclideousRow`. `anyOn` false (no KIT lane — the default) ⇒ the Router skips every KIT branch, bit for bit. kitNames are UI-only and NOT here.
    var kitSnap: EuclideousKitSnap = .none
    var gateSnap: EuclideousGateSnap = EuclideousGateSnap()   // GATE TAB §2.3: every part's gate walk
    var laneRatchets: LaneRatchetSnap = LaneRatchetSnap()   // DRUM RATCH ON THE LANES §1.7: every DRUM lane's two ratchets; all off (the default) ⇒ the Router's output is unchanged, bit for bit
    var euclideousGateGrid: SIMD8<UInt8> = euclideousVelocityGridSnap(euclideousGateGridDefault)   // GATE TAB §1.1: the session gate grid
    var euclideousMinNoteMs: Int = euclideousMinNoteMsDefault   // GATE TAB §1.5/§2.5: MIN NOTE
    var melVelSnap: EuclideousMelVelSnap = EuclideousMelVelSnap()   // VELOCITY GRID §2.3: the MELODIC lanes' RIFF/STACK velocity walks
    var euclideousLanesSeqOn: Bool = false
    var euclideousLanesSeqRate: EuclideousSeqRate = .oneBar
    var euclideousLanesSeqLen: Int = 8
    var euclideousLanesSeqCells: [Bool] = [Bool](repeating: true, count: 32)   // step*4 + lane, row-major
    var euclideousRiffsSeqOn: Bool = false
    var euclideousRiffsSeqRate: EuclideousSeqRate = .oneBar
    var euclideousRiffsSeqLen: Int = 8
    var euclideousRiffsSeqCells: [Int] = [Int](repeating: 0, count: 8)   // which riff (0...3) plays each step
    // THE RIFF + THE LOOPER (FERRY "looper tabs replace the riff tabs", ratified 2026-10-16) — SAME
    // `MachineParams`-routed path as `euclideousRiffs`/`activeRiff` above (not the page-level-only
    // RIFFS-seq fields right above those): BuildPage's publish line builds these fresh from live @State
    // every time, and the engine reads them per render, gated to `Snap.euclideousRow`. The looper fields
    // are NEVER persisted (§8.5) — `euclideousLooperActive == false` is simply "no loop," the common case.
    var euclideousLiveGrid: EuclideousRiff = EuclideousRiff()
    var euclideousLooperActive: Bool = false
    var euclideousLooperStartBeat: Double = 0            // B
    var euclideousLooperPasses: Int = 4                  // N, already resolved to a plain Int here
    var euclideousLooperStartRanks: [Int] = [Int](repeating: 0, count: 8)
    var euclideousLooperEvents: [EuclideousLoopEvent] = []   // capped 128/column at the write site (§3.4)
    var destSlices: [Int] = [0, 1, 2, 3, 0, 1, 2, 3]      // DEST MATRIX (Paul 2026-08-22 §5): per-step emitter (−1=NONE·0=A…3=D), the hocket
    var destRateBeats: Double = 0.5                       // DEST's OWN CLOCK (Paul 2026-09-26): free-running step spacing in beats (from destRate) — decoupled from the driver
    var dealE1 = 0; var dealE2 = 1                       // DEAL (Paul 2026-09-16): the two emitters (0=A…3=D) — the engine finds the .deal proc by type
    var dealN1 = 1; var dealN2 = 1                       // notes to each (≥1)
    var dealMode: DealMode = .overTime                  // when the deal advances
    // CLOCK (Paul 2026-09-26; FIXED/WAVE removed same day — see Models.swift's field comment): resolved DRAWN lane.
    var clockSpanN: Int = 8
    // DRAWN (Stage 2): already fully resolved — clockDrawnRatios carries no −1 sentinels (SnapshotBuilder ran
    // clockDrawnResolveRatios once); the render side just reads these arrays, no further mapping/allocation.
    var clockDrawnRatios: [Double] = [1, 1, 1, 1, 1, 1, 1, 1]
    var clockDrawnGlide: [Bool] = [false, false, false, false, false, false, false, false]
    var clockDrawnSteps: Int = 8
    // KILL STEP (Paul 2026-09-26, MUTE/PAUSE added 2026-09-27): resolved per-step mode row + this stage's own clock.
    // killStepMode is fully resolved (length == killStepCount). killStepColumnMap/ColumnsPerLap/FirstSlot are the
    // PRECOMPUTED transform table (built once in SnapshotBuilder, off the render thread) that killStepPhase/…Inverse
    // read instead of deriving the ON/DROP cycle live — see Derivations.swift's doc comment for why (PAUSE breaks
    // the old closed-form "every real column maps to one local step" assumption). No SnapParams field is ever
    // persisted (rebuilt fresh every publish from MachineParams), so none of this needs decode/migration care.
    var killStepCount: Int = 8
    var killStepColumnMap: [Int] = [0, 1, 2, 3, 4, 5, 6, 7]   // real-column-within-a-lap → local step index
    var killStepColumnsPerLap: Int = 8                        // table length (replaces the old bare "k")
    var killStepRateBeats: Double = 0.5
    var killStepSpanN: Int = 8
    var muteSlices: [Int] = [0, 0, 0, 0, 0, 0, 0, 0]      // MUTE MATRIX (Paul 2026-08-25 §5): per-onset-slice MUTED-emitter mask (bit i = emitter i muted); 0 ⇒ nothing muted
    var riffRanks: [Int] = [1, 2, 3, 0, 2, 3, 4, 0, 1, 2, 3, 0, 5, 4, 3, 0]   // 0 = REST · 1–8 = pool rank (the default figure)
    var riffDir: RiffDir = .forward                      // DIRECTION: the stencil playback order (Paul 2026-09-16)
    var riffDirSeed: UInt64 = 0                          // RANDOM/DRUNK shared seed (mirrors arpSeed); 0 = unset (still deterministic)
    var riffDirBias: Double = 0                          // DRUNK only: −1…1, 0 = neutral
    // CHORDS (ratified 2026-09-01) — resolved. v1 (C2) = PATTERN, stage-declared key.
    var chordsMode: ChordsMode = .pattern
    var chordsDegrees: [Int] = [0, 0, 5, 5, 3, 3, 4, 4]   // 8-step matrix: −1 CARRY · 0…6 degree · 7 REST (default I–vi–IV–V)
    var chordsVoicing: ChordVoicing = .triad
    var chordsSpread: ChordSpread = .close
    var chordsRotate: Int = 0
    var chordsWalkSeed: Int = 0
    var chordsRateBeats: Double = 4                       // the progression clock in beats (default 1/1 = 4 = one chord per bar)
    var chordsSteps: Int = 8                              // the PATTERN matrix length (1…16); the progression loops every N
    // CHORDS GRID ferry (Paul 2026-10-24) §1.4: per-column colour, 0...`chordsSteps`-1 — 0 none · 1...6 = `ChordColour`.
    // [] (the default) ⇒ no colour anywhere, so every caller that never resolves this (the regular CHORDS processor,
    // the chord door) pays zero extra cost and is byte-identical to before this ferry.
    var chordsColours: [Int] = []
    // CHORDS PAGE ferry (2026-11-04): grid 1's ADVANCE / RESTART, resolved. Defaults = the pre-ferry progression
    // (TIME advance, restart off), so a row that never sets them is byte-identical. `chordColumn` reads these.
    var chordsAdvanceUnit: ChordsAdvanceUnit = .time
    var chordsAdvanceLane: Int = 0
    var chordsAdvanceEvery: Int = 1
    var chordsRestartOn: Bool = false
    var chordsRestartUnit: ChordsRestartUnit = .bar
    var chordsRestartLane: Int = 0
    var chordsRestartEvery: Int = 4
    var chordsHonourRestarts: Bool = false   // RESETS V3 C-toggle: grid 1 advances on ALL's restarts too (default off ⇒ insulated; the Router picks the full vs no-ALL schedule from this)
    // TWO CHORD GRIDS ferry (Paul 2026-11-03): the Euclideous row's SECOND progression. `chords*` above is grid 1; a lane whose SOURCES mask has CHORDS 2 reads this one (`chordSeqNotes(…, grid: 1)`). Default = the default progression,
    // so a row that never sets it is unchanged; only `SnapshotBuilder` writes it (from `euclideousChordSetsResolved[1]`).
    var chords2 = ChordGridSnap()
}

/// One chord grid as the render thread reads it (the second grid; grid 1 lives in `SnapParams.chords*`). Same meaning as those fields.
struct ChordGridSnap: Equatable {
    var degrees: [Int] = [0, 0, 5, 5, 3, 3, 4, 4]
    var voicing: ChordVoicing = .triad
    var spread: ChordSpread = .close
    var rotate: Int = 0
    var rateBeats: Double = 4
    var steps: Int = 8
    var colours: [Int] = []
    // CHORDS PAGE ferry (2026-11-04): grid 2's ADVANCE / RESTART, resolved (mirrors SnapParams.chords* above).
    var advanceUnit: ChordsAdvanceUnit = .time
    var advanceLane: Int = 0
    var advanceEvery: Int = 1
    var restartOn: Bool = false
    var restartUnit: ChordsRestartUnit = .bar
    var restartLane: Int = 0
    var restartEvery: Int = 4
    var honourRestarts: Bool = false   // RESETS V3 C-toggle: grid 2 advances on ALL's restarts too (default off ⇒ insulated)
}


struct SnapMachine {
    var transpose: Int8 = 0
    var a = SnapParams()             // the one resolved param bag (A/B morph removed)
    var on = OnConfig()              // delta §9 item 1: the resolved ON assignments (arrive/scene = derivations,
    var hue: UInt32 = 0              // the DISPLAY hue (packed RGB) — carried so the render can tag emitted notes with their machine (the reel piano roll paints each note its cell's machine). 0 = unknown ⇒ UI falls back.
}                                    // tap/hold = ephemeral gestures); render reads it precomputed here.



// MARK: - The box: immutable after construction → safe concurrent reads, no locks

final class SnapshotBox {
    let generation: UInt64           // increments per publish; render clears param overrides on change
    let stepBeats: Double
    let swing: Double                // 50…75 (§4 v2.3)
    let machines: [SnapMachine]        // ≥16 — sized to the document
    let cells: [SnapCell]            // Snap.cells (256 = maxCols·rows), index = column * Snap.rows + row
    let busChannels: [UInt8]         // v3.0 (delta §7): 4 stamp channels (1–16), one per OUTPUT (A … D, `FourfoldPorts`)
    let busEnabledMask: UInt8        // delta §6a: bit i set ⇒ part i enabled; disabled = no output (always 0xFF now)
    let ignoreAllNotesOff: Bool      // INPUT (Paul 2026-09-06): ignore an incoming CC120/123 (All Sound/Notes Off) so a chatty source (which floods these around each chord) can't wipe the live input pool. Default true.
    // PER-PART CLOCK (Paul 2026-08-19): the raw per-row step/len arrive as init params + are resolved below; only the RESOLVED arrays are stored.
    let rowStep: [Double]            // RESOLVED per-row step (always Snap.rows long; falls back to `stepBeats`) — what the render reads
    let rowLength: [Int]             // RESOLVED per-row loop length (always Snap.rows long; falls back to Snap.cols) — what the render reads
    let rowLaunchAnchor: [Double]    // PLAY-FERRY LAUNCH (Paul 2026-09-09): per-row launch phase anchor in beats. 0 ⇒ no anchor (transport-locked = today, byte-identical).
    /// SCENES (2026-12-17) §2.3: the newest landing this box's document already contains. The render thread keeps playing a landed scene's own box until a box with its token (or a later one) arrives.
    let sceneToken: UInt64
    /// SCENES §2.6: the stored start point — every lane's rhythm and melody count from its first step at or after this musical beat — (0 = none; CARRY keeps the last one) and the newest landing (0 = none). Runtime only, never in the document.
    let sceneStartBeat: Double
    let sceneStartToken: UInt64
    /// SCENES amendment 2: where each chord grid stood at the landing `sceneStartToken`; it dies with the start point.
    let sceneChords: FourfoldChordOrigins
    /// LOADED LANES PLAY (ferry 2026-12-24): which whole document this box was made from — the audio unit's count of session and preset loads. A box with another number than the last one's makes the render thread forget the run it was in.
    let documentLoad: Int
    /// …and what it says of each lane's PLAY (`fourfoldLanePlay`), for the log.
    let lanePlay: UInt16
    /// CHEAP READS (2026-12-31): the lanes' row's own parameters (`cells[Snap.euclideousRow].procs.first`), and each cell's head treatment (`cell.proc`; nil: no machine). For the render thread, which reads their fields in place.
    let euclideousParams: SnapShared<SnapParams>?
    let heads: [SnapShared<SnapParams>?]
    let rowLaneMask: [UInt16]         // PER-ROW LAP (Paul 2026-08-19): per-row column-loop mask; empty ⇒ use the EPHEMERAL global lap (laneMask) for every row. Non-empty (count Snap.rows) ⇒ each row reads its own.

    init(generation: UInt64, stepBeats: Double, swing: Double,
         machines: [SnapMachine], cells: [SnapCell], busChannels: [UInt8], busEnabledMask: UInt8 = 0xFF,
         ignoreAllNotesOff: Bool = true,
         rowStepBeats: [Double] = [], rowLen: [Int] = [], rowLaneMask: [UInt16] = [],
         rowLaunchAnchor: [Double] = [], sceneToken: UInt64 = 0, sceneStartBeat: Double = 0, sceneStartToken: UInt64 = 0, sceneChords: FourfoldChordOrigins = .zero, documentLoad: Int = 0) {
        self.sceneChords = sceneChords
        self.documentLoad = documentLoad
        let lanes = Snap.euclideousRow < cells.count ? cells[Snap.euclideousRow].procs.first : nil
        self.lanePlay = lanes.map { fourfoldLanePlay($0.euclidLines, kit: $0.kitSnap) } ?? 0
        self.euclideousParams = lanes.map { SnapShared($0) }
        self.heads = cells.map { $0.machineIndex >= 0 ? SnapShared($0.proc) : nil }
        self.sceneToken = sceneToken; self.sceneStartBeat = sceneStartBeat; self.sceneStartToken = sceneStartToken
        self.rowLaneMask = rowLaneMask
        self.generation = generation
        self.stepBeats = stepBeats
        self.swing = swing
        self.machines = machines
        self.cells = cells
        self.busChannels = busChannels
        self.busEnabledMask = busEnabledMask
        self.ignoreAllNotesOff = ignoreAllNotesOff
        // PER-PART CLOCK helpers: resolve a row's step + loop length, falling back to the global values (uniform = today).
        func resolvedStep(_ r: Int) -> Double { (r >= 0 && r < rowStepBeats.count && rowStepBeats[r] > 0) ? rowStepBeats[r] : stepBeats }
        func resolvedLen(_ r: Int) -> Int { (r >= 0 && r < rowLen.count && rowLen[r] >= 1) ? min(Snap.maxCols, rowLen[r]) : Snap.cols }   // CLAMP to maxCols (allow a 16-wide loop); UNSET ⇒ the default
        self.rowStep = (0..<Snap.rows).map(resolvedStep)
        self.rowLength = (0..<Snap.rows).map(resolvedLen)
        self.rowLaunchAnchor = (0..<Snap.rows).map { $0 < rowLaunchAnchor.count ? rowLaunchAnchor[$0] : 0 }   // PLAY-FERRY LAUNCH: pad to Snap.rows; unset ⇒ 0 = no anchor (byte-identical)
    }

    /// UNDO PROBE (`FourfoldAudioUnit.probeBoxAgreement`): what this box holds for the Euclideous row that the page's document can change — the four lanes (the machine face) and the output ratchets. The ratchets are read from the
    /// CELL's `procs[0]` because that is where `SnapshotBuilder` writes them (the machine face's copy is always the default, so hashing it could never see a missed republish). nil when the box has no Euclideous row.
    var euclideousProbeDescription: String? {
        guard Snap.euclideousRow < cells.count else { return nil }
        let cell = cells[Snap.euclideousRow]
        guard cell.machineIndex >= 0, Int(cell.machineIndex) < machines.count else { return nil }
        return String(describing: machines[Int(cell.machineIndex)].a.euclidLines) + "|" + String(describing: cell.procs.first?.emitterRatchets)
            + "|" + String(describing: cell.procs.first?.laneRatchets)   // DRUM RATCH: the lane ratchets are baked beside them, apart from the lanes   // EMITTER RATCHET (2026-10-28): the four output ratchets live in procs[0] too
    }
}

// MARK: - SCENES (2026-12-17) §2.3 — a scene prepared off the render thread

/// One prepared landing: a whole snapshot with the scene in it, and the line it lands on. Immutable; handed over by `SnapshotStore.stage` (an atomic pointer swap, like the live box).
final class FourfoldStagedScene {
    let token: UInt64
    let box: SnapshotBox
    /// The MUSICAL beat it lands on (the space LOCK's lines and the restart schedule are in).
    let landingBeat: Double
    /// NOW: if the line is already past when the render thread looks, land at once. Otherwise a missed line is left for the page to prepare again.
    let lateOK: Bool
    /// REVERT: land only if nothing is held and no edit is on its way (`rev` is still the live revision).
    let conditional: Bool
    let rev: UInt32
    /// Bit i: lane i counts its steps afresh from the line (RESTART, or its step length changes), so the old step numbers mean nothing.
    let freshLanes: UInt8
    /// Amendment 1 §1.2: the beat those lanes count from, when it is before the line (NOW with RESTART, mid-bar: the host bar line). A step from here on is the scene's even if it began before the landing, and its hit plays if it falls at or after it.
    let countsFrom: Double
    /// The transport's run it was prepared in (`Router.sceneRun`); nil = any. After a stop, loop or seek it is left for the page to prepare again.
    let run: UInt32?
    /// SEQ review 2026-12-18: a box start follows the HOST's bars, so it never lands in KEEP PLAYING's free run (whose beat starts at 0 and would take a box kept ready for play at once).
    let hostOnly: Bool
    /// OUT GRID amendment 1 (revised 2026-12-30) §3.10 — the scene's own LATCHED solos as the two live words (0x100 | the mask; 0 = none given, the kernel's words stand), as OUT's keys under fingers showed
    /// them when it was prepared; what fingers hold elsewhere is NOT in them (review of 2026-12-31: the render thread lays the kernel's held word over these at the line). The page's live words outrank a
    /// snapshot's masks, and they are the OLD scene's until the page has followed the landing: the render thread plays these from the line until the live box holds the landing (`Router.processScenes`).
    let soloWord: UInt16, partSoloWord: UInt16
    init(token: UInt64, box: SnapshotBox, landingBeat: Double, lateOK: Bool, conditional: Bool, rev: UInt32, freshLanes: UInt8, countsFrom: Double? = nil, run: UInt32? = nil, hostOnly: Bool = false,
         soloWord: UInt16 = 0, partSoloWord: UInt16 = 0) {
        self.run = run; self.hostOnly = hostOnly; self.soloWord = soloWord; self.partSoloWord = partSoloWord
        self.countsFrom = countsFrom ?? landingBeat
        self.token = token; self.box = box; self.landingBeat = landingBeat; self.lateOK = lateOK; self.conditional = conditional; self.rev = rev; self.freshLanes = freshLanes
    }
}
/// The page's live word for REVERT (§3.4): bit 32 = a finger is holding it off, low 32 bits = the document revision. Plain main-writes / render-reads, like `EuclideousLockLive`.
enum FourfoldSceneLive {
    static func word(held: Bool, rev: UInt32) -> UInt64 { (held ? 1 << 32 : 0) | UInt64(rev) }
    @inline(__always) static func held(_ w: UInt64) -> Bool { w & (1 << 32) != 0 }
    @inline(__always) static func rev(_ w: UInt64) -> UInt32 { UInt32(truncatingIfNeeded: w) }
}

// MARK: - Macro modulation (the offset applier — base ⊕ Σ value×delta, clamped)





// MARK: - Effective params (render-side, §3.2: stepped fields quantize, never glide)

// CELL MACHINE (morph removed): the A/B blend is gone — every effective* reads the single (A) param bag.
// They keep a `t` arg (always 0, ignored) so the render call sites are unchanged; the render feeds them the
// per-cell chain slot via the `treat.a = head` injection SnapMachine. (The retired a→b interpolation, tiers,
// and morphMaster #300 are history — the Codable fields are decode-only, and the param addresses (200-215/300)
// were REMOVED 2026-09-16 and are FREE to reuse.)
@inline(__always)
func effectiveType(_ c: SnapMachine) -> ProcessorType { c.a.type }










