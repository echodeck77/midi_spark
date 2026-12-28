//  HoldReleaseTests.swift — HOLD at the moment of release (Paul 2026-12-23, App Store listing amendment 1 §3). While any key is down HOLD follows the keys; when the last one lifts it freezes that key plus every note that came up
//  less than RELEASE GRACE (50 ms) before it and was down at the same time as it. Driven through the real Kernel with timed MIDI, at three buffer sizes: what is frozen must not depend on where a buffer happens to end.

import XCTest

final class HoldReleaseTests: XCTestCase {
    private typealias Host = KernelHostTests.KernelHarness
    private struct Key { let note: UInt8, on: Int, off: Int }                    // samples from the start of the scene
    private let sizes = [64, 256, 1024]
    private func ms(_ v: Double) -> Int { Int(v * 48) }                          // 48 kHz

    /// Lane 1 walks six ranks of its pool on every 1/32 (the whole pool in under 400 ms), from MIDI IN alone; the other lanes are off.
    private func document(_ mode: EuclideousHoldLatchMode?) -> PluginState {
        var st = PluginState.makeInit()
        var l = EuclidLine(target: 0, pulses: 1, steps: 1)
        l.rate = .r1_32; l.riffOn = false; l.notesOn = true; l.litNotes = 0b0011_1111; l.sourceMode = .midi
        for b in 0..<5 { l.setPoolSrc(b, b == 0) }
        st.euclideousLines = [l] + (0..<3).map { _ in EuclidLine(enabled: false) }
        st.euclideousHoldLatchMode = mode
        return st
    }
    private func play(_ h: Host, _ events: [(at: Int, bytes: [UInt8])], to end: Int, frames: Int) {
        while Int(h.sampleTime) < end {
            let t = Int(h.sampleTime)
            h.render(frames, midi: events.filter { $0.at >= t && $0.at < t + frames }.map { ($0.at - t, 0, $0.bytes) })
        }
    }
    private func wire(_ keys: [Key], from t0: Int) -> [(at: Int, bytes: [UInt8])] {
        keys.flatMap { [(at: t0 + $0.on, bytes: [0x90, $0.note, 100] as [UInt8]), (at: t0 + $0.off, bytes: [0x80, $0.note, 0] as [UInt8])] }.sorted { $0.at < $1.at }
    }
    private func pool(_ h: Host) -> [Int] { h.kernel.euclideousLanePoolStatus()[0].notes.map(Int.init) }
    /// The pitch classes lane 1 struck from `sample` on.
    private func struck(_ h: Host, from sample: Int) -> Set<Int> { Set(h.events.filter { $0.cable == 1 && $0.b0 & 0xF0 == 0x90 && $0.b2 > 0 && $0.sample >= Int64(sample) }.map { Int($0.b1) % 12 }) }

    /// What HOLD keeps after `keys`, half a second on, at one buffer size; it must also be what sounds.
    private func kept(_ keys: [Key], frames: Int, phase: Int = 0, mode: EuclideousHoldLatchMode? = .hold, _ line: UInt = #line) -> [Int] {
        let h = Host(HardeningCorpus.box(for: document(mode))), t0 = 9_600 + phase, end = t0 + (keys.map(\.off).max() ?? 0)
        play(h, wire(keys, from: t0), to: end + ms(500), frames: frames)
        let now = pool(h)
        play(h, [], to: end + ms(1000), frames: frames)
        XCTAssertEqual(pool(h), now, "what is frozen stays frozen", line: line)
        XCTAssertEqual(struck(h, from: end + ms(500) + frames), Set(now.map { $0 % 12 }), "the lane plays what is frozen", line: line)
        h.stopAndFlush()
        XCTAssertTrue(HardeningInvariants.checkBalance(h.events).isEmpty, "nothing left sounding", line: line)
        return now
    }
    private func assertKept(_ keys: [Key], _ want: [Int], _ what: String, _ line: UInt = #line) {
        for f in sizes { for phase in [0, 37, 701] { XCTAssertEqual(kept(keys, frames: f, phase: phase, line), want, "\(what) — buffer \(f), phase \(phase)", line: line) } }
    }
    private func chord(_ offs: [Double], notes: [UInt8] = [60, 64, 67], on: Double = 0) -> [Key] { zip(notes, offs).map { Key(note: $0, on: ms(on), off: ms($1)) } }

    // MARK: Paul's list

    func testAChordLiftedOverElevenMillisecondsKeepsEveryNote() {
        for offs in [[500, 505.5, 511], [511, 500, 505.5], [505.5, 511, 500]] { assertKept(chord(offs), [60, 64, 67], "11 ms, \(offs)") }
    }
    func testAChordLiftedOverFortyMillisecondsKeepsEveryNote() {
        for offs in [[500, 520, 540], [540, 500, 520], [520, 540, 500]] { assertKept(chord(offs.map(Double.init)), [60, 64, 67], "40 ms, \(offs)") }
    }
    func testAKeyLetGoLongBeforeTheOthersIsDropped() {
        assertKept(chord([500, 700, 711]), [64, 67], "C let go 200 ms early")
        assertKept(chord([711, 700, 500]), [60, 64], "G let go 200 ms early")
    }
    func testOfTwoOverlappingChordsOnlyTheSecondIsLeft() {
        let first = chord([520, 525, 530]), second = chord([1000, 1008, 1016], notes: [65, 69, 72], on: 500)
        assertKept(first + second, [65, 69, 72], "legato: C major into F major")
        assertKept(first + second.map { Key(note: $0.note, on: $0.on, off: ms(1000)) }, [65, 69, 72], "the same, the second lifted together")
    }
    func testAChordLiftedInsideOneBufferKeepsEveryNote() {
        for f in sizes {
            let h = Host(HardeningCorpus.box(for: document(.hold)))
            h.run(4, frames: f); h.render(f, midi: ([60, 64, 67] as [UInt8]).map { (0, 0, [0x90, $0, 100] as [UInt8]) }); h.run(48_000 / f, frames: f)
            h.render(f, midi: [(3, 0, [0x80, 64, 0] as [UInt8]), (f / 2, 0, [0x80, 60, 0]), (f - 1, 0, [0x80, 67, 0])]); h.run(24_000 / f, frames: f)
            XCTAssertEqual(pool(h), [60, 64, 67], "buffer \(f)")
            h.stopAndFlush()
        }
    }

    /// Pressed and let go between two buffer ends, on real times and with every event on one sample (how the standalone app's own MIDI input dates them).
    func testAChordPressedAndLetGoInsideOneBufferKeepsEveryNote() {
        for f in sizes { for oneSample in [false, true] {
            let h = Host(HardeningCorpus.box(for: document(.hold))), notes: [UInt8] = [60, 64, 67], step = oneSample ? 0 : f / 8
            h.run(4, frames: f)
            h.render(f, midi: notes.enumerated().map { ($0.offset * step, 0, [0x90, $0.element, 100] as [UInt8]) } + notes.enumerated().map { ((4 + $0.offset) * step, 0, [0x80, $0.element, 0] as [UInt8]) })
            h.run(24_000 / f, frames: f)
            XCTAssertEqual(pool(h), [60, 64, 67], "buffer \(f), \(oneSample ? "all on one sample" : "spread")")
            h.stopAndFlush()
        } }
    }

    // MARK: the host stopped

    /// KEEP PLAYING, and the host has not started (review 2026-12-24): what HOLD or LATCH keeps plays on after the lift, and goes when the switch does. It used to stop with the clock, half a second after the last finger, while the page still showed it.
    func testWithTheHostStoppedAKeptChordPlaysUntilTheSwitchIsOff() {
        for mode in [EuclideousHoldLatchMode.hold, .latch, nil] { for f in sizes {
            let h = Host(HardeningCorpus.box(for: document(mode))), at = "\(mode.map { "\($0)" } ?? "neither"), buffer \(f)"
            func wait(_ ms: Double) { h.run(Int(ms * 48) / f, frames: f) }
            h.playing = false; h.kernel.setFreeRunEnabled(true); wait(200)
            h.render(f, midi: ([60, 64, 67] as [UInt8]).map { (0, 0, [0x90, $0, 100] as [UInt8]) }); wait(700)
            h.render(f, midi: ([60, 64, 67] as [UInt8]).map { (0, 0, [0x80, $0, 0] as [UInt8]) }); let up = Int(h.sampleTime); wait(3000)
            XCTAssertEqual(struck(h, from: up + ms(2000)), mode == nil ? [] : [0, 4, 7], "\(at): two seconds after the lift")
            XCTAssertEqual(pool(h), mode == nil ? [] : [60, 64, 67], at); XCTAssertEqual(h.kernel.diag.effectivePlaying, mode != nil, at)
            h.publish(HardeningCorpus.box(for: document(nil))); wait(700); let off = Int(h.sampleTime); wait(1000)
            XCTAssertEqual(struck(h, from: off), [], "\(at): switched off"); XCTAssertFalse(h.kernel.diag.effectivePlaying, "\(at): and its clock stands")
            XCTAssertTrue(HardeningInvariants.checkBalance(h.events).isEmpty, "\(at): nothing left sounding")
        } }
    }
    /// The host has played and stopped: nothing it played goes on by itself, HOLD or not.
    func testAHostStopEndsWhatHoldKeeps() {
        for f in sizes {
            let h = Host(HardeningCorpus.box(for: document(.hold))); h.kernel.setFreeRunEnabled(true)
            h.render(f, midi: ([60, 64, 67] as [UInt8]).map { (0, 0, [0x90, $0, 100] as [UInt8]) }); h.run(24_000 / f, frames: f)
            h.render(f, midi: ([60, 64, 67] as [UInt8]).map { (0, 0, [0x80, $0, 0] as [UInt8]) }); h.run(48_000 / f, frames: f)
            XCTAssertEqual(pool(h), [60, 64, 67]); h.playing = false; h.render(f); let stop = Int(h.sampleTime); h.run(96_000 / f, frames: f)
            XCTAssertEqual(struck(h, from: stop), [], "buffer \(f)"); XCTAssertFalse(h.kernel.diag.effectivePlaying)
            XCTAssertTrue(HardeningInvariants.checkBalance(h.events).isEmpty, "nothing left sounding")
        }
    }

    /// …nor when the keys are still down as it stops, and lifted after it (a chord track in the same host sends its key-ups a buffer later), or pressed after it. With the window closed nobody halts the plug-in's own clock at a host stop, and since
    /// 2026-12-25 what HOLD or LATCH keeps held that clock up: it played on without end. Half a second after the last key it stands still, as in 1.1.0. (Before the host has ever started, a kept chord does play on: the test above.)
    func testKeysLiftedAfterTheHostStopLeaveNothingPlaying() {
        func keys(_ status: UInt8) -> [(Int, UInt8, [UInt8])] { [60, 64, 67].map { (0, 0, [status, $0, 100]) } }
        let down = keys(0x90), up = keys(0x80)
        for mode in [EuclideousHoldLatchMode.hold, .latch, nil] { for f in sizes { for again in [false, true] {
            let h = Host(HardeningCorpus.box(for: document(mode))), at = "\(mode.map { "\($0)" } ?? "neither"), buffer \(f), \(again ? "pressed after the stop" : "held over the stop")"
            h.kernel.setFreeRunEnabled(true)
            h.render(f, midi: down); h.run(24_000 / f, frames: f)
            if again { h.render(f, midi: up) }
            h.playing = false; h.render(f)
            if again { h.render(f, midi: down); h.run(24_000 / f, frames: f) }
            h.render(f, midi: up); let lifted = Int(h.sampleTime); h.run(96_000 / f, frames: f)
            XCTAssertEqual(struck(h, from: lifted + ms(600)), [], at); XCTAssertFalse(h.kernel.diag.effectivePlaying, "\(at): its clock stands")
            XCTAssertTrue(HardeningInvariants.checkBalance(h.events).isEmpty, "\(at): nothing left sounding")
        } } }
    }

    // MARK: the rule's edges

    func testTheGraceEndsAtFiftyMilliseconds() {
        assertKept([Key(note: 60, on: 0, off: ms(500)), Key(note: 64, on: 0, off: ms(500) + 2399)], [60, 64], "one sample inside 50 ms")
        assertKept([Key(note: 60, on: 0, off: ms(500)), Key(note: 64, on: 0, off: ms(500) + 2400)], [64], "exactly 50 ms is over, as it is for MIDI PLAYING")
    }
    func testANoteThatWasNeverDownWithTheLastOneIsNotPartOfTheChord() {
        assertKept([Key(note: 60, on: 0, off: ms(500)), Key(note: 64, on: ms(505), off: ms(530))], [64], "a quick run: E went down after C came up")
        assertKept([Key(note: 60, on: 0, off: ms(500)), Key(note: 64, on: ms(500), off: ms(530))], [64], "back to back, on the same sample")
        assertKept([Key(note: 60, on: 0, off: ms(500)), Key(note: 64, on: ms(495), off: ms(530))], [60, 64], "down together for 5 ms and lifted 30 ms apart: one chord, by the rule")
    }
    /// The host's sample clock may go back with the song, or jump: two lifts are still as far apart as the time that passed between them (review 2026-12-24).
    func testTheHostsClockMayGoBackOrJump() {
        for f in sizes {
            func hand(_ lifts: [(after: Int, jump: Double, notes: [UInt8])]) -> [Int] {
                let h = Host(HardeningCorpus.box(for: document(.hold)))
                h.run(4, frames: f); h.render(f, midi: ([60, 64, 67] as [UInt8]).map { (0, 0, [0x90, $0, 100] as [UInt8]) })
                for l in lifts { h.run(l.after / f, frames: f); h.sampleTime += l.jump; h.baseSample += l.jump; h.render(f, midi: l.notes.map { (0, 0, [0x80, $0, 0] as [UInt8]) }) }
                h.run(24_000 / f, frames: f)
                let got = pool(h); h.stopAndFlush(); return got
            }
            XCTAssertEqual(hand([(24_000, 0, [60]), (96_000, -96_000, [64, 67])]), [64, 67], "C two seconds before the others, and the clock set back to where it was — buffer \(f)")
            for jump in [-500_000.0, 500_000] { XCTAssertEqual(hand([(24_000, 0, [60]), (1024, jump, [64, 67])]), [60, 64, 67], "21 ms apart, whatever the clock says: \(jump) — buffer \(f)") }
        }
    }
    /// The whole rule against a plain restatement of it, on random hands: chords, runs, legato and notes shorter than a buffer.
    func testTheRuleHoldsForRandomHandsAtEveryBufferSize() {
        var g = SeededScenes(seed: 0x401D)
        for i in 0..<150 {
            let notes = Array(([48, 52, 55, 60, 64, 67, 72, 76] as [UInt8]).shuffled(using: &g).prefix(Int.random(in: 1...6, using: &g)))
            var used = Set<Int>()                                                // no two events on one sample: which came first would be the sender's business
            func at(_ r: ClosedRange<Int>) -> Int { while true { let v = Int.random(in: r, using: &g); if used.insert(v).inserted { return v } } }
            let keys: [Key] = notes.map { n in let on = at(0...ms(400)); return Key(note: n, on: on, off: at((on + 1)...(on + ms([20, 90, 450].randomElement(using: &g)!)))) }
            let last = keys.max { $0.off < $1.off }!
            let want = keys.filter { $0.note == last.note || (last.off - $0.off < 2400 && $0.off > last.on) }.map { Int($0.note) }.sorted()
            for f in sizes { XCTAssertEqual(kept(keys, frames: f, phase: i), want, "hand \(i), buffer \(f): \(keys)") }
        }
    }

    // MARK: what must not change

    func testWhileAKeyIsDownHoldFollowsTheKeys() {
        for f in sizes {
            let h = Host(HardeningCorpus.box(for: document(.hold))), t0 = 9_600
            play(h, wire(chord([500, 9000, 9000]), from: t0), to: t0 + ms(1000), frames: f)
            XCTAssertEqual(pool(h), [64, 67], "C is let go, E and G are down — buffer \(f)")
            h.stopAndFlush()
        }
    }
    func testLatchAndPlainMidiInAreUntouched() {
        for f in sizes {
            XCTAssertEqual(kept(chord([500, 505.5, 511]), frames: f, mode: .latch), [60, 64, 67], "LATCH — buffer \(f)")
            let h = Host(HardeningCorpus.box(for: document(nil))), t0 = 9_600
            play(h, wire(chord([500, 505.5, 511]), from: t0), to: t0 + ms(1500), frames: f)
            XCTAssertTrue(struck(h, from: t0 + ms(700)).isEmpty, "with neither on, nothing sounds after the keys come up — buffer \(f)")
            h.stopAndFlush()
        }
    }
    func testAChordLetGoBeforePlayOrBeforeHoldIsSwitchedOnDoesNotComeBack() {
        let keys = wire(chord([100, 105.5, 111]), from: 9_600)
        let stopped = Host(HardeningCorpus.box(for: document(.hold))); stopped.playing = false
        play(stopped, keys, to: 48_000, frames: 256); stopped.playing = true; play(stopped, [], to: 96_000, frames: 256)
        XCTAssertTrue(struck(stopped, from: 0).isEmpty, "let go while the transport was stopped"); stopped.stopAndFlush()

        let late = Host(HardeningCorpus.box(for: document(nil)))
        play(late, keys, to: 48_000, frames: 256); late.publish(HardeningCorpus.box(for: document(.hold))); play(late, [], to: 96_000, frames: 256)
        XCTAssertTrue(struck(late, from: 48_000 + 256).isEmpty, "let go before HOLD was on"); late.stopAndFlush()
    }
    func testOnlyTheChannelsListenedToCount() {
        var st = document(.hold); st.euclideousMidiInChannelMask = 0b1                    // LISTEN ON channel 1
        let h = Host(HardeningCorpus.box(for: st)), t0 = 9_600
        var ev = wire(chord([500, 505.5, 511]), from: t0)
        ev += [(at: t0 + 100, bytes: [0x91, 50, 100]), (at: t0 + ms(900), bytes: [0x81, 50, 0])]          // a D on channel 2, held long after
        play(h, ev.sorted { $0.at < $1.at }, to: t0 + ms(700), frames: 256)
        XCTAssertEqual(pool(h), [60, 64, 67], "a key down on another channel does not keep the chord open")
        play(h, ev.filter { $0.at >= t0 + ms(700) }, to: t0 + ms(1400), frames: 256)
        XCTAssertEqual(pool(h), [60, 64, 67], "and its release changes nothing"); h.stopAndFlush()
    }
    /// A source that ends its chords with an all-notes-off (heard only when Fourfold is told not to ignore it) lifts every key at that moment.
    func testAnAllNotesOffIsARelease() {
        var st = document(.hold); st.ignoreAllNotesOff = false
        for f in sizes {
            let h = Host(HardeningCorpus.box(for: st)), t0 = 9_600
            var ev = wire(chord([500, 510, 9000]), from: t0); ev.append((at: t0 + ms(520), bytes: [0xB0, 123, 0]))
            play(h, ev.sorted { $0.at < $1.at }, to: t0 + ms(1500), frames: f)
            XCTAssertEqual(pool(h), [60, 64, 67], "buffer \(f)"); h.stopAndFlush()
        }
    }
}
