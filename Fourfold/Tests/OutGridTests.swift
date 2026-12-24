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
}
