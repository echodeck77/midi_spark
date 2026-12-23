//  KitGridPlayTests.swift — KIT GRID PLAY (ferry ratified by Paul 2026-12-12): DRUM lanes drop the RANKS roles (a drum lit twice in the kit plays twice
//  per pass), a per-lane MAX on lit kit ranks that drops the oldest, and sounding marks by RANK with a faint outline on same-note ranks. §7 tests by number.

import XCTest

private final class KitEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2)) }
    func ons(cable: UInt8) -> [Ev] { events.filter { $0.cable == cable && $0.status == 0x90 && $0.vel > 0 }.sorted { $0.sample < $1.sample } }
    /// Every (cable, note): ons and offs balance (no hung note).
    func unbalanced() -> [String] {
        var bal: [String: Int] = [:]
        for e in events { let k = "\(e.cable)-\(e.note)"; if e.status == 0x90 && e.vel > 0 { bal[k, default: 0] += 1 } else if e.status == 0x80 || (e.status == 0x90 && e.vel == 0) { bal[k, default: 0] -= 1 } }
        return bal.filter { $0.value != 0 }.map { "\($0.key): \($0.value)" }
    }
}

final class KitGridPlayTests: XCTestCase {
    /// §1.4's kit, ranks 1–8.
    private let kit: [UInt8] = [49, 58, 54, 58, 61, 58, 63, 66]
    private func lit(_ ranks: [Int]) -> [Bool] { (1...8).map { ranks.contains($0) } }
    /// One pass of the DRUM lane's second drum under ORDER UP (no chain ⇒ UP), `n` targets from the phrase start.
    private func played(_ ranks: [Int], pool: [UInt8]? = nil, roles: UInt16 = 0, repeats: UInt16 = 0, n: Int) -> [Int] {
        (0..<n).map { Int(euclideousDrumStackNote(lit: lit(ranks), pool: pool ?? kit, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 1,
                                                  roles: roles, repeats: repeats, lane: 0, step: Int64($0))) }
    }

    // MARK: - §1 the pass

    // §7 test 1 — §1.4's three worked examples, one note per target.
    func testWorkedExamples() {
        XCTAssertEqual(played([1, 2, 3, 4], n: 4), [49, 58, 54, 58])
        XCTAssertEqual(played([2, 4, 6], n: 3), [58, 58, 58])
        XCTAssertEqual(played([1, 2, 5, 6], n: 4), [49, 58, 61, 58])
        XCTAssertEqual(played([1, 2, 3, 4], n: 8), [49, 58, 54, 58, 49, 58, 54, 58], "the pass repeats")
    }
    // §7 test 2 — two lit ranks holding 58 give 58 twice per pass; nothing collapses them (the slot names each rank).
    func testDuplicatesPlayOncePerRank() {
        let pass = played([2, 4], n: 4)
        XCTAssertEqual(pass, [58, 58, 58, 58])
        let slots = (0..<2).map { euclideousDrumStackNoteRanked(lit: lit([2, 4]), pool: kit, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 1, lane: 0, step: Int64($0)).slot }
        XCTAssertEqual(slots, [1, 3], "each 58 comes from its own kit rank (so its own trim, §1.5)")
    }
    // §7 test 3 (pure side) — the DRUM callers pass no roles: the display note and the ghost kit agree with a role-free pass; the MELODIC builder still
    // honours REPEAT (its own words are untouched). The Router side is `MuteRollDrumGhostTests.testStoredDrumRolesAreIgnoredByTheRouter`.
    func testDrumCallersIgnoreRolesAndMelodicRepeatStands() {
        var l = EuclidLine(); l.laneMode = .drum; l.drumPool = kit; l.drumPoolLit = lit([1, 3])
        l.setDrumRankRole(1, .repeats); l.setDrumRankRepeat(1, 4); l.setDrumRankRole(3, .pedal)
        XCTAssertEqual(euclideousDrumStackDisplayNote(line: l, lane: 0), 49)
        XCTAssertEqual(euclideousRanksPopupPass(line: l, lane: 0, drumLit: l.drumPoolLit, order: .up), [1, 3])
        var m = EuclidLine(noteSel: .all); m.setNotesRankRole(2, .repeats); m.setNotesRankRepeat(2, 3)
        let pass = euclideousRowsDisplayPass(litOrder: m.litOrderResolved, bassOn: m.notesBassOnResolved, order: .up, roles: m.notesRankRolesResolved,
                                             repeats: m.notesRankRepeats ?? 0, lane: 0, passIndex: 0).array
        XCTAssertEqual(pass.filter { $0 == 2 }.count, m.litOrderResolved.contains(1) ? 3 : 0, "MELODIC REPEAT ×3 unchanged")
    }

    // MARK: - 0.1(d) the reproduction

    // 0.1(d): the decision the KIT grid and RANKS tiles used before this ferry (by PITCH) — 58 at ranks 2 and 4, only rank 4 lit: a second-drum 58 makes
    // BOTH cells report sounding. This pins the root cause; §5 replaces the readers (the function itself stays for the retired RANKS row).
    func testSameNoteRanksLightTogetherBeforeTheFerry() {
        let n = NoteRollNote(onBeat: 1, endBeat: 2, pitch: 58, velocity: 100, outs: 1, rank: 0, secondDrum: true)
        XCTAssertTrue(euclideousStackSounding(notesPart: [n], rank: 2, nowBeat: 1.5, drumSecondPitch: Int(kit[1])).sounding)
        XCTAssertTrue(euclideousStackSounding(notesPart: [n], rank: 4, nowBeat: 1.5, drumSecondPitch: Int(kit[3])).sounding)
    }
    // MARK: - §3 MAX

    private func drumLane(lit ranks: [Int], max m: Int? = nil, order: [Int]? = nil) -> EuclidLine {
        var l = EuclidLine(); l.laneMode = .drum; l.drumPool = kit; l.drumPoolLit = lit(ranks)
        l.kitMax = m.map { UInt8($0) }; l.kitLitOrder = order.map { $0.map { UInt8($0) } }
        l.swapOn = true; l.notesOn = true
        return l
    }
    private func litRanks(_ l: EuclidLine) -> [Int] { (1...8).filter { l.drumPoolLitResolved(lane: 0)[$0 - 1] } }
    private func tap(_ l: inout EuclidLine, _ r: Int) { euclideousDrumToggleLit(&l, lane: 0, template: nil, rank: r) }

    // §7 test 4 — lit → off with nothing else changing; unlit under the cap → lit and appended.
    func testToggle() {
        var l = drumLane(lit: [1, 3], max: 4, order: [3, 1])
        let before = l
        tap(&l, 3)
        XCTAssertEqual(litRanks(l), [1]); XCTAssertEqual(l.kitLitOrderResolved(lit: l.drumPoolLitResolved(lane: 0)), [1])
        var expect = before; expect.drumPoolLit = lit([1]); expect.kitLitOrder = [1]
        XCTAssertEqual(l, expect, "only the lit flag and the order change")
        tap(&l, 6)
        XCTAssertEqual(litRanks(l), [1, 6]); XCTAssertEqual(l.kitLitOrder, [1, 6], "appended")
    }
    // §7 test 5 — MAX 3, light 2, 5, 7, then tap 4: 2 turns off, 4 lights, order 5 7 4; one edit, so one undo step restores 2 and unlights 4.
    func testCapDropsTheOldest() {
        var l = drumLane(lit: [], max: 3)
        for r in [2, 5, 7] { tap(&l, r) }
        XCTAssertEqual(l.kitLitOrder, [2, 5, 7])
        XCTAssertEqual(euclideousKitNextToDrop(l, lane: 0, template: nil), 2, "§3.4 at the cap the oldest is next to drop")
        let beforeTap = l
        tap(&l, 4)
        XCTAssertEqual(litRanks(l), [4, 5, 7]); XCTAssertEqual(l.kitLitOrder, [5, 7, 4])
        let undone = beforeTap   // the page records the whole line before the one edit (editStep(lane, true)): undo is this value
        XCTAssertEqual(litRanks(undone), [2, 5, 7], "undo restores 2 and unlights 4")
    }
    // §7 test 6 — MAX 1: tapping unlit ranks moves the single lit rank; tapping the lit one leaves none lit.
    func testMaxOneMovesTheRank() {
        var l = drumLane(lit: [3], max: 1)
        XCTAssertEqual(euclideousKitNextToDrop(l, lane: 0, template: nil), 3, "§3.4 with MAX 1 the one lit rank is next to drop")
        tap(&l, 5); XCTAssertEqual(litRanks(l), [5])
        tap(&l, 8); XCTAssertEqual(litRanks(l), [8])
        tap(&l, 8); XCTAssertEqual(litRanks(l), [], "tapping the lit one just turns it off")
        XCTAssertNil(euclideousKitNextToDrop(l, lane: 0, template: nil))
    }
    // §7 test 7 — 1, 3, 4, 6 lit in that order, MAX 4 → 2: 1 and 3 turn off in the same edit. Raising it back changes nothing.
    func testLoweringMaxDropsTheOldest() {
        var l = drumLane(lit: [], max: 4)
        for r in [1, 3, 4, 6] { tap(&l, r) }
        euclideousKitSetMax(&l, lane: 0, template: nil, max: 2)
        XCTAssertEqual(litRanks(l), [4, 6]); XCTAssertEqual(l.kitLitOrder, [4, 6]); XCTAssertEqual(l.kitMaxResolved, 2)
        let lowered = l
        euclideousKitSetMax(&l, lane: 0, template: nil, max: 8)
        XCTAssertEqual(l.drumPoolLit, lowered.drumPoolLit); XCTAssertEqual(l.kitLitOrder, lowered.kitLitOrder)
        XCTAssertEqual(l.kitMax, 8, "ALL is stored (MAX SELECTOR 2026-12-12: the default — nil — is 3)"); XCTAssertNil(euclideousKitNextToDrop(l, lane: 0, template: nil), "§3.4 ALL never marks")
        var d = l; euclideousKitSetMax(&d, lane: 0, template: nil, max: 3)
        XCTAssertNil(d.kitMax, "3 stores nil (the default)"); XCTAssertEqual(d.kitMaxResolved, 3)
        euclideousKitSetMax(&l, lane: 0, template: nil, max: 5); XCTAssertEqual(litRanks(l), [4, 6], "raising changes no lit state")
        XCTAssertNil(euclideousKitNextToDrop(l, lane: 0, template: nil), "below the cap nothing is marked")
    }
    // §7 test 8 — decode (§3.6) and whole-state writers (§3.5: none exist — undo/decode set the lit state whole): a nil order reads the lit ranks low to
    // high, a nil MAX reads the default, 3 (MAX SELECTOR 2026-12-12; it read 8); a stored order naming ranks that are no longer lit (an undo, a template) drops them and appends the rest low to high.
    func testDecodeAndWholeStateWriters() throws {
        var l = drumLane(lit: [6, 2, 4])
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        XCTAssertNil(back.kitMax); XCTAssertNil(back.kitLitOrder)
        XCTAssertEqual(back.kitMaxResolved, 3, "MAX SELECTOR (Paul 2026-12-12): a lane that never set MAX reads 3")
        XCTAssertEqual(EuclidLine().kitMaxResolved, 3); XCTAssertEqual(EuclidLine.kitMaxDefault, 3)
        // …and a session saved while nil meant ALL, with more than 3 ranks lit, keeps its ALL (an explicit 8) so nothing drops on the next tap
        let old = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(drumLane(lit: [1, 2, 4, 6, 7])))
        XCTAssertEqual(old.kitMax, 8); XCTAssertEqual(old.kitMaxResolved, 8); XCTAssertNil(euclideousKitNextToDrop(old, lane: 0, template: nil))
        var grown = old; tap(&grown, 8); XCTAssertEqual(litRanks(grown), [1, 2, 4, 6, 7, 8], "nothing dropped")
        // the default caps a fresh lane at 3: the fourth rank lit drops the oldest
        var capped = drumLane(lit: [])
        for r in [1, 2, 3, 4] { tap(&capped, r) }
        XCTAssertEqual(litRanks(capped), [2, 3, 4]); XCTAssertNil(capped.kitMax)
        let cappedBack = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(capped))
        XCTAssertNil(cappedBack.kitMax, "3 lit under the default stays the default"); XCTAssertEqual(cappedBack.kitMaxResolved, 3)
        XCTAssertEqual(back.kitLitOrderResolved(lit: back.drumPoolLitResolved(lane: 0)), [2, 4, 6])
        l.kitMax = 3; l.kitLitOrder = [6, 2, 4]
        let saved = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        XCTAssertEqual(saved.kitMax, 3); XCTAssertEqual(saved.kitLitOrder, [6, 2, 4], "saved with the session")
        var stale = l; stale.drumPoolLit = lit([2, 5, 6])   // the lit state replaced whole (an undo / an old session)
        XCTAssertEqual(stale.kitLitOrderResolved(lit: stale.drumPoolLitResolved(lane: 0)), [6, 2, 5])
        tap(&stale, 1)   // the cap applies to that order: MAX 3 ⇒ 6 (oldest) drops
        XCTAssertEqual(litRanks(stale), [1, 2, 5]); XCTAssertEqual(stale.kitLitOrder, [2, 5, 1])
        // a nil lit state (the template default) is ordered too, and MAX applies to it
        var fresh = EuclidLine(); fresh.laneMode = .drum; fresh.kitMax = 1
        let def = litRanks(fresh)
        XCTAssertEqual(def.count, 1)
        euclideousDrumToggleLit(&fresh, lane: 0, template: nil, rank: def[0] == 8 ? 7 : 8)
        XCTAssertEqual(litRanks(fresh).count, 1, "MAX 1 holds from the default lit state")
    }

    // §7 test 9 (Paul 2026-12-12: an edit applies AT ONCE, as built — no next-pass latch) — a cap drop mid-run: the dropped rank stops sounding from the
    // change, the rest keep playing, and no note hangs.
    func testMidRunCapDropKeepsNoteOffIntegrity() {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.drumPool = [40, 41, 42, 43, 44, 45, 46, 47]; l.notesOn = true; l.gate = 0.9
        l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        l.drumPoolLit = lit([]); l.kitMax = 3
        for r in [2, 5, 7] { tap(&l, r) }
        var dropped = l; tap(&dropped, 4)   // 2 (note 41) turns off, 4 (43) lights
        let router = Router(), e = KitEmitter(); var diag = KernelDiag()
        let sr = 48_000.0, tempo = 120.0, frames: UInt32 = 512
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        let boxA = SnapshotBuilder.build(from: state(l)), boxB = SnapshotBuilder.build(from: state(dropped))
        while beatNow() < 8 {
            router.process(box: beatNow() < 4 ? boxA : boxB, pool: NotePool(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: boxB, pool: NotePool(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        XCTAssertTrue(e.unbalanced().isEmpty, "\(e.unbalanced())")
        let change = Int64(4.0 * 60.0 / tempo * sr) + Int64(frames)
        let kitAfter = Set(e.ons(cable: 2).filter { $0.sample >= change }.map { Int($0.note) })
        XCTAssertFalse(kitAfter.contains(41), "the dropped rank stops at once"); XCTAssertTrue(kitAfter.contains(43), "the new rank plays at once")
        XCTAssertTrue(Set(e.ons(cable: 2).filter { $0.sample < change }.map { Int($0.note) }).contains(41), "…and it did play before the drop")
    }
    // MARK: - §5 sounding by rank

    private func note(_ pitch: UInt8, kitRank: UInt8, on: Double, end: Double?, second: Bool = true) -> NoteRollNote {
        NoteRollNote(onBeat: on, endBeat: end, pitch: pitch, velocity: 100, outs: 1, rank: 0, secondDrum: second, kitRank: kitRank)
    }
    // §7 test 14 — 58 at ranks 2 and 4, only rank 4 lit and playing: only rank 4 takes the sounding look; rank 2 shows the matching outline only.
    func testSoundingByRankNotByNote() {
        let feed = [note(58, kitRank: 4, on: 1, end: 2)]
        XCTAssertTrue(euclideousKitRankSounding(notesPart: feed, drumPart: [], kitRank: 4, nowBeat: 1.5).sounding)
        XCTAssertFalse(euclideousKitRankSounding(notesPart: feed, drumPart: [], kitRank: 2, nowBeat: 1.5).sounding, "the same-note rank does NOT sound (the 0.1(d) bug)")
        XCTAssertTrue(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 2, nowBeat: 1.5), "it matches instead")
        XCTAssertTrue(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 6, nowBeat: 1.5), "every other 58 rank matches (lit or unlit)")
        XCTAssertFalse(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 4, nowBeat: 1.5), "the sounding rank itself does not match")
        XCTAssertFalse(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 3, nowBeat: 1.5), "a different note never matches")
    }
    // §7 test 15 — the outline shows for exactly the note's on-to-off; never for main-drum notes (not second drum) or FILL / audition notes (kit rank 0).
    func testMatchingSpansExactlyTheNote() {
        let feed = [note(58, kitRank: 4, on: 1, end: 2)]
        XCTAssertFalse(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 2, nowBeat: 0.99))
        XCTAssertTrue(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 2, nowBeat: 1.0))
        XCTAssertFalse(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 2, nowBeat: 2.01))
        let held = [note(58, kitRank: 4, on: 1, end: nil)]
        XCTAssertTrue(euclideousKitRankMatching(notesPart: held, drumPart: [], pool: kit, rank: 2, nowBeat: 9), "a held note matches until its off")
        let main = [note(58, kitRank: 0, on: 1, end: 2, second: false)], fill = [note(58, kitRank: 0, on: 1, end: 2)]
        for f in [main, fill] {
            XCTAssertFalse(euclideousKitRankSounding(notesPart: f, drumPart: [], kitRank: 2, nowBeat: 1.5).sounding)
            XCTAssertFalse(euclideousKitRankSounding(notesPart: f, drumPart: [], kitRank: 4, nowBeat: 1.5).sounding)
            XCTAssertFalse(euclideousKitRankMatching(notesPart: f, drumPart: [], pool: kit, rank: 2, nowBeat: 1.5))
        }
        XCTAssertFalse(euclideousKitRankSounding(notesPart: [], drumPart: [], kitRank: 4, nowBeat: 1.5).sounding, "another lane's feed is never read (each column reads its own part)")
    }
    // §7 test 16 — two overlapping second-drum notes from different ranks each mark their own rank.
    func testOverlapMarksEachRank() {
        let feed = [note(58, kitRank: 2, on: 1, end: 3), note(61, kitRank: 5, on: 2, end: 4)]
        XCTAssertTrue(euclideousKitRankSounding(notesPart: feed, drumPart: [], kitRank: 2, nowBeat: 2.5).sounding)
        XCTAssertTrue(euclideousKitRankSounding(notesPart: feed, drumPart: [], kitRank: 5, nowBeat: 2.5).sounding)
        XCTAssertFalse(euclideousKitRankSounding(notesPart: feed, drumPart: [], kitRank: 4, nowBeat: 2.5).sounding)
        XCTAssertTrue(euclideousKitRankMatching(notesPart: feed, drumPart: [], pool: kit, rank: 4, nowBeat: 2.5), "58 at rank 4 matches rank 2's")
    }
    // §7 test 17 — MELODIC columns: the grid still asks `euclideousStackSounding` by POOL rank (unchanged); a next-to-drop never applies to a melodic look.
    func testMelodicUnchanged() {
        let n = NoteRollNote(onBeat: 1, endBeat: 2, pitch: 64, velocity: 100, outs: 1, rank: 3)
        XCTAssertTrue(euclideousStackSounding(notesPart: [n], rank: 3, nowBeat: 1.5).sounding)
        XCTAssertFalse(euclideousStackSounding(notesPart: [n], rank: 2, nowBeat: 1.5).sounding)
        let look = euclideousStackCellLook(selected: true, sounding: false, glowAgeSeconds: nil, reduceMotion: false)
        XCTAssertEqual(euclideousKitCellLookNextToDrop(look, nextToDrop: false), look)
        XCTAssertEqual(euclideousKitCellLookNextToDrop(look, nextToDrop: true).fillAlpha, look.fillAlpha * 0.55, accuracy: 1e-12, "§3.4 grid: the lit fill at 55 %")
        let snd = euclideousStackCellLook(selected: true, sounding: true, glowAgeSeconds: nil, reduceMotion: false)
        XCTAssertEqual(euclideousKitCellLookNextToDrop(snd, nextToDrop: true), snd, "sounding wins")
    }
    // §5.1 / 0.1(e) on the REAL Router: a second-drum note's roll record carries its pass entry's kit rank; the main drum's and a held selector's carry 0.
    // The record's stride is unchanged (the kit rank fills padding).
    func testFeedCarriesTheKitRank() {
        XCTAssertEqual(MemoryLayout<NoteRollRecord>.stride, 24)
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.drumPool = [40, 58, 42, 58, 44, 45, 46, 47]; l.notesOn = true; l.gate = 0.5
        l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        l.drumPoolLit = lit([2, 4])   // 58 twice: the pass is rank 2, rank 4
        func records(hold: UInt64) -> [NoteRollRecord] {
            let router = Router(), e = KitEmitter(); var diag = KernelDiag()
            let box = SnapshotBuilder.build(from: state(l)); let sr = 48_000.0, tempo = 120.0, frames: UInt32 = 512
            var ts = 0.0, out: [NoteRollRecord] = []
            while ts * tempo / 60.0 / sr < 4 {
                router.process(box: box, pool: NotePool(), playing: true, beatPos: ts * tempo / 60.0 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, euclideousDrumHoldLive: hold, out: e, diag: &diag)
                out += router.rollRing.drain(); ts += Double(frames)
            }
            return out.filter { !$0.isEnd && $0.outs != 0 }.sorted { $0.onBeat < $1.onBeat }
        }
        let plain = records(hold: 0)
        let kitNotes = plain.filter { $0.part == 1 }
        XCTAssertGreaterThanOrEqual(kitNotes.count, 6)
        XCTAssertTrue(kitNotes.allSatisfy { $0.isSecondDrum && $0.pitch == 58 })
        XCTAssertEqual(Array(kitNotes.prefix(6).map { Int($0.kitRank) }), [2, 4, 2, 4, 2, 4], "each 58 names the rank its pass entry came from")
        XCTAssertTrue(plain.filter { $0.part == 0 }.allSatisfy { $0.kitRank == 0 }, "§5.2 main-drum notes carry no kit rank")
        let held = records(hold: (0x8000 | (UInt64(2) << 8) | 58))   // KIT HOLD: selector 2 (kit rank 2) held — a preview, never a mark
        XCTAssertFalse(held.isEmpty)
        XCTAssertTrue(held.allSatisfy { $0.kitRank == 0 }, "§5.2 held-selector audition notes never mark")
    }
    // Paul 2026-12-23: "at least two cells lit but only one is sounding … maybe kit too". The lane's own drum lit in the KIT: on its turns the KIT's note and the drum's are one note on the shared output, kept by the DRUM part. Its cell lights
    // for exactly those hits (not for the drum's other hits), and only from this lane's own feed.
    func testTheCellThatIsTheLanesOwnDrumLightsOnItsTurns() {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.drumPool = [40, 36, 42, 43, 44, 45, 46, 47]; l.notesOn = true; l.gate = 0.5
        l.swapOn = true; l.swapMode = .layer; l.swapOf = 2; l.swapHits = 1      // the KIT answers every other hit
        func turns(lit ranks: [Int], kitOut: UInt8? = nil) -> (byRank: [Int: Int], model: NoteRollModel) {
            l.drumPoolLit = lit(ranks); l.notesOutMask = kitOut
            let router = Router(), e = KitEmitter(); var diag = KernelDiag(), model = NoteRollModel()
            let box = SnapshotBuilder.build(from: state(l)); let sr = 48_000.0, tempo = 120.0, frames: UInt32 = 512
            var ts = 0.0, starts: [Int: Set<Double>] = [:]
            while ts * tempo / 60.0 / sr < 16 {
                router.process(box: box, pool: NotePool(), playing: true, beatPos: ts * tempo / 60.0 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
                model.ingest(router.rollRing.drain()); ts += Double(frames)
                let beat = ts * tempo / 60.0 / sr
                for r in 1...8 { if let on = euclideousKitRankSounding(notesPart: model.parts[1], drumPart: model.parts[0], kitRank: r, nowBeat: beat).glowOnset, on < 15.9 { starts[r, default: []].insert((on * 1000).rounded()) } }
            }
            return (starts.mapValues { $0.count }, model)
        }
        // 4 hits a beat pair ⇒ 32 hits in 16 beats, 16 of them the KIT's: two cells share them, then three
        let two = turns(lit: [1, 2])
        XCTAssertEqual(two.byRank, [1: 8, 2: 8], "both cells light, turn about (cell 2, the lane's own drum, used to stay dark)")
        XCTAssertTrue(two.model.parts[1].allSatisfy { $0.pitch == 40 }, "…although only the other one is in the KIT part's own feed")
        XCTAssertEqual(Set(turns(lit: [1, 2, 3]).byRank.keys), [1, 2, 3])
        // on an output of its own nothing merges, and the cell lights as it always did
        XCTAssertEqual(turns(lit: [1, 2], kitOut: 0b0010).byRank, [1: 8, 2: 8])
        // the drum's own hits, between the KIT's, light nothing
        let alone = turns(lit: [1])
        XCTAssertEqual(alone.byRank, [1: 16]); XCTAssertTrue(alone.model.parts[0].contains { $0.pitch == 36 })
    }
    // §5.2 after the rebase onto FILL POOL: a drum fill's KIT-side pool note is filed under the KIT part (second drum) but is not a kit rank's — it carries
    // kit rank 0, while the kit's own second drum outside the region still names its rank.
    func testFillPoolKitNotesCarryNoKitRank() {
        var l = EuclidLine(target: 0, pulses: 5, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.ensureKitWalk()
        l.drumNote = 36; l.drumPool = [60, 61, 62, 63, 64, 65, 66, 67]; l.drumPoolLit = lit([1, 2, 4, 5])
        l.notesOn = true; l.swapOn = true; l.swapMode = .layer; l.swapHits = 2; l.swapOf = 3
        l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        l.fillOn = true; l.fillBars = [false, true] + [Bool](repeating: false, count: 14); l.fillDrumOrder = .run; l.fillHits = .build
        l.fillLoop = 4; l.fillSpeed = 4
        l.fillPool = [80, 81, 82, 83]; l.fillPoolSource = [.drum, .kit, .drum, .kit]
        let router = Router(), e = KitEmitter(); var diag = KernelDiag()
        let box = SnapshotBuilder.build(from: state(l)); let sr = 48_000.0, tempo = 120.0, frames: UInt32 = 512
        var ts = 0.0, recs: [NoteRollRecord] = []
        while ts * tempo / 60.0 / sr < 24 {
            router.process(box: box, pool: NotePool(), playing: true, beatPos: ts * tempo / 60.0 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            recs += router.rollRing.drain(); ts += Double(frames)
        }
        let ons = recs.filter { !$0.isEnd && $0.outs != 0 }
        let fillKit = ons.filter { $0.pitch == 81 || $0.pitch == 83 }
        XCTAssertFalse(fillKit.isEmpty, "the fill's KIT-side notes play")
        XCTAssertTrue(fillKit.allSatisfy { $0.kitRank == 0 }, "§5.2 a fill note never marks a kit rank")
        let kitOwn = ons.filter { (60...67).contains(Int($0.pitch)) && $0.isSecondDrum }
        XCTAssertFalse(kitOwn.isEmpty)
        XCTAssertTrue(kitOwn.allSatisfy { [1, 2, 4, 5].contains(Int($0.kitRank)) && Int(l.drumPool![Int($0.kitRank) - 1]) == Int($0.pitch) },
                      "outside the region each kit note names the lit rank it came from")
    }
    private func state(_ l: EuclidLine) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 1, 2, 3, 4])
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        return st
    }
}
