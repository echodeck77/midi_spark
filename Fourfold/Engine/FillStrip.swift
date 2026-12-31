//  FillStrip.swift
//  MINI SPLIT (ferry 2026-12-31, `Docs/ferry-mini-split.md`) §6: A FILL ON THE LANE STRIPS, in Mini Melodic. What each turn of a fill plays and on which step, from the functions and the seeds the Router and the FILL tab's
//  roll use (`EuclideousFillPlan`, `euclideousFillSourceStep`, `euclideousLaneChainTick`, `euclideousNotesHitPitches`), and the strip's hits with a fill drawn as it is played. Drawing only: nothing here is read by the engine.
//  Worked out once for each fill (`EuclideousFillStrip`, one a lane, kept while its settings and its bars are the same); a frame only looks up the beat.

import Foundation

/// One turn (a slot in time order) of a fill: the step it plays, whether it sounds, and the riff and stack ranks it plays.
struct EuclideousFillStripTurn: Equatable {
    var start: Double
    /// The lane tick it plays, that tick's step box, and the pass (the leg, under PING-PONG) the tick stands in: `pass` counts sweeps of `n` from the rhythm's origin.
    var tick: Int64, box: Int, pass: Int64
    var sounds = false
    /// The riff column (1-based; nil: none is read), its rank, and a CHORD's other ranks. No rank: the riff is silent on this turn.
    var column: Int? = nil, rank: Int? = nil, extraRanks: [Int] = []
    var stackRanks: [Int] = []
}
/// One bar's fill region: from F to E, its turns in time order, and whether LAND plays the first step after it.
struct EuclideousFillStripBar: Equatable { var lo: Double, hi: Double, land: Bool, turns: [EuclideousFillStripTurn] }

/// The fills of `bars`, as the engine plays them. MONO MELODIC lanes (Mini Melodic's).
func euclideousFillStripBars(cfg: EuclideousWalkLaneConfig, line: EuclidLine, lane: Int, pool: [Int], ranks: [Int], bars: ClosedRange<Int>, beatsPerBar: Double) -> [EuclideousFillStripBar] {
    guard cfg.sub > 0, beatsPerBar > 0, line.usesFill, line.laneModeResolved != .drum else { return [] }
    let cycle = euclidCycleLen(cfg.dir, n: cfg.n), stackOn = euclideousNotesLayerIsOn(line), oct = max(-2, min(2, line.octaveResolved)), slice = pool.map { (note: $0, vel: UInt8(100)) }[...]
    var memo = EuclideousKeptMemo(), out: [EuclideousFillStripBar] = []
    for bar in bars where bar >= 0 {
        // the origin is read inside the region, as the Router and the comet read it: a restart moves it
        let probe = Double(bar + 1) * beatsPerBar - line.fillLengthFraction * beatsPerBar
        let origin = cfg.chains.hasRhythmRestarts ? cfg.chains.rhythmOriginBeat(probe) : 0
        let plan = EuclideousFillPlan(line: line, lane: lane, originBeat: origin, beatsPerBar: beatsPerBar, sub: cfg.sub)
        guard let rg = plan.region(bar: bar) else { continue }
        let N = euclideousFillCount(rg, origin: origin, sub: cfg.sub), h = (N + 1) / 2, originTick = Int64((origin / cfg.sub).rounded(.down))
        var shuffle: [Int]? = nil
        if rg.order == .shuffle, euclideousFillOrderBuffered(rg, count: N) { var s = [Int](repeating: 0, count: euclideousFillReverseCap); euclideousFillShuffle(lane: lane, bar: bar, count: N, into: &s); shuffle = s }
        func rawRank(_ ord: Int64) -> (column: Int, rank: Int) {
            let c = euclideousRiffColumn(ordinal: ord, every: cfg.every, direction: cfg.riffDir, length: cfg.length, stride: cfg.stride, shift: cfg.rotate, seed: cfg.seed, columns: cfg.columns)
            return (c, c >= 0 && c < ranks.count ? ranks[c] : 0)
        }
        var turns: [EuclideousFillStripTurn] = [], flatRiff = 0, flatStack = 0
        for s in 0..<max(0, N) {
            let tick = euclideousFillSourceStep(rg, origin: origin, sub: cfg.sub, count: N, slot: s, shuffle: shuffle) + originTick, beat = euclideousFillSlotHostBeat(rg, origin: origin, sub: cfg.sub, slot: s)
            let info = euclideousLaneChainTick(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cycle, sub: cfg.sub, tick: tick, chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep || rg.hits != .keep, hostBeat: beat)
            var turn = EuclideousFillStripTurn(start: beat, tick: tick, box: euclidReadIndex(info.raw, n: cfg.n, dir: cfg.dir), pass: Int64((Double(info.localT) / Double(cfg.n)).rounded(.down)))
            let plays: Bool
            switch rg.hits { case .keep: plays = info.rawIsHit; case .all: plays = true; case .flip: plays = !info.rawIsHit; case .build: plays = s >= h || info.rawIsHit }
            turn.sounds = plays && !euclideousFillBreakDrops(rg, hostBeat: beat)
            if plays {
                let raw = rawRank(info.advOrd), offset = euclideousFillRankOffset(ranks: rg.ranks, slot: s, count: N, shape: rg.shape), odd = s % 2 == 1
                if raw.column >= 0 { turn.column = raw.column + 1 }
                let q0 = raw.rank >= 1 ? (cfg.invert ? 9 - raw.rank : raw.rank) + cfg.transpose : 0
                if cfg.riffOn, q0 >= 1 {
                    if rg.notes == .flat, flatRiff == 0 { flatRiff = q0 }
                    let v = euclideousFillNotesVoice(mode: rg.notes, q0: q0, offset: offset, flatRank: flatRiff, oddSlot: odd)
                    turn.rank = v.r0; if v.count == 3 { turn.extraRanks = [v.r1, v.r2] }
                }
                if stackOn, !pool.isEmpty {
                    var pedal = false
                    for p in euclideousNotesHitPitches(line: line, pool: pool, cfg: cfg, tick: tick, lane: lane, oct: oct, isRestHit: raw.rank < 1, ranks: ranks, poly: nil, memo: &memo) {
                        var r = Int(euclideousPoolRankOf(slice, note: p))
                        if rg.notes != .riff, r > 0 {
                            if rg.notes == .flat, flatStack == 0 { flatStack = r }
                            let v = euclideousFillNotesVoice(mode: rg.notes, q0: r, offset: offset, flatRank: flatStack, oddSlot: odd)
                            if v.isPedal { if pedal { continue }; pedal = true }
                            r = v.r0
                            if v.count == 3 { for x in [v.r1, v.r2] where (1...8).contains(x) && !turn.stackRanks.contains(x) { turn.stackRanks.append(x) } }
                        }
                        if (1...8).contains(r), !turn.stackRanks.contains(r) { turn.stackRanks.append(r) }
                    }
                    turn.stackRanks.sort()
                }
            }
            turns.append(turn)
        }
        out.append(EuclideousFillStripBar(lo: rg.F, hi: rg.E, land: rg.land, turns: turns))
    }
    return out
}

/// §6.2, §6.3: the strip's hits at `beat`, with every step whose time is in a fill's region as the fill plays it. `hits`: the pass on show as the pattern has it, its first step at `passTick`. `playhead`: the step a fill's turn
/// is on now (nil outside a fill: the comet's own).
/// The pass on show is the one holding the step now playing, so a ×2 or ×4 fill runs through several. A step takes the last of its turns to have started, or the first one coming; no turn: a rest. LAND's step is a hit.
/// A lit bar that CHANCE skips has no region (`EuclideousFillPlan.region`), so it is the pattern's.
func euclideousFillStripHits(_ hits: [EuclideousStripHit], bars: [EuclideousFillStripBar], beat: Double, passTick: Int64, cfg: EuclideousWalkLaneConfig) -> (hits: [EuclideousStripHit], playhead: Int?) {
    let n = cfg.n
    guard !bars.isEmpty, n > 0, hits.count >= n else { return (hits, nil) }
    let playing = bars.firstIndex { beat >= $0.lo - 1e-9 && beat < $0.hi - 1e-9 }
    let now = playing.flatMap { i in bars[i].turns.last { $0.start <= beat + 1e-9 } ?? bars[i].turns.first }
    let cycle = euclidCycleLen(cfg.dir, n: n)
    func info(_ t: Int64, _ at: Double?) -> (box: Int, pass: Int64) {
        let i = euclideousLaneChainTick(buf: cfg.buf, n: n, dir: cfg.dir, cycleLen: cycle, sub: cfg.sub, tick: t, chains: cfg.chains, legacySpanBeats: cfg.spanBeats, advanceStep: cfg.advanceStep, hostBeat: at)
        return (euclidReadIndex(i.raw, n: n, dir: cfg.dir), Int64((Double(i.localT) / Double(n)).rounded(.down)))
    }
    // the first tick of the pass on show: the one the plan has, or the one the current turn stands in
    var first = passTick, pass = info(passTick, nil).pass
    if let now { pass = now.pass; first = now.tick; while first > now.tick - Int64(n), info(first - 1, now.start).pass == pass { first -= 1 } }
    var out = hits
    for k in 0..<n {
        let t = first + Int64(k), time = Double(t) * cfg.sub, box = info(t, now?.start).box
        guard box < out.count else { continue }
        var turn: EuclideousFillStripTurn? = nil, inside = false
        for (i, b) in bars.enumerated() {
            let within = time >= b.lo - 1e-9 && time < b.hi - 1e-9
            if within { inside = true }
            guard within || i == playing else { continue }      // a fast fill reads steps past its own bar: they are its own only while it plays
            for u in b.turns where u.tick == t { if turn == nil || u.start <= beat + 1e-9 { turn = u } }
        }
        let landed = !inside && bars.contains { $0.land && abs(time - $0.hi) < cfg.sub - 1e-9 && time >= $0.hi - 1e-9 }
        if let u = turn {
            guard u.sounds else { out[box] = EuclideousStripHit(); continue }
            var h = EuclideousStripHit(kind: u.rank == nil ? .gap : .hit, column: u.column, tick: k)
            if let r = u.rank, let c = u.column { h.chip = EuclideousStripChip(rank: max(1, min(8, r)), column: c, hollow: false, grey: false); h.extraRanks = u.extraRanks.filter { (1...8).contains($0) } }
            h.predictedStackRanks = u.stackRanks; out[box] = h
        } else if inside { out[box] = EuclideousStripHit() }
        else if landed, out[box].kind == .rhythmRest { out[box].kind = .gap; out[box].tick = k }
    }
    return (out, now?.box)
}

/// The step a note struck at `beat` belongs to while a fill plays: its turn's own (nil outside a fill). A frame's draw places the sounding rings by it.
func euclideousFillStripStep(_ bars: [EuclideousFillStripBar], at beat: Double) -> Int? {
    bars.first { beat >= $0.lo - 1e-6 && beat < $0.hi - 1e-6 }.flatMap { b in b.turns.last { $0.start <= beat + 1e-3 }?.box }
}

/// Each lane's fills, one entry a bar, kept while what they are made from is the same. A frame only reads it; a bar is worked out the first time it is asked for.
final class EuclideousFillStripMemo {
    private struct Key: Hashable { var lane: Int, bar: Int }
    private var kept: [Key: (key: UInt64, bars: [EuclideousFillStripBar])] = [:]
    private(set) var made = 0      // how many have been worked out (the tests')
    func bars(lane: Int, bar: Int, key: UInt64, make: () -> [EuclideousFillStripBar]) -> [EuclideousFillStripBar] {
        let k = Key(lane: lane, bar: bar)
        if let e = kept[k], e.key == key { return e.bars }
        if kept.count > 256 { kept.removeAll() }
        let b = make(); made += 1; kept[k] = (key, b); return b
    }
}
