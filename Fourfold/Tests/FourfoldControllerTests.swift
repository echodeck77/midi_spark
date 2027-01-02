//  FourfoldControllerTests.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §3, §4.12 and §5, §8 tests 3, 4 and 9: what the instances are called, which two the Controller shows, the window's frames, and what its clock and its timings are made of.

import XCTest

final class FourfoldControllerTests: XCTestCase {
    private final class Unit {}
    private var units: [Unit] = []
    private func instance(_ id: Int, _ drum: Bool = false, _ name: String? = nil) -> FourfoldControllerInstance {
        let u = Unit(); units.append(u)
        return FourfoldControllerInstance(key: ObjectIdentifier(u), id: hex(id), hostName: name, drum: drum)
    }
    private func hex(_ n: Int) -> String { let s = String(n, radix: 16); return String(repeating: "0", count: 16 - s.count) + s }
    private func sides(_ c: FourfoldControllerChoice) -> [String?] { [c.id(.left), c.id(.right)] }

    // MARK: names

    func testAnInstanceIsCalledWhatItsHostCallsItOrFourfoldN() {
        XCTAssertEqual(fourfoldControllerNames([instance(1), instance(2, true)]), ["FOURFOLD 1", "FOURFOLD 2"]); XCTAssertEqual(instance(1).mode, "MELODIC"); XCTAssertEqual(instance(1, true).mode, "DRUM")
        XCTAssertEqual(fourfoldControllerNames([instance(1, false, "Lead"), instance(2, false, "  "), instance(3, false, "")]), ["Lead", "FOURFOLD 2", "FOURFOLD 3"], "a blank name is none")
        XCTAssertEqual(fourfoldControllerNames([instance(2), instance(5)]), ["FOURFOLD 1", "FOURFOLD 2"], "n is the place in the order they joined, of those that are there"); XCTAssertEqual(fourfoldControllerNames([]), [])
    }
    func testTwoThatWouldReadTheSameGetANumber() {
        XCTAssertEqual(fourfoldControllerNames([instance(1, false, "Fourfold"), instance(2, false, "Fourfold"), instance(3, false, "Bass")]), ["Fourfold 1", "Fourfold 2", "Bass"])
        let a = instance(1, false, "Fourfold"); var b = instance(2, true, "Fourfold")
        XCTAssertEqual(fourfoldControllerNames([a, b]), ["Fourfold", "Fourfold"], "one reads MELODIC, the other DRUM"); b.drum = false; XCTAssertEqual(fourfoldControllerNames([a, b]), ["Fourfold 1", "Fourfold 2"], "…until the mode changes")
        XCTAssertEqual(fourfoldControllerNames([instance(1, false, "Lead"), instance(2, false, "Lead"), instance(3, false, "Lead 1"), instance(4, true, "Lead 1")]), ["Lead 2", "Lead 3", "Lead 1", "Lead 1"], "a number that another is called by already is not given again")
    }

    // MARK: which two

    func testASideThatHasNeverHadAChoiceFillsItself() {
        let m = instance(1), d = instance(2, true), m2 = instance(3), d2 = instance(4, true)
        func filled(_ l: [FourfoldControllerInstance]) -> [String?] { var c = FourfoldControllerChoice(); c.update(l); return sides(c) }
        XCTAssertEqual(filled([d, m]), [m.id, d.id], "the first MELODIC left, the first DRUM right, in whatever order they joined"); XCTAssertEqual(filled([m2, d2, m, d]), [m2.id, d2.id])
        XCTAssertEqual(filled([m, m2]), [m.id, m2.id], "one mode only: the first two"); XCTAssertEqual(filled([d, d2]), [d.id, d2.id]); XCTAssertEqual(filled([m]), [m.id, nil]); XCTAssertEqual(filled([]), [nil, nil])
        var c = FourfoldControllerChoice(); c.update([m]); c.update([m, m2]); XCTAssertEqual(sides(c), [m.id, m2.id], "as they come")
        c = FourfoldControllerChoice(); c.update([m]); c.update([m, d]); XCTAssertEqual(sides(c), [m.id, d.id]); c = FourfoldControllerChoice(); c.update([d]); c.update([d, m]); XCTAssertEqual(sides(c), [d.id, m.id], "alone at first, the drums are on the left: never on both")
    }
    func testOnceFilledAModeChangeDoesNotMoveIt() {
        let m = instance(1); var d = instance(2, true); var c = FourfoldControllerChoice(); c.update([m, d]); d.drum = false; c.update([m, d]); XCTAssertEqual(sides(c), [m.id, d.id]); c.update([m, d, instance(3, true)]); XCTAssertEqual(sides(c), [m.id, d.id])
    }
    func testChoosingTheOneOnTheOtherSideSwaps() {
        let a = instance(1), b = instance(2, true), x = instance(3), l = [a, b, x]; var c = FourfoldControllerChoice(); c.update(l)
        c.choose(b.id, .left, in: l); XCTAssertEqual(sides(c), [b.id, a.id]); c.choose(x.id, .left, in: l); XCTAssertEqual(sides(c), [x.id, a.id]); c.choose(x.id, .left, in: l); XCTAssertEqual(sides(c), [x.id, a.id], "the one it has")
        c.choose(hex(99), .left, in: l); XCTAssertEqual(sides(c), [x.id, a.id], "one that isn't there can't be chosen")
        var e = FourfoldControllerChoice(); e.update([a]); e.choose(a.id, .right, in: [a]); XCTAssertEqual(sides(e), [nil, a.id], "a swap with an empty side"); e.update([a, b]); XCTAssertEqual(sides(e), [b.id, a.id], "…which fills itself when it can")
    }
    /// §3.5: the Controller loaded before, between and after its two instances, which may come in either order, with others about.
    func testASavedChoiceWaitsForItsInstanceAndTakesNoOther() {
        let a = instance(1), b = instance(2, true), others = [instance(3), instance(4, true)]
        var c = FourfoldControllerChoice(); c.update([a, b]); let saved = c.saved; XCTAssertEqual(Set(saved.keys), ["left", "right"])
        for arriving in [[a, b], [b, a]] { for stranger in [[], others] {
            var c = FourfoldControllerChoice(saved: saved), here: [FourfoldControllerInstance] = stranger
            c.update(here); XCTAssertNil(c.connected(.left, in: here)); XCTAssertNil(c.connected(.right, in: here)); XCTAssertEqual(sides(c), [a.id, b.id], "it waits")
            for u in arriving { here.append(u); c.update(here); XCTAssertEqual(sides(c), [a.id, b.id]); XCTAssertEqual(c.connected(.left, in: here), here.contains(a) ? a : nil); XCTAssertEqual(c.connected(.right, in: here), here.contains(b) ? b : nil) }
            XCTAssertEqual(NSDictionary(dictionary: c.saved), NSDictionary(dictionary: saved))
        } }
    }
    func testAnInstanceThatGoesLeavesADashAndIsTakenUpAgain() {
        let a = instance(1), b = instance(2, true), x = instance(3); var c = FourfoldControllerChoice(); c.update([a, b, x], now: 0); c.update([b, x], now: 100)
        XCTAssertNil(c.connected(.left, in: [b, x])); XCTAssertEqual(c.id(.left), a.id, "the ID is kept, and nothing takes its place"); c.update([b, x, a], now: 200); XCTAssertEqual(c.connected(.left, in: [b, x, a]), a)
    }
    /// Adversarial review 2026-12-26: while a host opens a session, a side that has never had a choice fills itself with what is there just then. If that turns out to be the other side's instance, or one of the session that is closing, it was no choice: it would wait for ever.
    func testASideThatFilledItselfWhileASessionWasOpeningIsNotStuck() {
        // the session: one Fourfold, on the left. The host prepares it before it brings its ID, so for a moment it is a stranger, and the empty right side takes it
        let a = instance(1); var u = instance(50); let drums = instance(3, true); var c = FourfoldControllerChoice(saved: ["left": a.id]); c.update([u], now: 0); XCTAssertEqual(sides(c), [a.id, u.id]); u.id = a.id; c.update([u], now: 1)
        XCTAssertEqual(sides(c), [a.id, nil], "it is the left's: the right has never had a choice"); XCTAssertEqual(c.saved as NSDictionary, ["left": a.id] as NSDictionary); c.update([u, drums], now: 60); XCTAssertEqual(sides(c), [a.id, drums.id], "…and fills itself when it can")
        // the right fills itself with one of the session that is just closing
        let old = instance(7, true); c = FourfoldControllerChoice(saved: ["left": a.id]); c.update([old], now: 0); XCTAssertEqual(sides(c), [a.id, old.id]); c.update([a], now: 4); XCTAssertEqual(sides(c), [a.id, nil]); c.update([a, drums], now: 90); XCTAssertEqual(sides(c), [a.id, drums.id])
        // …but one that its host has only stopped is waited for, one that went later too, and so is one that was chosen by hand
        for (later, sleeping) in [(4.0, true), (40, false)] { c = FourfoldControllerChoice(); c.update([a, old], now: 0); c.update([a, drums], now: later) { _ in sleeping }; XCTAssertEqual(sides(c), [a.id, old.id]) }
        let l = [a, old, drums]; c = FourfoldControllerChoice(); c.update(l, now: 0); c.choose(drums.id, .right, in: l); c.update([a, old]); XCTAssertEqual(sides(c), [a.id, drums.id])
    }
    /// What lets a side follow its instance to a new ID is where that instance is in memory, and a new one can be made just where the old one was.
    func testOneMadeWhereTheOldOneWasIsAStranger() {
        let a = instance(1), b = instance(2, true); var c = FourfoldControllerChoice(); c.update([a, b], now: 0); c.update([b], now: 100); var y = instance(5); y.key = a.key
        c.update([b, y], now: 101); XCTAssertEqual(sides(c), [a.id, b.id]); XCTAssertNil(c.connected(.left, in: [b, y]), "the side still waits for its own"); c.update([b, y, a]); XCTAssertEqual(c.connected(.left, in: [b, y, a])?.id, a.id)
    }
    /// A host may prepare an instance before it brings the session with its ID: the side that has it already goes with it.
    func testASideFollowsItsInstanceToTheIDItsSessionBrings() {
        var a = instance(1); let b = instance(2, true); var c = FourfoldControllerChoice(); c.update([a, b]); a.id = hex(77); c.update([a, b]); XCTAssertEqual(sides(c), [hex(77), b.id])
        let gone = c; a.id = hex(1); var d = FourfoldControllerChoice(saved: gone.saved); d.update([b, a]); XCTAssertEqual(d.id(.left), hex(77), "but a choice that is waiting is not met by a stranger")
    }
    func testWhatAHostHandsBackAsAChoice() {
        XCTAssertEqual(sides(FourfoldControllerChoice(saved: nil)), [nil, nil]); XCTAssertEqual(sides(FourfoldControllerChoice(saved: ["left": 3, "right": "x"])), [nil, nil]); XCTAssertEqual(sides(FourfoldControllerChoice(saved: ["right": hex(9)])), [nil, hex(9)])
        XCTAssertEqual(sides(FourfoldControllerChoice(saved: ["left": hex(9), "right": hex(9)])), [hex(9), nil], "never one on both sides"); XCTAssertTrue(FourfoldControllerChoice().saved.isEmpty)
    }
    /// Anything at all, in any order: never one instance on both sides, a side that has had a choice never loses it, and nothing is connected that isn't there.
    func testNoOrderOfThingsPutsOneOnBothSidesOrLosesAChoice() {
        struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E37_79B9_7F4A_7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) } }
        for seed in 0..<2000 {
            var rng = RNG(s: UInt64(seed)), next = 100; var here: [FourfoldControllerInstance] = [], away: [FourfoldControllerInstance] = [], c = FourfoldControllerChoice(), t = 0.0
            for _ in 0..<40 {
                let before = sides(c); t += 100
                switch Int.random(in: 0..<7, using: &rng) {
                case 0, 1: next += 1; var u = instance(next, Bool.random(using: &rng)); if !away.isEmpty, Bool.random(using: &rng) { u.key = away.removeLast().key }; here.append(u); c.update(here, now: t)      // (one that went is gone for good now and then, and the new one is where it was)
                case 2: if !here.isEmpty { away.append(here.remove(at: Int.random(in: 0..<here.count, using: &rng))); c.update(here, now: t) }
                case 3: if !away.isEmpty { here.append(away.remove(at: Int.random(in: 0..<away.count, using: &rng))); c.update(here, now: t) }
                case 4: if let i = here.indices.randomElement(using: &rng) { here[i].drum.toggle(); c.update(here, now: t) }
                case 5: c = FourfoldControllerChoice(saved: c.saved); c.update(here, now: t)
                default: if let u = here.randomElement(using: &rng) { let s: FourfoldControllerSide = Bool.random(using: &rng) ? .left : .right; c.choose(u.id, s, in: here); XCTAssertEqual(c.connected(s, in: here), u, "seed \(seed)") }
                    let now = sides(c); XCTAssertTrue(now[0] == nil || now[0] != now[1], "seed \(seed)"); continue
                }
                let now = sides(c); XCTAssertTrue(now[0] == nil || now[0] != now[1], "seed \(seed): one on both sides"); for i in 0..<2 where before[i] != nil { XCTAssertEqual(now[i], before[i], "seed \(seed): a choice moved by itself") }
                if here.count >= 2 { XCTAssertFalse(now.contains(nil), "seed \(seed): room for two, and a side that never had one") }
            }
        }
    }

    // MARK: a side's tabs (Paul 2026-12-25)

    func testASidesTabs() {
        XCTAssertEqual(FourfoldControllerTab.tabs(drum: false).map { $0.label(drum: false) }, ["SCENES", "LANES", "RIFF", "STACK", "VEL/GATE", "OUT"]); XCTAssertEqual(FourfoldControllerTab.tabs(drum: true).map { $0.label(drum: true) }, ["SCENES", "LANES", "KIT", "VEL/GATE", "OUT"])
        XCTAssertEqual(FourfoldControllerTab.tabs(drum: true).map { $0.spoken(drum: true) }, ["Scenes", "Lanes", "Kit", "Velocity and gate", "Outputs"])
        XCTAssertEqual(FourfoldControllerTab.riff.resolved(drum: true), .stack, "a DRUM session has no RIFF: its KIT"); XCTAssertEqual(FourfoldControllerTab.riff.resolved(drum: false), .riff)
        for drum in [false, true] {
            for t in FourfoldControllerTab.allCases {
                XCTAssertTrue(FourfoldControllerTab.tabs(drum: drum).contains(t.resolved(drum: drum)), "a side shows one of its tabs")
                switch t.part { case nil: XCTAssertEqual(t, .scenes); case .lanes?: XCTAssertEqual(t, .lanes); case .panel?: XCTAssertEqual(t, .out); case .grid(let g)?: XCTAssertEqual(g.label(drum: drum), t.label(drum: drum), "the page's own names") }
            }
            // the grids as the page's panel has them, after the scenes and the lanes; and last what its other panel has beside its scenes
            let grids = FourfoldControllerTab.tabs(drum: drum).compactMap { t -> EuclideousRiffPanelTab? in if case .grid(let g)? = t.part { return g }; return nil }
            XCTAssertEqual(grids, euclideousRiffPanelTabs(drum: drum)); XCTAssertEqual(Array(FourfoldControllerTab.tabs(drum: drum).prefix(2)), [.scenes, .lanes]); XCTAssertEqual(FourfoldControllerTab.tabs(drum: drum).last, .out)
        }
        // OUT's own tabs are the page's lower-right panel's without SCENES, which is a side's first tab
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false), [.out, .ratch, .cc]); XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: true), [.out, .ratch, .cc, .scenes])
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false, ratch: false), [.out, .cc], "a DRUM session whose outputs don't ratchet")
        XCTAssertEqual(euclideousShownSeqTab(.ratch, before: .out, scenes: false, ratch: false), .out, "a side left on RATCH shows OUT there"); XCTAssertEqual(euclideousShownSeqTab(.cc, before: .out, scenes: false, ratch: false), .cc)
    }
    /// The lane tab a side has chosen, in a session of either mode: always one of the page's own strip, with the name it was chosen by where that mode has it, and the first one again when its mode comes back.
    func testALaneTabInASessionOfTheOtherMode() {
        let melodic = euclideousLaneStripOrder(), drum = euclideousLaneStripOrder(drum: true)
        for (here, order, there) in [(false, melodic, drum), (true, drum, melodic)] {
            for t in order {
                let kept = t.chosen(drum: here), other = kept.onALane(drum: !here), name = t.label(drum: here)
                XCTAssertEqual(kept.onALane(drum: here), t, "what was chosen shows"); XCTAssertTrue(there.contains(other), name); XCTAssertEqual(other.chosen(drum: !here).onALane(drum: !here), other)
                if there.contains(where: { $0.label(drum: !here) == name }) { XCTAssertEqual(other.label(drum: !here), name, "the same name where there is one") } else { XCTAssertEqual(other.label(drum: !here), ["RIFF": "KIT", "STACK": "KIT", "KIT": "STACK"][name] ?? "EUCLID", name) }
            }
        }
        for t in EuclideousPageTab.allCases { for d in [false, true] { XCTAssertTrue(euclideousLaneStripOrder(drum: d).contains(t.onALane(drum: d)), "\(t)") } }
    }
    /// A side keeps its lane and that lane's tab; when the sides swap they go with their instance.
    func testASideKeepsItsLaneAndItsTab() {
        final class Unit: FourfoldInstance { var instanceID: String?, hostName: String?, isDrumSession = false; init(_ n: String, drum: Bool = false) { hostName = n; isDrumSession = drum } }
        let list = FourfoldInstanceList(), a = Unit("m1:1"), b = Unit("m5:1", drum: true); list.join(a); list.join(b)
        let s = FourfoldControllerState(live: list); XCTAssertEqual([s.connected(.left)?.hostName, s.connected(.right)?.hostName], ["m1:1", "m5:1"])
        XCTAssertEqual([s.laneTab(.left), s.laneTab(.right)], [.rhythm, .rhythm], "it opens on EUCLID"); XCTAssertEqual(s.lanes, [nil, nil])
        s.show(.lanes, .left); s.show(lane: 2, .left); s.show(laneTab: .fill, .left); s.show(laneTab: .riff, .right); XCTAssertEqual(s.laneTab(.right), .riff, "DRUM's VELOCITY, by the page's code name"); XCTAssertEqual(s.laneTab(.left), .fill)
        XCTAssertEqual([s.panelTab(.left), s.panelTab(.right)], [.out, .out], "OUT opens on OUT"); s.show(panelTab: .cc, .left); s.show(panelTab: .ratch, .right)
        s.choose(b.instanceID!, .left); XCTAssertEqual(s.connected(.left)?.hostName, "m5:1")
        XCTAssertEqual([s.laneTab(.left), s.laneTab(.right)], [.riff, .fill]); XCTAssertEqual(s.lanes, [nil, 2]); XCTAssertEqual([s.tab(.left), s.tab(.right)], [.scenes, .lanes]); XCTAssertEqual([s.panelTab(.left), s.panelTab(.right)], [.ratch, .cc], "…and its panel's tab goes with it")
        s.show(.out, .right); XCTAssertEqual(s.tab(.right), .out); s.show(.out, .left); XCTAssertEqual(s.tab(.left), .out, "a DRUM session has it too")
        b.isDrumSession = false; list.changed(b); XCTAssertEqual(s.laneTab(.left), .velocity, "its session turns MELODIC: VELOCITY still"); a.isDrumSession = true; list.changed(a); s.show(laneTab: .ratch, .right); a.isDrumSession = false; list.changed(a); XCTAssertEqual(s.laneTab(.right), .rhythm)
    }
    /// The row of tabs at every width a side can have: it fills its row, no part is under 44, and every word has room in its part; or it says that it hasn't.
    func testTheRowOfTabs() {
        var short: [Bool: CGFloat] = [:], tight: [Bool: CGFloat] = [:]
        for drum in [false, true] {
            for w in stride(from: CGFloat(150), through: 900, by: 0.5) {
                let r = FourfoldControllerTabRow(width: w, drum: drum), n = CGFloat(r.tabs.count), at = "\(w) \(drum ? "drum" : "melodic")"
                XCTAssertEqual(r.tabs, FourfoldControllerTab.tabs(drum: drum)); XCTAssertEqual(r.widths.reduce(0, +) + (n - 1) * 2 + 4, w, accuracy: 0.01, "\(at): as wide as it is told")
                let equal = (w - 4 - (n - 1) * 2) / n
                if r.tight {      // under 44: the words keep their room for as long as there is room for the words, and the parts that have more than their word needs are as wide as one another
                    tight[drum] = w; XCTAssertEqual(r.tracking, 0); XCTAssertTrue(r.words.contains("VEL")); XCTAssertLessThan(r.widths.min()!, 44, at); let need = r.words.map { FourfoldControllerTabRow.textW($0, 0) + 3 }
                    if need.reduce(0, +) <= w - 4 - (n - 1) * 2 {
                        let least = r.widths.min()!
                        for (i, x) in r.widths.enumerated() { XCTAssertGreaterThanOrEqual(x, need[i] - 0.001, "\(at): \(r.words[i]) has room"); XCTAssertTrue(abs(x - least) < 0.001 || abs(x - need[i]) < 0.001, "\(at): \(r.words[i]) is as wide as the narrowest, or as its word") }
                    } else { XCTAssertTrue(r.widths.allSatisfy { abs($0 - equal) < 0.001 }, at) }
                    continue
                }
                for (i, x) in r.widths.enumerated() { XCTAssertGreaterThanOrEqual(x, 43.5, "\(at): \(r.words[i])"); XCTAssertGreaterThanOrEqual(x, FourfoldControllerTabRow.textW(r.words[i], r.tracking) + (r.tracking > 0 ? 3.5 : 2.5), "\(at): \(r.words[i]) has room") }
                if r.words.contains("VEL") { short[drum] = w } else { XCTAssertEqual(r.words, r.tabs.map { $0.label(drum: drum) }) }
                if r.words.allSatisfy({ FourfoldControllerTabRow.textW($0) + 4 <= equal }), equal >= 44, !r.words.contains("VEL") { XCTAssertTrue(r.widths.allSatisfy { abs($0 - equal) < 0.001 }, "\(at): equal parts where they do") }
            }
        }
        print("CONTROLLER tabs: VEL/GATE is VEL up to \(short[false] ?? 0) (melodic), \(short[true] ?? 0) (drum); too tight up to \(tight[false] ?? 0), \(tight[true] ?? 0)")
        // the size the extension asks a host for (760 \u{00D7} 480): six tabs with 44 each have no room for VEL/GATE in full; a DRUM session's five have
        let asked = FourfoldControllerLayout(size: CGSize(width: 760, height: 480)).tabs(.left).width; XCTAssertEqual(asked, 294)
        XCTAssertFalse(FourfoldControllerTabRow(width: asked, drum: false).tight); XCTAssertEqual(FourfoldControllerTabRow(width: asked, drum: false).words, ["SCENES", "LANES", "RIFF", "STACK", "VEL", "OUT"]); XCTAssertEqual(FourfoldControllerTabRow(width: asked, drum: false).tracking, 1.1)
        XCTAssertEqual(FourfoldControllerTabRow(width: asked, drum: true).words, ["SCENES", "LANES", "KIT", "VEL/GATE", "OUT"])
        // 640 wide: six are under 44, each with its word's room; a DRUM session's five have 44 with the letters closer
        let narrow = FourfoldControllerLayout(size: CGSize(width: 640, height: 480)).tabs(.left).width, six = FourfoldControllerTabRow(width: narrow, drum: false), five = FourfoldControllerTabRow(width: narrow, drum: true)
        XCTAssertTrue(six.tight); XCTAssertEqual(six.widths.map { ($0 * 10).rounded() / 10 }, [43.9, 37.1, 34, 37.1, 34, 34], "SCENES, LANES and STACK as wide as their words, the short ones 34"); XCTAssertFalse(five.tight); XCTAssertEqual(five.tracking, 0, "the letters stand closer")
    }

    // MARK: the lower-right panel by itself (2026-12-26)

    /// What in a body of the panel is not whole at this size, asked of the three tabs' own frames.
    private func panelTabsNotWhole(_ b: CGSize) -> [String] {
        var out: [String] = []; let area = CGRect(origin: .zero, size: b).insetBy(dx: -0.01, dy: -0.01)
        let o = outGridFrames(panel: CGSize(width: b.width + 16, height: b.height + 16), tabRow: false)
        if o.buttonW < OutGridFrames.minButton.width || o.rowH < OutGridFrames.minButton.height || abs(o.size.width - b.width) > 0.01 || abs(o.size.height - b.height) > 0.01 || o.label(in: o.button(output: 0, lane: 0, second: false)).height < 12 { out.append("OUT") }
        let r = emitterRatchetLayout(bodySize: b, portrait: true, cellCount: emitterRatchetCollapsedFields.count, config: true, stripHeight: 26, chipGroupW: 126)
        if r.belowFloor || !r.cards.allSatisfy(area.contains) || r.cells.contains(where: { $0.width < 40 }) || r.slots[0].width < 8 { out.append("RATCH") }
        if b.height - (40 + 34 * 3 + 6 * 4) < 60 || b.width - 52 < 10 + 46 + 6 + 168 + 6 + 60 + 6 { out.append("RATCH's own page") }      // (`EmitterRatchetExpandedView`: the strip's card over four rows; SPREAD's is the widest, with 60 left for BEND)
        let rows = (0..<4).map { euclideousCCRowRect($0, panel: b) }
        if !rows.allSatisfy(area.contains) || rows[0].height < EuclideousCCRowsMetrics.minRowH || euclideousCCRowLayout(rowWidth: rows[0].width, rowHeight: rows[0].height).cells[0].width < 60 { out.append("CC") }
        if !euclideousCCPageLayout(box: b).fits { out.append("CC's own page") }
        return out
    }
    /// The panel's frames at every size a side can have: its tabs in one row, 44 to a finger and clear of what is over and under them; the body under them, laid out in no less than the page's own and drawn into what there is.
    func testThePanelsFrames() {
        typealias P = EuclideousPanelAlone
        let page = euclideousPageLayout(size: EuclideousScaleToFit.landscapeRef, headerKind: .a), onEnd = euclideousPageLayout(size: EuclideousScaleToFit.portraitRef)
        XCTAssertEqual(P.least, euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height), "the page's own body, at its landscape reference"); XCTAssertEqual(P.least.width, 364.67, accuracy: 0.01); XCTAssertEqual(P.least.height, 279, accuracy: 0.01)
        let other = euclideousSeqTabBodySize(panelWidth: onEnd.seq.width, panelHeight: onEnd.seq.height); XCTAssertGreaterThanOrEqual(other.width, P.least.width); XCTAssertGreaterThanOrEqual(other.height, P.least.height, "on end it is no smaller")
        for order in [[EuclideousSeqTab.out, .ratch, .cc], [.out, .cc]] { for w in stride(from: CGFloat(200), through: 720, by: 6.5) { for h in stride(from: CGFloat(120), through: 1200, by: 7) {
            let box = CGRect(x: 0, y: 0, width: w, height: h), l = P(size: box.size, order: order), at = "\(w) \u{00D7} \(h), \(order.count) tabs"
            XCTAssertEqual(l.order, order); XCTAssertEqual(l.parts.count, order.count); XCTAssertEqual(l.tabs, CGRect(x: 0, y: 0, width: w, height: 35)); XCTAssertFalse(l.tight, at)
            for (i, p) in l.parts.enumerated() {
                XCTAssertTrue(l.tabs.insetBy(dx: 2.99, dy: 2.99).contains(p.fill), at); XCTAssertTrue(p.hit.insetBy(dx: -0.01, dy: -0.01).contains(p.fill)); XCTAssertEqual(p.hit.height, 44, accuracy: 0.001, at); XCTAssertGreaterThanOrEqual(p.fill.width, 44)
                XCTAssertEqual(p.fill.width, l.parts[0].fill.width, accuracy: 0.001, "\(at): equal parts"); XCTAssertGreaterThanOrEqual(p.fill.width, EuclideousLaneStripMetrics.labelWidth(order[i].label.count) + 4)
                XCTAssertGreaterThanOrEqual(p.hit.minY, -6.001, "\(at): clear of the side's own tabs, 8 over it and 1 to their reach"); XCTAssertLessThanOrEqual(p.hit.maxY, l.body.minY - 1.99, "\(at): clear of the body")
                if i > 0 { XCTAssertEqual(p.hit.minX, l.parts[i - 1].hit.maxX, accuracy: 0.001, "\(at): no dead gap") }
            }
            XCTAssertEqual(l.parts.first!.hit.minX, 0); XCTAssertEqual(l.parts.last!.hit.maxX, w, accuracy: 0.001)
            // the body: under the tabs, inside, as wide as the side; laid out in no less than the page's own, and no taller than it may be
            XCTAssertEqual(l.body.minY, 40); XCTAssertEqual(l.body.minX, 0); XCTAssertEqual(l.body.width, w); XCTAssertLessThanOrEqual(l.body.maxY, max(h, 41) + 0.001, at)
            XCTAssertEqual(l.scale, min(1.2, w / P.least.width, max(1, h - 40) / P.least.height), accuracy: 0.0001, at); XCTAssertEqual(l.bodySize.width * l.scale, l.body.width, accuracy: 0.01); XCTAssertEqual(l.bodySize.height * l.scale, l.body.height, accuracy: 0.01)
            XCTAssertGreaterThanOrEqual(l.bodySize.width, P.least.width - 0.01, at); XCTAssertGreaterThanOrEqual(l.bodySize.height, P.least.height - 0.01, at)
            // no taller than 350: as it is laid out, or as it is drawn where that is smaller. Up to that it reaches the side's foot
            XCTAssertLessThanOrEqual(min(l.bodySize.height, l.body.height), P.maxH + 0.01, at); if h - 40 <= P.maxH * max(1, l.scale) { XCTAssertEqual(l.body.maxY, max(h, 41), accuracy: 0.01, "\(at): to the foot") }
            var none = P(size: box.size, order: [.out]); none.order = l.order; none.parts = l.parts; XCTAssertEqual(none, l, "\(at): the tabs move nothing of the body")
        } } }
        // every body a side can give is whole, from the least on; and a little less is not, so that it asks for no more than it needs
        for w in stride(from: P.least.width, through: 700, by: 5) { for h in stride(from: P.least.height, through: P.maxH / 0.5, by: 3) { XCTAssertEqual(panelTabsNotWhole(CGSize(width: w, height: h)), [], "\(w) \u{00D7} \(h)") } }
        XCTAssertFalse(panelTabsNotWhole(CGSize(width: P.least.width - 14, height: P.least.height)).isEmpty); XCTAssertFalse(panelTabsNotWhole(CGSize(width: P.least.width, height: P.least.height - 14)).isEmpty)
        // the window a host is asked for, 760 \u{00D7} 480: a thirteenth smaller than on the page (a twentieth, before the toggles' row took its 52 in 2027)
        let asked = P(size: FourfoldControllerLayout(size: CGSize(width: 760, height: 480)).panel(.left).size); XCTAssertEqual(asked.scale, 0.925, accuracy: 0.001); XCTAssertEqual(asked.bodySize.height, 279, accuracy: 0.1); XCTAssertEqual(asked.body.size, CGSize(width: 346, height: 258))
        // 900 \u{00D7} 600: a seventh larger, and to the side's foot; a whole screen: a fifth larger, which is as far as the page itself goes
        let mid = P(size: FourfoldControllerLayout(size: CGSize(width: 900, height: 600)).panel(.left).size); XCTAssertEqual(mid.scale, 1.141, accuracy: 0.001); XCTAssertEqual(mid.body.height, 378, accuracy: 0.1); XCTAssertEqual(mid.bodySize.height, 331.4, accuracy: 0.1)
        let side = FourfoldControllerLayout(size: CGSize(width: 1190, height: 726)).panel(.left).size, full = P(size: side); XCTAssertEqual(full.scale, EuclideousScaleToFit.growMax); XCTAssertEqual(full.bodySize.width, 467.5, accuracy: 0.01); XCTAssertEqual(full.bodySize.height, 350); XCTAssertEqual(full.body.size, CGSize(width: 561, height: 420))
        // 640 wide: smaller, and as tall as its side
        let narrow = P(size: FourfoldControllerLayout(size: CGSize(width: 640, height: 480)).panel(.left).size); XCTAssertEqual(narrow.scale, 0.784, accuracy: 0.001); XCTAssertEqual(narrow.body.size, CGSize(width: 286, height: 258)); XCTAssertEqual(narrow.bodySize.height, 329, accuracy: 0.1)
    }

    // MARK: the lanes by themselves (2026-12-26)

    /// At every size a side can have: the four numbers, always in their places, 44 each way; the four rows or one or none, with the tabs and the card under them; nothing overlapping or outside; and what a tap on a number leaves.
    func testTheLanesFrames() {
        typealias L = EuclideousLanesAlone
        for drum in [false, true] { for w in stride(from: CGFloat(260), through: 720, by: 10) { for h in stride(from: CGFloat(226), through: 1200, by: 7) {
            let box = CGRect(x: 0, y: 0, width: w, height: h), at = "\(w) \u{00D7} \(h)\(drum ? " drum" : "")", none = L(size: box.size, lane: nil, drum: drum)
            for lane in [nil, 0, 1, 2, 3] as [Int?] {
                let l = L(size: box.size, lane: lane, drum: drum), shown = (0..<4).filter { l.rows[$0] != nil }
                XCTAssertEqual(l.lane, l.both ? lane ?? 0 : lane, "\(at): with room for all of it a lane is always chosen"); XCTAssertEqual(l.card != nil, l.lane != nil, at); XCTAssertEqual(l.tabs != nil, l.lane != nil, at)
                XCTAssertTrue(shown == (l.both || lane == nil ? [0, 1, 2, 3] : [lane!]) || shown == [] && !l.both, at); XCTAssertEqual(l.numbers, none.numbers, "\(at): the numbers stay where they are"); XCTAssertEqual(l.grounds.map { $0 != nil }, l.rows.map { $0 != nil })
                let frames = l.numbers + l.rows.compactMap { $0 } + [l.tabs, l.card].compactMap { $0 }
                for f in frames + l.grounds.compactMap({ $0 }) { XCTAssertTrue(box.insetBy(dx: -0.01, dy: -0.01).contains(f), "\(at): inside \(f)") }
                for i in frames.indices { for j in frames.indices where j > i { XCTAssertFalse(frames[i].intersects(frames[j]), "\(at): \(i) and \(j) overlap") } }
                for n in l.numbers { XCTAssertEqual(n.width, 44); XCTAssertTrue([44, 68].contains(n.height), at) }
                for i in shown {
                    let r = l.rows[i]!, g = l.grounds[i]!; XCTAssertTrue(g.insetBy(dx: 2.99, dy: 2.99).contains(r), "\(at): on its ground"); XCTAssertTrue([44, 68].contains(r.height), at); XCTAssertEqual(r.maxX, w - 3, accuracy: 0.001)
                    if shown.count == 4 { XCTAssertEqual(r.minY, l.numbers[i].minY, "\(at): beside its number"); XCTAssertTrue(g.contains(l.numbers[i])) }
                    XCTAssertGreaterThanOrEqual(r.width - 2 * (44 + EuclideousLaneCardMetrics.columnGap), 100, "\(at): the steps between the tiles")
                }
                if let c = l.card, let t = l.tabs {
                    // the tabs: the page's own, each with 44 and its word's width, or it says that they haven't; to a finger 43 tall (the middle one of three rows 38), over nothing but the space between
                    XCTAssertEqual(l.order, euclideousLaneStripOrder(drum: drum)); XCTAssertEqual(l.parts.count, l.order.count); let ground = l.grounds.compactMap { $0?.maxY }.max()
                    for (x, p) in zip(l.order, l.parts) {
                        XCTAssertTrue(CGRect(origin: .zero, size: t.size).insetBy(dx: -0.01, dy: -0.01).contains(p.fill), "\(at): \(x)"); XCTAssertTrue(p.hit.insetBy(dx: -0.01, dy: -0.01).contains(p.fill)); XCTAssertGreaterThanOrEqual(p.hit.height, t.height > 100 ? 38 : 43, at)
                        if !l.tight { XCTAssertGreaterThanOrEqual(p.fill.width, max(43.5, EuclideousLaneStripMetrics.labelWidth(x.label(drum: drum).count) + 3.5), "\(at): \(x)") }
                        XCTAssertGreaterThanOrEqual(t.minY + p.hit.minY, (ground ?? -9) - 3.01, "\(at): clear of the row"); XCTAssertLessThanOrEqual(t.minY + p.hit.maxY, c.minY + 0.01, "\(at): clear of the card")
                    }
                    for i in l.parts.indices { for j in l.parts.indices where j > i { XCTAssertFalse(l.parts[i].hit.insetBy(dx: 0.01, dy: 0.01).intersects(l.parts[j].hit), "\(at): tabs \(i) and \(j)") } }
                    XCTAssertEqual(l.parts.map { $0.hit.width * $0.hit.height }.reduce(0, +), t.width * (t.height + (l.parts[0].hit.minY < 0 ? 9 + 5 : 0)), accuracy: 0.5, "\(at): no dead gap between them")
                    // the card: each tab's laid out in no less than it asks for, and drawn into the same frame
                    XCTAssertEqual(c.minX, t.minX); XCTAssertEqual(c.width, t.width); XCTAssertEqual(c.minY - t.maxY, 5, accuracy: 0.001); XCTAssertLessThanOrEqual(c.height, 320); if l.both { XCTAssertGreaterThanOrEqual(c.height, 226 - 0.001, at); XCTAssertEqual(c.width, w) }
                    for tab in l.order {
                        var x = L(size: box.size, lane: lane, tab: tab, drum: drum); let least = L.least(tab)
                        XCTAssertEqual(x.cardSize.width * x.scale, c.width, accuracy: 0.01); XCTAssertEqual(x.cardSize.height * x.scale, c.height, accuracy: 0.01); XCTAssertEqual(x.scale, min(1, c.width / least.width, c.height / least.height), accuracy: 0.001, at)
                        XCTAssertGreaterThanOrEqual(x.cardSize.width, least.width - 0.01); XCTAssertGreaterThanOrEqual(x.cardSize.height, least.height - 0.01); x.cardSize = l.cardSize; x.scale = l.scale; XCTAssertEqual(x, l, "\(at): \(tab) moves nothing but the card's inside")
                    }
                    // a row left out: only where the card would be under three quarters with it, and is larger without
                    if shown.isEmpty { XCTAssertLessThan((c.height - 56) / 226, 0.75, at); XCTAssertEqual(t.minY, 0) }
                }
                for n in 0..<4 { XCTAssertEqual(L(size: box.size, lane: l.tapped(n), drum: drum).lane, l.both || n != l.lane ? n : nil, "\(at): \(n) tapped") }
            }
        } } }
        XCTAssertEqual(L(size: CGSize(width: 400, height: 700), lane: 9).lane, 3)
        // the window a host is asked for, 760 \u{00D7} 480: its tabs in two lines, and EUCLID at its full size beside the numbers
        let side = FourfoldControllerLayout(size: CGSize(width: 760, height: 480)).lanes(.left).size, one = L(size: side, lane: 2); XCTAssertFalse(one.both); XCTAssertEqual(one.scale, 1); XCTAssertNil(one.rows[2], "the toggles' row has its place (2027-01-02)"); XCTAssertEqual(one.tabs!.height, 73); XCTAssertFalse(one.tight)
        XCTAssertGreaterThan(L(size: side, lane: 2, tab: .notes).scale, 0.84); XCTAssertGreaterThan(L(size: side, lane: 2, tab: .resets).scale, 0.8)
        // a whole screen: all of it at once
        let full = L(size: FourfoldControllerLayout(size: CGSize(width: 1190, height: 726)).lanes(.left).size, lane: nil, tab: .alt); XCTAssertTrue(full.both); XCTAssertEqual(full.scale, 1); XCTAssertEqual(full.rows[3]!.height, 44); XCTAssertEqual(full.tabs!.height, 35)
    }
    /// The DRUM lane tabs that are not whole in a body of this size, asked of the cards' own frames; and the pop-ups their cards and MELODIC's open.
    private func drumLaneTabsNotWhole(_ b: CGSize) -> [String] {
        let area = CGRect(origin: .zero, size: b).insetBy(dx: -0.01, dy: -0.01), melodic = Set(melodicLaneTabsNotWhole(b)); var out = ["EUCLID", "VELOCITY", "GATE", "RESETS"].filter { melodic.contains($0) }
        let pool = euclideousDrumKitCardLayout(width: b.width, height: b.height); if !pool.floors.filter({ !$0.hasPrefix("tokens shrunk") }).isEmpty || !area.contains(pool.out) { out.append("POOL \(pool.floors)") }
        let kit = euclideousKitCardLayout(width: b.width, height: b.height, subOptions: true); if kit.scale < 0.98 || !(kit.rows + [kit.maxTrack, kit.maxLabel, kit.plusChip] + kit.tiles).allSatisfy(area.contains) || kit.maxLabel.minX < kit.plusChip.maxX || kit.maxSegs[0].width < 14 { out.append("KIT") }
        for open in [LaneRatchetOpen.none, .drum, .kit] { let r = laneRatchetFrames(body: b, open: open); if !r.fits || !area.contains(r.frames.drum.part) || !area.contains(r.frames.kit.part) { out.append("RATCH \(open)") } }
        let fill = euclideousFillTabV2Layout(box: b, loop: 16, drum: true); if fill.rowH < EuclideousFillV2Metrics.rowMinH - 0.01 || fill.rollH < EuclideousFillV2Metrics.rollMinH - 0.01 || ![fill.pool, fill.poolLand, fill.swell, fill.roll, fill.chance, fill.brk].allSatisfy(area.contains) { out.append("FILL") }
        if euclideousFillPoolPopupLayout(size: b).scale < 1 { out.append("FILL's POOL") }
        if euclideousRepeatPopupLayout(bodyW: b.width - 12, bodyH: b.height - 12).passArea.maxY > b.height - 12 + 0.01 { out.append("RANKS") }
        return out
    }
    /// Every lane's card and every pop-up over one is whole in the least it asks for, and in everything larger that a side gives it; and a little less breaks something, so that nothing asks for more than it needs.
    func testEveryLanesCardIsWholeInTheLeastItAsksFor() {
        typealias L = EuclideousLanesAlone
        let m = L.cardMin; XCTAssertEqual(m, CGSize(width: 348, height: 226), "the first Mini's own, found by its sweep")
        for w in stride(from: m.width, through: 660, by: 4) { for h in stride(from: m.height, through: L.cardMaxH, by: 2) {
            let b = CGSize(width: w, height: h); XCTAssertEqual(melodicLaneTabsNotWhole(b), [], "\(w) \u{00D7} \(h)"); XCTAssertEqual(drumLaneTabsNotWhole(b), [], "\(w) \u{00D7} \(h) drum")
        } }
        XCTAssertFalse(melodicLaneTabsNotWhole(CGSize(width: m.width, height: m.height - 1)).isEmpty); XCTAssertFalse(melodicLaneTabsNotWhole(CGSize(width: m.width - 1, height: m.height)).isEmpty)
        // EUCLID in less, but for the words' own floor
        let e = L.least(.rhythm); for w in stride(from: e.width, through: 660, by: 4) { for h in stride(from: e.height, through: L.cardMaxH, by: 2) { let l = euclideousEuclidTabLayout(W: w, H: h); XCTAssertEqual(l.floors.filter { $0 != "g" }, [], "\(w) \u{00D7} \(h)"); XCTAssertGreaterThanOrEqual(l.g, 28, "a tile holds its word") } }
        // RESETS: the ALL row under both parts, always
        let r = L.least(.resets); for w in stride(from: r.width, through: 660, by: 12) { for h in stride(from: r.height, through: L.cardMaxH, by: 2) { for (a, b, c) in [(false, false, false), (true, false, true), (true, false, false), (false, true, false), (true, true, false)] {
            XCTAssertNotNil(euclideousPhoneResets(body: CGSize(width: w, height: h), rhythmActive: a, melodyActive: b, withRhythm: c).allRow, "\(w) \u{00D7} \(h)")
        } } }
        // the pop-ups land on the card's body, whatever its size
        for b in [m, e, r, CGSize(width: 561, height: 245)] { let p = euclideousPhonePopupPage(body: CGRect(origin: .zero, size: b), size: b); typealias C = EuclideousLaneCardMetrics
            for c in p.lanes { XCTAssertEqual(CGRect(x: c.minX + C.inset, y: c.minY + C.bodyTop, width: C.innerWidth(cardWidth: p.laneBox.width), height: C.contentAreaH(cardHeight: p.laneBox.height)), CGRect(origin: .zero, size: b)) } }
    }

    // MARK: one page in several windows

    func testTheFirstWindowOnScreenLooksForAll() {
        final class Window {}
        let own = Window(), left = Window(); var w = FourfoldPageWindows()
        XCTAssertTrue(w.shows(own), "one that hasn't said is taken for one that is on screen: the page's first picture moves"); XCTAssertTrue(w.looks(own)); XCTAssertFalse(w.any)
        w.came(own); w.came(own); XCTAssertTrue(w.shows(own) && w.looks(own) && w.any); XCTAssertFalse(w.others(than: own))
        w.came(left); XCTAssertTrue(w.shows(left)); XCTAssertFalse(w.looks(left), "one of them looks"); XCTAssertTrue(w.looks(own)); XCTAssertTrue(w.others(than: own) && w.others(than: left))
        w.went(own); XCTAssertFalse(w.shows(own)); XCTAssertTrue(w.shows(left) && w.looks(left), "the other goes on"); XCTAssertFalse(w.looks(own), "a closed page leaves it to the window that is there")
        w.went(left); XCTAssertFalse(w.any); XCTAssertTrue(w.looks(own) && w.looks(left), "none on screen: a closed page still writes down what lands"); XCTAssertFalse(w.shows(left))
    }
    func testWhetherThePageItselfIsOnScreenOrOnlyPartsOfIt() {
        final class Window {}
        let own = Window(), left = Window(); var w = FourfoldPageWindows(); w.came(left, whole: false); XCTAssertTrue(w.any); XCTAssertFalse(w.whole, "only a part of it"); w.came(own); XCTAssertTrue(w.whole); XCTAssertTrue(w.looks(left), "(the first still looks for both)"); w.went(own); XCTAssertFalse(w.whole); XCTAssertTrue(w.any)
    }
    /// What fingers hold (adversarial review 2026-12-26): one window by itself is what it always was; with two, each lets go only of its own, and where both hold one thing the later has it until it lets go.
    func testEachWindowHoldsForItself() {
        final class Thing {}
        typealias H = FourfoldHolds
        let own = Thing(), ownWindow = Thing(), part = Thing(), controller = Thing(); var h = H()
        XCTAssertEqual(h.all, H.Held()); XCTAssertEqual(h.performingOnThePage, 0)
        h.change(own, in: ownWindow) { h in h.cell = .init(lane: 0, at: 3) }; XCTAssertEqual(h.all.cell, .init(lane: 0, at: 3)); XCTAssertEqual(h.performingOnThePage, 1)
        h.change(part, in: controller, whole: false) { h in h.cell = .init(lane: 1, at: 5) }; XCTAssertEqual(h.all.cell, .init(lane: 1, at: 5), "the later press"); XCTAssertEqual(h.performingOnThePage, 1, "the Controller's finger isn't on the page"); XCTAssertEqual(h.held(part).performing, 1)
        h.change(own, in: ownWindow) { h in h.cell = nil }; XCTAssertEqual(h.all.cell, .init(lane: 1, at: 5), "the first lifts: the other goes on"); h.change(own, in: ownWindow) { h in h.cell = .init(lane: 2, at: 1) }; h.change(own, in: ownWindow) { h in h.cell = nil }; XCTAssertEqual(h.all.cell, .init(lane: 1, at: 5), "…and comes back after a later one")
        // the ribbons one by one, a drum by lane, solos together, the locks counted
        h.change(own, in: ownWindow) { h in h.ribbons = [4, 0, 0]; h.drums[2] = .init(selector: 1, note: 40); h.solo = 1; h.parts = 2; h.locks[3] = 1 }; h.change(part, in: controller, whole: false) { h in h.ribbons = [0, 6, 0]; h.solo = 1; h.parts = 8; h.locks[3] = 2 }
        XCTAssertEqual(h.all.ribbons, [4, 6, 0]); XCTAssertEqual(h.all.drums, [2: .init(selector: 1, note: 40)]); XCTAssertEqual(h.all.solo, 1); XCTAssertEqual(h.all.parts, 10); XCTAssertEqual(h.all.locks, [0, 0, 0, 3])
        h.change(part, in: controller, whole: false) { h in h.solo = 0 }; XCTAssertEqual(h.all.solo, 1, "the same lane held twice: the other finger still has it"); h.unlock(3); XCTAssertEqual(h.all.locks, [0, 0, 0, 0])
        // a lift is no press: it doesn't make a finger the later one
        do { var g = H(); g.change(own, in: ownWindow) { h in h.cell = .init(lane: 0, at: 1); h.ribbons[0] = 3 }; g.change(part, in: controller, whole: false) { h in h.cell = .init(lane: 0, at: 7) }; g.change(own, in: ownWindow) { h in h.ribbons[0] = 0 }; XCTAssertEqual(g.all.cell, .init(lane: 0, at: 7)); g.change(own, in: ownWindow) { h in h.ribbons[2] = 5 }; XCTAssertEqual(g.all.cell, .init(lane: 0, at: 1)) }
        // a window goes: its own holds go with it, whether its view says so or its host
        var g = h; g.gone(part); XCTAssertEqual(g.all.ribbons, [4, 0, 0]); XCTAssertNil(g.all.cell); XCTAssertEqual(g.all.parts, 2); g = h; g.gone(window: ownWindow); XCTAssertEqual(g.all.ribbons, [0, 6, 0]); XCTAssertEqual(g.all.cell, .init(lane: 1, at: 5)); XCTAssertEqual(g.all.drums, [:]); g.gone(window: controller); XCTAssertEqual(g.all, H.Held())
        autoreleasepool { let gone = Thing(); h.change(gone, in: gone) { h in h.test = 2 }; XCTAssertEqual(h.all.test, 2) }; XCTAssertNil(h.all.test, "a view that is simply gone holds nothing")
        // SCENES §3.4: which fingers only perform
        var e = H.Held(); e.pool = .init(lane: 0, at: 1); e.locks = [1, 0, 0, 0]; XCTAssertEqual(e.performing, 0, "a POOL cell and a lane's sliders are edits"); e.test = 1; e.cell = .init(lane: 0, at: 0); e.ribbons = [1, 0, 2]; e.drums = [0: .init(selector: 0, note: 36), 3: .init(selector: 0, note: 36)]; e.solo = 3; e.parts = 1; XCTAssertEqual(e.performing, 7)
    }
    /// A host that takes a window away without a word must not leave the page to nobody.
    func testAWindowThatIsSimplyGoneIsOut() {
        final class Window {}
        let own = Window(); var w = FourfoldPageWindows()
        autoreleasepool { let gone = Window(); w.came(gone); w.came(own); XCTAssertFalse(w.looks(own)) }
        XCTAssertTrue(w.looks(own)); XCTAssertFalse(w.others(than: own))
    }

    // MARK: frames

    /// The project's own list of page sizes (`MixPanelV2Tests.pageSizes`), and the size the extension asks a host for.
    private static let hostSizes = MixPanelV2Tests.pageSizes.map { $0.1 } + [CGSize(width: 760, height: 480), CGSize(width: 480, height: 760), CGSize(width: 640, height: 480)]

    /// Test 9, for one window: nothing leaves it or its card, nothing overlaps, and what is under 44 is flagged.
    private func proveFrames(_ size: CGSize, _ L: FourfoldControllerLayout, _ at: String) {
        let window = CGRect(origin: .zero, size: size), arrows = FourfoldControllerSide.allCases.flatMap { [L.undo($0), L.redo($0)] }, all = L.selectors + L.cards + arrows + FourfoldControllerSide.allCases.map(L.emitters)
        XCTAssertTrue(all.allSatisfy { window.insetBy(dx: 11.99, dy: 11.99).contains($0) }, "\(at): inside, 12 from the edges")
        for i in all.indices { for j in all.indices where j > i { XCTAssertFalse(all[i].insetBy(dx: 0.01, dy: 0.01).intersects(all[j]), "\(at): \(i) and \(j) overlap") } }
        XCTAssertEqual(L.selectors[0].size, L.selectors[1].size); XCTAssertEqual(L.cards[0].size, L.cards[1].size); XCTAssertEqual(L.selectors[0].height, 44)
        for s in FourfoldControllerSide.allCases {
            let a = L.selectors[s.rawValue], u = L.undo(s), r = L.redo(s), c = L.cards[s.rawValue]
            XCTAssertEqual(a.minX, c.minX, at); XCTAssertEqual(r.maxX, c.maxX, accuracy: 0.001, "\(at): selector, \u{21B6}, \u{21B7} are as wide as the side"); XCTAssertEqual(u.maxX, r.minX, accuracy: 0.001); XCTAssertEqual(u.minX - a.maxX, 4, accuracy: 0.001, at)
            for x in [u, r] { XCTAssertEqual(x.size, CGSize(width: 44, height: 44)); XCTAssertEqual(x.minY, a.minY) }
        }
        XCTAssertEqual(L.stacked ? L.selectors[1].minY - L.cards[0].maxY : L.selectors[1].minX - L.cards[0].maxX, 12, accuracy: 0.001, at)
        for side in FourfoldControllerSide.allCases {
            let card = L.cards[side.rawValue], b = L.body(side), S = FourfoldScenesLayout(body: b.size, rec: false)
            let row = [S.switchRect, S.playheadsRect, S.revertRect].map { $0.offsetBy(dx: b.minX, dy: b.minY) }, slots = S.slots.map { $0.offsetBy(dx: b.minX, dy: b.minY) }
            if !L.flags.contains(.slot) { XCTAssertTrue((row + slots).allSatisfy { card.insetBy(dx: -0.01, dy: -0.01).contains($0) }, "\(at): inside its card") }
            // to a finger the settings row is 44 tall: still inside the card, and clear of the slots
            let reach = row.map { $0.insetBy(dx: 0, dy: -FourfoldControllerLayout.settingsReach) }
            XCTAssertTrue(reach.allSatisfy { abs($0.height - 44) < 0.001 && $0.minY >= card.minY && $0.maxY <= slots[0].minY }, "\(at): the row's reach")
            // the tabs: 44 to a finger, clear of the selector above and of the settings row below; and over a grid just where the page's own row stands
            let tabs = L.tabs(side), g = L.grid(side), P = euclideousRiffPanelLayout(box: g.frame.size), up = FourfoldControllerLayout.tabsUp, down = FourfoldControllerLayout.tabsDown
            XCTAssertTrue(card.contains(tabs), "\(at): the tabs"); XCTAssertEqual(tabs.height + up + down, 44); XCTAssertGreaterThanOrEqual(tabs.minY - up, L.selectors[side.rawValue].maxY, at); XCTAssertLessThanOrEqual(tabs.maxY + down, reach[0].minY + 0.001, at)
            XCTAssertEqual(L.flags.contains(.tab), FourfoldControllerTabRow(width: tabs.width, drum: false).tight, at)
            // the lanes: under the tabs, clear of their reach, to the card's foot
            let lanes = L.lanes(side), four = EuclideousLanesAlone(size: lanes.size, lane: nil), one = EuclideousLanesAlone(size: lanes.size, lane: 0, tab: .fill)
            XCTAssertTrue(card.insetBy(dx: 7.99, dy: 0).contains(lanes) || lanes.width <= 1 || lanes.height <= 1, "\(at): the lanes"); XCTAssertGreaterThanOrEqual(lanes.minY, tabs.maxY + down, at)
            if lanes.height > 100 { XCTAssertLessThanOrEqual(four.grounds.compactMap { $0?.maxY }.max()!, lanes.height + 0.001, "\(at): four rows") }
            XCTAssertEqual(L.flags.contains(.lanes), one.scale < 0.8 || one.tight || one.rows[0] == nil || lanes.height < 209, at)
            // the panel: the lanes' own space; its tabs' reach is clear of the side's
            let panel = L.panel(side), out = EuclideousPanelAlone(size: panel.size); XCTAssertEqual(panel, lanes)
            XCTAssertGreaterThanOrEqual(panel.minY + out.parts[0].hit.minY, tabs.maxY + down, at); XCTAssertEqual(L.flags.contains(.panel), out.scale < 0.8 || out.tight, at)
            XCTAssertEqual(tabs.maxY, g.frame.minY + EuclideousRiffPanelMetrics.padding + P.tabRowH, accuracy: 0.001, at); XCTAssertEqual(tabs.minX, g.frame.minX + P.firstColumnX, accuracy: 0.001, at)
            XCTAssertEqual(g.frame.maxY, card.maxY, accuracy: 0.001); XCTAssertEqual(g.frame.width, card.width); XCTAssertEqual(g.above, FourfoldControllerLayout.tabsH - P.tabRowH, accuracy: 0.001, at)
            let chance = euclideousStackChanceToggleRect(box: g.frame.size, above: g.above), band = euclideousStackChanceLaneBand(box: g.frame.size, above: g.above)
            XCTAssertEqual(g.frame.minY + chance.minY, tabs.minY, accuracy: 0.001, "\(at): the % beside the tabs is as high as they are"); XCTAssertEqual(chance.maxY, euclideousStackGridLayout(box: g.frame.size).header(0).maxY, accuracy: 0.001); XCTAssertEqual(band.band.minY, chance.minY, accuracy: 0.001); XCTAssertEqual(band.band.maxY, chance.maxY, accuracy: 0.001)
            // every target is 44, or flagged
            let parts = [(S.switchRect.width - 2) / 2, (S.playheadsRect.width - 2) / 2, S.revertRect.width]
            XCTAssertEqual(L.flags.contains(.slot), slots.contains { $0.width < 44 || $0.height < 44 }, at); XCTAssertEqual(L.flags.contains(.setting), parts.contains { $0 < 44 }, at)
            XCTAssertEqual(L.smallestTarget, min(parts.min()!, slots.map { min($0.width, $0.height) }.min()!), accuracy: 0.001, at)
        }
        for rows in [0, 1, 3, 40] { let m = L.menu(.right, rows: rows, in: size); XCTAssertTrue(window.contains(m), "\(at): the menu stays in the window"); XCTAssertGreaterThanOrEqual(m.height, 44); XCTAssertEqual(m.width, L.cards[1].width, "\(at): as wide as its side") }
    }
    /// EMITTER TOGGLES (2027-01-02) §4.1: the cards are 52 lower than they were, and nothing is made smaller for it. So the low windows leave a lane's row out over its card, or draw the card smaller; reported, with pictures.
    private static let flagged: [String: [FourfoldControllerLayout.Flag]] = ["760x480": [.lanes], "700x900": [.lanes], "600x900": [.lanes], "480x760": [.slot, .thumb, .lanes, .panel]]
    func testEveryFrameAtEveryHostSize() {
        // at every size a window can have: side by side where that has room, stacked where only that has, else whichever comes nearer
        for w in stride(from: 320, through: 1376, by: 8) { for h in stride(from: 320, through: 1376, by: 8) {
            let size = CGSize(width: w, height: h), L = FourfoldControllerLayout(size: size), beside = FourfoldControllerLayout(size: size, stacked: false), stacked = FourfoldControllerLayout(size: size, stacked: true)
            for x in [beside, stacked] { proveFrames(size, x, "\(w)×\(h)\(x.stacked ? " stacked" : "")") }
            XCTAssertEqual(L, beside.smallestTarget >= 44 ? beside : stacked.smallestTarget >= 44 ? stacked : beside.smallestTarget >= stacked.smallestTarget ? beside : stacked, "\(w)×\(h)")
        } }
        // the project's host sizes, both ways: what is flagged is said here and in the findings
        var said: [String] = []
        for size in Self.hostSizes {
            let L = FourfoldControllerLayout(size: size), name = "\(Int(size.width))×\(Int(size.height))"
            for x in [false, true] { proveFrames(size, FourfoldControllerLayout(size: size, stacked: x), name) }
            let slot = FourfoldScenesLayout(body: L.body(.left).size, rec: false).slots[0], cell = euclideousRiffPanelLayout(box: L.grid(.left).frame.size), stack = euclideousStackGridLayout(box: L.grid(.left).frame.size)
            let lanes = EuclideousLanesAlone(size: L.lanes(.left).size, lane: 0, tab: .fill), euclid = EuclideousLanesAlone(size: L.lanes(.left).size, lane: 0), row = FourfoldControllerTabRow(width: L.tabs(.left).width, drum: false), out = EuclideousPanelAlone(size: L.panel(.left).size)
            said.append("\(name) \(L.stacked ? "stacked" : "side by side"), slots \(Int(slot.width))×\(Int(slot.height)), riff cells \(Int(cell.cellW))×\(Int(cell.cellH)), stack cells \(Int(stack.colW))×\(Int(stack.rowH)), tabs \(row.widths.map { "\(Int($0))" }.joined(separator: "/"))\(row.words.last == "VEL" ? " VEL" : ""), lanes \(lanes.both ? "four and a card" : "four or a card"), row \(lanes.rows[0].map { "\(Int($0.height))" } ?? "left out"), tabs \(Int(lanes.tabs!.height)) tall, card \(Int(lanes.card!.width))×\(Int(lanes.card!.height))\(lanes.scale < 1 ? String(format: " at %.2f, EUCLID %.2f", lanes.scale, euclid.scale) : ""), out \(Int(out.bodySize.width))×\(Int(out.bodySize.height))\(out.scale != 1 ? String(format: " at %.2f", out.scale) : "")\(L.flags.isEmpty ? "" : " FLAGGED " + L.flags.map { $0.rawValue }.joined(separator: ", ") + String(format: " (smallest %.0f)", L.smallestTarget))")
        }
        print("CONTROLLER frames: \(said.joined(separator: " | "))")
        for (w, h, stacked) in [(1190, 726, false), (814, 1102, false), (760, 480, false), (1376, 1032, false), (700, 900, true), (600, 900, true), (480, 760, true)] as [(CGFloat, CGFloat, Bool)] {
            let L = FourfoldControllerLayout(size: CGSize(width: w, height: h)); XCTAssertEqual(L.stacked, stacked, "\(w)×\(h)"); XCTAssertEqual(L.flags, Self.flagged["\(Int(w))x\(Int(h))"] ?? [], "\(w)×\(h)")
        }
        XCTAssertEqual(EuclideousPanelAlone(size: FourfoldControllerLayout(size: CGSize(width: 480, height: 760)).panel(.left).size).scale, 0.588, accuracy: 0.001, "the low one: the body is as much smaller as it is lower")
        let l = EuclideousLanesAlone(size: FourfoldControllerLayout(size: CGSize(width: 480, height: 760)).lanes(.left).size, lane: 0, tab: .fill); XCTAssertNil(l.rows[0], "the low one: the tabs and the card, without the lane's row"); XCTAssertEqual(l.scale, 0.558, accuracy: 0.001)
        let low = FourfoldControllerLayout(size: CGSize(width: 640, height: 480)); XCTAssertFalse(low.stacked, "stacked, its slots would be 23 tall"); XCTAssertEqual(low.flags, [.setting, .tab, .lanes, .panel])
    }

    // MARK: TIME's arithmetic (§5.3, §5.4)

    #if DEBUG
    func testTheTimesTable() {
        var t = FourfoldTimesTable(); XCTAssertEqual(t.lines, []); XCTAssertNil(t.behind(.hits)); XCTAssertNil(t.meetsTarget(.hits))
        for v in [9.0, 1, 5] { t.add(v, .hits, .page) }; XCTAssertEqual(t.spread(.hits, .page), .init(median: 5, worst: 9)); XCTAssertNil(t.behind(.hits), "one road is no comparison"); XCTAssertEqual(t.lines, ["HITS page   5.0   9.0"])
        for v in [6.0, 4, 17, 8] { t.add(v, .hits, .controller) }; XCTAssertEqual(t.spread(.hits, .controller), .init(median: 7, worst: 17)); XCTAssertEqual(t.behind(.hits), .init(median: 2, worst: 8)); XCTAssertEqual(t.meetsTarget(.hits), true, "2 and 8 are allowed")
        t.add(17.1, .hits, .controller); XCTAssertEqual(t.meetsTarget(.hits), false); XCTAssertEqual(t.lines, ["HITS page   5.0   9.0  controller   8.0  17.1  SLOWER"])
        t.add(70, .scene, .page); t.add(71, .scene, .controller); XCTAssertEqual(t.lines.first, "NOW  page  70.0  70.0  controller  71.0  71.0  ok"); XCTAssertEqual(t.lines.count, 2)
        t.add(20, .riff, .page, parts: [1, 15, 4]); t.add(30, .riff, .page, parts: [3, 21, 6]); XCTAssertEqual(t.parts(.riff, .page), [2, 18, 5]); XCTAssertNil(t.parts(.hits, .page), "not measured"); XCTAssertEqual(t.lines.last, "RIFF page: call  2.0  main 18.0  audio  5.0")
    }
    #endif

    // MARK: the countdown's clock (`FourfoldBeatAnchor`, which Fourfold's own page runs on too)

    /// The page's rule as it stood in `FourfoldTelemetry.syncBeat` before it was lifted out for the Controller: the same answer to anything a host can do.
    func testTheBeatAnchorIsThePagesOwnRule() {
        final class Before {
            var beatAnchor = 0.0, beatAnchorAt: Date, beat = 0.0, tempo = 120.0, wasPlaying = false, lastTempo = 120.0
            init(_ at: Date) { beatAnchorAt = at }
            func syncBeat(_ b: Double, tempo t: Double, playing: Bool, at when: Date) {
                beat = b
                let predicted = beatAnchor + when.timeIntervalSince(beatAnchorAt) * t / 60.0
                if !playing || !wasPlaying || t != lastTempo || abs(b - predicted) > 0.25 { beatAnchor = b; beatAnchorAt = when }
                tempo = t; wasPlaying = playing; lastTempo = t
            }
            func shown(_ d: Date) -> Double { wasPlaying ? beatAnchor + d.timeIntervalSince(beatAnchorAt) * tempo / 60.0 : beatAnchor }
        }
        for seed in 1...200 {
            var rng = SeededRNG(seed: UInt64(seed)), now = FourfoldBeatAnchor(), beat = 0.0, tempo = 120.0, playing = false, t = now.at
            let was = Before(now.at)
            for _ in 0..<200 {
                let dt = Double.random(in: 0.001...0.4, using: &rng); t += dt; if playing { beat += dt * tempo / 60 }
                switch Int.random(in: 0..<20, using: &rng) { case 0: playing.toggle(); case 1: tempo = Double.random(in: 40...240, using: &rng); case 2: beat = Double.random(in: 0...400, using: &rng); default: break }
                let seen = (beat * 93.75).rounded(.down) / 93.75                                     // a host's beat moves a buffer at a time
                now.sync(seen, tempo: tempo, playing: playing, at: t); was.syncBeat(seen, tempo: tempo, playing: playing, at: t)
                XCTAssertEqual(now.beat, was.beatAnchor); XCTAssertEqual(now.at, was.beatAnchorAt); XCTAssertEqual(now.tempo, was.tempo)
                let d = t + Double.random(in: 0...0.3, using: &rng); XCTAssertEqual(now.beat(on: d), was.shown(d))
            }
        }
    }

    // MARK: a stopped song that is moved (`FourfoldStoppedBeat`, Fourfold's own page)

    /// What the page showed at each look: drawn when it is told to, and as the song starts and stops. A song that has come to rest is shown where it stands; one that never does costs one picture.
    func testAStoppedSongThatIsMovedIsDrawn() {
        func looks(_ at: [(Double, Bool)]) -> [Bool] { var s = FourfoldStoppedBeat(); return at.map { s.moved(to: $0.0, playing: $0.1) } }
        let play: [(Double, Bool)] = [(8, true), (8.5, true), (9.1, false)]
        XCTAssertEqual(looks(play), [false, false, false], "as it plays and as it stops the page is drawn anyway")
        XCTAssertEqual(looks(play + [(9.1, false), (9.1, false)]).suffix(2), [false, false], "it stands where it stopped")
        XCTAssertEqual(looks(play + [(0, false), (0, false)]).suffix(2), [true, false], "back to the start, one look after it stopped")
        XCTAssertEqual(looks(play + [(9.1, false), (0, false), (0, false), (12, false), (12, false)]).suffix(4), [true, false, true, false], "back to the start, and to another bar")
        XCTAssertEqual(looks(play + [(9.1, false), (20, false), (30, false), (40, false), (40, false), (40, false)]).suffix(5), [true, false, false, true, false], "dragged along the host's ruler: as it sets off, and where it comes to rest")
        XCTAssertEqual(looks(play + [(9.1, false), (20, false), (30, false), (20, false), (20, false)]).suffix(4), [true, false, false, false], "…to where it was last drawn")
        XCTAssertEqual(looks(play + (1...400).map { (9.1 + Double($0) / 2, false) }).filter { $0 }.count, 1, "a host whose position runs on while it is stopped")
        XCTAssertEqual(looks([(0, false), (0, false), (4, true), (4.5, true)]), [false, false, false, false], "a start from another bar")

        for seed in 1...300 {
            var rng = SeededRNG(seed: UInt64(seed)), s = FourfoldStoppedBeat(), beat = 0.0, shown = 0.0, playing = false, still = 0, pictures = 0, moves = 0
            for _ in 0..<200 {
                let was = (beat, playing)
                switch Int.random(in: 0..<12, using: &rng) { case 0: playing.toggle(); case 1, 2: beat = Double(Int.random(in: 0...16, using: &rng)); case 3: beat += 0.5; default: break }
                if playing { beat += 0.5 }
                let told = s.moved(to: beat, playing: playing)
                if told { pictures += 1 }; if !playing, !was.1, beat != was.0 { moves += 1 }
                if told || playing || was.1 { shown = beat }
                still = beat == was.0 && playing == was.1 ? still + 1 : 0
                if !playing, still > 0 { XCTAssertEqual(shown, beat, "seed \(seed): the page shows where the stopped song stands") }
                XCTAssertFalse(told && (playing || was.1), "seed \(seed): a picture more than there would have been")
            }
            XCTAssertLessThanOrEqual(pictures, moves, "seed \(seed): no more pictures than moves")
        }
    }
}
