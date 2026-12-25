//  MiniChecks.swift
//  FOURFOLD MINI (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §9 tests 4 and 11, on the REAL audio unit with no page (`run.sh --mini`, then `MINI=1 run.sh --mini`).
//  Test 4: every saved MELODIC document in the repo's pins, and documents holding MIX values, ratchets, CCs, scenes under REVERT and painted mutes, are opened as a host opens a session, played for eight bars and
//  written back. Each gives one line — `MINI DOC <name>: events hash saved` — and the two products' lines must be the same: the same notes, and the same saved bytes (keys sorted: JSON's own order is not fixed).
//  Test 11: what the audio unit lists, and what it does with a DRUM session, preset or scene on every road. Fourfold opens them as it always has; the Mini changes nothing.

import Foundation
import AVFoundation

extension Host {
    func miniChecks() {
        timer?.invalidate()
        au.stopSceneClock()
        let key = "com.paulbarrett.fourfold.document", drumMode = FourfoldFeatures.current.drumMode
        var fails = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; fputs("MINI \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
        func canonical(_ d: Data?) -> Data { d.flatMap { try? JSONSerialization.jsonObject(with: $0) }.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) } ?? Data() }
        func saved() -> Data? { au.fullState?[key] as? Data }
        func now() -> PluginState { au.savedDocumentValue }
        /// Eight bars with the scene clock ticking, as the audio unit's own timer does (`RestoreChecks.playTicking`); the MIDI bytes are in `hash`.
        func play() {
            var now = 5000.0
            playing = false; for _ in 0..<8 { render(480); now += 0.01; au.sceneClockTick(now: now, enabled: true) }
            hash = 0xcbf29ce484222325; eventCount = 0; baseSample = sampleTime
            hold([60, 64, 67]); playing = true
            for i in 0..<1600 { now += 0.01; au.sceneClockTick(now: now, enabled: true); if i % 3 == 0 { RunLoop.main.run(until: Date().addingTimeInterval(0.0015)) }; render(480) }
            playing = false; for _ in 0..<8 { render(480) }
            release([60, 64, 67])
        }

        // ── the documents
        var docs: [(name: String, data: Data)] = []
        if let i = CommandLine.arguments.firstIndex(where: { $0.hasPrefix("--mini-docs=") }) {
            let root = URL(fileURLWithPath: String(CommandLine.arguments[i].dropFirst("--mini-docs=".count)))
            for folder in ["as-saved-out", "as-saved-ratch"] {
                let files = (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)) ?? []
                for f in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                    guard let d = try? Data(contentsOf: f), let s = try? JSONDecoder().decode(PluginState.self, from: d), !fourfoldDocumentIsDrum(s) else { continue }
                    docs.append((folder + "/" + f.deletingPathExtension().lastPathComponent, d))
                }
            }
        }
        let fromFiles = docs.count
        func preset(_ n: String) -> PluginState { EuclideousPresets.roster.first { $0.name == n }!.make() }
        func mix(_ d: inout PluginState) {
            var ls = d.euclideousLinesResolved
            for i in 0..<4 { ls[i].velocityAbsolute = 40 + 20 * i; ls[i].gate = 0.2 + 0.2 * Double(i); ls[i].notesVelocity = 110 - 20 * i; ls[i].notesGate = 0.8 - 0.2 * Double(i); ls[i].riffOctave = i - 2; ls[i].octave = 1 - i; ls[i].riffOutMask = UInt8(0b0011 << (i % 3)) }
            d.euclideousLines = ls
        }
        func mutes(_ d: inout PluginState) { var m = d.euclideousOutputMutesResolved.asArray; for o in 0..<4 { m[o] = EuclideousOutputMute(cells16: [0x5555, 0x00FF, 0xFFFE, 0x7F7F][o], passes: UInt8(1 + o % 2), muteUnit: UInt8(o)) }; d.euclideousOutputMutes = EuclideousOutputMutes(m) }
        /// Three scenes, the second one active and then edited, REVERT every bar: it comes back by itself while it plays.
        func scenes(_ d: inout PluginState, middle: PluginState) {
            var bank = FourfoldSceneBank(); bank[0] = FourfoldSceneFields(document: preset("FIVE ON EIGHT")); bank[1] = FourfoldSceneFields(document: middle); bank[2] = FourfoldSceneFields(document: preset("DRUM LIMBS"))
            d.fourfoldScenes = bank; d.fourfoldActiveScene = 1; d.fourfoldSceneRevert = 1; d.fourfoldSceneSwitch = .now; d.fourfoldScenePlayheads = .carry
        }
        let made: [(String, () -> PluginState)] = [
            ("MIX values", { var d = preset("STACK ROLES"); mix(&d); return d }),
            ("ratchets", { preset("RATCH ROLLS") }),
            ("CCs", { preset("CC HIT RAMP") }),
            ("painted mutes", { var d = preset("STACK ROLES"); mutes(&d); return d }),
            ("scenes and REVERT", { var d = preset("CHORD 4 AGAINST 3"); scenes(&d, middle: preset("CC RIFF FILTER")); return d }),
            ("all of them", { var d = preset("RATCH ROLLS"); mix(&d); mutes(&d); d.euclideousEmitterCCs = preset("CC HIT RAMP").euclideousEmitterCCs; scenes(&d, middle: preset("RATCH ROLLS")); return d }),
        ]
        for (n, make) in made { docs.append(("made/" + n, try! JSONEncoder().encode(make()))) }

        var steps: [() -> Void] = []
        for doc in docs {
            steps.append { self.au.fullState = [key: doc.data] }
            steps.append {
                play()
                let first = saved()
                fputs("MINI DOC \(doc.name): events=\(self.eventCount) hash=\(String(self.hash, radix: 16)) saved=\(UnreadableStateStore.fingerprint(canonical(first))) bytes=\(canonical(first).count)\n", stderr)
                // written back whole: opened again, it saves the same bytes (its own first save is in loaded form)
                self.au.fullState = [key: first ?? Data()]
                let again = saved()
                if canonical(again) != canonical(first) { check(false, "\(doc.name): opened again and saved, the bytes differ") }
            }
        }
        steps.append { check(fromFiles >= 30, "\(fromFiles) saved MELODIC documents from the repo's pins, and \(made.count) made here") }

        // ── what it lists
        steps.append {
            let names = self.au.factoryPresetNames(), all = EuclideousPresets.roster.map { $0.name }
            check(names.count == (drumMode ? 63 : 50), "\(names.count) factory presets")
            check(names == Array(all.prefix(names.count)) && self.au.factoryPresets?.enumerated().allSatisfy { $0.element.number == $0.offset && $0.element.name == all[$0.offset] } == true, "each under Fourfold's own number")
            check(names.contains { fourfoldDocumentIsDrum(preset($0)) } == drumMode, drumMode ? "the DRUM ones among them" : "and no DRUM one")
            check(FourfoldAudioUnit.componentDescription.componentSubType == (drumMode ? 0x4672_6664 : 0x4672_666D), "its own subtype")
            check(self.au.parameterTree?.allParameters.count == fourfoldParams().count, "Fourfold's parameters, \(fourfoldParams().count) of them")
            check(self.au.midiOutputNames == FourfoldPorts.names, "Fourfold's outputs")
        }

        // ── a DRUM document on every road
        let drumDoc = preset("DRUM KIT ROTATION"), drumData = try! JSONEncoder().encode(drumDoc), drumPreset = "FF mini DRUM check", melPreset = "FF mini MELODIC check"
        var before = PluginState.makeInit(), other: FourfoldAudioUnit?, chosen: AUAudioUnitPreset?
        steps.append {
            // a host opening its saved session: a new instance, then its state, no page yet
            other = try? FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: [])
        }
        steps.append { before = other!.savedDocumentValue; other!.fullState = [key: drumData] }
        steps.append {
            let after = other!.savedDocumentValue, notice = other!.takeUnreadableNotice()
            if drumMode {
                check(fourfoldDocumentIsDrum(after) && notice == nil, "a new instance opens a DRUM session")
            } else {
                check(after == before && !fourfoldDocumentIsDrum(after), "a new instance given a DRUM session keeps its new session")
                check(other!.fullState?[key] as? Data == drumData, "…and saves the DRUM session's own bytes back while nothing is changed")
                check(notice?.drum == .session && notice?.heldInPlace == true, "…and says so: \(notice?.message ?? "nothing")")
                // the page settling what it read (the restart-chain pin) is not a change
                other!.stabiliseDocument { other!.editDocument { $0.euclideousLines = $0.euclideousLinesResolved } }
                check(other!.fullState?[key] as? Data == drumData, "…also after the page has settled the new session")
                let second = try! JSONEncoder().encode(preset("DRUM LIMBS"))
                other!.fullState = [key: second]
                check(other!.fullState?[key] as? Data == second, "a second DRUM session over the untouched one: its own bytes are the ones kept")
                other!.editDocument { $0.euclideousKeyRoot = 7 }
                check((other!.fullState?[key] as? Data).flatMap { try? JSONDecoder().decode(PluginState.self, from: $0) } == other!.savedDocumentValue, "once something is changed, the save is the user's")
            }
            other = nil
            self.au.resetToFreshInit(); self.au.loadFactoryPreset(named: "RIFF WINDOWS")                                                       // a session in use
        }
        steps.append { before = now(); _ = self.au.takeUnreadableNotice(); self.au.fullState = [key: drumData] }
        steps.append {
            let notice = self.au.takeUnreadableNotice()
            if drumMode { check(fourfoldDocumentIsDrum(now()) && notice == nil, "a DRUM session opens over a session in use") } else {
                check(now() == before && self.au.uiCurrentPreset() == "RIFF WINDOWS", "a DRUM session over a session in use changes nothing")
                check((saved().flatMap { try? JSONDecoder().decode(PluginState.self, from: $0) }) == before, "…and the next save is still the session in use")
                check(notice?.drum == .session && notice?.heldInPlace == false, "…and says so: \(notice?.message ?? "nothing")")
            }
            // user presets
            _ = PresetStore.save(drumDoc, as: drumPreset); _ = PresetStore.save(preset("STACK STRUM"), as: melPreset)
            self.au.loadPreset(named: melPreset)
        }
        steps.append {
            check(now().euclideousLinesResolved == preset("STACK STRUM").euclideousLinesResolved && self.au.currentPreset?.name == melPreset, "a MELODIC preset loads from LOAD")
            before = now(); chosen = self.au.currentPreset
            self.au.loadPreset(named: drumPreset)
        }
        steps.append {
            if drumMode { check(fourfoldDocumentIsDrum(now()) && self.au.currentPreset?.name == drumPreset, "a DRUM preset loads from LOAD") } else {
                check(now() == before && self.au.currentPreset === chosen && self.au.uiCurrentPreset() == melPreset && self.au.takeUnreadableNotice() == nil, "a DRUM preset tapped in LOAD changes nothing, and says nothing (it is greyed)")
            }
            self.au.loadPreset(named: melPreset)
        }
        steps.append { before = now(); chosen = self.au.currentPreset; self.au.currentPreset = self.au.userPresets.first { $0.name == drumPreset } }
        steps.append {
            if drumMode { check(fourfoldDocumentIsDrum(now()) && self.au.currentPreset?.name == drumPreset, "a DRUM preset loads from the host's menu") } else {
                let notice = self.au.takeUnreadableNotice()
                check(now() == before && self.au.currentPreset === chosen, "a DRUM preset from the host's menu changes nothing, nor the host's choice")
                check(notice?.drum == .preset, "…and says so: \(notice?.message ?? "nothing")")
            }
            self.au.loadPreset(named: melPreset)
        }
        steps.append { before = now(); if let p = self.au.userPresets.first(where: { $0.name == drumPreset }), let s = try? self.au.presetState(for: p) { self.au.fullState = s } else { check(false, "no stored DRUM preset") } }
        steps.append {
            if drumMode { check(fourfoldDocumentIsDrum(now()), "a DRUM preset's stored state opens as a session") } else {
                check(now() == before && self.au.takeUnreadableNotice()?.drum == .session, "a DRUM preset's stored state, set as a session, changes nothing, and says so")
            }
            self.au.deletePreset(named: drumPreset); self.au.deletePreset(named: melPreset)
            // a scene: MELODIC lanes over an active DRUM scene, REVERT every bar (Fourfold: capture a DRUM scene, switch the session to MELODIC, save)
            var d = preset("STACK STRUM"); scenes(&d, middle: drumDoc)
            self.au.fullState = [key: try! JSONEncoder().encode(d)]
        }
        steps.append {
            check(!fourfoldDocumentIsDrum(now()) && now().fourfoldActiveSceneResolved == 1, "a MELODIC session with an active DRUM scene opens")
            before = now(); play()
            check(fourfoldDocumentIsDrum(now()) == drumMode, drumMode ? "REVERT brings the DRUM scene back" : "REVERT never brings the DRUM scene in")
            if !drumMode { check(now() == before, "…and the session, its scenes included, is written back as it came") }
        }
        func run(_ i: Int) {
            if i == steps.count { fputs("MINI CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks, \(docs.count) documents, \(drumMode ? "Fourfold" : "Fourfold Mini")\n", stderr); exit(fails == 0 ? 0 : 1) }
            steps[i]()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { run(i + 1) }
        }
        run(0)
    }
}
