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
        XCTAssertEqual(spans(c), [[3000, 3840]]); assertWellFormed(c, "held past the end"); XCTAssertFalse(c.notes[0].ringing)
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
    func testANoteStillSoundingWhereTheTapeIsBeingRecordedSaysSo() {
        let t = tape(note(1000, nil))
        let c = t.loopContent(from: 0, to: bar, head: 2000)
        XCTAssertEqual(spans(c), [[1000, 2000]]); XCTAssertTrue(c.notes[0].ringing); assertWellFormed(c, "ringing")
        XCTAssertFalse(t.loopContent(from: 0, to: bar, head: 9000).notes[0].ringing); XCTAssertEqual(spans(t.loopContent(from: 0, to: bar, head: 9000)), [[1000, 3840]])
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
    func testTheRecorderMarksOnlyHitsThatCrossTheirBarLine() {
        let t = SessionTape(chunkEvents: 256, poolSize: 16), rec = TapeRecorder(writer: t.writer), bps = 120.0 / 60 / 48_000
        func at(_ beat: Double, meant: Double, key: UInt8) { rec.record(sampleTime: Int64((beat / bps).rounded()), cable: 1, 0x90, key, 90, lane: 0, onset: meant) }
        for b in [3.5, 3.7, 3.9] { rec.beginWindow(playing: true, beatPos: b, windowBeats: 0.2, tempo: 120, cycleBeats: 16, sampleStart: Int64((b / bps).rounded()), beatsPerSample: bps) }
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
        func window(_ beat: Double, playing: Bool = true) -> TapeRecorder.RunStart { rec.beginWindow(playing: playing, beatPos: beat, windowBeats: 0.1, tempo: 120, cycleBeats: 16, sampleStart: Int64((beat / bps).rounded()), beatsPerSample: bps) }
        _ = window(0); rec.record(sampleTime: 0, cable: 1, 0x90, 60, 90, lane: 0); _ = window(0.1)
        rec.endRun(); XCTAssertEqual(window(0.2), .resumed, "the same run of the host's"); rec.record(sampleTime: Int64(0.25 / bps), cable: 1, 0x90, 62, 90, lane: 0)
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
        let t = tape((0..<96).flatMap { cc($0 * 10, UInt8($0)) } + cc(5000, 95) + cc(9000, 7)); t.drain()
        XCTAssertEqual(t.controllers[(1 << 4) << 7 | 74]?.map { [Int($0.beat), Int($0.value)] }, [[0, 95], [9, 7]], "a ramp keeps its last value of each beat; an unchanged value adds nothing")
    }

    func testALoopReadWhileItFillsIsTheSameAsOneReadAtTheEnd() {                           // the stretch before a loop is walked once and kept: what is kept must not be read too early, nor go stale
        var rng = SeededRNG(seed: 77)
        for _ in 0..<40 {
            var evs: [TapeEvent] = [.segment(tick: 0, starting: true)]
            for o in 0..<2 { for key in 0..<3 { var t = Int.random(in: 0...900, using: &rng); while t < 6 * bar { let n = [40, 900, 5000, 9000].randomElement(using: &rng)!; evs += note(t, t + n, UInt8(50 + key), o: o, early: false); t += n + Int.random(in: 1...3000, using: &rng) } } }
            evs += (0..<20).flatMap { _ in cc(Int.random(in: 0...(6 * bar), using: &rng), UInt8.random(in: 0...127, using: &rng)) }
            let all = evs.enumerated().sorted { ($0.element.tick, $0.offset) < ($1.element.tick, $1.offset) }.map { $0.element }
            let filling = SessionTape(chunkEvents: 64, poolSize: 256), done = tape(all)
            for (i, e) in all.enumerated() { filling.writer.append(e); if i % 9 == 0 { _ = filling.loopContent(from: 2 * bar, to: 4 * bar) }; if i % 31 == 0 { _ = filling.loopContent(from: 3 * bar, to: 4 * bar) } }
            for (a, b) in [(2, 4), (3, 4), (2, 6), (2, 3), (1, 5)] { XCTAssertEqual(filling.loopContent(from: a * bar, to: b * bar), done.loopContent(from: a * bar, to: b * bar), "bars \(a + 1)–\(b)") }
        }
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
    func testAnEmptyLoopMakesNoFile() { XCTAssertEqual(tape(note(0, 100)).loopFiles(from: bar, to: 2 * bar, choice: ReelExportChoice(master: true, outputs: [true, true, true, true])).count, 0) }
    func testTheTempoIsTheOneTheLoopWasPlayedAtEvenIfItChangedOnItsFirstBarLine() {
        let t = tape([.tempo(tick: 0, bpm: 120)] + note(0, 100) + [.tempo(tick: UInt32(bar + 20), bpm: 140)] + note(bar + 100, bar + 200))        // filed a window after the bar line
        func bpm(_ lo: Int) -> Double { let d = Array(t.loopFiles(from: lo, to: lo + bar, choice: ReelExportChoice()).first!.data), i = d.indices.first { d[$0] == 0xFF && d[$0 + 1] == 0x51 }!; return 60_000_000 / Double(Int(d[i + 3]) << 16 | Int(d[i + 4]) << 8 | Int(d[i + 5])) }
        XCTAssertEqual(bpm(0), 120, accuracy: 0.01); XCTAssertEqual(bpm(bar), 140, accuracy: 0.01)
    }
    func testTheTimeSignatureIsStatedUnlessItIsFourFour() {
        XCTAssertNil(MidiFile.signature(barBeats: 4)); XCTAssertNil(MidiFile.signature(barBeats: 0)); XCTAssertNil(MidiFile.signature(barBeats: 4.0 / 3))
        for (beats, want) in [(3.0, [3, 4]), (3.5, [7, 8]), (5.0, [5, 4]), (1.25, [5, 16]), (2.0, [2, 4])] { let s = MidiFile.signature(barBeats: beats)!; XCTAssertEqual([s.beats, s.unit], want) }
        let t = tape(note(0, 100)), three = Array(t.loopFiles(from: 0, to: 2880, barBeats: 3, choice: ReelExportChoice()).first!.data), four = Array(t.loopFiles(from: 0, to: bar, choice: ReelExportChoice()).first!.data)
        XCTAssertTrue(three.indices.dropLast(8).contains { Array(three[$0..<$0 + 5]) == [0xFF, 0x58, 0x04, 3, 2] }); XCTAssertFalse(four.indices.dropLast(2).contains { four[$0] == 0xFF && four[$0 + 1] == 0x58 })
        XCTAssertEqual(decoded(Data(three)).loopBeats, 3)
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
