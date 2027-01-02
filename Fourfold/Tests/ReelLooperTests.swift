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
        let host = Host(), looper: ReelLooper
        init(markEvery: Int = 4096) { looper = ReelLooper(markEvery: markEvery) }
        lazy var wire = ReelWire(host)
        var beat = 0.0, sample: Int64 = 0, frames = 512, bps = 120.0 / 60.0 / 48_000.0, playing = true, bar = 4.0
        var run = TapeRecorder.RunStart.started, free = false            // `free`: the live engine runs on its own clock while the host is stopped
        var live: [(beat: Double, b0: UInt8, key: UInt8)] = []           // what the live engine plays
        private var liveDown = Set<UInt8>()
        var heardAt: [(beat: Double, key: UInt8)] = []                   // note-ons at the host, on its beat clock
        var after: () -> Void = {}                                       // the main thread, between two windows
        func window(jitter: Double = 0) {
            let beats = Double(frames) * bps, b = beat + jitter
            let w = ReelLooper.Window(playing: playing, beat: b, beats: beats, barBeats: bar, sample: sample, frames: Int64(frames), beatsPerSample: bps, run: run, running: playing || free)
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
            after()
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
    /// §4.10. What a start, a move and a change of window look back over is the marks' stretch and list. It must come to what looking at every event from the top did: the same moves, one player that marks every few events and one that never
    /// does, and every message the same.
    func testTheMarksComeToWhatEveryEventBeforeItDoes() {
        for seed in 0..<120 {
            var rng = SeededRNG(seed: UInt64(seed + 1) &* 0xA3EC_647A_7C2B_91D7); let every = [1, 2, 3, 7, 16, 50].randomElement(using: &rng)!
            let a = Rig(markEvery: every), b = Rig(markEvery: .max); let frames = [64, 512, 1024, 4096].randomElement(using: &rng)!; for r in [a, b] { r.frames = frames }
            func content(_ span: Double) -> [Ev] {
                var ev: [Ev] = []
                for _ in 0..<Int.random(in: 0...120, using: &rng) {
                    let at = Double(Int.random(in: 0..<Int(span * 8), using: &rng)) / 8, cable = UInt8.random(in: 0...4, using: &rng), key = UInt8.random(in: 50...60, using: &rng)
                    if Int.random(in: 0..<3, using: &rng) == 0 { ev.append(Ev(beat: at, cable: cable, b0: 0xB0 | UInt8.random(in: 0...1, using: &rng), b1: [1, 7, 10, 74, 120, 123].randomElement(using: &rng)!, b2: UInt8.random(in: 0...127, using: &rng))) }
                    else { let n = min(span - at, [0.1, 0.5, 2, 6, 20, 200].randomElement(using: &rng)!); var e = on(at, key, for: n, cable: cable); e.outputs = UInt8.random(in: 0...15, using: &rng); ev += [e, off(at + n, key, cable: cable)] }
                }
                return ev.sorted { ($0.beat, $0.b0 & 0xF0 == 0x80 ? 0 : 1) < ($1.beat, $1.b0 & 0xF0 == 0x80 ? 0 : 1) }
            }
            for _ in 0..<25 {
                let span = Double([4, 16, 64, 128].randomElement(using: &rng)!), ev = content(span), start = Double(4 * Int.random(in: 0...10, using: &rng)), c: ReelCommand = [.show, .slide, .carry, .fill, .leave].randomElement(using: &rng)!
                let follow = Bool.random(using: &rng), top = follow ? Double(4 * Int.random(in: 0..<Int(span / 4), using: &rng)) : 0, entry = follow ? [on(top, 61, for: 9), Ev(beat: top, cable: 1, b0: 0xB0, b1: 74, b2: 5)] : []
                let heard = UInt8.random(in: 0...15, using: &rng), to = a.beat + Double.random(in: 0.1...30, using: &rng), stops = Int.random(in: 0..<6, using: &rng) == 0
                for r in [a, b] { _ = r.looper.ask(c, ev, entry: entry, start: start, span: span, top: top, page: follow ? 4 : 0); r.looper.setHeard(heard); r.play(to: to); if stops { r.stop(); r.start(at: to) } }
            }
            XCTAssertEqual(a.host.out, b.host.out, "seed \(seed), a mark every \(every)"); XCTAssertEqual(a.looper.report(), b.looper.report())
        }
    }
    /// …and for 1024 bars it costs about what it does for 64, wherever in the loop it is. Timed against each other, so a busy Mac slows both.
    func testAMoveInAVeryLongLoopCostsTheAudioThreadNoMore() {
        func cost(_ bars: Int, every: Int = 4096) -> Double {                                 // four bars far into the tape, then the whole of it from bar 1, slid under what is playing
            let n = bars * 4 * 64, ev = (0..<n).flatMap { i -> [Ev] in let b = Double(i) / 64; return [on(b, UInt8(i % 100), for: 0.01), off(b + 0.01, UInt8(i % 100))] }, r = Rig(markEvery: every), span = Double(bars * 4)
            r.ask(.show, [on(0, 120, for: 16), off(16, 120)], start: span - 16); r.play(to: 6); var best = Double.infinity
            for _ in 0..<12 {
                r.ask(.slide, ev, span: span); let t = DispatchTime.now().uptimeNanoseconds; r.window(); best = min(best, Double(DispatchTime.now().uptimeNanoseconds - t))
                XCTAssertGreaterThan(r.looper.report().at, span - 16, "it is near the end of it"); r.ask(.slide, [on(0, 120, for: 16), off(16, 120)], start: span - 16); r.window()
            }
            return best / 1000
        }
        let short = cost(64), long = cost(1024), every = cost(1024, every: .max); print("REEL MARKS µs, 64 bars", short, "1024 bars", long, "1024 with no marks", every)
        XCTAssertLessThan(long, 3 * short + 30); XCTAssertLessThan(long, every / 2, "what it is there for")
    }
    func testALongLoopsBuffersAreNotKept() {
        let r = Rig(), ev = (0..<100_000).flatMap { [on(Double($0) / 32, 60, for: 0.01), off(Double($0) / 32 + 0.01)] }
        r.ask(.show, ev, span: 3200); r.window(); r.ask(.leave); r.window(); r.looper.tidy(); r.ask(.show, [on(0), off(0.5)], span: 4); r.play(to: 30); XCTAssertEqual(r.host.faults, []); XCTAssertGreaterThan(struck(r, 60).count, 3)
    }
    func testAVeryDenseLongLoopIsNotCut() {                                                // review 4
        let r = Rig(); r.frames = 4096
        let n = 256 * 256                                                                  // 64 bars, 256 messages a beat
        r.ask(.show, (0..<n / 2).flatMap { i -> [Ev] in let b = Double(i) / 128; return [on(b, UInt8(i % 100), for: 0.005), off(b + 0.005, UInt8(i % 100))] }, span: 256)
        r.play(to: 256.5)
        XCTAssertEqual(r.heardAt.filter { $0.beat < 255.999 }.count, n / 2, "every note of all 64 bars")
        XCTAssertGreaterThan(r.heardAt.count, n / 2, "…then the start of the next turn")
    }

    // MARK: outputs switched off in the reel (Paul 2027-01-02)

    /// A note on output `o` and on ALL, tagged as the tape's reader tags it.
    private func both(_ beat: Double, _ key: UInt8, for length: Double = 0.5, o: Int = 0, channel: UInt8? = nil) -> [Ev] {
        let ch = channel ?? UInt8(o)
        return [Ev(beat: beat, cable: UInt8(o + 1), b0: 0x90 | ch, b1: key, b2: 100, length: Float(length)), Ev(beat: beat, cable: 0, b0: 0x90 | ch, b1: key, b2: 100, length: Float(length), outputs: 1 << UInt8(o)),
                Ev(beat: beat + length, cable: UInt8(o + 1), b0: 0x80 | ch, b1: key), Ev(beat: beat + length, cable: 0, b0: 0x80 | ch, b1: key)]
    }
    private func ordered(_ e: [Ev]) -> [Ev] { e.enumerated().sorted { ($0.element.beat, $0.element.b0 & 0xF0, $0.offset) < ($1.element.beat, $1.element.b0 & 0xF0, $1.offset) }.map { $0.element } }
    func testAnOutputSwitchedOffIsSilentOnItsOwnCableAndOnAllAndTheRestPlaysOn() {
        let r = Rig(), ev = ordered((0..<16).flatMap { both(Double($0), 40, o: 0) + both(Double($0), 50, o: 1) } + [Ev(beat: 2, cable: 1, b0: 0xB0, b1: 74, b2: 9)])
        r.ask(.show, ev); r.looper.setHeard(0b1110); r.play(to: 3.9); XCTAssertEqual(Set(r.host.out.filter { $0.on }.map { $0.b1 }), [50]); XCTAssertEqual(r.host.out.filter { $0.on && $0.cable == 0 }.count, 4)
        XCTAssertTrue(r.host.out.contains { $0.b0 == 0xB0 && $0.b2 == 9 }, "its controllers go on, so they stand right when it comes back")
        r.looper.setHeard(0x0F); r.play(to: 5.9); XCTAssertEqual(struck(r, 40), [4, 4, 5, 5], "back with its next strike"); XCTAssertEqual(struck(r, 50).count, 12)
        r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
    }
    func testSwitchingAnOutputOffEndsWhatItHoldsAtOnceAndNothingElse() {
        let r = Rig(); r.ask(.show, ordered(both(0, 40, for: 12, o: 0) + both(0, 41, for: 12, o: 1) + both(0, 60, for: 12, o: 2, channel: 5) + both(1, 60, for: 11, o: 3, channel: 5).filter { $0.cable != 0 }))
        r.play(to: 4); r.host.out = []; r.looper.setHeard(0b1010); r.window()
        XCTAssertEqual(Set(r.host.out.map { [Int($0.cable), Int($0.b0), Int($0.b1)] }), [[1, 0x80, 40], [3, 0x85, 60], [0, 0x80, 40]], "A and C let go; the key D holds too stays down on ALL")
        r.host.out = []; r.play(to: 11); XCTAssertEqual(r.host.out, [], "and nothing is struck, or let go again"); r.looper.setHeard(0x0F); r.play(to: 11.9); XCTAssertEqual(r.host.out, []); r.play(to: 16.5); XCTAssertEqual(r.heardAt.filter { $0.beat > 15 }.map { $0.key }.sorted(), [40, 40, 41, 41, 60, 60])
    }
    func testNothingIsStruckForAnOutputThatIsOffHoweverTheLoopIsEnteredAndLiveIsNotTouched() {
        let r = Rig(); r.live = [(0.5, 0x90, 70), (40, 0x80, 70), (9, 0x90, 71), (9.5, 0x80, 71)]; r.looper.setHeard(0b1110); r.play(to: 1); XCTAssertEqual(struck(r, 70), [0.5], "live is heard whatever is switched off in the reel")
        r.ask(.show, ordered(both(0, 40, for: 15, o: 0) + both(0, 41, for: 15, o: 1))); r.play(to: 10); r.stop(); r.start(at: 3); r.play(to: 6); r.ask(.show, ordered(both(0, 44, for: 15, o: 0) + both(0, 45, for: 15, o: 1)), start: 16); r.play(to: 7)
        XCTAssertEqual(struck(r, 40), []); XCTAssertEqual(struck(r, 44), []); XCTAssertFalse(struck(r, 41).isEmpty); XCTAssertFalse(struck(r, 45).isEmpty); r.ask(.leave); r.play(to: 9.4); XCTAssertEqual(struck(r, 71), [9], "and is heard again once the page closes")
    }
    func testNoWalkThroughTheSwitchesLeavesANoteDownOrSoundsAnOutputThatIsOff() {
        var g = SeededRNG(seed: 0x0FF); let notes = ordered((0..<64).flatMap { i in (0..<4).flatMap { o in both(Double(i) / 4, UInt8(40 + o), for: i % 5 == 0 ? 0.25 : 0.2, o: o, channel: UInt8(o / 2)) } })
        for _ in 0..<40 {
            let r = Rig(); var on: UInt8 = 0x0F; r.ask(.show, notes); r.play(to: 1)
            for _ in 0..<60 {
                switch Int.random(in: 0..<8, using: &g) { case 0...4: on = UInt8.random(in: 0...15, using: &g); r.looper.setHeard(on); case 5: r.ask(.show, notes, start: 16 * Double(Int.random(in: 0..<4, using: &g))); case 6: r.stop(); r.start(at: r.beat); default: break }
                let first = r.host.out.count; for _ in 0..<Int.random(in: 1...20, using: &g) { r.window() }
                for e in r.host.out[first...] where e.on { XCTAssertNotEqual(on & 1 << (e.b1 - 40), 0, "output \(e.b1 - 40) on cable \(e.cable) with \(on)") }
            }
            r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        }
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
        let e = Rig(); e.wire.emit(sampleTime: 0, cable: 1, 0xB0, 74, 100); e.ask(.show, [cc(0, 74, 20)]); e.play(to: 2); let from = e.host.out.count; e.looper.reset(wire: e.wire); e.play(to: 3); XCTAssertEqual(sent(e, from), [], "a reset does not end the loop"); e.ask(.leave); e.window(); XCTAssertEqual(sent(e, from), [[74, 100]])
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
    func testAnotherLoopPickedWhileStoppedStartsFromItsTopToo() {                          // as the page shows it, and as FOLLOW does. Picked while a loop had the output it went on from where in its length that one was, if PLAY resumed in place
        for renders in [true, false] {                                                     // (AUM renders on while it is stopped; the app does not, and takes the request in the very window PLAY starts)
            let r = Rig(); r.ask(.show, [on(0, 40), off(1, 40)]); r.play(to: 9.3); r.stop(); r.heardAt = []
            r.ask(.show, [on(0, 50, for: 7), on(2, 52), off(2.5, 52), off(7, 50), on(10, 60), off(10.5, 60)], start: 16); if renders { r.window() }
            r.playing = true; r.run = .resumed; r.play(to: 12); XCTAssertEqual(struck(r, 52), [10], "on the host's bars: beat 2 of it on beat 2 of the bar"); XCTAssertEqual(struck(r, 60), []); XCTAssertEqual(struck(r, 50).first ?? 0, 9.3, accuracy: 0.05, "and what rings there"); r.ask(.leave); r.window(); r.stop(); XCTAssertEqual(r.host.faults, [])
        }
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
    func testAnEngineResetLetsGoAndPlaysOn() {                                             // review 9; and that of 2026-12-24: it went back to live, for the page to ask again
        let r = Rig(); r.ask(.show, [on(0, 40, for: 14), on(5, 41), off(5.5, 41), off(14, 40), on(14.5, 42, for: 0.25), off(14.75, 42)]); r.live = (0..<40).flatMap { [(Double($0) + 0.25, 0x90, 70), (Double($0) + 0.5, 0x80, 70)] }; r.play(to: 3)
        r.looper.reset(wire: r.wire); XCTAssertEqual(r.host.faults, [], "it has let go of everything"); XCTAssertTrue(r.looper.report().looping)
        r.play(to: 18); XCTAssertEqual(struck(r, 41), [5]); XCTAssertEqual(struck(r, 42), [14.5]); let pad = struck(r, 40); XCTAssertEqual(pad.count, 3); XCTAssertEqual(pad[1], 3, accuracy: 0.03, "a pad sounds again at once"); XCTAssertEqual(pad[2], 16); XCTAssertEqual(struck(r, 70), [], "and live is not heard")
        r.stop(); r.looper.reset(wire: r.wire); r.window(); r.start(at: 40); r.play(to: 41); XCTAssertEqual(struck(r, 40).last, 40, "reset while it was stopped: PLAY starts the loop"); XCTAssertTrue(r.looper.report().looping); r.ask(.leave); r.window(); r.stop(); XCTAssertEqual(r.host.faults, [])
    }

    // MARK: the review of 2026-12-24

    /// What the Router sends when two lanes strike one key within a buffer and the later strike goes out first: the earlier one and its end come after it, stamped before it. The host goes by the stamps.
    private let outOfOrder: [(Int64, UInt8)] = [(10_000, 0x90), (9_900, 0x80), (9_900, 0x90), (9_999, 0x80)]
    func testTheEndOfANoteIsNotSwallowedForOneThatWasStampedBeforeIt() {                    // audio 1, the worst of them: after one visit to the reel the key stayed down for good, at the host alone
        for visited in [false, true] {
            let r = Rig(); if visited { r.ask(.show); r.window(); r.ask(.leave); r.window() }; let n = r.host.out.count
            func send(_ m: [(Int64, UInt8)]) { for (t, s) in m { r.wire.emit(sampleTime: t, cable: 1, s, 60, s == 0x90 ? 90 : 0) } }
            send(outOfOrder); XCTAssertEqual(r.host.out.count, n + 4, "sent on as it came"); send([(20_000, 0x80)]); XCTAssertEqual(r.host.out.last, Host.E(sample: 20_000, cable: 1, b0: 0x80, b1: 60, b2: 0), "visited \(visited)")
            send([(20_500, 0x80)]); XCTAssertEqual(r.host.out.last?.sample, visited ? 20_000 : 20_500, "nor is anything else let through that was not: once the wire has kept something back, an end with no beginning goes nowhere")
        }
        // down as the loop takes over: let go of; down when it hands back, struck a bar or more ago: struck again
        let r = Rig(); r.frames = 24_000; r.ask(.show); r.window(); r.ask(.leave); r.window(); func send(_ m: [(Int64, UInt8)], from: Int64) { for (t, s) in m { r.wire.emit(sampleTime: from + t, cable: 1, s, 60, s == 0x90 ? 90 : 0) } }
        send(outOfOrder, from: r.sample); r.ask(.show); r.play(to: 8.5); XCTAssertEqual(r.host.out.last.map { [$0.b0, $0.b1] }, [0x80, 60], "the loop has the output"); let kept = r.host.out.count
        send(outOfOrder, from: r.sample); r.play(to: 16); XCTAssertEqual(r.host.out.count, kept, "unheard"); r.ask(.leave); r.window(); XCTAssertEqual(r.host.out.last.map { [$0.b0, $0.b1] }, [0x90, 60], "it has rung since"); send([(0, 0x80)], from: r.sample); XCTAssertEqual(r.host.out.last?.b0, 0x80)
    }
    func testTheWireGoesOnWhenTheHostsSampleClockStartsOver() {                            // (stamps are compared: a clock that goes back must not make every later message an old one)
        let r = Rig(); r.ask(.show); r.window(); r.ask(.leave); r.window()
        r.wire.emit(sampleTime: 9_000_000, cable: 1, 0x90, 60, 90); r.wire.emit(sampleTime: 9_000_100, cable: 1, 0x80, 60, 0); r.wire.emit(sampleTime: 500, cable: 1, 0x90, 60, 90); let n = r.host.out.count
        r.wire.emit(sampleTime: 900, cable: 1, 0x80, 60, 0); XCTAssertEqual(r.host.out.count, n + 1); r.wire.emit(sampleTime: 950, cable: 1, 0x80, 60, 0); XCTAssertEqual(r.host.out.count, n + 1)
        // by less than a buffer can be out of order: the engine is reset with it (new headphones a moment after PLAY)
        let s = Rig(); s.ask(.show); s.window(); s.ask(.leave); s.window(); s.wire.emit(sampleTime: 5000, cable: 1, 0x90, 60, 90); s.wire.emit(sampleTime: 5400, cable: 1, 0x80, 60, 0)
        s.looper.reset(wire: s.wire); s.wire.emit(sampleTime: 100, cable: 1, 0x90, 60, 90); let m = s.host.out.count; s.wire.emit(sampleTime: 6000, cable: 1, 0x80, 60, 0); XCTAssertEqual(s.host.out.count, m + 1, "its end is not kept from the host")
    }
    private func set(_ beat: Double, _ value: UInt8, _ number: UInt8 = 74) -> Ev { Ev(beat: beat, cable: 1, b0: 0xB0, b1: number, b2: value) }
    private func stands(_ r: Rig, _ number: UInt8 = 74) -> UInt8? { r.host.out.last { $0.b0 == 0xB0 && $0.b1 == number }?.b2 }
    func testAControllerIsWhereTheLoopHasItHoweverTheLoopIsEntered() {                     // audio 3: a step to another loop kept the old one's filter until the new one came round
        let one = [set(0, 20)], two = [set(0, 100), set(0, 7, 71), set(3, 101), set(9, 102)]
        let r = Rig(); r.ask(.show, one); r.play(to: 5); r.ask(.show, two, start: 16); r.window(); XCTAssertEqual(stands(r), 101, "as it stands five beats in"); XCTAssertEqual(stands(r, 71), 7); XCTAssertEqual(r.host.out.filter { $0.b0 == 0xB0 }.count, 3, "each once, where it was put last")
        r.play(to: 8.5); let n = r.host.out.count; r.ask(.show, two, start: 16); r.window(); XCTAssertEqual(r.host.out.count, n, "what the host has already is not sent again")
        let s = Rig(); s.ask(.show, one); s.play(to: 2); s.stop(); s.ask(.show, two, start: 16); s.window(); s.start(at: 6); s.play(to: 6.1); XCTAssertEqual(stands(s), 100, "PLAY from mid-bar: two beats in")
        let m = Rig(); m.ask(.show, two); m.play(to: 12); XCTAssertEqual(stands(m), 102); m.beat = 21.5; m.run = .jumped; m.window(); XCTAssertEqual(stands(m), 102, "the nearest place: beat 13"); m.beat = 1; m.run = .jumped; m.window(); XCTAssertEqual(stands(m), 102)
        let j = Rig(); j.ask(.show, two); j.play(to: 9.5); j.beat = 39.9; j.run = .jumped; j.window(); XCTAssertEqual(stands(j), 101, "moved back to beat 7.9")
    }
    func testFollowHasItsControllersWhereTheSessionDoesWhereverItIsEntered() {
        let tape = session(bars: 22, [cc(1, 33), cc(18, 44), cc(26, 55)])
        for (at, want) in [(5.5, 33), (8.0, 33), (6.5, 44), (11.7, 44)] as [(Double, UInt8)] {
            let s = Rig(), g = Follower(s, tape, bars: 22, top: 4, window: 8); s.play(to: at); s.stop(); g.ask(.show); s.window(); s.playing = true; s.run = .resumed; s.window(); XCTAssertEqual(stands(s), want, "\(at): the window's first bar, \(at.truncatingRemainder(dividingBy: 4)) beats in")
        }
        let r = Rig(), f = Follower(r, tape, bars: 22, top: 4, window: 8); f.ask(.show); r.play(to: 11); XCTAssertEqual(stands(r), 55); r.beat = 61.9; r.run = .jumped; r.window(); XCTAssertEqual(stands(r), 44, "moved back over the change at beat 26, to 25.9"); r.play(to: 62.5); XCTAssertEqual(stands(r), 55)
    }
    func testAfterANewTimeSignatureTheLoopIsOnTheHostsBars() {                             // audio 4: it went on one or two beats off them, until a stop
        for (bar, span) in [(3.0, 12.0), (5, 10), (3.5, 14)] { for ask in [ReelCommand.show, .slide] {
            let r = Rig(); r.beat = 16; r.ask(.show, [on(0, 50), off(1, 50)]); r.play(to: 29.5); r.bar = bar; r.ask(ask, [on(0, 51), off(1, 51)], span: span); r.play(to: 80)
            XCTAssertGreaterThan(struck(r, 51).count, 2); for b in struck(r, 51) { XCTAssertEqual(b.truncatingRemainder(dividingBy: bar), 0, accuracy: 1e-3, "\(ask) in bars of \(bar): its downbeat at \(b)") }; r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        } }
        let r = Rig(); r.ask(.show, [on(0, 50, for: 9), off(9, 50), on(12, 51), off(13, 51)]); r.play(to: 6); r.bar = 2; r.ask(.slide, [on(0, 50, for: 9), off(9, 50), on(12, 51), off(13, 51)]); r.play(to: 20)
        XCTAssertEqual(r.host.out.filter { $0.b1 == 50 }.map { [$0.sample / 24_000, $0.on ? 1 : 0] }, [[0, 1], [9, 0], [16, 1]], "the same beats, in time already: nothing of it is heard")
        let t = Rig(); t.bar = 2; t.ask(.show, [on(0, 51), off(1, 51)], span: 8); t.play(to: 1); t.stop(); t.start(at: 6); t.play(to: 9); t.bar = 4; t.heardAt = []; t.ask(.slide, [on(0, 51), off(1, 51)], span: 8); t.play(to: 33); XCTAssertEqual(struck(t, 51), [12, 20, 28], "2/4 to 4/4: the same beats, and half a bar out until they are laid on the new bars")
        let k = Rig(), q = Follower(k, session(bars: 24), bars: 24, top: 3, window: 2); q.ask(.show); k.play(to: 8.3); k.after = {}; k.bar = 5; k.heardAt = []        // FOLLOW to LOOP in the same breath, at beat 20.3 of the tape: the nearest place on the new bars lies before the loop's top
        XCTAssertTrue(k.looper.ask(.carry, q.tape.loopContent(from: 20 * 960, to: 30 * 960).events, start: 20, span: 10)); k.play(to: 10.9); XCTAssertEqual(k.heardAt.map { [Int($0.beat.rounded()), Int($0.key)] }, [[9, 29], [10, 20]], "the end of it, not silence")
        let g = Rig(), f = Follower(g, session(bars: 24), bars: 24, top: 0, window: 4); f.ask(.show); g.play(to: 29.5); g.bar = 3; g.after = {}
        XCTAssertTrue(g.looper.ask(.carry, f.tape.followContent(first: 0, last: 24 * 3840, page: 27 * 960, reach: 12 * 960 + ReelLoopRules.followTicks).stream, start: 0, span: 96, top: 27, page: 12)); g.play(to: 60); let l = line(g, 32, 60); XCTAssertEqual(l.map { ($0[1] - $0[0] % 3 + 3) % 3 }, l.map { _ in 0 }, "FOLLOW")
    }
    func testWhatRingsThereIsStruckWhenPlayResumesALoopPickedWhileStopped() {              // audio 5: FOLLOW owed it, LOOP did not
        for counting in [false, true] {
            let r = Rig(); r.play(to: counting ? 9 : 10.5); let pad = [on(0, 40, for: 31), off(31, 40)]; if counting { r.ask(.show, pad, span: 32); r.play(to: 10.5) }; let at = r.beat; r.stop(); if !counting { r.ask(.show, pad, span: 32) }; r.window(); XCTAssertEqual(r.heardAt.count, 0)
            r.playing = true; r.run = .resumed; r.play(to: 30); XCTAssertEqual(struck(r, 40).count, 1); XCTAssertEqual(struck(r, 40).first ?? 0, at, accuracy: 0.03, counting ? "stopped during the count" : "picked while stopped")
            r.stop(); r.playing = true; r.run = .resumed; let n = r.heardAt.count; r.window(); XCTAssertEqual(r.heardAt.count, n, "a stop and a resume in place carry on, as they always have"); r.ask(.leave); r.window(); r.stop(); XCTAssertEqual(r.host.faults, [])
        }
    }
    func testMovedByPartOfABarItPlaysTheEndOfTheLoopAndNotSilence() {                      // audio 6: near its first beat the nearest place is before it
        let ev = [on(0, 40), off(1, 40), on(15, 41), off(15.5, 41)]
        let r = Rig(); r.ask(.show, ev); r.play(to: 16.5); r.beat = 27; r.run = .jumped; r.heardAt = []; r.play(to: 29); XCTAssertEqual(struck(r, 41), [27]); XCTAssertEqual(struck(r, 40), [28])
        for end in [21.0, 20.5] { let c = Rig(); c.frames = 500; var four: [Ev] = []; for b in 0..<4 { four.append(on(Double(b), UInt8(40 + b))); four.append(off(Double(b) + 0.5, UInt8(40 + b))) }; c.ask(.show, four, span: 4); c.play(to: end); c.heardAt = []
        for _ in 0..<6 { c.beat = 19; c.run = .jumped; c.play(to: end) }; let want = [Int](repeating: 43, count: 12).enumerated().map { $0.offset % 2 == 0 ? $0.element : 40 }; XCTAssertEqual(c.heardAt.map { Int($0.key) }, want, "a host that cycles beats 19 to \(end) of a one-bar loop"); c.ask(.leave); c.window(); XCTAssertEqual(c.host.faults, []) }
    }
    func testANoteOnTheLineAHostCyclesOnIsStruckOnce() {                                    // found by the walk below: hosts end a buffer on their cycle's end, and its beat, summed up, can be a hair past it. The note there was struck in that buffer and again in the next
        var loop: [Ev] = []; for b in 0..<8 { loop.append(on(Double(b) * 2, UInt8(40 + b))); loop.append(off(Double(b) * 2 + 1, UInt8(40 + b))) }
        let cycles: [(Double, Double)] = [(4, 36), (8, 0), (12, 4), (40, 8), (84, 36), (132, 100)], hairs: [Double] = [-4e-15, 0, 4e-15, 3e-14, -3e-14, 1e-10, -1e-10]
        for frames in [480, 500, 512, 1000] { for (end, start) in cycles { for hair in hairs {
            let r = Rig(); r.frames = frames; let beats = Double(frames) * r.bps; r.ask(.show, loop); r.beat = end - 4 * beats + hair
            r.window(); r.window(); r.window(); r.heardAt = []; r.window(); let before = r.heardAt.count, line = r.beat
            r.beat = start; r.run = .jumped; r.window(); r.window(); r.window()
            XCTAssertEqual(r.heardAt.count, 1, "\(frames) frames, beat \(end) to \(start), the buffer ending \(line - end) past it: \(before) before, \(r.heardAt.count - before) after")
            r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, []); if testRun?.failureCount ?? 0 > 0 { return }
        } } }
    }
    func testAHostThatCyclesLessThanABarDoesNotHoldTheCountUpForEver() {                   // audio 7
        for (a, b, bar) in [(16.0, 18.0, 4.0), (17, 19, 4), (16, 16.5, 4), (30, 31, 3)] {
            let r = Rig(); r.frames = 500; r.bar = bar; r.play(to: a + 0.5); r.ask(.show, [on(0, 40), off(0.2, 40), on(2, 42), off(2.2, 42)], span: bar); var beats = 0.0
            while !r.looper.report().looping, beats < 100 { r.play(to: b); beats += b - a; r.beat = a; r.run = .jumped }
            XCTAssertLessThan(beats, 3 * bar + 2, "beats \(a) to \(b), in bars of \(bar)"); r.heardAt = []; for _ in 0..<4 { r.play(to: b); r.beat = a; r.run = .jumped }
            for h in r.heardAt { XCTAssertEqual(h.beat.truncatingRemainder(dividingBy: bar), h.key == 40 ? 0 : 2, accuracy: 0.02, "on the host's bars") }; r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        }
    }
    func testWhatFollowOwedIsForgottenWhenThePageCloses() {                                // audio 8: put somewhere while stopped, closed, and a LOOP opened later was begun over in its second buffer, its first notes cut off
        let r = Rig(), f = Follower(r, session(bars: 8), bars: 8, top: 0, window: 2); r.after = {}; r.play(to: 1); r.stop(); f.ask(.show); r.window(); r.ask(.leave); r.window(); r.playing = true; r.run = .resumed; r.play(to: 5)
        r.ask(.show, [on(0, 40, for: 2), off(2, 40)]); r.play(to: 15); XCTAssertEqual(r.host.out.filter { $0.b1 == 40 }.map { [$0.sample / 24_000, $0.on ? 1 : 0] }, [[12, 1], [14, 0]], "\(r.host.out.filter { $0.b1 == 40 })")
    }
    func testASlideLetsGoOfANoteTheNewRangeHasEnded() {                                    // audio 9: the loop's own downbeat, sent early, is moved onto its bar line; in a longer range it is where it was, and over a moment sooner. No end came for it
        let r = Rig(); r.ask(.show, [on(0, 36, for: 0.6), off(0.6, 36), on(1, 40, for: 9), off(10, 40)]); r.play(to: 0.57); r.ask(.slide, [on(3.96, 36, for: 0.6), off(4.56, 36), on(5, 40, for: 9), off(14, 40)], start: -4, span: 32); r.play(to: 0.7)
        XCTAssertEqual(r.host.out.filter { $0.b1 == 36 }.map { $0.on }, [true, false]); r.play(to: 3); r.ask(.slide, [on(1, 40, for: 9), off(10, 40)]); r.play(to: 12); XCTAssertEqual(r.host.out.filter { $0.b1 == 40 }.map { [$0.sample / 24_000, $0.on ? 1 : 0] }, [[1, 1], [10, 0]], "what is in both rings on, struck once")
    }
    func testClosedWhileTheEngineRunsOnItsOwnClockItsPadsComeBack() {                      // audio 11: KEEP PLAYING, the host stopped
        for free in [false, true] {
            let r = Rig(); r.play(to: 1); r.stop(); r.free = free; r.ask(.show); r.window(); r.wire.emit(sampleTime: r.sample, cable: 1, 0x90, 70, 90); for _ in 0..<400 { r.window() }
            let n = r.host.out.count; r.ask(.leave); r.window(); XCTAssertEqual(r.host.out[n...].map { [$0.b0, $0.b1] }, free ? [[0x90, 70]] : [])
        }
    }

    // MARK: FOLLOW (REEL PAGE §2)

    /// A session of whole 4/4 bars on which beat n plays key n on output A, half a beat long, so what is heard says where on the tape it comes from. (On A alone: these tests look at one output.)
    private func session(bars: Int, _ extra: [TapeEvent] = []) -> SessionTape {
        let t = SessionTape(chunkEvents: 1024, poolSize: 64)
        var all: [TapeEvent] = [.segment(tick: 0, starting: true)]
        for b in 0..<bars * 4 { let key = UInt8(b % 100), at = Double(b); all.append(note(at, key, on: true)); all.append(note(at + 0.5, key, on: false)) }
        all += extra
        let inOrder = all.enumerated().sorted { $0.element.tick != $1.element.tick ? $0.element.tick < $1.element.tick : $0.offset < $1.offset }
        for e in inOrder { t.writer.append(e.element) }
        return t
    }
    private func note(_ beat: Double, _ key: UInt8, on: Bool, early: Bool = false) -> TapeEvent { TapeEvent.message(tick: UInt32((beat * 960).rounded()), status: on ? 0x90 : 0x80, d1: key, d2: on ? 90 : 0, cable: 1, lane: 0, early: early)! }
    private func cc(_ beat: Double, _ value: UInt8) -> TapeEvent { TapeEvent.message(tick: UInt32((beat * 960).rounded()), status: 0xB0, d1: 74, d2: value, cable: 1, lane: nil)! }

    /// The page's part in FOLLOW: hands over the stretch from its window on, and again whenever the player has turned the page. In bars of 4.
    private final class Follower {
        let r: Rig, tape: SessionTape, bars: Int
        var top: Int, window: Int, late = 0                              // `late`: how many windows it takes to notice
        var turns: [[Int]] = []                                          // [host beat, bar] at each turn, as the player reports it
        private var wait = 0
        init(_ r: Rig, _ tape: SessionTape, bars: Int, top: Int, window: Int) {
            self.r = r; self.tape = tape; self.bars = bars; self.top = top; self.window = window
            r.after = { [weak self] in self?.look() }
        }
        func ask(_ c: ReelCommand) {
            let f = tape.followContent(first: 0, last: bars * 3840, page: top * 3840, reach: window * 3840 + ReelLoopRules.followTicks)
            XCTAssertTrue(r.looper.ask(c, f.stream, entry: f.entry, start: 0, span: Double(bars * 4), top: Double(top * 4), page: Double(window * 4)))
        }
        func loop(_ c: ReelCommand = .carry) { XCTAssertTrue(r.looper.ask(c, tape.loopContent(from: top * 3840, to: (top + window) * 3840).events, start: Double(top * 4), span: Double(window * 4))) }
        private func look() {
            let s = r.looper.report()
            guard s.looping, !s.waiting, let page = s.page else { return }
            let bar = Int((page / 4).rounded())
            if turns.last?[1] != bar + 1 { turns.append([Int(r.beat.rounded(.down)), bar + 1]) }
            if bar == top { wait = 0 } else { wait += 1; if wait > late { top = bar; ask(.fill) } }
        }
    }
    // MARK: the review of 2027-01-02

    /// A range has the controllers of what plays in it and no others. So an output that comes into it (×2, +1, FOLLOW, or more of the same) brings its own, and they are put where they stand at once, not when the loop comes round: its notes were heard with the live engine's filter until then, in FOLLOW for as long as nobody moved it.
    func testAnOutputThatComesIntoTheRangeBringsItsControllers() {
        func two(_ beat: Double, _ value: UInt8) -> Ev { Ev(beat: beat, cable: 2, b0: 0xB0, b1: 74, b2: value) }
        func filter(_ r: Rig) -> UInt8? { r.host.out.last { $0.cable == 2 && $0.b0 == 0xB0 && $0.b1 == 74 }?.b2 }
        for c in [ReelCommand.slide, .fill] {
            let r = Rig(); r.ask(.show, [on(0), off(0.5)], start: 8, span: c == .fill ? 16 : 8); r.play(to: 4.5); XCTAssertNil(filter(r)); let more = [two(0, 30), on(0), off(0.5), two(6, 31), on(8, 50, cable: 2), off(9, 50, cable: 2)]
            r.ask(c, more, start: 8, span: 16); r.window(); XCTAssertEqual(filter(r), 30, "\(c): at once"); let n = r.host.out.count; r.ask(c, more, start: 8, span: 16); r.window(); XCTAssertEqual(r.host.out.count, n, "\(c): what the host has is not sent again")
            r.play(to: 30); XCTAssertEqual(filter(r), 31); XCTAssertEqual(r.host.faults, [])
        }
        let p = Rig(); p.ask(.show, [on(0), off(0.5)], start: 8, span: 8); p.play(to: 4.5); p.stop(); let n = p.host.out.count; p.ask(.slide, [two(0, 30), on(0), off(0.5), on(8, 50, cable: 2), off(9, 50, cable: 2)], start: 8, span: 16); p.window(); p.window()
        XCTAssertEqual(p.host.out.count, n, "stopped: nothing is sent…"); p.playing = true; p.run = .resumed; p.window(); XCTAssertEqual(filter(p), 30, "…until PLAY")
        func event(_ beat: Double, _ status: UInt8, _ d1: UInt8, _ d2: UInt8) -> TapeEvent { TapeEvent.message(tick: UInt32((beat * 960).rounded()), status: status, d1: d1, d2: d2, cable: 2, lane: nil)! }
        let tape = session(bars: 22, [event(1, 0xB0, 74, 30), event(40, 0x90, 120, 90), event(41, 0x80, 120, 0), event(75, 0xB0, 74, 99)])      // output B first plays in bar 11
        for carried in [false, true] {
            let r = Rig(), f = Follower(r, tape, bars: 22, top: 4, window: 2); if carried { f.loop(.show); r.play(to: 14); f.ask(.carry) } else { f.ask(.show) }; r.play(to: 60)
            let at = r.host.out.firstIndex { $0.cable == 2 && $0.b0 == 0x90 }; XCTAssertNotNil(at); XCTAssertEqual(r.host.out[..<(at ?? 0)].last { $0.cable == 2 && $0.b0 == 0xB0 }?.b2, 30, carried ? "LOOP, then FOLLOW" : "FOLLOW: it was not in what the player was handed first"); r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        }
    }
    /// Put somewhere in FOLLOW while the host is stopped, then LOOP, then PLAY in place: what was owed from the move is still owed. (A plug-in's case: the app's own engine doesn't run while it is stopped.)
    func testAPickInFollowWhileStoppedIsNotForgottenByLoop() {
        let r = Rig(), f = Follower(r, session(bars: 22, [cc(1, 20), cc(10, 55), note(17, 110, on: true), note(60, 110, on: false)]), bars: 22, top: 0, window: 2)
        f.ask(.show); r.play(to: 5); XCTAssertEqual(stands(r), 20); r.stop(); f.top = 5; f.ask(.show); r.window(); f.loop(); r.window(); r.playing = true; r.run = .resumed; r.window()
        XCTAssertEqual(stands(r), 55); XCTAssertEqual(struck(r, 110).count, 1, "the pad that rings there"); r.play(to: 30); r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
    }
    /// The host moves by part of a bar while FOLLOW is in the session's first: the nearest place on its bars is before it, at the session's end. That is where it says it is, and that is where its controllers are.
    func testMovedBackOverTheSessionsStartFollowSaysWhereItIs() {
        let r = Rig(), f = Follower(r, session(bars: 22, [cc(0, 20), cc(70, 55)]), bars: 22, top: 0, window: 2); f.ask(.show); r.play(to: 0.5); XCTAssertEqual(stands(r), 20); XCTAssertLessThan(r.looper.report().at, 1)
        r.beat = 3; r.run = .jumped; r.window(); XCTAssertEqual(r.looper.report().at, 87, accuracy: 0.05, "a beat before the end"); XCTAssertEqual(r.looper.report().page, 80); r.window(); r.window(); XCTAssertEqual(stands(r), 55)
        r.play(to: 6); XCTAssertEqual(line(r, 3, 6), [[3, 87], [4, 0], [5, 1]]); XCTAssertEqual(r.host.faults.filter { !$0.hasPrefix("left") }, [])
    }
    /// What was heard, as [host beat, key], from host beat `a` to `b`.
    private func line(_ r: Rig, _ a: Double, _ b: Double) -> [[Int]] { r.heardAt.filter { $0.key < 100 && $0.beat > a - 0.01 && $0.beat < b - 0.01 }.map { [Int($0.beat.rounded()), Int($0.key)] } }

    func testFollowPlaysOnThroughTheTapeAndRoundWithNoGapAndTurnsThePageOnTheBarLine() {        // the ferry's test 4: 22 bars, an 8-bar window from bar 5
        for (frames, late) in [(64, 40), (512, 0), (700, 9), (4096, 2)] {
            let r = Rig(), f = Follower(r, session(bars: 22), bars: 22, top: 4, window: 8); r.frames = frames; f.late = late
            f.ask(.show); r.play(to: 200)
            XCTAssertEqual(line(r, 0, 200), (0..<200).map { [$0, (16 + $0) % 88] }, "\(frames) frames: bars 5 to 22, then 1, a note on every beat")
            XCTAssertEqual(f.turns, [[0, 5], [32, 13], [64, 21], [72, 1], [104, 9], [136, 17], [160, 1], [192, 9]], "\(frames): the two bars of page 21 add no silence, and once round the pages count from bar 1")
            r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        }
    }
    func testFollowIsCountedInFromLiveToTheWindowsFirstBar() {
        for frames in [64, 512, 700, 4096] {
            let r = Rig(), f = Follower(r, session(bars: 22), bars: 22, top: 4, window: 8); r.frames = frames; r.live = (0..<100).map { (Double($0), 0x90, 120) }
            r.play(to: 5); f.ask(.show); r.play(to: 60)
            XCTAssertEqual(struck(r, 120), (0..<12).map { Double($0) }, "\(frames): live up to the bar line"); XCTAssertEqual(line(r, 12, 60), (12..<60).map { [$0, 16 + $0 - 12] }); XCTAssertEqual(f.turns.first?[1], 5)
            r.ask(.leave); r.window(); r.stop(); XCTAssertEqual(r.host.faults, [])
        }
    }
    func testWhatRingsAndStandsAtTheWindowIsThereWhenFollowBegins() {
        let held = [note(6, 110, on: true), note(50, 110, on: false), note(15, 111, on: true), note(16.2, 111, on: false), note(15.99, 112, on: true, early: true), note(16.05, 112, on: false)]
        let r = Rig(), f = Follower(r, session(bars: 22, held + [cc(1, 33), cc(20, 44)]), bars: 22, top: 4, window: 8)
        f.ask(.show); r.play(to: 70)
        XCTAssertEqual(struck(r, 110), [0], "a held note, struck once: it rings on across the page turn at beat 32"); XCTAssertEqual(r.host.out.first { $0.b1 == 110 && !$0.on }?.sample, 34 * 24_000, "and ends where it did")
        XCTAssertEqual(struck(r, 111), [], "the last 1/16 of one is not worth an attack"); XCTAssertEqual(struck(r, 112).first, 0, "the window's own downbeat, sent early, is on the line")
        XCTAssertEqual(r.host.out.filter { $0.b0 == 0xB0 }.prefix(2).map { [$0.sample < 0 ? 0 : $0.sample / 24_000, Int64($0.b2)] }, [[0, 33], [4, 44]]); r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        // begun over while stopped: it comes with PLAY, wherever in the bar that is
        let s = Rig(), g = Follower(s, session(bars: 22, held), bars: 22, top: 4, window: 8); s.play(to: 5.5); s.stop(); g.ask(.show); s.window(); s.playing = true; s.run = .resumed; s.play(to: 9)
        XCTAssertEqual(struck(s, 110).count, 1); XCTAssertEqual(line(s, 5.6, 9), [[6, 18], [7, 19], [8, 20]], "from the window's first bar, on the host's bar")
    }
    func testAMoveInFollowWaitsForTheNextBarLine() {                           // §2.6
        for frames in [64, 500, 512, 700, 4096] { for at in [4.0, 5.3, 7.9] {
            let r = Rig(), f = Follower(r, session(bars: 40), bars: 40, top: 4, window: 8); r.frames = frames
            f.ask(.show); r.play(to: at); let from = Int(((r.beat + 1e-3) / 4).rounded(.down)) * 4 + 4; f.top = 20; f.ask(.show); r.play(to: 60)
            XCTAssertEqual(self.line(r, 0, 60), (0..<60).map { [$0, $0 < from ? 16 + $0 : (80 + $0 - from) % 100] }, "\(frames), \(at): what was playing plays on up to it, and nothing of it is struck on it")
            XCTAssertEqual(f.turns.map { $0[1] }.prefix(3), [5, 21, 29]); r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        } }
    }
    func testOnlyTheLastOfManyMovesCounts() {
        let r = Rig(), f = Follower(r, session(bars: 24), bars: 24, top: 0, window: 4); f.ask(.show); r.play(to: 4.5)
        for top in [3, 9, 17, 11, 12] { f.top = top; f.ask(.show); r.window() }; f.window = 2; f.ask(.show); r.play(to: 26)
        XCTAssertEqual(line(r, 0, 24), (0..<24).map { [$0, $0 < 8 ? $0 : 48 + $0 - 8] }); XCTAssertEqual(f.turns.map { $0[1] }.prefix(4), [1, 13, 15, 17], "the last window, and its length")
    }
    func testChangingBetweenLoopAndFollowNeverBreaksTheLine() {                // §2.5
        for frames in [64, 512, 700, 4096] {
            let pad = [note(17, 110, on: true), note(47, 110, on: false)], r = Rig(), f = Follower(r, session(bars: 22, pad), bars: 22, top: 4, window: 8); r.frames = frames
            f.loop(.show); r.play(to: 37); f.ask(.carry); r.play(to: 53); f.loop(); r.play(to: 100)
            XCTAssertEqual(line(r, 0, 53), (0..<53).map { [$0, 16 + $0 % 32] }, "\(frames): not a beat out of place")
            XCTAssertEqual(line(r, 53, 100), (53..<100).map { [$0, 16 + $0 % 32] }, "\(frames): back in LOOP it repeats the page it was on")
            XCTAssertEqual(struck(r, 110), [1, 33, 65, 97], "\(frames): a note that rings goes on ringing, unstruck"); r.ask(.leave); r.window(); XCTAssertEqual(r.host.faults, [])
        }
        let r = Rig(), f = Follower(r, session(bars: 22), bars: 22, top: 4, window: 8); f.loop(.show); r.play(to: 30); f.ask(.carry); r.play(to: 40); XCTAssertEqual(line(r, 30, 40), (30..<40).map { [$0, 16 + $0] }, "FOLLOW goes on past the window's end…"); XCTAssertEqual(f.top, 12)
        f.loop(); r.play(to: 80); XCTAssertEqual(line(r, 40, 80), (40..<80).map { [$0, 48 + ($0 - 32) % 32] }, "…and LOOP stays on the page it had reached")
    }
    func testFollowFromPastTheLastBarGoesRound() {                             // a window that hangs over the end loops with a silent tail; FOLLOW has none
        let r = Rig(), f = Follower(r, session(bars: 22), bars: 22, top: 20, window: 8); f.loop(.show); r.play(to: 17); f.ask(.carry); r.play(to: 40)
        XCTAssertEqual(line(r, 0, 17), (0..<8).map { [$0, 80 + $0] }); XCTAssertEqual(line(r, 17, 40), (18..<40).map { [$0, $0 - 16] }, "from bar 1, in time with the host"); XCTAssertEqual(f.top, 0)
    }
    func testTheHostStopsJumpsAndCyclesUnderFollowAsUnderLoop() {              // §2.7
        func begun() -> (Rig, Follower) { let r = Rig(), f = Follower(r, session(bars: 22), bars: 22, top: 4, window: 8); f.ask(.show); r.play(to: 37); return (r, f) }      // on page 13, at bar 14
        var (r, f) = begun(); r.stop(); XCTAssertEqual(r.host.faults, []); r.window(); r.playing = true; r.run = .resumed; r.play(to: 50); XCTAssertEqual(line(r, 37, 50), (37..<50).map { [$0, 16 + $0] }, "in place: it carries on")
        (r, f) = begun(); r.stop(); r.start(at: 0); r.heardAt = []; r.play(to: 10); XCTAssertEqual(line(r, 0, 10), (0..<10).map { [$0, 48 + $0] }, "from elsewhere: from the first bar of the window it is on"); XCTAssertEqual(f.top, 12)
        (r, f) = begun(); r.stop(); r.start(at: 9); r.heardAt = []; r.play(to: 16); XCTAssertEqual(line(r, 9, 16), (9..<16).map { [$0, 40 + $0] }, "from mid-bar: its bars stay on the host's")
        (r, f) = begun(); r.play(to: 40); r.beat = 8; r.run = .jumped; r.heardAt = []; r.play(to: 30); XCTAssertEqual(line(r, 8, 30), (8..<30).map { [$0, 48 + $0] }, "a cycle of whole bars: straight on")
        (r, f) = begun(); r.beat = 63.2; r.run = .jumped; r.heardAt = []; r.play(to: 75); let l = line(r, 63.3, 75); XCTAssertEqual(l.map { ($0[1] - $0[0] % 4) % 4 }, l.map { _ in 0 }, "any other jump: on the host's bars"); XCTAssertEqual(l.map { $0[0] }, Array(64..<75))
        (r, f) = begun(); r.play(to: 48.4); r.beat = 47.1; r.run = .jumped; r.play(to: 49); XCTAssertEqual(f.turns.last?[1], 13, "moved back over the page's edge: that page, not round to bar 1")
        // a stopped host can be moved about: that is not playback, and the window stays where it is
        (r, f) = begun(); r.stop(); for b in [0, 21.5, 80, 3] as [Double] { r.beat = b; for _ in 0..<3 { r.window() }; XCTAssertEqual(r.looper.report().page, 48); XCTAssertEqual(r.looper.report().at, 48 + 5, accuracy: 0.05) }
        r.start(at: 0); r.heardAt = []; r.play(to: 10); XCTAssertEqual(line(r, 0, 10), (0..<10).map { [$0, 48 + $0] }); XCTAssertEqual(r.host.faults.filter { !$0.hasPrefix("left") }, [])
        (r, f) = begun(); r.stop(); r.beat = 2; r.window(); f.loop(); r.window(); r.beat = 9; r.window(); f.top = 12; f.ask(.carry); r.window(); XCTAssertEqual(r.looper.report().at, 53, accuracy: 0.05, "LOOP and back, stopped")
        r.beat = 37; r.playing = true; r.run = .resumed; r.heardAt = []; r.play(to: 48); XCTAssertEqual(line(r, 38, 48), (38..<48).map { [$0, 16 + $0] }, "moved away and back: PLAY carries on from where it stopped")
        (r, f) = begun(); let stop = r.beat; r.stop(); r.beat = 70; r.window(); f.top = 2; f.ask(.show); r.window(); r.beat = stop; r.playing = true; r.run = .resumed; r.heardAt = []; r.play(to: 48); XCTAssertEqual(line(r, 38, 48).first, [38, 10], "a move made while it was away: from the new window's first bar, on the host's bar"); XCTAssertEqual(f.top, 2)
    }

    func testSwitchingAtAnyMomentTheNextBeatIsTheNextOnTheTape() {             // the ferry's test 5, first half: the position never jumps, and no beat is lost or struck twice
        var switches = 0, rounds = 0
        for seed in 0..<250 {
            var rng = SeededRNG(seed: UInt64(seed) &* 0xE703_7ED1_A0B4_28DB | 1)
            let window = [1, 2, 4, 8].randomElement(using: &rng)!, pages = Int.random(in: 1...(24 / window), using: &rng), bars = window * pages      // (whole pages: LOOP on a last page that hangs over the end has a silent tail, and here every beat of the host has one of the tape)
            let r = Rig(); r.frames = [64, 480, 500, 512, 1024, 4096].randomElement(using: &rng)!
            let f = Follower(r, session(bars: bars), bars: bars, top: window * Int.random(in: 0..<pages, using: &rng), window: window); f.late = Int.random(in: 0...6, using: &rng)
            var follows = Bool.random(using: &rng), last = f.top * 4 - 1, seen = 0, switched = false
            follows ? f.ask(.show) : f.loop(.show)
            func check() {
                for h in r.heardAt[seen...] {
                    let key = Int(h.key), on = follows ? (last + 1) % (bars * 4) : last + 1 >= (f.top + f.window) * 4 ? f.top * 4 : last + 1
                    // switched in this very window: a page edge crossed in it may have been crossed the old way
                    let ok = key == on || switched && (key == last + 1 || key == 0 || key % 4 == 0 && key < last)
                    XCTAssertTrue(ok, "seed \(seed), beat \(h.beat), \(follows ? "FOLLOW" : "LOOP") bars \(f.top + 1)+\(f.window) of \(bars): heard \(key) after \(last)"); if key <= last { rounds += 1 }
                    XCTAssertEqual(h.beat, h.beat.rounded(), accuracy: 0.18, "on the host's beat"); last = key
                }
                seen = r.heardAt.count; switched = false
            }
            for _ in 0..<60 {
                for _ in 0..<Int.random(in: 1...60, using: &rng) { r.window(jitter: Double.random(in: -1e-9...1e-9, using: &rng)); check() }
                if let page = r.looper.report().page { f.top = Int((page / 4).rounded()) }
                follows.toggle(); switched = true; switches += 1; follows ? f.ask(.carry) : f.loop()
            }
            let beats = Int(r.beat + 1e-6); XCTAssertEqual(Double(r.heardAt.count), Double(beats), accuracy: 1.01, "seed \(seed): one note for every beat"); if testRun?.failureCount ?? 0 > 0 { return }
        }
        XCTAssertGreaterThan(switches, 10_000); XCTAssertGreaterThan(rounds, 500)
    }

    /// A random walk through LOOP and FOLLOW: every request, at any time, under any transport.
    func testNoWalkThroughFollowLeavesANoteDownStrikesOneTwiceOrLosesItsPlace() {        // the ferry's test 5
        for seed in 0..<300 {
            var rng = SeededRNG(seed: UInt64(seed) &* 0xA24B_AED4_963E_E407 | 1)
            let bars = Int.random(in: 1...40, using: &rng), r = Rig(); r.frames = [64, 480, 512, 1024, 4096].randomElement(using: &rng)!
            var extra: [TapeEvent] = []
            for key in 100..<106 { var t = Double.random(in: 0...20, using: &rng); while t < Double(bars * 4) - 1 { let n = min(Double(bars * 4) - t, [0.1, 1, 7, 30, 140].randomElement(using: &rng)!); extra += [note(t, UInt8(key), on: true), note(t + n, UInt8(key), on: false)]; t += n + Double.random(in: 0.01...9, using: &rng) } }
            let f = Follower(r, session(bars: bars, extra), bars: bars, top: Int.random(in: 0..<bars, using: &rng), window: [1, 2, 3, 8, 16].randomElement(using: &rng)!); f.late = Int.random(in: 0...12, using: &rng)
            for i in 0..<60 { let t = Double(i) * 3.3, k = UInt8(120 + i % 5); r.live += [(t, 0x90, k), (t + [0.3, 3, 11].randomElement(using: &rng)!, 0x80, k)] }
            r.live.sort { $0.beat < $1.beat }
            var follows = true; r.ask(.show); r.window(); r.ask(.leave); r.window(); f.ask(.show)
            for _ in 0..<70 {
                let looping = r.looper.report().looping
                switch Int.random(in: 0..<14, using: &rng) {
                case 0...2: f.top = Int.random(in: 0..<bars, using: &rng); follows ? f.ask(.show) : f.loop(.show)
                case 3: f.window = [1, 2, 3, 8, 16].randomElement(using: &rng)!; follows ? f.ask(.show) : f.loop(.slide)
                case 4...7: if looping, let page = r.looper.report().page { f.top = Int((page / 4).rounded()) }; follows.toggle(); follows ? f.ask(.carry) : f.loop()
                case 8: r.ask(.leave); for _ in 0..<Int.random(in: 0...3, using: &rng) { r.window() }; follows ? f.ask(.show) : f.loop(.show)
                case 9: let was = r.beat; r.stop(); if Bool.random(using: &rng) { r.beat = Double.random(in: 0...90, using: &rng); r.window() }; if Bool.random(using: &rng) { follows ? f.ask(.show) : f.loop(.show); r.window() }; r.start(at: [0, was, 17.3].randomElement(using: &rng)!); if r.beat == was { r.run = .resumed }
                case 10: r.beat = 4 * Double(Int.random(in: 0...9, using: &rng)); r.run = .jumped
                default: break
                }
                for _ in 0..<Int.random(in: 1...30, using: &rng) { r.window(jitter: Double.random(in: -1e-9...1e-9, using: &rng)) }
            }
            r.ask(.leave); r.window(); r.stop()
            let faults = r.host.faults
            XCTAssertEqual(faults, [], "seed \(seed)"); if !faults.isEmpty { return }
        }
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
    /// Pinned again on 2026-12-24 for ONE change, found by the review of that day (audio 5): put somewhere while the transport was stopped, it strikes what rings there when PLAY resumes. With `owesStart` left to FOLLOW all 250 walks were the same as on
    /// 3755a3c7, message for message.
    func testLoopPlaysWhatItPlayedBeforeFollow() {
        let now = (0..<5).map { g -> String in var h = StreamHash(); for seed in g * 50..<(g + 1) * 50 { for e in walk(seed).host.out { h.add(e.sample, e.cable, e.b0, e.b1, e.b2) } }; return h.text }
        XCTAssertEqual(now, ["8912 27c2676aa7577834", "11140 981b770031e830f", "9934 c3bdd087f339ae15", "10950 60f413cddd13df66", "9060 2f0510125b6edb0e"])
    }
    /// LOOP and FOLLOW under a host that does as it likes: stops, moves anywhere, cycles, changes its time signature, resets; requests of every kind at any moment, stopped too. The tape says where it is on every beat, and moves a controller on
    /// every fifth. Two things must hold for as long as a reel plays: every beat of the host is heard once, the one that lies there on its bars; and the controller stands where the tape has it.
    func testWhateverTheHostDoesEveryBeatIsHeardOnItsBarsAndTheFilterStandsWhereTheTapeHasIt() {
        var beats = 0, moves = 0
        for seed in 0..<900 {
            var rng = SeededRNG(seed: UInt64(seed) &* 0xB492_B66F_BE98_F273 | 1)
            let r = Rig(); r.frames = [64, 480, 500, 512, 1024, 4096].randomElement(using: &rng)!; r.bar = 4
            let length = 96, tape = session(bars: length / 4, stride(from: 2, to: length, by: 5).map { cc(Double($0) + 247.0 / 960, UInt8($0)) })       // (off every buffer size's grid, so no window's edge is near one)
            var from = 0, span = 16, follow = false
            func ask(_ c: ReelCommand) {
                if follow { let f = tape.followContent(first: 0, last: length * 960, page: from * 960, reach: span * 960 + ReelLoopRules.followTicks); XCTAssertTrue(r.looper.ask(c, f.stream, entry: f.entry, start: 0, span: Double(length), top: Double(from), page: Double(span))) }
                else { XCTAssertTrue(r.looper.ask(c, tape.loopContent(from: from * 960, to: (from + span) * 960).events, start: Double(from), span: Double(span))) }
            }
            func pick() { let bar = Int(r.bar); span = bar * [1, 2, 4].randomElement(using: &rng)!; from = bar * Int.random(in: 0...((length - span) / bar), using: &rng) }
            pick(); ask(.show); var seen = 0, settled = 0, next = -1.0                      // `next`: the beat to be heard next. Not known (−1) in a window in which something is asked for or the host moves: one on its very edge may have been heard already
            func window() {
                let before = r.looper.report(), a = r.beat; if before.waiting || r.run != .none { next = -1 }; let known = next >= 0; r.window(); let now = r.looper.report(); settled = now.looping && r.playing ? settled + 1 : 0
                if follow, let p = now.page, !now.waiting, Int(p) != from { from = Int(p); ask(.fill) }
                let heard = r.heardAt[seen...]; seen = r.heardAt.count
                guard settled > 1, before.looping else { next = -1; return }               // (the count may end inside a window)
                if next < 0 { next = heard.first.map { $0.beat.rounded() } ?? (r.beat - 2.5e-4).rounded(.up); XCTAssertLessThanOrEqual(next, max((a + 1e-5).rounded(.up), (r.beat - 2.5e-4).rounded(.up)), "seed \(seed) at \(a): none is missing"); }
                for h in heard { XCTAssertEqual(h.beat.rounded(), next, "seed \(seed) at \(a): once each, in order"); next += 1; beats += 1 }
                XCTAssertGreaterThan(next, r.beat - 2.5e-4, "seed \(seed) at \(a): none is missing")       // (one on a page's line at a window's very end is the next window's)
                for h in heard { XCTAssertEqual((Int(h.key) - Int(h.beat.rounded())) % Int(r.bar), 0, "seed \(seed) at \(a): key \(h.key) on beat \(h.beat) in bars of \(r.bar)"); XCTAssertEqual(h.beat, h.beat.rounded(), accuracy: 0.02) }
                let at = now.at + Double(r.frames) * r.bps - 1e-6, low = follow ? 0 : Double(from), wrapped = at >= (follow ? Double(length) : Double(from + span)) - 1e-6     // where on the tape this window ended
                if !wrapped, !r.looper.report().waiting, !follow || known, !stride(from: 2, to: length, by: 5).contains(where: { abs(Double($0) + 247.0 / 960 - at) < 1e-4 }) { var want: UInt8?; for n in stride(from: 2, to: length, by: 5) where Double(n) + 247.0 / 960 < at { if Double(n) >= low || !follow { want = UInt8(n) } }; if let want { XCTAssertEqual(stands(r), want, "seed \(seed): at \(at) of the tape, \(follow ? "FOLLOW" : "LOOP")") } }      // (FOLLOW, moved to just before its window, has it a buffer later)
            }
            for _ in 0..<80 {
                moves += 1
                switch Int.random(in: 0..<13, using: &rng) {
                case 0...1: pick(); ask(.show)
                case 2: if !follow { span = min(length - from, max(Int(r.bar), span + Int(r.bar) * Int.random(in: -2...3, using: &rng))); ask(.slide) }
                case 3: if !follow { from = max(0, min(length - span, from + Int(r.bar) * Int.random(in: -1...1, using: &rng))); ask(.slide) }
                case 4...5: if let p = r.looper.report().page { from = Int(p) }; if follow, from + span > length { continue }; follow.toggle(); ask(.carry)
                case 6: let was = r.beat; r.stop(); if Bool.random(using: &rng) { pick(); ask(.show); r.window() }; if Bool.random(using: &rng) { r.looper.reset(wire: r.wire) }; r.start(at: [0, was, 17.3, 6].randomElement(using: &rng)!); if r.beat == was { r.run = .resumed }; settled = 0
                case 7: r.beat = Double.random(in: 0...80, using: &rng); r.run = .jumped
                case 8: r.beat = r.bar * Double(Int.random(in: 0...12, using: &rng)); r.run = .jumped
                case 9: r.looper.reset(wire: r.wire); next = -1                          // (it lets go of a note struck on that very edge, and strikes it again)
                case 10 where !follow: let bar = [2.0, 3, 4].randomElement(using: &rng)!; if bar != r.bar { r.bar = bar; let b = Int(bar); span = max(b, span / b * b); from = min(from / b * b, (length - span) / b * b); ask(.slide) }
                default: break
                }
                for _ in 0..<Int.random(in: 1...40, using: &rng) { window(); if testRun?.failureCount ?? 0 > 0 { return } }
            }
            r.ask(.leave); r.window(); r.stop(); XCTAssertEqual(r.host.faults, [], "seed \(seed)")
        }
        print("REEL WALK \(beats) beats, \(moves) moves"); XCTAssertGreaterThan(beats, 60_000); XCTAssertGreaterThan(moves, 70_000)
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
