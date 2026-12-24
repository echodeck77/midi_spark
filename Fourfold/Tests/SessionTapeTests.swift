//  SessionTapeTests.swift — REEL PHASE 1a: the whole-session recorder's store (Fourfold/Engine/SessionTape.swift).
//  The store alone: records, chunk hand-off, drops when the pool runs dry, range queries, the pass index and the tempo map, and a real two-thread run.

import XCTest

extension TapeRecorder {
    /// `follow` and `beginWindow` in one, for a test with no loop player between them.
    @discardableResult
    func window(playing: Bool = true, beatPos: Double, windowBeats: Double, tempo: Double = 120, cycleBeats: Double = 4, sampleStart: Int64, beatsPerSample: Double, barBeats: Double = 4, hearing: ReelHearing = ReelHearing()) -> RunStart {
        let run = follow(playing: playing, beatPos: beatPos, windowBeats: windowBeats, barBeats: barBeats)
        beginWindow(run, playing: playing, beatPos: beatPos, windowBeats: windowBeats, tempo: tempo, cycleBeats: cycleBeats, sampleStart: sampleStart, beatsPerSample: beatsPerSample, barBeats: barBeats, hearing: hearing)
        return run
    }
}

final class SessionTapeTests: XCTestCase {

    // MARK: the 8-byte record

    func testEventIsEightBytes() {
        XCTAssertEqual(MemoryLayout<TapeEvent>.size, 8)
        XCTAssertEqual(MemoryLayout<TapeEvent>.stride, 8)
    }

    func testNoteRoundTripsEveryField() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<2000 {
            let tick = UInt32.random(in: 0...UInt32.max, using: &rng)
            let on = Bool.random(using: &rng)
            let note = UInt8.random(in: 0...127, using: &rng)
            let vel = UInt8.random(in: 1...127, using: &rng)
            let cab = Int.random(in: 0...4, using: &rng)
            let lane: Int? = Bool.random(using: &rng) ? Int.random(in: 0...3, using: &rng) : nil
            let ch = UInt8.random(in: 0...15, using: &rng)
            let e = TapeEvent.note(tick: tick, on: on, note: note, vel: vel, cable: cab, lane: lane, channel: ch)
            XCTAssertEqual(e.kind, .note)
            XCTAssertEqual(e.tick, tick)
            XCTAssertEqual(e.isOn, on)
            XCTAssertEqual(e.note, note)
            XCTAssertEqual(e.vel, on ? vel : 0, "a note-off carries no velocity")
            XCTAssertEqual(e.cable, cab)
            XCTAssertEqual(e.output, cab >= 1 ? cab - 1 : nil)
            XCTAssertEqual(e.lane, lane)
            XCTAssertEqual(e.channel, ch)
        }
    }

    func testLaneZeroIsNotLaneUnknown() {
        let a = TapeEvent.note(tick: 0, on: true, note: 60, vel: 100, cable: 1, lane: 0, channel: 0)
        let b = TapeEvent.note(tick: 0, on: true, note: 60, vel: 100, cable: 1, lane: nil, channel: 0)
        XCTAssertEqual(a.lane, 0)
        XCTAssertNil(b.lane)
    }

    func testNoteOnVelocityIsNeverZero() {
        XCTAssertEqual(TapeEvent.note(tick: 0, on: true, note: 60, vel: 0, cable: 1, lane: nil, channel: 0).vel, 1, "velocity 0 would read back as a note-off")
    }

    func testOutOfRangeFieldsAreClamped() {
        let e = TapeEvent.note(tick: 5, on: true, note: 200, vel: 255, cable: 9, lane: 7, channel: 31)
        XCTAssertEqual(e.note, 200 & 0x7F)
        XCTAssertEqual(e.cable, 4)
        XCTAssertEqual(e.lane, 3)
        XCTAssertEqual(e.channel, 15)
    }

    func testTempoRoundTripsToAHundredth() {
        for bpm in [20.0, 59.99, 90, 120, 120.5, 133.33, 299, 480.25, 655.0] {
            XCTAssertEqual(TapeEvent.tempo(tick: 7, bpm: bpm).bpm, bpm, accuracy: 0.005)
            XCTAssertEqual(TapeEvent.tempo(tick: 7, bpm: bpm).kind, .tempo)
        }
        XCTAssertEqual(TapeEvent.tempo(tick: 0, bpm: 100_000).bpm, 655.35, accuracy: 0.005, "clamped, not wrapped")
        XCTAssertEqual(TapeEvent.tempo(tick: 0, bpm: 0).bpm, 0.01, accuracy: 0.005, "never zero")
    }

    func testPassAndSegmentRoundTrip() {
        let p = TapeEvent.pass(tick: 3840, cycleTicks: 7680)
        XCTAssertEqual(p.kind, .pass)
        XCTAssertEqual(p.cycleTicks, 7680)
        XCTAssertEqual(p.tick, 3840)
        XCTAssertTrue(TapeEvent.segment(tick: 1, starting: true).isSegmentStart)
        XCTAssertFalse(TapeEvent.segment(tick: 1, starting: false).isSegmentStart)
        XCTAssertEqual(TapeEvent.segment(tick: 1, starting: true).kind, .segment)
    }

    // MARK: the ring of chunk pointers

    func testChunkRingIsFifoAndBounded() {
        let ring = TapeChunkRing(capacity: 4)
        let ps = (0..<5).map { _ in UnsafeMutablePointer<TapeEvent>.allocate(capacity: 1) }
        defer { ps.forEach { $0.deallocate() } }
        XCTAssertNil(ring.pop())
        for i in 0..<4 { XCTAssertTrue(ring.push(ps[i])) }
        XCTAssertFalse(ring.push(ps[4]), "full")
        XCTAssertEqual(ring.count, 4)
        for i in 0..<4 { XCTAssertEqual(ring.pop(), ps[i]) }
        XCTAssertNil(ring.pop())
        XCTAssertTrue(ring.push(ps[4]), "room again")
        XCTAssertEqual(ring.pop(), ps[4])
    }

    // MARK: appending and draining

    private func note(_ i: Int, tick: Int? = nil) -> TapeEvent {
        .note(tick: UInt32(tick ?? i), on: i % 2 == 0, note: UInt8(i % 100 + 20), vel: UInt8(i % 100 + 20), cable: i % 5, lane: i % 3 == 0 ? nil : i % 4, channel: UInt8(i % 16))
    }

    func testEventsComeBackInOrderAcrossManyChunks() {
        let tape = SessionTape(chunkEvents: 8, poolSize: 3)
        var sent: [TapeEvent] = []
        for i in 0..<200 {
            let e = note(i); sent.append(e); tape.writer.append(e)
            if i % 17 == 0 { tape.drain() }       // the UI polls now and then
        }
        let got = tape.events(from: 0, to: Int.max)
        XCTAssertEqual(got, sent)
        XCTAssertEqual(tape.eventCount, 200)
        XCTAssertEqual(tape.droppedEvents, 0)
    }

    func testReadingWithoutDrainingStillSeesTheOpenChunk() {
        let tape = SessionTape(chunkEvents: 16, poolSize: 2)
        for i in 0..<5 { tape.writer.append(note(i)) }
        XCTAssertEqual(tape.eventCount, 5)
        XCTAssertEqual(tape.events(from: 0, to: 100).count, 5)
    }

    func testExactlyFullChunkIsReadable() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 2)
        for i in 0..<4 { tape.writer.append(note(i)) }
        XCTAssertEqual(tape.events(from: 0, to: 100).map { Int($0.tick) }, [0, 1, 2, 3])
        tape.writer.append(note(4))
        XCTAssertEqual(tape.events(from: 0, to: 100).map { Int($0.tick) }, [0, 1, 2, 3, 4])
    }

    func testEmptyTape() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 2)
        XCTAssertEqual(tape.eventCount, 0)
        XCTAssertEqual(tape.events(from: 0, to: Int.max), [])
        XCTAssertEqual(tape.passes(), [])
        XCTAssertEqual(tape.endTick(), 0)
        XCTAssertEqual(tape.bpm(at: 0), 120)
    }

    // MARK: the pool running dry

    func testPoolExhaustionDropsAndCountsInsteadOfWaiting() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 2)      // 1 open chunk + 2 spare = 12 events before anyone drains
        for i in 0..<20 { tape.writer.append(note(i)) }
        XCTAssertEqual(tape.eventCount, 12)
        XCTAssertEqual(tape.droppedEvents, 8)
        XCTAssertEqual(tape.events(from: 0, to: 100).map { Int($0.tick) }, Array(0..<12), "what it kept is the first 12, intact and in order")
    }

    func testRecoversAfterTheMainThreadCatchesUp() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 2)
        for i in 0..<20 { tape.writer.append(note(i)) }
        tape.drain()
        for i in 100..<108 { tape.writer.append(note(i)) }      // the refilled pool holds exactly two chunks
        XCTAssertEqual(tape.droppedEvents, 8, "no new drops once the pool is refilled")
        XCTAssertEqual(tape.eventCount, 20)
        tape.writer.append(note(108))
        XCTAssertEqual(tape.droppedEvents, 9, "and dry again after that, until the next drain")
        XCTAssertEqual(tape.events(from: 0, to: 1000).map { Int($0.tick) }, Array(0..<12) + Array(100..<108))
    }

    func testResidentMemoryIsBoundedByPoolPlusSealed() {
        let tape = SessionTape(chunkEvents: 8, poolSize: 3)
        let stride = MemoryLayout<TapeEvent>.stride
        XCTAssertEqual(tape.residentBytes, (1 + 3) * 8 * stride)
        for i in 0..<80 { tape.writer.append(note(i)); if i % 5 == 0 { tape.drain() } }
        tape.drain()
        XCTAssertEqual(tape.eventCount + tape.droppedEvents, 80)
        // every chunk allocated is either sealed, being written, or in the pool
        XCTAssertEqual(tape.residentBytes, (tape.sealedCount + 1 + 3) * 8 * stride)
    }

    // MARK: range queries

    func testRangeIsHalfOpenAndAcrossChunks() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 16)
        for i in 0..<40 { tape.writer.append(note(i, tick: i * 10)) }
        XCTAssertEqual(tape.events(from: 100, to: 130).map { Int($0.tick) }, [100, 110, 120])
        XCTAssertEqual(tape.events(from: 101, to: 131).map { Int($0.tick) }, [110, 120, 130])
        XCTAssertEqual(tape.events(from: 390, to: 10_000).map { Int($0.tick) }, [390])
        XCTAssertEqual(tape.events(from: 5000, to: 6000), [])
        XCTAssertEqual(tape.events(from: 50, to: 50), [])
    }

    func testEventsAreReturnedInTimeOrderEvenWhenAppendedOutOfOrder() {
        // the Router can file a note-off for a window slightly before a note-on it filed after (deferred echoes and ratchets): time order is the query's job
        let tape = SessionTape(chunkEvents: 4, poolSize: 8)
        for t in [100, 50, 120, 60, 55, 130, 10] { tape.writer.append(note(0, tick: t)) }
        XCTAssertEqual(tape.events(from: 0, to: 1000).map { Int($0.tick) }, [10, 50, 55, 60, 100, 120, 130])
        XCTAssertEqual(tape.events(from: 0, to: 100).map { Int($0.tick) }, [10, 50, 55, 60])
    }

    func testSameTickKeepsTheOrderItWasAppended() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 8)
        let a = TapeEvent.note(tick: 500, on: false, note: 60, vel: 0, cable: 1, lane: 0, channel: 0)
        let b = TapeEvent.note(tick: 500, on: true, note: 60, vel: 90, cable: 1, lane: 0, channel: 0)
        tape.writer.append(note(0, tick: 10)); tape.writer.append(a); tape.writer.append(note(1, tick: 20)); tape.writer.append(b); tape.writer.append(note(2, tick: 30))
        let got = tape.events(from: 500, to: 501)
        XCTAssertEqual(got, [a, b], "off then on, as the Router filed them: a re-struck note must not be cut by its own old note-off")
    }

    func testQueryByKind() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 8)
        tape.writer.append(.tempo(tick: 0, bpm: 120))
        tape.writer.append(.pass(tick: 0, cycleTicks: 3840))
        tape.writer.append(note(1, tick: 10))
        tape.writer.append(.segment(tick: 20, starting: false))
        XCTAssertEqual(tape.events(from: 0, to: 100).count, 1, "notes only by default")
        XCTAssertEqual(tape.events(from: 0, to: 100, kinds: [.tempo, .pass, .segment, .note]).count, 4)
        XCTAssertEqual(tape.events(from: 0, to: 100, kinds: [.segment]).first?.isSegmentStart, false)
    }

    func testRangeSkippingNeverLosesAnEventThatIsInRange() {
        // randomised: compare the chunk-skipping query against a plain filter
        var rng = SystemRandomNumberGenerator()
        let tape = SessionTape(chunkEvents: 8, poolSize: 64)
        var all: [(TapeEvent, Int)] = []
        for i in 0..<300 {
            let t = max(0, i * 7 + Int.random(in: -20...20, using: &rng))
            let e = note(i, tick: t); all.append((e, i)); tape.writer.append(e)
            if i % 9 == 0 { tape.drain() }
        }
        for _ in 0..<200 {
            let lo = Int.random(in: 0...2200, using: &rng), hi = lo + Int.random(in: 0...400, using: &rng)
            let want = all.filter { Int($0.0.tick) >= lo && Int($0.0.tick) < hi }.sorted { $0.0.tick != $1.0.tick ? $0.0.tick < $1.0.tick : $0.1 < $1.1 }.map { $0.0 }
            XCTAssertEqual(tape.events(from: lo, to: hi), want)
        }
    }

    // MARK: markers

    func testEndTickIsTheLatestRecord() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 8)
        for t in [10, 500, 300, 20] { tape.writer.append(note(0, tick: t)) }
        XCTAssertEqual(tape.endTick(), 500)
    }

    func testTempoMap() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 8)
        tape.writer.append(.tempo(tick: 0, bpm: 120))
        tape.writer.append(note(0, tick: 5))
        tape.writer.append(.tempo(tick: 1000, bpm: 90))
        tape.writer.append(.tempo(tick: 5000, bpm: 140.25))
        XCTAssertEqual(tape.bpm(at: 0), 120)
        XCTAssertEqual(tape.bpm(at: 999), 120)
        XCTAssertEqual(tape.bpm(at: 1000), 90)
        XCTAssertEqual(tape.bpm(at: 4999), 90)
        XCTAssertEqual(tape.bpm(at: 5000), 140.25, accuracy: 0.005)
        XCTAssertEqual(tape.bpm(at: 1_000_000), 140.25, accuracy: 0.005)
        XCTAssertEqual(tape.tempoChanges.count, 3)
    }

    func testPassIndexAndCompleteness() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 16)
        let cyc = 3840
        tape.writer.append(.pass(tick: 0, cycleTicks: cyc))
        tape.writer.append(note(0, tick: 10))
        tape.writer.append(.pass(tick: UInt32(cyc), cycleTicks: cyc))
        tape.writer.append(.segment(tick: 5000, starting: false))      // the transport stopped inside pass 1
        tape.writer.append(.segment(tick: 5000, starting: true))
        tape.writer.append(.pass(tick: UInt32(2 * cyc), cycleTicks: cyc))
        tape.writer.append(.pass(tick: UInt32(3 * cyc), cycleTicks: cyc))
        let ps = tape.passes()
        XCTAssertEqual(ps.map { $0.number }, [0, 1, 2, 3])
        XCTAssertEqual(ps.map { $0.startTick }, [0, cyc, 2 * cyc, 3 * cyc])
        XCTAssertEqual(ps.map { $0.complete }, [true, false, true, false], "pass 1 was cut by a stop; the newest has no end yet")
        XCTAssertEqual(ps[0].endTick, cyc)
        XCTAssertNil(ps[3].endTick)
    }

    func testAPassThatEndsShortIsNotComplete() {
        let tape = SessionTape(chunkEvents: 8, poolSize: 4)
        tape.writer.append(.pass(tick: 0, cycleTicks: 3840))
        tape.writer.append(.pass(tick: 1000, cycleTicks: 3840))      // a jump or a tempo-sync edge started a new one early
        XCTAssertEqual(tape.passes().map { $0.complete }, [false, false])
    }

    func testSegmentExactlyOnAPassBoundaryDoesNotBreakIt() {
        let tape = SessionTape(chunkEvents: 8, poolSize: 4)
        tape.writer.append(.pass(tick: 0, cycleTicks: 3840))
        tape.writer.append(.segment(tick: 3840, starting: false))
        tape.writer.append(.segment(tick: 3840, starting: true))
        tape.writer.append(.pass(tick: 3840, cycleTicks: 3840))
        XCTAssertEqual(tape.passes().first?.complete, true)
    }

    func testMarkersSurviveChunkBoundaries() {
        let tape = SessionTape(chunkEvents: 3, poolSize: 32)
        for p in 0..<20 {
            tape.writer.append(.pass(tick: UInt32(p * 3840), cycleTicks: 3840))
            tape.writer.append(note(p, tick: p * 3840 + 5))
            tape.writer.append(.tempo(tick: UInt32(p * 3840), bpm: 100 + Double(p)))
            if p % 4 == 0 { tape.drain() }
        }
        let ps = tape.passes()
        XCTAssertEqual(ps.count, 20)
        XCTAssertEqual(ps.dropLast().map { $0.complete }, Array(repeating: true, count: 19))
        XCTAssertEqual(tape.bpm(at: 7 * 3840 + 1), 107, accuracy: 0.005)
        XCTAssertEqual(tape.tempoChanges.count, 20)
    }

    // MARK: two threads

    func testProducerAndConsumerOnTwoThreads() {
        // The render thread appends flat out while the main thread drains, indexes and reads. A reader may fall behind and the writer then
        // drops (and counts) — but nothing it kept may be torn, repeated or reordered, and every append is accounted for.
        let total = 120_000
        let tape = SessionTape(chunkEvents: 64, poolSize: 8)
        let done = DispatchSemaphore(value: 0)
        let producer = Thread {
            for i in 0..<total {
                tape.writer.append(.note(tick: UInt32(i), on: i % 2 == 0, note: UInt8(i % 100 + 20), vel: UInt8(i % 100 + 20), cable: i % 5, lane: nil, channel: UInt8(i % 16)))
                if i % 4096 == 4095 { usleep(200) }       // a render callback's gaps
            }
            done.signal()
        }
        producer.start()
        var reads = 0
        while done.wait(timeout: .now() + .microseconds(300)) == .timedOut {
            tape.drain()
            if reads % 8 == 0 {
                let got = tape.events(from: 0, to: Int.max)
                var last = -1
                for e in got {
                    let i = Int(e.tick)
                    XCTAssertGreaterThan(i, last, "in order, no repeats")
                    last = i
                    XCTAssertEqual(e.note, UInt8(i % 100 + 20) & 0x7F)
                    XCTAssertEqual(e.isOn, i % 2 == 0)
                    XCTAssertEqual(e.cable, i % 5)
                }
            }
            reads += 1
        }
        tape.drain()
        XCTAssertEqual(tape.eventCount + tape.droppedEvents, total, "every append is either kept or counted as dropped")
        let got = tape.events(from: 0, to: Int.max)
        XCTAssertEqual(got.count, tape.eventCount)
        var last = -1
        for e in got {
            let i = Int(e.tick)
            XCTAssertGreaterThan(i, last)
            last = i
            XCTAssertEqual(e.note, UInt8(i % 100 + 20) & 0x7F)
            XCTAssertEqual(e.vel, i % 2 == 0 ? UInt8(i % 100 + 20) & 0x7F : 0)
        }
    }

    // MARK: channel-voice messages

    func testMessagesRoundTripToTheSameWireBytes() {
        let cases: [(UInt8, UInt8, UInt8)] = [(0x90, 60, 100), (0x93, 127, 1), (0x80, 60, 0), (0x8F, 0, 0), (0xB0, 74, 127), (0xB5, 1, 0), (0xE0, 0, 64), (0xE2, 127, 127)]
        for (st, a, b) in cases {
            for cable in 0...4 {
                let e = TapeEvent.message(tick: 9, status: st, d1: a, d2: b, cable: cable, lane: 2)!
                XCTAssertEqual(e.wire.status, st); XCTAssertEqual(e.wire.d1, a); XCTAssertEqual(e.wire.d2, b)
                XCTAssertEqual(e.cable, cable); XCTAssertEqual(e.lane, 2); XCTAssertEqual(e.channel, st & 0x0F)
            }
        }
    }
    func testNoteOnWithVelocityZeroIsANoteOff() {
        let e = TapeEvent.message(tick: 1, status: 0x91, d1: 60, d2: 0, cable: 1, lane: nil)!
        XCTAssertFalse(e.isOn); XCTAssertEqual(e.kind, .note); XCTAssertEqual(e.wire.status, 0x81); XCTAssertEqual(e.wire.d2, 0)
    }
    func testControlMessagesAreControlNotNotes() {
        XCTAssertEqual(TapeEvent.message(tick: 1, status: 0xB0, d1: 74, d2: 9, cable: 0, lane: nil)?.kind, .control)
        XCTAssertEqual(TapeEvent.message(tick: 1, status: 0xE0, d1: 0, d2: 64, cable: 0, lane: nil)?.isPitchBend, true)
        XCTAssertNil(TapeEvent.message(tick: 1, status: 0xC0, d1: 5, d2: 0, cable: 0, lane: nil), "program change is not something the engine sends, and not something the tape keeps")
        XCTAssertNil(TapeEvent.message(tick: 1, status: 0xF8, d1: 0, d2: 0, cable: 0, lane: nil))
    }

    // MARK: the recorder (session clock)

    private func recorder(chunk: Int = 256, pool: Int = 16) -> (SessionTape, TapeRecorder) {
        let t = SessionTape(chunkEvents: chunk, poolSize: pool)
        return (t, TapeRecorder(writer: t.writer))
    }
    /// 120 BPM at 48 kHz: 24 000 samples a beat. A 512-frame window = 0.021333 beats.
    private let bps = 120.0 / 60.0 / 48_000.0
    @discardableResult
    private func window(_ r: TapeRecorder, playing: Bool = true, beat: Double, frames: Int = 512, tempo: Double = 120, cycle: Double = 4, bar: Double = 4, hearing: ReelHearing = ReelHearing()) -> TapeRecorder.RunStart {
        r.window(playing: playing, beatPos: beat, windowBeats: Double(frames) * bps, tempo: tempo, cycleBeats: cycle, sampleStart: Int64((beat / bps).rounded()), beatsPerSample: bps, barBeats: bar, hearing: hearing)
    }
    /// Play from host beat `a` to (about) `b` in 512-frame windows; returns where the last window ended.
    @discardableResult
    private func play(_ r: TapeRecorder, from a: Double, to b: Double, bar: Double = 4) -> Double { var t = a; while t < b { window(r, beat: t, bar: bar); t += 512 * bps }; return t }
    private func note(_ r: TapeRecorder, atBeat b: Double, on: Bool = true, cable: UInt8 = 1, key: UInt8 = 60, lane: Int = -1) {
        r.record(sampleTime: Int64((b / bps).rounded()), cable: cable, on ? 0x90 : 0x80, key, on ? 100 : 0, lane: lane)
    }

    func testRecorderFilesAStartSegmentTempoAndPassMarker() {
        let (tape, rec) = recorder()
        window(rec, beat: 0)
        let all = tape.events(from: 0, to: 10, kinds: [.segment, .tempo, .pass])
        XCTAssertEqual(all.map { $0.kind }, [.segment, .tempo, .pass])
        XCTAssertTrue(all[0].isSegmentStart)
        XCTAssertEqual(all[1].bpm, 120, accuracy: 0.005)
        XCTAssertEqual(all[2].cycleTicks, 3840)
    }
    func testRecorderMapsBeatsToTicks() {
        let (tape, rec) = recorder()
        window(rec, beat: 0)
        note(rec, atBeat: 0.0)
        note(rec, atBeat: 0.01)
        let n = tape.events(from: 0, to: 100).map { Int($0.tick) }
        XCTAssertEqual(n, [0, 10], "960 ticks a beat")
    }
    func testNothingIsRecordedWhileTheTransportIsStopped() {
        let (tape, rec) = recorder()
        window(rec, playing: false, beat: 0)
        note(rec, atBeat: 0.0)
        XCTAssertEqual(tape.eventCount, 0)
    }
    func testASecondRunStartsOnTheNextBarAfterTheFirst() {
        let (tape, rec) = recorder()
        var beat = 0.0
        let wb = 512 * bps
        for _ in 0..<94 { window(rec, beat: beat); beat += wb }           // ≈ 2 beats
        let ended = Int((beat * 960).rounded())
        window(rec, playing: false, beat: beat)                               // stop
        window(rec, beat: 40)                                                 // play again somewhere else on the host's timeline: bar 11
        note(rec, atBeat: 40)
        let segs = tape.events(from: 0, to: Int.max, kinds: [.segment])
        XCTAssertEqual(segs.map { $0.isSegmentStart }, [true, false, true])
        XCTAssertEqual(Int(segs[1].tick), ended, accuracy: 1)
        XCTAssertEqual(Int(segs[2].tick), 3840, "stopped half way through bar 1: the new run's bar line is the tape's next bar line, however long the stop was")
        XCTAssertEqual(Int(tape.events(from: 0, to: Int.max).last!.tick), 3840, "the new run's first note is at its start")
    }
    func testABeatJumpClosesTheRunAndOpensANewOne() {
        let (tape, rec) = recorder()
        var beat = 0.0
        let wb = 512 * bps
        for _ in 0..<10 { window(rec, beat: beat); beat += wb }
        window(rec, beat: 1.0)                                                // a locate back to bar 1 beat 2 — nothing like the next window
        XCTAssertEqual(tape.events(from: 0, to: Int.max, kinds: [.segment]).map { $0.isSegmentStart }, [true, false, true])
    }
    func testContinuousWindowsMakeOneRun() {
        let (tape, rec) = recorder()
        var beat = 3.0
        let wb = 512 * bps
        for _ in 0..<500 { window(rec, beat: beat); beat += wb }
        XCTAssertEqual(tape.events(from: 0, to: Int.max, kinds: [.segment]).count, 1)
    }
    func testPassMarkersLandOnTheBoundaryAndFlagPartialFirstPass() {
        let (tape, rec) = recorder(chunk: 4096)
        var beat = 2.0                                                        // the run starts half way through pass 0
        let wb = 512 * bps
        while beat < 13 { window(rec, beat: beat); beat += wb }
        let ps = tape.passes()
        XCTAssertEqual(ps.map { $0.startTick }, [1920, 3840, 7680, 11520], "the first marker is where the run began, half way through the tape's bar 1, then every 4 beats = 3840 ticks")
        XCTAssertEqual(ps.map { $0.complete }, [false, true, true, false], "the first pass was only half played; the last is still running")
    }
    func testPassBoundaryTickIsExactEvenThoughWindowsDoNotLandOnIt() {
        let (tape, rec) = recorder()
        var beat = 0.0
        let wb = 512 * bps
        while beat < 9 { window(rec, beat: beat); beat += wb }
        XCTAssertEqual(tape.passes().map { $0.startTick }, [0, 3840, 7680])
    }
    func testTempoChangesAreFiledAndRampsAreThinned() {
        let (tape, rec) = recorder(chunk: 4096)
        var beat = 0.0
        let wb = 512 * bps
        for i in 0..<400 { window(rec, beat: beat, tempo: 120 + Double(i) * 0.05); beat += wb }      // a slow ramp, a new hundredth almost every window
        tape.drain()
        let t = tape.tempoChanges
        XCTAssertGreaterThan(t.count, 2)
        XCTAssertLessThan(t.count, 200, "not one marker per window")
        for (a, b) in zip(t, t.dropFirst()) { XCTAssertGreaterThanOrEqual(b.tick - a.tick, TapeRecorder.minTempoGapTicks) }
        XCTAssertEqual(tape.bpm(at: 0), 120, accuracy: 0.01)
        XCTAssertGreaterThan(tape.bpm(at: Int.max / 2), 130)
    }
    func testStopWindowKeepsTheFlushOffsAtTheStopTick() {
        let (tape, rec) = recorder()
        var beat = 0.0
        let wb = 512 * bps
        for _ in 0..<50 { window(rec, beat: beat); beat += wb }
        note(rec, atBeat: beat - 0.001, on: true)
        window(rec, playing: false, beat: beat)
        rec.record(sampleTime: renderSampleImmediate, cable: 1, 0x80, 60, 0, lane: -1)         // the Router's stop flush
        window(rec, playing: false, beat: beat)
        rec.record(sampleTime: 0, cable: 1, 0x80, 61, 0, lane: -1)                               // nothing is recorded in later stopped windows
        let n = tape.events(from: 0, to: Int.max)
        XCTAssertEqual(n.map { $0.isOn }, [true, false])
        let seg = tape.events(from: 0, to: Int.max, kinds: [.segment]).last!
        XCTAssertFalse(seg.isSegmentStart)
        XCTAssertEqual(n[1].tick, seg.tick, "the flush note-off sits exactly on the stop")
    }
    func testAnImmediateTimeIsFiledAtTheWindowStart() {
        let (tape, rec) = recorder()
        var beat = 0.0
        while beat < 1.0 { window(rec, beat: beat); beat += 512 * bps }
        rec.record(sampleTime: renderSampleImmediate, cable: 0, 0xB0, 123, 0, lane: -1)
        XCTAssertEqual(Int(tape.events(from: 0, to: Int.max, kinds: [.control]).first!.tick), Int(((beat - 512 * bps) * 960).rounded()))
    }
    func testANoteOffTakesTheLaneOfItsNoteOn() {
        let (tape, rec) = recorder()
        window(rec, beat: 0)
        note(rec, atBeat: 0.0, on: true, cable: 1, key: 60, lane: 2)
        note(rec, atBeat: 0.0, on: true, cable: 0, key: 60, lane: 2)
        note(rec, atBeat: 0.0, on: true, cable: 1, key: 64, lane: 0)
        note(rec, atBeat: 0.25, on: false, cable: 1, key: 60)
        note(rec, atBeat: 0.25, on: false, cable: 0, key: 60)
        note(rec, atBeat: 0.5, on: false, cable: 1, key: 64)
        let n = tape.events(from: 0, to: Int.max)
        XCTAssertEqual(n.map { $0.lane }, [2, 2, 0, 2, 2, 0])
    }
    func testACCOnAnyCableIsRecordedAsControl() {
        let (tape, rec) = recorder()
        window(rec, beat: 0)
        rec.record(sampleTime: 1000, cable: 0, 0xB2, 74, 99, lane: -1)
        let c = tape.events(from: 0, to: Int.max, kinds: [.control])
        XCTAssertEqual(c.count, 1)
        XCTAssertEqual(c[0].wire.status, 0xB2); XCTAssertEqual(c[0].wire.d1, 74); XCTAssertEqual(c[0].wire.d2, 99); XCTAssertEqual(c[0].cable, 0)
    }

    // MARK: REEL LOOPS §2 — bar lines on the tape are the music's (2026-12-23)

    /// Where on the tape the note struck at host beat `b` lies, in beats.
    private func lands(_ tape: SessionTape, _ r: TapeRecorder, _ b: Double, key: UInt8) -> Double {
        note(r, atBeat: b, key: key)
        return Double(tape.events(from: 0, to: Int.max).last { $0.isNote && $0.note == key }!.tick) / 960
    }
    func testStopInMidBarAndPlayFromTheTopKeepsEveryLaterDownbeatOnABarLine() {
        let (tape, rec) = recorder(chunk: 4096)
        for (i, stopAt) in [5.3, 9.77, 2.2, 14.01].enumerated() {                      // stopped anywhere, always played again from beat 0, as the app does
            play(rec, from: 0, to: stopAt)
            window(rec, playing: false, beat: stopAt)
            window(rec, beat: 0)
            let at = lands(tape, rec, 0, key: UInt8(40 + i))
            XCTAssertEqual(at.truncatingRemainder(dividingBy: 4), 0, "run \(i + 2) starts at tape beat \(at)")
        }
        XCTAssertEqual(tape.runs.map { $0.tick }.map { Double($0) / 960 }, [0, 8, 20, 24, 40], "each run on the first bar line that is not behind the last one's end")
        XCTAssertEqual(tape.runs.map { $0.shiftBars }, [0, 2, 5, 6, 10])
    }
    func testResumingWhereTheHostStoppedLeavesNoGap() {
        for early in [0.0, 0.0213, 0.11, -0.05] {                                      // …exactly, a window early, an eighth early, a hair late
            let (tape, rec) = recorder(chunk: 4096)
            let end = play(rec, from: 0, to: 17.3)
            window(rec, playing: false, beat: end)
            XCTAssertEqual(window(rec, beat: end - early), .resumed)
            XCTAssertEqual(lands(tape, rec, 18, key: 70), 18, accuracy: 1e-9, "resumed \(early) early: the tape still reads the host's own beats")
            XCTAssertEqual(tape.runs.map { $0.shiftBars }, [0, 0])
        }
    }
    func testAHostThatCyclesOnABarLineLeavesNoGapHoweverItRounds() {
        for slip in [0.0, 1.0 / 960, -1.0 / 960, 0.02, -0.02] {
            let (tape, rec) = recorder(chunk: 4096)
            let end = play(rec, from: 0, to: 16)                                       // the last window runs a little past the cycle's end at beat 16
            XCTAssertEqual(window(rec, beat: max(0, end - 16 + slip)), .jumped)
            XCTAssertEqual(lands(tape, rec, 1, key: 70), 17, accuracy: 1e-9, "slip \(slip): bar 5 follows bar 4")
        }
    }
    func testARunThatBeginsAHairBeforeABarLineBeginsOnIt() {
        let (tape, rec) = recorder()
        window(rec, beat: -0.02)
        XCTAssertEqual(lands(tape, rec, 0, key: 60), 0, "not after an empty bar")
        let (late, r2) = recorder()
        window(r2, beat: 21.5)                                                         // the first run starts part way through the host's bar 6
        XCTAssertEqual(lands(late, r2, 24, key: 60), 4, "its first bar line is the tape's"); XCTAssertEqual(late.runs.first?.shiftBars, -5)
    }
    func testTheBarIsTheHostsAndANewTimeSignatureStartsOnItsOwnGrid() {
        let (tape, rec) = recorder(chunk: 4096)
        play(rec, from: 0, to: 7.4, bar: 3)
        window(rec, playing: false, beat: 7.4, bar: 3)
        window(rec, beat: 0, bar: 3)
        XCTAssertEqual(lands(tape, rec, 0, key: 60), 9, "3/4: the third bar ends at beat 9")
        let (t2, r2) = recorder(chunk: 4096)
        play(r2, from: 0, to: 10, bar: 4); window(r2, playing: false, beat: 10); play(r2, from: 0, to: 2)     // the second run lies 12 beats on
        XCTAssertEqual(lands(t2, r2, 2, key: 60), 14)
        XCTAssertEqual(window(r2, beat: 2.05, bar: 3.5), .none, "a time signature change is not a jump")
        XCTAssertEqual(lands(t2, r2, 3.5, key: 61).truncatingRemainder(dividingBy: 3.5), 0, "7/8 from here: the host's second bar line is one on the tape")
    }
    // MARK: REEL LOOPS §2.6 — the tape holds what the live engine was heard to play, and nothing else (2026-12-24)

    func testTheTapeEndsOnTheBarLineALoopTakesOverOnAndStandsStillWhileItPlays() {
        let (tape, rec) = recorder(chunk: 4096)
        var b = play(rec, from: 0, to: 15.95)
        note(rec, atBeat: b - 0.01, key: 50)
        let cut = ReelHearing(before: Int64(16 / bps), untilBeat: 16)                  // a loop starts on beat 16, inside this window
        window(rec, beat: b, frames: 4096, hearing: cut); XCTAssertLessThanOrEqual(rec.head.load(ordering: .relaxed), 16 * 960, "the page never sees the tape get shorter")
        note(rec, atBeat: 15.97, key: 51); note(rec, atBeat: 16, key: 52); note(rec, atBeat: 16.05, key: 53); note(rec, atBeat: 16.06, on: false, key: 50)
        rec.record(sampleTime: Int64(15.99 / bps), cable: 1, 0x90, 54, 100, lane: 0, onset: 16)      // the live bar 5's downbeat, sent early: not heard
        rec.endWindow(); b += 4096 * bps
        let end = tape.eventCount
        while b < 41.3 { XCTAssertEqual(window(rec, beat: b, hearing: ReelHearing(before: .min)), .none, "the transport is still followed"); note(rec, atBeat: b + 0.01, key: 70); rec.endWindow(); b += 512 * bps }
        XCTAssertEqual(tape.eventCount, end, "nothing is written while the loop plays"); XCTAssertEqual(rec.head.load(ordering: .relaxed), 16 * 960); XCTAssertEqual(tape.endTick(), 16 * 960, "and the tape ends on the bar line")
        XCTAssertEqual(tape.events(from: 15 * 960, to: .max).map { Int($0.note) }, [50, 51]); XCTAssertEqual(tape.loopContent(from: 12 * 960, to: 20 * 960).notes.map { $0.end * 960 }, [4 * 960, 4 * 960], "what was sounding ends there")
        window(rec, beat: b); XCTAssertTrue(rec.resumed); XCTAssertEqual(b.truncatingRemainder(dividingBy: 4), 1.3, accuracy: 0.03)
        XCTAssertEqual(lands(tape, rec, 44, key: 71), 20, "handed back in the middle of a bar: the next bar line is the tape's next, with no bars lost to the loop")
        rec.endWindow(); window(rec, beat: b + 512 * bps); XCTAssertFalse(rec.resumed, "said once")
        XCTAssertEqual(tape.droppedEvents, 0)
    }
    func testWhatTheLiveEngineHasStandingIsFiledWhenTheTapePicksUp() {
        let (tape, rec) = recorder()
        window(rec, beat: 0); note(rec, atBeat: 0, key: 40, lane: 2); window(rec, beat: 512 * bps, hearing: ReelHearing(before: .min))
        note(rec, atBeat: 0.03, key: 45, lane: 3)                                      // struck while nothing was recorded
        window(rec, beat: 1024 * bps); XCTAssertTrue(rec.resumed)
        rec.stand(cable: 1, 0x90, 45, 88); rec.stand(cable: 1, 0xB0, 74, 33); note(rec, atBeat: 0.05, on: false, key: 45)
        let since = tape.events(from: 0, to: .max, kinds: [.note, .control]).suffix(3)
        XCTAssertEqual(since.map { $0.wire.d1 }, [45, 74, 45]); XCTAssertEqual(since.map { $0.lane }, [3, nil, 3], "with the lane that struck it, though it was struck unheard"); XCTAssertEqual(since.map { $0.wire.d2 }, [88, 33, 0])
    }
    func testStoppedBeforeTheLoopEverTookOverTheTapeIsJustStopped() {
        let (tape, rec) = recorder()
        play(rec, from: 0, to: 5); window(rec, playing: false, beat: 5, hearing: ReelHearing(before: .min)); rec.endWindow()
        XCTAssertEqual(tape.events(from: 0, to: .max, kinds: [.segment]).map { $0.isSegmentStart }, [true, false])
        window(rec, playing: false, beat: 5); window(rec, beat: 5.02); XCTAssertFalse(rec.resumed, "nothing was kept from the tape")
    }

    /// The Router can send a strike and then, stamped before it, an earlier strike of the same key and its end (two lanes on one output, in one buffer). By the stamps the last one is still down.
    func testANoteStruckTwiceInABufferKeepsTheEndOfTheLast() {                  // review 2026-12-24, audio 2: the end of the first fell on the tick of the second and closed it. Release builds record too
        for (first, before) in [(100, 1), (3, 1), (2000, 40), (30, 30)] { for at in [10_000, 10_012] { for bufferStart in [0, 9_984] {
            let (tape, rec) = recorder(chunk: 256); window(rec, beat: Double(bufferStart) * bps, frames: 24_000)
            for (t, on, lane) in [(at, true, 1), (at - first, false, 0), (at - first, true, 0), (at - before, false, 0), (20_000, false, 1)] where t >= bufferStart { rec.record(sampleTime: Int64(t), cable: 1, on ? 0x90 : 0x80, 60, on ? (lane == 1 ? 90 : 50) : 0, lane: lane) }
            let c = tape.loopContent(from: 0, to: 3840), last = c.notes.max { $0.start < $1.start }, from = Double(at) * bps, what = "\(first) and \(before) samples before \(at), the buffer from \(bufferStart)"
            XCTAssertEqual(last?.start ?? 0, from, accuracy: 1.1 / 960, what); XCTAssertEqual(last?.vel, 90, what); XCTAssertEqual(last?.lane, 1, what); XCTAssertEqual(last?.end ?? 0, 20_000 * bps, accuracy: 1.1 / 960, what); XCTAssertTrue(c.notes.count <= 2 && c.notes.allSatisfy { $0.start == last?.start || $0.end <= (last?.start ?? 0) }, what)
        } } }
    }

    func testNotesAreFiledWhenTheHostsSampleClockStartsOver() {                 // …by less than a buffer can be out of order: the engine is reset with it, which ends the run
        let (tape, rec) = recorder(chunk: 256)
        rec.window(playing: true, beatPos: 0, windowBeats: 0.3, cycleBeats: 4, sampleStart: 0, beatsPerSample: bps); rec.record(sampleTime: 5000, cable: 1, 0x90, 60, 90, lane: 0); rec.record(sampleTime: 5400, cable: 1, 0x80, 60, 0, lane: 0)
        rec.endRun(); rec.window(playing: true, beatPos: 0.3, windowBeats: 0.6, cycleBeats: 4, sampleStart: 0, beatsPerSample: bps); rec.record(sampleTime: 100, cable: 1, 0x90, 60, 80, lane: 1); rec.record(sampleTime: 4900, cable: 1, 0x80, 60, 0, lane: 1)
        XCTAssertEqual(tape.loopContent(from: 0, to: 3840).notes.map { [Int(($0.start * 960).rounded()), Int(($0.end * 960).rounded()), Int($0.vel)] }, [[200, 216, 90], [292, 484, 80]])
    }

    // MARK: REEL LOOPS §2.7 — sessions

    func testASittingBeginsInABarOfItsOwnAndTheTapeCanTellThemApart() {
        let (tape, rec) = recorder(chunk: 4096)
        XCTAssertEqual(tape.session(holding: .max, bar: 3840), ReelSession(), "an empty tape")
        play(rec, from: 0, to: 9.2); XCTAssertTrue(tape.session(holding: .max, bar: 3840).isEmpty, "running, and not a note played")
        note(rec, atBeat: 9.2); window(rec, playing: false, beat: 9.22)
        XCTAssertEqual(tape.session(holding: .max, bar: 3840), ReelSession(firstBar: 0, bars: 3, lead: 2), "a bar that was begun counts")
        let next = TapeRecorder(writer: tape.writer); next.setOrigin(tick: tape.endTick())      // the app was closed and opened again
        XCTAssertEqual(tape.session(holding: .max, bar: 3840), ReelSession(firstBar: 0, bars: 3, lead: 2), "nothing played yet: the last session is still the newest")
        play(next, from: 1.5, to: 5.9); XCTAssertEqual(tape.session(holding: .max, bar: 3840), ReelSession(firstBar: 0, bars: 3, lead: 2, over: true), "PLAY, and nothing sounding: still (review 2026-12-24: the page said TAPE EMPTY)")
        play(next, from: 5.9, to: 6); note(next, atBeat: 6)
        XCTAssertEqual(tape.events(from: 0, to: .max, kinds: [.segment]).last.map { [Int($0.tick), $0.opensSession ? 1 : 0] }, [12 * 960 + 1440, 1], "bar 4, though bar 3 had room after beat 9.2 for a run that begins on beat 1.5")
        XCTAssertEqual(tape.session(holding: .max, bar: 3840), ReelSession(firstBar: 3, bars: 2, lead: 1)); XCTAssertEqual(tape.session(holding: 11 * 960, bar: 3840), ReelSession(firstBar: 0, bars: 3, lead: 2, over: true), "the earlier one: its only note is in its third bar")
        XCTAssertEqual(tape.session(holding: 12 * 960, bar: 3840).firstBar, 3, "the bar it begins in is all its own, though its first run starts a beat and a half into it: a keep on its first loop starts here")
        window(next, playing: false, beat: 6); play(next, from: 0, to: 1)
        XCTAssertEqual(tape.session(holding: .max, bar: 3840).firstBar, 3, "a stop and a start are the same sitting")
    }
    func testATapeFromBeforeSessionsWereMarkedIsOne() {
        let t = SessionTape(chunkEvents: 64, poolSize: 8)
        for e in [TapeEvent.segment(tick: 0, starting: true), .note(tick: 100, on: true, note: 60, vel: 90, cable: 1, lane: 0, channel: 0), .segment(tick: 5000, starting: false), .segment(tick: 7680, starting: true, shiftBars: 2), .note(tick: 9000, on: true, note: 60, vel: 90, cable: 1, lane: 0, channel: 0)] { t.writer.append(e) }
        XCTAssertEqual(t.session(holding: .max, bar: 3840), ReelSession(firstBar: 0, bars: 3))
        t.writer.append(.segment(tick: 11_520, starting: true, opensSession: true)); XCTAssertEqual(t.session(holding: .max, bar: 3840), ReelSession(firstBar: 0, bars: 3, over: true)); t.writer.append(.note(tick: 11_600, on: true, note: 60, vel: 90, cable: 1, lane: 0, channel: 0))
        XCTAssertEqual(t.session(holding: .max, bar: 3840), ReelSession(firstBar: 3, bars: 1)); XCTAssertEqual(t.session(holding: 0, bar: 3840), ReelSession(firstBar: 0, bars: 3, over: true), "until one that is")
        for e in [TapeEvent.segment(tick: 1, starting: true, opensSession: true), .segment(tick: 1, starting: true), .segment(tick: 1, starting: false, ringsOn: true)] { XCTAssertEqual([e.isSegmentStart, e.opensSession], [e.isSegmentStart, e.aux == 5]); XCTAssertEqual(e.kind, .segment) }
    }

    func testASessionsLeadIsTheBarsBeforeItsFirstNote() {                       // review 2026-12-24
        func lead(_ tick: Int, early: Bool = false, bar: Int = 3840) -> Int { let t = SessionTape(chunkEvents: 64, poolSize: 8); t.writer.append(.segment(tick: 0, starting: true, opensSession: true)); t.writer.append(TapeEvent.message(tick: UInt32(tick), status: 0x90, d1: 60, d2: 90, cable: 2, lane: 1, early: early)!); return t.session(holding: .max, bar: bar).lead }
        XCTAssertEqual([0, 3839, 3840, 80_000].map { lead($0) }, [0, 0, 1, 20]); XCTAssertEqual(lead(3830, early: true), 1, "sent early, for the bar that starts next"); XCTAssertEqual(lead(3830, bar: 1920), 1)
    }
    func testARunsShiftSurvivesInItsMarker() {
        for shift in [0, 1, -1, 250, -32768, 32767] { XCTAssertEqual(TapeEvent.segment(tick: 5, starting: true, shiftBars: shift).shiftBars, shift) }
        XCTAssertEqual(TapeEvent.segment(tick: 5, starting: true, shiftBars: 99_999).shiftBars, 32767, "clamped, not wrapped")
        XCTAssertTrue(TapeEvent.segment(tick: 5, starting: true, shiftBars: -3).isSegmentStart)
    }
    func testAnyRunOfStopsJumpsAndSignaturesKeepsBarLinesInStep() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<60 {
            let (tape, rec) = recorder(chunk: 4096, pool: 64)
            var beat = Double.random(in: -5...300, using: &rng), bar = 4.0
            for _ in 0..<12 {
                let length = Double.random(in: 0.05...9, using: &rng)
                var b = beat
                while b < beat + length { window(rec, beat: b, bar: bar); b += 512 * bps }
                let line = (b / bar).rounded(.up) * bar                                  // the next bar line on the host…
                while b <= line { window(rec, beat: b, bar: bar); b += 512 * bps }
                XCTAssertEqual(Int((lands(tape, rec, line, key: 60) * 960).rounded()) % Int(bar * 960), 0, "…is one on the tape")
                XCTAssertLessThanOrEqual(tape.endTick(), rec.head.load(ordering: .relaxed), "and the tape never runs backwards")
                switch Int.random(in: 0..<4, using: &rng) {
                case 0: window(rec, playing: false, beat: b); beat = 0                    // stop, play from the top
                case 1: window(rec, playing: false, beat: b); beat = b                    // stop, resume
                case 2: beat = Double.random(in: 0...200, using: &rng)                    // jump
                default: beat = b; bar = [3, 3.5, 4, 5].randomElement(using: &rng)!       // a new time signature
                }
            }
            XCTAssertEqual(tape.droppedEvents, 0)
            let segs = tape.events(from: 0, to: Int.max, kinds: [.segment]).map { Int($0.tick) }
            XCTAssertEqual(segs, segs.sorted())
        }
    }

    // MARK: REEL LOOPS §6 — what the strip draws

    func testActivityCountsNoteOnsPerBeatPerOutputAndLane() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 16)
        for (t, cable, on) in [(0, 1, true), (10, 1, true), (500, 1, false), (960, 1, true), (1000, 0, true), (4000, 3, true)] {
            tape.writer.append(.note(tick: UInt32(t), on: on, note: 60, vel: 90, cable: cable, lane: nil, channel: 0))
        }
        tape.drain()
        XCTAssertEqual(tape.activity.count, 20); XCTAssertEqual(tape.activity.enumerated().filter { !$0.element.isEmpty }.map { $0.offset }, [4, 14], "the fifth list of A and of C: notes the tape names no lane for"); XCTAssertEqual([tape.activity[4], tape.activity[14]], [[2, 1], [0, 0, 0, 0, 1]], "note-ons only, outputs A–D only")
        for lane in [0, 3] { tape.writer.append(.note(tick: 970, on: true, note: 61, vel: 90, cable: 1, lane: lane, channel: 0)) }; tape.drain()
        XCTAssertEqual([tape.activity[0], tape.activity[3], tape.activity[4]], [[0, 1], [0, 1], [2, 1]], "counted as it arrives, once, for the lane that sent it")
    }
    func testTheTempoReachesBackOverASilentLeadIn() {
        let tape = SessionTape(chunkEvents: 4, poolSize: 8)
        tape.writer.append(.tempo(tick: 1248, bpm: 95))
        XCTAssertEqual(tape.bpm(at: 0), 95, "a run that began in mid-bar: the head of the bar has its tempo, not 120")
    }
}
