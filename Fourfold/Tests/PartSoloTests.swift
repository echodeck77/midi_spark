//  PartSoloTests.swift — MIX v2 ferry (2026-11-05), §7 / §11 tests 7–9: PER-PART SOLO. The pure decision (`euclideousPartAudible`, `euclideousPartSoloSilences`, `euclideousLaneSilencedBySolo`), the Router through the real engine
//  (the note feed's `part` says which part struck), no stuck notes across solo changes, and the persistence of the latched part mask. A part index is 2·lane + (notes ? 1 : 0), the same as `FourfoldPorts.bus(lane:part:)`.

import XCTest

private final class TrackingEmitter: MIDIEmitter {
    private(set) var last: [Int: UInt8] = [:]
    private(set) var ons = 0, offs = 0
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        let st = b0 & 0xF0
        guard st == 0x90 || st == 0x80 else { return }
        let key = Int(cable) * 128 + Int(b1)
        if st == 0x90 && b2 > 0 { last[key] = 0x90; ons += 1 } else { last[key] = 0x80; offs += 1 }
    }
    var stuck: Int { last.values.filter { $0 != 0x80 }.count }
}

final class PartSoloTests: XCTestCase {
    // MARK: the pure decision

    func testPartAudibleTruthTable() {
        for lane in 0..<4 { for part in 0..<2 {
            for laneMask in UInt8(0)...15 { for partMask in [UInt8(0), 0x01, 0x02, 0x81, 0x55, 0xAA, 0xFF] {
                for muteAudible in [true, false] { for enabled in [true, false] {
                    let anySolo = laneMask != 0 || partMask != 0
                    let heard = (laneMask >> UInt8(lane)) & 1 != 0 || (partMask >> UInt8(2 * lane + part)) & 1 != 0
                    let want = enabled && muteAudible && (!anySolo || heard)
                    XCTAssertEqual(euclideousPartAudible(lane: lane, part: part, laneMask: laneMask, partMask: partMask, muteAudible: muteAudible, enabled: enabled), want,
                                   "lane \(lane) part \(part) laneMask \(laneMask) partMask \(partMask) mute \(muteAudible) enabled \(enabled)")
                } }
            } }
        } }
    }
    func testWithNoPartMaskThePartDecisionIsLaneSoloExactly() {
        for lane in 0..<4 { for solo in UInt8(0)...15 {
            for part in 0..<2 { XCTAssertEqual(euclideousPartSoloSilences(lane: lane, part: part, soloMask: solo, partMask: 0), euclideousSoloSilences(lane: lane, soloMask: solo)) }
            XCTAssertEqual(euclideousLaneSilencedBySolo(lane: lane, soloMask: solo, partMask: 0), euclideousSoloSilences(lane: lane, soloMask: solo))
            for muteAudible in [true, false] { for enabled in [true, false] {
                XCTAssertEqual(euclideousLaneMayStrike(lane: lane, soloMask: solo, muteAudible: muteAudible, enabled: enabled),
                               euclideousLaneMayStrike(lane: lane, soloMask: solo, muteAudible: muteAudible, enabled: enabled, partMask: 0))
            } }
        } }
    }
    func testALaneIsSilencedOnlyWhenNeitherOfItsPartsMaySound() {
        // lane 0's riff alone: lane 0 still sounds (its riff), its notes are silenced, lanes 1–3 are silenced whole
        XCTAssertFalse(euclideousLaneSilencedBySolo(lane: 0, soloMask: 0, partMask: 0b0000_0001))
        XCTAssertTrue(euclideousPartSoloSilences(lane: 0, part: 1, soloMask: 0, partMask: 0b0000_0001))
        for lane in 1..<4 { XCTAssertTrue(euclideousLaneSilencedBySolo(lane: lane, soloMask: 0, partMask: 0b0000_0001), "lane \(lane)") }
        // lane 1 soloed whole + lane 3's notes: audible parts are exactly 2, 3 and 7
        let bits = euclideousSoloSilencedPartBits(soloMask: 0b0010, partMask: 1 << 7)
        XCTAssertEqual(bits, ~UInt8(0b1000_1100))
        XCTAssertEqual(euclideousSoloSilencedPartBits(soloMask: 0, partMask: 0), 0, "no solo: nothing silenced")
        XCTAssertEqual(euclideousPartSoloEffective(latched: 0b0001, held: 0b1000_0010), 0b1000_0011, "latched | held, eight bits")
    }

    // MARK: the Router

    private func lane(rate: ArpRate, steps: Int = 8, notes: UInt8 = 0b0000_0001, gate: Double = 0.5) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: steps, steps: steps, velocityAbsolute: 100, rate: rate, useRiff: true, riffOn: true, sourceMode: .midi)
        l.gate = gate; l.notesOn = true; l.litNotes = notes; l.notesGate = gate
        return l
    }
    private func fourLanes(gate: Double = 0.5) -> [EuclidLine] { [lane(rate: .r1_4, gate: gate), lane(rate: .r1_8, gate: gate), lane(rate: .r1_4, steps: 7, gate: gate), lane(rate: .r1_16, gate: gate)] }
    private func state(_ lines: [EuclidLine], fx: EuclideousFX? = nil, partSnapshot: UInt8? = nil, laneSnapshot: UInt8? = nil) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = lines
        c.paramsA.partSoloMask = partSnapshot
        if let laneSnapshot { c.paramsA.soloMask = laneSnapshot }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        st.euclideousSourcePlan = SourcePlan(midiOctaves: .keep)
        if let fx { st.euclideousFX = fx }
        return st
    }
    private struct Live { var lane: UInt8 = 0, part: UInt8 = 0 }
    /// `beats` of playing windows (480 frames each) then one STOP window; `live(beat)` is the page's live words at each window. Returns every roll record and the emitter's bookkeeping.
    private func play(_ st: PluginState, beats: Double, live: (Double) -> Live? = { _ in nil }) -> (records: [NoteRollRecord], emitter: TrackingEmitter) {
        let box = SnapshotBuilder.build(from: st)
        let router = Router(); var diag = KernelDiag(); let e = TrackingEmitter()
        let pool = NotePool(); for n in [UInt8]([48, 50, 52, 53, 55, 57, 59, 60]) { pool.noteOn(n, velocity: 100, channel: 0) }
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 480
        var ts = 0.0, out: [NoteRollRecord] = []
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            let l = live(beatNow())
            router.process(box: box, pool: pool, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0,
                           euclideousSoloLive: l.map { 0x100 | UInt16($0.lane) } ?? 0, euclideousPartSoloLive: l.map { 0x100 | UInt16($0.part) } ?? 0, out: e, diag: &diag)
            out += router.rollRing.drain()
            ts += Double(frames)
        }
        router.process(box: box, pool: pool, playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        out += router.rollRing.drain()
        return (out, e)
    }
    private func starts(_ r: [NoteRollRecord]) -> [NoteRollRecord] { r.filter { !$0.isEnd } }
    private func parts(_ r: [NoteRollRecord]) -> Set<Int> { Set(starts(r).map { Int($0.part) }) }
    private func beats(_ r: [NoteRollRecord], part: Int, from: Double = 0) -> [Double] { starts(r).filter { Int($0.part) == part && $0.onBeat >= from - 1e-9 }.map { $0.onBeat } }

    func testWithNothingSoloedEveryPartSounds() {
        let r = play(state(fourLanes()), beats: 6).records
        XCTAssertEqual(parts(r), Set(0..<8), "four lanes, riff and notes each")
    }
    func testWithBothMasksZeroTheStreamIsTheSameWhetherThePageHasSpokenOrNot() {
        let silent = play(state(fourLanes()), beats: 8).records
        let spoken = play(state(fourLanes()), beats: 8, live: { _ in Live() }).records
        XCTAssertEqual(starts(silent).map { [$0.part, $0.rank] }, starts(spoken).map { [$0.part, $0.rank] })
        XCTAssertEqual(starts(silent).map { $0.onBeat }, starts(spoken).map { $0.onBeat })
    }
    func testLaneOnesRiffSoloedAloneIsTheOnlyThingThatEmitsAndEverythingElseKeepsWalking() {
        let base = play(state(fourLanes()), beats: 10).records
        let solo = play(state(fourLanes()), beats: 10, live: { _ in Live(lane: 0, part: 0b0000_0001) })
        XCTAssertEqual(parts(solo.records), [0], "only lane 1's riff emits")
        XCTAssertEqual(beats(solo.records, part: 0), beats(base, part: 0), "…and it plays exactly the notes it always did")
        XCTAssertEqual(solo.emitter.stuck, 0)
    }
    func testUnsoloReturnsEveryPartToTheGridAndTheRiffWalkOfANeverSoloedRender() {
        let base = play(state(fourLanes()), beats: 14).records
        let solo = play(state(fourLanes()), beats: 14, live: { b in b < 6 ? Live(lane: 0, part: 0b0000_0001) : Live() }).records
        for part in 1..<8 {
            XCTAssertEqual(beats(solo, part: part, from: 6.2), beats(base, part: part, from: 6.2), "part \(part): the next note-ons land where the never-soloed render has them")
        }
        // the riff walk kept going while silenced: the rank each hit reads after the solo is the one the baseline reads
        let rank = { (r: [NoteRollRecord], part: Int) in self.starts(r).filter { Int($0.part) == part && $0.onBeat >= 6.2 - 1e-9 }.map { $0.rank } }
        for part in [2, 4, 6] { XCTAssertEqual(rank(solo, part), rank(base, part), "part \(part) (a riff part) kept its walk") }
        for part in 1..<8 { XCTAssertTrue(beats(solo, part: part).allSatisfy { $0 >= 5.99 }, "part \(part) was silent while lane 1's riff was soloed") }
    }
    func testAHeldPartSoloForTwoBarsSilencesTheRestForTwoBarsAndThenLetsGo() {
        let base = play(state(fourLanes()), beats: 16).records
        let held = play(state(fourLanes()), beats: 16, live: { b in b >= 4 && b < 12 ? Live(lane: 0, part: 1 << 5) : Live() }).records   // lane 2's notes (part 5)
        let during = starts(held).filter { $0.onBeat >= 4.05 && $0.onBeat < 11.95 }
        XCTAssertEqual(Set(during.map { Int($0.part) }), [5], "only lane 3's notes sound during the hold (part 5 = lane 2 index, notes)")
        XCTAssertEqual(beats(held, part: 0, from: 12.1), beats(base, part: 0, from: 12.1), "and lane 1 is back on its grid afterwards")
        XCTAssertGreaterThanOrEqual(parts(starts(held).filter { $0.onBeat >= 12.1 }).count, 8 - 0, "every part sounds again")
    }
    func testLaneSoloAndPartSoloTogetherHearTheUnion() {
        let r = play(state(fourLanes()), beats: 8, live: { _ in Live(lane: 0b0010, part: 1 << 7) }).records
        XCTAssertEqual(parts(r), [2, 3, 7], "lane 2 whole (parts 2 and 3) plus lane 4's notes (part 7)")
    }
    func testASnapshotMaskIsTheFallbackWhenThePageHasNotSpoken() {
        let r = play(state(fourLanes(), partSnapshot: 1 << 4), beats: 6).records   // lane 3's riff, from the snapshot alone
        XCTAssertEqual(parts(r), [4])
    }
    func testASilencedPartKeepsAHocketPassedLineFromSoundingOnIt() {
        // lane 1's riff (output 1) passes onto lane 2's riff output (output 3) by a PASS rule; with lane 2's riff part silenced by a part solo (lane 1's riff soloed), nothing is left to hear except lane 1's own riff
        var st = state(fourLanes())
        let rule = HocketRule(mode: .pass, main: [1], alt: [3])
        st.hocketRules = HocketRuleSet([rule])
        let r = play(st, beats: 8, live: { _ in Live(lane: 0, part: 0b0000_0001) })
        XCTAssertTrue(parts(r.records).isSubset(of: [0]), "no part but lane 1's riff emits: \(parts(r.records))")
        XCTAssertEqual(r.emitter.stuck, 0)
    }

    func testNoStuckNotesAcrossSoloChangesWithTiesRatchetsAndTheTopGate() {
        var fx = EuclideousFX(); fx.cells[0 * 8 + 1] = 3; fx.cells[0 * 8 + 4] = 2     // RATCH row: ×3 on riff column 2, ×2 on column 5
        for seed in 1...40 {
            var rng = SplitMix64(seed: UInt64(seed) &* 0x9E37_79B9)
            let changeEvery = 0.17 + Double(rng.next() % 90) / 100
            var table: [(Double, Live)] = []
            var t = 0.0
            while t < 22 {
                let laneBits = UInt8(truncatingIfNeeded: rng.next() % 16), laneOn: UInt8 = rng.next() % 3 == 0 ? 0x0F : 0
                let partBits = UInt8(truncatingIfNeeded: rng.next()), partOn: UInt8 = rng.next() % 2 == 0 ? 0xFF : 0
                table.append((t, Live(lane: laneBits & laneOn, part: partBits & partOn)))
                t += changeEvery
            }
            let st = state(fourLanes(gate: 0.99), fx: fx)
            let r = play(st, beats: 22, live: { b in table.last(where: { $0.0 <= b })?.1 })
            XCTAssertEqual(r.emitter.stuck, 0, "seed \(seed): a note was left sounding after the stop")
        }
    }

    // MARK: ONE SOLO (2026-11-05) — the lane SOLO tile and the MIX S buttons are views of the same eight bits

    func testALanesBitsAreItsTwoPartBits() {
        XCTAssertEqual(euclideousSoloLaneBits(0b0001), 0b0000_0011); XCTAssertEqual(euclideousSoloLaneBits(0b0100), 0b0011_0000); XCTAssertEqual(euclideousSoloLaneBits(0b1010), 0b1100_1100)
        XCTAssertEqual(euclideousSoloLaneBits(0), 0); XCTAssertEqual(euclideousSoloLaneBits(0x0F), 0xFF)
        XCTAssertEqual(euclideousSoloFold(laneMask: 0b0010, partMask: 0b0100_0001), 0b0100_1101, "an old lane mask is its two part bits OR the part mask")
    }
    func testTheLaneTilesLightFollowsTheTwoPartBits() {
        XCTAssertEqual(euclideousLaneSoloState(lane: 1, parts: 0), .off)
        XCTAssertEqual(euclideousLaneSoloState(lane: 1, parts: 0b0000_0100), .riffOnly, "lane 2's riff alone: the light is half-lit")
        XCTAssertEqual(euclideousLaneSoloState(lane: 1, parts: 0b0000_1000), .notesOnly)
        XCTAssertEqual(euclideousLaneSoloState(lane: 1, parts: 0b0000_1100), .both)
        XCTAssertEqual(euclideousLaneSoloState(lane: 0, parts: 0b1111_1100), .off, "another lane's bits light nothing")
        XCTAssertEqual(euclideousLaneSoloState(lane: 9, parts: 0xFF), .off)
        XCTAssertEqual(euclideousSoloAccessibilityValue(state: .both), "on"); XCTAssertEqual(euclideousSoloAccessibilityValue(state: .off), "off")
        XCTAssertEqual(euclideousSoloAccessibilityValue(state: .riffOnly), "riff only"); XCTAssertEqual(euclideousSoloAccessibilityValue(state: .notesOnly), "notes only")
    }
    func testATapOnTheLaneTileCompletesAHalfLitLightAndClearsAFullOne() {
        XCTAssertEqual(euclideousLaneSoloTap(parts: 0, lane: 2), 0b0011_0000, "off → both parts")
        XCTAssertEqual(euclideousLaneSoloTap(parts: 0b0001_0000, lane: 2), 0b0011_0000, "only the riff → both")
        XCTAssertEqual(euclideousLaneSoloTap(parts: 0b0010_0000, lane: 2), 0b0011_0000, "only the notes → both")
        XCTAssertEqual(euclideousLaneSoloTap(parts: 0b0011_0000, lane: 2), 0, "both → cleared")
        XCTAssertEqual(euclideousLaneSoloTap(parts: 0b0111_0101, lane: 2), 0b0100_0101, "another lane's bits are left alone")
        XCTAssertEqual(euclideousLaneSoloTap(parts: 0b0101, lane: 7), 0b0101)
        // the round trip the user asked for: lane SOLO on → both S lit; one S off → the light is half-lit
        let on = euclideousLaneSoloTap(parts: 0, lane: 0)
        XCTAssertEqual(euclideousLaneSoloState(lane: 0, parts: on), .both); XCTAssertEqual(on & 1, 1); XCTAssertEqual(on & 2, 2)
        XCTAssertEqual(euclideousLaneSoloState(lane: 0, parts: on ^ 1), .notesOnly, "the riff's S switched off on MIX")
    }
    func testWhatTheButtonsShowFoldsAnOldLaneMaskInAndLeavesAFingerOut() {
        XCTAssertEqual(euclideousSoloShownParts(laneLatched: 0b0010, partLatched: 0b0000_0001), 0b0000_1101)
        XCTAssertEqual(euclideousSoloShownParts(laneLatched: 0, partLatched: 0, partHeld: 0b0100), 0b0100, "a held S lights its lane's half light")
        XCTAssertEqual(euclideousSoloShownParts(laneLatched: 0, partLatched: 0b0001), 0b0001)
    }
    func testTheHalfLitLookNeverOverridesAHoldOrAFullLatch() {
        XCTAssertEqual(euclideousSoloButtonLook(latched: false, heldLook: false, partial: true), .partial)
        XCTAssertEqual(euclideousSoloButtonLook(latched: true, heldLook: false, partial: true), .latched)
        XCTAssertEqual(euclideousSoloButtonLook(latched: false, heldLook: true, partial: true), .held)
        XCTAssertEqual(euclideousSoloButtonLook(latched: false, heldLook: false), .off, "the old two-argument call is unchanged")
    }
    func testAnOldDocumentsLaneSoloFoldsIntoThePartBitsAtLoadAndOnlyOnce() throws {
        var doc = PluginState(machines: machineIDs.map { Machine(machineID: $0, type: .arp) }, scenes: [SceneState.empty()])
        doc.euclideousSoloMask = 0b0101; doc.euclideousPartSoloMask = 0b1000_0000
        var d = doc; d.normalizeSoloAtLoad()
        XCTAssertNil(d.euclideousSoloMask); XCTAssertEqual(d.euclideousPartSoloMask, 0xB3, "lanes 1 and 3 → bits 0,1,4,5, plus lane 4's notes")
        var again = d; again.normalizeSoloAtLoad(); XCTAssertEqual(again.euclideousPartSoloMask, d.euclideousPartSoloMask); XCTAssertNil(again.euclideousSoloMask)
        var bare = PluginState(machines: doc.machines, scenes: doc.scenes); bare.normalizeSoloAtLoad()
        XCTAssertNil(bare.euclideousPartSoloMask); XCTAssertNil(bare.euclideousSoloMask, "a document with no solo is untouched")
        // through the preset codec (the session setter calls the same function)
        var saved = doc; saved.euclideousPartSoloMask = nil; saved.euclideousSoloMask = 0b0010
        let back = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(saved))))
        XCTAssertNil(back.euclideousSoloMask); XCTAssertEqual(back.euclideousPartSoloMask, 0b0000_1100, "an old preset's lane 2 solo is its two part bits")
    }
    func testAnOldLaneMaskAndItsFoldedPartMaskPlayTheSameEventForEvent() {
        for lane in 0..<4 {
            let bit = UInt8(1 << lane)
            let old = play(state(fourLanes(), laneSnapshot: bit), beats: 10)
            let folded = play(state(fourLanes(), partSnapshot: euclideousSoloLaneBits(bit)), beats: 10)
            XCTAssertFalse(starts(old.records).isEmpty, "lane \(lane + 1): something sounds")
            XCTAssertEqual(parts(old.records), [2 * lane, 2 * lane + 1], "lane \(lane + 1) soloed: exactly its two parts sound")
            XCTAssertEqual(starts(old.records).map { [$0.onBeat, Double($0.part), Double($0.rank)] }, starts(folded.records).map { [$0.onBeat, Double($0.part), Double($0.rank)] }, "lane \(lane + 1): the folded mask sounds exactly as the lane mask did")
            XCTAssertEqual(old.emitter.ons, folded.emitter.ons); XCTAssertEqual(folded.emitter.stuck, 0)
        }
    }

    // MARK: OCT (MIX v2 §11 test 6, engine half)

    private final class LogEmitter: MIDIEmitter {
        var events: [(ts: Int64, on: Bool, note: UInt8, cable: UInt8)] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
            let st = b0 & 0xF0
            guard st == 0x90 || st == 0x80 else { return }
            events.append((sampleTime, st == 0x90 && b2 > 0, b1, cable))
        }
    }
    /// Changing a part's OCT while a note sounds: the note ends at the pitch it started on (no stuck note), and the NEXT note-on is an octave up. Both the riff's and the notes part's field, as the five boxes write them.
    func testChangingTheOctaveMidNoteEndsTheSoundingNoteAtItsStartingPitchAndMovesTheNextNoteOnByAnOctave() {
        for notesPart in [false, true] {
            var lines = fourLanes(gate: 0.9).enumerated().map { (i, l) -> EuclidLine in var l = l; l.enabled = i == 0; if notesPart { l.riffOn = false } else { l.notesOn = false }
                l.riffGateShort = .s8d; l.riffGateLong = .s8d; l.stackGateShort = .s8d; l.stackGateLong = .s8d; return l }   // GATE TAB: 0.75-beat notes, so one is sounding at the switch
            let st0 = state(lines)
            if notesPart { lines[0].octave = 1 } else { lines[0].riffOctave = 1 }
            let st1 = state(lines)
            let box0 = SnapshotBuilder.build(from: st0), box1 = SnapshotBuilder.build(from: st1)
            let router = Router(); var diag = KernelDiag(); let e = LogEmitter()
            let pool = NotePool(); for n in [UInt8]([48, 50, 52, 53, 55, 57, 59, 60]) { pool.noteOn(n, velocity: 100, channel: 0) }
            let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 480
            var ts = 0.0
            func beatNow() -> Double { ts * tempo / 60.0 / sr }
            var switchSample: Int64 = -1
            while beatNow() < 7 {
                if switchSample < 0 && beatNow() >= 2.5 { switchSample = Int64(ts) }
                router.process(box: switchSample < 0 ? box0 : box1, pool: pool, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
                ts += Double(frames)
            }
            router.process(box: box1, pool: pool, playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
            let ons = e.events.filter { $0.on }, offs = e.events.filter { !$0.on }
            let oldOctave = Set<UInt8>([48, 50, 52, 53, 55, 57, 59, 60]), up = Set(oldOctave.map { $0 + 12 })
            let before = ons.filter { $0.ts < switchSample }, after = ons.filter { $0.ts >= switchSample }
            XCTAssertFalse(before.isEmpty, "notesPart \(notesPart): nothing sounded before the change"); XCTAssertFalse(after.isEmpty, "notesPart \(notesPart): nothing sounded after it")
            XCTAssertTrue(before.allSatisfy { oldOctave.contains($0.note) }, "notesPart \(notesPart): the notes before the change are the pool's own")
            XCTAssertTrue(after.allSatisfy { up.contains($0.note) }, "notesPart \(notesPart): every note after the change is an octave up: \(after.map { $0.note })")
            let carried = ons.last(where: { $0.ts < switchSample })
            XCTAssertNotNil(carried, "a note was sounding across the change")
            if let c = carried { XCTAssertTrue(offs.contains { $0.ts >= switchSample && $0.note == c.note && $0.cable == c.cable }, "notesPart \(notesPart): the sounding note ended at the pitch it started on (\(c.note))") }
            var open: [Int: Int] = [:]
            for ev in e.events { open[Int(ev.cable) * 128 + Int(ev.note), default: 0] += ev.on ? 1 : -1 }
            XCTAssertTrue(open.values.allSatisfy { $0 == 0 }, "notesPart \(notesPart): every note-on has its note-off at the same pitch — nothing stuck: \(open.filter { $0.value != 0 })")
        }
    }

    // MARK: persistence

    func testThePartMaskRoundTripsAndNilMeansNone() throws {
        var d = PluginState(machines: [], scenes: [])
        XCTAssertNil(d.euclideousPartSoloMask); XCTAssertEqual(d.euclideousPartSoloMaskResolved, 0)
        d.euclideousPartSoloMask = 0xA5
        let back = try JSONDecoder().decode(PluginState.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(back.euclideousPartSoloMask, 0xA5); XCTAssertEqual(back.euclideousPartSoloMaskResolved, 0xA5)
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d)) as! [String: Any]
        old.removeValue(forKey: "euclideousPartSoloMask")
        let legacy = try JSONDecoder().decode(PluginState.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(legacy.euclideousPartSoloMask, "a document from before this ferry decodes with no part solo")
        XCTAssertEqual(legacy.euclideousPartSoloMaskResolved, 0)
        XCTAssertFalse(String(data: try JSONEncoder().encode(d), encoding: .utf8)!.lowercased().contains("held"), "the held mask is UI state and is never encoded")
    }
    func testTheSnapshotCarriesThePartMaskAndOtherwiseZero() {
        XCTAssertEqual(SnapshotBuilder.build(from: state(fourLanes(), partSnapshot: 0b0110_0001)).cells[Snap.euclideousRow].procs[0].partSoloMask, 0b0110_0001)
        XCTAssertEqual(SnapshotBuilder.build(from: state(fourLanes())).cells[Snap.euclideousRow].procs[0].partSoloMask, 0)
        let c = FourfoldCompose.chain(FourfoldCompose.Input(lines: fourLanes(), riff: EuclideousRiff(), riffs: [], activeRiff: 0, soloMask: 0, locks: [], lockRevs: 0, partSoloMask: 0x12))
        XCTAssertEqual(c[0].params.partSoloMask, 0x12)
        XCTAssertNil(FourfoldCompose.chain(FourfoldCompose.Input(lines: fourLanes(), riff: EuclideousRiff(), riffs: [], activeRiff: 0, soloMask: 0, locks: [], lockRevs: 0))[0].params.partSoloMask, "0 composes as nil: a pre-feature chain")
    }

    // MARK: DRUM lane — the two drums solo independently (Paul 2026-12-03)

    /// Four lanes with lane 1 a LAYER drum: every hit sounds the MAIN drum (38, PLAY DRUM / riff part 0) AND the SECOND drum
    /// (50, PLAY SWAP / notes part 1). MIX DRUMS (2026-12-03, §1.2): the second drum now routes to the NOTES part/bus (not the
    /// riff), so the feed files it under part 1. The other three lanes are the usual melodic ones.
    private func layeredDrumFourLanes() -> [EuclidLine] {
        var lines = fourLanes()
        var d = EuclidLine(target: 0, pulses: 8, steps: 8, velocityAbsolute: 100, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        d.gate = 0.5; d.laneMode = .drum; d.drumNote = 38
        d.notesOn = true                                                                       // PLAY SWAP on (gates the second drum)
        d.swapOn = true; d.swapMode = .layer; d.swapNote = 50; d.swapOf = 1; d.swapHits = 1    // every hit = main 38 + second 50
        lines[0] = d
        return lines
    }
    func testHoldingPlaySwapSolosTheSecondDrumAndPlayDrumTheMainOnADrumLane() {
        let lines = layeredDrumFourLanes()
        // no solo (MIX DRUMS §1.2): the MAIN drum files under the riff part (0), the SECOND drum under the notes part (1)
        let none = starts(play(state(lines), beats: 6).records)
        XCTAssertTrue(none.contains { Int($0.part) == 0 && !$0.isSecondDrum }, "no solo: the main drum on the riff part")
        XCTAssertTrue(none.contains { Int($0.part) == 1 && $0.isSecondDrum }, "no solo: the second drum on the notes part")
        // hold PLAY SWAP — the notes part of lane 1 (bit 1): ONLY the second drum survives (the main and every other lane drop)
        let swap = play(state(lines), beats: 6, live: { _ in Live(lane: 0, part: 1 << 1) })
        let swapHits = starts(swap.records)
        XCTAssertFalse(swapHits.isEmpty, "the second drum still sounds while PLAY SWAP is held")
        XCTAssertTrue(swapHits.allSatisfy { $0.isSecondDrum }, "PLAY SWAP held: only the second drum — no main, no other lane")
        XCTAssertEqual(swap.emitter.stuck, 0)
        // hold PLAY DRUM — the riff part of lane 1 (bit 0): ONLY the main drum survives
        let main = play(state(lines), beats: 6, live: { _ in Live(lane: 0, part: 1 << 0) })
        let mainHits = starts(main.records)
        XCTAssertFalse(mainHits.isEmpty, "the main drum still sounds while PLAY DRUM is held")
        XCTAssertTrue(mainHits.allSatisfy { !$0.isSecondDrum }, "PLAY DRUM held: only the main drum")
        XCTAssertEqual(main.emitter.stuck, 0)
    }
}

private struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
