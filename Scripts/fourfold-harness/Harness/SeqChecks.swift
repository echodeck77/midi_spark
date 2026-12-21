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
        /// Review 2026-12-20: the notes left on in what has been captured so far (each section ends stopped, so every note must be closed by then).
        func leftOn() -> Int {
            var o = [Int: Int]()
            for e in captured where e.cable >= 1 { let k = Int(e.cable) << 16 | Int(e.b0 & 0x0F) << 8 | Int(e.b1); if e.b0 & 0xF0 == 0x90 && e.b2 > 0 { o[k, default: 0] += 1 } else if e.b0 & 0xF0 == 0x80 || e.b0 & 0xF0 == 0x90 { o[k, default: 0] -= 1 } }
            return o.values.filter { $0 != 0 }.count
        }
        var sectionsLeftOn = 0, sections = 0
        func fresh(bars: Int = 2, playheads: FourfoldScenePlayheads = .restart, boxes build: ((inout FourfoldSeqBoxes) -> Void)? = nil) {
            playing = false; for _ in 0..<8 { render(480) }
            if capturing { sectionsLeftOn += leftOn(); sections += 1 }                        // `captured` is emptied below: each section is counted before it goes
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
        // ── SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §8, on the real audio unit ─────────────────────────────────────────────────────────────
        func landings(until b: Double) -> [Double] { var out: [Double] = [], seen = au.sceneLandedToken(); while beat < b { step(); if au.sceneLandedToken() != seen { seen = au.sceneLandedToken(); out.append(au.sceneLandedBeatNow) } }; return out }
        let row: () -> FourfoldSeqWalk.Position? = { [unowned self] in self.au.uiSeqTab().playing }
        // test 2: HOLD — the playing row loads again at each of its ends; released mid-pass it finishes and its next plays on that line
        fresh(); step(10); playing = true; step(6)
        to(1); au.seqSetHold(true)
        var got = landings(until: 24.5)
        check(got == [8, 16, 24] && active() == 0 && row()?.box == 0 && row()?.startBar == 6, "HOLD: row 1 loads again at each of its ends — \(got) row=\(String(describing: row()))")
        check(lanes(0, 24) == [0], "…and no other row plays — \(lanes(0, 24))")
        to(25); au.seqSetHold(false); got = landings(until: 40.5)
        check(got == [32, 40] && active() == 2 && lanes(24, 32) == [0] && lanes(32, 40) == [1], "released mid-pass: the row finishes, and its next plays on that line — \(got)")
        // test 3: skip — the next row on the next bar line, and HOLD is off afterwards
        to(41); au.seqSetHold(true); step(2); au.seqSkip(); step(2)
        check(!au.uiSeqHold() && au.uiSeqTab().jump == 3, "skip: a jump to the next row waits, and HOLD is off — hold=\(au.uiSeqHold()) jump=\(String(describing: au.uiSeqTab().jump))")
        got = landings(until: 44.5)
        check(got == [44] && active() == 3 && row()?.box == 3, "…landing on the next bar line — \(got)")
        got = landings(until: 52.5)
        check(got == [52] && active() == 0, "…and the walk goes on from it (HOLD stayed off) — \(got)")
        fresh { b in b[0] = FourfoldSeqBox(scene: 0, bars: 2, next: 0) }; step(10); playing = true; step(6)
        to(5); au.seqSkip(); got = landings(until: 8.5)
        check(got == [8] && active() == 1, "skip from a LOOP row: the following row — \(got) active=\(String(describing: active()))")
        // test 4: END — a pad tapped on bar 2 of an 8-bar row lands at that row's end
        fresh { b in b[0] = FourfoldSeqBox(scene: 0, bars: 8); b[2] = FourfoldSeqBox(scene: 2, bars: 8) }; au.seqSetJumpWhen(.end); step(10); playing = true; step(6)
        to(5); au.seqJumpTap(2); step(2)
        check(au.uiSeqTab().jump == 2 && au.uiSeqTab().jumpWhen == .end, "END: the jump waits — \(String(describing: au.uiSeqTab().jump))")
        got = landings(until: 32.5)
        check(got == [32] && active() == 2 && row()?.startBar == 8, "…and lands at the row's end (bar 9), not on bar 3 — \(got)")
        to(33); au.seqJumpTap(1); step(2)
        au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[2]?.bars = 4; $0.fourfoldSeqBoxes = b }
        got = landings(until: 48.5)
        check(got == [48] && active() == 1, "the playing row shortened while an END jump waits: its line moves with the row's end — \(got)")
        to(49); au.seqSetHold(true); got = landings(until: 56.5)
        to(57); au.seqJumpTap(3); let passes = got; got = landings(until: 64.5)
        check(passes == [56] && got == [64] && active() == 3 && au.uiSeqHold(), "END with HOLD on: the jump lands at the end of the current pass — \(passes) then \(got)")
        got = landings(until: 72.5)
        check(got == [72] && active() == 3 && row()?.startBar == 18, "…and HOLD then holds the row jumped to — \(got)")
        au.seqSetHold(false); au.seqSetJumpWhen(.bar)
        // test 5: a tap on the playing pad restarts that row on its line; jumps do nothing with the host stopped
        fresh(bars: 4); step(10); playing = true; step(6)
        to(5); au.seqJumpTap(0); got = landings(until: 8.5)
        check(got == [8] && row()?.box == 0 && row()?.startBar == 2, "a tap on the playing pad: the row starts again on the next bar line — \(got) row=\(String(describing: row()))")
        got = landings(until: 24.5)
        check(got == [24] && active() == 1, "…and plays its full length from there — \(got)")
        playing = false; step(10); au.seqSetHold(true); au.seqJumpTap(2); au.seqSkip(); au.seqPlayFrom(2, enabled: true); step(2)
        check(au.uiSeqHold() && au.uiSeqOn(), "host stopped: skip does nothing — HOLD is still on")
        au.seqSetHold(false); au.seqSetOn(false); step(2); au.seqJumpTap(2); au.seqPlayFrom(2, enabled: true); step(2)
        check(!au.uiSeqOn(), "host stopped, SEQ off (D9): a pad and play from here do not turn the sequence on")
        au.seqSetOn(true); playing = true; step(6); got = landings(until: ((beat / 4).rounded(.down) + 1) * 4 + 0.5)
        check(au.uiSeqTab().jump == nil && row() != nil && active() == row()?.scene, "…and on play the walk's own row plays: no jump was left waiting — row=\(String(describing: row()))")
        playing = false; step(10)
        // test 9: play from here — SEQ comes on and the walk starts from that row on the next bar line
        au.seqSetOn(false); playing = true; step(6)
        var from = beat; au.seqPlayFrom(2, enabled: true); step(2)
        var line = ((from / 4).rounded(.down) + 1) * 4
        got = landings(until: line + 0.5)
        check(au.uiSeqOn() && got == [line] && active() == 2 && row()?.box == 2, "play from here with SEQ off: SEQ is on and row 3 starts on the next bar line — \(got) want \(line)")
        au.seqSetOn(false); to(line + 1); from = beat; au.seqJumpTap(1); line = ((from / 4).rounded(.down) + 1) * 4
        got = landings(until: line + 0.5)
        check(au.uiSeqOn() && got == [line] && active() == 1 && row()?.box == 1, "a pad with SEQ off: SEQ is on from that row — \(got) want \(line)")
        to(line + 1); from = beat; au.seqPlayFrom(3, enabled: true); line = ((from / 4).rounded(.down) + 1) * 4
        got = landings(until: line + 0.5)
        check(got == [line] && active() == 3 && row()?.box == 3, "play from here with SEQ on: always the next bar line — \(got) want \(line)")
        // test 10: started by hand over uncaptured edits — the first load is one undo step (with the switch off inside it); the next row change is none
        au.seqSetOn(false); step(2); au.editDocument { $0.euclideousKeyRoot = ($0.euclideousKeyRootResolved + 1) % 12 }; step(10)
        _ = au.takeSceneLog(); from = beat
        au.seqSetOn(true); line = ((from / 4).rounded(.down) + 1) * 4
        got = landings(until: line + 0.5)
        var v2log = au.takeSceneLog()
        check(got == [line] && v2log.map { $0.kind } == [.load] && v2log.first?.before?.seqSwitch == false, "run on over uncaptured edits: the first load is one undo step that also turns the switch off — \(v2log.map { $0.kind }) switch=\(String(describing: v2log.first?.before?.seqSwitch))")
        got = landings(until: line + 16.5); v2log = au.takeSceneLog()
        check(got == [line + 16] && v2log.map { $0.kind } == [.seq], "…and the next row change is none — \(v2log.map { $0.kind })")
        // test 8: insert and remove while playing — the playing row carries on to its own end, a waiting jump moves with its row
        fresh(); step(10); playing = true; step(6)
        to(9)
        let rowsBefore = au.uiSeqBoxes()
        au.seqMove(.insert(0), to: fourfoldSeqMoved(rowsBefore, by: .insert(0))!, enabled: true); step(2)
        check(row()?.box == 2 && row()?.startBar == 2 && row()?.scene == 1, "insert above the playing row: it is the same row, one place down — \(String(describing: row()))")
        got = landings(until: 16.5)
        check(got == [16] && active() == 2 && row()?.box == 3, "…and it plays to its own end, then the row after it — \(got)")
        to(17); au.seqMove(.remove(0), to: rowsBefore, enabled: true); step(2)
        check(row()?.box == 2 && row()?.startBar == 4, "undoing the insert moves the playing row back with its rows — \(String(describing: row()))")
        got = landings(until: 24.5)
        check(got == [24] && active() == 3, "…still to its own end — \(got)")
        to(25); au.seqMove(.remove(3), to: fourfoldSeqMoved(au.uiSeqBoxes(), by: .remove(3))!, enabled: true); got = landings(until: 28.5)
        check(got == [28] && active() == 0, "the playing row removed: the row in its place (here row 1, round the end) starts on the next bar line — \(got) active=\(String(describing: active()))")
        to(29); au.seqJumpTap(2); step(1); au.seqMove(.insert(0), to: fourfoldSeqMoved(au.uiSeqBoxes(), by: .insert(0))!, enabled: true); step(1)
        check(au.uiSeqTab().jump == 3, "a waiting jump moves with its row — \(String(describing: au.uiSeqTab().jump))")
        got = landings(until: 32.5)
        check(got == [32] && active() == 2 && row()?.box == 3, "…and lands on it — \(got)")
        // ── SEQ v2 §1.8: takes (tests 12–16), with no page ────────────────────────────────────────────────────────────────────────────────────
        let rec: () -> FourfoldSeqRecState? = { [unowned self] in self.au.uiSeqTab().rec }
        func rowsOf(_ b: FourfoldSeqBoxes) -> [[Int]] { (0..<16).compactMap { i in b[i].map { [$0.scene, $0.bars] } } }
        fresh { b in b = FourfoldSeqBoxes() }; au.seqSetOn(false); au.editDocument { $0.fourfoldSceneSwitch = .now }; step(4)
        au.sceneTap(1, enabled: true); step(4); _ = au.takeSceneLog()                 // stopped: scene 2 is active, unedited
        playing = true; step(6); to(22)
        au.seqRecArm(enabled: true); step(2)
        check(rec() != nil && rec()?.started == false && au.sceneQueued == 1 && !au.uiSeqTab().on, "test 12: armed at bar 5.5 — the scene playing waits to start again; nothing has changed yet")
        got = landings(until: 24.5)
        check(got == [24] && active() == 1 && rec()?.started == true && rec()?.writing == 0 && rec()?.startBar == 6, "…on bar 6's line it lands again and is row 1 — \(got) \(String(describing: rec()))")
        check(au.uiSceneStartBeat() == 24 && au.uiSceneChords().one.from == 24 && au.uiSceneChords().one.column == 0, "…starting as a row does: the lanes and the chords count from that line — start=\(au.uiSceneStartBeat()) chords=\(au.uiSceneChords().one)")
        v2log = au.takeSceneLog()
        check(v2log.map { $0.kind } == [.rec], "…and it is no undo step — \(v2log.map { $0.kind })")
        to(29); au.sceneTap(2, enabled: true); got = landings(until: 32.5)
        check(got == [32] && active() == 2 && au.uiSceneStartBeat() == 32 && au.uiSceneChords().one.from == 32 && au.uiSceneChords().one.column == 0, "test 15: NOW selected, armed — a tap lands on the bar line and starts as a row does — \(got) start=\(au.uiSceneStartBeat())")
        to(41); au.sceneTap(2, enabled: true); got = landings(until: 44.5)
        check(got == [44] && rowsOf(rec()?.rows ?? FourfoldSeqBoxes()) == [[1, 2], [2, 3], [2, 1]] && rec()?.writing == 2, "test 14: a repeat tap of the playing scene starts a new row — \(rowsOf(rec()?.rows ?? FourfoldSeqBoxes()))")
        v2log = au.takeSceneLog()
        check(v2log.map { $0.kind } == [.load, .load] && (au.uiSeqBoxes().isEmpty), "each tapped scene is still one undo step, and the saved sequence is untouched while the take runs — \(v2log.map { $0.kind })")
        to(51); au.seqRecToggle(enabled: true); step(1)
        v2log = au.takeSceneLog()
        check(rec() == nil && au.uiSeqOn() && rowsOf(au.uiSeqBoxes()) == [[1, 2], [2, 3], [2, 2]], "REC again at bar 12.75: the take is written, the last row to the end of its bar, and SEQ is on — \(rowsOf(au.uiSeqBoxes()))")
        check(v2log.map { $0.kind } == [.take] && v2log.first?.before?.boxesOnly == true && v2log.first?.before?.seqSwitch == false && (v2log.first?.before?.seqBoxes ?? FourfoldSeqBoxes()).isEmpty,
              "test 13: …as ONE undo step that restores the sequence and the switch as they were — \(v2log.map { $0.kind })")
        got = landings(until: 52.5)
        check(got == [52] && active() == 1 && row()?.box == 0 && row()?.startBar == 13, "…and it is heard back from row 1 on the next bar line — \(got) row=\(String(describing: row()))")
        got = landings(until: 80.5)
        check(got == [60, 72, 80] && active() == 1, "…with every row the length it was played — \(got)")
        v2log = au.takeSceneLog()
        check(v2log.first?.kind == .load && v2log.first?.before?.seqSwitch == false && v2log.dropFirst().allSatisfy { $0.kind == .seq }, "§1.6 applies: the first load of the playback is one undo step — \(v2log.map { $0.kind })")
        // test 13: arm and disarm inside one bar — nothing changes, and nothing is loaded
        let takeRows = au.uiSeqBoxes()
        to(81); au.seqRecArm(enabled: true); step(2); au.seqRecToggle(enabled: true); step(2)
        check(au.uiSeqBoxes() == takeRows && au.uiSeqOn() && au.takeSceneLog().isEmpty && au.sceneQueued == nil && rec() == nil, "armed and disarmed inside one bar: the sequence, the switch and the history are as they were")
        got = landings(until: 88.5)
        check(got == [88], "…and the sequence carries on: its next row on its own line — \(got)")
        to(89); au.seqRecArm(enabled: true); step(2)
        check(!au.uiSeqTab().on && au.uiSeqOn(), "armed with SEQ on: run reads off, and the saved switch stays on")
        got = landings(until: 92.5)
        check(got == [92] && rec()?.started == true, "armed over a line: the take starts — \(got)")
        to(93); au.seqRecToggle(enabled: true); step(2)                               // two bars before the walk's row ends (bar 25): what lands next is the sequence taking over, not the row's own end
        check(au.uiSeqBoxes() == takeRows && au.uiSeqOn() && !au.takeSceneLog().contains { $0.kind == .take } && rec() == nil, "D14: disarmed with no tapped scene — nothing changes")
        got = landings(until: 100.5)
        check(got == [96, 100] && row()?.box == 2, "…and the sequence takes over again on the NEXT bar line, inside its row, then goes on at the row's end — \(got)")
        // test 16: a stop, a seek and modes end the take; a session load discards it
        to(101); au.seqRecArm(enabled: true); got = landings(until: 104.5)
        to(105); au.sceneTap(3, enabled: true); got += landings(until: 108.5)
        to(110); playing = false; step(4)
        check(got == [104, 108] && rec() == nil && au.uiSeqOn() && rowsOf(au.uiSeqBoxes()).count == 2 && rowsOf(au.uiSeqBoxes()).last == [3, 1], "a stop ends the take, writes it and disarms — \(got) \(rowsOf(au.uiSeqBoxes()))")
        seek(0); step(10); au.seqRecArm(enabled: true); step(10)
        check(rec() != nil && rec()?.started == false, "armed while stopped: it waits")
        _ = au.takeSceneLog(); playing = true; got = landings(until: 4.5)
        check(got == [4] && rec()?.started == true && rec()?.startBar == 1, "…and the take starts on the first bar line after play — \(got)")
        to(5); au.sceneTap(0, enabled: true); got = landings(until: 8.5)
        to(9); seek(40); step(4)
        check(rec() == nil && rowsOf(au.uiSeqBoxes()).last == [0, 1] && au.takeSceneLog().contains { $0.kind == .take }, "D11: a seek ends the take and writes it — \(rowsOf(au.uiSeqBoxes()))")
        step(20); let seekRows = au.uiSeqBoxes()
        au.seqRecArm(enabled: true); from = beat; line = ((from / 4).rounded(.down) + 1) * 4
        got = landings(until: line + 0.5); au.sceneTap(2, enabled: true); got = landings(until: line + 4.5)
        au.setScenePaused(true, seq: true); step(2)
        check(rec() == nil && au.uiSeqBoxes() != seekRows && rowsOf(au.uiSeqBoxes()).last?.first == 2, "D10: random or lock mode ends the take and writes it — \(rowsOf(au.uiSeqBoxes()))")
        au.setScenePaused(false, seq: false); step(2)
        au.seqRecArm(enabled: true); from = beat; line = ((from / 4).rounded(.down) + 1) * 4
        got = landings(until: line + 0.5); au.sceneTap(1, enabled: true); got = landings(until: line + 4.5)
        check(rec()?.started == true, "armed again, with a tapped scene in the take")
        playing = false; for _ in 0..<8 { render(480) }; au.resetToFreshInit(); publishDocument(); pump(); step(2)
        check(rec() == nil && au.uiSeqBoxes().isEmpty && !au.uiSeqOn(), "a session load discards the take: nothing of it is written into what loads")
        // Review 2026-12-20 — a take ended by a stop: it is written, and the scene sounding STANDS (the host is where it stopped: by the rows that is row 1, another scene — it loads at play, not under a stopped host)
        fresh { b in b = FourfoldSeqBoxes() }; au.seqSetOn(false); step(4); playing = true; step(6)
        to(1); au.seqRecArm(enabled: true); got = landings(until: 4.5)
        to(5); au.sceneTap(0, enabled: true); got += landings(until: 8.5); _ = au.takeSceneLog()
        to(14); playing = false; step(40)
        v2log = au.takeSceneLog()
        check(got == [4, 8] && rec() == nil && au.uiSeqOn() && rowsOf(au.uiSeqBoxes()) == [[3, 1], [0, 2]] && active() == 0 && v2log.map { $0.kind } == [.take],
              "a take ended by a stop: written, and the scene sounding stands — rows=\(rowsOf(au.uiSeqBoxes())) active=\(String(describing: active())) log=\(v2log.map { $0.kind })")
        // Review 2026-12-20 — arming releases HOLD (it cannot be released while armed, and it would pin the take's playback to row 1)
        fresh(bars: 4); step(10); playing = true; step(6)
        to(1); au.seqSetHold(true); step(2); au.seqRecArm(enabled: true); step(2)
        check(rec() != nil && !au.uiSeqHold(), "arming REC releases HOLD")
        to(5); au.sceneTap(1, enabled: true); got = landings(until: 8.5); to(13); au.sceneTap(2, enabled: true); got = landings(until: 16.5)
        to(17); au.seqRecToggle(enabled: true); got = landings(until: 36.5)
        check(got == [20, 24, 32, 36] && row()?.box == 0, "…so the take plays back through its rows, and round again — \(got) rows=\(rowsOf(au.uiSeqBoxes()))")
        // Review 2026-12-20 — undoing a take before its first row has loaded: the "started by hand" latch goes with it, so the old sequence's next row start is NOT an undo step (it was one, with the
        // switch off inside it — and recording it wiped the redo of the take)
        to(37); au.seqRecArm(enabled: true); got = landings(until: 40.5)
        to(41); au.sceneTap(3, enabled: true); got += landings(until: 44.5); _ = au.takeSceneLog()
        to(45); au.seqRecToggle(enabled: true); step(1)
        var takeStep = au.takeSceneLog().first { $0.kind == .take }?.before
        au.seqHistoryApplied(); if let st = takeStep { au.editDocument { st.apply(to: &$0) } }   // as the page's Undo does
        got += landings(until: 48.5); v2log = au.takeSceneLog()
        check(takeStep != nil && au.uiSeqOn() && got == [40, 44, 48] && active() == 0 && v2log.map { $0.kind } == [.seq], "a take undone inside the bar: the old rows start with no undo step of their own — \(got) \(v2log.map { $0.kind })")
        takeStep = nil
        // Review 2026-12-20 — BUILD with the switch already on (no rows): a hand start all the same (§1.6), so the first load over uncaptured edits is one undo step
        fresh { b in b = FourfoldSeqBoxes() }; step(10); playing = true; step(6)
        to(1); au.editDocument { $0.euclideousKeyRoot = ($0.euclideousKeyRootResolved + 1) % 12 }; step(10); _ = au.takeSceneLog()
        au.editDocument { $0.fourfoldSeqBoxes = fourfoldSeqTestBoxes(filled: $0.fourfoldSeqFilled) }; au.seqSetOn(true); au.seqHandStarted()   // as the page's BUILD does
        got = landings(until: 4.5); v2log = au.takeSceneLog()
        check(got == [4] && v2log.map { $0.kind } == [.load] && v2log.first?.before?.seqSwitch == false && v2log.first?.before?.active == 3, "BUILD with SEQ already on: the first load is one undo step — \(got) \(v2log.map { $0.kind })")
        // Review 2026-12-20 — the sequence started by hand while a PREVIEW shows: the copy comes back first, so the undo step holds what was there before the preview (never the preview)
        func alive(until b: Double) { while beat < b { au.pickerKeepAlive(now: now); step() } }
        for (previewed, what) in [(1, "another scene"), (2, "the row's own scene")] {
            fresh(bars: 4); au.seqSetOn(false); step(4); playing = true; step(6)
            to(1); au.editDocument { $0.euclideousKeyRoot = ($0.euclideousKeyRootResolved + 1) % 12 }; step(10)   // scene 4 is active, with an uncaptured edit
            au.pickerSetOpen(now: now); au.previewTap(previewed, enabled: true); alive(until: 4.5)
            let shown = active(); _ = au.takeSceneLog()
            au.seqPlayFrom(2, enabled: true); alive(until: 8.5); v2log = au.takeSceneLog()
            check(shown == previewed && active() == 2 && v2log.map { $0.kind } == [.restore, .load] && v2log.last?.before?.active == 3 && v2log.last?.before?.seqSwitch == false && !au.previewActive,
                  "play from here while previewing \(what): the copy comes back, then ONE undo step from the scene as it was — \(v2log.map { $0.kind }) before.active=\(String(describing: v2log.last?.before?.active))")
            au.previewLeave(enabled: true)
        }
        // Review 2026-12-20 — the playing row shortened to FEWER bars than it has played: the walk moves on at the next bar line, and an END jump and HOLD go with it
        fresh(bars: 8); au.seqSetJumpWhen(.end); step(10); playing = true; step(6)
        to(21); au.seqJumpTap(3); step(2)
        to(22); au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[0]?.bars = 4; $0.fourfoldSeqBoxes = b }
        got = landings(until: 24.5)
        check(got == [24] && active() == 3 && row()?.box == 3, "an END jump, and the playing row cut shorter than it has played: the jump lands on the next bar line — \(got) row=\(String(describing: row()))")
        au.seqSetJumpWhen(.bar)
        fresh(bars: 8); step(10); playing = true; step(6)
        to(1); au.seqSetHold(true)
        to(22); au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[0]?.bars = 4; $0.fourfoldSeqBoxes = b }
        got = landings(until: 40.5)
        check(got == [24, 40] && active() == 0 && row()?.box == 0 && au.uiSeqHold(), "HOLD, and the playing row cut shorter than it has played: the same row starts again — \(got) row=\(String(describing: row()))")
        au.seqSetHold(false)
        // Review 2026-12-20 — rows inserted with a row start already standing ready (inside its line's margin): the row lands once, under its new number
        fresh(); step(10); playing = true; step(6)
        to(7.95); if let moved = fourfoldSeqMoved(au.uiSeqBoxes(), by: .insert(0)) { au.seqMove(.insert(0), to: moved, enabled: true) }
        got = landings(until: 16.5)
        check(got == [8, 16] && active() == 2 && row()?.box == 3, "an insert inside a row start's margin: the row lands once, and the walk goes on from its new number — \(got) row=\(String(describing: row()))")
        // ── SEQ MODE §5 (Docs/ferry-seq-mode.md, tests 7–11): a row's PLAY states and outputs, written in the row's own load. Scene k plays lane k only; row 1 is scene 1 with lane 1's RIFF off and
        // lane 2's RIFF on and routed to output C — so row 1 sounds on C alone, and row 2 (scene 2, no overrides) on B alone.
        var rowPlay = FourfoldSeqPlay(); rowPlay.setPlays(0, false); rowPlay.setPlays(2, true); rowPlay.setMask(2, 0b0100)
        let docNow: () -> PluginState = { [unowned self] in self.au.uiSceneDocument() }
        fresh { b in b = FourfoldSeqBoxes(); b[0] = FourfoldSeqBox(scene: 0, bars: 2, play: rowPlay); b[1] = FourfoldSeqBox(scene: 1, bars: 2) }
        step(30)
        check(active() == 0 && docNow().euclideousLinesResolved[0].riffOnResolved == false && docNow().euclideousLinesResolved[1].riffOutMaskResolved(lane: 1) == 0b0100 && au.uiSeqBase() == rowPlay && !au.uiSceneEdited(),
              "§5 stopped: the row at the host's position is loaded with its own switches, and reads unedited")
        playing = true; step(6); got = landings(until: 16.5)
        check(got == [8, 16] && lanes(0, 8) == [2] && lanes(8, 16) == [1], "test 7: row 1 sounds as the row says (lane 2 on C, lane 1 silent) from its first tick; test 8: row 2 plays its scene's own — \(got) \(lanes(0, 8)) \(lanes(8, 16))")
        check(au.uiSeqBase() == rowPlay && !au.uiSceneEdited() && lanes(16, 16.3) == [2], "test 7: the row's values land with its scene on the bar line, and the edited dot is off — \(lanes(16, 16.3))")
        to(24.5); check(au.uiSeqBase() == nil && docNow().euclideousLinesResolved[0].riffOnResolved == false && docNow().euclideousLinesResolved[1].riffOutMask == nil && !au.uiSceneEdited(), "test 8: the next row leaves none in force")
        // test 9: a live press during the row — an edit, not written into the row; REVERT returns to what the row start loaded
        // (review 2026-12-21: the press is lane 2's RIFF, which the row switched ON, turned off — and published, so it is HEARD: the bar goes silent, and the check of what REVERT brings back can fail)
        to(33); au.editDocument { $0.fourfoldSceneRevert = 1; var l = $0.euclideousLinesResolved; l[1].riffOn = false; $0.euclideousLines = l }; au.publishNowForTests(); step(8)
        check(au.uiSceneEdited() && au.uiSeqBoxes()[0]?.play == rowPlay, "test 9: a press on the lane's own switch during the row is an edit, and the row's stored value stays")
        to(37); step(4)
        check(!au.uiSceneEdited() && docNow().euclideousLinesResolved[0].riffOnResolved == false && docNow().euclideousLinesResolved[1].riffOnResolved && au.uiSeqBase() == rowPlay && au.sceneLandedBeatNow == 36
              && lanes(34, 35.9).isEmpty && lanes(36.05, 40) == [2],
              "test 9: REVERT returns to the row's own load — at \(au.sceneLandedBeatNow) pressed=\(lanes(34, 35.9)) after=\(lanes(36.05, 40))")
        au.editDocument { $0.fourfoldSceneRevert = nil }
        // test 10: the inspector on the PLAYING row — the live field is written at once, and stays the baseline
        to(49); var tapped = rowPlay; tapped.setPlays(0, nil); tapped.setPlays(2, nil)       // both PLAY switches back to the scene's own: lane 1 on, lane 2 off (two lanes on the same notes would clash, and one is dropped)
        let liveBefore = au.seqRowLive(0)
        au.seqSetPlay(0, tapped, enabled: true); au.publishNowForTests(); step(2)             // (this host's checks run inside one main-queue block: a document edit is published by hand to be heard)
        check(liveBefore && docNow().euclideousLinesResolved[0].riffOnResolved && !docNow().euclideousLinesResolved[1].riffOnResolved && au.uiSeqBase() == tapped && au.uiSeqBoxes()[0]?.play == tapped && !au.uiSceneEdited(), "test 10: a tap on the playing row writes the lane's own flag at once and stores the override")
        to(56); check(lanes(50, 56) == [0], "…and it sounds from then on — \(lanes(50, 56))")
        // test 11: the same on another row — stored, and no live field moves
        to(57); let linesWas = docNow().euclideousLinesResolved
        au.seqSetPlay(0, rowPlay, enabled: true); step(2)
        check(!au.seqRowLive(0) && au.seqRowLive(1) && docNow().euclideousLinesResolved == linesWas && au.uiSeqBase() == nil && au.uiSeqBoxes()[0]?.play == rowPlay, "test 11: a tap on a row that is not playing stores the override and changes no live field")
        // the reply's 6.3: an override changed inside the last margin before its row's line — the old value lands on the line, the new one is written just after it
        var late = rowPlay; late.setPlays(6, true)
        to(63.95); au.seqSetPlay(0, late, enabled: true); got = landings(until: 64.6)
        check(got == [64] && au.uiSeqBase() == late && docNow().euclideousLinesResolved[3].riffOnResolved && !au.uiSceneEdited(), "an override set inside its row's margin: one landing, and the row's value is in force just after the line — \(got)")
        // …and a hand load clears what was in force (§5.8)
        to(66); au.sceneTap(1, enabled: true); got = landings(until: 68.5)
        check(got == [68] && au.uiSeqBase() == nil && !au.seqRowLive(0) && !au.uiSceneEdited(), "a scene loaded by hand carries no overrides — \(got)")
        // ── SEQ MODE §6, the smaller version (tests 24, 26): row 1 is scene 1 with lane 2 taken FROM scene 2 and lane 1's RIFF switched off — so it sounds lane 2 alone, as scene 2's lane 2
        // plays it (on B), while the key and riff stay scene 1's. Row 2 is scene 3, plain.
        fresh { b in b = FourfoldSeqBoxes(); var r = FourfoldSeqBox(scene: 0, bars: 2); r.from = FourfoldSeqFrom(lane: 1, slot: 1); r.play.setPlays(0, false); b[0] = r; b[1] = FourfoldSeqBox(scene: 2, bars: 2) }
        let fromRow = au.uiSeqBoxes()[0]!
        step(30)
        check(active() == 0 && docNow().fourfoldSeqBaseFromResolved == fromRow.from && docNow().euclideousLinesResolved[1].riffOnResolved && !docNow().euclideousLinesResolved[0].riffOnResolved && !au.uiSceneEdited(),
              "§6 stopped: the row is loaded with the lane it takes from another scene, and reads unedited")
        playing = true; step(6); got = landings(until: 20)
        check(got == [8, 16] && lanes(0, 8) == [1] && lanes(8, 16) == [2], "test 24: the borrowed lane plays from the row's first tick, in the row's own load, and the next row plays its own — \(got) \(lanes(0, 8)) \(lanes(8, 16))")
        check(lanes(16, 16.3) == [1] && au.uiSeqBase() == fromRow.play && docNow().fourfoldSeqBaseFromResolved == fromRow.from && !au.uiSceneEdited(), "…and again on its bar line, with the edited dot off — \(lanes(16, 16.3))")
        to(26); check(docNow().fourfoldSeqBaseFromResolved == nil && au.uiSeqBase() == nil && active() == 2 && !au.uiSceneEdited() && lanes(24.05, 26) == [2], "the next row takes nothing — \(lanes(24.05, 26))")
        // the source slot emptied while the sequence runs: from its next start the row plays its own lane (§6.6) — here silence, since the row switches lane 1's riff off and scene 1's lane 2 has none
        to(34); au.editDocument { var bank = $0.fourfoldScenesResolved; bank[1] = nil; $0.fourfoldScenes = bank }
        got = landings(until: 52.5)
        check(got == [40, 48] && docNow().fourfoldSeqBaseFromResolved == nil && !docNow().euclideousLinesResolved[1].riffOnResolved && lanes(48.05, 52).isEmpty && !au.uiSceneEdited(),
              "§6.6: with its source slot empty the row plays its own lane — \(got) \(lanes(48.05, 52))")
        // ── Review 2026-12-21. Scene 2's lane 2 goes to output D here, so a lane taken FROM scene 2 is told from a one-switch PLAY override by where it sounds (D, not B).
        fresh { b in b = FourfoldSeqBoxes(); var r = FourfoldSeqBox(scene: 0, bars: 2); r.from = FourfoldSeqFrom(lane: 1, slot: 1); r.play.setPlays(0, false); b[0] = r; b[1] = FourfoldSeqBox(scene: 2, bars: 2) }
        au.editDocument { var bank = $0.fourfoldScenesResolved; if var sc = bank[1] { sc.lines[1].riffOutMask = 0b1000; bank[1] = sc }; $0.fourfoldScenes = bank }
        let fromD = au.uiSeqBoxes()[0]!
        step(30); playing = true; step(6); got = landings(until: 16.5)
        check(got == [8, 16] && lanes(0, 8) == [3] && lanes(8, 16) == [2] && !au.uiSceneEdited(), "FROM brings the lane itself: it sounds where its own scene routes it (D) — \(got) \(lanes(0, 8)) \(lanes(8, 16))")
        // an inspector tap on the borrowed lane is worked out against the lane as it plays: its RIFF is on (it is off in the row's own scene), so the tap turns it off — and it is heard
        to(17); let tapOff = au.uiSeqPartTapped(0, part: 2)
        check(tapOff?.plays(2) == false && au.uiSeqPartTapped(0, part: 2, output: 0)?.mask(2) == 0b1001, "a tap on the borrowed lane's PLAY and tokens reads the lane as it plays — \(String(describing: tapOff?.plays(2)))")
        if let t = tapOff { au.seqSetPlay(0, t, enabled: true); au.publishNowForTests() }
        to(23); check(lanes(18, 23).isEmpty && au.uiSeqBase() == tapOff && !au.uiSceneEdited(), "…and on the playing row it is heard at once — \(lanes(18, 23))")
        to(25); au.seqSetPlay(0, fromD.play, enabled: true); step(2)                               // (row 2 plays: stored only)
        // the row's FROM taken away inside the last margin before its line (as an undo would): the start that lands still holds the lane — it is written back just after the line
        to(31.95); au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[0]?.from = nil; $0.fourfoldSeqBoxes = b }; got = landings(until: 32.6)
        check(got == [32] && docNow().fourfoldSeqBaseFromResolved == nil && docNow().euclideousLinesResolved[1].riffOutMask == nil && !docNow().euclideousLinesResolved[1].riffOnResolved && au.uiSeqBase() == fromD.play && !au.uiSceneEdited(),
              "a FROM removed inside its row's margin: one landing, and the row's own lane is back just after the line — \(got) from=\(String(describing: docNow().fourfoldSeqBaseFromResolved))")
        // …and put back while the row plays (as a redo would): the lane is loaded at once, with nothing reading as edited
        to(34); au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[0]?.from = fromD.from; $0.fourfoldSeqBoxes = b }; step(4); au.publishNowForTests()
        check(docNow().fourfoldSeqBaseFromResolved == fromD.from && docNow().euclideousLinesResolved[1].riffOutMask == 0b1000 && !au.uiSceneEdited(), "a FROM that changes under the playing row is written at once — from=\(String(describing: docNow().fourfoldSeqBaseFromResolved))")
        to(39.5); check(lanes(35, 39.5) == [3], "…and heard — \(lanes(35, 39.5))")
        // a capture drops a hand-changed switch from the baseline (A3); a tap on ANOTHER part of the playing row then leaves it dropped
        to(49); au.editDocument { var l = $0.euclideousLinesResolved; l[0].riffOn = true; $0.euclideousLines = l; fourfoldCaptureScene(0, in: &$0) }; step(2)
        var more = fromD.play; more.setPlays(6, true)
        let baseCaptured = au.uiSeqBase(); au.seqSetPlay(0, more, enabled: true); step(2)
        check(baseCaptured?.plays(0) == nil && au.uiSeqBase()?.plays(0) == nil && au.uiSeqBase()?.plays(6) == true && docNow().euclideousLinesResolved[0].riffOnResolved && docNow().euclideousLinesResolved[3].riffOnResolved && !au.uiSceneEdited(),
              "a tap after a capture does not bring back the switch the capture dropped — base=\(String(describing: au.uiSeqBase()?.plays(0))) edited=\(au.uiSceneEdited())")
        // stopped, the sequence just started by hand over its own scene (nothing loaded, so the start's undo latch stands): an inspector tap is written at once — no second load, no second undo step
        fresh { b in b = FourfoldSeqBoxes(); b[0] = FourfoldSeqBox(scene: 3, bars: 2) }; au.seqHandStarted(); step(30); _ = au.takeSceneLog()
        var one = FourfoldSeqPlay(); one.setPlays(6, false)
        let wroteStopped = au.seqSetPlay(0, one, enabled: true); step(10); v2log = au.takeSceneLog()
        check(wroteStopped && !docNow().euclideousLinesResolved[3].riffOnResolved && au.uiSeqBase() == one && !au.uiSceneEdited() && !v2log.contains { $0.kind == .load },
              "stopped: a tap on the standing row is written with the row, and no load follows it — wrote=\(wroteStopped) log=\(v2log.map { $0.kind })")
        // …and its undo (the rows put back, as the page's step does): the lane follows
        au.editDocument { var b = $0.fourfoldSeqBoxesResolved; b[0]?.play = FourfoldSeqPlay(); $0.fourfoldSeqBoxes = b }; step(10); v2log = au.takeSceneLog()
        check(docNow().euclideousLinesResolved[3].riffOnResolved && au.uiSeqBase() == nil && !au.uiSceneEdited() && !v2log.contains { $0.kind == .load }, "…and when the rows go back the lane follows — log=\(v2log.map { $0.kind })")
        // D13: an edited scene — the take waits for the first tapped scene, and the edits stay
        fresh { b in b = FourfoldSeqBoxes() }; au.seqSetOn(false); step(4); playing = true; step(6)
        au.editDocument { $0.euclideousKeyRoot = ($0.euclideousKeyRootResolved + 1) % 12 }; step(10)
        to(5); au.seqRecArm(enabled: true); got = landings(until: 12.5)
        check(got.isEmpty && rec()?.started == false && au.uiSceneEdited() && au.sceneQueued == nil, "D13: armed over an edited scene — nothing lands, the take waits and the edits stay — \(got)")
        to(13); au.sceneTap(0, enabled: true); got = landings(until: 16.5)
        check(got == [16] && rec()?.started == true && rec()?.startBar == 4 && rowsOf(rec()?.rows ?? FourfoldSeqBoxes()) == [[0, 1]], "…until the first tapped scene, which is row 1 — \(got)")
        // test 14: sixteen rows, then a seventeenth change — played, not recorded, and the take reads full
        for i in 0..<17 { let at = ((beat / 4).rounded(.down) + 1) * 4; au.sceneTap((i + 1) % 4, enabled: true); to(at + 0.5) }
        check(rec()?.full == true && rec()?.writing == nil && rowsOf(rec()?.rows ?? FourfoldSeqBoxes()).count == 16 && active() == 1, "a seventeenth change is played and not recorded: the take is full — rows=\(rowsOf(rec()?.rows ?? FourfoldSeqBoxes()).count) active=\(String(describing: active()))")
        au.seqRecToggle(enabled: true); step(2)
        check(rec() == nil && rowsOf(au.uiSeqBoxes()).count == 16 && rowsOf(au.uiSeqBoxes()).allSatisfy { $0[1] == 1 }, "…and sixteen one-bar rows are written — \(rowsOf(au.uiSeqBoxes()).map { $0[1] })")
        playing = false; step(20); capturing = false
        open = [:]
        for e in captured where e.cable >= 1 { let k = Int(e.cable) << 16 | Int(e.b0 & 0x0F) << 8 | Int(e.b1); if e.b0 & 0xF0 == 0x90 && e.b2 > 0 { open[k, default: 0] += 1 } else if e.b0 & 0xF0 == 0x80 || e.b0 & 0xF0 == 0x90 { open[k, default: 0] -= 1 } }
        check(open.values.allSatisfy { $0 == 0 }, "…and no note is left on after 200 box changes")
        check(sectionsLeftOn == 0 && sections > 10, "no note was left on at the end of any of the \(sections) sections (HOLD, END, skip, play from here, row moves, takes) — \(sectionsLeftOn)")
        fputs("SEQ CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))")\n", stderr)
        exit(fails == 0 ? 0 : 1)
    }
}
