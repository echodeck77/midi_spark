//  ReelLooperTests.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §4): the loop player and the wire, driven window by window without a Kernel. A test marked "review n" is a defect of the page looper this replaced.

import XCTest

/// What the host hears, in the order it was sent.
private final class Host: MIDIEmitter {
    struct E: Equatable { var sample: Int64; var cable: UInt8; var b0: UInt8; var b1: UInt8; var b2: UInt8; var on: Bool { b0 & 0xF0 == 0x90 && b2 > 0 } }
    var out: [E] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { out.append(E(sample: sampleTime, cable: cable, b0: b0, b1: b1, b2: b2)) }
    /// Keys left down, and note-offs nobody asked for, walked in the order sent.
    var faults: [String] {
        var down: [Int: Int] = [:], bad: [String] = []
        for e in out where e.b0 & 0xF0 == 0x90 || e.b0 & 0xF0 == 0x80 {
            let k = Int(e.cable) << 11 | Int(e.b0 & 15) << 7 | Int(e.b1)
            if e.on { down[k, default: 0] += 1; if down[k]! > 1 { bad.append("struck twice: \(e)") } } else { down[k, default: 0] -= 1; if down[k]! < 0 { bad.append("off with no on: \(e)"); down[k] = 0 } }
        }
        return bad + down.filter { $0.value > 0 }.map { "left down: cable \($0.key >> 11) key \($0.key & 127)" }
    }
}

final class ReelLooperTests: XCTestCase {
    private typealias Ev = ReelLooper.Ev
    private let bps = 120.0 / 60.0 / 48_000.0                    // 24 000 samples a beat
    private func on(_ beat: Double, _ key: UInt8 = 60, for length: Double = 0.5, cable: UInt8 = 1) -> Ev { Ev(beat: beat, cable: cable, b0: 0x90, b1: key, b2: 100, length: Float(length)) }
    private func off(_ beat: Double, _ key: UInt8 = 60, cable: UInt8 = 1) -> Ev { Ev(beat: beat, cable: cable, b0: 0x80, b1: key, b2: 0) }

    /// A looper, its wire and a host clock.
    private final class Rig {
        let host = Host(), looper = ReelLooper()
        lazy var wire = ReelWire(host)
        var beat = 0.0, sample: Int64 = 0, frames = 512, bps = 120.0 / 60.0 / 48_000.0, playing = true, bar = 4.0
        var run = TapeRecorder.RunStart.started
        var live: [(beat: Double, b0: UInt8, key: UInt8)] = []           // what the live engine plays
        private var liveDown = Set<UInt8>()
        var heardAt: [(beat: Double, key: UInt8)] = []                   // note-ons at the host, on its beat clock
        func window(jitter: Double = 0) {
            let beats = Double(frames) * bps, b = beat + jitter
            let w = ReelLooper.Window(playing: playing, beat: b, beats: beats, barBeats: bar, sample: sample, frames: Int64(frames), beatsPerSample: bps, run: run)
            run = .none
            let first = host.out.count
            looper.begin(w, wire: wire)
            if playing {
                for e in live where e.beat >= beat && e.beat < beat + beats {
                    let at = sample + Int64(((e.beat - beat) / bps).rounded())
                    if e.b0 == 0x90 { if !liveDown.insert(e.key).inserted { wire.emit(sampleTime: at, cable: 1, 0x80, e.key, 0) } } else if liveDown.remove(e.key) == nil { continue }      // a restrike sends the off first, as the Router does
                    wire.emit(sampleTime: at, cable: 1, e.b0, e.key, e.b0 == 0x90 ? 90 : 0)
                }
            } else { for k in liveDown.sorted() { wire.emit(sampleTime: renderSampleImmediate, cable: 1, 0x80, k, 0) }; liveDown = [] }      // the Router's flush at a stop
            looper.play(w, wire: wire)
            for e in host.out[first...] where e.on { heardAt.append((e.sample == renderSampleImmediate ? beat : beat + Double(e.sample - sample) * bps, e.b1)) }
            sample += Int64(frames)
            if playing { beat += beats }
        }
        func play(to end: Double, jitter: () -> Double = { 0 }) { while beat < end - 1e-9 { window(jitter: jitter()) } }
        func stop() { playing = false; window() }
        /// PLAY from host beat `b`.
        func start(at b: Double) { playing = true; run = .started; beat = b }
        func ask(_ c: ReelCommand, _ ev: [Ev] = [], start: Double = 0, span: Double = 16) { XCTAssertTrue(looper.ask(c, ev, start: start, span: span)) }
    }
    private func struck(_ r: Rig, _ key: UInt8, _ file: StaticString = #filePath, _ line: UInt = #line) -> [Double] { r.heardAt.filter { $0.key == key }.map { ($0.beat * 10_000).rounded() / 10_000 } }

    // MARK: playing the loop

    func testItRepeatsExactlyAtEveryBufferSize() {
        for frames in [64, 256, 441, 512, 1024, 4096] {
            let r = Rig(); r.frames = frames
            r.ask(.show, [on(0, 40), off(0.5, 40), on(3.75, 41), off(4, 41), on(15.5, 42), off(15.75, 42)])
            r.play(to: 47.9)
            XCTAssertEqual(struck(r, 40), [0, 16, 32], "\(frames) frames"); XCTAssertEqual(struck(r, 41), [3.75, 19.75, 35.75], "\(frames)"); XCTAssertEqual(struck(r, 42), [15.5, 31.5, 47.5], "\(frames)")
            r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [], "\(frames)")
        }
    }
    func testANoteOnTheLineBetweenTwoWindowsIsPlayedOnceHoweverTheHostRounds() {          // review 7
        var rng = SystemRandomNumberGenerator()
        let every = (0..<960).map { Double($0) / 60 }                                      // a note every 1/60 beat: thousands of windows, edges everywhere
        for frames in [400, 512, 1024] { for size in [0, 1e-12, 1e-9, 1e-5] {
            let r = Rig(); r.frames = frames
            r.ask(.show, every.flatMap { [on($0, 50, for: 0.01), off($0 + 0.01, 50)] })
            r.play(to: 64) { Double.random(in: -size...size, using: &rng) }
            XCTAssertEqual(struck(r, 50).count, 960 * 4, accuracy: 1, "\(frames) frames, the host's beat out by up to \(size)")
            r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        } }
    }
    func testTheSeamEndsWhatRingsBeforeTheFirstNoteOfTheNextTurn() {                       // review 2
        let r = Rig(); r.frames = 700                                                      // (so beat 16 falls inside a window, not on an edge)
        r.ask(.show, [on(0), off(4), on(12)])                                              // the last note is the first one's key, and still sounding at the end
        r.play(to: 40)
        XCTAssertEqual(struck(r, 60), [0, 12, 16, 28, 32], "the downbeat is struck on every turn")
        let seam = r.host.out.enumerated().filter { $0.element.sample == 16 * 24_000 }
        XCTAssertEqual(seam.map { $0.element.on }, [false, true], "…and at the seam the off goes out first, on the same sample")
        r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
    }
    func testASilentStretchIsSilent() {                                                    // review 3
        let r = Rig(); r.live = (0..<64).map { (Double($0), 0x90, 70) } + (0..<64).map { (Double($0) + 0.5, 0x80, 70) }
        r.play(to: 1); r.ask(.show, [], start: 32, span: 16); r.play(to: 30)
        XCTAssertEqual(struck(r, 70), [0, 1, 2, 3, 4, 5, 6, 7], "the live engine is not heard through a loop with nothing in it")
        XCTAssertTrue(r.looper.report().looping); XCTAssertEqual(r.looper.report().at, 32 + (r.beat - 8).truncatingRemainder(dividingBy: 16), accuracy: 0.03, "and the playhead moves")
    }
    func testAVeryDenseLongLoopIsNotCut() {                                                // review 4
        let r = Rig(); r.frames = 4096
        let n = 256 * 256                                                                  // 64 bars, 256 messages a beat
        r.ask(.show, (0..<n / 2).flatMap { i -> [Ev] in let b = Double(i) / 128; return [on(b, UInt8(i % 100), for: 0.005), off(b + 0.005, UInt8(i % 100))] }, span: 256)
        r.play(to: 256.5)
        XCTAssertEqual(r.heardAt.filter { $0.beat < 255.999 }.count, n / 2, "every note of all 64 bars")
        XCTAssertGreaterThan(r.heardAt.count, n / 2, "…then the start of the next turn")
    }

    // MARK: the count-in

    func testALoopIsCountedInToTheFirstBarLineAWholeBarAwayAndStartsFromItsTop() {
        for frames in [64, 700, 4096] { for (asked, bar, starts) in [(0.6, 4.0, 8.0), (4.0, 4, 8), (4.3, 4, 8), (4.9, 4, 12), (7.99, 4, 12), (5.0, 3, 9), (5.9, 3, 9), (6.9, 3, 12), (10, 3.5, 14)] {
            let r = Rig(); r.frames = frames; r.bar = bar; r.live = (0..<200).map { (Double($0) / 4, 0x90, 70) }
            r.play(to: asked); let from = r.beat
            guard reelTakeover(after: from, barBeats: bar) == starts else { XCTFail("the case does not say what it means: asked at \(from)"); continue }
            r.ask(.show, [on(0, 40), off(0.5, 40), on(2, 41), off(2.5, 41)], start: 100, span: 2 * bar); r.play(to: starts + 2 * bar + 0.2)
            XCTAssertEqual(struck(r, 40), [starts, starts + 2 * bar], "\(frames) frames, asked at \(asked) in bars of \(bar)"); XCTAssertEqual(struck(r, 41), [starts + 2])
            XCTAssertEqual(struck(r, 70), (0..<Int(starts * 4)).map { Double($0) / 4 }, "live is heard up to the loop's first beat, and not after"); XCTAssertGreaterThanOrEqual(starts - from, bar * 7 / 8 - 0.2)
            r.ask(.leave); r.window(); r.stop(); XCTAssertEqual(r.host.faults, [])
        } }
    }
    func testWhatRingsEndsOnTheVerySampleTheLoopStarts() {
        let r = Rig(); r.frames = 700
        r.live = [(0, 0x90, 70), (15.99, 0x90, 71), (16.01, 0x90, 72)]                     // 70 rings on; 71 is struck 240 samples before the loop starts, 72 just after it
        r.play(to: 11); r.ask(.show, [on(0, 40), off(1, 40)]); r.play(to: 17)
        XCTAssertEqual(struck(r, 71), [15.99], "heard, although its window is the one the loop starts in"); XCTAssertEqual(struck(r, 72), [])
        XCTAssertEqual(r.host.out.filter { $0.sample == 16 * 24_000 }.map { [$0.b1, $0.on ? 1 : 0] }, [[70, 0], [71, 0], [40, 1]])
    }
    func testALiveDownbeatThatRoundingOrANudgeSendsEarlyIsNotHeardBesideTheLoops() {       // found by ReelLoopHostTests: the Router truncates to a sample where the looper rounds, and the live bar 9 sounded with the loop's bar 1
        let r = Rig(); r.frames = 700
        r.play(to: 12); r.ask(.show, [on(0, 40), off(1, 40)]); r.play(to: 15.96)
        let w = ReelLooper.Window(playing: true, beat: r.beat, beats: 700 * bps, sample: r.sample, frames: 700, beatsPerSample: bps)
        r.looper.begin(w, wire: r.wire)
        for (key, sample, meant) in [(70, 383_999, 16.0), (71, 383_700, 16.0), (72, 383_700, 15.75), (73, 383_700, .nan)] as [(UInt8, Int64, Double)] { r.wire.markOnset(meant); r.wire.emit(sampleTime: sample, cable: 1, 0x90, key, 90) }
        r.looper.play(w, wire: r.wire)
        XCTAssertEqual(r.host.out.filter { $0.on }.map { $0.b1 }, [72, 73, 40])
        let e = Rig(); e.play(to: 12); e.ask(.show, [on(0, 40), off(1, 40)]); while e.beat < 15.97 { e.window() }        // 512 frames: the loop starts on a window's edge, and the strike leaves in the window before
        e.wire.markOnset(16); e.wire.emit(sampleTime: 383_999, cable: 1, 0x90, 70, 90); e.wire.emit(sampleTime: 383_999, cable: 1, 0x80, 70, 0); e.play(to: 16.1)
        XCTAssertEqual(e.host.out.filter { $0.on }.map { $0.b1 }, [40]); e.ask(.leave); e.window(); XCTAssertEqual(e.host.faults, [], "and what was not heard to start is not heard to end")
    }
    func testAnotherLoopPickedDuringTheCountDoesNotStartItAgain() {
        let r = Rig(); r.play(to: 1); r.ask(.show, [on(0, 40)]); r.play(to: 5)
        r.ask(.show, [on(0, 50)], start: 32); r.play(to: 6); r.ask(.slide, [on(0, 51), off(1, 51)], start: 36, span: 8); r.play(to: 17)
        XCTAssertEqual(struck(r, 51), [8, 16], "the last one picked, when the first would have started"); XCTAssertEqual(r.heardAt.count, 2)
    }
    func testAStopDuringTheCountLeavesTheLoopReadyAndPlayStartsIt() {
        for at in [0, 5, 6.2] {
            let r = Rig(); r.live = [(0, 0x90, 70)]; r.play(to: 1); r.ask(.show, [on(0, 40), off(1, 40)]); r.play(to: 5); XCTAssertTrue(r.looper.report().counting)
            r.stop(); XCTAssertEqual(r.host.faults, [], "the live note was let go"); XCTAssertTrue(r.looper.report().looping); XCTAssertFalse(r.looper.report().counting)
            r.heardAt = []; r.playing = true; r.run = at == 5 ? .resumed : .started; r.beat = at; r.play(to: at + 16)
            XCTAssertEqual(struck(r, 40), at == 0 ? [0] : [20], "PLAY from \(at): no second count, and the loop's bars are the host's")
        }
    }
    func testAHostThatCyclesOrMovesDuringTheCountCarriesOnCounting() {
        let r = Rig(); r.play(to: 14); r.ask(.show, [on(0, 40)]); r.play(to: 16); r.beat = 0; r.run = .jumped; r.window()      // to be on 20; the host goes round at 16
        XCTAssertEqual(r.looper.report().startsIn, 4, accuracy: 0.03); r.play(to: 5); XCTAssertEqual(struck(r, 40), [4])
        let m = Rig(); m.play(to: 1); m.ask(.show, [on(0, 40)]); m.play(to: 3); m.beat = 41.7; m.run = .jumped; m.play(to: 50)      // moved off its bars with 5 beats to go
        XCTAssertEqual(struck(m, 40), [48], "on a bar line of the host's")
        let b = Rig(); b.play(to: 1); b.ask(.show, [on(0, 40)], span: 12); b.play(to: 6); b.bar = 3; b.play(to: 13); XCTAssertEqual(struck(b, 40), [9], "a new time signature: its own bar line, a whole bar away")
    }
    func testClosingDuringTheCountChangesNothingAListenerCanHear() {
        let a = Rig(), b = Rig()
        for i in 0..<40 { let at = Double(i) / 2, key = UInt8(60 + i % 5); a.live.append((at, 0x90, key)); a.live.append((at + 1.2, 0x80, key)) }
        a.live.sort { $0.beat < $1.beat }; b.live = a.live
        a.play(to: 2); a.ask(.show, [on(0, 40)]); a.play(to: 5); a.ask(.leave); a.play(to: 20); b.play(to: 20)
        XCTAssertEqual(a.host.out, b.host.out)
    }
    func testTheReportCountsDown() {
        let r = Rig(); r.play(to: 2); r.ask(.show, [on(0, 40)], start: 64, span: 8)
        r.window(); var last = r.looper.report(); XCTAssertTrue(last.counting); XCTAssertEqual([last.start, last.end], [64, 72]); XCTAssertEqual(last.startsIn, 8 - r.beat, accuracy: 1e-9, "as of the window's end")
        while r.beat < 7.97 { r.window(); let now = r.looper.report(); XCTAssertLessThan(now.startsIn, last.startsIn); last = now }
        r.window(); r.window(); XCTAssertTrue(r.looper.report().looping); XCTAssertEqual(r.looper.report().at, 64, accuracy: 0.05)
    }

    // MARK: back to live

    func testAPadIsStruckOnceWhenALoopIsPickedInTheWindowPlayStarts() {
        let r = Rig(); r.play(to: 5); r.stop()
        r.ask(.show, [on(0, 40, for: 15), off(15, 40)]); r.start(at: 2); r.play(to: 3)
        XCTAssertEqual(r.host.out.filter { $0.on }.count, 1); XCTAssertEqual(struck(r, 40), [2], "two beats into its bar, with thirteen to run")
    }
    func testClosingLetsGoOfTheLoopAndLiveIsWholeAgain() {                                 // review 11: a drone struck once must not be lost
        let r = Rig(); r.live = [(0, 0x90, 70), (9.5, 0x90, 71), (10, 0x80, 71), (30, 0x80, 70)]
        r.play(to: 3); r.ask(.show, [on(0, 40), off(15, 40)]); r.play(to: 17.2); r.ask(.leave); r.play(to: 40)
        XCTAssertEqual(struck(r, 70), [0, 17.216], "the drone the live engine has held all along sounds again at once…")
        XCTAssertEqual(r.host.out.filter { $0.b1 == 70 }.map { $0.on }, [true, false, true, false], "…and ends when it really does")
        XCTAssertEqual(struck(r, 71), [], "a note that came and went meanwhile is not heard, nor its note-off"); XCTAssertEqual(r.host.faults, [])
    }
    func testAShortLiveNoteIsNotStruckAgainOnTheWayBack() {
        let r = Rig(); r.live = [(16.5, 0x90, 70), (18, 0x80, 70)]
        r.ask(.show, [on(0, 40), off(1, 40)]); r.play(to: 17); r.ask(.leave); r.play(to: 20)
        XCTAssertEqual(struck(r, 70), [], "half a beat in, an attack off the beat would be a wrong note")
    }
    func testClosingPutsTheControllersBackWhereLiveHasThem() {                             // the engine sends one only when it changes: a filter the loop had moved stayed moved
        func cc(_ b: Double, _ n: UInt8, _ v: UInt8) -> Ev { Ev(beat: b, cable: 1, b0: 0xB0, b1: n, b2: v) }
        func sent(_ r: Rig, _ from: Int) -> [[UInt8]] { r.host.out[from...].filter { $0.b0 == 0xB0 }.map { [$0.b1, $0.b2] } }
        for stopped in [false, true] {
            let r = Rig(); for (n, v) in [(74, 100), (71, 64), (10, 5)] as [(UInt8, UInt8)] { r.wire.emit(sampleTime: 0, cable: 1, 0xB0, n, v) }
            r.play(to: 1); r.ask(.show, [cc(0, 74, 20), cc(0, 71, 64), cc(3, 1, 9)]); r.play(to: 12)
            r.wire.emit(sampleTime: r.sample, cable: 1, 0xB0, 10, 6)                       // moved by the live engine while the loop had the output
            if stopped { r.stop() }
            let from = r.host.out.count; r.ask(.leave); r.window()
            XCTAssertEqual(sent(r, from).sorted { $0[0] < $1[0] }, [[10, 6], [74, 100]], "what differs, once: 71 is where live has it, and live has never set 1"); let now = r.host.out.count; r.window(); XCTAssertEqual(sent(r, now), [])
        }
        let e = Rig(); e.wire.emit(sampleTime: 0, cable: 1, 0xB0, 74, 100); e.ask(.show, [cc(0, 74, 20)]); e.play(to: 2); let from = e.host.out.count; e.looper.reset(wire: e.wire); XCTAssertEqual(sent(e, from), [[74, 100]], "a reset too")
        var standing: [[UInt8]] = []; e.wire.eachStanding { standing.append([$0, $1, $2, $3]) }; XCTAssertEqual(standing, [[1, 0xB0, 74, 100]])
    }

    // MARK: moving the loop while it plays

    func testAnotherLoopStartsAtTheSamePlaceAndEndsWhatRang() {
        let r = Rig()
        r.ask(.show, [on(0, 40), off(12, 40), on(5, 41), off(5.5, 41)]); r.play(to: 4.5)
        r.ask(.show, [on(5, 50), off(5.5, 50)], start: 16, span: 16); r.play(to: 6)
        XCTAssertEqual(struck(r, 50), [5]); XCTAssertEqual(struck(r, 41), []); XCTAssertEqual(r.host.out.filter { $0.b1 == 40 }.map { $0.on }, [true, false])
        XCTAssertEqual(r.looper.report().at, 16 + r.beat, accuracy: 0.03)
    }
    func testAPadInTheNewLoopSoundsAtOnce() {                                              // review 10: "and at the playhead after a switch"
        let r = Rig()
        r.ask(.show, [on(0, 40), off(1, 40)]); r.play(to: 4.5)
        r.ask(.show, [on(0, 50, for: 15), on(4, 51, for: 1), off(5, 51), off(15, 50)], start: 16, span: 16); r.play(to: 8)
        XCTAssertEqual(struck(r, 50).first ?? 0, 4.5013, accuracy: 0.02, "it has ten beats to run"); XCTAssertEqual(struck(r, 51), [], "half a beat of this one is left: not worth an attack off the beat")
        r.play(to: 34); XCTAssertEqual(struck(r, 50).dropFirst().map { $0 }, [16, 32]); r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
    }
    func testSlidingTheEdgesCarriesOnFromTheSamePlaceOnTheTape() {
        let r = Rig()
        let tape = (0..<64).flatMap { [on(Double($0), UInt8($0)), off(Double($0) + 0.5, UInt8($0))] }        // beat n of the tape plays key n
        func range(_ a: Double, _ n: Double) -> [Ev] { tape.filter { $0.beat >= a && $0.beat < a + n }.map { var e = $0; e.beat -= a; return e } }
        r.ask(.show, range(16, 16), start: 16, span: 16); r.play(to: 5.7)                 // tape beat 21.7
        r.ask(.slide, range(20, 16), start: 20, span: 16); r.play(to: 9.2)                // nudged a bar on
        r.ask(.slide, range(20, 32), start: 20, span: 32); r.play(to: 17.2)               // ×2
        r.ask(.slide, range(20, 16), start: 20, span: 16); r.play(to: 21.9)               // /2: tape beat 33.2 is still inside
        XCTAssertEqual(r.heardAt.map { Int($0.key) }, Array(16...35) + [20, 21], "one unbroken line of the tape, then the loop's new edge")
        XCTAssertEqual(r.heardAt.map { $0.beat.rounded() }, Array(0...21).map { Double($0) }, "and never off the beat")
    }
    func testSlidingLeavesARingingPadAloneAndEndsOneTheNewRangeDoesNotHave() {
        let r = Rig()
        r.ask(.show, [on(1, 40, for: 14), off(15, 40)]); r.play(to: 6)
        r.ask(.slide, [on(0, 40, for: 11), off(11, 40)], start: 4, span: 16); r.play(to: 10)
        XCTAssertEqual(struck(r, 40), [1], "still the one strike"); XCTAssertEqual(r.host.out.count, 1)
        r.ask(.slide, [], start: 12, span: 4); r.play(to: 11)                             // the place it was at is gone
        XCTAssertEqual(r.host.faults, [])
    }
    func testMoreOfTheSameLoopDisturbsNothing() {
        let r = Rig(); r.frames = 700
        r.ask(.show, [on(0, 40, for: 8), off(2, 40)], span: 16); r.play(to: 1)             // it was still sounding when this much was read
        r.ask(.fill, [on(0, 40, for: 8), off(8, 40), on(12, 41), off(13, 41)], span: 16); r.play(to: 15)
        XCTAssertEqual(struck(r, 40), [0]); XCTAssertEqual(struck(r, 41), [12]); XCTAssertEqual(r.host.out.filter { $0.b1 == 40 && !$0.on }.map { $0.sample }, [8 * 24_000])
    }
    func testMoreOfALoopThatHasNotBeenTakenYetKeepsTheRequest() {                          // review 8
        let a = Rig(); a.ask(.show, [on(0, 40), off(9, 40)]); a.play(to: 3)
        a.ask(.show, [on(4, 50), off(5, 50)], start: 16); a.ask(.fill, [on(4, 50), off(5, 50)], start: 16); a.play(to: 6)
        XCTAssertEqual(struck(a, 50), [4]); XCTAssertEqual(a.host.faults, [], "the old loop's note was ended")
        let b = Rig(); b.ask(.show, [on(0, 40), off(1, 40)]); b.play(to: 3); b.ask(.leave); b.ask(.fill, [], start: 0, span: 64); b.window()
        XCTAssertFalse(b.looper.report().looping, "back to live is not lost")
        let c = Rig(); c.ask(.show, [on(0, 40)]); c.ask(.slide, [on(0, 41), off(1, 41)], start: 4); c.window(); XCTAssertEqual(struck(c, 41), [0]); XCTAssertEqual(struck(c, 40), [])
        let d = Rig(); d.ask(.show, [on(0, 40)]); d.ask(.leave); d.window(); XCTAssertFalse(d.looper.report().looping); XCTAssertEqual(d.host.out, [], "closed before it started")
    }

    // MARK: the transport

    func testPlayFromTheTopStartsTheLoopFromItsTop() {                                     // review 1: this was silent for as many beats as the loop's anchor
        let r = Rig()
        r.ask(.show, [on(0, 40, for: 3), off(3, 40), on(6, 41), off(7, 41)]); r.play(to: 38.1)
        r.stop(); XCTAssertEqual(r.host.faults, [], "a stop ends what rings")
        r.heardAt = []; r.start(at: 0); r.play(to: 7)
        XCTAssertEqual(struck(r, 40), [0]); XCTAssertEqual(struck(r, 41), [6])
        r.stop(); r.heardAt = []; r.start(at: 32); r.play(to: 33); XCTAssertEqual(struck(r, 40), [32], "from any bar line")
        r.stop(); r.heardAt = []; r.start(at: 9); r.play(to: 15); XCTAssertEqual(struck(r, 41), [14], "from mid-bar: the loop's bars stay on the host's")
    }
    func testStopAndResumeInPlaceCarriesOn() {
        let r = Rig()
        r.ask(.show, [on(0, 40), off(1, 40), on(6, 41), off(7, 41)]); r.play(to: 5); r.stop(); r.window(); r.window()
        r.playing = true; r.run = .resumed; r.play(to: 17)
        XCTAssertEqual(struck(r, 41), [6]); XCTAssertEqual(struck(r, 40), [0, 16])
    }
    func testALoopPickedWhileStoppedStartsFromItsTop() {
        let r = Rig(); r.play(to: 5.3); r.stop()
        r.ask(.show, [on(0, 40), off(1, 40)], start: 8, span: 16); r.window(); XCTAssertTrue(r.looper.report().looping); XCTAssertEqual(r.host.out, [])
        r.start(at: 0); r.play(to: 1); XCTAssertEqual(struck(r, 40), [0])
        let s = Rig(); s.play(to: 5.3); s.stop()                                           // the app renders nothing while stopped: the request is taken in the very window PLAY starts
        s.ask(.show, [on(0, 40), off(1, 40)], start: 8, span: 16); s.start(at: 0); s.play(to: 1); XCTAssertEqual(struck(s, 40), [0])
    }
    func testAResizeWhileStoppedIsNotLost() {                                              // review 13
        let r = Rig(); r.beat = 100
        r.ask(.show, [], start: 16, span: 16); r.play(to: 102); r.stop()                   // (it came in 0 beats into its loop: the rig's run starts on a bar line)
        let at = r.looper.report().at
        r.ask(.slide, [], start: 0, span: 32); r.window(); XCTAssertEqual(r.looper.report().at, at, accuracy: 1e-6)
        r.ask(.fill, [], start: 0, span: 32); r.playing = true; r.run = .resumed; r.window(); XCTAssertEqual(r.looper.report().at, at, accuracy: 1e-6)
    }
    func testAHostCycleOfWholeBarsPlaysStraightThrough() {                                 // review 6
        let r = Rig()
        r.ask(.show, [on(0, 40), off(1, 40), on(14, 41, for: 4), off(18, 41), on(30, 42), off(31, 42)], span: 32)
        r.play(to: 16); r.beat = 0; r.run = .jumped; r.play(to: 16)                        // the host cycles bars 1–4 under an 8-bar loop
        XCTAssertEqual(struck(r, 41), [14]); XCTAssertEqual(struck(r, 42), [14], "loop beat 30 on the second time round"); XCTAssertEqual(r.host.out.filter { $0.b1 == 41 }.map { $0.on }, [true, false])
        r.beat = 0; r.run = .jumped; r.play(to: 1); XCTAssertEqual(struck(r, 40).count, 2, "and round again, once"); r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
    }
    func testAJumpOffTheGridEndsWhatRangAndStaysOnTheHostsBars() {
        let r = Rig()
        r.ask(.show, [on(0, 40, for: 3), off(3, 40), on(4, 41, for: 3), off(7, 41), on(8, 42, for: 3), off(11, 42), on(12, 43, for: 3), off(15, 43)]); r.play(to: 5)
        r.beat = 63.2; r.run = .jumped; r.play(to: 71.9)
        XCTAssertEqual(r.heardAt.map { ($0.beat * 100).rounded() / 100 }.filter { $0 > 6 }, [64, 68], "its downbeats are the host's")
        r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
    }
    func testAnEngineResetLetsGoAndGoesBackToLive() {                                      // review 9
        let r = Rig(); r.ask(.show, [on(0, 40), off(8, 40)]); r.play(to: 3)
        r.looper.reset(wire: r.wire); XCTAssertEqual(r.host.faults, []); XCTAssertFalse(r.looper.report().looping)
        r.live = [(4, 0x90, 70)]; r.play(to: 5); XCTAssertEqual(struck(r, 70), [4])
    }

    // MARK: everything at once

    /// A random walk through LOOP: requests of every kind, stops, jumps and cycles, over a random tape and a live engine that plays on.
    private func walk(_ seed: Int) -> Rig {
        var rng = SeededRNG(seed: UInt64(seed) &* 0x9E37_79B9_7F4A_7C15 | 1)
        let r = Rig(); r.frames = [64, 512, 1024, 4096].randomElement(using: &rng)!; r.bar = [4, 4, 3, 3.5].randomElement(using: &rng)!
        // a tape: well-formed notes on five cables
        var tape: [Ev] = []
        for cable in 0..<5 { for key in 0..<4 { var t = Double.random(in: 0...6, using: &rng); while t < 230 {
            let n = [0.1, 0.5, 2, 9, 20].randomElement(using: &rng)!; tape.append(on(t, UInt8(40 + key), for: n, cable: UInt8(cable))); tape.append(off(t + n, UInt8(40 + key), cable: UInt8(cable))); t += n + Double.random(in: 0...5, using: &rng)
        } } }
        func range(_ a: Double, _ n: Double) -> [Ev] { tape.filter { $0.beat >= a && $0.beat < a + n }.map { var e = $0; e.beat -= a; return e }.sorted { $0.beat != $1.beat ? $0.beat < $1.beat : $0.b0 < $1.b0 } }
        for i in 0..<40 { let t = Double(i) * 3.3, k = UInt8(80 + i % 5); r.live += [(t, 0x90, k), (t + [0.3, 3, 11].randomElement(using: &rng)!, 0x80, k)] }
        r.live.sort { $0.beat < $1.beat }
        r.ask(.show); r.window(); r.ask(.leave); r.window()                            // from here on the wire drops the ends of notes the host never heard start, so nothing at all may be out of place
        for _ in 0..<60 {
            let start = r.bar * Double(Int.random(in: 0...30, using: &rng)), span = r.bar * Double([1, 2, 3, 8, 16].randomElement(using: &rng)!)
            switch Int.random(in: 0..<12, using: &rng) {
            case 0...2: r.ask(.show, range(start, span), start: start, span: span)
            case 3...4: r.ask(.slide, range(start, span), start: start, span: span)
            case 5...6: r.ask(.leave)
            case 7: let was = r.beat; r.stop(); r.start(at: [0, was, 17.3].randomElement(using: &rng)!); if r.beat == was { r.run = .resumed }
            case 8: r.beat = r.bar * Double(Int.random(in: 0...9, using: &rng)); r.run = .jumped
            default: break
            }
            for _ in 0..<Int.random(in: 1...30, using: &rng) { r.window(jitter: Double.random(in: -1e-9...1e-9, using: &rng)) }
        }
        r.ask(.leave); r.window(); r.stop()
        return r
    }
    func testNoWalkThroughTheReelEverLeavesANoteDownOrStrikesOneTwice() {
        for seed in 0..<250 {
            let faults = walk(seed).host.faults
            XCTAssertEqual(faults, [], "seed \(seed)")
            if !faults.isEmpty { return }
        }
    }
    /// REEL PAGE §2.2, test 3: LOOP plays, message for message and sample for sample, what it played before FOLLOW was built. Pinned on 3755a3c7; one hash for every 50 walks.
    func testLoopPlaysWhatItPlayedBeforeFollow() {
        let now = (0..<5).map { g -> String in var h = StreamHash(); for seed in g * 50..<(g + 1) * 50 { for e in walk(seed).host.out { h.add(e.sample, e.cable, e.b0, e.b1, e.b2) } }; return h.text }
        XCTAssertEqual(now, ["8722 53c32d37e91fb988", "10998 42029390ca0981b", "9774 b3d943b5f1d197a5", "10818 cf3b67fa261c8b36", "8924 12525e92b0b1a4ee"])
    }
}

/// FNV-1a over a MIDI stream: when, where and what, in the order it was sent.
struct StreamHash {
    private var h: UInt64 = 0xcbf2_9ce4_8422_2325, n = 0
    mutating func add(_ sample: Int64, _ cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        for v in [UInt64(bitPattern: sample), UInt64(cable) << 24 | UInt64(b0) << 16 | UInt64(b1) << 8 | UInt64(b2)] { h = (h ^ v) &* 0x100_0000_01b3 }
        n += 1
    }
    mutating func add(_ d: Data) { for b in d { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }; n += 1 }
    var text: String { "\(n) " + String(h, radix: 16) }
}

/// A small repeatable generator (SplitMix64), so a failing seed can be run again.
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 { state &+= 0x9E37_79B9_7F4A_7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
}
