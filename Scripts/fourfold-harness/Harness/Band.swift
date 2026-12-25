//  Band.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24): several real Fourfolds under ONE stand-in host: one transport, and what each of them sends kept apart. Stepped by hand for the checks (`GridChecks.swift`), where every run is the same run, or playing by
//  itself for the window on stage (`ControllerStage.swift`).

import AVFoundation
import Foundation

final class Band {
    struct Sent: Equatable { var at: Int64, cable: UInt8, bytes: [UInt8] }
    let units: [FourfoldAudioUnit], rate = 48_000.0, tempo = 120.0
    var playing = false
    private var sample = 0.0, zero = 0.0                                                             // `zero`: where the song's first beat is
    private var sent: [[Sent]]
    private let lock = NSLock(), buffer: AVAudioPCMBuffer
    private var clock = 1000.0

    /// `byHand`: the instances' own scene clocks stop, and `step` ticks them.
    init(_ units: [FourfoldAudioUnit], byHand: Bool = true) {
        self.units = units; sent = units.map { _ in [] }
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        for (n, u) in units.enumerated() {
            try! u.inputBusses[0].setFormat(format); try! u.outputBusses[0].setFormat(format)         // (left at its own 44.1 kHz an instance sees the song jump at every buffer, and lands no scene)
            u.maximumFramesToRender = 4096
            if byHand { u.stopSceneClock() }
            prepare(n)
        }
    }
    /// Gives instance `n` the host's transport and its ear, and makes it ready to play. An instance that has been released has lost all three (AUAudioUnit forgets them): readied without them it stands still.
    func prepare(_ n: Int) {
        let u = units[n]
        u.transportStateBlock = { [unowned self] f, _, _, _ in f?.pointee = playing ? .moving : []; return true }
        u.musicalContextBlock = { [unowned self] bpm, num, den, beat, off, bar in
            bpm?.pointee = tempo; num?.pointee = 4; den?.pointee = 4; beat?.pointee = self.beat; off?.pointee = 0; bar?.pointee = (self.beat / 4).rounded(.down) * 4; return true
        }
        u.midiOutputEventBlock = { [unowned self] t, cable, count, bytes in
            lock.lock(); sent[n].append(Sent(at: Int64(t) - Int64(zero), cable: cable, bytes: (0..<count).map { bytes[$0] })); lock.unlock(); return noErr
        }
        try! u.allocateRenderResources()
    }
    var beat: Double { (sample - zero) * tempo / 60 / rate }
    /// Everything instance `n` has sent since the last `forget`.
    func heard(_ n: Int) -> [Sent] { lock.lock(); defer { lock.unlock() }; return sent[n] }
    func forget() { lock.lock(); for n in sent.indices { sent[n] = [] }; lock.unlock() }
    /// The notes instance `n` has begun and not ended.
    func hanging(_ n: Int) -> Int {
        var on: [Int: Int] = [:]
        for e in heard(n) where e.bytes.count >= 3 { let s = e.bytes[0] & 0xF0, k = Int(e.cable) << 16 | Int(e.bytes[0] & 15) << 8 | Int(e.bytes[1]); if s == 0x90, e.bytes[2] > 0 { on[k, default: 0] += 1 } else if s == 0x80 || s == 0x90 { on[k, default: 0] -= 1 } }
        return on.values.filter { $0 > 0 }.count
    }
    func seek(_ b: Double) { zero = sample - b * 60 / tempo * rate }
    /// A chord held down on every instance's MIDI input: what the melodic lanes play.
    func hold(_ notes: [UInt8] = [48, 52, 55, 59]) { for u in units { for n in notes { var m: [UInt8] = [0x90, n, 100]; u.scheduleMIDIEventBlock?(AUEventSampleTimeImmediate, 0, 3, &m) } } }
    func render(_ frames: UInt32 = 480) {
        var t = AudioTimeStamp(); t.mSampleTime = sample; t.mFlags = .sampleTimeValid; buffer.frameLength = frames
        for u in units { var f = AudioUnitRenderActionFlags(); _ = u.renderBlock(&f, &t, frames, 0, buffer.mutableAudioBufferList, nil) }
        sample += Double(frames)
    }

    // MARK: by hand

    /// 10 ms of the host's time each: the scene clocks tick, the main queue has a turn (a third of them: it is what publishes an edit), everyone renders.
    func step(_ n: Int = 1) { for i in 0..<n { clock += 0.01; for u in units { u.sceneClockTick(now: clock) }; if i % 3 == 0 { turn() }; render() } }
    func to(_ b: Double) { while beat < b - 1e-9 { step() } }
    /// (The checks run from the run loop, not from a block of the main queue: inside one, no other block of that queue runs, and no edit is ever published.)
    func turn() { RunLoop.main.run(until: Date().addingTimeInterval(0.0015)) }

    // MARK: by itself

    var bufferSize: UInt32 = 512
    func start() {
        playing = true
        let t = Thread { [self] in
            let begun = CACurrentMediaTime(), from = sample
            while true { while sample - from < (CACurrentMediaTime() - begun) * rate { render(bufferSize) }; usleep(500) }
        }
        t.stackSize = 4 << 20                                                                        // (a debug build of the engine needs more than a thread's usual 512 KB)
        t.qualityOfService = .userInteractive; t.start()
    }

    // MARK: sessions with scenes in them

    /// `scenes` scenes, each with a riff on one lane and a stack on the next and hits of its own, so that what sounds says which one plays. The last captured is the active one. Each lane has its restart chains, which a page gives every lane before
    /// anything can be captured there (captured without, a scene would read "edited" for good once a page has looked).
    static func fill(_ d: inout PluginState, scenes: Int = 4, drum: Bool = false) {
        if drum { d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true) }
        for k in 0..<scenes {
            var ls = d.euclideousLinesResolved
            for l in ls.indices { ls[l].riffOn = l == k % 4 || (k >= 4 && l == (k + 2) % 4); ls[l].notesOn = l == (k + 1) % 4; ls[l].steps = 16; ls[l].pulses = 3 + (5 * k + 3 * l) % 11; ls[l].litNotes = UInt8(1 << (k % 4)) | 1 }
            for l in ls.indices where !ls[l].usesRestartChains {
                let x = ls[l], m = migrateRestartChains(line: x, lane: l, legacyOn: false, legacyRate: .oneBar, legacyLen: 16, legacyCells: [], sub: x.rate?.beats ?? 0.5, n: 16, dir: x.directionResolved, barBeats: 4)
                euclideousPinRestartChains(&ls[l], .from(m.rhythm), .from(m.melody))
            }
            d.euclideousLines = ls; fourfoldCaptureScene(k, in: &d)
        }
    }
    static func unit(_ name: String? = nil, scenes: Int = 4, drum: Bool = false) -> FourfoldAudioUnit {
        let u = try! FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: [])
        u.joinsInstances = true; u.contextName = name; u.editDocument { fill(&$0, scenes: scenes, drum: drum) }; u.publishNowForTests()
        return u
    }
}
