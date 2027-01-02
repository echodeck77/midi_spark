//  ReelLoopHostTests.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md`): the page's decisions, the tape and the loop player together, through a real Kernel with a synthetic host. What `FourfoldAudioUnit` and `ReelPageState` do between
//  them is repeated here in a few lines (`Reel`), so these are the reel as a user drives it, minus the pictures. The review of 2026-12-23 found that no test had ever played a loop through the Kernel.

import XCTest

final class ReelLoopHostTests: XCTestCase {
    private typealias Host = KernelHostTests.KernelHarness

    /// The reel page on a Kernel.
    private final class Reel {
        let h: Host
        var page = ReelPageModel(), content = ReelLoopContent(), bars = 8, choice = ReelExportChoice()
        var turns: [Int] = []                                    // the bars the window has started on, in order
        init(_ h: Host) { self.h = h }
        private func ticks(_ b: Double) -> Int { Int((b * 960).rounded()) }
        private var until: Int { h.kernel.tape.sessionEnd(holding: ticks(page.start), bar: ticks(h.kernel.diag.beatsPerBar)) }
        func session(holding b: Double? = nil) -> ReelSession { h.kernel.tape.session(holding: b.map(ticks) ?? .max, bar: ticks(h.kernel.diag.beatsPerBar)) }
        func state() -> ReelEngineState {
            let r = h.kernel.looper.report(), d = h.kernel.diag, end = max(h.kernel.tape.endTick(), h.kernel.tapeHeadTick())
            return ReelEngineState(playing: d.playing, looping: r.looping, counting: r.counting, startsIn: r.startsIn, rangeStart: r.start, rangeEnd: r.end, at: r.at, page: r.page, waiting: r.waiting, endBeat: Double(end) / 960, barBeats: d.beatsPerBar, session: session())
        }
        func run(_ c: ReelCommand?) {
            guard let c else { return }
            let r = page.range; content = h.kernel.tape.loopContent(from: ticks(page.start), to: ticks(page.start + page.span), until: until)
            let f = r.page == 0 ? ReelFollowContent(stream: content.events) : h.kernel.tape.followContent(first: ticks(r.start), last: ticks(r.start + r.span), page: ticks(r.start + r.top), reach: ticks(r.page) + ReelLoopRules.followTicks)
            XCTAssertTrue(h.kernel.looper.ask(c, f.stream, entry: f.entry, start: r.start, span: r.span, top: r.top, page: r.page))
        }
        func poll() { run(page.poll(state(), defaultBars: { bars }, holding: { self.session(holding: $0) })); if page.seated, turns.last != page.loop.startBar + 1 { turns.append(page.loop.startBar + 1) } }
        /// Close the page and open it again on what it left behind, `between` in the meantime.
        func reopen(tape: UInt32? = nil, _ between: () -> Void = {}) { let left = page.remembered(choice); XCTAssertTrue(h.kernel.looper.ask(.leave)); between(); turns = []; choice = ReelExportChoice(left); page = ReelPageModel(left: left, tape: tape ?? h.kernel.tape.id); poll() }
        func open() { page = ReelPageModel(tape: h.kernel.tape.id); poll() }
        /// What the tile says, as of the last poll.
        var status: ReelStatus { page.status(page.phase == .counting ? reelNow(counting: true, startsIn: page.startsIn, at: 0, span: page.span, elapsed: 0) : .at(0)) }
        /// The notes of a file: [beat to 1/1000, key], as struck.
        func file(_ f: ReelExportFile) -> [[Int]] {
            var one = ReelExportChoice(master: false); switch f { case .master: one.master = true; case .output(let o): one.outputs[o] = true }
            guard let d = h.kernel.tape.loopFiles(from: ticks(page.start), to: ticks(page.start + page.span), until: until, barBeats: page.barBeats, choice: one).first else { return [] }
            return (MidiFile.decode(d.data)?.notes ?? []).filter { $0.on }.map { [Int(($0.beat * 1000).rounded()), Int($0.note)] }.sorted { $0.lexicographicallyPrecedes($1) }
        }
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
    func testAnOutputSwitchedOffIsSilentInTheReelInLoopAndInFollowAndNotInLive() {       // Paul 2027-01-02
        let h = host(); play(h, to: 70); let reel = Reel(h); reel.open(); play(h, to: 90, reel: reel); XCTAssertEqual(reel.page.phase, .looping)
        func cables(_ a: Double) -> Set<Int> { let n = h.events.count; play(h, to: beat(h) + a, reel: reel); return Set(h.events[n...].filter { $0.isNoteOn }.map { Int($0.cable) }) }
        let all = cables(40); XCTAssertTrue(all.contains(0)); let out = all.filter { $0 > 0 }.min()!, mask = UInt8(0x0F) ^ (1 << UInt8(out - 1))
        h.kernel.looper.setHeard(mask); XCTAssertEqual(cables(40), all.count == 2 ? [] : all.subtracting([out]), "LOOP")
        reel.act { $0.set(follow: true) }; XCTAssertEqual(cables(60), all.count == 2 ? [] : all.subtracting([out]), "FOLLOW")
        h.kernel.looper.setHeard(0); XCTAssertEqual(cables(20), [], "all four off: nothing on ALL either"); reel.close(); XCTAssertEqual(cables(40), all, "live has them all"); stop(h); assertClean(h, "outputs switched on and off")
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

    /// The notes on the tape, as the host would have heard them: [host beat (to 1/1000), cable, key], for a stretch recorded in one run whose bars lie `shift` beats later on the tape.
    private func taped(_ h: Host, from a: Double, to b: Double, shift: Double = 0) -> [[Int]] {
        h.kernel.tape.events(from: Int((a + shift) * 960), to: Int((b + shift) * 960)).filter { $0.isOn && $0.cable > 0 }.map { [Int((Double($0.tick) / 960 - shift) * 1000), $0.cable, Int($0.note)] }.sorted { $0.lexicographicallyPrecedes($1) }
    }
    private func assertSame(_ a: [[Int]], _ b: [[Int]], _ what: String, _ file: StaticString = #filePath, _ line: UInt = #line) {
        XCTAssertEqual(a.map { [$0[1], $0[2]] }, b.map { [$0[1], $0[2]] }, what, file: file, line: line)
        for (x, y) in zip(a, b) { XCTAssertEqual(x[0], y[0], accuracy: 2, what, file: file, line: line) }
    }

    // MARK: -

    func testItCountsInAndLoopsTheBeginningOfTheSessionExactlyAsItWasPlayed() {
        let h = host(), reel = Reel(h); reel.bars = 4
        play(h, to: 37); reel.poll()
        XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 0, bars: 4)); XCTAssertEqual(reel.page.phase, .counting)
        play(h, to: 100, reel: reel); XCTAssertEqual(reel.page.phase, .looping)
        let once = struck(h, from: 0, to: 16)
        XCTAssertGreaterThan(once.count, 10, "the session plays something")
        for turn in 0...2 { let at = 44 + Double(turn) * 16; XCTAssertEqual(struck(h, from: at, to: at + 16).map { [$0[0] - Int(at) * 1000, $0[1], $0[2]] }, once, "turn \(turn + 1), from beat 44: the first bar line a whole bar after 37") }
        XCTAssertEqual(reel.content.notes.count, once.count, "and that is what the rolls show"); XCTAssertEqual(reel.page.session, ReelSession(firstBar: 0, bars: 11))
        reel.close(); h.render(512); stop(h); assertClean(h, "a loop that was counted in")
    }
    func testTheTapeHoldsWhatWasHeardOfTheLiveEngineAndNothingElse() {                     // Paul 2026-12-24: "it seems to keep writing"
        let long: (inout PluginState) -> Void = { s in var l = s.euclideousLinesResolved; for i in l.indices { l[i].gate = 0.99; l[i].rate = i == 0 ? .r1_1 : l[i].rate }; s.euclideousLines = l }
        for frames in [512, 700, 4096] {
            let a = host(long), b = host(long), reel = Reel(a)
            play(a, to: 30, frames: frames); play(b, to: 200, frames: frames)              // b never opens the reel: it is the live engine as it would have gone
            reel.poll(); play(a, to: 41.3, reel: reel, frames: frames); let events = a.kernel.tape.eventCount                  // taking over on beat 36
            reel.act { $0.step(1) }; play(a, to: 47, reel: reel, frames: frames); reel.act { $0.nudge(-1) }; play(a, to: 60, reel: reel, frames: frames); reel.act { $0.halve() }; play(a, to: 77.4, reel: reel, frames: frames)
            XCTAssertEqual(a.kernel.tape.eventCount, events, "\(frames): nothing is written while a loop plays"); XCTAssertEqual(a.kernel.tape.endTick(), 36 * 960)
            reel.close(); a.render(frames); let back = beat(a) - Double(frames) * a.tempo / 60 / a.sr
            play(a, to: 120, frames: frames)
            assertSame(taped(a, from: 0, to: 36), struck(b, from: 0, to: 36), "\(frames): up to the takeover")
            let into = back.truncatingRemainder(dividingBy: 4), shift = 36 + into - back                                       // handed back in mid-bar: the same place in the tape's next bar
            assertSame(taped(a, from: back, to: 119, shift: shift), struck(a, from: back, to: 119), "\(frames): from the hand-back on, held notes struck again included")
            assertSame(struck(a, from: 80, to: 119), struck(b, from: 80, to: 119), "\(frames): and by the next bar line a listener cannot tell"); XCTAssertEqual(a.kernel.tape.session(holding: .max, bar: 3840), ReelSession(firstBar: 0, bars: (a.kernel.tape.endTick() + 3839) / 3840))
            stop(a); assertClean(a, "a visit, \(frames)")
        }
    }
    func testAPadTheLiveEngineIsHoldingIsHeardAndTapedAgainWhenTheReelCloses() {            // struck before the loop took over, still down when it hands back
        let h = host { s in
            var l = s.euclideousLinesResolved
            for i in l.indices { l[i].enabled = i == 0 }
            l[0].pulses = 1; l[0].steps = 4; l[0].rate = .r1_1; l[0].riffOn = true; l[0].notesOn = false; l[0].riffGateMode = .rel; l[0].riffGateShortPct = 100; l[0].riffGateLongPct = 100       // one hit every four bars, ringing until the next
            s.euclideousLines = l
        }
        let reel = Reel(h); reel.bars = 4
        play(h, to: 30); reel.poll(); play(h, to: 41.3, reel: reel); reel.close(); let back = beat(h), from = h.events.count; h.render(512)
        XCTAssertEqual(h.events[from...].filter { $0.isNoteOn && $0.cable == 1 }.map { $0.sample }, [renderSampleImmediate], "the one it holds, at once"); play(h, to: 60); XCTAssertEqual(struck(h, from: back, to: 59).map { $0[0] }, [48_000], "and the next in its place")
        let onTape = h.kernel.tape.loopContent(from: 36 * 960, to: 52 * 960).notes.map { [Int(($0.start * 1000).rounded()), Int(($0.end * 1000).rounded())] }
        XCTAssertEqual(onTape.count, 2); XCTAssertEqual(onTape.first?[0] ?? 0, Int(((back - 40) * 1000).rounded()), accuracy: 2, "the tape has it from where live came back…"); XCTAssertEqual(onTape.first?[1] ?? 0, 8000, accuracy: 2, "…to where it ends"); XCTAssertEqual(onTape.last?[0] ?? 0, 8000, accuracy: 2)
        stop(h); assertClean(h, "a pad across a visit")
    }
    func testAFilterTheLoopMovedGoesBackWhenTheReelCloses() {                              // a CC slot sends its value once and then only when it changes
        func session(_ high: Int) -> PluginState { var s = PluginState.makeInit(), set = EmitterCCSet(); set[output: 0, slot: 0] = EmitterCC(on: true, ccNumber: 74, high: high, hold: 100); s.euclideousEmitterCCs = set; return s }
        let h = Host(HardeningCorpus.box(for: session(20))), reel = Reel(h); reel.bars = 4
        h.render(512, midi: [60, 64, 67].map { (0, UInt8(0), [0x90, $0, 100]) })
        func stands(_ cable: Int = 1) -> UInt8? { h.events.last { $0.b0 & 0xF0 == 0xB0 && $0.b1 == 74 && Int($0.cable) == cable }?.b2 }
        play(h, to: 20); XCTAssertEqual(stands(), 20); h.publish(HardeningCorpus.box(for: session(100))); play(h, to: 30); XCTAssertEqual(stands(), 100)
        reel.poll(); play(h, to: 50, reel: reel); XCTAssertEqual(stands(), 20, "the loop has the filter where it stood in bar 1"); XCTAssertEqual(stands(0), 20)
        reel.close(); h.render(512); XCTAssertEqual(stands(), 100, "live has it back at once: nothing else would send it again"); XCTAssertEqual(stands(0), 100)
        func onTape(_ bar: Int) -> UInt8? { h.kernel.tape.loopContent(from: bar * 3840, to: (bar + 1) * 3840).events.last { $0.b0 & 0xF0 == 0xB0 && $0.cable == 1 }?.b2 }
        play(h, to: 60); XCTAssertEqual(onTape(11), 100); let end = h.kernel.tape.endTick() / 3840
        reel.poll(); play(h, to: 70, reel: reel); h.publish(HardeningCorpus.box(for: session(60))); play(h, to: 80, reel: reel); XCTAssertEqual(stands(), 20, "moved again by the live engine, unheard")
        reel.close(); play(h, to: 96); XCTAssertEqual(stands(), 60); XCTAssertEqual(onTape(end + 4), 60, "and the tape is told what it never saw change")
        stop(h); assertClean(h, "controllers")
    }
    // MARK: FOLLOW and reopening (REEL PAGE)

    func testFollowPlaysTheSessionThroughAsItWasPlayedAndThePageTurnsWithIt() {
        for frames in [512, 4096] {
            let h = host(), reel = Reel(h); reel.bars = 4
            play(h, to: 60, frames: frames); reel.open(); reel.act { $0.set(follow: true) }; reel.act { $0.nudge(2) }                     // a window of 4 bars from bar 3, while it is counted in to beat 64: 16 bars are recorded
            XCTAssertEqual(reel.page.phase, .counting); play(h, to: 64 + 56 + 40, reel: reel, frames: frames)
            XCTAssertEqual(reel.page.session.bars, 16); XCTAssertEqual(reel.turns, [1, 3, 7, 11, 15, 1, 5, 9], "\(frames): from bar 3 by fours, the two bars of page 15, and round to bar 1")
            let once = struck(h, from: 0, to: 64), rows = { (d: [[Int]], by: Int) in d.map { [$0[0] + by, $0[1], $0[2]] } }
            assertSame(struck(h, from: 64, to: 64 + 56), rows(once.filter { $0[0] >= 8000 }, 56_000), "\(frames): bars 3 to 16 as they were played…"); assertSame(struck(h, from: 120, to: 160), rows(once.filter { $0[0] < 40_000 }, 120_000), "\(frames): …then bar 1 on, with no gap")
            reel.close(); h.render(512); stop(h); assertClean(h, "FOLLOW, \(frames)")
        }
    }
    func testWhatIsHeardIsWhatIsExported() {                                                // the ferry's test 7: every output against its file, ALL against the master
        let loud: (inout PluginState) -> Void = { s in var l = s.euclideousLinesResolved; for i in l.indices { l[i].enabled = true; l[i].gate = 0.4; l[i].pulses = 3 + i; l[i].riffOutMask = i == 1 ? 0b0011 : nil }; s.euclideousLines = l }
        for follow in [false, true] {
            let h = host(loud), reel = Reel(h); reel.bars = 4
            play(h, to: 60); reel.open(); if follow { reel.act { $0.set(follow: true) } }; play(h, to: 66, reel: reel); XCTAssertEqual(reel.page.phase, .looping)
            for turn in 0..<(follow ? 4 : 2) {
                let from = 64 + Double(turn) * 16; play(h, to: from + 1, reel: reel); if turn > 0 && !follow { reel.act { $0.step(1) } }                  // LOOP: another window, heard from its next time round
                let seen = reel.page.loop, files = [ReelExportFile.master, .output(0), .output(1), .output(2), .output(3)].map(reel.file); play(h, to: from + 15.5, reel: reel); XCTAssertEqual(reel.page.loop, seen)
                let at = follow ? from : from + 16; play(h, to: at + 15.9, reel: reel)
                for (i, f) in files.enumerated() {
                    let heard = h.events.filter { $0.isNoteOn && Int($0.cable) == i }.compactMap { e -> [Int]? in let t = (Double(e.sample) - h.baseSample) * h.tempo / 60 / h.sr - at; return t > -1e-3 && t < 16 - 1e-3 ? [Int((t * 1000).rounded()), Int(e.b1)] : nil }.sorted { $0.lexicographicallyPrecedes($1) }
                    XCTAssertGreaterThan(f.count, 5, "file \(i)"); XCTAssertEqual(heard.map { $0[1] }, f.map { $0[1] }, "\(follow ? "FOLLOW" : "LOOP") bars \(seen.startBar + 1)+4, \(i == 0 ? "ALL and the master" : "output \(i)")"); for (a, b) in zip(heard, f) { XCTAssertEqual(a[0], b[0], accuracy: 2) }
                }
                if !follow { break }
            }
            reel.close(); h.render(512); stop(h); assertClean(h, "heard = exported")
        }
    }
    func testThePageReopensWhereItWasLeftWithTheTapeGoingOn() {                             // §1, §9: "Move to bar 200, close the page, reopen it: it's at bar 200" (here 21)
        let h = host(), reel = Reel(h); reel.bars = 4
        play(h, to: 120); reel.open(); play(h, to: 126, reel: reel); reel.act { $0.step(5) }; reel.act { $0.set(follow: true) }; reel.choice = ReelExportChoice(master: false, outputs: [false, true, false, false])
        XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 20, bars: 4)); play(h, to: 127, reel: reel)
        reel.reopen { play(h, to: 180) }                                                    // closed, played on live, opened again
        XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 20, bars: 4)); XCTAssertTrue(reel.page.follow); XCTAssertEqual(reel.choice.outputs[1], true); XCTAssertEqual(reel.page.phase, .counting)
        play(h, to: 203, reel: reel); XCTAssertEqual(reel.page.phase, .looping); XCTAssertGreaterThan(reel.page.session.bars, 40, "what was played since is on the strip"); let on = reel.page.loop; XCTAssertGreaterThan(on.startBar, 20)
        reel.reopen(); XCTAssertEqual(reel.page.loop, on, "§1.6: in FOLLOW, the window that was showing")
        reel.reopen(tape: 12); XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 0, bars: 4), "§1.3: another tape has no such place"); XCTAssertTrue(reel.page.follow)
        reel.close(); h.render(512); stop(h); assertClean(h, "reopened")
    }

    func testTheStatusSaysWhatTheHostIsReallySent() {                                       // REEL PAGE test 9. The tape files what is heard of the live engine and nothing else, so it says which of the two it is
        for follow in [false, true] {
            let h = host(), reel = Reel(h); reel.bars = 4; play(h, to: 60.5); reel.open(); if follow { reel.act { $0.set(follow: true) } }; h.render(512)
            func liveIsHeard(for beats: Double = 0.9) -> Bool { let was = h.kernel.tape.eventCount, sent = h.events.count; play(h, to: beat(h) + beats, reel: reel); XCTAssertGreaterThan(h.events.count, sent, "something is sounding"); return h.kernel.tape.eventCount > was }
            reel.poll(); var counts: [Int] = []
            while case .counting(let n) = reel.status { counts.append(n); let live = liveIsHeard(for: 1); if n > 1 { XCTAssertTrue(live, "live, until the count is over") }; reel.poll() }
            XCTAssertEqual(counts, [8, 7, 6, 5, 4, 3, 2, 1], "asked for just after beat 60.5, for the bar line at 68")
            for _ in 0..<6 { XCTAssertEqual(reel.status, .reel); XCTAssertFalse(liveIsHeard(for: 3)); reel.poll() }
            stop(h); reel.poll(); XCTAssertEqual(reel.status, .reel, "stopped, with the outputs still the reel's"); start(h); h.render(512); reel.poll(); XCTAssertEqual(reel.status, .reel); XCTAssertFalse(liveIsHeard(for: 3), "PLAY starts the reel")
            XCTAssertTrue(h.kernel.looper.ask(.leave)); h.render(512); _ = reel.page.poll(reel.state(), defaultBars: { 4 }); XCTAssertEqual(reel.status, .live, "live has the outputs, whatever the page has asked for"); XCTAssertTrue(liveIsHeard(for: 0.4))
            play(h, to: beat(h) + 9, reel: reel); XCTAssertEqual(reel.status, .reel, "it asked again"); XCTAssertEqual(h.kernel.reelStateValue(), 2)
            reel.close(); h.render(512); XCTAssertEqual(h.kernel.reelStateValue(), 0, "closed: live from the next buffer on, which is why the header's icon needs no look of its own for it"); XCTAssertTrue(liveIsHeard(for: 3)); stop(h); assertClean(h, "status")
        }
    }
    func testEveryNoteIsTheLanesThatSentItOnWhicheverOutput() {                             // REEL PAGE §6.1: riff and stack alike
        let h = host { s in
            var l = s.euclideousLinesResolved
            for i in l.indices { l[i].enabled = true; l[i].riffOn = true; l[i].pulses = 3 + i; l[i].notesOn = i == 2 }; l[2].notesLitOrder = [1, 3]
            l[0].riffOutMask = 0b1000; l[1].riffOutMask = 0b0011; l[2].notesOutMask = 0b0001; l[3].riffOutMask = 0b0100          // lane 1 on D, lane 2 on A and B, lane 3's stack on A and its riff on C, lane 4 on C
            s.euclideousLines = l
        }
        play(h, to: 33); let c = h.kernel.tape.loopContent(from: 0, to: 32 * 960)
        let a = h.kernel.tape.activity, want: [Set<Int>] = [[1, 2], [1], [2, 3], [0]]
        for o in 0..<4 {
            let notes = c.notes.filter { $0.output == o }, strip = Array(a[(o * 5)..<(o * 5 + 5)])
            XCTAssertEqual(Set(notes.map { $0.lane ?? -1 }), want[o], "output \(o)"); XCTAssertEqual(Set((0..<5).filter { !strip[$0].isEmpty }), want[o], "and the strip counts them so")
            var struck = 0; for list in strip { for n in list.prefix(32) { struck += Int(n) } }; XCTAssertGreaterThanOrEqual(struck, notes.count, "(two lanes on one key at one instant are one note)")
        }
    }

    // MARK: the review of 2026-12-24

    /// A session with every lane on MIDI IN: nothing sounds until a key is held.
    private func silent() -> Host { Host(HardeningCorpus.box(for: { var s = PluginState.makeInit(); s.euclideousNoteSource = .midi; var l = s.euclideousLinesResolved; for i in l.indices { l[i].poolSrcMask = 0b00001 }; s.euclideousLines = l; return s }())) }
    private func keysDown(_ h: Host) { h.render(512, midi: [60, 64, 67].map { (0, UInt8(0), [0x90, $0, 100]) }) }

    func testAPlayerWhoStartsLateIsNotCutOffForSilence() {                                  // the host had been running for 20 bars: the page took those for the music, and looped them over the first notes played
        let h = silent(), reel = Reel(h)
        play(h, to: 1); reel.poll(); play(h, to: 81.5, reel: reel); XCTAssertFalse(reel.page.seated); XCTAssertEqual(reelEmptyLabel(reel.page.waited), "0 / 8 BARS")
        keysDown(h); play(h, to: 90, reel: reel); XCTAssertEqual(reelEmptyLabel(reel.page.waited), "2 / 8 BARS", "bars 21 and 22, counted from the first with a note in it"); XCTAssertFalse(h.kernel.looper.report().looping)
        play(h, to: 112.5, reel: reel); XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 20, bars: 8), "and that is where the loop begins"); XCTAssertEqual(reel.page.phase, .counting); play(h, to: 121, reel: reel); XCTAssertEqual(reel.page.phase, .looping); XCTAssertGreaterThan(reel.content.notes.count, 20)
        reel.close(); h.render(512); play(h, to: 130); reel.open(); XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 20, bars: 8), "opened afresh it is the same: the first loop with something in it"); reel.close(); h.render(512); stop(h); assertClean(h, "a late start")
    }
    func testAResetLeavesTheReelWhereItIs() {                                               // some hosts reset a plug-in at every PLAY; the app does when the sample rate has changed. The tile said REEL, and live played for two bars and went onto the tape
        for follow in [false, true] {
            let h = host(), reel = Reel(h); reel.bars = 4; play(h, to: 60); reel.open(); if follow { reel.act { $0.set(follow: true) } }; play(h, to: 73, reel: reel); XCTAssertEqual(reel.page.phase, .looping)
            let events = h.kernel.tape.eventCount, once = struck(h, from: 0, to: 64)
            h.kernel.reset(); play(h, to: 90, reel: reel); XCTAssertTrue(h.kernel.looper.report().looping, "while playing"); XCTAssertEqual(reel.status, .reel)
            func part(_ a: Int, _ b: Int, by: Int) -> [[Int]] { once.filter { $0[0] >= a * 1000 && $0[0] < b * 1000 }.map { [$0[0] + by * 1000, $0[1], $0[2]] } }
            assertSame(struck(h, from: 76, to: 89), follow ? part(12, 25, by: 64) : part(12, 16, by: 64) + part(0, 9, by: 80), "and it goes on from where it was")
            stop(h); reel.poll(); h.kernel.reset(); h.render(512); reel.poll(); XCTAssertEqual(reel.status, .reel, "while stopped")
            h.kernel.reset(); start(h); play(h, to: 6, reel: reel); XCTAssertTrue(h.kernel.looper.report().looping, "and at PLAY"); XCTAssertEqual(reel.status, .reel)
            XCTAssertEqual(h.kernel.tape.eventCount, events, "nothing live has gone onto the tape"); reel.close(); h.render(512); stop(h); assertClean(h, "resets")
        }
    }
    func testAResetWhileItCountsLetsItCountOn() {
        let h = host(), reel = Reel(h); reel.bars = 4; play(h, to: 60.5); reel.open(); play(h, to: 63, reel: reel); XCTAssertEqual(reel.page.phase, .counting)
        h.kernel.reset(); play(h, to: 67.5, reel: reel); XCTAssertEqual(reel.status, .counting(1)); play(h, to: 69, reel: reel); XCTAssertEqual(reel.status, .reel, "on the bar line it said")
        reel.close(); h.render(512); stop(h); assertClean(h, "a reset during the count")
    }
    /// Every new session's gates, lanes that share outputs, a NUDGE here and there: what the Router then sends is not in time order.
    private func shared(_ rng: inout SeededRNG) -> PluginState {
        var s = PluginState.makeInit(); s.stampNewSessionGates(); var l = s.euclideousLinesResolved
        let drums = Bool.random(using: &rng)
        for i in l.indices {
            l[i].enabled = i < 3; l[i].steps = Int.random(in: 4...16, using: &rng); l[i].pulses = Int.random(in: 3...8, using: &rng); l[i].rate = [.r1_8, .r1_16].randomElement(using: &rng)!; l[i].riffOutMask = [1, 1, 3].randomElement(using: &rng)!; l[i].notesOutMask = 1
            l[i].riffOn = true; l[i].notesOn = Bool.random(using: &rng); l[i].riffNudge = [0, 0, 6, -9].randomElement(using: &rng)!; if drums { l[i].laneMode = .drum; l[i].drumNote = 36 }
        }
        s.euclideousLines = l; return s
    }
    /// Notes as a host that goes by the stamps hears them (`HardeningInvariants` §3.2): [cable and key, start, end] in samples, and what is still down at the end.
    private func byStamp(_ h: Host) -> (notes: [[Int64]], down: [Int64]) {
        var all: [(t: Int64, n: Int)] = []
        for w in h.windows { for i in w.firstEvent..<w.endEvent where h.events[i].isNoteOn || h.events[i].isNoteOff { all.append((h.events[i].sample == renderSampleImmediate ? w.start : h.events[i].sample, i)) } }
        all.sort { $0.t != $1.t ? $0.t < $1.t : $0.n < $1.n }
        var down: [Int64: Int64] = [:], notes: [[Int64]] = []
        for (t, n) in all { let e = h.events[n], k = Int64(e.cable) << 11 | Int64(e.channel) << 7 | Int64(e.b1); if let from = down.removeValue(forKey: k) { notes.append([k, from, t]) }; if e.isNoteOn { down[k] = t } }
        return (notes, down.keys.sorted())
    }
    func testLanesThatShareAnOutputLeaveNoKeyDownAfterAVisit() {                            // audio 1, through the Router: down at the host alone, so STOP did not end it
        for seed in 0..<40 {
            var rng = SeededRNG(seed: UInt64(seed + 1) &* 0x8CB9_2BA7_2F3D_8DD7); let frames = [256, 512, 1024, 2048].randomElement(using: &rng)!
            let h = Host(HardeningCorpus.box(for: shared(&rng))), reel = Reel(h); reel.bars = 2; h.render(512, midi: [60, 64, 67].map { (0, UInt8(0), [0x90, $0, 100]) })
            play(h, to: 17, frames: frames); reel.open(); play(h, to: 31, reel: reel, frames: frames); XCTAssertEqual(reel.page.phase, .looping); reel.close(); play(h, to: 60, frames: frames)
            var off = PluginState.makeInit(), l = off.euclideousLinesResolved; for i in l.indices { l[i].enabled = false }; off.euclideousLines = l; h.publish(HardeningCorpus.box(for: off)); play(h, to: 72, frames: frames)      // the lanes are switched off: nothing strikes the key again
            XCTAssertEqual(byStamp(h).down, [], "seed \(seed), \(frames) frames"); stop(h); h.render(frames); XCTAssertEqual(byStamp(h).down, [], "and stopped"); if testRun?.failureCount ?? 0 > 0 { return }
        }
    }
    func testTheTapeHasEveryNoteAsLongAsItWasHeard() {                                      // audio 2, through the Router
        var checked = 0
        for seed in 0..<40 {
            var rng = SeededRNG(seed: UInt64(seed + 1) &* 0xD1B5_4A32_D192_ED03); let frames = [256, 512, 1024].randomElement(using: &rng)!
            let h = Host(HardeningCorpus.box(for: shared(&rng))); h.render(512, midi: [60, 64, 67].map { (0, UInt8(0), [0x90, $0, 100]) }); play(h, to: 63.9, frames: frames); stop(h)
            func tick(_ s: Int64) -> Int { Int((Double(s) * 2 / 48_000 * 960).rounded()) }
            var tape: [Int64: [(on: Int, off: Int)]] = [:], open: [Int64: Int] = [:]
            for e in h.kernel.tape.loopContent(from: 0, to: 64 * 960).events where e.b0 & 0xF0 != 0xB0 { let k = Int64(e.cable) << 11 | Int64(e.b0 & 15) << 7 | Int64(e.b1), t = Int((e.beat * 960).rounded()); if e.b0 & 0xF0 == 0x90 { open[k] = t } else if let from = open.removeValue(forKey: k) { tape[k, default: []].append((from, t)) } }
            for n in byStamp(h).notes where tick(n[2]) - tick(n[1]) > 6 && tick(n[1]) < 63 * 960 {
                checked += 1; let near = tape[n[0]]?.first { abs($0.on - tick(n[1])) <= 2 && abs($0.off - tick(n[2])) <= 3 }
                if near == nil { XCTFail("seed \(seed), \(frames) frames: cable \(n[0] >> 11) key \(n[0] & 127) heard from \(tick(n[1])) to \(tick(n[2])), on the tape \(tape[n[0]]?.filter { abs($0.on - tick(n[1])) < 40 } ?? [])"); return }
            }
        }
        XCTAssertGreaterThan(checked, 10_000)
    }

    func testPadsOfAnEngineOnItsOwnClockComeBackWhenTheReelCloses() {                       // audio 11: KEEP PLAYING, with the host stopped
        let h = host { s in
            var l = s.euclideousLinesResolved
            for i in l.indices { l[i].enabled = i == 0 }
            l[0].pulses = 1; l[0].steps = 4; l[0].rate = .r1_1; l[0].riffOn = true; l[0].notesOn = false; l[0].riffGateMode = .rel; l[0].riffGateShortPct = 100; l[0].riffGateLongPct = 100       // one hit every four bars, ringing until the next
            s.euclideousLines = l
        }
        let reel = Reel(h); play(h, to: 20); h.kernel.setFreeRunEnabled(true); stop(h); func render(_ beats: Double) { for _ in 0..<Int(beats * 24_000 / 512) { h.render(512) } }
        render(1); XCTAssertTrue(h.kernel.diag.effectivePlaying); let pads = byStamp(h).down; XCTAssertFalse(pads.isEmpty, "its clock starts at beat 0: the pad is struck"); reel.open(); render(8); XCTAssertEqual(byStamp(h).down, [], "the reel has the outputs, and the host is stopped")
        reel.close(); h.render(512); XCTAssertEqual(byStamp(h).down, pads, "live is back, and what it holds"); h.kernel.setFreeRunEnabled(false); h.render(512); h.render(512); XCTAssertEqual(byStamp(h).down, [])
    }

    func testAllNotesOffReachesTheHostWhileAReelIsOpen() {                                  // STOP pressed again in the app, or the settings' button: it went to the live engine, which nobody hears
        let h = host(), reel = Reel(h); play(h, to: 60); reel.poll(); play(h, to: 72, reel: reel)
        for stopped in [false, true] {
            if stopped { stop(h) }; let from = h.events.count; h.kernel.euclideousAllNotesOffRequest(); h.render(512)
            XCTAssertEqual(h.events[from...].filter { $0.status == 0xB0 && $0.b1 == 123 }.map { Int($0.cable) }.sorted(), [1, 2, 3, 4], stopped ? "stopped" : "playing")
        }
        XCTAssertEqual(HardeningInvariants.checkBalance(Array(h.events)).filter { $0.hasPrefix("ORPHAN") }, [])
    }
    func testABarOfAnotherTimeSignatureLeavesTheWindowWhereItIs() {
        for follow in [false, true] {
            let h = host(), reel = Reel(h); reel.bars = 4; play(h, to: 120); reel.open(); play(h, to: 126, reel: reel); reel.act { $0.step(5) }; h.render(512); if follow { reel.act { $0.set(follow: true) } }; play(h, to: 128, reel: reel)
            XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 20, bars: 4))
            h.bpb = 2; play(h, to: 129.5, reel: reel); XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 40, bars: 8), "the same beats, in bars of two"); h.bpb = 4; play(h, to: 139.5, reel: reel)
            XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 20, bars: 4)); XCTAssertEqual(reel.page.remembered(reel.choice).start, 80)
            assertSame(struck(h, from: 127, to: 139), struck(h, from: 83, to: 95).map { [$0[0] + 44_000, $0[1], $0[2]] }, "and nothing of it is heard")
            reel.close(); h.render(512); stop(h); assertClean(h, "a bar of two")
        }
    }

    func testStopAndPlayFromTheTopWhileLoopingPlaysTheLoopFromItsTop() {                   // review 1: silence, for as long as the loop had been playing
        let h = host(), reel = Reel(h); reel.bars = 4
        play(h, to: 50); reel.poll(); play(h, to: 57, reel: reel); reel.act { $0.step(1) }     // bars 5–8, looping
        play(h, to: 61.7, reel: reel); stop(h); start(h)
        let from = h.events.count
        play(h, to: 16, reel: reel)
        let again = struck(h, from: 0, to: 16)
        XCTAssertEqual(again.map { $0[2] }, reel.content.notes.sorted { ($0.start, $0.output, $0.pitch) < ($1.start, $1.output, $1.pitch) }.map { Int($0.pitch) }, "the whole loop, once"); XCTAssertGreaterThan(h.events.count, from)
        XCTAssertEqual(reel.page.phase, .looping); stop(h); assertClean(h, "stop and play")
    }
    func testAStopInMidBarKeepsTheNextRunsDownbeatsOnBarLines() {                          // review 5
        let h = host(), reel = Reel(h); reel.bars = 4
        play(h, to: 21.3); stop(h); start(h); play(h, to: 40)
        reel.poll(); reel.act { $0.step(2) }; reel.act { $0.nudge(2) }
        XCTAssertEqual(reel.page.loop.startBar, 10, "stopped in bar 6: the second run starts on the tape's bar 7")
        XCTAssertEqual(Int(reel.page.start * 960), h.kernel.tape.runs[1].tick + 16 * 960, "bars 5–8 of the second run")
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
        XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 0, bars: 4)); XCTAssertEqual(reel.page.span, 12, "four bars of three")
        play(h, to: 50, reel: reel); XCTAssertEqual(reel.page.phase, .looping); XCTAssertEqual(reel.page.session.bars, 15, "taking over on beat 45")
        h.bpb = 4; play(h, to: 60, reel: reel); XCTAssertEqual(reel.page.barBeats, 4); XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 0, bars: 3), "the same twelve beats"); XCTAssertEqual(reel.page.span, 12)
        reel.close(); h.render(512); stop(h); assertClean(h, "signatures")
    }
    func testAPanicWhileALoopPlaysReachesTheHost() {
        let h = host(), reel = Reel(h); play(h, to: 60); reel.poll(); play(h, to: 72, reel: reel)
        let from = h.events.count; h.kernel.panic(); h.render(512)
        XCTAssertTrue(h.events[from...].contains { $0.status == 0xB0 && $0.b1 == 123 }); XCTAssertEqual(HardeningInvariants.checkBalance(Array(h.events)).filter { $0.hasPrefix("ORPHAN") }, [])
    }
    func testAReelThatWasLostIsAskedForAgain() {                                            // whatever took it away: the page asks for what it wants until it has it
        let h = host(), reel = Reel(h); play(h, to: 60); reel.poll(); play(h, to: 72, reel: reel)
        XCTAssertTrue(h.kernel.looper.ask(.leave)); h.render(512); XCTAssertFalse(h.kernel.looper.report().looping)
        play(h, to: 82, reel: reel); XCTAssertTrue(h.kernel.looper.report().looping, "and it is counted in"); reel.close(); h.render(512); stop(h); assertClean(h, "lost")
    }
    func testClosedWhileStoppedAndOpenedAgain() {                                           // review 15: a close that was only heard at the next PLAY used to undo what was picked since
        let h = host(), reel = Reel(h); play(h, to: 60); reel.poll(); play(h, to: 72, reel: reel); stop(h)
        reel.close(); reel.poll(); reel.act { $0.step(1) }                                  // (nothing is rendered in between)
        let want = reel.page.loop; XCTAssertEqual(want.startBar, 8)
        start(h); play(h, to: 3, reel: reel)
        XCTAssertEqual(reel.page.loop, want); XCTAssertEqual(reel.page.phase, .looping, "PLAY starts it, with no count"); XCTAssertTrue(h.kernel.looper.report().looping)
    }
    func testOpenedOnAnEmptySessionItWaitsThenLoopsWhatWasPlayed() {
        let h = host(); stop(h)
        let k = Host(HardeningCorpus.box(for: PluginState.makeInit())), reel = Reel(k); k.playing = false; k.render(512); reel.poll(); XCTAssertFalse(reel.page.seated)
        k.render(512, midi: [60, 64, 67].map { (0, UInt8(0), [0x90, $0, 100]) }); start(k); play(k, to: 20, reel: reel)
        XCTAssertFalse(reel.page.seated); XCTAssertEqual(reel.page.waitsFor, 8); play(k, to: 48, reel: reel); XCTAssertEqual(reel.page.loop, ReelLoop(startBar: 0, bars: 8)); XCTAssertEqual(reel.page.phase, .looping)
        XCTAssertEqual(struck(k, from: 36, to: 44).map { [$0[0] - 36_000, $0[1], $0[2]] }, struck(k, from: 0, to: 8), "eight bars played, one to count, and round"); reel.close(); k.render(512); stop(k); assertClean(k, "opened on nothing")
    }

    /// REEL PAGE §2.2, test 3: what the host hears of LOOP through a real Kernel, and the files of what is looped, are what they were before FOLLOW was built. Pinned on 3755a3c7. The requests go straight to the player, so a change
    /// in what the page asks for cannot hide a change in what is played. (The ninth was pinned again on 2026-12-24, one pad more: `ReelLooperTests.testLoopPlaysWhatItPlayedBeforeFollow` says why. The files are as they were.)
    func testLoopAndItsFilesAreWhatTheyWereBeforeFollow() {
        var now: [String] = []
        for seed in 0..<10 {
            var rng = SeededRNG(seed: UInt64(seed + 1) &* 0xD6E8_FEB8_6659_FD93)
            let h = host { s in
                var l = s.euclideousLinesResolved
                for i in l.indices { l[i].steps = Int.random(in: 3...16, using: &rng); l[i].pulses = Int.random(in: 1...6, using: &rng); l[i].gate = Double.random(in: 0.2...0.99, using: &rng); l[i].rate = [.r1_4, .r1_8, .r1_16, .r1_1].randomElement(using: &rng)! }
                s.euclideousLines = l
            }
            h.bpb = [4, 4, 3].randomElement(using: &rng)!; let frames = [64, 512, 1024, 4096].randomElement(using: &rng)!
            var from = 0.0, span = 4 * h.bpb, files = StreamHash()
            func ask(_ c: ReelCommand) {
                let lo = Int(from * 960), hi = Int((from + span) * 960)
                XCTAssertTrue(h.kernel.looper.ask(c, h.kernel.tape.loopContent(from: lo, to: hi).events, start: from, span: span))
                for f in h.kernel.tape.loopFiles(from: lo, to: hi, barBeats: h.bpb, choice: ReelExportChoice(master: true, outputs: [true, true, true, true])) { files.add(f.data) }
            }
            play(h, to: 60, frames: frames); ask(.show)
            for _ in 0..<50 {
                func pick() { from = h.bpb * Double(Int.random(in: 0...14, using: &rng)); span = h.bpb * Double([1, 2, 3, 4, 8].randomElement(using: &rng)!) }
                switch Int.random(in: 0..<11, using: &rng) {
                case 0...2: pick(); ask(.show)
                case 3...4: pick(); ask(.slide)
                case 5: ask(.fill)
                case 6: ask(.leave)
                case 7: stop(h); start(h, at: [0, beat(h), 7.3].randomElement(using: &rng)!)
                case 8: start(h, at: h.bpb * Double(Int.random(in: 0...12, using: &rng)))         // a jump while playing
                default: break
                }
                play(h, to: beat(h) + Double.random(in: 0.1...6, using: &rng), frames: frames)
            }
            ask(.leave); h.render(512); stop(h); assertClean(h, "seed \(seed)")
            var heard = StreamHash(); for e in h.events { heard.add(e.sample, e.cable, e.b0, e.b1, e.b2) }
            now.append(heard.text + " / " + files.text)
        }
        XCTAssertEqual(now, ["1308 235ef6cfa4f09059 / 155 fbee7ee0205dd72d", "2140 7fc4602c13d4c675 / 185 10d3e9afc49e38a7",
                             "4248 66e5f2d760fd12c9 / 160 d3855037a12d9f02", "1168 9927e32a6f4a86e1 / 195 8137976f3a1b344b",
                             "1396 b1d82ac31546a335 / 155 cdff7632be49a2e3", "3952 c7d7f13697c503d / 200 cd8ed93daf6cd04f",
                             "8520 d317cfb13ea02929 / 150 8450423fe90a078a", "2320 ae218ca4d042d811 / 185 c22b6b7af8bb6c7a",
                             "3028 474012386ffba63d / 180 c71836a9f995dff2", "1440 eef45263b1db1a71 / 135 5d7efb3dea877e21"])
    }

    func testAnyWalkThroughTheReelOnAnyHostLeavesNothingOutOfPlace() {
        for seed in 0..<24 {
            var rng = SeededRNG(seed: UInt64(seed + 1) &* 0xA076_1D64_78BD_642F)
            let sharing = seed >= 14                                                        // every new session's gates, and lanes that share outputs: the Router sends out of time order, so only the stamps can say what is down
            let h = sharing ? Host(HardeningCorpus.box(for: shared(&rng))) : host { s in
                var l = s.euclideousLinesResolved
                for i in l.indices { l[i].steps = Int.random(in: 3...16, using: &rng); l[i].pulses = Int.random(in: 1...6, using: &rng); l[i].gate = Double.random(in: 0.2...0.99, using: &rng); l[i].rate = [.r1_4, .r1_8, .r1_16, .r1_1].randomElement(using: &rng)! }
                s.euclideousLines = l
            }
            if sharing { keysDown(h) }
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
                case 7: if open { let x = CGFloat.random(in: 0...800, using: &rng); if Bool.random(using: &rng) { reel.act { $0.centre(atX: x, width: 800) } } else { reel.act { $0.drag(from: $0.loop, by: x - 400, width: 800) } } }
                case 12: if open { reel.act { $0.set(follow: !$0.follow) } }
                case 13: if open { reel.reopen { if Bool.random(using: &rng) { play(h, to: beat(h) + 2, frames: frames) } } }
                case 8: if open { let b = reel.page.barBeats, at = b * Double(Int.random(in: 0...30, using: &rng)); reel.act { $0.load(startBeat: at, endBeat: at + b * 3, session: reel.session(holding: at)) } }
                case 9: stop(h); if Bool.random(using: &rng) { h.render(512) }; start(h, at: [0, beat(h), 7.3].randomElement(using: &rng)!)
                case 10: start(h, at: h.bpb * Double(Int.random(in: 0...12, using: &rng)))       // a jump while playing
                case 11: h.tempo = Double.random(in: 60...180, using: &rng); start(h, at: Double(Int.random(in: 0...20, using: &rng)))
                case 14: if sharing { h.kernel.reset() }
                case 15: if sharing { h.bpb = [4, 3, 2].randomElement(using: &rng)! }
                default: break
                }
                play(h, to: beat(h) + Double.random(in: 0.1...6, using: &rng), reel: open ? reel : nil, frames: frames)
                if open, reel.page.seated { XCTAssertLessThan(reel.page.start, max(reel.page.engine.endBeat, reel.page.barBeats) + 2 * reel.page.barBeats, "seed \(seed)") }
            }
            if open { reel.close() }
            h.render(512); stop(h); h.render(512)
            let v = (sharing ? [] : HardeningInvariants.checkBalance(h.events)) + HardeningInvariants.checkRange(h.events)
            XCTAssertTrue(v.isEmpty, "seed \(seed): \(v.prefix(3))"); XCTAssertEqual(h.kernel.diag.stuckReason, 0, "seed \(seed)"); XCTAssertEqual(byStamp(h).down, [], "seed \(seed), by the stamps")
            if testRun?.failureCount ?? 0 > 0 { return }
        }
    }
}
