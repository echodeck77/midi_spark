//  SessionLoadTests.swift — LOADED LANES PLAY (ferry 2026-12-24): after a session load, what plays is decided by the loaded document and the host's position, and by nothing that happened before.
//  Everything here goes through the REAL audio unit's load path, headless, with no view. The reference is always an engine that has never held anything but document B.

import XCTest

final class SessionLoadTests: XCTestCase {
    private let bars32 = 128.0, chord: [UInt8] = [62, 65, 69]          // the D4 F4 A4 of Paul's screenshot

    private func reference(_ b: PluginState, frames: Int = 512, to: Double? = nil, hold: [UInt8]? = nil) -> [WireEvent] {
        let r = FreshEngine(b); r.hold(hold ?? chord); r.stop(frames)
        return r.run(to: to ?? bars32, frames: frames)
    }
    /// The same, its windows cut at `cut` as the run that joins there cuts its own.
    private func reference(_ b: PluginState, cut: Double, to: Double) -> [WireEvent] {
        let r = FreshEngine(b); r.hold(chord); r.stop(512); r.clock.locate(0)
        let start = Int64(r.clock.sample), mark = r.events.count
        r.play(to: cut, frames: 512); r.play(to: to, frames: 512)
        return SessionCompare.dated(r.events[mark...], from: start)
    }

    // MARK: 1
    func testALoadBeforeAfterAndTwice() {
        var bad: [String] = []
        for doc in HardeningCorpus.all {
            let b = SessionHost.saved(doc.make()), want = reference(b)
            for when in ["before", "after", "twice"] {
                let h = SessionHost(allocate: false)
                if when != "after" { h.load(b) }
                h.allocate()
                if when != "before" { h.load(b) }
                SessionHost.turn()
                h.hold(chord); h.stop(512)
                if let d = SessionCompare.diff(h.run(to: bars32, frames: 512), want) { bad.append("\(doc.name), loaded \(when): \(d)") }
            }
        }
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(12).joined(separator: "\n"))
    }

    // MARK: 2
    func testTheSecondStartPlaysWhatTheFirstDid() {
        var bad: [String] = []
        for doc in HardeningCorpus.all {
            let b = SessionHost.saved(doc.make()), h = SessionHost()
            h.load(b); SessionHost.turn(); h.hold(chord); h.stop(512)
            let first = h.run(to: bars32, frames: 512); h.stop(512)
            if let d = SessionCompare.diff(h.run(to: bars32, frames: 512), first) { bad.append("\(doc.name): \(d)") }
        }
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(12).joined(separator: "\n"))
    }

    // MARK: 4
    func testALoadWhileRunningJoinsWhereTheDocumentWouldBe() {
        var bad: [String] = []
        for doc in HardeningCorpus.all {
            let b = SessionHost.saved(doc.make())
            for at in [8.0, 9.37, 10.5, 11.96] {
                let want = reference(b, cut: at, to: 48)
                let h = SessionHost()
                SessionHost.turn(); h.hold(chord); h.stop(512)
                h.clock.locate(0); let start = Int64(h.clock.sample); h.play(to: at, frames: 512)
                h.load(b); SessionHost.turn()
                let join = Int64(h.clock.sample) - start, mark = h.events.count
                h.play(to: 48, frames: 512)
                let got = h.events[mark...].filter { $0.sample >= start + join }.map { WireEvent(sample: $0.sample - start, cable: $0.cable, b0: $0.b0, b1: $0.b1, b2: $0.b2) }
                if let d = SessionCompare.diff(SessionCompare.slice(got, from: join), SessionCompare.slice(want, from: join, joined: got)) { bad.append("\(doc.name), loaded at beat \(at): \(d)") }
                h.stop(512)
                let left = SessionCompare.hanging(h.events); if !left.isEmpty { bad.append("\(doc.name), loaded at beat \(at): left sounding \(left)") }
            }
        }
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(24).joined(separator: "\n"))
    }

    // MARK: 5
    func testEachPartAloneSoundsOnTheFirstStart() {
        for drum in [false, true] {
            for lane in 0..<4 { for second in [false, true] {
                var b = PluginState.makeInit(), l = b.euclideousLinesResolved
                if drum { l = euclideousSetSessionMode(l, drum: true) }
                for i in 0..<4 {
                    l[i].riffOn = false; l[i].notesOn = false; l[i].steps = 8; l[i].pulses = 4; l[i].riffOutMask = nil; l[i].notesOutMask = nil
                    l[i].notesLitOrder = [0, 2]; l[i].drumPoolLit = [true, true, false, false, false, false, false, false]; l[i].swapOn = true; l[i].swapHits = 1; l[i].swapOf = 2
                }
                if second { l[lane].notesOn = true } else { l[lane].riffOn = true }
                b.euclideousLines = l
                let saved = SessionHost.saved(b), h = SessionHost()
                h.load(saved); SessionHost.turn(); h.hold(chord); h.stop(512)
                let first = h.run(to: 16, frames: 512), what = "\(drum ? "DRUM" : "MELODIC") lane \(lane + 1) \(second ? "second part" : "first part")"
                XCTAssertFalse(first.filter { $0.isNoteOn && $0.cable != 0 }.isEmpty, "\(what): silent on the first start")
                XCTAssertNil(SessionCompare.diff(first, reference(saved, to: 16)), what)
            } }
        }
    }
}
