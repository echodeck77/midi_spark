//  StackCountTests.swift
//  Paul 2026-12-23: "I sometimes see at least two cells lit but only one is sounding. I add a third cell and it starts cycling as normal."
//
//  The STACK's sequence (ORDER / VOICES / SPREAD and the rest) used to move on at every HIT, whether the stack played it or not, and a GAP step took the number of the hit before it. So a stack that leaves steps out (a one-sided
//  WHEN, GAP, FIRST) could meet the same one of two lit cells for ever. Now it moves on at the steps the stack KEEPS: `euclideousNotesKeptOrdinal`, the one count the Router and every display ask.
//    1. the count against a step-by-step replay of the rule, on every path it takes, with and without its checkpoint
//    2. the real Router: whatever is left out, the cells sound in their order, none twice and none missed
//    3. the displays' answer (`euclideousNotesHitPitches`) is what the Router struck

import XCTest

final class StackCountTests: XCTestCase {
    private struct Rng { var s: UInt64
        mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
        mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.upperBound - r.lowerBound + 1)) }
        mutating func bool(_ p: Double = 0.5) -> Bool { Double(next() % 10_000) / 10_000 < p } }

    // MARK: 1. the count, against the rule spelled out

    /// The rule replayed one step at a time: is step `tick` one the stack plays, and how many has it played since the melody origin (and since the last 1024-step seam), this one included?
    /// A pass starts where the pattern does and at every RESET; only its first chosen step counts under FIRST, also when that one fell before the melody origin.
    private func replay(_ buf: [Bool], _ w: EuclideousNotesWalk, _ rule: EuclideousNotesRule, _ columns: EuclideousNotesColumns, to tick: Int64) -> (plays: Bool, sinceOrigin: Int64, sinceSeam: Int64, steps: Int64) {
        func phase(_ t: Int64) -> EuclideousLaneChainPhase {
            euclideousLaneChainPhase(buf: buf, n: w.n, dir: w.dir, cycleLen: w.cycleLen, sub: w.sub, tick: t, chains: w.chains, legacySpanBeats: w.legacySpanBeats)
        }
        let here = phase(tick)
        var origin = here.gridOn ? here.originTickM : tick - here.localT
        if here.gridOn, w.chains.hasMelodyRestarts, phase(origin).originTickM != origin { origin += 1 }      // the restart fell between two steps: the one it is marked on belongs to the old melody
        let seam = origin + (tick - origin) / 1024 * 1024
        var used = false, reset: Int64? = nil, plays = false, a: Int64 = 0, b: Int64 = 0
        var t = origin - Int64(phase(origin).raw)                                    // the pass the origin falls in
        while t <= tick {
            let p = phase(t)
            if p.raw == 0 || reset != t - p.localT { used = false }                   // a new pass: the pattern has come round, or the rhythm was RESET since the last step (perhaps between the two)
            reset = t - p.localT
            var chosen = rule.gapOn
            if p.rawIsHit {
                let o = euclideousLaneChainTick(buf: buf, n: w.n, dir: w.dir, cycleLen: w.cycleLen, sub: w.sub, tick: t, chains: w.chains, legacySpanBeats: w.legacySpanBeats, advanceStep: w.advanceStep).advOrd
                let trigger: EuclideousPolyTrigger = w.columns > 8 ? euclideousPolyTrigger(riffDir: w.riffDir, length: w.length, stride: w.stride, every: w.every, ordinal: o) : .starts
                let rest = rule.rests.isRest(columns.column(w, tick: t, ordinal: o), trigger)
                chosen = rule.when & (rest ? 0b10 : 0b01) != 0
            }
            plays = chosen && !(rule.firstOn && used)
            if chosen { used = true }
            if plays, t >= origin { a += 1 }
            if plays, t >= seam { b += 1 }
            t += 1
        }
        return (plays, a, b, tick - origin)
    }

    private func randomChains(_ r: inout Rng, sub: Double, cycleLen: Int) -> EuclideousLaneRestartChains {
        var c = EuclideousLaneRestartChains.off
        c.barBeats = 4; c.lapBeats = Double(cycleLen) * sub
        switch r.int(0...5) {
        case 0: break
        case 1: c.rhythm = .from([1])                                                // the rhythm restarts every bar
        case 2: c.rhythm = .from([UInt8(r.int(2...4))])
        case 3: c.melody = .from([1])                                                // the melody starts over every pass
        case 4: c.melody = .from([UInt8(r.int(2...4))])
        default: c.rhythm = .from([UInt8(r.int(1...3))]); c.melody = .from([UInt8(r.int(1...3))])
        }
        return c
    }

    func testTheCountIsTheReplayedRuleOnEveryPath() {
        var r = Rng(s: 0x57AC_4B00)
        var seen = Checked(), scheduled = 0
        for trial in 0..<2_500 {
            let n = r.int(1...16), dir: EuclidDir = [.fwd, .bkw, .pingpong][r.int(0...2)], cycleLen = euclidCycleLen(dir, n: n)
            var buf = (0..<n).map { _ in r.bool(0.55) }
            if r.bool(0.95), !buf.contains(true) { buf[r.int(0...(n - 1))] = true }
            let sub = [0.25, 0.5, 1.0, 1.0 / 3, 0.75][r.int(0...4)], poly = r.bool(0.3)
            let w = EuclideousNotesWalk(n: n, dir: dir, cycleLen: cycleLen, sub: sub, chains: randomChains(&r, sub: sub, cycleLen: cycleLen), legacySpanBeats: r.bool(0.1) ? Double(r.int(1...4)) * 4 : 0,
                                        advanceStep: r.bool(0.2), riffDir: [.forward, .reverse, .pendulum, .pingpong][r.int(0...3)], stride: r.int(1...5), length: r.int(1...(poly ? 16 : 8)), rotate: r.int(0...7), seed: 0,
                                        every: r.int(1...8), columns: poly ? 16 : 8)
            var rule = EuclideousNotesRule(when: UInt8(r.int(1...3)), gapOn: r.bool(0.4), firstOn: r.bool(0.4))
            if poly { rule.rests.starts = UInt16(truncatingIfNeeded: r.next()); rule.rests.ends = UInt16(truncatingIfNeeded: r.next()); rule.rests.both = rule.rests.starts & rule.rests.ends }
            else { let ranks = (0..<8).map { _ in r.bool(0.45) ? 0 : r.int(1...8) }; rule.rests = EuclideousRestColumns(mono: { $0 < 8 ? ranks[$0] : 0 }) }
            var columns = EuclideousNotesColumns()
            switch r.int(0...7) {
            case 0: columns.shift = Int64(r.int(1...7))                               // after a ribbon CONTINUE
            case 1: columns.loopLow = r.int(1...8); columns.loopHigh = r.int(1...8); columns.loopStart = Int64(r.int(0...30))      // under a ribbon LOOP
            default: break
            }
            check(buf, w, rule, columns, &r, &seen, "trial \(trial)")
        }
        // …and on the walks the page and the Router really hand over: restarts counted in hits, bars, the lane's passes, another lane's passes and riffs, WITH RHYTHM and ALL, read from the schedule
        for trial in 0..<700 {
            var lines = (0..<4).map { _ -> EuclidLine in
                let n = r.int(1...16)
                var l = EuclidLine(target: 0, pulses: r.int(1...n), steps: n, rate: [.r1_16, .r1_8, .r1_8d, .r1_8t, .r1_16d, .r1_4][r.int(0...5)], useRiff: true, sourceMode: .midi)
                l.direction = [.fwd, .bkw, .pingpong][r.int(0...2)]; l.riffLength = r.int(1...8); l.riffDir = [.forward, .reverse, .pendulum, .pingpong][r.int(0...3)]; l.riffStride = r.int(1...3)
                l.riffAdvanceEvery = r.int(1...3); l.riffAdvanceStep = r.bool(0.2); l.riffRotate = r.int(0...7)
                return l
            }
            if r.bool(0.7) { lines[0].restartRhythmBars = [UInt8(r.int(1...4))]; lines[0].restartRhythmUnit = [.bar, .pass, .riff][r.int(0...2)]; lines[0].restartRhythmSource = r.int(1...3) }
            switch r.int(0...4) {
            case 0: lines[0].restartMelodyWithRhythm = true
            case 1: lines[0].restartMelodyPasses = [UInt8(r.int(1...6))]; lines[0].restartMelodyUnit = .hit
            case 2: lines[0].restartMelodyPasses = [UInt8(r.int(1...4))]; lines[0].restartMelodyUnit = .bar
            case 3: lines[0].restartMelodyPasses = [UInt8(r.int(1...4))]; lines[0].restartMelodyUnit = .pass; lines[0].restartMelodySource = r.int(0...3)
            default: break
            }
            let bar = [4.0, 4.0, 3.0, 3.5][r.int(0...3)]
            let set = euclideousBuildRestartScheduleSet(euclideousScheduleInputs(lines: lines, barBeats: bar, defaultRateBeats: 0.25, riffColumns: 8, allChain: r.bool(0.2) ? [UInt8(r.int(1...4))] : []), engagedMask: 0)
            guard let cfg = euclideousWalkLaneConfig(lane: 0, lines: lines, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8, defaultRateBeats: 0.25, beatsPerBar: bar, scheduleSet: set) else { XCTFail("trial \(trial): no walk"); continue }
            if cfg.chains.schedule != nil { scheduled += 1 }
            let ranks = (0..<8).map { _ in r.bool(0.45) ? 0 : r.int(1...8) }
            let rule = EuclideousNotesRule(when: UInt8(r.int(1...3)), gapOn: r.bool(0.4), firstOn: r.bool(0.5), rests: EuclideousRestColumns(mono: { $0 < 8 ? ranks[$0] : 0 }))
            check(cfg.buf, euclideousNotesWalk(from: cfg), rule, EuclideousNotesColumns(), &r, &seen, "schedule trial \(trial) bar \(bar)")
        }
        print("STACK COUNT: \(seen.checked) steps checked, \(seen.plain) on plain lanes, \(seen.played) played, \(seen.firsts) with FIRST, \(seen.gaps) with GAP, \(seen.overSeam) past 1024 steps; \(scheduled) lanes on a schedule")
        XCTAssertGreaterThan(seen.played, 5_000); XCTAssertGreaterThan(seen.overSeam, 1_000); XCTAssertGreaterThan(seen.firsts, 5_000); XCTAssertGreaterThan(seen.gaps, 5_000); XCTAssertGreaterThan(scheduled, 300)
    }
    private struct Checked { var checked = 0, plain = 0, played = 0, firsts = 0, gaps = 0, overSeam = 0 }
    /// Ten steps of one lane, wandering as a transport does (on, back round a loop, far ahead): the count, the same from a fresh checkpoint, and whether the step plays at all.
    private func check(_ buf: [Bool], _ w: EuclideousNotesWalk, _ rule: EuclideousNotesRule, _ columns: EuclideousNotesColumns, _ r: inout Rng, _ seen: inout Checked, _ name: String) {
        var memo = EuclideousKeptMemo(), tick = Int64(r.int(0...40))
        for _ in 0..<10 {
            let want = replay(buf, w, rule, columns, to: tick), adv = euclideousNotesHitOrdinal(buf: buf, w: w, tick: tick)
            let got = euclideousNotesKeptOrdinal(buf: buf, w: w, tick: tick, advOrd: adv, rule: rule, columns: columns, memo: &memo)
            var fresh = EuclideousKeptMemo()
            let story = "\(name) tick \(tick): when \(rule.when) gap \(rule.gapOn) first \(rule.firstOn) n \(w.n) \(w.dir) sub \(w.sub) step \(w.advanceStep) every \(w.every) rhythm \(w.chains.rhythm.links) melody \(w.chains.melody.links) schedule \(w.chains.schedule != nil) shift \(columns.shift) loop \(columns.loopLow)"
            XCTAssertEqual(got, euclideousNotesKeptOrdinal(buf: buf, w: w, tick: tick, advOrd: adv, rule: rule, columns: columns, memo: &fresh), "\(story): the checkpoint changes nothing")
            if rule.isPlain { XCTAssertEqual(got, adv, story); seen.plain += 1 }
            else if want.steps < 1024 { XCTAssertEqual(got, max(0, want.sinceOrigin - 1), story) }
            else { XCTAssertTrue(got == max(0, want.sinceOrigin - 1) || got == max(0, want.sinceSeam - 1), "\(story): \(got), not \(want.sinceOrigin - 1) or \(want.sinceSeam - 1)"); seen.overSeam += 1 }
            // whether the step plays at all: chosen, and its pass not used
            let here = euclideousLaneChainTick(buf: buf, n: w.n, dir: w.dir, cycleLen: w.cycleLen, sub: w.sub, tick: tick, chains: w.chains, legacySpanBeats: w.legacySpanBeats, advanceStep: w.advanceStep)
            let chosen = here.rawIsHit ? rule.takesHit(w, column: columns.column(w, tick: tick, ordinal: here.advOrd), ordinal: here.advOrd) : rule.gapOn
            XCTAssertEqual(chosen && !(rule.firstOn && euclideousNotesPassIsUsed(buf: buf, w: w, tick: tick, rule: rule, columns: columns)), want.plays, "\(story): plays")
            seen.checked += 1; if want.plays { seen.played += 1 }; if rule.firstOn { seen.firsts += 1 }; if rule.gapOn { seen.gaps += 1 }
            switch r.int(0...9) {
            case 0: tick = max(0, tick - Int64(r.int(1...60)))                    // a loop back
            case 1: tick += Int64(r.int(200...1500))                              // far ahead, over the seam
            default: tick += Int64(r.int(1...5))
            }
        }
    }

    /// Paul's own case, by hand: eight steps, hits on 1, 3, 5 and 7, two lit cells. Under GAP the stack plays all eight; under FIRST one a pass; NOTE over a riff with every other column empty plays two a pass.
    func testTheCountByHand() {
        let buf = [true, false, true, false, true, false, true, false]
        let w = EuclideousNotesWalk(n: 8, dir: .fwd, cycleLen: 8, sub: 0.5, chains: .off, legacySpanBeats: 0, advanceStep: false, riffDir: .forward, stride: 1, length: 8, rotate: 0, seed: 0, every: 1)
        func numbers(_ rule: EuclideousNotesRule, at ticks: [Int64], walk: EuclideousNotesWalk? = nil) -> [Int64] {
            var memo = EuclideousKeptMemo()
            return ticks.map { euclideousNotesKeptOrdinal(buf: buf, w: walk ?? w, tick: $0, advOrd: euclideousNotesHitOrdinal(buf: buf, w: walk ?? w, tick: $0), rule: rule, memo: &memo) }
        }
        XCTAssertEqual(numbers(EuclideousNotesRule(), at: [0, 2, 4, 6, 8]), [0, 1, 2, 3, 4], "every hit: the hit's own number, as ever")
        XCTAssertEqual(numbers(EuclideousNotesRule(gapOn: true), at: [0, 1, 2, 3, 4, 5, 6, 7, 8]), [0, 1, 2, 3, 4, 5, 6, 7, 8], "GAP: every step (it was 0 0 2 2 4 4 6 6)")
        XCTAssertEqual(numbers(EuclideousNotesRule(firstOn: true), at: [0, 8, 16, 24]), [0, 1, 2, 3], "FIRST: one a pass (it was 0 4 8 12)")
        let everyOther = EuclideousRestColumns(mono: { [1, 0, 3, 0, 5, 0, 7, 0][$0 % 8] })
        XCTAssertEqual(numbers(EuclideousNotesRule(when: 0b01, rests: everyOther), at: [0, 4, 8, 12]), [0, 1, 2, 3], "NOTE: the hits on a note (it was 0 2 4 6)")
        XCTAssertEqual(numbers(EuclideousNotesRule(when: 0b10, rests: everyOther), at: [2, 6, 10, 14]), [0, 1, 2, 3], "REST: the hits on a rest (it was 1 3 5 7)")
        // the rhythm restarting every pass used to make every pass look like the first, so FIRST never played again
        var everyBar = w; everyBar.chains.rhythm = .from([1]); everyBar.chains.barBeats = 4; everyBar.chains.lapBeats = 4
        for pass in 0..<6 as Range<Int64> {
            XCTAssertFalse(euclideousNotesPassIsUsed(buf: buf, w: everyBar, tick: pass * 8, rule: EuclideousNotesRule(firstOn: true)), "pass \(pass): its first hit plays")
            XCTAssertTrue(euclideousNotesPassIsUsed(buf: buf, w: everyBar, tick: pass * 8 + 2, rule: EuclideousNotesRule(firstOn: true)), "pass \(pass): its second does not")
        }
        XCTAssertEqual(numbers(EuclideousNotesRule(firstOn: true), at: [0, 8, 16, 24], walk: everyBar), [0, 1, 2, 3])
    }

    /// The count keeps marks along its walk and starts from the nearest one, also after an edit and a loop back. So whatever it depends on must be part of what a mark is good for: one input changed at a time (the lane's own walk, the rule, a
    /// lending lane two borrowings away), and the count from the old marks is the count from none. Each change is one that can alter the answer, and does somewhere here.
    func testTheMarksAreGoodForTheirOwnInputsOnly() {
        struct Case { var buf: [Bool]; var w: EuclideousNotesWalk; var rule: EuclideousNotesRule; var columns: EuclideousNotesColumns }
        var r = Rng(s: 0x3A2C_0024)
        func schedule(_ chain: [UInt8], _ unit: EuclideousRhythmRestartUnit) -> EuclideousLaneSchedule? {
            var lines = (0..<4).map { _ in EuclidLine(target: 0, pulses: 5, steps: 7, rate: .r1_16, useRiff: true, sourceMode: .midi) }
            lines[0].restartRhythmBars = chain; lines[0].restartRhythmUnit = unit; lines[0].restartRhythmSource = 1
            return euclideousBuildRestartScheduleSet(euclideousScheduleInputs(lines: lines, barBeats: 4, defaultRateBeats: 0.25, riffColumns: 8), engagedMask: 0).lanes[0]
        }
        let a = schedule([3], .pass), b = schedule([2, 1], .pass)
        XCTAssertNotNil(a); XCTAssertNotNil(b); XCTAssertNotEqual(a?.number, b?.number)
        func chains(_ i: Int) -> EuclideousLaneRestartChains { var c = EuclideousLaneRestartChains.off; c.barBeats = 4; c.lapBeats = 1.75; if i == 1 { c.rhythm = .from([1]) } else if i == 2 { c.schedule = a }; return c }
        func clock(_ i: Int, from source: Int) -> EuclideousLaneClock {
            var c = EuclideousLaneClock(); let n = r.int(5...9)
            c.capture(cells: (0..<n).map { $0 == 0 || r.bool(0.6) }, delays: [], timing: false, n: n, dir: .fwd, cycleLen: n, sub: 0.25, chains: chains(i), legacySpanBeats: 0)
            c.captureRiff(dir: .forward, length: 7, stride: 1, rotate: 0, every: 1, columns: 8, seed: 5, source: source); return c
        }
        func make(_ i: Int, borrowed: Bool) -> Case {
            let n = r.int(5...9)
            var c = Case(buf: (0..<n).map { $0 == 0 || r.bool(0.6) }, w: EuclideousNotesWalk(n: n, dir: .fwd, cycleLen: n, sub: 0.25, chains: chains(i), legacySpanBeats: 0, advanceStep: !borrowed, riffDir: .forward, stride: 1, length: 7, rotate: 0,
                                                                                         seed: 5, every: 1, columns: 8), rule: EuclideousNotesRule(when: 0b01, firstOn: r.bool(0.4)), columns: EuclideousNotesColumns())
            let ranks = (0..<8).map { k in k == 0 ? 0 : k == 1 ? 3 : r.bool(0.45) ? 0 : r.int(1...8) }; c.rule.rests = EuclideousRestColumns(mono: { $0 < 8 ? ranks[$0] : 0 })
            if borrowed { c.columns.source = 1; c.columns.clocks = [clock(0, from: -1), clock(i, from: 2), clock(i, from: -1), clock(0, from: -1)] }
            return c
        }
        typealias Edit = (String, Bool?, (inout Case) -> Void)       // the bool: only with (true) or without (false) a borrowed riff
        func flip(_ b: inout [Bool]) { let i = r.int(1...(b.count - 1)); b[i].toggle() }
        var edits: [Edit] = [
            ("the hits", nil, { flip(&$0.buf) }), ("the direction", nil, { $0.w.dir = .bkw }), ("the rate", nil, { $0.w.sub = 0.5; $0.w.chains.rhythm = .from([1]) }), ("the rhythm's chain", nil, { $0.w.chains.rhythm = .from([2]); $0.w.chains.schedule = nil }),
            ("the melody's chain", nil, { $0.w.chains.melody = .from([3]); $0.w.chains.schedule = nil }), ("the bar", nil, { $0.w.chains.rhythm = .from([1]); $0.w.chains.schedule = nil; $0.w.chains.barBeats = 3 }),
            ("the lap", nil, { $0.w.chains.melody = .from([2]); $0.w.chains.schedule = nil; $0.w.chains.lapBeats = 2.5 }), ("the schedule", nil, { $0.w.chains.schedule = b }), ("a start point", nil, { $0.w.chains.schedule = nil; $0.w.chains.startBeat = 8.25; $0.w.chains.startTick = 33 }),
            ("a legacy span", nil, { $0.w.chains = .off; $0.w.legacySpanBeats = 4 }), ("WHEN", nil, { $0.rule.when = 0b10 }), ("GAP", nil, { $0.rule.gapOn = true }), ("FIRST", nil, { $0.rule.firstOn.toggle() }), ("the riff's rests", nil, { $0.rule.rests.starts ^= 0b110 }),
            ("ADV STEP", false, { $0.w.advanceStep = false }), ("the riff's direction", false, { $0.w.riffDir = .reverse }), ("the riff's length", false, { $0.w.length = 5 }), ("the riff's stride", false, { $0.w.stride = 3 }), ("the riff's start", false, { $0.w.rotate = 2 }),
            ("ADVANCE EVERY", false, { $0.w.every = 3 }), ("a ribbon's shift", false, { $0.columns.shift = 3 }), ("a ribbon's loop", false, { $0.columns.loopLow = 2; $0.columns.loopHigh = 4; $0.columns.loopStart = 20 }),
            ("no source", true, { $0.columns = EuclideousNotesColumns() }), ("another source", true, { $0.columns.source = 3 }),
        ]
        for lane in [1, 2] { let who = lane == 1 ? "the lender's" : "its own lender's"      // lane 1 lends to this one and borrows from lane 2
            edits += [("\(who) hits", true, { flip(&$0.columns.clocks[lane].buf) }), ("\(who) direction", true, { $0.columns.clocks[lane].dir = .bkw }), ("\(who) rate", true, { $0.columns.clocks[lane].sub = 0.5 }),
                      ("\(who) steps", true, { let c = $0.columns.clocks[lane]; $0.columns.clocks[lane].n = c.n - 2; $0.columns.clocks[lane].cycleLen = c.n - 2 }),
                      ("\(who) rhythm chain", true, { $0.columns.clocks[lane].chains.schedule = nil; $0.columns.clocks[lane].chains.rhythm = .from([2]) }), ("\(who) schedule", true, { $0.columns.clocks[lane].chains.schedule = b })]
        }
        edits += [("the root lender's melody chain", true, { $0.columns.clocks[2].chains.schedule = nil; $0.columns.clocks[2].chains.melody = .from([2]) }), ("the root lender's riff direction", true, { $0.columns.clocks[2].riffDir = .reverse }),
                  ("the root lender's riff length", true, { $0.columns.clocks[2].riffLength = 5 }), ("the root lender's riff stride", true, { $0.columns.clocks[2].riffStride = 3 }), ("the root lender's riff start", true, { $0.columns.clocks[2].riffRotate = 2 }),
                  ("the root lender's ADVANCE EVERY", true, { $0.columns.clocks[2].riffEvery = 3 }), ("the lender's own source", true, { $0.columns.clocks[1].riffSource = 3 }),
                  ("the root lender's seed", true, { $0.columns.clocks[2].riffDir = .random; $0.columns.clocks[2].riffSeed = 99 }), ("a lender's bar", true, { $0.columns.clocks[1].chains.barBeats = 3 }), ("the root lender's lap", true, { $0.columns.clocks[2].chains.lapBeats = 2.5 }),
                  ("a lender's start point", true, { $0.columns.clocks[1].chains.startBeat = 8.25; $0.columns.clocks[1].chains.startTick = 33 })]
        func count(_ c: Case, _ tick: Int64, _ memo: inout EuclideousKeptMemo) -> Int64 {
            euclideousNotesKeptOrdinal(buf: c.buf, w: c.w, tick: tick, advOrd: euclideousNotesHitOrdinal(buf: c.buf, w: c.w, tick: tick), rule: c.rule, columns: c.columns, memo: &memo)
        }
        for (name, borrowed, edit) in edits {
            var moved = 0
            for trial in 0..<60 {
                var c = make(trial % 3, borrowed: borrowed ?? (trial % 2 == 0)), memo = EuclideousKeptMemo()
                // some inputs matter only beside the setting that reads them: that setting is there from the start, so the edit is the input alone
                if name.hasSuffix("seed") { c.columns.clocks[2].riffDir = .random }; if name.hasSuffix("lender's bar") { c.columns.clocks[1].chains.schedule = nil; c.columns.clocks[1].chains.rhythm = .from([1]) }
                if name.hasSuffix("lender's lap") { c.columns.clocks[2].chains.schedule = nil; c.columns.clocks[2].chains.melody = .from([2]) }; if name.hasSuffix("lender's start point") { c.columns.clocks[1].chains.schedule = nil }
                if name == "the bar" { c.w.chains = .off; c.w.chains.rhythm = .from([1]) }; if name == "the lap" { c.w.chains = .off; c.w.chains.melody = .from([2]) }; if name == "the rate" { c.w.chains = .off; c.w.chains.rhythm = .from([1]) }
                _ = count(c, Int64(r.int(300...900)), &memo)
                let was = c; edit(&c)
                for _ in 0..<4 {
                    let tick = Int64(r.int(40...900)); var none = EuclideousKeptMemo(), before = EuclideousKeptMemo()
                    let want = count(c, tick, &none); if want != count(was, tick, &before) { moved += 1 }
                    XCTAssertEqual(count(c, tick, &memo), want, "\(name), trial \(trial), step \(tick)")
                }
            }
            XCTAssertGreaterThan(moved, 5, "\(name): the change can be heard")
        }
    }

    /// Where the count is a closed form it has no seam, however far the transport has run.
    func testAClosedFormCountRunsOnForever() {
        let buf = [true, false, true, false, true, false, true, false]
        let w = EuclideousNotesWalk(n: 8, dir: .fwd, cycleLen: 8, sub: 0.5, chains: .off, legacySpanBeats: 0, advanceStep: false, riffDir: .forward, stride: 1, length: 8, rotate: 0, seed: 0, every: 1)
        let rests = EuclideousRestColumns(mono: { [1, 0, 3, 0, 5, 0, 7, 0][$0 % 8] })
        for pass in [100, 128, 129, 10_000, 1_000_000] as [Int64] {
            var memo = EuclideousKeptMemo()
            func number(_ rule: EuclideousNotesRule) -> Int64 { euclideousNotesKeptOrdinal(buf: buf, w: w, tick: pass * 8, advOrd: euclideousNotesHitOrdinal(buf: buf, w: w, tick: pass * 8), rule: rule, memo: &memo) }
            XCTAssertEqual(number(EuclideousNotesRule(gapOn: true)), pass * 8); XCTAssertEqual(number(EuclideousNotesRule(firstOn: true)), pass)
            XCTAssertEqual(number(EuclideousNotesRule(when: 0b01, rests: rests)), pass * 2); XCTAssertEqual(number(EuclideousNotesRule(when: 0b01, firstOn: true, rests: rests)), pass)
        }
    }

    // MARK: 2. the real Router

    private final class NullEmitter: MIDIEmitter { func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {} }
    private struct Struck { var beat: Double; var rank: Int; var pitch: Int }
    private func box(_ d: PluginState) -> SnapshotBox {
        var st = d
        st.machines.append(Machine(machineID: FourfoldCompose.machineID, type: .euclid))
        st.scenes = [FourfoldCompose.scene(FourfoldCompose.Input(lines: st.euclideousLinesResolved, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                                                soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0))]
        return SnapshotBuilder.build(from: st)
    }
    /// What the STACK of `lane` struck, in order.
    private func struck(_ box: SnapshotBox, lane: Int = 0, bars: Double, frames: UInt32 = 4096, held: [UInt8] = []) -> [Struck] {
        let pool = NotePool(); for n in held { pool.noteOn(n, velocity: 100, channel: 0) }
        let router = Router(), out = NullEmitter(); var diag = KernelDiag()
        let sr = 48_000.0, tempo = 120.0
        var ts = 0.0, got: [Struck] = []
        while ts * tempo / 60 / sr < bars * 4 {
            router.process(box: box, pool: pool, playing: true, beatPos: ts * tempo / 60 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: out, diag: &diag)
            for r in router.rollRing.drain() where !r.isEnd && Int(r.part) == lane * 2 + 1 && r.onBeat < bars * 4 - 1e-6 { got.append(Struck(beat: r.onBeat, rank: Int(r.rank), pitch: Int(r.pitch))) }
            ts += Double(frames)
        }
        return got
    }
    /// A new melodic session with lane 1's stack lit on `ranks`, on output B so that no note of it merges with the riff's.
    private func session(_ ranks: [Int], _ edit: (inout PluginState, inout EuclidLine) -> Void = { _, _ in }) -> PluginState {
        var d = PluginState.makeInit(); d.euclideousEnabled = true
        d.normalizeSourcesAtLoad(); d.normalizeKitFollowsAtLoad(); d.normalizeHocketAtLoad(); d.normalizeRiffSourcesAtLoad(); d.normalizeEuclidFromAtLoad(); d.stampNewSessionGates()
        var ls = d.euclideousLinesResolved
        var o = EuclideousLitOrder(); for r in ranks { o.append(r - 1) }
        ls[0].notesOn = true; ls[0].setLitOrder(o); ls[0].notesOutMask = 0b0010
        edit(&d, &ls[0])
        d.euclideousLines = ls
        return d
    }
    private func cycle(_ ranks: [Int], _ n: Int) -> [Int] { (0..<n).map { ranks[$0 % ranks.count] } }

    /// Two cells, then three: every setting that showed the bug, on the real engine.
    func testEveryLitCellSoundsInTurnWhateverTheStackLeavesOut() {
        let everyOther = EuclideousRiff(steps: 8, ranks: [1, 0, 3, 0, 5, 0, 7, 0])
        let cases: [(String, Int, (inout PluginState, inout EuclidLine) -> Void)] = [
            ("FIRST, HITS 2/8", 1, { _, l in l.notesFirst = true; l.pulses = 2 }), ("FIRST, HITS 4/8", 1, { _, l in l.notesFirst = true; l.pulses = 4 }),
            ("FIRST, HITS 6/8", 1, { _, l in l.notesFirst = true; l.pulses = 6 }), ("FIRST, HITS 8/8", 1, { _, l in l.notesFirst = true; l.pulses = 8 }),
            ("FIRST, HITS 5/8", 1, { _, l in l.notesFirst = true; l.pulses = 5 }), ("FIRST, HITS 8/16", 1, { _, l in l.notesFirst = true; l.pulses = 8; l.steps = 16; l.rate = .r1_16 }),
            ("FIRST, GAP", 1, { _, l in l.notesFirst = true; l.notesGaps = true; l.pulses = 4 }),
            ("FIRST, RHYTHM every bar", 1, { _, l in l.notesFirst = true; l.pulses = 5; euclideousPinRestartChains(&l, .from([1]), .free) }),
            ("FIRST, RHYTHM every 2 bars", 1, { _, l in l.notesFirst = true; l.pulses = 4; euclideousPinRestartChains(&l, .from([2]), .free) }),
            ("GAP, HITS 4/8", 8, { _, l in l.notesGaps = true; l.pulses = 4 }), ("GAP, HITS 5/8", 8, { _, l in l.notesGaps = true; l.pulses = 5 }),
            ("GAP, HITS 8/16", 16, { _, l in l.notesGaps = true; l.pulses = 8; l.steps = 16; l.rate = .r1_16 }),
            ("NOTE, every other column empty", 4, { d, l in d.euclideousRiff = everyOther; l.notesWhen = 0b01; l.pulses = 8 }),
            ("REST, every other column empty", 4, { d, l in d.euclideousRiff = everyOther; l.notesWhen = 0b10; l.pulses = 8 }),
            ("REST and GAP", 6, { d, l in d.euclideousRiff = everyOther; l.notesWhen = 0b10; l.notesGaps = true; l.pulses = 4 }),
            ("every hit", 5, { _, l in l.pulses = 5 }),
        ]
        for (name, perBar, edit) in cases {
            for lit in [[1, 3], [2, 5], [1, 3, 5], [1, 2, 4, 6]] {
                let got = struck(box(session(lit) { d, l in l.steps = 8; l.rate = .r1_8; edit(&d, &l) }), bars: 12).map { $0.rank }
                XCTAssertEqual(got, cycle(lit, perBar * 12), "\(name), cells \(lit)")
            }
        }
    }

    /// STACK LIGHTS (Paul 2027-01-01: "two ranks are lit on the stack grid but only one plays … if a rank is striking only from the riff grid, it shouldn't light"). On one output the riff's note and the stack's can be one note, filed under the
    /// riff. What the stack strikes is known from the same session with the stack on an output of its own; the cells that light must be those and no other, at every hit.
    func testACellLightsForWhatTheStackStrikesAndNothingElse() {
        struct Lit: Hashable { var beat: Int; var rank: Int }
        func played(_ d: PluginState, bars: Double) -> (lit: Set<Lit>, riffOnly: Int, shared: Int, renamed: Int) {
            let b = box(d), router = Router(), pool = NotePool(), out = NullEmitter(); var diag = KernelDiag(), model = NoteRollModel()
            var ts = 0.0, shared = 0, renamed = 0
            while ts * 2 / 48_000 < bars * 4 {
                router.process(box: b, pool: pool, playing: true, beatPos: ts * 2 / 48_000, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: 2048, forceColumn: 0, out: out, diag: &diag)
                model.ingest(router.rollRing.drain()); ts += 2048
            }
            var lit = Set<Lit>(), riffOnly = 0
            for n in (model.parts[0] + model.parts[1]).filter({ $0.outs != 0 && $0.hitBeat < bars * 4 - 1e-3 }) {
                let cells = (1...8).filter { euclideousStackSounding(notesPart: [n].filter { model.parts[1].contains($0) }, riffPart: [n].filter { model.parts[0].contains($0) }, rank: $0, nowBeat: n.onBeat + 1e-4).sounding }
                XCTAssertLessThanOrEqual(cells.count, 1, "one note, one cell")
                for r in cells { lit.insert(Lit(beat: Int((n.hitBeat * 96).rounded()), rank: r)) }
                if cells.isEmpty { riffOnly += 1 }
                if n.stackRank > 0 { shared += 1; if n.stackRank != n.rank { renamed += 1 } }
            }
            return (lit, riffOnly, shared, renamed)
        }
        let cases: [(String, (inout PluginState, inout EuclidLine) -> Void)] = [
            ("as a new session", { _, _ in }), ("every step", { _, l in l.pulses = 8 }), ("the stack an octave up", { _, l in l.pulses = 8; l.octave = 1 }), ("the riff an octave up", { _, l in l.pulses = 8; l.riffOctave = 1 }),
            ("all voices", { _, l in l.pulses = 8; l.notesVoicesChain = [EuclideousVoicesChip(value: .all, hits: 1)] }), ("the melody over every bar", { _, l in l.pulses = 3; euclideousPinRestartChains(&l, .free, .from([1])) }),
            ("FIRST and GAP", { _, l in l.notesFirst = true; l.notesGaps = true }), ("held to the next", { _, l in l.pulses = 5; l.notesGate = 1; l.stackGateMode = nil; l.riffGateMode = nil }),
        ]
        var shared = 0, renamed = 0, riffOnly = 0
        for lit in [[1, 3], [2, 5], [1, 2], [1, 4, 6, 8]] { for (name, edit) in cases {
            func alone(_ out: UInt8?) -> PluginState {     // the other lanes off: lane 2's riff is on B, and would take over the stack's note where it plays the same one
                var d = session(lit) { d, l in l.steps = 8; l.notesOutMask = out; edit(&d, &l) }; var ls = d.euclideousLinesResolved; for i in 1..<4 { ls[i].enabled = false }; d.euclideousLines = ls; return d
            }
            let one = alone(nil), two = alone(0b0010)
            let a = played(one, bars: 8), b = played(two, bars: 8)
            XCTAssertEqual(b.shared, 0, "two outputs: nothing is shared"); XCTAssertFalse(b.lit.isEmpty)
            func told(_ x: Set<Lit>) -> String { x.sorted { ($0.beat, $0.rank) < ($1.beat, $1.rank) }.prefix(6).map { "\(Double($0.beat) / 96):\($0.rank)" }.joined(separator: " ") }
            XCTAssertTrue(a.lit == b.lit, "\(name), cells \(lit): lit and not struck \(told(a.lit.subtracting(b.lit))) | struck and dark \(told(b.lit.subtracting(a.lit)))")
            shared += a.shared; renamed += a.renamed; riffOnly += a.riffOnly
        } }
        XCTAssertGreaterThan(shared, 100, "notes that are both"); XCTAssertGreaterThan(renamed, 20, "…under another rank of the riff's"); XCTAssertGreaterThan(riffOnly, 500, "and the riff's own, which light nothing")
        print("STACK LIGHTS: \(shared) notes that are both, \(renamed) of them another rank to the riff; \(riffOnly) the riff's alone")
    }

    /// FIRST at a dotted rate, the rhythm restarting every bar: the bar line falls between two steps, and the pattern may just have come round on the step before it. The first step after the line begins a pass all the same (review 2026-12-24: the
    /// stack left it out). Five steps of 3/8 of a beat's worth: a pass on beats 0 and 3.75, the bar line at 4, a pass on 4.5.
    func testFirstPlaysAfterABarLineBetweenTwoSteps() {
        let got = struck(box(session([1, 3]) { _, l in l.steps = 5; l.pulses = 5; l.rate = .r1_8d; l.notesFirst = true; euclideousPinRestartChains(&l, .from([1]), .free) }), bars: 5)
        XCTAssertEqual(got.map { ($0.beat * 100).rounded() / 100 }, [0, 3.75, 4.5, 7.5, 8.25, 11.25, 12, 15.75, 16.5, 19.5], "one step a pass, the pass after each line included"); XCTAssertEqual(got.map(\.rank), cycle([1, 3], got.count))
    }

    /// The preset the bug shipped in: its first lane answers on the rests and gaps, once a pass.
    func testStackAnswersPlaysAllItsCells() throws {
        let make = try XCTUnwrap(EuclideousPresets.roster.first { $0.0 == "STACK ANSWERS" }?.1)
        for lit in [[1, 3], [1, 3, 5]] {
            var d = make(); d.migrateLegacyRoutingIfNeeded(); d.normalizeSourcesAtLoad(); d.normalizeHocketAtLoad(); d.normalizeRiffSourcesAtLoad(); d.normalizeEuclidFromAtLoad(); d.normalizeGridChanceAtLoad()
            var ls = d.euclideousLinesResolved, o = EuclideousLitOrder(); for r in lit { o.append(r - 1) }
            ls[0].setLitOrder(o); ls[0].notesOutMask = 0b0010; ls[0].riffOutMask = 0b0001
            XCTAssertTrue(ls[0].notesFirstResolved && ls[0].notesGapsResolved, "still the preset this is about")
            d.euclideousLines = ls
            let got = struck(box(d), bars: 16, held: [60, 64, 67]).map { $0.rank }
            XCTAssertGreaterThan(got.count, 8); XCTAssertEqual(got, cycle(lit, got.count), "cells \(lit)")
        }
    }

    /// Random lanes through the real Router: whatever the pattern, the riff, WHEN, GAP, FIRST and the rhythm's restarts leave out, the cells that sound are the lit ones in their order — none twice, none missed. (The melody never restarts here:
    /// that starts the order over, by design. Under 1024 steps, so the walked count has no seam.)
    func testRandomLanesNeverSkipOrRepeatACell() {
        var r = Rng(s: 0xCE11_0002)
        var notes = 0, lanes = 0, silent = 0
        for trial in 0..<260 {
            let n = r.int(1...16), lit = Array([1, 2, 3, 4, 5, 6, 7, 8].filter { _ in r.bool(0.4) }.prefix(5)), cells = lit.isEmpty ? [2, 5] : lit
            let poly = r.bool(0.25), reader = !poly && r.bool(0.25)
            var story = ""
            var lender = EuclidLine()
            var d = session(cells) { d, l in
                l.steps = n; l.pulses = r.int(1...n); l.rate = [.r1_16, .r1_8, .r1_8, .r1_8t, .r1_8d, .r1_16d][r.int(0...5)]; l.direction = [.fwd, .bkw, .pingpong][r.int(0...2)]; l.rotate = r.int(0...(n - 1))
                if r.bool(0.4) { l.customHits = (0..<n).map { _ in r.bool(0.5) }; if !l.customHits!.contains(true) { l.customHits![0] = true } }
                l.riffDir = [.forward, .reverse, .pendulum, .pingpong][r.int(0...3)]; l.riffLength = r.int(1...8); l.riffStride = r.int(1...3); l.riffRotate = r.int(0...7)
                l.riffAdvanceEvery = r.int(1...8); l.riffAdvanceStep = r.bool(0.25); l.riffOn = r.bool(0.8)
                l.riffOnRest = [.skip, .tie, .repeatLast][r.int(0...2)]
                l.notesWhen = UInt8(r.int(1...3)); l.notesGaps = r.bool(0.4) ? true : nil; l.notesFirst = r.bool(0.4) ? true : nil
                switch r.int(0...3) { case 0: euclideousPinRestartChains(&l, .from([1]), .free); case 1: euclideousPinRestartChains(&l, .from([UInt8(r.int(2...4))]), .free); default: euclideousPinRestartChains(&l, .free, .free) }
                // a plain lane counts its hits as the riff does, and across a RESET that falls between two steps that count has always drifted (`EuclideousLaneScheduleData.hitsViaClosedForm`): not this fix's business
                if l.notesWhenResolved == 0b11, !l.notesGapsResolved, !l.notesFirstResolved { euclideousPinRestartChains(&l, .free, .free) }
                d.euclideousRiff = EuclideousRiff(steps: 8, ranks: (0..<8).map { _ in r.bool(0.45) ? 0 : r.int(1...8) })
                if reader {
                    l.riffSourceLane = 1
                    lender = d.euclideousLinesResolved[1]
                    lender.steps = r.int(3...16); lender.pulses = r.int(1...lender.steps); lender.riffLength = r.int(2...8); lender.riffOn = r.bool()
                }
                if poly {
                    d.riffPoly = true
                    d.polyRiff = EuclideousPolyRiff(notes: (0..<16).compactMap { c in r.bool(0.35) ? EuclideousPolyNote(col: c, rank: r.int(1...8), len: r.int(1...min(3, 16 - c))) : nil })
                }
                story = "trial \(trial): \(l.pulses)/\(n) \(l.directionResolved) riff \(l.riffDirResolved) len \(l.riffLengthResolved) every \(l.riffAdvanceEveryResolved) step \(l.riffAdvanceStepResolved) when \(l.notesWhenResolved) gap \(l.notesGapsResolved) first \(l.notesFirstResolved) poly \(poly) reader \(reader)"
            }
            if reader { var ls = d.euclideousLinesResolved; ls[1] = lender; d.euclideousLines = ls }
            let got = struck(box(d), bars: 24, frames: r.bool() ? 4096 : 1024).map { $0.rank }
            XCTAssertEqual(got, cycle(cells, got.count), "\(story), cells \(cells)")
            lanes += 1; notes += got.count; if got.isEmpty { silent += 1 }
        }
        print("STACK COUNT router: \(lanes) lanes, \(notes) stack notes in order, \(silent) lanes whose stack had nothing to play")
        XCTAssertGreaterThan(notes, 10_000); XCTAssertLessThan(silent, lanes / 4)
    }

    // MARK: 3. the displays

    /// The coming notes in the MUTE roll and the strip ask the same count: at every step the engine struck a stack note, `euclideousNotesHitPitches` names it, and at every hit it did not, it names none.
    func testTheDisplaysNameWhatTheEngineStrikes() throws {
        var r = Rng(s: 0xD15B_1A75)
        let held: [UInt8] = [48, 50, 52, 53, 55, 57, 59], pool = held.map { Int($0) }
        var agreed = 0, quiet = 0
        for trial in 0..<120 {
            let n = r.int(2...16), ranks = (0..<8).map { _ in r.bool(0.45) ? 0 : r.int(1...8) }
            var l = EuclidLine(target: 0, pulses: r.int(1...n), steps: n, velocityAbsolute: 100, rate: .r1_8, useRiff: true, riffOn: false, sourceMode: .midi)      // the riff part off: nothing merges, WHEN still reads its grid
            var o = EuclideousLitOrder(); for rank in [1, 3, 6] { o.append(rank - 1) }
            l.notesOn = true; l.setLitOrder(o); l.direction = [.fwd, .bkw, .pingpong][r.int(0...2)]
            l.riffLength = r.int(1...8); l.riffAdvanceEvery = r.int(1...3); l.riffAdvanceStep = r.bool(0.25)
            l.notesWhen = UInt8(r.int(1...3)); l.notesGaps = r.bool(0.4) ? true : nil; l.notesFirst = r.bool(0.4) ? true : nil
            var c = Machine(machineID: "gold", type: .euclid)
            c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: ranks)
            c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
            var sc = SceneState.empty(); sc.stepRate = .r1_8; sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a])
            var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
            st.euclideousNoteSource = .midi; st.euclideousSourcePlan = SourcePlan(midiOctaves: .keep)
            let cfg = try XCTUnwrap(euclideousWalkLaneConfig(lane: 0, lines: [l], cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8)), bars = 12.0
            var heard: [Int64: [Int]] = [:]
            for s in struck(SnapshotBuilder.build(from: st), bars: bars, held: held) { heard[Int64((s.beat / cfg.sub).rounded()), default: []].append(s.pitch) }
            var memo = EuclideousKeptMemo(), t: Int64 = 0
            while Double(t) * cfg.sub < bars * 4 - 1e-6 {
                let step = euclideousWalkTick(cfg, tick: t)
                if step.isHit {
                    let named = euclideousNotesHitPitches(line: l, pool: pool, cfg: cfg, tick: t, lane: 0, oct: 0, isRestHit: ranks[step.playedStep] < 1, ranks: ranks, memo: &memo)
                    XCTAssertEqual(named.sorted(), (heard[t] ?? []).sorted(), "trial \(trial) step \(t): when \(l.notesWhenResolved) gap \(l.notesGapsResolved) first \(l.notesFirstResolved)")
                    if named.isEmpty { quiet += 1 } else { agreed += 1 }
                }
                t += 1
            }
        }
        print("STACK COUNT displays: \(agreed) struck hits named, \(quiet) quiet ones left blank")
        XCTAssertGreaterThan(agreed, 1_000); XCTAssertGreaterThan(quiet, 1_000)
    }
}
