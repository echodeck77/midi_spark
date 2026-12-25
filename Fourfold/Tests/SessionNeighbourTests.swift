//  SessionNeighbourTests.swift — LOADED LANES PLAY (ferry 2026-12-24) §3 test 6: two Fourfolds in one process, one MELODIC and one DRUM. What is done in one never changes a note of the other.
//  As a host does it: each instance renders on its own thread, at once, while the main thread loads, edits and automates the other.

import XCTest
import AudioToolbox

/// The other instance: it renders on a thread of its own until told to stop, and the main thread does to it whatever a person or a host can.
private final class Neighbour {
    let host = SessionHost()
    private let drum: Bool, lock = NSLock()
    private var g: SessionRNG, on = true, done = DispatchSemaphore(value: 0), count = 0, held: [UInt8] = []
    private(set) var tried = Set<Int>()
    init(_ seed: UInt64, drum: Bool) {
        self.drum = drum; g = SessionRNG(seed ^ 0xBEEF)
        host.load(SessionDocs.random(seed, drum: drum))
        Thread { [self] in
            while running { hold { host.render([256, 512, 1024][count % 3]); host.events.removeAll(keepingCapacity: true); count += 1 }; usleep(200) }
            done.signal()
        }.start()
    }
    private var running: Bool { lock.lock(); defer { lock.unlock() }; return on }
    /// Between two of its windows: what a host never does while it renders.
    private func hold(_ f: () -> Void) { lock.lock(); f(); lock.unlock() }
    func end() { lock.lock(); on = false; lock.unlock(); done.wait() }
    private var scene: Int { g.i(0...2) }

    /// One thing, at random. Main thread.
    func step() {
        let au = host.au, what = g.i(0...15); tried.insert(what)
        switch what {
        case 0: host.load(SessionDocs.random(g.next(), drum: drum))
        case 1: let d = SessionDocs.random(g.next(), drum: drum); au.editDocument { $0.euclideousLines = d.euclideousLines }; au.publishNowForTests()
        case 2: let d = SessionDocs.random(g.next(), drum: drum); au.editDocument { $0 = d }; au.publishNowForTests()
        case 3: for p in au.parameterTree!.allParameters where g.b(0.4) { p.value = AUValue(g.d(Double(p.minValue), Double(p.maxValue))) }
        case 4: let v = au.parameterTree!.allParameters.map { ($0, AUValue(g.d(Double($0.minValue), Double($0.maxValue)))) }; DispatchQueue.global().async { for (p, x) in v { p.value = x } }
        case 5: au.currentPreset = g.pick(au.factoryPresets!)
        case 6: let i = scene; au.editDocument { fourfoldCaptureScene(i, in: &$0) }; au.editDocument { $0.fourfoldSceneSwitch = .now; $0.fourfoldSceneRevert = 1 }
        case 7: au.sceneTap(scene, enabled: true); au.sceneClockTick(enabled: true)
        case 8: au.setEuclideousTestLive(g.b() ? g.i(0...3) : nil); au.setEuclideousNotesAuditionLive(g.b() ? (lane: g.i(0...3), position: g.i(0...7)) : nil); au.setEuclideousDrumAuditionLive(g.b() ? (lane: g.i(0...3), cell: g.i(0...8)) : nil)
        case 9: au.setEuclideousScrubHolds(riffColumn: g.i(0...8), riffRank: g.i(0...8), stackRank: g.i(0...8)); au.setEuclideousDrumHold(lane: g.i(0...3), selector: g.b() ? g.i(0...8) : nil, note: g.i(35...60)); au.setEuclideousLoopSpan(lo: g.i(0...8), hi: g.i(0...8))
        case 10: au.setEuclideousSoloLive(UInt8(g.i(0...15))); au.setEuclideousPartSoloLive(UInt8(g.i(0...255))); au.setEuclideousLockLive(held: UInt8(g.i(0...15)), revs: UInt32(truncatingIfNeeded: g.next()))
        case 11: let play = g.b(0.7), to = g.d(0, 200), bpm = g.d(60, 200), bar = g.pick([3.0, 4, 5]); hold { host.clock.playing = play; host.clock.locate(to); host.clock.tempo = bpm; host.clock.bpb = bar }
        case 12: hold { host.release(held); held = (0..<g.i(1...6)).map { _ in UInt8(g.i(30...90)) }; host.hold(held) }
        case 13: hold { au.reset() }
        case 14: hold { au.deallocateRenderResources(); host.allocate() }
        default: _ = au.fullState; au.setFreeRunEnabled(g.b()); au.setRestartBarBeats(g.pick([3, 4, 5])); if g.b(0.3) { au.resetToFreshInit() }
        }
    }
}

final class SessionNeighbourTests: XCTestCase {
    /// What `d` plays: loaded, 12 bars, stopped, 12 bars again — rendered off the main thread, with `meanwhile` going on on it.
    private func play(_ d: PluginState, meanwhile: () -> Void) -> [WireEvent] {
        let h = SessionHost(), done = DispatchSemaphore(value: 0)
        h.load(d); SessionHost.turn()
        Thread {
            h.hold([62, 65, 69]); h.stop(256); h.stop(256)
            _ = h.run(to: 48, frames: 256); h.stop(256); _ = h.run(to: 48, frames: 256); h.stop(256)
            done.signal()
        }.start()
        while done.wait(timeout: .now()) == .timedOut { meanwhile(); SessionHost.turn(1) }
        return h.events
    }
    func testNothingDoneInOneInstanceChangesWhatAnotherPlays() {
        var bad: [String] = [], tried = Set<Int>(), steps = 0, notes = 0
        for seed in SessionDocs.seeds(16) { autoreleasepool {
            let drum = seed % 2 == 0                                   // both ways round
            let d = SessionHost.saved(SessionDocs.random(seed, drum: drum))
            let alone = play(d) { usleep(100) }
            let other = Neighbour(seed, drum: !drum)
            let together = play(d) { other.step(); steps += 1 }
            other.end(); tried.formUnion(other.tried); notes += alone.filter(\.isNoteOn).count
            if let x = SessionCompare.diff(together, alone) { bad.append("seed \(seed), \(drum ? "DRUM" : "MELODIC") beside \(drum ? "MELODIC" : "DRUM"): \(x)") }
        } }
        print("INFO neighbours: \(steps) things done to the other instance (\(tried.count) of 16 kinds) over \(notes) notes")
        XCTAssertTrue(bad.isEmpty, "\(bad.count):\n" + bad.prefix(12).joined(separator: "\n"))
        XCTAssertEqual(tried.count, 16, "not everything was tried")
    }
}
