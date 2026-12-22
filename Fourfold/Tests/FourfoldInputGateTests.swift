//  FourfoldInputGateTests.swift
//  The app's MIDI input while stopped (2026-12-22): a key let go while stopped must not count as held at the next PLAY. The gate alone, then the gate in front of a real Kernel.

import XCTest

final class FourfoldInputGateTests: XCTestCase {
    private func admits(_ g: inout FourfoldInputGate, _ b: [UInt8], playing: Bool) -> Bool { b.withUnsafeBufferPointer { g.admits($0.baseAddress!, b.count, playing: playing) } }

    func testEverythingPassesWhilePlaying() {
        var g = FourfoldInputGate()
        for m: [UInt8] in [[0x90, 60, 100], [0x80, 60, 0], [0x80, 61, 0], [0x90, 60, 0], [0xB0, 64, 127], [0xE0, 0, 64], [0xD0, 9], [0xC0, 3]] { XCTAssertTrue(admits(&g, m, playing: true), "\(m)") }
    }

    func testOnlyTheReleaseOfAHeldKeyPassesWhileStopped() {
        var g = FourfoldInputGate()
        _ = admits(&g, [0x90, 60, 100], playing: true); _ = admits(&g, [0x93, 127, 100], playing: true)
        for m: [UInt8] in [[0x90, 62, 100], [0x80, 62, 0], [0x90, 63, 0], [0xB0, 64, 0], [0xB0, 123, 0], [0xE0, 0, 64], [0xD0, 9], [0xC0, 3]] { XCTAssertFalse(admits(&g, m, playing: false), "\(m)") }
        XCTAssertTrue(admits(&g, [0x80, 60, 0], playing: false))
        XCTAssertTrue(admits(&g, [0x93, 127, 0], playing: false), "velocity 0 is a release")
        XCTAssertFalse(admits(&g, [0x80, 60, 0], playing: false), "once only: nothing piles up")
    }

    func testAtMostOneReleasePerKeyCanWait() {
        var g = FourfoldInputGate(), waiting = 0
        for n in 0..<128 { _ = admits(&g, [0x90, UInt8(n), 100], playing: true) }
        for _ in 0..<50 { for n in 0..<128 { for m in [[0x90, UInt8(n), 100], [0x80, UInt8(n), 0]] as [[UInt8]] where admits(&g, m, playing: false) { waiting += 1 } } }
        XCTAssertEqual(waiting, 128)
    }

    /// Gate + Kernel, with the stopped engine NOT rendering: what passes waits for the first window after PLAY.
    func testAKeyLetGoWhileStoppedIsNotHeldAtTheNextPlay() {
        let h = KernelHostTests.KernelHarness(HardeningCorpus.box(for: PluginState.makeInit()))
        var g = FourfoldInputGate(), queue: [(Int, UInt8, [UInt8])] = []
        func send(_ m: [UInt8]) { if admits(&g, m, playing: h.playing) { queue.append((0, 0, m)) } }
        func window() { h.render(512, midi: queue); queue = [] }
        send([0x90, 60, 100]); send([0x90, 64, 100]); window(); h.run(20)
        XCTAssertEqual(h.kernel.diag.poolCount, 2)
        h.stopAndFlush()
        send([0x80, 60, 0]); send([0x90, 72, 100])
        h.playing = true; window()
        XCTAssertEqual(h.kernel.diag.poolCount, 1, "64 is still down; 60 was let go; 72 was pressed while stopped")
        h.run(20); h.stopAndFlush()
        send([0x80, 64, 0]); h.playing = true; send([0x90, 64, 90]); window()
        XCTAssertEqual(h.kernel.diag.poolCount, 1, "let go, then pressed again after PLAY: held")
        send([0x80, 64, 0]); window(); h.run(20)
        XCTAssertEqual(h.kernel.diag.poolCount, 0)
        h.stopAndFlush()
        XCTAssertTrue(HardeningInvariants.checkBalance(h.events).isEmpty)
    }
}
