//  ReelLoopTests.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §1, §5, §6): the pure layer — default length, the moves, the strip, the page's frames, the export choice, the words, and the page's decisions.
//  Foundation + CoreGraphics only. The engine side is ReelLooperTests; the two together through a real Kernel are ReelLoopHostTests.

import XCTest

final class ReelLoopTests: XCTestCase {

    private func grid(steps: Int = 8, rate: Double = 4, unit: ChordsAdvanceUnit = .time, restart: Bool = false, restartUnit: ChordsRestartUnit = .bar, every: Int = 4) -> ChordsAdvanceConfig {
        ChordsAdvanceConfig(rateBeats: rate, steps: steps, rotate: 0, advanceUnit: unit, advanceLane: 0, advanceEvery: 1, restartOn: restart, restartUnit: restartUnit, restartLane: 0, restartEvery: every)
    }
    private func bars(_ g: [ChordsAdvanceConfig], _ inUse: [Bool] = [true, false], bar: Double = 4) -> Int { reelDefaultLoopBars(grids: g, inUse: inUse, barBeats: bar) }

    // MARK: §1.2 the default length

    func testTheDefaultIsOnceRoundTheChordGrid() {
        XCTAssertEqual(bars([MachineParams().chordsAdvanceConfig, grid()]), 8, "an untouched chord grid: 8 steps, a bar each")
        XCTAssertEqual(bars([grid(steps: 4), grid()]), 4)
        XCTAssertEqual(bars([grid(steps: 16), grid()]), 16)
        XCTAssertEqual(bars([grid(steps: 8, rate: 2), grid()]), 4, "two chords a bar")
        XCTAssertEqual(bars([grid(steps: 16, rate: 8), grid()]), 32)
    }
    func testItRoundsUpToWholeBars() {
        XCTAssertEqual(bars([grid(steps: 3, rate: 2), grid()]), 2, "1.5 bars")
        XCTAssertEqual(bars([grid(steps: 1, rate: 0.5), grid()]), 1, "never less than a bar")
        XCTAssertEqual(bars([grid(steps: 8, rate: 3), grid()]), 6, "24 beats is exactly 6 bars: no bar added by float dust")
        XCTAssertEqual(bars([grid(steps: 8), grid()], bar: 3), 11, "32 beats in 3/4 is 10.67 bars")
    }
    func testTheLongerOfTwoGridsInUseWins() {
        XCTAssertEqual(bars([grid(steps: 4), grid(steps: 8)], [true, true]), 8)
        XCTAssertEqual(bars([grid(steps: 4), grid(steps: 8)], [true, false]), 4, "a grid no lane plays does not count")
        XCTAssertEqual(bars([grid(steps: 4), grid(steps: 6)], [false, true]), 6)
    }
    func testNoFixedLengthFallsBackToEight() {
        XCTAssertEqual(bars([grid(steps: 4), grid(steps: 4)], [false, false]), 8, "no lane plays chords")
        XCTAssertEqual(bars([grid(steps: 4, unit: .loop), grid()]), 8)
        XCTAssertEqual(bars([grid(steps: 4, unit: .riff), grid()]), 8)
        XCTAssertEqual(bars([grid(steps: 4, restart: true, restartUnit: .riff), grid()]), 8)
        XCTAssertEqual(bars([grid(steps: 4, unit: .loop), grid(steps: 2)], [true, true]), 2, "the other grid still has one")
    }
    func testARestartEveryNBarsCutsTheRound() {
        XCTAssertEqual(bars([grid(steps: 8, restart: true, every: 4), grid()]), 4, "back to the first chord after 4 of its 8 bars")
        XCTAssertEqual(bars([grid(steps: 4, restart: true, every: 16), grid()]), 4, "a restart every 4th round changes nothing you can hear")
        XCTAssertEqual(bars([grid(steps: 4, restart: true, every: 6), grid()]), 6, "a round and a half, then again")
    }

    // MARK: §1.3 the moves

    private let first = ReelLoop(startBar: 0, bars: 8)

    func testStepsAreWholeLoopLengthsFromTheFirstLoop() {
        XCTAssertEqual(reelStep(first, by: 1, headBar: 100), ReelLoop(startBar: 8, bars: 8), "the next loop starts where the first one ends and ends at twice that")
        XCTAssertEqual(reelStep(first, by: 3, headBar: 100), ReelLoop(startBar: 24, bars: 8))
        XCTAssertEqual(reelStep(ReelLoop(startBar: 24, bars: 8), by: -2, headBar: 100), ReelLoop(startBar: 8, bars: 8))
    }
    func testStepsStopAtTheFirstLoopAndAtTheOneBeingRecorded() {
        XCTAssertEqual(reelStep(first, by: -1, headBar: 100), first)
        XCTAssertEqual(reelStep(first, by: 99, headBar: 20), ReelLoop(startBar: 16, bars: 8), "bar 21 is being recorded: loop 17–24 is the last")
        XCTAssertEqual(reelStep(first, by: 1, headBar: 7), first, "the first loop is still being recorded")
        XCTAssertEqual(reelStep(first, by: 1, headBar: 8), ReelLoop(startBar: 8, bars: 8))
    }
    func testANudgeMovesOneBarAndTheGridGoesWithIt() {
        let n = reelNudge(first, by: 1, headBar: 100)
        XCTAssertEqual(n, ReelLoop(startBar: 1, bars: 8))
        XCTAssertEqual(reelStep(n, by: 1, headBar: 100), ReelLoop(startBar: 9, bars: 8), "2–9 steps to 10–17")
        XCTAssertEqual(reelStep(reelStep(n, by: 1, headBar: 100), by: -9, headBar: 100), n, "and back to 2–9, not to 1–8")
        XCTAssertEqual(reelNudge(n, by: -1, headBar: 100), first)
        XCTAssertEqual(reelNudge(first, by: -1, headBar: 100), first, "never before the tape starts")
        XCTAssertEqual(reelNudge(ReelLoop(startBar: 5, bars: 8), by: 1, headBar: 5), ReelLoop(startBar: 5, bars: 8), "never into a bar that has not come yet")
    }
    func testHalvingAndDoublingKeepTheStart() {
        let l = ReelLoop(startBar: 4, bars: 4)
        XCTAssertEqual(reelDoubled(l), ReelLoop(startBar: 4, bars: 8), "bars 5–8 become 5–12, not 1–8")
        XCTAssertEqual(reelHalved(l), ReelLoop(startBar: 4, bars: 2))
        XCTAssertEqual(reelHalved(ReelLoop(startBar: 4, bars: 1)).bars, 1)
        XCTAssertEqual(reelHalved(ReelLoop(startBar: 0, bars: 5)).bars, 3, "always whole bars: an odd length rounds up")
        XCTAssertEqual(reelDoubled(ReelLoop(startBar: 0, bars: 64)).bars, 64)
        XCTAssertFalse(reelCanDouble(ReelLoop(startBar: 0, bars: 33)))
    }
    func testAnyWalkStaysOnTheTape() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            var head = Int.random(in: 0...200, using: &rng)
            var l = reelLoop(holding: head, bars: Int.random(in: 1...64, using: &rng), gridBar: Int.random(in: -500...500, using: &rng))
            for _ in 0..<60 {
                head += Int.random(in: 0...2, using: &rng)
                switch Int.random(in: 0..<5, using: &rng) {
                case 0: l = reelStep(l, by: Int.random(in: -5...5, using: &rng), headBar: head)
                case 1: l = reelNudge(l, by: Int.random(in: -3...3, using: &rng), headBar: head)
                case 2: l = reelHalved(l)
                case 3: l = reelDoubled(l)
                default: l = reelStripLoop(atX: CGFloat.random(in: -50...900, using: &rng), width: 800, current: l, headBar: head)
                }
                XCTAssertGreaterThanOrEqual(l.startBar, 0); XCTAssertLessThanOrEqual(l.startBar, head, "a loop always starts on something recorded")
                XCTAssertTrue((1...64).contains(l.bars))
            }
        }
    }

    // MARK: §1.4 which loop it opens on

    func testTheOpeningLoopHoldsTheRecordingHead() {
        XCTAssertEqual(reelLoop(holding: 0, bars: 8, gridBar: 0), first)
        XCTAssertEqual(reelLoop(holding: 19, bars: 8, gridBar: 0), ReelLoop(startBar: 16, bars: 8))
    }
    func testItLinesUpWithTheRunTheHostIsIn() {
        XCTAssertEqual(reelLoop(holding: 15, bars: 8, gridBar: 11), ReelLoop(startBar: 11, bars: 8), "stopped in bar 11, played again from the top: the loop starts where the song does")
        XCTAssertEqual(reelLoop(holding: 20, bars: 8, gridBar: 11), ReelLoop(startBar: 19, bars: 8))
        XCTAssertEqual(reelLoop(holding: 6, bars: 8, gridBar: -4), ReelLoop(startBar: 4, bars: 8), "a first run that began at the host's bar 5")
        XCTAssertEqual(reelLoop(holding: 2, bars: 8, gridBar: -4), first, "a loop that would start before the tape does starts at its first bar")
    }

    // MARK: §6 the strip

    func testTheStripsScaleHoldsStillWhileYouScrub() {
        for start in stride(from: 0, through: 40, by: 8) {
            XCTAssertEqual(reelStripBars(ReelLoop(startBar: start, bars: 8), headBar: 43), 48, "every loop of the grid sees the same strip")
        }
    }
    func testScrubbingPicksWholeLoopsUnderTheFinger() {
        let l = ReelLoop(startBar: 16, bars: 8)                                  // the strip is 48 bars over 480 pt: 10 pt a bar
        XCTAssertEqual(reelStripLoop(atX: 5, width: 480, current: l, headBar: 43), ReelLoop(startBar: 0, bars: 8))
        XCTAssertEqual(reelStripLoop(atX: 79, width: 480, current: l, headBar: 43), ReelLoop(startBar: 0, bars: 8))
        XCTAssertEqual(reelStripLoop(atX: 81, width: 480, current: l, headBar: 43), ReelLoop(startBar: 8, bars: 8))
        XCTAssertEqual(reelStripLoop(atX: 200, width: 480, current: l, headBar: 43), l, "a finger on the loop leaves it where it is")
        XCTAssertEqual(reelStripLoop(atX: 9999, width: 480, current: l, headBar: 43), ReelLoop(startBar: 40, bars: 8), "off the end: the one being recorded")
        XCTAssertEqual(reelStripLoop(atX: -40, width: 480, current: l, headBar: 43), ReelLoop(startBar: 0, bars: 8))
    }
    func testScrubbingANudgedLoopKeepsItsGrid() {
        let l = ReelLoop(startBar: 3, bars: 8)
        XCTAssertEqual(reelStripLoop(atX: 0, width: 510, current: l, headBar: 43), l, "bars 1–3 are before the first loop of this grid")
        XCTAssertEqual(reelStripLoop(atX: 120, width: 510, current: l, headBar: 43), ReelLoop(startBar: 11, bars: 8))
    }
    func testTheWindowIsWhereTheLoopIsAndNeverTooThinToSee() {
        let w = reelStripWindow(ReelLoop(startBar: 16, bars: 8), stripBars: 48, width: 480)
        XCTAssertEqual(w.x, 160, accuracy: 1e-9); XCTAssertEqual(w.w, 80, accuracy: 1e-9)
        let thin = reelStripWindow(ReelLoop(startBar: 4000, bars: 1), stripBars: 4001, width: 480)
        XCTAssertEqual(thin.w, ReelStripMetrics.minWindowW); XCTAssertLessThanOrEqual(thin.x + thin.w, 480.0001)
    }
    func testLoopLinesFollowTheGridAndVanishWhenTheyWouldSmear() {
        XCTAssertEqual(reelStripLines(ReelLoop(startBar: 11, bars: 8), stripBars: 27, width: 270), [30, 110, 190])
        XCTAssertEqual(reelStripLines(ReelLoop(startBar: 0, bars: 1), stripBars: 1000, width: 500), [])
    }
    func testActivityIsMeasuredAgainstEachOutputsOwnPeak() {
        var c = [[UInt16]](repeating: [UInt16](repeating: 0, count: 8), count: 4)
        c[0][0] = 10; c[0][7] = 5; c[2][4] = 1
        let a = reelStripActivity(counts: c, beats: 8, bins: 4)
        XCTAssertEqual(a[0], [1, 0, 0, 0.5]); XCTAssertEqual(a[2], [0, 0, 1, 0]); XCTAssertEqual(a[1], [0, 0, 0, 0])
        XCTAssertEqual(reelStripActivity(counts: c, beats: 0, bins: 4), [[], [], [], []])
        for n in 1...300 { XCTAssertEqual(reelStripActivity(counts: [[UInt16](repeating: 3, count: n)], beats: Double(n), bins: n)[0], [Double](repeating: 1, count: n), "\(n) beats, \(n) bins: one each, no beat doubled up beside a gap") }
        XCTAssertEqual(reelStripBins(beats: 32, width: 800), 32, "a short session: one bar a beat, side by side"); XCTAssertEqual(reelStripBins(beats: 7200, width: 800), 266); XCTAssertEqual(reelStripBins(beats: 0, width: 800), 1)
    }

    // MARK: §6 the page's frames

    func testTheRollsTakeMostOfThePage() {
        for size in [CGSize(width: 1194, height: 760), CGSize(width: 834, height: 1090), CGSize(width: 1366, height: 950), CGSize(width: 744, height: 1040)] {
            let L = reelPageLayout(size: size, silent: [false, false, false, false], hasKeeps: true)
            let rolls = L.lanes.reduce(0) { $0 + $1.height }
            XCTAssertGreaterThan(rolls / size.height, 0.6, "\(size)")
            XCTAssertFalse(L.belowFloor); XCTAssertFalse(L.tight)
        }
    }
    func testNothingOverlapsAtAnySize() {
        for w in stride(from: CGFloat(340), through: 1400, by: 53) { for h in stride(from: CGFloat(320), through: 1100, by: 65) { for keeps in [false, true] {
            for silent in [[false, false, false, false], [false, false, true, true], [true, true, true, true], [true, false, true, true]] {
                let L = reelPageLayout(size: CGSize(width: w, height: h), silent: silent, hasKeeps: keeps)
                var boxes = [L.strip, L.ruler] + L.lanes
                if let k = L.keeps { boxes.append(k) }
                boxes += L.controls
                for (a, b) in zip(boxes, boxes.dropFirst()) { XCTAssertLessThanOrEqual(a.maxY, b.minY + 0.001, "\(w)×\(h) keeps \(keeps) \(silent)") }
                XCTAssertLessThanOrEqual(boxes.last!.maxY, h + 0.001); XCTAssertTrue(boxes.allSatisfy { $0.minX >= 0 && $0.maxX <= w + 0.001 })
            }
        } } }
    }
    func testAnOutputThatNeverPlayedIsThinAndTheOthersShareItsRoom() {
        let size = CGSize(width: 1194, height: 760)
        let all = reelPageLayout(size: size, silent: [false, false, false, false], hasKeeps: false)
        let two = reelPageLayout(size: size, silent: [false, false, true, true], hasKeeps: false)
        XCTAssertEqual(two.lanes[2].height, ReelPageMetrics.quietH); XCTAssertEqual(two.lanes[3].height, ReelPageMetrics.quietH)
        XCTAssertEqual(two.lanes[0].height, two.lanes[1].height); XCTAssertGreaterThan(two.lanes[0].height, all.lanes[0].height * 1.7)
        XCTAssertEqual(two.lanes[3].maxY, all.lanes[3].maxY, accuracy: 0.01, "the block of rolls stays the same size")
        XCTAssertEqual(reelPageLayout(size: size, silent: [true, true, true, true], hasKeeps: false).quiet, [false, false, false, false], "all four silent: none is thin")
    }
    func testTheControlsTakeTwoRowsWhenOneDoesNotFit() {
        XCTAssertEqual(reelPageLayout(size: CGSize(width: 1194, height: 760), silent: [], hasKeeps: false).controls.count, 1)
        XCTAssertEqual(reelPageLayout(size: CGSize(width: 834, height: 1090), silent: [], hasKeeps: false).controls.count, 2)
        XCTAssertTrue(reelPageLayout(size: CGSize(width: 400, height: 600), silent: [], hasKeeps: false).tight)
        XCTAssertFalse(reelPageLayout(size: CGSize(width: 744, height: 1000), silent: [], hasKeeps: false).tight)
    }
    func testPitchesFrameToWholeOctaves() {
        XCTAssertTrue(reelRollPitches([]) == (48, 72)); XCTAssertTrue(reelRollPitches([60]) == (60, 72)); XCTAssertTrue(reelRollPitches([59, 61]) == (48, 72)); XCTAssertTrue(reelRollPitches([36, 72]) == (36, 72))
        XCTAssertTrue(reelRollPitches([127]) == (120, 132))
    }
    func testANotesBoxIsOnItsRoll() {
        let size = CGSize(width: 800, height: 120)
        let a = reelNoteBox(ReelNote(output: 0, pitch: 60, vel: 90, start: 0, end: 16), lo: 60, hi: 72, span: 32, size: size), b = reelNoteBox(ReelNote(output: 0, pitch: 72, vel: 90, start: 31.99, end: 32), lo: 60, hi: 72, span: 32, size: size)
        XCTAssertEqual(a.minX, 0); XCTAssertEqual(a.width, 400, accuracy: 0.001); XCTAssertLessThanOrEqual(a.maxY, 120); XCTAssertGreaterThanOrEqual(b.minY, 0); XCTAssertLessThan(b.midY, a.midY, "higher notes sit higher")
        XCTAssertEqual(reelNoteBox(ReelNote(output: 0, pitch: 60, vel: 90, start: 4, end: 5, ringing: true), to: 20, lo: 60, hi: 72, span: 32, size: size).maxX, 500, accuracy: 0.001, "still sounding: drawn as far as the recording has got")
        XCTAssertGreaterThanOrEqual(b.width, 2, "never too short to see")
    }
    func testRulerNumbersNeverTouch() {
        XCTAssertEqual(reelRulerEvery(bars: 8, width: 800), 1); XCTAssertEqual(reelRulerEvery(bars: 64, width: 800), 4); XCTAssertEqual(reelRulerEvery(bars: 1, width: 10), 1)
    }

    // MARK: §5 the export choice

    func testFiveTogglesMakeUpToFiveFiles() {
        var c = ReelExportChoice()
        let ac = [true, false, true, false]
        XCTAssertEqual(c.files(sounding: ac), [.master], "as it was: one combined file")
        c.outputs[0] = true; c.outputs[2] = true
        XCTAssertEqual(c.files(sounding: ac), [.master, .output(0), .output(2)])
        c.outputs[1] = true
        XCTAssertEqual(c.files(sounding: ac), [.master, .output(0), .output(2)], "B has nothing in this loop: no file")
        c.master = false
        XCTAssertEqual(c.files(sounding: ac), [.output(0), .output(2)])
        XCTAssertEqual(ReelExportChoice(master: false).files(sounding: ac), [])
        XCTAssertEqual(ReelExportChoice(master: true, outputs: [true, true, true, true]).files(sounding: [false, false, false, false]), [], "an empty loop makes nothing")
        XCTAssertEqual(ReelExportChoice(master: true, outputs: [true, true, true, true]).files(sounding: [true, true, true, true]).map { $0.label }, ["Master", "A", "B", "C", "D"])
    }

    // MARK: the words

    func testWords() {
        XCTAssertEqual(reelLoopLabel(ReelLoop(startBar: 8, bars: 8)), "BARS 9\u{2013}16"); XCTAssertEqual(reelLoopLabel(ReelLoop(startBar: 2, bars: 1)), "BAR 3")
        XCTAssertEqual(reelLengthLabel(8), "8 BARS"); XCTAssertEqual(reelLengthLabel(1), "1 BAR")
        XCTAssertEqual(reelStripSpoken(first, live: true, playing: true), "bars 1 to 8, recording now"); XCTAssertEqual(reelStripSpoken(first, live: true, playing: false), "bars 1 to 8, part recorded")
        XCTAssertEqual(reelStripSpoken(ReelLoop(startBar: 2, bars: 1), live: false, playing: true), "bar 3, looping")
        XCTAssertEqual(reelRollSpoken(output: 0, notes: 12), "Output A, 12 notes"); XCTAssertEqual(reelRollSpoken(output: 3, notes: 0), "Output D, nothing in this loop")
        XCTAssertEqual(reelExportButtonLabel(3), "EXPORT 3"); XCTAssertEqual(reelExportButtonLabel(0), "EXPORT")
        XCTAssertEqual(reelExportSpoken(1, first), "Export bars 1 to 8, 1 file"); XCTAssertEqual(reelExportSpoken(0, first), "Export, nothing chosen")
    }

    // MARK: the page's decisions (`ReelPageModel`)

    /// A stand-in engine that does exactly what it is told, at once.
    private struct Engine {
        var s = ReelEngineState()
        mutating func take(_ c: ReelCommand?, _ m: ReelPageModel) {
            guard let c else { return }
            if c == .fill { return }
            s.rangeStart = m.loop.startBeat(4); s.rangeEnd = m.loop.endBeat(4)
            s.armed = c == .arm; s.looping = c != .arm
        }
        /// Play on to `beat`; the armed range flips when its end is reached.
        mutating func play(to beat: Double) { s.playing = true; s.headBeat = beat; s.tapeEndBeat = beat; if s.armed, beat >= s.rangeEnd { s.armed = false; s.looping = true } }
    }
    private func poll(_ m: inout ReelPageModel, _ e: inout Engine, bars: Int = 8) -> ReelCommand? { let c = m.poll(e.s, defaultBars: { bars }); e.take(c, m); return c }

    func testAnEmptyTapeSeatsNothingAndTheFirstNotesDo() {
        var m = ReelPageModel(), e = Engine()
        XCTAssertNil(poll(&m, &e)); XCTAssertFalse(m.seated); XCTAssertNil(m.step(1)); XCTAssertNil(m.nudge(1)); XCTAssertNil(m.backToLive())
        e.play(to: 1)
        XCTAssertEqual(poll(&m, &e), .arm); XCTAssertEqual(m.loop, first); XCTAssertEqual(m.mode, .live)
    }
    func testTheLiveLoopFillsThenComesRound() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 10); XCTAssertEqual(poll(&m, &e), .arm)
        e.play(to: 11); XCTAssertEqual(poll(&m, &e), .fill, "more of it is recorded")
        XCTAssertNil(poll(&m, &e), "nothing new: nothing to do")
        e.play(to: 32.1); XCTAssertEqual(poll(&m, &e), .fill); XCTAssertEqual(m.mode, .tape, "bar 9: the loop has come round")
        e.play(to: 33); XCTAssertNil(poll(&m, &e), "the loop is whole: the recording growing past it changes nothing"); XCTAssertEqual(m.loop, first)
    }
    func testSteppingBackLoopsAtOnceAndForwardOntoTheLiveLoopHandsBack() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 70); _ = poll(&m, &e)
        XCTAssertEqual(m.loop.startBar, 16)
        let back = m.step(-1); e.take(back, m)
        XCTAssertEqual(back, .show); XCTAssertEqual(m.mode, .tape); XCTAssertEqual(m.loop.startBar, 8)
        let on = m.step(1); e.take(on, m)
        XCTAssertEqual(on, .arm); XCTAssertEqual(m.mode, .live)
        XCTAssertNil(m.step(1), "nothing after the live loop"); XCTAssertFalse(m.canStepForward); XCTAssertTrue(m.canStepBack)
    }
    func testNudgingAndResizingWhileLoopingSlidesTheEdges() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 100); _ = poll(&m, &e); e.take(m.step(-2), m)                // bars 9–16
        XCTAssertEqual(m.nudge(1), .slide); XCTAssertEqual(m.loop, ReelLoop(startBar: 9, bars: 8))
        XCTAssertEqual(m.halve(), .slide); XCTAssertEqual(m.loop, ReelLoop(startBar: 9, bars: 4))
        XCTAssertEqual(m.double(), .slide); XCTAssertEqual(m.double(), .slide)
        XCTAssertEqual(m.loop, ReelLoop(startBar: 9, bars: 16)); XCTAssertEqual(m.mode, .tape)
        XCTAssertEqual(m.double(), .slide); XCTAssertEqual(m.mode, .tape, "×2 past what is recorded keeps looping: the rest fills in long before the playhead gets there")
        e.take(.slide, m); e.play(to: 101); XCTAssertEqual(poll(&m, &e), .fill)
    }
    func testResizingTheLiveLoopStaysLiveUnlessItIsAlreadyWhole() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 20); _ = poll(&m, &e)                                        // bars 1–8, in bar 6
        XCTAssertEqual(m.double(), .arm); XCTAssertEqual(m.loop.bars, 16); XCTAssertEqual(m.mode, .live)
        XCTAssertEqual(m.halve(), .arm)
        XCTAssertEqual(m.halve(), .show, "bars 1–4 are all there: loop them"); XCTAssertEqual(m.mode, .tape)
    }
    func testAKeepBringsBackItsExactLoop() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 200); _ = poll(&m, &e)
        XCTAssertEqual(m.load(startBeat: 20, endBeat: 32), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 5, bars: 3))
        XCTAssertNil(m.load(startBeat: 20, endBeat: 32), "already on it")
    }
    func testTheTapePillGoesBackToTheLoopBeingRecordedOnTheSameGrid() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 170); _ = poll(&m, &e); e.take(m.step(-3), m); e.take(m.nudge(2), m)
        XCTAssertEqual(m.loop.startBar, 18); XCTAssertEqual(m.backToLive(), .arm); XCTAssertEqual(m.loop, ReelLoop(startBar: 42, bars: 8)); XCTAssertEqual(m.mode, .live)
        XCTAssertNil(m.backToLive(), "already live")
    }
    func testPlayAgainFromTheTopReseatsALiveLoopButNotOneYouAreLooping() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 40.5); _ = poll(&m, &e)                                     // stopped in bar 11
        e.s.playing = false; _ = poll(&m, &e)
        e.s.runShiftBars = 11; e.play(to: 45)
        XCTAssertEqual(poll(&m, &e), .arm); XCTAssertEqual(m.loop, ReelLoop(startBar: 11, bars: 8), "the loop starts where the song does")
        e.play(to: 90); _ = poll(&m, &e); e.take(m.step(-1), m)
        let held = m.loop
        e.s.runShiftBars = 30; e.play(to: 121); _ = poll(&m, &e)
        XCTAssertEqual(m.loop, held); XCTAssertEqual(m.mode, .tape)
    }
    func testAStopAndResumeInPlaceKeepsANudgedLiveLoop() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 50); _ = poll(&m, &e); e.take(m.nudge(1), m)
        let nudged = m.loop
        e.s.playing = false; _ = poll(&m, &e); e.play(to: 51); _ = poll(&m, &e)
        XCTAssertEqual(m.loop, nudged)
    }
    func testOpenedWhileStoppedExactlyAtALoopsEndShowsTheLoopJustFinished() {
        var m = ReelPageModel(), e = Engine()
        e.s.headBeat = 64; e.s.tapeEndBeat = 64
        XCTAssertEqual(poll(&m, &e), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 8, bars: 8)); XCTAssertEqual(m.mode, .tape)
    }
    func testALostRequestIsAskedForAgainButNotTheMomentAfterATap() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 100); _ = poll(&m, &e)
        _ = m.step(-1)                                                          // …and the engine never hears it
        XCTAssertNil(m.poll(e.s, defaultBars: { 8 }), "it may be on its way")
        XCTAssertEqual(poll(&m, &e), .show, "two polls later it is not: ask again")
        XCTAssertNil(poll(&m, &e))
        _ = m.backToLive(); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertEqual(poll(&m, &e), .arm, "the same for going back to live")
    }
    func testTheLineGoesWhereThePlayerWill() {
        let a = ReelLoop(startBar: 8, bars: 4), b = ReelLoop(startBar: 16, bars: 4)          // beats 32–48 and 64–80
        func after(_ c: ReelCommand, _ to: ReelLoop, _ at: Double, live: Bool = false, playing: Bool = true) -> Double { reelLineAfter(c, from: a, to: to, at: at, live: live, head: 200, playing: playing, barBeats: 4) }
        XCTAssertEqual(after(.show, b, 37), 69, "five beats in stays five beats in"); XCTAssertEqual(after(.show, ReelLoop(startBar: 16, bars: 1), 37), 65, "a shorter loop: the same beat of the bar")
        XCTAssertEqual(after(.show, b, 205, live: true), 77, "from live: where the live engine is in a loop laid from there"); XCTAssertEqual(after(.show, b, 37, playing: false), 64)
        XCTAssertEqual(after(.slide, ReelLoop(startBar: 9, bars: 4), 37), 37, "still in it: it does not move"); XCTAssertEqual(after(.slide, ReelLoop(startBar: 9, bars: 4), 33), 49, "no longer: round to the same place on the grid")
        XCTAssertEqual(after(.arm, b, 37), 200); XCTAssertEqual(after(.fill, a, 37), 37)
    }
    func testANewTimeSignatureOrAClearedTapeStartsOver() {
        var m = ReelPageModel(), e = Engine()
        e.play(to: 100); _ = poll(&m, &e); e.take(m.step(-2), m)
        e.s.barBeats = 3
        XCTAssertEqual(m.poll(e.s, defaultBars: { 11 }), .arm); XCTAssertEqual(m.loop, ReelLoop(startBar: 33, bars: 11), "bars are 3 beats now")
        e.s = ReelEngineState(); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertFalse(m.seated)
        e.play(to: 2); XCTAssertEqual(poll(&m, &e), .arm); XCTAssertEqual(m.loop, first)
    }
}
