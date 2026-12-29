//  MiniMelodic2FoldTests.swift
//  MINI MELODIC 2 (ferry 2026-12-29, `Docs/ferry-mini-melodic-2.md`) §9 and tests 3 and 4: THE FOLD. A lane that uses FROM, FLIP HITS or TILT is given the hits it plays as its own as a document loads into Mini Melodic
//  (`fourfoldFoldLanes`, through `fourfoldTakeIn`). Here: every folded document plays 64 bars exactly as the unfolded one does on the same engine, and what the fold leaves are plain lanes. The real audio unit's side (every road a
//  document arrives by, the file's bytes, no undo step, saved from the Mini and opened in Fourfold) is `Scripts/fourfold-harness/run.sh --mini`.

import XCTest

final class MiniMelodic2FoldTests: XCTestCase {
    /// Mini Melodic's loading without the fold: what the Minis ferry's 8.3 and 9.3 change, and nothing of this ferry's §9. A document taken in so is one "that 8.3 and 9.3 don't change" (test 3).
    static let unfolded: FourfoldFeatures = { var f = FourfoldFeatures.miniMelodic; f.tilt = true; f.euclidFrom = true; f.flipHits = true; return f }()

    private func takenIn(_ d: PluginState) -> PluginState { var s = d; fourfoldTakeIn(&s, features: Self.unfolded); return s }
    private func folded(_ d: PluginState) -> PluginState { var s = d; fourfoldTakeIn(&s, features: .miniMelodic); return s }
    /// 64 bars of 4/4 through an engine that has held nothing else.
    private func play(_ d: PluginState) -> [WireEvent] { FreshEngine(d).run(to: 256, frames: 4096) }
    private func strip(_ l: EuclidLine) -> [Bool] {
        var cells = [Bool](repeating: false, count: 16), micro = [Double](repeating: 0, count: 16)
        let n = euclideousBuildHitPatternInto(l, cells: &cells, micro: &micro)
        return Array(cells.prefix(n))
    }

    // MARK: the documents of test 3

    private static let kinds = 5
    /// Four lanes at `n` steps and `k` hits in direction `dir`, set up as `kind` says. A follower's own STEPS, HITS and OFFSET are other than its source's, since it plays none of them.
    private func document(kind: Int, n: Int, k: Int, dir: EuclidDir, more: Bool, seed: UInt64, fill: Bool = true, resets: Bool = true) -> PluginState {
        var d = SessionDocs.fourLanes(rate: [.r1_16, .r1_8, .r1_16, .r1_8]), l = d.euclideousLinesResolved, g = SessionRNG(seed)
        func hand(_ i: Int) { l[i].customHits = (0..<n).map { _ in g.b() }; l[i].pulses = l[i].customHits!.filter { $0 }.count }
        func from(_ i: Int, _ source: Int, offset: Int = 0) { l[i].euclidFrom = source; l[i].euclidFromOffset = offset; l[i].steps = 5; l[i].pulses = 2; l[i].rotate = 3 }
        for i in 0..<4 { l[i].steps = n; l[i].pulses = k; l[i].rotate = g.i(-3...n); l[i].direction = dir }
        switch kind {
        case 0:   // FROM: plain, with a relative offset, a chain of three
            from(1, 0); from(2, 0, offset: 3); from(3, 2, offset: 1)
        case 1:   // FROM a hand-edited lane; with a TILT and a FLIP of the follower's own
            hand(0); from(1, 0); from(2, 0, offset: 1); l[2].tilt = -0.7; l[2].patternMiss = true; from(3, 1); l[3].patternMiss = true
        case 2:   // FLIP HITS; TILT early and late; a TILT the slider set
            l[0].patternMiss = true; l[1].tilt = -0.6; l[2].tilt = 1; l[3].tilt = 0.4; l[3].tiltFine = 0.4
        case 3:   // each with hand edits
            for i in 0..<4 { hand(i) }
            l[0].patternMiss = true; l[1].tilt = -0.6; l[2].tilt = 0.8; l[2].tiltFine = 0.8; l[3].patternMiss = true; l[3].tilt = 1
        default:  // all together: FROM a lane with its own TILT and FLIP HITS, and an OFFSET between steps on it
            l[0].tilt = 0.5; l[0].patternMiss = true; l[0].offsetFraction = 0.25
            from(1, 0, offset: 2); l[1].tilt = -1; l[1].patternMiss = true
            from(2, 1); l[2].tilt = 0.3; l[2].tiltFine = 0.3
            from(3, 0); hand(3); l[3].steps = 5; l[3].patternMiss = g.b()
        }
        if more {   // FILL and RESETS on
            for i in 0..<4 {
                var f = EuclideousFill2(); f.fillBars = (0..<16).map { $0 % 4 == 3 || $0 == i }; f.fillSpeed = UInt8(1 + i); f.fillHits = [.keep, .all, .flip, .build][i]
                if fill { l[i].fill2 = f; l[i] = l[i].fillProjected(2); l[i].fill2 = nil; l[i].fillOn = true; l[i].fillLoop = 4 }
                if resets { euclideousPinRestartChains(&l[i], .from([UInt8(1 + i % 3)]), .from(i % 2 == 0 ? [2, 1] : [])) }
            }
        }
        d.euclideousLines = l
        return takenIn(d)
    }
    private func check(_ d: PluginState, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let f = folded(d)
        if let diff = SessionCompare.diff(play(f), play(d)) { XCTFail("\(what): the folded document plays otherwise. \(diff)", file: file, line: line) }
        XCTAssertEqual(folded(f), f, "\(what): folded again it changes", file: file, line: line)
    }

    /// Test 3, the cases the ferry names: at 2, 7 and 16 STEPS (16 is the most); with no hits, one, some and every step; in all three directions; with FILL and RESETS on and off.
    func testTheFoldSoundsTheSame() {
        var seed: UInt64 = 1
        for n in [2, 7, 16] { for k in Set([0, 1, n / 2, n]).sorted() { for dir in EuclidDir.allCases { for more in [false, true] { for kind in 0..<Self.kinds {
            seed += 1
            check(document(kind: kind, n: n, k: k, dir: dir, more: more, seed: seed), "kind \(kind), \(k) of \(n), \(dir), \(more ? "FILL and RESETS" : "plain"), seed \(seed)")
        } } } } }
    }
    /// …and documents drawn at random over everything a session stores but ANSWER, with FROM drawn on top. Where RESETS would count a lane that follows another (`resetsCountNoFollower`: findings 9, the one thing the fold can't keep), all four
    /// lanes' chains are taken off first.
    func testTheFoldSoundsTheSameInRandomDocuments() {
        var withResets = 0
        for seed in SessionDocs.seeds(160) {
            var d = SessionDocs.allOn(SessionDocs.random(seed, drum: false)), l = d.euclideousLinesResolved, g = SessionRNG(seed ^ 0xF07D)
            for i in 0..<4 where g.b(0.5) { l[i].euclidFrom = g.pick((0..<4).filter { $0 != i }); l[i].euclidFromOffset = g.b() ? g.i(0...15) : nil }
            d.euclideousLines = l; d.normalizeEuclidFromAtLoad()
            l = d.euclideousLinesResolved
            for i in 0..<4 { l[i].answerRhythmOn = false; l[i].answerPitchOn = false; l[i].answerTradeOn = false }      // ANSWER is in no build, and reads another lane's stored pattern as RESETS' schedule does
            d.euclideousLines = l
            if Self.resetsCountNoFollower(l) { withResets += 1 } else {
                for i in 0..<4 { euclideousPinRestartChains(&l[i], .from([]), .from([])); l[i].restartRhythmSource = nil; l[i].restartMelodySource = nil; l[i].restartMelodyWithRhythm = nil }
                d.euclideousLines = l
            }
            check(takenIn(d), "seed \(seed)")
        }
        XCTAssertGreaterThan(withResets, 20, "too few of the documents kept their RESETS")
    }
    /// No lane that follows another is counted by RESETS in a way Fourfold's engine works out from the follower's STORED pattern instead of the one it plays: its own chains are off, or RHYTHM in bars and MELODY in its own passes
    /// without WITH RHYTHM, and no other lane counts its passes or riffs. (Anything else goes through the simulated schedule, `euclideousRestartScheduleSet`, which reads each lane's own fields.)
    static func resetsCountNoFollower(_ lines: [EuclidLine]) -> Bool {
        let follows = (0..<4).map { euclideousEuclidRoot(lines, $0).root != $0 }
        for i in 0..<4 {
            let s = euclideousRestartSettings(line: lines[i], lane: i)
            guard lines[i].usesRestartChains, s.anyActive else { continue }
            if follows[i], !s.isClosedFormExpressible(ownLane: i) { return false }
            if s.rhythmActive, s.rhythmUnit.readsSource, follows[s.rhythmSource] { return false }
            if s.melodyActive, s.melodyUnit.readsSource, s.melodySource != i, follows[s.melodySource] { return false }
        }
        return true
    }
    /// What the fold can't keep (findings 9), pinned so that it is noticed if Fourfold's engine changes: RESETS counted in a lane's RIFFs is timed by a follower's stored pattern in Fourfold, and by the one it plays once folded.
    func testResetsThatCountAFollowerAreTheOneDifference() {
        var d = SessionDocs.fourLanes(rate: [.r1_16, .r1_8, .r1_16, .r1_8]), l = d.euclideousLinesResolved
        l[0].steps = 7; l[0].pulses = 3; l[1].euclidFrom = 0; l[1].euclidFromOffset = 2; l[1].steps = 5; l[1].pulses = 2; l[1].rotate = 3
        d.euclideousLines = l; d = takenIn(d)
        XCTAssertNil(SessionCompare.diff(play(folded(d)), play(d)), "RESETS off")
        euclideousPinRestartChains(&l[1], .from([2]), .from([2, 1])); d.euclideousLines = l; d = takenIn(d)
        XCTAssertTrue(Self.resetsCountNoFollower(d.euclideousLinesResolved)); XCTAssertNil(SessionCompare.diff(play(folded(d)), play(d)), "RHYTHM in bars, MELODY in its own passes")
        l[1].restartRhythmUnit = .riff; d.euclideousLines = l; d = takenIn(d)
        XCTAssertFalse(Self.resetsCountNoFollower(d.euclideousLinesResolved)); XCTAssertNotNil(SessionCompare.diff(play(folded(d)), play(d)), "RHYTHM in riffs")
    }

    // MARK: test 4, what the fold leaves

    /// FROM, FLIP HITS and TILT are clear; HITS is what the strip shows; + adds one hit and − takes one away; an edit changes no other lane.
    func testTheFoldLeavesPlainLanes() {
        var seed: UInt64 = 500
        for n in [2, 3, 7, 12, 16] { for k in Set([0, 1, n / 2, n]).sorted() { for kind in 0..<Self.kinds {
            seed += 1
            let d = document(kind: kind, n: n, k: k, dir: .fwd, more: false, seed: seed), was = d.euclideousLinesResolved, f = folded(d), ls = f.euclideousLinesResolved, what = "kind \(kind), \(k) of \(n), seed \(seed)"
            for i in 0..<4 {
                let l = ls[i], P = fourfoldLanePattern(was, i), kept = !P.exact || (P.runs && !P.cells.contains(true))      // the two kinds of lane that keep what they play (`fourfoldFoldLanes`)
                XCTAssertNil(l.euclidFromResolved(ownLane: i), what); XCTAssertEqual(l.euclidFromOffsetResolved, 0, what)
                if kept { XCTAssertEqual(l.tiltResolved, was[i].tiltResolved, "\(what): its TILT stays"); XCTAssertEqual(l.patternMissResolved, was[i].patternMissResolved, "\(what): its FLIP stays") }
                else { XCTAssertFalse(l.patternMissResolved, what); XCTAssertEqual(l.tiltResolved, 0, what); XCTAssertNil(l.tiltFine, what) }
                XCTAssertEqual(strip(l), P.cells, "\(what), lane \(i + 1): the hits it played")
                if kept { continue }
                XCTAssertEqual(l.pulses, strip(l).filter { $0 }.count, "\(what), lane \(i + 1): HITS"); XCTAssertEqual(l.hitsRequestedResolved, l.pulses, what)
                XCTAssertEqual(l.offsetRequestedResolved, (l.steps - l.rotate) % l.steps, what)
                for step in [1, -1] where (0...l.steps).contains(l.pulses + step) {
                    var all = ls
                    euclideousSliderCommit(.hits, &all[i], snapshot: ls[i], newValue: Double(l.pulses + step))
                    XCTAssertEqual(strip(all[i]).filter { $0 }.count, l.pulses + step, "\(what), lane \(i + 1): HITS \(step > 0 ? "+" : "−")")
                    for j in 0..<4 where j != i { XCTAssertEqual(fourfoldLanePattern(all, j), fourfoldLanePattern(ls, j), "\(what): lane \(i + 1)'s edit moved lane \(j + 1)") }
                }
            }
            XCTAssertEqual(folded(f), f, what)
            // …and nothing but those lanes' rhythm: every other field of the document is as it was
            var back = ls
            for i in 0..<4 {
                back[i].steps = was[i].steps; back[i].pulses = was[i].pulses; back[i].rotate = was[i].rotate; back[i].customHits = was[i].customHits; back[i].offsetFraction = was[i].offsetFraction
                back[i].hitsRequested = was[i].hitsRequested; back[i].offsetRequested = was[i].offsetRequested
                back[i].euclidFrom = was[i].euclidFrom; back[i].euclidFromOffset = was[i].euclidFromOffset; back[i].patternMiss = was[i].patternMiss; back[i].tilt = was[i].tilt; back[i].tiltFine = was[i].tiltFine
            }
            var whole = f; whole.euclideousLines = back; XCTAssertEqual(whole, d, "\(what): something else changed")
        } } }
    }

    /// The ferry's sum: FROM and FLIP HITS, without TILT or hand edits, always give a plain Euclid pattern. Every STEPS, HITS, OFFSET and relative offset there is.
    func testFromAndFlipAloneAlwaysGiveAPlainEuclidPattern() {
        var odd: [String] = []
        for n in 2...16 { for k in 0...n { for rot in 0..<n { for flip in [false, true] { for rel in Set([0, 1, n - 1]) {
            var d = PluginState.makeInit(), l = d.euclideousLinesResolved
            l[0].steps = n; l[0].pulses = k; l[0].rotate = rot
            l[1].euclidFrom = 0; l[1].euclidFromOffset = rel; l[1].patternMiss = flip ? true : nil
            l[2].steps = n; l[2].pulses = k; l[2].rotate = rot; l[2].patternMiss = flip ? true : nil
            d.euclideousLines = l
            let f = fourfoldFoldLanes(l)
            for i in [1, 2] where f[i].customHits != nil { odd.append("\(k) of \(n), offset \(rot)\(i == 1 ? ", FROM +\(rel)" : "")\(flip ? ", FLIP" : "")") }
            XCTAssertEqual(strip(f[1]), fourfoldLanePattern(l, 1).cells); XCTAssertEqual(strip(f[2]), fourfoldLanePattern(l, 2).cells)
            if !flip { XCTAssertEqual(f[2], l[2], "a lane that uses none of the three is untouched") }
        } } } } }
        XCTAssertTrue(odd.isEmpty, "\(odd.count) are stored as hand edits, the first: \(odd.prefix(5))")
    }

    /// The lane's own OFFSET is kept where the pattern is a plain one there; otherwise the lowest that gives it.
    func testTheOffsetAFoldedLaneIsGiven() {
        var d = PluginState.makeInit(), l = d.euclideousLinesResolved
        l[0].steps = 8; l[0].pulses = 3; l[0].rotate = 6      // shown OFFSET 2
        l[1].euclidFrom = 0; l[1].euclidFromOffset = 0; l[1].rotate = 1
        l[2].steps = 8; l[2].pulses = 4; l[2].rotate = 2; l[2].tilt = 0      // E(4, 8) is the same at every even OFFSET; no TILT to speak of, so it is untouched
        l[3].steps = 8; l[3].pulses = 4; l[3].rotate = 0; l[3].patternMiss = true      // the off-beats: E(4, 8) one step on
        d.euclideousLines = l
        let f = fourfoldFoldLanes(l)
        XCTAssertEqual(f[0], l[0])
        XCTAssertEqual(f[1].rotate, 6); XCTAssertEqual(f[1].offsetRequested, 2); XCTAssertEqual(f[1].steps, 8); XCTAssertEqual(f[1].pulses, 3); XCTAssertNil(f[1].customHits)
        XCTAssertEqual(f[2], l[2])
        XCTAssertNil(f[3].customHits); XCTAssertEqual(f[3].pulses, 4); XCTAssertEqual(f[3].offsetRequested, 1, "the lowest OFFSET that gives the off-beats"); XCTAssertEqual(strip(f[3]), [false, true, false, true, false, true, false, true])
    }

    /// Fourfold and Mini Drums fold nothing, and a document that uses none of the three is the same bytes after Mini Melodic took it in.
    func testOnlyMiniMelodicFolds() {
        for kind in 0..<Self.kinds {
            let d = document(kind: kind, n: 7, k: 3, dir: .fwd, more: false, seed: UInt64(900 + kind))
            for f in [FourfoldFeatures.fourfold, Self.unfolded] { var s = d; XCTAssertFalse(fourfoldTakeIn(&s, features: f)); XCTAssertEqual(s, d) }
            var s = d; XCTAssertTrue(fourfoldTakeIn(&s, features: .miniMelodic)); XCTAssertFalse(fourfoldTakeIn(&s, features: .miniMelodic), "run again it changes nothing")
        }
        for p in EuclideousPresets.listed(.miniMelodic) {
            let d = takenIn(p.make()), l = d.euclideousLinesResolved
            guard !(0..<4).contains(where: { l[$0].euclidFromResolved(ownLane: $0) != nil || l[$0].patternMissResolved || l[$0].tiltResolved != 0 }) else { continue }
            let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
            var s = d; XCTAssertFalse(fourfoldTakeIn(&s, features: .miniMelodic), p.name)
            XCTAssertEqual(try enc.encode(s), try enc.encode(d), p.name)
        }
        var drums = SessionDocs.fourLanes(drum: true), dl = drums.euclideousLinesResolved
        dl[1].euclidFrom = 0; dl[2].patternMiss = true; dl[3].tilt = -1; drums.euclideousLines = dl
        let was = drums; XCTAssertFalse(fourfoldTakeIn(&drums, features: .miniDrums)); XCTAssertEqual(drums, was)
    }

    /// 9.7: the factory presets that use one of the three sound the same folded (32 bars, as `run.sh --mini-presets` plays them).
    func testThePresetsThatUseOneOfTheThreeSoundTheSame() throws {
        for name in ["TILT PHRASE", "EUCLID INTERLOCK", "EUCLID FOLLOW"] {
            let d = takenIn(try XCTUnwrap(EuclideousPresets.roster.first { $0.name == name }, name).make()), f = folded(d)
            XCTAssertNotEqual(f, d, "\(name) uses one of the three")
            XCTAssertNil(SessionCompare.diff(FreshEngine(f).run(to: 128, frames: 1024), FreshEngine(d).run(to: 128, frames: 1024)), name)
            for (i, l) in f.euclideousLinesResolved.enumerated() { XCTAssertNil(l.euclidFromResolved(ownLane: i), name); XCTAssertFalse(l.patternMissResolved, name); XCTAssertEqual(l.tiltResolved, 0, name) }
        }
    }

    // MARK: §9.6, test 5's pure half (the taps and the undo step are `FourfoldMiniUITests`)

    /// LET RING plays as saved until something is changed on the lane's GATE tab; in Fourfold and Mini Drums it is never touched.
    func testAChangeOnTheGateTabTurnsLetRingOff() {
        var l = EuclidLine(noteSel: .all); l.notesRing = true; l.gate = 0.4
        var f = l
        fourfoldGateTabChanged(&f, features: .fourfold); XCTAssertEqual(f, l); fourfoldGateTabChanged(&f, features: .miniDrums); XCTAssertEqual(f, l)
        fourfoldGateTabChanged(&f, features: .miniMelodic); XCTAssertNil(f.notesRing)
        l.notesRing = nil; XCTAssertEqual(f, l, "and nothing else"); fourfoldGateTabChanged(&f, features: .miniMelodic); XCTAssertEqual(f, l)
        var d = PluginState.makeInit(), ls = d.euclideousLinesResolved; ls[2].notesRing = true; d.euclideousLines = ls
        let was = d; fourfoldTakeIn(&d, features: Self.unfolded); XCTAssertEqual(d.euclideousLinesResolved.map(\.notesRingResolved), [false, false, true, false], "loading leaves it on")
        fourfoldTakeIn(&d, features: .miniMelodic); XCTAssertEqual(d.euclideousLinesResolved[2].notesRing, was.euclideousLinesResolved[2].notesRing)
    }
    /// Every writer of the GATE tab ends with it: each line of the page that calls one of the gate's writers calls it too.
    func testEveryGateTabWriterTurnsItOff() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let page = try String(contentsOf: repo.appendingPathComponent("Fourfold/UI/EuclideousPage.swift"), encoding: .utf8)
        let writers = ["euclideousGateApply(", "euclideousGateReset(", "euclideousGateSetRange(", "euclideousGateModeApply(", "euclideousGateModeSetPair(", "euclideousGateModeReset(", "euclideousGateWalkApply(", "euclideousGateSetMode("]
        let lines = page.components(separatedBy: "\n").filter { l in writers.contains { l.contains($0) } && !l.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        XCTAssertGreaterThanOrEqual(lines.count, 11)
        for l in lines { XCTAssertTrue(l.contains("fourfoldGateTabChanged("), String(l.trimmingCharacters(in: .whitespaces).prefix(120))) }
    }
}
