//  RestoreChecks.swift
//  SOUND FOLLOWS THE DOCUMENT (2026-12-19). Paul restored an AUM session; it played the new instance's default lanes, and the saved ones only when he opened the window: the lanes reach the render thread in
//  the chain, and only the page composed it. These checks drive the REAL audio unit with NO page (`sh Scripts/fourfold-harness/run.sh --restore`): every road a document arrives by — a new instance, a host
//  session, a host preset, a host parameter — must sound what a page would have published for it. Each expectation is counted in the same run from a page-style publish (`publishDocument`), never pinned.
//  Review 2026-12-19 added: a factory preset loaded over a live solo, a reset, a USER preset from the host's menu, the LANE solo word, a parameter write that must leave a solo alone, a parameter write and a
//  restore made from a background thread (as a host makes them), and host automation of a LOCKED lane across two lock lines. NOT covered here (the oracle is note-ons per output, and there is no page): riff
//  content, a second instance restored straight after its init, and anything a visible or hidden page does — the device list has those.
//  OUT GRID §9.12 (2026-12-24) added: a session saved with a running sequence — SEQ is in no build, so it opens stopped, loads no scene by itself, and is written back as it came.

import Foundation
import AVFoundation

extension Host {
    func restoreChecks() {
        timer?.invalidate()
        au.stopSceneClock()
        var fails = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; fputs("RESTORE \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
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
        let laneHits = au.parameterTree?.parameter(withAddress: 1201)                            // lane C's Hits
        /// For the locked-lane steps: the transport keeps running across steps (nothing renders between them), and lane C's note-ons are counted per stretch. 200 renders = one bar.
        func start() {
            playing = false; for _ in 0..<8 { render(480) }
            onsPerCable = [Int](repeating: 0, count: FourfoldPorts.cableCount); baseSample = sampleTime
            hold([60, 64, 67]); playing = true
        }
        func stretch(_ renders: Int) -> Int {
            onsPerCable = [Int](repeating: 0, count: FourfoldPorts.cableCount)
            for _ in 0..<renders { render(480) }
            return onsPerCable[3]
        }
        func stop() { playing = false; for _ in 0..<8 { render(480) }; release([60, 64, 67]) }
        /// OUT GRID §9.12 — two scenes that sound on different outputs, one bar each in a sequence, saved while it ran; and the sequence's fields as the saved session holds them.
        func sequenced(_ d: inout PluginState, running: Bool) {
            for k in 0..<2 {
                var ls = d.euclideousLinesResolved
                for l in 0..<min(4, ls.count) { ls[l].enabled = true; ls[l].riffOn = l == k; ls[l].notesOn = false; ls[l].steps = 16; ls[l].pulses = 8 }
                d.euclideousLines = ls; fourfoldCaptureScene(k, in: &d)
            }
            guard running else { return }
            var b = FourfoldSeqBoxes(), play = FourfoldSeqPlay(); play.setPlays(0, false)
            b[0] = FourfoldSeqBox(scene: 0, bars: 1); b[1] = FourfoldSeqBox(scene: 1, bars: 1, next: 0, play: play)
            d.fourfoldSeqBoxes = b; d.fourfoldSeqOn = true; d.fourfoldSeqJumpWhen = .end; d.fourfoldSeqBase = play
        }
        func seqFields(_ state: [String: Any]?) -> [String] {
            let d = (state?["com.paulbarrett.fourfold.document"] as? Data).flatMap { try? JSONDecoder().decode(PluginState.self, from: $0) }
            return [String(describing: d?.fourfoldSeqBoxes), String(describing: d?.fourfoldSeqOn), String(describing: d?.fourfoldSeqJumpWhen), String(describing: d?.fourfoldSeqBase)]
        }
        /// `play()` with the scene clock ticking, as the audio unit's own timer does: 8 bars, and how many scenes landed in them.
        func playTicking() -> (ons: [Int], landed: UInt64) {
            var now = 5000.0; let before = au.sceneLandedToken()
            playing = false; for _ in 0..<8 { render(480); now += 0.01; au.sceneClockTick(now: now, enabled: true) }
            onsPerCable = [Int](repeating: 0, count: FourfoldPorts.cableCount); baseSample = sampleTime
            hold([60, 64, 67]); playing = true
            for i in 0..<1600 { now += 0.01; au.sceneClockTick(now: now, enabled: true); if i % 3 == 0 { RunLoop.main.run(until: Date().addingTimeInterval(0.0015)) }; render(480) }
            playing = false; for _ in 0..<8 { render(480) }
            release([60, 64, 67])
            return (onsPerCable, au.sceneLandedToken() - before)
        }
        var plainScenes: [Int] = [], savedSeq: [String: Any]?, documents = 0
        let userPreset = "FF restore check"
        var wantLane: [Int] = [], savedLane: [String: Any]?, lA = 0, lB = 0, lC = 0, d1 = 0, l3 = 0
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
              // ── a preset from the host's own menu with no page — over a live solo, which belongs to the document it replaces
              self.au.setEuclideousPartSoloLive(0b0000_0100)
              self.au.currentPreset = self.au.factoryPresets?.first },
            { let got = play(); check(got == wantPreset, "a factory preset chosen in the host's menu is heard with no page, and the old solo goes — \(got), want \(wantPreset)")
              self.au.setEuclideousPartSoloLive(0b0000_0100)
              self.au.resetToFreshInit() },                                                        // ── a reset with no page
            { let got = play(); check(got == fresh, "a reset is heard with no page — \(got), want \(fresh)")
              self.au.fullState = savedSolo },                                                     // ── a USER preset from the host's menu: save the soloed session, leave it, choose it by its (negative) number
            { let ok = self.au.savePreset(named: userPreset)
              self.au.resetToFreshInit()
              let p = self.au.userPresets.first { $0.name == userPreset }
              check(ok && p != nil, "the user preset was saved")
              self.au.currentPreset = p },
            { let got = play(); check(got == wantSolo, "a user preset chosen in the host's menu is heard with no page, with its solo — \(got), want \(wantSolo)")
              self.au.deletePreset(named: userPreset)
              // ── the LANE solo word: the session with lane D soloed, counted the page's way
              self.au.editDocument { session(&$0); $0.euclideousSoloMask = 0b1000 }; self.publishDocument()
              self.au.setEuclideousPartSoloLive(0); self.au.setEuclideousSoloLive(0b1000) },
            { wantLane = play(); savedLane = self.au.fullState
              self.au.fullState = saved },
            { let got = play(); check(got == want && wantLane != want, "a lane solo goes with the session that had it — \(got), want \(want); soloed was \(wantLane)")
              self.au.fullState = savedLane },
            { let got = play(); check(got == wantLane, "a restored session's latched LANE solo is heard — \(got), want \(wantLane)")
              lanePlay?.value = 0 },                                                               // ── a parameter write is not a new document: the solo stays (lane C is silent under it either way)
            { let got = play(); check(got == wantLane, "a host parameter write leaves the solo alone — \(got), want \(wantLane)")
              let s = saved
              DispatchQueue.global().async { lanePlay?.value = 1; self.au.fullState = s } },      // ── as a host makes them: from a background thread
            { let got = play(); check(got == want, "a restore made from a background thread is heard — \(got), want \(want)")
              DispatchQueue.global().async { lanePlay?.value = 0 } },
            { let got = play(); check(got == wantMuted, "a parameter written from a background thread is heard — \(got), want \(wantMuted)")
              lanePlay?.value = 1
              // ── LANE LOCK: lane C locked at its line (1 BAR), restored with no page; then the host automates its Hits twice, a lock line between the two writes
              self.au.editDocument { var k = $0.euclideousLocksResolved; k[2] = .locking($0.euclideousLinesResolved[2], grid: .bar1); $0.euclideousLocks = k }
              self.au.fullState = self.au.fullState },
            { start(); _ = stretch(300); lA = stretch(100); lB = stretch(200); _ = stretch(100); lC = stretch(100); stop()   // the same four bars with no write: what L sounds in each stretch
              start(); _ = stretch(300)                                                            // bar 1 and half of bar 2 on L
              laneHits?.value = 12 },
            { d1 = stretch(100); l3 = stretch(200); _ = stretch(100)                               // the rest of bar 2 deviates; bar 3 is back on L (the line at its start); half of bar 4
              laneHits?.value = 13 },
            { let d2 = stretch(100); stop()                                                        // the rest of bar 4 must deviate again
              check(d1 > lA, "a locked lane: the host's first write is heard until the lock line — \(d1) note-ons in the half bar, L has \(lA)")
              check(l3 == lB, "…the lane is back on L for the bar after the line — \(l3), L has \(lB)")
              check(d2 > lC, "…and the host's NEXT write is heard too — \(d2) note-ons in the half bar, L has \(lC)")
              // ── OUT GRID §9.12: the same two scenes, without a sequence and then saved with one running
              self.au.resetToFreshInit(); self.au.editDocument { sequenced(&$0, running: false) }; self.publishDocument() },
            { plainScenes = playTicking().ons
              check(plainScenes[1] == 0 && plainScenes[2] > 0, "two scenes, the second one active: it alone sounds — \(plainScenes)")
              self.au.resetToFreshInit(); self.au.editDocument { sequenced(&$0, running: true) }; savedSeq = self.au.fullState
              self.au.resetToFreshInit(); self.au.fullState = savedSeq },
            { let active = self.au.uiSceneTab().active, got = playTicking()
              check(!self.au.uiSeqOn(), "a session saved with a running sequence opens stopped")
              check(got.landed == 0 && self.au.uiSceneTab().active == active && got.ons == plainScenes, "…loads no scene by itself in eight bars — \(got.ons), \(got.landed) landed; without the sequence \(plainScenes)")
              let was = seqFields(savedSeq), now = seqFields(self.au.fullState)
              check(was == now && was[1].contains("true"), "…and is saved with its SEQ fields as they came — \(now[1]), \(was == now ? "the same" : "\(was) → \(now)")")
              // ── what tells the page's OUT tab a new document from a host parameter: only the first one blanks its labels
              documents = self.au.documentsReplaced; lanePlay?.value = 0; lanePlay?.value = 1 },
            { check(self.au.documentsReplaced == documents, "a host parameter write is no new document")
              self.au.fullState = saved },
            { check(self.au.documentsReplaced == documents + 1, "…and a restored session is one") },
        ]
        func run(_ i: Int) {
            if i == steps.count { fputs("RESTORE CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks\n", stderr); exit(fails == 0 ? 0 : 1) }
            steps[i]()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { run(i + 1) }                   // every step ends with a write whose snapshot is rebuilt on the main queue
        }
        run(0)
    }
}
