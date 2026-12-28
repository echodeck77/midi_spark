//  SessionLongPlayTests.swift — LOADED LANES PLAY (ferry 2026-12-24): a loaded session that plays on in the background, with the main thread's own work (the restart schedule kept ahead of the playhead) and a second
//  instance being edited in the same process. A lane that a stop and a start would bring back must not have gone quiet.

import XCTest

struct SessionLongPlay {
    let seed: UInt64, frames = 8192
    var b: PluginState, minutes: Double
    let neighbour: Bool
    init(_ seed: UInt64, minutes: Double) {
        self.seed = seed; self.minutes = minutes
        var s = SessionDocs.allOn(SessionDocs.random(seed)), l = s.euclideousLinesResolved
        for i in 0..<4 { l[i].riffOutMask = nil; l[i].notesOutMask = nil }
        s.euclideousLines = l; b = SessionHost.saved(s)
        neighbour = seed % 2 == 0
    }
    /// What the audio unit's 2 Hz timer does (`startTapeDrain`), called by hand so a run is the same every time.
    private func timer(_ h: SessionHost) {
        let d = h.au.kernelDiagnostics()
        if d.beatsPerBar > 0 { h.au.setRestartBarBeats(d.beatsPerBar) }
        h.au.extendRestartScheduleIfNeeded(playheadBeat: d.beat)
        SessionHost.turn()
    }
    func run() -> String? {
        let h = SessionHost(), other = neighbour ? SessionHost() : nil
        var g = SessionRNG(seed ^ 0xD0C)
        h.load(b); other?.load(SessionDocs.random(seed &+ 77)); SessionHost.turn(); h.hold([62, 65, 69]); h.stop(frames)
        h.clock.locate(0); h.clock.playing = true
        let end = minutes * h.clock.tempo, tail = 64 * h.clock.bpb
        var n = 0, dead: [UInt8: Double] = [:], lastOn = [Double](repeating: 0, count: 5)
        while h.clock.beat < end {
            let at = h.clock.beat, before = h.events.count
            h.render(frames); n += 1
            for e in h.events[before...] where e.isNoteOn && e.cable > 0 { lastOn[Int(e.cable)] = at }
            if at < end - tail { h.events.removeAll(keepingCapacity: true) }
            if n % 3 == 0 {
                timer(h)
                if let other { other.load(SessionDocs.random(g.next())); SessionHost.turn() }     // DRUM (or not) edited next door: a whole new document each time, the hardest use of anything shared
            }
        }
        let position = h.clock.beat, before = h.events
        h.stop(frames); h.events.removeAll()
        h.clock.locate(position); h.clock.playing = true
        while h.clock.beat < position + tail { h.render(frames); n += 1; if n % 3 == 0 { timer(h) } }
        for c in UInt8(1)...4 where !before.contains(where: { $0.isNoteOn && $0.cable == c }) && h.events.contains(where: { $0.isNoteOn && $0.cable == c }) { dead[c] = lastOn[Int(c)] }
        guard !dead.isEmpty else { return nil }
        return "seed \(seed)\(neighbour ? " (neighbour edited)" : ""): \(dead.sorted { $0.key < $1.key }.map { "output \($0.key) last played at bar \(Int($0.value / 4) + 1), back after a restart at bar \(Int(position / 4) + 1)" }.joined(separator: "; "))"
    }
}

final class SessionLongPlayTests: XCTestCase {
    /// By hand, longer and with more seeds: TEST_RUNNER_SESSION_MINUTES=15 TEST_RUNNER_SESSION_FROM=1 TEST_RUNNER_SESSION_PAIRS=50.
    func testNoLaneDiesDuringALongRun() {
        let minutes = Double(ProcessInfo.processInfo.environment["SESSION_MINUTES"] ?? "") ?? 6
        var bad: [String] = []; let t = Date(), seeds = SessionDocs.seeds(4)
        for s in seeds { autoreleasepool { if let d = SessionLongPlay(s, minutes: minutes).run() { bad.append(d) } } }
        print("INFO long: \(seeds.count) runs of \(Int(minutes)) min, \(bad.count) with a lane only a restart brought back, \(String(format: "%.1f", Date().timeIntervalSince(t))) s")
        for b in bad.prefix(12) { print("INFO long \(b)") }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of \(seeds.count):\n" + bad.prefix(12).joined(separator: "\n"))
    }
}
