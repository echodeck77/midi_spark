//  SessionLoadStateTests.swift — LOADED LANES PLAY (ferry 2026-12-24) §3 tests 3 and 8, and the chord HOLD or LATCH keeps (test 4).
//  Document A is left in one named state after another — its lanes off, a solo latched, mid-fill, a scene queued, a finger on a ribbon … — and document B is loaded over it. From the next start B plays what an engine that never
//  heard of A plays.

import XCTest

private typealias Words = EuclideousPendingRollSlots

/// One way to leave document A: how it is made from a plain one, and how it is driven to where it is left (the host still running).
private struct LeftState {
    let name: String
    var doc: (inout PluginState) -> Void = { _ in }
    var drive: (SessionHost) -> Void = { $0.playTicking(to: 6.3) }
}

final class SessionLoadStateTests: XCTestCase {
    private static let chord: [UInt8] = [62, 65, 69], frames = 512

    // MARK: the documents
    private static func lanes(_ d: inout PluginState, _ f: (inout EuclidLine, Int) -> Void) { var l = d.euclideousLinesResolved; for i in 0..<4 { f(&l[i], i) }; d.euclideousLines = l }
    /// Two scenes, the second active: scene 1 has lanes 3 and 4 off.
    private static func scenes(_ d: inout PluginState, _ sw: FourfoldSceneSwitch, _ heads: FourfoldScenePlayheads, revert: Int = 0) {
        let all = d.euclideousLinesResolved
        lanes(&d) { l, i in if i > 1 { l.riffOn = false; l.notesOn = false } }
        fourfoldCaptureScene(0, in: &d); d.euclideousLines = all; fourfoldCaptureScene(1, in: &d)
        d.fourfoldSceneSwitch = sw; d.fourfoldScenePlayheads = heads; d.fourfoldSceneRevert = revert
    }

    // MARK: the states
    private static let states: [LeftState] = [
        LeftState(name: "nothing special"),
        LeftState(name: "every lane off", doc: { lanes(&$0) { l, _ in l.riffOn = false; l.notesOn = false; l.enabled = false } }),
        LeftState(name: "a part soloed", doc: { $0.euclideousPartSoloMask = 0b0000_0100 }, drive: { h in h.playTicking(to: 6.3) }),
        LeftState(name: "a lane soloed under a finger", drive: { h in h.playTicking(to: 5); h.au.setEuclideousSoloLive(0b0010); h.au.setEuclideousPartSoloLive(0b0000_1100); h.playTicking(to: 6.3) }),
        LeftState(name: "every output muted", doc: { var m = EuclideousOutputMutes(); for o in 0..<4 { m[o] = EuclideousOutputMute(cells16: 0xFFFF, passes: 1) }; $0.euclideousOutputMutes = m }),
        LeftState(name: "every lane's mute cells lit", doc: { lanes(&$0) { l, _ in l.muteCells16 = 0xFFFF; l.muteUnit = 0 } }),
        LeftState(name: "mid-fill", doc: { lanes(&$0) { l, _ in l.fillOn = true; l.fillLoop = 4; l.fillBars = [Bool](repeating: true, count: 16); l.fillLength = 0 } }),
        LeftState(name: "in ALT", doc: { lanes(&$0) { l, _ in l.altUnit = .bar; l.altMainCount = 1; l.altAltCount = 8; var p = EuclideousAltPart(); p.outOn = true; p.out = 1; p.velOn = true; p.vel = 1; l.altRiff = p; l.altNotes = p } }),
        LeftState(name: "LATCH holding a chord let go", doc: { $0.euclideousHoldLatchMode = .latch }, drive: { h in h.playTicking(to: 4); h.release(chord); h.hold([48, 90]); h.playTicking(to: 5); h.release([48, 90]); h.playTicking(to: 6.3); h.hold(chord) }),
        LeftState(name: "HOLD holding a chord let go", doc: { $0.euclideousHoldLatchMode = .hold }, drive: { h in h.playTicking(to: 4); h.release(chord); h.playTicking(to: 6.3); h.hold(chord) }),
        LeftState(name: "locked lanes changed since their last line", doc: { d in d.euclideousLocks = d.euclideousLinesResolved.map { EuclideousLaneLock.locking($0, grid: .bar1) } },
                  drive: { h in h.playTicking(to: 5); h.au.editDocument { lanes(&$0) { l, _ in l.riffOn = false; l.notesOn = false } }; h.au.publishNowForTests(); h.playTicking(to: 6.3) }),
        LeftState(name: "a scene queued on BAR", doc: { scenes(&$0, .bar, .restart) }, drive: { h in h.playTicking(to: 5.2); h.au.sceneTap(0, enabled: true); h.playTicking(to: 5.8) }),
        LeftState(name: "a scene staged for a line just ahead", doc: { scenes(&$0, .bar, .restart) }, drive: { h in h.playTicking(to: 5.2); h.au.sceneTap(0, enabled: true); h.playTicking(to: 7.97) }),
        LeftState(name: "a scene landed mid-bar, its start point standing", doc: { scenes(&$0, .now, .restart) }, drive: { h in h.playTicking(to: 5.2); h.au.sceneTap(0, enabled: true); h.playTicking(to: 6.9) }),
        LeftState(name: "a scene landed with CARRY", doc: { scenes(&$0, .bar, .carry) }, drive: { h in h.playTicking(to: 5.2); h.au.sceneTap(0, enabled: true); h.playTicking(to: 9.4) }),
        LeftState(name: "REVERT counting", doc: { scenes(&$0, .bar, .restart, revert: 1); lanes(&$0) { l, _ in l.riffOn = false } }, drive: { h in h.playTicking(to: 6.3) }),
        LeftState(name: "REVERT landed", doc: { scenes(&$0, .bar, .restart, revert: 1); lanes(&$0) { l, _ in l.riffOn = false } }, drive: { h in h.playTicking(to: 9.3) }),
        LeftState(name: "INPUTS TEST held", drive: { h in h.playTicking(to: 5); h.au.setEuclideousTestLive(2); h.playTicking(to: 6.3) }),
        LeftState(name: "a STACK cell held", drive: { h in h.playTicking(to: 5); h.au.setEuclideousNotesAuditionLive((lane: 1, position: 2)); h.playTicking(to: 6.3) }),
        LeftState(name: "a drum cell held", drive: { h in h.playTicking(to: 5); h.au.setEuclideousDrumAuditionLive((lane: 1, cell: 2)); h.au.setEuclideousDrumHold(lane: 0, selector: 0, note: 40); h.playTicking(to: 6.3) }),
        LeftState(name: "the ribbons held", drive: { h in h.playTicking(to: 5); h.au.setEuclideousScrubHolds(riffColumn: 3, riffRank: 2, stackRank: 4); h.playTicking(to: 6.3) }),
        LeftState(name: "a loop span held", drive: { h in h.playTicking(to: 5); h.au.setEuclideousLoopSpan(lo: 2, hi: 3); h.playTicking(to: 6.3) }),
        LeftState(name: "a roll waiting to land", drive: { h in h.playTicking(to: 5); var w = Words(); var r = EuclideousPendingRoll(tab: .rhythm, landingBeat: 2); r.steps = 4; r.pulses = 1; w[0] = r; h.au.setEuclideousPendingRolls(w); h.playTicking(to: 6.3) }),
        LeftState(name: "free-running with the host stopped", drive: { h in h.playTicking(to: 5); h.au.setFreeRunEnabled(true); h.clock.playing = false; for _ in 0..<40 { h.render(frames) } })]

    private static let newDocuments: [(String, PluginState)] = {
        var picks: [(String, PluginState)] = [("four melodic lanes", SessionDocs.fourLanes()), ("four drum lanes", SessionDocs.fourLanes(drum: true))]
        for s in [UInt64(3), 37] { picks.append(("random \(s)", SessionDocs.random(s))) }
        return picks.map { ($0.0, SessionHost.saved($0.1)) }
    }()

    // MARK: 3
    /// Loaded while the host is stopped, then started; and loaded while it still runs, stopped, then started. Both are B alone, to the sample.
    func testWhateverStateTheOldDocumentWasLeftIn() {
        var bad: [String] = []
        for (name, b) in Self.newDocuments {
            let r = FreshEngine(b); r.hold(Self.chord); r.stop(Self.frames); let want = r.run(to: 32, frames: Self.frames)
            XCTAssertFalse(want.filter(\.isNoteOn).isEmpty, "\(name) says nothing")
            for left in Self.states { for running in [false, true] {
                var a = SessionDocs.fourLanes(rate: [.r1_16, .r1_8, .r1_4, .r1_8], pulses: [3, 6, 2, 5]); left.doc(&a)
                let h = SessionHost(); h.load(SessionHost.saved(a)); SessionHost.turn(); h.hold(Self.chord); h.stop(Self.frames); h.clock.locate(0)
                left.drive(h)
                if !running { h.stop(Self.frames); h.stop(Self.frames) }
                h.load(b); SessionHost.turn()
                if running { h.playTicking(to: h.clock.beat + 2.6); h.stop(Self.frames) } else { h.stop(Self.frames) }
                h.clock.locate(0)
                let sent = SessionCompare.controllers(h.events[...]), mark = h.events.count, start = Int64(h.clock.sample)
                h.playTicking(to: 32)
                if let d = SessionCompare.diff(SessionCompare.dated(h.events[mark...], from: start), want, gotBefore: sent) { bad.append("A left with \(left.name), \(name) loaded while \(running ? "running" : "stopped"): \(d)") }
            } }
        }
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(30).joined(separator: "\n"))
    }

    // MARK: 4 — the player's chord
    /// HOLD and LATCH keep a chord the player let go of. The chord is the player's, not the old document's: with the same switch on in the new one it goes on, as if B had been there when it was played.
    func testAChordHoldOrLatchKeepsPlaysOnThroughALoad() {
        for mode in [EuclideousHoldLatchMode.hold, .latch] {
            var a = SessionDocs.fourLanes(rate: [.r1_16, .r1_8, .r1_4, .r1_8]), b = SessionDocs.fourLanes()
            a.euclideousHoldLatchMode = mode; b.euclideousHoldLatchMode = mode
            a = SessionHost.saved(a); b = SessionHost.saved(b)
            func hand(_ p: SessionPlayer) { p.hold(Self.chord); p.play(to: 4, frames: Self.frames); p.release(Self.chord); p.play(to: 9.7, frames: Self.frames) }
            let h = SessionHost(); h.load(a); SessionHost.turn(); h.stop(Self.frames); h.clock.locate(0); let start = Int64(h.clock.sample); hand(h)
            h.load(b); SessionHost.turn(); let join = Int64(h.clock.sample) - start, mark = h.events.count; h.play(to: 32, frames: Self.frames)
            let r = FreshEngine(b); r.stop(Self.frames); r.clock.locate(0); let begun = Int64(r.clock.sample); hand(r); r.play(to: 32, frames: Self.frames)
            let got = SessionCompare.slice(SessionCompare.dated(h.events[mark...], from: start), from: join), want = SessionCompare.slice(SessionCompare.dated(r.events[...], from: begun), from: join, joined: got)
            XCTAssertFalse(want.filter(\.isNoteOn).isEmpty, "\(mode): the reference says nothing")
            XCTAssertEqual(SessionPair.silent(got, want), [], "\(mode): outputs silent after the load")
            XCTAssertNil(SessionCompare.joins(got, want, join: join, grace: 1, samplesPerBeat: 24_000), "\(mode)")
        }
    }

    // MARK: 4 — what a document that has just joined did not hear
    /// `b` loaded into a running host at beat `at`, against an engine that had it from the start: nil when they send the same notes from beat `from` on.
    private static func joined(_ b: PluginState, at: Double, from: Double? = nil, frames: Int = 256) -> String? {
        func begin(_ p: SessionPlayer) -> Int64 { p.hold(chord); p.stop(frames); p.clock.locate(0); return Int64(p.clock.sample) }
        let h = SessionHost(); SessionHost.turn(); let start = begin(h); h.play(to: at, frames: frames)
        h.load(b); SessionHost.turn(); let join = max(Int64(h.clock.sample) - start, Int64((from ?? 0) * 24_000)), mark = h.events.count; h.play(to: 32, frames: frames)
        let r = FreshEngine(b), begun = begin(r); r.play(to: at, frames: frames); r.play(to: 32, frames: frames)
        let got = SessionCompare.slice(SessionCompare.dated(h.events[mark...], from: start), from: join), want = SessionCompare.slice(SessionCompare.dated(r.events[...], from: begun), from: join, joined: got)
        if !want.contains(where: \.isNoteOn) { return "the reference says nothing" }
        return SessionCompare.joins(got, want, join: join, grace: 0, samplesPerBeat: 24_000)
    }
    /// Loaded in the middle of a filled bar: FLAT keeps the first rank it hears in a fill, and a drum fill's GAPS counts the fill's empty steps, so for the rest of that one fill the lane may differ from one that was there all along.
    /// From the next bar on, which is filled too, it does not.
    func testAFillJoinedHalfwayIsRightFromTheNextBar() {
        for drum in [false, true] { for at in [5.3, 6.25, 7.1] {
            var d = SessionDocs.fourLanes(drum: drum, rate: [.r1_16, .r1_16, .r1_8, .r1_8])
            Self.lanes(&d) { l, i in
                l.fillOn = i < 2; l.fillLoop = 4; l.fillBars = (0..<16).map { $0 % 4 != 0 }; l.fillLength = 0; l.fillHits = .all
                if drum { l.fillDrumOrder = .gaps } else { l.fillNotes = .flat }
            }
            XCTAssertNil(Self.joined(SessionHost.saved(d), at: at, from: 8), "\(drum ? "GAPS" : "FLAT"), loaded at beat \(at)")
        } }
    }
    /// ALT counting by HIT, on a stack that plays in the gaps too: a gap follows the last hit, and a document that has just been loaded has not struck one. The hit's number is worked out from the position.
    func testAGapStackJoinsOnTheRightSideOfAlt() {
        for step in [false, true] { for at in [4.6, 5.1, 9.3, 10.9, 14.2] {
            var d = SessionDocs.fourLanes(rate: [.r1_8, .r1_4, .r1_16, .r1_4t], pulses: [2, 1, 3, 2])
            Self.lanes(&d) { l, i in
                l.notesGaps = true; l.notesWhen = 0b11; l.riffAdvanceStep = step
                l.altUnit = .hit; l.altMainCount = 1; l.altAltCount = 1; var p = EuclideousAltPart(); p.octOn = true; p.oct = 2; l.altNotes = p
            }
            XCTAssertNil(Self.joined(SessionHost.saved(d), at: at), "loaded at beat \(at)\(step ? ", the riff moving by STEP" : "")")
        } }
    }

    /// The same on a lane that was loaded in the middle of a fill with other hits than the rhythm's: its gaps may be on the wrong side of ALT until the lane's next hit, here the one on the bar line after the fill, and are right from there on.
    func testAGapStackInAFillIsOnTheRightSideOfAltFromTheNextHit() {
        for hits in [EuclideousFillHits.flip, .all, .build] { for at in [4.6, 5.3, 6.1, 7.4] {
            var d = SessionDocs.fourLanes(rate: [.r1_8, .r1_4, .r1_16, .r1_4t], pulses: [2, 1, 3, 2])
            Self.lanes(&d) { l, i in
                l.fillOn = true; l.fillLoop = 4; l.fillBars = (0..<16).map { $0 % 4 == 1 }; l.fillLength = 0; l.fillHits = hits; l.fillSpeed = 3; l.fillLand = false
                l.notesGaps = true; l.notesWhen = 0b11; l.altUnit = .hit; l.altMainCount = 1; l.altAltCount = 1; var p = EuclideousAltPart(); p.octOn = true; p.oct = 2; l.altNotes = p
            }
            XCTAssertNil(Self.joined(SessionHost.saved(d), at: at, from: 8), "\(hits), loaded at beat \(at)")
        } }
    }
    /// A riff's TIE carries its note over the rests after it, and the stack leaves that pitch to it. Loaded in the middle of that, the session's riff note was struck before it came and isn't sounding, so the stack plays the pitch itself: nobody
    /// waits in silence for the riff's next note, and from there on the two runs are the same.
    func testUnderATiedNoteFromBeforeTheLoadTheStackPlaysThePitchItself() {
        var d = SessionDocs.fourLanes(rate: [.r1_8, .r1_8, .r1_8, .r1_8], pulses: [8, 8, 8, 8]), r = EuclideousRiff(); r.steps = 8; r.ranks = [1, 0, 0, 0, 0, 0, 0, 0]
        d.riffs = [r]; d.activeRiff = 0; d.euclideousRiff = r
        Self.lanes(&d) { l, i in
            l.steps = 8; l.rotate = 0; l.riffLength = 8; l.riffStride = 1; l.riffRotate = 0; l.riffDir = .forward; l.riffOnRest = .tie; l.riffOctave = 0; l.octave = 0; l.melodyTranspose = 0; l.notesLitOrder = [0]; l.notesWhen = 0b11
            euclideousPinRestartChains(&l, .from([]), .from([]))
        }
        let b = SessionHost.saved(d), whole = FreshEngine(b), h = SessionHost()
        whole.hold(Self.chord); whole.stop(256); whole.clock.locate(0); let begun = Int64(whole.clock.sample); whole.play(to: 5.3, frames: 256); let carried = SessionCompare.carriedPitches(whole.kernel)
        for x in [7.9, 16] { whole.play(to: x, frames: 256) }; let want = SessionCompare.dated(whole.events[...], from: begun)
        h.hold(Self.chord); h.stop(256); h.clock.locate(0); let start = Int64(h.clock.sample); h.play(to: 5.3, frames: 256); h.load(b); SessionHost.turn(); let mark = h.events.count, join = Int64(h.clock.sample) - start
        h.play(to: 7.9, frames: 256); let own = SessionCompare.carriedPitches(Self.kernel(of: h)); h.play(to: 16, frames: 256)
        let got = SessionCompare.dated(h.events[mark...], from: start)
        func ons(_ e: [WireEvent], _ from: Double, _ to: Double) -> [Double] { e.filter { $0.isNoteOn && $0.cable == 1 }.map { Double($0.sample) / 24_000 }.map { ($0 * 100).rounded() / 100 }.filter { $0 >= from && $0 < to } }
        XCTAssertEqual(ons(want, 4, 8), [4], "the riff's note is struck at beat 4 and carried on to beat 8, the stack leaves it alone")
        XCTAssertEqual(carried, (1...4).map { c in want.first { $0.isNoteOn && $0.cable == c && $0.sample == 24_000 * 4 }.map { Int($0.b1) } ?? 0 }, "…and at the join its engine counts it as carried, in every lane…"); XCTAssertEqual(own, [-1, -1, -1, -1], "…where the loaded session has none yet…")
        XCTAssertEqual(SessionCompare.carriedPitches(Self.kernel(of: h)), SessionCompare.carriedPitches(whole.kernel), "…until its riff has struck one")
        XCTAssertEqual(ons(got, 5.3, 8), [5.5, 6, 6.5, 7, 7.5], "the stack plays it on its own next hits")
        XCTAssertEqual(ons(got, 8, 16), ons(want, 8, 16), "from the riff's next note on, the same")
        XCTAssertNotNil(SessionCompare.joins(got, SessionCompare.slice(want, from: join), join: join, grace: 0.5, samplesPerBeat: 24_000), "a note the other run has not got…")
        let excused = carried.map { (pitch: $0, until: Int64(24_000 * 8)) }
        XCTAssertNil(SessionCompare.joins(got, SessionCompare.slice(want, from: join), join: join, grace: 0.5, samplesPerBeat: 24_000, carried: excused), "…is due only while that one counts the same as carried")
        let late = got + [WireEvent(sample: 24_000 * 8 + 6_000, cable: 1, b0: got.first { $0.isNoteOn && $0.cable == 1 }!.b0, b1: got.first { $0.isNoteOn && $0.cable == 1 }!.b1, b2: 100)]
        XCTAssertNotNil(SessionCompare.joins(late, SessionCompare.slice(want, from: join), join: join, grace: 0.5, samplesPerBeat: 24_000, carried: excused), "…and not after the riff has struck again")
        // a stack on two outputs, one of them the riff's own: ALL has its note once from each, so in the loaded run once more
        func on(_ cable: UInt8, at beat: Int64 = 7) -> WireEvent { WireEvent(sample: 24_000 * beat, cable: cable, b0: 0x90, b1: UInt8(carried[0]), b2: 100) }
        func twice(_ at: Int64, _ c: [(pitch: Int, until: Int64)]) -> String? { SessionCompare.joins([on(1, at: at), on(0, at: at), on(2, at: at), on(0, at: at)], [on(2, at: at), on(0, at: at)], join: join, grace: 0.5, samplesPerBeat: 24_000, carried: c) }
        XCTAssertNil(twice(7, excused), "on ALL as well"); XCTAssertNotNil(twice(7, []), "only for a carried pitch"); XCTAssertNotNil(twice(9, excused), "and only until then")
    }

    // MARK: a fill cut off by STOP
    /// Stopped inside a filled bar and started again further into the same bar: the run plays what a fresh engine started there plays. FLAT keeps the first rank it hears in a bar and GAPS counts the bar's empty steps, so both used to
    /// go on from what the run before had heard; and a lane with no fill took the cut fill for its own and let the notes on its bottom row (OFF) through.
    func testAFillCutByAStopLeavesNothingForTheNextStart() {
        var bad: [String] = []
        for (name, drum) in [("FLAT", false), ("GAPS", true), ("OFF", false), ("OFF", true)] { for start in stride(from: 5.0, to: 7.6, by: 0.5) {
            var d = SessionDocs.fourLanes(drum: drum, rate: [.r1_16, .r1_16, .r1_8, .r1_8])
            Self.lanes(&d) { l, i in
                l.fillOn = i == (name == "OFF" ? 3 : 0); l.fillLoop = 4; l.fillBars = (0..<16).map { $0 % 4 == 1 }; l.fillLength = 0; l.fillHits = .all
                if name == "FLAT" { l.fillNotes = .flat }; if name == "GAPS" { l.fillDrumOrder = .gaps }
            }
            if name == "OFF" { d.velocityLevels = [4, 1, 3, 1, 2, 4, 1, 3]; Self.lanes(&d) { l, _ in l.riffVelOff = true; l.stackVelOff = true; l.drumVelOff = true; l.kitVelOff = true } }
            let b = SessionHost.saved(d), h = SessionHost(), r = FreshEngine(b)
            h.load(b); SessionHost.turn(); h.hold(Self.chord); h.stop(64); h.clock.locate(0); _ = h.run(from: 0, to: 4.7, frames: 64); h.stop(64)
            r.hold(Self.chord); r.stop(64)
            if let x = SessionCompare.diff(h.run(from: start, to: 12, frames: 64), r.run(from: start, to: 12, frames: 64)) { bad.append("\(name)\(drum ? ", drum lanes" : ""), started again at beat \(start): \(x)") }
        } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of 24:\n" + bad.joined(separator: "\n"))
    }

    /// SHUFFLE draws one order for each fill, into a scratch all four lanes share. After a RESETS restart inside the fill the lane's steps lie past the end of that order, where another lane's longer fill had left its own: what lane 1 played
    /// after its restart depended on what lane 4 had filled before, in this run or in one long over. (From random pair 6173.)
    func testAShuffledFillRestartedInTheMiddleReadsNoOtherLanesOrder() {
        func doc(neighbour: Bool) -> PluginState {
            var d = SessionDocs.fourLanes(rate: [.r1_16, .r1_16, .r1_16, .r1_32], pulses: [4, 4, 4, 5]), r = EuclideousRiff(); r.steps = 8; r.ranks = [1, 2, 3, 4, 5, 6, 7, 8]
            d.riffs = [r]; d.activeRiff = 0; d.euclideousRiff = r
            Self.lanes(&d) { l, i in
                l.riffOn = i == 0; l.notesOn = false; l.riffAdvanceStep = true; l.riffLength = 8; l.riffStride = 1; l.riffDir = .forward
                l.fillOn = i == 0 || (i == 3 && neighbour); l.fillLoop = 4; l.fillBars = (0..<16).map { $0 % 4 == (i == 0 ? 2 : 1) }; l.fillLength = 0; l.fillHits = .all; l.fillOrder = .shuffle; l.fillSpeed = i == 0 ? 0 : 1; l.fillLand = false
                if i == 0 { l.restartRhythmUnit = .pass; euclideousPinRestartChains(&l, .from([1]), .from([])) }                  // a pass is 2 beats: a restart in the middle of every bar
            }
            return SessionHost.saved(d)
        }
        func run(_ d: PluginState) -> [WireEvent] { let r = FreshEngine(d); r.hold([60, 62, 64, 65, 67, 69, 71, 72]); r.stop(256); return r.run(to: 16, frames: 256).filter { $0.isNoteOn && $0.cable == 1 } }
        let alone = run(doc(neighbour: false)), beside = run(doc(neighbour: true))
        XCTAssertGreaterThan(alone.filter { (8 * 24_000 - 2..<12 * 24_000 - 2).contains($0.sample) }.count, 6, "lane 1 plays in its fill, before and after the restart at beat 10")
        XCTAssertNil(SessionCompare.diff(beside, alone), "lane 1 beside a lane that filled the bar before")
    }

    // MARK: the host's own clock
    /// A host that starts its audio again (a new buffer size, a new session) may count its samples from 0 again, with the same instance. What was played before is then in the "future" of the new clock, and silences nothing: the
    /// next start is B's own. The chord is let go before it, so the lanes play from their CHORDS, KEY and PICK chips.
    func testAHostWhoseSampleClockStartsOverSilencesNoLane() {
        var bad: [String] = []
        for seed in SessionDocs.seeds(24) { for again in [false, true] { autoreleasepool {
            var d = SessionDocs.allOn(SessionDocs.random(seed))
            Self.lanes(&d) { l, i in l.poolSrcMask = 0b00011; l.midiMode = i % 2 == 0 ? .replace : .add }        // MIDI IN and CHORDS, two lanes in REPLACE
            let b = SessionHost.saved(d), h = SessionHost()
            h.load(b); SessionHost.turn(); h.hold(Self.chord); h.stop(Self.frames); _ = h.run(to: 12, frames: Self.frames)
            h.release(Self.chord); h.stop(Self.frames); h.stop(Self.frames)
            if again { h.au.deallocateRenderResources(); h.allocate() }
            h.clock.sample = 0; h.clock.locate(0)
            h.load(b); SessionHost.turn(); h.stop(Self.frames)
            let sent = SessionCompare.controllers(h.events[...]), got = h.run(to: 16, frames: Self.frames)
            let r = FreshEngine(b); r.stop(Self.frames)
            let want = r.run(to: 16, frames: Self.frames)
            if let x = SessionCompare.diff(got, want, gotBefore: sent) { bad.append("seed \(seed)\(again ? ", allocated again" : "")\(SessionPair.silent(got, want).isEmpty ? "" : " SILENT outputs \(SessionPair.silent(got, want))"): \(x)") }
        } } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of 48:\n" + bad.prefix(16).joined(separator: "\n"))
    }

    // MARK: 8
    /// A host that writes its saved parameter values back after `fullState`: neither the document nor a note changes. Written from the main thread and from another one, one value at a time in address order and in reverse.
    func testAHostWritingItsSavedParameterValuesBackChangesNothing() {
        var bad: [String] = []
        let docs = HardeningCorpus.all.map { ($0.name, SessionHost.saved($0.make())) } + SessionDocs.seeds(30).map { ("random \($0)", SessionHost.saved(SessionDocs.random($0))) }
        for (name, b) in docs { autoreleasepool {
            let saving = SessionHost(); saving.load(b); SessionHost.turn()
            let values = saving.au.parameterTree!.allParameters.map { ($0.address, $0.value) }
            for (how, off) in [("main thread", false), ("another thread", true)] {
                let h = SessionHost(); h.load(b)
                let write = { for (a, v) in off ? values.reversed() : values { h.au.parameterTree!.parameter(withAddress: a)!.value = v } }
                if off { let done = DispatchSemaphore(value: 0); DispatchQueue.global().async { write(); done.signal() }; done.wait() } else { write() }
                SessionHost.turn()
                let now = h.au.uiSceneDocument()
                if now != b {
                    let l = now.euclideousLinesResolved, w = b.euclideousLinesResolved
                    let fields = (0..<4).flatMap { i in zip(Mirror(reflecting: l[i]).children, Mirror(reflecting: w[i]).children).filter { "\($0.0.value)" != "\($0.1.value)" }.map { "lane \(i + 1) \($0.0.label ?? "?") \($0.1.value) → \($0.0.value)" } }
                    bad.append("\(name), \(how): the document changed — \(fields.prefix(6))")
                }
                h.hold(Self.chord); h.stop(Self.frames)
                let r = FreshEngine(b); r.hold(Self.chord); r.stop(Self.frames)
                if let d = SessionCompare.diff(h.run(to: 16, frames: Self.frames), r.run(to: 16, frames: Self.frames)) { bad.append("\(name), \(how): \(d)") }
            }
        } }
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(24).joined(separator: "\n"))
    }

    /// Every stored value of an engine, by name: the Router's and the Kernel's own properties, private ones too.
    static func memory(_ k: Kernel) -> [String: String] {
        var out: [String: String] = [:]
        func add(_ prefix: String, _ any: Any) {
            for c in Mirror(reflecting: any).children {
                guard let name = c.label, name != "router", name != "store" else { continue }
                var text = ""; dump(c.value, to: &text, maxDepth: 6, maxItems: 4000)
                out[prefix + name] = text.replacingOccurrences(of: "0x[0-9a-f]+|#[0-9]+", with: "", options: .regularExpression)
            }
        }
        add("Kernel.", k); if let r = Mirror(reflecting: k).descendant("router") { add("Router.", r) }
        return out
    }
    static func kernel(of h: SessionHost) -> Kernel { Mirror(reflecting: h.au).descendant("kernel") as! Kernel }
    /// What an engine may remember of an older document, and why it cannot be heard. Everything else must be as in an engine that never had one.
    private static let mayDiffer: [String: String] = [
        "serial numbers, counts and what they are compared with":
            "Kernel.sceneLive Kernel.euclideousSoloLive Kernel.euclideousPartSoloLive Kernel.framesHeard Kernel.windowFirstFrame Router.soloLiveWord Router.partSoloLiveWord Router.curBox Router.documentLoadNow Router.emitterCounter Router.emitterWindowSerial Router.floodDropped Router.overrideGen Router.poolBuildCount Router.sceneRun Router.gateRun",
        "for the display, the tape and the log only":
            "Kernel.diag Kernel.reel Kernel.liveEmitter Router.euclideousFillNNow Router.euclideousLastSoundedBus Router.euclideousLastSoundedGates Router.euclideousLastSoundedNotes Router.euclideousLastSoundedRanks Router.euclideousLastSoundedVels Router.liveStrikeSeq Router.nvDestScratch Router.nvScratch Router.nvVelScratch Router.rollEndDeferred Router.rollMutedOuts Router.rollStruckOuts",
        "written before it is read: by the window, the lane, the tick or the hit that reads it, or beside a flag, count or bar number that forgetRun resets":
            "Router.articBuf Router.bufSources Router.canonMidiStatusScratch Router.ccLaneRoutes Router.ccRec Router.ccSegCfg Router.chordPoolScratch Router.drumRepeatHitOrd Router.drumRepeatHitOrdRhythm Router.echoTails Router.euclidBuf Router.euclideousDrumRepeatRank Router.euclideousDrumRepeatVel Router.euclideousEchoCurrent Router.euclideousEchoLast Router.euclideousFillDrumOrderNow Router.euclideousFillFlatRiffRank Router.euclideousFillFlatStackRank Router.euclideousFillGapsCount Router.euclideousFillShufBuf Router.euclideousFillShuffleRNow Router.euclideousFillSlotNow Router.euclideousHitSwapNote Router.euclideousHitSwapWhole Router.euclideousOutputMuteCells Router.euclideousOutputMuteUnitBeats Router.euclideousRiffClocks Router.euclideousStrikeMuteBeat Router.euclideousStrikeShiftBeats Router.euclidListenBorrowed Router.euclidListenMicro Router.euclidListenScratch Router.euclidTickCells Router.euclidTickDelay Router.globalSrcBuf Router.hitPitchBus Router.hitPitches Router.hitPitchGate Router.hitPitchOuts Router.hitPitchPolyBeats Router.hitPitchRank Router.hitPitchRaw Router.hitPitchVel Router.hitRanks Router.keyLayerBuf Router.laneClocks Router.laneClockSplitBeat Router.laneRatchDrumDue Router.laneRatchDrumV Router.laneRatchKitDue Router.laneRatchKitV Router.lockPrevWindowEnd Router.midiFoldBuf Router.pickLayerBuf Router.polyHitTimes Router.riffSrcNoteBuf Router.tradeRecCount Router.tradeRecGate Router.tradeRecHadRiff Router.tradeRecNotesMask Router.tradeRecPoly Router.tradeRecRank Router.tradeRecRaw Router.tradeRecSlotBits Router.velRowOneParts Router.velWalkHitOrd Router.velWalkHitOrdRhythm Router.velWalkStepBeats Router.voices",
        "the last value sent for a controller (a repeat is not sent again), and the sample a pitch last ended on (moves a note struck one or two samples earlier onto it)": "Router.modLastVal Router.savedOffAt",
        "the player's, not the document's: the chord HOLD or LATCH keeps": "Router.euclideousHoldLatchPool",
    ]
    /// LOADED LANES PLAY §2.1: nothing the engine keeps from an older document may reach the new one. This looks at the engine's own memory instead of its sound, so it also catches what only a rare document would let you hear.
    /// A NEW name here means state that `Router.forgetRun` doesn't reset. Reset it there; if it can't be heard, add it above, in the group that says why.
    func testALoadLeavesNothingOfTheOldRunInTheEngine() {
        let known = Set(Self.mayDiffer.values.flatMap { $0.split(separator: " ").map(String.init) })
        var left: [String: (count: Int, first: String)] = [:]; let seeds = Array(SessionDocs.seeds(24)) + [52]         // (52 is stopped on a filled drum hit, as none of the first 24 is)
        for seed in seeds { autoreleasepool {
            let p = SessionPair(seed), h = SessionHost(), r = FreshEngine(p.b)
            let held = p.chords[0].notes.isEmpty ? Self.chord : p.chords[0].notes      // with nothing to play, a window ends before it reads (or writes) what the last run left
            h.load(p.a); SessionHost.turn(); h.hold(held); h.stop(p.frames); h.clock.locate(0); h.playTicking(to: p.playA, frames: p.frames); h.stop(p.frames)
            h.load(p.b); SessionHost.turn(); r.clock.sample = h.clock.sample; h.stop(p.frames); r.hold(held); r.stop(p.frames)
            for x in [h, r] as [SessionPlayer] { x.clock.locate(0); x.clock.playing = true; x.render(p.frames) }
            let got = Self.memory(Self.kernel(of: h)), want = Self.memory(r.kernel)
            XCTAssertGreaterThan(got.count, 300, "the engine's own properties are read by reflection")
            for (name, v) in got where want[name] != v && !known.contains(name) && !v.contains("pointerValue") {
                let x = v.split(separator: "\n"), y = (want[name] ?? "").split(separator: "\n"), first = zip(x, y).first { $0 != $1 }
                left[name, default: (0, "seed \(seed): \(first.map { "\($0.0.trimmingCharacters(in: .whitespaces)), not \($0.1.trimmingCharacters(in: .whitespaces))" } ?? "\(x.count) values, not \(y.count)")")].count += 1
            }
        } }
        XCTAssertTrue(left.isEmpty, "\(left.count) left over from the old document:\n" + left.sorted { $0.key < $1.key }.map { "\($0.key), \($0.value.count) of \(seeds.count), \($0.value.first)" }.joined(separator: "\n"))
    }
}
