//  FillPreview.swift — FILL TAB ferry (2026-11-15) §5: the rich note-level preview's PURE predictor.
//
//  A faithful mirror of the Router's fill loop (`runEuclidLine`'s override path) for the RIFF layer: it calls the SAME
//  pure functions the engine does — euclideousFillSourceStep (ORDER), euclideousFillSlotHostBeat / …StepHostLength (RUSH
//  timing), euclideousFillRankOffset (RANKS SHAPE), euclideousFillSwellFactor (SWELL), euclideousFillRollCount (ROLL),
//  euclideousFillBreakDrops (BREAK), euclideousLaneChainTick (the walk ordinal, with ADV-STEP forced in a HITS region),
//  euclideousRiffColumn + riffResolve (the pitch) — so the drawn notes equal what the AU emits (pinned by FillPreviewTests).
//
//  Foundation-only (test target). Scope: the RIFF layer, ON REST = SKIP (TIE / REPEAT and the NOTES-layer stack are not
//  previewed — a disclosed limit; the riff is the fill's primary content). INVERT / TRANSPOSE ride cfg; the per-lane MASK
//  (inert in production) does not.

import CoreGraphics

/// One predicted fill note (absolute host beats). `broken` = dropped by BREAK (drawn hatched, silent); `land` = the LAND
/// rejoin accent; `stack` = a NOTES-layer note (vs the riff), so the view can shade the two apart.
struct EuclideousFillPreviewNote: Equatable {
    var bar: Int
    var onset: Double
    var length: Double
    var pitch: Int
    var vel: Int
    var broken: Bool = false
    var land: Bool = false
    var stack: Bool = false
}

// MARK: - FILL TAB V2 §3.6 — the ROLL ROW's per-bar prediction (fill notes AND the bar's normal notes, so a cell can draw
// grey-outside / lane-colour-inside; a CHANCE-skipped bar keeps its normal notes and flags the dashed would-be region).
// The same pure functions the Router uses, the same seeds; the FLAT latch is computed in time order exactly as the Router
// latches it. Declared limits (the existing preview's): riff ON REST = SKIP (no TIE / REPEAT), no swing / HIT-TIMING
// offsets, no MASK; a PITCH-borrowing (SHADOW / ECHO) lane predicts nothing.

/// One drawn note of a roll-row cell (absolute host beats). `fill` = inside a region (lane colour); plain notes grey.
struct EuclideousFillRollNote: Equatable {
    var onset: Double
    var length: Double
    var pitch: Int
    var vel: Int
    var fill = false
    var land = false
    var broken = false   // BREAK-dropped (drawn as the region's silence — hatched span, no fill)
    var stack = false
    var drumRow: Int? = nil   // nil = melodic (draw by pitch). FILL POOL §5.1 (2026-12-12): a DRUM lane's fixed row, top to bottom 0 LAND · 1–4 the pool's slots · 5 DRUM (was FILL · DRUMS' three rows); `stack` marks a KIT-side note
}

/// One bar of the roll row. `regionLo/Hi` frame the fill region's wash (0/0 = none this bar); `skipped` = lit but the
/// CHANCE draw skipped it (§3.6: outline the region dashed, draw the notes as no fill); `breakLo/Hi` BREAK's quarter.
struct EuclideousFillRollBar: Equatable {
    var notes: [EuclideousFillRollNote] = []
    var regionLo = 0.0, regionHi = 0.0
    var skipped = false
    var breakLo = 0.0, breakHi = 0.0
}

/// FILL TWO §3.6 — how a roll cell draws its bar. `.engine`: as the engine plays it (the bar's owner this cycle, its CHANCE draw — a skip is dashed).
/// `.plain`: as no fill (an UNLIT cell: both rows draw it alike, whatever the other row does there). `.fill(f)`: as fill `f` would play it with its
/// CHANCE taken as passed (a WAITING cell: lit in both rows on the other fill's cycle). The LAND accent on the bar's first step is always the engine's own.
enum EuclideousFillRollAs: Equatable { case engine, plain, fill(Int) }
extension EuclideousFillPlan {
    func region(bar b: Int, as mode: EuclideousFillRollAs) -> EuclideousFillRegion? {
        switch mode {
        case .engine: return region(bar: b)
        case .plain: return nil
        case .fill(let f): return region(bar: b, fill: f, chancePasses: true)
        }
    }
}

/// The §3.6 prediction for (0-based) bar `b` — the bar's PLAIN notes outside any region, the fill's notes inside it,
/// the previous bar's LAND accent on this bar's first step, and the skipped-bar state.
func euclideousFillRollBar(cfg: EuclideousWalkLaneConfig, line: EuclidLine, lane: Int,
                           pool: [Int], riffOct: Int, baseVel: Int, ranks: [Int],
                           bar b: Int, beatsPerBar: Double, originBeat: Double, template: String? = nil,
                           velocityGrid: [Int]? = nil, allChain: [UInt8] = [], as mode: EuclideousFillRollAs = .engine) -> EuclideousFillRollBar {
    // FILL POOL §5: a DRUM lane's roll is six fixed rows, not a pitch axis — its own predictor (mirrors the Router's pool branch).
    if line.laneModeResolved == .drum { return euclideousFillDrumRollBar(cfg: cfg, line: line, lane: lane, bar: b, beatsPerBar: beatsPerBar, originBeat: originBeat, template: template, velocityGrid: velocityGrid, allChain: allChain, as: mode) }
    var out = EuclideousFillRollBar()
    guard cfg.sub > 0, beatsPerBar > 0, !pool.isEmpty, !ranks.isEmpty else { return out }
    let borrowing = line.listenPitchResolved == .shadow || line.listenPitchResolved == .echo
    let riffLive = cfg.riffOn && !borrowing
    let notesLive = euclideousNotesLayerIsOn(line) && !borrowing
    let notesOct = max(-2, min(2, line.octaveResolved))
    let notesGate = line.notesGateResolved
    let notesVel = line.notesVelocityResolved
    let cycleLen = euclidCycleLen(cfg.dir, n: cfg.n)
    let plan = EuclideousFillPlan(line: line, lane: lane, originBeat: originBeat, beatsPerBar: beatsPerBar, sub: cfg.sub)
    let region = plan.active ? plan.region(bar: b, as: mode) : nil
    // lit-but-skipped: armed and FILL active, but the CHANCE draw said no — frame the would-be region, dashed (§3.6).
    if mode == .engine, plan.active, region == nil, plan.chanceSkips(bar: b) {   // FILL TWO: the bar's OWNER this cycle drew a skip (§2.4)
        out.skipped = true
        let E = Double(b + 1) * beatsPerBar
        out.regionHi = E; out.regionLo = E - (plan.owner(bar: b) == 2 ? plan.two : plan.one).lengthFraction * beatsPerBar
    }
    func rawRankAt(_ advOrd: Int64) -> Int {
        let col = euclideousRiffColumn(ordinal: advOrd, every: cfg.every, direction: cfg.riffDir, length: cfg.length, stride: cfg.stride, shift: cfg.rotate, seed: cfg.seed, columns: cfg.columns)
        return (col >= 0 && col < ranks.count) ? ranks[col] : 0
    }
    func pitchAt(advOrd: Int64, extra: Int, flatRank: Int, mode: EuclideousFillNotes, odd: Bool) -> (pitch: Int, rank: Int)? {
        let rawRank = rawRankAt(advOrd)
        guard rawRank >= 1 else { return nil }
        let q0 = (cfg.invert ? 9 - rawRank : rawRank) + cfg.transpose
        guard q0 >= 1 else { return nil }
        let fv = euclideousFillNotesVoice(mode: mode, q0: q0, offset: extra, flatRank: flatRank, oddSlot: odd)
        guard let p0 = riffResolve(rank: fv.r0, oct: riffOct, n: pool.count, wrap: .fold, asc: { pool[$0] }) else { return nil }
        let p = p0 + (fv.octUp ? 12 : 0)
        guard (0...127).contains(p) else { return nil }
        return (p, fv.r0)
    }
    let barLo = Double(b) * beatsPerBar, barHi = Double(b + 1) * beatsPerBar
    let originTick = Int64((originBeat / cfg.sub).rounded(.down))
    // the previous bar's LAND: this bar's FIRST step is the accented rejoin (vel ×1.3, gate ×2, strikes even on a rest).
    let landedInto = plan.active && (plan.region(bar: b - 1)?.land ?? false)
    // ---- the PLAIN span: [barLo, region?.F ?? barHi) — the lane's ordinary ×1 walk (SKIP semantics) ----
    let plainHi = region?.F ?? barHi
    var memo = EuclideousKeptMemo()      // the stack count's checkpoint, handed on from hit to hit
    var t = Int64((barLo / cfg.sub - 1e-9).rounded(.up))
    while Double(t) * cfg.sub < plainHi - 1e-9 {
        let hostBeat = Double(t) * cfg.sub
        let info = euclideousLaneChainTick(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cycleLen, sub: cfg.sub, tick: t,
                                           chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep, hostBeat: hostBeat)
        let isLandStep = landedInto && hostBeat < barLo + cfg.sub - 1e-9
        if info.rawIsHit || isLandStep {   // LAND part b: the rejoin strikes even on a rest
            let isRestHit = rawRankAt(info.advOrd) < 1
            if riffLive, let pr = pitchAt(advOrd: info.advOrd, extra: 0, flatRank: 0, mode: .riff, odd: false) {
                let gateLen = max(0.002, cfg.sub * cfg.gate * (isLandStep ? 2 : 1))
                let v = isLandStep ? Int((Double(baseVel) * 1.3).rounded()) : baseVel
                out.notes.append(EuclideousFillRollNote(onset: hostBeat, length: gateLen, pitch: pr.pitch, vel: max(1, min(127, v)), land: isLandStep))
            }
            if notesLive, info.rawIsHit {
                for p in euclideousNotesHitPitches(line: line, pool: pool, cfg: cfg, tick: t, lane: lane, oct: notesOct, isRestHit: isRestHit, ranks: ranks, poly: nil, memo: &memo) where (0...127).contains(p) {
                    out.notes.append(EuclideousFillRollNote(onset: hostBeat, length: max(0.002, cfg.sub * notesGate), pitch: p, vel: notesVel, stack: true))
                }
            }
        }
        t += 1
    }
    // ---- the FILL region ----
    guard let rg = region else { return out }
    out.regionLo = rg.F; out.regionHi = rg.E
    if rg.breakOn { out.breakLo = rg.E - rg.D / 4; out.breakHi = rg.E }
    let N = euclideousFillCount(rg, origin: originBeat, sub: cfg.sub)
    guard N > 0 else { return out }
    var shuf = [Int](repeating: 0, count: euclideousFillReverseCap)
    if rg.order == .shuffle, euclideousFillOrderBuffered(rg, count: N) { euclideousFillShuffle(lane: lane, bar: b, count: N, into: &shuf) }
    let h = (N + 1) / 2
    var flatRiff = 0, flatStack = 0   // the FLAT latch, in time order — exactly the Router's rule
    for s in 0..<N {
        let contentK = euclideousFillSourceStep(rg, origin: originBeat, sub: cfg.sub, count: N, slot: s, shuffle: rg.order == .shuffle ? shuf : nil)
        let tick = contentK + originTick
        let hostBeat = euclideousFillSlotHostBeat(rg, origin: originBeat, sub: cfg.sub, slot: s)
        let slotLen = euclideousFillStepHostLength(rg, origin: originBeat, sub: cfg.sub, slot: s)
        let broken = euclideousFillBreakDrops(rg, hostBeat: hostBeat)
        let hitsActive = rg.hits != .keep
        let info = euclideousLaneChainTick(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cycleLen, sub: cfg.sub, tick: tick,
                                           chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep || hitsActive, hostBeat: hostBeat)
        let sounds: Bool
        switch rg.hits {   // §2.2 (BUILD: k < h as KEEP, k ≥ h sounds — the as-built ALL/FLIP advance mechanism)
        case .keep: sounds = info.rawIsHit
        case .all: sounds = true
        case .flip: sounds = !info.rawIsHit
        case .build: sounds = s >= h ? true : info.rawIsHit
        }
        guard sounds else { continue }
        let swell = euclideousFillSwellFactor(swell: rg.swell, slot: s, count: N)
        let odd = s % 2 == 1
        let offset = euclideousFillRankOffset(ranks: rg.ranks, slot: s, count: N, shape: rg.shape)
        let isRestHit = rawRankAt(info.advOrd) < 1
        if riffLive {
            // latch FLAT's first sounding riff rank (time order), then the voice(s) through the mode
            if rg.notes == .flat, flatRiff == 0 {
                let rr = rawRankAt(info.advOrd)
                if rr >= 1 { let q = (cfg.invert ? 9 - rr : rr) + cfg.transpose; if q >= 1 { flatRiff = q } }
            }
            let vel = max(1, min(127, Int((Double(baseVel) * swell).rounded())))
            let rollN = max(1, euclideousFillRollCount(roll: rg.roll, slot: s, count: N))
            let subLen = slotLen / Double(rollN)
            // CHORD = up to 3 voices; others 1 (PEDAL's odd slot replaces the voice; the engine's addPitch dedupe is mirrored by a tiny scan)
            var voices = 0
            var struck0 = 0, struck1 = 0, struck2 = 0
            func addVoice(_ p: Int) { if voices == 0 { struck0 = p } else if voices == 1 { struck1 = p } else { struck2 = p }; voices += 1 }
            if let pr = pitchAt(advOrd: info.advOrd, extra: offset, flatRank: flatRiff, mode: rg.notes, odd: odd) {
                addVoice(pr.pitch)
                if rg.notes == .chord {
                    let q0r = rawRankAt(info.advOrd)
                    if q0r >= 1 {
                        let q0 = (cfg.invert ? 9 - q0r : q0r) + cfg.transpose
                        for extraRank in [q0 + offset + 2, q0 + offset + 4] {
                            if let p = riffResolve(rank: extraRank, oct: riffOct, n: pool.count, wrap: .fold, asc: { pool[$0] }), (0...127).contains(p),
                               p != struck0, voices < 2 || p != struck1 { addVoice(p) }
                        }
                    }
                }
            }
            var vi = 0
            while vi < voices {
                let p = vi == 0 ? struck0 : (vi == 1 ? struck1 : struck2)
                for r in 0..<rollN {
                    out.notes.append(EuclideousFillRollNote(onset: hostBeat + Double(r) * subLen, length: max(0.002, subLen * cfg.gate), pitch: p, vel: vel, fill: true, broken: broken))
                }
                vi += 1
            }
        }
        if notesLive {
            let sv = max(1, min(127, Int((Double(notesVel) * swell).rounded())))
            var pedalDone = false
            for p0 in euclideousNotesHitPitches(line: line, pool: pool, cfg: cfg, tick: tick, lane: lane, oct: notesOct, isRestHit: isRestHit, ranks: ranks, poly: nil, memo: &memo) {
                // the stack voices through the mode (rank-space transform mirrored in pitch form: the engine transforms the RANK;
                // here each voice's rank is recovered from the play list — use the engine's own voice fn on the voice's rank)
                var pitches = [p0]
                if rg.notes != .riff {
                    // recover the voice's rank: the stack resolves rank r at notesOct — invert riffResolve by scanning 1…pool.count+16
                    var vr = 0
                    var rr = 1
                    while rr <= pool.count * 3 { if riffResolve(rank: rr, oct: notesOct, n: pool.count, wrap: .fold, asc: { pool[$0] }) == p0 { vr = rr; break }; rr += 1 }
                    if vr > 0 {
                        if rg.notes == .flat, flatStack == 0 { flatStack = vr }
                        let fv = euclideousFillNotesVoice(mode: rg.notes, q0: vr, offset: offset, flatRank: flatStack, oddSlot: odd)
                        if fv.isPedal { if pedalDone { continue }; pedalDone = true }
                        pitches = []
                        var fvi = 0
                        while fvi < fv.count {
                            let fr = fvi == 0 ? fv.r0 : (fvi == 1 ? fv.r1 : fv.r2)
                            if fr > 0, let p = riffResolve(rank: fr, oct: notesOct, n: pool.count, wrap: .fold, asc: { pool[$0] }) {
                                let pp = p + (fv.octUp ? 12 : 0)
                                if (0...127).contains(pp), !pitches.contains(pp) { pitches.append(pp) }
                            }
                            fvi += 1
                        }
                    }
                }
                for p in pitches where (0...127).contains(p) {
                    out.notes.append(EuclideousFillRollNote(onset: hostBeat, length: max(0.002, slotLen * notesGate), pitch: p, vel: sv, fill: true, broken: broken, stack: true))
                }
            }
        }
    }
    return out
}

/// FILL POOL §5 (Paul 2026-12-12; replaces FILL · DRUMS §4's three rows) — the bar cell's prediction for a DRUM lane: six fixed rows, top to
/// bottom LAND · slot 1 · slot 2 · slot 3 · slot 4 · DRUM (`EuclideousFillDrumRow`). It mirrors the Router's pool branch with the same pure
/// functions and seeds — `euclideousFillPoolPick`, `euclideousFillDrumShuffleDraw`, HITS / BREAK / CHANCE / ROLL / SWELL, each side's velocity
/// walk × its part's MIX VEL — so the drawn notes are the notes the engine sends (`FillPoolRouterTests.testTheBarCellsPredictTheEngine`).
///   · outside a region: the lane's own drum on its hits, in DRUM (§5.2). The kit's notes aren't drawn.
///   · inside: each sounding slot's pick in its slot's row; GAPS's own-drum notes in DRUM (§5.3).
///   · LAND: the LAND note in LAND and the drum's hit (if the pattern has one) in DRUM, both flagged `land`.
/// A note whose part is switched off isn't drawn, as the engine doesn't send it: PLAY DRUM (`riffOn`) for the DRUM side, PLAY KIT reading on
/// (`swapOn` and `notesOn`) for the KIT side — except that a KIT-side slot with PLAY KIT reading off plays (and is drawn as) the lane's own drum,
/// in DRUM (KIT OFF, Paul 2026-12-12); a KIT-side LAND stays silent. The header's DRUM / KIT masters, solos and the MUTE tab are not mirrored (the melodic cells' limit).
/// `velocityGrid` nil ⇒ every walk reads its MAX. `stack` marks a KIT-side note.
enum EuclideousFillDrumRow { static let land = 0, drum = 5, count = 6; static func slot(_ s: Int) -> Int { 1 + max(0, min(3, s)) } }
func euclideousFillDrumRollBar(cfg: EuclideousWalkLaneConfig, line: EuclidLine, lane: Int,
                               bar b: Int, beatsPerBar: Double, originBeat: Double, template: String? = nil,
                               velocityGrid: [Int]? = nil, allChain: [UInt8] = [], as mode: EuclideousFillRollAs = .engine) -> EuclideousFillRollBar {
    var out = EuclideousFillRollBar()
    guard cfg.sub > 0, beatsPerBar > 0 else { return out }
    let cycleLen = euclidCycleLen(cfg.dir, n: cfg.n)
    let plan = EuclideousFillPlan(line: line, lane: lane, originBeat: originBeat, beatsPerBar: beatsPerBar, sub: cfg.sub, isDrum: true)
    let region = plan.active ? plan.region(bar: b, as: mode) : nil
    // lit-but-skipped (CHANCE said no): frame the would-be region, dashed (§3.6).
    if mode == .engine, plan.active, region == nil, plan.chanceSkips(bar: b) {   // FILL TWO: the bar's OWNER this cycle drew a skip (§2.4)
        out.skipped = true
        let E = Double(b + 1) * beatsPerBar; out.regionHi = E; out.regionLo = E - (plan.owner(bar: b) == 2 ? plan.two : plan.one).lengthFraction * beatsPerBar
    }
    let barLo = Double(b) * beatsPerBar, barHi = Double(b + 1) * beatsPerBar
    let originTick = Int64((originBeat / cfg.sub).rounded(.down))
    let drumOn = line.riffOnResolved, kitOn = line.swapOnResolved && line.notesOnResolved   // PLAY DRUM · PLAY KIT reading on
    let mainNote = Int(euclideousDrumNote(line, lane: lane))
    let poolNotes = line.fillPoolResolved(kit: line.drumPoolResolved(lane: lane, template: template)), kitBits = line.fillPoolKitBits, lit = line.fillPoolLitBits
    let drumWalk = line.drumWalk, kitWalk = line.kitWalk
    let drumMix = line.drumVelResolved, kitMix = line.drumNotesVelResolved
    /// The side's walk velocity at a step, as the engine reads it (`Router.euclideousDrumWalkVels`): the walk's column at the step's beat — anchored
    /// on the later of ALL and the row's own chain, STEP reading the lane's step, HIT the row's hit ordinal — the session velocity grid's level there.
    func walkVel(kit: Bool, tick: Int64, beat: Double) -> Int {
        let w = kit ? kitWalk : drumWalk
        guard let grid = velocityGrid else { return w.accent }
        var ord: Int64 = 0
        if w.every == .hit { ord = kit ? euclideousVelWalkHitOrdinal(cfg, tick: tick) : euclideousDrumRowHitOrdinal(cfg, tick: tick) }
        let col = w.column(atMusicalBeat: beat, beatsPerBar: beatsPerBar, allChain: allChain, stepBeats: cfg.sub, hitOrdinal: ord,
                           rowOrigin: euclideousDrumWalkRowOrigin(chains: cfg.chains, beat: beat, kitRow: kit), start: cfg.chains.startBeat)
        return w.velocity(column: col, ranks: grid)
    }
    func sent(_ v: Int, mix: Int, factor: Double = 1) -> Int { max(1, min(127, Int((Double(max(1, euclideousDrumMixScaled(v, mix: mix))) * factor).rounded()))) }
    // the previous bar's LAND: this bar's first step strikes the LAND note (§2.6) — and the lane's own drum only where the pattern has a hit.
    let landedInto = plan.active && (plan.region(bar: b - 1)?.land ?? false)
    // ---- the PLAIN span [barLo, region?.F ?? barHi): the lane's drum on each rhythm hit (the kit's own notes aren't drawn, §5.2) ----
    let plainHi = region?.F ?? barHi
    var t = Int64((barLo / cfg.sub - 1e-9).rounded(.up))
    while Double(t) * cfg.sub < plainHi - 1e-9 {
        let hostBeat = Double(t) * cfg.sub
        let info = euclideousLaneChainTick(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cycleLen, sub: cfg.sub, tick: t,
                                           chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep, hostBeat: hostBeat)
        let isLandStep = landedInto && hostBeat < barLo + cfg.sub - 1e-9
        let gate = max(0.002, cfg.sub * cfg.gate)
        if info.rawIsHit, drumOn {
            out.notes.append(EuclideousFillRollNote(onset: hostBeat, length: gate, pitch: mainNote, vel: sent(walkVel(kit: false, tick: t, beat: hostBeat), mix: drumMix),
                                                    land: isLandStep, drumRow: EuclideousFillDrumRow.drum))
        }
        if isLandStep {
            let kit = line.fillLandSourceResolved == .kit
            if kit ? kitOn : drumOn {
                out.notes.append(EuclideousFillRollNote(onset: hostBeat, length: gate, pitch: Int(line.fillLandNoteResolved),
                                                        vel: sent(euclideousFillSourceAccent(line, source: line.fillLandSourceResolved), mix: kit ? kitMix : drumMix),
                                                        land: true, stack: kit, drumRow: EuclideousFillDrumRow.land))
            }
        }
        t += 1
    }
    // ---- the FILL region: the pool's picks ----
    guard let rg = region else { return out }
    out.regionLo = rg.F; out.regionHi = rg.E
    if rg.breakOn { out.breakLo = rg.E - rg.D / 4; out.breakHi = rg.E }
    let N = euclideousFillCount(rg, origin: originBeat, sub: cfg.sub)
    guard N > 0 else { return out }
    let order = line.fillDrumOrderResolved
    var gaps = 0   // §2.2 GAPS: the sounding non-hit slots so far, in time order — exactly the Router's per-lane counter
    for s in 0..<N {
        let contentK = euclideousFillSourceStep(rg, origin: originBeat, sub: cfg.sub, count: N, slot: s, shuffle: nil)   // a DRUM plan's step order is forward ⇒ j0 + s
        let tick = contentK + originTick
        let hostBeat = euclideousFillSlotHostBeat(rg, origin: originBeat, sub: cfg.sub, slot: s)
        let slotLen = euclideousFillStepHostLength(rg, origin: originBeat, sub: cfg.sub, slot: s)
        if euclideousFillBreakDrops(rg, hostBeat: hostBeat) { continue }   // BREAK: the slot strikes nothing (it still counts for RUN's k)
        let info = euclideousLaneChainTick(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cycleLen, sub: cfg.sub, tick: tick,
                                           chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep || rg.hits != .keep, hostBeat: hostBeat)
        let sounds: Bool
        switch rg.hits { case .keep: sounds = info.rawIsHit; case .all: sounds = true; case .flip: sounds = !info.rawIsHit; case .build: sounds = s >= (N + 1) / 2 ? true : info.rawIsHit }
        guard sounds else { continue }
        let shuffleR = order == .shuffle ? euclideousFillDrumShuffleDraw(lane: lane, bar: b, slot: s) : 0
        let pick = euclideousFillPoolPick(k: s, N: N, lit: lit, order: order, isRhythmHit: info.rawIsHit, nonHitIndex: gaps, shuffleR: shuffleR)
        if !info.rawIsHit { gaps += 1 }
        let kitSide = pick != euclideousFillPoolLaneDrum && kitBits & (UInt8(1) << UInt8(pick)) != 0
        let kit = kitSide && kitOn
        let ownDrum = pick == euclideousFillPoolLaneDrum || (kitSide && !kitOn)   // KIT OFF: a KIT-side slot plays the lane's own drum while PLAY KIT reads off
        guard kit || drumOn else { continue }
        let swell = euclideousFillSwellFactor(swell: rg.swell, slot: s, count: N)
        let vel = sent(walkVel(kit: kit, tick: tick, beat: hostBeat), mix: kit ? kitMix : drumMix, factor: swell)
        let note = ownDrum ? mainNote : Int(poolNotes[pick])
        let row = ownDrum ? EuclideousFillDrumRow.drum : EuclideousFillDrumRow.slot(pick)
        let rollN = max(1, euclideousFillRollCount(roll: rg.roll, slot: s, count: N))   // ROLL: the slot's strikes, evenly through it (the fill's own, as built)
        let subLen = slotLen / Double(rollN)
        for r in 0..<rollN {
            out.notes.append(EuclideousFillRollNote(onset: hostBeat + Double(r) * subLen, length: max(0.002, subLen * cfg.gate), pitch: note, vel: vel, fill: true, stack: kit, drumRow: row))
        }
    }
    return out
}

/// The riff notes a lane's fill plays across bars [fromBar, toBar). Empty when the lane does not fill (neutral / unlit / no pool).
func euclideousFillPreviewNotes(cfg: EuclideousWalkLaneConfig, line: EuclidLine, lane: Int,
                                pool: [Int], riffOct: Int, baseVel: Int, ranks: [Int],
                                fromBar: Int, toBar: Int, beatsPerBar: Double, originBeat: Double) -> [EuclideousFillPreviewNote] {
    guard line.usesFill, cfg.sub > 0, beatsPerBar > 0, !pool.isEmpty, !ranks.isEmpty, toBar > fromBar else { return [] }
    let plan = EuclideousFillPlan(line: line, lane: lane, originBeat: originBeat, beatsPerBar: beatsPerBar, sub: cfg.sub)
    guard plan.active else { return [] }
    let cycleLen = euclidCycleLen(cfg.dir, n: cfg.n)
    let originTick = Int64((originBeat / cfg.sub).rounded(.down))
    var out: [EuclideousFillPreviewNote] = []
    var shuf = [Int](repeating: 0, count: euclideousFillReverseCap)
    var memo = EuclideousKeptMemo()      // the stack count's checkpoint, handed on from hit to hit
    // A PITCH-borrowing lane (SHADOW / ECHO) plays its source's notes, not its own riff / stack — not mirrored here.
    let borrowing = line.listenPitchResolved == .shadow || line.listenPitchResolved == .echo
    let riffLive = cfg.riffOn && !borrowing
    // NOTES-layer (stack) context — mirrors laneGhostPlans: live only when the layer is on and not borrowing.
    let notesLive = euclideousNotesLayerIsOn(line) && !borrowing
    let notesOct = max(-2, min(2, line.octaveResolved))
    let notesGate = line.notesGateResolved
    let notesVel = line.notesVelocityResolved

    // The grid rank the walk reads at an ordinal (0 = a rest). `extra` is the RANKS-SHAPE climb.
    func rawRankAt(_ advOrd: Int64) -> Int {
        let playedStep = euclideousRiffColumn(ordinal: advOrd, every: cfg.every, direction: cfg.riffDir, length: cfg.length, stride: cfg.stride, shift: cfg.rotate, seed: cfg.seed, columns: cfg.columns)
        return (playedStep >= 0 && playedStep < ranks.count) ? ranks[playedStep] : 0
    }
    // The riff pitch at a walk ordinal (nil = a rest or out of MIDI range).
    func pitchAt(advOrd: Int64, extra: Int) -> Int? {
        let rawRank = rawRankAt(advOrd)
        guard rawRank >= 1 else { return nil }
        let rank = (cfg.invert ? 9 - rawRank : rawRank) + cfg.transpose + extra
        guard rank >= 1, let p = riffResolve(rank: rank, oct: riffOct, n: pool.count, wrap: .fold, asc: { pool[$0] }), (0...127).contains(p) else { return nil }
        return p
    }

    for b in fromBar..<toBar {
        guard let region = plan.region(bar: b) else { continue }
        let N = euclideousFillCount(region, origin: originBeat, sub: cfg.sub)
        guard N > 0 else { continue }
        let hitsActive = region.hits != .keep
        if region.order == .shuffle, euclideousFillOrderBuffered(region, count: N) { euclideousFillShuffle(lane: lane, bar: b, count: N, into: &shuf) }
        for s in 0..<N {
            let contentK = euclideousFillSourceStep(region, origin: originBeat, sub: cfg.sub, count: N, slot: s, shuffle: region.order == .shuffle ? shuf : nil)
            let tick = contentK + originTick
            let hostBeat = euclideousFillSlotHostBeat(region, origin: originBeat, sub: cfg.sub, slot: s)
            let slotLen = euclideousFillStepHostLength(region, origin: originBeat, sub: cfg.sub, slot: s)
            let broken = euclideousFillBreakDrops(region, hostBeat: hostBeat)
            let info = euclideousLaneChainTick(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cycleLen, sub: cfg.sub, tick: tick,
                                               chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep || hitsActive, hostBeat: hostBeat)
            let rawIsHit = region.hits == .all ? true : (region.hits == .flip ? !info.rawIsHit : info.rawIsHit)   // §2.3
            guard rawIsHit else { continue }                                                                      // no rhythm hit (SKIP; TIE / REPEAT not previewed)
            let swell = euclideousFillSwellFactor(swell: region.swell, slot: s, count: N)
            let isRestHit = rawRankAt(info.advOrd) < 1                                                            // the riff column is a rest → the NOTES layer's RESTS mode fires
            // RIFF layer — a note per ROLL strike (nil when the column is a grid rest; skipped when the riff is off / borrowed)
            if riffLive, let pitch = pitchAt(advOrd: info.advOrd, extra: euclideousFillRankOffset(ranks: region.ranks, slot: s, count: N, shape: region.shape)) {
                let vel = max(1, min(127, Int((Double(baseVel) * swell).rounded())))
                let rollN = max(1, euclideousFillRollCount(roll: region.roll, slot: s, count: N))
                let subLen = slotLen / Double(rollN)
                for r in 0..<rollN {
                    out.append(EuclideousFillPreviewNote(bar: b, onset: hostBeat + Double(r) * subLen, length: max(0.002, subLen * cfg.gate), pitch: pitch, vel: vel, broken: broken))
                }
            }
            // NOTES (stack) layer — the same euclideousNotesHitPitches the Router's body runs, struck at the hit's onset (WHEN / CHANCE / the play list inside); the swell scales it like the riff
            if notesLive {
                let sv = max(1, min(127, Int((Double(notesVel) * swell).rounded())))
                for p in euclideousNotesHitPitches(line: line, pool: pool, cfg: cfg, tick: tick, lane: lane, oct: notesOct, isRestHit: isRestHit, ranks: ranks, poly: nil, memo: &memo) where (0...127).contains(p) {
                    out.append(EuclideousFillPreviewNote(bar: b, onset: hostBeat, length: max(0.002, slotLen * notesGate), pitch: p, vel: sv, broken: broken, stack: true))
                }
            }
        }
        // §2.6 LAND: the rejoin accent note at E (a ×1 step, vel ×1.3, gate ×2, forced strike) — only when the riff is live and the walk's column there has a rank.
        if region.land, riffLive {
            let tickE = Int64((region.E / cfg.sub + 1e-9).rounded(.down))
            let infoE = euclideousLaneChainTick(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cycleLen, sub: cfg.sub, tick: tickE,
                                                chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep, hostBeat: region.E)
            if let pitch = pitchAt(advOrd: infoE.advOrd, extra: 0) {
                out.append(EuclideousFillPreviewNote(bar: b, onset: region.E, length: max(0.002, cfg.sub * cfg.gate * 2), pitch: pitch,
                                                     vel: max(1, min(127, Int((Double(baseVel) * 1.3).rounded()))), land: true))
            }
        }
    }
    return out
}
