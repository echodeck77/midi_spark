//  MiniChecks.swift
//  FOURFOLD MINIS (ferry 2026-12-27, `Docs/ferry-minis.md`) §12 tests 2, 3, 4, 6 and 14, on the REAL audio unit with no page: `run.sh --mini` (Fourfold as it is), `run.sh --mini --as=melodic` and `--as=drums` (Fourfold playing a
//  document as that Mini takes it in), then `MINI=melodic` and `MINI=drums run.sh --mini` (the Minis themselves).
//  The documents: every saved one in the repo's pins in the product's mode, and documents holding everything a Mini hides, are opened as a host opens a session, played for eight bars and written back. Each gives one line,
//  `MINI DOC <name>: events hash saved`, and a Mini's lines must be those of Fourfold's run for it: the same notes, and the same document (keys sorted: JSON's own order is not fixed).
//  The rest: what the audio unit lists, what it does with a document of the other mode on every road, with MIDI that arrives, and with a lock, REVERT and a sequence.

import Foundation
import AVFoundation

extension Host {
    private static let key = "com.paulbarrett.fourfold.document"
    private func preset(_ n: String) -> PluginState { EuclideousPresets.roster.first { $0.name == n }!.make() }
    /// `bars` bars with the scene clock ticking, as the audio unit's own timer does (`RestoreChecks.playTicking`); the MIDI bytes are in `hash`.
    private func playMini(bars: Int = 8, keys: Bool = true, settle: Bool = true, during: ((Int) -> Void)? = nil) {
        var now = 5000.0
        playing = false; for _ in 0..<8 { render(480); now += 0.01; au.sceneClockTick(now: now, enabled: true) }
        hash = 0xcbf29ce484222325; eventCount = 0; baseSample = sampleTime
        if keys { hold([60, 64, 67]) }; playing = true
        for i in 0..<(bars * 200) { now += 0.01; au.sceneClockTick(now: now, enabled: true); during?(i); if settle, i % 3 == 0 { RunLoop.main.run(until: Date().addingTimeInterval(0.0015)) }; render(480) }
        playing = false; for _ in 0..<8 { render(480) }
        if keys { release([60, 64, 67]) }
    }

    /// What one take sent, message by message, so that two takes can be compared: the note-offs of a stop carry no time of their own ("now"), which `hash` counts from a start that is another in every take.
    private func take(_ play: () -> Void) -> [String] {
        captured = []; capturing = true; play(); capturing = false
        return captured.map { "\($0.t < 0 ? "now" : String($0.t - Int64(baseSample))) \($0.cable) \($0.b0) \($0.b1) \($0.b2)" }
    }
    private func firstOther(_ a: [String], _ b: [String]) -> String? {
        if let k = zip(a, b).enumerated().first(where: { $0.element.0 != $0.element.1 })?.offset { return "event \(k): \(a[k]) | \(b[k])" }
        return a.count == b.count ? nil : "events \(a.count) | \(b.count)"
    }

    /// §9.5: every preset with no keys held, as saved, as saved AGAIN (the control: two takes of one document must match, or the check says nothing), and as a Mini takes it in. `MINI PRESET <name>: SAME | DIFFERS | UNSTEADY`
    /// (Fourfold's build), with the first event that is another. `--only=<name>` plays one.
    func miniPresets() {
        timer?.invalidate(); au.stopSceneClock()
        let only = CommandLine.arguments.first { $0.hasPrefix("--only=") }.map { String($0.dropFirst(7)) }
        let all = EuclideousPresets.roster.filter { only == nil || $0.name == only }; var i = 0
        var takes: [[String]] = []
        func step() {
            guard i < all.count * 3 else { fputs("MINI PRESETS DONE\n", stderr); exit(0) }
            let p = all[i / 3], f: FourfoldFeatures = fourfoldDocumentIsDrum(p.make()) ? .miniDrums : .miniMelodic, turn = i % 3
            playing = false; for _ in 0..<8 { render(480) }
            au.loadFactoryPreset(named: p.name); if turn == 2 { au.editDocument { fourfoldTakeIn(&$0, features: f) }; au.publishNowForTests() }      // a plain edit is not heard until the lanes are composed again
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
                let t = take { playMini(bars: 32, keys: false, settle: false) }
                if only != nil { fputs("MINI PRESET TAKE \(turn): masks \(au.savedDocumentValue.euclideousLinesResolved.map(\.poolSrcMaskResolved)) pitches \(Set(captured.filter { $0.b0 & 0xF0 == 0x90 }.map(\.b1)).sorted())\n", stderr) }
                takes.append(t)
                if turn == 2 {
                    let control = firstOther(takes[0], takes[1]), mini = firstOther(takes[0], takes[2])
                    fputs("MINI PRESET \(p.name): \(control != nil ? "UNSTEADY" : mini == nil ? "SAME" : "DIFFERS") events \(takes[0].count)\(EuclideousPresets.notInAMini.contains(p.name) ? " (left out)" : "")\((control ?? mini).map { " · " + $0 } ?? "")\n", stderr)
                    takes = []
                }
                i += 1; DispatchQueue.main.async { step() }
            }
        }
        step()
    }

    func miniChecks() {
        timer?.invalidate()
        au.stopSceneClock()
        let key = Self.key, own = FourfoldFeatures.current, mini = FourfoldProduct.current.isMini, mode = asMini ?? .miniMelodic, drums = !mode.melodicMode
        var fails = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; fputs("MINI \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
        /// An old scene cell's outputs (`buses`) are a SET: written in another order every time, so they are put in one here.
        func ordered(_ x: Any) -> Any {
            if let m = x as? [String: Any] { return Dictionary(uniqueKeysWithValues: m.map { k, v in (k, k == "buses" ? ((v as? [String])?.sorted() ?? v) : ordered(v)) }) }
            return (x as? [Any])?.map(ordered) ?? x
        }
        func canonical(_ d: Data?) -> Data { d.flatMap { try? JSONSerialization.jsonObject(with: $0) }.map(ordered).flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) } ?? Data() }
        /// Where two documents differ: the first few paths, with both values.
        func firstOther(_ a: Data?, _ b: Data?) -> String {
            var out: [String] = []
            func walk(_ x: Any?, _ y: Any?, _ at: String) {
                guard out.count < 4 else { return }
                if let m = x as? [String: Any], let n = y as? [String: Any] { for k in Set(m.keys).union(n.keys).sorted() { walk(m[k], n[k], at + "." + k) }; return }
                if let m = x as? [Any], let n = y as? [Any], m.count == n.count { for i in m.indices { walk(m[i], n[i], at + "[\(i)]") }; return }
                if (x as? NSObject) != (y as? NSObject) { out.append("\(at): \(x.map { String("\($0)".prefix(60)) } ?? "none") → \(y.map { String("\($0)".prefix(60)) } ?? "none")") }
            }
            func tree(_ d: Data?) -> Any? { d.flatMap { try? JSONSerialization.jsonObject(with: $0) }.map(ordered) }
            walk(tree(a), tree(b), ""); return out.joined(separator: " · ")
        }
        func saved() -> Data? { au.fullState?[key] as? Data }
        func now() -> PluginState { au.savedDocumentValue }
        func bytes(_ d: PluginState) -> Data { try! JSONEncoder().encode(d) }
        func decoded(_ d: Data?) -> PluginState? { d.flatMap { try? JSONDecoder().decode(PluginState.self, from: $0) } }

        // ── the documents
        var docs: [(name: String, data: Data)] = []
        if let i = CommandLine.arguments.firstIndex(where: { $0.hasPrefix("--mini-docs=") }) {
            let root = URL(fileURLWithPath: String(CommandLine.arguments[i].dropFirst("--mini-docs=".count)))
            for folder in ["as-saved", "as-saved-out", "as-saved-ratch"] {
                let files = (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)) ?? []
                for f in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                    guard let d = try? Data(contentsOf: f), let s = decoded(d), fourfoldOpens(s, features: mode) else { continue }
                    docs.append((folder + "/" + f.deletingPathExtension().lastPathComponent, d))
                }
            }
        }
        let fromFiles = docs.count
        func mix(_ d: inout PluginState) {
            var ls = d.euclideousLinesResolved
            for i in 0..<4 { ls[i].velocityAbsolute = 40 + 20 * i; ls[i].gate = 0.2 + 0.2 * Double(i); ls[i].notesVelocity = 110 - 20 * i; ls[i].notesGate = 0.8 - 0.2 * Double(i); ls[i].riffOctave = i - 2; ls[i].octave = 1 - i }
            d.euclideousLines = ls
        }
        func mutes(_ d: inout PluginState) { var m = d.euclideousOutputMutesResolved.asArray; for o in 0..<4 { m[o] = EuclideousOutputMute(cells16: [0x5555, 0x00FF, 0xFFFE, 0x7F7F][o], passes: UInt8(1 + o % 2), muteUnit: UInt8(o)) }; d.euclideousOutputMutes = EuclideousOutputMutes(m) }
        /// Three scenes, the second one active and then edited, REVERT every bar: in Fourfold it comes back by itself while it plays.
        func scenes(_ d: inout PluginState, middle: PluginState) {
            var bank = FourfoldSceneBank(); bank[0] = FourfoldSceneFields(document: preset("FIVE ON EIGHT")); bank[1] = FourfoldSceneFields(document: middle); bank[2] = FourfoldSceneFields(document: preset("DRUM LIMBS"))
            d.fourfoldScenes = bank; d.fourfoldActiveScene = 1; d.fourfoldSceneRevert = 1; d.fourfoldSceneSwitch = .now; d.fourfoldScenePlayheads = .carry
        }
        func locked(_ d: inout PluginState) { let ls = d.euclideousLinesResolved; d.euclideousLocks = (0..<4).map { .locking(ls[$0], grid: [.beat, .bar1, .bar1, .bar1][$0]) } }
        func sources(_ d: inout PluginState, _ m: [UInt8]) { var ls = d.euclideousLinesResolved; for i in 0..<4 { ls[i].poolSrcMask = m[i] }; d.euclideousLines = ls }
        /// A document that shows at once what it plays: both parts of every lane on.
        let base = drums ? "DRUM KIT ROTATION" : "STACK ROLES"
        let midi = UInt8(1), one = euclideousPoolSrcChords1, pick = UInt8(1 << 2), keyBit = UInt8(1 << 3), two = euclideousPoolSrcChords2
        let made: [(String, () -> PluginState)] = [
            ("MIX values", { var d = self.preset(base); mix(&d); return d }),
            ("ratchets", { self.preset(drums ? "DRUM RATCH HATS" : "RATCH ROLLS") }),
            ("CCs", { var d = self.preset(base); d.euclideousEmitterCCs = self.preset("CC HIT RAMP").euclideousEmitterCCs; return d }),
            ("painted mutes", { var d = self.preset(base); mutes(&d); return d }),
            ("scenes and REVERT", { var d = self.preset(base); scenes(&d, middle: self.preset(drums ? "DRUM TOM FILL" : "CC RIFF FILTER")); return d }),
            ("locks", { var d = self.preset(base); locked(&d); return d }),
            ("a running sequence", { var d = self.preset(base); scenes(&d, middle: self.preset(base)); d.fourfoldSeqOn = true; return d }),
            ("all of them", { var d = self.preset(drums ? "DRUM RATCH HATS" : "RATCH ROLLS"); mix(&d); mutes(&d); d.euclideousEmitterCCs = self.preset("CC HIT RAMP").euclideousEmitterCCs; scenes(&d, middle: self.preset(base)); locked(&d); return d }),
        ]
        for (n, make) in made { docs.append(("made/" + n, bytes(make()))) }
        // MINI SPLIT (ferry 2026-12-31) §8.2, test 3: a second fill, which no Mini has. It is cleared on every lane as the document opens; a bar lit only for it then has no fill, and a bar lit for both plays fill 1 every time.
        func second(_ d: PluginState, loop: Int, which: Int) -> PluginState {
            var s = d, ls = d.euclideousLinesResolved
            for i in 0..<4 {
                var one = EuclideousFill2(); one.fillBars = (0..<16).map { which != 1 && ($0 % 4 == 3 || $0 == i) }; one.fillSpeed = UInt8(1 + i); one.fillHits = [.keep, .all, .flip, .build][i]; one.fillOrder = [.fwd, .rev, .bounce, .stutter][i]
                if drums { one.fillDrumOrder = [.run, .alt, .gaps, .stutter][i]; one.fillPoolLit = [true, false, true, true] }
                var two = EuclideousFill2(); two.fillBars = (0..<16).map { which != 0 && ($0 % 4 == (which == 2 ? 3 : 1) || $0 == (i + 2) % 4) }; two.fillSpeed = UInt8(4 - i); two.fillLength = 2; two.fillChance = 50; two.fillLand = true; two.fillHits = .all
                if drums { two.fillDrumOrder = [.gaps, .run, .stutter, .alt][i]; two.fillPoolLit = [false, true, false, true] }
                ls[i].fill2 = one; ls[i] = ls[i].fillProjected(2); ls[i].fill2 = two; ls[i].fillOn = true; ls[i].fillLoop = UInt8(loop)
            }
            s.euclideousLines = ls; return s
        }
        for (n, loop, which) in [("fill 1 only, LOOP 4", 4, 0), ("fill 2 only, LOOP 8", 8, 1), ("both, LOOP 16", 16, 2), ("both, LOOP 4", 4, 2)] { docs.append(("second fill/" + n, bytes(second(preset(base), loop: loop, which: which)))) }
        // MINI MELODIC 2 (ferry 2026-12-29) §9, tests 3 to 6: documents that use FROM, FLIP HITS, TILT and LET RING. Mini Melodic gives a lane the hits it plays as its own as it opens them (`fourfoldFoldLanes`); LET RING plays on.
        func lanes(_ d: PluginState, _ f: (inout [EuclidLine]) -> Void) -> PluginState { var s = d, ls = d.euclideousLinesResolved; f(&ls); s.euclideousLines = ls; return s }
        let hand = [true, false, false, true, true, false, true, false]
        let folds: [(String, () -> PluginState)] = drums ? [] : [
            ("FROM", { lanes(self.preset(base)) { l in l[1].euclidFrom = 0; l[1].euclidFromOffset = 0; l[2].euclidFrom = 0; l[2].euclidFromOffset = 3; l[3].euclidFrom = 2; l[3].euclidFromOffset = 1 } }),
            ("FROM a hand-edited lane", { lanes(self.preset(base)) { l in l[0].steps = 8; l[0].customHits = hand; l[0].pulses = 4; l[1].euclidFrom = 0; l[2].euclidFrom = 1; l[2].patternMiss = true; l[2].tilt = -0.7 } }),
            ("FLIP HITS", { lanes(self.preset(base)) { l in l[0].patternMiss = true; l[2].patternMiss = true; l[3].steps = 8; l[3].customHits = hand; l[3].pulses = 4; l[3].patternMiss = true } }),
            ("TILT early and late", { lanes(self.preset(base)) { l in l[0].tilt = -0.6; l[1].tilt = 1; l[2].tilt = -1; l[3].tilt = 0.5 } }),
            ("a TILT the slider set", { lanes(self.preset(base)) { l in l[1].tilt = 0.4; l[1].tiltFine = 0.4; l[3].euclidFrom = 1; l[3].tilt = -0.3; l[3].tiltFine = -0.3 } }),
            ("every hit flipped away, and a fill", { lanes(self.preset(base)) { l in l[1].pulses = l[1].steps; l[1].patternMiss = true; var f = EuclideousFill2(); f.fillBars = (0..<16).map { $0 % 2 == 1 }; f.fillHits = .all
                                                    l[1].fill2 = f; l[1] = l[1].fillProjected(2); l[1].fill2 = nil; l[1].fillOn = true; l[1].fillLoop = 4 } }),
            ("LET RING", { lanes(self.preset(base)) { l in l[0].notesRing = true; l[2].notesRing = true } }),
            ("all four", { lanes(self.preset(base)) { l in l[0].tilt = 0.5; l[0].patternMiss = true; l[0].notesRing = true; l[1].euclidFrom = 0; l[1].euclidFromOffset = 2; l[1].tilt = -1; l[1].patternMiss = true
                                                         l[2].euclidFrom = 1; l[2].notesRing = true; l[3].euclidFrom = 0; l[3].patternMiss = true } }),
            ("EUCLID INTERLOCK", { self.preset("EUCLID INTERLOCK") }), ("TILT PHRASE", { self.preset("TILT PHRASE") }), ("EUCLID RATES", { self.preset("EUCLID RATES") }),
        ]
        // test 3: the sources, alone and mixed
        let mixes: [(String, [UInt8])] = drums ? [] : [("MIDI IN", [midi, midi, midi, midi]), ("PICK", [pick, pick, pick, pick]), ("KEY", [keyBit, keyBit, keyBit, keyBit]), ("grid 2", [two, two, two, two]), ("grid 1", [one, one, one, one]),
                                         ("one of each", [midi, pick, keyBit, two]), ("stacked", [midi | two, midi | pick | keyBit, one | keyBit, midi | one | pick | keyBit]), ("none", [0, 0, 0, 0])]
        for (n, m) in mixes { var d = preset(base); sources(&d, m); docs.append(("sources/" + n, bytes(d))) }
        for (n, make) in folds { docs.append(("fold/" + n, bytes(make()))) }      // last: what a document sends here depends on how long the host has been running, so the documents before these keep the lines they had

        var steps: [() -> Void] = []
        for doc in docs {
            steps.append {
                self.au.fullState = [key: doc.data]
                if !mini, let f = self.asMini { self.au.editDocument { fourfoldTakeIn(&$0, features: f) }; self.au.publishNowForTests() }
            }
            steps.append {
                let opened = now()
                self.playMini()
                fputs("MINI DOC \(doc.name): events=\(self.eventCount) hash=\(String(self.hash, radix: 16)) saved=\(UnreadableStateStore.fingerprint(canonical(bytes(now())))) bytes=\(canonical(bytes(now())).count)\n", stderr)
                let changed = self.asMini.map { f in var d = decoded(doc.data)!; return fourfoldTakeIn(&d, features: f) } ?? false
                if mini {
                    if now() != opened { check(false, "\(doc.name): eight bars changed the document") }
                    // §8.3, §9.2: until something is changed a host gets the session it gave; after that, the one on screen
                    if changed, saved() != doc.data { check(false, "\(doc.name): saved untouched, it is not the bytes that came in") }
                    if !drums, now().euclideousLinesResolved.contains(where: { $0.poolSrcMaskResolved != one }) { check(false, "\(doc.name): a lane is not on grid 1 alone") }
                    let l = now(); if l.euclideousLocksResolved.contains(where: { $0.isLocked }) || l.fourfoldSceneRevert != nil || l.fourfoldSeqOn != nil { check(false, "\(doc.name): a lock, REVERT or a sequence is still on") }
                    // MINI MELODIC 2 §9.2, §9.6: nothing is left to fold, no lane follows another, and LET RING is as it came
                    var again = l; if fourfoldTakeIn(&again) { check(false, "\(doc.name): something is left to take in") }
                    if l.euclideousLinesResolved.contains(where: { $0.fill2 != nil }) { check(false, "\(doc.name): a lane still has a second fill") }      // MINI SPLIT §8.2
                    if !own.euclidFrom, (0..<4).contains(where: { l.euclideousLinesResolved[$0].euclidFromResolved(ownLane: $0) != nil }) { check(false, "\(doc.name): a lane still follows another") }
                    if l.euclideousLinesResolved.map(\.notesRingResolved) != decoded(doc.data)!.euclideousLinesResolved.map(\.notesRingResolved) { check(false, "\(doc.name): LET RING is not as it came") }
                    self.au.editDocument { $0.euclideousKeyRoot = 7 }
                    if decoded(saved()) != now() { check(false, "\(doc.name): once something is changed, the save is not the user's") }
                    self.au.editDocument { $0.euclideousKeyRoot = l.euclideousKeyRoot }
                }
                // written back whole: opened again, it saves the same bytes (its own first save is in loaded form)
                let first = bytes(now())
                self.au.fullState = [key: first]
                if canonical(saved()) != canonical(first) { check(false, "\(doc.name): opened again and saved, the bytes differ: \(firstOther(first, saved()))") }
            }
        }
        // MINI MELODIC 2 tests 3 and 6, in Fourfold's own build: each of those documents plays 64 bars folded exactly as it plays them as saved (with what the Minis ferry's 8.3 and 9.3 change, in both), and the folded document, saved
        // and opened again as a session, is heard the same. (That the Mini itself folds so, and saves so, is the lines above: its notes and bytes are those of this run.)
        if !mini, let f = asMini, f.melodicMode {
            var plain = f; plain.tilt = true; plain.euclidFrom = true; plain.flipHits = true
            for doc in docs where doc.name.hasPrefix("fold/") {
                var asSaved: [String] = [], folded: [String] = []
                steps.append { self.au.fullState = [key: doc.data]; self.au.editDocument { fourfoldTakeIn(&$0, features: plain) }; self.au.publishNowForTests() }
                steps.append { asSaved = self.take { self.playMini(bars: 64, keys: false, settle: false) }; self.au.fullState = [key: doc.data]; self.au.editDocument { fourfoldTakeIn(&$0, features: f) }; self.au.publishNowForTests() }
                steps.append {
                    folded = self.take { self.playMini(bars: 64, keys: false, settle: false) }
                    check(!asSaved.isEmpty && self.firstOther(folded, asSaved) == nil, "\(doc.name): 64 bars folded are the 64 bars as saved (\(asSaved.count) messages)\(self.firstOther(folded, asSaved).map { ": " + $0 } ?? "")")
                    self.au.fullState = [key: bytes(now())]
                }
                steps.append {
                    let opened = self.take { self.playMini(bars: 64, keys: false, settle: false) }
                    check(self.firstOther(opened, folded) == nil, "…and saved so and opened in Fourfold it is heard the same\(self.firstOther(opened, folded).map { ": " + $0 } ?? "")")
                }
            }
        }
        steps.append { check(fromFiles >= 15, "\(fromFiles) saved \(drums ? "DRUM" : "MELODIC") documents from the repo's pins, and \(made.count + mixes.count) made here") }

        // ── what it lists
        steps.append {
            let names = self.au.factoryPresetNames(), all = EuclideousPresets.roster.map { $0.name }
            check(names == EuclideousPresets.listed(own).map { $0.name } && (mini || names.count == 63), "\(names.count) factory presets")
            check(self.au.factoryPresets?.map { $0.name } == names && self.au.factoryPresets?.allSatisfy { all[$0.number] == $0.name } == true, "each under Fourfold's own number")
            check(names.allSatisfy { fourfoldOpens(self.preset($0), features: own) }, "every one opens")
            check(FourfoldAudioUnit.componentDescription.componentSubType == FourfoldProduct.current.audioUnitSubtype.utf8.reduce(0) { ($0 << 8) | OSType($1) }, "its own subtype, \(FourfoldProduct.current.audioUnitSubtype)")
            check(self.au.parameterTree?.allParameters.count == fourfoldParams().count, "Fourfold's parameters, \(fourfoldParams().count) of them")
            check(self.au.midiOutputNames == FourfoldPorts.names, "Fourfold's outputs")
        }

        // ── test 14: a document of the other mode, on every road (Fourfold opens each)
        let mine = drums ? "DRUM LIMBS" : "STACK ROLES", used = drums ? "DRUM TOM FILL" : "RIFF WINDOWS", otherDoc = preset(drums ? "STACK STRUM" : "DRUM KIT ROTATION"), otherData = bytes(otherDoc)
        let otherPreset = "FF mini other check", minePreset = "FF mini own check"
        var before = PluginState.makeInit(), mineFile: Data?, fresh: FourfoldAudioUnit?, chosen: AUAudioUnitPreset?
        func isOther(_ d: PluginState) -> Bool { fourfoldDocumentIsDrum(d) != drums }
        steps.append { fresh = try? FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: []) }      // a host opening its saved session: a new instance, then its state, no page yet
        steps.append {
            before = fresh!.savedDocumentValue
            if mini { check(!isOther(before), "a new session is \(drums ? "DRUM" : "MELODIC")\(drums ? "" : ", every lane on grid 1"): \(before.euclideousLinesResolved.map { $0.poolSrcMaskResolved })") }
            fresh!.fullState = [key: otherData]
        }
        steps.append {
            let after = fresh!.savedDocumentValue, notice = fresh!.takeUnreadableNotice()
            if !mini {
                check(isOther(after) && notice == nil, "a new instance opens a session of either mode")
            } else {
                check(after == before, "a new instance given a session of the other mode keeps its new session")
                check(fresh!.fullState?[key] as? Data == otherData, "…and saves that session's own bytes back while nothing is changed")
                check(notice?.drum == .session && notice?.heldInPlace == true, "…and says so: \(notice?.message ?? "nothing")")
                // the page settling what it read (the restart-chain pin) is not a change
                fresh!.stabiliseDocument { fresh!.editDocument { $0.euclideousLines = $0.euclideousLinesResolved } }
                check(fresh!.fullState?[key] as? Data == otherData, "…also after the page has settled the new session")
                let second = bytes(self.preset(drums ? "RIFF WINDOWS" : "DRUM LIMBS"))
                fresh!.fullState = [key: second]
                check(fresh!.fullState?[key] as? Data == second, "a second one over the untouched one: its own bytes are the ones kept")
                fresh!.editDocument { $0.euclideousKeyRoot = 7 }
                check(decoded(fresh!.fullState?[key] as? Data) == fresh!.savedDocumentValue, "once something is changed, the save is the user's")
            }
            fresh = nil
            self.au.resetToFreshInit(); self.au.loadFactoryPreset(named: used)                                                       // a session in use
        }
        steps.append { before = now(); _ = self.au.takeUnreadableNotice(); self.au.fullState = [key: otherData] }
        steps.append {
            let notice = self.au.takeUnreadableNotice()
            if !mini { check(isOther(now()) && notice == nil, "it opens over a session in use") } else {
                check(now() == before && self.au.uiCurrentPreset() == used, "over a session in use it changes nothing")
                check(decoded(saved()) == before, "…and the next save is still the session in use")
                check(notice?.drum == .session && notice?.heldInPlace == false, "…and says so: \(notice?.message ?? "nothing")")
                // a session that was changed as it opened, nothing touched since: its bytes are held for the host, and a refused one must not take their place
                let come = bytes({ var d = self.preset(base); scenes(&d, middle: self.preset(base)); return d }())
                self.au.fullState = [key: come]; let shown = now()
                self.au.fullState = [key: otherData]
                check(now() == shown && saved() == come, "…nor over one that is still as it came"); _ = self.au.takeUnreadableNotice()
            }
            // user presets
            _ = PresetStore.save(otherDoc, as: otherPreset); _ = PresetStore.save(self.preset(mine), as: minePreset); mineFile = PresetStore.rawData(for: minePreset)
            self.au.loadPreset(named: minePreset)
        }
        steps.append {
            var want = self.preset(mine); fourfoldTakeIn(&want)
            check(now().euclideousLinesResolved == want.euclideousLinesResolved && self.au.currentPreset?.name == minePreset, "a preset of its own mode loads from LOAD")
            check(mineFile != nil && PresetStore.rawData(for: minePreset) == mineFile, "…and its file is as it was")
            before = now(); chosen = self.au.currentPreset
            self.au.loadPreset(named: otherPreset)
        }
        steps.append {
            if !mini { check(isOther(now()) && self.au.currentPreset?.name == otherPreset, "one of the other mode loads from LOAD") } else {
                check(now() == before && self.au.currentPreset === chosen && self.au.uiCurrentPreset() == minePreset && self.au.takeUnreadableNotice() == nil, "one of the other mode tapped in LOAD changes nothing, and says nothing")
            }
            self.au.loadPreset(named: minePreset)
        }
        steps.append { before = now(); chosen = self.au.currentPreset; self.au.currentPreset = self.au.userPresets.first { $0.name == otherPreset } }
        steps.append {
            if !mini { check(isOther(now()) && self.au.currentPreset?.name == otherPreset, "one loads from the host's menu") } else {
                let notice = self.au.takeUnreadableNotice()
                check(now() == before && self.au.currentPreset === chosen, "one from the host's menu changes nothing, nor the host's choice")
                check(notice?.drum == .preset, "…and says so: \(notice?.message ?? "nothing")")
            }
            self.au.loadPreset(named: minePreset)
        }
        steps.append { before = now(); if let p = self.au.userPresets.first(where: { $0.name == otherPreset }), let s = try? self.au.presetState(for: p) { self.au.fullState = s } else { check(false, "no stored preset to read") } }
        steps.append {
            if !mini { check(isOther(now()), "a preset's stored state opens as a session") } else {
                check(now() == before && self.au.takeUnreadableNotice()?.drum == .session, "a preset's stored state, set as a session, changes nothing, and says so")
            }
            // …and a Mini's own preset, saved and read as Fourfold reads it
            self.au.loadPreset(named: minePreset)
        }
        steps.append {
            check(self.au.savePreset(named: minePreset) && PresetStore.load(minePreset) == now(), "a preset saved here is the document on screen")
            self.au.deletePreset(named: otherPreset); self.au.deletePreset(named: minePreset)
        }

        /// Everything a keyboard can send, one message every 70 ms.
        let send: (Int) -> Void = { i in
            let all: [[UInt8]] = [[0x90, 61, 100], [0xB0, 64, 127], [0xE0, 0, 100], [0xB0, 1, 90], [0xD0, 80], [0xC0, 5], [0xA0, 61, 70], [0x80, 61, 0], [0xB0, 64, 0], [0xB0, 123, 0]]
            if i % 7 == 0 { var m = all[(i / 7) % all.count]; self.au.scheduleMIDIEventBlock?(AUEventSampleTimeImmediate, 0, m.count, &m) }
        }
        if !mini, asMini == nil {       // test 4's control: Fourfold hears the same messages, or the Minis' check would say nothing
            steps.append { self.au.fullState = [key: docs[0].data] }
            steps.append {
                let still = self.take { self.playMini(keys: false) }, again = self.take { self.playMini(keys: false) }, played = self.take { self.playMini(during: send) }
                check(self.firstOther(still, again) == nil && self.firstOther(still, played) != nil, "Fourfold plays one session alike twice, and hears a keyboard: \(self.firstOther(still, played) ?? "it does not")")
            }
        }
        // ── test 6: nothing bites
        if mini {
            steps.append {
                var d = self.preset(base); scenes(&d, middle: self.preset(base)); locked(&d); d.fourfoldSeqOn = true
                self.au.fullState = [key: bytes(d)]
            }
            steps.append {
                let l = now(); check(!l.euclideousLocksResolved.contains { $0.isLocked } && l.fourfoldSceneRevert == nil && l.fourfoldSeqOn == nil && l.fourfoldScenes != nil, "locked lanes, REVERT and a running sequence are off as it opens, and its scenes are kept")
                self.au.editDocument { var ls = $0.euclideousLinesResolved; for i in 0..<4 { ls[i].steps = 11 + i; ls[i].pulses = 3 + i }; $0.euclideousLines = ls }
                before = now(); self.playMini(bars: 64)
                check(now() == before, "an edit of all four lanes is still in the document 64 bars later")
            }
            // ── every road: the document arrives as a session would bring it, and is HEARD so. Each plays against the same document set as a host's session, whose take-in and sound the lines above prove.
            let hard: () -> PluginState = {
                var d = self.preset(base); if !drums { d = lanes(d) { l in l[1].euclidFrom = 0; l[1].euclidFromOffset = 2; l[2].patternMiss = true; l[3].tilt = -1; l[0].notesRing = true } }      // MINI MELODIC 2 §9: …and everything it folds
                scenes(&d, middle: self.preset(base)); locked(&d); d.fourfoldSeqOn = true; if !drums { sources(&d, [midi, pick, keyBit, two]) }
                d = second(d, loop: 8, which: 2)      // MINI SPLIT §8.2: …and a second fill on every lane
                return d
            }
            let roads: [(String, () -> Void)] = [
                ("LOAD, a user preset", { _ = PresetStore.save(hard(), as: minePreset); self.au.loadPreset(named: minePreset) }),
                ("the host's menu, a user preset", { self.au.currentPreset = self.au.userPresets.first { $0.name == minePreset } }),
                ("LOAD, a factory preset", { self.au.loadFactoryPreset(named: mine) }),
                (drums ? "LOAD, a second factory preset" : "LOAD, a factory preset whose lanes follow and flip", { self.au.loadFactoryPreset(named: drums ? used : "EUCLID INTERLOCK") }),
                ("the host's menu, a factory preset", { self.au.currentPreset = self.au.factoryPresets?.last }),
                ("a new session", { self.au.loadNewSession() }),
            ]
            for (name, load) in roads {
                var road: [String] = [], came = PluginState.makeInit()
                steps.append { self.au.fullState = [key: docs[0].data] }      // something else first
                steps.append { load() }
                steps.append {
                    came = now(); var again = came
                    check(!fourfoldTakeIn(&again) && fourfoldOpens(came), "\(name): nothing is left to take in")
                    road = self.take { self.playMini(keys: false) }
                    self.au.fullState = [key: bytes(came)]
                }
                steps.append {
                    let session = self.take { self.playMini(keys: false) }
                    check(!road.isEmpty && self.firstOther(road, session) == nil, "…and it is heard as that document set as a session is (\(road.count) messages)\(self.firstOther(road, session).map { ": " + $0 } ?? "")")
                }
            }
            steps.append { self.au.deletePreset(named: minePreset) }
            // ── test 4: no input
            steps.append {
                self.au.fullState = [key: docs[0].data]
            }
            steps.append {
                before = now(); let still = self.take { self.playMini(keys: false) }, played = self.take { self.playMini(keys: true, during: send) }
                if let at = self.firstOther(still, played) { check(false, "with a keyboard: \(at)") }
                check(!still.isEmpty && played == still, "notes, pedal, CCs, pressure, program changes, pitch bend and all-notes-off change nothing it sends (\(still.count) messages)")
                check(now() == before && self.au.kernelDiagnostics().panics == 0, "…and nothing stored")
                self.hash = 0; self.eventCount = 0; send(0); send(7); send(14); for _ in 0..<50 { self.render(480) }
                check(self.eventCount == 0, "…nor, stopped, does anything come out")
                self.tempo = 90; self.playMini(keys: false); let slow = self.eventCount; self.tempo = 120
                check(slow > 0 && slow < still.count, "the host's play, stop and tempo work: \(slow) messages at 90, \(still.count) at 120")
                self.au.parameterTree?.parameter(withAddress: 0)?.setValue(5, originator: nil)
            }
            steps.append { check(now().euclideousKeyRoot == 5, "a parameter the host sets reaches the document") }
        }
        func run(_ i: Int) {
            if i == steps.count { fputs("MINI CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks, \(docs.count) documents, \(FourfoldProduct.current.name)\(mini ? "" : asMini == nil ? "" : " as a Mini \(drums ? "Drums" : "Melodic") takes them")\n", stderr); exit(fails == 0 ? 0 : 1) }
            steps[i]()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { run(i + 1) }
        }
        run(0)
    }
}
