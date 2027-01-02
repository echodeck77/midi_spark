//  OutGridTests.swift — OUT GRID (Docs/ferry-out-grid.md) §9 tests 2–5 and 7–10: the pure layer, the note model fed by the real Router, and the looks. Test 1 is `OutGridAsSavedTests` and the golden harness.

import XCTest
import AppKit
import Combine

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

    /// A bar: there from its first frame, never under 72 % while its note sounds, gone 80 ms after it (Paul 2026-12-24: the bars must match the sound).
    func testOutLight() {
        for gate in [0.001, 0.03, 0.1, 0.5, 4, .infinity] {
            XCTAssertEqual(outLight(age: -0.001, gate: gate), 0, "nothing before the note-on"); XCTAssertEqual(outLight(age: 0, gate: gate), 1, "full from the first frame")
            var last = 1.0, t = 0.0; while t < 6 { let v = outLight(age: t, gate: gate); XCTAssertGreaterThanOrEqual(v, 0); XCTAssertLessThanOrEqual(v, last + 1e-12, "it only falls"); last = v; t += 0.003 }
            guard gate.isFinite else { continue }
            XCTAssertGreaterThanOrEqual(outLight(age: gate, gate: gate), OutLight.settled, "\(gate): still there as its note ends"); XCTAssertGreaterThan(outLight(age: gate + 0.07, gate: gate), 0)
            for d in [0.08, 0.1, 1, 60] { XCTAssertEqual(outLight(age: gate + d, gate: gate), 0, accuracy: 1e-9, "\(gate): dark 80 ms after its note-off") }
        }
        // held: 100 % → 72 % with a time constant of 150 ms, then out over 80 ms from the level it had, without a step
        XCTAssertEqual(outLight(age: 0.15, gate: 2), 0.72 + 0.28 / M_E, accuracy: 1e-9); XCTAssertEqual(outLight(age: 1.9, gate: 2), 0.72, accuracy: 1e-4)
        let off = outLight(age: 0.4, gate: 0.4)
        XCTAssertEqual(outLight(age: 0.4 + 1e-9, gate: 0.4), off, accuracy: 1e-6); XCTAssertEqual(outLight(age: 0.44, gate: 0.4), off / 2, accuracy: 1e-9)
        XCTAssertEqual(outLight(age: 3, gate: 0), 0); XCTAssertEqual(outLight(age: 3, gate: -1), 0, "a gate below nothing is nothing")
    }
    /// A token keeps the ferry's softer light: up over 50 ms, out over 220.
    func testOutGlow() {
        for gate in [0.001, 0.03, 0.1, 0.5, 4, .infinity] {
            XCTAssertEqual(outGlow(age: -0.5, gate: gate), 0); XCTAssertEqual(outGlow(age: 0, gate: gate), 0, "0 at the note-on, and before it")
            var t = 0.0; while t < 6 { let v = outGlow(age: t, gate: gate); XCTAssertGreaterThanOrEqual(v, 0); XCTAssertLessThanOrEqual(v, 1); t += 0.003 }
            if gate.isFinite { for d in [0.22, 0.25, 1, 60] { XCTAssertEqual(outGlow(age: gate + d, gate: gate), 0, accuracy: 1e-9, "\(gate): dark 220 ms after its note-off") }
                XCTAssertGreaterThan(outGlow(age: gate + 0.2, gate: gate), 0, "\(gate): still fading just before") }
        }
        XCTAssertGreaterThan((0..<250).map { outGlow(age: Double($0) / 1000, gate: 0.001) }.max()!, 0.7, "a 1 ms gate still shows")
        XCTAssertEqual(outGlow(age: 0.025, gate: 2), 0.5, accuracy: 1e-9); XCTAssertEqual(outGlow(age: 0.05, gate: 2), 1, accuracy: 1e-9)
        XCTAssertEqual(outGlow(age: 0.2, gate: 2), 0.72 + 0.28 / M_E, accuracy: 1e-9); XCTAssertEqual(outGlow(age: 1.9, gate: 2), 0.72, accuracy: 1e-4)
        let off = outGlow(age: 0.4, gate: 0.4)
        XCTAssertEqual(outGlow(age: 0.4 + 1e-9, gate: 0.4), off, accuracy: 1e-6); XCTAssertEqual(outGlow(age: 0.51, gate: 0.4), off / 2, accuracy: 1e-9)
        XCTAssertEqual(outGlow(age: 3, gate: 0), 0); XCTAssertEqual(outGlow(age: 3, gate: -1), 0, "a gate below nothing is nothing")
    }
    /// The page hears of a note up to a poll after it began. Its bar starts then, at full, and a drum hit that is already over still gets its 80 ms; one that ended while the page was away gets nothing.
    func testANoteHeardOfLateStillShows() {
        var m = OutGridModel(); let feed = OutGridFeed(beat: 0, at: 100, tempo: 120)
        func hit(_ now: Double, gap: Double) { m = OutGridModel(); m.ingest([NoteRollRecord(onBeat: 0, length: 0.02, pitch: 60, velocity: 100, part: 0, flags: 1, rank: 1)], feed: feed, now: now, gap: gap) }     // 100.00–100.01
        hit(100.03, gap: 0.033)
        XCTAssertEqual(m.light(part: 0, output: 0, at: 99.99), 0); XCTAssertEqual(m.light(part: 0, output: 0, at: 100.029), 1, "a frame dated just before the poll"); XCTAssertEqual(m.light(part: 0, output: 0, at: 100.03), 1)
        XCTAssertEqual(m.light(part: 0, output: 0, at: 100.07), 0.5, accuracy: 1e-9); XCTAssertEqual(m.light(part: 0, output: 0, at: 100.111), 0)
        m.prune(at: 100.1); XCTAssertEqual(m.notes[0].count, 1, "kept while it shows"); m.prune(at: 101); XCTAssertTrue(m.notes[0].isEmpty)
        hit(99.98, gap: 0.033); XCTAssertEqual(m.light(part: 0, output: 0, at: 99.99), 0, "heard of early: not before its note"); XCTAssertEqual(m.light(part: 0, output: 0, at: 100), 1)
        hit(103, gap: 3); XCTAssertEqual(m.light(part: 0, output: 0, at: 103), 0, "it ended while the page was away")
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
        let pool = NotePool()
        private let router = Router()
        private var diag = KernelDiag(), ts = 0.0, polled = 0.0, anchored = 0.0
        private(set) var feed = OutGridFeed(), rolls = NoteRollModel()
        /// Every note each button has shown, as it last stood.
        private(set) var shown = [[String: OutGridNote]](repeating: [:], count: 32)
        private let frames: Int
        var doc: PluginState { didSet { box = A.box(doc, swing: swing) } }
        private var box: SnapshotBox
        private let swing: Int?
        private(set) var topRank: UInt8 = 0                                       // the highest any record has named
        var loop = Double.infinity, onPoll: (Rig) -> Void = { _ in }
        init(_ d: PluginState, frames: Int = 256, swing: Int? = nil) {
            doc = d; box = A.box(d, swing: swing); feed.at = 1000; self.frames = frames; self.swing = swing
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
            feed.masters = OutGridMasters(riff: doc.riffMaster ?? true, stack: doc.stackMaster ?? true, drum: doc.drumMaster ?? true, kit: doc.swapMaster ?? true)
            feed.name = { "\($0 + 1):\($1)" }; let lines = doc.euclideousLinesResolved; feed.kitRank = { outKitRank(euclideousDrumEffectiveKit(lines, lane: $0), pitch: $1) }
            let r = router.rollRing.drain()
            for x in r { topRank = max(topRank, x.rank) }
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
        func state() -> OutGridState { outGridState(lines: doc.euclideousLinesResolved, masters: feed.masters, mutes: doc.euclideousOutputMutesResolved, soloSilenced: { _, _ in false }, ranks: { _, _ in 0 }) }
    }
    /// Every pinned document but the ones that change scene mid-play, and every factory preset.
    private static let documents: [(String, PluginState)] = A.fixtures.filter { !$0.0.hasSuffix("-scenes") } + EuclideousPresets.all.enumerated().map { ("preset \($0 + 1)", $1.make()) }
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
        // …dark again afterwards: 80 ms after its note-off nothing is left of it
        var dark = 0, lit = 0
        r.onPoll = { r in if r.live.model.light(part: 0, output: 3, at: r.now) > 0 { lit += 1 } else { dark += 1; XCTAssertTrue(r.live.model.notes[3].allSatisfy { $0.on >= r.now || max($0.off, $0.seen) + OutLight.fade <= r.now + 0.04 }) } }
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
        XCTAssertEqual(m.token(output: 0, at: 100.3).lane, 0); XCTAssertEqual(m.token(output: 0, at: 100.3).light, outGlow(age: 0.3, gate: 4), accuracy: 1e-9)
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
    private struct Heard { var notes = 0, ends = 0, early = 0.0, late = 0.0, endOff = 0.0, lines = 0, lineOff = 0.0 }
    /// Plays a document and compares OUT with the cables, frame by frame at 60 a second: a bar is lit only for a note that is sounding on that output or ended at most 80 ms (and a poll) ago, every note that sounds has its bar from the first
    /// frame after the poll that heard of it, and each bar starts, ends and is as long as what its output's cable carried. `act`: something done while it plays, four times a beat.
    private func listen(_ name: String, _ d: PluginState, to end: Double = 16, swing: Int? = nil, _ h: inout Heard, act: ((Rig, Int) -> Void)? = nil) {
        struct Sounding { let on: Double; var off = Double.infinity; let velocity: UInt8 }
        let poll = 1600.0 / 48_000 + 256.0 / 48_000
        let r = Rig(d, swing: swing); var seen: [(t: Double, lit: [String: Double])] = []
        r.onPoll = { r in for t in [r.now, r.now + 1 / 60.0] {
            var lit: [String: Double] = [:]
            for k in 0..<32 { for n in r.live.model.notes[k] where !n.silenced { let l = n.light(at: t); if l > 0 { lit["\(k % 4) \(n.pitch)", default: 0] = max(l, lit["\(k % 4) \(n.pitch)"] ?? 0) } } }
            seen.append((t - 1000, lit))
        } }
        if let act { for i in 0..<Int(end * 4) { r.run(to: Double(i + 1) / 4); act(r, i) } } else { r.run(to: end) }
        for k in 0..<32 where !(r.feed.drum[k / 8] && k / 4 % 2 == 0) { for n in r.shown[k].values where !(1...8).contains(n.rank) { XCTFail("\(name): button \(k) has no slot for \(n)"); return } }      // only the main drum has no rank
        var wire: [String: [Sounding]] = [:]
        for e in r.wire.ev where e.cable > 0 {      // in the order the engine wrote them; an off ends only what had begun by then (a buffer can hold a later note before an earlier one of the same key)
            let key = "\(e.cable - 1) \(e.b)", t = Double(e.t) / 48_000
            if e.a & 0xF0 == 0x90, e.c > 0 { wire[key, default: []].append(Sounding(on: t, velocity: e.c)) }
            else if e.a & 0xF0 == 0x80 || e.a & 0xF0 == 0x90 { for i in (wire[key] ?? []).indices where wire[key]![i].off == .infinity && wire[key]![i].on <= t { wire[key]![i].off = t } }
        }
        let last = seen.last?.t ?? 0
        for (t, lit) in seen where t < last - 0.05 {
            for key in lit.keys where !(wire[key] ?? []).contains(where: { $0.on <= t + 0.001 && $0.off + OutLight.fade + poll >= t }) { XCTFail("\(name): \(key) lit at \(t) with nothing sounding"); return }
            for (key, all) in wire where all.contains(where: { $0.on + poll <= t && t < $0.off - 0.002 }) && (lit[key] ?? 0) < OutLight.settled { XCTFail("\(name): \(key) sounds at \(t) without its bar"); return }
        }
        // …and note by note. Two parts may hold one pitch on one output, whose note-off is then the last one's: only a note that has its output to itself is measured to its end
        for o in 0..<4 {
            let all = (0..<8).flatMap { r.shown[$0 * 4 + o].values }.filter { !$0.silenced }
            for (key, played) in wire where key.hasPrefix("\(o) ") { for w in played {
                let of = all.filter { "\(o) \($0.pitch)" == key }
                guard let n = of.filter({ $0.velocity == w.velocity }).min(by: { abs($0.on - 1000 - w.on) < abs($1.on - 1000 - w.on) }), abs(n.on - 1000 - w.on) < 0.02 else { XCTFail("\(name): \(key) at \(w.on) has no bar"); return }
                h.notes += 1; h.early = min(h.early, n.on - 1000 - w.on); h.late = max(h.late, n.on - 1000 - w.on)
                if w.off < last, n.off.isFinite, of.filter({ $0.on <= n.off + 0.001 && $0.off >= n.on - 0.001 }).count == 1 { h.ends += 1; h.endOff = max(h.endOff, abs(n.off - 1000 - w.off)) }
            } }
        }
        // The older views (the lane strip, the rolls) keep one line a note, for all its outputs: where it has one output, and no cell painted there, that line is as long as the sound too
        let open = (0..<4).filter { !outIsPainted(d.euclideousOutputMutesResolved[$0]) && !outIsPainted(r.doc.euclideousOutputMutesResolved[$0]) }
        for o in open { let all = r.rolls.parts.flatMap { $0 }.filter { $0.outs & (1 << UInt8(o)) != 0 }
            for n in all where n.outs == 1 << UInt8(o) { guard let end = n.endBeat, end / 2 < last else { continue }
                guard let w = (wire["\(o) \(n.pitch)"] ?? []).filter({ $0.velocity == n.velocity }).min(by: { abs($0.on - n.onBeat / 2) < abs($1.on - n.onBeat / 2) }), abs(w.on - n.onBeat / 2) < 0.02, w.off < last else { continue }
                if all.filter({ $0.pitch == n.pitch && $0.onBeat <= end + 0.002 && ($0.endBeat ?? .infinity) >= n.onBeat - 0.002 }).count == 1 { h.lines += 1; h.lineOff = max(h.lineOff, abs(end / 2 - w.off)) }
            }
        }
    }
    /// Paul 2026-12-24: "check the accuracy of the flashes". Every document and preset.
    func testTheBarsMatchTheSound() {
        var h = Heard()
        for (name, d) in Self.documents { listen(name, d, &h) }
        XCTAssertGreaterThan(h.notes, 15_000); XCTAssertGreaterThan(h.ends, 10_000); XCTAssertGreaterThan(h.lines, 4000); XCTAssertLessThan(h.lineOff, 0.001, "the older views' lines end with their notes too")
        XCTAssertLessThan(max(h.late, -h.early), 0.0001, "every bar starts on its note"); XCTAssertLessThan(h.endOff, 0.001, "and ends with it")
    }
    /// The same with ABS and REL gates, which every new session has: a note whose pitch comes back ends before it, so its bar must too (review 2026-12-24). Every document with a new session's gates; long gates on one pitch; LET RING while the
    /// chord changes, OUT's own buttons are tapped and a lane is muted.
    func testTheBarsMatchTheSoundInANewSession() {
        var h = Heard()
        for (name, d) in Self.documents { var x = d; x.stampNewSessionGates(); listen("\(name), new gates", x, to: 8, &h) }
        let tall: (inout PluginState) -> Void = { $0.gateGrid = [4, 1, 1, 1, 1, 1, 1, 1] }
        listen("ABS 50 to 1000 ms, a drum every quarter second", A.doc(drum: true, { l, i in l.pulses = 4; l.steps = 4; l.rate = .r1_8; l.enabled = i == 0; l.swapOn = false; l.drumGateMode = .abs; l.drumGateShortMs = 50; l.drumGateLongMs = 1000; l.drumGateEvery = .hit }, tall), &h)
        listen("REL 50 to 400 %", A.doc(drum: false, { l, i in l.pulses = 8; l.steps = 8; l.rate = .r1_16; l.enabled = i == 0; l.notesOn = false; l.riffGateMode = .rel; l.riffGateShortPct = 50; l.riffGateLongPct = 400; l.riffGateEvery = .hit }, tall), &h)
        for lit: UInt8 in [0b1, 0b10101] {
            var ring = A.doc(drum: false) { l, _ in l.notesRing = true; l.litNotes = lit }; ring.stampNewSessionGates()
            listen("LET RING", ring, to: 32, &h)
            listen("LET RING, another chord every two seconds", ring, to: 32, &h) { r, i in if i % 16 == 15 { r.pool.reset(); for n: UInt8 in [45, 48, 52, 55, 60, 64] { r.pool.noteOn(n + UInt8(i / 16 * 5 % 7), velocity: 100, channel: 0) } } }
            listen("LET RING, a stack's button tapped every second", ring, to: 32, &h) { r, i in if i % 8 == 7 { var x = r.doc; euclideousPartOutToggle(&x.euclideousLines![i / 8 % 2], lane: i / 8 % 2, notes: true, output: i / 8 % 2); r.doc = x } }
            listen("LET RING, a lane's header tapped every second", ring, to: 32, &h) { r, i in if i % 8 == 7 { var x = r.doc; let l = i / 16 % 2; r.live.tapHeader(&x.euclideousLines![l], lane: l); r.doc = x } }
        }
        XCTAssertGreaterThan(h.notes, 10_000); XCTAssertGreaterThan(h.ends, 6000); XCTAssertGreaterThan(h.lines, 4000); XCTAssertLessThan(h.lineOff, 0.001, "the older views' lines end with their notes too")
        XCTAssertLessThan(max(h.late, -h.early), 0.0001, "every bar starts on its note"); XCTAssertLessThan(h.endOff, 0.001, "and ends with it")
    }
    /// Three more ways a note's end moves after it has begun. A NEXT hold that an OFF step ends, 20 ms late, in a buffer after the one that decided it; and SWING with painted cells, whose edge can fall between the beat a note is meant for and
    /// the moment it plays.
    func testTheBarsMatchTheSoundWhereAnEndIsMovedLate() {
        var h = Heard()
        for (short, long) in [(EuclideousGateStop.next, EuclideousGateStop.next), (.s4, .next)] { for nudge in [-20, 7, 20] {
            listen("OFF, NUDGE \(nudge)", A.doc(drum: true, { l, _ in l.swapOn = false; l.notesOn = false; l.drumGateShort = short; l.drumGateLong = long; l.drumVelOff = true; l.riffNudge = nudge }) { $0.velocityLevels = [4, 1, 3, 1, 2, 4, 1, 3] }, &h)
        } }
        for swing in [58, 66, 75] { for unit: UInt8 in 0...3 { for drum in [false, true] {
            listen("SWING \(swing), cells of unit \(unit)", A.doc(drum: drum, { _, _ in }, { $0.euclideousOutputMutes = A.cells([unit, unit, unit, unit]) }), swing: swing, &h)
        } } }
        XCTAssertGreaterThan(h.notes, 2000); XCTAssertGreaterThan(h.ends, 1500)
        XCTAssertLessThan(max(h.late, -h.early), 0.0001, "every bar starts on its note"); XCTAssertLessThan(h.endOff, 0.001, "and ends with it")
    }
    /// The page away for a minute and a half beside three busy lanes: the ring overflows, and the end of the note that was held as it left is among what is lost. Nothing stays lit for it.
    func testALongTimeAwayLeavesNoBarLit() {
        let r = Rig(A.doc(drum: false, { l, i in
            if i == 0 { l.pulses = 1; l.steps = 4; l.rate = .r1_4; l.riffOutMask = 1; l.notesOn = false; l.riffGateShort = .next; l.riffGateLong = .next }
            else { l.pulses = 16; l.steps = 16; l.rate = .r1_16; l.riffOutMask = 2; l.notesOutMask = 4; l.litNotes = 0b1111 }
        }))
        r.run(to: 6.2); XCTAssertTrue(r.live.model.notes[0].contains { $0.off == .infinity }, "a note is held as the page goes")
        r.run(to: 6.2 + 180, polling: false); r.poll(); r.run(to: 6.2 + 184)
        XCTAssertLessThanOrEqual(r.live.model.notes[0].filter { $0.off == .infinity }.count, 1, "the one that is sounding")
    }
    /// The ranks a melodic FILL's chord names go past the pool's eight: its notes show in the top slot, not as a main drum's bar.
    func testAMelodicFillsChordLightsSlots() {
        for notes in EuclideousFillNotes.allCases {
            let r = Rig(one(drum: false) { $0.pulses = 4; $0.steps = 8; $0.notesOn = true; $0.litNotes = 0b1100_1000; $0.fillOn = true; $0.fillBars = [Bool](repeating: true, count: 8); $0.fillSpeed = 2; $0.fillLength = 1; $0.fillNotes = notes })
            r.run(to: 16); if notes == .chord { XCTAssertGreaterThan(r.topRank, 8, "the feed does name them") }
            for k in 0..<8 { for n in r.shown[k].values { XCTAssertTrue((1...8).contains(n.rank), "\(notes): \(n)") } }
        }
    }
    /// A NEXT note its output's mute holds back never left, so nothing says when it ends. It goes grey no longer than its part can play.
    func testAHeldBackNoteGoesWithItsPart() {
        func grey(_ after: (inout PluginState) -> Void) -> (before: Int, after: Int) {
            var d = one(drum: false) { $0.pulses = 2; $0.steps = 8; $0.rate = .r1_8; $0.riffOutMask = 1; $0.notesOn = false; $0.riffGateShort = .next; $0.riffGateLong = .next }; d.euclideousOutputMutes = A.cells([0, 0, 0, 0], [0, 0xFFFF, 0xFFFF, 0xFFFF])
            let r = Rig(d)
            func count() -> Int { r.live.model.notes[0].filter { $0.silenced && $0.light(at: r.now) > 0 }.count }
            r.run(to: 5); let before = count(); after(&d); r.doc = d; r.run(to: 45); return (before, count())      // beat 5: halfway between two hits
        }
        for (name, act) in [("PLAY off", { $0.euclideousLines![0].riffOn = false }), ("the header's master off", { $0.riffMaster = false }), ("no HITS", { $0.euclideousLines![0].pulses = 0 }), ("the lane stopped", { $0.euclideousLines![0].enabled = false })] as [(String, (inout PluginState) -> Void)] {
            let g = grey(act); XCTAssertEqual(g.before, 1, name); XCTAssertEqual(g.after, 0, name)
        }
        // the riff emptied: the note is still open, and is not drawn
        var s = OutGridState(); s.routed[0] = 1; let held = OutGridNote(on: 0, off: .infinity, seen: 0, onBeat: 0, pitch: 60, velocity: 100, rank: 3, silenced: true); var ended = held; ended.off = 1; var sent = held; sent.silenced = false; var drum = held; drum.rank = 0
        XCTAssertFalse(outNoteShows(held, button: 0, kind: .cannotSound, state: s)); for n in [ended, sent, drum] { XCTAssertTrue(outNoteShows(n, button: 0, kind: .cannotSound, state: s)) }
        s.ranks[0] = 0b1000; XCTAssertTrue(outNoteShows(held, button: 0, kind: .cannotSound, state: s)); XCTAssertFalse(outNoteShows(held, button: 0, kind: .notRouted, state: s))
    }

    // MARK: a finger down (Paul 2026-12-24)

    /// The grid shows what a tap will leave from the moment the finger lands: on every target of every document, with masters on and off, exactly what the tap then writes — and once it is written, showing it changes nothing.
    func testAFingerDownShowsWhatItsLiftWillLeave() {
        let targets: [OutGridTarget] = (0..<8).flatMap { p in (0..<4).map { .button(part: p, output: $0) } } + (0..<4).flatMap { [.tile($0), .cells($0), .header($0)] }
        for (name, d) in Self.documents { for masters in [OutGridMasters(), OutGridMasters(riff: false, stack: true, drum: true, kit: false)] { for t in targets {
            let live = OutGridLive(); var lines = d.euclideousLinesResolved, mutes = d.euclideousOutputMutesResolved
            func state() -> OutGridState { outGridState(lines: lines, masters: masters, mutes: mutes, soloSilenced: { _, _ in false }, ranks: { _, _ in 0 }) }
            for tap in 1...3 {      // off, back to what was remembered, off again
                guard let want = live.want(t, lines: lines, mutes: mutes, masters: masters) else { if case let .cells(o) = t, !outIsPainted(mutes[o]) { break }; XCTFail("\(name) \(t)"); return }
                let shown = state().showing([want])
                switch t {
                case let .button(p, o): live.tapButton(&lines[p / 2], part: p, output: o, shown: want)
                case let .tile(o): live.tapTile(&mutes[o], output: o, shown: want)
                case let .cells(o): live.tapCells(&mutes[o])
                case let .header(l): live.tapHeader(&lines[l], lane: l, shown: want)
                }
                if shown != state() || state().showing([want]) != state() { XCTFail("\(name) \(t), tap \(tap)"); return }
            }
        } } }
    }
    /// A button switched off is dark at once, though the note it was playing rings on (Paul 2026-12-22, of the STACK grid: "disappear as soon as it's pressed").
    func testAButtonSwitchedOffIsDarkAtOnce() {
        func note(_ on: Double, silenced: Bool = false) -> OutGridNote { OutGridNote(on: on, off: .infinity, seen: on, onBeat: 0, pitch: 60, velocity: 100, rank: 1, silenced: silenced) }
        var w = OutGridOffWatch(); let on = [OutButtonKind](repeating: .routed, count: 32); var off = on; off[5] = .notRouted; off[6] = .cannotSound
        XCTAssertFalse(w.hides(note(1), button: 5), "nothing has been switched off yet"); w.follow(on, stored: on, at: 100)
        // the finger lands: dark, and while it stays down so is everything the engine goes on striking there
        w.follow(off, stored: on, at: 101); for k in [5, 6] { XCTAssertTrue(w.hides(note(90), button: k)); XCTAssertTrue(w.hides(note(100.99), button: k)) }; XCTAssertFalse(w.hides(note(100.99), button: 4), "its neighbour plays on")
        XCTAssertFalse(w.hides(note(100.99, silenced: true), button: 6), "a muted output's grey notes show")
        w.follow(off, stored: on, at: 103); XCTAssertTrue(w.hides(note(102.9), button: 5))
        // it slides off: the bars are back
        w.follow(on, stored: on, at: 103.5); XCTAssertFalse(w.hides(note(102.9), button: 5))
        // a tap: what was struck before it, or before the edit reached the engine, stays dark; an ALT note after that shows
        w.follow(off, stored: on, at: 104); w.follow(off, stored: off, at: 104.02); w.follow(off, stored: off, at: 200)
        XCTAssertTrue(w.hides(note(103.99), button: 5)); XCTAssertTrue(w.hides(note(104.1), button: 5)); XCTAssertFalse(w.hides(note(104.2), button: 5))
        w.follow(on, stored: on, at: 201); XCTAssertFalse(w.hides(note(104.1), button: 5), "on again: whatever sounds shows")
    }
    /// The names are redrawn when one changes, not with every note.
    func testTheNamesAreOnlyRedrawnWhenOneChanges() {
        let r = Rig(one(drum: true) { $0.riffOutMask = 0b0011; $0.notesOutMask = 0b0100 }); var told = 0
        let watching = r.live.names.objectWillChange.sink { told += 1 }; defer { watching.cancel() }
        var last = r.live.names.names, changes = 0
        r.onPoll = { r in
            let now = r.live.names.names; if now != last { changes += 1 }; last = now
            for k in 0..<32 { XCTAssertEqual(now[k]?.text, r.live.model.labels[k]?.name); XCTAssertEqual(now[k]?.pitch, r.live.model.labels[k]?.pitch) }
        }
        r.run(to: 16)
        XCTAssertGreaterThan(changes, 0); XCTAssertEqual(told, changes); XCTAssertLessThan(told, r.lit().count, "a drum strikes one note over and over")
        r.live.tookUp(document: 1); XCTAssertTrue(r.live.names.names.contains { $0 != nil }, "the first one it is told of is the one it shows")
        r.live.tookUp(document: 2); XCTAssertTrue(r.live.names.names.allSatisfy { $0 == nil }); XCTAssertEqual(r.live.offWatch, OutGridOffWatch())
    }

    /// FOURFOLD CONTROLLER (2026-12-26): each view of a page has names of its own, and its own memory of the buttons it has seen go off. One that is away is told nothing, so that nothing draws it; back, it hears what the labels are now, once.
    func testEachViewOfThePageHasItsOwnNames() {
        let r = Rig(one(drum: false) { $0.riffOutMask = 0b0011; $0.notesOn = false }), here = OutGridNames(), there = OutGridNames(); var told = [0, 0], away = false
        let watching = [here.objectWillChange.sink { told[0] += 1 }, there.objectWillChange.sink { told[1] += 1 }]; defer { watching.forEach { $0.cancel() } }
        r.onPoll = { r in r.live.tell(here); if !away { r.live.tell(there) } }
        r.run(to: 4); XCTAssertGreaterThan(told[0], 1); XCTAssertEqual(told[1], told[0]); XCTAssertEqual(here.names, r.live.names.names); XCTAssertEqual(there.names, here.names); XCTAssertTrue(here.names.contains { $0 != nil })
        // one of them goes away: not a word to it, whatever plays
        away = true; let was = told[1], had = there.names; r.run(to: 12); XCTAssertEqual(told[1], was); XCTAssertEqual(there.names, had); XCTAssertGreaterThan(told[0], was); XCTAssertNotEqual(here.names, had, "the riff has walked on")
        // back: told once, what they are now; and nothing more until one changes
        away = false; r.poll(); XCTAssertEqual(told[1], was + 1); XCTAssertEqual(there.names, here.names); let quiet = told; r.poll(); r.poll(); XCTAssertEqual(told, quiet, "nothing has played since")
        // a finger on a button darkens it in its own view only
        let on = [OutButtonKind](repeating: .routed, count: 32); var off = on; off[0] = .notRouted
        func note(_ at: Double) -> OutGridNote { OutGridNote(on: at, off: .infinity, seen: at, onBeat: 0, pitch: 60, velocity: 100, rank: 1, silenced: false) }
        here.offWatch.follow(on, stored: on, at: 100); there.offWatch.follow(on, stored: on, at: 100); here.offWatch.follow(off, stored: on, at: 101); there.offWatch.follow(on, stored: on, at: 101)
        XCTAssertTrue(here.offWatch.hides(note(100.5), button: 0)); XCTAssertFalse(there.offWatch.hides(note(100.5), button: 0)); XCTAssertEqual(r.live.offWatch, OutGridOffWatch(), "…nor in the one nobody shows")
        // another document: every view's names are blank as it is told, and what it had seen go off is forgotten; one that was away hears of it when it is back
        r.live.tookUp(document: 1); r.live.tell(here); r.live.tell(there); XCTAssertTrue(here.offWatch.hides(note(100.5), button: 0), "the first document it is told of is the one it shows")
        away = true; r.live.tookUp(document: 2); r.live.tell(here); XCTAssertTrue(here.names.allSatisfy { $0 == nil }); XCTAssertEqual(here.offWatch, OutGridOffWatch()); XCTAssertTrue(there.names.contains { $0 != nil }, "away: as it was")
        there.offWatch.follow(off, stored: on, at: 102); r.live.tell(there); XCTAssertTrue(there.names.allSatisfy { $0 == nil }); XCTAssertEqual(there.offWatch, OutGridOffWatch())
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
    /// A host moving a parameter puts the page out of step with the document four times a second. That is no new document: labels, lines and light stay. A session or a preset blanks them, whoever loaded it.
    func testAHostParameterLeavesTheLabelsAndAnotherDocumentBlanksThem() {
        let r = Rig(one(drum: false) { $0.riffOutMask = 1; $0.notesOn = false }); r.live.tookUp(document: 1); r.run(to: 4.2)
        XCTAssertNotNil(r.live.model.labels[0])
        for _ in 0..<8 { r.live.tookUp(document: 1) }
        XCTAssertNotNil(r.live.model.labels[0], "the same document"); XCTAssertFalse(r.live.model.notes[0].isEmpty)
        r.live.tookUp(document: 2); XCTAssertTrue(r.live.model.labels.allSatisfy { $0 == nil }); XCTAssertTrue(r.live.model.notes.allSatisfy { $0.isEmpty })
        r.run(to: 8); XCTAssertNotNil(r.live.model.labels[0], "its own notes are read as before")
    }
    /// The page away while the host loads another session (adversarial check, 2026-12-24): the ring still holds the old one's notes when the page comes back. They are none of the new one's, whose silent parts would have worn their names.
    func testNotesOfTheSessionBeforeAreNotRead() {
        for away in [false, true] {
            let r = Rig(one(drum: false) { $0.riffOutMask = 1; $0.notesOn = false }); r.live.tookUp(document: 1); r.run(to: 4)
            r.run(to: away ? 40 : 6, polling: false)                                                              // struck, and still in the ring
            r.live.tookUp(document: 2); r.poll()
            XCTAssertTrue(r.live.model.labels.allSatisfy { $0 == nil }); XCTAssertTrue(r.live.names.names.allSatisfy { $0 == nil }); XCTAssertTrue(r.live.model.notes.allSatisfy { $0.isEmpty })
            r.doc = one(drum: false) { $0.riffOutMask = 0b0100; $0.notesOn = false }; r.run(to: away ? 48 : 14)      // the new session leaves on C
            XCTAssertNil(r.live.model.labels[0], "nothing of it has left on A"); XCTAssertNotNil(r.live.model.labels[2])
        }
        // a page made anew, on a session that has been playing: the last notes are this one's
        let r = Rig(one(drum: false) { $0.riffOutMask = 1; $0.notesOn = false }); r.run(to: 8, polling: false); r.live.tookUp(document: 3); r.poll(); XCTAssertNotNil(r.live.model.labels[0])
    }
    /// What only the page can do, and `FourfoldOutGridUITests` tries with a finger: it says which document it shows wherever it takes one up, and every finger is let go when it is hidden. This keeps those lines from going missing.
    func testThePageTellsOutWhichDocumentItShowsAndThatItIsHidden() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func source(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        let page = try source("Shared/FourfoldRootView.swift"), view = try source("UI/OutGridViews.swift")
        for f in ["    func refreshFromDocument() {", "    func slowPoll() {"] {
            let from = try XCTUnwrap(page.range(of: f)), to = try XCTUnwrap(page.range(of: "\n    }\n", range: from.upperBound..<page.endIndex))
            XCTAssertEqual(page[from.upperBound..<to.lowerBound].components(separatedBy: "if meters.out.tookUp(document: au.documentsReplaced) { outKeysLetGo(another: true) }").count, 2, f)
        }
        XCTAssertTrue(page.contains("masters: OutGridMasters(riff: riffMaster, stack: stackMaster, drum: drumMaster, kit: swapMaster)"), "which parts can still play: a grey bar goes with its part")
        XCTAssertTrue(view.contains("if v.owner?.onScreen == true, !onScreen { v.letGo() }")); XCTAssertTrue(view.contains(".onChange(of: onScreen && !covered) { on in if !on { down = [:]; endKeys() } }")); XCTAssertTrue(view.contains(".onChange(of: epoch) { _ in keysDown = []; down = [:] }"))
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
    /// A drum FILL's kit notes name no rank in the feed. Its four drums are the kit's lowest, so each lights the slot that holds its drum; one picked by hand from outside the kit takes the whole recess, as the main drum does.
    func testADrumFillsKitNotesLightTheDrumTheyPlay() {
        let d = A.fixtures.first { $0.0 == "drum-fill" }!.1
        func kitNotes(_ d: PluginState) -> [(lane: Int, n: OutGridNote)] { let r = Rig(d); r.run(to: 16); XCTAssertEqual(r.lit(), r.sent()); return (0..<32).filter { $0 / 4 % 2 == 1 }.flatMap { k in r.shown[k].values.map { (k / 8, $0) } } }
        let lines = d.euclideousLinesResolved, all = kitNotes(d)
        XCTAssertGreaterThan(all.count, 100); XCTAssertGreaterThan(Set(all.map { $0.n.rank }).count, 3)
        for (lane, n) in all { XCTAssertTrue((1...8).contains(n.rank)); XCTAssertEqual(euclideousDrumEffectiveKit(lines, lane: lane)[Int(max(1, n.rank)) - 1], n.pitch, "\(n)") }
        var own = d; own.euclideousLines = lines.map { var l = $0; l.fillPool = [35, 35, 35, 35]; return l }      // 35 is in no kit
        let picked = kitNotes(own).filter { $0.n.pitch == 35 }; XCTAssertGreaterThan(picked.count, 100); XCTAssertTrue(picked.allSatisfy { $0.n.rank == 0 })
        let f = outGridFrames(panel: CGSize(width: 381, height: 319)), b = f.button(output: 0, lane: 0, second: true); XCTAssertEqual(f.bar(rank: 0, in: b), f.drumSlot(in: b)); for r in 1...8 { XCTAssertEqual(f.bar(rank: r, in: b), f.slot(rank: r, in: b)) }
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
            var byOut = before; OutGridLive().tapButton(&byOut, part: lane * 2 + (second ? 1 : 0), output: o); XCTAssertEqual(byOut, l, "OUT's tap is that write")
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
        live.tookUp(document: 1); l = was; live.tapHeader(&l, lane: 0); live.tookUp(document: 1); live.tapHeader(&l, lane: 0); XCTAssertEqual(l, was, "the same document: still known")
        live.tapHeader(&l, lane: 0); live.tookUp(document: 2); live.tapHeader(&l, lane: 0); XCTAssertEqual(LanePlayFlags(first: l.riffOn, second: l.notesOn), .bothOn, "another one, which was saved with the lane muted")
        // the same for an output's painted cells
        var m = EuclideousOutputMute(cells16: 0x0F0F, passes: 1, muteUnit: 0)
        live.tapTile(&m, output: 0); poll(l, m); live.tapTile(&m, output: 0); XCTAssertEqual(m.cells16, 0x0F0F)
        live.tapTile(&m, output: 0); m.cells16 = 0x00FF; poll(l, m); m.cells16 = 0; poll(l, m); live.tapTile(&m, output: 0); XCTAssertEqual(m.cells16, 0xFFFF)
        m.cells16 = 0x0F0F; live.tapTile(&m, output: 0); live.tookUp(document: 3); live.tapTile(&m, output: 0); XCTAssertEqual(m.cells16, 0xFFFF)
    }

    // MARK: Undo, scenes and presets around the taps (review 2026-12-24)

    /// The page's own order of work around OUT's taps, on the real history and the real live side, for the two fields they write: `onEditStep`, `onEditOutputMute`, `euclideousSnapshot`, `euclideousApply`, `sceneDrain` and `presetLoaded` in
    /// `FourfoldRootView`. An edit runs first and is recorded after, so a step holds what the tap has just remembered.
    private final class Page {
        var lines: [EuclidLine], mutes: EuclideousOutputMutes, history = UndoStack<EuclideousUndoSnapshot>(), recorded = 0, document = 1
        let live = OutGridLive()
        init(_ d: PluginState) { lines = d.euclideousLinesResolved; mutes = d.euclideousOutputMutesResolved; live.tookUp(document: document); poll() }
        private func poll() { var f = OutGridFeed(); f.mutes = mutes; live.poll([], feed: f, now: 0, playing: false, lines: lines) }
        private func snapshot() -> EuclideousUndoSnapshot {
            EuclideousUndoSnapshot(lines: lines, riff: EuclideousRiff(), resetSpanBars: 0, keyRoot: 0, keyType: .major, chordSets: [], activeChordSet: 0, noteSource: .chords, riffs: [], activeRiff: 0,
                                   lanesSeq: EuclideousLanesSeq(), riffsSeq: EuclideousRiffsSeq(), outputMutes: mutes, outTaps: live.taps)
        }
        private func record(_ s: EuclideousUndoSnapshot) { history.record(s); recorded += 1 }
        func edit(_ lane: Int, _ f: (inout EuclidLine) -> Void) { var l = lines; f(&l[lane]); if l != lines { record(snapshot()); lines = l }; poll() }
        func edit(_ f: (inout EuclideousOutputMutes) -> Void) { var m = mutes; f(&m); if m != mutes { record(snapshot()); mutes = m }; poll() }
        func sweep(_ w: [OutGridWant]) { var l = lines; live.sweep(&l, w); if l != lines { record(snapshot()); lines = l }; poll() }
        func want(_ t: OutGridTarget) -> OutGridWant? { live.want(t, lines: lines, mutes: mutes, masters: OutGridMasters()) }
        func tap(_ t: OutGridTarget, shown: OutGridWant? = nil) {
            switch t {
            case let .button(p, o): edit(p / 2) { live.tapButton(&$0, part: p, output: o, shown: shown) }
            case let .tile(o): edit { live.tapTile(&$0[o], output: o, shown: shown) }
            case let .cells(o): edit { live.tapCells(&$0[o]) }
            case let .header(l): edit(l) { live.tapHeader(&$0, lane: l, shown: shown) }
            }
        }
        private func restore(_ s: EuclideousUndoSnapshot?) {
            guard let s else { return }
            var l = s.lines; for i in l.indices { l[i].enabled = lines[i].enabled }      // a lane's own PLAY is never undone
            lines = l; mutes = s.outputMutes; live.taps = s.outTaps; poll()
        }
        func undo() { restore(history.undo(current: snapshot())) }
        func redo() { restore(history.redo(current: snapshot())) }
        func land(_ scenes: [PluginState]) {
            var now = snapshot()
            for d in scenes { record(now); now = now.withSceneFields(FourfoldSceneFields(document: d)) }
            live.forgetTaps(); lines = now.lines; mutes = now.outputMutes; poll()
        }
        func load(_ d: PluginState) { record(snapshot()); lines = d.euclideousLinesResolved; mutes = d.euclideousOutputMutesResolved; document += 1; live.tookUp(document: document); poll() }
    }
    private static let targets: [OutGridTarget] = (0..<8).flatMap { p in (0..<4).map { .button(part: p, output: $0) } } + (0..<4).flatMap { [.tile($0), .cells($0), .header($0)] }

    /// Muted, un-muted, undone (muted again): the next tap still puts back what was playing, not everything. By header and by tile, and with another edit, a scene or a preset in between.
    func testUndoneToAMuteATapStillPutsBackWhatWasPlaying() {
        let cells: UInt16 = 0b0111_0111_0111_0111
        func start() -> Page { Page(A.doc(drum: false, { l, _ in l.riffOn = true; l.notesOn = false }, { $0.euclideousOutputMutes = A.cells([0, 0, 0, 0], [0xFFFF, cells, 0xFFFF, 0xFFFF]) })) }
        let other = A.doc(drum: false)
        for (name, between, undos) in [("the un-mute", { p in p.tap(.header(0)); p.tap(.tile(1)) }, 2), ("PLAY STACK and a painted cell", { p in p.edit(0) { $0.notesOn = true }; p.edit { $0[1].cells16 = 1 } }, 2),
                                       ("a scene", { $0.land([other]) }, 1), ("two scenes before the page looked", { $0.land([other, other]) }, 2), ("a preset", { $0.load(other) }, 1)] as [(String, (Page) -> Void, Int)] {
            let p = start(), was = p.lines[0]
            p.tap(.header(0)); p.tap(.tile(1)); XCTAssertTrue(outLaneIsMuted(p.lines[0]) && p.mutes[1].isFullyMuted)
            between(p); for _ in 0..<undos { p.undo() }
            XCTAssertTrue(outLaneIsMuted(p.lines[0]) && p.mutes[1].isFullyMuted, "\(name), undone: muted again")
            p.tap(.header(0)); p.tap(.tile(1)); XCTAssertEqual(p.lines[0], was, "\(name): the riff alone"); XCTAssertEqual(p.mutes[1].cells16, cells, "\(name): the painted pattern")
        }
        // …and what a later document's taps remembered is not used in an earlier one: here both were muted when the session was saved
        let p = Page(A.doc(drum: false, { l, _ in l.riffOn = false; l.notesOn = false }, { $0.euclideousOutputMutes = A.cells([0, 0, 0, 0], [0xFFFF, 0, 0xFFFF, 0xFFFF]) }))
        p.load(A.doc(drum: false, { l, _ in l.riffOn = true; l.notesOn = false }, { $0.euclideousOutputMutes = A.cells([0, 0, 0, 0], [0xFFFF, cells, 0xFFFF, 0xFFFF]) }))
        p.tap(.header(0)); p.tap(.tile(1)); p.undo(); p.undo(); p.undo(); p.tap(.header(0)); p.tap(.tile(1))
        XCTAssertEqual(LanePlayFlags(first: p.lines[0].riffOn, second: p.lines[0].notesOn), .bothOn); XCTAssertEqual(p.mutes[1].cells16, 0xFFFF)
    }
    /// The same, for any road: whenever Undo or Redo comes back to a state, every tap does there exactly what it would have done the first time.
    func testComingBackToAStateATapDoesWhatItDidThere() {
        var rng = GateModesAsSavedTests.SplitMix(0x0A7), back = 0
        for round in 0..<120 {
            func any() -> PluginState { Self.documents[Int(rng.next() % UInt64(Self.documents.count))].1 }
            let p = Page(any()); var node = 0, past: [Int] = [], future: [Int] = [], seen: [Int: (wants: [OutGridWant?], on: [Bool])] = [:], made = 0
            func look() -> (wants: [OutGridWant?], on: [Bool]) { (Self.targets.map { p.want($0) }, p.lines.prefix(4).map { $0.enabledResolved }) }
            seen[0] = look()
            for step in 0..<60 {
                let before = p.recorded, pick = rng.next() % 16, k = Int(rng.next() % 4)
                switch pick {
                case 0..<5: p.tap(.header(k))
                case 5..<8: p.tap(.tile(k))
                case 8: p.tap(.cells(k)); case 9: p.tap(.button(part: k * 2, output: Int(rng.next() % 4)))
                case 10: p.edit(k) { if $0.riffOnResolved { $0.riffOn = false } else { $0.riffOn = true } }
                case 11: p.edit(k) { $0.notesOn = !($0.notesOn ?? true) }
                case 12: if rng.next() % 3 == 0 { rng.next() % 2 == 0 ? p.land([any()]) : p.load(any()) }
                case 13, 14: if let to = past.popLast() { p.undo(); future.append(node); node = to } else { p.undo() }
                default: if let to = future.popLast() { p.redo(); past.append(node); node = to } else { p.redo() }
                }
                if p.recorded > before { for _ in before..<p.recorded { past.append(node); made += 1; node = made }; if past.count > 50 { past.removeFirst(past.count - 50) }; future = [] }
                let now = look()
                guard let was = seen[node] else { seen[node] = now; continue }
                back += 1
                for (i, t) in Self.targets.enumerated() where was.wants[i] != now.wants[i] {
                    if case let .header(l) = t, was.on[l] != now.on[l] { continue }                  // its own PLAY has been started meanwhile, which Undo leaves alone
                    XCTFail("round \(round), step \(step): \(t) would now leave \(String(describing: now.wants[i])), and the first time \(String(describing: was.wants[i]))"); return
                }
            }
        }
        XCTAssertGreaterThan(back, 1500, "states come back to")
    }
    /// A scene lands, or the other hand undoes, under a finger: the lift leaves the button on or off, the output or the lane muted or not, as the grid has shown it since the finger landed, and writes nothing where that is already so.
    func testALiftLeavesWhatTheGridHasShown() {
        let docs = [A.doc(drum: false), A.doc(drum: true), A.doc(drum: false, { l, i in l.riffOn = false; l.notesOn = i > 1; l.riffOutMask = 0b0110; l.notesOutMask = 0 }, { $0.euclideousOutputMutes = A.cells([0, 2, 1, 3], [0xFFFF, 0b0111, 0, 0x0001]) }),
                    A.doc(drum: true, { l, i in l.riffOn = false; l.notesOn = false; l.enabled = i != 2; l.riffOutMask = 0b1111 }, { $0.euclideousOutputMutes = A.cells([1, 1, 1, 1], [0, 0, 0xF0F0, 0]) }),
                    A.doc(drum: false, { l, i in l.enabled = i != 3 }, { $0.euclideousOutputMutes = A.cells([3, 3, 3, 3], [0x0F0F, 0xFFFF, 0x7777, 0]) })]
        var already = 0, written = 0
        for from in docs { for to in docs { for t in Self.targets {
            let p = Page(from); guard let shown = p.want(t) else { continue }
            func on() -> Bool { switch t { case let .button(b, o): return outIsRouted(p.lines[b / 2], part: b, output: o); case let .tile(o), let .cells(o): return p.mutes[o].isFullyMuted; case let .header(l): return outLaneIsMuted(p.lines[l]) } }
            p.land([to]); let lines = p.lines, mutes = p.mutes, steps = p.recorded, was = on()
            p.tap(t, shown: shown)
            if case let .cells(o) = t {      // the painted cells: cleared if there are any still; an output the scene has muted stays muted
                XCTAssertEqual(p.mutes[o].cells16, outIsPainted(mutes[o]) ? 0xFFFF : mutes[o].cells16)
            } else {
                XCTAssertEqual(on(), shown.on, "\(t)"); XCTAssertEqual(p.recorded, steps + (was == shown.on ? 0 : 1), "\(t)")
                if was == shown.on { already += 1; XCTAssertEqual(p.lines, lines); XCTAssertEqual(p.mutes, mutes) } else { written += 1 }
            }
        } } }
        XCTAssertGreaterThan(already, 200); XCTAssertGreaterThan(written, 200)
    }
    /// A tap on a muted lane's header always starts it, whatever is remembered: flags that can't play in the lane as it is now are no use.
    func testAHeaderTapAlwaysStartsAMutedLane() {
        var muted = 0
        for drum in [false, true] { for f in [nil, true, false] as [Bool?] { for s in [nil, true, false] as [Bool?] { for kit in [nil, true, false] as [Bool?] { for lit in [false, true] { for enabled in [nil, false] as [Bool?] {
            var l = drum ? GateModesAsSavedTests.drum() : GateModesAsSavedTests.melodic(); l.riffOn = f; l.notesOn = s; l.swapOn = kit; l.enabled = enabled; if !lit { l.setLitOrder(EuclideousLitOrder()) }
            let was = outLaneIsMuted(l); if was { muted += 1 }
            let memories: [LanePlayFlags?] = [nil] + ([nil, true, false] as [Bool?]).flatMap { a in ([nil, true, false] as [Bool?]).map { LanePlayFlags(first: a, second: $0) } }
            for m in memories { let live = OutGridLive(); live.taps.lanes[0] = m; var x = l; live.tapHeader(&x, lane: 0); XCTAssertEqual(outLaneIsMuted(x), !was, "\(drum) \(String(describing: f)) \(String(describing: s)) \(String(describing: m))") }
        } } } } } }
        XCTAssertGreaterThan(muted, 60)
    }

    // MARK: the fingers (review 2026-12-24)

    private static let pads: [(target: OutGridTarget, frame: CGRect)] = (0..<6).map { (.button(part: $0, output: 0), CGRect(x: CGFloat($0) * 60, y: 0, width: 40, height: 60)) }
    func testFingers() {
        typealias F = OutGridFingers<Int>
        let a = OutGridTarget.button(part: 0, output: 0), b = OutGridTarget.button(part: 1, output: 0), onA = CGPoint(x: 20, y: 30), onB = CGPoint(x: 80, y: 30), off = CGPoint(x: 20, y: 300)
        var f = F()
        XCTAssertEqual(f.began(1, at: onA, on: Self.pads, touching: [1]), [.press(a, true)]); XCTAssertEqual(f.lifted(1, at: CGPoint(x: 46, y: 66), taps: true), [.tap(a), .press(a, false)], "a finger that rolls a little is still inside"); XCTAssertTrue(f.isEmpty)
        // it slides off, and back
        _ = f.began(1, at: onA, on: Self.pads, touching: [1]); XCTAssertEqual(f.moved(1, to: off), [.press(a, false)]); XCTAssertEqual(f.moved(1, to: off), []); XCTAssertEqual(f.moved(1, to: onA), [.press(a, true)]); XCTAssertEqual(f.moved(1, to: off), [.press(a, false)])
        XCTAssertEqual(f.lifted(1, at: off, taps: true), [.press(a, false)], "no tap"); XCTAssertEqual(f.lifted(1, at: onA, taps: true), [], "a lift nobody waits for")
        // the system takes it
        _ = f.began(1, at: onA, on: Self.pads, touching: [1]); XCTAssertEqual(f.lifted(1, at: onA, taps: false), [.press(a, false)])
        // two fingers on two buttons are two taps, and two on one are one
        _ = f.began(1, at: onA, on: Self.pads, touching: [1]); XCTAssertEqual(f.began(2, at: onB, on: Self.pads, touching: [1, 2]), [.press(b, true)]); XCTAssertEqual(f.began(3, at: onA, on: Self.pads, touching: [1, 2, 3]), [])
        XCTAssertEqual(f.lifted(3, at: onA, taps: true), []); XCTAssertEqual(f.lifted(2, at: onB, taps: true), [.tap(b), .press(b, false)]); XCTAssertEqual(f.lifted(1, at: onA, taps: true), [.tap(a), .press(a, false)])
        // one that slid off and stays on the glass doesn't hold the button: the next finger has it, and the first can't come back to it
        _ = f.began(1, at: onA, on: Self.pads, touching: [1]); _ = f.moved(1, to: off)
        XCTAssertEqual(f.began(2, at: onA, on: Self.pads, touching: [1, 2]), [.press(a, true)]); XCTAssertEqual(f.moved(1, to: onA), []); XCTAssertEqual(f.lifted(2, at: onA, taps: true), [.tap(a), .press(a, false)]); XCTAssertEqual(f.lifted(1, at: onA, taps: true), [])
        // a lift that was never reported: the button goes dark as the next finger lands, wherever that is, and works
        _ = f.began(1, at: onA, on: Self.pads, touching: [1]); XCTAssertEqual(f.began(2, at: onB, on: Self.pads, touching: [2]), [.press(a, false), .press(b, true)]); XCTAssertEqual(f.began(3, at: onA, on: Self.pads, touching: [2, 3]), [.press(a, true)])
        f.letGo(); XCTAssertEqual(f.lifted(2, at: onB, taps: true), [], "the page was hidden under it")
        // the same finger's name on another touch
        _ = f.began(1, at: onA, on: Self.pads, touching: [1]); XCTAssertEqual(f.began(1, at: onB, on: Self.pads, touching: [1]), [.press(a, false), .press(b, true)])
    }
    /// Up to five fingers anywhere, some of them lost without a word: a button that isn't lit always answers the next finger, a tap is always the lift of a lit button, and nothing is left lit.
    func testAnyFingersLeaveNothingLitAndNoButtonDeaf() {
        var rng = GateModesAsSavedTests.SplitMix(0xF1), taps = 0, sweeps = 0, lost = 0
        func spot() -> CGPoint { CGPoint(x: Double(rng.next() % 400), y: Double(rng.next() % 120)) }
        for _ in 0..<800 {      // (400 until the sweep: a third of the taps are sweeps now)
            var f = OutGridFingers<Int>(), glass: [Int: CGPoint] = [:], lit = Set<OutGridTarget>(), next = 0
            func hear(_ says: [OutGridFingers<Int>.Says]) {
                for s in says {
                    switch s {
                    case let .press(t, on): if on { XCTAssertTrue(lit.insert(t).inserted, "lit once") } else { lit.remove(t) }
                    case let .tap(t): taps += 1; XCTAssertTrue(lit.contains(t), "what was tapped was lit")
                    case let .take(t, from): XCTAssertTrue(lit.contains(from), "from a lit one"); XCTAssertTrue(lit.insert(t).inserted, "a button is one finger's")
                    case let .swept(all): sweeps += 1; XCTAssertGreaterThan(all.count, 1); XCTAssertEqual(Set(all).count, all.count); XCTAssertTrue(lit.isSuperset(of: all), "what was swept was lit")
                    }
                }
            }
            for _ in 0..<80 {
                let held = glass.keys.sorted(), k = held.isEmpty ? nil : held[Int(rng.next() % UInt64(held.count))]
                switch rng.next() % 8 {
                case 0..<3 where glass.count < 5:
                    let p = spot(), hit = OutGridFingers<Int>.hit(p, Self.pads)?.target; next += 1; glass[next] = p
                    let before = lit; hear(f.began(next, at: p, on: Self.pads, touching: Set(glass.keys)))
                    if let hit { XCTAssertTrue(lit.contains(hit), "it answers") } else { XCTAssertTrue(lit.isSubset(of: before), "nothing there") }
                case 3..<6: if let k { let p = spot(); glass[k] = p; hear(f.moved(k, to: p)) }
                case 6: if let k, let p = glass.removeValue(forKey: k) { hear(f.lifted(k, at: p, taps: true)) }
                default: if let k { glass[k] = nil; lost += 1 }
                }
            }
            for (k, p) in glass { hear(f.lifted(k, at: p, taps: rng.next() % 2 == 0)) }
            hear(f.began(-1, at: CGPoint(x: -50, y: -50), on: Self.pads, touching: [-1])); XCTAssertEqual(lit, []); XCTAssertTrue(f.isEmpty)
        }
        XCTAssertGreaterThan(taps, 500); XCTAssertGreaterThan(sweeps, 500); XCTAssertGreaterThan(lost, 1000)
    }

    // MARK: the sweep (Paul 2027-01-02)

    /// The grid's own 32 buttons, in both layouts' frames.
    private static func grid(_ f: OutGridFrames) -> [(target: OutGridTarget, frame: CGRect)] { (0..<4).flatMap { o in (0..<8).map { (.button(part: $0, output: o), f.button(output: o, lane: $0 / 2, second: $0 % 2 == 1)) } } }
    private static let sweepFrames = [outKeyFrames(panel: CGSize(width: 420, height: 320)), outGridFrames(panel: CGSize(width: 420, height: 320))]
    private static func b(_ p: Int, _ o: Int) -> OutGridTarget { .button(part: p, output: o) }

    /// From every button to every other: along its row or its column all the buttons between come along, nearest first, by a slow finger and by one that jumps; anywhere else nothing does, and the lift is no tap.
    func testASweepTakesItsRowOrItsColumnAndNothingElse() {
        for f in Self.sweepFrames { let pads = Self.grid(f); func mid(_ t: OutGridTarget) -> CGPoint { let r = pads.first { $0.target == t }!.frame; return CGPoint(x: r.midX, y: r.midY) }
            for p0 in 0..<8 { for o0 in 0..<4 { for p1 in 0..<8 { for o1 in 0..<4 where (p0, o0) != (p1, o1) { for steps in [1, 2, 40] {
                let from = Self.b(p0, o0), a = mid(from), z = mid(Self.b(p1, o1)), slant = Double(atan2(abs(z.y - a.y), abs(z.x - a.x))) * 180 / .pi; if abs(slant - 30) < 0.1 || abs(slant - 60) < 0.1 { continue }
                var g = OutGridFingers<Int>(), says = g.began(1, at: a, on: pads, touching: [1])
                for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); says += g.moved(1, to: CGPoint(x: a.x + (z.x - a.x) * k, y: a.y + (z.y - a.y) * k)) }
                says += g.lifted(1, at: z, taps: true)
                // within 30 degrees of a row or a column it is that one, as far as the finger went along it; between the two it is nothing
                let others = slant < 30 ? stride(from: p0, through: p1, by: p1 > p0 ? 1 : -1).dropFirst().map { Self.b($0, o0) } : slant > 60 ? stride(from: o0, through: o1, by: o1 > o0 ? 1 : -1).dropFirst().map { Self.b(p0, $0) } : []
                XCTAssertEqual(Self.writes(says), others.isEmpty ? [] : others.map { .take($0, from: from) } + [.swept([from] + others)], "\(from) to \(p1), \(o1), \(steps)")
                if p0 == p1 || o0 == o1 { XCTAssertEqual(says, [.press(from, true)] + others.map { .take($0, from: from) } + [.swept([from] + others)] + ([from] + others).map { .press($0, false) }) }
                XCTAssertTrue(g.isEmpty)
            } } } } }
        }
    }
    private static func writes(_ s: [OutGridFingers<Int>.Says]) -> [OutGridFingers<Int>.Says] { s.filter { if case .press = $0 { return false }; return true } }
    /// The gap between two buttons is theirs, half each; a tile, a header or a letter keeps its own frame and nothing more, and outside the grid is nothing.
    func testTheGapBetweenTwoButtonsIsTheirs() {
        for f in Self.sweepFrames { let pads = Self.grid(f), a = f.button(output: 1, lane: 1, second: false), b = f.button(output: 1, lane: 1, second: true), c = f.button(output: 2, lane: 1, second: false)
            XCTAssertLessThanOrEqual(b.minX - a.maxX, 4, "wider, and the middle of it would be nobody's"); XCTAssertLessThanOrEqual(c.minY - a.maxY, 4)
            for k in stride(from: a.midX, through: b.midX, by: 0.25) { let t = OutGridFingers<Int>.hit(CGPoint(x: k, y: a.midY), pads)?.target; XCTAssertTrue(t == Self.b(2, 1) || t == Self.b(3, 1), "at \(k)"); if a.minX...a.maxX ~= k { XCTAssertEqual(t, Self.b(2, 1)) } }
            for k in stride(from: a.midY, through: c.midY, by: 0.25) { XCTAssertNotNil(OutGridFingers<Int>.hit(CGPoint(x: a.midX, y: k), pads), "at \(k)") }
        }
        let tile = [(target: OutGridTarget.tile(0), frame: CGRect(x: 10, y: 10, width: 40, height: 40))]; XCTAssertNil(OutGridFingers<Int>.hit(CGPoint(x: 51, y: 20), tile)); XCTAssertNotNil(OutGridFingers<Int>.hit(CGPoint(x: 49, y: 20), tile))
    }
    /// Real fingers: they land anywhere on a button or in the narrow gap beside it, lean up to 28 degrees, and are reported 60 times a second however fast they go. (Review of 2027-01-02: one in four fast ones did nothing, and slow ones took the button beside.)
    func testAFastOrLeaningFingerSweepsItsLine() {
        var rng = SeededRNG(seed: 20270102)
        for f in Self.sweepFrames { let pads = Self.grid(f); for _ in 0..<1500 {
            let p0 = Int.random(in: 0..<8, using: &rng), o0 = Int.random(in: 0..<4, using: &rng), from = Self.b(p0, o0), r = pads.first { $0.target == from }!.frame.insetBy(dx: -1, dy: -1), row = Bool.random(using: &rng)
            let a = CGPoint(x: .random(in: r.minX...r.maxX, using: &rng), y: .random(in: r.minY...r.maxY, using: &rng)), lean = Double.random(in: -28...28, using: &rng) * .pi / 180, back = Bool.random(using: &rng) ? -1.0 : 1.0
            let step = Double.random(in: 300...2500, using: &rng) / 60, far = Double.random(in: 30...260, using: &rng), ways = (cos(lean) * back, sin(lean)), d = row ? ways : (ways.1, ways.0)
            guard OutGridFingers<Int>.hit(a, pads)?.target == from else { continue }      // (a gap of two points: the button beside has that side of it)
            var g = OutGridFingers<Int>(), says = g.began(1, at: a, on: pads, touching: [1]), went = 0.0, z = a
            while went < far { went = min(far, went + step); z = CGPoint(x: a.x + d.0 * went, y: a.y + d.1 * went); says += g.moved(1, to: z) }
            says += g.lifted(1, at: z, taps: true)
            let own = pads.first { $0.target == from }!.frame, line = pads.filter { if case let .button(p, o) = $0.target { return row ? o == o0 && p != p0 : p == p0 && o != o0 }; return false }
            let others = line.filter { row ? (d.0 > 0 ? $0.frame.minX > own.minX && $0.frame.minX <= z.x : $0.frame.maxX < own.maxX && $0.frame.maxX >= z.x) : (d.1 > 0 ? $0.frame.minY > own.minY && $0.frame.minY <= z.y : $0.frame.maxY < own.maxY && $0.frame.maxY >= z.y) }.map { $0.target }
            guard case let .swept(all)? = Self.writes(says).last else { let still = own.insetBy(dx: -10, dy: -10).contains(z); XCTAssertTrue(others.isEmpty || still, "\(from) at \(a) to \(z): nothing, and it passed \(others)"); continue }
            XCTAssertEqual(all.first, from); XCTAssertEqual(all.count, others.count + 1); XCTAssertEqual(Set(all.dropFirst().map { "\($0)" }), Set(others.map { "\($0)" }), "\(from) at \(a) to \(z)")
        } }
    }
    /// The first button reached chooses the line; after that the finger may wander, turn back and go past the other side. What it passed stays. Off the grid it still holds; taken by the system it writes nothing.
    func testASweepKeepsToItsLine() {
        let pads = Self.grid(Self.sweepFrames[0]); func mid(_ p: Int, _ o: Int) -> CGPoint { let r = pads.first { $0.target == Self.b(p, o) }!.frame; return CGPoint(x: r.midX, y: r.midY) }
        typealias B = OutGridFingers<Int>.Says
        var g = OutGridFingers<Int>(); let a = Self.b(3, 1)
        _ = g.began(1, at: mid(3, 1), on: pads, touching: [1])
        XCTAssertEqual(g.moved(1, to: mid(4, 1)), [.take(Self.b(4, 1), from: a)])
        XCTAssertEqual(g.moved(1, to: mid(4, 3)), [], "down the other way: the row has it"); XCTAssertEqual(g.moved(1, to: mid(5, 3)), [.take(Self.b(5, 1), from: a)], "…and goes on under a finger that wandered")
        XCTAssertEqual(g.moved(1, to: mid(3, 1)), [], "back: what it passed stays"); XCTAssertEqual(g.moved(1, to: mid(2, 1)), [.take(Self.b(2, 1), from: a)], "and out on the other side")
        let all = [a, Self.b(4, 1), Self.b(5, 1), Self.b(2, 1)]
        XCTAssertEqual(g.lifted(1, at: CGPoint(x: mid(2, 1).x, y: -500), taps: true), [.swept(all)] + all.map { B.press($0, false) })
        // the system takes it: everything goes back, nothing is written
        _ = g.began(1, at: mid(0, 0), on: pads, touching: [1]); _ = g.moved(1, to: mid(0, 2))
        XCTAssertEqual(g.lifted(1, at: mid(0, 3), taps: false), [.press(Self.b(0, 0), false), .press(Self.b(0, 1), false), .press(Self.b(0, 2), false)]); XCTAssertTrue(g.isEmpty)
        // a little roll is still a tap; off the top of the grid is nothing; slid off at a slant and back onto the row, it sweeps
        let r = pads.first { $0.target == Self.b(1, 0) }!.frame
        _ = g.began(1, at: mid(1, 0), on: pads, touching: [1]); XCTAssertEqual(g.moved(1, to: CGPoint(x: r.maxX + 9, y: r.midY)), []); XCTAssertEqual(g.lifted(1, at: CGPoint(x: r.maxX + 9, y: r.midY), taps: true), [.tap(Self.b(1, 0)), .press(Self.b(1, 0), false)])
        _ = g.began(1, at: mid(1, 0), on: pads, touching: [1]); XCTAssertEqual(g.moved(1, to: CGPoint(x: r.midX, y: r.minY - 60)), [.press(Self.b(1, 0), false)]); XCTAssertEqual(g.lifted(1, at: CGPoint(x: r.midX, y: r.minY - 60), taps: true), [.press(Self.b(1, 0), false)])
        _ = g.began(1, at: mid(1, 0), on: pads, touching: [1]); XCTAssertEqual(g.moved(1, to: mid(3, 2)), [.press(Self.b(1, 0), false)])
        XCTAssertEqual(g.moved(1, to: mid(2, 0)), [.press(Self.b(1, 0), true), .take(Self.b(2, 0), from: Self.b(1, 0))])
        g.letGo(); XCTAssertEqual(g.lifted(1, at: mid(2, 0), taps: true), [], "the page was hidden under it")
    }
    /// Two fingers at once: neither takes a button the other holds, a finger that lands on a swept button does nothing, and one whose lift was lost gives all of its buttons back.
    func testASweepLeavesAnotherFingersButtonsAlone() {
        let pads = Self.grid(Self.sweepFrames[0]); func mid(_ p: Int, _ o: Int) -> CGPoint { let r = pads.first { $0.target == Self.b(p, o) }!.frame; return CGPoint(x: r.midX, y: r.midY) }
        var g = OutGridFingers<Int>(); let a = Self.b(0, 0), c = Self.b(2, 0)
        _ = g.began(1, at: mid(0, 0), on: pads, touching: [1]); _ = g.began(2, at: mid(2, 0), on: pads, touching: [1, 2])
        XCTAssertEqual(g.moved(1, to: mid(3, 0)), [.take(Self.b(1, 0), from: a), .take(Self.b(3, 0), from: a)], "past the button under the other finger")
        XCTAssertEqual(g.began(3, at: mid(1, 0), on: pads, touching: [1, 2, 3]), []); XCTAssertEqual(g.lifted(3, at: mid(1, 0), taps: true), [])
        XCTAssertEqual(g.moved(2, to: mid(2, 1)), [.take(Self.b(2, 1), from: c)], "the other sweeps its column at the same time")
        XCTAssertEqual(g.lifted(2, at: mid(2, 1), taps: true), [.swept([c, Self.b(2, 1)]), .press(c, false), .press(Self.b(2, 1), false)])
        XCTAssertEqual(g.moved(1, to: mid(4, 0)), [.take(Self.b(4, 0), from: a)], "what the other finger did with its button stands, when it has gone too (review of 2027-01-02)")
        XCTAssertEqual(g.began(4, at: mid(7, 3), on: pads, touching: [4]), [.press(a, false), .press(Self.b(1, 0), false), .press(Self.b(3, 0), false), .press(Self.b(4, 0), false), .press(Self.b(7, 3), true)], "finger 1's lift was never reported")
        // a finger that rests on the next button, with the other one over it: its tap isn't undone by the lift beside it
        g = OutGridFingers<Int>(); _ = g.began(1, at: mid(0, 0), on: pads, touching: [1]); _ = g.began(2, at: mid(1, 0), on: pads, touching: [1, 2]); XCTAssertEqual(g.moved(1, to: mid(1, 0)), [.press(a, false)])
        XCTAssertEqual(g.lifted(2, at: mid(1, 0), taps: true).first, .tap(Self.b(1, 0))); XCTAssertEqual(Self.writes(g.lifted(1, at: mid(1, 0), taps: true)), [])
    }
    /// What the grid shows under a sweep is what its lift writes: every button on, or off, as the first one went, whatever it was before; one undo step for all of it, and none of it touches another button.
    func testASweepSetsEveryButtonToWhatTheFirstBecame() {
        for d in Self.documents.map({ $0.1 }) { for line in 0..<12 {
            let all: [OutGridTarget] = line < 4 ? (0..<8).map { Self.b($0, line) } : (0..<4).map { Self.b(line - 4, $0) }
            for targets in [all, Array(all.reversed())] {
                let p = Page(d), before = p.lines, steps = p.recorded
                guard let first = p.want(targets[0]) else { XCTFail(); return }
                let wants = targets.compactMap { $0 == targets[0] ? first : first.carried(to: $0) }; XCTAssertEqual(wants.count, targets.count)
                p.sweep(wants); XCTAssertEqual(p.recorded, steps + 1, "one undo step")
                for q in 0..<8 { for o in 0..<4 { XCTAssertEqual(outIsRouted(p.lines[q / 2], part: q, output: o), targets.contains(Self.b(q, o)) ? first.on : outIsRouted(before[q / 2], part: q, output: o), "\(line): \(q), \(o)") } }
                let after = p.lines; p.sweep(wants); XCTAssertEqual(p.lines, after); XCTAssertEqual(p.recorded, steps + 1, "values, not toggles")
                p.undo(); XCTAssertEqual(p.lines, before)
            }
        } }
        XCTAssertNil(OutGridWant.route(part: 0, output: 0, on: true).carried(to: .tile(1))); XCTAssertNil(OutGridWant.soloClear.carried(to: Self.b(0, 0)))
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
        XCTAssertEqual(kind(2, 0), .cannotSound); XCTAssertEqual(kind(3, 0), .routed); XCTAssertEqual(kind(4, 0), .cannotSound); XCTAssertEqual(kind(5, 0), .cannotSound); XCTAssertEqual(kind(7, 0), .routed, "a stack with no note lit is lit, with no ranks: only a mute darkens (Paul 2026-12-30; until then it read off, as its PLAY button does)")
        XCTAssertEqual(kind(0, 0, OutGridMasters(riff: false)), .cannotSound); XCTAssertEqual(kind(1, 0, OutGridMasters(riff: false)), .routed); XCTAssertEqual(kind(1, 0, OutGridMasters(stack: false)), .cannotSound); XCTAssertEqual(kind(0, 0, OutGridMasters(drum: false, kit: false)), .routed, "the drum masters are the drum lanes'")
        lines = (0..<4).map { _ in GateModesAsSavedTests.drum { $0.riffOutMask = 1; $0.notesOutMask = 1 } }
        XCTAssertEqual(kind(0, 0), .routed); XCTAssertEqual(kind(1, 0), .routed); XCTAssertEqual(kind(0, 0, OutGridMasters(drum: false)), .cannotSound); XCTAssertEqual(kind(1, 0, OutGridMasters(kit: false)), .cannotSound); XCTAssertEqual(kind(0, 0, OutGridMasters(riff: false, stack: false)), .routed)
        lines[0].swapOn = false; XCTAssertEqual(kind(1, 0), .routed, "no second drum: the drum session's empty half, lit with no ranks (Paul 2026-12-30; my reading of his empty stack for a kit)")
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
        for t in [OutGridStyle.label, OutGridStyle.labelCannotSound, OutGridStyle.heldBack, OutGridStyle.mutedNumber] { XCTAssertLessThan(t.light & 0xFF, 0x80) }
    }
}

private extension OutGridModel {
    /// A button's brightest bar.
    func light(part: Int, output: Int, at t: Double) -> Double { notes[Self.button(part: part, output: output)].reduce(0) { $1.silenced ? $0 : max($0, $1.light(at: t)) } }
}
