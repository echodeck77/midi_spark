//  PageChecks.swift
//  LOADED LANES PLAY (ferry 2026-12-24) §3 test 7 (`sh Scripts/fourfold-harness/run.sh --pagechecks`): the REAL page round the REAL audio unit, made by the extension's own view controller. A session is loaded as a host loads one, started at
//  the top, stopped, and started again — in instances whose window is never opened, is open since before the load, was closed before it, or opens and closes in the middle of the runs. Every one must send, to the sample, what an engine with
//  no page sends, from both starts. (While the host stands still an open window lets the plug-in play held keys on its own clock, KEEP PLAYING; without a window it stays silent. That is as built, and not compared.) They all run side by side in one process, melodic and drum sessions together, so a page that changed another instance's sound would show here too. The page's polls run in real time (30 Hz and 4 Hz) and the
//  music about six times faster, between two turns of the main run loop. A session's pages are read again after the runs: the document they hold must be the loaded one.

import SwiftUI
import UIKit
import AVFoundation

/// When an instance's window is open.
private enum PageWindow: String, CaseIterable {
    case never = "no window"
    case unshown = "a window never opened"
    case open = "its window open all along"
    case closed = "its window closed before the load"
    case late = "its window opened in the first run"
    case between = "its window opened and closed in the first run"
}

/// One instance as a host runs it: the audio unit from the extension's factory (which makes its page at once), a transport of its own, and a window that opens and closes.
private final class PageRig {
    let window: PageWindow, vc: AudioUnitViewController?, host: SessionHost
    var first: [WireEvent] = [], second: [WireEvent] = [], before: [[Int: UInt8]] = [], mark = 0, start: Int64 = 0
    init(_ w: PageWindow) {
        window = w
        guard w != .never else { vc = nil; host = SessionHost(); return }
        let v = AudioUnitViewController(); vc = v
        host = SessionHost(try! v.createAudioUnit(with: FourfoldAudioUnit.componentDescription) as? FourfoldAudioUnit)
    }
    func show(in root: UIViewController) {
        guard let vc, vc.parent == nil else { return }
        root.addChild(vc); vc.view.frame = root.view.bounds; root.view.addSubview(vc.view); vc.didMove(toParent: root)
    }
    func hide() {
        guard let vc, vc.parent != nil else { return }
        vc.willMove(toParent: nil); vc.view.removeFromSuperview(); vc.removeFromParent()
    }
    func begin() { before.append(SessionCompare.controllers(host.events[...])); host.clock.playing = false; host.clock.locate(0); mark = host.events.count; start = Int64(host.clock.sample) }
    func end() -> [WireEvent] { SessionCompare.dated(host.events[mark...], from: start) }
}

extension Host {
    func pageChecks() {
        timer?.invalidate(); au.stopSceneClock()
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first?.rootViewController }).first else { fputs("PAGE CHECKS: FAIL — no window\n", stderr); exit(1) }
        let frames = 512, beats = 20.0, chord: [UInt8] = [62, 65, 69]
        var fails = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { fails += 1 }; fputs("PAGE \(ok ? "ok  " : "FAIL") \(what)\n", stderr) }

        // the sessions: Paul's four melodic lanes, the same on drums, a lane with a fill and hits late in the step, and random ones
        var fill = SessionDocs.fourLanes(), l = fill.euclideousLinesResolved
        for i in 0..<4 { l[i].fillOn = true; l[i].fillLoop = 4; l[i].fillBars = (0..<16).map { $0 % 4 == 3 }; l[i].offsetFraction = 0.02 }
        fill.euclideousLines = l
        let count = CommandLine.arguments.compactMap { $0.hasPrefix("--docs=") ? Int($0.dropFirst(7)) : nil }.first ?? 9
        var docs: [(String, PluginState)] = [("four melodic lanes", SessionDocs.fourLanes()), ("four drum lanes", SessionDocs.fourLanes(drum: true)), ("fills, hits late in the step", fill)]
        docs += (1...max(1, count)).map { ("random \($0)", SessionDocs.random(UInt64($0))) }
        let all = docs.map { ($0.0, SessionHost.saved($0.1)) }

        /// `body` every turn of the run loop until it returns true, or for `seconds`.
        func phase(_ seconds: Double? = nil, _ body: @escaping () -> Bool, then next: @escaping () -> Void) {
            let from = Date()
            Timer.scheduledTimer(withTimeInterval: 0.008, repeats: true) { t in
                let done = body()
                if done || seconds.map({ Date().timeIntervalSince(from) > $0 }) ?? false { t.invalidate(); DispatchQueue.main.async(execute: next) }
            }
        }
        func stopped(_ rigs: [PageRig], _ seconds: Double, then next: @escaping () -> Void) {
            for r in rigs { r.host.clock.playing = false }
            phase(seconds, { for r in rigs { r.host.render(frames) }; return false }, then: next)
        }
        /// Every rig on to `to` beats, five windows a turn; `onBeat` after each rig's windows.
        func play(_ rigs: [PageRig], to: Double, _ onBeat: @escaping (PageRig, Double) -> Void = { _, _ in }, then next: @escaping () -> Void) {
            for r in rigs { r.host.clock.playing = true }
            phase(nil, {
                var left = false
                for r in rigs {
                    for _ in 0..<5 where r.host.clock.beat < to - 1e-9 { r.host.render(min(frames, Int(((to - r.host.clock.beat) * 60 / r.host.clock.tempo * r.host.clock.sr).rounded()))) }
                    onBeat(r, r.host.clock.beat); if r.host.clock.beat < to - 1e-9 { left = true }
                }
                return !left
            }, then: next)
        }

        /// One session through every kind of window: loaded while the host stands still, started, stopped and started.
        func run(_ i: Int) {
            guard i < all.count else { join(0); return }
            let (name, b) = all[i], rigs = PageWindow.allCases.map { PageRig($0) }
            let wait = i % 2 == 0 ? 0.04 : 0.6                                    // the start right behind the load (an open page has not read the new document yet), or after its polls have
            for r in rigs where [.open, .closed].contains(r.window) { r.show(in: root) }
            stopped(rigs, 0.5) {
                for r in rigs where r.window == .closed { r.hide() }
                stopped(rigs, 0.2) {
                    for r in rigs { r.host.load(b) }
                    stopped(rigs, wait) {
                        for r in rigs { r.host.hold(chord); r.host.render(frames); r.begin() }
                        play(rigs, to: beats, { r, beat in
                            if [.late, .between].contains(r.window), beat > 5.3 { r.show(in: root) }
                            if r.window == .between, beat > 13 { r.hide() }
                        }) {
                            for r in rigs { r.first = r.end() }
                            stopped(rigs, 0.4) {
                                for r in rigs { r.begin() }
                                play(rigs, to: beats) {
                                    for r in rigs { r.second = r.end() }
                                    let ref = FreshEngine(b); ref.hold(chord); ref.stop(frames)
                                    let want1 = ref.run(to: beats, frames: frames); let sent = SessionCompare.controllers(ref.events[...]); ref.stop(frames)
                                    let want2 = ref.run(to: beats, frames: frames)
                                    for r in rigs {
                                        let a = SessionCompare.music(r.first, want1, gotBefore: r.before[0]), c = SessionCompare.music(r.second, want2, gotBefore: r.before[1], wantBefore: sent)
                                        check(a == nil, "\(name), \(r.window.rawValue): the first start\(a.map { " — \($0)" } ?? "")")
                                        check(c == nil, "\(name), \(r.window.rawValue): the second start\(c.map { " — \($0)" } ?? "")")
                                        if r.host.au.uiSceneDocument() != b { check(false, "\(name), \(r.window.rawValue): the document is no longer the loaded one") }
                                        r.hide()
                                    }
                                    stopped([], 0.05) { run(i + 1) }
                                }
                            }
                        }
                    }
                }
            }
        }
        /// One session loaded over another while the host runs, its window open, closed or never made: the lanes join where the document would have been (test 4's rule: RATCH, an output's and a lane's, and CC count from the load, so they are left out), the document
        /// stays the loaded one, and nothing is left sounding.
        func join(_ i: Int) {
            guard i < all.count else { snapped(0); return }
            var b = all[i].1, lanes = b.euclideousLinesResolved; for k in lanes.indices { lanes[k].drumRatch = nil; lanes[k].kitRatch = nil }
            b.euclideousLines = lanes; b.euclideousEmitterRatchets = nil; b.euclideousEmitterCCs = nil; b = SessionHost.saved(b)
            let name = all[i].0, a = all[(i + 4) % all.count].1, rigs = [PageWindow.never, .open, .closed].map { PageRig($0) }, at = 6.0 + Double(i) * 0.37
            for r in rigs where r.window != .never { r.show(in: root) }
            stopped(rigs, 0.4) {
                for r in rigs { r.host.load(a) }
                stopped(rigs, 0.4) {
                    for r in rigs { r.host.hold(chord); r.host.render(frames); r.begin(); if r.window == .closed { r.hide() } }
                    play(rigs, to: at) {
                        var from = 0; let joins = rigs.map { Int64($0.host.clock.sample) - $0.start }
                        for r in rigs { from = r.host.events.count; r.mark = from; r.host.load(b) }
                        DispatchQueue.main.async { DispatchQueue.main.async {          // the load composes, and publishes a turn later
                            play(rigs, to: at + 16) {
                                let ref = FreshEngine(b); ref.hold(chord); ref.stop(frames); let mark = ref.events.count, start = Int64(ref.clock.sample)
                                ref.clock.locate(0); ref.play(to: at, frames: frames); ref.play(to: at + 16, frames: frames)
                                let all = SessionCompare.dated(ref.events[mark...], from: start)
                                let grace = b.euclideousLinesResolved.map { $0.rate?.beats ?? 0.5 }.max() ?? 1
                                for (r, j) in zip(rigs, joins) {
                                    let got = SessionCompare.slice(r.end(), from: j), want = SessionCompare.slice(all, from: j, joined: got)
                                    let d = SessionCompare.joins(got, want, join: j, grace: grace, samplesPerBeat: 24_000)
                                    check(d == nil, "\(name) loaded at beat \(String(format: "%.2f", at)) of a run, \(r.window.rawValue)\(d.map { " — \($0)" } ?? "")")
                                    if r.host.au.uiSceneDocument() != b { check(false, "\(name) loaded in a run, \(r.window.rawValue): the document is no longer the loaded one") }
                                    r.mark = r.host.events.count
                                }
                                stopped(rigs, 0.4) {
                                    for r in rigs {                                       // a second of music later: a free run ends half a second after the last key, and with HOLD or LATCH on it doesn't end (counted, not judged: WHEN THE HOST STOPS with the window closed is Paul's to decide)
                                        let own = r.host.events[r.mark...].filter(\.isNoteOn).count
                                        if own > 0 { fputs("PAGE note \(name), \(r.window.rawValue): the host stopped with keys held, and the plug-in played on by itself (\(own) notes in 0.4 s)\n", stderr) }
                                        r.host.release(chord); for _ in 0..<120 { r.host.stop(frames) }
                                        r.host.au.setFreeRunEnabled(false); r.host.stop(frames)          // …so its own clock is switched off here: what sounds after that is stuck
                                        let left = SessionCompare.hanging(r.host.events)
                                        check(left.isEmpty, "\(name) loaded in a run, \(r.window.rawValue): nothing is left sounding\(left.isEmpty ? "" : " — \(left.prefix(4))")"); r.hide()
                                    }
                                    join(i + 1)
                                }
                            }
                        } }
                    }
                }
            }
        }
        /// A locked lane of the OLD session comes back to its locked state in the last window before the load, so the page has not written that down yet: what it still holds of the old session must not reach the new one.
        func snapped(_ i: Int) {
            guard i < 3 else { landed(); return }
            var a = SessionDocs.fourLanes(rate: [.r1_16, .r1_8, .r1_4, .r1_8], pulses: [3, 6, 2, 5]); a.euclideousLocks = a.euclideousLinesResolved.map { .locking($0, grid: .bar1) }
            let old = SessionHost.saved(a), b = all[i].1, rig = PageRig(.open), rigs = [rig]
            rig.show(in: root); rig.host.load(old)
            stopped(rigs, 0.6) {
                rig.host.hold(chord); rig.host.render(frames); rig.begin()
                play(rigs, to: 5) {
                    rig.host.au.parameterTree?.parameter(withAddress: 1201)?.value = 5        // the third lane's Hits, from the host: off its locked state until the next bar line
                    play(rigs, to: 7.5) {
                        let off = rig.host.au.uiEuclideousLines()[2] != old.euclideousLinesResolved[2], seq = rig.host.au.pollEuclideousLockSnapSeq()
                        while rig.host.au.pollEuclideousLockSnapSeq() == seq, rig.host.clock.beat < 9 { rig.host.render(frames) }
                        check(off && rig.host.clock.beat < 9, "a locked lane moved by the host comes back on the bar line (the case is made)")
                        rig.host.load(b)
                        play(rigs, to: 24) {
                            let now = rig.host.au.uiSceneDocument()
                            check(now == b, "\(all[i].0) loaded as the old session's locked lane came back: the document \(now == b ? "is" : "is NO LONGER") the loaded one\(now.euclideousLinesResolved == old.euclideousLinesResolved ? " — it has the OLD session's lanes" : "")")
                            rig.host.stop(frames); rig.hide(); snapped(i + 1)
                        }
                    }
                }
            }
        }
        /// A session with REVERT on, loaded behind a window that was opened and closed; the old session had a solo latched and its lanes locked. A host parameter edits a lane, and a bar later the scene comes back: the page, hidden but alive,
        /// follows that landing, and must not hand the engine the old session's solo and locks with it.
        func landed() {
            var a = SessionDocs.fourLanes(rate: [.r1_16, .r1_8, .r1_4, .r1_8], pulses: [3, 6, 2, 5]); a.euclideousLocks = a.euclideousLinesResolved.map { .locking($0, grid: .bar1) }; a.euclideousPartSoloMask = 0b0000_0001
            var b = SessionDocs.fourLanes(); fourfoldCaptureScene(0, in: &b); b.fourfoldSceneRevert = 1; b.fourfoldSceneSwitch = .bar
            let old = SessionHost.saved(a), new = SessionHost.saved(b), rigs = [PageWindow.never, .closed].map { PageRig($0) }
            for r in rigs { r.show(in: root); r.host.load(old) }
            stopped(rigs, 0.6) {
                for r in rigs { r.hide() }
                stopped(rigs, 0.3) {
                    for r in rigs { r.host.load(new) }
                    stopped(rigs, 0.4) {
                        for r in rigs { r.host.hold(chord); r.host.render(frames); r.begin() }
                        let tick: (PageRig, Double) -> Void = { r, _ in r.host.au.sceneClockTick(enabled: true) }
                        play(rigs, to: 5, tick) {
                            for r in rigs { r.host.au.parameterTree?.parameter(withAddress: 1201)?.value = 2; r.mark = 0 }
                            play(rigs, to: 40, tick) {
                                for r in rigs {
                                    let back = r.host.au.sceneLandedBeatNow > 0
                                    check(back, "a session with REVERT on, \(r.window.rawValue): the scene came back (the case is made)")
                                    r.mark = r.host.events.count
                                }
                                play(rigs, to: 56, tick) {
                                    let sent = rigs.map { r in SessionCompare.dated(r.host.events[r.mark...], from: r.start) }
                                    for (r, e) in zip(rigs, sent) {
                                        let playing = (1...4).filter { c in e.contains { $0.isNoteOn && Int($0.cable) == c } }, d = SessionCompare.music(e, sent[0])
                                        check(playing == [1, 2, 3, 4], "a scene that came back in a session loaded over a soloed one, \(r.window.rawValue): outputs \(playing) play")
                                        check(d == nil, "…and its lanes play what they play with no window, \(r.window.rawValue)\(d.map { " — \($0)" } ?? "")")
                                    }
                                    fputs("PAGE CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks\n", stderr); exit(fails == 0 ? 0 : 1)
                                }
                            }
                        }
                    }
                }
            }
        }
        switch CommandLine.arguments.first(where: { $0.hasPrefix("--from=") }) {
        case "--from=joins": join(0)
        case "--from=locks": snapped(0)
        case "--from=scenes": landed()
        default: run(0)
        }
    }
}
