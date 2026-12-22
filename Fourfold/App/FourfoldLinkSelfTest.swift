//  FourfoldLinkSelfTest.swift
//  ABLETON LINK (2026-12-22): an in-process check against a REAL second Link peer, DEBUG + `link-switch.sh on` only, run with
//    --fresh --link-selftest -fourfold.tempo 100 -ABLLinkEnabledKey YES -ABLStartStopSyncEnabled YES
//  (the last two are LinkKit's own stored switches, set for this launch only). A second `ABLLinkRef` in this process is "the other app": it joins through the real network code, so discovery, the shared tempo, the bar
//  line and Start Stop Sync are LinkKit's, not a mock. The measure is what leaves the app: the host-time stamps of the note-ons on Fourfold's own output, placed on the PEER's beat. Results go to stderr as `LINKTEST …` lines.

#if FOURFOLD_LINK && DEBUG
import CoreMIDI
import Foundation
import UIKit

final class FourfoldLinkSelfTest {
    private let peer: ABLLinkRef = ABLLinkNew(130.5)
    private var client = MIDIClientRef(), port = MIDIPortRef()
    private let lock = NSLock()
    private var stamps: [UInt64] = []
    private var failures = 0

    func run(model: FourfoldAppModel) {
        guard let engine = model.engine else { return }
        MIDIClientCreate("Fourfold linktest" as CFString, nil, nil, &client)
        MIDIInputPortCreateWithBlock(client, "lt-in" as CFString, &port) { [weak self] list, _ in self?.collect(list) }
        MIDIPortConnectSource(port, engine.midi.sources[0], nil)
        let enabled = ABLLinkIsEnabled(peer), sync = ABLLinkIsStartStopSyncEnabled(peer)
        log("LINKTEST setup: enabled=\(enabled) startStopSync=\(sync)")
        if CommandLine.arguments.contains("--link-background-watch") { if CommandLine.arguments.contains("--autoplay") { model.setPlaying(true) }; return watch(model) }
        var at = 4.0
        func step(_ wait: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + at, execute: f); at += wait }

        step(0.1) { [self] in
            check("joined", ABLLinkNumPeers(engine.link!) == 1 && model.linkPeerCount == 1, "peers \(model.linkPeerCount)")
            check("TEMPO-2 opening does not change the session; the fraction is kept", abs(peerTempo - 130.5) < 0.001 && model.tempo == 130.5, "peer \(peerTempo) shown \(model.tempo)")
        }
        // The peer's transport runs on its own: Fourfold must not start by itself, then launch on the peer's bar line.
        step(0.7) { [self] in reset(); model.setPlaying(true) }
        step(6) {}
        step(0.1) { [self] in report("PLAY launches on the shared bar", first: true); check("STARTSTOP-2 our PLAY starts the peer", peerPlaying, "") }
        step(1.5) { [self] in setPeer { ABLLinkSetTempo($0, 90, $1) } }
        step(5) { [self] in reset() }
        step(0.1) { [self] in check("TEMPO-1 follows the peer", model.tempo == 90, "\(model.tempo)"); report("in time after the peer's tempo change") }
        step(1.5) { model.setTempo(141) }
        step(5) { [self] in reset() }
        step(0.1) { [self] in check("TEMPO-1 the peer follows us", abs(peerTempo - 141) < 0.001, "\(peerTempo)"); report("in time after our own tempo change") }
        step(2) { [self] in setPeer { ABLLinkSetTempo($0, 999, $1) } }
        step(5) { [self] in reset() }
        step(0.1) { [self] in check("TEMPO-4 999", abs(model.tempo - 249.75) < 0.001 && abs(peerTempo - 999) < 0.001, "shown \(model.tempo) peer \(peerTempo)"); report("in time at a quarter of 999", beatsPerLinkBeat: 0.25) }
        step(3) { [self] in setPeer { ABLLinkSetTempo($0, 20, $1) } }
        step(6) { [self] in reset() }
        step(0.1) { [self] in check("TEMPO-4 20", abs(model.tempo - 40) < 0.001 && abs(peerTempo - 20) < 0.001, "shown \(model.tempo) peer \(peerTempo)"); report("in time at double 20", beatsPerLinkBeat: 2) }
        step(2) { [self] in setPeer { ABLLinkSetTempo($0, 120, $1) } }
        step(1) { [self] in setPeer { ABLLinkSetIsPlaying($0, false, $1) } }
        step(2) { [self] in check("STARTSTOP-1 the peer's stop stops us", !model.playing, ""); reset() }
        step(0.5) { [self] in check("silent while stopped", count == 0, "\(count) notes") }
        step(5) { [self] in reset(); setPeer { ABLLinkSetIsPlaying($0, true, $1) } }
        step(0.1) { [self] in check("STARTSTOP-1 the peer's start starts us", model.playing, ""); report("the peer's start lands on the shared bar", first: true) }
        step(1) { model.setPlaying(false) }
        step(0.1) { [self] in check("STARTSTOP-2 our STOP stops the peer", !peerPlaying, "") }
        // BEATTIME: alone, playing — switching Fourfold's side of Link off and on, and then another app joining OUR session, must leave the notes on one unbroken grid.
        step(1.5) { [self] in ABLLinkSetActive(peer, false) }
        step(3) { [self] in reset(); check("alone", ABLLinkNumPeers(engine.link!) == 0, ""); model.setPlaying(true) }
        step(2.3) { engine.setLinkEnabled(false, startStopSync: true) }
        step(2.3) { engine.setLinkEnabled(true, startStopSync: true) }
        step(2.3) { [self] in check("BEATTIME-1 Link off, then on, while playing", model.playing && model.tempo == 120, "tempo \(model.tempo)"); reportGrid("BEATTIME-1 no jump", tempo: 120) }
        step(4) { [self] in ABLLinkSetActive(peer, true) }
        step(0.1) { [self] in check("BEATTIME-2 the other app joined", ABLLinkNumPeers(engine.link!) == 1, "tempo \(model.tempo)"); reportGrid("BEATTIME-2 no jump when it joins", tempo: 120) }
        step(1) { model.setPlaying(false) }
        step(0.1) { [self] in log("LINKTEST DONE: \(failures) failure(s)") }
    }

    private var peerTempo: Double { ABLLinkGetTempo(ABLLinkCaptureAppSessionState(peer)) }
    private var peerPlaying: Bool { ABLLinkIsPlaying(ABLLinkCaptureAppSessionState(peer)) }
    private func setPeer(_ f: (ABLLinkSessionStateRef, UInt64) -> Void) {
        let s = ABLLinkCaptureAppSessionState(peer)!; f(s, mach_absolute_time()); ABLLinkCommitAppSessionState(peer, s)
    }
    private var count: Int { lock.lock(); defer { lock.unlock() }; return stamps.count }
    private func reset() { lock.lock(); stamps.removeAll(); lock.unlock() }

    /// Every note-on's distance from the PEER's sixteenth grid, in ms; with `first`, also the first note's place in the peer's bar.
    private func report(_ what: String, first: Bool = false, beatsPerLinkBeat k: Double = 1) {
        lock.lock(); let all = stamps.sorted(); lock.unlock()
        let s = ABLLinkCaptureAppSessionState(peer)!, q = 4 / k, msPerBeat = 60_000 / (ABLLinkGetTempo(s) * k)
        let phases = all.map { ABLLinkPhaseAtTime(s, $0, q) * k }
        let errors = phases.map { ($0 * 4 - ($0 * 4).rounded()) / 4 * msPerBeat }
        let worst = errors.map(abs).max() ?? .infinity
        check(what, all.count > 3 && worst < 3, "\(all.count) notes, worst \(String(format: "%.3f", worst)) ms")
        guard first, let p = phases.first else { return }
        let off = min(p, 4 - p) * msPerBeat
        check(what + ": the first note", off < 3, "\(String(format: "%.3f", off)) ms from the bar line")
    }
    /// Every note-on since `reset` on ONE grid of sixteenths counted from the first.
    private func reportGrid(_ what: String, tempo: Double) {
        var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
        lock.lock(); let all = stamps.sorted(); lock.unlock()
        let six = 15_000 / tempo, ms = all.map { Double($0 - all[0]) * Double(tb.numer) / Double(tb.denom) / 1_000_000 }
        let worst = ms.map { abs($0 - ($0 / six).rounded() * six) }.max() ?? .infinity
        let gap = zip(ms, ms.dropFirst()).map { $1 - $0 }.max() ?? .infinity
        check(what, all.count > 3 && worst < 3, "\(all.count) notes, worst \(String(format: "%.3f", worst)) ms, longest gap \(String(format: "%.0f", gap)) ms")
    }
    /// `--link-background-watch`: one line a second with what the PEER sees, while the app is sent to the background and back by hand (`simctl launch` of another app).
    private func watch(_ model: FourfoldAppModel) {
        log("LINKWATCH background=\(UIApplication.shared.applicationState == .background) playing=\(model.playing) apps the peer sees=\(ABLLinkNumPeers(peer))")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self, weak model] in if let self, let model { self.watch(model) } }
    }
    private func check(_ what: String, _ ok: Bool, _ detail: String) {
        if !ok { failures += 1 }
        log("LINKTEST \(ok ? "PASS" : "FAIL") \(what) \(detail)")
    }
    private func collect(_ list: UnsafePointer<MIDIPacketList>) {
        lock.lock(); defer { lock.unlock() }
        for p in list.unsafeSequence() {
            let n = Int(p.pointee.length), at = p.pointee.timeStamp
            withUnsafeBytes(of: p.pointee.data) { d in          // messages due at the same instant share a packet (a note-off, then the next note-on)
                var i = 0
                while i + 2 < min(n, d.count) {
                    let kind = d[i] & 0xF0
                    if kind == 0x90, d[i + 2] > 0 { stamps.append(at) }
                    i += kind == 0xC0 || kind == 0xD0 ? 2 : 3
                }
            }
        }
    }
    private func log(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
}
#endif
