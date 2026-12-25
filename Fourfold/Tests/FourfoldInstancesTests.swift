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
        XCTAssertNotNil(u.instanceID, "it keeps its ID: it can come back"); let id = u.instanceID; list.join(u); XCTAssertEqual(u.instanceID, id); XCTAssertTrue(list.live[1] === u, "…at the end")
    }
    func testANewcomerWithAnIDThatIsTakenGetsANewOne() {                        // §2.4: a host that copies an instance copies its ID
        let list = FourfoldInstanceList(), first = Unit(a), copy = Unit(a); list.join(first); list.join(copy)
        XCTAssertEqual(first.instanceID, a, "the first keeps it"); XCTAssertNotEqual(copy.instanceID, a); XCTAssertNotNil(FourfoldInstanceID.valid(copy.instanceID)); XCTAssertTrue(list.unit(withID: a) === first)
        list.leave(first); let again = Unit(a); list.join(again); XCTAssertEqual(again.instanceID, a, "nobody has it any more: a session opened again finds the same two")
    }
    func testOnlyTheFirstSessionAnInstanceIsGivenBringsItsID() {
        func after(_ own: String?, _ saved: String?, first: Bool, taken: Set<String> = []) -> String? { FourfoldInstanceID.after(own: own, saved: saved, first: first) { taken.contains($0) } }
        XCTAssertEqual(after(nil, a, first: true), a); XCTAssertEqual(after(b, a, first: true), a, "a host may prepare it before it brings the session")
        XCTAssertNil(after(nil, nil, first: true), "an old session has none: it gets one as it joins"); XCTAssertEqual(after(b, nil, first: true), b)
        XCTAssertEqual(after(b, a, first: false), b, "a host's own preset, saved from another instance"); XCTAssertNil(after(nil, a, first: false))
        XCTAssertEqual(after(b, a, first: true, taken: [a]), b, "a copy"); XCTAssertNil(after(nil, a, first: true, taken: [a]))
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
            var kept: [Unit] = [], joined: [Unit] = [], changes = 0
            for _ in 0..<100 {
                switch Int.random(in: 0..<8, using: &rng) {
                case 0...3: let u = Unit(Bool.random(using: &rng) ? kept.randomElement(using: &rng)?.instanceID : nil); kept.append(u); list.join(u); joined.append(u); changes += 1       // a new one, or a copy
                case 4: if let u = kept.randomElement(using: &rng) { let new = !joined.contains { $0 === u }; list.join(u); if new { joined.append(u); changes += 1 } }
                case 5: if let u = kept.randomElement(using: &rng) { let was = joined.contains { $0 === u }; list.leave(u); joined.removeAll { $0 === u }; if was { changes += 1 } }
                case 6: if !kept.isEmpty { let u = kept.remove(at: Int.random(in: 0..<kept.count, using: &rng)), was = joined.contains { $0 === u }; joined.removeAll { $0 === u }; if was { changes += 1 } }                                      // let go, not left…
                    list.sweep()                                                                                                                                                                                               // …which its deinit tells
                default: if let u = joined.randomElement(using: &rng) { u.isDrumSession.toggle(); list.changed(u); changes += 1 }
                }
                XCTAssertTrue(list.live.count == joined.count && zip(list.live, joined).allSatisfy { $0 === $1 }, "seed \(seed)"); let ids = joined.map { $0.instanceID ?? "none" }
                XCTAssertEqual(Set(ids).count, ids.count, "seed \(seed): two with one ID"); XCTAssertFalse(ids.contains("none"))
            }
            XCTAssertEqual(ear.told, changes, "seed \(seed)"); XCTAssertEqual(ear.counts.last ?? 0, joined.count)
        }
    }
    /// §1.2, §1.5 and the rule above all others: the extension lists the Controller beside a Fourfold whose own entry is what it always was, and the app compiles none of it.
    func testTheExtensionListsTwoAndFourfoldsEntryIsUntouched() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: repo.appendingPathComponent("Fourfold/AU/Info.plist")), format: nil) as? [String: Any]
        let ext = plist?["NSExtension"] as? [String: Any], list = (ext?["NSExtensionAttributes"] as? [String: Any])?["AudioComponents"] as? [[String: Any]] ?? []
        XCTAssertEqual(list.count, 2); XCTAssertEqual(ext?["NSExtensionPrincipalClass"] as? String, "$(PRODUCT_MODULE_NAME).AudioUnitViewController")
        XCTAssertEqual(list.first as NSDictionary?, ["type": "aumi", "subtype": "Frfd", "manufacturer": "PBrt", "name": "Paul Barrett: Fourfold Euclidean Sequencer", "description": "Four Euclidean lanes of notes", "version": 65536, "sandboxSafe": true, "tags": ["MIDI"]])
        XCTAssertEqual(list.last.map { [$0["type"], $0["subtype"], $0["manufacturer"], $0["name"]].map { $0 as? String } }, ["aumi", "Frfc", "PBrt", "Paul Barrett: Fourfold Controller"])
        let source = try String(contentsOf: repo.appendingPathComponent("Fourfold/Controller/ControllerAudioUnit.swift"), encoding: .utf8); XCTAssertTrue(source.contains("subType = \"Frfc\""), "the code and the plist name the same one")
        let yml = try String(contentsOf: repo.appendingPathComponent("project.yml"), encoding: .utf8); let app = yml.components(separatedBy: "\n  Fourfold:\n").dropFirst().first?.components(separatedBy: "\n  FourfoldAU:\n") ?? []      // (the targets; the schemes further down have the same names)
        XCTAssertEqual(app.count, 2); XCTAssertFalse(app[0].contains("Fourfold/Controller"), "the app has none of it"); XCTAssertTrue(app[1].contains("path: Fourfold/Controller "), "the extension has it")
    }
}
