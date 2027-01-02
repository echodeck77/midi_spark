//  EmitterTogglesTests.swift — EMITTER TOGGLES ON THE CONTROLLER (Docs/ferry-controller-toggles.md) §7 tests 7 to 9: taps and bar lines, what a Controller saves and what a reopened session does, and what happens when a Controller goes.
//  The engine is the real Router under `GateRig`'s clock, or the real audio unit under `SessionHost`; the Controller is its real state.

import XCTest

final class EmitterTogglesTests: XCTestCase {
    /// An instance: the engine, and what the desk asks of an audio unit.
    private final class Deck: FourfoldEmitterUnit {
        var instanceID: String?, hostName: String?, isDrumSession = false, emitterEarly = 0.0
        let emitters = FourfoldEmitters(), rig: GateRig; var frames = 48, words: [FourfoldEmitterWord] = []
        init(_ name: String = "", drum: Bool = false, tempo: Double = 120) {
            hostName = name; isDrumSession = drum
            var s = PluginState.makeInit(), l = s.euclideousLinesResolved
            for i in 0..<4 { l[i].enabled = true; l[i].riffOn = true; l[i].notesOn = false; l[i].pulses = 4; l[i].steps = 4; l[i].rate = .r1_16; l[i].riffOutMask = UInt8(1) << UInt8(i) }
            s.euclideousLines = l; s.busChannels = [1, 2, 3, 4]; rig = GateRig(s, tempo: tempo)
        }
        var emitterClock: FourfoldEmitterClock { .init(running: rig.playing && rig.ts > 0, beat: rig.beat, tempo: rig.tempo, barBeats: 4, buffer: Double(frames) / GateRig.sr, run: rig.router.sceneRun) }
        var emitterSeen: FourfoldEmitterSeen { FourfoldEmitterSeen(rig.router.gateSeen) }
        func sendEmitters(_ w: FourfoldEmitterWord) { rig.word = w; words.append(w) }
        /// The beats output `o` plays from `a` to `b`, by the host's clock (only while nothing jumps).
        func heard(_ o: Int, _ a: Double, _ b: Double) -> Int { let (x, y) = (rig.sample(of: a) - 1, rig.sample(of: b) - 1); return rig.rec.ev.filter { $0.cable == UInt8(o + 1) && $0.isOn && $0.t >= x && $0.t < y }.count }
    }
    /// A host: all its instances on one clock, and each one's 30 Hz tick.
    private final class Stage {
        let desk = FourfoldEmitterDesk(), list = FourfoldInstanceList(); var decks: [Deck] = []; private var due = 0.0
        init(_ d: [Deck], join: Bool = true) { decks = d; if join { d.forEach { list.join($0) } } }
        func play(to b: Double) { while decks[0].rig.beat < b - 1e-9 { window() } }
        func window() { for d in decks { d.rig.window(d.frames) }; if decks[0].rig.ts >= due { due = decks[0].rig.ts + 1600; decks.forEach { desk.tick($0) } } }
        func stop() { decks.forEach { $0.rig.playing = false }; for _ in 0..<100 { window() } }
        func start() { decks.forEach { $0.rig.playing = true; $0.rig.jump(to: 0) } }
        func controller(_ saved: [String: Any]? = nil) -> FourfoldControllerState { FourfoldControllerState(saved: saved, live: list, desk: desk) }
    }
    private static let ms = 0.002      // beats, at 120

    // MARK: test 7

    func testATapCuesTheNextBarLineAtLeast60MsAhead() {
        for (before, line) in [(61.0, 8.0), (59, 12), (1500, 8), (1, 12)] {
            let d = Deck(), s = Stage([d]); s.play(to: 8 - before * Self.ms); s.desk.tap(d, 1)
            XCTAssertEqual(d.emitters.cue, .init(after: 2, line: line), "\(before) ms before"); XCTAssertEqual(d.emitters.cued, 2); XCTAssertEqual(d.emitters.out, 0)
            s.play(to: 20); XCTAssertEqual(d.emitters.out, 2); XCTAssertEqual(d.emitters.cued, 0)
            XCTAssertEqual(d.heard(1, line - 1, line), 4); XCTAssertEqual(d.heard(1, line, 20), 0); XCTAssertEqual(d.heard(0, 4, 20), 64, "the others play on")
        }
        // two buffers, where that is longer
        for (frames, before, line) in [(2048, 90.0, 8.0), (2048, 80, 12), (4096, 172, 8), (4096, 168, 12)] as [(Int, Double, Double)] {
            let d = Deck(); d.frames = frames; let s = Stage([d]); d.rig.window(48); d.rig.jump(to: 8 - before * Self.ms); s.desk.tap(d, 0); XCTAssertEqual(d.emitters.cue?.line, line, "\(frames), \(before) ms")
        }
        // other metres and tempos: always a bar line, never nearer than 60 ms, never further than a bar and 60 ms
        for bar in [1.5, 2, 3, 3.5, 4, 5, 7, 0.25] { for tempo in [40.0, 97.3, 300] { for k in 0..<400 {
            let c = FourfoldEmitterClock(running: true, beat: Double(k) * 0.0731, tempo: tempo, barBeats: bar, buffer: 0.005, run: 1), n = c.nextLine
            XCTAssertEqual((n / bar).rounded(), n / bar, accuracy: 1e-9); XCTAssertTrue(c.isAhead(n)); XCTAssertLessThanOrEqual((n - c.beat), bar + 0.0601 * tempo / 60)
        } } }
    }
    func testASecondTapTakesTheCueBackAndInTheLast60MsItIsForTheNextLine() {
        // two taps in one bar
        var d = Deck(), s = Stage([d]); s.play(to: 5); s.desk.tap(d, 0); s.play(to: 6); s.desk.tap(d, 0); XCTAssertNil(d.emitters.cue); XCTAssertEqual(d.emitters.cued, 0); s.play(to: 12); XCTAssertEqual(d.heard(0, 4, 12), 32); XCTAssertEqual(d.emitters.out, 0)
        // a third puts it back; another output joins the same line
        d = Deck(); s = Stage([d]); s.play(to: 5); for _ in 0..<3 { s.desk.tap(d, 0) }; s.desk.tap(d, 3); XCTAssertEqual(d.emitters.cue, .init(after: 0b1001, line: 8)); s.play(to: 12); XCTAssertEqual(d.emitters.out, 0b1001); XCTAssertEqual(d.heard(0, 8, 12), 0); XCTAssertEqual(d.heard(3, 8, 12), 0)
        // in the last 60 ms the landing stands, and the tap is for the line after it
        d = Deck(); s = Stage([d]); s.play(to: 5); s.desk.tap(d, 0); s.play(to: 8 - 59 * Self.ms); s.desk.tap(d, 0); s.desk.tap(d, 1)
        XCTAssertEqual(d.emitters.cue, .init(after: 1, line: 8)); XCTAssertEqual(d.emitters.held, 0b11); XCTAssertEqual(d.emitters.cued, 0b11)
        s.play(to: 9); XCTAssertEqual(d.emitters.out, 1); XCTAssertEqual(d.emitters.cue, .init(after: 2, line: 12), "held until the first has landed"); s.play(to: 16)
        XCTAssertEqual([d.heard(0, 4, 8), d.heard(0, 8, 12), d.heard(0, 12, 16), d.heard(1, 8, 12), d.heard(1, 12, 16)], [16, 0, 16, 16, 0]); XCTAssertEqual(d.emitters.out, 2)
        // …and a second tap in there takes that one back
        d = Deck(); s = Stage([d]); s.play(to: 5); s.desk.tap(d, 0); s.play(to: 8 - 50 * Self.ms); s.desk.tap(d, 0); s.desk.tap(d, 0); s.play(to: 16); XCTAssertEqual(d.emitters.out, 1); XCTAssertEqual(d.heard(0, 8, 16), 0)
    }
    func testCuesOnBothSidesAtOnceShareOneLineAndTheLead() {
        let a = Deck("a", drum: true), b = Deck("b", drum: true), s = Stage([a, b]); b.emitterEarly = 0.125; a.emitterEarly = 0.05
        s.desk.hold(a, by: s); s.desk.hold(b, by: s, bringing: 0b0011); s.play(to: 5); s.desk.tap(b, 0); s.desk.tap(a, 0); s.desk.tap(b, 2)
        XCTAssertEqual(a.emitters.cue, .init(after: 1, line: 8)); XCTAssertEqual(b.emitters.cue, .init(after: 0b0110, line: 8))
        XCTAssertEqual(a.rig.word.line, b.rig.word.line); XCTAssertEqual(a.rig.word.lead, 0.125, "a lets go as early as b's notes can come"); XCTAssertEqual(b.rig.word.lead, 0, "a brings nothing in")
        b.emitterEarly = 0.15; s.play(to: 6); XCTAssertEqual(a.rig.word.lead, 0.15, "FEEL moved while it waits")
        s.play(to: 12); XCTAssertEqual([a.emitters.out, b.emitters.out], [1, 0b0110]); XCTAssertEqual([a.heard(0, 4, 8), a.heard(0, 8, 12), b.heard(0, 4, 8), b.heard(0, 8, 12)], [16, 0, 0, 16])
    }
    /// §3.3: stopped, a tap lands at once; a stop, a loop or a jump before the line lands it there, and the main thread hears of it.
    func testStoppedItLandsAtOnceAndAStopOrALoopLandsIt() {
        var d = Deck(), s = Stage([d]); d.rig.playing = false; s.window(); s.desk.tap(d, 2); XCTAssertEqual(d.emitters.out, 4); XCTAssertNil(d.emitters.cue); s.start(); s.play(to: 4); XCTAssertEqual(d.heard(2, 0, 4), 0); XCTAssertEqual(d.heard(0, 0, 4), 16)
        d = Deck(); s = Stage([d]); s.play(to: 5); s.desk.tap(d, 0); s.stop(); XCTAssertEqual(d.emitters.out, 1); XCTAssertNil(d.emitters.cue); s.desk.tap(d, 0); XCTAssertEqual(d.emitters.out, 0); s.window(); XCTAssertEqual(d.rig.out, 0)
        for to in [0.0, 30] { d = Deck(); s = Stage([d]); s.play(to: 5); s.desk.tap(d, 0); d.rig.jump(to: to); let t = Int64(d.rig.ts); s.play(to: to + 1); XCTAssertEqual(d.emitters.out, 1, "jumped to \(to)"); XCTAssertEqual(d.rig.rec.ev.filter { $0.cable == 1 && $0.isOn && $0.t >= t }.count, 0)
            s.play(to: to + 1.5); s.desk.tap(d, 0); XCTAssertEqual(d.emitters.cue?.line, to == 0 ? 4 : 32) }
        // a loop of two bars, round and round: what has landed stays
        d = Deck(); s = Stage([d]); s.play(to: 2); s.desk.tap(d, 0); s.play(to: 8); for _ in 0..<4 { d.rig.jump(to: 0); let t = Int64(d.rig.ts); s.play(to: 8); XCTAssertEqual(d.rig.rec.ev.filter { $0.cable == 1 && $0.isOn && $0.t >= t }.count, 0) }
        XCTAssertEqual(d.emitters.out, 1)
    }

    // MARK: test 8

    /// Exactly what 1.2.0 (`19eadd5e`) makes of a saved Controller: the two IDs, and no other key.
    private func as120(_ s: [String: Any]) -> [String: Any] { var ids = ["left", "right"].map { FourfoldInstanceID.valid(s[$0]) }; if ids[0] != nil, ids[0] == ids[1] { ids[1] = nil }; var o: [String: Any] = [:]; if let l = ids[0] { o["left"] = l }; if let r = ids[1] { o["right"] = r }; return o }
    func testWhatAControllerSaves() {
        let a = Deck("a"), b = Deck("b", drum: true), s = Stage([a, b]), c = s.controller(); var told = 0; c.changed = { told += 1 }
        let plain = c.choice.saved; XCTAssertEqual(NSDictionary(dictionary: plain), ["left": a.instanceID!, "right": b.instanceID!], "every emitter in: what 1.2.0 saves, key for key")
        a.rig.playing = false; b.rig.playing = false; s.window(); c.tapEmitter(0, .left); c.tapEmitter(3, .left); c.tapEmitter(1, .right)
        XCTAssertEqual(NSDictionary(dictionary: c.choice.saved), ["left": a.instanceID!, "right": b.instanceID!, "leftOut": 0b1001, "rightOut": 0b0010]); XCTAssertEqual(told, 3)
        c.choose(b.instanceID!, .left); XCTAssertEqual(NSDictionary(dictionary: c.choice.saved), ["left": b.instanceID!, "right": a.instanceID!, "leftOut": 0b0010, "rightOut": 0b1001], "they go with the instance as the sides swap")
        XCTAssertEqual([a.emitters.out, b.emitters.out], [0b1001, 0b0010]); XCTAssertNotNil(try? PropertyListSerialization.data(fromPropertyList: c.choice.saved, format: .binary, options: 0), "a host can save it")
        // what 1.2.0 does with it: it reads the two IDs, and drops the rest as it next saves. And what this build does with one of 1.2.0's: every emitter in
        XCTAssertEqual(NSDictionary(dictionary: as120(c.choice.saved)), ["left": b.instanceID!, "right": a.instanceID!]); let old = FourfoldControllerChoice(saved: plain); XCTAssertEqual(old.outs, [0, 0]); XCTAssertEqual(NSDictionary(dictionary: old.saved), NSDictionary(dictionary: plain))
        // nonsense is none
        for x: Any in ["x", -1, 0x30, 1e30, [1], NSNull()] { let o = FourfoldControllerChoice(saved: ["left": a.instanceID!, "leftOut": x]).outs[0]; XCTAssertTrue(o <= 15, "\(x)") }
        XCTAssertEqual(FourfoldControllerChoice(saved: ["leftOut": 3]).outs, [0, 0], "no instance, nothing out")
    }
    private func document(_ h: SessionHost) { h.au.editDocument { s in var l = s.euclideousLinesResolved; for i in 0..<4 { l[i].enabled = true; l[i].riffOn = true; l[i].pulses = 4; l[i].steps = 4; l[i].rate = .r1_16; l[i].riffOutMask = UInt8(1) << UInt8(i) }; s.euclideousLines = l; s.busChannels = [1, 2, 3, 4] } }
    private func ons(_ h: SessionHost, _ bars: Double = 1) -> [Int] { h.events = []; h.hold([48, 52, 55]); h.clock.locate(0); h.play(to: 4 * bars, frames: 256); let n = (0..<5).map { c in h.events.filter { $0.cable == UInt8(c) && $0.b0 & 0xF0 == 0x90 && $0.b2 > 0 }.count }; h.stop(256); return n }
    /// On the real audio units, the host giving each its session on a thread of its own: the Controller before its Fourfolds, and after them.
    func testAReopenedSessionHasTheSameEmittersOut() {
        func bg(_ f: @escaping () -> Void) { let g = DispatchGroup(); DispatchQueue.global().async(group: g, execute: f); g.wait() }
        var session: [String: Any] = [:], kept: [String: Any] = [:], id = ""
        autoreleasepool {
            let h = SessionHost(); document(h); SessionHost.turn(); id = h.au.instanceID!; let c = FourfoldControllerState(); while c.connected(.left)?.id != id { c.choose(id, .left) }
            h.stop(256); c.tapEmitter(0, .left); c.tapEmitter(2, .left); XCTAssertEqual(ons(h)[1...4].map { $0 > 0 }, [false, true, false, true]); kept = c.choice.saved; session = h.au.fullState!
            XCTAssertEqual(kept["leftOut"] as? Int, 5); XCTAssertEqual(session.keys.filter { $0.hasPrefix("com.") }.sorted(), ["com.paulbarrett.fourfold.document", "com.paulbarrett.fourfold.instance"], "Fourfold saves nothing new")
            FourfoldInstanceList.shared.leave(h.au); SessionHost.turn()
        }
        SessionHost.turn()
        // ── the Controller first: not one note of A or C, from the very first buffer, before the main thread has had a turn
        autoreleasepool {
            let c = FourfoldControllerState(); bg { FourfoldControllerState.brought(kept) }; let k = kept; DispatchQueue.main.async { c.restore(k) }
            let h = SessionHost(allocate: false); bg { h.au.fullState = session }; h.allocate()
            XCTAssertEqual(ons(h)[1...4].filter { $0 > 0 }.count, 0, "(no session yet: it is given to the main thread)"); XCTAssertEqual(h.au.emitterSeen.out, 5, "…and A and C are out already")
            SessionHost.turn(); XCTAssertEqual(h.au.instanceID, id); XCTAssertEqual(h.au.emitters.out, 5); XCTAssertEqual(ons(h)[1...4].map { $0 > 0 }, [false, true, false, true]); XCTAssertEqual(c.choice.saved["leftOut"] as? Int, 5)
            XCTAssertEqual(FourfoldEmitterStore.shared.get(id), 0, "(said once)")
            FourfoldInstanceList.shared.leave(h.au); SessionHost.turn()
        }
        SessionHost.turn()
        // ── the Controller last: until its session comes every emitter is in, and from then on the two are out, at once
        autoreleasepool {
            let h = SessionHost(allocate: false); bg { h.au.fullState = session }; h.allocate(); SessionHost.turn(); XCTAssertEqual(h.au.instanceID, id); XCTAssertEqual(ons(h)[1...4].filter { $0 > 0 }.count, 4)
            let c = FourfoldControllerState(); bg { FourfoldControllerState.brought(kept) }; c.restore(kept); XCTAssertEqual(h.au.emitters.out, 5); XCTAssertEqual(ons(h)[1...4].map { $0 > 0 }, [false, true, false, true])
            // ── a copy the host makes now has an ID of its own, and every emitter in
            let copy = SessionHost(allocate: false); bg { copy.au.fullState = session }; copy.allocate(); SessionHost.turn(); XCTAssertNotEqual(copy.au.instanceID, id); XCTAssertEqual(copy.au.emitters.out, 0); XCTAssertEqual(ons(copy)[1...4].filter { $0 > 0 }.count, 4)
            FourfoldInstanceList.shared.leave(copy.au); FourfoldInstanceList.shared.leave(h.au); SessionHost.turn()
        }
    }
    /// §1.3: nothing of the toggles is in the document: no undo step, no scene, no change of what is saved.
    func testTheDocumentKnowsNothingOfThem() {
        let h = SessionHost(); document(h); SessionHost.turn(); let id = h.au.instanceID!, c = FourfoldControllerState(); while c.connected(.left)?.id != id { c.choose(id, .left) }
        let was = h.au.uiSceneDocument(), snap = h.au.fullState!["com.paulbarrett.fourfold.document"] as! Data; h.stop(256); for o in 0..<4 { c.tapEmitter(o, .left) }; XCTAssertEqual(h.au.emitters.out, 15); XCTAssertEqual(h.au.uiSceneDocument(), was)
        XCTAssertEqual(try! JSONDecoder().decode(PluginState.self, from: h.au.fullState!["com.paulbarrett.fourfold.document"] as! Data), try! JSONDecoder().decode(PluginState.self, from: snap))
        // a session, a preset and a scene arriving change none of them
        h.load(was); SessionHost.turn(); XCTAssertEqual(h.au.emitters.out, 15); h.au.currentPreset = h.au.factoryPresets?.first; SessionHost.turn(); XCTAssertEqual(h.au.emitters.out, 15); XCTAssertEqual(ons(h), [0, 0, 0, 0, 0])
        FourfoldInstanceList.shared.leave(h.au); SessionHost.turn()
    }

    // MARK: test 9

    /// §3.6, §3.7, §5.3: with one Controller and with two, playing and stopped.
    func testWhenTheLastControllerGoes() {
        for two in [false, true] { for playing in [true, false] {
            let n = "\(two ? "two" : "one"), \(playing ? "playing" : "stopped")", a = Deck("a"), s = Stage([a]); var c: FourfoldControllerState? = s.controller(), other: FourfoldControllerState? = two ? s.controller() : nil
            if !playing { a.rig.playing = false }; s.play(to: playing ? 1 : 0); s.window(); c!.tapEmitter(0, .left); if playing { s.play(to: 5) }; XCTAssertEqual(a.emitters.out, 1, n); XCTAssertTrue(a.emitters.isHeld); XCTAssertFalse(a.emitters.isLeftOut)
            if playing { c!.tapEmitter(1, .left); XCTAssertEqual(a.emitters.cued, 2) }
            if two { XCTAssertEqual(other!.choice.outs[0], 1, "\(n): it shows the same"); other!.tapEmitter(2, .left); XCTAssertEqual(playing ? a.emitters.cued : a.emitters.out, playing ? 6 : 5)
                c = nil; for _ in 0..<40 { s.window() }; XCTAssertEqual(playing ? a.emitters.cued : a.emitters.out, playing ? 6 : 5, "\(n): one of two has gone, and nothing changes"); XCTAssertTrue(a.emitters.isHeld); other = nil } else { c = nil }
            for _ in 0..<40 { s.window() }
            XCTAssertFalse(a.emitters.isHeld, n); XCTAssertEqual(a.emitters.cued, 0, "\(n): what waited is dropped"); XCTAssertEqual(a.emitters.out, playing ? 1 : 0, "\(n): out until the transport stops")
            guard playing else { continue }
            XCTAssertTrue(a.emitters.isLeftOut); s.play(to: 12); XCTAssertEqual(a.heard(0, 8, 12), 0); XCTAssertEqual(a.heard(1, 8, 12), 16, "\(n): the cue never lands")
            s.stop(); XCTAssertEqual(a.emitters.out, 0); XCTAssertFalse(a.emitters.isLeftOut); s.start(); s.play(to: 4); XCTAssertEqual(a.heard(0, 0, 4), 16, "\(n): back in")
        } }
    }
    func testASideThatChoosesAnotherLetsTheFirstGo() {
        let a = Deck("a"), b = Deck("b"), x = Deck("x"), s = Stage([a, b, x]), c = s.controller(); s.play(to: 1); c.tapEmitter(0, .left); s.play(to: 5); c.tapEmitter(3, .left); c.choose(x.instanceID!, .left)
        XCTAssertEqual(a.emitters.out, 1); XCTAssertEqual(a.emitters.cued, 0); XCTAssertTrue(a.emitters.isLeftOut); XCTAssertEqual(c.choice.outs, [0, 0]); XCTAssertEqual(x.emitters.out, 0, "all four in"); XCTAssertTrue(b.emitters.isHeld)
        // §5.3: its own OUT lets one in at once, and only one that is out and that no Controller has
        XCTAssertFalse(s.desk.letIn(a, 1)); XCTAssertFalse(s.desk.letIn(b, 0)); s.play(to: 9); XCTAssertEqual(a.heard(0, 8, 9), 0); XCTAssertTrue(s.desk.letIn(a, 0)); XCTAssertEqual(a.emitters.out, 0); s.play(to: 11); XCTAssertEqual(a.heard(0, 10, 11), 4); XCTAssertEqual(a.rig.word.packed, 0, "and its word is empty")
        // chosen again while still out, it keeps what it has: nothing heard changes
        c.choose(a.instanceID!, .left); c.tapEmitter(1, .left); s.play(to: 13); c.choose(x.instanceID!, .left); XCTAssertTrue(a.emitters.isLeftOut); c.choose(a.instanceID!, .right); XCTAssertEqual(a.emitters.out, 2); XCTAssertEqual(c.choice.outs, [0, 2]); XCTAssertFalse(s.desk.letIn(a, 1), "a Controller has it: M is the ordinary mute")
        s.stop(); XCTAssertEqual(a.emitters.out, 2, "held, it stays out over a stop")
    }
    /// A cue in its last 60 ms lands though the Controller goes; an instance its host stops and starts again is the same one still.
    func testTheLandingStandsAndAStoppedInstanceIsWaitedFor() {
        let a = Deck("a"), s = Stage([a]); var c: FourfoldControllerState? = s.controller(); s.play(to: 5); c!.tapEmitter(0, .left); s.play(to: 8 - 50 * Self.ms); c = nil; s.play(to: 9); XCTAssertEqual(a.emitters.out, 1); XCTAssertEqual(a.heard(0, 8, 9), 0); XCTAssertTrue(a.emitters.isLeftOut)
        let b = Deck("b"), t = Stage([b]), d = t.controller(); b.rig.playing = false; t.window(); d.tapEmitter(2, .left); t.list.leave(b); XCTAssertNil(d.connected(.left)); XCTAssertEqual(b.emitters.out, 4); XCTAssertEqual(d.choice.saved["leftOut"] as? Int, 4, "saved while it is away"); t.list.join(b); t.window()
        XCTAssertEqual(b.emitters.out, 4); XCTAssertTrue(b.emitters.isHeld)
    }
    /// §3.7: no window anywhere: the instance's own clock finds the landing, and who watches is told.
    func testWithNoWindowACueStillLandsAndIsTold() {
        let a = Deck("a"), s = Stage([a]), c = s.controller(); var told = 0; c.changed = { told += 1 }; s.play(to: 5); c.tapEmitter(0, .left); XCTAssertEqual(told, 0, "a cue isn't saved"); XCTAssertNil(c.choice.saved["leftOut"]); s.play(to: 8.2); XCTAssertEqual(told, 1); XCTAssertEqual(c.choice.saved["leftOut"] as? Int, 1)
    }
}
