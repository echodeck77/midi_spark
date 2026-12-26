//  InstanceChecks.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §1, §2 on the REAL audio units, with no page (`sh Scripts/fourfold-harness/run.sh --instances`): who is on the list and when, the ID a host saves beside the session, and the Controller's own unit.
//  The list's rules alone are in `FourfoldInstancesTests`; two plug-ins in one real extension under a real host are in `two-plugins.sh`.

import AudioToolbox
import AVFoundation
import Foundation

extension Host {
    func instanceChecks() {
        timer?.invalidate()
        let list = FourfoldInstanceList.shared, doc = "com.paulbarrett.fourfold.document", key = "com.paulbarrett.fourfold.instance"
        var fails = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; fputs("INSTANCES \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
        final class Ear { var told = 0 }
        let ear = Ear(); list.watch(ear) { [weak ear] in ear?.told += 1 }
        func unit(joins: Bool = true) -> FourfoldAudioUnit { let u = try! FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: []); u.joinsInstances = joins; return u }
        func prepare(_ u: AUAudioUnit) { try! u.allocateRenderResources() }
        func id(_ s: [String: Any]?) -> String? { s?[key] as? String }
        func session(_ s: [String: Any]?) -> PluginState? { (s?[doc] as? Data).flatMap { try? JSONDecoder().decode(PluginState.self, from: $0) } }
        /// Everything but the document's bytes and the ID (JSON has no order of its own, so documents are compared as documents).
        func rest(_ s: [String: Any]?) -> NSDictionary { ((s ?? [:]).filter { $0.key != doc && $0.key != key }) as NSDictionary }
        /// …and as the document this build makes of it (opening one tidies it, with or without an ID).
        func opened(_ s: [String: Any]?) -> PluginState? { let u = unit(joins: false); u.fullState = s; return session(u.fullState) }
        // the sessions saved by earlier builds that the project keeps for its as-saved pins
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let old = ["as-saved", "as-saved-out"].flatMap { d in ((try? FileManager.default.contentsOfDirectory(at: folder.appendingPathComponent(d), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" && (try? JSONDecoder().decode(PluginState.self, from: Data(contentsOf: $0))) != nil }.sorted { $0.path < $1.path } }      // (one of them is a scene, not a session)
        func controller() -> FourfoldControllerAudioUnit { try! FourfoldControllerAudioUnit(componentDescription: AudioComponentDescription(componentType: kAudioUnitType_MIDIProcessor, componentSubType: FourfoldControllerAudioUnit.subType, componentManufacturer: 0x50427274, componentFlags: 0, componentFlagsMask: 0)) }
        func sides(_ c: FourfoldControllerAudioUnit?) -> [String?] { [c?.state.connected(.left)?.id, c?.state.connected(.right)?.id] }
        func kept(_ s: [String: Any]?) -> [String: String]? { s?["com.paulbarrett.fourfold.controller"] as? [String: String] }
        var controllers: [String: FourfoldControllerAudioUnit] = [:], choice: [String: Any]?, melody: [String: Any]?, drums: [String: Any]?
        var units: [String: FourfoldAudioUnit] = [:], saved: [String: Any]?, told = 0, first: String?, plainOut: [[String: Any]?] = []
        let hostPreset = AUAudioUnitPreset(); hostPreset.number = 3; hostPreset.name = "x"
        let steps: [() -> Void] = [
            { units["app"] = unit(joins: false); prepare(units["app"]!); units["looked at"] = unit() },
            { check(list.count == 0, "the app's own Fourfold joins no list, and neither does one a host only looks at")
              check(id(units["app"]!.fullState) == nil && id(units["looked at"]!.fullState) == nil, "…and nothing is saved for them")
              units["1"] = units.removeValue(forKey: "looked at"); prepare(units["1"]!) },
            { first = id(units["1"]!.fullState)
              check(list.count == 1 && FourfoldInstanceID.valid(first) != nil, "prepared for playing, it is on the list and has an ID (\(first ?? "none"))"); check(ear.told == 1, "who watches was told once")
              check(rest(units["1"]!.fullState).isEqual(rest(units["app"]!.fullState)), "beside the ID the host saves exactly what it did: \(rest(units["1"]!.fullState).allKeys.map { "\($0)" }.sorted())")
              units["1"]!.editDocument { $0.euclideousKeyRoot = 5 } },
            // ── a session opened again, a copy, and the two orders a host can do it in
            { saved = units["1"]!.fullState; units["copy"] = unit(); units["copy"]!.fullState = saved; prepare(units["copy"]!) },
            { check(list.count == 2 && id(units["copy"]!.fullState) != first && id(units["1"]!.fullState) == first, "a copy made by the host gets an ID of its own; the first keeps its own")
              check(session(units["copy"]!.fullState) == opened(saved) && opened(saved) != nil, "…and the copy's session is the one it was given")
              told = ear.told; autoreleasepool { units["copy"] = nil } },
            { check(list.count == 1 && ear.told == told + 1, "let go by its host, it is gone from the list, and who watches knows"); autoreleasepool { units["1"] = nil } },
            { units["copy"] = unit(); prepare(units["copy"]!); units["1"] = unit(); units["1"]!.fullState = saved; prepare(units["1"]!) },
            // …and in a host that is still running (review 2026-12-26): the new one comes while the old one has the ID
            { check(id(units["1"]!.fullState) == first, "the session opened again: the same instance"); units["again"] = unit(); units["again"]!.fullState = saved; prepare(units["again"]!) },
            { check(id(units["again"]!.fullState) != first && id(units["1"]!.fullState) == first, "(opened again beside the old one, it is a stranger…)"); told = ear.told; autoreleasepool { units["1"] = units.removeValue(forKey: "again") } },
            { check(id(units["1"]!.fullState) == first && list.count == 2 && ear.told > told, "…until the old one is let go: then it is the instance that was saved, and who watches is told")
              units["again"] = units.removeValue(forKey: "1"); units["again"]!.deallocateRenderResources(); units["1"] = unit(); units["1"]!.fullState = saved; prepare(units["1"]!) },
            { }, { }, { }, { }, { }, { },                                                              // 1.2 s
            { check(list.live.first { $0.instanceID == first } === units["1"] && id(units["again"]!.fullState) == first, "the old one only stopped, and kept: the new one has the ID a second later, and the old one would still be saved with its own"); prepare(units["again"]!) },
            { check(list.live.first { $0.instanceID == first } === units["again"] && id(units["1"]!.fullState) != first && list.count == 3, "…and started again after all, the old one has it: the other was a copy"); autoreleasepool { units["again"] = nil; units["1"] = nil } },
            { units["1"] = unit(); prepare(units["1"]!) },
            { check(id(units["1"]!.fullState) != first, "(prepared before its session comes: it has one of its own)"); told = ear.told
              let s = saved; DispatchQueue.global().async { units["1"]!.fullState = s } },
            { check(id(units["1"]!.fullState) == first && ear.told == told + 1, "…and takes the session's when that comes, from a background thread as hosts do; who watches is told")
              // ── only the first session brings an ID
              var other = saved!; other[key] = "00000000000000ff"; units["1"]!.fullState = other },
            { check(id(units["1"]!.fullState) == first, "a host's preset saved from another instance does not turn this one into that")
              units["1"]!.currentPreset = units["1"]!.factoryPresets?.first },
            { check(id(units["1"]!.fullState) == first, "nor does a factory preset"); try? units["1"]!.saveUserPreset(hostPreset)
              let p = try? units["1"]!.presetState(for: hostPreset); check(p != nil && id(p) == nil, "a preset saved in Fourfold holds no ID"); try? units["1"]!.deleteUserPreset(hostPreset)
              // ── an old session has none; one that can't be read still brings its own
              var plain = saved!; plain[key] = nil; units["old"] = unit(); units["old"]!.fullState = plain; prepare(units["old"]!)
              units["damaged"] = unit(); units["damaged"]!.fullState = [doc: Data("not a session".utf8), key: "00000000000000dd"]; prepare(units["damaged"]!) },
            { check(FourfoldInstanceID.valid(id(units["old"]!.fullState)) != nil && session(units["old"]!.fullState) == opened(saved), "an old session gets an ID as it opens, and nothing else about it changes")
              let d = units["damaged"]!.fullState; check(id(d) == "00000000000000dd" && d?[doc] as? Data == Data("not a session".utf8), "a session this build can't read is kept as it came, with its ID")
              // ── a host stops and starts a unit, for a new sample rate or for good
              told = ear.told; units["1"]!.deallocateRenderResources(); prepare(units["1"]!) },
            { }, { }, { }, { }, { }, { },                                                              // 1.2 s
            { check(list.count == 4 && ear.told == told, "stopped and started at once it never leaves"); units["1"]!.deallocateRenderResources() },
            { check(list.count == 4, "(not at once…)") }, { }, { }, { }, { }, { },
            { check(list.count == 3 && ear.told == told + 1, "stopped for good, it leaves"); prepare(units["1"]!) },
            { check(list.count == 4 && id(units["1"]!.fullState) == first, "…and comes back as itself"); told = ear.told
              // ── what the Controller will show of it
              units["1"]!.editDocument { $0.euclideousLines = euclideousSetSessionMode($0.euclideousLinesResolved, drum: true) }
              check(ear.told == told + 1 && list.unit(withID: first!)?.isDrumSession == true, "MELODIC to DRUM is told in the same turn"); units["1"]!.editDocument { $0.euclideousKeyRoot = 7 }; check(ear.told == told + 1, "…and another edit is not")
              units["1"]!.contextName = "Drums"; check(ear.told == told + 2 && list.unit(withID: first!)?.hostName == "Drums", "so is the name its host gives it")
              autoreleasepool { units = units.filter { $0.key == "app" } } },
            // ── every session the project keeps from earlier builds: opened by an instance with an ID and by one without, saved again
            { check(list.count == 0, "all let go: the list is empty")
              for f in old { autoreleasepool { let u = unit(joins: false); u.fullState = [doc: try! Data(contentsOf: f)]; plainOut.append(u.fullState) } } },
            { var same = 0, ids = Set<String>()
              for (f, was) in zip(old, plainOut) { autoreleasepool { let u = unit(); u.fullState = [doc: try! Data(contentsOf: f)]; u.instanceID = u.instanceID ?? FourfoldInstanceID.fresh(); let now = u.fullState
                  if session(now) != nil, session(now) == session(was), rest(now).isEqual(rest(was)), let i = id(now) { same += 1; ids.insert(i) } else { fputs("INSTANCES      \(f.lastPathComponent) differs\n", stderr) } } }
              check(old.count > 100 && same == old.count && ids.count == old.count, "\(same) of \(old.count) sessions from earlier builds, opened and saved again: the ID is new, and nothing else is") },
            // ── the Controller's unit: silent, empty, and never on the list
            { let c = controller()
              var sent = 0; c.midiOutputEventBlock = { _, _, _, _ in sent += 1; return noErr }; c.maximumFramesToRender = 4096; prepare(c)
              check(c.midiOutputNames == ["CONTROL"] && (c.parameterTree?.allParameters.isEmpty ?? true) && (c.factoryPresets?.isEmpty ?? true) && !c.supportsUserPresets, "the Controller: one MIDI output, CONTROL; no parameters, no presets")
              check(c.fullState?[doc] == nil && c.fullState?[key] == nil, "…it saves nothing of a Fourfold's")
              let fmt = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!, b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 4096)!, block = c.renderBlock, watch = AllocWatch.install(); AllocWatch.reset()
              var loud = false, bad = 0, first = (0, 0)
              for i in 0..<20_008 { if i == 8 { first = AllocWatch.counts; AllocWatch.report(prefix: "INSTANCES      first buffers "); AllocWatch.reset() }          // (the first ones of a run set the runtime up, as in the audit of Fourfold's own)
                  var flags = AudioUnitRenderActionFlags(), ts = AudioTimeStamp(); ts.mSampleTime = Double(i * 256); ts.mFlags = .sampleTimeValid; b.frameLength = [64, 256, 1024, 4096][i % 4]
                  for ch in 0..<2 { b.floatChannelData![ch][Int(b.frameLength) - 1] = 1 }
                  let l = b.mutableAudioBufferList, n = b.frameLength; AllocWatch.begin(); let err = block(&flags, &ts, n, 0, l, nil); AllocWatch.end(); if err != noErr { bad += 1 }
                  for ch in 0..<2 where b.floatChannelData![ch][Int(b.frameLength) - 1] != 0 { loud = true } }
              check(watch && AllocWatch.counts == (0, 0) && bad == 0, "…20,000 buffers of 64 to 4096: \(AllocWatch.counts.allocs) allocations, \(AllocWatch.counts.frees) frees (the first 8: \(first.0), \(first.1))"); AllocWatch.report(prefix: "INSTANCES      after them "); check(!loud && sent == 0, "…silence, and not one message")
              check(list.count == 0, "…and it is on no list") },
            // ── §3 which two it shows, with no window
            { controllers["a"] = controller(); units["drums"] = unit(); units["drums"]!.editDocument { $0.euclideousLines = euclideousSetSessionMode($0.euclideousLinesResolved, drum: true) }; units["melody"] = unit(); units["other"] = unit()
              prepare(units["melody"]!); prepare(units["drums"]!); prepare(units["other"]!) },
            { melody = units["melody"]!.fullState; drums = units["drums"]!.fullState; let want = [id(melody), id(drums)]
              check(sides(controllers["a"]) == want, "a Controller that was there first fills itself: the first MELODIC left, the first DRUM right"); choice = controllers["a"]!.fullState
              check(kept(choice) == ["left": id(melody)!, "right": id(drums)!], "…and its host saves the two IDs: \(kept(choice) ?? [:])")
              controllers["b"] = controller(); let s = choice; DispatchQueue.global().async { controllers["b"]!.fullState = s; let at = kept(controllers["b"]!.fullState); DispatchQueue.main.async { check(at == kept(s), "asked for again at once, on the host's own thread, it is what was given") } } },
            { check(sides(controllers["b"]) == [id(melody), id(drums)], "a second Controller given the same session shows the same two"); controllers["b"]!.state.choose(id(drums)!, .left)
              check(sides(controllers["b"]) == [id(drums), id(melody)] && sides(controllers["a"]) == [id(melody), id(drums)] && kept(controllers["b"]!.fullState) == ["left": id(drums)!, "right": id(melody)!], "choosing the other side's swaps, in that Controller only, and is saved")
              check(session(units["melody"]!.fullState) == session(melody) && session(units["drums"]!.fullState) == session(drums), "choosing changes nothing in either instance")
              // everything closed; the session opened again: the Controller first, a stranger, then the two, the wrong way round
              autoreleasepool { controllers = [:]; units = units.filter { $0.key == "app" } } },
            { check(list.count == 0, "all let go"); controllers["a"] = controller(); controllers["a"]!.fullState = choice; units["other"] = unit(); prepare(units["other"]!) },
            { check(sides(controllers["a"]) == [nil, nil] && kept(controllers["a"]!.fullState) == kept(choice), "opened again, it waits for its two and takes no other"); units["drums"] = unit(); prepare(units["drums"]!); units["drums"]!.fullState = drums },
            { check(sides(controllers["a"]) == [nil, id(drums)], "the first of them comes: that side connects"); units["melody"] = unit(); units["melody"]!.fullState = melody; prepare(units["melody"]!) },
            { check(sides(controllers["a"]) == [id(melody), id(drums)], "…and the other"); autoreleasepool { units["melody"] = nil } },
            { check(sides(controllers["a"]) == [nil, id(drums)] && kept(controllers["a"]!.fullState) == kept(choice), "one is taken away: a dash, and its ID is kept"); units["melody"] = unit(); units["melody"]!.fullState = melody; prepare(units["melody"]!) },
            { check(sides(controllers["a"]) == [id(melody), id(drums)], "(it is back)") },
            // ── new ones made where the old one was in memory: strangers all the same (none of them holds its ID)
            { var again = 0, taken = 0, tries = 0
              while again < 5, tries < 400 { tries += 1
                  let was = units["melody"].map { ObjectIdentifier($0) }
                  autoreleasepool { units["melody"] = nil }; list.sweep()
                  units["new"] = unit(); prepare(units["new"]!); if units["new"].map({ ObjectIdentifier($0) }) == was { again += 1 }
                  if sides(controllers["a"]) != [nil, id(drums)] || kept(controllers["a"]!.fullState) != kept(choice) { taken += 1 }
                  autoreleasepool { units["new"] = nil }; list.sweep(); units["melody"] = unit(); units["melody"]!.fullState = melody; prepare(units["melody"]!) }
              check(again > 0 && taken == 0, "a new one in its place in memory (\(again) times in \(tries)): the side waits on (\(taken) taken)") },
            { check(sides(controllers["a"]) == [id(melody), id(drums)], "…and it is there again when that comes back"); weak var gone = controllers["a"]; autoreleasepool { controllers = [:] }; check(gone == nil && list.count == 3, "a Controller taken away is let go, and changes nothing in them")
              check(session(units["melody"]!.fullState) == opened(melody) && session(units["drums"]!.fullState) == opened(drums), "…nor did anything it did") },
        ]
        func run(_ i: Int) {
            if i == steps.count { fputs("INSTANCE CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks\n", stderr); exit(fails == 0 ? 0 : 1) }
            steps[i]()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { run(i + 1) }
        }
        run(0)
    }
}
