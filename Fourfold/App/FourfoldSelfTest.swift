//  FourfoldSelfTest.swift
//  FOURFOLD Step 3 (2026-10-23): an in-process check of the app's MIDI shell, run only with `--midi-selftest` (Scripts/fourfold-harness/app-test.sh). The iOS simulator's CoreMIDI does not reach macOS, so the app listens to ITS OWN
//  output ports from a second CoreMIDI client and sends a note to ITS OWN input, then prints what it saw to stderr:
//    OUT  — note-ons and note-offs per source (All, A, B, C, D), and how far ahead of "now" the packets' host-time stamps are (they should be a little ahead: the render runs a buffer before the sound);
//    IN   — a note sent to "Fourfold In" must reach the AU (the held-note count goes 0 → 1 → 0).

import CoreMIDI
import Foundation

final class FourfoldSelfTest {
    private var client = MIDIClientRef()
    private var inPort = MIDIPortRef(), outPort = MIDIPortRef()
    private let lock = NSLock()
    private var ons = [Int](repeating: 0, count: FourfoldPorts.cableCount), offs = [Int](repeating: 0, count: FourfoldPorts.cableCount)
    private var allNotesOffs = [Int](repeating: 0, count: FourfoldPorts.cableCount), previews = 0, previewEnds = 0      // CC 123 per source; and the note `returnTest` previews, on any, and its note-offs
    private var leadMs: [Double] = []
    private let timebase: mach_timebase_info_data_t = { var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return t }()

    func run(engine: FourfoldEngine, after delay: TimeInterval = 3, listenFor: TimeInterval = 8) {
        MIDIClientCreate("Fourfold selftest" as CFString, nil, nil, &client)
        MIDIInputPortCreateWithBlock(client, "st-in" as CFString, &inPort) { [weak self] list, ref in self?.collect(list, source: Int(bitPattern: ref) - 1) }
        MIDIOutputPortCreate(client, "st-out" as CFString, &outPort)
        for i in 0..<FourfoldPorts.cableCount { MIDIPortConnectSource(inPort, engine.midi.sources[i], UnsafeMutableRawPointer(bitPattern: i + 1)) }
        let destination = engine.midi.destination
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
            let before = engine.au.kernelDiagnostics().poolCount
            send([0x90, 60, 100], to: destination)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
                let held = engine.au.kernelDiagnostics().poolCount
                send([0x80, 60, 0], to: destination)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
                    let after = engine.au.kernelDiagnostics().poolCount
                    log("SELFTEST IN: held notes before=\(before) while-held=\(held) after-release=\(after) (CoreMIDI messages received by the app: \(engine.midi.inputMessageCount))")
                }
            }
        }
        if CommandLine.arguments.contains("--midi-selftest-transport") {
            // STOP then PLAY again: every note-on must have its note-off, nothing may sound while stopped, and PLAY must resume.
            func snap() -> ([Int], [Int]) { lock.lock(); defer { lock.unlock() }; return (ons, offs) }
            var a = ([Int](), [Int]()), b = ([Int](), [Int]())
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 1) { engine.setPlaying(false) }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 1.5) { a = snap() }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 4) { b = snap(); engine.setPlaying(true) }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 7) { [self] in
                let c = snap()
                log("SELFTEST TRANSPORT: after STOP note-ons=\(a.0) offs=\(a.1) | stopped 2.5 s later note-ons=\(b.0) (no new notes: \(a.0 == b.0), all notes closed: \(b.0 == b.1)) | after PLAY again note-ons=\(c.0) (resumed: \(c.0[0] > b.0[0]))")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + listenFor) { [self] in
            lock.lock(); defer { lock.unlock() }
            let lead = leadMs.sorted()
            let med = lead.isEmpty ? Double.nan : lead[lead.count / 2]
            log("SELFTEST OUT: note-ons [All,A,B,C,D]=\(ons) note-offs=\(offs); host-time lead of packets over 'now' (ms): min=\(String(format: "%.1f", lead.first ?? .nan)) median=\(String(format: "%.1f", med)) max=\(String(format: "%.1f", lead.last ?? .nan)) over \(lead.count) note-ons")
        }
    }

    /// `--held-key-test` (with `--autoplay --midi-selftest`): keys held across STOP. STOP, wait out the 2 s grace so the audio really is released, let a key go, PLAY: it must no longer count as held, a key still down must, and
    /// a key pressed while stopped must stay ignored. Then the same inside the grace, with the key pressed again right after PLAY (the release must not land on top of the new press).
    func heldKeyTest(engine: FourfoldEngine) {
        guard CommandLine.arguments.contains("--held-key-test") else { return }
        let to = engine.midi.destination
        var t = 11.0
        func step(_ wait: TimeInterval, _ body: @escaping () -> Void) { t += wait; DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: body) }
        func check(_ what: String, _ want: Int) {
            let got = engine.au.kernelDiagnostics().poolCount
            log("SELFTEST HELD KEY: \(what): held=\(got), expected \(want) \(got == want ? "ok" : "FAIL")")
        }
        step(0) { [self] in send([0x90, 60, 100], to: to); send([0x90, 64, 100], to: to) }
        step(0.5) { check("two keys down, playing", 2); engine.setPlaying(false) }
        step(3.5) { [self] in send([0x80, 60, 0], to: to); send([0x90, 72, 100], to: to); send([0x80, 72, 0], to: to); send([0x90, 74, 100], to: to) }
        step(0.5) { engine.setPlaying(true) }
        step(1) { [self] in check("one let go while stopped, one still down, one pressed while stopped", 1); send([0x80, 64, 0], to: to); send([0x80, 74, 0], to: to) }
        step(0.5) { [self] in check("all let go, playing", 0); send([0x90, 60, 100], to: to) }
        step(0.5) { engine.setPlaying(false) }
        step(3) { [self] in send([0x90, 60, 0], to: to) }
        step(0.3) { [self] in engine.setPlaying(true); send([0x90, 60, 100], to: to) }
        step(1) { [self] in check("let go while stopped (velocity 0), pressed again at PLAY", 1); send([0x80, 60, 0], to: to) }
        step(0.5) { [self] in check("let go again", 0); log("SELFTEST HELD KEY: done") }
    }

    /// `--return-test` (with `--autoplay --midi-selftest`): ■ while the song is stopped, once inside the 2 s grace and once later, when the audio has been released and nothing renders. Both times the song must be at its start at once and outputs A to D must
    /// hear CC 123 at once (All never does), with no note; later than the grace the audio must stay released.
    /// A drum previewed while the song is stopped (Paul 2026-12-27) must be heard at once and end by itself, at any time after the stop, without the audio being taken; and not once more with ■ or PLAY.
    func returnTest(engine: FourfoldEngine) {
        guard CommandLine.arguments.contains("--return-test") else { return }
        let preview119 = 119      // no lane of the starting document plays it
        var t = 11.0, was = (ons: [Int](), offs: [Int]())
        func step(_ wait: TimeInterval, _ body: @escaping () -> Void) { t += wait; DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: body) }
        func beat() -> Double { engine.au.kernelDiagnostics().beat }
        func heard() -> (ons: [Int], offs: [Int], previews: Int) { lock.lock(); defer { lock.unlock() }; return (ons, allNotesOffs, previews) }
        var seq = 0, one = 0      // `one`: note-ons of one preview, over all the sources
        func preview() { seq += 1; engine.au.setEuclideousKitAudition(lane: 0, note: preview119, vel: 100, seq: seq) }
        func ends() -> Int { lock.lock(); defer { lock.unlock() }; return previewEnds }
        func previewed(_ when: String, _ times: Int, audio: Bool) {
            check("\(when), the preview", heard().previews == times * one && one > 0 && ends() == times * one, "\(times) asked for, \(heard().previews) note-ons, \(ends()) note-offs, \(one) each")
            check("\(when), the audio with it", engine.audioRuns == audio, engine.audioRuns ? "on" : "off")
        }
        func check(_ what: String, _ ok: Bool, _ got: String) { log("SELFTEST RETURN: \(what): \(got) \(ok ? "ok" : "FAIL")") }
        func press(_ when: String, audio: Bool) {
            check("\(when), before", beat() > 0 && engine.audioRuns == audio, "beat \(beat()), audio \(engine.audioRuns ? "on" : "off")")
            let h = heard(); was = (h.ons, h.offs); engine.returnToStart()
        }
        func pressed(_ when: String, audio: Bool) {
            let h = heard()
            check("\(when), the song", beat() == 0, "beat \(beat())")
            check("\(when), the outputs", h.ons == was.ons && zip(h.offs, was.offs).dropFirst().allSatisfy { $0 > $1 }, "note-ons \(was.ons) → \(h.ons), CC 123 \(was.offs) → \(h.offs)")
            check("\(when), the audio", engine.audioRuns == audio, engine.audioRuns ? "on" : "off")
        }
        step(0) { engine.setPlaying(false) }
        step(0.7) { press("inside the grace", audio: true) }
        step(0.4) { pressed("inside the grace", audio: true); engine.setPlaying(true) }
        step(3.3) { engine.setPlaying(false) }
        step(3.5) { preview() }
        step(0.05) { one = heard().previews; check("later, a preview", one > 0 && ends() == 0, "\(one) note-ons at once, \(ends()) note-offs yet") }
        step(0.35) { previewed("later", 1, audio: false); press("later", audio: false) }
        step(0.4) { pressed("later", audio: false); previewed("with ■", 1, audio: false); was.ons = heard().ons; engine.setPlaying(true) }
        step(1.2) {
            check("PLAY again", engine.audioRuns && beat() > 0.5 && beat() < 3 && heard().ons != was.ons, "beat \(beat()), note-ons \(was.ons) → \(heard().ons)")
            previewed("with PLAY", 1, audio: true); preview()
        }
        step(0.5) { previewed("while it plays", 2, audio: true); engine.setPlaying(false) }
        step(1.9) { preview() }      // a moment before the audio would go: its note must have its end, and the audio goes two seconds later
        step(0.5) { previewed("at the end of the grace", 3, audio: true) }
        step(2.5) { check("the audio after it", !engine.audioRuns, engine.audioRuns ? "on" : "off") }
        for i in 0..<20 { step(i == 0 ? 0.3 : 0.05) { preview() } }      // faster than a note is long
        step(0.4) { previewed("twenty in a second", 23, audio: false); preview(); was.ons = heard().ons; engine.setPlaying(true) }      // …and PLAY while the last one still sounds
        step(1.2) { previewed("PLAY on top of one", 24, audio: true); check("the song after it", beat() > 0.5 && heard().ons != was.ons, "beat \(beat()), note-ons \(was.ons) → \(heard().ons)"); engine.setPlaying(false) }
        step(0.5) { [self] in lock.lock(); let open = zip(ons, offs).map { $0 - $1 }; lock.unlock(); check("stopped at last", open.allSatisfy { $0 == 0 }, "notes left open \(open)"); log("SELFTEST RETURN: done") }
    }

    /// CARD BACKS: `--route-test riffMask:notesMask` (bit n = output A + n, e.g. `5:2` = riff on A and C, notes on B; `0:0` = both parts routed nowhere): a second after launch, route lane 1's two parts the way a jack tap does
    /// (the lane's `riffOutMask` / `notesOutMask` through `editDocument`, with the notes part switched on and a note lit), so the SELFTEST OUT line shows which of the five outputs the real engine, in the real app, sounds on.
    func routeTest(engine: FourfoldEngine) {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--route-test"), i + 1 < a.count else { return }
        let parts = a[i + 1].split(separator: ":", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        guard parts.count == 2 else { log("SELFTEST ROUTE: expected riffMask:notesMask"); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            engine.au.editDocument {
                var ls = $0.euclideousLinesResolved
                ls[0].riffOutMask = parts[0] & 0x0F; ls[0].notesOutMask = parts[1] & 0x0F
                ls[0].notesOn = true; if ls[0].litNotesResolved == 0 { ls[0].litNotes = 0b0000_0010 }
                for l in 1..<ls.count { ls[l].enabled = false }                       // only lane 1 plays, so every message is lane 1's
                $0.euclideousLines = ls
            }
            let l = engine.au.uiEuclideousLines()[0]
            self.log("SELFTEST ROUTE: lane 1 riff mask \(l.riffOutMaskResolved(lane: 0)) notes mask \(l.notesOutMaskResolved(lane: 0))")
        }
    }

    /// `--state-test-write`: change a document field a second after launch (the app's 3 s autosave then writes it). `--state-test-read`: print that field — run in the NEXT launch it shows whether the session came back.
    func stateTest(engine: FourfoldEngine) {
        if CommandLine.arguments.contains("--state-test-write") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                engine.au.editDocument { $0.euclideousKeyRoot = 7 }
                self.log("SELFTEST STATE: wrote key root 7")
            }
        }
        if CommandLine.arguments.contains("--state-test-read") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.log("SELFTEST STATE: key root after launch = \(engine.au.uiEuclideousKeyRoot())") }
        }
    }

    private func send(_ bytes: [UInt8], to destination: MIDIEndpointRef) {
        var buf = [UInt8](repeating: 0, count: 256)
        buf.withUnsafeMutableBytes { raw in
            let list = raw.baseAddress!.assumingMemoryBound(to: MIDIPacketList.self)
            let p = MIDIPacketListInit(list)
            _ = MIDIPacketListAdd(list, 256, p, 0, bytes.count, bytes)
            MIDISend(outPort, destination, list)
        }
    }

    private func collect(_ list: UnsafePointer<MIDIPacketList>, source: Int) {
        guard source >= 0, source < FourfoldPorts.cableCount else { return }
        let now = mach_absolute_time()
        for packet in list.unsafeSequence() {
            let n = Int(packet.pointee.length)
            withUnsafePointer(to: packet.pointee.data) { t in
                t.withMemoryRebound(to: UInt8.self, capacity: 256) { b in
                    var i = 0
                    while i + 2 < n {
                        let st = b[i] & 0xF0
                        lock.lock()
                        if st == 0x90 && b[i + 2] > 0 {
                            ons[source] += 1; if b[i + 1] == 119 { previews += 1 }
                            if source == 1, packet.pointee.timeStamp != 0 {
                                let ticks = Double(Int64(bitPattern: packet.pointee.timeStamp) - Int64(bitPattern: now))
                                leadMs.append(ticks * Double(timebase.numer) / Double(timebase.denom) / 1_000_000)
                            }
                        } else if st == 0x80 || st == 0x90 { offs[source] += 1; if b[i + 1] == 119 { previewEnds += 1 } } else if st == 0xB0, b[i + 1] == 123 { allNotesOffs[source] += 1 }
                        lock.unlock()
                        i += 3
                    }
                }
            }
        }
    }

    private func log(_ s: String) { FileHandle.standardError.write((s + "\n").data(using: .utf8)!) }
}
