//  FourfoldInstancesTests.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §2, §8 test 2: the list of live instances and their IDs, with stand-ins for the audio unit. What the real unit does with them is checked without a page by `run.sh --restore`, and the
//  two plug-ins in one extension by `two-plugins.sh`.

import XCTest

final class FourfoldInstancesTests: XCTestCase {
    private final class Unit: FourfoldInstance {
        var instanceID: String?, hostName: String?, isDrumSession = false
        init(_ id: String? = nil) { instanceID = id }
    }
    /// Counts what it is told, and what the list held at that moment.
    private final class Ear { var told = 0, counts: [Int] = []; func hear(_ l: FourfoldInstanceList) { l.watch(self) { [weak self, weak l] in self?.told += 1; self?.counts.append(l?.count ?? -1) } } }
    private let a = "00000000000000aa", b = "00000000000000bb"

    func testAnInstanceJoinsOnceGetsAnIDAndLeaves() {
        let list = FourfoldInstanceList(), ear = Ear(), u = Unit(), v = Unit(b); ear.hear(list)
        list.join(u); list.join(u); list.join(v)
        XCTAssertEqual(list.count, 2, "joining again changes nothing"); XCTAssertNotNil(FourfoldInstanceID.valid(u.instanceID)); XCTAssertEqual(v.instanceID, b, "one that has an ID keeps it")
        XCTAssertTrue(list.unit(withID: b) === v); XCTAssertNil(list.unit(withID: a)); XCTAssertTrue(list.live[0] === u, "in the order they joined")
        list.leave(u); list.leave(u); XCTAssertEqual(list.count, 1); XCTAssertEqual(ear.counts, [1, 2, 1], "told at once, once for each change")
        XCTAssertNotNil(u.instanceID, "it keeps its ID: it can come back"); let id = u.instanceID; list.join(u); XCTAssertEqual(u.instanceID, id); XCTAssertTrue(list.live[0] === u, "…in the place it had: FOURFOLD 1 and 2 don't change places because a host stopped one")
    }
    func testANewcomerWithAnIDThatIsTakenGetsANewOne() {                        // §2.4: a host that copies an instance copies its ID
        let list = FourfoldInstanceList(), first = Unit(a), copy = Unit(a); list.join(first, now: 0); list.join(copy, now: 100)
        XCTAssertEqual(first.instanceID, a, "the first keeps it"); XCTAssertNotEqual(copy.instanceID, a); XCTAssertNotNil(FourfoldInstanceID.valid(copy.instanceID)); XCTAssertTrue(list.unit(withID: a) === first)
        let own = copy.instanceID; list.leave(first, now: 200); list.sweep(now: 201); XCTAssertEqual(copy.instanceID, own, "taken away long after, the first leaves its ID to nobody")
    }
    /// Adversarial review 2026-12-26: a session opened again in a host that is still running. The new instance comes with the ID while the old one still has it; whichever way the old one goes, the ID is the new one's a moment later, and who watches is told.
    func testASessionOpenedAgainWhileTheOldOneIsStillThere() {
        // the old one is there, and is let go a moment later
        var old: Unit? = Unit(a); var list = FourfoldInstanceList(); let ear = Ear(); ear.hear(list); list.join(old!, now: 0); var new = Unit()
        list.given(new, a, now: 100); list.join(new, now: 101); XCTAssertNotEqual(new.instanceID, a); XCTAssertEqual(list.count, 2); let told = ear.told
        old = nil; list.sweep(now: 120); XCTAssertEqual(new.instanceID, a, "20 s later: a big session takes a while"); XCTAssertGreaterThan(ear.told, told); XCTAssertEqual(list.count, 1)
        // …it is stopped first, and let go later still
        old = Unit(a); list = FourfoldInstanceList(); list.join(old!, now: 0); new = Unit(); list.given(new, a, now: 100); list.join(new, now: 101); list.leave(old!, stopped: 105, now: 106); XCTAssertNotEqual(new.instanceID, a, "stopped only after the other came: it could be the first of two"); old = nil; list.sweep(now: 110); XCTAssertEqual(new.instanceID, a)
        // it had just been stopped, and its host keeps it: it is on its way out
        for left in [100.5, 99.5] { old = Unit(a); list = FourfoldInstanceList(); list.join(old!, now: 0); new = Unit()
            if left < 100 { list.leave(old!, stopped: 98.5, now: left) }; list.given(new, a, now: 100); if left > 100 { XCTAssertNil(new.instanceID, "(the second a stopped one is given to come back)"); list.leave(old!, stopped: 99.5, now: left) }
            XCTAssertEqual(new.instanceID, a); list.join(new, now: 102); XCTAssertEqual(new.instanceID, a); XCTAssertTrue(list.unit(withID: a) === new); XCTAssertEqual(list.count, 1); old = nil; list.sweep(now: 110); XCTAssertEqual(new.instanceID, a) }
        // nobody has it any more
        old = nil; list = FourfoldInstanceList(); new = Unit(); list.given(new, a, now: 0); XCTAssertEqual(new.instanceID, a); list.join(new, now: 1); XCTAssertEqual(new.instanceID, a)
    }
    /// …and one that its host has only stopped (its engine is off, the plug-in bypassed) still has its ID and its place, for as long as it lives.
    func testAStoppedInstanceKeepsItsIDFromACopy() {
        let list = FourfoldInstanceList(), first = Unit(a), other = Unit(b), copy = Unit(); list.join(first, now: 0); list.join(other, now: 1); list.leave(first, now: 50); XCTAssertTrue(list.asleep(a)); XCTAssertNil(list.unit(withID: a))
        list.given(copy, a, now: 100); list.join(copy, now: 101); XCTAssertNotEqual(copy.instanceID, a); list.join(first, now: 120); XCTAssertEqual(first.instanceID, a); XCTAssertFalse(list.asleep(a)); XCTAssertTrue(zip(list.live, [first, other, copy]).allSatisfy { $0 === $1 })
        // one that a host only looks at holds nothing
        let l = FourfoldInstanceList(), looked = Unit(), real = Unit(); l.given(looked, a, now: 0); l.given(real, a, now: 30); XCTAssertEqual(real.instanceID, a); l.join(real, now: 31); XCTAssertEqual(real.instanceID, a)
    }
    /// One that had only just been stopped as another came for its ID, and comes back all the same: it has it again, however that came about. (Found 2026-12-26 by `run.sh --grids`: after a host had rendered a track with another instance of the same session, the Controller's side would have
    /// read "–" for good.)
    func testAnInstanceThatComesBackHasItsIDAgain() {
        // rendered by another, which is then let go; or kept, stopped a second ago or just now
        for gone in 0..<3 {
            let list = FourfoldInstanceList(), track = Unit(a); list.join(track, now: 0); list.leave(track, stopped: 100, now: 101); var render: Unit? = Unit(); list.given(render!, a, now: 102); list.join(render!, now: 103)
            XCTAssertTrue(list.unit(withID: a) === render); XCTAssertEqual(track.instanceID, a, "a host that saves meanwhile saves the track with its own"); XCTAssertTrue(list.asleep(a))
            if gone == 0 { render = nil; list.sweep(now: 150) } else if gone == 1 { list.leave(render!, stopped: 150, now: 151) }
            list.join(track, now: 151.5); XCTAssertTrue(list.unit(withID: a) === track, "\(gone)"); if gone == 2 { XCTAssertNotEqual(render!.instanceID, a); list.leave(render!, stopped: 151, now: 152) }
            // the same again a minute later, with the one that was kept: while the track plays it can't have the ID; once the track has been stopped for it, it does
            guard let r = render else { continue }
            list.join(r, now: 300); XCTAssertTrue(list.unit(withID: a) === track, "\(gone)"); XCTAssertNotEqual(r.instanceID, a); list.leave(r, stopped: 310, now: 311); XCTAssertTrue(list.unit(withID: a) === track)
        }
        // everything stopped for longer than a second to make a copy, and started again in either order: the copy is the copy, for good, whatever order they start in later
        for order in [[0, 1], [1, 0]] {
            let list = FourfoldInstanceList(), first = Unit(a), copy = Unit(), both = [first, copy]; list.join(first, now: 0); list.leave(first, stopped: 100, now: 101); list.given(copy, a, now: 102)
            for k in order { list.join(both[k], now: 103 + Double(k) / 10) }; let own = copy.instanceID; XCTAssertEqual(first.instanceID, a); XCTAssertNotEqual(own, a); XCTAssertNotNil(FourfoldInstanceID.valid(own))
            for (n, again) in [[1, 0], [0, 1], [1, 0]].enumerated() { let t = 200 + 100 * Double(n); for k in 0..<2 { list.leave(both[k], stopped: t, now: t + 1) }; for k in again { list.join(both[k], now: t + 5) }; XCTAssertEqual(first.instanceID, a); XCTAssertEqual(copy.instanceID, own, "\(order), \(n)") }
        }
        // two sessions made from one, both loaded and played in turn, with a pause between them and without: the one that plays has the ID
        for pause in [0.1, 5, 100] {
            let list = FourfoldInstanceList(), songs = [Unit(), Unit()]; for (k, s) in songs.enumerated() { list.given(s, a, now: Double(k)) }; list.join(songs[0], now: 5); XCTAssertEqual(songs[0].instanceID, a)
            for n in 1...7 {
                let on = songs[n % 2], off = songs[1 - n % 2], t = 1000 * Double(n)
                if pause > 1 { list.leave(off, stopped: t, now: t + 1); list.join(on, now: t + pause) } else { list.join(on, now: t + pause); list.leave(off, stopped: t, now: t + 1) }
                XCTAssertTrue(list.unit(withID: a) === on, "\(pause), \(n)"); XCTAssertEqual(list.count, 1)
            }
        }
    }
    func testOnlyTheFirstSessionAnInstanceIsGivenBringsItsID() {
        func after(_ sessions: [(String?, Double)], joined: Double? = nil, asked: (String, Double)? = nil) -> String? {
            let list = FourfoldInstanceList(), u = Unit(); if let j = joined { list.join(u, now: j); u.instanceID = b }
            var events: [(Double, () -> Void)] = sessions.map { s in (s.1, { list.given(u, s.0, now: s.1) }) }; if let k = asked { events.append((k.1, { list.asked(for: [k.0], now: k.1) })) }
            for e in events.sorted(by: { $0.0 < $1.0 }) { e.1() }; return u.instanceID
        }
        let c = "00000000000000cc"
        XCTAssertEqual(after([(a, 0)]), a); XCTAssertEqual(after([(a, 3000)], joined: 0), a, "a host may prepare it before it brings the session, however long that takes"); XCTAssertNil(after([(nil, 0)]), "an old session has none: it gets one as it joins")
        XCTAssertEqual(after([(nil, 1), (a, 2)], joined: 0), a, "a host may hand it back its own empty state first"); XCTAssertEqual(after([(nil, 1), (a, 300)], joined: 0), b, "but an old session was its session")
        XCTAssertEqual(after([(a, 0), (c, 300)]), a, "a host's own preset, saved from another instance")
        // a host that puts another session into the instances it has: a Controller is given that ID to show at about the same time, before or after
        for t in [290.0, 310] { XCTAssertEqual(after([(a, 0), (c, 300)], asked: (c, t)), c) }; XCTAssertEqual(after([(a, 0), (c, 300)], asked: (c, 100)), a); XCTAssertEqual(after([(a, 0), (c, 300)], asked: (b, 301)), a)
    }
    func testWhatAHostHandsBackIsCheckedBeforeItIsAnID() {
        for _ in 0..<2000 { XCTAssertNotNil(FourfoldInstanceID.valid(FourfoldInstanceID.fresh())) }
        for bad: Any? in [nil, "", "aa", 12, Data(), "00000000000000AA", "00000000000000a ", "0000000000000000a", "gggggggggggggggg", "éééééééé"] as [Any?] { XCTAssertNil(FourfoldInstanceID.valid(bad), "\(String(describing: bad))") }
    }
    func testNothingIsKeptAliveByTheList() {
        let list = FourfoldInstanceList(), ear = Ear(); ear.hear(list); weak var gone: Unit?, deaf: Ear?
        autoreleasepool { let u = Unit(), e = Ear(); gone = u; deaf = e; e.hear(list); list.join(u); XCTAssertEqual(e.told, 1) }
        XCTAssertNil(gone); XCTAssertNil(deaf, "nor who watches"); XCTAssertEqual(list.count, 0)
        list.sweep(); XCTAssertEqual(ear.counts, [1, 0], "and who watches hears that it has gone"); list.sweep(); XCTAssertEqual(ear.told, 2)
        list.join(Unit(a)); XCTAssertEqual(ear.counts, [1, 0, 1])
    }
    func testAChangeOfModeOrNameIsTold() {
        let list = FourfoldInstanceList(), ear = Ear(), u = Unit(), stranger = Unit(); ear.hear(list); list.join(u)
        u.isDrumSession = true; list.changed(u); u.hostName = "Drums"; list.changed(u); XCTAssertEqual(ear.told, 3); list.changed(stranger); list.leave(stranger); XCTAssertEqual(ear.told, 3, "one that has not joined has nobody to tell")
    }
    /// The ferry's hundred joins and leaves in random order, over many seeds: the list is always who has joined and not left, in their order, every ID is one instance's, and who watches has heard of every change.
    func testAnyOrderOfJoiningAndLeaving() {
        struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E37_79B9_7F4A_7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) } }
        for seed in 0..<300 {
            var rng = RNG(s: UInt64(seed)); let list = FourfoldInstanceList(), ear = Ear(); ear.hear(list)
            var kept: [Unit] = [], order: [ObjectIdentifier] = [], joined: [Unit] = [], ids: [ObjectIdentifier: String] = [:], drums: [ObjectIdentifier: Bool] = [:], t = 0.0
            /// Who is there, in the order they first joined.
            func there() -> [Unit] { order.compactMap { k in joined.first { ObjectIdentifier($0) == k } } }
            for step in 0..<100 {
                t += [0.5, 3, 30].randomElement(using: &rng)!; let told = ear.told, was = there().map { ObjectIdentifier($0) }                      // (not the units: they must be free to go)
                switch Int.random(in: 0..<9, using: &rng) {
                case 0...2: let u = Unit(), copied = Bool.random(using: &rng) ? kept.randomElement(using: &rng)?.instanceID : nil; order.removeAll { $0 == ObjectIdentifier(u) }; kept.append(u); if let c = copied { list.given(u, c, now: t) }      // a new one, or a copy, or an old one again
                    list.join(u, now: t + 0.1); order.append(ObjectIdentifier(u)); joined.append(u)
                case 3, 4: if let u = kept.randomElement(using: &rng) { list.join(u, now: t); if !joined.contains(where: { $0 === u }) { joined.append(u) } }
                case 5: if let u = kept.randomElement(using: &rng) { list.leave(u, stopped: t - 1, now: t); joined.removeAll { $0 === u } }
                case 6: if !kept.isEmpty { let u = kept.remove(at: Int.random(in: 0..<kept.count, using: &rng)); joined.removeAll { $0 === u } }                                    // let go, not left…
                    list.sweep(now: t)                                                                                                                                      // …which its deinit tells
                case 7: if let u = kept.randomElement(using: &rng), let v = kept.randomElement(using: &rng) { if Bool.random(using: &rng) { list.asked(for: [v.instanceID].compactMap { $0 }, now: t) }; list.given(u, v.instanceID, now: t) }
                default: if let u = joined.randomElement(using: &rng) { u.isDrumSession.toggle(); list.changed(u) }
                }
                let now = there(); XCTAssertTrue(list.live.count == now.count && zip(list.live, now).allSatisfy { $0 === $1 }, "seed \(seed), \(step)"); let all = now.map { $0.instanceID ?? "none" }
                XCTAssertEqual(Set(all).count, all.count, "seed \(seed), \(step): two with one ID"); XCTAssertFalse(all.contains("none"), "seed \(seed), \(step)")
                // who watches has heard of every change, and of nothing else
                let same = was == now.map { ObjectIdentifier($0) } && now.allSatisfy { ids[ObjectIdentifier($0)] == $0.instanceID && drums[ObjectIdentifier($0)] == $0.isDrumSession }
                XCTAssertEqual(ear.told == told, same, "seed \(seed), \(step): told \(ear.told - told)"); if !same { XCTAssertEqual(ear.counts.last, now.count, "seed \(seed), \(step)") }
                ids = Dictionary(uniqueKeysWithValues: now.map { (ObjectIdentifier($0), $0.instanceID ?? "") }); drums = Dictionary(uniqueKeysWithValues: now.map { (ObjectIdentifier($0), $0.isDrumSession) })
            }
        }
    }
    /// §1.2, §1.5 and the rule above all others: the extension lists the Controller beside a Fourfold whose own entry is what it always was, and the app compiles none of it.
    func testTheExtensionListsTwoAndFourfoldsEntryIsUntouched() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: repo.appendingPathComponent("Fourfold/AU/Info.plist")), format: nil) as? [String: Any]
        let ext = plist?["NSExtension"] as? [String: Any], list = (ext?["NSExtensionAttributes"] as? [String: Any])?["AudioComponents"] as? [[String: Any]] ?? []
        XCTAssertEqual(list.count, fourfoldControllerShips ? 2 : 1, "Scripts/controller-switch.sh changes the two together"); XCTAssertEqual(ext?["NSExtensionPrincipalClass"] as? String, "$(PRODUCT_MODULE_NAME).AudioUnitViewController")
        XCTAssertEqual(list.first as NSDictionary?, ["type": "aumi", "subtype": "Frfd", "manufacturer": "PBrt", "name": "Paul Barrett: Fourfold Euclidean Sequencer", "description": "Four Euclidean lanes of notes", "version": 65536, "sandboxSafe": true, "tags": ["MIDI"]])
        if fourfoldControllerShips { XCTAssertEqual(list.last.map { [$0["type"], $0["subtype"], $0["manufacturer"], $0["name"]].map { $0 as? String } }, ["aumi", "Frfc", "PBrt", "Paul Barrett: Fourfold Controller"]) }
        let source = try String(contentsOf: repo.appendingPathComponent("Fourfold/Controller/ControllerAudioUnit.swift"), encoding: .utf8); XCTAssertTrue(source.contains("subType = \"Frfc\""), "the code and the plist name the same one")
        let yml = try String(contentsOf: repo.appendingPathComponent("project.yml"), encoding: .utf8); let app = yml.components(separatedBy: "\n  Fourfold:\n").dropFirst().first?.components(separatedBy: "\n  FourfoldAU:\n") ?? []      // (the targets; the schemes further down have the same names)
        XCTAssertEqual(app.count, 2); XCTAssertFalse(app[0].contains("Fourfold/Controller"), "the app has none of it"); XCTAssertTrue(app[1].contains("path: Fourfold/Controller "), "the extension has it")
    }
}
