//  FourfoldLinkClockTests.swift
//  ABLETON LINK (2026-12-22): the clock's rules for following a Link session, without LinkKit — a fake session gives the beat at a host time, with the jitter real host stamps have.

import XCTest

final class FourfoldLinkClockTests: XCTestCase {
    private let sr = 48_000.0

    /// What the engine would be told, part by part, as `FourfoldEngine.pumpLink` renders it.
    private struct Part { var playing: Bool; var beat: Double; var end: Double; var tempo: Double; var sample: Double; var frames: Int }
    private func pump(_ c: inout FourfoldTransportClock, playing: Bool, b0: Double, b1: Double, tempo: Double, frames: Int, at t: Double) -> [Part] {
        func part(_ s: Double, _ n: Int) -> Part {
            let b = c.beat(at: s)
            return Part(playing: c.playing, beat: b, end: c.playing ? b + Double(n) / c.sampleRate * c.tempo / 60 : b, tempo: c.tempo, sample: s, frames: n)
        }
        let w = c.follow(linkPlaying: playing, startBeat: b0, endBeat: b1, tempo: tempo, frames: frames, at: t)
        guard let s = w.start else { return [part(t, frames)] }
        var out = s > 0 ? [part(t, s)] : []
        c.beginLink(startBeat: b0 + (b1 - b0) * Double(s) / Double(frames), endBeat: b1, tempo: tempo, frames: frames - s, at: t + Double(s))
        out.append(part(t + Double(s), frames - s))
        return out
    }
    private func run(_ c: inout FourfoldTransportClock, from t0: Double = 0, buffers: Int, frames: Int = 256, tempo: Double, jitter: Double = 0, seed: UInt64 = 1, beat: (Double) -> Double) -> [Part] {
        var rng = seed, out: [Part] = []
        for k in 0..<buffers {
            let t = t0 + Double(k * frames)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let j = (Double(rng >> 40) / Double(1 << 24) * 2 - 1) * jitter * sr
            out += pump(&c, playing: true, b0: beat(t + j), b1: beat(t + j + Double(frames)), tempo: tempo, frames: frames, at: t)
        }
        return out
    }
    private func assertChained(_ parts: [Part], file: StaticString = #filePath, line: UInt = #line) {
        let on = parts.filter(\.playing)
        for (a, b) in zip(on, on.dropFirst()) { XCTAssertEqual(a.end, b.beat, accuracy: 1e-9, "a gap or an overlap at sample \(b.sample)", file: file, line: line) }
    }

    func testTheCountInIsHeldStoppedAtZeroAndTheStartLandsOnItsSample() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let bps = 120 / 60 / sr
        let parts = run(&c, buffers: 400, tempo: 120) { ($0 - 50_100) * bps }        // the shared bar line is at sample 50 100, inside a buffer
        let first = parts.first { $0.playing }!
        XCTAssertEqual(first.sample, 50_100, accuracy: 1)
        XCTAssertEqual(first.beat, 0)
        XCTAssertFalse(parts.contains { $0.beat < 0 }, "the engine never sees a negative beat")
        XCTAssertTrue(parts.prefix { !$0.playing }.allSatisfy { $0.beat == 0 })
        XCTAssertEqual(parts.reduce(0) { $0 + $1.frames }, 400 * 256, "the split buffer is rendered whole")
        assertChained(parts)
    }
    func testAloneItStartsAtOnceAndARoundingErrorNeverSkipsBeatZero() {
        for off in [0.0, 1e-6, -1e-6, 0.01] {
            var c = FourfoldTransportClock(sampleRate: sr)
            let parts = run(&c, buffers: 200, tempo: 120) { $0 * 120 / 60 / self.sr + off }
            let first = parts.first { $0.playing }!
            XCTAssertEqual(first.beat, 0, "off \(off)"); XCTAssertLessThanOrEqual(first.sample, 1)
            XCTAssertEqual(parts.last!.end, 200 * 256 * 120 / 60 / sr + off, accuracy: 0.001, "and it catches up")
            assertChained(parts)
        }
    }
    func testWindowsTileExactlyUnderJitterDriftAndEveryBufferSize() {
        for frames in [64, 256, 1024, 4096] {
            var c = FourfoldTransportClock(sampleRate: sr)
            let bps = 133.7 / 60 / sr * 1.00005                                       // the session runs 50 ppm fast against our samples
            let parts = run(&c, buffers: 4_000_000 / frames, frames: frames, tempo: 133.7, jitter: 0.0002) { $0 * bps }
            assertChained(parts)
            for p in parts.dropFirst(10) {
                XCTAssertEqual(p.beat, p.sample * bps, accuracy: 0.0025, "stays with the session")
                XCTAssertGreaterThan(p.end, p.beat)
            }
        }
    }
    func testWithoutJitterTheTempoIsTheSessionsExactly() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let parts = run(&c, buffers: 500, tempo: 120.5) { $0 * 120.5 / 60 / self.sr }
        XCTAssertTrue(parts.allSatisfy { $0.tempo == 120.5 })
    }
    func testATempoChangeIsCaughtUpWithoutAJump() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let a = 120 / 60 / sr, b = 90 / 60 / sr, change = 100_000.0
        let beat: (Double) -> Double = { $0 < change ? $0 * a : change * a + ($0 - change) * b }
        var parts = run(&c, buffers: 400, tempo: 120, beat: beat)                    // reaches sample 102 400
        parts += run(&c, from: 102_400, buffers: 400, tempo: 90, beat: beat)
        assertChained(parts)
        XCTAssertEqual(parts.last!.end, beat(204_800), accuracy: 0.001)
    }
    func testJoiningASessionJumpsToItsPhaseAndASmallShiftSlews() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let bps = 120 / 60 / sr
        _ = run(&c, buffers: 400, tempo: 120) { $0 * bps }
        let jump = run(&c, from: 102_400, buffers: 10, tempo: 120) { $0 * bps + 1.5 }
        XCTAssertEqual(jump[0].beat, 102_400 * bps + 1.5, accuracy: 1e-9)
        let small = run(&c, from: 104_960, buffers: 400, tempo: 120) { $0 * bps + 1.4 }
        XCTAssertEqual(small[0].beat, 104_960 * bps + 1.5, accuracy: 1e-6, "a tenth of a beat back is not a jump")
        assertChained(small)
        XCTAssertTrue(small.allSatisfy { $0.end > $0.beat }, "it never runs backwards")
        XCTAssertEqual(small.last!.end, (104_960 + 102_400) * bps + 1.4, accuracy: 0.001)
    }
    func testAJoinThatLandsBeforeTheTopWaitsAndStartsAgain() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let bps = 120 / 60 / sr
        _ = run(&c, buffers: 10, tempo: 120) { $0 * bps }
        let parts = run(&c, from: 2560, buffers: 400, tempo: 120) { $0 * bps - 2 }
        XCTAssertFalse(parts[0].playing)
        XCTAssertEqual(parts.first { $0.playing }!.beat, 0)
        XCTAssertFalse(parts.contains { $0.beat < 0 })
    }
    func testStopFreezesAndReturnToStartWorks() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let parts = run(&c, buffers: 100, tempo: 120) { $0 * 120 / 60 / self.sr }
        let stopped = pump(&c, playing: false, b0: 9, b1: 9.1, tempo: 120, frames: 256, at: 25_600)
        XCTAssertFalse(stopped[0].playing); XCTAssertEqual(stopped[0].beat, parts.last!.end, accuracy: 1e-9)
        c.returnToStart(); XCTAssertEqual(c.beat(at: 99), 0)
    }
    func testSwitchingLinkOnAndOffWhilePlayingIsContinuous() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let bps = 100 / 60 / sr
        c.sync(desiredPlaying: true, desiredTempo: 100, at: 0)
        let atSwitch = c.beat(at: 25_600)
        let on = run(&c, from: 25_600, buffers: 100, tempo: 100) { $0 * bps + 0.0001 }     // Link was asked to put our own beat here
        XCTAssertEqual(on[0].beat, atSwitch, accuracy: 1e-12)
        assertChained(on)
        c.leaveLink(at: 51_200); c.sync(desiredPlaying: true, desiredTempo: 100, at: 51_200)
        XCTAssertTrue(c.playing); XCTAssertEqual(c.beat(at: 51_200), on.last!.end, accuracy: 1e-12)
        XCTAssertEqual(c.beat(at: 51_200 + 48_000), on.last!.end + 100 / 60, accuracy: 1e-9)
    }
    func testARestartedTimelineAndNonsenseBeatsAreSafe() {
        var c = FourfoldTransportClock(sampleRate: sr)
        let bps = 120 / 60 / sr
        _ = run(&c, buffers: 100, tempo: 120) { $0 * bps }
        c.timelineWillRestart(lastSampleTime: 25_600, newSampleRate: 44_100)
        let p = pump(&c, playing: true, b0: 25_600 * bps + 3, b1: 25_600 * bps + 3.01, tempo: 120, frames: 256, at: 0)
        XCTAssertEqual(p[0].beat, 25_600 * bps + 3, accuracy: 1e-9, "after a gap it is where the session is")
        for bad in [Double.nan, .infinity, -.infinity] {
            XCTAssertFalse(pump(&c, playing: true, b0: bad, b1: bad, tempo: bad, frames: 256, at: 256)[0].playing)
            XCTAssertTrue(c.beat(at: 256).isFinite && c.tempo.isFinite)
        }
    }

    // MARK: tempo
    func testOutOfRangeSessionsRunAtAMultiple() {
        let cases: [(Double, Double)] = [(120, 120), (120.5, 120.5), (30, 30), (300, 300), (999, 249.75), (400, 200), (300.5, 150.25), (20, 40), (29.9, 59.8)]
        for (session, local) in cases {
            XCTAssertEqual(FourfoldLinkTempo.local(session: session), local, accuracy: 1e-9)
            XCTAssertEqual(FourfoldLinkTempo.quantum(session: session) * local, 4 * session, accuracy: 1e-6, "one Fourfold bar")
        }
        XCTAssertEqual(FourfoldLinkTempo.shown(session: 130.50003262500815), 130.5); XCTAssertEqual(FourfoldLinkTempo.shown(session: 89.9999550000225), 90); XCTAssertEqual(FourfoldLinkTempo.shown(session: 999), 249.75)
        XCTAssertEqual(FourfoldLinkTempo.ratio(session: .nan), 1); XCTAssertEqual(FourfoldLinkTempo.ratio(session: 0), 1)
    }
    func testWhatTheUserPicksIsWhatTheyGet() {
        XCTAssertEqual(FourfoldLinkTempo.proposal(local: 201, session: 400), 402, "a nudge keeps the session at its double")
        XCTAssertEqual(FourfoldLinkTempo.proposal(local: 100, session: 400), 100, "200 would show as 200")
        for session in [20, 47, 120.5, 300, 400, 999.0] {
            for local in stride(from: 30.0, through: 300, by: 1) {
                let p = FourfoldLinkTempo.proposal(local: local, session: session)
                XCTAssertEqual(FourfoldLinkTempo.local(session: p), local, accuracy: 1e-6); XCTAssertTrue((20...999).contains(p))
            }
        }
    }
    func testTheReadoutAndTheStepButtons() {
        XCTAssertEqual(fourfoldTempoText(120), "120"); XCTAssertEqual(fourfoldTempoText(120.5), "120.5"); XCTAssertEqual(fourfoldTempoText(120.04), "120"); XCTAssertEqual(fourfoldTempoText(249.75), "249.8")
        XCTAssertEqual(fourfoldTempoStep(120, up: true), 121); XCTAssertEqual(fourfoldTempoStep(120, up: false), 119)
        XCTAssertEqual(fourfoldTempoStep(120.5, up: true), 121); XCTAssertEqual(fourfoldTempoStep(120.5, up: false), 120)
        XCTAssertEqual(fourfoldTempoStep(119.98, up: true), 121); XCTAssertEqual(fourfoldTempoStep(300, up: true), 300); XCTAssertEqual(fourfoldTempoStep(30, up: false), 30)
    }
    // Ableton's BACKGROUND-1…3, and the audio hardware released whenever nobody needs it.
    func testPresence() {
        var p = FourfoldLinkPresence()
        XCTAssertTrue(p.linkActive); XCTAssertFalse(p.holdsAudio)
        p.foreground = false; XCTAssertFalse(p.linkActive, "BACKGROUND-2")
        p.linkEnabled = true; XCTAssertFalse(p.linkActive); XCTAssertFalse(p.holdsAudio)
        p.playing = true; XCTAssertTrue(p.linkActive, "BACKGROUND-1")
        p.playing = false; p.startStopSync = true; XCTAssertTrue(p.linkActive && p.holdsAudio, "BACKGROUND-3")
        p.linkEnabled = false; XCTAssertFalse(p.holdsAudio, "sync without Link means nothing")
    }
}
