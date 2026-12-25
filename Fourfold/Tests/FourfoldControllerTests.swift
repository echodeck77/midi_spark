//  FourfoldControllerTests.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §3 and §4.12, §8 tests 3, 4 and 9: what the instances are called, which two the Controller shows, and the window's frames.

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
                case 0, 1: next += 1; here.append(instance(next, Bool.random(using: &rng))); c.update(here)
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

    // MARK: frames

    func testEveryFrameAtEveryHostSize() {
        var flagged: [String] = []
        for w in stride(from: 320, through: 1376, by: 8) { for h in stride(from: 320, through: 1376, by: 8) {
            let size = CGSize(width: w, height: h), L = FourfoldControllerLayout(size: size), all = L.selectors + L.cards, window = CGRect(origin: .zero, size: size)
            XCTAssertTrue(all.allSatisfy { window.insetBy(dx: 11.99, dy: 11.99).contains($0) }, "\(w)×\(h): inside, 12 from the edges"); for i in all.indices { for j in all.indices where j > i { XCTAssertFalse(all[i].insetBy(dx: 0.01, dy: 0.01).intersects(all[j]), "\(w)×\(h)") } }
            XCTAssertEqual(L.selectors[0].size, L.selectors[1].size); XCTAssertEqual(L.cards[0].size, L.cards[1].size); XCTAssertEqual(L.selectors[0].height, 44); XCTAssertEqual(L.selectors[0].width, L.cards[0].width)
            XCTAssertEqual(L.stacked ? L.selectors[1].minY - L.cards[0].maxY : L.selectors[1].minX - L.cards[0].maxX, 12, accuracy: 0.001)
            if L.stacked { XCTAssertFalse(FourfoldControllerLayout(size: size, stacked: false).flags.isEmpty, "\(w)×\(h): stacked only where side by side does not fit") }
            let slots = FourfoldScenesLayout(body: L.body(.left).size, rec: false).slots, fits = slots.allSatisfy { $0.width >= 44 && $0.height >= 44 }; XCTAssertTrue(fits || L.flags.contains(.slotUnder44), "\(w)×\(h)")
            if !L.flags.isEmpty { flagged.append("\(w)×\(h)") }
            for rows in [1, 3, 40] { let m = L.menu(.right, rows: rows, in: size); XCTAssertTrue(window.contains(m), "\(w)×\(h): the menu stays in the window"); XCTAssertGreaterThanOrEqual(m.height, 44) }
        } }
        for (w, h, stacked) in [(1190, 726, false), (814, 1102, false), (760, 480, false), (1376, 1032, false), (480, 760, true), (340, 700, true)] as [(CGFloat, CGFloat, Bool)] {
            let L = FourfoldControllerLayout(size: CGSize(width: w, height: h)); XCTAssertEqual(L.stacked, stacked, "\(w)×\(h)"); XCTAssertEqual(L.flags, [], "\(w)×\(h)")
        }
        XCTAssertFalse(flagged.contains("760×480")); print("CONTROLLER flagged sizes: \(flagged.count), the largest of them \(flagged.last ?? "none")")
    }
}
