//  OutGridTests.swift — OUT GRID (Docs/ferry-out-grid.md) §9 tests 2–5 and 7–10: the pure layer, the note model fed by the real Router, and the looks. Test 1 is `OutGridAsSavedTests` and the golden harness.

import XCTest
import AppKit

final class OutGridTests: XCTestCase {

    // MARK: §4.3 / §7.1 — test 2: a lane's header

    func testLaneMuteTapPutsBackWhatItTurnedOff() {
        // riff on, stack off → tap → both off → tap → riff on, stack off
        let was = LanePlayFlags(first: true, second: false)
        let a = laneMuteTap(was, remembered: nil)
        XCTAssertEqual(a.flags, .bothOff); XCTAssertEqual(a.remembered, was)
        let b = laneMuteTap(a.flags, remembered: a.remembered)
        XCTAssertEqual(b.flags, was); XCTAssertNil(b.remembered, "used up")
        // both off with nothing remembered → both on
        XCTAssertEqual(laneMuteTap(.bothOff, remembered: nil).flags, .bothOn)
        // every state a document can hold comes back as it was stored: a flag never touched (nil) stays never touched
        for f in [nil, true, false] as [Bool?] { for s in [nil, true, false] as [Bool?] where !(f == false && s == false) {
            let x = LanePlayFlags(first: f, second: s), t = laneMuteTap(x, remembered: LanePlayFlags(first: false, second: true))     // a stale memory is replaced
            XCTAssertEqual(t.flags, .bothOff); XCTAssertEqual(laneMuteTap(t.flags, remembered: t.remembered).flags, x)
        } }
    }

    // MARK: §3.4 / §7.2 — test 3: the light

    func testOutLight() {
        for gate in [0.001, 0.03, 0.1, 0.5, 4, .infinity] {
            XCTAssertEqual(outLight(age: -0.5, gate: gate), 0); XCTAssertEqual(outLight(age: 0, gate: gate), 0, "0 at the note-on, and before it")
            var t = 0.0; while t < 6 { let v = outLight(age: t, gate: gate); XCTAssertGreaterThanOrEqual(v, 0); XCTAssertLessThanOrEqual(v, 1); t += 0.003 }
            if gate.isFinite { for d in [0.22, 0.25, 1, 60] { XCTAssertEqual(outLight(age: gate + d, gate: gate), 0, accuracy: 1e-9, "\(gate): dark 220 ms after its note-off") }
                XCTAssertGreaterThan(outLight(age: gate + 0.2, gate: gate), 0, "\(gate): still fading just before") }
        }
        XCTAssertGreaterThan((0..<250).map { outLight(age: Double($0) / 1000, gate: 0.001) }.max()!, 0.7, "a 1 ms gate still shows")
        // held: up in 50 ms, then 100 % → 72 % with a time constant of 150 ms
        XCTAssertEqual(outLight(age: 0.025, gate: 2), 0.5, accuracy: 1e-9); XCTAssertEqual(outLight(age: 0.05, gate: 2), 1, accuracy: 1e-9)
        XCTAssertEqual(outLight(age: 0.2, gate: 2), 0.72 + 0.28 / M_E, accuracy: 1e-9); XCTAssertEqual(outLight(age: 1.9, gate: 2), 0.72, accuracy: 1e-4)
        // then out over 220 ms, from the level it had, without a step
        let off = outLight(age: 0.4, gate: 0.4)
        XCTAssertEqual(outLight(age: 0.4 + 1e-9, gate: 0.4), off, accuracy: 1e-6); XCTAssertEqual(outLight(age: 0.51, gate: 0.4), off / 2, accuracy: 1e-9)
        XCTAssertEqual(outLight(age: 3, gate: 0), 0); XCTAssertEqual(outLight(age: 3, gate: -1), 0, "a gate below nothing is nothing")
    }

    // MARK: §2.8 / §7.2 — test 4: the gate line

    func testGateLineLength() {
        let w: CGFloat = 27.8
        XCTAssertEqual(outGateLineLength(ms: 10, width: w), 2, "10 ms: the short end"); XCTAssertEqual(outGateLineLength(ms: 5000, width: w), w, accuracy: 1e-9, "5 s: the whole width")
        XCTAssertEqual(outGateLineLength(ms: 0, width: w), 2); XCTAssertEqual(outGateLineLength(ms: -4, width: w), 2); XCTAssertEqual(outGateLineLength(ms: 1, width: w), 2)
        XCTAssertEqual(outGateLineLength(ms: 60_000, width: w), w, accuracy: 1e-9); XCTAssertEqual(outGateLineLength(ms: .infinity, width: w), w, accuracy: 1e-9)
        XCTAssertEqual(outGateLineLength(ms: (10.0 * 5000).squareRoot(), width: w), w / 2, accuracy: 1e-9, "a log scale: the geometric middle is half way")
        var last: CGFloat = 0; for ms in stride(from: 10.0, through: 5000, by: 7) { let l = outGateLineLength(ms: ms, width: w); XCTAssertGreaterThanOrEqual(l, last); last = l }
    }

    // MARK: §1 / §7.3 — test 5: the frames at every layout

    /// Every layout the page has: (name, the panel as the page mounts it, does the panel draw its own tab strip, the scale the page is drawn at).
    static let layouts: [(name: String, panel: CGSize, tabRow: Bool, scale: CGFloat)] = {
        var out: [(String, CGSize, Bool, CGFloat)] = []
        for (n, w, h) in [("mini", 1133.0, 744.0), ("10.2-inch", 1080, 810), ("Air 11", 1180, 820), ("Pro 11", 1194, 834), ("Pro 11 M4", 1210, 834), ("Air 13", 1366, 1024), ("Pro 13", 1376, 1032)] {
            for (o, s) in [("landscape", CGSize(width: w, height: h)), ("portrait", CGSize(width: h, height: w))] {
                let fit = euclideousScaleToFit(s), page = euclideousPageLayout(size: fit.renderSize)
                out.append(("\(n) \(o)", CGSize(width: page.seq.width, height: page.seq.height), true, fit.scale))
            }
        }
        for (w, h) in [(730.0, 594.0), (800, 600), (834, 600), (900, 600), (1024, 768), (1194, 834)] {
            let L = euclideousCompactLayout(size: CGSize(width: w, height: h), headerKind: euclideousHeaderKind(containerW: w - 32, isLandscape: true))
            out.append(("Compact \(Int(w))", L.rightPanel.size, false, 1))
        }
        return out
    }()
    private func width(_ s: String, _ size: CGFloat) -> CGFloat { (s as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: size, weight: .heavy)]).width }

    func testFramesAtEveryLayout() {
        for (name, panel, tabRow, scale) in Self.layouts {
            let f = outGridFrames(panel: panel, tabRow: tabRow), compact = !tabRow
            print("OUT \(name): panel \(String(format: "%.1f × %.1f", panel.width, panel.height)) grid \(String(format: "%.1f × %.1f", f.size.width, f.size.height)) header \(String(format: "%.1f × 28", f.columnW)) tile 36 × \(String(format: "%.1f", f.rowH)) button \(String(format: "%.1f × %.1f", f.buttonW, f.rowH)) scale \(String(format: "%.3f", scale))")
            // inside its panel, below the strip
            let area = CGRect(origin: .zero, size: f.size), eps: CGFloat = 0.001
            XCTAssertGreaterThanOrEqual(f.origin.y, tabRow ? 32 : 8); XCTAssertEqual(f.origin.x + f.size.width, panel.width - 8, accuracy: eps); XCTAssertEqual(f.origin.y + f.size.height, panel.height - 8, accuracy: eps)
            if tabRow { let body = euclideousSeqTabBodySize(panelWidth: panel.width, panelHeight: panel.height); XCTAssertEqual(f.size.width, body.width, accuracy: eps); XCTAssertEqual(f.size.height, body.height, accuracy: eps, "the body every other tab has") }
            // the headers, the tiles and the 32 buttons: all inside, none touching
            var all: [(String, CGRect)] = (0..<4).map { ("header \($0)", f.header(lane: $0)) } + (0..<4).map { ("tile \($0)", f.tile(output: $0)) }
            for o in 0..<4 { for l in 0..<4 { for s in [false, true] { all.append(("button \(o) \(l) \(s)", f.button(output: o, lane: l, second: s))) } } }
            XCTAssertEqual(all.count, 40)
            for (i, a) in all.enumerated() {
                XCTAssertTrue(area.insetBy(dx: -eps, dy: -eps).contains(a.1), "\(name): \(a.0) \(a.1) leaves the panel")
                for b in all[(i + 1)...] { XCTAssertFalse(a.1.insetBy(dx: eps, dy: eps).intersects(b.1), "\(name): \(a.0) and \(b.0) overlap") }
            }
            // §1.1: 28, then four equal rows 4 apart; columns 4 apart; a cell's buttons 2.5 apart; a header over its two buttons
            for o in 0..<4 {
                XCTAssertEqual(f.tile(output: o).height, f.rowH); XCTAssertEqual(f.rowY(o), 32 + CGFloat(o) * (f.rowH + 4), accuracy: eps)
                for l in 0..<4 {
                    let a = f.button(output: o, lane: l, second: false), b = f.button(output: o, lane: l, second: true), h = f.header(lane: l)
                    XCTAssertEqual(b.minX - a.maxX, 2.5, accuracy: eps); XCTAssertEqual(a.minX, h.minX, accuracy: eps); XCTAssertEqual(b.maxX, h.maxX, accuracy: eps); XCTAssertEqual(a.size, b.size)
                    if l > 0 { XCTAssertEqual(h.minX - f.header(lane: l - 1).maxX, 4, accuracy: eps) } else { XCTAssertEqual(h.minX, 40, accuracy: eps) }
                }
            }
            XCTAssertEqual(f.header(lane: 3).maxX, f.size.width, accuracy: eps); XCTAssertEqual(f.tile(output: 3).maxY, f.size.height, accuracy: eps)
            // §1.5: no button under 32 × 44. Compact below an 834 pt window is the reported exception (it is drawn as the formula gives it).
            XCTAssertGreaterThanOrEqual(f.rowH, 44, name)
            if compact { XCTAssertEqual(f.buttonW >= 32 - eps, panel.width >= 334 - eps, name) } else { XCTAssertGreaterThanOrEqual(f.buttonW, 32, name); XCTAssertGreaterThanOrEqual(f.buttonW * scale, 32, "\(name), on the screen"); XCTAssertGreaterThanOrEqual(f.rowH * scale, 44, "\(name), on the screen") }
            // inside a button: the slots, the label and the gate line stack without touching, and the longest labels fit
            let b = f.button(output: 2, lane: 1, second: true), line = f.gateLine(in: b, length: 1000), label = f.label(in: b)
            for r in 1...8 { let s = f.slot(rank: r, in: b); XCTAssertTrue(b.contains(s)); if r > 1 { XCTAssertEqual(f.slot(rank: r - 1, in: b).minY - s.minY, 4.5, accuracy: eps, "rank 8 at the top") } }
            XCTAssertEqual(f.slot(rank: 8, in: b).minY - b.minY, 4.5, accuracy: eps); XCTAssertEqual(f.slot(rank: 8, in: b).height, 3.75); XCTAssertEqual(f.slot(rank: 1, in: b).minX - b.minX, 5, accuracy: eps); XCTAssertEqual(b.maxX - f.slot(rank: 1, in: b).maxX, 5, accuracy: eps)
            XCTAssertEqual(f.drumSlot(in: b).height, 33.5); XCTAssertEqual(f.drumSlot(in: b).minY, f.slot(rank: 8, in: b).minY); XCTAssertLessThanOrEqual(f.drumSlot(in: b).maxY, f.slot(rank: 1, in: b).maxY, "in the slots' place")
            XCTAssertEqual(b.maxY - line.maxY, 4, accuracy: eps, "1.5 above the 2.5 lip"); XCTAssertEqual(line.minX, f.slot(rank: 1, in: b).minX); XCTAssertEqual(line.maxX, f.slot(rank: 1, in: b).maxX, accuracy: eps, "never past the slots")
            XCTAssertGreaterThanOrEqual(label.minY, f.slot(rank: 1, in: b).maxY - eps); XCTAssertLessThanOrEqual(label.maxY, line.minY + eps)
            XCTAssertGreaterThanOrEqual(label.height, 12.5, "\(name): a 10 pt label's height")
            for t in ["E♭3", "127"] { XCTAssertLessThanOrEqual(width(t, 10), f.buttonW + eps, "\(name): \(t)") }
            if !compact { for t in ["E♭3", "127", "B♭-1"] { XCTAssertLessThanOrEqual(width(t, 10), f.slotW, "\(name): \(t) inside the slots' width") } }
            // inside a tile: the token, alone or with the painted strip under it, and the zone that clears it
            for o in 0..<4 {
                let t = f.tile(output: o), k = f.token(output: o, painted: false), p = f.token(output: o, painted: true), s = f.strip(output: o), z = f.clearZone(output: o)
                XCTAssertEqual(k.midX, t.midX, accuracy: eps); XCTAssertEqual(k.midY, t.midY, accuracy: eps); XCTAssertEqual(k.width, 28)
                XCTAssertEqual(s.minY - p.maxY, 4, accuracy: eps); XCTAssertEqual((p.minY + s.maxY) / 2, t.midY, accuracy: eps, "the pair is centred"); XCTAssertEqual(s.size, CGSize(width: 28, height: 3)); XCTAssertEqual(s.minX, p.minX)
                for r in [k, p, s, z] { XCTAssertTrue(t.insetBy(dx: -eps, dy: -eps).contains(r), "\(name) \(r)") }
                XCTAssertTrue(z.contains(s), "\(name): the zone holds the strip"); XCTAssertGreaterThanOrEqual(z.height, 20 - eps); XCTAssertEqual(z.maxY, t.maxY, accuracy: eps)
                XCTAssertGreaterThanOrEqual(t.height - z.height, 34, "\(name): the mute keeps the larger part")
            }
        }
        // a panel with no room gives empty frames, never negative ones
        let none = outGridFrames(panel: .zero); XCTAssertEqual(none.buttonW, 0); XCTAssertEqual(none.rowH, 0); XCTAssertEqual(none.slotW, 0)
    }

    // MARK: the rig — the real Router, its feed drained 30 times a second as the page drains it, at 120 BPM (a beat is half a second); the page's clock reads 1000 at beat 0

    private typealias A = OutGridAsSavedTests
    private final class Rig {
        let live = OutGridLive(), wire = GateModesAsSavedTests.Rec()
        private let router = Router(), pool = NotePool()
        private var diag = KernelDiag(), ts = 0.0, polled = 0.0, anchored = 0.0
        private(set) var feed = OutGridFeed(), rolls = NoteRollModel()
        /// Every note each button has shown, as it last stood.
        private(set) var shown = [[String: OutGridNote]](repeating: [:], count: 32)
        private let frames: Int
        var doc: PluginState { didSet { box = A.box(doc) } }
        private var box: SnapshotBox
        var loop = Double.infinity, onPoll: (Rig) -> Void = { _ in }
        init(_ d: PluginState, frames: Int = 256) {
            doc = d; box = A.box(d); feed.at = 1000; self.frames = frames
            for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { pool.noteOn(n, velocity: 100, channel: 0) }
        }
        var now: Double { 1000 + ts / 48_000 }
        var time: Double { ts / 24_000 }                                          // beats played, loops included
        var beat: Double { loop.isFinite ? time.truncatingRemainder(dividingBy: loop) : time }
        func run(to end: Double, playing: Bool = true, polling: Bool = true) {
            while time < end - 1e-9 {
                router.process(box: box, pool: pool, playing: playing, beatPos: beat, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: UInt32(frames), out: wire, diag: &diag); ts += Double(frames)
                if polling, ts - polled >= 1600 { poll(playing: playing) }
            }
            if polling { poll(playing: playing) }
        }
        func poll(playing: Bool = true) {
            polled = ts
            if loop.isFinite, ts - anchored >= 12_000 { anchored = ts; feed.beat = beat; feed.at = now }     // the display clock follows a loop four times a second
            feed.drum = doc.euclideousLinesResolved.map { $0.laneModeResolved == .drum }; feed.mutes = doc.euclideousOutputMutesResolved
            feed.name = { "\($0 + 1):\($1)" }
            let r = router.rollRing.drain()
            rolls.ingest(r)
            live.poll(r, feed: feed, now: now, playing: playing, lines: doc.euclideousLinesResolved)
            for k in 0..<32 { for n in live.model.notes[k] { shown[k]["\(n.onBeat) \(n.pitch)"] = n } }
            onPoll(self)
        }
        /// The note-ons each output's own cable really sent: output, pitch, the 1/100 s it began.
        func sent(_ velocity: Bool = false) -> Set<String> { Set(wire.ev.filter { $0.cable > 0 && $0.a & 0xF0 == 0x90 && $0.c > 0 }.map { "\($0.cable - 1) \($0.b) \((Double($0.t) / 480).rounded())" + (velocity ? " \($0.c)" : "") }) }
        func lit(_ velocity: Bool = false, silenced: Bool = false) -> Set<String> {
            var out = Set<String>()
            for k in 0..<32 { for n in shown[k].values where n.silenced == silenced { out.insert("\(k % 4) \(n.pitch) \(((n.on - 1000) * 100).rounded())" + (velocity ? " \(n.velocity)" : "")) } }
            return out
        }
        /// The buttons that ever lit in colour: (part, output).
        var buttons: Set<[Int]> { Set((0..<32).filter { k in shown[k].values.contains { !$0.silenced } }.map { [$0 / 4, $0 % 4] }) }
        func state() -> OutGridState { outGridState(lines: doc.euclideousLinesResolved, masters: OutGridMasters(), mutes: doc.euclideousOutputMutesResolved, soloSilenced: { _, _ in false }, ranks: { _, _ in 0 }) }
    }
    private func one(drum: Bool, _ lane: (inout EuclidLine) -> Void) -> PluginState {
        A.doc(drum: drum, { l, i in if i == 0 { lane(&l) } else { l.enabled = false } })
    }

    // MARK: §3.1 — test 7: the light

    func testANoteOnTwoOutputsLightsBothButtonsAndNoOthers() {
        let r = Rig(one(drum: false) { $0.riffOutMask = 0b0101; $0.notesOn = false })
        r.run(to: 8)
        XCTAssertEqual(r.buttons, [[0, 0], [0, 2]], "A and C, the riff's buttons"); XCTAssertGreaterThan(r.lit().count, 20)
        XCTAssertEqual(r.lit(true), r.sent(true), "what lit is what left, with the velocity it left with")
        // at every moment both glow alike, and nothing else does
        r.onPoll = { r in
            let m = r.live.model, a = m.light(part: 0, output: 0, at: r.now)
            XCTAssertEqual(a, m.light(part: 0, output: 2, at: r.now)); for k in 0..<32 where k != 0 && k != 2 { XCTAssertEqual(m.light(part: k / 4, output: k % 4, at: r.now), 0) }
        }
        r.run(to: 12)
    }
    func testDrumAndKitLightOnlyWhereEachLeaves() {
        let r = Rig(one(drum: true) { $0.riffOutMask = 0b0001; $0.notesOutMask = 0b1000 })
        r.run(to: 16)
        XCTAssertEqual(r.buttons, [[0, 0], [1, 3]], "the drum on A, the kit on D")
        XCTAssertEqual(r.lit(), r.sent())
        XCTAssertTrue(r.shown[0].values.allSatisfy { $0.rank == 0 }, "the main drum has no rank"); XCTAssertTrue(r.shown[7].values.allSatisfy { (1...8).contains($0.rank) }, "a kit note names its own")
    }
    func testAnAltNoteLightsAButtonThatIsntRouted() {
        let d = one(drum: false) { $0.riffOutMask = 0b0001; $0.notesOn = false; $0.altUnit = .hit; $0.altMainCount = 2; $0.altAltCount = 1; $0.altRiff = EuclideousAltPart(outOn: true, out: 0b1000) }
        let r = Rig(d); r.run(to: 8)
        XCTAssertEqual(r.buttons, [[0, 0], [0, 3]], "ALT sent notes to D"); XCTAssertEqual(r.lit(), r.sent())
        XCTAssertEqual(r.doc.euclideousLinesResolved[0].riffOutMask, 0b0001, "the mask is left alone")
        XCTAssertEqual(outButtonKind(r.state(), part: 0, output: 3), .notRouted, "…and the button stays not routed"); XCTAssertEqual(outButtonKind(r.state(), part: 0, output: 0), .routed)
        // …dark again afterwards: 220 ms after its note-off nothing is left of it
        var dark = 0, lit = 0
        r.onPoll = { r in if r.live.model.light(part: 0, output: 3, at: r.now) > 0 { lit += 1 } else { dark += 1; XCTAssertTrue(r.live.model.notes[3].allSatisfy { $0.on >= r.now || $0.off + OutLight.fade <= r.now + 0.04 }) } }
        r.run(to: 16); XCTAssertGreaterThan(lit, 5); XCTAssertGreaterThan(dark, 5)
        // an ALT note to an output that is muted never left, so it is no light; A's label is A's own
        XCTAssertNotNil(r.live.model.labels[0]); XCTAssertNotEqual(r.live.model.labels[0]?.onBeat, r.live.model.labels[3]?.onBeat)
    }
    /// §3.5 — an output's token wears the lane of the latest note leaving there, however short, and goes back to one still held. What a mute held back lights nothing, and a new note never blinks the token out.
    func testATokenFollowsTheLatestNoteLeavingItsOutput() {
        var m = OutGridModel(); let feed = OutGridFeed(beat: 0, at: 100, tempo: 120)      // a beat is half a second
        func strike(_ beat: Double, _ length: Float, part: UInt8, outs: UInt8, muted: UInt8 = 0) {
            m.ingest([NoteRollRecord(onBeat: beat, length: length, pitch: 60 + part, velocity: 100, part: part, flags: outs, rank: 1, mutedOuts: muted)], feed: feed, now: 100 + beat / 2, gap: 0.03)
        }
        strike(0, 8, part: 0, outs: 0b0001)                         // lane 1 holds A for four seconds
        strike(1, 0.04, part: 4, outs: 0b0011)                      // lane 3: 20 ms on A and B
        strike(1.2, 1, part: 7, outs: 0b0100, muted: 0b0001)        // lane 4 leaves on C; A held it back
        XCTAssertEqual(m.token(output: 0, at: 100.3).lane, 0); XCTAssertEqual(m.token(output: 0, at: 100.3).light, m.light(part: 0, output: 0, at: 100.3), "on the buttons' own light")
        XCTAssertEqual(m.token(output: 0, at: 100.51).lane, 2, "the latest, from its first moment"); XCTAssertGreaterThanOrEqual(m.token(output: 0, at: 100.51).light, OutLight.settled, "…and no blink")
        XCTAssertEqual(m.token(output: 1, at: 100.51).lane, 2); XCTAssertEqual(m.token(output: 1, at: 100.51).light, 0.2, accuracy: 1e-9, "alone on B: 10 ms into a 50 ms rise")
        XCTAssertEqual(m.token(output: 0, at: 100.7).lane, 2, "still fading, and lane 4's note never left here"); XCTAssertEqual(m.token(output: 2, at: 100.7).lane, 3)
        XCTAssertEqual(m.token(output: 0, at: 100.75).lane, 0, "gone: the held note has the token back"); XCTAssertEqual(m.token(output: 1, at: 100.75).lane, -1)
        for o in 0..<4 { let t = m.token(output: o, at: 104.23); XCTAssertEqual(t.lane, -1); XCTAssertEqual(t.light, 0) }
    }
    /// Every pinned document of test 1: what the grid shows as sent is exactly what each output's cable carried, at every buffer size.
    func testTheGridShowsExactlyWhatEveryOutputSent() {
        for frames in [64, 256, 1024] {
            var notes = 0, held = 0
            for (name, d) in A.fixtures where !name.hasSuffix("-scenes") {
                let r = Rig(d, frames: frames); r.run(to: 12)
                XCTAssertEqual(r.lit(), r.sent(), "\(name) at \(frames)")
                if !name.contains("drum"), !name.contains("pad"), Int(name.suffix(2)).map({ $0 % 2 == 0 }) ?? true { XCTAssertEqual(r.lit(true), r.sent(true), "\(name) at \(frames): velocities") }
                notes += r.lit().count; held += r.lit(silenced: true).count
            }
            XCTAssertGreaterThan(notes, 5000); XCTAssertGreaterThan(held, 500)
        }
    }
    /// §3.4: a button is lit for exactly the gate that note had on that output — the cut at a painted cell included, which the note's record doesn't mention.
    func testALightLastsAsLongAsItsNoteDoes() {
        for name in ["mel-plain", "mel-cells-u0", "mel-cells-u1", "mel-cells-u2", "mel-cells-units", "drum-cells-u0", "drum-cells-u1"] {
            let r = Rig(A.fixtures.first { $0.0 == name }!.1); r.run(to: 12)
            var checked = 0
            for o in 0..<4 {
                let all = (0..<8).flatMap { r.shown[$0 * 4 + o].values }.filter { !$0.silenced }
                for n in all where n.off < 1005.5 {
                    // two parts may hold one pitch on one output, and the wire's note-off is then the last one's: only a note that has its output to itself is measured
                    guard all.filter({ $0.pitch == n.pitch && $0.on <= n.off + 0.001 && $0.off >= n.on - 0.001 }).count == 1 else { continue }
                    let same = r.wire.ev.filter { $0.cable == UInt8(o + 1) && $0.b == n.pitch }, start = (n.on - 1000) * 48_000
                    guard let i = same.firstIndex(where: { abs(Double($0.t) - start) <= 1.5 && $0.a & 0xF0 == 0x90 && $0.c > 0 }), i + 1 < same.count else { XCTFail("\(name): \(n) isn't on the wire"); continue }
                    XCTAssertTrue(same[i + 1].a & 0xF0 == 0x80 || same[i + 1].c == 0); XCTAssertEqual((n.off - 1000) * 48_000, Double(same[i + 1].t), accuracy: 30, "\(name) \(o) \(n)"); checked += 1
                }
            }
            XCTAssertGreaterThan(checked, 20, name)
        }
    }

    // MARK: §4.6, §5.4 — notes an output's mute held back

    func testNotesHeldBackByAMuteAreNamedAndNothingElseSeesThem() {
        for (name, clean) in [("mel-cells-u0", "mel-plain"), ("mel-cells-u3", "mel-plain"), ("mel-muted-b", "mel-plain"), ("mel-muted-all", "mel-plain"), ("drum-cells-u1", "drum-plain"), ("drum-muted-all", "drum-plain")] {
            let r = Rig(A.fixtures.first { $0.0 == name }!.1), all = Rig(A.fixtures.first { $0.0 == clean }!.1)
            r.run(to: 12); all.run(to: 12)
            XCTAssertTrue(all.lit(silenced: true).isEmpty, "nothing is muted in \(clean)"); XCTAssertFalse(r.lit(silenced: true).isEmpty, name)
            XCTAssertEqual(r.lit().union(r.lit(silenced: true)), all.sent(), "\(name): sent or held back, every note the same document plays without its mutes")
            XCTAssertTrue(r.lit().isDisjoint(with: r.lit(silenced: true)))
            // the model the other views read has never seen them
            XCTAssertTrue(r.rolls.parts.allSatisfy { $0.allSatisfy { $0.outs != 0 } }, "\(name): no silent note where every part is routed")
            if name.hasSuffix("all") { XCTAssertTrue(r.rolls.parts.allSatisfy { $0.isEmpty }); XCTAssertTrue(r.buttons.isEmpty); XCTAssertTrue(r.live.model.labels.allSatisfy { $0 == nil }, "a note that wasn't sent is no label") }
        }
    }

    // MARK: §2.7, §3.7 — labels, loops, stops

    func testLabelsNameTheLastNoteAndAChordsHighest() {
        // a stack that plays its three lit ranks together: C3 F3 B3 of the held pool (ranks 1, 4, 7)
        let r = Rig(one(drum: false) { $0.riffOn = false; $0.litNotes = 0b0100_1001; $0.notesVoicesChain = [EuclideousVoicesChip(value: .all)]; $0.notesOutMask = 0b0011; $0.octave = 0; $0.notesGate = 0.5 })
        XCTAssertNil(r.live.model.labels[4], "blank before any note")
        r.run(to: 8)
        let together = Dictionary(grouping: r.shown[4].values) { $0.onBeat }.values.map { $0.count }.max()!
        XCTAssertEqual(together, 3); XCTAssertEqual(Set(r.shown[4].values.map { $0.rank }), [1, 4, 7])
        for o in 0..<2 {
            let l = r.live.model.labels[4 + o]!, chord = r.shown[4 + o].values.filter { $0.onBeat == l.onBeat }
            XCTAssertEqual(l.pitch, chord.map { $0.pitch }.max(), "of \(together) together, the highest"); XCTAssertEqual(l.name, "1:\(l.pitch)", "named for its lane")
            XCTAssertEqual(l.off - l.on, chord.first { $0.pitch == l.pitch }!.off - l.on, accuracy: 1e-9, "the gate line is that note's gate")
            XCTAssertEqual(l.gateMs(at: l.on + 0.01), 10, accuracy: 1e-6, "it grows while the note sounds"); XCTAssertEqual(l.gateMs(at: l.off + 9), (l.off - l.on) * 1000, accuracy: 1e-6, "then stays")
        }
        XCTAssertNil(r.live.model.labels[6], "nothing left on C")
        // a stop closes everything; the labels stay and no light is left
        let was = r.live.model.labels[4]!.pitch
        r.run(to: 8.5, playing: false)
        XCTAssertEqual(r.live.model.labels[4]!.pitch, was); XCTAssertTrue(r.live.model.labels[4]!.off <= r.now)
        for k in 0..<32 { XCTAssertEqual(r.live.model.light(part: k / 4, output: k % 4, at: r.now), 0) }
    }
    func testAHostLoopKeepsTheLabelsAndTheLight() {
        let r = Rig(one(drum: false) { $0.riffOutMask = 1; $0.notesOn = false; $0.pulses = 8; $0.steps = 8; $0.rate = .r1_8 }); r.loop = 4
        var dark = 0, polls = 0
        r.run(to: 4)
        r.onPoll = { r in
            polls += 1; XCTAssertNotNil(r.live.model.labels[0], "a pass of the loop doesn't wipe the label")
            for n in r.live.model.notes[0] where n.on > r.now + 0.05 { XCTFail("a note \(n.on - r.now) s ahead: the clock is a pass behind") }
            if r.live.model.light(part: 0, output: 0, at: r.now) == 0 { dark += 1 }
        }
        r.run(to: 32)
        XCTAssertGreaterThan(polls, 300); XCTAssertLessThan(Double(dark) / Double(polls), 0.35, "eighths at a 60 % gate keep the button lit most of the time, straight through every loop point")
    }
    /// A host moving a parameter puts the page out of step with the document four times a second. That is no new document: labels, lines and light stay. A session or a preset from the host blanks them.
    func testAHostParameterLeavesTheLabelsAndAnotherDocumentBlanksThem() {
        let r = Rig(one(drum: false) { $0.riffOutMask = 1; $0.notesOn = false }); r.live.resynced(documents: 1, changed: true); r.run(to: 4.2)
        XCTAssertNotNil(r.live.model.labels[0])
        for _ in 0..<8 { r.live.resynced(documents: 1, changed: true) }
        XCTAssertNotNil(r.live.model.labels[0], "the same document"); XCTAssertFalse(r.live.model.notes[0].isEmpty)
        r.live.resynced(documents: 2, changed: false); XCTAssertNotNil(r.live.model.labels[0], "the page loaded that one itself, and blanked the grid then")
        r.live.resynced(documents: 2, changed: true); XCTAssertNotNil(r.live.model.labels[0])
        r.live.resynced(documents: 3, changed: true); XCTAssertTrue(r.live.model.labels.allSatisfy { $0 == nil }); XCTAssertTrue(r.live.model.notes.allSatisfy { $0.isEmpty })
    }
    func testComingBackToThePageFlashesNothing() {
        let r = Rig(one(drum: false) { $0.riffOutMask = 1; $0.notesOn = false })
        r.run(to: 4); r.run(to: 40, polling: false); r.poll()                                        // 18 seconds with the page away: the ring holds every note of it
        let alight = r.live.model.notes[0].filter { $0.light(at: r.now) > 0 }
        XCTAssertLessThanOrEqual(alight.count, 3, "only what is sounding or has just ended"); XCTAssertNotNil(r.live.model.labels[0])
        for n in alight { XCTAssertGreaterThan(n.off + OutLight.fade, r.now); XCTAssertLessThan(n.on, r.now + 0.01) }
    }

    // MARK: §2.9 — test 8: slots by rank

    func testTheSameKitNoteAtTwoRanksLightsOnlyTheOneThatPlayed() {
        // ranks 2 and 5 hold the same note; only 5 is lit
        func kit(_ lit: [Int]) -> PluginState { one(drum: true) { l in l.drumPool = [38, 42, 40, 41, 42, 43, 44, 45]; l.drumPoolLit = (1...8).map { lit.contains($0) }; l.notesOutMask = 0b0010; l.swapHits = 3 } }
        let r = Rig(kit([5])); r.run(to: 16)
        XCTAssertGreaterThan(r.shown[5].count, 5); XCTAssertTrue(r.shown[5].values.allSatisfy { $0.pitch == 42 && $0.rank == 5 }, "\(r.shown[5].values.map { $0.rank })")
        // both lit: they take turns, and each lights as itself
        let both = Rig(kit([2, 5])); both.run(to: 16)
        XCTAssertEqual(Set(both.shown[5].values.map { $0.rank }), [2, 5]); XCTAssertTrue(both.shown[5].values.allSatisfy { $0.pitch == 42 })
        for (_, at) in Dictionary(grouping: both.shown[5].values, by: { $0.onBeat }) { XCTAssertEqual(at.count, 1, "one rank a hit") }
    }
    func testAStackNoteLightsItsRankAndTheRiffsRanksInPlay() {
        let r = Rig(one(drum: false) { $0.riffOn = false; $0.litNotes = 0b0010_0100; $0.notesOutMask = 0b0100 }); r.run(to: 8)
        XCTAssertEqual(Set(r.shown[6].values.map { $0.rank }), [3, 6], "the two lit ranks")
        // §2.5: a riff's slots are the ranks its walk can read
        let ranks = [1, 3, 0, 8, 5, 5, 2, 7], cols = euclideousRiffWindowColumns(length: 4, shift: 1)     // columns 2–5: a 3, a rest, an 8, a 5
        func mask(_ m: UInt8) -> [Int] { (1...8).filter { m >> ($0 - 1) & 1 == 1 } }
        func written(_ c: Int) -> UInt8 { ranks[c] >= 1 ? 1 << (ranks[c] - 1) : 0 }
        XCTAssertEqual(mask(outRiffRanks(columns: cols, invert: false, transpose: 0, written: written)), [3, 5, 8])
        XCTAssertEqual(mask(outRiffRanks(columns: cols, invert: true, transpose: 0, written: written)), [1, 4, 6])
        XCTAssertEqual(mask(outRiffRanks(columns: cols, invert: false, transpose: -1, written: written)), [2, 4, 7])
        XCTAssertEqual(mask(outRiffRanks(columns: cols, invert: false, transpose: 2, written: written)), [5, 7, 8], "one past the top shows where the feed names it")
        XCTAssertEqual(outRiffRanks(columns: [], invert: false, transpose: 0, written: written), 0)
    }

    // MARK: §4.1 — test 6: routing (the taps themselves, with their undo step and the other views, are `FourfoldOutGridUITests`)

    func testATapWritesTheFieldTheLaneTabWrites() {
        for drum in [false, true] { for lane in 0..<4 { for second in [false, true] { for start in [nil, 0, 0b0001, 0b1010, 0b1111] as [UInt8?] { for o in 0..<4 {
            var l = drum ? GateModesAsSavedTests.drum() : GateModesAsSavedTests.melodic()
            if second { l.notesOutMask = start } else { l.riffOutMask = start }
            let was = second ? l.notesOutMaskResolved(lane: lane) : l.riffOutMaskResolved(lane: lane), before = l
            euclideousPartOutToggle(&l, lane: lane, notes: second, output: o)                                     // the one writer: OUT, MIX and the lane tabs
            let now = second ? l.notesOutMaskResolved(lane: lane) : l.riffOutMaskResolved(lane: lane)
            XCTAssertEqual(now, was ^ (1 << UInt8(o)), "one output, and an empty mask is allowed")
            var lines = [EuclidLine](repeating: before, count: 4); lines[lane] = l
            let s = outGridState(lines: lines, masters: OutGridMasters(), mutes: EuclideousOutputMutes(), soloSilenced: { _, _ in false }, ranks: { _, _ in 0 })
            XCTAssertEqual(s.routed[lane * 2 + (second ? 1 : 0)], now, "the grid reads the field it writes"); XCTAssertEqual(outButtonKind(s, part: lane * 2 + (second ? 1 : 0), output: o) == .notRouted, was & (1 << UInt8(o)) != 0)
            // nothing else of the lane moves
            var back = l; if second { back.notesOutMask = before.notesOutMask } else { back.riffOutMask = before.riffOutMask }; XCTAssertEqual(back, before)
        } } } } }
    }

    // MARK: §4.2, §4.3 — the mutes

    func testAHeaderTapMutesTheLaneAndPutsBackWhatWasPlaying() {
        func flags(_ l: EuclidLine) -> LanePlayFlags { LanePlayFlags(first: l.riffOn, second: l.notesOn) }
        for drum in [false, true] { for f in [nil, true, false] as [Bool?] { for s in [nil, true, false] as [Bool?] { for kitOn in [true, false] {
            var l = drum ? GateModesAsSavedTests.drum() : GateModesAsSavedTests.melodic(); l.riffOn = f; l.notesOn = s; if drum { l.swapOn = kitOn }
            let was = l
            guard !outLaneIsMuted(l) else { continue }
            let m = outHeaderTap(&l, remembered: nil)
            XCTAssertTrue(outLaneIsMuted(l)); XCTAssertEqual(flags(l), .bothOff)
            var other = l; other.riffOn = was.riffOn; other.notesOn = was.notesOn; XCTAssertEqual(other, was, "two flags, and nothing else")
            XCTAssertNil(outHeaderTap(&l, remembered: m)); XCTAssertEqual(l, was, "a second tap puts back exactly what was playing")
        } } } }
        // both off by hand, nothing remembered: both on
        var l = GateModesAsSavedTests.melodic(); l.riffOn = false; l.notesOn = false
        XCTAssertTrue(outLaneIsMuted(l)); _ = outHeaderTap(&l, remembered: nil); XCTAssertEqual(flags(l), .bothOn); XCTAssertFalse(outLaneIsMuted(l))
        // a stack with no note lit plays nothing, whatever its flag says: with the riff off the lane is muted, and a tap brings the riff back
        l = GateModesAsSavedTests.melodic(); l.riffOn = false; l.setLitOrder(EuclideousLitOrder())
        XCTAssertTrue(outLaneIsMuted(l)); _ = outHeaderTap(&l, remembered: nil); XCTAssertEqual(l.riffOn, true); XCTAssertFalse(outLaneIsMuted(l)); XCTAssertFalse(euclideousNotesHaveSelection(l), "no note is lit for it")
        // a drum lane whose kit was never switched on: the kit stays off
        l = GateModesAsSavedTests.drum(); l.swapOn = nil; l.riffOn = false
        XCTAssertTrue(outLaneIsMuted(l)); _ = outHeaderTap(&l, remembered: nil); XCTAssertEqual(l.riffOn, true); XCTAssertNil(l.swapOn); XCTAssertFalse(outLaneIsMuted(l))
        // a lane its PLAY tile in MIX has stopped (the factory presets' lane 4): muted, and a tap starts it with its flags as they are
        l = GateModesAsSavedTests.melodic(); l.enabled = false; l.notesOn = false; let stopped = l
        XCTAssertTrue(outLaneIsMuted(l)); _ = outHeaderTap(&l, remembered: nil); XCTAssertEqual(l.enabled, true); XCTAssertEqual(flags(l), flags(stopped)); XCTAssertFalse(outLaneIsMuted(l))
        l.riffOn = false; l.enabled = false; _ = outHeaderTap(&l, remembered: nil); XCTAssertEqual(l.enabled, true); XCTAssertEqual(flags(l), .bothOn, "stopped with both parts off: one tap is enough")
    }
    func testATileTapMutesTheOutputAndPutsBackAPaintedPattern() {
        for cells in [0xFFFF, 0b0110_1101_1011_0110, 0x0001] as [UInt16] {
            var m = EuclideousOutputMute(cells16: cells, passes: 3, muteUnit: 2); let was = m
            let r = outTileTap(&m, remembered: nil)
            XCTAssertTrue(m.isFullyMuted); XCTAssertEqual(m.muteUnit, 2); XCTAssertEqual(m, was.toggledFull(), "MIX's own toggle")
            XCTAssertNil(outTileTap(&m, remembered: r)); XCTAssertEqual(m, was)
        }
        var m = EuclideousOutputMute(cells16: 0, passes: 1, muteUnit: 1); _ = outTileTap(&m, remembered: nil); XCTAssertEqual(m.cells16, 0xFFFF, "muted when the session was saved: everything sounds"); XCTAssertEqual(m.muteUnit, 1)
    }
    func testWhatATapRemembersLastsOnlyWhileNothingElseMovedIt() {
        let live = OutGridLive(); var l = GateModesAsSavedTests.melodic(); l.notesOn = false; let was = l
        func poll(_ l: EuclidLine, _ m: EuclideousOutputMute = EuclideousOutputMute()) { var f = OutGridFeed(); f.mutes = EuclideousOutputMutes([m]); live.poll([], feed: f, now: 0, playing: false, lines: [l, l, l, l]) }
        live.tapHeader(&l, lane: 0); poll(l); live.tapHeader(&l, lane: 0); XCTAssertEqual(l, was)
        // undone (the flags are what they were) and done again: still known
        live.tapHeader(&l, lane: 0); let muted = l; poll(was); poll(muted); live.tapHeader(&l, lane: 0); XCTAssertEqual(l, was)
        // turned on elsewhere, then off by hand: not known any more, so both on
        live.tapHeader(&l, lane: 0); l.notesOn = true; poll(l); l.notesOn = false; poll(l); live.tapHeader(&l, lane: 0); XCTAssertEqual(LanePlayFlags(first: l.riffOn, second: l.notesOn), .bothOn)
        // a scene or another document: not known
        l = was; live.tapHeader(&l, lane: 0); live.forgetTaps(); live.tapHeader(&l, lane: 0); XCTAssertEqual(LanePlayFlags(first: l.riffOn, second: l.notesOn), .bothOn)
        // the same for an output's painted cells
        var m = EuclideousOutputMute(cells16: 0x0F0F, passes: 1, muteUnit: 0)
        live.tapTile(&m, output: 0); poll(l, m); live.tapTile(&m, output: 0); XCTAssertEqual(m.cells16, 0x0F0F)
        live.tapTile(&m, output: 0); m.cells16 = 0x00FF; poll(l, m); m.cells16 = 0; poll(l, m); live.tapTile(&m, output: 0); XCTAssertEqual(m.cells16, 0xFFFF)
    }

    // MARK: §5 — test 10: painted mutes (the tap itself and its undo are `FourfoldOutGridUITests`)

    func testAPaintedStripShowsOnlyWhereSomeCellsAreMutedAndClearsAlone() {
        let mutes = A.cells([0, 2, 1, 3], [0xFFFF, 0b0111_0111_0111_0111, 0, 0x0001])
        func painted(_ m: EuclideousOutputMutes) -> [Bool] {
            let s = outGridState(lines: A.lanes(drum: false), masters: OutGridMasters(), mutes: m, soloSilenced: { _, _ in false }, ranks: { _, _ in 0 }); return (0..<4).map { s.painted(output: $0) }
        }
        XCTAssertEqual(painted(EuclideousOutputMutes()), [false, false, false, false], "no new session has any")
        XCTAssertEqual(painted(mutes), [false, true, false, true], "all sixteen is the output's mute, which the token shows")
        for o in 0..<4 {
            var m = mutes; outClearCells(&m[o])
            XCTAssertFalse(m[o].hasMute); XCTAssertEqual(m[o].muteUnit, mutes[o].muteUnit, "the unit stays"); for x in 0..<4 where x != o { XCTAssertEqual(m[x], mutes[x], "the others are left alone") }
        }
        // what the wire then carries: B as if it had never been painted, the rest exactly as before
        let plain = Rig(A.doc(drum: false)), cut = Rig(A.doc(drum: false, { _, _ in }, { $0.euclideousOutputMutes = mutes })), cleared = Rig(A.doc(drum: false, { _, _ in }, { var m = mutes; outClearCells(&m[1]); $0.euclideousOutputMutes = m }))
        for r in [plain, cut, cleared] { r.run(to: 16) }
        func on(_ r: Rig, _ o: Int) -> Set<String> { r.sent().filter { $0.hasPrefix("\(o) ") } }
        XCTAssertLessThan(on(cut, 1).count, on(plain, 1).count); XCTAssertEqual(on(cleared, 1), on(plain, 1)); for o in [0, 2, 3] { XCTAssertEqual(on(cleared, o), on(cut, o)) }
        // §5.4: the notes the cells hold back light grey, on a button that keeps its routed look
        XCTAssertFalse(cut.lit(silenced: true).isEmpty); XCTAssertEqual(on(cut, 1).union(cut.lit(silenced: true).filter { $0.hasPrefix("1 ") }), on(plain, 1))
        XCTAssertEqual(outButtonKind(cut.state(), part: 1, output: 1), .routed)
    }
    func testAPaintedStripsSegments() {
        for (name, panel, tabRow, _) in Self.layouts { let f = outGridFrames(panel: panel, tabRow: tabRow); for o in 0..<4 {
            let s = f.strip(output: o)
            for i in 0..<16 { let g = f.segment(i, output: o); XCTAssertTrue(s.insetBy(dx: -0.001, dy: -0.001).contains(g), name); XCTAssertGreaterThan(g.width, 1); if i > 0 { XCTAssertEqual(g.minX - f.segment(i - 1, output: o).maxX, 0.5, accuracy: 0.001) } }
            XCTAssertEqual(f.segment(0, output: o).minX - s.minX, s.maxX - f.segment(15, output: o).maxX, accuracy: 0.001, "centred under the token")
        } }
    }

    // MARK: §6 — tests 11 and 12: the tabs, and a sequence saved while it ran (on the real audio unit: `run.sh --restore`)

    func testTheTabsAreTheSameInEveryBuildAndARememberedOneOpensOut() throws {
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true).map { $0.label }, ["OUT", "RATCH", "CC", "SCENES"]); XCTAssertEqual(EuclideousSeqTab.default, .out)
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false).map { $0.label }, ["OUT", "RATCH", "CC"], "Compact: OUT in MUTE's place")
        // §6.5: what the panel shows for any remembered tab is one the strip offers, and it is OUT for MUTE and SEQ
        for t in EuclideousSeqTab.allCases where t != .riffs {
            let full = euclideousShownSeqTab(t, before: .default, scenes: true), compact = euclideousShownSeqTab(t, before: .cc, scenes: false)
            XCTAssertEqual(full, [.ratch, .cc, .scenes].contains(t) ? t : .out, "\(t)"); XCTAssertTrue(EuclideousSeqTab.visible(fxAvailable: true).contains(full))
            XCTAssertEqual(compact, [.scenes, .seq].contains(t) ? .cc : full, "\(t): Compact goes back to the tab before SCENES"); XCTAssertTrue(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false).contains(compact))
        }
        XCTAssertEqual(euclideousShownSeqTab(.scenes, before: .seq, scenes: false), .out); XCTAssertEqual(euclideousShownSeqTab(.ratch, before: .out, scenes: true, wide: false), .out)
        // the grid panel: no DRUM tab in either mode, and a remembered DRUM opens the first one
        XCTAssertEqual(euclideousRiffPanelTabs(drum: false).map { $0.label(drum: false) }, ["RIFF", "STACK", "VEL/GATE"]); XCTAssertEqual(euclideousRiffPanelTabs(drum: true).map { $0.label(drum: true) }, ["KIT", "VEL/GATE"])
        for drum in [false, true] { XCTAssertEqual(EuclideousRiffPanelTab.drum.resolved(drum: drum), euclideousRiffPanelTabs(drum: drum).first)
            for t in EuclideousRiffPanelTab.allCases { XCTAssertTrue(euclideousRiffPanelTabs(drum: drum).contains(t.resolved(drum: drum)), "\(t)") } }
        // release and dev builds alike: neither switch looks at the build, and no app target turns SEQ back on
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func source(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        XCTAssertTrue(try source("Fourfold/Engine/FourfoldScenes.swift").contains("#if FOURFOLD_SEQ\nlet fourfoldSeqEnabled = true\n#else\nlet fourfoldSeqEnabled = false\n#endif"))
        XCTAssertTrue(try source("Fourfold/Engine/StackGrid.swift").contains("untouched, and those keep sounding.\nlet euclideousDrumGridVisible = false\n"))
        for p in ["project.yml", "MidiSpark.xcodeproj/project.pbxproj"] { XCTAssertFalse(try source(p).contains("FOURFOLD_SEQ"), p) }
    }
    func testASequenceSavedWhileItRanReadsStoppedAndIsWrittenBackAsItCame() throws {
        for drum in [false, true] {
            var d = A.scenes(drum: drum), base = FourfoldSeqPlay(); base.setPlays(2, true); base.setMask(5, 0b0110)
            d.fourfoldSeqJumpWhen = .end; d.fourfoldSeqBase = base; d.fourfoldSeqBaseFrom = FourfoldSeqFrom(lane: 1, slot: 5)
            XCTAssertEqual(d.fourfoldSeqOn, true, "saved running")
            let saved = try XCTUnwrap(PresetStore.encode(d)), back = try XCTUnwrap(PresetStore.decode(saved))
            XCTAssertFalse(back.fourfoldSeqOnResolved); XCTAssertFalse(FourfoldSeqTabState(document: back).on); XCTAssertFalse(FourfoldSceneTabState(document: back).seqOn, "and nothing on SCENES says otherwise")
            XCTAssertEqual(back.fourfoldSeqOn, true); XCTAssertEqual(back.fourfoldSeqBoxes, d.fourfoldSeqBoxes); XCTAssertEqual(back.fourfoldSeqJumpWhen, .end); XCTAssertEqual(back.fourfoldSeqBase, base); XCTAssertEqual(back.fourfoldSeqBaseFrom, d.fourfoldSeqBaseFrom)
            // as it is written: the same JSON under the same names (the whole document's opening and saving is pinned in `OutGridAsSavedTests`)
            XCTAssertEqual(try seqJSON(XCTUnwrap(PresetStore.encode(back))), try seqJSON(saved)); XCTAssertEqual(try seqJSON(saved).count, 5)
        }
    }
    private func seqJSON(_ d: Data) throws -> [String: String] {
        let all = try XCTUnwrap(JSONSerialization.jsonObject(with: d) as? [String: Any]).filter { $0.key.hasPrefix("fourfoldSeq") }
        return try all.mapValues { String(decoding: try JSONSerialization.data(withJSONObject: [$0], options: .sortedKeys), as: UTF8.self) }
    }

    // MARK: §8 — VoiceOver's words, and which tiles offer to clear (that the page says them is `FourfoldOutGridUITests`)

    func testWhatVoiceOverSays() {
        typealias AX = OutGridAX
        XCTAssertEqual([AX.button(lane: 1, second: false, drum: false, output: 1), AX.button(lane: 1, second: true, drum: false, output: 1), AX.button(lane: 3, second: false, drum: true, output: 3), AX.button(lane: 0, second: true, drum: true, output: 0)],
                       ["Lane 2 riff to output B", "Lane 2 stack to output B", "Lane 4 drum to output D", "Lane 1 kit to output A"])
        XCTAssertEqual([AX.on(true), AX.on(false)], ["on", "off"]); XCTAssertEqual([AX.muted(true), AX.muted(false)], ["muted", "not muted"])
        XCTAssertEqual((0..<4).map(AX.tile), ["Output A", "Output B", "Output C", "Output D"]); XCTAssertEqual((0..<4).map(AX.header), ["Lane 1", "Lane 2", "Lane 3", "Lane 4"]); XCTAssertEqual(AX.clear, "Clear painted mutes")
        // the action is there exactly while the strip is: some cells muted, not all sixteen
        var s = OutGridState(); s.mutes[1].cells16 = 0xFFF0; s.mutes[2].cells16 = 0
        XCTAssertEqual((0..<4).map { s.painted(output: $0) }, [false, true, false, false])
    }

    // MARK: §4.6 — test 9: the looks (a long press being one tap is `FourfoldOutGridUITests`)

    func testLooks() {
        var lines = (0..<4).map { _ in GateModesAsSavedTests.melodic { $0.riffOutMask = 0b0011; $0.notesOutMask = 0b0011 } }
        func kind(_ part: Int, _ o: Int, _ masters: OutGridMasters = OutGridMasters(), _ mutes: EuclideousOutputMutes = EuclideousOutputMutes()) -> OutButtonKind {
            outButtonKind(outGridState(lines: lines, masters: masters, mutes: mutes, soloSilenced: { _, _ in false }, ranks: { _, _ in 0 }), part: part, output: o)
        }
        XCTAssertEqual(kind(0, 0), .routed); XCTAssertEqual(kind(0, 2), .notRouted)
        // muted outputs: every routed button of the row, and only a whole mute counts
        var mutes = EuclideousOutputMutes(); mutes[0].cells16 = 0; mutes[1].cells16 = 0x0F0F; mutes[2].cells16 = 0
        XCTAssertEqual(kind(0, 0, OutGridMasters(), mutes), .cannotSound); XCTAssertEqual(kind(0, 1, OutGridMasters(), mutes), .routed, "a painted output still sounds"); XCTAssertEqual(kind(0, 2, OutGridMasters(), mutes), .notRouted, "not routed stays not routed")
        // a part off, its master off, its lane stopped
        lines[1].riffOn = false; lines[2].enabled = false; lines[3].setLitOrder(EuclideousLitOrder())
        XCTAssertEqual(kind(2, 0), .cannotSound); XCTAssertEqual(kind(3, 0), .routed); XCTAssertEqual(kind(4, 0), .cannotSound); XCTAssertEqual(kind(5, 0), .cannotSound); XCTAssertEqual(kind(7, 0), .cannotSound, "a stack with no note lit reads off, as its PLAY button does")
        XCTAssertEqual(kind(0, 0, OutGridMasters(riff: false)), .cannotSound); XCTAssertEqual(kind(1, 0, OutGridMasters(riff: false)), .routed); XCTAssertEqual(kind(1, 0, OutGridMasters(stack: false)), .cannotSound); XCTAssertEqual(kind(0, 0, OutGridMasters(drum: false, kit: false)), .routed, "the drum masters are the drum lanes'")
        lines = (0..<4).map { _ in GateModesAsSavedTests.drum { $0.riffOutMask = 1; $0.notesOutMask = 1 } }
        XCTAssertEqual(kind(0, 0), .routed); XCTAssertEqual(kind(1, 0), .routed); XCTAssertEqual(kind(0, 0, OutGridMasters(drum: false)), .cannotSound); XCTAssertEqual(kind(1, 0, OutGridMasters(kit: false)), .cannotSound); XCTAssertEqual(kind(0, 0, OutGridMasters(riff: false, stack: false)), .routed)
        lines[0].swapOn = false; XCTAssertEqual(kind(1, 0), .cannotSound, "no second drum")
        // the ferry's numbers
        let r = outButtonLook(.routed, soloSilenced: false), n = outButtonLook(.notRouted, soloSilenced: false), g = outButtonLook(.cannotSound, soloSilenced: false)
        XCTAssertEqual([r.fill.dark, n.fill.dark, g.fill.dark], [0x1D1F24, 0x212429, 0x2C2F36]); XCTAssertEqual([r.lane, n.lane, g.lane], [0.27, 0, 0]); XCTAssertEqual([r.border, n.border, g.border], [0, 0.22, 0])
        XCTAssertEqual(r.label?.dark, 0xD3D6DC); XCTAssertEqual(g.label?.dark, 0x959BA6); XCTAssertNil(n.label, "nothing inside")
        // MIX's solo: 42 % once, whatever else is true, and for both of a lane's solos at once
        for k in [OutButtonKind.routed, .notRouted, .cannotSound] {
            XCTAssertEqual(outButtonLook(k, soloSilenced: true).opacity, 0.42); XCTAssertEqual(outButtonLook(k, soloSilenced: false).opacity, 1)
            var same = outButtonLook(k, soloSilenced: true); same.opacity = 1; XCTAssertEqual(same, outButtonLook(k, soloSilenced: false), "the dim is all it changes")
        }
        let both = outGridState(lines: lines, masters: OutGridMasters(), mutes: EuclideousOutputMutes(), soloSilenced: { euclideousPartSoloSilences(lane: $0, part: $1, soloMask: 0b0010, partMask: 0b0000_1000) }, ranks: { _, _ in 0 })
        XCTAssertEqual(both.soloSilenced, [true, true, false, false, true, true, true, true], "a lane's solo and its part's are a union")
        // the light values: a tone of the app's where the dark one is a token, and always darker ink on lighter keys
        for t in [OutGridStyle.notRouted, OutGridStyle.routed, OutGridStyle.cannotSound] { XCTAssertEqual(t.light, fourfoldLightHex(t.dark)) }
        for t in [OutGridStyle.label, OutGridStyle.labelLit, OutGridStyle.labelCannotSound, OutGridStyle.heldBack, OutGridStyle.mutedNumber] { XCTAssertLessThan(t.light & 0xFF, 0x80) }
    }
}
