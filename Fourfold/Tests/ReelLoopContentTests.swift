//  ReelLoopContentTests.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §3, §5): what is in a loop, and the MIDI files made from it. Tapes are built by hand, or by a real `TapeRecorder` where its markers matter.

import XCTest

final class ReelLoopContentTests: XCTestCase {
    private let bar = 3840
    private func tape(_ events: [TapeEvent]) -> SessionTape { let t = SessionTape(chunkEvents: 64, poolSize: 256); events.forEach { t.writer.append($0) }; return t }
    /// A note on output `o` (0 = A) and its copy on ALL, as the Router sends every note.
    private func note(_ on: Int, _ off: Int?, _ key: UInt8 = 60, o: Int = 0, vel: UInt8 = 90, channel: UInt8? = nil, early: Bool = false) -> [TapeEvent] {
        let ch = channel ?? UInt8(o)
        return [o + 1, 0].flatMap { cable -> [TapeEvent] in
            [TapeEvent.message(tick: UInt32(on), status: 0x90 | ch, d1: key, d2: vel, cable: cable, lane: o, early: early)!] + (off.map { [TapeEvent.message(tick: UInt32($0), status: 0x80 | ch, d1: key, d2: 0, cable: cable, lane: o)!] } ?? [])
        }
    }
    private func cc(_ tick: Int, _ value: UInt8, number: UInt8 = 74, o: Int = 0) -> [TapeEvent] { [o + 1, 0].map { TapeEvent.message(tick: UInt32(tick), status: 0xB0 | UInt8(o), d1: number, d2: value, cable: $0, lane: nil)! } }
    /// (start, end) in ticks from the loop's start.
    private func spans(_ c: ReelLoopContent, o: Int = 0) -> [[Int]] { c.notes.filter { $0.output == o }.sorted { ($0.start, $0.pitch) < ($1.start, $1.pitch) }.map { [Int(($0.start * 960).rounded()), Int(($0.end * 960).rounded())] } }

    /// Every note-on has its note-off inside the loop, no key is struck while it is down, and the order is playable.
    private func assertWellFormed(_ c: ReelLoopContent, _ what: String, _ file: StaticString = #filePath, _ line: UInt = #line) {
        var down: [Int: Double] = [:]
        for (a, b) in zip(c.events, c.events.dropFirst()) { XCTAssertLessThanOrEqual(a.beat, b.beat, "in time order: \(what)", file: file, line: line) }
        for e in c.events {
            XCTAssertTrue(e.beat >= 0 && e.beat <= c.span, "inside the loop: \(what)", file: file, line: line)
            let k = Int(e.cable) << 11 | Int(e.b0 & 15) << 7 | Int(e.b1)
            if e.b0 & 0xF0 == 0x90 { XCTAssertNil(down[k], "struck while down: \(what)", file: file, line: line); XCTAssertLessThan(e.beat, c.span, file: file, line: line); down[k] = e.beat + Double(e.length) }
            else if e.b0 & 0xF0 == 0x80 { let end = down.removeValue(forKey: k); XCTAssertNotNil(end, "an off with no on: \(what)", file: file, line: line); XCTAssertEqual(end ?? -1, e.beat, accuracy: 1e-3, "its length says where it ends: \(what)", file: file, line: line) }
        }
        XCTAssertTrue(down.isEmpty, "left hanging: \(what)", file: file, line: line)
    }

    // MARK: §3 the edges

    func testANoteThatEndsExactlyAtTheLoopsEndHasItsNoteOff() {                            // the hanging note in every exported loop
        let c = tape(note(61_200, 61_440)).loopContent(from: 30_720, to: 61_440)
        XCTAssertEqual(spans(c), [[30_480, 30_720]]); assertWellFormed(c, "ends on the edge")
    }
    func testANoteHeldPastTheEndStopsThere() {
        let c = tape(note(3000, 9000)).loopContent(from: 0, to: bar)
        XCTAssertEqual(spans(c), [[3000, 3840]]); assertWellFormed(c, "held past the end")
    }
    func testAPadAlreadySoundingIsStruckAtTheStart() {
        let c = tape(note(30_000, 34_560)).loopContent(from: 30_720, to: 61_440)
        XCTAssertEqual(spans(c), [[0, 3840]]); assertWellFormed(c, "a pad from before")
        XCTAssertEqual(spans(tape(note(100, 50_000)).loopContent(from: bar, to: 2 * bar)), [[0, 3840]], "right through the loop")
    }
    func testTheOverhangOfASwungNoteIsNotAStrayAttack() {
        for tail in [1, 60, 240] { XCTAssertEqual(tape(note(3500, bar + tail) + note(bar + 480, bar + 600, 62)).loopContent(from: bar, to: 2 * bar).notes.map { $0.pitch }, [62], "\(tail) ticks over the line") }
        XCTAssertEqual(tape(note(3500, bar + 241)).loopContent(from: bar, to: 2 * bar).notes.count, 1, "more than a 1/16 is held")
        let c = tape(note(3500, bar + 100)).loopContent(from: bar, to: 2 * bar); XCTAssertEqual(c.events, [], "nor is its note-off left behind")
    }
    func testAHeldNoteIsFoundThirtyTwoBarsBack() {
        XCTAssertEqual(tape(note(bar, 40 * bar)).loopContent(from: 33 * bar, to: 34 * bar).notes.count, 1)
        XCTAssertEqual(tape(note(bar, 40 * bar)).loopContent(from: 34 * bar, to: 35 * bar).notes.count, 0, "the declared limit")
    }
    func testANoteWithNoEndYetReachesAsFarAsTheTapeDoes() {                                // read while it is still being recorded, during the count
        let c = tape(note(1000, nil) + cc(2000, 5)).loopContent(from: 0, to: bar)
        XCTAssertEqual(spans(c), [[1000, 2000]]); assertWellFormed(c, "no end yet")
    }

    // MARK: §6 what is around the loop

    func testTheNotesAroundALoopLieOnEitherSideOfItAndStayInItsSession() {
        let t = tape(note(bar - 500, bar - 100, 50) + note(bar + 200, bar + 300, 60) + note(2 * bar + 100, 2 * bar + 400, 70) + note(4 * bar, 4 * bar + 100, 71))
        func around(_ reach: Int, first: Int = 0, last: Int? = nil) -> [[Int]] {
            t.notesAround(from: bar, to: 2 * bar, reach: reach, first: first, last: last ?? 5 * bar).map { [Int($0.pitch), Int(($0.start * 960).rounded()), Int(($0.end * 960).rounded())] }
        }
        XCTAssertEqual(around(bar / 2), [[50, -500, -100], [70, bar + 100, bar + 400]], "in beats from the loop's start; the loop's own notes are not among them")
        XCTAssertEqual(around(300), [[70, bar + 100, bar + 300]], "cut where the view ends"); XCTAssertEqual(around(4 * bar).last, [71, 3 * bar, 3 * bar + 100])
        XCTAssertEqual(around(bar, first: bar), [[70, bar + 100, bar + 400]], "nothing from before the session"); XCTAssertEqual(around(bar, last: 2 * bar), [[50, -500, -100]], "nor from after it")
    }
    func testANoteThatRingsThroughTheLoopIsWholeAcrossTheThree() {
        let t = tape(note(bar - 960, 2 * bar + 960)), inside = spans(t.loopContent(from: bar, to: 2 * bar))
        XCTAssertEqual(t.notesAround(from: bar, to: 2 * bar, reach: bar, first: 0, last: 9 * bar).map { [Int($0.start * 960), Int($0.end * 960)] }, [[-960, 0], [bar, bar + 960]]); XCTAssertEqual(inside, [[0, bar]])
    }

    // MARK: §3 pairing

    func testAReStrikeWithNoNoteOffEndsTheFirstNote() {
        let c = tape(note(960, nil) + note(1434, 1910)).loopContent(from: 0, to: bar)
        XCTAssertEqual(spans(c), [[960, 1434], [1434, 1910]], "the first note is not lost"); assertWellFormed(c, "re-struck")
    }
    func testTwoLanesOnOneKeyAtOneInstantAreOneNote() {                                    // the Router files on, off, on at one tick
        let c = tape(note(960, 960) + note(960, 1440)).loopContent(from: 0, to: bar)
        XCTAssertEqual(spans(c), [[960, 1440]]); assertWellFormed(c, "two lanes together")
    }
    func testANoteShorterThanATickStillSounds() {
        let c = tape(note(960, 960)).loopContent(from: 0, to: bar); XCTAssertEqual(spans(c), [[960, 961]]); assertWellFormed(c, "1 ms gate at a slow tempo")
    }
    func testTheSameKeyOnTwoOutputsIsTwoNotes() {
        let c = tape(note(0, 480, o: 0) + note(100, 900, o: 2)).loopContent(from: 0, to: bar)
        XCTAssertEqual(spans(c, o: 0), [[0, 480]]); XCTAssertEqual(spans(c, o: 2), [[100, 900]]); XCTAssertEqual(c.sounding, [true, false, true, false]); assertWellFormed(c, "two outputs")
    }

    // MARK: §3 hits nudged early

    func testAnEarlyDownbeatBelongsToTheBarItIsMeantFor() {
        let hits = (0..<5).flatMap { note(max(0, $0 * bar - 14), $0 * bar + 100, 36, early: $0 > 0) } + note(2 * bar - 60, 2 * bar - 20, 38)      // bar 3's downbeat 14 ticks early; a real 1/64 just before it
        let c = tape(hits).loopContent(from: 2 * bar, to: 3 * bar)
        XCTAssertEqual(c.notes.map { [Int($0.pitch), Int(($0.start * 960).rounded()), Int(($0.end * 960).rounded())] }, [[36, 0, 114]], "the loop starts with its own kick, whole, and does not end with the next bar's")
        assertWellFormed(c, "early")
        let whole = tape(hits).loopContent(from: 0, to: 4 * bar)
        XCTAssertEqual(whole.notes.filter { $0.pitch == 36 }.map { Int(($0.start * 960).rounded()) }, [0, bar - 14, 2 * bar - 14, 3 * bar - 14], "inside a loop it stays as early as it was played")
    }
    func testAnEarlyDownbeatThatAStopCutOffIsNotTheNextRunsDownbeat() {                    // review 2026-12-24, 8: STOP between the early hit and its bar line, then PLAY from somewhere else
        for stop in [2 * bar - 4, 2 * bar] { for filed in [true, false] {
            let t = tape([.segment(tick: 0, starting: true)] + note(bar - 14, bar + 100, 36, early: true) + note(2 * bar - 14, filed ? 2 * bar - 8 : nil, 36, early: true) + [.segment(tick: UInt32(stop), starting: false), .segment(tick: UInt32(2 * bar), starting: true)] + note(2 * bar + 10, 2 * bar + 300, 40))
            XCTAssertEqual(t.loopContent(from: 2 * bar, to: 3 * bar).notes.map { $0.pitch }, [40], "stopped at \(stop - 2 * bar), its note-off \(filed ? "" : "not ")filed"); XCTAssertEqual(t.followContent(first: 0, last: 3 * bar, page: 2 * bar, reach: bar).entry, [])
            XCTAssertEqual(t.loopContent(from: bar, to: 2 * bar).notes.map { $0.pitch }, [36], "the one whose bar did begin is still its downbeat"); XCTAssertEqual(t.followContent(first: 0, last: 3 * bar, page: bar, reach: bar).entry.map { $0.b1 }, [36, 36])
        } }
    }
    func testTheRecorderMarksOnlyHitsThatCrossTheirBarLine() {
        let t = SessionTape(chunkEvents: 256, poolSize: 16), rec = TapeRecorder(writer: t.writer), bps = 120.0 / 60 / 48_000
        func at(_ beat: Double, meant: Double, key: UInt8) { rec.record(sampleTime: Int64((beat / bps).rounded()), cable: 1, 0x90, key, 90, lane: 0, onset: meant) }
        for b in [3.5, 3.7, 3.9] { rec.window(playing: true, beatPos: b, windowBeats: 0.2, tempo: 120, cycleBeats: 16, sampleStart: Int64((b / bps).rounded()), beatsPerSample: bps) }
        at(3.98, meant: 4, key: 1); at(3.98, meant: 3.98, key: 2); at(3.92, meant: 3.95, key: 3); at(4, meant: 4, key: 4); at(4.02, meant: 4, key: 5); at(3.98, meant: .nan, key: 6); at(3.91, meant: 40, key: 7)
        XCTAssertEqual(t.events(from: 0, to: .max).filter { $0.isEarly }.map { $0.note }, [1], "early, for the next bar — not merely early, not late, not unknown, not nonsense")
        XCTAssertFalse(TapeEvent.message(tick: 1, status: 0x80, d1: 1, d2: 0, cable: 1, lane: 3, early: true)!.isEarly)
        let e = TapeEvent.message(tick: 1, status: 0x90, d1: 60, d2: 90, cable: 4, lane: 3, early: true)!; XCTAssertEqual(e.lane, 3); XCTAssertEqual(e.wire.status, 0x90); XCTAssertEqual(e.cable, 4); XCTAssertEqual(e.kind, .note)
    }

    // MARK: §3 runs of the transport

    func testAStopEndsEveryNoteWhetherOrNotItsNoteOffWasFiled() {
        let c = tape([.segment(tick: 0, starting: true)] + note(100, nil) + [.segment(tick: 2000, starting: false), .segment(tick: UInt32(bar), starting: true, shiftBars: 1)] + note(bar + 960, bar + 1200, 62))
        XCTAssertEqual(spans(c.loopContent(from: 0, to: 2 * bar)), [[100, 2000], [bar + 960, bar + 1200]])
        XCTAssertEqual(c.loopContent(from: bar, to: 2 * bar).notes.map { $0.pitch }, [62], "and it is not struck again at the start of every loop after")
    }
    func testARunThatWasCutOffWithNoStopEndsWhereItWasCutOff() {                           // the app was killed while playing, then relaunched
        let c = tape([.segment(tick: 0, starting: true)] + note(100, nil) + note(1500, 1600, 62) + [.segment(tick: UInt32(bar), starting: true)] + note(bar + 10, bar + 20, 64))
        XCTAssertEqual(spans(c.loopContent(from: 0, to: 2 * bar)).first, [100, 1600])
    }
    func testANoteRingsAcrossAJump() {
        let c = tape([.segment(tick: 0, starting: true)] + note(3000, nil) + [.segment(tick: UInt32(bar), starting: false, ringsOn: true), .segment(tick: UInt32(bar), starting: true)] + note(0, nil).map { _ in TapeEvent.message(tick: UInt32(bar + 500), status: 0x80, d1: 60, d2: 0, cable: 1, lane: 0)! })
        XCTAssertEqual(spans(c.loopContent(from: 0, to: 2 * bar)), [[3000, bar + 500]])
    }
    func testTheRecorderEndsARunItsEngineLost() {                                          // a reset while playing; and a note struck in the window after a stop
        let t = SessionTape(chunkEvents: 256, poolSize: 16), rec = TapeRecorder(writer: t.writer), bps = 120.0 / 60 / 48_000
        func window(_ beat: Double, playing: Bool = true) -> TapeRecorder.RunStart { rec.window(playing: playing, beatPos: beat, windowBeats: 0.1, tempo: 120, cycleBeats: 16, sampleStart: Int64((beat / bps).rounded()), beatsPerSample: bps) }
        _ = window(0); rec.record(sampleTime: 0, cable: 1, 0x90, 60, 90, lane: 0); _ = window(0.1)
        rec.endRun(); XCTAssertEqual(window(0.2), .none, "the host's transport never stopped"); rec.record(sampleTime: Int64(0.25 / bps), cable: 1, 0x90, 62, 90, lane: 0)
        _ = window(0.3, playing: false); rec.record(sampleTime: renderSampleImmediate, cable: 1, 0x80, 62, 0, lane: 0); rec.record(sampleTime: 0, cable: 1, 0x90, 64, 90, lane: 0)
        let c = t.loopContent(from: 0, to: bar)
        XCTAssertEqual(spans(c), [[0, 192], [240, 288]], "the reset ended the first note; the free-running engine's note is not on the tape"); XCTAssertEqual(t.runs.map { $0.shiftBars }, [0, 0])
    }

    // MARK: §3 controllers

    func testAControllerSetLongAgoIsStatedAtTheLoopsStart() {
        let far = tape(cc(0, 100) + cc(500, 20, o: 1) + note(0, 100) + note(60 * bar, 60 * bar + 200) + cc(60 * bar + 960, 101))
        let c = far.loopContent(from: 60 * bar, to: 61 * bar)
        XCTAssertEqual(c.events.filter { $0.cable == 1 && $0.b0 & 0xF0 == 0xB0 }.map { [Int($0.beat * 960), Int($0.b2)] }, [[0, 100], [960, 101]], "a filter that has stood at 100 since bar 1")
        XCTAssertEqual(c.events.first { $0.cable == 1 }?.b0, 0xB0, "before the first note"); XCTAssertFalse(c.events.contains { $0.cable == 2 }, "nothing for an output that does not play in this loop")
        XCTAssertEqual(c.events.filter { $0.cable == 0 && $0.b0 & 0xF0 == 0xB0 }.map { $0.b0 }, [0xB0, 0xB0], "nor for its channel on ALL")
        let near = tape(cc(10, 30) + cc(3000, 31) + note(bar, bar + 9) + cc(bar, 90)).loopContent(from: bar, to: 2 * bar)
        XCTAssertEqual(near.events.filter { $0.cable == 1 && $0.b0 & 0xF0 == 0xB0 }.map { $0.b2 }, [90], "one it sets on its first tick is not stated twice")
        XCTAssertEqual(tape(cc(10, 30) + cc(3000, 31) + note(bar, bar + 9)).loopContent(from: bar, to: 2 * bar).events.first { $0.cable == 1 }?.b2, 31)
    }
    func testTheControllerIndexIsThinAndRight() {
        let part = SessionTape.stretchTicks, t = tape((0..<96).flatMap { cc($0 * 10, UInt8($0)) } + cc(part + 5, 95) + cc(3 * part - 1, 7) + [.segment(tick: UInt32(4 * part), starting: true, opensSession: true)]); t.drain()
        XCTAssertEqual(t.controllers[(1 << 4) << 7 | 74]?.map { [Int($0.stretch), Int($0.value ?? 255)] }, [[0, 95], [2, 7], [4, 255]], "a ramp keeps its last value of each stretch, an unchanged value adds nothing, and a new sitting starts with none")
        XCTAssertEqual([0, 1, 2, 3, 4, 5].map { t.stood(atStretch: $0)[(1 << 4) << 7 | 74] }, [nil, 95, 95, 7, 7, nil], "when the stretch begins")
    }

    func testAControllerOfAnEarlierSittingIsNotThisOnes() {                                // review 2026-12-24, 1: the app's tape spans launches, and yesterday's filter went into today's loops and files
        for far in [2, 90] { for into in [0, 1000] {                                       // the new sitting two bars on, and further back than is read; begun on a bar line and in mid-bar
            let from = far * bar, start = from + into
            func t(_ b: [TapeEvent]) -> SessionTape { twoSittings(cc(100, 20) + note(200, 900), until: 1000, b, from: start) }
            func set(_ e: [ReelLooper.Ev]) -> [UInt8] { e.filter { $0.cable == 1 && $0.b0 & 0xF0 == 0xB0 }.map { $0.b2 } }
            let bare = t(note(start + 10, start + 500) + note(from + 60 * bar, from + 60 * bar + 100)), own = t(cc(start + 5, 33) + note(start + 10, start + 500) + note(from + 60 * bar, from + 60 * bar + 100))
            for at in [0, 60] {
                let lo = from + at * bar, what = "\(far) bars on, from tick \(into), loop at \(at)"
                XCTAssertEqual(bare.loopContent(from: lo, to: lo + bar).notes.count, 1); XCTAssertEqual(set(bare.loopContent(from: lo, to: lo + bar).events), [], what)
                XCTAssertEqual(set(bare.followContent(first: from, last: from + 61 * bar, page: lo, reach: bar).entry), [], what)
                XCTAssertEqual(set(own.loopContent(from: lo, to: lo + bar).events), [33], "one it sent itself: \(what)"); if at > 0 { XCTAssertEqual(set(own.followContent(first: from, last: from + 61 * bar, page: lo, reach: bar).entry), [33], what) }
            }
            XCTAssertEqual(set(bare.loopContent(from: 0, to: bar).events), [20], "and the earlier one keeps its own")
        } }
    }
    func testAllNotesOffDoesNotStandAsAControllerDoes() {                                  // review 2026-12-24, 6: a second STOP in the app sends one, and every loop for 32 bars after it began with it
        let off = [1, 0].map { TapeEvent.message(tick: UInt32(2 * bar), status: 0xB0, d1: 123, d2: 0, cable: $0, lane: nil)! }, t = tape(cc(10, 40) + off + note(16 * bar, 16 * bar + 100))
        XCTAssertEqual(t.loopContent(from: 16 * bar, to: 20 * bar).events.filter { $0.b0 & 0xF0 == 0xB0 }.map { $0.b1 }, [74, 74])
        XCTAssertEqual(t.followContent(first: 0, last: 20 * bar, page: 16 * bar, reach: bar).entry.filter { $0.b0 & 0xF0 == 0xB0 }.map { $0.b1 }, [74, 74])
    }
    /// The oracle: read back everything, and take the last it was set to before the loop, in the same sitting.
    func testWhatAControllerStandsAtIsTheLastThisSittingSetIt() {
        for seed in 0..<60 {
            var rng = SeededRNG(seed: UInt64(seed) &* 0xC2B2_AE3D_27D4_EB4F | 1), evs: [TapeEvent] = [], starts: [Int] = [], at = 0
            for _ in 0..<Int.random(in: 1...4, using: &rng) {
                let bars = Int.random(in: 1...120, using: &rng), end = at + bars * bar; starts.append(at)
                var run: [TapeEvent] = []
                for b in 0..<bars { for o in 0..<4 { run += note(at + b * bar + 100, at + b * bar + 300, o: o) } }
                for _ in 0..<Int.random(in: 0...12, using: &rng) { run += cc(Int.random(in: at..<end, using: &rng), UInt8.random(in: 0...127, using: &rng), number: [1, 74].randomElement(using: &rng)!, o: Int.random(in: 0...3, using: &rng)) }
                evs += [.segment(tick: UInt32(at), starting: true, opensSession: true)] + run.enumerated().sorted { ($0.element.tick, $0.offset) < ($1.element.tick, $1.offset) }.map { $0.element } + [.segment(tick: UInt32(end), starting: false)]
                at = end
            }
            let t = tape(evs)
            for _ in 0..<40 {
                let lo = Int.random(in: 0..<(at / bar), using: &rng) * bar, since = starts.last { $0 <= lo }!, end = starts.first { $0 > lo } ?? at
                var want: [Int: UInt8] = [:]
                for e in evs where e.kind == .control && Int(e.tick) >= since && Int(e.tick) <= lo { want[(e.cable << 4 | Int(e.channel)) << 7 | Int(e.d1)] = e.d2 }
                func got(_ e: [ReelLooper.Ev], _ beat: Double) -> [Int: UInt8] { var g: [Int: UInt8] = [:]; for x in e where x.b0 & 0xF0 == 0xB0 && abs(x.beat - beat) < 1e-6 { g[(Int(x.cable) << 4 | Int(x.b0 & 15)) << 7 | Int(x.b1)] = x.b2 }; return g }
                XCTAssertEqual(got(t.loopContent(from: lo, to: lo + bar).events, 0), want, "seed \(seed) at bar \(lo / bar)")
                let f = t.followContent(first: since, last: end, page: lo, reach: bar), page = Double(lo - since) / 960
                XCTAssertEqual(got(f.entry, page).merging(got(f.stream, page)) { $1 }, want, "FOLLOW, seed \(seed) at bar \(lo / bar)"); if testRun?.failureCount ?? 0 > 0 { return }
            }
        }
    }

    // MARK: §2.7 a loop stays in its sitting

    func testALoopThatHangsOverTheEndOfAnEarlierSittingHasNothingOfTheNext() {             // review 2026-12-24: one step on from a kept section of yesterday's was today's music, on the page, in the sound and in the file
        for into in [0, 1000] {
            let start = 10 * bar + into, t = twoSittings(note(100, 200) + note(9 * bar + 100, 9 * bar + 400, 61), until: 10 * bar - 700, cc(start + 1, 9) + note(start + 5, start + 300, 72), from: start), end = t.sessionEnd(holding: 8 * bar, bar: bar)
            XCTAssertEqual(end, start); XCTAssertEqual(t.sessionEnd(holding: 0, bar: bar), start); XCTAssertEqual(t.sessionEnd(holding: 10 * bar, bar: bar), .max, "the newest has no end yet")
            XCTAssertEqual(t.loopContent(from: 8 * bar, to: 16 * bar, until: end).notes.map { $0.pitch }, [61]); XCTAssertEqual(t.loopContent(from: 8 * bar, to: 16 * bar, until: end).span, 32, "it is as long as it was")
            XCTAssertEqual(decoded(t.loopFiles(from: 8 * bar, to: 16 * bar, until: end, choice: ReelExportChoice()).first!.data).notes.filter { $0.on }.map { $0.note }, [61])
            XCTAssertEqual(t.loopContent(from: 10 * bar, to: 11 * bar, until: t.sessionEnd(holding: 10 * bar, bar: bar)).notes.map { $0.pitch }, [72])
        }
    }
    func testANoteAnEarlierSittingNeverEndedStopsWhereThatWasCutOff() {                    // the app was killed while playing: in LOOP, in FOLLOW and in the file alike
        let t = tape([.segment(tick: 0, starting: true, opensSession: true)] + note(2 * bar + 100, nil) + note(2 * bar + 900, 2 * bar + 1000, 62) + [.segment(tick: UInt32(3 * bar), starting: true, opensSession: true)] + note(3 * bar, 3 * bar + 100, 72)), end = t.sessionEnd(holding: 0, bar: bar)
        XCTAssertEqual(spans(t.loopContent(from: 2 * bar, to: 3 * bar, until: end)), [[100, 1000], [900, 1000]]); XCTAssertEqual(spans(t.loopContent(from: 2 * bar, to: 6 * bar, until: end)), [[100, 1000], [900, 1000]])
        let f = t.followContent(first: 0, last: 3 * bar, page: 0, reach: 3 * bar).stream; XCTAssertEqual(f.filter { $0.cable == 1 && $0.b1 == 60 && $0.b0 & 0xF0 == 0x80 }.map { Int(($0.beat * 960).rounded()) - 2 * bar }.max(), 1000)
        XCTAssertEqual(spans(t.loopContent(from: 2 * bar, to: 2 * bar + 500, until: end)), [[100, 500]], "still sounding where a loop inside it ends")
    }

    /// Two sittings on one tape, as the app's has them, the second marked.
    private func twoSittings(_ a: [TapeEvent], until end: Int, _ b: [TapeEvent], from start: Int) -> SessionTape {
        tape([.segment(tick: 0, starting: true, opensSession: true)] + a + [.segment(tick: UInt32(end), starting: false), .segment(tick: UInt32(start), starting: true, opensSession: true)] + b)
    }

    /// A page turn reads about as much as a loop of 64 bars does, so it costs about as much. (Review 2026-12-24: every held note was compared with every other one, 0.3 s of a dense session, and the page stood still for that.) Timed against each other, so a
    /// busy Mac slows both.
    func testAPageTurnCostsNoMoreThanReadingItsStretch() {
        let t = SessionTape(chunkEvents: 8192, poolSize: 64), step = 120
        for tick in stride(from: 0, to: 400 * 960, by: step) {
            for key in stride(from: 40, to: 56, by: 4) { for o in 0..<4 { note(tick, nil, UInt8(key), o: o).forEach { t.writer.append($0) } } }
            for key in stride(from: 40, to: 56, by: 4) { for o in 0..<4 { note(tick + step - 20, nil, UInt8(key), o: o, vel: 0).forEach { t.writer.append($0) } } }
            if tick % 38_400 == 0 { _ = t.endTick() }
        }
        func best(_ f: () -> Int) -> Double { (0..<5).map { _ in let a = Date(); XCTAssertGreaterThan(f(), 60_000); return Date().timeIntervalSince(a) }.min()! }
        let turn = best { t.followContent(first: 0, last: 400 * 960, page: 200 * 960, reach: 160 * 960).stream.count }, loop = best { t.loopContent(from: 128 * 960, to: 384 * 960).events.count }
        XCTAssertLessThan(turn, 6 * loop, "a page turn took \(Int(turn * 1000)) ms, a loop of 64 bars \(Int(loop * 1000)) ms")
    }

    // MARK: §5 the files

    private func decoded(_ d: Data) -> (notes: [MidiFile.NoteEvent], loopBeats: Double) { MidiFile.decode(d)! }

    func testFiveFilesAllExactlyTheLoopsLengthWithEveryNoteEnded() {
        let t = tape([.tempo(tick: 0, bpm: 97)] + note(bar + 100, bar + 500, 60, o: 0) + note(bar + 100, 2 * bar + 900, 60, o: 1) + note(200, bar + 2000, 48, o: 3))
        let files = t.loopFiles(from: bar, to: 2 * bar, choice: ReelExportChoice(master: true, outputs: [true, true, true, true]))
        XCTAssertEqual(files.map { $0.label }, ["Master", "A", "B", "D"], "C has nothing in it")
        for f in files {
            let d = decoded(f.data); XCTAssertEqual(d.loopBeats, 4, f.label)
            XCTAssertEqual(d.notes.filter { $0.on }.count, d.notes.filter { !$0.on }.count, "\(f.label): every note ends")
        }
        XCTAssertEqual(decoded(files[0].data).notes.filter { $0.on }.count, 3); XCTAssertEqual(decoded(files[3].data).notes.map { [$0.beat, $0.on ? 1 : 0] }, [[0, 1], [2000 / 960, 0]])
        XCTAssertEqual(Array(files[0].data[12..<14]), [0x03, 0xC0], "960 ticks a beat")
    }
    func testTheMasterIsTheAllOutputNotTheFourMerged() {                                   // one part sent to A and B, both on channel 1: ALL carries one stream, the sum would double it
        let all = [TapeEvent.message(tick: 0, status: 0x90, d1: 60, d2: 90, cable: 0, lane: 0)!, TapeEvent.message(tick: 960, status: 0x80, d1: 60, d2: 0, cable: 0, lane: 0)!]
        let t = tape(all + note(0, 960, o: 0, channel: 0).filter { $0.cable != 0 } + note(0, 960, o: 1, channel: 0).filter { $0.cable != 0 })
        XCTAssertEqual(decoded(t.loopFiles(from: 0, to: bar, choice: ReelExportChoice()).first!.data).notes.filter { $0.on }.count, 1)
    }
    func testTheMasterHoldsOnlyTheOutputsThatAreOn() {                          // Paul 2027-01-02: what you hear is what you export
        let t = tape(note(0, 960, 60, o: 0) + note(0, 480, 60, o: 1) + note(960, 1200, 64, o: 2, channel: 1) + cc(100, 9, o: 0) + cc(100, 7, o: 1))
        func master(_ on: [Bool]) -> [[Int]] { 
            let c = ReelExportChoice(heard: on), ev = reelMaster(t.loopContent(from: 0, to: bar).events, heard: c.heardMask).filter { $0.b0 & 0xF0 != 0xB0 }, file = t.loopFiles(from: 0, to: bar, choice: c).first
            XCTAssertEqual(file.map { decoded($0.data).notes.count } ?? 0, ev.count, "the file holds just that"); return ev.map { [Int(($0.beat * 960).rounded()), Int($0.b0 & 15), Int($0.b1), $0.b0 & 0xF0 == 0x90 ? 1 : 0] } }
        func has(_ on: [Bool], _ o: [Int]) { XCTAssertEqual(Set(master(on)), Set(o.flatMap { [[[0, 0, 60, 1], [960, 0, 60, 0]], [[0, 1, 60, 1], [480, 1, 60, 0]], [[960, 1, 64, 1], [1200, 1, 64, 0]]][$0] }), "\(on)"); XCTAssertEqual(master(on).count, 2 * o.count) }
        has([true, true, true, true], [0, 1, 2]); has([false, true, true, true], [1, 2]); has([true, false, true, true], [0, 2]); has([true, true, false, true], [0, 1]); has([false, false, true, false], [2]); has([false, false, false, true], [])
        let ev = t.loopContent(from: 0, to: bar).events; XCTAssertEqual(reelMaster(ev, heard: 0x0F), ev.filter { $0.cable == 0 }); XCTAssertEqual(Set(reelMaster(ev, heard: 0b0110).filter { $0.b0 & 0xF0 == 0xB0 }.map { $0.b0 & 15 }), [1], "nor the controllers of a channel nothing is heard on")
        XCTAssertEqual(ev.filter { $0.cable == 0 && $0.b0 & 0xF0 == 0x90 }.map { $0.outputs }, [1, 2, 4], "two outputs on one channel are told apart by when they struck")
    }
    func testExportsNumberIsTheNumberOfFilesWritten() {                        // REEL PAGE §4.3, test 8: every choice of toggles, whichever outputs have notes in the window
        for playing in 0..<16 {
            func bits(_ n: Int) -> [Bool] { (0..<4).map { (n >> $0) & 1 == 1 } }
            var events: [TapeEvent] = []
            for o in 0..<4 { events += bits(playing)[o] ? note(bar + 100 * o, bar + 900, 60, o: o) : note(100, 200, 60, o: o) }
            let t = tape(events), sounding = t.loopContent(from: bar, to: 2 * bar).sounding
            XCTAssertEqual(sounding, bits(playing))
            for on in 0..<32 {
                let c = ReelExportChoice(master: on & 16 != 0, outputs: bits(on)), files = t.loopFiles(from: bar, to: 2 * bar, choice: c), shown = c.files(sounding: sounding).count
                let want = playing == 0 ? 0 : (c.master ? 1 : 0) + bits(on & playing).filter { $0 }.count
                XCTAssertEqual(files.count, shown, "toggles \(on), playing \(playing)"); XCTAssertEqual(shown, want, "the master, and each output that is on and has notes")
                XCTAssertEqual(Set(files.map { $0.label }).count, files.count); XCTAssertEqual(ReelExportChoice(ReelPageModel().remembered(c)), c, "and remembered as they are")
            }
        }
    }
    func testAnEmptyLoopMakesNoFile() { XCTAssertEqual(tape(note(0, 100)).loopFiles(from: bar, to: 2 * bar, choice: ReelExportChoice(master: true, outputs: [true, true, true, true])).count, 0) }
    func testTheTempoIsTheOneTheLoopWasPlayedAtEvenIfItChangedOnItsFirstBarLine() {
        let t = tape([.tempo(tick: 0, bpm: 120)] + note(0, 100) + [.tempo(tick: UInt32(bar + 20), bpm: 140)] + note(bar + 100, bar + 200))        // filed a window after the bar line
        func bpm(_ lo: Int) -> Double { let d = Array(t.loopFiles(from: lo, to: lo + bar, choice: ReelExportChoice()).first!.data), i = d.indices.first { d[$0] == 0xFF && d[$0 + 1] == 0x51 }!; return 60_000_000 / Double(Int(d[i + 3]) << 16 | Int(d[i + 4]) << 8 | Int(d[i + 5])) }
        XCTAssertEqual(bpm(0), 120, accuracy: 0.01); XCTAssertEqual(bpm(bar), 140, accuracy: 0.01)
    }
    func testAFileHasTheTempoItsFirstNoteWasPlayedAt() {                                   // review 2026-12-24, 5: a run that begins in mid-bar files its tempo there, and the file said what the run before it had been played at
        let t = tape([.segment(tick: 0, starting: true), .tempo(tick: 0, bpm: 120)] + note(100, 200) + [.segment(tick: 7584, starting: false), .segment(tick: UInt32(2 * bar + 1440), starting: true, shiftBars: -3), .tempo(tick: UInt32(2 * bar + 1440), bpm: 90)] + note(2 * bar + 1500, 2 * bar + 1700) + note(3 * bar, 3 * bar + 9))
        func bpm(_ lo: Int) -> Double { let d = Array(t.loopFiles(from: lo, to: lo + bar, choice: ReelExportChoice()).first!.data), i = d.indices.first { d[$0] == 0xFF && d[$0 + 1] == 0x51 }!; return 60_000_000 / Double(Int(d[i + 3]) << 16 | Int(d[i + 4]) << 8 | Int(d[i + 5])) }
        XCTAssertEqual(bpm(0), 120, accuracy: 0.01); XCTAssertEqual(bpm(2 * bar), 90, accuracy: 0.01); XCTAssertEqual(bpm(3 * bar), 90, accuracy: 0.01)
    }
    func testTheTimeSignatureIsStatedUnlessItIsFourFour() {
        XCTAssertNil(MidiFile.signature(barBeats: 4)); XCTAssertNil(MidiFile.signature(barBeats: 0)); XCTAssertNil(MidiFile.signature(barBeats: 4.0 / 3))
        for (beats, want) in [(3.0, [3, 4]), (3.5, [7, 8]), (5.0, [5, 4]), (1.25, [5, 16]), (2.0, [2, 4])] { let s = MidiFile.signature(barBeats: beats)!; XCTAssertEqual([s.beats, s.unit], want) }
        let t = tape(note(0, 100)), three = Array(t.loopFiles(from: 0, to: 2880, barBeats: 3, choice: ReelExportChoice()).first!.data), four = Array(t.loopFiles(from: 0, to: bar, choice: ReelExportChoice()).first!.data)
        XCTAssertTrue(three.indices.dropLast(8).contains { Array(three[$0..<$0 + 5]) == [0xFF, 0x58, 0x04, 3, 2] }); XCTAssertFalse(four.indices.dropLast(2).contains { four[$0] == 0xFF && four[$0 + 1] == 0x58 })
        XCTAssertEqual(decoded(Data(three)).loopBeats, 3)
    }

    // MARK: §1.7 what FOLLOW is handed (REEL PAGE §2)

    /// Notes of every length, some longer than is looked back for, some with no end, and controllers, on four outputs and ALL.
    private func anyTape(_ rng: inout SeededRNG, bars: Int, from first: Int = 0) -> SessionTape {
        var evs: [TapeEvent] = [.segment(tick: UInt32(first * bar), starting: true, opensSession: first > 0)]
        for o in 0..<4 { for key in 0..<3 { var t = first * bar + Int.random(in: 0...2000, using: &rng); while t < (first + bars) * bar {
            let len = [0, 1, 40, 480, 3000, 30_000, 140_000].randomElement(using: &rng)!
            evs += note(t, t + len < (first + bars) * bar && (Bool.random(using: &rng) || len < 3000) ? t + len : nil, UInt8(50 + key), o: o); t += len + 1 + Int.random(in: 0...6000, using: &rng)
        } } }
        for _ in 0..<bars * 2 { evs += cc(first * bar + Int.random(in: 0..<(bars * bar), using: &rng), UInt8.random(in: 0...127, using: &rng), o: Int.random(in: 0...3, using: &rng)) }
        if first > 0 { evs += note(first * bar - 5000, first * bar - 100, 99) + [.segment(tick: UInt32(first * bar - 50), starting: false)] + cc(first * bar - 9000, 11) }
        return tape(evs.enumerated().sorted { ($0.element.tick, $0.offset) < ($1.element.tick, $1.offset) }.map { $0.element })
    }
    /// What one list has and the other has not, or where their order parts.
    private func differs(_ a: [String], _ b: [String]) -> String {
        let more = a.filter { !Set(b).contains($0) }.prefix(6), less = b.filter { !Set(a).contains($0) }.prefix(6)
        return "\(a.count) against \(b.count); only in the first \(more), only in the second \(less), part at \(zip(a, b).enumerated().first { $0.element.0 != $0.element.1 }.map { "\($0.offset): \($0.element)" } ?? "the end")"
    }
    private func text(_ e: ReelLooper.Ev) -> String { "\(Int((e.beat * 960).rounded())) \(e.cable) \(String(e.b0, radix: 16)) \(e.b1) \(e.b2)" }

    func testFollowIsHandedTheSessionNoteForNote() {                           // whatever part of it is read: the same as one loop of the whole session, except where the reading stops
        for seed in 0..<120 {
            var rng = SeededRNG(seed: UInt64(seed) &* 0x2545_F491_4F6C_DD1D | 1)
            let bars = Int.random(in: 1...70, using: &rng), first = [0, 0, 9].randomElement(using: &rng)!, t = anyTape(&rng, bars: bars, from: first), whole = t.loopContent(from: first * bar, to: (first + bars) * bar).events
            for _ in 0..<6 {
                let page = Int.random(in: 0..<bars, using: &rng) * bar, reach = [1, 2, 9, 32, 64].randomElement(using: &rng)! * bar, all = bars * bar
                let f = t.followContent(first: first * bar, last: first * bar + all, page: first * bar + page, reach: reach), a = page - ReelLoopRules.leadTicks, b = page + reach
                func read(_ e: ReelLooper.Ev) -> Bool {
                    let x = Int((e.beat * 960).rounded())
                    return b - a >= all || (x == all ? a < 0 || b >= all : (-1...1).contains { x + $0 * all >= a && x + $0 * all < b })      // (what ends ON the session's end is read with that end, not with its beginning)
                }
                let end = t.endTick() - first * bar                         // (what is still down where the tape ends is let go there; from further back than was read, by the seam that follows)
                func counts(_ e: ReelLooper.Ev) -> Bool { read(e) && !(e.b0 & 0xF0 == 0x80 && Int((e.beat * 960).rounded()) == end) && !(e.beat == 0 && e.b0 & 0xF0 == 0xB0 && first > 0) }      // (nor where the controllers stand as it starts: a loop has that among its events, FOLLOW apart)
                let want = whole.filter(counts).map(text), known = Set(want), struck = Set(want.filter { $0.contains(" 9") })
                // (a note-off on the very tick its key is struck, that no note in the session has: in case one from further back than was read is still down. `ReelWire` drops it if not)
                let got = f.stream.filter(counts).filter { e in var on = e; on.b0 |= 0x10; on.b2 = 90; return known.contains(text(e)) || e.b0 & 0xF0 != 0x80 || !struck.contains(text(on)) }.map(text)
                if got != want { XCTFail("seed \(seed): \(bars) bars from \(first), the window at \(page / bar), \(reach / bar) read: \(differs(got, want))"); return }
                XCTAssertTrue(zip(f.stream, f.stream.dropFirst()).allSatisfy { $0.beat <= $1.beat }); XCTAssertTrue(f.entry.allSatisfy { abs($0.beat * 960 - Double(page)) < 0.5 })
            }
        }
    }
    func testFollowBeginsWithWhatALoopThereBeginsWith() {                      // §8.7: what is heard of a window is what its file holds
        for seed in 0..<120 {
            var rng = SeededRNG(seed: UInt64(seed) &* 0x9FB2_1C65_1E98_DF25 | 1)
            let bars = Int.random(in: 2...40, using: &rng), t = anyTape(&rng, bars: bars)
            for _ in 0..<8 {
                let page = Int.random(in: 0..<bars, using: &rng), n = Int.random(in: 1...8, using: &rng), lo = page * bar, hi = min(bars, page + n) * bar
                func ons(_ e: [ReelLooper.Ev], from: Int) -> [String] { e.filter { $0.b0 & 0xF0 == 0x90 }.map { var x = $0; x.beat += Double(from) / 960; return text(x) }.sorted() }
                let loop = t.loopContent(from: lo, to: hi).events, f = t.followContent(first: 0, last: bars * bar, page: lo, reach: n * bar + ReelLoopRules.followTicks)
                let got = ons(f.entry + f.stream.filter { $0.beat * 960 >= Double(lo) - 0.5 && $0.beat * 960 < Double(hi) - 0.5 }, from: 0), want = ons(loop, from: lo)
                if got != want { XCTFail("seed \(seed) bars \(page + 1)+\(n) of \(bars): \(differs(got, want))"); return }
                let set = Set(f.entry.filter { $0.b0 & 0xF0 == 0xB0 }.map { "\($0.cable) \($0.b0) \($0.b1) \($0.b2)" }); for e in loop where e.beat == 0 && e.b0 & 0xF0 == 0xB0 && !f.stream.contains(where: { $0.cable == e.cable && $0.b0 == e.b0 && abs($0.beat * 960 - Double(lo)) < 0.5 }) { XCTAssertTrue(set.contains("\(e.cable) \(e.b0) \(e.b1) \(e.b2)"), "seed \(seed): the filter stands where the loop has it") }
                if testRun?.failureCount ?? 0 > 0 { return }
            }
        }
    }
    func testOneKeyStruckTwiceJustBeforeTheWindowIsStruckOnceInIt() {                      // review 2026-12-24, audio 10: FOLLOW struck both, and the end of the first cut the second to a tick or two
        for (a, b) in [(note(2 * bar - 38, 2 * bar - 12, 36, early: true), note(2 * bar - 12, 2 * bar + 900, 36, early: true)), (note(2 * bar - 400, 2 * bar - 100, 36, early: true), note(2 * bar - 100, 2 * bar + 900, 36)), (note(2 * bar - 38, 2 * bar - 12, 36, early: true), note(2 * bar - 12, 2 * bar - 5, 36))] {
            let t = tape(a + b), loop = t.loopContent(from: 2 * bar, to: 3 * bar).events, f = t.followContent(first: 0, last: 4 * bar, page: 2 * bar, reach: bar)
            func ticks(_ e: [ReelLooper.Ev], _ kind: UInt8, _ by: Double) -> [Int] { e.filter { $0.cable == 1 && $0.b0 & 0xF0 == kind && $0.beat >= by }.map { Int((($0.beat - by) * 960).rounded()) } }
            XCTAssertEqual(ticks(f.entry, 0x90, 8), ticks(loop, 0x90, 0), "as many strikes as in the loop"); if let end = ticks(loop, 0x80, 0).first { XCTAssertEqual(ticks(f.stream, 0x80, 8).first ?? 0, end, accuracy: 12, "and the end of it is the first there is") }
        }
    }
    func testFollowCostsTheSameHoweverLongTheSessionIs() {
        var rng = SeededRNG(seed: 5); let t = anyTape(&rng, bars: 400)
        let f = t.followContent(first: 0, last: 400 * bar, page: 200 * bar, reach: 8 * bar + ReelLoopRules.followTicks), all = t.loopContent(from: 0, to: 400 * bar)
        XCTAssertLessThan(f.stream.count * 6, all.events.count); XCTAssertEqual(t.followContent(first: 0, last: 400 * bar, page: 400 * bar, reach: bar), ReelFollowContent(), "no window, nothing")
    }

    // MARK: everything at once

    func testAnyTapeAnyLoopIsWellFormedAndLoopsLaidEndToEndLoseNothing() {
        for seed in 0..<120 {
            var rng = SeededRNG(seed: UInt64(seed) &* 0x9E37_79B9 | 1)
            var evs: [TapeEvent] = [.segment(tick: 0, starting: true)], onsets: [Int: Int] = [:]
            for o in 0..<4 { for key in 0..<3 { var t = Int.random(in: 0...2000, using: &rng); while t < 20 * bar {
                let len = [0, 1, 40, 480, 3000, 30_000].randomElement(using: &rng)!
                evs += note(t, Bool.random(using: &rng) || len < 3000 ? t + len : nil, UInt8(50 + key), o: o); onsets[t / bar, default: 0] += 1
                t += len + 1 + Int.random(in: 0...6000, using: &rng)
            } } }
            for _ in 0..<30 { evs += cc(Int.random(in: 0...(20 * bar), using: &rng), UInt8.random(in: 0...127, using: &rng), o: Int.random(in: 0...3, using: &rng)) }
            let t = tape(evs.enumerated().sorted { ($0.element.tick, $0.offset) < ($1.element.tick, $1.offset) }.map { $0.element })
            for _ in 0..<12 {
                let a = Int.random(in: 0...18, using: &rng), n = Int.random(in: 1...8, using: &rng)
                assertWellFormed(t.loopContent(from: a * bar, to: (a + n) * bar), "seed \(seed) bars \(a)+\(n)")
            }
            for b in 0..<20 {
                let c = t.loopContent(from: b * bar, to: (b + 1) * bar)
                XCTAssertGreaterThanOrEqual(c.notes.count, onsets[b] ?? 0, "seed \(seed): every note struck in bar \(b) is in its loop"); if c.notes.count < onsets[b] ?? 0 { return }
            }
        }
    }
}
