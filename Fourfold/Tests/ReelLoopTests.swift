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
        XCTAssertEqual(reelStep(first, by: 1, lastBar: 100), ReelLoop(startBar: 8, bars: 8), "the next loop starts where the first one ends and ends at twice that")
        XCTAssertEqual(reelStep(first, by: 3, lastBar: 100), ReelLoop(startBar: 24, bars: 8))
        XCTAssertEqual(reelStep(ReelLoop(startBar: 24, bars: 8), by: -2, lastBar: 100), ReelLoop(startBar: 8, bars: 8))
    }
    func testStepsStopAtTheFirstLoopAndAtTheLastWithAnythingInIt() {
        XCTAssertEqual(reelStep(first, by: -1, lastBar: 100), first)
        XCTAssertEqual(reelStep(first, by: 99, lastBar: 20), ReelLoop(startBar: 16, bars: 8), "bar 21 is the last recorded: loop 17–24 is the last")
        XCTAssertEqual(reelStep(first, by: 1, lastBar: 7), first, "the session ends with the first loop: there is no empty one after it")
        XCTAssertEqual(reelStep(first, by: 1, lastBar: 8), ReelLoop(startBar: 8, bars: 8))
    }
    func testANudgeMovesOneBarAndTheGridGoesWithIt() {
        let n = reelNudge(first, by: 1, lastBar: 100)
        XCTAssertEqual(n, ReelLoop(startBar: 1, bars: 8))
        XCTAssertEqual(reelStep(n, by: 1, lastBar: 100), ReelLoop(startBar: 9, bars: 8), "2–9 steps to 10–17")
        XCTAssertEqual(reelStep(reelStep(n, by: 1, lastBar: 100), by: -9, lastBar: 100), n, "and back to 2–9, not to 1–8")
        XCTAssertEqual(reelNudge(n, by: -1, lastBar: 100), first)
        XCTAssertEqual(reelNudge(first, by: -1, lastBar: 100), first, "never before the session starts")
        XCTAssertEqual(reelNudge(ReelLoop(startBar: 5, bars: 8), by: 1, lastBar: 5), ReelLoop(startBar: 5, bars: 8), "never past its last bar")
    }
    func testHalvingAndDoublingKeepTheStart() {
        let l = ReelLoop(startBar: 4, bars: 4)
        XCTAssertEqual(reelDoubled(l), ReelLoop(startBar: 4, bars: 8), "bars 5–8 become 5–12, not 1–8")
        XCTAssertEqual(reelHalved(l), ReelLoop(startBar: 4, bars: 2))
        XCTAssertEqual(reelHalved(ReelLoop(startBar: 4, bars: 1)).bars, 1)
        XCTAssertEqual(reelHalved(ReelLoop(startBar: 0, bars: 5)).bars, 3, "always whole bars: an odd length rounds up")
        XCTAssertEqual(reelDoubled(ReelLoop(startBar: 0, bars: 64)).bars, 128); XCTAssertEqual(reelDoubled(ReelLoop(startBar: 0, bars: 1024)).bars, 1024, "Paul 2027-01-02, from 64")
        XCTAssertFalse(reelCanDouble(ReelLoop(startBar: 0, bars: 513)))
    }
    func testALongerWindowIsNotOfferedPastTheEndOfTheSession() {                          // the limit was 64; at 1024 a few taps too many would have been half an hour of silence
        var (m, e) = opened(after: 400); e.play(8); _ = poll(&m, &e)                        // 102 bars by the time it loops
        var bars = [m.loop.bars]; while m.canDouble, bars.count < 20 { XCTAssertNotNil(m.double()); bars.append(m.loop.bars) }
        XCTAssertEqual(bars.last, 128, "the first that holds the last bar: \(bars)"); XCTAssertNil(m.double()); XCTAssertEqual(m.loop.bars, 128); XCTAssertNotNil(m.halve()); XCTAssertTrue(m.canDouble)
    }
    func testALongWindowIsDrawnInFewBoxesAndHearsWhatItShows() {
        XCTAssertEqual([1, 8, 64].map { reelBarLineEvery(bars: $0, width: 90) }, [1, 1, 1], "up to 64 as it was"); XCTAssertEqual([128, 256, 1024].map { reelBarLineEvery(bars: $0, width: 720) }, [2, 4, 16])
        var rng = SeededRNG(seed: 0x1024)
        for bars in [1, 64, 300, 1024] {
            let span = Double(bars * 4), notes = (0..<(bars * 12)).map { i -> ReelNote in
                let a = Double.random(in: 0..<span, using: &rng), long = i % 40 == 0
                return ReelNote(output: 0, pitch: UInt8.random(in: 36...70, using: &rng), vel: UInt8.random(in: 1...127, using: &rng), start: a, end: min(span, a + (long ? Double.random(in: 4...300, using: &rng) : Double.random(in: 0.01...4, using: &rng))), lane: [nil, 0, 1, 2, 3][i % 5])
            }
            let r = ReelRoll(notes: notes)
            for at in (0..<200).map({ _ in Double.random(in: 0..<span, using: &rng) }) + notes.prefix(40).flatMap({ [$0.start, $0.end] }) { XCTAssertEqual(r.sounding(at: at), notes.filter { $0.start <= at && $0.end > at }) }
            let v = ReelView(span: span), size = CGSize(width: 1080, height: 120), ink = reelRollInk(notes, lo: r.lo, hi: r.hi, view: v, size: size)
            XCTAssertLessThanOrEqual(ink.count, 5 * 8, "a few fills, however many notes")
            for n in notes {                                                                // every note is under a box of its lane, at its pitch, struck at least as hard
                let b = reelNoteBox(n, lo: r.lo, hi: r.hi, view: v, size: size), x = min(size.width - 0.5, b.minX.rounded(.down) + 0.5)
                XCTAssertTrue(ink.contains { g in g.lane == n.lane && g.vel / 16 >= Int(n.vel) / 16 && g.boxes.contains { abs($0.minY - b.minY) < 0.01 && $0.minX <= x && $0.maxX >= x } })
            }
            let under = Set(notes.map { [$0.lane ?? -1, Int($0.pitch)] }).count; XCTAssertLessThanOrEqual(ink.reduce(0) { $0 + $1.boxes.count }, under * 1080)
            if bars == 1024 { XCTAssertEqual(Set(ink.flatMap { $0.boxes.map { $0.height } }).count, 1) }
        }
    }
    func testAnyWalkStaysInTheSession() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let last = Int.random(in: 0...200, using: &rng)
            var l = ReelLoop(startBar: 0, bars: Int.random(in: 1...ReelLoopLimits.maxBars, using: &rng))
            for _ in 0..<60 {
                switch Int.random(in: 0..<6, using: &rng) {
                case 0: l = reelStep(l, by: Int.random(in: -5...5, using: &rng), lastBar: last)
                case 1: l = reelNudge(l, by: Int.random(in: -3...3, using: &rng), lastBar: last)
                case 2: l = reelHalved(l)
                case 3: l = reelDoubled(l)
                case 4: l = reelStripDragged(l, by: CGFloat.random(in: -900...900, using: &rng), width: 800, lastBar: last)
                default: l = reelStripCentred(l, atX: CGFloat.random(in: -50...900, using: &rng), width: 800, lastBar: last)
                }
                XCTAssertGreaterThanOrEqual(l.startBar, 0); XCTAssertLessThanOrEqual(l.startBar, last, "a loop always starts on something recorded")
                XCTAssertTrue((1...ReelLoopLimits.maxBars).contains(l.bars))
            }
        }
    }

    // MARK: §1.4 what it opens with, §1.5 the count

    func testAShortSessionOpensOnALoopTheRecordingFills() {
        XCTAssertEqual(reelOpeningBars(8, recorded: 100), 8); XCTAssertEqual(reelOpeningBars(8, recorded: 8), 8)
        XCTAssertEqual([7, 5, 4, 3, 2, 1, 0].map { reelOpeningBars(8, recorded: $0) }, [4, 4, 4, 2, 2, 1, 1], "halved until there is no silent tail")
        XCTAssertEqual(reelOpeningBars(11, recorded: 7), 6); XCTAssertEqual(reelOpeningBars(200, recorded: 999), 200); XCTAssertEqual(reelOpeningBars(5000, recorded: 9999), 1024); XCTAssertEqual(reelOpeningBars(0, recorded: 9), 1)
    }
    func testALoopTakesOverOnABarLineAWholeBarAway() {
        XCTAssertEqual([0, 0.5, 0.51, 3.9, 4, 16.4, -2.2, -0.1].map { reelTakeover(after: $0, barBeats: 4) }, [4, 4, 8, 8, 8, 20, 4, 4])
        XCTAssertEqual(reelTakeover(after: 7, barBeats: 3.5), 10.5); XCTAssertEqual(reelTakeover(after: 7.5, barBeats: 3.5), 14)
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            let bar = [1, 2, 3, 3.5, 4, 5, 7].randomElement(using: &rng)!, b = Double.random(in: -20...5000, using: &rng), t = reelTakeover(after: b, barBeats: bar)
            XCTAssertEqual((t / bar).rounded(), t / bar, accuracy: 1e-9); XCTAssertGreaterThanOrEqual(t - b, bar * 7 / 8 - 1e-9); XCTAssertLessThan(t - b, bar * 15 / 8 + 1e-9)
            XCTAssertEqual(reelTakeover(after: b + 9 * bar, barBeats: bar), t + 9 * bar, accuracy: 1e-6, "host beats and tape beats give the same bar line")
        }
    }
    func testTheCountRunsOutIntoTheLoopBetweenTwoReports() {
        func now(_ left: Double, _ elapsed: Double) -> ReelNow { reelNow(counting: true, startsIn: left, at: 99, span: 8, elapsed: elapsed) }
        XCTAssertEqual([0, 0.4, 0.6, 1.5, 3.4].map { now(3.5, $0) }, [.counting(4), .counting(4), .counting(3), .counting(2), .counting(1)]); XCTAssertEqual(now(4, 0), .counting(4))
        XCTAssertEqual(now(3.5, 3.75), .at(0.25), "it does not wait for the engine to say so"); XCTAssertEqual(now(1, 10), .at(1), "round again")
        XCTAssertEqual(reelNow(counting: false, startsIn: 0, at: 7.5, span: 8, elapsed: 1), .at(0.5)); XCTAssertEqual(reelNow(counting: false, startsIn: 3, at: 2, span: 8, elapsed: 0), .at(2))
    }

    // MARK: §6 the strip

    func testTheStripsScaleHoldsStillWhileYouScrub() {
        for start in stride(from: 0, through: 40, by: 8) {
            XCTAssertEqual(reelStripBars(ReelLoop(startBar: start, bars: 8), lastBar: 43), 48, "every loop of the grid sees the same strip")
        }
    }
    func testADragMovesByWholeLoopsFromWhereItTookHold() {
        let l = ReelLoop(startBar: 16, bars: 8)                                  // the strip is 48 bars over 480 pt: 10 pt a bar
        func dragged(_ dx: CGFloat, _ from: ReelLoop) -> Int { reelStripDragged(from, by: dx, width: from.startBar == 3 ? 510 : 480, lastBar: 43).startBar }
        XCTAssertEqual([0, 39, -39, 41, 119, 121, -41, -9999, 9999].map { dragged($0, l) }, [16, 16, 16, 24, 24, 32, 8, 0, 40], "to the nearest whole loop, from the first to the last with anything in it")
        XCTAssertEqual([0, 100, 130, -900].map { dragged($0, ReelLoop(startBar: 3, bars: 8)) }, [3, 11, 19, 3], "a nudged loop keeps its grid"); XCTAssertEqual(reelStripDragged(l, by: 50, width: 0, lastBar: 43), l)
    }
    func testATapBesideTheWindowCentresItOnThatBar() {                         // REEL PAGE §6.5
        func tapped(_ x: CGFloat, _ bars: Int = 8) -> Int { reelStripCentred(ReelLoop(startBar: 16, bars: bars), atX: x, width: 480, lastBar: 43).startBar }
        XCTAssertEqual([305, 0, -5, 39, 41, 400, 479, 999].map { tapped($0) }, [26, 0, 0, 0, 0, 36, 36, 36], "whole bars, inside the 44 recorded")
        XCTAssertEqual(tapped(300, 5), 26, "bar 29 of the 46 that windows of five span"); XCTAssertEqual(tapped(300, 1), 27); XCTAssertEqual(tapped(300, 64), 0, "a window longer than the tape starts with it")
    }
    func testTheStripAtTheShortestAndTheLongestTapeAndWindow() {               // REEL PAGE test 10
        for recorded in [1, 2, 3, 44, 400, 10_000] { for bars in [1, 2, 8, 64] { for start in Set([0, recorded / 2, recorded - 1]) { for width in [268, 728, 1178] as [CGFloat] {
            let l = ReelLoop(startBar: start, bars: bars), all = reelStripBars(l, lastBar: recorded - 1), w = reelStripWindow(l, stripBars: all, width: width), true_ = CGFloat(bars) / CGFloat(all) * width, middle = w.x + w.w / 2, what = "\(recorded) bars, \(start)+\(bars), \(width) pt"
            XCTAssertEqual(w.w, max(10, true_), accuracy: 1e-6, "its true width, never under 10: \(what)"); XCTAssertGreaterThanOrEqual(w.x, -1e-6, what); XCTAssertLessThanOrEqual(w.x + w.w, width + 1e-6, what)
            if true_ >= 10 { XCTAssertEqual(w.x, CGFloat(start) / CGFloat(all) * width, accuracy: 1e-6, what) }
            let reach = max(w.w / 2, 22); for d in [0, 21.9, -21.9, reach - 0.1, 0.1 - reach] { XCTAssertTrue(reelStripGrabs(l, atX: middle + d, stripBars: all, width: width), what) }; for d in [reach + 0.1, -reach - 0.1] { XCTAssertFalse(reelStripGrabs(l, atX: middle + d, stripBars: all, width: width), what) }
            for x in stride(from: 0, through: width, by: width / 13) {
                let t = reelStripCentred(l, atX: x, width: width, lastBar: recorded - 1), bar = Int((x / width * CGFloat(all)).rounded(.down))
                XCTAssertEqual(t.bars, bars); XCTAssertGreaterThanOrEqual(t.startBar, 0); XCTAssertLessThanOrEqual(t.startBar, max(0, recorded - bars), "inside the tape: \(what)")
                if t.startBar > 0, t.startBar < recorded - bars { XCTAssertEqual(t.startBar + bars / 2, bar, what) }
                let d = reelStripDragged(l, by: x - width / 2, width: width, lastBar: recorded - 1); XCTAssertEqual((d.startBar - start) % bars, 0, "whole loops: \(what)"); XCTAssertTrue(d.startBar >= 0 && d.startBar < recorded, what)
            }
        } } } }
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
    func testActivityIsStackedByLaneAgainstEachOutputsOwnPeak() {
        var c = [[UInt16]](repeating: [], count: 20)                             // four outputs of five lists: lanes 1 to 4, and those with no lane
        c[0] = [6, 0, 0, 0, 0, 0, 0, 0]; c[1] = [2, 0, 0, 0, 0, 0, 0, 4]; c[4] = [0, 2]; c[2 * 5 + 3] = [0, 0, 0, 0, 1]
        let a = reelStripActivity(counts: c, lanes: 5, beats: 8, bins: 4)
        XCTAssertEqual(a.map { $0.count }, [5, 5, 5, 5]); XCTAssertEqual(a[0][0], [0.6, 0, 0, 0]); XCTAssertEqual(a[0][1], [0.2, 0, 0, 0.4]); XCTAssertEqual(a[0][4], [0.2, 0, 0, 0], "stacked, the busiest reaches 1: 6, 2 and 2 of 10"); XCTAssertEqual(a[2][3], [0, 0, 1, 0]); XCTAssertEqual(a[1][0], [0, 0, 0, 0])
        XCTAssertEqual(reelSilent(c, lanes: 5), [false, true, false, true]); XCTAssertEqual(reelStripActivity(counts: c, lanes: 5, beats: 0, bins: 4).flatMap { $0 }.flatMap { $0 }, [])
        for n in 1...300 { XCTAssertEqual(reelStripActivity(counts: [[UInt16](repeating: 3, count: n)], lanes: 1, beats: Double(n), bins: n)[0][0], [Double](repeating: 1, count: n), "\(n) beats, \(n) bins: one each, no beat doubled up beside a gap") }
        XCTAssertEqual(reelStripBins(beats: 32, width: 800), 32, "a short session: one bar a beat, side by side"); XCTAssertEqual(reelStripBins(beats: 7200, width: 800), 266); XCTAssertEqual(reelStripBins(beats: 0, width: 800), 1)
    }

    // MARK: §6 the page's frames

    func testTheRollsTakeMostOfThePage() {
        for size in [CGSize(width: 1194, height: 760), CGSize(width: 834, height: 1090), CGSize(width: 1366, height: 950), CGSize(width: 744, height: 1040)] {
            let L = reelPageLayout(size: size, silent: [false, false, false, false], hasKeeps: true)
            let rolls = L.lanes.reduce(0) { $0 + $1.height }
            XCTAssertGreaterThan(rolls / size.height, 0.6, "\(size)")
            XCTAssertEqual(L.height, size.height, "no scrolling")
        }
    }
    func testNothingOverlapsAtAnySize() {
        XCTAssertEqual(reelPageLayout(size: CGSize(width: 760, height: 480), silent: [true, false, true, true], hasKeeps: true).height, 480, "the size the plug-in asks a host for")
        for w in stride(from: CGFloat(300), through: 1400, by: 50) { for h in stride(from: CGFloat(200), through: 1100, by: 55) { for keeps in [false, true] {
            for silent in [[false, false, false, false], [false, false, true, true], [true, true, true, true], [true, false, true, true]] {
                let L = reelPageLayout(size: CGSize(width: w, height: h), silent: silent, hasKeeps: keeps)
                var boxes = [L.strip, L.ruler] + L.lanes
                if let k = L.keeps { boxes.append(k) }
                boxes += L.controls
                for (a, b) in zip(boxes, boxes.dropFirst()) { XCTAssertLessThanOrEqual(a.maxY, b.minY + 0.001, "\(w)×\(h) keeps \(keeps) \(silent)") }
                XCTAssertEqual(boxes.last!.maxY, L.height - ReelPageMetrics.margin, accuracy: 0.001); XCTAssertTrue(boxes.allSatisfy { $0.minX >= 0 && $0.maxX <= w + 0.001 })
                XCTAssertTrue(L.lanes.allSatisfy { $0.height >= ReelPageMetrics.quietH }); XCTAssertGreaterThanOrEqual(L.height, h); if h >= 640 || w >= 548 && h >= 430 { XCTAssertEqual(L.height, h, "\(w)×\(h): it scrolls only in a window this small") }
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
    func testEveryExportToggleIsFortyFourEitherWayAndClearOfTheNotesAndOfTheNext() {        // REEL PAGE §4.4
        for w in stride(from: CGFloat(300), through: 1400, by: 110) { for h in stride(from: CGFloat(200), through: 1100, by: 45) { for silent in [[false, false, false, false], [true, true, false, true], [false, false, false, true]] {
            let L = reelPageLayout(size: CGSize(width: w, height: h), silent: silent, hasKeeps: true); for t in [(0..<4).map { L.toggle($0) }, (0..<4).map { L.onOff($0) }] {
            for (o, r) in t.enumerated() { XCTAssertGreaterThanOrEqual(r.width, 44); XCTAssertGreaterThanOrEqual(r.height, 44, "\(w)×\(h) \(o)"); XCTAssertLessThan(r.maxX, L.plotX); XCTAssertTrue(r.insetBy(dx: 0, dy: -0.001).contains(CGRect(x: r.minX, y: L.lanes[o].minY, width: 1, height: L.lanes[o].height))) }
            for (a, b) in zip(t, t.dropFirst()) { XCTAssertLessThanOrEqual(a.maxY, b.minY + 0.001, "\(w)×\(h)") }; XCTAssertLessThanOrEqual(t[3].maxY, L.keepsTouch!.minY); XCTAssertGreaterThanOrEqual(L.keepsTouch!.height, 44); XCTAssertLessThanOrEqual(L.keepsTouch!.maxY, L.controls[0].minY) }
            for o in 0..<4 { XCTAssertFalse(L.onOff(o).intersects(L.toggle(o)), "on and off, and export, are two buttons") }
        } } }
        XCTAssertEqual(ReelPageMetrics.sendGap, 6); XCTAssertGreaterThan(ReelPageMetrics.keepGap, 4 * ReelPageMetrics.sendGap, "§4.5: choosing and exporting are one group")
    }
    func testTheControlsWrapAtEverySizeAndNeverShrink() {                      // REEL PAGE §6.7
        func rows(_ window: CGFloat) -> [[ReelControl]] { reelPageLayout(size: CGSize(width: window, height: 760), silent: [], hasKeeps: false).rows }
        for ipad in [1376, 1366, 1210, 1194, 1180, 1133, 1080, 1032, 1024] as [CGFloat] { XCTAssertEqual(rows(ipad).count, 1, "\(ipad)") }
        for ipad in [834, 820, 810, 768, 744, 760] as [CGFloat] { XCTAssertEqual(rows(ipad), [[.step, .length, .start, .mode], [.keep, .export, .close]], "\(ipad)") }
        XCTAssertEqual([1000, 999, 610, 609, 548, 547, 410, 409, 340].map { rows($0).count }, [1, 2, 2, 2, 2, 3, 3, 4, 4]); XCTAssertEqual(rows(609)[1].first, .mode)
        XCTAssertEqual(ReelControl.width(ReelControl.allCases), 968); print("REEL ROWS", [ReelControl.allCases, [.step, .length, .start, .mode], [.keep, .export, .close], [.step, .length, .start], [.mode, .keep, .export, .close], [.step, .length], [.start, .mode]].map { ReelControl.width($0) })
        for w in stride(from: CGFloat(300), through: 1400, by: 1) {
            let L = reelPageLayout(size: CGSize(width: w, height: 900), silent: [], hasKeeps: false)
            XCTAssertEqual(L.rows.flatMap { $0 }, ReelControl.allCases, "\(w): every control, once, in order"); XCTAssertEqual(L.rows.count, L.controls.count); for (r, box) in zip(L.rows, L.controls) { XCTAssertLessThanOrEqual(ReelControl.width(r), box.width, "\(w)"); XCTAssertGreaterThanOrEqual(box.height, 44) }
        }
    }
    func testTheControlsTakeTwoRowsWhenOneDoesNotFit() {
        XCTAssertEqual(reelPageLayout(size: CGSize(width: 1194, height: 760), silent: [], hasKeeps: false).controls.count, 1)
        XCTAssertEqual(reelPageLayout(size: CGSize(width: 834, height: 1090), silent: [], hasKeeps: false).controls.count, 2)
    }
    func testPitchesFrameToWholeOctaves() {
        XCTAssertTrue(reelRollPitches([]) == (48, 72)); XCTAssertTrue(reelRollPitches([60]) == (60, 72)); XCTAssertTrue(reelRollPitches([59, 61]) == (48, 72)); XCTAssertTrue(reelRollPitches([36, 72]) == (36, 72))
        XCTAssertTrue(reelRollPitches([127]) == (120, 132))
    }
    func testTheLoopIsInTheMiddleOfTheRollsWithSomethingOfWhatIsAroundIt() {
        for bars in [1, 3, 8, 64] {
            let v = ReelView(span: Double(bars) * 4), l = v.loop(900)
            XCTAssertEqual(l.x, 150, accuracy: 1e-6, "\(bars) bars: the loop keeps its place"); XCTAssertEqual(l.w, 600, accuracy: 1e-6, "…and takes most of the roll")
            XCTAssertEqual(v.around, Double(bars), "a quarter of its length on either side"); XCTAssertEqual(v.x(-v.around, 900), 0, accuracy: 1e-6); XCTAssertEqual(v.x(v.span + v.around, 900), 900, accuracy: 1e-6)
        }
    }
    func testANotesBoxIsOnItsRoll() {
        let size = CGSize(width: 1200, height: 120), v = ReelView(span: 32)                                  // 8 bars and 2 on either side: 25 pt a beat, the loop from 200
        func box(_ pitch: UInt8, _ a: Double, _ b: Double) -> CGRect { reelNoteBox(ReelNote(output: 0, pitch: pitch, vel: 90, start: a, end: b), lo: 60, hi: 72, view: v, size: size) }
        let a = box(60, 0, 16), b = box(72, 31.99, 32)
        XCTAssertEqual(a.minX, 200, accuracy: 0.001); XCTAssertEqual(a.width, 400, accuracy: 0.001); XCTAssertLessThanOrEqual(a.maxY, 120); XCTAssertGreaterThanOrEqual(b.minY, 0); XCTAssertLessThan(b.midY, a.midY, "higher notes sit higher")
        XCTAssertGreaterThanOrEqual(b.width, 2, "never too short to see"); XCTAssertEqual(box(60, -8, -4).minX, 0, accuracy: 0.001); XCTAssertEqual(box(60, 36, 50).maxX, 1200, accuracy: 0.001, "nothing is drawn past the edge")
    }
    func testRulerNumbersNeverTouch() {
        XCTAssertEqual(reelRulerEvery(bars: 8, width: 800), 1); XCTAssertEqual(reelRulerEvery(bars: 64, width: 800), 4); XCTAssertEqual(reelRulerEvery(bars: 1, width: 10), 1)
        for bars in [1, 2, 3, 5, 8, 11, 32, 64] { for start in [0, 1, 7, 40] { for width in [CGFloat(300), 700, 1100] {
            let marks = reelRuler(ReelLoop(startBar: start, bars: bars), barBeats: 4, width: width), v = ReelView(span: Double(bars) * 4).loop(width)
            XCTAssertEqual(marks.first, ReelRulerMark(number: start + 1, x: v.x), "the window's first bar, as the tape counts it"); XCTAssertTrue(marks.allSatisfy { $0.number > start && $0.number <= start + bars && $0.x >= v.x - 1e-6 && $0.x < v.x + v.w }, "none outside it")
            for (a, b) in zip(marks, marks.dropFirst()) { XCTAssertEqual(Double(b.x - a.x), Double(b.number - a.number) * Double(v.w) / Double(bars), accuracy: 1e-6); XCTAssertGreaterThanOrEqual(b.x - a.x, 30, "\(bars) bars from \(start) in \(width)") }
        } } }
        XCTAssertEqual(reelRuler(ReelLoop(startBar: 368, bars: 8), barBeats: 4, width: 1200).map { $0.number }, Array(369...376), "Paul 2027-01-02: where it is on the tape, not how long it is"); XCTAssertEqual(reelStartLabel(ReelLoop(startBar: 368, bars: 8)), "BAR 369")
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

    func testAnOutputSwitchedOffIsLeftOutOfTheMasterAndRememberedAndKeepsItsOwnToggle() {       // Paul 2027-01-02
        var c = ReelExportChoice(master: true, outputs: [true, false, false, false]); XCTAssertEqual(c.heardMask, 0x0F)
        c.heard[0] = false; XCTAssertEqual(c.files(sounding: [true, true, false, false]), [.master, .output(0)]); XCTAssertEqual(c.files(sounding: [true, false, false, false]), [.output(0)], "nothing of the master is heard")
        for m in 0..<16 { c.heard = (0..<4).map { m >> $0 & 1 == 1 }; let r = ReelPageModel().remembered(c); XCTAssertEqual(ReelExportChoice(r), c); XCTAssertEqual(r.silent, m == 15 ? nil : UInt8(15 - m)); XCTAssertEqual(ReelExportChoice(try! JSONDecoder().decode(ReelRemembered.self, from: JSONEncoder().encode(r))), c) }
        XCTAssertEqual(ReelExportChoice(try! JSONDecoder().decode(ReelRemembered.self, from: Data("{\"outputs\":5,\"silent\":\"x\"}".utf8))).heardMask, 0x0F, "a session from before, or a bad field: everything is heard")
    }

    // MARK: the words

    func testTheKeptSectionsScrollOnlyWhenThereIsNoRoomForThem() {               // on iPadOS 17 a row that scrolls loses its upper edge to output D's export toggle (found 2026-12-24 by the session that landed OUT GRID)
        let near = "1217\u{2013}1224", early = "EARLIER 9\u{2013}16"
        for w in [448, 728, 912, 1158] as [CGFloat] { XCTAssertTrue(reelKeepsFit([near, near, near], width: w), "\(w)") }
        XCTAssertTrue(reelKeepsFit([], width: 1)); XCTAssertTrue(reelKeepsFit(Array(repeating: near, count: 7), width: 1158)); XCTAssertFalse(reelKeepsFit(Array(repeating: near, count: 10), width: 1158)); XCTAssertFalse(reelKeepsFit(Array(repeating: early, count: 4), width: 448))
        for n in 0..<12 { for w in stride(from: 100, to: 1300, by: 50) as StrideTo<CGFloat> where reelKeepsFit(Array(repeating: near, count: n + 1), width: w) { XCTAssertTrue(reelKeepsFit(Array(repeating: near, count: n), width: w)) } }      // one fewer always fits too
    }
    func testWords() {
        XCTAssertEqual(reelLoopLabel(ReelLoop(startBar: 8, bars: 8)), "BARS 9\u{2013}16"); XCTAssertEqual(reelLoopLabel(ReelLoop(startBar: 2, bars: 1)), "BAR 3")
        XCTAssertEqual(reelLengthLabel(8), "8 BARS"); XCTAssertEqual(reelLengthLabel(1), "1 BAR")
        XCTAssertEqual(reelStripSpoken(first, .counting), "bars 1 to 8, about to start"); XCTAssertEqual(reelStripSpoken(first, .stopped), "bars 1 to 8, stopped"); XCTAssertEqual(reelStripSpoken(ReelLoop(startBar: 2, bars: 1), .looping), "bar 3, looping"); XCTAssertEqual(reelStripSpoken(first, .looping, follow: true), "bars 1 to 8, following")
        XCTAssertEqual(reelKeepChipLabel(ReelLoop(startBar: 8, bars: 8), earlier: false), "9\u{2013}16"); XCTAssertEqual(reelKeepChipLabel(ReelLoop(startBar: 2, bars: 1), earlier: true), "EARLIER 3")
        XCTAssertEqual(reelEmptyLabel(nil), "TAPE EMPTY"); XCTAssertEqual(reelEmptyLabel((3, 8)), "3 / 8 BARS"); XCTAssertEqual(reelEmptySpoken((3, 8)), "3 of 8 bars recorded"); XCTAssertEqual(reelEmptySpoken((0, 1)), "0 of 1 bar recorded"); XCTAssertEqual(reelEmptySpoken(nil), "Tape empty")
        XCTAssertEqual([ReelStatus.live, .counting(3), .reel].map { $0.label }, ["LIVE", "3", "REEL"]); XCTAssertEqual([ReelStatus.live, .counting(2), .reel].map { $0.spoken }, ["Live", "Reel in 2", "Playing reel"])
        XCTAssertEqual(reelRollSpoken(output: 0, notes: 12), "Output A, 12 notes"); XCTAssertEqual(reelRollSpoken(output: 3, notes: 0), "Output D, nothing in this window")
        XCTAssertEqual(reelExportButtonLabel(3), "EXPORT 3"); XCTAssertEqual(reelExportButtonLabel(0), "EXPORT 0")
        XCTAssertEqual([0, 1, 2].map(reelExportSpoken), ["Export, 0 files", "Export, 1 file", "Export, 2 files"])
        XCTAssertEqual([ReelExportFile.master, .output(0), .output(3)].map(reelToggleSpoken), ["Export master", "Export output A", "Export output D"]); XCTAssertEqual([0, 3].map(reelOutputSpoken), ["Reel output A", "Reel output D"])
        let (m, _) = opened(after: 70); XCTAssertEqual(reelPhaseSpoken(.counting, m), "Reel in 6"); XCTAssertEqual(reelPhaseSpoken(.looping, m), "Playing reel, bars 1 to 8"); XCTAssertNil(reelPhaseSpoken(.stopped, m))
    }

    // MARK: the page's decisions (`ReelPageModel`)

    /// A stand-in engine that does exactly what it is told, at once: 4/4, one session from the tape's bar `first`.
    private struct Engine {
        var s = ReelEngineState(), beat = 0.0, first = 0
        private var countEnds = 0.0
        init(first: Int = 0) { self.first = first; s.endBeat = Double(first) * 4 }
        mutating func take(_ c: ReelCommand?, _ m: ReelPageModel) {
            guard let c else { return }
            if c == .fill { return }
            s.rangeStart = m.start; s.rangeEnd = m.start + m.span
            if s.looping || s.counting { return }
            if s.playing { s.counting = true; countEnds = reelTakeover(after: s.endBeat, barBeats: 4); s.startsIn = countEnds - s.endBeat } else { s.looping = true }
        }
        /// Play on for `beats`: recorded while the live engine is heard.
        mutating func play(_ beats: Double) {
            s.playing = true; beat += beats
            guard !s.looping else { return }
            s.endBeat += beats
            if s.counting { if s.endBeat >= countEnds { s.endBeat = countEnds; s.counting = false; s.looping = true; s.at = s.rangeStart } else { s.startsIn = countEnds - s.endBeat } }
            s.session = ReelSession(firstBar: first, bars: Int((s.endBeat / 4).rounded(.up)) - first)
        }
        mutating func stop() { s.playing = false; if s.counting { s.counting = false; s.looping = true } }
        mutating func close() { s.looping = false; s.counting = false }
    }
    private func poll(_ m: inout ReelPageModel, _ e: inout Engine, bars: Int = 8) -> ReelCommand? { let c = m.poll(e.s, defaultBars: { bars }); e.take(c, m); return c }
    /// The page, opened `beats` into a session.
    private func opened(after beats: Double, bars: Int = 8, first: Int = 0) -> (ReelPageModel, Engine) { var m = ReelPageModel(), e = Engine(first: first); e.play(beats); _ = poll(&m, &e, bars: bars); return (m, e) }

    func testItOpensOnTheFirstLoopOfTheSessionAndCountsIn() {
        var (m, e) = opened(after: 70)
        XCTAssertTrue(m.seated); XCTAssertEqual(m.loop, first, "however far the session has got"); XCTAssertEqual(m.phase, .counting); XCTAssertEqual(m.startsIn, 6, "bar 18 is half gone: bar 20")
        e.play(6); XCTAssertEqual(poll(&m, &e), .fill, "read once more, to the last note-off"); XCTAssertEqual(m.phase, .looping); XCTAssertNil(poll(&m, &e))
    }
    func testTheTimelineDoesNotGrowWhileTheReelIsOpen() {
        var (m, e) = opened(after: 70)
        XCTAssertEqual(m.session, ReelSession(firstBar: 0, bars: 19), "it spans what will be recorded when the loop takes over…")
        let strip = reelStripBars(m.loop, lastBar: m.session.lastBar)
        for _ in 0..<40 { e.play(1.7); _ = poll(&m, &e); XCTAssertEqual(reelStripBars(m.loop, lastBar: m.session.lastBar), strip); XCTAssertEqual(m.session.bars, 19, "…and stays there") }
    }
    func testAStepNeverLandsOnALoopWithNothingInIt() {
        var (m, e) = opened(after: 58); e.play(6); _ = poll(&m, &e)                 // the loop takes over at beat 64: exactly 16 bars
        XCTAssertEqual(m.session.bars, 16); _ = m.step(9); XCTAssertEqual(m.loop, ReelLoop(startBar: 8, bars: 8)); XCTAssertFalse(m.canStepForward); XCTAssertTrue(m.canStepBack)
        for _ in 0..<20 { _ = m.nudge(1) }; XCTAssertEqual(m.loop.startBar, 15); XCTAssertFalse(m.canNudgeForward)
    }
    func testAShortSessionOpensOnWhatWillBeThere() {
        XCTAssertEqual(opened(after: 9).0.loop.bars, 4, "in bar 3; the loop starts after bar 4"); XCTAssertEqual(opened(after: 1).0.loop.bars, 2); XCTAssertEqual(opened(after: 25).0.loop.bars, 8, "in bar 7: after bar 8")
        var m = ReelPageModel(), e = Engine(); e.play(9); e.stop(); XCTAssertEqual(poll(&m, &e), .show); XCTAssertEqual(m.loop.bars, 2, "stopped in bar 3: three bars and no more to come"); XCTAssertEqual(m.phase, .stopped)
    }
    func testOpenedOnNothingItLetsALoopsLengthBePlayedFirst() {
        var m = ReelPageModel(), e = Engine()
        XCTAssertNil(poll(&m, &e)); XCTAssertFalse(m.seated); XCTAssertNil(m.waitsFor); XCTAssertNil(m.step(1)); XCTAssertNil(m.nudge(1)); XCTAssertNil(m.load(startBeat: 0, endBeat: 4, session: ReelSession(firstBar: 0, bars: 9)))
        e.s.playing = true; XCTAssertNil(poll(&m, &e)); XCTAssertEqual(m.waitsFor, 8, "playing, and nothing has sounded yet")
        e.play(10); XCTAssertNil(poll(&m, &e)); XCTAssertEqual(m.waitsFor, 8); XCTAssertFalse(m.seated)
        e.play(22.1); XCTAssertEqual(poll(&m, &e), .show); XCTAssertNil(m.waitsFor); XCTAssertEqual(m.loop, first); XCTAssertEqual(m.phase, .counting)
        var s = ReelPageModel(), f = Engine(); _ = poll(&s, &f); f.play(6); XCTAssertNil(poll(&s, &f)); f.stop(); XCTAssertEqual(poll(&s, &f), .show, "stopped before that: with what there is"); XCTAssertEqual(s.loop.bars, 2)
        var l = ReelPageModel(), g = Engine(); _ = poll(&l, &g, bars: 32); g.play(33); XCTAssertEqual(poll(&l, &g, bars: 32), .show, "never longer than 8 bars"); XCTAssertEqual(l.loop.bars, 8)
    }
    func testMoreOfTheLoopOrOfWhatIsAroundItIsHandedOverWhileTheCountRuns() {
        var (m, e) = opened(after: 25)
        e.play(1); XCTAssertEqual(poll(&m, &e), .fill); XCTAssertNil(poll(&m, &e), "nothing new: nothing to do")
        e.play(6); XCTAssertEqual(poll(&m, &e), .fill, "the last of it"); XCTAssertEqual(m.phase, .looping); e.play(9); XCTAssertNil(poll(&m, &e))
        var (far, f) = opened(after: 90); f.play(1); XCTAssertNil(poll(&far, &f), "bar 23 does not show")
        var (near, g) = opened(after: 33); XCTAssertEqual(near.loop, first); g.play(1); XCTAssertEqual(poll(&near, &g), .fill, "the loop is all there, the two bars after it are not")
    }
    func testStepsAndScrubsShowNudgesAndResizesSlide() {
        var (m, e) = opened(after: 200); e.play(8); _ = poll(&m, &e)
        XCTAssertEqual(m.step(2), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 16, bars: 8)); XCTAssertEqual(m.drag(from: m.loop, by: -800, width: 800), .show); XCTAssertEqual(m.loop, first); XCTAssertNil(m.step(-1), "nothing before the first")
        XCTAssertEqual(m.nudge(1), .slide); XCTAssertEqual(m.halve(), .slide); XCTAssertEqual(m.loop, ReelLoop(startBar: 1, bars: 4)); XCTAssertEqual(m.double(), .slide); XCTAssertEqual(m.double(), .slide); XCTAssertEqual(m.loop, ReelLoop(startBar: 1, bars: 16))
        XCTAssertEqual([m.start, m.span], [4, 64])
    }
    func testAStopDuringTheCountLeavesTheLoopReady() {
        var (m, e) = opened(after: 70); e.stop(); _ = poll(&m, &e)
        XCTAssertEqual(m.phase, .stopped); XCTAssertEqual(m.session.bars, 18, "what was still to come did not"); e.play(1); XCTAssertNil(poll(&m, &e)); XCTAssertEqual(m.phase, .looping)
    }
    func testALostRequestIsAskedForAgainButNotTheMomentAfterATap() {
        var (m, e) = opened(after: 200); e.play(8); _ = poll(&m, &e)
        _ = m.step(1)                                                           // …and the engine never hears it
        XCTAssertNil(m.poll(e.s, defaultBars: { 8 }), "it may be on its way")
        XCTAssertEqual(poll(&m, &e), .show, "two polls later it is not: ask again"); XCTAssertNil(poll(&m, &e))
        e.close(); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertEqual(poll(&m, &e), .show, "the engine was reset: count in again"); XCTAssertEqual(m.phase, .counting)
    }
    func testASessionLaterOnTheTapeReadsFromBarOne() {                          // the app: an earlier sitting fills the tape's first 100 bars
        var (m, e) = opened(after: 70, first: 100); e.play(6); _ = poll(&m, &e)
        XCTAssertEqual(reelLoopLabel(m.loop), "BARS 1\u{2013}8"); XCTAssertEqual(m.start, 400); XCTAssertNil(m.step(-1), "it does not run back into the session before"); XCTAssertFalse(m.canNudgeBack)
        XCTAssertEqual(m.session, ReelSession(firstBar: 100, bars: 19)); XCTAssertEqual(m.step(1), .show); XCTAssertEqual(m.start, 432)
    }
    func testAKeepBringsBackItsExactLoopAndItsSession() {
        var (m, e) = opened(after: 70, first: 100); e.play(6); _ = poll(&m, &e)
        XCTAssertEqual(m.load(startBeat: 420, endBeat: 432, session: m.session), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 5, bars: 3)); XCTAssertNil(m.load(startBeat: 420, endBeat: 432, session: m.session), "already on it")
        let before = ReelSession(firstBar: 40, bars: 60)
        XCTAssertEqual(m.load(startBeat: 180, endBeat: 192, session: before), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 5, bars: 3), "the same bars of another session"); XCTAssertEqual(m.start, 180)
        e.take(.show, m); e.play(3); XCTAssertNil(poll(&m, &e)); XCTAssertEqual(m.session, before, "the strip stays on it"); XCTAssertTrue(m.canStepForward)
    }

    // MARK: §1.6 reopening (REEL PAGE §1; the ferry's tests 1 and 2)

    /// The page closed and opened again on engine `e`, `beats` later, with what was remembered.
    private func reopened(_ left: ReelRemembered, _ e: inout Engine, after beats: Double = 0, tape: UInt32 = 7, holding: @escaping (Double) -> ReelSession = { _ in ReelSession() }) -> ReelPageModel {
        e.close(); if beats > 0 { e.play(beats) }
        var m = ReelPageModel(left: left, tape: tape); let c = m.poll(e.s, defaultBars: { 8 }, holding: holding); e.take(c, m); return m
    }
    private func left(at bar: Int, bars: Int = 8, after beats: Double = 1000) -> (ReelRemembered, Engine) {
        var e = Engine(); e.play(beats); var m = ReelPageModel(tape: 7); _ = poll(&m, &e); e.play(8); _ = poll(&m, &e)
        while m.loop.bars < bars { _ = m.double() }; while m.loop.bars > bars { _ = m.halve() }
        _ = m.nudge(bar); XCTAssertEqual(m.loop, ReelLoop(startBar: bar, bars: bars))
        return (m.remembered(ReelExportChoice(master: false, outputs: [true, false, false, true])), e)
    }
    func testItReopensOnTheWindowItWasLeftOn() {
        var (r, e) = left(at: 199, bars: 16)                                    // "Move to bar 200, close the page, reopen it: it's at bar 200"
        for later in [0.0, 40, 400] { let m = reopened(r, &e, after: later); XCTAssertEqual(m.loop, ReelLoop(startBar: 199, bars: 16), "\(later) beats later"); XCTAssertEqual(m.phase, .counting) }
        XCTAssertEqual(ReelExportChoice(r), ReelExportChoice(master: false, outputs: [true, false, false, true]), "and the toggles as they were")
        r.follow = true; XCTAssertTrue(reopened(r, &e).follow); XCTAssertFalse(ReelPageModel().follow)
        e.stop(); XCTAssertEqual(reopened(r, &e).loop.startBar, 199, "stopped, too")
    }
    func testWhatIsRememberedSurvivesASaveAndGoesInNoPresetOrScene() throws {
        let (r, _) = left(at: 199, bars: 4)
        var d = PluginState.makeInit(); let plain = try JSONEncoder().encode(d)
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("reelView"), "a session that has never had the reel open stores nothing"); XCTAssertNil(try JSONDecoder().decode(PluginState.self, from: plain).reelView)
        fourfoldCaptureScene(0, in: &d); XCTAssertFalse(fourfoldSceneEdited(document: d)); d.reelView = r; XCTAssertFalse(fourfoldSceneEdited(document: d), "no scene is edited by it")
        XCTAssertEqual(try JSONDecoder().decode(PluginState.self, from: JSONEncoder().encode(d)).reelView, r)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let was = PresetStore.directoryOverride; PresetStore.directoryOverride = scratch; defer { PresetStore.directoryOverride = was; try? FileManager.default.removeItem(at: scratch) }
        XCTAssertTrue(PresetStore.save(d, as: "Reel")); let preset = try XCTUnwrap(PresetStore.load("Reel")); XCTAssertNil(preset.reelView); XCTAssertFalse(String(decoding: try XCTUnwrap(PresetStore.rawData(for: "Reel")), as: UTF8.self).contains("reelView"))
    }
    func testOnAnotherTapeEverythingComesBackButTheStart() {                    // §1.3: in AUM the tape goes with the plug-in
        var (r, e) = left(at: 199, bars: 16); r.follow = true
        let m = reopened(r, &e, tape: 8); XCTAssertEqual(m.loop, ReelLoop(startBar: 0, bars: 16)); XCTAssertTrue(m.follow)
        var none = r; none.tape = nil; XCTAssertEqual(reopened(none, &e).loop.startBar, 0); none = r; none.start = nil; XCTAssertEqual(reopened(none, &e).loop.startBar, 0)
    }
    func testASessionBegunSinceOpensAtItsOwnStart() {                           // the app: yesterday's bar 200 is not where today's music is
        var (r, e) = left(at: 199); XCTAssertEqual(reopened(r, &e).loop.startBar, 199, "after a relaunch, with nothing played yet")
        let there = ReelSession(firstBar: 0, bars: 252, over: true)
        e = Engine(first: 260); e.play(80); let now = reopened(r, &e, holding: { _ in there }); XCTAssertEqual(now.loop, ReelLoop(startBar: 0, bars: 8)); XCTAssertEqual(now.session.firstBar, 260)
        r.sitting = 1040                                                        // …but one it was left on after that (a keep's) is where it goes back to
        let m = reopened(r, &e, holding: { XCTAssertEqual($0, 796); return there }); XCTAssertEqual(m.loop.startBar, 199); XCTAssertEqual(m.session, there)
    }
    func testAWindowOfASessionLaterOnTheTapeComesBackToItsOwnBars() {           // review 2026-12-24, 10: every reopening had been tried on a session at the tape's bar 1
        var m = ReelPageModel(tape: 7), e = Engine(first: 100); e.play(200); _ = poll(&m, &e); e.play(8); _ = poll(&m, &e); _ = m.nudge(20); _ = m.halve()
        let r = m.remembered(ReelExportChoice()); XCTAssertEqual(r.start, 480, "a place on the tape"); XCTAssertEqual(r.sitting, 400)
        for later in [0.0, 90] { let again = reopened(r, &e, after: later); XCTAssertEqual(again.loop, ReelLoop(startBar: 20, bars: 4)); XCTAssertEqual(again.session.firstBar, 100) }
        // left on a keep's session: what is remembered is where the NEWEST began, so it comes back there, and only until something newer is begun
        let old = ReelSession(firstBar: 40, bars: 30); _ = m.load(startBeat: 200, endBeat: 216, session: old); let k = m.remembered(ReelExportChoice()); XCTAssertEqual(k.start, 200); XCTAssertEqual(k.sitting, 400)
        let back = reopened(k, &e, holding: { $0 == 200 ? old : ReelSession(firstBar: 100, bars: 60) }); XCTAssertEqual(back.loop, ReelLoop(startBar: 10, bars: 4)); XCTAssertEqual(back.session, old)
        var next = Engine(first: 200); next.play(80); XCTAssertEqual(reopened(k, &next, holding: { _ in old }).loop.startBar, 0)
    }
    func testWhatWasRememberedIsUsedOnce() {                                    // after that a tape that starts over is a new one, and the page picks its loop as it always has
        var (r, e) = left(at: 199, bars: 16); r.bars = 16; var m = reopened(r, &e); XCTAssertEqual(m.loop.startBar, 199)
        e.s = ReelEngineState(playing: true, looping: true, endBeat: 1200, session: ReelSession(firstBar: 0, bars: 300)); e.s.endBeat = 900; XCTAssertEqual(m.poll(e.s, defaultBars: { 11 }), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 0, bars: 11))
    }
    func testBarsThatAreGoneGiveWayToTheNearestThatAreNot() {                   // §1.4. No tape in use loses any today
        XCTAssertEqual(reelReopened(startBar: 199, bars: 8, recorded: 150), ReelLoop(startBar: 142, bars: 8)); XCTAssertEqual(reelReopened(startBar: 199, bars: 8, recorded: 5), ReelLoop(startBar: 1, bars: 4))
        XCTAssertEqual(reelReopened(startBar: 148, bars: 8, recorded: 150), ReelLoop(startBar: 148, bars: 8), "a window that hangs over the end was left that way"); XCTAssertEqual(reelReopened(startBar: 4, bars: 999, recorded: 0), ReelLoop(startBar: 0, bars: 1)); XCTAssertEqual(reelReopened(startBar: -3, bars: 0, recorded: 9), ReelLoop(startBar: 0, bars: 1))
        let (r, _) = left(at: 199); var e = Engine(); e.play(80); XCTAssertEqual(reopened(r, &e).loop, ReelLoop(startBar: 13, bars: 8), "20 bars and the one it is counted in over"); e.stop(); XCTAssertEqual(reopened(r, &e).loop, ReelLoop(startBar: 12, bars: 8))
    }
    func testAShortSessionReopensOnTheWindowItWasLeftOn() {                     // review 2026-12-24, 2: six bars recorded, a page on bars 1 to 4, and it came back on 1 to 8
        for (played, bars) in [(24.0, 4), (22, 4), (10, 2)] {
            var m = ReelPageModel(tape: 7), e = Engine(); e.play(played); e.stop(); _ = poll(&m, &e); XCTAssertEqual(m.loop, ReelLoop(startBar: 0, bars: bars), "\(played) beats")
            for _ in 0..<3 { m = reopened(m.remembered(ReelExportChoice()), &e); XCTAssertEqual(m.loop, ReelLoop(startBar: 0, bars: bars), "\(played) beats, reopened") }
            _ = m.nudge(1); m = reopened(m.remembered(ReelExportChoice()), &e); XCTAssertEqual(m.loop, ReelLoop(startBar: 1, bars: bars)); e.play(400); XCTAssertEqual(reopened(m.remembered(ReelExportChoice()), &e).loop, ReelLoop(startBar: 1, bars: bars), "and played on since")
        }
    }
    func testTheLengthChosenIsRememberedThroughATapeTooShortForIt() {
        var (r, _) = left(at: 0, bars: 16); var e = Engine(); e.play(9); let short = reopened(r, &e, tape: 8); XCTAssertEqual(short.loop.bars, 4); r = short.remembered(ReelExportChoice())
        XCTAssertEqual(reopened(r, &e, after: 200, tape: 8).loop.bars, 4, "on this tape: the window that was left"); XCTAssertEqual(reopened(r, &e, tape: 9).loop.bars, 16, "on another: the length that was chosen"); var cut = short; _ = cut.halve(); XCTAssertEqual(reopened(cut.remembered(ReelExportChoice()), &e, tape: 9).loop.bars, 2, "until another is")
        var w = ReelPageModel(left: r, tape: 9); XCTAssertNil(w.poll(ReelEngineState(playing: true), defaultBars: { 8 })); XCTAssertEqual(w.waitsFor, 8); XCTAssertEqual(w.remembered(ReelExportChoice()).start, r.start, "nor does an empty tape forget anything")
    }
    func testNothingRememberedOpensAsItAlwaysHas() {                            // §1.5
        XCTAssertEqual(ReelExportChoice(ReelRemembered()), ReelExportChoice(master: true, outputs: [false, false, false, false])); var e = Engine(); e.play(900)
        let m = reopened(ReelRemembered(), &e); XCTAssertEqual(m.loop, first); XCTAssertFalse(m.follow)
        for junk in ["4", "\"x\"", "[1]", "{\"start\":\"x\",\"bars\":[],\"outputs\":-4,\"tape\":1e99,\"follow\":3}"] {
            let d = try? JSONDecoder().decode(PluginState.self, from: Data(String(decoding: try! JSONEncoder().encode(PluginState.makeInit()), as: UTF8.self).dropLast().appending(",\"reelView\":\(junk)}").utf8)); XCTAssertEqual(d?.reelView, ReelRemembered(), "a session is never lost to it: \(junk)")
        }
        XCTAssertNil(ReelRemembered().bars); let odd = try! JSONDecoder().decode(ReelRemembered.self, from: Data("{\"bars\":16,\"follow\":\"x\"}".utf8)); XCTAssertEqual(odd.bars, 16, "one bad field does not take the others with it")
    }

    // MARK: the review of 2026-12-24

    func testBarsBeforeTheFirstNoteAreNotTheFirstLoop() {                       // the host ran for 20 bars before anything sounded: the page took bars 1 to 8, and cut the player off for silence
        var m = ReelPageModel(), s = ReelEngineState(playing: true, endBeat: 80); XCTAssertNil(m.poll(s, defaultBars: { 8 })); XCTAssertEqual(m.waited?.has, 0)
        s.endBeat = 86; s.session = ReelSession(firstBar: 0, bars: 22, lead: 20); XCTAssertNil(m.poll(s, defaultBars: { 8 })); XCTAssertFalse(m.seated); XCTAssertEqual(m.waited?.has, 1)
        s.endBeat = 112.1; s.session.bars = 29; XCTAssertEqual(m.poll(s, defaultBars: { 8 }), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 20, bars: 8))
        var late = ReelPageModel(); s.endBeat = 90; s.playing = false; s.session.bars = 23; XCTAssertEqual(late.poll(s, defaultBars: { 8 }), .show); XCTAssertEqual(late.loop, ReelLoop(startBar: 20, bars: 2), "what there is of it")
    }
    func testASessionThatIsOverDoesNotGrowWhileTheHostRunsOn() {                // the app: yesterday's, while today's transport runs and nothing has sounded yet
        var m = ReelPageModel(), s = ReelEngineState(playing: true, endBeat: 4000, session: ReelSession(firstBar: 10, bars: 30, over: true)); XCTAssertEqual(m.poll(s, defaultBars: { 8 }), .show); XCTAssertEqual(m.session.bars, 30)
        s.counting = true; s.startsIn = 6; s.rangeStart = 40; s.rangeEnd = 72; s.endBeat = 4001; _ = m.poll(s, defaultBars: { 8 }); XCTAssertEqual(m.session.bars, 30); XCTAssertEqual(m.loop, first)
    }
    func testTheTileDoesNotPromiseWhatPlayWillNotStart() {                      // stopped: REEL only while a reel is what PLAY starts, and a page that finds it is not asks again
        var (m, e) = opened(after: 70); e.play(6); _ = poll(&m, &e); e.stop(); _ = poll(&m, &e); XCTAssertEqual(m.status(.at(0)), .reel)
        e.close(); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertEqual(m.status(.at(0)), .live); XCTAssertEqual(m.poll(e.s, defaultBars: { 8 }), .show, "without waiting for PLAY"); XCTAssertEqual(m.status(.at(0)), .reel, "asked for")
        e.s.waiting = true; for _ in 0..<5 { XCTAssertNil(m.poll(e.s, defaultBars: { 8 }), "the app renders nothing while it is stopped: it is waiting there, and PLAY takes it"); XCTAssertEqual(m.status(.at(0)), .reel) }
        var s = ReelPageModel(), f = Engine(); f.play(40); f.stop(); XCTAssertEqual(s.poll(f.s, defaultBars: { 8 }), .show); XCTAssertEqual(s.status(.at(0)), .reel, "opened while stopped: from the first")
    }
    func testANewTimeSignatureMeasuresTheSamePlaceAgain() {
        var (m, e) = opened(after: 1000); e.play(8); _ = poll(&m, &e); e.take(m.nudge(40), m); for _ in 0..<1 { e.take(m.double(), m) }; XCTAssertEqual(m.loop, ReelLoop(startBar: 40, bars: 16)); XCTAssertNil(poll(&m, &e))
        func sign(_ bar: Double) -> ReelCommand? { e.s.barBeats = bar; e.s.session = ReelSession(firstBar: 0, bars: Int((e.s.endBeat / bar).rounded(.up))); return poll(&m, &e) }
        XCTAssertEqual(sign(2), .slide); XCTAssertEqual(m.loop, ReelLoop(startBar: 80, bars: 32)); XCTAssertEqual(m.start, 160); XCTAssertEqual(sign(4), .slide); XCTAssertEqual(m.loop, ReelLoop(startBar: 40, bars: 16)); XCTAssertNil(poll(&m, &e))
        for bar in [3, 3.5, 5, 7, 1.5] { XCTAssertEqual(sign(bar), .slide, "\(bar)"); XCTAssertEqual(m.start, 160, accuracy: bar / 2 + 1e-9); XCTAssertEqual(m.span, 64, accuracy: bar / 2 + 1e-9); XCTAssertEqual(m.remembered(ReelExportChoice()).start, 160); XCTAssertEqual(m.remembered(ReelExportChoice()).bars, 16) }
        _ = sign(4); XCTAssertEqual(m.loop, ReelLoop(startBar: 40, bars: 16), "however many there have been"); _ = sign(3); _ = m.nudge(1); let moved = m.start; _ = sign(4); XCTAssertEqual(m.start, moved, accuracy: 2, "from where it was last put")
        var (f, g) = following(3); g.s.barBeats = 3; g.s.session = ReelSession(firstBar: 0, bars: 135); XCTAssertEqual(f.poll(g.s, defaultBars: { 8 }), .carry, "FOLLOW: played on from where it is"); XCTAssertEqual(f.loop, ReelLoop(startBar: 5, bars: 11))
    }
    func testAGripTheSystemTookAwayDoesNotSpoilTheNextTouch() {                 // a drag that is cancelled never says so: the next touch took it for its own, and put the window back where that one had found it
        var (m, e) = opened(after: 1000); e.play(8); _ = poll(&m, &e); var grip = ReelGrip(); let w: CGFloat = 1000, all = reelStripBars(m.loop, lastBar: m.session.lastBar), per = w / CGFloat(all)
        func at(_ bar: CGFloat, _ y: CGFloat = 5) -> CGPoint { CGPoint(x: bar * per, y: y) }
        XCTAssertNil(grip.touch(&m, from: at(2), to: at(2).x, width: w), "taken hold of"); XCTAssertEqual(grip.touch(&m, from: at(2), to: at(19).x, width: w), .show); XCTAssertEqual(m.loop, ReelLoop(startBar: 16, bars: 8))
        _ = m.halve(); _ = m.nudge(1); XCTAssertEqual(m.loop, ReelLoop(startBar: 17, bars: 4))
        XCTAssertEqual(grip.touch(&m, from: at(79), to: at(79).x, width: w), .show); XCTAssertEqual(m.loop.bars, 4, "the window as it is"); XCTAssertEqual(m.loop.startBar + 2, 79, accuracy: 1, "centred on the tap")
        let there = m.loop; XCTAssertEqual(grip.touch(&m, from: at(79), to: at(79 + 5).x, width: w), .show, "and held there"); XCTAssertEqual(m.loop.startBar, there.startBar + 4); XCTAssertEqual(grip.touch(&m, from: at(79), to: at(79).x, width: w), .show, "and back"); XCTAssertEqual(m.loop, there)
        grip.letGo(); XCTAssertNil(grip.touch(&m, from: at(79), to: at(79).x, width: w), "the same spot again: it is on the window")
    }

    // MARK: §1.7 FOLLOW (REEL PAGE §2)

    func testThePageTurnsByWholeWindowsAndCountsFromBarOneOnceRound() {        // in bars here: the rule is the same in any unit
        func on(_ at: Double, from: Double = 4) -> Double { reelPageStart(from: from, page: 8, at: at) }
        XCTAssertEqual([4, 11.9, 12, 19.99, 20, 21.9].map { on($0) }, [4, 4, 12, 12, 20, 20]); XCTAssertEqual([0, 3.9].map { on($0, from: 20) }, [0, 0], "past the end of 22 bars it is behind the window: round to bar 1"); XCTAssertEqual([0, 7.9, 8, 16].map { on($0, from: 0) }, [0, 0, 8, 16])
        XCTAssertEqual(on(11.99999), 12, "a hair before the line is on it"); XCTAssertEqual(on(3.99999), 4); XCTAssertEqual(reelPageStart(from: 0, page: 0, at: 9), 0, "LOOP has no pages")
        XCTAssertEqual([0, 0.1, 3.9, 3.9995, 4, 17].map { reelNextLine(after: $0, barBeats: 4) }, [4, 4, 4, 8, 8, 20], "the next bar line; on one, the one after")
    }
    /// The stand-in engine in FOLLOW, `beats` into the window of a page opened after 100 bars (and one to count).
    private func following(_ beats: Double, top: Int = 4) -> (ReelPageModel, Engine) {
        var (m, e) = opened(after: 400); e.play(8); _ = poll(&m, &e); _ = m.nudge(top); XCTAssertEqual(m.set(follow: true), .carry); report(&e, m, at: Double(top) * 4 + beats); _ = m.poll(e.s, defaultBars: { 8 }); return (m, e)
    }
    private func report(_ e: inout Engine, _ m: ReelPageModel, at: Double, page: Int? = nil, waiting: Bool = false) { e.s.rangeStart = m.range.start; e.s.rangeEnd = m.range.start + m.range.span; e.s.at = at; e.s.page = Double(page ?? Int(reelPageStart(from: Double(m.loop.startBar), page: Double(m.loop.bars), at: at / 4))) * 4; e.s.waiting = waiting }
    func testFollowIsTheWholeSessionBegunAtTheWindow() {
        let (m, _) = following(3); XCTAssertEqual(m.range, ReelRange(start: 0, span: 404, top: 16, page: 32)); XCTAssertEqual(m.loop, ReelLoop(startBar: 4, bars: 8))
        var l = m; XCTAssertEqual(l.set(follow: false), .carry); XCTAssertEqual(l.range, ReelRange(start: 16, span: 32), "LOOP: the window in view"); XCTAssertNil(l.set(follow: false)); var unseated = ReelPageModel(); XCTAssertNil(unseated.set(follow: true)); XCTAssertTrue(unseated.follow)
    }
    func testThePageTurnsWithThePlayerAndIsNeverTurnedBack() {
        var (m, e) = following(3); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertFalse(m.turn(at: 47.9)); XCTAssertEqual(m.pageBar(at: 47.9), 4)
        XCTAssertTrue(m.turn(at: 48.02), "by the page's own clock, on the bar line"); XCTAssertEqual(m.loop, ReelLoop(startBar: 12, bars: 8))
        report(&e, m, at: 47.9, page: 4); XCTAssertEqual(m.poll(e.s, defaultBars: { 8 }), .fill, "the engine's last word is a moment old: it is not turned back, and the player gets its next stretch"); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertEqual(m.loop.startBar, 12)
        report(&e, m, at: 49); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); report(&e, m, at: 81, page: 20); XCTAssertEqual(m.poll(e.s, defaultBars: { 8 }), .fill, "nobody was looking: the next report turns it"); XCTAssertEqual(m.loop.startBar, 20)
        for bar in stride(from: 28, through: 100, by: 8) { XCTAssertTrue(m.turn(at: Double(bar) * 4)); XCTAssertEqual(m.loop.startBar, bar) }
        XCTAssertEqual(m.session.bars, 101); XCTAssertTrue(m.turn(at: 404.1), "past the last bar, the only one of its page"); XCTAssertEqual(m.loop.startBar, 0); report(&e, m, at: 403.9, page: 100); XCTAssertEqual(m.poll(e.s, defaultBars: { 8 }), .fill); XCTAssertEqual(m.loop.startBar, 0)
        XCTAssertEqual(m.remembered(ReelExportChoice()).start, 0); XCTAssertEqual(m.remembered(ReelExportChoice()).follow, true)
    }
    func testEveryMoveInFollowIsTheSameRequestAndThePageWaitsForItsBarLine() {
        for move: (inout ReelPageModel) -> ReelCommand? in [{ $0.step(1) }, { $0.nudge(1) }, { $0.nudge(-1) }, { $0.halve() }, { $0.double() }, { $0.drag(from: $0.loop, by: 300, width: 800) }, { $0.centre(atX: 500, width: 800) }, { $0.load(startBeat: 40, endBeat: 56, session: $0.session) }] {
            var (m, e) = following(3.5); XCTAssertNil(m.landing(from: 19.5)); XCTAssertEqual(move(&m), .show); let there = m.loop
            let l = m.landing(from: 19.5); XCTAssertEqual(l?.line, 20); XCTAssertEqual(l?.to, m.start, "the bar line playback is on its way to, and where it goes on from")
            report(&e, m, at: 19.8, page: 4, waiting: true); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertFalse(m.turn(at: 200)); XCTAssertEqual(m.loop, there, "until then the engine's window is not the page's"); for _ in 0..<9 { XCTAssertNil(m.poll(e.s, defaultBars: { 8 }), "nor is it asked again") }
            report(&e, m, at: m.start + 0.2); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertNil(m.landing(from: m.start)); XCTAssertTrue(m.turn(at: m.start + m.span + 0.1), "and then it follows from there")
        }
        var (l, _) = following(3); _ = l.set(follow: false); XCTAssertEqual(l.nudge(1), .slide); XCTAssertEqual(l.step(1), .show); XCTAssertNil(l.landing(from: 20))
    }
    func testAKeepOfAnEarlierSessionIsFollowedThroughThatOne() {                // review 2026-12-24: through that one, not the newest
        var (m, e) = following(3); let old = ReelSession(firstBar: 200, bars: 30, over: true); let was = e.s
        XCTAssertEqual(m.load(startBeat: 816, endBeat: 832, session: old), .show); XCTAssertEqual(m.range, ReelRange(start: 800, span: 120, top: 16, page: 16)); XCTAssertEqual(m.loop, ReelLoop(startBar: 4, bars: 4))
        e.s = was; e.s.waiting = true; for _ in 0..<9 { XCTAssertNil(m.poll(e.s, defaultBars: { 8 }), "on its way: not asked for again") }; XCTAssertEqual(m.line(at: 20), .away, "and until its bar line comes playback is somewhere this page does not show")
        XCTAssertEqual(m.landing(from: 21.5)?.line, 24); XCTAssertEqual(m.landing(from: 21.5)?.to, 816); report(&e, m, at: 817); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertEqual(m.line(at: 817), .at(1))
    }
    func testAPageThatHasRunFarAheadOfThePlayerIsBroughtBack() {
        var (m, e) = following(3); XCTAssertTrue(m.turn(at: 48.1)); report(&e, m, at: 47.2, page: 4); _ = m.poll(e.s, defaultBars: { 8 }); XCTAssertEqual(m.loop.startBar, 12, "a moment"); report(&e, m, at: 30, page: 4); _ = m.poll(e.s, defaultBars: { 8 }); XCTAssertEqual(m.loop.startBar, 4, "18 beats: it is wrong")
    }
    func testTheLineIsDrawnWhereItIsAndNotWhereThePageLooks() {
        let (m, _) = following(3); XCTAssertEqual(m.line(at: 19), .at(3)); XCTAssertEqual(m.line(at: 49), .at(33), "just past the edge, for the moment before the page turns"); XCTAssertEqual(m.line(at: 12), .at(-4)); XCTAssertEqual(m.line(at: 200), .away); let (t, _) = following(3, top: 0); XCTAssertEqual(t.line(at: 404 + 1), .at(1), "round again")
    }
    func testALostChangeToFollowIsAskedForAgain() {
        var (m, e) = opened(after: 400); e.play(8); _ = poll(&m, &e); _ = m.set(follow: true); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertEqual(m.poll(e.s, defaultBars: { 8 }), .carry, "the engine still loops")
        report(&e, m, at: 3); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); _ = m.set(follow: false); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertEqual(m.poll(e.s, defaultBars: { 8 }), .show)
        report(&e, m, at: 3); e.s.page = nil; XCTAssertNil(m.poll(e.s, defaultBars: { 8 }))
    }

    func testTheStatusIsWhatIsHeard() {                                        // REEL PAGE §5, test 9: from what the player reports. (Through a real Kernel: ReelLoopHostTests)
        func status(_ m: ReelPageModel, _ elapsed: Double = 0) -> ReelStatus { m.status(m.phase == .counting ? reelNow(counting: true, startsIn: m.startsIn, at: 0, span: m.span, elapsed: elapsed) : .at(0)) }
        XCTAssertEqual(status(ReelPageModel()), .live, "nothing recorded"); var (m, e) = opened(after: 70); XCTAssertEqual(status(m), .live, "asked for, and not yet counting"); _ = poll(&m, &e)
        XCTAssertEqual([0, 1.5, 5.9, 6.1].map { status(m, $0) }, [.counting(6), .counting(5), .counting(1), .reel], "on the beat, between two reports"); e.play(6); _ = poll(&m, &e); XCTAssertEqual(status(m), .reel)
        e.stop(); _ = poll(&m, &e); XCTAssertEqual(status(m), .reel, "PLAY starts it"); e.play(1); _ = poll(&m, &e); XCTAssertEqual(status(m), .reel); e.close(); _ = m.poll(e.s, defaultBars: { 8 }); XCTAssertEqual(status(m), .live, "the engine was reset: live is what is heard, whatever the page wants")
        var w = ReelPageModel(), f = Engine(); _ = poll(&w, &f); f.play(13); _ = poll(&w, &f); XCTAssertEqual(status(w), .live); XCTAssertEqual(w.waited?.has, 3); XCTAssertEqual(w.waited?.wants, 8); XCTAssertNil(m.waited)
    }

    func testTheLineGoesWhereThePlayerWill() {
        func after(_ c: ReelCommand, at: Double, from: Double = 32, to: Double, span: Double = 16, playing: Bool = true) -> Double { reelLineAfter(c, at: at, oldStart: from, newStart: to, newSpan: span, playing: playing) }
        XCTAssertEqual(after(.show, at: 5, to: 64), 5, "five beats in stays five beats in"); XCTAssertEqual(after(.show, at: 5, to: 64, span: 4), 1, "a shorter loop: the same beat of the bar"); XCTAssertEqual(after(.show, at: 5, to: 64, playing: false), 0)
        XCTAssertEqual(after(.slide, at: 5, to: 36), 1, "still in it: it stays where it is on the tape"); XCTAssertEqual(after(.slide, at: 1, to: 36), 13, "no longer: round to the same place on the grid"); XCTAssertEqual(after(.fill, at: 5, to: 32), 5)
    }
    func testAClearedTapeStartsOver() {
        var (m, e) = opened(after: 100); e.play(8); _ = poll(&m, &e); e.take(m.step(2), m); XCTAssertNil(poll(&m, &e)); XCTAssertEqual(m.loop.startBar, 16)
        e.s = ReelEngineState(); XCTAssertNil(m.poll(e.s, defaultBars: { 8 })); XCTAssertFalse(m.seated)
    }

    // MARK: §6 the split strip (Paul 2027-01-02)

    func testALongSessionsStripIsInTwoAndNothingElseMovesButDown() {
        XCTAssertFalse(reelSplits(sessionBars: 256)); XCTAssertTrue(reelSplits(sessionBars: 257))
        for (w, h) in [(1194.0, 760.0), (1210, 737), (834, 1090), (760, 480), (760, 420), (700, 400), (1194, 380)] { for keeps in [false, true] { for silent in [[false, false, false, false], [true, false, true, true]] {
            let size = CGSize(width: w, height: h), L = reelPageLayout(size: size, silent: silent, hasKeeps: keeps, split: true), was = reelPageLayout(size: size, silent: silent, hasKeeps: keeps), name = "\(w)×\(h) \(keeps) \(silent)"
            XCTAssertFalse(was.split); XCTAssertEqual(L.strip.height - was.strip.height, h < 420 ? 8 : 18, name); XCTAssertEqual(L.ruler.minY - was.ruler.minY, L.strip.height - was.strip.height, name)
            XCTAssertEqual(L.whole.minY, L.strip.minY, name); XCTAssertEqual(L.stretch.maxY, L.strip.maxY, name); XCTAssertEqual(L.times == nil, h < 420, name); XCTAssertLessThanOrEqual(L.times?.maxY ?? L.whole.maxY, L.stretch.minY, name)
            XCTAssertEqual(L.wholeTouch.minY, 0, name); XCTAssertEqual(L.wholeTouch.maxY, L.stretchTouch.minY, name); XCTAssertEqual(L.stretchTouch.maxY, L.ruler.minY, name); XCTAssertTrue(L.wholeTouch.contains(L.whole) && L.stretchTouch.maxY >= L.stretch.maxY, name)
            if h >= 420 { XCTAssertGreaterThanOrEqual(L.wholeTouch.height, 44, name); XCTAssertGreaterThanOrEqual(L.stretchTouch.height, 44, name) }
            XCTAssertEqual(L.controls.last!.maxY, L.height - 16, accuracy: 1e-9, name); for l in L.lanes { XCTAssertGreaterThanOrEqual(l.height, 40 - 1e-9, name) }
        } } }
    }

    func testTheStretchStandsStillUntilTheWindowNearsItsEnd() {
        func at(_ start: Int, _ was: ReelSpan, _ hold: ReelStretchHold = .near, bars: Int = 4) -> ReelSpan { reelStretch(ReelLoop(startBar: start, bars: bars), was: was, sessionBars: 5400, hold: hold) }
        let a = at(2157, ReelSpan()); XCTAssertEqual(a, ReelSpan(from: 2031, bars: 256), "the window in its middle")
        XCTAssertEqual(at(2250, a), a); XCTAssertEqual(at(2063, a), a); XCTAssertEqual(at(2252, a), ReelSpan(from: 2126, bars: 256), "32 bars from its end: in the middle again"); XCTAssertEqual(at(2062, a), ReelSpan(from: 1936, bars: 256))
        XCTAssertEqual(at(2160, a, .centred), ReelSpan(from: 2034, bars: 256)); XCTAssertEqual(at(2280, a, .still), a, "under a finger it doesn't move"); XCTAssertEqual(at(2300, a, .still), ReelSpan(from: 2174, bars: 256), "…unless the window has left it")
        XCTAssertEqual(at(0, a), ReelSpan(from: 0, bars: 256)); XCTAssertEqual(at(5396, a), ReelSpan(from: 5144, bars: 256), "at the session's ends it ends too")
        XCTAssertEqual(at(2157, a, bars: 64).bars, 256); XCTAssertEqual(at(2157, a, bars: 128).bars, 512, "never fewer than four windows"); XCTAssertEqual(at(2157, a, bars: 1024).bars, 4096)
        XCTAssertEqual(reelStretch(ReelLoop(startBar: 100, bars: 128), was: a, sessionBars: 300, hold: .near), ReelSpan(from: 0, bars: 300), "…or the whole session")
        var rng = SeededRNG(seed: 11)
        for _ in 0..<60 {
            let session = Int.random(in: 257...6000, using: &rng); var l = ReelLoop(startBar: 0, bars: 1 << Int.random(in: 0...10, using: &rng)), s = ReelSpan()
            for _ in 0..<80 {
                switch Int.random(in: 0..<4, using: &rng) { case 0: l = reelStep(l, by: Int.random(in: -3...3, using: &rng), lastBar: session - 1); case 1: l = reelNudge(l, by: Int.random(in: -40...40, using: &rng), lastBar: session - 1)
                    case 2: l = ReelLoop(startBar: l.startBar, bars: 1 << Int.random(in: 0...10, using: &rng)); default: l = reelStripCentred(l, atX: CGFloat.random(in: 0...1178, using: &rng), width: 1178, lastBar: session - 1, on: ReelSpan(from: 0, bars: session)) }
                let hold: ReelStretchHold = [.near, .centred, .still].randomElement(using: &rng)!, before = s; s = reelStretch(l, was: s, sessionBars: session, hold: hold)
                XCTAssertGreaterThanOrEqual(s.from, 0); if hold != .still || s != before { XCTAssertLessThanOrEqual(s.end, max(session, l.endBar)) }; let m = l.startBar + l.bars / 2; XCTAssertTrue(m >= s.from && m < s.end || l.endBar > session || hold == .still && l.startBar < s.end && l.endBar > s.from, "the window is on it: \(l) \(s) of \(session)")
                let again = reelStretch(l, was: s, sessionBars: session, hold: .near); XCTAssertTrue(l.startBar >= again.from && l.endBar <= again.end, "all of it, once let go: \(l) \(again) of \(session)"); XCTAssertEqual(reelStretch(l, was: again, sessionBars: session, hold: .near), again, "and there it stays")
            }
        }
    }

    func testAFingerOnTheStretchMovesAFewBarsAndStaysOnIt() {
        var (m, _) = opened(after: 5400 * 4); _ = m.centre(atX: 471, width: 1178, on: ReelSpan(from: 0, bars: m.session.bars)); while m.loop.bars > 4 { _ = m.halve() }
        let s = reelStretch(m.loop, was: ReelSpan(), sessionBars: m.session.bars, hold: .near), w: CGFloat = 1178, was = m.loop, x = CGFloat(was.startBar - s.from) / 256 * w + 9, down = CGPoint(x: x, y: 20); var grip = ReelGrip()
        XCTAssertNil(grip.touch(&m, from: down, to: x + 8, width: w, on: s, within: true), "less than half a window: nothing yet"); XCTAssertEqual(m.loop, was)
        XCTAssertNotNil(grip.touch(&m, from: down, to: x + 19, width: w, on: s, within: true)); XCTAssertEqual(m.loop.startBar, was.startBar + 4, "19 points are one window of four bars, where on the whole session they are 87 bars")
        XCTAssertNotNil(grip.touch(&m, from: down, to: 5000, width: w, on: s, within: true)); XCTAssertLessThanOrEqual(m.loop.endBar, s.end); XCTAssertGreaterThan(m.loop.endBar, s.end - 4, "it stops at the stretch's end")
        XCTAssertNotNil(grip.touch(&m, from: down, to: -5000, width: w, on: s, within: true)); XCTAssertGreaterThanOrEqual(m.loop.startBar, s.from); XCTAssertLessThan(m.loop.startBar, s.from + 4); grip.letGo()
        // a tap beside it brings it there, and the same finger place on the whole session is another bar
        _ = grip.touch(&m, from: CGPoint(x: 589, y: 20), to: 589, width: w, on: s, within: true); XCTAssertEqual(m.loop.startBar, s.from + 128 - 2)
        _ = grip.touch(&m, from: CGPoint(x: 589, y: 20), to: 589, width: w, on: ReelSpan(from: 0, bars: m.session.bars)); XCTAssertEqual(m.loop.startBar, m.session.bars / 2 - 2, "a finger that was never lifted from the one is a new one on the other")
    }

    func testTheSplitStripSaysWhereYouAre() {
        func two(_ tempos: [(tick: Int, bpm: Double)], _ beats: Int) -> [Double] { reelMinutes(tempos: tempos, from: 960 * 8, to: 960 * (8 + beats)) }
        XCTAssertEqual(two([(0, 120)], 300), [0, 120, 240]); XCTAssertEqual(two([], 240), [0, 120, 240], "no tempo on the tape: 120"); XCTAssertEqual(two([(960 * 9000, 60)], 61), [0, 60], "before the first one filed it is that one")
        XCTAssertEqual(two([(0, 120), (960 * 68, 60)], 200), [0, 90, 150], "half a minute at 120 and half a minute at 60"); XCTAssertEqual(two([(0, 60), (960 * 8, 120)], 130), [0, 120], "a change on its first beat")
        let long = two([(0, 120)], 5400 * 4); XCTAssertEqual(long.count, 181)
        XCTAssertEqual(reelTimeMarks(minutes: long, beats: 21600, width: 1178).map { $0.label }, ["0 MIN", "0:30", "1:00", "1:30", "2:00", "2:30"]); XCTAssertEqual(reelTimeMarks(minutes: long, beats: 21600, width: 1178)[1].x, 1178 / 6, accuracy: 1e-6)
        XCTAssertEqual(reelTimeMarks(minutes: two([(0, 120)], 2400), beats: 2400, width: 1178).map { $0.label }, ["0 MIN", "5 MIN", "10 MIN", "15 MIN"]); XCTAssertEqual(reelTimeMarks(minutes: [], beats: 0, width: 1178), [])
        XCTAssertEqual(reelStretchMarks(ReelSpan(from: 2031, bars: 256), width: 1178).map { $0.number }, [2049, 2081, 2113, 2145, 2177, 2209, 2241, 2273]); XCTAssertEqual(reelStretchMarks(ReelSpan(from: 0, bars: 256), width: 1178).first, ReelRulerMark(number: 1, x: 0))
        for from in [0, 1, 31, 32, 33, 5000] { for bars in [257, 512, 4096] { for w: CGFloat in [668, 802, 1178] { let m = reelStretchMarks(ReelSpan(from: from, bars: bars), width: w); XCTAssertGreaterThanOrEqual(m.count, 4); for (a, b) in zip(m, m.dropFirst()) { XCTAssertGreaterThanOrEqual(b.x - a.x, 80) }; for a in m { XCTAssertTrue(a.x >= 0 && a.x <= w - 40) } } } }
        XCTAssertEqual(reelStretchBins(ReelSpan(from: 9, bars: 256), width: 1178), 256); XCTAssertEqual(reelStretchBins(ReelSpan(from: 0, bars: 4096), width: 1178), 256); XCTAssertEqual(reelStretchBins(ReelSpan(from: 0, bars: 301), width: 668), 151)
        // a part of the activity is the same as that part of the whole
        var rng = SeededRNG(seed: 5); let c = (0..<5).map { _ in (0..<2000).map { _ in UInt16.random(in: 0...3, using: &rng) } }, part = reelStripActivity(counts: c.map { Array($0[800..<1600]) }, lanes: 5, beats: 800, bins: 200)
        XCTAssertEqual(reelStripActivity(counts: c, lanes: 5, from: 800, beats: 800, bins: 200), part); XCTAssertEqual(reelStripActivity(counts: c, lanes: 5, from: 1990, beats: 800, bins: 200)[0][0].count, 200, "past the last beat there is nothing")
        XCTAssertEqual(reelOverviewSpoken(ReelLoop(startBar: 2157, bars: 4), sessionBars: 5400), "bar 2158 of 5400")
    }

    // MARK: the review of 2027-01-02

    /// The last loop of a session often hangs past its end. Both parts of the strip show it where it is, and a finger finds it where it is shown. (The upper one moved it back inside: bar 257 of 300 was drawn at bar 237.)
    func testAWindowPastTheSessionsEndIsShownWhereItIs() {
        for (session, start, bars) in [(300, 256, 64), (300, 256, 128), (1100, 1024, 1024), (5400, 2156, 4), (5400, 5399, 1), (257, 256, 1)] { for width: CGFloat in [668, 1178] {
            let l = ReelLoop(startBar: start, bars: bars), at = reelWholeWindow(l, sessionBars: session, width: width), per = width / CGFloat(session)
            XCTAssertEqual(at.x, min(width - 2, CGFloat(start) * per), accuracy: 1e-6); XCTAssertEqual(at.x + at.w, min(width, max(at.x + 2, CGFloat(start + bars) * per)), accuracy: 1e-6, "cut off at the end, not moved"); XCTAssertGreaterThanOrEqual(at.w, 2)
            XCTAssertTrue(reelStripGrabs(l, atX: at.x + 1, stripBars: session, width: width) || at.w > 44 && bars * 2 < session, "a finger on its left edge: \(l) of \(session)")
        } }
    }
    /// …and dragged along the lower part, whatever it hung over before, that part stands still and the window keeps under the finger; the last loop can be dragged to as well as stepped to.
    func testTheStretchStandsStillUnderAFingerAtTheSessionsEnd() {
        var rng = SeededRNG(seed: 21); let w: CGFloat = 1178
        for _ in 0..<400 {
            let session = Int.random(in: 257...1500, using: &rng), bars = 1 << Int.random(in: 0...10, using: &rng), last = reelLastStart(ReelLoop(startBar: 0, bars: bars), lastBar: session - 1)
            let from = ReelLoop(startBar: last, bars: bars), s = reelStretch(from, was: ReelSpan(), sessionBars: session, hold: .near); var l = from
            for _ in 0..<12 {
                let dx = CGFloat.random(in: -w...w, using: &rng); l = reelStripDragged(from, by: dx, width: w, lastBar: session - 1, on: s, within: true)
                XCTAssertEqual(reelStretch(l, was: s, sessionBars: session, hold: .still), s, "\(from) dragged to \(l) of \(session)"); XCTAssertTrue(l.startBar >= s.from && l.startBar < s.end)
            }
            let first = reelStretch(ReelLoop(startBar: max(0, last - bars), bars: bars), was: s, sessionBars: session, hold: .near)
            if first.end >= session, last >= bars { XCTAssertEqual(reelStripDragged(ReelLoop(startBar: last - bars, bars: bars), by: w, width: w, lastBar: session - 1, on: first, within: true).startBar, last, "the last loop, by a drag: \(bars) bars of \(session)") }
            let after = reelStretch(l, was: s, sessionBars: session, hold: .near); XCTAssertTrue(after.from <= l.startBar && l.endBar <= after.end); XCTAssertLessThanOrEqual(after.end, max(session, l.endBar), "lifted, it is as it should be")
        }
    }
    /// A finger on each part: the last one down has the window, and the other does nothing more until it is lifted.
    func testOfTwoFingersOnTheSplitStripTheLastHasTheWindow() {
        var (m, _) = opened(after: 5400 * 4); let all = ReelSpan(from: 0, bars: m.session.bars), w: CGFloat = 1178; _ = m.centre(atX: 589, width: w, on: all); let s = reelStretch(m.loop, was: ReelSpan(), sessionBars: m.session.bars, hold: .near)
        var g = ReelGrip(); let a = CGPoint(x: 200, y: 20), b = CGPoint(x: 589, y: 30)
        _ = g.touch(&m, from: a, to: 300, width: w, on: all); let first = m.loop; XCTAssertTrue(g.hears(from: a, within: false))
        _ = g.touch(&m, from: b, to: 700, width: w, on: s, within: true); let second = m.loop; XCTAssertNotEqual(second, first)
        XCTAssertFalse(g.hears(from: a, within: false)); XCTAssertNil(g.touch(&m, from: a, to: 320, width: w, on: all)); XCTAssertEqual(m.loop, second, "the first finger is still down and moves: nothing")
        _ = g.touch(&m, from: b, to: 640, width: w, on: s, within: true); XCTAssertNotEqual(m.loop, second, "the second goes on"); let third = m.loop
        XCTAssertFalse(g.letGo(within: false), "the first is lifted: the other still has it"); _ = g.touch(&m, from: b, to: 700, width: w, on: s, within: true); XCTAssertNotEqual(m.loop, third); XCTAssertTrue(g.letGo(within: true))
        _ = g.touch(&m, from: a, to: 200, width: w, on: all); XCTAssertEqual(m.loop.startBar, Int(200 / w * CGFloat(all.bars)) - m.loop.bars / 2, "and a new finger at the same place is a new one")
    }
    /// A report can come when the tape has reached the bar line the reel takes over on, but the note-offs that fall on that line are not on it yet: they move its end no further. So it is read once more as the reel takes over.
    func testTheTapeIsReadOnceMoreAsTheReelTakesOver() {
        for follow in [false, true] {
            var (m, e) = opened(after: 70); if follow { e.take(m.set(follow: true), m) }
            while !e.s.looping { e.play(0.5); _ = poll(&m, &e) }
            e.s.page = follow ? m.start : nil; var asked: [ReelCommand?] = []; for _ in 0..<5 { asked.append(poll(&m, &e)) }
            XCTAssertLessThanOrEqual(asked.filter { $0 == .fill }.count, 1); XCTAssertNil(asked.last!, "and then it is left alone")
            e.stop(); _ = poll(&m, &e); e.s.playing = true; XCTAssertNil(poll(&m, &e), "a stop and a start are not another takeover")
        }
        // the report that says so is the one it is read on
        var (m, e) = opened(after: 70); e.play(6); XCTAssertTrue(e.s.looping); XCTAssertEqual(poll(&m, &e), .fill); XCTAssertNil(poll(&m, &e)); e.close(); e.s.counting = false
        var (n, d) = opened(after: 70); d.play(5.999); _ = poll(&n, &d); let end = n.engine.endBeat; d.play(0.001); d.s.endBeat = end; XCTAssertTrue(d.s.looping); XCTAssertEqual(poll(&n, &d), .fill, "though the tape's end hasn't moved since the last report")
    }
    /// Bars that are not whole beats: the same music in each is the same height in each.
    func testEveryBarOfSevenEightIsAsHighAsTheNext() {
        for beatsABar in [3.5, 2.5, 1.5, 4.5, 4, 3] {
            let bars = 256, beats = Double(bars) * beatsABar, eighths = Int(beats * 2); var c = [UInt16](repeating: 0, count: Int(beats.rounded(.up))); for i in 0..<eighths { c[i / 2] += 1 }
            for from in [0, 1, 7] { let span = ReelSpan(from: from, bars: 200), a = reelStripActivity(counts: [c], lanes: 1, from: Double(from) * beatsABar, beats: 200 * beatsABar, bins: 200, shared: true)[0][0]
                XCTAssertEqual(span.bars, a.count); for v in a { XCTAssertEqual(v, 1, accuracy: 1e-6, "\(beatsABar) beats, from bar \(from)") } }
        }
        let whole = (0..<800).map { UInt16($0 % 5) }; XCTAssertEqual(reelStripActivity(counts: [whole], lanes: 1, from: 80, beats: 400, bins: 100, shared: true), reelStripActivity(counts: [whole], lanes: 1, from: 80, beats: 400, bins: 100), "whole beats: nothing to share")
    }
}
