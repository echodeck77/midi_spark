//  FillRegion.swift — FILL ferry (2026-11-13) §2: the pure timing of a per-lane fill.
//
//  Foundation-only, allocation-free (fixed-size values, no heap). The Router reads these; the display
//  mirrors read them too, so the engine and the pictures can never disagree about which step a fill fires.
//
//  Paul's decision (2026-11-13): the fill CONTINUES THE WALK FORWARD at speed m (§2.2/§2.3's formula) — it is
//  NOT a loop of the last-LENGTH window. The §7 raw text's tests 3 and 4 assumed a loop (5,6,7,8,5,6,7,8); per
//  this decision the lane runs on (5,6,7,8,1,2,3,4) and the tests here assert the formula's values.

/// §2.1 — a fill region: the host-beat window [F, E), its length D (host beats) and its speed m, plus the
/// lane's own fill shape (REVERSE/RANKS/SWELL/BREAK). Built per (lane, bar) from the lane and the host bar length.
struct EuclideousFillRegion: Equatable {
    var barIndex: Int = 0        // the 0-based host bar (host bar 1 = bar 0)
    var lane: Int = 0            // FILL TAB §2.2/§2.7: the lane, for the (lane, bar) SHUFFLE / CHANCE seeds
    var F: Double = 0            // region start (host beats)
    var E: Double = 0            // region end / the rejoin line (host beats, exclusive)
    var D: Double = 0            // region length = L·B (host beats)
    var m: Double = 1            // speed multiplier
    var curve: EuclideousFillCurve = .steady   // FILL TAB §2.1
    var order: EuclideousFillOrder = .fwd      // FILL TAB §2.2 (replaces `reverse`: .fwd/.rev are the old forward/reverse)
    var shape: EuclideousFillShape = .climb    // FILL TAB §2.4
    var hits: EuclideousFillHits = .keep       // FILL TAB §2.3
    var notes: EuclideousFillNotes = .riff     // FILL TAB V2 §2.3 (RIFF = today, byte-identical)
    var ranks = 0                // −7…+7 climb amount R
    var swell = 0                // −3…+3 velocity ramp
    var roll = 0                 // FILL TAB §2.5 0…4
    var breakOn = false
    var land = false             // FILL TAB §2.6
    var fill = 1                 // FILL TWO §2.2: which of the lane's two fills plays this region (1 or 2)
    var fillDrums: EuclideousFillDrumSet = [.main]   // FILL · DRUMS §1.1: the lit drums (DRUM lanes only); MELODIC/KIT ⇒ unused
    var fillDrumOrder: EuclideousFillDrumOrder = .run   // §1.1: how the fill moves between the lit drums
    var poolLit: UInt8 = 0x0F    // FILL POOL §2.1: bit s set ⇒ pool slot s is lit (DRUM lanes; never 0). `fillDrums` above is no longer read.

    /// Step-display gate (Paul 2026-11-15): does this region change WHICH steps fire, WHEN, or whether they sound — i.e. the RHYTHM — vs the lane's ordinary ×1 forward walk? Only then should a step indicator (the comet) follow the
    /// fill "as it sounds"; a fill that merely recolours (RANKS) or reshapes velocity (SWELL) leaves the steps exactly where the base walk puts them, so the comet should keep the base step lighting. SPEED ≠ ×1, a non-forward ORDER,
    /// RUSH timing, a HITS change (ALL/FLIP) and BREAK (some steps go silent) all change the rhythm; RANKS / SWELL / ROLL / LAND / LENGTH do not move a step's position in time. (A judgment call on the exact set — flagged for Paul.)
    var changesHits: Bool { m != 1 || order != .fwd || curve == .rush || hits != .keep || breakOn }
}

/// §2.3 — reverse honours a fixed per-lane buffer; above it the region plays forward (reported). §2.3 worst case
/// (LENGTH BAR, ×4, a 1/32 lane) is 32 steps × 4 = 128, so 128 is the bound.
let euclideousFillReverseCap = 128

/// FILL TWO §1.2 — ONE fill's settings, resolved to a fixed-size value (no arrays: its bars are a bit mask, its lit pool slots four bits). Built in place from
/// the lane (fill 1) or from `EuclideousFill2` (fill 2) by the same resolvers, on the render thread without allocating.
struct EuclideousFillSet: Equatable {
    var armed: UInt16 = 0         // FILL TAB §1.1: bit n = bar (n mod loop) lit (16 bars)
    var neutral = false           // FILL TWO §2.8: this fill's settings do nothing (for the plan's lane kind) ⇒ its bars play as no fill
    var m = 1.0                   // SPEED
    var lengthFraction = 0.5      // LENGTH L
    var curve: EuclideousFillCurve = .steady
    var order: EuclideousFillOrder = .fwd
    var shape: EuclideousFillShape = .climb
    var hits: EuclideousFillHits = .keep
    var notes: EuclideousFillNotes = .riff     // FILL TAB V2 §2.3
    var ranks = 0, swell = 0, roll = 0, breakOn = false, land = false, chance = 100
    var fillDrumOrder: EuclideousFillDrumOrder = .run   // FILL · DRUMS §1.1 (DRUM lanes)
    var poolLit: UInt8 = 0x0F     // FILL POOL §2.1 the lit pool slots (DRUM lanes)
    init() {}
    /// Reads the stored arrays in place — no allocation on the render thread. A DRUM lane's steps always run forward (FILL POOL §2).
    init<F: EuclideousFillOwnFields>(_ f: F, isDrum: Bool) {
        if let bars = f.fillBars { for i in 0..<min(16, bars.count) where bars[i] { armed |= (1 << UInt16(i)) } }
        neutral = isDrum ? f.fillDrumNeutral : f.fillNeutral
        m = f.fillSpeedMultiplier; lengthFraction = f.fillLengthFraction
        curve = f.fillCurveResolved; order = isDrum ? .fwd : f.fillOrderResolved; shape = f.fillShapeResolved; hits = f.fillHitsResolved; notes = f.fillNotesResolved
        ranks = f.fillRanksResolved; swell = f.fillSwellResolved; roll = f.fillRollResolved; breakOn = f.fillBreakResolved; land = f.fillLandResolved; chance = f.fillChanceResolved
        fillDrumOrder = f.fillDrumOrderResolved; poolLit = f.fillPoolLitBits
    }
    /// Does this fill do anything at all — a bar lit and settings that are not neutral?
    var runs: Bool { armed != 0 && !neutral }
}

/// §2 — a lane's fill settings resolved into a self-contained, allocation-free value the Router (via `iterateTicks`)
/// and the display mirrors carry, so the pictures and the sound agree. `region(bar:)` gives the §2.1 region of any bar.
/// FILL TWO (2026-12-20): the plan carries BOTH fills (`one`, `two`); `owner(bar:)` says whose bar it is (§2.2) and `region(bar:)` is that fill's region.
/// A lane with no second fill has `two.armed == 0`, so every bar is fill 1's or nobody's — exactly the plan as it was.
struct EuclideousFillPlan: Equatable {
    var active = false            // FILL on, and at least one of the two fills has a bar lit and non-neutral settings
    var one = EuclideousFillSet() // fill 1 — the lane's built fields
    var two = EuclideousFillSet() // fill 2 — `EuclidLine.fill2` (FILL TWO §1.3); never armed while that is nil
    var loop = 8                  // FILL TAB §1.1 the loop length (4/8/16), shared
    var lane = 0
    var fillDrums: EuclideousFillDrumSet = [.main]   // FILL · DRUMS §1.1 (DRUM lanes) — no longer read
    var isDrum = false            // FILL POOL: a DRUM lane's plan — its step order is always forward (§2), and LAND neither forces nor boosts the lane's own drum (§2.6, Paul 2026-12-12)
    var originBeat = 0.0          // the lane's rhythm restart origin (host beats)
    var beatsPerBar = 4.0
    var sub = 0.25                // the lane step length (host beats)
    // Fill 1's settings under the names the plan always had (the step flash, the roll's skip test and the tests read and write these).
    var armed: UInt16 { get { one.armed } set { one.armed = newValue } }
    var m: Double { get { one.m } set { one.m = newValue } }
    var lengthFraction: Double { get { one.lengthFraction } set { one.lengthFraction = newValue } }
    var curve: EuclideousFillCurve { get { one.curve } set { one.curve = newValue } }
    var order: EuclideousFillOrder { get { one.order } set { one.order = newValue } }
    var shape: EuclideousFillShape { get { one.shape } set { one.shape = newValue } }
    var hits: EuclideousFillHits { get { one.hits } set { one.hits = newValue } }
    var notes: EuclideousFillNotes { get { one.notes } set { one.notes = newValue } }
    var ranks: Int { get { one.ranks } set { one.ranks = newValue } }
    var swell: Int { get { one.swell } set { one.swell = newValue } }
    var roll: Int { get { one.roll } set { one.roll = newValue } }
    var breakOn: Bool { get { one.breakOn } set { one.breakOn = newValue } }
    var land: Bool { get { one.land } set { one.land = newValue } }
    var chance: Int { get { one.chance } set { one.chance = newValue } }
    var fillDrumOrder: EuclideousFillDrumOrder { get { one.fillDrumOrder } set { one.fillDrumOrder = newValue } }
    var poolLit: UInt8 { get { one.poolLit } set { one.poolLit = newValue } }
    init() {}
    /// FILL · DRUMS §1.4: `isDrum` selects the drum-neutral gate (`fillRuns`) — a drum lane with HITS KEEP + ≥2 drums is melodically
    /// neutral but still fills, so `usesFill` alone would never arm it. MELODIC callers omit it ⇒ `fillRuns(false) == usesFill`, byte-identical.
    init(line: EuclidLine, lane: Int = 0, originBeat: Double, beatsPerBar: Double, sub: Double, isDrum: Bool = false) {
        guard line.fillRuns(isDrum: isDrum) else { return }
        active = true; self.lane = lane; loop = line.fillLoopResolved
        one = EuclideousFillSet(line, isDrum: isDrum)   // the bars and the lit bits are read in place — no allocation on the render thread
        if let f2 = line.fill2 { two = EuclideousFillSet(f2, isDrum: isDrum) }
        fillDrums = line.fillDrumsResolved   // FILL · DRUMS §1.1 (carried, no longer read)
        // FILL POOL (2026-12-12) §2: a DRUM lane fills from its pool. The melodic ORDER is a control a DRUM lane can't see, so its steps always run
        // forward ("i = k the forward step") — a REV / BOUNCE stored before the lane became DRUM no longer remaps them (`EuclideousFillSet.init`).
        self.isDrum = isDrum
        self.originBeat = originBeat; self.beatsPerBar = beatsPerBar; self.sub = sub
    }
    /// FILL TWO §2.2 — whose bar (0-based) `n` is: 0 nobody's · 1 · 2. Lit bits and the loop cycle only — no counter, no history, no dice. (Whether that fill then
    /// PLAYS is `region`'s business: its CHANCE draw and its neutral test.)
    func owner(bar n: Int) -> Int { euclideousFillOwner(bar: n, loop: loop, armed1: one.armed, armed2: two.armed) }
    /// Is bar `n` lit in fill `f`'s row?
    func lit(_ f: Int, bar n: Int) -> Bool { ((f == 2 ? two.armed : (f == 1 ? one.armed : 0)) >> UInt16(((n % loop) + loop) % loop)) & 1 != 0 }
    /// §2.1/§2.7 — the fill region of (0-based) bar `n`, or nil if the lane does not fill it (unarmed, neutral, or the CHANCE draw skipped it — a skipped bar plays exactly as no fill, §2.7).
    func region(bar n: Int) -> EuclideousFillRegion? { region(bar: n, fill: owner(bar: n)) }
    /// The region of bar `n` played by fill `f` — nil unless `f`'s own cell is lit there, its settings are not neutral (FILL TWO §2.8) and its CHANCE draw plays
    /// (§2.4: drawn once, for this fill, at its value, with the seed as built; `chancePasses` takes the draw as passed — the roll's waiting cell, §3.6).
    func region(bar n: Int, fill f: Int, chancePasses: Bool = false) -> EuclideousFillRegion? {
        guard active, beatsPerBar > 0, f == 1 || f == 2, lit(f, bar: n) else { return nil }
        let s = f == 2 ? two : one
        guard !s.neutral else { return nil }
        guard chancePasses || euclideousFillChancePlays(lane: lane, bar: n, chance: s.chance) else { return nil }
        var r = EuclideousFillRegion()
        r.barIndex = n; r.lane = lane; r.m = s.m; r.fill = f
        r.D = s.lengthFraction * beatsPerBar; r.E = Double(n + 1) * beatsPerBar; r.F = r.E - r.D
        r.curve = s.curve; r.order = s.order; r.shape = s.shape; r.hits = s.hits; r.notes = s.notes
        r.ranks = s.ranks; r.swell = s.swell; r.roll = s.roll; r.breakOn = s.breakOn; r.land = s.land
        r.fillDrums = fillDrums; r.fillDrumOrder = s.fillDrumOrder   // FILL · DRUMS §1.1
        r.poolLit = s.poolLit   // FILL POOL §2.1
        return r
    }
    /// Is bar `n` lit for its owner but skipped by that fill's CHANCE draw (the roll's dashed cell)?
    func chanceSkips(bar n: Int) -> Bool {
        let f = owner(bar: n)
        guard active, f != 0 else { return false }
        let s = f == 2 ? two : one
        return !s.neutral && !euclideousFillChancePlays(lane: lane, bar: n, chance: s.chance)
    }

    /// FILL TWO §2.7 (Paul 2026-12-20, decision A) — the region of bar `n` AS THE ENGINE PLAYS IT at host beat `beat`, with the engine's memory of which fill
    /// owns the bar now sounding. Until a bar's region begins the answer is the pure one. From the moment the owner's region begins, that fill keeps the bar:
    /// lighting or unlighting the OTHER row's cell changes nothing until the next region, and unlighting the owner's own cell (or its going neutral) rejoins
    /// at once — the other fill never takes over mid-region. An edit to the owner's SETTINGS is heard at once, as it always was.
    func region(bar n: Int, at beat: Double, latch: inout EuclideousFillOwnerLatch) -> EuclideousFillRegion? {
        var e = latch.entry(for: n)
        defer { latch.store(e) }
        if e.owner == 0 { return nil }
        if e.owner > 0 {
            let o = Int(e.owner)
            if active, lit(o, bar: n) { return region(bar: n, fill: o) }
            e.owner = 0; return nil
        }
        let p = owner(bar: n)
        guard active, p != 0 else { return nil }
        let F = (Double(n + 1) - (p == 2 ? two : one).lengthFraction) * beatsPerBar
        if beat >= F - 1e-9 { e.owner = Int8(p) }   // the region has begun (played, skipped by CHANCE or neutral alike): the bar's fill is settled
        return region(bar: n, fill: p)
    }
    /// §2.6 — the region bar `n` was played with, for LAND on the bar after it: the remembered owner's when the engine remembers that bar, else the pure one.
    func regionPlayed(bar n: Int, latch: EuclideousFillOwnerLatch) -> EuclideousFillRegion? {
        guard let o = latch.owner(of: n), o >= 0 else { return region(bar: n) }
        return o == 0 ? nil : region(bar: n, fill: Int(o))
    }
}

/// FILL TWO §2.7 — the engine's memory of which fill owns a bar, per lane: the bar in flight and the one before it (a window that crosses a bar line, or a
/// lock-split window walked twice, asks about both). Fixed-size, render-thread state; reset at a transport edge. `owner`: −1 not settled yet · 0 no fill for
/// the rest of the bar (its owner's cell was unlit) · 1 / 2 that fill. A sanctioned exception to "derived, never accumulated" (Paul 2026-12-20), like the FLAT latch.
struct EuclideousFillOwnerLatch: Equatable {
    struct Entry: Equatable { var bar = Int.min; var owner: Int8 = -1 }
    var a = Entry(), b = Entry()   // `b` is the newer
    mutating func reset() { a = Entry(); b = Entry() }
    /// The entry for `bar`, made (unsettled) if the bar is new — the older of the two remembered bars makes room.
    mutating func entry(for bar: Int) -> Entry {
        if b.bar == bar { return b }
        if a.bar == bar { return a }
        a = b; b = Entry(bar: bar, owner: -1)
        return b
    }
    mutating func store(_ e: Entry) { if b.bar == e.bar { b = e } else if a.bar == e.bar { a = e } }
    func owner(of bar: Int) -> Int8? { b.bar == bar ? b.owner : (a.bar == bar ? a.owner : nil) }
}

/// FILL TAB §2.7 — does the (lane, bar) CHANCE draw play the region? 100 % always plays; else a deterministic splitmix draw of (lane, bar) < chance. A pure function of (lane, bar), so a located bar decides the same as playing through.
func euclideousFillChancePlays(lane: Int, bar n: Int, chance: Int) -> Bool {
    guard chance < 100 else { return true }
    let seed = 0x9E3779B97F4A7C15 &* UInt64(bitPattern: Int64(lane &+ 1)) &+ (0xD1B54A32D192ED03 &* UInt64(bitPattern: Int64(n)))   // FILL-CHANCE salt
    return Int(splitmix64Mix(seed) % 100) < max(0, min(100, chance))
}
/// FILL TAB §2.2 — SHUFFLE's permutation of 0…N−1, a Fisher–Yates driven by a splitmix generator seeded from (lane, bar), written into `out` (the caller's fixed buffer — no allocation on the render thread). `out.count` must be ≥ N.
func euclideousFillShuffle(lane: Int, bar n: Int, count N: Int, into out: inout [Int]) {
    for i in 0..<N { out[i] = i }
    guard N > 1 else { return }
    var s = 0xC2B2AE3D27D4EB4F &* UInt64(bitPattern: Int64(lane &+ 1)) &+ (0x165667B19E3779F9 &* UInt64(bitPattern: Int64(n))) &+ 0x27D4EB2F165667C5   // FILL-SHUFFLE salt
    var i = N - 1
    while i > 0 { s = splitmix64Mix(s); let j = Int(s % UInt64(i + 1)); out.swapAt(i, j); i -= 1 }
}

/// §2.1 — the fill region of (0-based) bar `n` for this lane, or nil if the lane does not fill that bar.
/// nil whenever the lane is neutral/unarmed (§1.4/§1.5) ⇒ the Router takes its ordinary ×1 path (byte-identical).
func euclideousFillRegion(line: EuclidLine, bar n: Int, beatsPerBar B: Double, lane: Int = 0) -> EuclideousFillRegion? {
    EuclideousFillPlan(line: line, lane: lane, originBeat: 0, beatsPerBar: B, sub: 0).region(bar: n)
}

/// §2.3 — the lane's ×1 elapsed time at F: e(F) = F − o (before F the lane runs at ×1). `o` is the lane's
/// rhythm restart origin in host beats (§2.9: a restart exactly on F has already moved `o`; one strictly inside is deferred).
@inline(__always) func euclideousFillElapsedAtF(_ r: EuclideousFillRegion, origin o: Double) -> Double { r.F - o }

/// §2.3 — the first fired lane step j_0 (the smallest absolute step index whose start e ≥ e(F)).
@inline(__always) func euclideousFillFirstStep(_ r: EuclideousFillRegion, origin o: Double, sub: Double) -> Int64 {
    guard sub > 0 else { return 0 }
    return Int64(((r.F - o) / sub - 1e-9).rounded(.up))
}

/// §2.1/§2.3 — N, the number of fired steps. STEADY covers D·m of lane time; RUSH covers D·(1+m)/2 (the area under the linearly-rising rate). May be 0.
func euclideousFillCount(_ r: EuclideousFillRegion, origin o: Double, sub: Double) -> Int {
    guard sub > 0 else { return 0 }
    let eF = r.F - o
    let span = r.curve == .rush ? r.D * (1 + r.m) / 2 : r.D * r.m
    let j0 = Int64((eF / sub - 1e-9).rounded(.up))
    let jEnd = Int64(((eF + span) / sub - 1e-9).rounded(.up))   // first step at or past the region end (exclusive)
    return max(0, Int(jEnd - j0))
}

/// §2.1 — RUSH's normalised region position x(y): a step starting y lane-beats after e(F) fires at host beat F + D·x. x = y/D for m=1, else the positive root of (m−1)/2·x² + x − y/D = 0.
@inline(__always) func euclideousFillRushX(_ r: EuclideousFillRegion, yLaneBeats y: Double) -> Double {
    guard r.D > 0 else { return 0 }
    if abs(r.m - 1) < 1e-12 { return y / r.D }
    // A SLOWING rush (m < 1, SPEED ×½): past the region's own span D·(1+m)/2 the curve's root stops existing (the square root goes negative ⇒ NaN — a slot
    // one past the last then had no host beat, the fill loop never saw it reach the region's end, and the NaN crashed the render thread; found by the FILL
    // fuzz 2026-12-20). Beyond the span the position runs on at the end rate m: ≥ 1, rising, finite. Inside the span — and for every m ≥ 1 — nothing changes.
    if r.m < 1, r.m > 0 { let span = r.D * (1 + r.m) / 2; if y > span { return 1 + (y - span) / (r.D * r.m) } }
    return (-1 + (1 + 2 * (r.m - 1) * (y / r.D)).squareRoot()) / (r.m - 1)
}

/// §2.1/§2.3 — the host beat of time-slot k. STEADY: t_k = F + (start(j_0+k) − e(F)) / m. RUSH: F + D·x(y).
func euclideousFillSlotHostBeat(_ r: EuclideousFillRegion, origin o: Double, sub: Double, slot k: Int) -> Double {
    let eF = r.F - o
    let startJ = Double(euclideousFillFirstStep(r, origin: o, sub: sub) + Int64(k)) * sub
    if r.curve == .rush { return r.F + r.D * euclideousFillRushX(r, yLaneBeats: startJ - eF) }
    return r.F + (startJ - eF) / r.m
}

/// §2.1 — RUSH's lane-elapsed-since-origin at host beat `b` inside the region [F, E): e(F) + D·(x + (m−1)x²/2), x = (b−F)/D.
/// The EXACT inverse of `euclideousFillSlotHostBeat`'s RUSH branch (y(x(y)) = y), so a render window that STARTS mid-region
/// seeds its first slot at exactly the step the previous window stopped before — no re-fire, no skip (the §3.1 dedup relies on it).
@inline(__always) func euclideousFillRushElapsed(_ r: EuclideousFillRegion, origin o: Double, hostBeat b: Double) -> Double {
    guard r.D > 0 else { return b - o }
    let x = max(0, min(1, (b - r.F) / r.D))
    return (r.F - o) + r.D * (x + (r.m - 1) * x * x / 2)
}

/// §2.2 — does this region's ORDER need the time→index remap buffer (ORDER ≠ FWD AND N within the cap)? Above the cap it falls back to FWD.
@inline(__always) func euclideousFillOrderBuffered(_ r: EuclideousFillRegion, count N: Int) -> Bool { r.order != .fwd && N <= euclideousFillReverseCap }

/// §2.2 — the lane STEP index playing at time-slot k, mapped by ORDER: FWD i=k · REV i=N−1−k · BOUNCE i=k<⌈N/2⌉?k:N−1−k · SHUFFLE i=π(k) (from the caller's precomputed permutation; above the cap or no buffer ⇒ FWD). Content is resolved FORWARD at that index (randomness is position-keyed, §2.11).
func euclideousFillSourceStep(_ r: EuclideousFillRegion, origin o: Double, sub: Double, count N: Int, slot k: Int, shuffle: [Int]? = nil) -> Int64 {
    let j0 = euclideousFillFirstStep(r, origin: o, sub: sub)
    guard euclideousFillOrderBuffered(r, count: N), N > 0 else { return j0 + Int64(k) }
    let i: Int
    switch r.order {
    case .fwd:     i = k
    case .rev:     i = N - 1 - k
    case .bounce:  let h = (N + 1) / 2; i = k < h ? k : (N - 1 - k)   // out then back: 0…h−1, then N−1−k
    case .shuffle: i = (shuffle != nil && k >= 0 && k < shuffle!.count) ? (k < N ? shuffle![k] : 0) : k   // k ≥ N: the lane's rhythm restarted inside the fill, and its order has no such slot. The scratch holds another lane's longer fill there, from this run or an old one; 0 is what a fresh engine's holds, and where REV and BOUNCE end up (LOADED LANES PLAY, 2026-12-24) · k < 0: a region at a NEGATIVE host beat (a host count-in) seeds slots before its first — reading the scratch at −1 crashed the render thread (found by the FILL fuzz 2026-12-20)
    case .stutter: i = 0                                              // FILL TAB V2 §2.1: every slot plays the region's first forward step
    }
    return j0 + Int64(max(0, min(N - 1, i)))
}

/// §2.4 — the RANKS offset for time-slot k (k = 0…N−1 in TIME order), by SHAPE. CLIMB round(R·u) · ARCH round(R·(1−|2u−1|)) · SHIFT R. First/last 0 under CLIMB/ARCH; N=1 ⇒ R.
func euclideousFillRankOffset(ranks R: Int, slot k: Int, count N: Int, shape: EuclideousFillShape = .climb) -> Int {
    guard N > 1 else { return R }
    let u = Double(k) / Double(N - 1)
    switch shape {
    case .climb: return Int((Double(R) * u).rounded())
    case .arch:  return Int((Double(R) * (1 - abs(2 * u - 1))).rounded())
    case .shift: return R
    }
}

/// FILL TAB V2 §2.3 — the NOTES-mode transform for ONE voice of a sounding slot, in RANK space (the resolver's fold
/// wraps; a rank < 1 or an empty pool resolves nil = silent — the engine's own rule, adopted per the spec). `q0` is the
/// voice's resolved rank BEFORE the RANKS offset; `flatRank` the region's latched first-sounding rank for this part
/// (0 = not latched yet ⇒ this voice latches itself). Fixed-size result — no allocation on the render thread.
/// RIFF: q0+off · FLAT: flat+off · PEDAL odd: rank 1 alone, no offset (even as RIFF) · OCT: as RIFF, +12 semitones on
/// odd slots (post-resolve) · CHORD: q, q+2, q+4 (duplicates collapse at the add site).
struct EuclideousFillVoice: Equatable {
    var r0 = 0, r1 = 0, r2 = 0   // the ranks to strike (0 = unused slot)
    var count = 1
    var octUp = false            // OCT's odd-slot +12, applied to each resolved pitch
    var isPedal = false          // PEDAL's odd slot: one note per slot whatever the voice count (the add site gates)
}
extension EuclideousFillNotes {
    /// The render scalar's inverse (0 RIFF · 1 FLAT · 2 PEDAL · 3 OCT · 4 CHORD) — a switch, never an array literal (render thread).
    static func fromScalar(_ s: UInt8) -> EuclideousFillNotes {
        switch s { case 1: return .flat; case 2: return .pedal; case 3: return .oct; case 4: return .chord; default: return .riff }
    }
}
func euclideousFillNotesVoice(mode: EuclideousFillNotes, q0: Int, offset: Int, flatRank: Int, oddSlot: Bool) -> EuclideousFillVoice {
    var v = EuclideousFillVoice()
    switch mode {
    case .riff:  v.r0 = q0 + offset
    case .flat:  v.r0 = (flatRank > 0 ? flatRank : q0) + offset
    case .pedal: if oddSlot { v.r0 = 1; v.isPedal = true } else { v.r0 = q0 + offset }
    case .oct:   v.r0 = q0 + offset; v.octUp = oddSlot
    case .chord: let q = q0 + offset; v.r0 = q; v.r1 = q + 2; v.r2 = q + 4; v.count = 3
    }
    return v
}

/// §2.5 — ROLL's strike count for time-slot k: 1 + round(ROLL·u), u = k/(N−1) (so the roll thickens toward the downbeat). ROLL 0 ⇒ 1 (no roll ⇒ the slot strikes once, byte-identical). Capped at 16 (the echo-tail bound the ratchet mechanism keeps).
@inline(__always) func euclideousFillRollCount(roll R: Int, slot k: Int, count N: Int) -> Int {
    guard R > 0 else { return 1 }
    let u = N > 1 ? Double(k) / Double(N - 1) : 1
    return min(16, 1 + Int((Double(R) * u).rounded()))
}

/// §2.6 — the velocity factor for time-slot k. S>0 rises to 1 at the downbeat; S<0 falls from 1; S=0 ⇒ 1.
func euclideousFillSwellFactor(swell S: Int, slot k: Int, count N: Int) -> Double {
    guard S != 0 else { return 1 }
    let d = Double(abs(S)) / 3
    let u = N > 1 ? Double(k) / Double(N - 1) : 1
    return S > 0 ? 1 - 0.65 * d * (1 - u) : 1 - 0.65 * d * u
}

/// §2.7 — does BREAK drop a note-on whose host start is `t`? (t in [E − D/4, E).) Steps still advance and still count.
@inline(__always) func euclideousFillBreakDrops(_ r: EuclideousFillRegion, hostBeat t: Double) -> Bool {
    r.breakOn && t >= r.E - r.D / 4 - 1e-9 && t < r.E
}

/// §2.1/§2.4 — a fired step's duration in host beats. STEADY: the lane step length / m (so ×2 halves it). RUSH: sub / (1 + (m−1)·x) at the slot's own x, so a RUSH step shortens as the rate rises. Gate and ratchet spacing use it. STEADY ignores origin/slot ⇒ the old call is byte-identical.
@inline(__always) func euclideousFillStepHostLength(_ r: EuclideousFillRegion, origin o: Double = 0, sub: Double, slot k: Int = 0) -> Double {
    guard r.m > 0 else { return sub }
    guard r.curve == .rush else { return sub / r.m }
    let startJ = Double(euclideousFillFirstStep(r, origin: o, sub: sub) + Int64(k)) * sub
    let speed = 1 + (r.m - 1) * euclideousFillRushX(r, yLaneBeats: startJ - (r.F - o))
    return speed > 0 ? sub / speed : sub
}

// MARK: - STEP DISPLAY part 2 (FILL step flash, Paul 2026-11-25; gated to the playhead 2026-11-26) — what a hit-changing fill does to the box the playhead is sounding NOW
//
// The STEP DISPLAY ferry (2026-11-15) made the lane card's COMET follow a fill ("as it sounds", `euclideousLaneCometChainRaw`'s
// fill branch), gated on `changesHits` so a recolour-only fill keeps the base step lighting. This is the second half of that
// decision for the step CELLS themselves: a step the fill SOUNDS is drawn as a hit (in the lane colour — even a standard rest the
// fill plays), and a standard hit the fill DROPS is drawn as a rest — but ONLY on the box the playhead is sounding RIGHT NOW,
// not held across the region (Paul 2026-11-26: "only while it's sounding, not in advance or after"), so at the playhead a dropped
// hit reads EXACTLY as a sounding miss does in normal play (the painter's `stripCellLook` → `.playheadStep`). A fill that only
// recolours / retimes / reorders (`!changesHits`) is a visible no-op, matching "if the HITS that play are changed".
//
// (The earlier held-region set `euclideousFillStepFlash` is gone: it lit the whole region and, once gated to the playhead, its
// box map (`euclideousFillSourceStep`→`euclidReadIndex`) did not line up frame-for-frame with the comet's playhead box, so the
// override barely showed. This reads the standard hit AT THE PLAYHEAD BOX directly, so it can never point elsewhere.)

enum EuclideousFillPlayheadFlash: Equatable { case none, sounds, silencedMiss }

/// What a hit-CHANGING fill does to the box the playhead is sounding at `beat`: `.sounds` (draw it as a hit, incl. a standard rest
/// the fill plays), `.silencedMiss` (a standard hit the fill drops — draw it as a rest; at the playhead that is the normal
/// sounding-miss look), or `.none` (the standard pattern). `.none` for a non-fill lane, no active region, a recolour-only fill, or
/// `playheadBox` out of range. `standardHits` is the lane's displayed step-cell hit flags (the strip's own `d.hits`, folding in
/// FLIP HITS / `patternMiss`), indexed by displayed box.
///
/// Correct-by-construction: it reads the standard hit AT THE PLAYHEAD BOX and the fill's CURRENT slot `s = floor((beat − F)/stepLen)`
/// — the SAME slot `euclideousLaneCometChainRaw`'s comet highlights (§2.10) — so the override can never land on a box other than the
/// one the playhead is on. The ALL · FLIP · BUILD · KEEP hit-test and the BREAK drop are `Router.swift`'s.
func euclideousFillPlayheadFlash(plan: EuclideousFillPlan?, beat: Double, sub: Double, playheadBox: Int, standardHits: [Bool]) -> EuclideousFillPlayheadFlash {
    guard let plan, plan.active, sub > 0, plan.beatsPerBar > 0, playheadBox >= 0, playheadBox < standardHits.count else { return .none }
    let bn = Int((beat / plan.beatsPerBar).rounded(.down))
    guard let rg = plan.region(bar: bn), rg.changesHits, beat >= rg.F - 1e-9, beat < rg.E else { return .none }
    let o = plan.originBeat
    let N = euclideousFillCount(rg, origin: o, sub: sub)
    guard N > 0 else { return .none }
    let stepLen = max(1e-9, euclideousFillStepHostLength(rg, sub: sub))
    let s = min(max(0, N - 1), max(0, Int(((beat - rg.F) / stepLen).rounded(.down))))   // the comet's own current slot
    let std = standardHits[playheadBox]
    let hostBeat = euclideousFillSlotHostBeat(rg, origin: o, sub: sub, slot: s)
    let soundsHit: Bool
    if euclideousFillBreakDrops(rg, hostBeat: hostBeat) { soundsHit = false }
    else {
        switch rg.hits {
        case .keep:  soundsHit = std
        case .all:   soundsHit = true
        case .flip:  soundsHit = !std
        case .build: soundsHit = s >= (N + 1) / 2 ? true : std
        }
    }
    if soundsHit { return .sounds }
    return std ? .silencedMiss : .none
}

// MARK: - FILL · DRUMS (Paul 2026-12-04) §2.3 — which drum a fill slot plays (allocation-free: the render thread calls `…Pick`)

/// §2.3: how many drums are lit (never 0 — `fillDrumsResolved` guarantees MAIN).
@inline(__always) func euclideousFillLitCount(_ set: EuclideousFillDrumSet) -> Int {
    (set.contains(.third) ? 1 : 0) + (set.contains(.second) ? 1 : 0) + (set.contains(.main) ? 1 : 0)
}
/// §2.3: the `index`-th lit drum in the order THIRD, SECOND, MAIN (no allocation). `index` is expected in 0…count−1.
@inline(__always) func euclideousFillLitDrum(_ set: EuclideousFillDrumSet, _ index: Int) -> EuclideousFillDrumKind {
    var i = max(0, index)
    if set.contains(.third)  { if i == 0 { return .third };  i -= 1 }
    if set.contains(.second) { if i == 0 { return .second }; i -= 1 }
    return .main   // MAIN (or the only lit drum); the clamped index never overshoots a non-empty set
}

/// §2.3 (pure, allocation-free): which lit drum time-slot `k` plays. `drums` is the lit set (ordered THIRD, SECOND, MAIN);
/// `N` the region slot count; `isRhythmHit` whether this slot's forward step is a rhythm hit (GAPS); `nonHitIndex` the running
/// count of sounding NON-hit slots (GAPS, from 0 in time order); `shuffleR` ∈ [0,1) the per-slot SHUFFLE draw. `k` runs over EVERY
/// slot (sounding or not) for RUN. n == 1 ⇒ the one drum, every order. Canvas (all three lit, E(3,8), HITS ALL, N 8):
/// RUN 3 3 3 2 2 2 M M · ALT 3 2 M 3 2 M 3 2 · GAPS M 3 2 M 3 2 M 3 · STUTTER 3×8 (3 = THIRD = lit[0], M = MAIN = lit[n−1]).
func euclideousFillDrumPick(k: Int, N: Int, drums: EuclideousFillDrumSet, order: EuclideousFillDrumOrder,
                            isRhythmHit: Bool, nonHitIndex: Int, shuffleR: Double) -> EuclideousFillDrumKind {
    let n = euclideousFillLitCount(drums)
    guard n > 0 else { return .main }
    if n == 1 { return euclideousFillLitDrum(drums, 0) }
    switch order {
    case .run:     return euclideousFillLitDrum(drums, max(0, min(n - 1, N > 0 ? (k * n) / N : 0)))
    case .alt:     return euclideousFillLitDrum(drums, ((k % n) + n) % n)
    case .gaps:    return isRhythmHit ? euclideousFillLitDrum(drums, n - 1) : euclideousFillLitDrum(drums, ((nonHitIndex % (n - 1)) + (n - 1)) % (n - 1))
    case .shuffle: return euclideousFillLitDrum(drums, max(0, min(n - 1, Int(shuffleR * Double(n)))))
    case .stutter: return euclideousFillLitDrum(drums, 0)
    }
}

/// §2.3 SHUFFLE — the per-slot draw r ∈ [0,1) for a DRUM-lane fill, seeded from (lane, bar) and the slot. Deterministic and
/// repeats bar-to-bar for the same bar (so a located bar matches playing through). Its own salt — a clean per-slot draw rather
/// than reusing V2's Fisher–Yates internal sequence (reported, FILL · DRUMS §9.5).
@inline(__always) func euclideousFillDrumShuffleDraw(lane: Int, bar n: Int, slot s: Int) -> Double {
    var x = 0x243F6A8885A308D3 &* UInt64(bitPattern: Int64(lane &+ 1)) &+ (0x13198A2E03707344 &* UInt64(bitPattern: Int64(n))) &+ (0xA4093822299F31D0 &* UInt64(bitPattern: Int64(s &+ 1)))   // FILL-DRUM-SHUFFLE salt
    x = splitmix64Mix(x)
    return Double(x >> 11) * (1.0 / 9007199254740992.0)   // 53-bit mantissa → [0,1)
}
