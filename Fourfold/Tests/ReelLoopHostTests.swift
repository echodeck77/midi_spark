//  ReelLoopHostTests.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md`): the page's decisions, the tape and the loop player together, through a real Kernel with a synthetic host. What `FourfoldAudioUnit` and `ReelPageState` do between
//  them is repeated here in a few lines (`Reel`), so these are the reel as a user drives it, minus the pictures. The review of 2026-12-23 found that no test had ever played a loop through the Kernel.

import XCTest

final class ReelLoopHostTests: XCTestCase {
    private typealias Host = KernelHostTests.KernelHarness

    /// The reel page on a Kernel.
    private final class Reel {
        let h: Host
        var page = ReelPageModel(), content = ReelLoopContent(), bars = 8
        init(_ h: Host) { self.h = h }
        private func ticks(_ b: Double) -> Int { Int((b * 960).rounded()) }
        func state() -> ReelEngineState {
            let end = Double(h.kernel.tape.endTick()) / 960, r = h.kernel.looper.report(), d = h.kernel.diag
            return ReelEngineState(playing: d.playing, looping: r.looping, armed: r.armed, rangeStart: r.start, rangeEnd: r.end, headBeat: d.playing ? max(r.head, end) : end, tapeEndBeat: end, barBeats: d.beatsPerBar, runShiftBars: h.kernel.tape.runs.last?.shiftBars ?? 0)
        }
        func run(_ c: ReelCommand?) {
            guard let c else { return }
            let lo = page.loop.startBeat(page.barBeats), hi = page.loop.endBeat(page.barBeats)
            content = h.kernel.tape.loopContent(from: ticks(lo), to: ticks(hi), head: ticks(page.engine.headBeat))
            XCTAssertTrue(h.kernel.looper.ask(c, content.events, start: lo, span: hi - lo))
        }
        func poll() { run(page.poll(state(), defaultBars: { bars })) }
        func act(_ move: (inout ReelPageModel) -> ReelCommand?) { page.sync(state()); run(move(&page)) }
        func close() { XCTAssertTrue(h.kernel.looper.ask(.leave)); page = ReelPageModel() }
    }

    /// A host holding a chord, playing the factory session. Beats come from its sample clock.
    private func host(_ edit: (inout PluginState) -> Void = { _ in }) -> Host {
        var s = PluginState.makeInit(); edit(&s)
        let h = Host(HardeningCorpus.box(for: s))
        h.render(512, midi: [60, 64, 67].map { (0, UInt8(0), [0x90, $0, 100]) })
        return h
    }
    private func beat(_ h: Host) -> Double { (h.sampleTime - h.baseSample) * h.tempo / 60 / h.sr }
    /// Render to host beat `b`, polling the reel four times a second as the page does.
    private func play(_ h: Host, to b: Double, reel: Reel? = nil, frames: Int = 512) {
        var n = 0
        while beat(h) < b - 1e-9 { h.render(frames); n += frames; if n >= 12_000 { n = 0; reel?.poll() } }
    }
    private func stop(_ h: Host) { h.playing = false; h.render(512) }
    /// PLAY, from the top as the app does, or from `b`.
    private func start(_ h: Host, at b: Double = 0) { h.playing = true; h.baseSample = h.sampleTime - b / (h.tempo / 60 / h.sr) }
    /// Note-ons on output cables in a stretch of host beats: [beat (to 1/1000), cable, key].
    private func struck(_ h: Host, from a: Double, to b: Double) -> [[Int]] {
        h.events.filter { $0.isNoteOn && $0.cable > 0 }.compactMap { e in
            let t = (Double(e.sample) - h.baseSample) * h.tempo / 60 / h.sr
            return t >= a - 1e-3 && t < b - 1e-3 ? [Int((t * 1000).rounded()), Int(e.cable), Int(e.b1)] : nil
        }.sorted { $0.lexicographicallyPrecedes($1) }
    }
    private func assertClean(_ h: Host, _ what: String, _ file: StaticString = #filePath, _ line: UInt = #line) {
        let v = HardeningInvariants.checkBalance(h.events) + HardeningInvariants.checkRange(h.events)
        XCTAssertTrue(v.isEmpty, "\(what): \(v.prefix(4).joined(separator: " | "))", file: file, line: line); XCTAssertEqual(h.kernel.diag.stuckReason, 0, what, file: file, line: line)
    }

    // MARK: -

    func testTheLoopComesRoundAndPlaysExactlyWhatWasPlayed() {
        let h = host(), reel = Reel(h); reel.bars = 4
        play(h, to: 21); reel.poll()
        XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 4, bars: 4)); XCTAssertEqual(reel.page.mode, .live)
        play(h, to: 80, reel: reel); XCTAssertEqual(reel.page.mode, .tape)
        let once = struck(h, from: 16, to: 32)
        XCTAssertGreaterThan(once.count, 10, "the session plays something")
        for turn in 1...3 { XCTAssertEqual(struck(h, from: 16 + Double(turn) * 16, to: 32 + Double(turn) * 16).map { [$0[0] - turn * 16_000, $0[1], $0[2]] }, once, "turn \(turn)") }
        XCTAssertEqual(reel.content.notes.count, once.count, "and that is what the rolls show")
        reel.close(); h.render(512); stop(h); assertClean(h, "a loop that came round")
    }
    func testVisitingTheReelLeavesTheTapeAndTheSessionAsTheyWouldHaveBeen() {              // review 11: every visit used to cut the tape's held notes short
        let long: (inout PluginState) -> Void = { s in var l = s.euclideousLinesResolved; for i in l.indices { l[i].gate = 0.99; l[i].rate = i == 0 ? .r1_1 : l[i].rate }; s.euclideousLines = l }
        let a = host(long), b = host(long), reel = Reel(a)
        play(a, to: 30); play(b, to: 30)
        reel.poll(); play(a, to: 41.3, reel: reel); reel.act { $0.step(-1) }; play(a, to: 47, reel: reel); reel.act { $0.nudge(1) }; play(a, to: 60, reel: reel); reel.act { $0.halve() }
        play(a, to: 71, reel: reel); reel.act { $0.backToLive() }; play(a, to: 77, reel: reel); reel.close(); a.render(512)
        let back = beat(a)
        play(a, to: 120); play(b, to: 120)
        XCTAssertEqual(a.kernel.tape.events(from: 0, to: .max, kinds: [.note, .control, .tempo, .pass, .segment]), b.kernel.tape.events(from: 0, to: .max, kinds: [.note, .control, .tempo, .pass, .segment]), "the tape cannot tell")
        XCTAssertEqual(struck(a, from: back, to: 120), struck(b, from: back, to: 120), "nor can a listener, once it is closed")
        stop(a); assertClean(a, "a visit")
    }
    func testStopAndPlayFromTheTopWhileLoopingPlaysTheLoopFromItsTop() {                   // review 1: silence, for as long as the loop had been playing
        let h = host(), reel = Reel(h); reel.bars = 4
        play(h, to: 50); reel.poll(); reel.act { $0.step(-2) }                             // bars 5–8, looping
        play(h, to: 61.7, reel: reel); stop(h); start(h)
        let from = h.events.count
        play(h, to: 16, reel: reel)
        let again = struck(h, from: 0, to: 16)
        XCTAssertEqual(again.map { $0[2] }, reel.content.notes.sorted { ($0.start, $0.output, $0.pitch) < ($1.start, $1.output, $1.pitch) }.map { Int($0.pitch) }, "the whole loop, once"); XCTAssertGreaterThan(h.events.count, from)
        XCTAssertEqual(reel.page.mode, .tape); stop(h); assertClean(h, "stop and play")
    }
    func testAStopInMidBarKeepsTheNextRunsDownbeatsAtTheStartsOfLoops() {                  // review 5
        let h = host(), reel = Reel(h); reel.bars = 4
        play(h, to: 21.3); stop(h); start(h); play(h, to: 40)
        reel.poll()
        XCTAssertEqual(reel.page.loop.startBar % 4, 2, "stopped in bar 6: the second run starts on the tape's bar 7, and the loops with it")
        reel.act { $0.step(-1) }
        let first = h.kernel.tape.runs[1].tick
        XCTAssertEqual(Int(reel.page.loop.startBeat(4) * 960), first + 16 * 960, "bars 5–8 of the second run")
        let want = struck(h, from: 16, to: 32).map { [$0[0] - 16_000, $0[1], $0[2]] }
        XCTAssertEqual(reel.content.notes.map { [Int(($0.start * 1000).rounded()), $0.output + 1, Int($0.pitch)] }.sorted { $0.lexicographicallyPrecedes($1) }, want, "beat for beat what the host played in its bars 5–8")
    }
    func testALoopOfDrumsNudgedEarlyStartsWithItsOwnKick() {                               // from the Router's NUDGE to the rolls: a kick on every beat, all sent 20 ms early (as far as each buffer lets them)
        for frames in [256, 1024] {
            let h = host { s in
                var l = s.euclideousLinesResolved
                for i in l.indices { l[i].enabled = i == 0 }
                l[0].laneMode = .drum; l[0].drumNote = 36; l[0].pulses = 1; l[0].steps = 4; l[0].rate = .r1_16; l[0].riffOn = true; l[0].notesOn = false; l[0].riffNudge = -20
                s.euclideousLines = l
            }
            play(h, to: 41, frames: frames)
            XCTAssertGreaterThan(h.kernel.tape.events(from: 0, to: .max).filter { $0.isEarly && $0.cable == 1 }.count, 5, "\(frames): bar lines' kicks left before them")
            for bar in 1..<10 {
                let starts = h.kernel.tape.loopContent(from: bar * 3840, to: (bar + 1) * 3840).notes.filter { $0.output == 0 }.map { $0.start }.sorted()
                XCTAssertEqual(starts.count, 4, "\(frames) frames, bar \(bar + 1): its own four kicks"); XCTAssertEqual(starts.first, 0, "the first on the line"); XCTAssertLessThan(starts.last ?? 9, 3.5, "and not the next bar's")
            }
        }
    }
    func testThreeFourTimeAndAChangeOfSignature() {
        let h = host(), reel = Reel(h); h.bpb = 3; reel.bars = 4
        play(h, to: 40); reel.poll()
        XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 12, bars: 4)); XCTAssertEqual(reel.page.loop.spanBeats(reel.page.barBeats), 12, "four bars of three")
        h.bpb = 4; play(h, to: 60, reel: reel); XCTAssertEqual(reel.page.barBeats, 4); XCTAssertTrue(reel.page.loop.startBeat(4) <= reel.page.engine.headBeat)
        reel.close(); h.render(512); stop(h); assertClean(h, "signatures")
    }
    func testAPanicWhileALoopPlaysReachesTheHost() {
        let h = host(), reel = Reel(h); play(h, to: 70); reel.poll(); reel.act { $0.step(-1) }; play(h, to: 72)
        let from = h.events.count; h.kernel.panic(); h.render(512)
        XCTAssertTrue(h.events[from...].contains { $0.status == 0xB0 && $0.b1 == 123 }); XCTAssertEqual(HardeningInvariants.checkBalance(Array(h.events)).filter { $0.hasPrefix("ORPHAN") }, [])
    }
    func testAResetWhileLoopingHealsItself() {                                              // review 9 (an audio route change in the app)
        let h = host(), reel = Reel(h); play(h, to: 70); reel.poll(); reel.act { $0.step(-1) }; play(h, to: 72, reel: reel)
        h.kernel.reset(); h.render(512); XCTAssertFalse(h.kernel.looper.report().looping)
        play(h, to: 74, reel: reel); XCTAssertTrue(h.kernel.looper.report().looping, "the page asks again"); reel.close(); h.render(512); stop(h); assertClean(h, "reset")
    }
    func testClosedWhileStoppedAndOpenedAgain() {                                           // review 15: a close that was only heard at the next PLAY used to undo what was picked since
        let h = host(), reel = Reel(h); play(h, to: 70); reel.poll(); reel.act { $0.step(-1) }; play(h, to: 72, reel: reel); stop(h)
        reel.close(); reel.poll(); reel.act { $0.step(-1) }; reel.act { $0.step(-1) }       // (nothing is rendered in between)
        let want = reel.page.loop
        start(h); play(h, to: 3, reel: reel)
        XCTAssertEqual(reel.page.loop, want); XCTAssertEqual(reel.page.mode, .tape); XCTAssertTrue(h.kernel.looper.report().looping)
    }

    func testAnyWalkThroughTheReelOnAnyHostLeavesNothingOutOfPlace() {
        for seed in 0..<14 {
            var rng = SeededRNG(seed: UInt64(seed + 1) &* 0xA076_1D64_78BD_642F)
            let h = host { s in
                var l = s.euclideousLinesResolved
                for i in l.indices { l[i].steps = Int.random(in: 3...16, using: &rng); l[i].pulses = Int.random(in: 1...6, using: &rng); l[i].gate = Double.random(in: 0.2...0.99, using: &rng); l[i].rate = [.r1_4, .r1_8, .r1_16, .r1_1].randomElement(using: &rng)! }
                s.euclideousLines = l
            }
            let reel = Reel(h); reel.bars = Int.random(in: 1...9, using: &rng); h.bpb = [4, 4, 3].randomElement(using: &rng)!
            let frames = [64, 512, 1024, 4096].randomElement(using: &rng)!
            var open = false
            for _ in 0..<70 {
                switch Int.random(in: 0..<16, using: &rng) {
                case 0: if open { reel.close() }; open.toggle(); if open { reel.poll() }
                case 1...2: if open { reel.act { $0.step(Int.random(in: -3...3, using: &rng)) } }
                case 3...4: if open { reel.act { $0.nudge(Int.random(in: -2...2, using: &rng)) } }
                case 5: if open { reel.act { $0.halve() } }
                case 6: if open { reel.act { $0.double() } }
                case 7: if open { reel.act { $0.scrub(toX: CGFloat.random(in: 0...800, using: &rng), width: 800) } }
                case 8: if open { reel.act { $0.backToLive() } }
                case 9: stop(h); if Bool.random(using: &rng) { h.render(512) }; start(h, at: [0, beat(h), 7.3].randomElement(using: &rng)!)
                case 10: start(h, at: h.bpb * Double(Int.random(in: 0...12, using: &rng)))       // a jump while playing
                case 11: h.tempo = Double.random(in: 60...180, using: &rng); start(h, at: Double(Int.random(in: 0...20, using: &rng)))
                default: break
                }
                play(h, to: beat(h) + Double.random(in: 0.1...6, using: &rng), reel: open ? reel : nil, frames: frames)
                if open, reel.page.seated { XCTAssertLessThanOrEqual(reel.page.loop.startBeat(reel.page.barBeats), reel.page.engine.headBeat + 1e-6, "seed \(seed)") }
            }
            if open { reel.close() }
            h.render(512); stop(h); h.render(512)
            let v = HardeningInvariants.checkBalance(h.events) + HardeningInvariants.checkRange(h.events)
            XCTAssertTrue(v.isEmpty, "seed \(seed): \(v.prefix(3))"); XCTAssertEqual(h.kernel.diag.stuckReason, 0, "seed \(seed)")
            if !v.isEmpty { return }
        }
    }
}
