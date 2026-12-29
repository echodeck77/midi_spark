//  PoolOutputsTests.swift — POOL OUTPUTS ferry (Paul 2026-12-09) §5 tests 1–3 and 6: the MELODIC POOL card's RIFF and STACK rows (A–D tokens + OCT,
//  copying the RIFF tab's bottom row as built), the one write every surface shares, OCT timing on the real Router, and the unchanged surfaces.

import XCTest

private final class POEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1)) }
    var ons: [Ev] { events.filter { $0.status == 0x90 && true } }
}

final class PoolOutputsTests: XCTestCase {

    // 1. Card: MELODIC POOL reads POOL, SOURCES, MIDI, RIFF, STACK (no DELAY CHORD / APPLY TO ALL); every frame inside the card at both references and every device layout; nothing clipped.
    func testCardRowsAndFramesEverywhere() throws {
        for (name, w, h) in DrumKitTabCardTests.cardAreas() {
            let L = euclideousInputsTabLayout(contentAreaH: h)
            let rows = L.rowFrames(width: w)
            XCTAssertEqual(rows.count, 5, name)
            let riff = euclideousPoolOutRowLayout(width: w, height: L.riffH), stack = euclideousPoolOutRowLayout(width: w, height: L.stackH)
            print(String(format: "POOL OUTPUTS CARD %@ (%.2f × %.2f): ", name, w, h)
                  + "POOL \(rows[0]) SOURCES \(rows[1]) MIDI \(rows[2]) RIFF \(rows[3]) STACK \(rows[4]) gap \(L.gap) fits \(L.fits) spare \(h - rows[4].maxY) · "
                  + "row: label \(riff.label) tokens \(riff.tokens) disc \(riff.disc) OCT key \(riff.octLabel) boxes \(riff.boxes) box \(riff.boxW) shrinks \(riff.shrinks)")
            XCTAssertTrue(L.fits, "\(name): the five rows fit (no scroll)")
            let card = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: -0.01, dy: -0.01)
            for r in rows { XCTAssertTrue(card.contains(r), "\(name): \(r) inside the card") }
            for a in 0..<4 { XCTAssertGreaterThanOrEqual(rows[a + 1].minY - rows[a].maxY, EuclideousPoolTabMetrics.minGap - 0.01, "\(name): rows \(a), \(a + 1) apart") }
            XCTAssertEqual(rows[3].height, 44); XCTAssertEqual(rows[4].height, 44, "§1.4 never under 44")
            for R in [riff, stack] {
                let row = CGRect(x: 0, y: 0, width: w, height: 44).insetBy(dx: -0.01, dy: -0.01)
                for f in [R.label, R.tokens, R.octLabel, R.boxes, R.octave] { XCTAssertTrue(row.contains(f), "\(name): \(f) inside the row") }
                XCTAssertEqual(R.tokens.minX, EuclideousPoolTabMetrics.labelColumn, "tokens lead the content area")
                XCTAssertLessThanOrEqual(R.tokens.maxX + EuclideousPoolOutRowMetrics.sep, R.octLabel.minX + 0.01, "\(name): tokens never touch OCT")
                XCTAssertEqual(R.boxes.maxX, w, accuracy: 0.01, "OCT trailing-aligned to the content's edge")
                XCTAssertEqual(R.tokens.midY, 22, accuracy: 1, "tokens vertically centred")
                XCTAssertGreaterThanOrEqual(R.boxW, EuclideousPoolOutRowMetrics.boxMin, "\(name): §1.5 boxes never under 24")
                XCTAssertFalse(R.shrinks.contains { $0.hasPrefix("boxes below") }, name)
                // nothing clipped: "STACK" (10 pt mono) in the 50 label column, "OCT" (10 pt) in its 20 key column, "+2" (9 pt heavy, the boxes' font at ≥ 28 tall) in a box
                XCTAssertLessThanOrEqual(5 * 0.6 * 10, R.label.width); XCTAssertLessThanOrEqual(3 * 0.6 * 10, R.octLabel.width + 0.01); XCTAssertLessThan(2 * 0.6 * 9 + 4, R.boxW)
            }
        }
        // at the two references the row is the RIFF tab's as built: 28 pt discs 4 apart and 30 pt boxes, no shrink
        for w in [360.67, 367.0] {
            let R = euclideousPoolOutRowLayout(width: CGFloat(w), height: 44)
            XCTAssertEqual(R.disc, 28); XCTAssertEqual(R.discGap, 4); XCTAssertEqual(R.boxW, 30); XCTAssertTrue(R.shrinks.isEmpty)
        }
        // §1.5 on a narrow row: the discs give way first, then the boxes
        let narrow = euclideousPoolOutRowLayout(width: 344, height: 44)   // content 294: 26 pt discs keep 30 pt boxes
        XCTAssertEqual(narrow.disc, 26); XCTAssertEqual(narrow.boxW, 30)
        let narrower = euclideousPoolOutRowLayout(width: 300, height: 44)  // content 250: discs at their 22 floor, then the boxes give way (24)
        XCTAssertEqual(narrower.disc, 22); XCTAssertEqual(narrower.boxW, 24)
        // the view: RIFF then STACK after MIDI; no DELAY CHORD row, no APPLY TO ALL
        let page = try DrumKitTabCardTests.pageSource()
        let body = try XCTUnwrap(page.range(of: "case .melodic:\n                poolSourcesRow").map { String(page[$0.lowerBound...].prefix(900)) })
        let order = ["poolSourcesRow(", "inputsMidiRow(", "notes: false", "notes: true"].map { body.range(of: $0)?.lowerBound }
        XCTAssertFalse(order.contains(nil)); XCTAssertEqual(order.compactMap { $0 }, order.compactMap { $0 }.sorted())
        XCTAssertFalse(body.contains("listenCanonRow("), "no DELAY CHORD row"); XCTAssertFalse(page.contains("inputsApplyAllButton("))
    }

    // 2. Sync: one write for every surface — the POOL row, the RIFF tab, the STACK tab and MIX all toggle through `euclideousPartOutToggle` (one undo step each, `editStep(idx, true)`)
    //    and the tabs + POOL row write OCT through `euclideousPartOctWrite`; every surface reads the same four fields.
    func testOneValueManyPlaces() throws {
        // the shared toggle is exactly the old per-surface closure, for every mask / output / lane / mode
        for lane in 0..<4 { for drum in [false, true] { for notes in [false, true] { for start in [nil] + (0...15).map { UInt8($0) } { for o in 0..<4 {
            var l = EuclidLine(); if drum { l.laneMode = .drum }
            if notes { l.notesOutMask = start } else { l.riffOutMask = start }
            var old = l
            let own = old.outMaskDefault(lane: lane)
            if notes { let m = euclideousJackToggle(mask: old.notesOutMaskResolved(lane: lane), output: o); old.notesOutMask = m == own ? nil : m }
            else { let m = euclideousJackToggle(mask: old.riffOutMaskResolved(lane: lane), output: o); old.riffOutMask = m == own ? nil : m }
            euclideousPartOutToggle(&l, lane: lane, notes: notes, output: o)
            XCTAssertEqual(l, old)
        } } } } }
        // a POOL-row tap shows on the tab's mask (the resolved value every surface draws), tapping back leaves the document as it was; all-off is allowed (as built)
        var l = EuclidLine()
        euclideousPartOutToggle(&l, lane: 1, notes: false, output: 2)
        XCTAssertEqual(l.riffOutMaskResolved(lane: 1), 0b0110); XCTAssertEqual(l.notesOutMaskResolved(lane: 1), 0b0010, "STACK untouched")
        euclideousPartOutToggle(&l, lane: 1, notes: false, output: 2); XCTAssertNil(l.riffOutMask, "own output ⇒ nil again")
        euclideousPartOutToggle(&l, lane: 1, notes: true, output: 1); XCTAssertEqual(l.notesOutMask, 0, "all off stored as 0 (silent), as built")
        // OCT: riff octave / the stack's `octave`, 0 ⇒ nil; the boxes show the stack's legacy ±3 clamped
        euclideousPartOctWrite(&l, notes: false, octave: 2); XCTAssertEqual(l.riffOctave, 2); XCTAssertEqual(euclideousPartOctShown(l, notes: false), 2)
        euclideousPartOctWrite(&l, notes: true, octave: -1); XCTAssertEqual(l.octave, -1); XCTAssertEqual(euclideousPartOctShown(l, notes: true), -1)
        euclideousPartOctWrite(&l, notes: false, octave: 0); XCTAssertNil(l.riffOctave)
        l.octave = 3; XCTAssertEqual(euclideousPartOctShown(l, notes: true), 2)
        // MIX's OCT write lands in the same two fields (it stores 0 as 0 — unchanged, §3.2)
        var m = EuclidLine(); euclideousMixSliderWrite(&m, kind: .octave, notes: false, value: 1); XCTAssertEqual(euclideousPartOctShown(m, notes: false), 1)
        // every surface goes through the one write, one undo step per tap
        let page = try DrumKitTabCardTests.pageSource()
        XCTAssertEqual(page.components(separatedBy: "euclideousPartOutToggle(&").count - 1, 5, "POOL row, RIFF tab, STACK tab, MIX v2, and Mini Melodic's EUCLID tab (MINI MELODIC 2 §7.7: the same write, one undo step a tap)")
        XCTAssertTrue(page.contains("editStep(p / 2, true) { outLive.tapButton(&$0, part: p, output: o"), "OUT: one undo step too, and its write is the same one (`OutGridTests.testATapWritesTheFieldTheLaneTabWrites`)")
        // (the DRUM card's outputs row and the retired card-back MIX keep their own identical copies — DRUM mode is out of scope, §3.1)
        let row = try XCTUnwrap(page.range(of: "private func poolOutRow(").map { String(page[$0.lowerBound...].prefix(2600)) })
        XCTAssertTrue(row.contains("editStep(idx, true) { euclideousPartOutToggle(&$0"), "one undo step per token tap")
        XCTAssertTrue(row.contains("partOctaveBoxes(") && row.contains("euclideousPartOctWrite(&l"), "the built OCT view (editOctave: one undo step per tap or drag)")
    }

    // 3. OCT timing: a riff-octave change mid-note takes effect from the next note-on; the sounding note ends at its own pitch (no stuck notes).
    func testOctaveChangeTakesEffectFromTheNextNoteOn() {
        func doc(_ oct: Int?) -> PluginState {
            var l = EuclidLine(target: 0, pulses: 4, steps: 4)
            l.gate = 0.9; l.velocityAbsolute = 90; l.rate = .r1_4; l.useRiff = true; l.riffOn = true; l.sourceMode = .midi; l.notesOn = false; l.riffOctave = oct
            l.riffGateShort = .s4; l.riffGateLong = .s4   // GATE TAB: a quarter note, so the note struck on beat 2 is still sounding when the change lands at 2.5
            var c = Machine(machineID: "gold", type: .euclid)
            c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 1, 1, 1, 1, 1, 1, 1])
            c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
            var sc = SceneState.empty(); sc.stepRate = .r1_8
            sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
            var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
            var cs = MachineParams(); cs.chordsDegrees = [0, 0, 0, 0]; cs.chordsSteps = 4; cs.chordsRate = .r1_1
            st.euclideousChordSets = [cs, MachineParams(), MachineParams(), MachineParams()]
            st.euclideousSourcePlan = SourcePlan(midiOn: false, chordsOn: true, pickOn: false, keyOn: false, midiMode: .add, pickNotes: [])
            return st
        }
        let a = SnapshotBuilder.build(from: doc(nil)), b = SnapshotBuilder.build(from: doc(1))
        let e = POEmitter(), router = Router(); var diag = KernelDiag()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 256
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < 4 {
            let box = beatNow() < 2.5 ? a : b   // the change lands half-way through the note struck on beat 2
            router.process(box: box, pool: NotePool(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: b, pool: NotePool(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        let lane = e.events.filter { $0.cable == 1 }
        let ons = lane.filter { $0.status == 0x90 }
        XCTAssertGreaterThanOrEqual(ons.count, 4)
        let beat: Int64 = 24_000
        let before = ons.filter { $0.sample < 5 * beat / 2 }, after = ons.filter { $0.sample >= 5 * beat / 2 }
        XCTAssertFalse(before.isEmpty); XCTAssertFalse(after.isEmpty)
        XCTAssertEqual(Set(before.map { $0.note }).count, 1); XCTAssertEqual(Set(after.map { $0.note }).count, 1)
        XCTAssertEqual(Int(after[0].note) - Int(before[0].note), 12, "the next note-on is an octave up")
        // the note sounding at the change ends at ITS pitch, after the change (not cut, not re-pitched)
        let held = before.last!
        let off = lane.first { $0.status == 0x80 && $0.note == held.note && $0.sample > held.sample }
        XCTAssertNotNil(off); XCTAssertGreaterThan(off!.sample, 5 * beat / 2, "it rang through the change")
        for n in Set(lane.map { $0.note }) { XCTAssertEqual(lane.filter { $0.status == 0x90 && $0.note == n }.count, lane.filter { $0.status == 0x80 && $0.note == n }.count, "no stuck note \(n)") }
    }

    // 6. Unchanged: DRUM mode's card (DrumKitTabCardTests, untouched), the RIFF tab's output row, the STACK tab's emit row and MIX's output tiles — pinned at the references as captured before.
    func testTheOtherSurfacesAreUnchanged() throws {
        for (w, h) in [(360.67, 233.0), (367.0, 233.67)] {
            let r = euclideousRiffTabLayout(contentAreaH: CGFloat(h), fullWidth: CGFloat(w))
            XCTAssertEqual(r.outputRowHeight, 38); XCTAssertEqual(r.bandHeight, 49); XCTAssertEqual(r.rowGap, 6)
            let p = euclideousPlayAsRowsLayout(contentAreaH: CGFloat(h), fullWidth: CGFloat(w))
            XCTAssertEqual(p.emitRow.minY, 198, accuracy: 0.01); XCTAssertEqual(p.emitRow.height, 28, accuracy: 0.01)
        }
        let page = try DrumKitTabCardTests.pageSource()
        XCTAssertTrue(page.contains("partOutputToggles(idx, accent: accent, mask: line.riffOutMaskResolved(lane: idx), label: \"Riff output\")"), "RIFF tab tokens as built")
        XCTAssertTrue(page.contains("partOutputToggles(idx, accent: accent, mask: line.notesOutMaskResolved(lane: idx), label: \"Notes output\")"), "STACK tab tokens as built")
        XCTAssertTrue(page.contains("label: \"Riff octave\", keySize: 10, keyTracking: 0, keyLabelW: 20, keyGap: 4"), "RIFF tab OCT as built")
        XCTAssertTrue(page.contains("return AnyView(drumKitCard(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth))"), "DRUM lanes keep the KIT card")
    }
}
