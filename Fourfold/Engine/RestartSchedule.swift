//  RestartSchedule.swift — RESTART UNITS ferry (2026-11-04): the ONE pure schedule every restart consumer reads (Foundation only; built on the MAIN thread, read by the render thread — which never simulates, never allocates).
//
//  Restart beats can no longer be closed forms: a RHYTHM chain may count another lane's passes or riff completions, a MELODY chain bars, hits or another lane's passes, and WITH RHYTHM welds the two. So the beats come from a
//  deterministic simulation from beat 0 over the four lanes (§4), reduced to per-lane tables (§5): the rhythm restarts (beat, origin tick, cumulative passes and hits), the melody restarts, the riff completions, and — when the
//  joint state repeats at a bar line — one period to wrap round. Lanes are simulated per CONNECTED COMPONENT of the source graph (lanes outside it never read each other, so the result is identical to a joint sweep — and an
//  independent lane keeps its own short period). Engine conventions are reproduced exactly: a restart's origin TICK is `euclideousOriginTick` (floor, no ε); hit counts follow `euclideousChainHitsBefore`'s convention
//  (`cumulative at the segment's origin tick + pattern hits since it`); a pass is counted `ceil(length / lap − ε)` to a segment; comparisons use ε 1e-9 only where the closed forms do.

import Foundation

private let schedEps = 1e-9

/// A schedule beat on the lane's tick grid: floor with ε (in ticks). A restart that falls exactly on a tick start is a float product (`(t + 1) × sub`, `rhythmBeat + j × lap`) that can land a hair BELOW the integer for a triplet step; a plain floor then puts the origin one tick early
/// and the new pass enters at its second step, swallowing the downbeat (adversarial review 2026-11-04). Used for every beat the schedule hands out; the closed forms (a pre-feature lane) keep their own floor, so old sound is untouched.
@inline(__always) func euclideousScheduleTick(_ beat: Double, sub: Double) -> Int64 {
    guard sub > 0, beat.isFinite else { return 0 }
    return Int64(((beat / sub) + schedEps).rounded(.down))
}

// MARK: - RESETS V3 (2026-11-24) §1.2 — the ALL reset's restart beats, a closed form
//
// ALL is a document-level chain of host-bar counts starting at the transport origin (beat 0 = bar 1's line). Link 1 lasts its
// count of bars, then link 2, …; after the last link it starts over. Each link's END is an ALL restart, on a host bar line. So the
// restart points are the chain's CUMULATIVE SUMS (in bars), repeating with period = the chain's total bars. E.g. [4] → bars 4,8,12…
// (beats 16,32,48 at 4/4); [2,1] → bars 2,3,5,6,8,9… (bar lines 3,4,6,7,9,10…). Empty ⇒ no ALL. Pure; the sim folds these in (§1.7)
// and the chord-grid insulation subtracts their count (§1.6).

/// Total bars in one ALL cycle (0 ⇒ no ALL).
@inline(__always) func euclideousAllTotalBars(_ chain: [UInt8]) -> Int { chain.reduce(0) { $0 + Int($1) } }

/// Is `beat` an ALL restart — a host bar line whose bar count from the origin is a cumulative sum of the chain? Empty chain / beat 0 ⇒ false.
func euclideousAllRestartIsAt(beat: Double, barBeats: Double, chain: [UInt8]) -> Bool {
    let total = euclideousAllTotalBars(chain)
    guard total > 0, barBeats > 0, beat > schedEps else { return false }
    let barsF = beat / barBeats, bar = barsF.rounded()
    guard abs(barsF - bar) < 1e-6, bar >= 1 else { return false }            // a host bar line only
    let within = (Int(bar) % total + total) % total                          // 0 = a full-period boundary (also a restart)
    if within == 0 { return true }
    var acc = 0
    for c in chain { acc += Int(c); if acc == within { return true }; if acc > within { break } }
    return false
}

/// How many ALL restarts fell in (0, beat] (§6.2 oracle). Used to insulate the chord grid (§1.6): subtract this from the schedule's restart count.
func euclideousAllRestartCount(atOrBefore beat: Double, barBeats: Double, chain: [UInt8]) -> Int64 {
    let total = euclideousAllTotalBars(chain)
    guard total > 0, barBeats > 0, beat > schedEps else { return 0 }
    let bars = Int((beat / barBeats) + 1e-6)                                  // whole host bars elapsed (floor with ε)
    var count = Int64(bars / total) * Int64(chain.count)                      // each whole period has `chain.count` restarts
    let rem = bars % total
    var acc = 0
    for c in chain { acc += Int(c); if acc <= rem { count += 1 } else { break } }
    return count
}

/// The latest ALL restart at or before `beat` (0 if none yet / no ALL) — the start of ALL's CURRENT link, for the tile's shared span (§2.4).
func euclideousAllRestartAtOrBefore(beat: Double, barBeats: Double, chain: [UInt8]) -> Double {
    let total = euclideousAllTotalBars(chain)
    guard total > 0, barBeats > 0, beat > schedEps else { return 0 }
    var offsets: [Int] = []; var acc = 0
    for c in chain { acc += Int(c); offsets.append(acc) }
    let bars = (beat / barBeats) + 1e-6
    let n0 = Int((bars / Double(total)).rounded(.down))
    var best = 0.0
    for n in [n0 - 1, n0, n0 + 1] where n >= 0 {
        for off in offsets {
            let b = Double(n * total + off) * barBeats
            if b <= beat + 1e-6 && b > best { best = b }
        }
    }
    return best
}

/// DRUM RIFF (ferry 2026-12-05) §2.3: the latest ALL restart at or before `beat`, ALLOCATION-FREE (no `offsets` array) so it
/// is safe to call per hit on the render thread — the drum riff re-anchors here. Same result as `euclideousAllRestartAtOrBefore`
/// for a host-bar-line `beat` (iterates the chain inline like `euclideousAllRestartCount`). Empty chain / beat ≤ 0 ⇒ 0.
func euclideousAllRestartAtOrBeforeNoAlloc(beat: Double, barBeats: Double, chain: [UInt8]) -> Double {
    let total = euclideousAllTotalBars(chain)
    guard total > 0, barBeats > 0, beat > schedEps else { return 0 }
    let bars = Int((beat / barBeats) + 1e-6)                  // whole host bars elapsed
    let periods = bars / total
    let rem = bars % total
    var bestOff = 0                                           // 0 = the period boundary (also a restart)
    var acc = 0
    for c in chain { acc += Int(c); if acc <= rem { bestOff = acc } else { break } }
    return Double(periods * total + bestOff) * barBeats
}

/// The next ALL restart strictly after `beat` (nil ⇒ no ALL).
func euclideousNextAllRestart(after beat: Double, barBeats: Double, chain: [UInt8]) -> Double? {
    let total = euclideousAllTotalBars(chain)
    guard total > 0, barBeats > 0 else { return nil }
    var offsets: [Int] = []; var acc = 0
    for c in chain { acc += Int(c); offsets.append(acc) }                     // ascending cumulative sums within a period
    let x = max(0, beat / barBeats)
    let n0 = Int((x / Double(total)).rounded(.down))
    for n in [n0, n0 + 1] {
        for off in offsets {
            let b = Double(n * total + off) * barBeats
            if b > beat + schedEps { return b }
        }
    }
    return nil
}

/// SCENES (2026-12-17) §2.6 — the anchor every reader of the ALL chain counts from: the latest ALL restart at or before `beat`, or the stored start point if that is later. With a start point ALL counts its bars from the host bar line at or before it,
/// so its resets stay on bar lines. No start point ⇒ `euclideousAllRestartAtOrBefore`, unchanged. Allocation-free.
@inline(__always) func euclideousAllAnchor(beat: Double, barBeats: Double, chain: [UInt8], start: Double) -> Double {
    guard start > 0, barBeats > 0, beat >= start - schedEps else { return euclideousAllRestartAtOrBeforeNoAlloc(beat: beat, barBeats: barBeats, chain: chain) }
    let bar0 = fourfoldSceneStartBar(start, barBeats: barBeats) * barBeats
    return max(start, bar0 + euclideousAllRestartAtOrBeforeNoAlloc(beat: beat - bar0, barBeats: barBeats, chain: chain))
}
/// The host bar the start point lies in (0-based): a start ON a line is that line's bar.
@inline(__always) func fourfoldSceneStartBar(_ start: Double, barBeats: Double) -> Double { start > 0 && barBeats > 0 ? (start / barBeats + schedEps).rounded(.down) : 0 }
/// Amendment 3 — the phrase RESTART counts in: host bars, from where the host started. Fixed (no setting yet).
let fourfoldScenePhraseBars = 4.0
/// Amendment 1 §1.1, amendment 3 — RESTART's start point: the host PHRASE line (every `fourfoldScenePhraseBars` bars from the host's start) at or before the beat the scene lands on, so a pattern longer than a bar sits where the
/// phrase is and not where the tap fell (0 in the first phrase, where counting from the start is what every lane does anyway).
func fourfoldSceneStartBeat(landing: Double, barBeats: Double) -> Double {
    let phrase = max(0, barBeats) * fourfoldScenePhraseBars
    return landing > 0 && phrase > 0 ? (landing / phrase + schedEps).rounded(.down) * phrase : 0
}

// MARK: - the inputs (Hashable: the memo key)

struct EuclideousScheduleLaneInput: Hashable {
    var sub: Double
    /// Is the pattern's tick `raw` (0 ..< cycleLen) a hit — already read through the lane's direction (and tick-space timing layout), exactly as the engine reads it.
    var rawHit: [Bool]
    /// One full riff cycle in the riff ordinal's units (hits under ADV HIT, ticks under ADV STEP): the walk's period × ADVANCE EVERY.
    var riffCycle: Int64 = 1
    var advanceStep = false
    var rhythmLinks: [UInt8] = []
    var rhythmUnit: EuclideousRhythmRestartUnit = .bar
    var rhythmSource = 0
    var melodyLinks: [UInt8] = []
    var melodyUnit: EuclideousMelodyRestartUnit = .pass
    var melodySource = 0
    var withRhythm = false
    /// RESETS IN DRUM MODE (2026-12-11): a DRUM lane's second-drum pick rule when it counts MISSES / PASSES (a count that restarts with the pattern) —
    /// the schedule then precomputes the picks per rhythm segment (`rPicks`), so the kit phrase can be counted across rhythm restarts. nil otherwise.
    var pickShape: EuclideousDrumPickShape? = nil
    var cycleLen: Int { max(1, rawHit.count) }
    var lapBeats: Double { Double(cycleLen) * sub }
    var rhythmChain: EuclideousRestartChain { .from(rhythmLinks, hit: false) }
    var melodyChain: EuclideousRestartChain { .from(melodyLinks, hit: melodyUnit == .hit) }
    var rhythmActive: Bool { !rhythmLinks.isEmpty }
    var melodyActive: Bool { !melodyLinks.isEmpty }
    /// Does this lane's melody ever restart (a chain, or WITH RHYTHM — which restarts it at every loop of the lane, whether or not the rhythm chain is active)?
    var melodyRestarts: Bool { melodyActive || withRhythm }
    /// Can the closed forms express this lane's restarts (RHYTHM BAR, MELODY own PASS, no WITH RHYTHM — every setting that existed before the ferry)? `ownLane` is the lane's own index.
    func closedFormExpressible(ownLane: Int) -> Bool {
        (!rhythmActive || rhythmUnit == .bar) && (!melodyActive || (melodyUnit == .pass && melodySource == ownLane)) && !withRhythm
    }
    /// The lane this lane reads through its RHYTHM chain / MELODY chain (nil = none).
    var rhythmReads: Int? { rhythmActive && rhythmUnit != .bar ? rhythmSource : nil }
    var melodyReads: Int? { melodyActive && melodyUnit == .pass ? melodySource : nil }
}
struct EuclideousScheduleInputs: Hashable {
    var lanes: [EuclideousScheduleLaneInput]
    var barBeats: Double
    /// RESETS V3 §1.1/§1.7: the document-level ALL reset (host-bar counts). Empty ⇒ no ALL — then the schedule is built exactly as before (byte-identical). Part of the memo key, so a change rebuilds. (The sim folds it in; see `EuclideousScheduleSim`.)
    var allChain: [UInt8] = []
    /// SCENES §2.6: the stored start point in beats (0 = none). It is one extra ALL reset at that beat with nothing before it: every lane starts at its first step at or after it, with every count at zero; chains that count bars count from the host bar line at or before it.
    var startBeat: Double = 0
    /// Bit i: a chord grid counts lane i's RIFF completions (ADVANCE / RESTART RIFF), so the lane is simulated even when nothing in it restarts. 0 for the lanes' own schedule.
    var riffLanes: UInt8 = 0
}

/// A lane's input from the lines: the pattern the engine ACTUALLY plays (a COPY / FILL follower reads the source's, in tick space when it has timing), its riff cycle, and its restart settings (a borrowing lane reads the SOURCE's
/// chains with its own lap, as `Router.runEuclidLine` does — the donor's own-lane references become the follower's own).
func euclideousScheduleLaneInput(lane: Int, lines: [EuclidLine], defaultRateBeats: Double, riffColumns: Int) -> EuclideousScheduleLaneInput? {
    guard lane >= 0, lane < lines.count, let eff = euclideousEffectiveHitPattern(lane: lane, lines: lines, defaultRateBeats: defaultRateBeats) else { return nil }
    let L = lines[lane]
    var buf = eff.buf, n = eff.lap
    var dir = eff.followsPartner ? EuclidDir.fwd : L.directionResolved
    if eff.hasTiming {
        var tc = [Bool](repeating: false, count: 32), td = [Double](repeating: 0, count: 32)
        let cl = euclideousHitLayoutInto(cells: eff.buf, micro: eff.micro, fraction: eff.fraction, n: eff.lap, dir: dir, outCells: &tc, outDelay: &td)
        buf = Array(tc[0..<cl]); n = cl; dir = .fwd
    }
    let cycleLen = euclidCycleLen(dir, n: n)
    var raw = [Bool](repeating: false, count: cycleLen)
    for r in 0..<cycleLen { let i = euclidReadIndex(r, n: n, dir: dir); raw[r] = i >= 0 && i < buf.count ? buf[i] : false }
    let length = riffColumns == 8 ? L.riffLengthResolved : L.riffLengthResolved(columns: riffColumns)
    let period = euclideousFXWalkPeriod(dir: L.euclideousRiffDirResolved, length: length, stride: L.riffStrideResolved)
    var inp = EuclideousScheduleLaneInput(sub: max(1e-6, eff.rateBeats), rawHit: raw, riffCycle: Int64(max(1, period)) * Int64(max(1, L.riffAdvanceEveryResolved)), advanceStep: L.riffAdvanceStepResolved)
    if L.laneModeResolved == .drum, L.swapCountResolved != .hits { inp.pickShape = euclideousDrumPickShape(L) }   // RESETS IN DRUM MODE: the segment pick table
    // restart settings: the donor's under COPY / FILL
    let donorIdx = eff.followsPartner ? (euclideousRhythmBorrowPartner(lane: lane, lines: lines) ?? lane) : lane
    let donor = lines[donorIdx]
    guard donor.usesRestartChains else { return inp }
    let s = euclideousRestartSettings(line: donor, lane: donorIdx)
    func lanewise(_ v: Int) -> Int { v == donorIdx ? lane : v }   // the donor's references to itself are the follower's own
    if s.rhythmActive {
        let src = lanewise(s.rhythmSource)
        let valid = src >= 0 && src < min(4, lines.count) && !(s.rhythmUnit == .pass && src == lane)
        if valid { inp.rhythmLinks = s.rhythm.links; inp.rhythmUnit = s.rhythmUnit; inp.rhythmSource = src }
    }
    if s.melodyActive {
        let src = lanewise(s.melodySource)
        if src >= 0 && src < min(4, lines.count) { inp.melodyLinks = s.melody.links; inp.melodyUnit = s.melodyUnit; inp.melodySource = src }
    }
    inp.withRhythm = s.withRhythm   // RESTART UNITS FIX 1: WITH RHYTHM follows the lane's LOOP (its rhythm restarts when the chain is active, else its pass starts), so it no longer needs the rhythm chain
    return inp
}
func euclideousScheduleInputs(lines: [EuclidLine], barBeats: Double, defaultRateBeats: Double, riffColumns: Int, allChain: [UInt8] = [], startBeat: Double = 0, riffLanes: UInt8 = 0) -> EuclideousScheduleInputs {
    var out: [EuclideousScheduleLaneInput] = []
    for i in 0..<min(4, lines.count) {
        out.append(euclideousScheduleLaneInput(lane: i, lines: lines, defaultRateBeats: defaultRateBeats, riffColumns: riffColumns)
                   ?? EuclideousScheduleLaneInput(sub: max(1e-6, defaultRateBeats), rawHit: [false, false]))
    }
    return EuclideousScheduleInputs(lanes: out, barBeats: max(1e-6, barBeats), allChain: allChain, startBeat: max(0, startBeat), riffLanes: riffLanes)
}
/// Lanes whose restarts the simulation cannot own: a lane engaged in an ANSWER cycle or trade plays a DIFFERENT effective line in phase B (a runtime latch no pure simulation has), so the Router keeps the closed forms for it.
func euclideousScheduleEngagedLanes(lines: [EuclidLine]) -> UInt8 {
    var m: UInt8 = 0
    let n = min(4, lines.count)
    for i in 0..<n {
        let l = lines[i]
        if euclideousAnswerHasCycle(l) { m |= UInt8(1) << UInt8(i) }
        if l.answerTradeOnResolved {
            m |= UInt8(1) << UInt8(i)
            let w = l.answerTradeWithResolved(ownLane: i)
            if w >= 0 && w < n { m |= UInt8(1) << UInt8(w) }
        }
    }
    for i in 0..<n where m & (UInt8(1) << UInt8(i)) != 0 {
        if let p = euclideousAnswerPairPartner(lane: i, lines: lines), p >= 0, p < n { m |= UInt8(1) << UInt8(p) }
    }
    return m
}

// MARK: - one lane's tables

/// Immutable, built on the main thread. Arrays are sorted by beat; index 0 of the restart tables is beat 0 (a restart of both chains of every lane). When `period > 0` the tables hold the prefix and exactly ONE period
/// (restarts with beat < prefixEnd + period): everything later is the period repeated, with the per-period increments.
final class EuclideousLaneScheduleData {
    let sub: Double, cycleLen: Int, lapBeats: Double, barBeats: Double
    let cycleHits: Int64
    let rawHit: [Bool]
    /// A lane whose RHYTHM chain counts bars (or has none) counts its hits with the closed form `euclideousChainHitsBefore` — which models the cycle as a FIXED number of ticks, so for a rate whose bar is not a whole number of steps (a dotted
    /// 1/8 against a 4-beat bar) it drifts from the restarts' true ticks; the engine has always played that count, so the schedule reproduces it. A lane counting another lane's passes or riffs has no closed form: it counts true hits.
    let hitsViaClosedForm: Bool
    let closedRhythm: EuclideousRestartChain
    /// RESETS IN DRUM MODE (2026-12-11): rPicks[i] = the DRUM lane's second-drum picks (MISSES / PASSES, segment-local) before rhythm restart i; dPicks = one
    /// period's. Empty when the lane has no pick shape (`EuclideousScheduleLaneInput.pickShape`).
    let rPicks: [Int64]
    let dPicks: Int64
    /// prefix[r] = pattern hits among raws 0 ..< r (r ≤ cycleLen).
    let prefix: [Int32]
    let riffCycle: Int64
    let advanceStep: Bool
    // rhythm restarts
    let rBeat: [Double], rTick: [Int64], rPass: [Int64], rHits: [Int64]
    // melody restarts
    let mBeat: [Double], mTick: [Int64], mHits: [Int64]
    // riff completions (after beat 0)
    let fBeat: [Double]
    // the periodic wrap
    let prefixEnd: Double, period: Double
    let dPass: Int64, dHits: Int64, dTick: Int64, dRiff: Int64
    let rPeriodStart: Int, mPeriodStart: Int, fPeriodStart: Int
    /// Non-periodic: the tables are complete for beats below this (the main thread extends it ahead of the playhead); periodic: +∞.
    let coveredUntil: Double
    let rhythmRestarts: Bool, melodyRestarts: Bool, melodyEveryPass: Bool
    /// The lane's LOOPS are its rhythm restarts (its own chain, or ALL). Under a SCENES start point alone the lane only has an origin (`rhythmRestarts` is true, so the readers use the table): its loops are still its passes, counted from there.
    let loopsAreRestarts: Bool
    /// Can the closed-form reference functions express this lane's restarts (RHYTHM BAR, MELODY own PASS, no WITH RHYTHM)? Anything else only the schedule knows.
    let closedFormExpressible: Bool
    let id: Int

    private static var nextId = 0
    private static let idLock = NSLock()
    init(sub: Double, cycleLen: Int, barBeats: Double, rawHit: [Bool], riffCycle: Int64, advanceStep: Bool,
         rBeat: [Double], rTick: [Int64], rPass: [Int64], rHits: [Int64], mBeat: [Double], mTick: [Int64], mHits: [Int64], fBeat: [Double],
         prefixEnd: Double, period: Double, dPass: Int64, dHits: Int64, dTick: Int64, dRiff: Int64, rPeriodStart: Int, mPeriodStart: Int, fPeriodStart: Int,
         coveredUntil: Double, rhythmRestarts: Bool, melodyRestarts: Bool, melodyEveryPass: Bool, closedFormExpressible: Bool = true, hitsViaClosedForm: Bool = true, closedRhythm: EuclideousRestartChain = .free,
         pickShape: EuclideousDrumPickShape? = nil, loopsAreRestarts: Bool? = nil) {
        self.loopsAreRestarts = loopsAreRestarts ?? rhythmRestarts
        self.sub = sub; self.cycleLen = cycleLen; self.lapBeats = Double(cycleLen) * sub; self.barBeats = barBeats
        var pre = [Int32](repeating: 0, count: cycleLen + 1)
        for r in 0..<cycleLen { pre[r + 1] = pre[r] + (r < rawHit.count && rawHit[r] ? 1 : 0) }
        self.prefix = pre; self.cycleHits = Int64(pre[cycleLen]); self.rawHit = rawHit
        self.hitsViaClosedForm = hitsViaClosedForm; self.closedRhythm = closedRhythm
        self.riffCycle = max(1, riffCycle); self.advanceStep = advanceStep
        self.rBeat = rBeat; self.rTick = rTick; self.rPass = rPass; self.rHits = rHits
        self.mBeat = mBeat; self.mTick = mTick; self.mHits = mHits; self.fBeat = fBeat
        self.prefixEnd = prefixEnd; self.period = period
        self.dPass = dPass; self.dHits = dHits; self.dTick = dTick; self.dRiff = dRiff
        self.rPeriodStart = rPeriodStart; self.mPeriodStart = mPeriodStart; self.fPeriodStart = fPeriodStart
        self.coveredUntil = coveredUntil
        self.rhythmRestarts = rhythmRestarts; self.melodyRestarts = melodyRestarts; self.melodyEveryPass = melodyEveryPass; self.closedFormExpressible = closedFormExpressible
        // RESETS IN DRUM MODE: the per-segment pick table, from the pattern as the engine reads it (rawHit = already through the direction ⇒ n = cycleLen, .fwd)
        if let k = pickShape, k.count != .hits, !rTick.isEmpty {
            let cl = max(1, rawHit.count)
            func g(_ len: Int64) -> Int64 { euclideousDrumSegmentPicks(len: len, shape: k, buf: rawHit, n: cl, dir: .fwd, cycleLen: cl) }
            var cum = [Int64](repeating: 0, count: rTick.count)
            for i in 1..<rTick.count { cum[i] = cum[i - 1] + g(rTick[i] - rTick[i - 1]) }
            var d: Int64 = 0
            if period > 0, dTick > 0, rPeriodStart < rTick.count {
                let last = rTick.count - 1
                d = cum[last] - cum[rPeriodStart] + g(rTick[rPeriodStart] + dTick - rTick[last])
            }
            self.rPicks = cum; self.dPicks = d
        } else { self.rPicks = []; self.dPicks = 0 }
        EuclideousLaneScheduleData.idLock.lock(); EuclideousLaneScheduleData.nextId += 1; self.id = EuclideousLaneScheduleData.nextId; EuclideousLaneScheduleData.idLock.unlock()
    }
    /// Pattern hits in the first `m` ticks of the cyclic pattern (any integer `m`).
    @inline(__always) func pat(_ m: Int64) -> Int64 {
        let cl = Int64(cycleLen)
        let q = floorDiv(m, cl)
        return q * cycleHits + Int64(prefix[Int(m - q * cl)])
    }
}

/// A restart record as the readers hand it back (already shifted into the periodic extension).
struct EuclideousRestartRecord: Equatable {
    var beat: Double
    var tick: Int64
    var pass: Int64
    var hits: Int64
}

struct EuclideousLaneSchedule: Equatable {
    let data: EuclideousLaneScheduleData
    static func == (a: EuclideousLaneSchedule, b: EuclideousLaneSchedule) -> Bool { a.data === b.data }
    /// BUG HUNT 2026-12-12: which schedule object this is, as a plain value (a memo keys on it together with the owning box's serial — it holds no reference).
    var identity: ObjectIdentifier { ObjectIdentifier(data) }

    var rhythmRestarts: Bool { data.rhythmRestarts }
    var melodyRestarts: Bool { data.melodyRestarts }
    var melodyEveryPass: Bool { data.melodyEveryPass }
    /// Does the table answer for `beat`? (A non-periodic window ends; a periodic one is unbounded.)
    func covers(_ beat: Double) -> Bool { data.period > 0 || beat < data.coveredUntil - schedEps }

    // ── the periodic tables: the prefix holds every restart with beat ≤ prefixEnd (b_j); the period part (from `periodStart`) holds those in (b_j, b_k] — RIGHT-closed, because the state at b_j is the state AFTER that instant's events, so the
    //    restart AT b_j (beat 0's implicit one included) is the past, and the restart at b_k is the first of the next repetition's mirror image.
    private func pred(_ beats: [Double], periodStart: Int, x: Double, tol: Double) -> (Int, Int64)? {
        guard !beats.isEmpty, x.isFinite else { return nil }
        func last(atOrBelow v: Double, from lo: Int) -> Int? {
            var a = lo, b = beats.count
            while a < b { let mid = (a + b) / 2; if beats[mid] <= v + tol { a = mid + 1 } else { b = mid } }
            return a > lo ? a - 1 : nil
        }
        let p = data.period
        if p <= 0 || x <= data.prefixEnd + p + tol { return last(atOrBelow: x, from: 0).map { ($0, 0) } }
        let kd = ((x - (data.prefixEnd + p) - tol) / p).rounded(.up)
        let k = Int64(kd), xr = x - kd * p
        if let i = last(atOrBelow: xr, from: periodStart) { return (i, k) }             // inside this repetition
        if periodStart < beats.count { return (beats.count - 1, k - 1) }                // the previous repetition's last
        return last(atOrBelow: xr, from: 0).map { ($0, 0) }                             // the period holds none: the prefix's last stays
    }
    private func succ(_ beats: [Double], periodStart: Int, after x: Double, tol: Double) -> Double? {
        guard !beats.isEmpty, x.isFinite else { return nil }
        func first(after v: Double, from lo: Int) -> Int? {
            var a = lo, b = beats.count
            while a < b { let mid = (a + b) / 2; if beats[mid] <= v + tol { a = mid + 1 } else { b = mid } }
            return a < beats.count ? a : nil
        }
        let p = data.period
        if let i = first(after: x, from: 0) { return beats[i] }                        // anything left in the table
        guard p > 0, periodStart < beats.count else { return nil }
        let end = data.prefixEnd + p
        let kd = x <= end + tol ? 0.0 : ((x - end - tol) / p).rounded(.up)
        let xr = x - kd * p
        if let i = first(after: xr, from: periodStart) { return beats[i] + kd * p }
        return beats[periodStart] + (kd + 1) * p
    }

    // ── the readers (§5.1)
    func rhythmRecord(atOrBefore beat: Double) -> EuclideousRestartRecord {
        guard let (i, k) = pred(data.rBeat, periodStart: data.rPeriodStart, x: beat, tol: 1e-9) else { return EuclideousRestartRecord(beat: data.rBeat.first ?? 0, tick: data.rTick.first ?? 0, pass: 0, hits: 0) }   // before the first record: the start itself (beat 0, or the SCENES start point)
        return EuclideousRestartRecord(beat: data.rBeat[i] + Double(k) * data.period, tick: data.rTick[i] + k * data.dTick, pass: data.rPass[i] + k * data.dPass, hits: data.rHits[i] + k * data.dHits)
    }
    func nextRhythmRestart(after beat: Double) -> Double? { succ(data.rBeat, periodStart: data.rPeriodStart, after: beat, tol: 1e-9) }
    func melodyRecord(atOrBefore beat: Double) -> EuclideousRestartRecord {
        guard let (i, k) = pred(data.mBeat, periodStart: data.mPeriodStart, x: beat, tol: 1e-9) else { return EuclideousRestartRecord(beat: data.mBeat.first ?? 0, tick: data.mTick.first ?? 0, pass: 0, hits: 0) }
        let tick = data.mTick[i] + k * data.dTick
        return EuclideousRestartRecord(beat: data.mBeat[i] + Double(k) * data.period, tick: tick, pass: 0, hits: hitsBefore(tick: tick))   // hits as the lane counts them (the closed form's drift included)
    }
    func nextMelodyRestart(after beat: Double) -> Double? { succ(data.mBeat, periodStart: data.mPeriodStart, after: beat, tol: 1e-9) }
    /// §1.5 / `euclideousPassIndex`: with no rhythm restart the plain `floor(beat / lap)` (no ε — the FREE closed form); otherwise the segment's cumulative passes plus whole laps since its restart.
    func passIndex(beat: Double) -> Int64 {
        guard data.lapBeats > 0, beat.isFinite else { return 0 }
        if !data.rhythmRestarts { return Int64((beat / data.lapBeats).rounded(.down)) }
        let r = rhythmRecord(atOrBefore: beat)
        return r.pass + Int64(((beat - r.beat + schedEps) / data.lapBeats).rounded(.down))
    }
    /// §1.5 / `euclideousPassStart`: the beat pass `q` starts at.
    func passStart(_ q: Int64) -> Double {
        guard data.lapBeats > 0 else { return 0 }
        if !data.rhythmRestarts { return Double(q) * data.lapBeats }
        let n = data.rBeat.count
        var k: Int64 = 0
        var qr = q
        if data.period > 0, data.dPass > 0, data.rPeriodStart < n {
            let firstPass = data.rPass[data.rPeriodStart]
            if q >= firstPass + data.dPass { k = floorDiv(q - firstPass, data.dPass); qr = q - k * data.dPass }   // reduce by whole periods
        }
        var lo = 0, hi = n
        while lo < hi { let mid = (lo + hi) / 2; if data.rPass[mid] <= qr { lo = mid + 1 } else { hi = mid } }
        let i = max(0, lo - 1)
        return data.rBeat[i] + Double(k) * data.period + Double(qr - data.rPass[i]) * data.lapBeats
    }
    /// `euclideousChainHitsBefore`'s convention: cumulative hits at the last rhythm restart whose ORIGIN TICK ≤ `m`, plus the pattern hits since that tick.
    func hitsBefore(tick m: Int64) -> Int64 {
        if data.hitsViaClosedForm {
            return euclideousChainHitsBefore(m, rhythm: data.closedRhythm, barBeats: data.barBeats, sub: data.sub, buf: data.rawHit, n: data.cycleLen, dir: .fwd, cycleLen: data.cycleLen, cycleHits: Int(data.cycleHits))
        }
        let n = data.rTick.count
        guard n > 0 else { return data.pat(m) }
        var k: Int64 = 0
        var mr = m
        if data.period > 0, data.dTick > 0, data.rPeriodStart < n {
            let first = data.rTick[data.rPeriodStart]
            if m >= first + data.dTick { k = floorDiv(m - first, data.dTick); mr = m - k * data.dTick }   // reduce by whole periods
        }
        var lo = 0, hi = n
        while lo < hi { let mid = (lo + hi) / 2; if data.rTick[mid] <= mr { lo = mid + 1 } else { hi = mid } }
        guard lo > 0 else { return data.pat(m) }
        let i = lo - 1
        return data.rHits[i] + k * data.dHits + data.pat(mr - data.rTick[i])
    }
    /// RESETS IN DRUM MODE (2026-12-11): Σ over the rhythm segments before tick `m` of g(segment length) + g(the segment in progress) — `hitsBefore`'s shape
    /// (whole periods reduced, then a binary search). Reads the precomputed `rPicks` when the lane has them; else sums `g` over the table (same result).
    func segmentSumBefore(tick m: Int64, g: (Int64) -> Int64) -> Int64 {
        let n = data.rTick.count
        guard n > 0, m > 0 else { return g(max(0, m)) }
        let table = data.rPicks.count == n
        var k: Int64 = 0, mr = m, dSum: Int64 = 0
        if data.period > 0, data.dTick > 0, data.rPeriodStart < n {
            let first = data.rTick[data.rPeriodStart]
            if m >= first + data.dTick {
                k = floorDiv(m - first, data.dTick); mr = m - k * data.dTick
                if table { dSum = data.dPicks } else {
                    var j = data.rPeriodStart
                    while j < n - 1 { dSum += g(data.rTick[j + 1] - data.rTick[j]); j += 1 }
                    dSum += g(first + data.dTick - data.rTick[n - 1])
                }
            }
        }
        var lo = 0, hi = n
        while lo < hi { let mid = (lo + hi) / 2; if data.rTick[mid] <= mr { lo = mid + 1 } else { hi = mid } }
        guard lo > 0 else { return g(max(0, mr)) + k * dSum }
        let i = lo - 1
        var before: Int64 = 0
        if table { before = data.rPicks[i] } else { var j = 0; while j < i { before += g(data.rTick[j + 1] - data.rTick[j]); j += 1 } }
        return before + k * dSum + g(mr - data.rTick[i])
    }
    /// How many riff completions (natural and restarted) happened strictly before `beat`.
    func riffCompletions(before beat: Double) -> Int64 {
        let f = data.fBeat
        guard !f.isEmpty, beat.isFinite else { return 0 }
        let p = data.period
        var kd = 0.0
        var xr = beat
        if p > 0, beat > data.prefixEnd + p + schedEps {
            kd = ((beat - (data.prefixEnd + p) - schedEps) / p).rounded(.up)
            xr = beat - kd * p
        }
        var lo = 0, hi = f.count
        while lo < hi { let mid = (lo + hi) / 2; if f[mid] < xr - schedEps { lo = mid + 1 } else { hi = mid } }
        return Int64(lo) + Int64(kd) * data.dRiff
    }
    /// The riff ordinal count at a tick (ADV HIT: hits since the melody origin; ADV STEP: ticks) — what `advOrd + 1` is at that tick.
    func riffCount(upToTick u: Int64, melodyRecord m: EuclideousRestartRecord) -> Int64 {
        data.advanceStep ? u - m.tick : hitsBefore(tick: u) - m.hits
    }

    // ── CHORDS PAGE ferry (2026-11-04) §3.6: cumulative count + k-th-event beat for RHYTHM RESTARTS and RIFF
    //    COMPLETIONS, so `chordColumn` can advance/restart a chord grid on a lane's loops or riffs with a binary
    //    search (no event loop, no allocation). They mirror `riffCompletions` / `passStart`'s own periodic wrap —
    //    the period part holds one repetition and each whole period adds `count − periodStart` events. Verified
    //    against a brute-force walk of `nextRhythmRestart` / the completion list in `RestartScheduleTests`.

    /// How many rhythm restarts happened at or before `beat` (beat 0's implicit restart INCLUDED, so the count at
    /// beat 0 is 1). The number of restart LOOP events in (0, beat] is therefore `rhythmRestartCount(..beat) − 1`.
    func rhythmRestartCount(atOrBefore beat: Double) -> Int64 {
        let rb = data.rBeat
        guard !rb.isEmpty else { return 0 }
        let p = data.period
        var kd = 0.0, xr = beat
        if p > 0, beat > data.prefixEnd + p + schedEps {
            kd = ((beat - (data.prefixEnd + p) - schedEps) / p).rounded(.up)
            xr = beat - kd * p
        }
        var lo = 0, hi = rb.count
        while lo < hi { let mid = (lo + hi) / 2; if rb[mid] <= xr + schedEps { lo = mid + 1 } else { hi = mid } }
        let perPeriod = Int64(rb.count - data.rPeriodStart)
        return Int64(lo) + Int64(kd) * perPeriod
    }
    /// The beat of the `k`-th rhythm restart (0-indexed: restart 0 is beat 0, restart 1 is the first loop event).
    func rhythmRestartBeat(_ k: Int64) -> Double {
        let rb = data.rBeat
        guard !rb.isEmpty, k >= 0 else { return 0 }
        let rs = Int64(data.rPeriodStart), per = Int64(rb.count - data.rPeriodStart)
        if data.period > 0, per > 0, k >= rs {
            let into = k - rs
            return rb[Int(rs + into % per)] + Double(into / per) * data.period
        }
        return rb[Int(min(k, Int64(rb.count - 1)))]
    }
    /// How many riff completions happened at or before `beat` (INCLUSIVE — a completion AT `beat` counts, unlike
    /// `riffCompletions(before:)` which is strictly-before even with a +ε, its internal −schedEps cancelling it).
    /// §3.8: a RIFF advance takes effect at the completion's own beat, so `chordColumn` needs the inclusive count.
    func riffCompletionCount(atOrBefore beat: Double) -> Int64 {
        let f = data.fBeat
        guard !f.isEmpty else { return 0 }
        let p = data.period
        var kd = 0.0, xr = beat
        if p > 0, beat > data.prefixEnd + p + schedEps {
            kd = ((beat - (data.prefixEnd + p) - schedEps) / p).rounded(.up)
            xr = beat - kd * p
        }
        var lo = 0, hi = f.count
        while lo < hi { let mid = (lo + hi) / 2; if f[mid] <= xr + schedEps { lo = mid + 1 } else { hi = mid } }
        return Int64(lo) + Int64(kd) * data.dRiff
    }
    /// The beat of the `k`-th riff completion (0-indexed; completions start after beat 0, so k 0 is the first one).
    func riffCompletionBeat(_ k: Int64) -> Double {
        let f = data.fBeat
        guard !f.isEmpty, k >= 0 else { return 0 }
        let fs = Int64(data.fPeriodStart)
        if data.period > 0, data.dRiff > 0, k >= fs {
            let into = k - fs
            return f[Int(fs + into % data.dRiff)] + Double(into / data.dRiff) * data.period
        }
        return f[Int(min(k, Int64(f.count - 1)))]
    }
}

// MARK: - the loop rule (RESTART UNITS FIX 1, 2026-11-04)

/// THE rule for "is `b` (> 0) a loop of lane X", in one place: while X's rhythm chain is active its loops are its rhythm restarts (natural pass starts between restarts are no loop); otherwise they are its natural pass starts (RESTART UNITS 1.5). The simulation's WITH RHYTHM step
/// calls it with its live flags, and the schedule's readers (`isLoop`, `loopCount`, `loopBeat` below) are built on the same split — so the melody's WITH RHYTHM and the CHORDS PAGE's LOOP unit cannot disagree about what a loop is.
@inline(__always) func euclideousIsLoop(rhythmActive: Bool, rhythmRestartAtB: Bool, passStartAtB: Bool) -> Bool { rhythmActive ? rhythmRestartAtB : passStartAtB }

extension EuclideousLaneSchedule {
    /// Is `beat` a loop of this lane (§1.1)? Beat 0 is the start, not a loop. Answers `false` beyond a non-periodic window (the caller falls back as it does for every reader).
    func isLoop(at beat: Double) -> Bool {
        guard beat.isFinite, beat > loopOrigin + schedEps, covers(beat) else { return false }
        let restartAtB = data.loopsAreRestarts && abs(rhythmRecord(atOrBefore: beat).beat - beat) <= schedEps
        var passStartAtB = false
        if !data.loopsAreRestarts, data.lapBeats > 0 {
            let q = passIndex(beat: beat)
            passStartAtB = abs(passStart(q) - beat) <= schedEps || abs(passStart(q + 1) - beat) <= schedEps   // a start AT `beat` may floor to the pass before it by float noise
        }
        return euclideousIsLoop(rhythmActive: data.loopsAreRestarts, rhythmRestartAtB: restartAtB, passStartAtB: passStartAtB)
    }
    /// How many loops this lane has had in (0, beat] — a loop AT `beat` counts (ε 1e-9). Rhythm restarts (less beat 0's implicit one) while the chain is active, whole laps otherwise.
    func loopCount(atOrBefore beat: Double) -> Int64 {
        guard beat.isFinite else { return 0 }
        if data.loopsAreRestarts { return max(0, rhythmRestartCount(atOrBefore: beat) - 1) }
        guard data.lapBeats > 0 else { return 0 }
        return max(0, Int64(((beat - loopOrigin + schedEps) / data.lapBeats).rounded(.down)))
    }
    /// The beat of the `k`-th loop (k ≥ 1): the k-th rhythm restart while the chain is active, pass `k`'s start otherwise.
    func loopBeat(_ k: Int64) -> Double { data.loopsAreRestarts ? rhythmRestartBeat(k) : passStart(k) }
    /// Where the lane's loops are counted from: beat 0, or its origin under a start point.
    private var loopOrigin: Double { data.rBeat.first ?? 0 }
}

/// RESETS V2 draft 3 §3: a lane's RESOLVE period in host bars — `periodBars` = P, the bars after which the lane's own joint state AND the joint state of every lane it reads (transitively, DIRECTED) realign at a bar line and its timing
/// repeats; `prefixBars` = the bars before that periodic part begins; `found` = a period was seen within the 1024-bar search window (false ⇒ "no period within 1024 bars"). Computed from the same inputs as the schedule (per-lane sim over the
/// directed-reachable set), so it carries the memo for free.
struct EuclideousResolveInfo: Equatable { var found: Bool; var prefixBars: Int; var periodBars: Int
    static let none = EuclideousResolveInfo(found: false, prefixBars: 0, periodBars: 0) }

/// The four lanes' schedules plus what the Router needs to decide whether to read them.
final class EuclideousRestartScheduleSet {
    let lanes: [EuclideousLaneSchedule?]
    /// §3: per lane, its resolve period (directed-reachable joint period in host bars). Carried through `extended` unchanged (the 1024-bar search is independent of the table window).
    /// BUG HUNT 2026-12-12 — LAZY: the periods cost up to four more whole simulations per build, and every edit that changes a schedule input
    /// (each step of a drag on steps / hits / rate) paid for them on the main thread although nothing on the page reads them now. They are
    /// computed on first ask instead (same inputs ⇒ same answer), behind a lock; the render thread never asks.
    var resolve: [EuclideousResolveInfo] {
        resolveLock.lock(); defer { resolveLock.unlock() }
        if let r = resolveCache { return r }
        let r = euclideousBuildResolvePeriods(key, maxBars: resolveMaxBars); resolveCache = r; return r
    }
    private let resolveLock = NSLock()
    private var resolveCache: [EuclideousResolveInfo]?
    fileprivate var resolveMaxBars = 1024
    fileprivate var resolveIfComputed: [EuclideousResolveInfo]? { resolveLock.lock(); defer { resolveLock.unlock() }; return resolveCache }
    func resolveInfo(lane: Int) -> EuclideousResolveInfo { let r = resolve; return lane >= 0 && lane < r.count ? r[lane] : .none }
    let barBeats: Double
    /// Bit i: lane i is engaged in an ANSWER cycle / trade — the Router keeps the closed forms for it.
    let engagedMask: UInt8
    /// `engagedMask` widened to whole components: a lane that counts an engaged lane's passes or riffs would read that lane's STATIC document pattern, which the cycle swaps at runtime — so it keeps the closed forms too (adversarial review 2026-11-04).
    let detachedMask: UInt8
    let key: EuclideousScheduleInputs
    /// Which lanes the simulation had to run for (a component with a restart in it); the rest are trivially "no restarts".
    let simulatedMask: UInt8
    /// Did any component fail to find a period within its window (→ the main thread extends it ahead of the playhead)?
    let windowed: Bool
    /// The first beat every simulated lane's tables are complete for (+∞ when every one is periodic).
    let coveredUntil: Double
    fileprivate let components: [(lanes: [Int], sim: EuclideousScheduleSim?)]
    /// Per lane: the bits of every lane in its connected component (the lanes whose patterns its restarts can depend on).
    let componentMasks: [UInt8]
    func componentMask(lane: Int) -> UInt8 { lane >= 0 && lane < componentMasks.count ? componentMasks[lane] : UInt8(1) << UInt8(max(0, min(7, lane))) }
    fileprivate init(lanes: [EuclideousLaneSchedule?], resolve: [EuclideousResolveInfo]?, barBeats: Double, engagedMask: UInt8, key: EuclideousScheduleInputs, simulatedMask: UInt8, windowed: Bool, coveredUntil: Double,
                     components: [(lanes: [Int], sim: EuclideousScheduleSim?)]) {
        self.resolveCache = resolve
        var widened = engagedMask
        for c in components { let m = c.lanes.reduce(UInt8(0)) { $0 | (UInt8(1) << UInt8($1)) }; if m & engagedMask != 0 { widened |= m } }
        self.detachedMask = widened
        self.componentMasks = (0..<4).map { lane in components.first { $0.lanes.contains(lane) }.map { $0.lanes.reduce(UInt8(0)) { $0 | (UInt8(1) << UInt8($1)) } } ?? UInt8(1) << UInt8(lane) }
        self.lanes = lanes; self.barBeats = barBeats; self.engagedMask = engagedMask; self.key = key; self.simulatedMask = simulatedMask; self.windowed = windowed; self.coveredUntil = coveredUntil; self.components = components
    }
    func lane(_ i: Int) -> EuclideousLaneSchedule? { i >= 0 && i < lanes.count ? lanes[i] : nil }
    /// SCENES §2.6: lane `i`'s own origin under a stored start point (its first step at or after it), or nil without one.
    func sceneOrigin(lane i: Int) -> (beat: Double, tick: Int64)? {
        guard key.startBeat > 0, let d = lane(i)?.data, let b = d.rBeat.first, let t = d.rTick.first else { return nil }
        return (b, t)
    }
    /// §4.6: the same set with every non-periodic component simulated further, up to `bars` bar lines — what the main thread hands the Router as the playhead nears the end of the window. nil when nothing needs extending.
    func extended(untilBars bars: Int) -> EuclideousRestartScheduleSet? {
        guard windowed, coveredUntil < Double(bars) * barBeats else { return nil }
        for c in components { c.sim?.run(untilBars: bars) }
        let ext = euclideousAssembleScheduleSet(key, engagedMask: engagedMask, resolve: resolveIfComputed, components: components); ext.resolveMaxBars = resolveMaxBars; return ext   // §3: the resolve period is window-independent, carry it forward
    }
}

// MARK: - the simulation (§4)

final class EuclideousScheduleSim {
    struct StateKey: Hashable { var v: [Int64] }
    struct BarSnap { var pass: [Int64]; var hits: [Int64]; var tick: [Int64]; var riff: [Int]; var rCount: [Int]; var mCount: [Int] }
    private struct LaneState {
        var inp: EuclideousScheduleLaneInput
        var rChain: EuclideousRestartChain, mChain: EuclideousRestartChain
        var viaClosedForm: Bool, closedRhythm: EuclideousRestartChain
        var prefix: [Int32]
        var cycleHits: Int64
        var cl: Int64
        var nextTick: Int64 = 0
        var O: Int64 = 0, cumAtO: Int64 = 0, rhythmBeat = 0.0, cumPassAtRestart: Int64 = 0
        var M: Int64 = 0, hitsAtM: Int64 = 0
        var passJ: Int64 = 1                      // the next natural pass is `passJ` laps after the rhythm restart
        var nextPassBeat: Double
        var pendingRiff = Double.infinity
        var rhythmCount: Int64 = 0, melodyCount: Int64 = 0
        // RESTARTS EDITOR V2 §1: the melody chain's COUNT sequence is measured since the latest WITH RHYTHM restart, not from beat 0 — a WITH RHYTHM loop sends the chain to link 0, count 0, with its own beat the new origin (replaces RESTART UNITS 2.5 for WITH RHYTHM only; the
        // chain's own restarts and plain rhythm restarts still don't reset it). `melodyCountOrigin` (PASS/BAR) and `hitsAtCountOrigin` (HIT) hold that origin; the membership tests subtract them (§1.1/§1.2) and the periodicity digest reads the relative count (§1.4).
        var melodyCountOrigin: Int64 = 0, hitsAtCountOrigin: Int64 = 0
        var rBeat: [Double] = [0], rTick: [Int64] = [0], rPass: [Int64] = [0], rHits: [Int64] = [0]
        var mBeat: [Double] = [0], mTick: [Int64] = [0], mHits: [Int64] = [0]
        var fBeat: [Double] = []
        // per-instant flags
        var passEvent = false, riffEvent = false, rCounted = false, mCounted = false, rRestarted = false, mRestarted = false
        /// §1.3: a WITH RHYTHM loop of this lane fired this beat (set at the call sites, whether or not `melodyRestart` appended — the chain's own restart may have landed at the same beat first). The origins are re-based from it at END of the beat so the result is order-independent.
        var mWithRhythmRestarted = false
        /// The EXACT beat of this instant's pass / riff event: a restart a pass or riff event causes happens at THAT beat (the closed forms' `passStart`), not at the grouped instant's earliest beat.
        var passBeat = 0.0, riffBeat = 0.0
        init(_ i: EuclideousScheduleLaneInput, allActive: Bool, startBeat: Double = 0) {
            inp = i
            rChain = i.rhythmChain; mChain = i.melodyChain
            // RESETS V3: when ALL is active a lane counts hits via the SIMULATED tables (which the ALL reset updates each cycle), never the fixed-tick closed form (which can't see ALL's restarts) — this also keeps the period detecting at the ALL total (§6.6).
            viaClosedForm = (!i.rhythmActive || i.rhythmUnit == .bar) && !allActive
            closedRhythm = viaClosedForm && i.rhythmActive ? i.rhythmChain : .free
            cl = Int64(i.cycleLen)
            var pre = [Int32](repeating: 0, count: i.cycleLen + 1)
            for r in 0..<i.cycleLen { pre[r + 1] = pre[r] + (i.rawHit[r] ? 1 : 0) }
            prefix = pre; cycleHits = Int64(pre[i.cycleLen])
            nextPassBeat = i.lapBeats
            if startBeat > 0 {   // SCENES §2.6: the lane keeps its step grid — step 1 is its first step at or after the start point
                let t = Int64((startBeat / i.sub - schedEps).rounded(.up)), b = Double(t) * i.sub
                nextTick = t; O = t; M = t; rhythmBeat = b; nextPassBeat = b + i.lapBeats
                rBeat = [b]; rTick = [t]; mBeat = [b]; mTick = [t]
            }
        }
        func pat(_ m: Int64) -> Int64 { let q = floorDiv(m, cl); return q * cycleHits + Int64(prefix[Int(m - q * cl)]) }
        func hitsBefore(_ t: Int64) -> Int64 {
            if viaClosedForm { return euclideousChainHitsBefore(t, rhythm: closedRhythm, barBeats: barBeatsForHits, sub: inp.sub, buf: inp.rawHit, n: Int(cl), dir: .fwd, cycleLen: Int(cl), cycleHits: Int(cycleHits)) }
            return cumAtO + pat(t - O)
        }
        var barBeatsForHits = 4.0
        func rawHitAt(_ t: Int64) -> Bool { let loc = t - O; let r = Int(((loc % cl) + cl) % cl); return inp.rawHit[r] }
        func tickBeat(_ t: Int64) -> Double { Double(t) * inp.sub }
    }
    let globalLanes: [Int]
    let barBeats: Double
    /// RESETS V3 §1: the document-level ALL reset. Empty ⇒ the sim runs exactly as before (byte-identical). Non-empty ⇒ every lane returns to its transport-origin state at each ALL restart beat (§1.3), and every lane is treated as "has restarts" (§1.7).
    private let allChain: [UInt8]
    private var allActive: Bool { !allChain.isEmpty }
    /// SCENES §2.6: the start point, the bar it lies in, and the first bar line every lane's origin is behind (the period search starts there: an earlier bar is not yet a state that can repeat).
    private let startBeat: Double, startBar: Int, periodFrom: Int
    private var started: Bool { startBeat > 0 }
    private var L: [LaneState]
    private var nextBar = 1
    private(set) var barsDone = 0
    private(set) var periodFound: (j: Int, k: Int)? = nil
    /// RESETS V2 draft 3 §3: the period of `resolveTarget`'s OWN state slice (the lane's timing) — it divides `periodFound`, because the read lanes' riff/melody that aren't X's own time don't inflate X's resolve. nil when `resolveTarget` is nil (the schedule's own sims).
    private(set) var resolveFound: (j: Int, k: Int)? = nil
    private let resolveTarget: Int?
    private var seen: [StateKey: Int] = [:]
    private var seenResolve: [StateKey: Int] = [:]
    private var snaps: [BarSnap] = []
    private var done = false
    /// The first beat the tables are NOT yet complete for.
    var coveredUntil: Double { Double(barsDone) * barBeats }

    private let detectPeriod: Bool
    init(globalLanes: [Int], inputs: [EuclideousScheduleLaneInput], barBeats: Double, detectPeriod: Bool = true, resolveTarget: Int? = nil, allChain: [UInt8] = [], startBeat: Double = 0) {
        self.globalLanes = globalLanes; self.barBeats = barBeats; self.detectPeriod = detectPeriod; self.resolveTarget = resolveTarget; self.allChain = allChain
        let allOn = !allChain.isEmpty || startBeat > 0   // a started lane counts its hits in the tables too: the closed form only knows beat 0
        let lanes = inputs.map { i -> LaneState in var l = LaneState(i, allActive: allOn, startBeat: startBeat); l.barBeatsForHits = barBeats; return l }
        self.startBeat = startBeat
        startBar = Int(fourfoldSceneStartBar(startBeat, barBeats: barBeats))
        periodFrom = startBeat > 0 ? Int(((lanes.map { $0.rhythmBeat }.max() ?? startBeat) / barBeats - schedEps).rounded(.up)) : 0
        L = lanes
        nextBar = startBar + 1; barsDone = startBar
        processInstant(startBeat, atStart: true)   // beat 0 (or the start point): both chains of every lane restart (implicitly); the hits there play
        recordBar(startBar)
    }

    // MARK: running
    /// Simulate bar lines up to `maxBars` (or until a period is found).
    func run(untilBars maxBars: Int) {
        while !done && barsDone < maxBars {
            var b = Double(nextBar) * barBeats
            for i in L.indices {
                b = min(b, L[i].tickBeat(L[i].nextTick), L[i].nextPassBeat, L[i].pendingRiff)
            }
            processInstant(b)
            if abs(b - Double(nextBar) * barBeats) <= schedEps { barsDone = nextBar; recordBar(nextBar); nextBar += 1 }
            if (resolveTarget != nil ? resolveFound : periodFound) != nil { done = true }   // §3: a resolve sim stops when the TARGET's own period is found (it may be shorter than the full joint period)
        }
    }

    private func isTotal(_ chain: EuclideousRestartChain, _ c: Int64) -> Bool {
        let total = Int64(chain.total)
        guard total > 0 else { return false }
        let r = ((c % total) + total) % total
        var i = 0
        while i < chain.count { if Int64(chain.runningTotal(i)) == r { return true }; i += 1 }
        return false
    }

    private func originTick(_ lane: Int, _ b: Double) -> Int64 { euclideousScheduleTick(b, sub: L[lane].inp.sub) }

    private func melodyRestart(_ x: Int, _ b: Double) {
        guard !L[x].mRestarted else { return }
        L[x].mRestarted = true
        let inp = L[x].inp
        // 2.7(b): a restart counts as a riff completion unless the ordinal is already a whole multiple of the cycle (0 included)
        let tNext = Int64(((b / inp.sub) - schedEps / inp.sub).rounded(.up))
        let c = max(0, inp.advanceStep ? tNext - L[x].M : L[x].hitsBefore(max(L[x].O, tNext)) - L[x].hitsAtM)
        if c % max(1, inp.riffCycle) != 0 && !L[x].riffEvent { L[x].riffEvent = true; L[x].riffBeat = b; L[x].fBeat.append(b) }
        let M2 = originTick(x, b)
        let hm = L[x].hitsBefore(max(L[x].O, M2))
        L[x].M = M2; L[x].hitsAtM = hm
        L[x].mBeat.append(b); L[x].mTick.append(M2); L[x].mHits.append(hm)
    }
    private func rhythmRestart(_ x: Int, _ b: Double) {
        guard !L[x].rRestarted else { return }
        L[x].rRestarted = true
        let lap = L[x].inp.lapBeats
        let O2 = max(L[x].O, originTick(x, b))
        let cum2 = L[x].cumAtO + L[x].pat(O2 - L[x].O)
        let passesIn = Int64(((b - L[x].rhythmBeat) / lap - schedEps).rounded(.up))
        let pass2 = L[x].cumPassAtRestart + max(0, passesIn)
        L[x].rBeat.append(b); L[x].rTick.append(O2); L[x].rPass.append(pass2); L[x].rHits.append(cum2)
        L[x].O = O2; L[x].cumAtO = cum2; L[x].rhythmBeat = b; L[x].cumPassAtRestart = pass2
        if !L[x].passEvent { L[x].passEvent = true; L[x].passBeat = b }          // a pass of X starts at b (the natural one, if it falls here, is the same pass)
        L[x].passJ = 1; L[x].nextPassBeat = b + lap
        if L[x].inp.withRhythm { L[x].mWithRhythmRestarted = true; melodyRestart(x, b) }   // §1.3: flag at the call site (even if the melody chain already restarted at b) so the origins re-base at end of beat
    }

    private func processInstant(_ b: Double, atStart: Bool = false) {
        let barDue = !atStart && abs(b - Double(nextBar) * barBeats) <= schedEps
        let barBeatNow = Double(nextBar) * barBeats
        for i in L.indices {
            L[i].passEvent = false; L[i].riffEvent = false; L[i].rCounted = false; L[i].mCounted = false; L[i].rRestarted = false; L[i].mRestarted = false; L[i].mWithRhythmRestarted = false
            if !atStart, abs(L[i].nextPassBeat - b) <= schedEps {
                L[i].passEvent = true; L[i].passBeat = L[i].nextPassBeat
                L[i].passJ += 1; L[i].nextPassBeat = L[i].rhythmBeat + Double(L[i].passJ) * L[i].inp.lapBeats
            }
            if abs(L[i].pendingRiff - b) <= schedEps { L[i].riffEvent = true; L[i].riffBeat = L[i].pendingRiff; L[i].fBeat.append(L[i].pendingRiff); L[i].pendingRiff = .infinity }
        }
        // (2) resolve the restarts: lanes 1 to 4, again and again until a sweep adds nothing
        if !atStart {
            var changed = true
            var sweeps = 0
            while changed && sweeps < 16 {
                changed = false; sweeps += 1
                let before = flagsDigest()
                for x in L.indices {
                    let inp = L[x].inp
                    // RHYTHM chain
                    if inp.rhythmActive, !L[x].rCounted {
                        var present = false
                        var at = b
                        switch inp.rhythmUnit {
                        case .bar: present = barDue; at = barBeatNow
                        case .pass: if let y = local(inp.rhythmSource) { present = L[y].passEvent; at = L[y].passBeat }
                        case .riff: if let y = local(inp.rhythmSource) { present = L[y].riffEvent; at = L[y].riffBeat }
                        }
                        if present {
                            L[x].rCounted = true; L[x].rhythmCount += 1
                            if isTotal(L[x].rChain, L[x].rhythmCount) { rhythmRestart(x, at) }
                        }
                    }
                    // WITH RHYTHM (FIX 1 §2.1): every loop of X is also a melody restart of X, at the same beat. With the rhythm chain active `rhythmRestart` fires it (above); with the chain inactive X's loops are its natural pass starts,
                    // collected in step (1). `melodyRestart` takes a beat once, so a melody chain's own restart at the same beat is not a second one.
                    if inp.withRhythm, !inp.rhythmActive,
                       euclideousIsLoop(rhythmActive: false, rhythmRestartAtB: false, passStartAtB: L[x].passEvent) { L[x].mWithRhythmRestarted = true; melodyRestart(x, L[x].passBeat) }   // §1.3
                    // MELODY chain (PASS / BAR)
                    if inp.melodyActive, inp.melodyUnit != .hit, !L[x].mCounted {
                        var present = false
                        var at = b
                        switch inp.melodyUnit {
                        case .bar: present = barDue; at = barBeatNow
                        case .pass: if let y = local(inp.melodySource) { present = L[y].passEvent; at = L[y].passBeat }
                        case .hit: break
                        }
                        if present {
                            L[x].mCounted = true; L[x].melodyCount += 1
                            if isTotal(L[x].mChain, L[x].melodyCount - L[x].melodyCountOrigin) { melodyRestart(x, at) }   // §1.1: the count runs from the latest WITH RHYTHM origin
                        }
                    }
                    // MELODY chain (HIT): the restart falls on a hit of X, before it plays
                    if inp.melodyActive, inp.melodyUnit == .hit, !L[x].mRestarted {
                        let t = L[x].nextTick
                        if abs(L[x].tickBeat(t) - b) <= schedEps, L[x].rawHitAt(t) {
                            let h = L[x].hitsBefore(t)
                            if h > L[x].hitsAtM, isTotal(L[x].mChain, h - L[x].hitsAtCountOrigin) { melodyRestart(x, b) }   // §1.2: hits played counted from the latest WITH RHYTHM origin
                        }
                    }
                }
                if flagsDigest() != before { changed = true }
            }
            // §1.3: re-base the melody count origins AFTER the fixpoint (so every membership test this beat used the OLD origin — order-independent) and BEFORE the hits play. `hitsAtM` was set by this beat's one melody restart (the WITH RHYTHM one, or the chain's own at the same beat
            // and tick — same value), so it is the hits-before-count at b; `melodyCount` has absorbed any coincident PASS/BAR increment, so the relative count is 0 here and resumes at 1 after b (§1 "nothing counted at b").
            for x in L.indices where L[x].mWithRhythmRestarted {
                L[x].melodyCountOrigin = L[x].melodyCount
                L[x].hitsAtCountOrigin = L[x].hitsAtM
            }
            // RESETS V3 §1.3: at an ALL restart every lane returns to its transport-origin state — rhythm + melody restart, both chains to link 1 (counts reset), the riff ordinal to its origin, pending natural RIFF dropped. The rRestarted/mRestarted guards make a lane
            // that already restarted this beat (its own chain, or WITH RHYTHM) a no-op, so there is ONE restart, not two (§1.4). Done after the fixpoint + the withRhythm re-base, before the hits play — the order the engine applies a lane restart.
            if allActive, euclideousAllRestartIsAt(beat: b - Double(startBar) * barBeats, barBeats: barBeats, chain: allChain) {
                for x in L.indices {
                    rhythmRestart(x, b); melodyRestart(x, b)
                    L[x].rhythmCount = 0; L[x].melodyCount = 0; L[x].melodyCountOrigin = 0; L[x].hitsAtCountOrigin = L[x].hitsAtM; L[x].pendingRiff = .infinity
                }
            }
        }
        // (3) play the hits at b: each takes the riff ordinal; reaching a whole multiple of the cycle sets the natural completion at the start of the lane's next step
        for x in L.indices {
            let t = L[x].nextTick
            guard abs(L[x].tickBeat(t) - b) <= schedEps else { continue }
            let inp = L[x].inp
            let hit = L[x].rawHitAt(t)
            if hit || inp.advanceStep {
                let c = inp.advanceStep ? (t + 1 - L[x].M) : (L[x].hitsBefore(t + 1) - L[x].hitsAtM)
                if c > 0, c % max(1, inp.riffCycle) == 0 { L[x].pendingRiff = L[x].tickBeat(t + 1) }
            }
            L[x].nextTick = t + 1
        }
    }
    private func local(_ global: Int) -> Int? { globalLanes.firstIndex(of: global) }
    private func flagsDigest() -> Int {
        var d = 0
        for i in L.indices {
            d = d &* 31 &+ (L[i].passEvent ? 1 : 0); d = d &* 31 &+ (L[i].riffEvent ? 1 : 0); d = d &* 31 &+ (L[i].rRestarted ? 1 : 0); d = d &* 31 &+ (L[i].mRestarted ? 1 : 0)
            d = d &* 31 &+ (L[i].rCounted ? 1 : 0); d = d &* 31 &+ (L[i].mCounted ? 1 : 0)
        }
        return d
    }

    // MARK: periodicity (§4.5)
    private func q(_ x: Double) -> Int64 { Int64((x * 1e6).rounded()) }
    private func recordBar(_ k: Int) {
        let b = Double(k) * barBeats
        var v: [Int64] = []
        var snap = BarSnap(pass: [], hits: [], tick: [], riff: [], rCount: [], mCount: [])
        for i in L.indices {
            let s = L[i], inp = s.inp
            v.append(q(s.tickBeat(s.nextTick) - b))
            v.append(((s.nextTick - s.O) % s.cl + s.cl) % s.cl)
            v.append(q(s.nextPassBeat - b))
            v.append(s.pendingRiff.isFinite ? q(s.pendingRiff - b) : Int64.min)
            let rTotal = Int64(s.rChain.total), mTotal = Int64(s.mChain.total)
            v.append(inp.rhythmActive && rTotal > 0 ? ((s.rhythmCount % rTotal) + rTotal) % rTotal : -1)
            // §1.4: the melody chain's phase is its count SINCE the latest WITH RHYTHM origin, mod total — so a periodic withRhythm pattern is detected (the absolute origins grow, but the relative phase repeats).
            let melodyState: Int64 = inp.melodyUnit == .hit ? (s.hitsBefore(s.nextTick) - s.hitsAtCountOrigin) : (s.melodyCount - s.melodyCountOrigin)
            v.append(inp.melodyActive && mTotal > 0 ? ((melodyState % mTotal) + mTotal) % mTotal : -1)
            let ord = inp.advanceStep ? s.nextTick - s.M : s.hitsBefore(s.nextTick) - s.hitsAtM
            v.append(((ord % max(1, inp.riffCycle)) + max(1, inp.riffCycle)) % max(1, inp.riffCycle))
            v.append(ord == 0 ? 1 : 0)
            // a lane that counts hits with the closed form (BAR chain): the closed form's own fixed-tick cycle phase is part of its state
            let ct = s.closedRhythm.isFree ? Int64(0) : Int64(euclideousOriginTick(Double(s.closedRhythm.total) * barBeats, sub: inp.sub))
            v.append(ct > 0 ? ((s.nextTick % ct) + ct) % ct : -1)
            snap.tick.append(s.nextTick); snap.hits.append(s.cumAtO + s.pat(s.nextTick - s.O)); snap.riff.append(s.fBeat.count)
            snap.rCount.append(s.rBeat.count); snap.mCount.append(s.mBeat.count)
            // the pass index at b (after this instant), the closed form's own
            let pr = passIndexNow(i, b)
            snap.pass.append(pr)
        }
        // RESETS V3: the ALL cycle phase (bars since the last period boundary). Two bars whose lane state matches but whose ALL phase differs must NOT be deduped — a plainly looping lane would otherwise repeat at 1 bar and drop ALL's restarts beyond the first cycle. Added only when ALL is set, so the pre-feature key is byte-identical.
        let allPhase: Int64 = allActive ? Int64((k - startBar) % max(1, euclideousAllTotalBars(allChain))) : -1
        if allActive { v.append(allPhase) }
        let key = StateKey(v: v)
        let detectPeriod = detectPeriod && k >= periodFrom
        if detectPeriod { if let j = seen[key], periodFound == nil { periodFound = (j, k) } else if seen[key] == nil { seen[key] = k } }
        // §3: the resolve target's OWN 9-element state slice (each lane appends exactly 9, in L order) — its period is the lane's TIMING period (the read lanes' riff/melody don't inflate it).
        if detectPeriod, let t = resolveTarget, (t + 1) * 9 <= v.count {
            var rkv = Array(v[(t * 9)..<((t + 1) * 9)])
            if allActive { rkv.append(allPhase) }
            let rk = StateKey(v: rkv)
            if let j = seenResolve[rk], resolveFound == nil { resolveFound = (j, k) } else if seenResolve[rk] == nil { seenResolve[rk] = k }
        }
        snaps.append(snap)
    }
    private func passIndexNow(_ i: Int, _ b: Double) -> Int64 {
        let s = L[i]
        guard s.inp.lapBeats > 0 else { return 0 }
        return s.cumPassAtRestart + Int64(((b - s.rhythmBeat + schedEps) / s.inp.lapBeats).rounded(.down))
    }

    // MARK: the tables
    func laneData(_ local: Int) -> EuclideousLaneScheduleData {
        let s = L[local], inp = s.inp
        var rB = s.rBeat, rT = s.rTick, rP = s.rPass, rH = s.rHits
        var mB = s.mBeat, mT = s.mTick, mH = s.mHits
        var fB = s.fBeat
        var prefixEnd = 0.0, period = 0.0
        var dPass: Int64 = 0, dHits: Int64 = 0, dTick: Int64 = 0, dRiff: Int64 = 0
        var rStart = rB.count, mStart = mB.count, fStart = fB.count
        var covered = coveredUntil
        if let (j, k) = periodFound {
            prefixEnd = Double(j) * barBeats; period = Double(k - j) * barBeats
            let a = snaps[j - startBar], z = snaps[k - startBar]
            dPass = z.pass[local] - a.pass[local]; dHits = z.hits[local] - a.hits[local]; dTick = z.tick[local] - a.tick[local]; dRiff = Int64(z.riff[local] - a.riff[local])
            let cut = Double(k) * barBeats + schedEps          // keep every restart up to and including bar k's own instant
            func trimIdx(_ beats: [Double]) -> Int { var n = 0; while n < beats.count, beats[n] <= cut { n += 1 }; return n }
            func startIdx(_ beats: [Double]) -> Int { var n = 0; while n < beats.count, beats[n] <= prefixEnd + schedEps { n += 1 }; return n }   // the period part: beats in (b_j, b_k]
            let rn = trimIdx(rB), mn = trimIdx(mB), fn = trimIdx(fB)
            rStart = min(startIdx(rB), rn); mStart = min(startIdx(mB), mn); fStart = min(startIdx(fB), fn)
            rB = Array(rB[0..<rn]); rT = Array(rT[0..<rn]); rP = Array(rP[0..<rn]); rH = Array(rH[0..<rn])
            mB = Array(mB[0..<mn]); mT = Array(mT[0..<mn]); mH = Array(mH[0..<mn]); fB = Array(fB[0..<fn])
            covered = .infinity
        }
        return EuclideousLaneScheduleData(sub: inp.sub, cycleLen: inp.cycleLen, barBeats: barBeats, rawHit: inp.rawHit, riffCycle: inp.riffCycle, advanceStep: inp.advanceStep,
                                          rBeat: rB, rTick: rT, rPass: rP, rHits: rH, mBeat: mB, mTick: mT, mHits: mH, fBeat: fB,
                                          prefixEnd: prefixEnd, period: period, dPass: dPass, dHits: dHits, dTick: dTick, dRiff: dRiff,
                                          rPeriodStart: rStart, mPeriodStart: mStart, fPeriodStart: fStart, coveredUntil: covered,
                                          rhythmRestarts: inp.rhythmActive || allActive || started, melodyRestarts: inp.melodyRestarts || allActive || started,
                                          melodyEveryPass: inp.melodyActive && inp.melodyUnit == .pass && inp.melodySource == globalLanes[local] && inp.melodyLinks == [1],
                                          closedFormExpressible: inp.closedFormExpressible(ownLane: globalLanes[local]) && !allActive && !started,   // RESETS V3 §1.7: ALL forces every lane onto the schedule (so its restarts reach the Router + the readers consult the tables)
                                          hitsViaClosedForm: s.viaClosedForm, closedRhythm: s.closedRhythm, pickShape: inp.pickShape, loopsAreRestarts: inp.rhythmActive || allActive)
    }
}

// MARK: - building the set

/// Connected components of the "reads another lane" graph, lanes ascending in each.
private func scheduleComponents(_ lanes: [EuclideousScheduleLaneInput]) -> [[Int]] {
    var parent = Array(0..<lanes.count)
    func find(_ x: Int) -> Int { var r = x; while parent[r] != r { r = parent[r] }; return r }
    func union(_ a: Int, _ b: Int) { let ra = find(a), rb = find(b); if ra != rb { parent[max(ra, rb)] = min(ra, rb) } }
    for (i, l) in lanes.enumerated() {
        if let y = l.rhythmReads, y < lanes.count { union(i, y) }
        if let y = l.melodyReads, y < lanes.count { union(i, y) }
    }
    var groups: [Int: [Int]] = [:]
    for i in lanes.indices { groups[find(i), default: []].append(i) }
    return groups.keys.sorted().map { groups[$0]!.sorted() }
}

/// The set for the inputs: every lane that has a restart (or is read by a lane that has one) is simulated; the others get empty tables. `maxBars` is the first window (1024 bars); `detectPeriod` false runs a straight simulation (the tests'
/// reference for the periodic wrap).
func euclideousBuildRestartScheduleSet(_ inputs: EuclideousScheduleInputs, engagedMask: UInt8 = 0, maxBars: Int = 1024, detectPeriod: Bool = true) -> EuclideousRestartScheduleSet {
    var comps: [(lanes: [Int], sim: EuclideousScheduleSim?)] = []
    for comp in scheduleComponents(inputs.lanes) {
        let any = !inputs.allChain.isEmpty || inputs.startBeat > 0 || comp.contains { inputs.lanes[$0].rhythmActive || inputs.lanes[$0].melodyRestarts || inputs.riffLanes & (UInt8(1) << UInt8($0)) != 0 }   // every lane with a restart is simulated; ALL (RESETS V3) restarts every lane, so every component is simulated when it is set
        if any {
            let sim = EuclideousScheduleSim(globalLanes: comp, inputs: comp.map { inputs.lanes[$0] }, barBeats: inputs.barBeats, detectPeriod: detectPeriod, allChain: inputs.allChain, startBeat: inputs.startBeat)
            sim.run(untilBars: maxBars + Int(fourfoldSceneStartBar(inputs.startBeat, barBeats: inputs.barBeats)))
            comps.append((comp, sim))
        } else { comps.append((comp, nil)) }   // nothing restarts: the trivial beat-0 tables; every reader falls back to the FREE arithmetic
    }
    let set = euclideousAssembleScheduleSet(inputs, engagedMask: engagedMask, resolve: nil, components: comps)   // the resolve periods are lazy (see `resolve`)
    set.resolveMaxBars = maxBars
    return set
}

// MARK: - RESETS V2 draft 3 §3 — the per-lane RESOLVE period (directed-reachable joint period)

/// §3.1: the lanes lane X reads, transitively and DIRECTED — {X} ∪ every lane reachable by following `rhythmReads` / `melodyReads`. (NOT the undirected `scheduleComponents`: a lane that reads lane 2 must not pick up a THIRD lane that also reads lane 2.) Sorted ascending.
func euclideousResolveReach(lane x: Int, lanes: [EuclideousScheduleLaneInput]) -> [Int] {
    guard x >= 0, x < lanes.count else { return [] }
    var seen = Set([x]); var stack = [x]
    while let i = stack.popLast() {
        for y in [lanes[i].rhythmReads, lanes[i].melodyReads].compactMap({ $0 }) where y >= 0 && y < lanes.count && !seen.contains(y) { seen.insert(y); stack.append(y) }
    }
    return seen.sorted()
}
/// §3.2: each lane's resolve period = the joint period of a simulation over EXACTLY its directed-reachable set R(X) (so the sim's own component period IS X's resolve period). The set is closed under reads, so it forms one connected component. Deduped by R(X) — at
/// most four sims, each over ≤ 4 lanes × `maxBars`. Pure, main-thread, carries the schedule's memo (same inputs). A fully-FREE lane still has a period (its pattern/riff cycle realigns with the bar); `found` false ⇒ no repeat within the window ("—").
func euclideousBuildResolvePeriods(_ inputs: EuclideousScheduleInputs, maxBars: Int = 1024) -> [EuclideousResolveInfo] {
    inputs.lanes.indices.map { x in
        let r = euclideousResolveReach(lane: x, lanes: inputs.lanes)
        guard let tLocal = r.firstIndex(of: x) else { return .none }
        let sim = EuclideousScheduleSim(globalLanes: r, inputs: r.map { inputs.lanes[$0] }, barBeats: inputs.barBeats, detectPeriod: true, resolveTarget: tLocal, allChain: inputs.allChain)
        sim.run(untilBars: maxBars)
        return sim.resolveFound.map { EuclideousResolveInfo(found: true, prefixBars: $0.j, periodBars: $0.k - $0.j) } ?? .none
    }
}
/// §3.3: the display numbers for a lane's resolve count at `nowBeat`: `p` = P (bars), `n` = the 1-based bar within the current period (`found && nowBar ≥ prefix`), `state` picks the look. `.none` ⇒ "—" (no period, or now still inside the prefix).
enum EuclideousResolveDisplayState: Equatable { case periodic, unit, none }
func euclideousLaneResolve(_ info: EuclideousResolveInfo, nowBeat: Double, barBeats: Double) -> (n: Int, p: Int, state: EuclideousResolveDisplayState) {
    guard info.found, info.periodBars >= 1, barBeats > 0 else { return (0, 0, .none) }
    let nowBar = Int((nowBeat / barBeats + 1e-6).rounded(.down))
    guard nowBar >= info.prefixBars else { return (0, info.periodBars, .none) }   // §3.3: inside the prefix ⇒ "—"
    let n = ((nowBar - info.prefixBars) % info.periodBars) + 1
    return (n, info.periodBars, info.periodBars == 1 ? .unit : .periodic)
}
/// §3.3: what the resolve count box draws — "N OF P" (grey when P == 1), ">99" (P over 99), or "—" (no period, or now still inside the prefix).
enum EuclideousResolveCountForm: Equatable { case np(n: Int, p: Int, grey: Bool); case over99; case dash }
func euclideousResolveCountForm(_ info: EuclideousResolveInfo, nowBeat: Double, barBeats: Double) -> EuclideousResolveCountForm {
    if info.found, info.periodBars > 99 { return .over99 }
    let r = euclideousLaneResolve(info, nowBeat: nowBeat, barBeats: barBeats)
    switch r.state {
    case .none: return .dash
    case .unit: return .np(n: r.n, p: 1, grey: true)
    case .periodic: return .np(n: r.n, p: r.p, grey: false)
    }
}
/// §5.4: the resolve count's VoiceOver string.
func euclideousResolveCountVoiceOver(_ info: EuclideousResolveInfo, nowBeat: Double, barBeats: Double) -> String {
    guard info.found else { return "Lane doesn\u{2019}t resolve within 1024 bars" }
    if info.periodBars > 99 { return "Lane resolves after more than 99 bars" }
    if info.periodBars == 1 { return "Lane resolves every bar" }
    let r = euclideousLaneResolve(info, nowBeat: nowBeat, barBeats: barBeats)
    return r.state == .periodic ? "Lane resolves every \(info.periodBars) bars, bar \(r.n)" : "Lane resolves every \(info.periodBars) bars"   // in the prefix: the period exists, but no current bar
}
fileprivate func euclideousAssembleScheduleSet(_ inputs: EuclideousScheduleInputs, engagedMask: UInt8, resolve: [EuclideousResolveInfo]?, components: [(lanes: [Int], sim: EuclideousScheduleSim?)]) -> EuclideousRestartScheduleSet {
    var laneSchedules = [EuclideousLaneSchedule?](repeating: nil, count: inputs.lanes.count)
    var simulated: UInt8 = 0
    var windowed = false
    var covered = Double.infinity
    for c in components {
        for (li, g) in c.lanes.enumerated() {
            if let sim = c.sim { laneSchedules[g] = EuclideousLaneSchedule(data: sim.laneData(li)); simulated |= UInt8(1) << UInt8(g) }
            else { laneSchedules[g] = EuclideousLaneSchedule(data: trivialData(inputs.lanes[g], inputs.barBeats)) }
        }
        if let sim = c.sim, sim.periodFound == nil { windowed = true; covered = min(covered, sim.coveredUntil) }
    }
    return EuclideousRestartScheduleSet(lanes: laneSchedules, resolve: resolve, barBeats: inputs.barBeats, engagedMask: engagedMask, key: inputs, simulatedMask: simulated, windowed: windowed, coveredUntil: covered, components: components)
}
private func trivialData(_ inp: EuclideousScheduleLaneInput, _ bar: Double) -> EuclideousLaneScheduleData {
    EuclideousLaneScheduleData(sub: inp.sub, cycleLen: inp.cycleLen, barBeats: bar, rawHit: inp.rawHit, riffCycle: inp.riffCycle, advanceStep: inp.advanceStep,
                               rBeat: [0], rTick: [0], rPass: [0], rHits: [0], mBeat: [0], mTick: [0], mHits: [0], fBeat: [],
                               prefixEnd: 0, period: 0, dPass: 0, dHits: 0, dTick: 0, dRiff: 0, rPeriodStart: 1, mPeriodStart: 1, fPeriodStart: 0,
                               coveredUntil: .infinity, rhythmRestarts: false, melodyRestarts: false, melodyEveryPass: false)
}

/// A tiny memo: the last few sets by inputs (the page, the snapshot builder and the tests all ask for the same ones). Locked — `SnapshotBuilder.build` also runs in the AU's init, whose thread the host chooses — and never touched by the render thread.
final class EuclideousRestartScheduleMemo {
    static let shared = EuclideousRestartScheduleMemo()
    private let lock = NSLock()
    private var entries: [(EuclideousScheduleInputs, UInt8, EuclideousRestartScheduleSet)] = []
    private var _version = 0
    /// Bumped whenever an entry is replaced by a longer set, so a holder that cached the shorter one fetches the new one.
    var version: Int { lock.lock(); defer { lock.unlock() }; return _version }
    func replace(_ inputs: EuclideousScheduleInputs, engagedMask: UInt8, with set: EuclideousRestartScheduleSet) {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll { $0.0 == inputs && $0.1 == engagedMask }
        entries.insert((inputs, engagedMask, set), at: 0)
        _version += 1
    }
    func set(_ inputs: EuclideousScheduleInputs, engagedMask: UInt8) -> EuclideousRestartScheduleSet {
        lock.lock()
        if let e = entries.first(where: { $0.0 == inputs && $0.1 == engagedMask }) { lock.unlock(); return e.2 }
        lock.unlock()
        let s = euclideousBuildRestartScheduleSet(inputs, engagedMask: engagedMask)   // simulated outside the lock: a build can take tens of milliseconds
        lock.lock(); defer { lock.unlock() }
        if let e = entries.first(where: { $0.0 == inputs && $0.1 == engagedMask }) { return e.2 }
        entries.insert((inputs, engagedMask, s), at: 0)
        if entries.count > 16 { entries.removeLast() }   // the lanes' set and a chord grid's, with and without a SCENES start point, and as many again for a prepared landing
        return s
    }
}
/// One-slot holder a view keeps (a reference type in `@State`, so filling it never invalidates the view): the page asks for the set many times a body; the lines are compared once, the inputs rebuilt only on a change — or when the memo's entry was extended
/// (a non-periodic schedule simulated further ahead of the playhead), which the page must read too or its tiles and arrows fall back to the closed forms past the first window while the engine keeps the schedule.
final class EuclideousScheduleHolder {
    private var lines: [EuclidLine] = []
    private var bar = 0.0, rate = 0.0, cols = 0, memoVersion = -1
    private var allC: [UInt8] = []
    private var start = 0.0, riff: UInt8 = 0
    private var cached: EuclideousRestartScheduleSet?
    func set(lines l: [EuclidLine], barBeats: Double, defaultRateBeats: Double, riffColumns: Int, allChain: [UInt8] = [], startBeat: Double = 0, riffLanes: UInt8 = 0) -> EuclideousRestartScheduleSet {
        let v = EuclideousRestartScheduleMemo.shared.version
        if let c = cached, bar == barBeats, rate == defaultRateBeats, cols == riffColumns, memoVersion == v, allC == allChain, start == startBeat, riff == riffLanes, lines == l { return c }
        let s = euclideousRestartScheduleSet(lines: l, barBeats: barBeats, defaultRateBeats: defaultRateBeats, riffColumns: riffColumns, allChain: allChain, startBeat: startBeat, riffLanes: riffLanes)
        start = startBeat; riff = riffLanes; lines = l; bar = barBeats; rate = defaultRateBeats; cols = riffColumns; allC = allChain; memoVersion = EuclideousRestartScheduleMemo.shared.version; cached = s
        return s
    }
}
extension EuclideousRestartScheduleMemo {
    /// §4.6: extend the memoised set for these inputs further ahead (so the next build, and the page, read the longer one). True when something changed.
    func extend(_ set: EuclideousRestartScheduleSet, untilBars bars: Int) -> Bool {
        guard let longer = set.extended(untilBars: bars) else { return false }
        replace(set.key, engagedMask: set.engagedMask, with: longer)
        return true
    }
}
func euclideousRestartScheduleSet(lines: [EuclidLine], barBeats: Double, defaultRateBeats: Double, riffColumns: Int, allChain: [UInt8] = [], startBeat: Double = 0, riffLanes: UInt8 = 0) -> EuclideousRestartScheduleSet {
    EuclideousRestartScheduleMemo.shared.set(euclideousScheduleInputs(lines: lines, barBeats: barBeats, defaultRateBeats: defaultRateBeats, riffColumns: riffColumns, allChain: allChain, startBeat: startBeat, riffLanes: riffLanes),
                                             engagedMask: euclideousScheduleEngagedLanes(lines: lines))
}
