import XCTest

/// SCENES capture tab (ferry 2026-12-17) — the render half, through the real Kernel: a prepared scene lands on its line, the stored start point, and what a landing does to sounding notes. Test numbers are the ferry's.
final class FourfoldScenesRouterTests: XCTestCase {
    private typealias Harness = KernelHostTests.KernelHarness
    private let samplesPerBeat = 24_000.0     // 120 BPM at 48 kHz
    private func staged(_ box: SnapshotBox, token: UInt64, at beat: Double, lateOK: Bool = false, conditional: Bool = false, rev: UInt32 = 0, fresh: UInt8 = 0) -> FourfoldStagedScene {
        FourfoldStagedScene(token: token, box: box, landingBeat: beat, lateOK: lateOK, conditional: conditional, rev: rev, freshLanes: fresh)
    }
    private func ons(_ h: Harness, cable: UInt8? = nil) -> [WireEvent] { h.events.filter { $0.isNoteOn && (cable == nil || $0.cable == cable!) } }
/// The same messages, each within one sample (a step ON a window's end is clamped into that window; after a landing it opens the next one).
    private func same(_ a: [WireEvent], _ b: [WireEvent], shift: Int64 = 0, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        func key(_ e: [WireEvent]) -> [(String, Int64)] { e.filter { $0.sample != WireEvent.immediateSentinel }.map { (String(format: "%d %02x %03d %03d", $0.cable, $0.b0, $0.b1, $0.b2), $0.sample) }.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 } }
        let x = key(a), y = key(b)
        guard x.count == y.count else { return XCTFail("\(what): \(x.count) messages against \(y.count)", file: file, line: line) }
        for (p, q) in zip(x, y) where p.0 != q.0 || abs(p.1 + shift - q.1) > 1 { return XCTFail("\(what): \(p) against \(q)", file: file, line: line) }
    }
    private func play(_ h: Harness, to beat: Double, frames: Int) { while (h.sampleTime - h.baseSample) / samplesPerBeat < beat - 1e-9 { h.render(frames) } }
    /// Four plain lanes whose steps divide the bar, everything on output `out`.
    private func plain(out: UInt8, steps: Int = 5, hits: Int = 3, rates: [ArpRate] = [.r1_16, .r1_8, .r1_8t, .r1_4]) -> PluginState {
        var d = FourfoldScenesTests.fresh()
        for i in 0..<4 {
            d.euclideousLines![i].steps = steps + i; d.euclideousLines![i].pulses = hits; d.euclideousLines![i].rate = rates[i]; d.euclideousLines![i].riffOn = true; d.euclideousLines![i].notesOn = false
            d.euclideousLines![i].riffOutMask = out; d.euclideousLines![i].poolSrcMask = 0b01000; d.euclideousLines![i].restartRhythmBars = []; d.euclideousLines![i].restartMelodyPasses = []
        }
        return d
    }

    // MARK: the split itself
    /// The same scene on both sides of a landing is the unsplit output, event for event — every factory preset and every authored document, with the line inside a window and on its very end.
    func testLandingTheSameSceneChangesNothing() {
        for doc in HardeningCorpus.presets + HardeningCorpus.authored {
            let d = doc.make()
            for frames in [512, 500] {     // 500: every bar line is a window boundary
                let a = Harness(HardeningCorpus.box(for: d, sameNoteGuard: false)), b = Harness(HardeningCorpus.box(for: d, sameNoteGuard: false))
                play(a, to: 17, frames: frames)
                for (k, line) in [4.0, 8, 12].enumerated() {
                    let t = UInt64(k + 1), box = HardeningCorpus.box(for: d, sameNoteGuard: false, sceneToken: t)
                    b.store.stage(staged(box, token: t, at: line))
                    play(b, to: line + 1, frames: frames)
                    XCTAssertEqual(b.kernel.sceneLandedToken(), t, doc.name)
                    b.publish(box)
                }
                play(b, to: 17, frames: frames)
                same(a.events, b.events, "\(doc.name), \(frames) frames")
            }
        }
    }

    // MARK: 1 — nothing staged
    /// With the flag off nothing is ever staged, and then the new entry point is the old one call for call.
    func testWithNothingStagedTheOutputIsThePlainRoutersOwn() {
        for doc in HardeningCorpus.presets {
            let box = HardeningCorpus.box(for: doc.make())
            func play(_ scenes: Bool) -> [WireEvent] {
                let r = Router(), pool = NotePool(), rec = WireRecorder(); var diag = KernelDiag()
                for w in 0..<700 {
                    let t = Double(w * 512), beat = t / samplesPerBeat
                    if scenes { r.processScenes(staged: nil, sceneLive: 0, box: box, pool: pool, playing: w < 690, beatPos: beat, tempo: 120, beatsPerBar: 4, sampleRate: 48_000, timestampSample: t, frameCount: 512, out: rec, diag: &diag) }
                    else { r.process(box: box, pool: pool, playing: w < 690, beatPos: beat, tempo: 120, beatsPerBar: 4, sampleRate: 48_000, timestampSample: t, frameCount: 512, out: rec, diag: &diag) }
                }
                return rec.events
            }
            XCTAssertEqual(play(true), play(false), doc.name)
        }
    }

    // MARK: 5 — load timing
    func testABarLoadLandsExactlyOnTheLine() {
        for frames in [64, 500, 512, 1024, 4096] {
            let a = plain(out: 1), b = plain(out: 2)
            let h = Harness(HardeningCorpus.box(for: a))
            h.store.stage(staged(HardeningCorpus.box(for: b, sceneToken: 1), token: 1, at: 8))
            play(h, to: 12, frames: frames)
            let line = Int64(8 * samplesPerBeat)
            XCTAssertFalse(ons(h, cable: 1).isEmpty); XCTAssertTrue(ons(h, cable: 1).allSatisfy { $0.sample < line }, "\(frames): the old scene stops at the line")
            XCTAssertTrue(ons(h, cable: 2).allSatisfy { $0.sample >= line }, "\(frames)"); XCTAssertEqual(h.kernel.sceneLandedToken(), 1)
            XCTAssertTrue(ons(h, cable: 2).contains { $0.sample == line } || ons(h, cable: 2).first!.sample - line < 24_000, "\(frames): the new one is playing from it")
        }
    }
    func testNowLandsLateAtOnceAndAMissedBarDoesNot() {
        let h = Harness(HardeningCorpus.box(for: plain(out: 1)))
        play(h, to: 5, frames: 512)
        h.store.stage(staged(HardeningCorpus.box(for: plain(out: 2), sceneToken: 1), token: 1, at: 4)); h.render(512)
        XCTAssertEqual(h.kernel.sceneLandedToken(), 0, "a bar line already past is not landed late")
        h.store.stage(staged(HardeningCorpus.box(for: plain(out: 2), sceneToken: 2), token: 2, at: 4.9, lateOK: true)); h.render(512)
        XCTAssertEqual(h.kernel.sceneLandedToken(), 2, "NOW lands at once")
    }
    func testTheLandedSceneKeepsPlayingUntilTheDocumentHasIt() {
        let h = Harness(HardeningCorpus.box(for: plain(out: 1)))
        h.store.stage(staged(HardeningCorpus.box(for: plain(out: 2), sceneToken: 1), token: 1, at: 4))
        play(h, to: 6, frames: 512)
        h.publish(HardeningCorpus.box(for: plain(out: 1)))          // an old edit still on its way
        let n = h.events.count; play(h, to: 8, frames: 512)
        XCTAssertTrue(h.events[n...].filter { $0.isNoteOn && $0.cable == 1 }.isEmpty)
        h.publish(HardeningCorpus.box(for: plain(out: 4), sceneToken: 1))
        let m = h.events.count; play(h, to: 10, frames: 512)
        XCTAssertFalse(h.events[m...].filter { $0.isNoteOn && $0.cable == 3 }.isEmpty, "a box that contains the landing is the truth again")
    }

    // MARK: 10, 11 — revert
    func testARevertWaitsForTheFingerAndForAnEditOnItsWay() {
        let h = Harness(HardeningCorpus.box(for: plain(out: 1)))
        let s = staged(HardeningCorpus.box(for: plain(out: 2), sceneToken: 1), token: 1, at: 4, conditional: true, rev: 7)
        h.kernel.setSceneLive(held: true, rev: 7); h.store.stage(s); play(h, to: 5, frames: 512); XCTAssertEqual(h.kernel.sceneLandedToken(), 0, "held")
        let s2 = staged(HardeningCorpus.box(for: plain(out: 2), sceneToken: 2), token: 2, at: 8, conditional: true, rev: 7)
        h.kernel.setSceneLive(held: false, rev: 8); h.store.stage(s2); play(h, to: 9, frames: 512); XCTAssertEqual(h.kernel.sceneLandedToken(), 0, "an edit is on its way")
        let s3 = staged(HardeningCorpus.box(for: plain(out: 2), sceneToken: 3), token: 3, at: 12, conditional: true, rev: 8)
        h.store.stage(s3); play(h, to: 13, frames: 512); XCTAssertEqual(h.kernel.sceneLandedToken(), 3)
        XCTAssertTrue(ons(h, cable: 2).allSatisfy { $0.sample >= Int64(12 * samplesPerBeat) })
    }

    // MARK: amendment 1
    /// Everything a run of BAR loads and reverts emits, as one number per document: RESTART from the line, with the steps counted afresh.
    private func barLandings(_ d: PluginState, frames: Int) -> UInt64 {
        let h = Harness(HardeningCorpus.box(for: d, sameNoteGuard: false))
        for (k, line) in [4.0, 8, 12, 20].enumerated() {
            let t = UInt64(k + 1), box = HardeningCorpus.box(for: d, sameNoteGuard: false, sceneToken: t, sceneStartBeat: line, sceneStartToken: t)
            h.store.stage(staged(box, token: t, at: line, conditional: k % 2 == 1, fresh: 0x0F)); play(h, to: line + 1.5, frames: frames)
            XCTAssertEqual(h.kernel.sceneLandedToken(), t); h.publish(box)
        }
        play(h, to: 26, frames: frames)
        var f: UInt64 = 0xcbf2_9ce4_8422_2325
        for e in h.events { for v in [UInt64(bitPattern: e.sample), UInt64(e.cable), UInt64(e.b0), UInt64(e.b1), UInt64(e.b2)] { f = (f ^ v) &* 0x100_0000_01b3 } }
        return f
    }
    /// Test 2: a load or a revert on a bar line plays what the first build played (fingerprints taken from it). Lanes that play no chords: the chord grids restart since §2.3.
    func testLandingsOnABarLineAreTheFirstBuilds() {
        let docs = [plain(out: 2, steps: 7, hits: 4), plain(out: 15, steps: 3, hits: 2, rates: [.r1_8d, .r1_16t, .r1_4d, .r1_32])]
        let got = docs.flatMap { d in [512, 500].map { String(barLandings(d, frames: $0), radix: 16) } }
        XCTAssertEqual(got, ["b95fe055a67c3c9d", "2513f6aa05f61395", "251f37e1ab0ab7d9", "1facfa7b0de78f41"])
    }
    /// Test 1 (amendment 3): NOW with RESTART, anywhere in a phrase. From the landing on, the scene plays what the same scene plays when it lands on the 4-bar phrase line before it; nothing of it is heard earlier.
    func testNowWithRestartCountsFromTheHostPhraseLine() {
        XCTAssertEqual(fourfoldSceneStartBeat(landing: 9.5, barBeats: 4), 0); XCTAssertEqual(fourfoldSceneStartBeat(landing: 16, barBeats: 4), 16); XCTAssertEqual(fourfoldSceneStartBeat(landing: 31.9, barBeats: 4), 16)
        XCTAssertEqual(fourfoldSceneStartBeat(landing: 26, barBeats: 4), 16); XCTAssertEqual(fourfoldSceneStartBeat(landing: 13, barBeats: 3), 12); XCTAssertEqual(fourfoldSceneStartBeat(landing: 5, barBeats: 0), 0)
        var chains = plain(out: 2, steps: 7, hits: 4)
        chains.euclideousLines![0].restartRhythmBars = [2, 1]; chains.euclideousLines![1].restartMelodyPasses = [2]; chains.euclideousAllChain = [3]
        var late = plain(out: 2, steps: 5, hits: 3)                          // hits that sound inside their step, not on it
        for i in 0..<4 { late.euclideousLines![i].offsetFraction = 0.45 }
        for (name, d) in [("plain", plain(out: 2, steps: 7, hits: 4)), ("chains", chains), ("late hits", late), ("dotted", plain(out: 2, steps: 5, hits: 3, rates: [.r1_8d, .r1_16t, .r1_4d, .r1_32]))] {
            for bpb in [3.0, 4, 7] {
                for into in [0.25, 1.5, min(3.9, bpb - 0.1)] {
                    for (bar, frames) in [(0.0, 512), (2, 512), (4, 512), (6, 512), (7, 500), (9, 500)] {
                        let land = bar * bpb + into, start = fourfoldSceneStartBeat(landing: land, barBeats: bpb), line = start
                        XCTAssertEqual(start, (bar / 4).rounded(.down) * 4 * bpb)
                        func run(landing: Double) -> Harness {
                            let h = Harness(HardeningCorpus.box(for: plain(out: 1), sameNoteGuard: false, barBeats: bpb)); h.bpb = bpb
                            let box = HardeningCorpus.box(for: d, sameNoteGuard: false, sceneToken: 1, sceneStartBeat: start, sceneStartToken: 1, barBeats: bpb)
                            h.store.stage(FourfoldStagedScene(token: 1, box: box, landingBeat: landing, lateOK: true, conditional: false, rev: 0, freshLanes: 0x0F, countsFrom: start))
                            play(h, to: landing + 0.1, frames: frames); XCTAssertEqual(h.kernel.sceneLandedToken(), 1); h.publish(box); play(h, to: land + 5 * bpb, frames: frames)
                            return h
                        }
                        let now = run(landing: land), ref = run(landing: line), at = Int64(land * samplesPerBeat), what = "\(name), \(bpb)-beat bars, \(into) into bar \(Int(bar) + 1)"
                        let a = ons(ref, cable: 2).filter { $0.sample >= at - 1 }, b = ons(now, cable: 2)
                        XCTAssertFalse(a.isEmpty, what); XCTAssertFalse(b.contains { $0.sample < at - 1 }, "\(what): a hit from before the landing")
                        same(a, b, what)
                    }
                }
            }
        }
    }

    // MARK: amendment 2 — the progression plays on
    /// Lanes whose loop and riff both last exactly one bar, all playing chords, with grid settings `edit`.
    private func barLoops(_ edit: (inout MachineParams) -> Void) -> PluginState {
        var d = plain(out: 2, steps: 16, hits: 4, rates: [.r1_16, .r1_16, .r1_16, .r1_16])
        for i in 0..<4 { d.euclideousLines![i].steps = 16; d.euclideousLines![i].riffLength = 4; d.euclideousLines![i].poolSrcMask = i % 2 == 0 ? 0b00010 : 0b10000 }
        var g = MachineParams(); g.chordsDegrees = [0, 1, 2, 3, 4, 5, 6, 0]; edit(&g); d.euclideousChordSets = [g, g]
        return d
    }
    private let gridKinds: [(String, (inout MachineParams) -> Void)] = [
        ("time", { $0.chordsRate = .r1_2 }), ("dotted and rotated", { $0.chordsRate = .r1_2d; $0.chordsRotate = 2 }), ("time, restart every 3 bars", { $0.restartOn = true; $0.restartEvery = 3; $0.chordsRate = .r1_2 }),
        ("time, restart by loop", { $0.restartOn = true; $0.restartUnit = .loop; $0.restartLane = 1; $0.restartEvery = 3; $0.chordsRate = .r1_2 }),
        ("loop", { $0.advanceUnit = .loop; $0.advanceLane = 1 }), ("every 2nd loop", { $0.advanceUnit = .loop; $0.advanceLane = 2; $0.advanceEvery = 2 }), ("riff", { $0.advanceUnit = .riff; $0.advanceLane = 1 }),
        ("loop, restart every 5 bars", { $0.advanceUnit = .loop; $0.restartOn = true; $0.restartEvery = 5 }),
        ("loop, restart by riff", { $0.advanceUnit = .loop; $0.restartOn = true; $0.restartUnit = .riff; $0.restartLane = 1; $0.restartEvery = 3 })]
    /// Reverts every bar or two: with lanes that fit the bar, everything sounds as if there had been none — the whole progression plays.
    func testTheWholeProgressionPlaysThroughReverts() {
        for (name, edit) in gridKinds { for (lines, frames) in [([4.0, 8, 12, 16, 20], 512), ([4, 12, 20], 500)] {
            let d = barLoops(edit), ref = Harness(HardeningCorpus.box(for: d, sameNoteGuard: false)), h = Harness(HardeningCorpus.box(for: d, sameNoteGuard: false))
            play(ref, to: 40, frames: frames)
            var start = 0.0, chords = FourfoldChordOrigins.zero
            for (k, line) in lines.enumerated() {
                let t = UInt64(k + 1)
                chords = fourfoldSceneChordsCarried(from: d, to: d, landing: line, barBeats: 4, startBeat: start, chords: chords); start = line
                let box = HardeningCorpus.box(for: d, sameNoteGuard: false, sceneToken: t, sceneStartBeat: line, sceneStartToken: t, sceneChords: chords)
                h.store.stage(staged(box, token: t, at: line, conditional: true, fresh: 0x0F)); play(h, to: line + 1, frames: frames); XCTAssertEqual(h.kernel.sceneLandedToken(), t); h.publish(box)
            }
            play(h, to: 40, frames: frames)
            XCTAssertGreaterThan(Set(ons(ref, cable: 2).map { $0.b1 }).count, 4, name)
            same(ons(ref), ons(h), "\(name), reverts at \(lines)")
        } }
    }
    /// Switching between two scenes with different chords: from each landing on, the scene's grid sounds as it would had it been playing since beat 0 — no switch restarts it.
    func testSwitchingScenesNeverRestartsTheChords() {
        for (name, edit) in gridKinds {
            let a = barLoops(edit), b = barLoops { edit(&$0); $0.chordsDegrees = [6, 4, 2, 0, 5, 3, 1, 2] }, docs = [a, b]
            let refs = docs.map { d -> Harness in let h = Harness(HardeningCorpus.box(for: d, sameNoteGuard: false)); play(h, to: 33, frames: 512); return h }
            let h = Harness(HardeningCorpus.box(for: a, sameNoteGuard: false)), lines = [4.0, 12, 16, 28, 32]
            var start = 0.0, chords = FourfoldChordOrigins.zero, want =   // a note ON a line may sit one sample before it
                 ons(refs[0]).filter { $0.sample < Int64(4 * samplesPerBeat) - 1 }
            for (k, line) in lines.dropLast().enumerated() {
                let t = UInt64(k + 1), to = docs[(k + 1) % 2]
                chords = fourfoldSceneChordsCarried(from: docs[k % 2], to: to, landing: line, barBeats: 4, startBeat: start, chords: chords); start = line
                let box = HardeningCorpus.box(for: to, sameNoteGuard: false, sceneToken: t, sceneStartBeat: line, sceneStartToken: t, sceneChords: chords)
                h.store.stage(staged(box, token: t, at: line, fresh: 0x0F)); play(h, to: line + 1, frames: 512); XCTAssertEqual(h.kernel.sceneLandedToken(), t); h.publish(box)
                want += ons(refs[(k + 1) % 2]).filter { $0.sample >= Int64(line * samplesPerBeat) - 1 && $0.sample < Int64(lines[k + 1] * samplesPerBeat) - 1 }
            }
            play(h, to: 33, frames: 512)
            same(want, ons(h).filter { $0.sample < Int64(32 * samplesPerBeat) - 1 }, name)
        }
    }
    /// A lane cut short by the landing: its loops are counted as they are heard, on top of the ones before. At the landing itself no chord moves, whatever the grid and wherever in the bar.
    func testLoopsAreCountedOnAcrossALanding() {
        var d = barLoops { $0.advanceUnit = .loop; $0.advanceLane = 0 }
        d.euclideousLines![0].steps = 12                                                              // 3 beats
        let cfg = d.euclideousChordSetsResolved[0].chordsAdvanceConfig
        func column(_ d: PluginState, _ b: Double, start: Double, _ o: FourfoldChordOrigins) -> Int {
            let g = d.euclideousChordSetsResolved[0]
            let s = chordsScheduleAsk(g.chordsAdvanceConfig, honourRestarts: false, allChain: []).map { euclideousRestartScheduleSet(lines: d.euclideousLinesResolved, barBeats: 4, defaultRateBeats: 0.25, riffColumns: 8, allChain: $0.allChain, startBeat: start, riffLanes: $0.riffLanes) }
            return chordColumn(g.chordsAdvanceConfig, beat: b, schedule: s, barBeats: 4, origin: o[0])
        }
        let a = fourfoldSceneChordsCarried(from: d, to: d, landing: 4, barBeats: 4, startBeat: 0, chords: .zero)
        XCTAssertEqual([4, 6.9, 7, 10].map { column(d, $0, start: 4, a) }, [1, 1, 2, 3])
        let b = fourfoldSceneChordsCarried(from: d, to: d, landing: 8, barBeats: 4, startBeat: 4, chords: a)
        XCTAssertEqual([8, 10.9, 11, 14].map { column(d, $0, start: 8, b) }, [2, 2, 3, 4])
        XCTAssertEqual(column(d, 5, start: 8, b), 2, "a delayed lane reading from before it holds the chord of the landing")
        XCTAssertEqual(cfg.advanceUnit, .loop)
        for (name, edit) in gridKinds { for lanes in [12, 10, 7] {
            var e = barLoops(edit); for i in 0..<4 { e.euclideousLines![i].steps = lanes + i; e.euclideousLines![i].riffLength = 3 }
            var start = 0.0, o = FourfoldChordOrigins.zero
            for land in [5.5, 8, 14.25, 24, 37] {
                let n = fourfoldSceneChordsCarried(from: e, to: e, landing: land, barBeats: 4, startBeat: start, chords: o), s = fourfoldSceneStartBeat(landing: land, barBeats: 4)
                XCTAssertEqual(column(e, land, start: start, o), column(e, land, start: s, n), "\(name), \(lanes) steps, landing at \(land)")
                start = s; o = n
            }
        } }
    }

    // ── scenes whose grids step differently (the adversarial review, 2026-12-17) ──
    /// Lane 1 only drives the loops (its length is `loop` 1/16 steps); lanes 2-4 play the chords, the same rhythm every bar.
    private func grids(loop: Int = 16, lane2: Int = 16, rate: ArpRate = .r1_16, _ edit: (inout MachineParams) -> Void = { _ in }) -> PluginState {
        var d = plain(out: 2, steps: 16, hits: 4, rates: [rate, .r1_16, .r1_16, .r1_16])
        for i in 0..<4 { d.euclideousLines![i].steps = i == 0 ? loop : (i == 1 ? lane2 : 16); d.euclideousLines![i].riffLength = 4; d.euclideousLines![i].riffOutMask = i < 2 ? 1 : 2; d.euclideousLines![i].poolSrcMask = 0b00010 }
        var g = MachineParams(); g.chordsDegrees = [0, 1, 2, 3, 4, 5, 6]; g.chordsSteps = 7; g.chordsRate = .r1_1; edit(&g); d.euclideousChordSets = [g, g]
        return d
    }
    /// Which chord (0…6) sounds in each bar; -1 for a mixture.
    private func heard(_ h: Harness, bars: Int) -> [Int] {
        func sets(_ h: Harness, _ n: Int) -> [Set<UInt8>] { (0..<n).map { b in Set(ons(h, cable: 2).filter { $0.sample >= Int64(Double(b) * 4 * samplesPerBeat) - 1 && $0.sample < Int64(Double(b + 1) * 4 * samplesPerBeat) - 1 }.map { $0.b1 }) } }
        let r = Harness(HardeningCorpus.box(for: grids(), sameNoteGuard: false)); play(r, to: 28, frames: 512)
        let ref = sets(r, 7); XCTAssertEqual(Set(ref).count, 7)
        return sets(h, bars).map { ref.firstIndex(of: $0) ?? -1 }
    }
    private struct Landing { var at: Double, to: PluginState, carry = false }
    /// What the audio unit does with each landing: `stageScene`, then `commitScene`.
    private func land(_ first: PluginState, _ ls: [Landing], to end: Double) -> (Harness, [(start: Double, chords: FourfoldChordOrigins)]) {
        let h = Harness(HardeningCorpus.box(for: first, sameNoteGuard: false))
        var start = 0.0, chords = FourfoldChordOrigins.zero, live = first, log: [(start: Double, chords: FourfoldChordOrigins)] = []
        for (k, l) in ls.enumerated() {
            let t = UInt64(k + 1)
            chords = fourfoldSceneChordsCarried(from: live, to: l.to, landing: l.at, barBeats: 4, startBeat: start, chords: chords)
            if !l.carry { start = fourfoldSceneStartBeat(landing: l.at, barBeats: 4) }
            let box = HardeningCorpus.box(for: l.to, sameNoteGuard: false, sceneToken: t, sceneStartBeat: start, sceneStartToken: t, sceneChords: chords)
            h.store.stage(FourfoldStagedScene(token: t, box: box, landingBeat: l.at, lateOK: true, conditional: false, rev: 0, freshLanes: l.carry ? fourfoldSceneFreshLanes(from: live.euclideousLinesResolved, to: l.to.euclideousLinesResolved) : 0x0F, countsFrom: l.carry ? nil : start))
            play(h, to: l.at + 0.25, frames: 512); XCTAssertEqual(h.kernel.sceneLandedToken(), t); h.publish(box); live = l.to; log.append((start, chords))
        }
        play(h, to: end, frames: 512); return (h, log)
    }
    /// The chord the page shows: the schedule and the column as `chordsPagePlayingColumn` asks for them.
    private func shown(_ d: PluginState, _ beat: Double, _ s: (start: Double, chords: FourfoldChordOrigins)) -> Int {
        let g = d.euclideousChordSetsResolved[0]
        let sc = chordsScheduleAsk(g.chordsAdvanceConfig, honourRestarts: g.honourRestartsResolved, allChain: d.allChainResolved).map { euclideousRestartScheduleSet(lines: d.euclideousLinesResolved, barBeats: 4, defaultRateBeats: 0.25, riffColumns: 8, allChain: $0.allChain, startBeat: s.start, riffLanes: $0.riffLanes) }
        return chordColumn(g.chordsAdvanceConfig, beat: beat, schedule: sc, barBeats: 4, origin: s.chords[0])
    }
    func testAGridOfAnotherKindGoesOnFromTheChordPlaying() {
        let time = grids(), loop = grids { $0.advanceUnit = .loop }, riff = grids { $0.advanceUnit = .riff }, onward = (0..<16).map { $0 % 7 }
        for (name, a, b) in [("loop, time", loop, time), ("riff, time", riff, time), ("time, loop", time, loop), ("riff, loop", riff, loop)] { for bars in [1, 2, 3, 4] { for carry in [false, true] {
            let ls = (1..<(16 / bars)).map { Landing(at: Double($0 * bars * 4), to: $0 % 2 == 1 ? b : a, carry: carry) }
            XCTAssertEqual(heard(land(a, ls, to: 64).0, bars: 16), onward, "\(name), a switch every \(bars) bars, carry \(carry)")
        } } }
        // B moves two chords a bar (lane 2 loops every half bar): A comes back on the one B has reached
        let a = grids(lane2: 8) { $0.advanceUnit = .loop }, b = grids(lane2: 8) { $0.advanceUnit = .loop; $0.advanceLane = 1 }
        XCTAssertEqual(Array(heard(land(a, [.init(at: 16, to: b), .init(at: 32, to: a)], to: 48).0, bars: 12)[8...]), [5, 6, 0, 1])
        // every second loop, with the switch halfway: neither stalls, though neither ever completes two loops of its own
        let two = grids { $0.advanceUnit = .loop; $0.advanceEvery = 2 }, too = grids { $0.advanceUnit = .loop; $0.advanceLane = 1; $0.advanceEvery = 2 }
        XCTAssertEqual(heard(land(two, (1..<12).map { Landing(at: Double($0 * 4), to: $0 % 2 == 1 ? too : two) }, to: 48).0, bars: 12), (0..<12).map { $0 / 2 })
    }
    /// A grid's own RESTART: its count waits while a scene without one plays.
    func testAGridsOwnRestartIsCountedOnWhenItsSceneComesBack() {
        let a = grids { $0.restartOn = true; $0.restartUnit = .loop; $0.restartEvery = 4 }, b = grids()
        XCTAssertEqual(heard(land(a, [.init(at: 12, to: b), .init(at: 24, to: a)], to: 48).0, bars: 12), [0, 1, 2, 3, 4, 5, 6, 0, 1, 2, 3, 0])
    }
    /// CARRY: the scene's followed lane loops half as often; the progression goes on from its chord, at the new pace.
    func testCarryNeverMovesTheChordsAtTheLanding() {
        let a = grids { $0.advanceUnit = .loop }, b = grids(rate: .r1_8) { $0.advanceUnit = .loop }
        XCTAssertEqual(heard(land(a, [.init(at: 16, to: b, carry: true)], to: 32).0, bars: 8), [0, 1, 2, 3, 4, 4, 5, 5])
        XCTAssertEqual(heard(land(a, [.init(at: 16, to: grids()), .init(at: 32, to: a, carry: true)], to: 48).0, bars: 12), (0..<12).map { $0 % 7 })
    }
    /// A NOW landing inside the first bar has no start point (the lanes count from beat 0 anyway), but the chords' place is kept — by the engine, the page and the landing after it alike.
    func testALandingInTheFirstBarKeepsTheChords() {
        let a = grids(loop: 4) { $0.advanceUnit = .loop }, b = grids { $0.advanceUnit = .loop }
        let (h, log) = land(a, [.init(at: 3.5, to: b), .init(at: 16, to: b)], to: 32), got = heard(h, bars: 8)
        XCTAssertEqual(Array(got[1...]), [4, 5, 6, 0, 1, 2, 3])
        XCTAssertEqual((1..<8).map { shown(b, Double($0) * 4 + 1, log[$0 < 4 ? 0 : 1]) }, Array(got[1...]), "the page shows what plays")
    }
    /// STEPS and ROTATE of the next grid; an undo or a hand edit to another kind of grid counts on from the landing too.
    func testTheColumnIsKeptAcrossStepsAndRotate() {
        func c(_ steps: Int, _ rot: Int, rate: Double = 4, _ u: ChordsAdvanceUnit = .time) -> ChordsAdvanceConfig { ChordsAdvanceConfig(rateBeats: rate, steps: steps, rotate: rot, advanceUnit: u, advanceLane: 0, advanceEvery: 1, restartOn: false, restartUnit: .bar, restartLane: 0, restartEvery: 1) }
        func go(_ p: ChordsAdvanceConfig, _ q: ChordsAdvanceConfig, at: Double) -> (Int, [Int]) {
            let o = chordsOriginAtLanding(at, from: p, to: q, schedule: nil, barBeats: 4, origin: .zero)
            return (chordColumn(p, beat: at, schedule: nil, barBeats: 4), [0.0, 3.9, 4, 8].map { chordColumn(q, beat: at + $0, schedule: nil, barBeats: 4, origin: o) })
        }
        XCTAssertEqual(go(c(8, 0), c(8, 3), at: 20).1, [5, 5, 6, 7]); XCTAssertEqual(go(c(8, 2), c(8, -1), at: 20).0, 7); XCTAssertEqual(go(c(8, 2), c(8, -1), at: 20).1, [7, 7, 0, 1])
        XCTAssertEqual(go(c(8, 0), c(4, 1), at: 24).1, [2, 2, 3, 0], "wrapped into fewer steps")
        XCTAssertEqual(go(c(8, 0), c(8, 0, rate: 8), at: 20).1, [5, 5, 6, 6], "another rate changes on the host's own multiples of it")
        XCTAssertEqual(euclideousChordNextColumn(c(8, 0), beat: 21, schedule: nil, barBeats: 4, origin: chordsOriginAtLanding(20, from: c(8, 0), to: c(8, 0), schedule: nil, barBeats: 4, origin: .zero)), 6)
    }
    /// The transport jumped after the landing was prepared: it is not landed, at the jump or later, until the page has prepared it again. And a NOW reached late reports the beat it really landed on.
    func testALandingPreparedBeforeAJumpIsNotLanded() {
        let h = Harness(HardeningCorpus.box(for: plain(out: 1))); play(h, to: 15.9, frames: 512)
        func stage(_ t: UInt64, at b: Double) { h.store.stage(FourfoldStagedScene(token: t, box: HardeningCorpus.box(for: plain(out: 2), sceneToken: t), landingBeat: b, lateOK: true, conditional: false, rev: 0, freshLanes: 0x0F, run: h.kernel.sceneRun())) }
        let before = h.kernel.sceneRun(); stage(1, at: 16.05)
        h.baseSample = h.sampleTime                                                                    // the host loops back to 0
        play(h, to: 1, frames: 512); XCTAssertEqual(h.kernel.sceneLandedToken(), 0); XCTAssertNotEqual(h.kernel.sceneRun(), before)
        stage(2, at: 0.9); play(h, to: 1.2, frames: 512); XCTAssertEqual(h.kernel.sceneLandedToken(), 2)
        XCTAssertEqual(h.kernel.sceneLandedBeat(), 1, accuracy: 0.03)
        h.publish(HardeningCorpus.box(for: plain(out: 2), sceneToken: 2)); stage(3, at: 4); play(h, to: 5, frames: 512); XCTAssertEqual(h.kernel.sceneLandedBeat(), 4)
    }
    /// Review 2026-12-18: a box start kept ready for play (`hostOnly`, late allowed, at the host's parked beat) does not land when KEEP PLAYING's free run starts its own beat at 0 — and does the moment the host plays.
    func testABoxStartNeverLandsInTheFreeRun() {
        let live = HardeningCorpus.box(for: plain(out: 1)), other = HardeningCorpus.box(for: plain(out: 2), sceneToken: 1)
        func landed(hostOnly: Bool, hostPlaying: Bool) -> UInt64 {
            let r = Router(), pool = NotePool(), rec = WireRecorder(); var diag = KernelDiag()
            let s = FourfoldStagedScene(token: 1, box: other, landingBeat: 0, lateOK: true, conditional: false, rev: 0, freshLanes: 0x0F, run: r.sceneRun, hostOnly: hostOnly)
            for w in 0..<40 {
                let t = Double(w * 512)
                r.processScenes(staged: Unmanaged.passUnretained(s), sceneLive: 0, box: live, pool: pool, playing: true, beatPos: t / samplesPerBeat + 0.01, tempo: 120, beatsPerBar: 4, sampleRate: 48_000, timestampSample: t, frameCount: 512, hostPlaying: hostPlaying, out: rec, diag: &diag)
            }
            return withExtendedLifetime(s) { r.sceneLandedToken }
        }
        XCTAssertEqual(landed(hostOnly: true, hostPlaying: false), 0, "the free run: the box start waits")
        XCTAssertEqual(landed(hostOnly: true, hostPlaying: true), 1, "the host plays: it lands at once")
        XCTAssertEqual(landed(hostOnly: false, hostPlaying: false), 1, "a hand tap still lands in the free run, as before")
    }
    private struct Dice { var s: UInt64; mutating func n(_ m: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(m)) } }
    private func anyGrid(_ r: inout Dice, honour: Bool) -> MachineParams {
        var g = MachineParams(); g.chordsSteps = 16; g.honourRestarts = honour; g.chordsRate = ([.r1_2, .r1_2d, .r1_4, .r1_1] as [StepRate])[r.n(4)]
        g.advanceUnit = ChordsAdvanceUnit.allCases[r.n(3)]; g.advanceLane = r.n(4); g.advanceEvery = 1 + r.n(3)
        g.restartOn = r.n(3) > 0; g.restartUnit = ([.bar, .loop, .riff] as [ChordsRestartUnit])[r.n(3)]; g.restartLane = r.n(4); g.restartEvery = 1 + r.n(6)
        return g
    }
    private func anyLanes(_ r: inout Dice) -> PluginState {
        var d = FourfoldScenesTests.fresh()
        for i in 0..<4 {
            let st = 3 + r.n(14)
            d.euclideousLines![i].steps = st; d.euclideousLines![i].pulses = 1 + r.n(min(st, 7)); d.euclideousLines![i].rate = ([.r1_16, .r1_8, .r1_8t, .r1_4, .r1_8d, .r1_16t] as [ArpRate])[r.n(6)]; d.euclideousLines![i].riffLength = 1 + r.n(8)
            d.euclideousLines![i].restartRhythmBars = r.n(3) == 0 ? [UInt8(1 + r.n(3)), UInt8(1 + r.n(3))] : []; d.euclideousLines![i].restartMelodyPasses = r.n(3) == 0 ? [UInt8(1 + r.n(3))] : []
        }
        d.euclideousAllChain = r.n(3) == 0 ? [UInt8(1 + r.n(4))] : []
        return d
    }
    /// Six random landings in a row against a counter that only ever counts what it hears: the same grid in every scene, everything else different. And with a different grid in every scene, no landing moves the chord (unless the grid's own RESTART falls on it).
    func testRandomLandingsAgainstACounter() {
        for mixed in [false, true] {
            var r = Dice(s: 7), bad = 0
            for trial in 0..<300 where bad < 5 {
                let bpb = [3.0, 3.5, 4, 5, 7][r.n(5)], honour = r.n(2) == 1
                var g = anyGrid(&r, honour: honour), c = g.chordsAdvanceConfig
                func sched(_ d: PluginState, _ start: Double) -> EuclideousRestartScheduleSet? { chordsScheduleAsk(c, honourRestarts: honour, allChain: d.allChainResolved).map { euclideousRestartScheduleSet(lines: d.euclideousLinesResolved, barBeats: bpb, defaultRateBeats: 0.25, riffColumns: 8, allChain: $0.allChain, startBeat: start, riffLanes: $0.riffLanes) } }
                func cnt(_ loop: Bool, _ lane: Int, _ s: EuclideousRestartScheduleSet?, _ b: Double) -> Int64 { guard let l = s?.lane(lane) else { return 0 }; return loop ? l.loopCount(atOrBefore: b) : max(0, l.riffCompletionCount(atOrBefore: b)) }
                var cur = anyLanes(&r); cur.euclideousChordSets = [g, g]
                var start = 0.0, o = FourfoldChordOrigins.zero, s = sched(cur, 0), adv: Int64 = 0, rst: Int64 = 0, at = 0.0, tick = 0, t0 = 0, lands: [Int] = []
                for _ in 0..<6 { t0 += 1 + r.n(48 * 14); if r.n(2) == 0 { t0 = Int((Double(t0) / 48 / bpb).rounded(.up) * bpb * 48) }; lands.append(t0) }
                var pa = cnt(c.advanceUnit == .loop, c.advanceLane, s, 0), pr = cnt(c.restartUnit == .loop, c.restartLane, s, 0), fail = ""
                while tick < lands.last! + 48 * 12, fail.isEmpty {
                    tick += 1; let b = Double(tick) / 48
                    if !mixed {
                        let a = c.advanceUnit == .time ? 0 : cnt(c.advanceUnit == .loop, c.advanceLane, s, b), q = c.restartUnit == .bar ? 0 : cnt(c.restartUnit == .loop, c.restartLane, s, b)
                        adv += a - pa; pa = a
                        if c.restartOn {
                            if c.restartUnit == .bar { let k = b / (bpb * Double(c.restartEvery)); if abs(k - k.rounded()) < 1e-9 { adv = 0; at = b } }
                            else { rst += q - pr; if q > pr, rst >= Int64(c.restartEvery) { rst = 0; adv = 0; at = b } }
                        }
                        pr = q
                        let n = c.advanceUnit == .time ? Int(((b - at + 1e-7) / c.rateBeats).rounded(.down)) : Int(adv) / c.advanceEvery, got = chordColumn(c, beat: b, schedule: s, barBeats: bpb, origin: o[0])
                        if n % 16 != got { fail = "want \(n % 16) got \(got)" }
                    }
                    guard lands.contains(tick), fail.isEmpty else { continue }
                    let was = chordColumn(c, beat: b, schedule: s, barBeats: bpb, origin: o[0]), c0 = c
                    var nx = anyLanes(&r); if mixed { g = anyGrid(&r, honour: honour); c = g.chordsAdvanceConfig }
                    nx.euclideousChordSets = [g, g]
                    o = fourfoldSceneChordsCarried(from: cur, to: nx, landing: b, barBeats: bpb, startBeat: start, chords: o)
                    cur = nx; start = fourfoldSceneStartBeat(landing: b, barBeats: bpb); s = sched(nx, start)
                    pa = c.advanceUnit == .time ? 0 : cnt(c.advanceUnit == .loop, c.advanceLane, s, b); pr = c.restartUnit == .bar ? 0 : cnt(c.restartUnit == .loop, c.restartLane, s, b)
                    let k = b / (bpb * Double(c.restartEvery)), own = c.restartOn && c.restartUnit == .bar && abs(k - k.rounded()) < 1e-9
                    if chordColumn(c, beat: b, schedule: s, barBeats: bpb, origin: o[0]) != (own ? 0 : was) { fail = "the chord moved at the landing, from \(c0)" }
                }
                if !fail.isEmpty { bad += 1; XCTFail("trial \(trial), mixed \(mixed), beat \(Double(tick) / 48), \(bpb)-beat bars: \(fail); \(c); \(o[0]); landings \(lands.map { Double($0) / 48 })") }
            }
        }
    }

    // MARK: 6 — playheads
    /// RESTART on a bar line: from the line the lanes play exactly what they play from beat 0.
    func testRestartPlaysTheSceneFromItsFirstStep() {
        for (line, frames) in [(4.0, 512), (12, 500), (20, 333)] {
            let d = plain(out: 2, steps: 7, hits: 4)
            let ref = Harness(HardeningCorpus.box(for: d, sameNoteGuard: false)); play(ref, to: 9, frames: frames)
            let h = Harness(HardeningCorpus.box(for: plain(out: 1), sameNoteGuard: false))
            let box = HardeningCorpus.box(for: d, sameNoteGuard: false, sceneToken: 1, sceneStartBeat: line, sceneStartToken: 1)
            h.store.stage(staged(box, token: 1, at: line, fresh: 0x0F)); play(h, to: line + 1, frames: frames); h.publish(box); play(h, to: line + 9, frames: frames)
            let o = Int64(line * samplesPerBeat), end = Int64(8 * samplesPerBeat)
            same(ons(ref, cable: 2).filter { $0.sample < end - 2 }, ons(h, cable: 2).filter { $0.sample - o < end - 2 }, shift: o, "line \(line)")
        }
    }
    /// A step that does not divide the bar keeps its grid: step 1 is the first step at or after the line (Paul's decision 3).
    func testADottedLaneStartsAtItsFirstStepAfterTheLine() {
        var d = plain(out: 2, rates: [.r1_8d, .r1_8d, .r1_8d, .r1_8d])
        for i in 0..<4 { d.euclideousLines![i].steps = 4; d.euclideousLines![i].pulses = 1; d.euclideousLines![i].rotate = 0 }
        let h = Harness(HardeningCorpus.box(for: plain(out: 1)))
        let box = HardeningCorpus.box(for: d, sceneToken: 1, sceneStartBeat: 4, sceneStartToken: 1)
        h.store.stage(staged(box, token: 1, at: 4, fresh: 0x0F)); play(h, to: 5, frames: 512); h.publish(box); play(h, to: 11, frames: 512)
        let beats = Set(ons(h, cable: 2).map { Double($0.sample) / samplesPerBeat })
        XCTAssertEqual(beats.min()!, 4.5, accuracy: 1e-3, "0.75-beat steps: 4.5 is the first at or after 4")
        XCTAssertTrue(beats.allSatisfy { abs((($0 - 4.5) / 3).rounded() * 3 - ($0 - 4.5)) < 1e-3 }, "…and the 4-step pattern runs from there: \(beats.sorted())")
    }
    func testStopLoopAndSeekClearTheStartPoint() {
        let d = plain(out: 2, steps: 7, hits: 4)
        for jump in [true, false] {
            let box = HardeningCorpus.box(for: d, sceneToken: 1, sceneStartBeat: 4, sceneStartToken: 1)
            let h = Harness(HardeningCorpus.box(for: d)); h.store.stage(staged(box, token: 1, at: 4, fresh: 0x0F)); play(h, to: 6, frames: 512); h.publish(box)
            XCTAssertEqual(h.kernel.sceneStartDeadToken(), 0)
            if jump { h.baseSample = h.sampleTime - 16 * samplesPerBeat } else { h.stopAndFlush(); h.playing = true; h.baseSample = h.sampleTime }
            let from = h.sampleTime, base = h.baseSample, n = h.events.count
            for _ in 0..<300 { h.render(512) }
            XCTAssertEqual(h.kernel.sceneStartDeadToken(), 1, "the page hears of it")
            let ref = Harness(HardeningCorpus.box(for: d)); ref.sampleTime = from; ref.baseSample = base
            for _ in 0..<300 { ref.render(512) }
            let late = from + 1024      // the first step after a jump is each host's own matter
            XCTAssertEqual(h.events[n...].filter { $0.isNoteOn && Double($0.sample) > late }.map { "\($0.sample) \($0.b1)" }.sorted(), ref.events.filter { $0.isNoteOn && Double($0.sample) > late }.map { "\($0.sample) \($0.b1)" }.sorted(), jump ? "seek" : "stop")
        }
    }

    // MARK: 6 — the schedule under a start point (pure)
    private func inputs(_ rng: inout SystemRandomNumberGenerator, bar: Double, all: [UInt8], start: Double) -> EuclideousScheduleInputs {
        func lane(_ i: Int) -> EuclideousScheduleLaneInput {
            let n = Int.random(in: 2...16, using: &rng)
            var l = EuclideousScheduleLaneInput(sub: [0.25, 0.5, 1, 1.0 / 3, 0.125].randomElement(using: &rng)!, rawHit: (0..<n).map { $0 == 0 || Bool.random(using: &rng) })
            l.riffCycle = Int64.random(in: 1...9, using: &rng); l.advanceStep = Bool.random(using: &rng)
            if Bool.random(using: &rng) { l.rhythmLinks = [[1], [2], [2, 1], [4]].randomElement(using: &rng)!; l.rhythmUnit = [.bar, .pass, .riff].randomElement(using: &rng)!; l.rhythmSource = (i + 1) % 4 }
            if Bool.random(using: &rng) { l.melodyLinks = [[1], [3], [2, 2]].randomElement(using: &rng)!; l.melodyUnit = [.bar, .pass, .hit].randomElement(using: &rng)!; l.melodySource = Int.random(in: 0..<4, using: &rng) }
            l.withRhythm = Int.random(in: 0..<4, using: &rng) == 0
            return l
        }
        return EuclideousScheduleInputs(lanes: (0..<4).map(lane), barBeats: bar, allChain: all, startBeat: start)
    }
    /// A start point ON a bar line is beat 0 moved there: every restart, count and origin, for random lanes, chains and ALL.
    func testAStartOnABarLineIsTheWholeScheduleMovedThere() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<150 {
            let bar = [3.0, 4].randomElement(using: &rng)!, all: [UInt8] = [[], [2], [3, 1]].randomElement(using: &rng)!, k = Int.random(in: 1...9, using: &rng), start = Double(k) * bar
            var zero = inputs(&rng, bar: bar, all: all, start: 0)
            if zero.allChain.isEmpty { zero.allChain = [200] }                                // keeps the reference on the simulated tables, as a start point does
            var moved = zero; moved.startBeat = start
            let a = euclideousBuildRestartScheduleSet(zero, maxBars: 40, detectPeriod: false), b = euclideousBuildRestartScheduleSet(moved, maxBars: 40, detectPeriod: Bool.random(using: &rng))
            for i in 0..<4 {
                let x = a.lane(i)!, y = b.lane(i)!, t0 = Int64((start / zero.lanes[i].sub).rounded())
                var beat = 0.0
                while beat < bar * 24 {
                    let r = x.rhythmRecord(atOrBefore: beat), s = y.rhythmRecord(atOrBefore: beat + start)
                    XCTAssertEqual(r.beat + start, s.beat, accuracy: 1e-6); XCTAssertEqual(r.tick + t0, s.tick); XCTAssertEqual(r.pass, s.pass); XCTAssertEqual(r.hits, s.hits)
                    let m = x.melodyRecord(atOrBefore: beat), n = y.melodyRecord(atOrBefore: beat + start)
                    XCTAssertEqual(m.beat + start, n.beat, accuracy: 1e-6); XCTAssertEqual(m.tick + t0, n.tick); XCTAssertEqual(m.hits, n.hits)
                    XCTAssertEqual(x.passIndex(beat: beat), y.passIndex(beat: beat + start))
                    if failed { return XCTFail("lane \(i) at \(beat), start \(start), bar \(bar): \(zero.lanes[i])") }
                    beat += 0.37
                }
            }
        }
    }
    private var failed: Bool { (testRun?.failureCount ?? 0) > 0 }
    /// Mid-bar (NOW): bar-counting chains and ALL still restart on host bar lines.
    func testBarCountsStayOnBarLinesAfterAMidBarStart() {
        var l = EuclideousScheduleLaneInput(sub: 0.25, rawHit: [true, false, true, false, false]); l.rhythmLinks = [2]; l.rhythmUnit = .bar
        let free = EuclideousScheduleLaneInput(sub: 0.25, rawHit: [true, false, false])
        let s = euclideousBuildRestartScheduleSet(EuclideousScheduleInputs(lanes: [l, free, free, free], barBeats: 4, allChain: [3], startBeat: 9.3), maxBars: 64)
        XCTAssertEqual(s.lane(0)!.rhythmRecord(atOrBefore: 10).beat, 9.5, accuracy: 1e-9, "its first step at or after the start")
        var beats: [Double] = [], b = 9.5
        while let n = s.lane(0)!.nextRhythmRestart(after: b), n < 45 { beats.append(n); b = n }
        XCTAssertEqual(beats, [16, 20, 28, 32, 40, 44], "every 2 bars from bar line 8, and ALL every 3 from it")
        XCTAssertEqual(s.lane(1)!.nextRhythmRestart(after: 10), 20)
        XCTAssertEqual(euclideousAllAnchor(beat: 10, barBeats: 4, chain: [3], start: 9.3), 9.3); XCTAssertEqual(euclideousAllAnchor(beat: 21, barBeats: 4, chain: [3], start: 9.3), 20)
        XCTAssertEqual(euclideousAllAnchor(beat: 21, barBeats: 4, chain: [3], start: 0), 12)
    }

    // MARK: 7 — notes
    func testTwoHundredRandomLandingsLeaveNoNoteStuckOrCut() {
        var rng = SeededScenes(seed: 20261217)
        let docs = (HardeningCorpus.presets + HardeningCorpus.authored).map { $0.make() }
        for round in 0..<10 {
            let h = Harness(HardeningCorpus.box(for: docs[0])); h.bpb = 4
            var token: UInt64 = 0, keep: [FourfoldStagedScene] = []
            for k in 0..<20 {
                token += 1
                let d = docs[Int(rng.next() % UInt64(docs.count))], bar = rng.next() % 3 != 0, restart = rng.next() % 2 == 0
                let now = (h.sampleTime - h.baseSample) / samplesPerBeat
                let line = bar ? (now / 4).rounded(.down) * 4 + 4 : now + 0.1
                let box = HardeningCorpus.box(for: d, sceneToken: token, sceneStartBeat: restart ? line : 0, sceneStartToken: token)
                let s = staged(box, token: token, at: line, lateOK: !bar, fresh: restart ? 0x0F : 0); keep.append(s); h.store.stage(s)
                play(h, to: line + 0.3, frames: [256, 512, 777][k % 3]); XCTAssertEqual(h.kernel.sceneLandedToken(), token)
                h.publish(box); play(h, to: line + 1.5, frames: 512)
            }
            h.stopAndFlush()
            let v = HardeningInvariants.checkAll(h.events)
            XCTAssertTrue(v.isEmpty, "round \(round): \(v.prefix(3))"); XCTAssertEqual(h.kernel.diag.stuckReason, 0)
        }
    }
    /// §2.8: a note sounding across the line ends where it would have ended without the landing.
    func testANoteAcrossTheLineKeepsItsGate() {
        var a = plain(out: 1, steps: 4, hits: 1, rates: [.r1_4, .r1_4, .r1_4, .r1_4]); for i in 0..<4 { a.euclideousLines![i].riffGateShort = .s2; a.euclideousLines![i].riffGateLong = .s2; a.euclideousLines![i].rotate = 3; a.euclideousLines![i].steps = 4 }
        var b = plain(out: 8); for i in 0..<4 { b.euclideousLines![i].riffOn = false }      // a part's own next note always ends its last one, so the new scene is silent here
        func offs(_ land: Bool) -> [String] {
            let h = Harness(HardeningCorpus.box(for: a, sameNoteGuard: false))
            if land { h.store.stage(staged(HardeningCorpus.box(for: b, sameNoteGuard: false, sceneToken: 1), token: 1, at: 6)) }      // the hits are on beats 1, 5, 9 …, two beats long
            play(h, to: 6, frames: 512); let n = h.events.count; play(h, to: 8, frames: 512)
            return h.events[n...].filter { $0.isNoteOff && $0.cable == 1 && Double($0.sample) < 7.4 * samplesPerBeat }.map { "\($0.sample) \($0.b1)" }.sorted()
        }
        XCTAssertFalse(offs(false).isEmpty, "the fixture holds a note over the line"); XCTAssertEqual(offs(false), offs(true))
    }
}
/// The ferry's fuzz draws from its own stream, so no pinned fingerprint moves.
struct SeededScenes: RandomNumberGenerator { var s: UInt64; init(seed: UInt64) { s = seed }
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }
