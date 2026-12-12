//  FillPoolTests.swift — FILL POOL ferry (Paul 2026-12-12, `Docs/ferry-fill-pool.md`) §7: the model (§1) and the pure pick / row / template
//  functions (§2, `// MARK: - FILL POOL` in Derivations.swift). Tests 1–3, 5 and 11; the engine's are in FillPoolRouterTests, the tab's and
//  the pop-up's in FillPoolTabTests. Pure, Foundation-only (macOS test target).

import XCTest

final class FillPoolTests: XCTestCase {
    /// FILL POOL FOLLOWS THE KIT (2026-12-12): the default kit (lane 1, no template) these tests read the pool against, and the
    /// ferry\'s canvas pool, set BY HAND on the test lanes so the fill mechanics below keep their 50 48 45 41.
    private let K = euclideousDrumPoolDefault(lane: 0)
    private static let canvasPool: [UInt8] = [50, 48, 45, 41]

    private func drumLines(_ n: Int = 4) -> [EuclidLine] {
        (0..<n).map { _ in var l = EuclidLine(); l.laneMode = .drum; l.ensureKitWalk(); l.fillPool = Self.canvasPool; return l }
    }
    private func decode(_ json: String) throws -> EuclidLine { try JSONDecoder().decode(EuclidLine.self, from: Data(json.utf8)) }

    // §7 test 1 — defaults: a new DRUM lane, a new session and an old session all read the kit's lowest four notes (FILL POOL FOLLOWS THE KIT,
    // Paul 2026-12-12: 36 37 38 39 on the default kit; it was a fixed 50 48 45 41), all lit, KIT × 4, LAND 49 KIT.
    func testDefaults() throws {
        func assertDefaults(_ l: EuclidLine, _ what: String) {
            XCTAssertEqual(l.fillPoolResolved(kit: K), [36, 37, 38, 39], what); XCTAssertTrue(l.fillPoolFollowsKit, what)
            XCTAssertEqual(l.fillPoolSourceResolved, [.kit, .kit, .kit, .kit], what)
            XCTAssertEqual(l.fillPoolLitResolved, [true, true, true, true], what)
            XCTAssertEqual(l.fillPoolLitBits, 0x0F, what); XCTAssertEqual(l.fillPoolKitBits, 0x0F, what)
            XCTAssertEqual(l.fillLandNoteResolved, 49, what); XCTAssertEqual(l.fillLandSourceResolved, .kit, what)
        }
        var fresh = drumLines()[0]; fresh.fillPool = nil
        assertDefaults(fresh, "a new DRUM lane")
        for l in PluginState.makeInit().euclideousLinesResolved { assertDefaults(l, "a new session") }
        assertDefaults(try decode(#"{}"#), "a bare lane")
        // an old DRUM session: FILL · DRUMS' fields decode and are kept, and the pool reads its defaults (no migration, §0.2 / §1.2)
        let old = try decode(#"{"laneMode":"drum","fillDrums":1,"fillDrumOrder":"run","fillThird":51,"fillLand":true}"#)
        assertDefaults(old, "an old DRUM session")
        XCTAssertEqual(old.fillDrumsResolved, [.main]); XCTAssertEqual(old.fillThirdResolved, 51, "the old fields stay stored and decodable")
        XCTAssertTrue(old.fillLandResolved, "LAND's on/off stays the built field")
        for p in EuclideousPresets.all { for l in p.make().euclideousLinesResolved { assertDefaults(l, "preset \(p.name)") } }
    }

    // §1.2 — the fields round-trip; an all-false fillPoolLit decodes as all true; short or garbled arrays fall back per entry / whole.
    func testDecodeAndNeverAllFalse() throws {
        var l = drumLines()[0]
        l.fillPool = [60, 61, 62, 63]; l.fillPoolSource = [.drum, .kit, .drum, .kit]; l.fillPoolLit = [true, false, false, true]
        l.fillLandNote = 57; l.fillLandSource = .drum
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        XCTAssertEqual(back, l)
        XCTAssertEqual(back.fillPoolResolved(kit: K), [60, 61, 62, 63]); XCTAssertEqual(back.fillPoolSourceResolved, [.drum, .kit, .drum, .kit])
        XCTAssertEqual(back.fillPoolLitResolved, [true, false, false, true]); XCTAssertEqual(back.fillPoolLitBits, 0b1001); XCTAssertEqual(back.fillPoolKitBits, 0b1010)
        XCTAssertEqual(back.fillLandNoteResolved, 57); XCTAssertEqual(back.fillLandSourceResolved, .drum)
        let dark = try decode(#"{"fillPoolLit":[false,false,false,false]}"#)
        XCTAssertEqual(dark.fillPoolLitResolved, [true, true, true, true], "§1.2: all false decodes as all true")
        XCTAssertEqual(dark.fillPoolLitBits, 0x0F)
        let short = try decode(#"{"fillPool":[72,200],"fillPoolLit":[false],"fillPoolSource":["drum"]}"#)
        XCTAssertEqual(short.fillPoolResolved(kit: K), [72, 127, 38, 39], "a note clamps to 127; missing entries read what the kit gives that slot")
        XCTAssertEqual(short.fillPoolLitResolved, [false, true, true, true]); XCTAssertEqual(short.fillPoolSourceResolved, [.drum, .kit, .kit, .kit])
        XCTAssertEqual(try decode(#"{"fillPoolSource":["bogus"],"fillLandSource":"bogus"}"#).fillPoolSourceResolved, [.kit, .kit, .kit, .kit], "garbled ⇒ the default")
    }

    // §1.4 — neutral on a DRUM lane is ORDER GAPS + HITS KEEP with V2's other neutral values and LAND off; the pool isn't part of it.
    func testDrumNeutral() {
        var l = drumLines()[0]
        l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 8); l.fillHits = .keep; l.fillDrumOrder = .gaps
        XCTAssertTrue(l.fillDrumNeutral); XCTAssertFalse(l.fillRuns(isDrum: true), "neutral ⇒ no fill region")
        var p = l; p.fillPool = [60, 61, 62, 63]; p.fillPoolLit = [true, false, false, false]; p.fillPoolSource = [.drum, .drum, .drum, .drum]; p.fillLandNote = 60; p.fillLandSource = .drum
        XCTAssertTrue(p.fillDrumNeutral, "the pool's fields aren't part of neutral")
        for change: (inout EuclidLine) -> Void in [{ $0.fillDrumOrder = .run }, { $0.fillHits = .all }, { $0.fillLand = true }, { $0.fillSwell = 1 }, { $0.fillRoll = 1 }, { $0.fillBreak = true }, { $0.fillSpeed = 3 }, { $0.fillCurve = .rush }] {
            var c = l; change(&c)
            XCTAssertFalse(c.fillDrumNeutral); XCTAssertTrue(c.fillRuns(isDrum: true))
        }
        // the old neutral (RUN + KEEP) now fills: the pool plays on the lane's hits (reported, test 1)
        var o = l; o.fillDrumOrder = nil
        XCTAssertTrue(o.fillRuns(isDrum: true))
        // a MELODIC lane's neutral is untouched
        var m = EuclidLine(); m.fillOn = true; m.fillBars = [Bool](repeating: true, count: 8); m.fillHits = .keep
        XCTAssertTrue(m.fillNeutral); XCTAssertFalse(m.fillRuns(isDrum: false))
    }

    // the pure pick over an N-slot region. `hits` = the steps that are hits of the lane's own rhythm; `mode` = HITS.
    private func sequence(order: EuclideousFillDrumOrder, lit: UInt8 = 0x0F, pool: [Int] = [50, 48, 45, 41], drum: Int = 36, hits: Set<Int> = [0, 3, 6],
                          mode: EuclideousFillHits = .all, N: Int = 8, lane: Int = 0, bar: Int = 0) -> [Int] {
        var out: [Int] = []; var g = 0
        for k in 0..<N {
            let hit = hits.contains(k)
            let sounds: Bool
            switch mode { case .keep: sounds = hit; case .all: sounds = true; case .flip: sounds = !hit; case .build: sounds = k >= (N + 1) / 2 ? true : hit }
            guard sounds else { continue }
            let r = order == .shuffle ? euclideousFillDrumShuffleDraw(lane: lane, bar: bar, slot: k) : 0
            let p = euclideousFillPoolPick(k: k, N: N, lit: lit, order: order, isRhythmHit: hit, nonHitIndex: g, shuffleR: r)
            out.append(p == euclideousFillPoolLaneDrum ? drum : pool[p])
            if !hit { g += 1 }
        }
        return out
    }

    // §7 test 2 — the canvas check (E(3,8), HITS ALL, ×1, BAR ⇒ N 8; pool 50 48 45 41 all lit; lane drum 36).
    func testOrderCanvasCheck() {
        XCTAssertEqual(sequence(order: .run), [50, 50, 48, 48, 45, 45, 41, 41])
        XCTAssertEqual(sequence(order: .alt), [50, 48, 45, 41, 50, 48, 45, 41])
        XCTAssertEqual(sequence(order: .gaps), [36, 50, 48, 36, 45, 41, 36, 50])
        XCTAssertEqual(sequence(order: .stutter), [Int](repeating: 50, count: 8))
        // RUN splits the region into n even blocks, slot 1 first — over the LIT slots only, in slot order
        XCTAssertEqual(sequence(order: .run, lit: 0b1010), [48, 48, 48, 48, 41, 41, 41, 41])
        XCTAssertEqual(sequence(order: .alt, lit: 0b1101), [50, 45, 41, 50, 45, 41, 50, 45])
        XCTAssertEqual(sequence(order: .stutter, lit: 0b0100), [Int](repeating: 45, count: 8), "STUTTER plays lit[0]")
        XCTAssertEqual(sequence(order: .run, N: 16).prefix(8), [50, 50, 50, 50, 48, 48, 48, 48])
    }

    // §7 test 2 — SHUFFLE reads its seed (the DRUM fill's own per-slot draw of lane, bar, slot) and repeats for the same bar.
    func testShuffleMatchesItsSeedAndRepeats() {
        let pool = [50, 48, 45, 41]
        for bar in [0, 3, 7] {
            let a = sequence(order: .shuffle, bar: bar)
            XCTAssertEqual(a, sequence(order: .shuffle, bar: bar), "the same bar repeats")
            XCTAssertEqual(a, (0..<8).map { pool[min(3, Int(euclideousFillDrumShuffleDraw(lane: 0, bar: bar, slot: $0) * 4))] }, "lit[⌊r × n⌋]")
        }
        XCTAssertNotEqual(sequence(order: .shuffle, bar: 0), sequence(order: .shuffle, bar: 1), "another bar draws again")
        XCTAssertNotEqual(sequence(order: .shuffle, lane: 0), sequence(order: .shuffle, lane: 2))
        XCTAssertTrue(sequence(order: .shuffle, lit: 0b0110).allSatisfy { $0 == 48 || $0 == 45 }, "only lit slots")
    }

    // §7 test 3 — GAPS with one lit slot: the lane's drum on its hits and that slot on every other sounding slot; KEEP ⇒ the drum only; FLIP ⇒ the slot only.
    func testGapsWithOneLitSlot() {
        XCTAssertEqual(sequence(order: .gaps, lit: 0b0100), [36, 45, 45, 36, 45, 45, 36, 45])
        XCTAssertEqual(sequence(order: .gaps, lit: 0b0100, mode: .keep), [36, 36, 36], "HITS KEEP: the drum only")
        XCTAssertEqual(sequence(order: .gaps, lit: 0b0100, mode: .flip), [45, 45, 45, 45, 45], "HITS FLIP: the slot only")
        XCTAssertEqual(sequence(order: .gaps, mode: .flip), [50, 48, 45, 41, 50], "g counts the sounding non-hit slots from 0")
        XCTAssertEqual(sequence(order: .gaps, mode: .build), [36, 36, 50, 48, 36, 45], "BUILD: the pattern (k < 4), then every step — g starts at the first SOUNDING non-hit slot")
        // every other order with one lit slot plays it on every sounding slot
        for o in [EuclideousFillDrumOrder.run, .alt, .shuffle, .stutter] { XCTAssertEqual(sequence(order: o, lit: 0b0010), [Int](repeating: 48, count: 8), "\(o)") }
    }

    // §2.1 — lit is read in slot order 1 → 4; a zero set reads as all four.
    func testLitSlots() {
        XCTAssertEqual(euclideousFillPoolLitCount(0b1011), 3)
        XCTAssertEqual((0..<3).map { euclideousFillPoolLitSlot(0b1011, $0) }, [0, 1, 3])
        XCTAssertEqual(euclideousFillPoolLitSlot(0b1011, 9), 3, "past the end ⇒ the last lit slot")
        XCTAssertEqual(euclideousFillPoolLitCount(0), 4); XCTAssertEqual(euclideousFillPoolLitSlot(0, 2), 2)
        XCTAssertEqual(euclideousFillPoolLitCount(0xF0), 4, "only the low four bits are slots")
    }

    // §7 test 5 — fillPoolLit can't be emptied; a refused tap changes nothing (so the undo funnel records nothing).
    func testLitCannotBeEmptied() {
        var l = drumLines()[0]
        for r in 0..<3 { XCTAssertTrue(euclideousFillPoolToggle(&l, row: r)) }
        XCTAssertEqual(l.fillPoolLitResolved, [false, false, false, true])
        let before = l
        XCTAssertFalse(euclideousFillPoolToggle(&l, row: 3), "tapping the only lit slot does nothing")
        XCTAssertEqual(l, before, "nothing written ⇒ no undo step")
        XCTAssertTrue(euclideousFillPoolToggle(&l, row: 1)); XCTAssertEqual(l.fillPoolLitResolved, [false, true, false, true])
        XCTAssertTrue(euclideousFillPoolToggle(&l, row: 3)); XCTAssertEqual(l.fillPoolLitResolved, [false, true, false, false], "now slot 2 is the only one")
        // each accepted toggle changes the line (⇒ one undo step each through `editStep(idx, true)`)
        var m = drumLines()[0]
        for r in [0, 1, 0, 2] { let was = m; XCTAssertTrue(euclideousFillPoolToggle(&m, row: r)); XCTAssertNotEqual(m, was) }
        // LAND (row 4) toggles the built field and never touches the pool
        var d = drumLines()[0]
        XCTAssertFalse(euclideousFillPoolRowOn(d, row: euclideousFillPoolLandRow))
        XCTAssertTrue(euclideousFillPoolToggle(&d, row: euclideousFillPoolLandRow)); XCTAssertEqual(d.fillLand, true); XCTAssertNil(d.fillPoolLit)
        XCTAssertTrue(euclideousFillPoolToggle(&d, row: euclideousFillPoolLandRow)); XCTAssertEqual(d.fillLand, false)
    }

    // §1.3 / §4.5 — a row's note, side and on/off are independent writes; defaults per row.
    func testRowWrites() {
        var l = drumLines()[0]
        XCTAssertEqual((0...4).map { euclideousFillPoolRowDefault(row: $0, kit: K) }, [36, 37, 38, 39, 49], "a slot's default is what the kit gives it")
        XCTAssertEqual((0...4).map { euclideousFillPoolRowNote(l, row: $0, kit: K) }, [50, 48, 45, 41, 49])
        euclideousFillPoolSetNote(&l, row: 2, note: 62, kit: K); euclideousFillPoolSetNote(&l, row: 4, note: 300, kit: K)
        XCTAssertEqual(l.fillPoolResolved(kit: K), [50, 48, 62, 41]); XCTAssertEqual(l.fillLandNoteResolved, 127, "clamped 0…127")
        XCTAssertNil(l.fillPoolSource); XCTAssertNil(l.fillPoolLit)
        euclideousFillPoolSetSource(&l, row: 2, source: .drum); euclideousFillPoolSetSource(&l, row: 4, source: .drum)
        XCTAssertEqual(l.fillPoolSourceResolved, [.kit, .kit, .drum, .kit]); XCTAssertEqual(l.fillLandSourceResolved, .drum)
        XCTAssertEqual(l.fillPoolResolved(kit: K), [50, 48, 62, 41], "§1.3: changing a slot's side never changes its note")
        XCTAssertEqual(euclideousFillPoolRowSource(l, row: 2), .drum); XCTAssertEqual(euclideousFillPoolRowSource(l, row: 0), .kit)
        XCTAssertEqual(euclideousFillSourceAccent(l, source: .drum), l.drumVelAccentResolved); XCTAssertEqual(euclideousFillSourceAccent(l, source: .kit), l.kitVelAccentResolved)
    }

    // §7 test 11 — a slot's note, stepped, visits only its side's effective template notes; switching the template never changes a note;
    // an off-template note's first step snaps by direction. Following and LANE n included.
    func testTemplatesFilterTheNote() {
        var L = drumLines()
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "tr909")            // lane 1: DRUM side TR-909
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats", half: 1)   // …KIT side VOLCA BEATS
        XCTAssertEqual(euclideousFillSourceTemplate(L, lane: 0, source: .drum), "tr909")
        XCTAssertEqual(euclideousFillSourceTemplate(L, lane: 0, source: .kit), "volca-beats")
        XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 0, source: .drum), "TR-909"); XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 0, source: .kit), "VOLCA BEATS")
        // an untouched lane follows the leader's templates (the names follow too)
        XCTAssertEqual(euclideousFillSourceTemplate(L, lane: 2, source: .drum), "tr909"); XCTAssertEqual(euclideousFillSourceTemplate(L, lane: 2, source: .kit), "volca-beats")
        // LANE n: lane 2 takes its own DRUM template, lane 4 links its template to lane 2
        L = euclideousDrumChooseTemplate(L, lane: 1, id: "gm")
        L = euclideousDrumChooseTemplateLink(L, lane: 3, to: 1)
        XCTAssertEqual(euclideousFillSourceTemplate(L, lane: 3, source: .drum), "gm"); XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 3, source: .drum), "GENERAL MIDI")
        XCTAssertFalse(["CUSTOM", "GM"].contains(euclideousFillSourceTemplateName(L, lane: 3, source: .kit)))
        // stepping visits only the side's template notes, clamped at both ends, no wrap
        for (row, src) in [(0, EuclideousFillSource.kit), (1, .drum), (4, .kit), (4, .drum)] {
            var M = L; euclideousFillPoolSetSource(&M[0], row: row, source: src)
            let set = euclideousFillSourceTemplateSet(M, lane: 0, source: src)!.map { Int($0) }
            var n = set[0], seen = [set[0]]
            for _ in 0..<200 { let nx = euclideousFillPoolStepNote(M, lane: 0, row: row, from: n, up: true); if nx == n { break }; n = nx; seen.append(n) }
            XCTAssertEqual(seen, set, "row \(row) \(src): up through every template note, stopping at the top")
            XCTAssertEqual(euclideousFillPoolStepNote(M, lane: 0, row: row, from: set[0], up: false), set[0], "clamped at the bottom")
        }
        // ALL NOTES: one semitone, clamped 0…127
        let A = drumLines()
        XCTAssertEqual(euclideousFillPoolStepNote(A, lane: 0, row: 0, from: 50, up: true), 51); XCTAssertEqual(euclideousFillPoolStepNote(A, lane: 0, row: 0, from: 127, up: true), 127)
        XCTAssertEqual(euclideousFillPoolStepNote(A, lane: 0, row: 0, from: 0, up: false), 0)
        // off-template: the default 48 isn't a VOLCA BEATS note (36 38 39 42 43 46 49 50 67 75) — shown as such, and its first step snaps by direction
        XCTAssertTrue(euclideousFillPoolRowOffTemplate(L, lane: 0, row: 1)); XCTAssertFalse(euclideousFillPoolRowOffTemplate(L, lane: 0, row: 0), "50 is on it")
        XCTAssertFalse(euclideousFillPoolRowOffTemplate(L, lane: 0, row: 4), "49 is on it")
        XCTAssertEqual(euclideousFillPoolStepNote(L, lane: 0, row: 1, from: 48, up: true), 49); XCTAssertEqual(euclideousFillPoolStepNote(L, lane: 0, row: 1, from: 48, up: false), 46)
        // switching the template (or the side) never changes a stored note
        var S = L; euclideousFillPoolSetNote(&S[0], row: 0, note: 67, kit: K)
        S = euclideousDrumChooseKitTemplate(S, lane: 0, id: "tr909", half: 1); S = euclideousDrumChooseTemplate(S, lane: 0, id: "gm")
        XCTAssertEqual(S[0].fillPoolResolved(kit: K), [67, 48, 45, 41]); XCTAssertEqual(S[0].fillLandNoteResolved, 49)
        XCTAssertTrue(euclideousFillPoolRowOffTemplate(S, lane: 0, row: 0), "67 was set before the template changed ⇒ it shows as off-template")
        euclideousFillPoolSetSource(&S[0], row: 0, source: .drum)
        XCTAssertEqual(S[0].fillPoolResolved(kit: K)[0], 67, "§4.5 changing a row's side keeps its note")
        XCTAssertEqual(euclideousFillPoolRowOffTemplate(S, lane: 0, row: 0), !euclideousDrumTemplateNotes(id: "gm")!.contains(67))
        // no row's default is ever remapped onto the template: a default that the template lacks simply reads off-template
        var F = L[0]; F.fillPool = nil   // following: every row reads its default
        for row in 0...4 { XCTAssertEqual(euclideousFillPoolRowNote(F, row: row, kit: K), euclideousFillPoolRowDefault(row: row, kit: K)) }
    }

    // §4.4 — the drag: one template note per 16 pt, up raises; an off-template start snaps by direction first; the KIT tab's selector keeps its 12.
    func testScrubSixteenPointsPerNote() {
        var L = drumLines()
        XCTAssertEqual(euclideousFillPoolScrubPoints, 16)
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 50, startY: 100, y: 100 - 16), 51, "ALL NOTES: a semitone per 16 pt, up raises")
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 50, startY: 100, y: 100 - 7), 50); XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 50, startY: 100, y: 100 + 48), 47)
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 126, startY: 100, y: -500), 127, "clamped")
        XCTAssertEqual(euclideousDrumScrubNote(startNote: 50, startY: 100, y: 100 - 12, set: nil), 51, "the KIT tab's own 12 pt is untouched")
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats", half: 1)   // 36 38 39 42 43 46 49 50 67 75
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 50, startY: 100, y: 100 - 16), 67, "one TEMPLATE note per 16 pt")
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 50, startY: 100, y: 100 + 32), 46)
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 1, startNote: 48, startY: 100, y: 100 - 16), 49, "an off-template start snaps up")
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 1, startNote: 48, startY: 100, y: 100 + 16), 46, "…or down")
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 1, startNote: 48, startY: 100, y: 100 - 32), 50, "the snap is the first step")
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 1, startNote: 48, startY: 100, y: 100 - 5), 48, "no step ⇒ it stays put, shown off-template")
        // a DRUM-side row reads the DRUM template instead
        euclideousFillPoolSetSource(&L[0], row: 0, source: .drum)
        XCTAssertEqual(euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 50, startY: 100, y: 100 - 16), 51, "DRUM side: ALL NOTES here")
    }

    // MARK: - FILL POOL FOLLOWS THE KIT (Paul 2026-12-12)

    /// The pool a kit gives: its lowest ranks, each note once, the first four; fewer than four different notes repeat in order.
    func testThePoolAKitGives() {
        XCTAssertEqual(euclideousFillPoolFromKit([36, 37, 38, 39, 40, 41, 42, 43]), [36, 37, 38, 39])
        XCTAssertEqual(euclideousFillPoolFromKit([36, 36, 38, 36, 38, 42, 46, 49]), [36, 38, 42, 46], "repeats dropped, rank order kept")
        XCTAssertEqual(euclideousFillPoolFromKit([50, 41, 48, 45, 60, 61, 62, 63]), [50, 41, 48, 45], "rank order, not pitch order")
        XCTAssertEqual(euclideousFillPoolFromKit([36, 38, 36, 38, 36, 38, 36, 38]), [36, 38, 36, 38], "two notes repeat in order")
        XCTAssertEqual(euclideousFillPoolFromKit([42, 42, 42, 42, 42, 42, 42, 42]), [42, 42, 42, 42])
        XCTAssertEqual(euclideousFillPoolFromKit([200, 1, 2, 3]), [127, 1, 2, 3], "clamped; a short kit is read as far as it goes")
        XCTAssertEqual(euclideousFillPoolFromKit([]), [50, 48, 45, 41], "no kit at all ⇒ the old fixed pool")
    }

    /// An untouched pool follows the lane's kit through every way the kit changes; a hand-set note stops it; resetting every slot resumes it.
    func testThePoolFollowsTheKitUntilANoteIsSetByHand() {
        var L = drumLines(); for i in L.indices { L[i].fillPool = nil }
        func pool(_ lines: [EuclidLine], _ lane: Int = 0) -> [Int] { euclideousFillPoolNotes(lines, lane: lane).map { Int($0) } }
        func kit(_ lines: [EuclidLine], _ lane: Int = 0) -> [UInt8] { euclideousDrumEffectiveKit(lines, lane: lane) }
        XCTAssertEqual(pool(L), [36, 37, 38, 39], "the default kit's lowest four")
        // a kit note edited on the POOL tab: the fill follows at once (nothing is stored)
        var E = L; E[0].drumPool = [60, 37, 38, 39, 40, 41, 42, 43]
        XCTAssertEqual(pool(E), [60, 37, 38, 39]); XCTAssertNil(E[0].fillPool)
        E[0].drumPool = [60, 60, 60, 39, 40, 41, 42, 43]
        XCTAssertEqual(pool(E), [60, 39, 40, 41], "repeated ranks are skipped, so the next rank up joins")
        // a kit template chosen for the lane: the fill reads the new kit
        let T = euclideousDrumChooseKitTemplate(L, lane: 0, id: "tr909", half: 1)
        XCTAssertEqual(pool(T).map { UInt8($0) }, euclideousFillPoolFromKit(kit(T))); XCTAssertNotEqual(kit(T), kit(L))
        // every lane reads ITS OWN effective kit (a lane following or linked to another reads that kit)
        for lane in 0..<4 { XCTAssertEqual(pool(T, lane).map { UInt8($0) }, euclideousFillPoolFromKit(kit(T, lane)), "lane \(lane + 1)") }
        // a hand-set note stores the whole pool as it reads now ⇒ later kit edits leave all four alone
        var H = E; euclideousFillPoolSetNote(&H[0], row: 1, note: 72, kit: kit(H))
        XCTAssertEqual(H[0].fillPool, [60, 72, 40, 41]); XCTAssertFalse(H[0].fillPoolFollowsKit)
        H[0].drumPool = [30, 31, 32, 33, 34, 35, 36, 37]
        XCTAssertEqual(pool(H), [60, 72, 40, 41], "a hand-set pool is kept when the kit changes")
        H = euclideousDrumChooseKitTemplate(H, lane: 0, id: "tr909", half: 1)
        XCTAssertEqual(pool(H), [60, 72, 40, 41], "and when its template changes")
        // the double-tap reset puts a slot on what the kit gives it; with every slot there, the pool follows again
        var R = E; euclideousFillPoolSetNote(&R[0], row: 1, note: 72, kit: kit(R))
        euclideousFillPoolSetNote(&R[0], row: 1, note: euclideousFillPoolRowDefault(row: 1, kit: kit(R)), kit: kit(R))
        XCTAssertNil(R[0].fillPool, "back on the kit's notes ⇒ nothing stored"); XCTAssertTrue(R[0].fillPoolFollowsKit)
        R[0].drumPool = [30, 31, 32, 33, 34, 35, 36, 37]; XCTAssertEqual(pool(R), [30, 31, 32, 33])
        // a side or on/off change, and a LAND edit, never stop the pool following
        var S = E; euclideousFillPoolSetSource(&S[0], row: 0, source: .drum); euclideousFillPoolToggle(&S[0], row: 2); euclideousFillPoolSetNote(&S[0], row: 4, note: 55, kit: kit(S))
        XCTAssertNil(S[0].fillPool); XCTAssertEqual(S[0].fillLandNoteResolved, 55)
        // save and reload: a following pool stays unstored, a hand-set one stays as set
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(E[0])); XCTAssertNil(back.fillPool)
        let backH = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(H[0])); XCTAssertEqual(backH.fillPool, [60, 72, 40, 41])
    }
}
