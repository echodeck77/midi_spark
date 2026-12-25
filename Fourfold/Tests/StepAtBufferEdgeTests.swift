//  StepAtBufferEdgeTests.swift — adversarial review, 2026-12-24. A step can fall exactly where one render buffer ends and the next begins. Rounding could put it at the end of the first, which struck it, and a hair after the start of the
//  second, which then looked back a whole step: the step before was struck again, and this one with it. Two extra notes on one sample, at tempos whose steps are a whole number of buffers apart (100 BPM at 48 kHz: a 1/16 is 7,200 frames).
//  Every step sounds once, at its own time, whatever the tempo, the buffer and the way the host works out its beat.

import XCTest

final class StepAtBufferEdgeTests: XCTestCase {
    private typealias Host = KernelHostTests.KernelHarness

    /// Lane 1 strikes a note on every step, four in turn; the other lanes are off.
    private func document(_ rate: ArpRate) -> PluginState {
        var st = PluginState.makeInit()
        var l = EuclidLine(target: 0, pulses: 4, steps: 4)
        l.rate = rate; l.riffOn = false; l.notesOn = true; l.litNotes = 0b1111
        st.euclideousLines = [l] + (0..<3).map { _ in EuclidLine(enabled: false) }
        return st
    }
    /// The hosts' ways to the beat of a buffer's first sample: worked out from the samples (in two orders: Fourfold's own transport, this suite's), or added up buffer by buffer.
    private enum Clock: CaseIterable { case secondsFirst, beatsFirst, addedUp }
    /// The beats lane 1 strikes on, up to `end`. `back`: at that beat's buffer the host goes back to another; what the buffers after it send is returned (a step ON the line has gone out with the buffer before, see `testAHostLoopStrikesItsStepsAgain`).
    private func strikes(_ st: PluginState, tempo: Double, frames: Int, clock: Clock, end: Double, back: (at: Double, to: Double)? = nil) -> [Double] {
        let h = Host(HardeningCorpus.box(for: st)), perFrame = tempo / 60 / h.sr
        var beat = 0.0, from = 0.0, base = 0.0, sent = 0
        h.kernel.musicalContext = { bpm, num, den, b, off, measure in
            bpm?.pointee = tempo; num?.pointee = 4; den?.pointee = 4; b?.pointee = beat; off?.pointee = 0; measure?.pointee = (beat / 4).rounded(.down) * 4; return true
        }
        while beat < end || base == 0 && back != nil {
            h.render(frames)
            if let j = back, base == 0, beat + Double(frames) * perFrame >= j.at - 1e-9 { base = h.sampleTime; sent = h.events.count; from = j.to; beat = from; continue }
            switch clock {
            case .secondsFirst: beat = from + (h.sampleTime - base) / h.sr * tempo / 60
            case .beatsFirst: beat = from + (h.sampleTime - base) * tempo / 60 / h.sr
            case .addedUp: beat += Double(frames) * tempo / 60 / h.sr
            }
        }
        let ons = h.events.dropFirst(sent).filter { $0.cable == 1 && $0.b0 & 0xF0 == 0x90 && $0.b2 > 0 }
        h.stopAndFlush(); XCTAssertTrue(HardeningInvariants.checkBalance(h.events).isEmpty, "nothing left sounding")
        return ons.map { from + (Double($0.sample) - base) * perFrame }.filter { $0 < end - 2 * perFrame }
    }
    /// The first thing wrong with `got`: every step from `first` on, once each, within two frames.
    private func fault(_ got: [Double], from first: Double, to end: Double, sub: Double, tempo: Double) -> String? {
        for (i, b) in got.enumerated() where abs(b - (first + Double(i) * sub)) > 2 * tempo / 60 / 48_000 { return "strike \(i + 1) at beat \(b), and not at \(first + Double(i) * sub)" }
        let want = Int(((end - first) / sub).rounded()); return got.count == want ? nil : "\(got.count) strikes for \(want) steps"
    }
    private let tempos = [60.0, 75, 90, 93.75, 99, 100, 105, 112.5, 120, 125, 140, 150, 174, 175, 180, 187.5]

    func testEveryStepIsStruckOnceAtItsTime() {
        for (rate, sub) in [(ArpRate.r1_16, 0.25), (.r1_8t, 1.0 / 3), (.r1_32, 0.125)] {
            let st = document(rate); var wrong: [String] = []
            for tempo in tempos { for f in [64, 128, 256, 512, 1024] { for clock in Clock.allCases {
                if let e = fault(strikes(st, tempo: tempo, frames: f, clock: clock, end: 24), from: 0, to: 24, sub: sub, tempo: tempo) { wrong.append("\(tempo) BPM, buffer \(f), \(clock): \(e)") }
            } } }
            XCTAssertTrue(wrong.isEmpty, "\(rate.rawValue): \(wrong.count) of \(tempos.count * 15) wrong. \(wrong.prefix(3))")
        }
    }
    /// A host loop plays its steps again, also the one it was on: going back a whole step or more is not rounding. (Where the loop's end falls on a buffer's edge, the step on it has gone out with the last buffer before the host went back: as
    /// before, Docs/pending-tasks.md.)
    func testAHostLoopStrikesItsStepsAgain() {
        for to in [0.0, 4, 7, 7.5] { for tempo in [100.0, 120, 125] { for f in [64, 256, 1024] { for clock in Clock.allCases {
            let e = fault(strikes(document(.r1_16), tempo: tempo, frames: f, clock: clock, end: to + 6, back: (at: 8, to: to)), from: to, to: to + 6, sub: 0.25, tempo: tempo)
            XCTAssertNil(e, "back from 8 to \(to) at \(tempo) BPM, buffer \(f), \(clock)")
        } } } }
    }
}
