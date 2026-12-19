//  RestoreChecks.swift
//  SOUND FOLLOWS THE DOCUMENT (2026-12-19). Paul restored an AUM session; it played the new instance's default lanes, and the saved ones only when he opened the window: the lanes reach the render thread in
//  the chain, and only the page composed it. These checks drive the REAL audio unit with NO page (`sh Scripts/fourfold-harness/run.sh --restore`): every road a document arrives by — a new instance, a host
//  session, a host preset, a host parameter — must sound what a page would have published for it. Each expectation is counted in the same run from a page-style publish (`publishDocument`), never pinned.

import Foundation
import AVFoundation

extension Host {
    func restoreChecks() {
        timer?.invalidate()
        au.stopSceneClock()
        var fails = 0
        func check(_ ok: Bool, _ what: String) { fputs("RESTORE \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
        /// 8 bars at 120 BPM under a held C major: note-ons per output [All, A, B, C, D].
        func play() -> [Int] {
            playing = false; for _ in 0..<8 { render(480) }
            onsPerCable = [Int](repeating: 0, count: FourfoldPorts.cableCount); baseSample = sampleTime
            hold([60, 64, 67]); playing = true
            for _ in 0..<1600 { render(480) }
            playing = false; for _ in 0..<8 { render(480) }
            release([60, 64, 67])
            return onsPerCable
        }
        /// The session under test: every lane strikes, each its own number of hits; `solo` = a latched part solo (saved with the session).
        func session(_ d: inout PluginState, solo: UInt8? = nil) {
            var ls = d.euclideousLinesResolved
            for i in 0..<min(4, ls.count) { ls[i].riffOn = true; ls[i].notesOn = false; ls[i].steps = 16; ls[i].pulses = [8, 5, 3, 7][i] }
            d.euclideousLines = ls
            d.euclideousPartSoloMask = solo
        }
        let lanePlay = au.parameterTree?.parameter(withAddress: 1200)                            // lane C's Play (`fourfoldParams`: 1000 + lane · 100 + 0)
        let preset = au.factoryPresetNames().first ?? ""
        var fresh: [Int] = [], want: [Int] = [], wantSolo: [Int] = [], wantPreset: [Int] = [], wantMuted: [Int] = [], saved: [String: Any]?, savedSolo: [String: Any]?
        let steps: [() -> Void] = [
            { },                                                                                   // (the new instance's own first composition is on the main queue behind this call)
            { fresh = play()                                                                       // ── a new instance, nothing published by anyone
              self.au.loadNewSession(); self.publishDocument() },                                  // NEW: exactly the document a new instance opens with
            { let page = play()
              check(fresh == page && page[0] > 0, "a new instance with no page sounds its document — \(fresh), a page publishes \(page)")
              self.au.editDocument { session(&$0) }; self.publishDocument() },
            { want = play(); saved = self.au.fullState
              self.au.editDocument { session(&$0, solo: 0b0000_0100) }; self.publishDocument()      // the same session with lane B's riff soloed (a latched solo is saved)
              self.au.setEuclideousPartSoloLive(0b0000_0100) },
            { wantSolo = play(); savedSolo = self.au.fullState
              self.au.loadFactoryPreset(named: preset); self.publishDocument(); self.au.setEuclideousPartSoloLive(0) },
            { wantPreset = play()
              check(Set([fresh, want, wantSolo, wantPreset]).count == 4, "the four documents sound different — default \(fresh), session \(want), soloed \(wantSolo), \(preset) \(wantPreset)")
              // ── a host session restore into a new instance: no chain exists
              self.au.resetToFreshInit(); self.au.setBuildEphemeralMachines([]); self.au.setBuildStagingScene(nil)
              self.au.fullState = saved },
            { let got = play(); check(got == want, "restored into an instance with no chain: the saved lanes sound — \(got), want \(want)")
              // ── the case Paul heard: a page composed the default document once, then the host restored the session behind it
              self.au.resetToFreshInit(); self.publishDocument()
              self.au.fullState = saved },
            { let got = play(); check(got == want, "restored behind a page that ran once on the default document: the saved lanes sound — \(got), want \(want)")
              self.au.fullState = savedSolo },                                                     // ── the latched solo comes with the session (the live word last said "no solo")
            { let got = play(); check(got == wantSolo, "a restored session's latched solo is heard — \(got), want \(wantSolo)")
              self.au.fullState = saved },                                                         // …and goes with the next one (the live word last said "lane B")
            { let got = play(); check(got == want, "…and a session without one drops it — \(got), want \(want)")
              // ── a host parameter with no page: lane C's Play off
              if let p = lanePlay { p.value = 0 } else { check(false, "no parameter at address 1200") } },
            { let got = play(); check(got[3] == 0 && got[1] == want[1] && got[2] == want[2] && got[4] == want[4], "a host parameter write (lane C's Play off) is heard with no page — \(got), was \(want)")
              wantMuted = got
              lanePlay?.value = 1 },
            { let got = play(); check(got == want && wantMuted != want, "…and on again — \(got), want \(want)")
              // ── a preset from the host's own menu with no page
              self.au.currentPreset = self.au.factoryPresets?.first },
            { let got = play(); check(got == wantPreset, "a factory preset chosen in the host's menu is heard with no page — \(got), want \(wantPreset)") },
        ]
        func run(_ i: Int) {
            if i == steps.count { fputs("RESTORE CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))")\n", stderr); return }
            steps[i]()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { run(i + 1) }                   // every step ends with a write whose snapshot is rebuilt on the main queue
        }
        run(0)
    }
}
