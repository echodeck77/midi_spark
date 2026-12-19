//  SeqChecks.swift
//  SEQ ferry 1 (Docs/ferry-seq-engine.md) §7, tests 2, 10–17 as far as they need the REAL audio unit: the scene sequence with NO page. `sh Scripts/fourfold-harness/run.sh --seq`.
//  The host ticks the audio unit's scene clock itself (one tick a window, 10 ms of host time each), so every run is the same run.

import Foundation
import AVFoundation

extension Host {
    func seqChecks() {
        timer?.invalidate()
        au.stopSceneClock()
        var fails = 0, now = 1000.0
        func check(_ ok: Bool, _ what: String) { fputs("SEQ \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
        func pump() { RunLoop.main.run(until: Date().addingTimeInterval(0.0015)) }
        var beat: Double { (sampleTime - baseSample) * tempo / 60 / sr }
        func step(_ n: Int = 1) { for i in 0..<n { now += 0.01; au.sceneClockTick(now: now, enabled: true); if i % 3 == 0 { pump() }; render(480) } }
        func to(_ b: Double) { while beat < b - 1e-9 { step() } }
        func seek(_ b: Double) { baseSample = sampleTime - b * 60 / tempo * sr }
        func sample(_ b: Double) -> Int64 { Int64(baseSample + b * 60 / tempo * sr) }
        /// The lanes (0–3) that sounded a note-on in [from, to) host beats — each scene plays one lane only, so this says which scene sounded.
        func lanes(_ from: Double, _ toBeat: Double) -> Set<Int> {
            let a = sample(from) - 1, b = sample(toBeat) - 1
            return Set(captured.filter { $0.t >= a && $0.t < b && $0.b0 & 0xF0 == 0x90 && $0.b2 > 0 && $0.cable >= 1 }.map { Int($0.cable) - 1 })
        }
        func fresh(bars: Int = 2, playheads: FourfoldScenePlayheads = .restart, boxes build: ((inout FourfoldSeqBoxes) -> Void)? = nil) {
            playing = false; for _ in 0..<8 { render(480) }
            au.seqSetOn(false)
            au.resetToFreshInit()
            au.editDocument { d in
                for k in 0..<4 {
                    var ls = d.euclideousLinesResolved
                    for l in 0..<min(4, ls.count) { ls[l].riffOn = l == k; ls[l].notesOn = false; ls[l].steps = 16; ls[l].pulses = 8 }   // a lane's PLAY (`enabled`) is not a scene field; its riff switch is
                    d.euclideousLines = ls
                    fourfoldCaptureScene(k, in: &d)
                }
                var b = FourfoldSeqBoxes(); for k in 0..<4 { b[k] = FourfoldSeqBox(scene: k, bars: bars) }
                build?(&b)
                d.fourfoldSeqBoxes = b; d.fourfoldScenePlayheads = playheads == .restart ? nil : playheads; d.fourfoldSceneSwitch = nil; d.fourfoldSceneRevert = nil
            }
            publishDocument(); pump()
            au.setScenePaused(false, seq: false)
            seek(0); captured = []; capturing = true
            au.seqSetOn(true)
        }
        let active: () -> Int? = { [unowned self] in self.au.uiSceneTab().active }

        // ── test 10: play from stopped, at bar 0
        fresh()
        step(30)
        check(active() == 0, "stopped at bar 0: box 1's scene is loaded (was scene 4) — active=\(String(describing: active()))")
        playing = true; let t0 = au.sceneLandedToken()
        step(2); check(au.sceneLandedToken() > t0, "play: the box lands in the first window")
        to(8.5)
        check(lanes(0, 8) == [0], "bars 1–2 sound box 1 only — \(lanes(0, 8))")
        check(au.sceneLandedBeatNow == 8, "box 2 lands exactly on bar 3's line — \(au.sceneLandedBeatNow)")
        // ── test 15: four boxes through twice, every load on its line (no page exists in this run)
        var lines: [Double] = [], last = au.sceneLandedToken()
        while beat < 64.5 { step(); if au.sceneLandedToken() != last { last = au.sceneLandedToken(); lines.append(au.sceneLandedBeatNow) } }
        check(lines == [16, 24, 32, 40, 48, 56, 64], "every later box start lands on its line — \(lines)")
        var wrong: [Int] = []
        for bar in stride(from: 0, to: 16, by: 2) { if lanes(Double(bar) * 4, Double(bar + 2) * 4) != [(bar / 2) % 4] { wrong.append(bar) } }
        check(wrong.isEmpty, "two laps: each box sounds its own scene and nothing else — wrong from bars \(wrong)")
        check(au.uiSceneStartBeat() == 64, "RESTART: the lanes count from the box's first bar line — \(au.uiSceneStartBeat())")
        check(au.uiSceneChords().one.from == 64 && au.uiSceneChords().one.column == 0 && au.uiSceneChords().two.anchor == 64, "§4.6: the chords count from the box's first bar line — \(au.uiSceneChords().one)")
        // ── test 11: a seek into the middle of a box
        seek(61 * 4 + 1); let jump = beat; var gap = 0
        let before = au.sceneLandedToken(); while au.sceneLandedToken() == before && gap < 100 { step(); gap += 1 }
        check(gap <= 12, "seek to bar 62: its box lands within \(gap) windows of 10 ms")
        step(10)
        check(active() == 2 && au.uiSceneStartBeat() == 240, "…the right scene (box 3, bars 61–62), counting from bar 61's line — active=\(String(describing: active())) start=\(au.uiSceneStartBeat())")
        check(au.uiSceneChords().one.from == 240 && au.uiSceneChords().one.column == 0, "…and its chords from that line, as if played up to it — \(au.uiSceneChords().one)")
        to(248); check(lanes(jump + Double(gap + 1) * 0.02, 248) == [2], "…sounding box 3 only from then on — \(lanes(jump + Double(gap + 1) * 0.02, 248))")
        // ── test 11: a host loop back to the top
        to(250); seek(0); gap = 0
        let b2 = au.sceneLandedToken(); while au.sceneLandedToken() == b2 && gap < 100 { step(); gap += 1 }
        step(10); check(gap <= 12 && active() == 0 && au.uiSceneStartBeat() == 0, "loop to bar 1: box 1 within \(gap) windows — active=\(String(describing: active()))")
        // ── test 10: play from stopped at bar 37
        playing = false; step(10); seek(37 * 4); step(30)
        check(active() == 2, "stopped at bar 38 (box 3): its scene is loaded — active=\(String(describing: active()))")
        captured = []; playing = true; step(2); to(150)
        check(lanes(148, 150) == [2], "the first beats after play sound that box only — \(lanes(148, 150))")
        check(au.uiSceneStartBeat() == 144, "…counting from the box's first bar line (bar 37) — \(au.uiSceneStartBeat())")
        // ── decision 4: an EDITED scene is left alone while stopped; the box loads on play
        playing = false; step(10); au.editDocument { $0.euclideousKeyRoot = ($0.euclideousKeyRootResolved + 1) % 12 }; step(10)
        seek(0); step(30)
        check(active() == 2, "stopped, edited, host moved to bar 1: the edited scene stays — active=\(String(describing: active()))")
        playing = true; step(4); check(active() == 0, "…and box 1 loads the moment play starts — active=\(String(describing: active()))")
        // ── test 16: no note left on
        to(20); playing = false; step(20); capturing = false
        var open = [Int: Int]()
        for e in captured where e.cable >= 1 { let k = Int(e.cable) << 16 | Int(e.b0 & 0x0F) << 8 | Int(e.b1); if e.b0 & 0xF0 == 0x90 && e.b2 > 0 { open[k, default: 0] += 1 } else if e.b0 & 0xF0 == 0x80 || e.b0 & 0xF0 == 0x90 { open[k, default: 0] -= 1 } }
        check(open.values.allSatisfy { $0 == 0 }, "every note-on has its note-off across the box changes, seeks and stops")

        // ── test 12: NOW selected — boxes still land on their lines; the same scene twice loads twice
        fresh { b in b[1] = FourfoldSeqBox(scene: 0, bars: 2) }
        au.editDocument { $0.fourfoldSceneSwitch = .now }
        playing = true; lines = []; last = au.sceneLandedToken()
        while beat < 16.5 { step(); if au.sceneLandedToken() != last { last = au.sceneLandedToken(); lines.append(au.sceneLandedBeatNow) } }
        check(lines.suffix(2) == [8, 16], "NOW selected, same scene in boxes 1 and 2: it loads again on bar 3's line, and box 3 on bar 5's — \(lines)")
        // ── test 14: a waiting tap on a box's line is dropped; inside a box it lands and counts from the box's first bar
        au.editDocument { $0.fourfoldSceneSwitch = nil }
        to(21); au.sceneTap(1, enabled: true)                                       // BAR, in box 3's last bar (line 24 is box 4's start): the box start wins
        to(24.5); step(10)
        check(active() == 3 && au.sceneLandedBeatNow == 24, "box 4 on its line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(25); au.sceneTap(1, enabled: true)                                       // BAR, in box 4's first bar: lands on bar 8's line, inside the box
        to(28.5); step(10)
        check(active() == 1 && au.sceneLandedBeatNow == 28 && au.uiSceneStartBeat() == 24, "a tap inside a box lands on the next bar line and counts from the BOX's first bar — active=\(String(describing: active())) at \(au.sceneLandedBeatNow) start=\(au.uiSceneStartBeat())")
        check(au.uiSceneChords().one.from == 28 || au.uiSceneChords().one == .zero, "…its chords run on (amendment 2), not from the top — \(au.uiSceneChords().one)")
        to(32.5); step(10)
        check(active() == 0 && au.sceneLandedBeatNow == 32, "the next box start loads its own scene — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        // ── test 17: paused in random / lock mode; not in Compact
        au.setScenePaused(true, seq: true); to(41); step(10)
        check(active() == 0 && au.sceneLandedBeatNow == 32, "random / lock mode: no box lands — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        au.setScenePaused(false, seq: false); to(44.5); step(10)
        check(active() == 0 && au.sceneLandedBeatNow == 44 && au.uiSceneStartBeat() == 40, "on leaving: the walk's box (box 2, bars 11–12, scene 1) on the next bar line, counting from its own first bar — active=\(String(describing: active())) at \(au.sceneLandedBeatNow) start=\(au.uiSceneStartBeat())")
        au.setScenePaused(true, seq: false); to(48.5); step(10)
        check(active() == 2 && au.sceneLandedBeatNow == 48, "Compact: every box lands as normal — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        au.setScenePaused(false, seq: false)
        // ── §4.7: off leaves the scene playing; on while playing starts box 1 on the next bar line
        au.seqSetOn(false); to(57); step(5)
        check(active() == 2 && au.sceneLandedBeatNow == 48, "SEQ off: nothing loads, the scene stays")
        au.seqSetOn(true); to(60.5); step(10)
        check(active() == 0 && au.sceneLandedBeatNow == 60, "SEQ on at bar 15: box 1 on bar 16's line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        // ── CARRY: the chords run on at a box start
        fresh(playheads: .carry); playing = true; to(8.5); step(10)
        check(active() == 1 && au.sceneLandedBeatNow == 8, "CARRY: box 2 on its line")
        check(au.uiSceneStartBeat() == 0, "CARRY: the lanes keep their count — \(au.uiSceneStartBeat())")
        check(au.uiSceneChords().one.anchor != 8 && au.uiSceneChords().two.anchor != 8, "CARRY: the chords run on, not from the top at the box's line — \(au.uiSceneChords().one)")
        // ── test 2: REVERT with no page
        fresh { b in b = FourfoldSeqBoxes() }; au.seqSetOn(false)
        au.editDocument { $0.fourfoldSceneRevert = 1 }
        playing = true; to(1); au.editDocument { $0.euclideousKeyRoot = ($0.euclideousKeyRootResolved + 1) % 12 }; pump()
        check(au.uiSceneEdited(), "an edit to a scene field shows as edited")
        to(4.5); step(10); check(!au.uiSceneEdited() && au.sceneLandedBeatNow == 4, "REVERT with no page: taken back on the bar line — at \(au.sceneLandedBeatNow)")
        au.sceneTap(1, enabled: true); to(8.5); step(10)
        check(active() == 1 && au.sceneLandedBeatNow == 8, "a waiting BAR tap with no page: lands on the line — active=\(String(describing: active()))")
        // ── review 2026-12-18: a tap that comes late never takes a box's line; a stopped tap stands until play; 200 box changes
        fresh(); playing = true
        to(8 - 0.09 * tempo / 60); au.sceneTap(3, enabled: true)                    // 90 ms before box 2's line, after the box start is prepared
        to(8.5); step(10)
        check(active() == 1 && au.sceneLandedBeatNow == 8, "a BAR tap 90 ms before a box line: the box lands on its line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(13); step(5)
        check(active() == 1 && au.sceneLandedBeatNow == 8 && au.sceneQueued == nil, "…and the tap is dropped — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(16 - 0.03 * tempo / 60); au.sceneTap(3, enabled: true)                   // 30 ms before box 3's line: inside the margin, the tap's own line is the next bar
        to(16.5); step(10)
        check(active() == 2 && au.sceneLandedBeatNow == 16, "a BAR tap 30 ms before a box line: the box still lands on its line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(20.5); step(10)
        check(active() == 3 && au.sceneLandedBeatNow == 20 && au.uiSceneStartBeat() == 16, "…and the tap lands a bar on, inside the box — active=\(String(describing: active())) at \(au.sceneLandedBeatNow) start=\(au.uiSceneStartBeat())")
        to(25); au.sceneTap(1, enabled: true); to(26); playing = false; step(10)     // box 4 began on bar 7's line; a tap waits for bar 8's, then the transport stops: it loads now and nothing is left over
        check(active() == 1 && au.sceneQueued == nil, "stop under a waiting tap with SEQ on: it loads at the stop — active=\(String(describing: active()))")
        au.sceneTap(2, enabled: true); step(15)
        check(active() == 2, "a scene tapped while stopped stands — active=\(String(describing: active()))")
        playing = true; step(6)
        check(active() == 3 && au.sceneQueued == nil, "…until play, when the box at the host's position (box 4) takes over — active=\(String(describing: active()))")
        to(32.5); step(10)
        check(active() == 0 && au.sceneLandedBeatNow == 32, "…and the next box follows on its line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        fresh(bars: 1); step(10); playing = true; step(6); lines = []; last = au.sceneLandedToken()
        while beat < 800.5 { step(); if au.sceneLandedToken() != last { last = au.sceneLandedToken(); lines.append(au.sceneLandedBeatNow) } }
        check(lines == (1...200).map { Double($0) * 4 }, "200 one-bar boxes: every one lands on its own line — \(lines.count) landings, first off the line: \(String(describing: zip(lines, (1...200).map { Double($0) * 4 }).first { $0 != $1 }))")
        // ── SEQ ferry 2 §2.2: the waiting jump; test 5: an edit while running
        fresh(); step(10); playing = true; step(6)
        to(1); au.seqJumpTap(2); step(2)
        check(au.uiSeqTab().jump == 2, "a jump waits — \(String(describing: au.uiSeqTab().jump))")
        to(4.5); step(10)
        check(active() == 2 && au.sceneLandedBeatNow == 4 && au.uiSeqTab().jump == nil && au.uiSeqTab().playing?.box == 2, "…and box 3 lands on the next bar line; the walk is in it — active=\(String(describing: active())) at \(au.sceneLandedBeatNow) playing=\(String(describing: au.uiSeqTab().playing))")
        check(au.uiSceneStartBeat() == 4, "…counting from that line — \(au.uiSceneStartBeat())")
        to(12.5); step(10)
        check(active() == 3 && au.sceneLandedBeatNow == 12, "the walk goes on from the jump: box 4 two bars later — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(13); au.seqJumpTap(0); step(2); au.seqJumpTap(0); to(16.5); step(10)
        check(active() == 3 && au.sceneLandedBeatNow == 12, "a second tap cancels: nothing lands on bar 5's line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(21); au.seqJumpTap(2); step(2); playing = false; step(10); playing = true; step(6)
        check(au.uiSeqTab().jump == nil, "a stop cancels a waiting jump")
        to(25); au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[0] = FourfoldSeqBox(scene: 0, bars: 8); $0.fourfoldSeqBoxes = b }; step(3)   // test 5: an earlier box's bars change while a later one plays
        let nowBox = au.uiSeqTab().playing
        to(Double(nowBox?.endBar ?? 0) * 4 - 0.5); step(2)
        check(au.uiSeqTab().playing?.box == nowBox?.box && au.uiSeqTab().playing?.startBar == nowBox?.startBar, "an earlier box's bars changed: the playing box plays to its own end — \(String(describing: nowBox)) → \(String(describing: au.uiSeqTab().playing))")
        // ── SEQ ferry 2 §3: the picker's previews on the real audio unit (tests 6, 7, 9, 10)
        let fieldsNow: () -> FourfoldSceneFields = { [unowned self] in FourfoldSceneFields(document: self.au.uiSceneDocument()) }
        fresh { b in b = FourfoldSeqBoxes() }; au.seqSetOn(false)                    // SEQ off; scene 4 is active (the last captured)
        au.editDocument { $0.euclideousKeyRoot = ($0.euclideousKeyRootResolved + 1) % 12 }; pump()   // …and edited
        _ = au.takeSceneLog()
        let keptFields = fieldsNow()
        let savedIsKept: () -> Bool = { [unowned self] in let d = self.au.savedDocumentValue; return FourfoldSceneFields(document: d) == keptFields && d.fourfoldActiveScene == 3 && fourfoldSceneEdited(document: d) }
        check(active() == 3 && au.uiSceneEdited(), "before the picker: scene 4, edited")
        au.pickerSetOpen(now: now); au.previewTap(0, enabled: true); step(2)
        check(active() == 0 && au.uiSeqTab().preview == 0 && au.uiSeqTab().picker, "stopped: a preview loads at once — active=\(String(describing: active()))")
        check(savedIsKept(), "test 9: a save during the preview holds what was there before it")
        if let data = au.fullState?["com.paulbarrett.fourfold.document"] as? Data, let doc = try? JSONDecoder().decode(PluginState.self, from: data) {
            check(FourfoldSceneFields(document: doc) == keptFields && doc.fourfoldActiveScene == 3, "…and so does the host's own state")
        } else { check(false, "the host state could be read") }
        au.pickerKeepAlive(now: now); au.previewTap(1, enabled: true); step(2)
        au.editDocument { var ls = $0.euclideousLinesResolved; ls[2].pulses = 3; $0.euclideousLines = ls }; pump()   // an edit made during the preview
        au.pickerKeepAlive(now: now); au.previewLeave(enabled: true); step(2)
        check(active() == 3 && fieldsNow() == keptFields && au.uiSceneEdited() && !au.previewActive, "test 6 (stopped): leaving restores every scene field, the active scene and the edited state")
        check(au.takeSceneLog().allSatisfy { $0.kind == .preview || $0.kind == .restore }, "…with no undo step and no rewrite logged")
        playing = true; step(6); to(1); au.pickerSetOpen(now: now); au.previewTap(0, enabled: true)
        while beat < 4.5 { au.pickerKeepAlive(now: now); step() }
        check(active() == 0 && au.sceneLandedBeatNow == 4, "playing, BAR: the preview lands on the next bar line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(5); au.previewLeave(enabled: true); step(3)
        check(au.previewActive && savedIsKept(), "the copy is on its way back: a save still holds it")
        to(8.5); step(10)
        check(active() == 3 && au.sceneLandedBeatNow == 8 && fieldsNow() == keptFields && au.uiSceneEdited() && !au.previewActive, "test 6 (playing): the copy lands back on the next bar line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(9); au.pickerSetOpen(now: now); au.previewTap(1, enabled: true); to(12.5); step(40); step(80)   // the page says nothing for over a second
        to(16.5); step(10)
        check(active() == 3 && fieldsNow() == keptFields && !au.uiSeqTab().picker && !au.previewActive, "test 10: a page that goes without a word leaves the picker — active=\(String(describing: active()))")
        check(au.takeSceneLog().allSatisfy { $0.kind == .preview || $0.kind == .restore }, "…and none of it is an undo step")
        // test 7: SEQ running
        fresh(); step(10); playing = true; step(6)
        to(5); au.pickerSetOpen(now: now); au.previewTap(3, enabled: true)
        while beat < 12.5 { au.pickerKeepAlive(now: now); step() }
        check(active() == 3 && au.sceneLandedBeatNow == 8, "test 7: with a preview showing no box start lands (bar 3's and bar 4's lines pass) — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(13); au.previewLeave(enabled: true); step(3)
        check(au.previewActive, "SEQ running: the copy is kept until the sequence's box is in")
        to(16.5); step(10)
        check(!au.previewActive, "…and discarded once it is")
        check(active() == 2 && au.sceneLandedBeatNow == 16 && au.uiSceneStartBeat() == 16, "…and the walk's box loads on the next bar line — active=\(String(describing: active())) at \(au.sceneLandedBeatNow) start=\(au.uiSceneStartBeat())")
        // test 10: a preset or session load during a preview
        to(17); au.pickerSetOpen(now: now); au.previewTap(0, enabled: true); step(3)
        au.resetToFreshInit(); pump(); step(3)
        check(!au.previewActive && !au.uiSeqTab().picker && au.savedDocumentValue == au.uiSceneDocument(), "a whole-document load during a preview: the picker closes and nothing of the copy is left")
        // ── review 2026-12-19: a landing written down before the clock has crossed its line (the page settles early; a 2048-frame buffer) must not bring the old box back
        fresh(); step(10); playing = true; step(6)
        lines = []; last = au.sceneLandedToken()
        var landedScenes: [Int] = []
        while beat < 40.5 {
            now += 0.0427; au.sceneSettle(enabled: true); au.sceneClockTick(now: now, enabled: true); pump(); render(2048)
            if au.sceneLandedToken() != last { last = au.sceneLandedToken(); lines.append((au.sceneLandedBeatNow * 100).rounded() / 100) }
        }
        step(6)
        check(lines == [8, 16, 24, 32, 40], "2048-frame buffers, landings written down early: each box start lands once, on its line — \(lines)")
        to(41); au.seqJumpTap(0)
        lines = []; last = au.sceneLandedToken()
        while beat < 47.5 {
            now += 0.0427; au.sceneSettle(enabled: true); au.sceneClockTick(now: now, enabled: true); pump(); render(2048)
            if au.sceneLandedToken() != last { last = au.sceneLandedToken(); lines.append((au.sceneLandedBeatNow * 100).rounded() / 100); landedScenes.append(active() ?? -1) }
        }
        step(6)
        check(lines == [44] && active() == 0, "…and a jump lands once, on its line, and stays — \(lines) active=\(String(describing: active()))")
        func preview(_ slot: Int, until b: Double) { au.pickerSetOpen(now: now); au.previewTap(slot, enabled: true); while beat < b { au.pickerKeepAlive(now: now); step() } }
        // a cancel inside the margin is too late; a cleared box drops its jump
        fresh(); step(10); playing = true; step(6)
        to(1); au.seqJumpTap(2); to(4 - 0.03 * tempo / 60); au.seqJumpTap(2)
        to(4.5); step(10)
        check(active() == 2 && au.sceneLandedBeatNow == 4 && au.uiSeqTab().playing?.box == 2, "a cancel 30 ms before a jump's line is too late: it lands once and the walk follows — active=\(String(describing: active())) at \(au.sceneLandedBeatNow)")
        to(9); au.seqJumpTap(0); step(2); au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[0] = nil; $0.fourfoldSeqBoxes = b }; step(3)
        check(au.uiSeqTab().jump == nil, "the waiting jump's box is cleared: the jump is dropped")
        // SEQ on with nothing playable: leaving a preview brings the copy back (it was discarded, and the preview stayed for good)
        fresh { b in b = FourfoldSeqBoxes() }; step(10); playing = true; step(6)
        var kept = fieldsNow(), keptActive = active()
        to(1); preview(0, until: 4.5)
        check(active() == 0, "SEQ on, no playable box: the preview lands")
        to(5); au.previewLeave(enabled: true); to(8.5); step(10)
        check(active() == keptActive && fieldsNow() == kept && !au.previewActive, "…and leaving brings the copy back — active=\(String(describing: active()))")
        // SEQ on and playable: the copy is kept until the box is in, so a save — or a stop — before then still has it
        fresh(); step(10); playing = true; step(6)
        kept = fieldsNow(); keptActive = active()
        to(1); preview(3, until: 4.5)
        to(5); au.previewLeave(enabled: true); step(2)
        check(au.previewActive && FourfoldSceneFields(document: au.savedDocumentValue) == kept && au.savedDocumentValue.fourfoldActiveScene == keptActive, "SEQ on: in the bar before the sequence's box lands, a save still holds the copy")
        playing = false; step(6)
        check(active() == keptActive && fieldsNow() == kept && !au.previewActive, "…and a stop before then brings the copy back — active=\(String(describing: active()))")
        // a real tap while the copy is on its way back: the copy comes back first, so the load's undo step is what was there before the preview
        fresh { b in b = FourfoldSeqBoxes() }; au.seqSetOn(false); step(10); playing = true; step(6)
        keptActive = active()
        to(1); preview(0, until: 4.5)
        _ = au.takeSceneLog()
        to(5); au.previewLeave(enabled: true); step(2); au.sceneTap(1, enabled: true)
        to(8.5); step(10)
        let tapLog = au.takeSceneLog()
        check(active() == 1 && !au.previewActive && tapLog.map { $0.kind } == [.restore, .load] && tapLog.last?.before?.active == keptActive, "a tap while the copy is on its way back: logged as the copy's return, then a load from it — \(tapLog.map { $0.kind }) before=\(String(describing: tapLog.last?.before?.active))")
        to(9); preview(0, until: 12.5)
        to(13); au.previewLeave(enabled: true); step(2); au.sceneTap(2, enabled: true); step(2); au.sceneTap(2, enabled: true)
        to(20.5); step(10)
        check(active() == 1 && !au.previewActive, "…and a tap that is called off: the copy still comes back — active=\(String(describing: active()))")
        to(21); preview(0, until: 24.5)
        au.previewAbort(enabled: true); step(1)
        check(active() == 1 && !au.previewActive && !au.uiSeqTab().picker, "a preset load coming during a preview: the copy is back at once — active=\(String(describing: active()))")
        playing = false; step(20); capturing = false
        open = [:]
        for e in captured where e.cable >= 1 { let k = Int(e.cable) << 16 | Int(e.b0 & 0x0F) << 8 | Int(e.b1); if e.b0 & 0xF0 == 0x90 && e.b2 > 0 { open[k, default: 0] += 1 } else if e.b0 & 0xF0 == 0x80 || e.b0 & 0xF0 == 0x90 { open[k, default: 0] -= 1 } }
        check(open.values.allSatisfy { $0 == 0 }, "…and no note is left on after 200 box changes")
        fputs("SEQ CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))")\n", stderr)
        exit(fails == 0 ? 0 : 1)
    }
}
