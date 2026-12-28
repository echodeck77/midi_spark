//  FillLateHitTests.swift — LOADED LANES PLAY (ferry 2026-12-24): the cause of a lane that is on and stays silent until the transport is stopped and started.

import XCTest

/// LOADED LANES PLAY — a lane with a FILL bar lit walked its steps by a loop of its own, and that loop could lose hits. Whether a hit was heard hung on where its step fell in the host's buffers, so a lane could be silent
/// from one start and play from the next. Three ways, each with a test that fails on the engine as it was:
///   · LATE hits (OFFSET between two steps, a fine TILT): the loop looked only at steps that BEGIN in the window, and no later window looked back for a hit that was still to come.
///   · the first step after a RESETS restart that falls between two of the lane's own steps: a window that began before the restart counted to its end from the restart before.
///   · a rhythm that restarts on EVERY step: every step had the same number, and the loop took it for the one it had just struck.
final class FillLateHitTests: XCTestCase {
    static func document(tilt: Double? = nil, offset: Double? = nil, fill: Bool, lit: [Int] = [15], drum: Bool = false, bars: [UInt8] = [], rate: ArpRate = .r1_8, pulses: Int = 5) -> PluginState {
        var d = PluginState.makeInit(), l = d.euclideousLinesResolved
        for i in 0..<4 { l[i].riffOn = i == 0; l[i].notesOn = false; euclideousPinRestartChains(&l[i], .from([]), .from([])) }
        l[0].steps = 8; l[0].pulses = pulses; l[0].rate = rate; l[0].tiltFine = tilt; l[0].offsetFraction = offset
        euclideousPinRestartChains(&l[0], .from(bars), .from([]))
        l[0].fillOn = fill; l[0].fillLoop = 16; l[0].fillBars = (0..<16).map { lit.contains($0) }; l[0].fillLength = 0; l[0].fillSpeed = 3
        if drum { l = euclideousSetSessionMode(l, drum: true) }
        d.euclideousLines = l
        return SessionHost.saved(d)
    }
    /// The note-ons of `d` over `bars` bars on the output(s) of its lanes, started with the host's beat `shift` samples into a window. `loaded`: by the real audio unit, through the road a host's session takes; else by the engine alone.
    static func ons(_ d: PluginState, bars: Double, frames: Int, shift: Int, tempo: Double, loaded: Bool = false) -> [WireEvent] {
        let p: any SessionPlayer
        if loaded { let h = SessionHost(); h.load(d); SessionHost.turn(); p = h } else { p = FreshEngine(d) }
        p.hold([62, 65, 69]); p.stop(frames)
        let mark = p.events.count, start = Int64(p.clock.sample) + Int64(shift), early: Int64 = 8      // a hit on beat 0 may be rounded to the sample before it
        p.clock.tempo = tempo; p.clock.locate(-Double(shift) * tempo / (60 * 48_000)); p.play(to: bars * 4 - 0.07, frames: frames)
        return SessionCompare.dated(p.events[mark...], from: start - early).filter { $0.isNoteOn && $0.cable > 0 }.map { WireEvent(sample: $0.sample - early, cable: $0.cable, b0: $0.b0, b1: $0.b1, b2: $0.b2) }
    }
    static let shapes: [(String, Double?, Double?)] = [("OFFSET 0.02", nil, 0.02), ("OFFSET 0.3", nil, 0.3), ("OFFSET 0.97", nil, 0.97), ("TILT 0.5", 0.5, nil)]

    /// Lighting bar 16 must change bar 16 only.
    func testALaneWithAFillBarLitElsewhereIsNeverSilent() {
        var bad: [String] = []
        for (name, tilt, offset) in Self.shapes { for frames in [64, 256, 1024] { for shift in [0, 100, 200] {
            let plain = Self.ons(Self.document(tilt: tilt, offset: offset, fill: false), bars: 6, frames: frames, shift: shift, tempo: 125, loaded: frames == 256)
            let lit = Self.ons(Self.document(tilt: tilt, offset: offset, fill: true), bars: 6, frames: frames, shift: shift, tempo: 125, loaded: frames == 256)
            if plain.count != lit.count || plain.isEmpty { bad.append("\(name), \(frames)-frame windows, start \(shift) samples in: \(lit.count) notes, \(plain.count) without the fill") }
        } } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of 36:\n" + bad.joined(separator: "\n"))
    }
    /// Up to the first filled region the lane is note for note, sample for sample, what it is with FILL off — with its rhythm restarting every bar or never, at several rates, melodic and drum; and the filled bar plays.
    func testNothingBeforeTheFilledBarMoves() {
        var bad: [String] = []
        for drum in [false, true] { for bars in [[], [1], [2, 1]] as [[UInt8]] { for rate in [ArpRate.r1_8, .r1_16, .r1_4] { for (name, tilt, offset) in Self.shapes {
            let frames = 384
            let plain = Self.ons(Self.document(tilt: tilt, offset: offset, fill: false, drum: drum, bars: bars, rate: rate), bars: 4, frames: frames, shift: 111, tempo: 131)
            let lit = Self.ons(Self.document(tilt: tilt, offset: offset, fill: true, lit: [2], drum: drum, bars: bars, rate: rate), bars: 4, frames: frames, shift: 111, tempo: 131)
            let beat = 60.0 / 131 * 48_000, region = Int64(8 * beat)      // bar 3 begins; the fill can be the whole bar
            let label = "\(drum ? "drum" : "melodic") \(rate) restarts \(bars) \(name)"
            func before(_ e: [WireEvent]) -> [String] { e.filter { $0.sample < region - Int64(beat) }.map { "\($0.sample) \($0.cable) \($0.b0) \($0.b1) \($0.b2)" }.sorted() }
            let a = before(plain), b = before(lit)
            if a != b || a.isEmpty { bad.append("\(label): \(b.count) notes before the fill, \(a.count) without it") }
            if !lit.contains(where: { $0.sample >= region }) { bad.append("\(label): nothing in or after the filled bar") }
        } } } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(20).joined(separator: "\n"))
    }
    /// RESETS every bar, at a rate whose steps do not meet the bar lines (dotted, triplet): the bar's first step is played on the bar line, wherever the host's buffers fall. With one hit in eight that step is all the lane has.
    func testTheFirstStepAfterARestartIsHeardWhereverTheBuffersFall() {
        var bad: [String] = []
        for rate in [ArpRate.r1_4d, .r1_1t, .r1_8d] { for lit in [[15], [1, 2, 15]] { for (frames, shift) in [(256, 0), (256, 99), (64, 17), (512, 301), (1024, 1000)] {
            let e = Self.ons(Self.document(fill: true, lit: lit, bars: [1], rate: rate, pulses: 1), bars: 8, frames: frames, shift: shift, tempo: 125)
            let bar = 4 * 60.0 / 125 * 48_000, missed = (0..<8).filter { n in !e.contains { abs(Double($0.sample) - Double(n) * bar) <= 4 } }
            if !missed.isEmpty { bad.append("\(rate), bars \(lit.map { $0 + 1 }) lit, \(frames)-frame windows, start \(shift) samples in: silent on the first step of bars \(missed.map { $0 + 1 })") }
        } } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of 30:\n" + bad.joined(separator: "\n"))
    }
    /// A DRUM lane's own ratchet (DRUM RATCH ON THE LANES) counts the lane's hits from its last restart. With a FILL bar lit a step is judged where it IS, counted from its own restart: that can be a later one than the window began in. Taken
    /// from the window's, a step after a restart that does not meet the lane's grid was judged up to a step away: the bar's first hit lost its ratchet and the pattern moved by one until the next restart, by where the host's buffers fell.
    func testALanesOwnRatchetFallsOnTheSameHitsWhereverTheBuffersFall() {
        var bad: [String] = []
        for (rate, sub) in [(ArpRate.r1_8d, 0.75), (.r1_4d, 1.5), (.r1_4t, 2.0 / 3), (.r1_8, 0.5)] { for lit in [[15], [3, 15]] { for (frames, shift) in [(256, 0), (256, 99), (64, 17), (512, 301), (1024, 1000), (2048, 77)] {
            var d = Self.document(fill: true, lit: lit, drum: true, bars: [1], rate: rate, pulses: 8), l = d.euclideousLinesResolved
            for i in 0..<4 { l[i].riffOn = i == 0; l[i].notesOn = false }      // (a switch to DRUM turns every lane on)
            l[0].drumRatch = EmitterRatchet(on: true, steps: 2, hits: 1, offset: 0, strikes: 3)      // every other hit, from the bar's first, struck three times
            d.euclideousLines = l; d = SessionHost.saved(d)
            let beat = 60.0 / 125 * 48_000, plays = Self.ons(d, bars: 8, frames: frames, shift: shift, tempo: 125).map { Double($0.sample) / beat }.sorted()
            var due: [Double] = []
            for bar in 0..<8 where !lit.contains(bar) { for k in 0..<Int((4 / sub - 1e-9).rounded(.up)) { let at = Double(bar * 4) + Double(k) * sub; due += k % 2 == 1 ? [at] : (0..<3).map { at + Double($0) * sub / 3 } } }
            func outside(_ b: Double) -> Bool { !lit.contains(Int((b + 0.001) / 4)) && b < 31.9 }      // (a filled bar is the fill's own: no lane ratchet strikes in it)
            let want = due.filter(outside).sorted(), got = plays.filter(outside)
            if let i = (0..<max(want.count, got.count)).first(where: { $0 >= want.count || $0 >= got.count || abs(want[$0] - got[$0]) * beat > 4 }) {
                bad.append("\(rate), bars \(lit.map { $0 + 1 }) lit, \(frames)-frame windows, start \(shift) samples in: \(got.count) notes, not \(want.count); note \(i + 1) at beat \(i < got.count ? String(format: "%.3f", got[i]) : "-"), not \(i < want.count ? String(format: "%.3f", want[i]) : "-")")
            }
        } } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of 48:\n" + bad.joined(separator: "\n"))
    }
    /// Lane 1, at 1/4, restarts on every pass of lane 2, whose pattern is one beat long: it plays its first step each time, FILL lit or not.
    func testARhythmThatRestartsOnEveryStepPlaysOnWithAFillLit() {
        func document(_ fill: Bool) -> PluginState {
            var d = Self.document(fill: fill, rate: .r1_4, pulses: 1), l = d.euclideousLinesResolved
            l[1].steps = 4; l[1].pulses = 4; l[1].rate = .r1_16
            l[0].restartRhythmUnit = .pass; l[0].restartRhythmSource = 1; l[0].restartRhythmBars = [1]; l[0].restartRhythmOn = true
            d.euclideousLines = l
            return SessionHost.saved(d)
        }
        for frames in [64, 256, 1024] {
            let plain = Self.ons(document(false), bars: 6, frames: frames, shift: 30, tempo: 125), lit = Self.ons(document(true), bars: 6, frames: frames, shift: 30, tempo: 125)
            XCTAssertEqual(plain.count, 24, "one hit a beat")
            XCTAssertEqual(lit.count, plain.count, "\(frames)-frame windows")
        }
    }
    /// A host that counts in starts below beat 0. The lane plays through the count-in with a bar lit elsewhere as it does with none, and a start just before beat 0 does not strike the step that runs up to it.
    func testACountInPlaysALaneWithAFillLitElsewhere() {
        var bad: [String] = []
        for drum in [false, true] { for bars in [[], [1]] as [[UInt8]] { for (name, tilt, offset) in Self.shapes + [("no late hits", nil, nil)] { for from in [-8.61, -7.31, -4.61, -0.71, -0.31, -0.02] {
            let runs = [false, true].map { fill -> [WireEvent] in
                let p = FreshEngine(Self.document(tilt: tilt, offset: offset, fill: fill, lit: [7], drum: drum, bars: bars))
                p.hold([62, 65, 69]); p.stop(384)
                let mark = p.events.count, start = Int64(p.clock.sample)
                p.clock.tempo = 125; p.clock.locate(from); p.play(to: 7.9, frames: 384)
                return SessionCompare.dated(p.events[mark...], from: start).filter { $0.isNoteOn && $0.cable > 0 }
            }
            let beat = 60.0 / 125 * 48_000, below = runs.map { $0.filter { Double($0.sample) < -from * beat - 8 }.count }
            if runs[0] != runs[1] || runs[0].isEmpty { bad.append("\(drum ? "drum" : "melodic"), restarts \(bars), \(name), started at beat \(from): \(runs[1].count) notes, \(runs[0].count) without the fill; before beat 0 \(below[1]) and \(below[0])") }
            if from <= -4, below[0] < 5 { bad.append("\(name), started at beat \(from): only \(below[0]) notes before beat 0 without the fill, so this proves nothing") }
        } } } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of 120:\n" + bad.prefix(30).joined(separator: "\n"))
    }
    /// …and a bar lit in the count-in fills as the same bar of the loop does later on: its slots one after the other. They were counted from beat 0, still to come, and fell in the wrong places, many of them at one instant.
    func testABarLitInTheCountInFillsAsItDoesLaterOn() {
        var bad: [String] = []
        for speed in [UInt8(0), 1, 3] { for curve in [EuclideousFillCurve.steady, .rush] { for (name, tilt, offset) in Self.shapes + [("no late hits", nil, nil)] {
            var d = Self.document(tilt: tilt, offset: offset, fill: true), l = d.euclideousLinesResolved
            l[0].fillLoop = 4; l[0].fillBars = (0..<16).map { $0 % 4 == 3 }; l[0].fillSpeed = speed; l[0].fillCurve = curve
            d.euclideousLines = l
            let p = FreshEngine(SessionHost.saved(d))
            p.hold([62, 65, 69]); p.stop(384)
            let mark = p.events.count, from = -8.61, beat = 60.0 / 125 * 48_000, zero = Double(p.clock.sample) - from * beat
            p.clock.tempo = 125; p.clock.locate(from); p.play(to: 16.5, frames: 384)
            let ons = p.events[mark...].filter { $0.isNoteOn && $0.cable > 0 }.map { Double($0.sample) - zero }
            func bar(_ n: Int) -> [Int] { ons.map { $0 - Double(n) * 4 * beat }.filter { $0 > -4 && $0 < 4 * beat - 4 }.map { Int($0.rounded()) }.sorted() }
            let count = bar(-1), later = bar(3)
            if count.isEmpty || count.count != later.count || zip(count, later).contains(where: { abs($0 - $1) > 2 }) { bad.append("speed \(speed), \(curve), \(name): \(count.count) notes in the count-in's last bar, \(later.count) in bar 4; at \(count.prefix(6)) and \(later.prefix(6))") }
        } } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of 30:\n" + bad.joined(separator: "\n"))
    }
    /// The same document from the same place in two buffer layouts, with bars lit all through it: the same notes. Random documents; the four things that do follow the buffers by design or by an older fault are left out (they are in the
    /// status log): a NUDGE that pulls early, the same-note guard, and ANSWER's TRADE and RHYTHM, which are hidden.
    func testTheBuffersDoNotDecideWhatAFilledLanePlays() {
        var bad: [String] = []
        for seed in SessionDocs.seeds(16) { autoreleasepool {
            var d = SessionDocs.random(seed), g = SessionRNG(seed ^ 0xB0FF), l = d.euclideousLinesResolved
            let tempo = g.pick([120, 125, 93.75, 100, 131, g.d(60, 200)]), cuts = [(256, 0), (g.pick([256, 512, 1024, 2048]), g.i(1...255))]
            d.euclideousEmitterCCs = nil; d.euclideousEmitterRatchets = nil; d.euclideousLocks = nil; d.euclideousSameNoteGuard = false
            for i in 0..<4 {
                l[i].answerRhythmOn = false; l[i].answerTradeOn = false; l[i].answerPitchOn = false; l[i].riffNudge = nil; l[i].stackNudge = nil
                l[i].fillOn = true; l[i].fillLoop = 8; l[i].fillBars = (0..<8).map { _ in g.i(0...1) == 1 }
            }
            d.euclideousLines = l; d = SessionHost.saved(d)
            let runs = cuts.map { Self.ons(d, bars: 6, frames: $0.0, shift: $0.1, tempo: tempo).filter { $0.sample > 4 } }
            var rest = runs[1]; var lost: [WireEvent] = []
            for w in runs[0] { if let i = rest.firstIndex(where: { $0.cable == w.cable && $0.b0 == w.b0 && $0.b1 == w.b1 && abs($0.sample - w.sample) <= 2 }) { rest.remove(at: i) } else { lost.append(w) } }
            if let e = lost.first ?? rest.first { bad.append("seed \(seed), \(cuts[1].0)-frame windows, start \(cuts[1].1) samples in: \(lost.count) notes lost and \(rest.count) more, of \(runs[0].count); first on output \("ABCD".map(String.init)[Int(e.cable) - 1]) at beat \(Double(e.sample) * tempo / 60 / 48_000)") }
        } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(12).joined(separator: "\n"))
    }
}
