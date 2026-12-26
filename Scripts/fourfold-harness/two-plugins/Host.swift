//  Host.swift — the host of `Scripts/fourfold-harness/two-plugins.sh` (FOURFOLD CONTROLLER, ferry 2026-12-24, §6). A real host: it knows nothing of Fourfold's code, finds the plug-ins in the system's list, loads them out of process as AUM does,
//  and asks what they can see over the dev builds' message channel. `--first` makes a session and saves it; `--again` opens that session after everything was killed, and asks for no window before the end.
//  `--older` opens it with a build from before the ferry, installed in the new one's place (by hand: no script does it).

import AVFoundation
import CoreAudioKit
import UIKit

func code(_ s: String) -> OSType { s.utf8.reduce(0) { $0 << 8 | OSType($1) } }

@main final class Host: UIResponder, UIApplicationDelegate {
    var window: UIWindow?, units: [(name: String, au: AUAudioUnit)] = [], fails = 0, checks = 0
    let key = "com.paulbarrett.fourfold.instance", saved = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("session.plist")

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds); window!.rootViewController = UIViewController(); window!.rootViewController!.view.backgroundColor = .darkGray; window!.makeKeyAndVisible()
        let isAgain = CommandLine.arguments.contains("--again"), isOlder = CommandLine.arguments.contains("--older")
        Task { @MainActor in
            if isOlder { await self.older() } else if isAgain { await self.again() } else { await self.first() }
            print("TWO \(self.fails == 0 ? "PASS" : "FAIL (\(self.fails))") — \(self.checks) checks\nTWO DONE"); fflush(stdout)
        }
        return true
    }
    func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { fails += 1 }; print("TWO \(ok ? "ok  " : "FAIL") \(what)"); fflush(stdout) }
    func desc(_ sub: String) -> AudioComponentDescription { AudioComponentDescription(componentType: code("aumi"), componentSubType: code(sub), componentManufacturer: code("PBrt"), componentFlags: 0, componentFlagsMask: 0) }
    func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    func found() -> [String] { ["Frfd", "Frfc"].flatMap { AVAudioUnitComponentManager.shared().components(matching: desc($0)) }.map { "\($0.manufacturerName): \($0.name)" } }

    /// As a host opens a saved session: the unit, then its state, then ready to play — or ready first (`prepareFirst`).
    @discardableResult func load(_ name: String, _ sub: String, _ state: [String: Any]? = nil, prepareFirst: Bool = false) async -> AUAudioUnit? {
        do {
            let au = try await AUAudioUnit.instantiate(with: desc(sub), options: .loadOutOfProcess)
            au.transportStateBlock = { f, _, _, _ in f?.pointee = []; return true }; au.midiOutputEventBlock = { _, _, _, _ in noErr }
            if prepareFirst { try au.allocateRenderResources() }
            if let state { au.fullState = state }
            if !prepareFirst { try au.allocateRenderResources() }
            units.append((name, au)); return au
        } catch { check(false, "\(name) could not be loaded: \(error)"); return nil }
    }
    struct Seen { var process = 0, instances = -1, ids: [String] = [], names: [String] = [], sides: [String] = [] }
    func ask(_ au: AUAudioUnit) async -> Seen {
        let channel = au.messageChannel(for: "fourfold.readout")
        return await withCheckedContinuation { c in DispatchQueue.global().async {
            let r = channel.callAudioUnit?([:]) ?? [:]
            c.resume(returning: Seen(process: r["process"] as? Int ?? 0, instances: r["instances"] as? Int ?? -1, ids: r["ids"] as? [String] ?? [], names: r["names"] as? [String] ?? [], sides: [r["left"], r["right"]].compactMap { $0 as? String }))
        } }
    }
    func unit(_ n: String) -> AUAudioUnit { units.first { $0.name == n }!.au }
    func id(_ n: String) -> String { unit(n).fullState?[key] as? String ?? "none" }
    /// What all of them say, which must be one answer.
    func all(_ want: Int, _ when: String) async -> Seen {
        await wait(0.6); var got: [Seen] = []; for u in units { got.append(await ask(u.au)) }
        check(Set(got.map { $0.process }).count == 1 && got[0].process != 0 && got[0].process != Int(getpid()), "\(when): one process in all \(units.count) (\(got.map { $0.process }))")
        check(got.allSatisfy { $0.instances == want } && Set(got[0].ids).count == want, "\(when): INSTANCES reads \(want) in all \(units.count) (\(got.map { $0.instances }))")
        return got[0]
    }

    func first() async {
        for _ in 0..<60 where found().count != 2 { await wait(0.5) }
        check(found() == ["Paul Barrett: Fourfold Euclidean Sequencer", "Paul Barrett: Fourfold Controller"], "the system lists both: \(found())")
        await load("melody", "Frfd"); await load("controller", "Frfc"); await load("drums", "Frfd"); guard units.count == 3 else { return }
        check(unit("melody").midiOutputNames == ["All", "Out_A", "Out_B", "Out_C", "Out_D"], "Fourfold's outputs as before: \(unit("melody").midiOutputNames)")
        check(unit("controller").midiOutputNames == ["CONTROL"], "the Controller's one: \(unit("controller").midiOutputNames)")
        check(unit("melody").parameterTree?.allParameters.count == 72 && (unit("controller").parameterTree?.allParameters.isEmpty ?? true), "72 host parameters on Fourfold, none on the Controller")
        _ = await all(2, "two Fourfolds and a Controller"); await load("third", "Frfd"); _ = await all(3, "a third")
        unit("melody").contextName = "Melody track"; let named = await all(3, "a name from the host"); check(named.names.contains("Melody track"), "…reaches the list: \(named.names)")
        units.removeAll { $0.name == "third" }; await wait(1); let two = await all(2, "the third taken away")
        check(Set(two.ids) == [id("melody"), id("drums")], "the IDs on the list are the ones the host saves")
        await load("copy", "Frfd", unit("drums").fullState); await wait(0.6); let ids = (id("drums"), id("copy")); check(ids.0 != ids.1 && ids.1 != "none", "a copy gets an ID of its own, as it joins: \(ids)"); units.removeAll { $0.name == "copy" }; await wait(1)
        let shown = await ask(unit("controller")).sides; check(shown == [id("melody"), id("drums")], "the Controller, loaded between them, shows both: \(shown)")
        var out: [String: Any] = ["process": two.process]; for u in units { out[u.name] = u.au.fullState }
        check((out as NSDictionary).write(to: saved, atomically: true), "the session is saved")
    }
    /// The older build is given each saved instance twice, as it was saved and with the ID taken out: it must make the same of both.
    func older() async {
        guard let s = NSDictionary(contentsOf: saved) as? [String: Any] else { check(false, "no saved session"); return }
        for n in ["melody", "drums"] { let with = s[n] as? [String: Any]; var without = with; without?[key] = nil; await load(n, "Frfd", with); await load(n + " without", "Frfd", without) }
        guard units.count == 4 else { return }
        await wait(1)
        func session(_ n: String) -> NSDictionary? { (unit(n).fullState?["com.paulbarrett.fourfold.document"] as? Data).flatMap { try? JSONSerialization.jsonObject(with: $0) as? NSDictionary } }
        for n in ["melody", "drums"] {
            check(((s[n] as? [String: Any])?[key] as? String) != nil && session(n) != nil && session(n) == session(n + " without"), "an older build opens \(n) as if it had no ID (\(session(n)?.count ?? 0) fields the same)")
            check(id(n) == "none", "…and saves none")
        }
    }
    /// The same session opened again without the host being quit: whichever way the old instances go, the new ones are the ones that were saved, and the new Controller has them on its sides. (Adversarial review 2026-12-26: they used to come back with new IDs, and both sides read "–".)
    func reopened() async {
        guard let s = NSDictionary(contentsOf: saved) as? [String: Any] else { return }
        func state(_ n: String) -> [String: Any]? { s[n] as? [String: Any] }
        func open() async { await load("controller", "Frfc", state("controller")); await load("drums", "Frfd", state("drums"), prepareFirst: true); await load("melody", "Frfd", state("melody")) }
        let want = ["melody", "drums"].map { state($0)?[key] as? String ?? "none" }
        var old = units; units = []; await open(); await wait(0.5); let between = [id("melody"), id("drums")]; check(!between.contains(want[0]) && !between.contains(want[1]), "opened again beside the old one: for a moment they are strangers"); _ = old.count; old = []
        await wait(2.5); check([id("melody"), id("drums")] == want, "the old one let go: they are the instances they were"); let two = await all(2, "the old one let go"); _ = two
        var sides = await ask(unit("controller")).sides; check(sides == want, "…and the new Controller shows both: \(sides)")
        old = units; units = []; for u in old { u.au.deallocateRenderResources() }; await wait(1.6); await open(); await wait(0.6)
        check([id("melody"), id("drums")] == want, "the old one stopped, and kept: the same at once"); sides = await ask(unit("controller")).sides; check(sides == want, "…on both sides: \(sides)"); old = []; await wait(1.5); sides = await ask(unit("controller")).sides; check(sides == want && [id("melody"), id("drums")] == want, "…and still when it is let go")
    }
    func again() async {
        guard let s = NSDictionary(contentsOf: saved) as? [String: Any] else { check(false, "no saved session"); return }
        func state(_ n: String) -> [String: Any]? { s[n] as? [String: Any] }
        await load("controller", "Frfc", state("controller")); await wait(0.4); let none = await ask(unit("controller")).sides; check(none == ["", ""], "the Controller, opened before its two, waits: \(none)")
        await load("drums", "Frfd", state("drums")); await load("melody", "Frfd", state("melody"), prepareFirst: true); guard units.count == 3 else { return }
        let two = await all(2, "the session opened again, with no window opened")
        check(two.process != s["process"] as? Int, "(in a new process: the old one is gone)")
        check(id("drums") == state("drums")?[key] as? String && id("melody") == state("melody")?[key] as? String && Set(two.ids) == [id("drums"), id("melody")], "both are the instances they were, whichever way round the host does it")
        let shown = await ask(unit("controller")).sides; check(shown == [id("melody"), id("drums")], "…and has found the same two again, each on its side")
        await reopened()
        for n in ["melody", "controller"] {                                      // …and only now the windows
            let vc = await withCheckedContinuation { c in unit(n).requestViewController { c.resume(returning: $0) } }
            check(vc != nil, "\(n) has a window")
            guard let vc, let root = window?.rootViewController else { continue }
            root.addChild(vc); vc.view.frame = n == "melody" ? CGRect(x: 20, y: 60, width: 760, height: 480) : CGRect(x: 20, y: 560, width: 760, height: 300)
            root.view.addSubview(vc.view); vc.didMove(toParent: root)
        }
        await wait(3)
    }
}
