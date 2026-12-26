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
        let a = instance(1), b = instance(2, true), x = instance(3); var c = FourfoldControllerChoice(); c.update([a, b, x]); c.update([b, x])
        XCTAssertNil(c.connected(.left, in: [b, x])); XCTAssertEqual(c.id(.left), a.id, "the ID is kept, and nothing takes its place"); c.update([b, x, a]); XCTAssertEqual(c.connected(.left, in: [b, x, a]), a)
    }
    /// What lets a side follow its instance to a new ID is where that instance is in memory, and a new one can be made just where the old one was.
    func testOneMadeWhereTheOldOneWasIsAStranger() {
        let a = instance(1), b = instance(2, true); var c = FourfoldControllerChoice(); c.update([a, b]); c.update([b]); var y = instance(5); y.key = a.key
        c.update([b, y]); XCTAssertEqual(sides(c), [a.id, b.id]); XCTAssertNil(c.connected(.left, in: [b, y]), "the side still waits for its own"); c.update([b, y, a]); XCTAssertEqual(c.connected(.left, in: [b, y, a])?.id, a.id)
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
            var rng = RNG(s: UInt64(seed)), next = 100; var here: [FourfoldControllerInstance] = [], away: [FourfoldControllerInstance] = [], c = FourfoldControllerChoice()
            for _ in 0..<40 {
                let before = sides(c)
                switch Int.random(in: 0..<7, using: &rng) {
                case 0, 1: next += 1; var u = instance(next, Bool.random(using: &rng)); if !away.isEmpty, Bool.random(using: &rng) { u.key = away.removeLast().key }; here.append(u); c.update(here)      // (one that went is gone for good now and then, and the new one is where it was)
                case 2: if !here.isEmpty { away.append(here.remove(at: Int.random(in: 0..<here.count, using: &rng))); c.update(here) }
                case 3: if !away.isEmpty { here.append(away.remove(at: Int.random(in: 0..<away.count, using: &rng))); c.update(here) }
                case 4: if let i = here.indices.randomElement(using: &rng) { here[i].drum.toggle(); c.update(here) }
                case 5: c = FourfoldControllerChoice(saved: c.saved); c.update(here)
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
        XCTAssertEqual(FourfoldControllerTab.tabs(drum: false).map { $0.label(drum: false) }, ["SCENES", "RIFF", "STACK"]); XCTAssertEqual(FourfoldControllerTab.tabs(drum: true).map { $0.label(drum: true) }, ["SCENES", "KIT"])
        XCTAssertEqual(FourfoldControllerTab.tabs(drum: true).map { $0.spoken(drum: true) }, ["Scenes", "Kit"])
        XCTAssertEqual(FourfoldControllerTab.riff.resolved(drum: true), .stack, "a DRUM session has no RIFF: its KIT"); XCTAssertEqual(FourfoldControllerTab.riff.resolved(drum: false), .riff); XCTAssertEqual(FourfoldControllerTab.scenes.resolved(drum: true), .scenes)
        for drum in [false, true] { for t in FourfoldControllerTab.allCases { XCTAssertTrue(FourfoldControllerTab.tabs(drum: drum).contains(t.resolved(drum: drum)), "a side shows one of its tabs"); if let g = t.grid { XCTAssertEqual(g.label(drum: drum), t.label(drum: drum), "the page's own names") } } }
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
        let window = CGRect(origin: .zero, size: size), arrows = FourfoldControllerSide.allCases.flatMap { [L.undo($0), L.redo($0)] }, all = L.selectors + L.cards + arrows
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
            if !L.flags.contains(.tab) { XCTAssertGreaterThanOrEqual((tabs.width - 4) / 3, 44, "\(at): each of three") } else { XCTAssertLessThan((tabs.width - 4) / 3, 51, at); XCTAssertLessThan(parts0(S), (tabs.width - 4) / 3 + 0.001, "\(at): NOW and BAR are narrower still, so the arrangement is theirs to choose") }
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
    private func parts0(_ S: FourfoldScenesLayout) -> CGFloat { (S.switchRect.width - 2) / 2 }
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
            said.append("\(name) \(L.stacked ? "stacked" : "side by side"), slots \(Int(slot.width))×\(Int(slot.height)), riff cells \(Int(cell.cellW))×\(Int(cell.cellH)), stack cells \(Int(stack.colW))×\(Int(stack.rowH))\(L.flags.isEmpty ? "" : " FLAGGED " + L.flags.map { $0.rawValue }.joined(separator: ", ") + String(format: " (smallest %.0f)", L.smallestTarget))")
        }
        print("CONTROLLER frames: \(said.joined(separator: " | "))")
        for (w, h, stacked) in [(1190, 726, false), (814, 1102, false), (760, 480, false), (1376, 1032, false), (700, 900, true), (600, 900, true), (480, 760, true)] as [(CGFloat, CGFloat, Bool)] {
            let L = FourfoldControllerLayout(size: CGSize(width: w, height: h)); XCTAssertEqual(L.stacked, stacked, "\(w)×\(h)"); XCTAssertEqual(L.flags, [], "\(w)×\(h)")
        }
        let low = FourfoldControllerLayout(size: CGSize(width: 640, height: 480)); XCTAssertFalse(low.stacked, "stacked, its slots would be 23 tall"); XCTAssertEqual(low.flags, [.setting])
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
}
