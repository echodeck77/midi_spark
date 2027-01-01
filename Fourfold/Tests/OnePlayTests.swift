//  OnePlayTests.swift — ONE PLAY (Paul 2027-01-01): what a lane half shows, what a tap on its PLAY does, and what starts a half by itself. The functions are at the top of OutKeys.swift; the lane's button, OUT's key, the header's
//  pips and the strip's rails all ask them.

import XCTest

final class OnePlayTests: XCTestCase {
    private typealias O = OutGridAsSavedTests
    private typealias G = GateModesAsSavedTests
    private static func plays(_ d: PluginState) -> (first: Bool, second: Bool) {
        let e = CCPartsAsSavedTests.render([(d, 16)], frames: 256).ev
        func on(_ cable: UInt8) -> Bool { e.contains { $0.cable == cable && $0.a & 0xF0 == 0x90 && $0.c > 0 } }
        return (on(1), on(2))
    }
    private static func bare(_ l: inout EuclidLine) { l.litNotes = 0; l.notesLitOrder = nil }
    /// Lane 1 alone is heard, its first half on output A and its second on B; the lanes after it are stopped, and lane 2 can lend it a pattern.
    private static func doc(drum: Bool, _ edit: (inout EuclidLine) -> Void = { _ in }, lender: (inout EuclidLine) -> Void = { _ in }, _ page: (inout PluginState) -> Void = { _ in }) -> PluginState {
        O.doc(drum: drum, { l, i in if i == 0 { edit(&l) } else { l.enabled = false; if i == 1 { lender(&l) } } }, page)
    }
    private static func show(_ d: PluginState, _ p: Int) -> EuclideousHalfShow { OutKeysDoc(d).show(p) }
    private static func tapped(_ d: PluginState, _ p: Int) -> PluginState { var s = d, k = OutKeysDoc(d); k.tap(.halfPlay(p)); k.apply(to: &s); return s }
    private static func emptyRiff(_ s: inout PluginState) { s.euclideousLiveGrid = nil; s.euclideousRiff = .empty; s.riffs = [EuclideousRiff](repeating: EuclideousRiff(steps: 8, ranks: [0, 0, 0, 0, 0, 0, 0, 0]), count: 4) }

    /// The heart of it: a half shows `playing` exactly when the engine sounds it, over 600 random lanes: switches, the retired lane switch, masters, no hits, a borrowed pattern, empty stacks and kits, SWAP | LAYER off, an empty riff.
    func testAHalfShowsPlayingExactlyWhenItSounds() {
        var g = SessionRNG(0x0E91A7), seen: [String: Int] = [:], docs: [PluginState] = []
        for n in 0..<600 {
            let drum = n % 2 == 1, follows = g.b(0.2)
            docs.append(Self.doc(drum: drum, { l in
                l.riffOn = g.b(0.75); l.notesOn = g.b(0.75); if g.b(0.15) { l.enabled = false }; if g.b(0.25) { l.pulses = 0 }; if follows { l.euclidFrom = 1 }
                if drum { if g.b(0.2) { l.swapOn = false }; if g.b(0.25) { l.drumPoolLit = [Bool](repeating: false, count: 8) } } else if g.b(0.3) { Self.bare(&l) }
            }, lender: { l in if g.b(0.4) { l.pulses = 0 } }, { s in
                if g.b(0.15) { s.riffMaster = false }; if g.b(0.15) { s.stackMaster = false }; if g.b(0.15) { s.drumMaster = false }; if g.b(0.15) { s.swapMaster = false }
                if !drum, g.b(0.2) { Self.emptyRiff(&s) }
            }))
        }
        let lock = NSLock(); var failures: [String] = []
        DispatchQueue.concurrentPerform(iterations: docs.count) { i in
            let d = docs[i], e = Self.plays(d)
            lock.lock(); defer { lock.unlock() }
            for p in 0..<2 {
                let s = Self.show(d, p), heard = p == 0 ? e.first : e.second
                seen["\(s)", default: 0] += 1
                if (s == .playing) != heard { let l = d.euclideousLinesResolved[0]; failures.append("\(i) part \(p): shows \(s), heard \(heard); hits \(l.pulses) from \(String(describing: l.euclidFrom)) on \(l.riffOnResolved) \(l.notesOnResolved) enabled \(l.enabledResolved)") }
            }
        }
        XCTAssertEqual(failures, [])
        for k in ["playing", "stopped", "held", "empty"] { XCTAssertGreaterThan(seen[k] ?? 0, 40, "\(k): \(seen)") }
    }
    /// ONE tap makes any silent half sound, whatever had stopped it, and a tap on one that plays stops it. An empty riff alone stays silent: there is nothing to light for it.
    func testOneTapStartsAnyHalfAndATapStopsOneThatPlays() {
        typealias Case = (String, (inout EuclidLine) -> Void, (inout PluginState) -> Void)
        for drum in [false, true] { for p in 0..<2 {
            let second = p == 1
            let cases: [Case] = [
                ("its switch off", { if second { $0.notesOn = false } else { $0.riffOn = false } }, { _ in }),
                ("its lane stopped, as 22 factory presets ship lane 4", { $0.enabled = false }, { _ in }),
                ("its header off", { _ in }, { $0.riffMaster = false; $0.stackMaster = false; $0.drumMaster = false; $0.swapMaster = false }),
                ("no hits", { $0.pulses = 0; $0.hitsRequested = 0 }, { _ in }),
                ("nothing lit", { if drum { $0.drumPoolLit = [Bool](repeating: false, count: 8) } else { Self.bare(&$0) } }, { _ in }),
                ("the second drum off", { if drum { $0.swapOn = false } }, { _ in }),
                ("all of it", { $0.pulses = 0; $0.hitsRequested = 0; $0.enabled = false; $0.notesOn = false; $0.riffOn = false; if drum { $0.swapOn = false; $0.drumPoolLit = [Bool](repeating: false, count: 8) } else { Self.bare(&$0) } },
                 { $0.riffMaster = false; $0.stackMaster = false; $0.drumMaster = false; $0.swapMaster = false }),
            ]
            for (name, lane, page) in cases {
                let d = Self.doc(drum: drum, lane, page), e = Self.plays(d), was = second ? e.second : e.first
                let t = Self.tapped(d, p), f = Self.plays(t)
                XCTAssertEqual(second ? f.second : f.first, !was, "\(drum ? "drum" : "melodic") part \(p), \(name): one tap")
                XCTAssertEqual(Self.show(t, p) == .playing, !was, name)
                if was { continue }
                let u = Self.plays(Self.tapped(t, p)); XCTAssertFalse(second ? u.second : u.first, "\(name): and a second stops it")
                XCTAssertEqual(OutKeysDoc(Self.tapped(t, p)).masters, OutKeysDoc(t).masters, "a stop touches no master")
            }
        } }
        let d = Self.doc(drum: false, { $0.riffOn = false }, Self.emptyRiff), t = Self.tapped(d, 0)
        XCTAssertEqual(Self.show(d, 0), .empty); XCTAssertEqual(Self.show(t, 0), .empty); XCTAssertTrue(t.euclideousLinesResolved[0].riffOnResolved, "its switch is on, for the first note written")
        var held = d; held.riffMaster = false; XCTAssertEqual(Self.tapped(held, 0).riffMaster, false, "…and with nothing to hear no master comes on, and no other lane goes off")
    }
    /// What each tap leaves alone: the other half of a stopped lane, and of a lane given its first hit, stays silent; the lowest rung and one hit are what is added.
    func testATapStartsOneHalfAndAddsNoMoreThanItNeeds() {
        for p in 0..<2 {
            let stopped = Self.tapped(Self.doc(drum: false, { $0.enabled = false }), p).euclideousLinesResolved[0]
            XCTAssertEqual([stopped.enabledResolved, stopped.riffOnResolved, stopped.notesOnResolved], [true, p == 0, p == 1], "a stopped lane: one tap, one half")
            let noHits = Self.tapped(Self.doc(drum: false, { $0.pulses = 0; $0.hitsRequested = 0 }), p).euclideousLinesResolved[0]
            XCTAssertEqual([noHits.riffOnResolved, noHits.notesOnResolved], [p == 0, p == 1], "no hits: the half that was asked for"); XCTAssertEqual(noHits.pulses, 1); XCTAssertEqual(noHits.hitsRequested, 1)
        }
        let fresh = PluginState.makeInit(), t = Self.tapped(fresh, 4).euclideousLinesResolved[2]
        XCTAssertEqual(Self.show(fresh, 4), .empty, "a new session's lane 3 has no hits"); XCTAssertEqual(t.pulses, 1); XCTAssertEqual(t.notesOn, fresh.euclideousLinesResolved[2].notesOn, "its empty stack's switch is left alone")
        XCTAssertEqual(Self.tapped(Self.doc(drum: false, Self.bare), 1).euclideousLinesResolved[0].litNotesResolved, 1, "the lowest rung")
        XCTAssertEqual(Self.tapped(Self.doc(drum: true, { $0.drumPoolLit = [Bool](repeating: false, count: 8) }), 1).euclideousLinesResolved[0].drumPoolLit, [true] + [Bool](repeating: false, count: 7))
        let full = Self.doc(drum: false, { $0.notesOn = false }); XCTAssertEqual(Self.tapped(full, 1).euclideousLinesResolved[0].litNotesResolved, full.euclideousLinesResolved[0].litNotesResolved, "rungs that are lit stay as they are")
        // a lane that takes its pattern from another is given no hit of its own, and wakes no master
        let borrows = Self.doc(drum: false, { $0.euclidFrom = 1; $0.riffOn = false }, lender: { $0.pulses = 0 }, { $0.riffMaster = false }), b = Self.tapped(borrows, 0)
        XCTAssertEqual(b.euclideousLinesResolved[0].pulses, borrows.euclideousLinesResolved[0].pulses); XCTAssertEqual(b.riffMaster, false); XCTAssertEqual(Self.show(b, 0), .empty)
    }
    /// Under a header that is stopped: MELODIC leaves that lane's half playing alone (Paul 2026-11-20), a DRUM lane brings the others back (Paul 2026-12-10); the other master stays as it is.
    func testATapUnderAStoppedHeader() {
        for drum in [false, true] { for p in [2, 3] {
            let d = O.doc(drum: drum, { _, _ in }, { $0.riffMaster = false; $0.stackMaster = false; $0.drumMaster = false; $0.swapMaster = false })
            XCTAssertEqual(Self.show(d, p), .held)
            let k = OutKeysDoc(Self.tapped(d, p)), second = p == 3
            XCTAssertEqual((0..<4).map { k.show(2 * $0 + (second ? 1 : 0)) == .playing }, drum ? [true, true, true, true] : [false, true, false, false])
            XCTAssertEqual((0..<4).map { k.show(2 * $0 + (second ? 0 : 1)) }, [.held, .held, .held, .held], "the other halves are as they were")
            XCTAssertEqual(k.masters, OutGridMasters(riff: !drum && !second, stack: !drum && second, drum: drum && !second, kit: drum && second))
        } }
    }
    /// Lighting a rung starts the stack or the kit, on a stopped lane too, and taking one away starts nothing (it used to).
    func testARungStartsItsHalfAndTakingOneAwayDoesNot() {
        for drum in [false, true] { for stopped in [false, true] {
            func rung(_ l: inout EuclidLine, _ k: Int) { if drum { euclideousDrumToggleLit(&l, lane: 0, template: nil, rank: k + 1) } else { euclideousToggleLitPosition(&l, position: k) } }
            let d = Self.doc(drum: drum, { l in if drum { l.drumPoolLit = [Bool](repeating: false, count: 8); l.swapOn = false } else { Self.bare(&l) }; l.notesOn = false; if stopped { l.enabled = false } })
            var s = d; rung(&s.euclideousLines![0], 2)
            XCTAssertTrue(Self.plays(s).second, "drum \(drum) stopped \(stopped): the first rung starts it"); XCTAssertEqual(Self.plays(s).first, !stopped, "…and a stopped lane's other half stays silent")
            s.euclideousLines![0].notesOn = false; rung(&s.euclideousLines![0], 4); XCTAssertTrue(Self.plays(s).second, "so does any other")
            s.euclideousLines![0].notesOn = false; rung(&s.euclideousLines![0], 4); XCTAssertFalse(s.euclideousLines![0].notesOnResolved, "taking one away leaves a stopped stack stopped"); XCTAssertFalse(Self.plays(s).second)
            var off = d; off.stackMaster = false; off.swapMaster = false; rung(&off.euclideousLines![0], 2)
            XCTAssertEqual(Self.show(off, 1), .held, "under a stopped header it stays silent and shows as held"); XCTAssertFalse(Self.plays(off).second)
        } }
    }
    /// A lane's first hit starts it when neither half would play it; no later hit, and no hit on a lane with a half that plays, changes a switch. A drag that only passes through 0, or comes back to it, leaves the switches as it found them.
    func testAFirstHitStartsASilentLane() {
        func lane(_ on: Bool, enabled: Bool = true, pulses: Int = 0) -> EuclidLine { G.melodic { $0.pulses = pulses; $0.hitsRequested = pulses; $0.riffOn = on; $0.notesOn = on; $0.enabled = enabled; $0.customHits = nil } }
        func switches(_ l: EuclidLine) -> [Bool] { [l.enabledResolved, l.riffOnResolved, l.notesOnResolved] }
        for write in [{ (l: inout EuclidLine) in let was = l; euclideousSliderCommit(.hits, &l, snapshot: was, newValue: 3) }, { (l: inout EuclidLine) in euclideousToggleStepHit(&l, box: 2) }] {
            var l = lane(false); write(&l); XCTAssertGreaterThan(l.pulses, 0); XCTAssertEqual(switches(l), [true, true, false], "both halves off: the riff starts")
            l = lane(true, enabled: false); write(&l); XCTAssertEqual(switches(l), [true, true, false], "a stopped lane: the riff alone starts")
            l = lane(true); l.riffOn = false; write(&l); XCTAssertEqual(switches(l), [true, false, true], "a stack that plays is enough")
            l = lane(true); l.riffOn = false; Self.bare(&l); write(&l); XCTAssertEqual(switches(l), [true, true, true], "a stack with nothing lit is not")
            l = lane(false, pulses: 2); write(&l); XCTAssertEqual(switches(l), [true, false, false], "not its first hit")
            l = lane(true, enabled: false, pulses: 2); write(&l); XCTAssertEqual(l.enabledResolved, false)
        }
        // one drag, all from the lane as it was at touch-down
        let down = lane(true, enabled: false); var l = down
        euclideousSliderCommit(.hits, &l, snapshot: down, newValue: 4); euclideousSliderRevert(.hits, &l, snapshot: down); XCTAssertEqual(l, down, "taken back: the lane is as it was")
        let playing = lane(false, pulses: 3); l = playing
        euclideousSliderCommit(.hits, &l, snapshot: playing, newValue: 0); euclideousSliderCommit(.hits, &l, snapshot: playing, newValue: 2); XCTAssertEqual(switches(l), [true, false, false], "a drag through 0 starts nothing")
        var lender = lane(false); euclideousToggleStepHit(&lender, box: 1, starts: false); XCTAssertEqual(switches(lender), [true, false, false], "a tap on a lane that borrows the pattern starts no other")
    }
    /// The pips, and what VoiceOver says.
    func testTheFourLooks() {
        let all: [EuclideousHalfShow] = [.playing, .held, .stopped, .empty]
        XCTAssertEqual(all.map(euclideousHalfPip), [.filled(opacity: 1), .filled(opacity: 0.30), .outline, .empty])
        XCTAssertEqual(all.map(euclideousHalfOpacity), [1, 0.4, 1, 0.42]); XCTAssertEqual(all.map(\.on), [true, true, false, false])
        XCTAssertEqual(all.map(\.spoken), ["on", "on, held by header", "off", "off, nothing to play"])
        XCTAssertEqual([euclideousPartPlaySpoken(lane: 1, second: true, drum: true), euclideousPartPlaySpoken(lane: 0, second: false, drum: false)], ["Play kit, lane 2", "Play riff, lane 1"])
        // on OUT: the key says and shows the same, and the S over a half with nothing to play is dim unless it is lit
        let fresh = PluginState.makeInit().euclideousLinesResolved
        func state(_ solo: UInt8) -> OutGridState { outGridState(lines: fresh, masters: OutGridMasters(), mutes: EuclideousOutputMutes(), soloSilenced: { _, _ in false }, ranks: { _, _ in 0 }, soloedParts: solo, layout: .keys) }
        XCTAssertEqual(state(0).shows, [.playing, .empty, .playing, .empty, .empty, .empty, .empty, .empty], "a new session")
        XCTAssertEqual(OutGridAX.value(.halfPlay(1), state(0)), "off, nothing to play"); XCTAssertEqual(OutGridAX.key(.halfPlay(1)) { _ in false }, "Play stack, lane 1")
        XCTAssertTrue(state(0).dims(key: .halfSolo(1))); XCTAssertFalse(state(0b10).dims(key: .halfSolo(1))); XCTAssertFalse(state(0).dims(key: .halfSolo(0))); XCTAssertFalse(state(0).dims(key: .outMute(0)))
    }
    /// The presets: 22 of the 63 have a stopped lane. It shows stopped, and one tap plays it.
    func testThePresetsStoppedLanesShowStoppedAndStartWithOneTap() {
        var lanes = 0, presets = 0
        for p in EuclideousPresets.all {
            let d = p.make(), lines = d.euclideousLinesResolved; var any = false
            for i in 0..<4 where !lines[i].enabledResolved {
                any = true; lanes += 1
                XCTAssertEqual(Self.show(d, 2 * i), .stopped, "\(p.name) lane \(i + 1)"); XCTAssertEqual(Self.show(Self.tapped(d, 2 * i), 2 * i), .playing, "\(p.name) lane \(i + 1)")
            }
            if any { presets += 1 }
        }
        XCTAssertEqual(presets, 22); XCTAssertGreaterThanOrEqual(lanes, 22)
    }
}
