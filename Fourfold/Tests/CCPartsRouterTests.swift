//  CCPartsRouterTests.swift — CC PARTS (Docs/ferry-cc-parts.md) §8 tests 11 to 14, and the engine's side of 4 and 6 to 10: what the Router SENDS for a slot that follows a part.
//  The pure functions are held to the engine's notes in `CCPartsModelTests`; here the engine's CC stream is held to the pure functions (`assertTheEngineSendsTheTrace`), and to its own notes for the order (§4).

import XCTest

final class CCPartsRouterTests: XCTestCase {
    private typealias A = CCPartsAsSavedTests
    private typealias M = CCPartsModelTests
    private typealias G = GateModesAsSavedTests
    private typealias O = OutGridAsSavedTests
    private static let samplesPerBeat = 24_000.0

    // MARK: helpers

    struct Sent: Equatable { var t: Int64; var index: Int; var value: Int; var channel: Int }
    /// The values sent for controller `number` on a cable (0 = ALL, 1 = A … 4 = D), with each message's place in the stream.
    static func sent(_ e: GateModesAsSavedTests.Rec, cable: UInt8, number: Int) -> [Sent] {
        e.ev.enumerated().compactMap { i, m in m.cable == cable && m.a & 0xF0 == 0xB0 && Int(m.b) == number ? Sent(t: m.t, index: i, value: Int(m.c), channel: Int(m.a & 0x0F)) : nil }
    }
    private static func sample(_ beat: Double) -> Int64 { Int64((beat * samplesPerBeat).rounded(.down)) }
    /// The value standing at sample `s`: the latest message by its own time (and, among those of one sample, the last sent).
    static func held(_ list: [Sent], _ s: Int64) -> Int? { list.filter { $0.t <= s }.max { ($0.t, $0.index) < ($1.t, $1.index) }?.value }
    /// One slot set on an otherwise default set.
    static func slots(_ k: Int, _ cc: EmitterCC) -> EmitterCCSet { var s = EmitterCCSet(); s[k] = cc; return s }
    private static func routes(_ d: PluginState) -> SIMD4<UInt8> {
        var r = SIMD4<UInt8>(repeating: 0); let lines = d.euclideousLinesResolved
        for i in 0..<min(4, lines.count) { r[i] = (lines[i].riffOutMaskResolved(lane: i) | lines[i].notesOutMaskResolved(lane: i)) & 0x0F }
        return r
    }
    /// The slot's part events as the page's functions give them, for `bars` bars and the hit after them.
    static func events(_ d: PluginState, slot k: Int, bars: Int) -> (cfg: EmitterCCCfg, kind: EuclideousCCValueKind, events: [EmitterCCPartEvent]) {
        let cc = d.euclideousEmitterCCsResolved[k], cfg = EmitterCCCfg(cc)
        let lane = euclideousCCDriver(emitter: k / 4, slot: k % 4, driverLane: cc.driverLane, laneRoutes: routes(d)) - 1
        let v = M.lane(d, lane), kind = euclideousCCValueKind(mode: cfg.valueMode, walk: cfg.walkValue, second: cfg.second, drum: v.isDrum)
        let last = Int64((Double(bars) * 4 / v.cfg.sub).rounded()) + Int64(v.cycleLen * 5)
        let hits = euclideousCCPartHits(v, second: cfg.second, ticks: 0...last)
        return (cfg, kind, emitterCCPartEvents(cfg: cfg, kind: kind, hits: hits, lane: lane, span: cfg.second ? .full : emitterCCRiffSpan(ranks: v.ranks, count: 8)))
    }
    /// Test 12's comparison: every value the page's functions give a hit is what the engine holds on that hit's sample, and every message the engine sends is on the page's curve at its own time.
    @discardableResult
    private func assertTheEngineSendsTheTrace(_ d: PluginState, slot k: Int, bars: Int = 8, frames: UInt32 = 256, _ name: String, file: StaticString = #filePath, line: UInt = #line) -> [Sent] {
        let x = Self.events(d, slot: k, bars: bars), cc = d.euclideousEmitterCCsResolved[k]
        let e = A.render([(d, Double(bars) * 4)], frames: frames), own = Self.sent(e, cable: UInt8(k / 4 + 1), number: cc.ccNumber), all = Self.sent(e, cable: 0, number: cc.ccNumber)
        XCTAssertEqual(own.map { [$0.t, Int64($0.value)] }, all.map { [$0.t, Int64($0.value)] }, "\(name): the ALL cable carries what the output's own does", file: file, line: line)
        func held(_ s: Int64) -> Int? { Self.held(own, s) }
        let end = Double(bars) * 4
        var checked = 0, failures = 0
        for ev in x.events where ev.beat < end - 0.05 {
            guard let v = ev.value else { continue }
            let got = held(Self.sample(ev.beat) + 2); checked += 1
            if got != v, failures < 6 { failures += 1; XCTFail("\(name): the hit at beat \(ev.beat) carries \(v); the engine holds \(got.map(String.init) ?? "nothing")", file: file, line: line) }
        }
        for m in own where Double(m.t) / Self.samplesPerBeat < end - 0.05 {
            let near = [-2, -1, 0, 1, 2].compactMap { emitterCCPartOutput(cfg: x.cfg, kind: x.kind, events: x.events, at: Double(m.t + Int64($0)) / Self.samplesPerBeat)?.value }
            if !near.contains(where: { abs($0 - m.value) <= 1 }), failures < 12 { failures += 1; XCTFail("\(name): the engine sent \(m.value) at beat \(Double(m.t) / Self.samplesPerBeat); the curve is at \(near) there", file: file, line: line) }
        }
        XCTAssertGreaterThan(checked, 2, "\(name): too few hits with a value to prove anything", file: file, line: line)
        XCTAssertFalse(own.isEmpty, "\(name): the slot sent nothing", file: file, line: line)
        return own
    }
    private static func melodic(_ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, cc: EmitterCC, slot: Int = 0, state: @escaping (inout PluginState) -> Void = { _ in }) -> PluginState {
        O.doc(drum: false, { l, i in l.notesRing = nil; lane(&l, i) }) { $0.euclideousEmitterCCs = slots(slot, cc); $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 0, 5, 3, 0, 8, 2, 6]); state(&$0) }
    }
    private static func drum(_ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, cc: EmitterCC, slot: Int = 0, state: @escaping (inout PluginState) -> Void = { _ in }) -> PluginState {
        O.doc(drum: true, lane) { $0.euclideousEmitterCCs = slots(slot, cc); state(&$0) }
    }

    // MARK: test 4, on the engine

    func testAGateGridOnADrumLaneOfElevenHitsIsWhatIsSent() {
        let cc = EmitterCC(on: true, ccNumber: 20, high: 118, low: 12, hold: 100, driverLane: 1, walkValue: .gate)
        let d = Self.drum({ l, i in l.steps = 16; l.pulses = i == 0 ? 11 : 0; l.rate = .r1_16; l.drumGateEvery = .hit; l.drumGateLen = 8; l.drumGateDirection = .forward }, cc: cc) { $0.gateGrid = [1, 2, 1, 4, 1, 1, 3, 1] }
        let own = assertTheEngineSendsTheTrace(d, slot: 0, bars: 2, "gate grid")
        // the first bar's hits, each with the value that stands on its sample
        let v = M.lane(d, 0), hits = euclideousCCPartHits(v, second: false, ticks: 0...15)
        XCTAssertEqual(hits.map { h in Self.held(own, Self.sample(h.beat) + 2) }, [12, 47, 12, 118, 12, 12, 83, 12, 12, 47, 12])
    }

    // MARK: tests 5 to 9, on the engine: every part and every value

    private static let kinds: [(String, EmitterCCValueMode, EmitterCCWalkValue?)] = [("hits", .hits, nil), ("riff", .riff, nil), ("vel", .hits, .vel), ("gate", .hits, .gate), ("ping", .pingPong, nil), ("climb", .climb, nil)]
    private static func walks(_ l: inout EuclidLine, _ i: Int, drum: Bool) {
        let dirs: [RiffDir] = [.forward, .reverse, .pingpong, .forward], every: [EuclideousDrumRiffEvery] = [.hit, .step, .s8, .hit]
        if drum {
            l.riffDir = dirs[i]; l.drumRiffEvery = every[i]; l.riffLength = [8, 5, 7, 3][i]; l.kitRiffDirection = dirs[(i + 1) % 4]; l.kitRiffEvery = every[(i + 2) % 4]; l.kitRiffLen = [6, 8, 4, 7][i]; l.kitRiffFlip = i % 2 == 1
            l.drumGateDirection = dirs[(i + 2) % 4]; l.drumGateEvery = every[(i + 1) % 4]; l.drumGateLen = [5, 8, 6, 8][i]; l.drumGateFlip = i % 2 == 0; l.kitGateEvery = every[(i + 3) % 4]; l.kitGateLen = [8, 7, 8, 4][i]; l.kitGateStride = [2, 1, 1, 3][i]
        } else {
            l.riffVelDirection = dirs[i]; l.riffVelEvery = every[i]; l.riffVelLen = [8, 5, 7, 3][i]; l.stackVelDirection = dirs[(i + 1) % 4]; l.stackVelEvery = every[(i + 2) % 4]; l.stackVelLen = [6, 8, 4, 7][i]; l.stackVelFlip = i % 2 == 1
            l.riffGateDirection = dirs[(i + 2) % 4]; l.riffGateEvery = every[(i + 1) % 4]; l.riffGateLen = [5, 8, 6, 8][i]; l.riffGateFlip = i % 2 == 0; l.stackGateEvery = every[(i + 3) % 4]; l.stackGateLen = [8, 7, 8, 4][i]; l.stackGateStride = [2, 1, 1, 3][i]
        }
    }
    private static let grids: (inout PluginState) -> Void = { $0.velocityLevels = [1, 4, 2, 3, 4, 1, 3, 2]; $0.gateGrid = [2, 1, 4, 3, 1, 4, 2, 3] }

    func testEveryPartAndValueIsSentAsThePageDrawsIt() {
        for drum in [false, true] {
            for lane in 0..<2 {
                for second in [false, true] {
                    for (n, mode, walk) in Self.kinds {
                        for (shape, hold, ramp, to) in [("step", 100, 0, EmitterCCTo.rest), ("fall", 20, 60, .rest), ("glide", 0, 100, .next)] {
                            let cc = EmitterCC(on: true, ccNumber: 30, valueMode: mode, high: 118, low: 12, hold: hold, ramp: ramp, to: to, curve: .lin, passes: 2, driverLane: lane + 1, part: second ? .second : .first, walkValue: walk)
                            let d = drum ? Self.drum({ l, i in Self.walks(&l, i, drum: true); l.swapOn = true; l.swapMode = i == 0 ? .layer : .swap; l.swapOf = 3; l.swapHits = 2; l.swapDelay = UInt8(i) }, cc: cc, slot: 5, state: Self.grids)
                                         : Self.melodic({ l, i in Self.walks(&l, i, drum: false); l.notesWhen = [0b11, 0b01][i % 2]; l.notesGaps = i == 1; l.notesLitOrder = [2, 4, 7]; l.notesVoicesChain = [EuclideousVoicesChip(value: [.all, .one][i % 2])] }, cc: cc, slot: 5, state: Self.grids)
                            // (§3.7: RIFF on the KIT plays as HITS; on the DRUM it reads the session's riff as it did before the ferry, 8 7 6 5 where none is written)
                            assertTheEngineSendsTheTrace(d, slot: 5, "\(drum ? "drum" : "melodic") lane \(lane + 1) \(euclideousCCPartName(second: second, drum: drum)) \(n) \(shape)")
                        }
                    }
                }
            }
        }
    }
    func testASlotOnAStackFiresOnTheStacksStepsAndTheRiffsSlotDoesNotChange() {
        // slot a follows lane 1's RIFF as slots always did; slot b its STACK, in the gaps too
        let riff = EmitterCC(on: true, ccNumber: 40, valueMode: .riff, high: 110, low: 20, hold: 30, ramp: 50, to: .next, driverLane: 1)
        let stack = EmitterCC(on: true, ccNumber: 41, valueMode: .pingPong, high: 100, low: 0, hold: 100, driverLane: 1, part: .second)
        func doc(_ both: Bool) -> PluginState {
            O.doc(drum: false, { l, i in l.notesRing = nil; l.octave = 2; if i == 0 { l.notesWhen = 0b10; l.notesGaps = true; l.riffOutMask = 0b0001; l.notesOutMask = 0b0010 } else { l.riffOutMask = 0b0100; l.notesOutMask = 0b1000 } }) {
                var s = EmitterCCSet(); s[0] = riff; if both { s[1] = stack }; $0.euclideousEmitterCCs = s; $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 0, 5, 3, 0, 8, 2, 0])
            }
        }
        let alone = A.render([(doc(false), 32)], frames: 256), both = A.render([(doc(true), 32)], frames: 256)
        XCTAssertEqual(Self.sent(alone, cable: 1, number: 40).map { [$0.t, Int64($0.value)] }, Self.sent(both, cable: 1, number: 40).map { [$0.t, Int64($0.value)] }, "the RIFF's slot sends what it sent")
        // the stack's slot changes on every stack step (PING) and nowhere else: its messages are on the stack's notes' samples
        let stackNotes = Set(M.notes(both, cable: 2).map { $0.t }), ping = Self.sent(both, cable: 1, number: 41)
        XCTAssertGreaterThan(ping.count, 40); XCTAssertGreaterThan(stackNotes.count, 40)
        for m in ping { XCTAssertTrue(stackNotes.contains(m.t), "a message of the stack's slot at \(m.t), where the stack plays nothing") }
        XCTAssertEqual(ping.filter { $0.t < 32 * 24_000 - 4 }.count, stackNotes.filter { $0 < 32 * 24_000 - 4 }.count, "one change a stack step")
        let riffNotes = Set(M.notes(both, cable: 1).map { $0.t })
        XCTAssertTrue(ping.contains { !riffNotes.contains($0.t) }, "the stack moves its slot in the gaps, where the riff plays nothing")
    }
    func testASlotOnAKitFiresWhereTheKitsNoteIsDueAndNeverWithTheKitOff() {
        let cc = EmitterCC(on: true, ccNumber: 50, valueMode: .pingPong, high: 100, low: 0, hold: 100, driverLane: 1, part: .second)
        func doc(_ edit: @escaping (inout EuclidLine) -> Void) -> PluginState {
            Self.drum({ l, i in l.steps = 16; l.pulses = [7, 5, 0, 0][i]; l.swapOn = true; l.swapOf = 5; l.swapHits = 2; l.riffOutMask = i == 0 ? 0b0001 : 0; l.notesOutMask = i == 0 ? 0b0010 : 0; if i == 0 { edit(&l) } }, cc: cc)
        }
        for (n, edit) in [("layer", { (l: inout EuclidLine) in l.swapMode = .layer }), ("swap offset 1 delay 3", { l in l.swapMode = .swap; l.swapOffset = 1; l.swapDelay = 3 }),
                          ("misses", { l in l.swapMode = .layer; l.swapCount = .misses; l.swapMissInner = true; l.swapMissOuter = true }), ("passes", { l in l.swapMode = .swap; l.swapCount = .passes; l.swapPassFirst = true; l.swapPassLast = true })] {
            let e = A.render([(doc(edit), 32)], frames: 256), kit = Set(M.notes(e, cable: 2).map { $0.t }), ping = Self.sent(e, cable: 1, number: 50)
            XCTAssertGreaterThan(kit.count, 6, n)
            for m in ping { XCTAssertTrue(kit.contains(m.t), "\(n): a message at \(m.t), where the kit plays nothing") }
            XCTAssertEqual(ping.filter { $0.t < 32 * 24_000 - 4 }.count, kit.filter { $0 < 32 * 24_000 - 4 }.count, "\(n): one change a kit note")
        }
        XCTAssertTrue(Self.sent(A.render([(doc { $0.swapOn = false }, 32)], frames: 256), cable: 1, number: 50).isEmpty, "SWAP | LAYER off: the kit has no hits")
    }
    func testAStackSlotInADrumSessionPlaysAsHitsFromTheKit() {
        // §3.7: the stored value is RIFF (STACK as a value); on a DRUM lane it is HITS on the kit's notes
        let stack = EmitterCC(on: true, ccNumber: 60, valueMode: .riff, high: 116, low: 30, hold: 25, ramp: 50, curve: .lin, driverLane: 1, part: .second)
        var hits = stack; hits.valueMode = .hits
        func doc(_ cc: EmitterCC) -> PluginState { Self.drum({ l, i in l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 1 }, cc: cc) }
        let a = A.render([(doc(stack), 16)], frames: 256), b = A.render([(doc(hits), 16)], frames: 256)
        XCTAssertEqual(a.hash, b.hash); XCTAssertGreaterThan(Self.sent(a, cable: 1, number: 60).count, 20)
        XCTAssertEqual(Self.sent(a, cable: 1, number: 60).map { $0.value }.max(), 116)
    }
    func testARiffSlotOnADrumLaneKeepsWhatItSent() {
        // §3.7: a slot already on RIFF in a DRUM session. With the DRUM tile picked (the part stored: a new-order slot) its values and their times are the built slot's; only their place among the notes of a sample differs.
        for to in [EmitterCCTo.rest, .next] {
            func doc(_ part: EmitterCCPart?) -> PluginState {
                Self.drum({ l, i in l.riffLength = [8, 5, 7, 3][i]; l.riffDir = [.forward, .reverse, .pingpong, .forward][i]; l.swapOn = true; l.swapMode = .swap; l.swapOf = 3; l.swapHits = 1 },
                          cc: EmitterCC(on: true, ccNumber: 62, valueMode: .riff, high: 110, low: 15, hold: 20, ramp: 60, to: to, driverLane: 2, part: part)) { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 0, 5, 3, 0, 8, 2, 6]) }
            }
            let old = Self.sent(A.render([(doc(nil), 16)], frames: 256), cable: 1, number: 62), new = Self.sent(A.render([(doc(.first), 16)], frames: 256), cable: 1, number: 62)
            XCTAssertEqual(old.map { [$0.t, Int64($0.value)] }, new.map { [$0.t, Int64($0.value)] }); XCTAssertGreaterThan(Set(old.map { $0.value }).count, 5)
        }
    }
    func testStackAsAValueIsTheHighestRankStruck() {
        let cc = EmitterCC(on: true, ccNumber: 61, valueMode: .riff, high: 116, low: 30, hold: 100, driverLane: 1, part: .second)
        for (lit, want) in [([UInt8(2)], 55), ([4], 79), ([7], 116), ([2, 7], 116)] {
            let d = Self.melodic({ l, i in l.notesLitOrder = lit; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)] }, cc: cc)
            XCTAssertEqual(Set(Self.sent(A.render([(d, 8)], frames: 256), cable: 1, number: 61).map { $0.value }), [want], "ranks \(lit.map { $0 + 1 })")
        }
    }
    func testWhatThreePointThreeListsChangesNoCC() {
        for drum in [false, true] {
            for second in [false, true] {
                for walk in [EmitterCCWalkValue.vel, .gate] {
                    let cc = EmitterCC(on: true, ccNumber: 70, high: 118, low: 12, hold: 30, ramp: 40, to: .next, driverLane: 1, part: second ? .second : .first, walkValue: walk)
                    func doc(_ changed: Bool) -> PluginState {
                        let lane: (inout EuclidLine, Int) -> Void = { l, i in
                            Self.walks(&l, i, drum: drum); if drum { l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 2 }
                            guard changed else { return }
                            l.velocityAbsolute = 40; l.notesVelocity = 55; l.notesRing = true
                            if drum { l.drumVelLevel = 90; l.drumVelAccent = 91; l.kitVelLevel = 5; l.kitVelAccent = 60; l.drumVelOff = true; l.kitVelOff = true; l.kitTrim = [Int8](repeating: -20, count: 8)
                                l.drumGateMode = .abs; l.drumGateShortMs = 0; l.drumGateLongMs = 300; l.kitGateMode = .rel; l.kitGateShortPct = 0; l.kitGateLongPct = 80 }
                            else { l.riffVelLevel = 90; l.riffVelAccent = 91; l.stackVelLevel = 5; l.stackVelAccent = 60; l.riffVelOff = true; l.stackVelOff = true
                                l.riffGateMode = .rel; l.riffGateShortPct = 0; l.riffGateLongPct = 300; l.stackGateMode = .abs; l.stackGateShortMs = 0; l.stackGateLongMs = 80 }
                        }
                        return drum ? Self.drum(lane, cc: cc, state: Self.grids) : Self.melodic(lane, cc: cc, state: Self.grids)
                    }
                    let a = Self.sent(A.render([(doc(false), 16)], frames: 256), cable: 1, number: 70), b = Self.sent(A.render([(doc(true), 16)], frames: 256), cable: 1, number: 70)
                    XCTAssertEqual(a.map { [$0.t, Int64($0.value)] }, b.map { [$0.t, Int64($0.value)] }, "\(drum ? "drum" : "melodic") \(second ? "second" : "first") \(walk.rawValue): MIN, MAX, SHORT, LONG, OFF, the mode, LET RING, MIX VEL and the trims change no CC")
                    XCTAssertGreaterThan(Set(a.map { $0.value }).count, 2)
                }
            }
        }
    }
    func testTheOnePassLimitOnTheEngine() {
        var cc = EmitterCC(on: true, ccNumber: 80, valueMode: .hits, high: 112, low: 10, hold: 25, ramp: 50, curve: .lin, driverLane: 1, part: .second)
        func doc() -> PluginState {
            Self.drum({ l, i in l.steps = 16; l.pulses = i == 0 ? 4 : 0; l.rotate = 0; l.swapOn = true; l.swapMode = .layer; l.swapCount = .passes; l.swapOf = 4; l.swapHits = 1; l.swapOffset = 0; l.swapPassFirst = true; l.swapPassMid = false; l.swapPassLast = false }, cc: cc)
        }
        let own = assertTheEngineSendsTheTrace(doc(), slot: 0, bars: 9, "one pass in four")
        func held(_ beat: Double) -> Int? { Self.held(own, Self.sample(beat)) }
        XCTAssertEqual(held(0.01), 112); XCTAssertEqual(held(0.99), 112, "112 for 4 steps"); XCTAssertEqual(held(3.01), 10, "10 at 12 steps")
        XCTAssertEqual(held(15.9), 10, "and there until the kit plays again"); XCTAssertEqual(held(16.01), 112)
        XCTAssertFalse(own.contains { $0.t > Self.sample(3.05) && $0.t < Self.sample(15.99) }, "nothing is sent between the end of its ramp and its next hit")
        cc.hold = 100
        let step = Self.sent(A.render([(doc(), 36)], frames: 256), cable: 1, number: 80)
        XCTAssertEqual(step.map { $0.value }, [112], "HOLD 100: 112 from its first hit on")
    }

    // MARK: amendment 1 §2.1 — a fill with two drums from DRUM and two from KIT

    /// HITS at HOLD 50 and no ramp: every hit sends HIGH, and LOW half-way to the part's next hit. So the HIGH messages are the slot's hits, and the LOW after each says how long it took the time to its next to be.
    func testInAFillTheKitsSlotFollowsOnlyTheKitSideDrums() {
        let kit = EmitterCC(on: true, ccNumber: 50, valueMode: .hits, high: 100, low: 0, hold: 50, ramp: 0, driverLane: 1, part: .second)
        let drum = EmitterCC(on: true, ccNumber: 51, valueMode: .hits, high: 100, low: 0, hold: 0, ramp: 0, driverLane: 1, part: .first)      // (HOLD 0: LOW at once, whatever the time to the lane's next hit, which is the lane's plain one as built)
        func doc(_ order: EuclideousFillDrumOrder, _ hits: EuclideousFillHits, land: EuclideousFillSource? = nil, swap: Bool = true, lit: Bool = true) -> PluginState {
            O.doc(drum: true, { l, i in
                l.steps = 8; l.pulses = i == 0 ? 3 : 0; l.rotate = 1; l.rate = .r1_16; l.drumNote = 36; l.drumPool = (0..<8).map { UInt8(60 + $0) }; l.swapOn = swap; l.swapMode = .layer; l.swapOf = 4; l.swapHits = 1
                if !lit { l.drumPoolLit = [Bool](repeating: false, count: 8) }
                l.riffOutMask = i == 0 ? 0b0001 : 0; l.notesOutMask = i == 0 ? 0b0010 : 0
                guard i == 0 else { return }
                l.fillOn = true; l.fillBars = (0..<8).map { $0 % 2 == 1 }; l.fillSpeed = 1; l.fillLength = 0; l.fillHits = hits; l.fillDrumOrder = order
                l.fillPool = [50, 48, 45, 41]; l.fillPoolSource = [.drum, .kit, .drum, .kit]
                if let land { l.fillLand = true; l.fillLandNote = 49; l.fillLandSource = land }
            }) { var s = EmitterCCSet(); s[0] = kit; s[1] = drum; $0.euclideousEmitterCCs = s }
        }
        let end = Int64(16 * 24_000 - 4)
        func highs(_ e: GateModesAsSavedTests.Rec, _ n: Int) -> [Int64] { Self.sent(e, cable: 1, number: n).filter { $0.value == 100 && $0.t < end }.map { $0.t } }
        func inFill(_ t: Int64) -> Bool { (t >= 4 * 24_000 && t < 8 * 24_000) || (t >= 12 * 24_000 && t < 16 * 24_000) }
        for order in [EuclideousFillDrumOrder.run, .alt, .gaps, .shuffle, .stutter] {
            for hits in [EuclideousFillHits.all, .keep, .flip, .build] {
                for frames: UInt32 in [64, 256, 1024] {
                    let name = "\(order) \(hits) at \(frames)"
                    let e = A.render([(doc(order, hits), 16)], frames: frames)
                    let kitNotes = M.notes(e, cable: 2).filter { $0.t < end }, drumNotes = M.notes(e, cable: 1).filter { $0.t < end }
                    let fillKit = kitNotes.filter { inFill($0.t) }, fillDrum = drumNotes.filter { inFill($0.t) }
                    // what the fill sends as the kit is its KIT-side pool drums (48, 41) on the KIT's output; its DRUM-side ones (50, 45) and GAPS's own drum (36) leave on the DRUM's
                    if !(order == .gaps && hits == .keep) {      // (GAPS that keeps the pattern at ×1 changes nothing: the engine plays such a bar as no fill, the lane's own second drum included)
                        XCTAssertTrue(fillKit.allSatisfy { $0.note == 48 || $0.note == 41 }, "\(name): kit \(fillKit.map { "\($0.t):\($0.note)" })"); XCTAssertTrue(fillDrum.allSatisfy { [50, 45, 36].contains(Int($0.note)) }, "\(name): drum \(fillDrum.map { "\($0.t):\($0.note)" })")
                        if order != .stutter { XCTAssertGreaterThan(fillKit.count, 1, "\(name): the fill plays no kit-side drum") }
                    }
                    XCTAssertGreaterThan(fillDrum.count, 1, "\(name): the fill plays no drum-side drum")
                    // the KIT's slot: one hit for each note that goes out as the kit, in the fill and outside it, and none on a DRUM-side note of the fill
                    XCTAssertEqual(highs(e, 50), Array(Set(kitNotes.map { $0.t })).sorted(), "\(name): the kit's slot")
                    // the DRUM's slot follows the lane's hits as before, every hit of the fill among them
                    XCTAssertEqual(highs(e, 51), Array(Set((kitNotes + drumNotes).filter { inFill($0.t) || $0.note == 36 }.map { $0.t })).sorted(), "\(name): the drum's slot")
                }
            }
        }
        // the time to the kit's next hit is to its own: RUN over 16 slots of ALL plays DRUM 50 × 4, KIT 48 × 4, DRUM 45 × 4, KIT 41 × 4. After the last 48 (slot 7) the kit's next is slot 12, five steps on:
        // LOW goes out half of that after it (HOLD 50), not half a step after it
        let e = A.render([(doc(.run, .all), 16)], frames: 256), own = Self.sent(e, cable: 1, number: 50)
        let slot7 = Int64((4 + 7 * 0.25) * 24_000), slot12 = Int64((4 + 12 * 0.25) * 24_000)
        XCTAssertEqual(Self.held(own, slot7 + 2), 100); XCTAssertEqual(Self.held(own, slot7 + Int64(0.5 * 24_000)), 100, "still held two steps after the last 48: the DRUM-side 45s are not the kit's hits")
        XCTAssertEqual(Self.held(own, slot7 + Int64(0.625 * 24_000) + 1_100), 0, "LOW half-way to the first 41"); XCTAssertEqual(Self.held(own, slot12 + 2), 100)
        XCTAssertEqual(Self.held(own, slot7 - Int64(0.25 * 24_000) + Int64(0.125 * 24_000) + 1_100), 0, "between two 48s a step apart: LOW after half a step")
        // LAND has a side too: the note on the bar after the fill fires the kit's slot when its side is KIT, and not when it is DRUM (step 0 is no hit of this lane: rotate 1)
        for (side, want) in [(EuclideousFillSource.kit, true), (.drum, false)] {
            let l = A.render([(doc(.run, .all, land: side), 16)], frames: 256), at = Int64(8 * 24_000)
            XCTAssertTrue((side == .kit ? M.notes(l, cable: 2) : M.notes(l, cable: 1)).contains { $0.note == 49 && abs($0.t - at) <= 1 }, "LAND \(side): its note")
            XCTAssertEqual(highs(l, 50).contains { abs($0 - at) <= 1 }, want, "LAND \(side): the kit's slot"); XCTAssertFalse(highs(l, 51).contains { abs($0 - at) <= 1 }, "LAND on a rest is no hit of the lane")
        }
        // SWAP | LAYER off: the kit has no hits, in a fill either (its KIT-side slots play the lane's own drum then)
        XCTAssertTrue(Self.sent(A.render([(doc(.run, .all, swap: false), 16)], frames: 256), cable: 1, number: 50).isEmpty)
        // on, with no kit drum lit: no second drum outside the fill, and the fill's KIT-side drums still go out as the kit, so the slot has those hits alone
        let bare = A.render([(doc(.run, .all, lit: false), 16)], frames: 256), bareKit = M.notes(bare, cable: 2).filter { $0.t < end }
        XCTAssertTrue(bareKit.allSatisfy { inFill($0.t) }); XCTAssertEqual(bareKit.count, 16); XCTAssertEqual(highs(bare, 50), bareKit.map { $0.t })
    }

    // MARK: amendment 1 §1.2 — every slot's trace is the bar that is playing, a slot of the old order included

    /// The page's own trace (`euclideousCCSlotTrace`, bar by bar) against what the engine sends for the slot: every dot of every bar is the value standing on that hit's sample, and every message the engine sends lies on
    /// that bar's drawn line at its own time (between the two points of the line it falls between, which are a 96th note apart).
    private func assertTheBarsAreWhatIsSent(_ d: PluginState, slot k: Int, bars: Int = 32, frames: UInt32 = 256, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let cc = d.euclideousEmitterCCsResolved[k]
        let lane = euclideousCCDriver(emitter: k / 4, slot: k % 4, driverLane: cc.driverLane, laneRoutes: Self.routes(d)) - 1
        let v = M.lane(d, lane), span = emitterCCRiffSpan(ranks: v.ranks, count: 8)
        let e = A.render([(d, Double(bars) * 4)], frames: frames), own = Self.sent(e, cable: UInt8(k / 4 + 1), number: cc.ccNumber)
        XCTAssertFalse(own.isEmpty, "\(name): the slot sent nothing", file: file, line: line)      // (HITS at HOLD 100 sends HIGH once and stays)
        let traces = (0...bars).map { euclideousCCSlotTrace(cc, lane: v, bar: $0, barBeats: 4, riffSpan: span).trace }
        /// The drawn line's values round an instant: the points of its bar's line on either side of it (none before a bar's first value), and how far the line moves from one point to the next there. The line has a
        /// point every 96th note: a ramp that arrives between two points and is cut off by a hit there is drawn as one stroke from the last point to the hit's value, so a message of the ramp's last 96th is that far off it.
        func drawn(_ beat: Double) -> (values: [Int], step: Int) {
            let bar = max(0, min(bars, Int((beat / 4).rounded(.down)))), b = beat - Double(bar) * 4, pts = traces[bar].points
            let i = pts.lastIndex { Double($0.x) <= b + 1e-9 }, j = pts.firstIndex { Double($0.x) >= b - 1e-9 }
            let step = i.map { $0 > 0 ? abs(Int(pts[$0].y) - Int(pts[$0 - 1].y)) : 0 } ?? 0
            return ([i, j].compactMap { $0.map { Int(pts[$0].y) } }, step)
        }
        var dots = 0, failures = 0
        for bar in 0..<bars {
            let tr = traces[bar], start = Double(bar) * 4
            XCTAssertEqual(tr.barBeats, 4); XCTAssertLessThanOrEqual(tr.points.count, 97, file: file, line: line)
            for (i, p) in tr.points.enumerated() where i > 0 { XCTAssertEqual(Double(p.x - tr.points[i - 1].x), 1.0 / 24, accuracy: 1e-9, "\(name) bar \(bar + 1): a point on every 96th note from its first value on", file: file, line: line) }
            for dot in tr.dots where start + Double(dot.x) < Double(bars) * 4 - 0.05 {
                let got = Self.held(own, Self.sample(start + Double(dot.x)) + 2); dots += 1
                if got != Int(dot.y), failures < 6 { failures += 1; XCTFail("\(name) bar \(bar + 1): the dot at beat \(dot.x) is at \(Int(dot.y)); the engine holds \(got.map(String.init) ?? "nothing")", file: file, line: line) }
            }
        }
        // (a hit is placed within a sample of its beat, so a message is read against the line two samples either side of it as well)
        for m in own where Double(m.t) / Self.samplesPerBeat < Double(bars) * 4 - 0.05 {
            let near = [-2, 0, 2].map { drawn(Double(m.t + Int64($0)) / Self.samplesPerBeat) }, around = near.flatMap { $0.values }, step = near.map { $0.step }.max() ?? 0
            guard !around.isEmpty else { failures += 1; if failures < 12 { XCTFail("\(name): the engine sent \(m.value) at beat \(Double(m.t) / Self.samplesPerBeat), where the trace has no line yet", file: file, line: line) }; continue }
            if m.value < around.min()! - step - 1 || m.value > around.max()! + step + 1, failures < 12 { failures += 1; XCTFail("\(name): the engine sent \(m.value) at beat \(Double(m.t) / Self.samplesPerBeat); the line runs \(around) there", file: file, line: line) }
        }
        XCTAssertGreaterThan(dots, bars / 2, "\(name): too few hits with a value to prove anything", file: file, line: line)
    }
    func testAnOldSlotsTraceIsTheBarItSendsOverThirtyTwoBars() {
        // slots that store neither a part nor a walk value, as every session saved before the ferry has them: each stored value, each shape, a picked and an auto FROM, lanes whose lap is not a bar
        for drum in [false, true] {
            for (n, mode, _) in Self.kinds where n == "hits" || n == "riff" || n == "ping" || n == "climb" {
                for (shape, hold, ramp, to) in [("step", 100, 0, EmitterCCTo.rest), ("fall", 20, 60, .rest), ("glide", 0, 100, .next), ("as new", 25, 50, .rest)] {
                    for from in [nil, 2] as [Int?] {
                        let cc = EmitterCC(on: true, ccNumber: 33, valueMode: mode, high: 118, low: 12, hold: hold, ramp: ramp, to: to, curve: shape == "as new" ? .exp : .lin, passes: 2, driverLane: from)
                        XCTAssertFalse(cc.isNewOrder)
                        let lane: (inout EuclidLine, Int) -> Void = { l, i in
                            l.steps = [7, 5, 16, 12][i]; l.pulses = [3, 2, 9, 5][i]; l.rotate = i
                            if drum { l.swapOn = true; l.swapMode = i == 0 ? .layer : .swap; l.swapOf = 3; l.swapHits = 2; l.riffNudge = 20; l.stackNudge = -20; l.riffLength = [8, 5, 7, 3][i]; l.riffDir = [.forward, .reverse, .pingpong, .forward][i] }
                            else { l.notesWhen = 0b01; l.notesGaps = i == 1; l.riffLength = [8, 5, 7, 3][i]; l.riffDir = [.forward, .reverse, .pingpong, .forward][i] }
                        }
                        // slot 6 = output B, slot c: auto FROM is lane 3 there (every lane routes to its own output and to B's neighbours alike: slot c → lane 3), picked FROM is lane 2
                        let d = drum ? Self.drum(lane, cc: cc, slot: 6) : Self.melodic(lane, cc: cc, slot: 6)
                        assertTheBarsAreWhatIsSent(d, slot: 6, "\(drum ? "drum" : "melodic") \(n) \(shape) FROM \(from.map(String.init) ?? "auto")")
                    }
                }
            }
        }
    }
    func testANewSlotsTraceIsTheBarItSendsToo() {
        // the same comparison for slots of the new order (their own hits, at their note's time: a DRUM lane's NUDGE is in), so that the two can be told apart
        for drum in [false, true] {
            for second in [false, true] {
                for (n, mode, walk) in Self.kinds where !(drum && n == "riff") {
                    let cc = EmitterCC(on: true, ccNumber: 34, valueMode: mode, high: 118, low: 12, hold: 20, ramp: 60, to: .next, curve: .lin, passes: 2, driverLane: 2, part: second ? .second : .first, walkValue: walk)
                    let lane: (inout EuclidLine, Int) -> Void = { l, i in
                        Self.walks(&l, i, drum: drum); l.steps = [7, 5, 16, 12][i]; l.pulses = [3, 2, 9, 5][i]
                        if drum { l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 2; l.riffNudge = 20; l.stackNudge = 12 } else { l.notesWhen = 0b01; l.notesLitOrder = [2, 4, 7] }
                    }
                    let d = drum ? Self.drum(lane, cc: cc, slot: 6, state: Self.grids) : Self.melodic(lane, cc: cc, slot: 6, state: Self.grids)
                    assertTheBarsAreWhatIsSent(d, slot: 6, bars: 16, "\(drum ? "drum" : "melodic") \(euclideousCCPartName(second: second, drum: drum)) \(n)")
                }
            }
        }
        // told apart: on a DRUM lane with NUDGE the old slot's hits are on the step, the new slot's on the note, 20 ms later (0.04 beat at 120)
        let lane: (inout EuclidLine, Int) -> Void = { l, i in l.steps = 8; l.pulses = 3; l.riffNudge = 20 }
        let old = Self.drum(lane, cc: EmitterCC(on: true, ccNumber: 35, valueMode: .pingPong, driverLane: 1)), new = Self.drum(lane, cc: EmitterCC(on: true, ccNumber: 35, valueMode: .pingPong, driverLane: 1, part: .first))
        let a = euclideousCCSlotTrace(old.euclideousEmitterCCsResolved[0], lane: M.lane(old, 0), bar: 0, barBeats: 4, riffSpan: .full).trace, b = euclideousCCSlotTrace(new.euclideousEmitterCCsResolved[0], lane: M.lane(new, 0), bar: 0, barBeats: 4, riffSpan: .full).trace
        XCTAssertEqual(a.ticks.count, b.ticks.count); XCTAssertGreaterThan(a.ticks.count, 2)
        for (x, y) in zip(a.ticks, b.ticks) { XCTAssertEqual(y - x, 0.04, accuracy: 1e-9) }
    }

    // MARK: test 11 — the CC goes first

    /// Every hit of the slot's part changes the slot's value (PING at HOLD 100), so every note of the part must find the slot's message on its own sample, ahead of it and of every other note of that sample on that
    /// output, on the output's cable and on ALL.
    private func assertTheCCGoesFirst(_ d: PluginState, number: Int, output o: Int, partNotes: (CCPartsModelTests.Note) -> Bool, partCable: UInt8, frames: UInt32, swing: Int?, everyHitChanges: Bool = true, _ name: String) {
        let e = A.render([(d, 16)], frames: frames, swing: swing)
        for cable in [UInt8(o + 1), 0] {
            let ccs = Self.sent(e, cable: cable, number: number)
            XCTAssertGreaterThan(ccs.count, 8, "\(name): the slot hardly sends")
            let channel = ccs.first?.channel ?? 0
            // (a) ahead of every note that starts on its sample on that output
            var late = 0
            for m in ccs {
                for (i, n) in e.ev.enumerated() where n.cable == cable && n.t == m.t && n.a & 0xF0 == 0x90 && n.c > 0 && (cable != 0 || Int(n.a & 0x0F) == channel) && i < m.index { late += 1 }
            }
            XCTAssertEqual(late, 0, "\(name), cable \(cable): \(late) notes went out before the value of their own moment")
        }
        // (b) the value goes out when the part's note does: each note of the part has the slot's message on its sample (asked where every hit changes the value: PING)
        guard everyHitChanges else { return }
        let ccTimes = Set(Self.sent(e, cable: UInt8(o + 1), number: number).map { $0.t })
        let notes = Array(Set(M.notes(e, cable: partCable).filter(partNotes).map { $0.t })).sorted().filter { $0 < 16 * 24_000 - 4 }
        XCTAssertGreaterThan(notes.count, 8, "\(name): the part hardly plays")
        let missing = notes.filter { !ccTimes.contains($0) }
        XCTAssertTrue(missing.isEmpty, "\(name): \(missing.count) of \(notes.count) notes of the part start without the slot's value on their sample (first at \(missing.first ?? 0))")
    }
    func testTheCCGoesFirst() {
        // every lane's parts leave on output A, so that other lanes' notes fall on the slot's samples; the slot follows lane 3 (lanes 1 and 2 are taken before it in the window)
        for drum in [false, true] {
            for second in [false, true] {
                for (vn, mode, walk) in Self.kinds where vn == "ping" || vn == "gate" || vn == "vel" {
                    for nudge in drum ? [0, -20, 20] : [0] {
                        for swing in [nil, 68] as [Int?] {
                            for frames: UInt32 in [64, 256, 1024] {
                                // PING changes on every hit. VEL and GATE change wherever the level does: a 2-step walk over 1 4 makes that every hit as well.
                                let cc = EmitterCC(on: true, ccNumber: 90, valueMode: mode, high: 120, low: 5, hold: 100, driverLane: 3, part: second ? .second : .first, walkValue: walk)
                                let lane: (inout EuclidLine, Int) -> Void = { l, i in
                                    l.steps = 8; l.pulses = [8, 4, 5, 3][i]; l.rate = .r1_16; l.riffOutMask = 0b0001; l.notesOutMask = 0b0001; l.octave = 2; l.notesRing = nil
                                    if drum { l.drumNote = [36, 37, 38, 39][i]; l.drumPool = (0..<8).map { UInt8(60 + i * 8 + $0) }; l.swapOn = true; l.swapMode = .layer; l.swapOf = 2; l.swapHits = 2; l.swapDelay = i == 2 ? 1 : 0
                                        l.riffNudge = nudge; l.stackNudge = -nudge; l.drumRiffEvery = .hit; l.riffLength = 2; l.kitRiffEvery = .hit; l.kitRiffLen = 2; l.drumGateEvery = .hit; l.drumGateLen = 2; l.kitGateEvery = .hit; l.kitGateLen = 2 }
                                    else { l.notesGaps = i == 2; l.riffVelEvery = .hit; l.riffVelLen = 2; l.stackVelEvery = .hit; l.stackVelLen = 2; l.riffGateEvery = .hit; l.riffGateLen = 2; l.stackGateEvery = .hit; l.stackGateLen = 2 }
                                }
                                let state: (inout PluginState) -> Void = { $0.velocityLevels = [1, 4, 1, 4, 1, 4, 1, 4]; $0.gateGrid = [4, 1, 4, 1, 4, 1, 4, 1] }
                                let d = drum ? Self.drum(lane, cc: cc, state: state) : Self.melodic(lane, cc: cc, state: { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8]); state(&$0) })
                                let name = "\(drum ? "drum" : "melodic") \(euclideousCCPartName(second: second, drum: drum)) \(vn) nudge \(nudge) swing \(swing ?? 50) at \(frames)"
                                // lane 3's part: on a DRUM lane the drum's own note or its kit's; on a MELODIC lane the riff's pitches (the pool) or the stack's (two octaves up)
                                let own: (CCPartsModelTests.Note) -> Bool = drum ? (second ? { (76..<84).contains($0.note) } : { $0.note == 38 }) : (second ? { $0.note >= 72 } : { $0.note < 72 })
                                if !drum && !second { continue }            // a MELODIC lane's riff shares its pitches with the other lanes' riffs on this one output: the STACK and both DRUM parts prove the order
                                assertTheCCGoesFirst(d, number: 90, output: 0, partNotes: own, partCable: 1, frames: frames, swing: swing, everyHitChanges: vn == "ping", name)
                            }
                        }
                    }
                }
            }
        }
    }
    func testTheCCGoesFirstForTheRiffAlone() {
        // the RIFF part: lane 3 alone on output B (its pitches are its own there), the other lanes' notes with it on ALL
        for frames: UInt32 in [64, 256, 1024] { for swing in [nil, 68] as [Int?] {
            let cc = EmitterCC(on: true, ccNumber: 91, valueMode: .pingPong, high: 120, low: 5, hold: 100, driverLane: 3, part: .first)
            let d = Self.melodic({ l, i in l.steps = 8; l.pulses = [8, 4, 5, 3][i]; l.rate = .r1_16; l.riffOutMask = i == 2 ? 0b0010 : 0b0001; l.notesOutMask = i == 2 ? 0 : 0b0010; l.octave = 2 }, cc: cc, slot: 4) { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8]) }
            assertTheCCGoesFirst(d, number: 91, output: 1, partNotes: { $0.note < 72 }, partCable: 2, frames: frames, swing: swing, "melodic RIFF swing \(swing ?? 50) at \(frames)")
        } }
    }
    func testASlotOfTheOldOrderIsNotMoved() {
        // a slot that stores neither field: its message stays where it was sent, after an earlier lane's note of the same sample (4.3). The same slot with the part stored goes ahead of it.
        func doc(_ part: EmitterCCPart?) -> PluginState {
            Self.melodic({ l, i in l.steps = 8; l.pulses = 8; l.rate = .r1_16; l.riffOutMask = 0b0001; l.notesOutMask = 0 }, cc: EmitterCC(on: true, ccNumber: 92, valueMode: .pingPong, high: 120, low: 5, hold: 100, driverLane: 3, part: part))
        }
        func notesAhead(_ e: GateModesAsSavedTests.Rec) -> Int {
            Self.sent(e, cable: 1, number: 92).reduce(0) { n, m in n + e.ev.enumerated().filter { $0.element.cable == 1 && $0.element.t == m.t && $0.element.a & 0xF0 == 0x90 && $0.element.c > 0 && $0.offset < m.index }.count }
        }
        let old = A.render([(doc(nil), 8)], frames: 256), new = A.render([(doc(.first), 8)], frames: 256)
        XCTAssertGreaterThan(notesAhead(old), 20, "as built: lanes 1 and 2 strike before lane 3's slot is sent"); XCTAssertEqual(notesAhead(new), 0)
        // nothing else differs: the same messages, in another order
        func bag(_ e: GateModesAsSavedTests.Rec) -> [String] { e.ev.map { "\($0.t) \($0.cable) \($0.a) \($0.b) \($0.c)" }.sorted() }
        XCTAssertEqual(bag(old), bag(new))
    }

    // MARK: test 13 — TO at NEXT

    func testToAtNextArrivesAtThePartsNextValue() {
        for drum in [false, true] {
            for second in [false, true] {
                for (n, mode, walk) in Self.kinds where n != "hits" {
                    if drum && n == "riff" { continue }
                    let cc = EmitterCC(on: true, ccNumber: 95, valueMode: mode, high: 118, low: 12, hold: 0, ramp: 100, to: .next, curve: .lin, passes: 1, driverLane: 2, part: second ? .second : .first, walkValue: walk)
                    let lane: (inout EuclidLine, Int) -> Void = { l, i in
                        Self.walks(&l, i, drum: drum); l.steps = 16; l.pulses = [7, 5, 9, 3][i]
                        if drum { l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 1; l.drumRiffEvery = .hit; l.kitRiffEvery = .hit; l.drumGateEvery = .hit; l.kitGateEvery = .hit }
                        else { l.notesWhen = 0b01; l.notesLitOrder = [1, 3, 6]; l.riffVelEvery = .hit; l.stackVelEvery = .hit; l.riffGateEvery = .hit; l.stackGateEvery = .hit }
                    }
                    let d = drum ? Self.drum(lane, cc: cc, state: Self.grids) : Self.melodic(lane, cc: cc, state: Self.grids)
                    let name = "\(drum ? "drum" : "melodic") \(euclideousCCPartName(second: second, drum: drum)) \(n)"
                    let own = assertTheEngineSendsTheTrace(d, slot: 0, bars: 8, name)
                    // just before each hit the value has arrived at that hit's own value (HOLD 0, RAMP 100: the ramp ends on the next hit), or within one pass of the lane
                    // (a hit that carries no value, a riff rest, is no target: the hit before it keeps its own value. A next hit more than a pass away: the ramp ended within the pass and waits there, §3.5.)
                    let x = Self.events(d, slot: 0, bars: 8).events.filter { $0.beat < 31 }
                    var arrived = 0
                    for (a, b) in zip(x, x.dropFirst()) where a.value != nil && b.value != nil {
                        let before = Self.held(own, Self.sample(b.beat) - 24) ?? -1
                        XCTAssertLessThanOrEqual(abs(before - b.value!), 3, "\(name): at beat \(b.beat) the value should have arrived at \(b.value!), it stood at \(before)"); arrived += 1
                    }
                    XCTAssertGreaterThan(arrived, 4, name)
                }
            }
        }
    }

    // MARK: test 14 — HIGH and LOW while stopped

    func testDraggingHighOrLowWhileStoppedSendsTheValue() {
        func run(_ d: PluginState, playing: Bool = false, _ words: [(at: Int, word: UInt32)], windows: Int = 40, frames: UInt32 = 256) -> GateModesAsSavedTests.Rec {
            let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag(); let box = O.box(d)
            var ts = 0.0, word: UInt32 = 0
            for w in 0..<windows {
                if let x = words.last(where: { $0.at <= w }) { word = x.word }
                router.process(box: box, pool: np, playing: playing, beatPos: playing ? ts / 24_000 : 0, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: frames, euclideousCCPreviewWord: word, out: e, diag: &diag)
                ts += Double(frames)
            }
            return e
        }
        func word(_ slot: Int, _ value: Int, _ seq: Int) -> UInt32 { 0x8000_0000 | UInt32(seq & 0xFF) << 16 | UInt32(slot) << 8 | UInt32(value) }
        let cc = EmitterCC(on: true, ccNumber: 44, high: 100, low: 20, driverLane: 2, walkValue: .gate)
        func doc(on: Bool = true, muted: Bool = false, channel: Int = 7) -> PluginState {
            O.doc(drum: true) { var c = cc; c.on = on; $0.euclideousEmitterCCs = Self.slots(9, c); var ch = $0.busChannelsResolved; ch[2] = channel; $0.busChannels = ch
                if muted { $0.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0xFFFF, 0, 0xFFFF]) } }
        }
        // slot 9 = output C, slot b. One drag of HIGH, then one of LOW: every value is a new word. 256 frames = 5.3 ms, so two windows are more than 10 ms.
        let drag = [(0, word(9, 101, 1)), (2, word(9, 105, 2)), (4, word(9, 112, 3)), (10, word(9, 19, 4)), (12, word(9, 12, 5))]
        let e = run(doc(), drag.map { (at: $0.0, word: $0.1) })
        XCTAssertEqual(e.ev.filter { $0.cable == 3 }.map { [Int($0.a), Int($0.b), Int($0.c)] }, [101, 105, 112, 19, 12].map { [0xB0 | 6, 44, $0] }, "on the slot's output, channel and number")
        XCTAssertEqual(e.ev.filter { $0.cable == 0 }.map { [Int($0.a), Int($0.b), Int($0.c)] }, [101, 105, 112, 19, 12].map { [0xB0 | 6, 44, $0] }, "and on ALL")
        XCTAssertEqual(e.ev.count, 10, "nothing else is sent")
        // faster than one every 10 ms: at most one message every 10 ms, and the last value always
        let fast = run(doc(), (0..<12).map { (at: $0, word: word(9, 30 + $0, $0 + 1)) }, frames: 64)      // a new value every 1.3 ms
        let own = fast.ev.filter { $0.cable == 3 }
        XCTAssertEqual(own.last.map { Int($0.c) }, 41, "the last value"); XCTAssertLessThan(own.count, 5)
        for (a, b) in zip(own, own.dropFirst()) { XCTAssertGreaterThanOrEqual(b.t - a.t, 480, "10 ms apart") }
        // nothing with the slot off, the output muted, or the transport running
        XCTAssertTrue(run(doc(on: false), drag.map { (at: $0.0, word: $0.1) }).ev.isEmpty, "slot off")
        XCTAssertTrue(run(doc(muted: true), drag.map { (at: $0.0, word: $0.1) }).ev.filter { $0.a & 0xF0 == 0xB0 && $0.b == 44 }.isEmpty, "output muted")
        let playing = run(doc(), playing: true, drag.map { (at: $0.0, word: $0.1) }), plain = run(doc(), playing: true, [])
        XCTAssertEqual(playing.hash, plain.hash, "nothing changes while the transport runs")
        // no word, no message; and a word that stands (no new drag) sends once
        XCTAssertTrue(run(doc(), []).ev.isEmpty); XCTAssertEqual(run(doc(), [(at: 0, word: word(9, 64, 1))]).ev.count, 2)
    }

    // MARK: §9 acceptance

    func testAHatKeepsOneVolumeWhileItsDecayFollowsTheGateGrid() {
        // MIN = MAX: one volume. The slot reads the DRUM's gate walk: each hit has its own value, sent on the hit's sample and ahead of its note.
        let cc = EmitterCC(on: true, ccNumber: 80, high: 118, low: 12, hold: 100, driverLane: 1, part: .first, walkValue: .gate)
        let d = Self.drum({ l, i in l.steps = 16; l.pulses = i == 0 ? 11 : 0; l.drumNote = 42; l.drumVelLevel = 96; l.drumVelAccent = 96; l.swapOn = false; l.drumGateEvery = .hit; l.riffOutMask = 0b0001; l.notesOutMask = 0 }, cc: cc) { $0.gateGrid = [1, 2, 1, 4, 1, 1, 3, 1] }
        let e = A.render([(d, 8)], frames: 256), hats = M.notes(e, cable: 1), sent = Self.sent(e, cable: 1, number: 80)
        XCTAssertEqual(Set(hats.map { $0.vel }), [96], "the hat keeps one volume"); XCTAssertEqual(Set(hats.map { $0.note }), [42]); XCTAssertEqual(hats.count, 22 + 1)
        XCTAssertEqual(Set(sent.map { $0.value }), [12, 47, 83, 118], "its decay follows the GATE grid")
        // each hit already has its own value when it starts: on every hat's sample the value standing is that hit's level, and it was sent before the hat
        let want = [12, 47, 12, 118, 12, 12, 83, 12, 12, 47, 12]
        for (i, n) in hats.prefix(11).enumerated() {
            XCTAssertEqual(Self.held(sent, n.t), want[i], "hat \(i)")
            let noteIndex = e.ev.firstIndex { $0.cable == 1 && $0.t == n.t && $0.a & 0xF0 == 0x90 && $0.c > 0 }!
            if let m = sent.last(where: { $0.t == n.t }) { XCTAssertLessThan(m.index, noteIndex, "hat \(i): its value went out after it") }
        }
    }
    func testPaintingTheGridChangesTheCCWithTheNextHit() {
        let cc = EmitterCC(on: true, ccNumber: 81, high: 118, low: 12, hold: 100, driverLane: 1, part: .second, walkValue: .vel)
        func doc(_ grid: [UInt8]) -> PluginState { Self.drum({ l, i in l.steps = 8; l.pulses = i == 0 ? 8 : 0; l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1; l.kitRiffEvery = .step }, cc: cc) { $0.velocityLevels = grid } }
        let e = A.render([(doc([1, 1, 1, 1, 1, 1, 1, 1]), 4), (doc([4, 4, 4, 4, 4, 4, 4, 4]), 8)], frames: 256), sent = Self.sent(e, cable: 1, number: 81)
        XCTAssertEqual(sent.map { $0.value }, [12, 118]); XCTAssertLessThanOrEqual(sent.last?.t ?? .max, 4 * 24_000 + 6_000, "by the first hit after the grid was painted (the hit on the change's own sample belongs to the buffer before it)")
    }

    // MARK: test 19 — stress

    private struct Rng { var s: UInt64
        mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
        mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) }
        mutating func bool() -> Bool { next() & 1 == 1 }
        mutating func pick<T>(_ a: [T]) -> T { a[int(a.count)] }
    }
    private struct Phase { var doc: PluginState; var playing = true; var locate: Double? = nil; var windows = 16; var muted: [Bool] = [false, false, false, false] }
    /// A random slot: any part, any value, any shape; numbers stay apart on an output.
    private static func randomSlot(_ r: inout Rng, k: Int) -> EmitterCC {
        var c = EmitterCC(on: r.int(5) != 0, ccNumber: 10 + k, high: r.int(128), low: r.int(128), hold: r.pick([0, 10, 25, 50, 100]), ramp: r.pick([0, 30, 50, 100]), to: r.bool() ? .rest : .next, curve: r.bool() ? .lin : .exp, passes: 1 + r.int(4))
        if r.int(4) != 0 { c.setFrom(lane: r.int(4), second: r.bool()) }
        c.setValue(r.pick(EmitterCCValueChoice.allCases))
        if r.int(6) == 0 { c.part = nil; c.walkValue = nil }      // some slots of the old order among them
        return c
    }
    /// `early`: a NUDGE before the step is among the choices. The engine places such a note (and so its slot's value) at the start of the buffer it is worked out in when its time is already past: where it lands follows
    /// the buffer's size, as it did before the ferry, so those runs are not compared across sizes.
    private static func randomLanes(_ r: inout Rng, drum: Bool, early: Bool) -> [EuclidLine] {
        O.lanes(drum: drum) { l, i in
            l.steps = r.pick([5, 7, 8, 11, 12, 16]); l.pulses = 1 + r.int(l.steps); l.rate = r.pick([.r1_16, .r1_8, .r1_16]); l.notesRing = nil
            l.riffOutMask = UInt8(1 + r.int(15)); l.notesOutMask = UInt8(1 + r.int(15))
            let every: [EuclideousDrumRiffEvery] = [.hit, .step, .s8, .s16]
            if drum {
                l.swapOn = r.int(5) != 0; l.swapMode = r.bool() ? .layer : .swap; l.swapOf = UInt8(2 + r.int(5)); l.swapHits = UInt8(1 + r.int(2)); l.swapOffset = UInt8(r.int(2)); l.swapDelay = UInt8(r.int(4))
                l.swapCount = r.pick([.hits, .hits, .misses, .passes]); l.riffNudge = r.pick(early ? [0, -20, 20, -7] : [0, 0, 20, 7]); l.stackNudge = r.pick(early ? [0, 20, -20] : [0, 0, 20])
                l.drumRiffEvery = r.pick(every); l.kitRiffEvery = r.pick(every); l.drumGateEvery = r.pick(every); l.kitGateEvery = r.pick(every); l.kitRiffFlip = r.bool(); l.drumGateFlip = r.bool()
            } else {
                l.notesWhen = UInt8(1 + r.int(3)); l.notesGaps = r.bool(); l.notesFirst = r.int(4) == 0; l.notesLitOrder = r.pick([[0, 2, 4], [1], [2, 7], [0, 1, 2, 3, 4, 5, 6, 7]])
                l.riffVelEvery = r.pick(every); l.stackVelEvery = r.pick(every); l.riffGateEvery = r.pick(every); l.stackGateEvery = r.pick(every); l.stackVelFlip = r.bool(); l.riffGateFlip = r.bool()
                l.riffOnRest = r.pick([.skip, .tie, .repeatLast])
            }
            if r.int(5) == 0 { l.fillOn = true; l.fillBars = (0..<8).map { $0 % 2 == 1 }; l.fillSpeed = UInt8(1 + r.int(3)); l.fillLength = 1 }
            if r.int(5) == 0 { l.restartRhythmBars = [UInt8(1 + r.int(3))]; l.restartMelodyPasses = [UInt8(1 + r.int(3))] }
        }
    }
    private static func script(seed: UInt64, early: Bool) -> [Phase] {
        var r = Rng(s: seed), drum = r.bool()
        var d = O.doc(drum: drum)
        d.euclideousLines = randomLanes(&r, drum: drum, early: early); d.euclideousRiff = EuclideousRiff(steps: 8, ranks: (0..<8).map { _ in r.int(9) })
        d.velocityLevels = (0..<8).map { _ in UInt8(1 + r.int(4)) }; d.gateGrid = (0..<8).map { _ in UInt8(1 + r.int(4)) }
        var set = EmitterCCSet(); for k in 0..<16 { set[k] = randomSlot(&r, k: k) }; d.euclideousEmitterCCs = set
        // three scenes that carry their own slots and lanes
        for slot in [0, 4, 9] {
            var sc = d; sc.euclideousLines = randomLanes(&r, drum: drum, early: early); var s2 = EmitterCCSet(); for k in 0..<16 { s2[k] = randomSlot(&r, k: k) }; sc.euclideousEmitterCCs = s2
            fourfoldCaptureScene(slot, in: &sc); d.fourfoldScenes = sc.fourfoldScenes
        }
        var out = [Phase(doc: d, windows: 12 + r.int(20))], muted = [false, false, false, false]
        func mutes(_ m: [Bool]) -> EuclideousOutputMutes? { m.contains(true) ? O.cells([0, 0, 0, 0], m.map { $0 ? 0 : 0xFFFF }) : nil }
        for _ in 0..<28 {
            var p = Phase(doc: d, windows: 6 + r.int(24), muted: muted)
            switch r.int(12) {
            case 0, 1, 2, 3:      // a control of a slot
                var s = d.euclideousEmitterCCsResolved; let k = r.int(16)
                switch r.int(9) {
                case 0: s[k].on.toggle()
                case 1: s[k].setValue(r.pick(EmitterCCValueChoice.allCases))
                case 2: s[k].setFrom(lane: r.int(4), second: r.bool())
                case 3: s[k].high = r.int(128)
                case 4: s[k].low = r.int(128)
                case 5: s[k].hold = r.pick([0, 25, 60, 100])
                case 6: s[k].ramp = r.pick([0, 40, 100]); s[k].curve = r.bool() ? .lin : .exp
                case 7: s[k].to = r.bool() ? .rest : .next; s[k].passes = 1 + r.int(5)
                default: s[k] = randomSlot(&r, k: k)
                }
                d.euclideousEmitterCCs = s
            case 4: fourfoldLoadScene(r.pick([0, 4, 9]), in: &d)
            case 5: drum.toggle(); d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: drum)
            case 6: p.playing = false; p.windows = 2 + r.int(6)                    // stop
            case 7: p.locate = Double(r.int(16)) * 4 + (r.bool() ? 0 : 1.5)        // locate
            case 8, 9: muted[r.int(4)] = true; d.euclideousOutputMutes = mutes(muted)
            case 10: muted = [false, false, false, false]; d.euclideousOutputMutes = nil
            default: d.velocityLevels = (0..<8).map { _ in UInt8(1 + r.int(4)) }; d.gateGrid = (0..<8).map { _ in UInt8(1 + r.int(4)) }      // painting the VEL · GATE grid
            }
            p.doc = d; p.muted = muted; out.append(p)
        }
        return out
    }
    /// The phases are 1024 frames a window long whatever the buffer, so that a change lands on the same sample at every size.
    private static func run(_ phases: [Phase], frames: UInt32) -> (rec: GateModesAsSavedTests.Rec, ends: [Int]) {
        let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag()
        for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0, from = 0.0, played = 0, ends: [Int] = []         // the beat is `from` + the samples played since: a sum of buffers would round differently at each size
        for p in phases {
            let box = O.box(p.doc)
            if let l = p.locate { from = l; played = 0 }
            for _ in 0..<(p.windows * 1024 / Int(frames)) {
                router.process(box: box, pool: np, playing: p.playing, beatPos: from + Double(played) / samplesPerBeat, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
                ts += Double(frames); if p.playing { played += Int(frames) }
            }
            ends.append(e.ev.count)
        }
        return (e, ends)
    }
    /// The value standing on (cable, number) at each of `times`, nil where a message of either run falls within 2 samples (the built engine places a hit within a sample of its beat, the buffer's own start deciding which).
    private static func standing(_ e: GateModesAsSavedTests.Rec, cable: UInt8, number: Int) -> [(t: Int64, v: Int)] {
        e.ev.enumerated().filter { $0.element.cable == cable && $0.element.a & 0xF0 == 0xB0 && Int($0.element.b) == number }.map { (t: $0.element.t, i: $0.offset, v: Int($0.element.c)) }.sorted { ($0.t, $0.i) < ($1.t, $1.i) }.map { (t: $0.t, v: $0.v) }
    }
    func testStressRandomChangesWithScenesModesStopLocateAndMutes() {
        let seeds: [UInt64] = ProcessInfo.processInfo.environment["FF_CC_SEED"].flatMap { UInt64($0) }.map { [$0] } ?? Array(1...14)
        for seed in seeds {
            let early = seed > 10, phases = Self.script(seed: seed, early: early)
            let a = Self.run(phases, frames: 256)
            let total = a.rec.ev.filter { $0.a & 0xF0 == 0xB0 && $0.b >= 10 && $0.b < 26 }.count
            XCTAssertGreaterThan(total, 200, "seed \(seed): the slots hardly send")
            // 64, 256 and 1024: each slot's value, read between its messages, is the same at every size (to within 3 of 127: a ramp sampled a sample apart) (the slots' numbers are 10…25 and nothing else sends a controller here). A message's own sample may differ by one
            // between sizes, as a note's does on main (the buffer's start decides which side of a sample a beat falls on), so the instants within 2 samples of a message are not read.
            if !early {
                for f: UInt32 in [64, 1024] {
                    let b = Self.run(phases, frames: f).rec
                    var differ = 0, read = 0, first = ""
                    for k in 0..<16 { for cable in [UInt8(k / 4 + 1), 0] where cable != 0 || k % 4 == 0 {
                        let x = Self.standing(a.rec, cable: cable, number: 10 + k), y = Self.standing(b, cable: cable, number: 10 + k)
                        XCTAssertLessThanOrEqual(abs(x.count - y.count), max(4, x.count / 20), "seed \(seed) slot \(k) at \(f): \(y.count) messages against \(x.count)")
                        var i = 0, j = 0, t: Int64 = 250
                        let end = Int64(phases.reduce(0) { $0 + $1.windows } * 1024)
                        while t < end {
                            while i < x.count, x[i].t <= t { i += 1 }; while j < y.count, y[j].t <= t { j += 1 }
                            let nearX = (i > 0 && t - x[i - 1].t <= 2) || (i < x.count && x[i].t - t <= 2), nearY = (j > 0 && t - y[j - 1].t <= 2) || (j < y.count && y[j].t - t <= 2)
                            if !nearX, !nearY {
                                read += 1
                                let vx = i > 0 ? x[i - 1].v : -1, vy = j > 0 ? y[j - 1].v : -1
                                if abs(vx - vy) > 3 { differ += 1; if first.isEmpty { first = "slot \(k) cable \(cable) at sample \(t): \(vy) against \(vx)" } }
                            }
                            t += 487
                        }
                    } }
                    XCTAssertGreaterThan(read, 2000, "seed \(seed)")
                    XCTAssertEqual(differ, 0, "seed \(seed): at \(f) frames the slots stand elsewhere than at 256 in \(differ) of \(read) readings (first: \(first))")
                }
            }
            // after a mute, every slot that was on has sent its LOW: when the phase in which its output went silent ends, the last value on its cable for its number is its LOW
            for (i, p) in phases.enumerated() where p.playing && i > 0 && phases[i - 1].playing {
                let set = p.doc.euclideousEmitterCCsResolved, mutes = p.doc.euclideousOutputMutesResolved, before = phases[i - 1].doc.euclideousOutputMutesResolved      // (a scene brings its own mutes: the document says which outputs are muted)
                for k in 0..<16 where set[k].on && mutes[k / 4].isFullyMuted && !before[k / 4].isFullyMuted {
                    let last = a.rec.ev.prefix(a.ends[i]).last { $0.cable == UInt8(k / 4 + 1) && $0.a & 0xF0 == 0xB0 && Int($0.b) == set[k].ccNumber }
                    XCTAssertEqual(last.map { Int($0.c) }, set[k].low, "seed \(seed) phase \(i): slot \(k) on a muted output stands at \(last.map { Int($0.c) } ?? -1), its LOW is \(set[k].low)")
                }
            }
            for m in a.rec.ev { XCTAssertLessThan(m.b, 128); XCTAssertLessThan(m.c, 128) }
        }
    }

    // MARK: amendment 1 §3.2 — the fixes the review of 29 December led to, each with its test

    /// The waiting list holds 64 (it held 16). Sixteen slots follow one DRUM lane at 1/32 whose notes sound a step and 20 ms late (FEEL +3, NUDGE +20): in a short buffer every hit waits for its note, and the next
    /// hit comes before it has gone, so two wait for each slot, 32 in all. Every one arrives: each slot sends HIGH on every note of the lane (HITS at HOLD 0: HIGH, then LOW a 96th note later).
    func testThirtyTwoHitsWaitingForTheirNotesAllArrive() {
        func doc() -> PluginState {
            O.doc(drum: true, { l, i in
                l.steps = 8; l.pulses = i == 0 ? 8 : 0; l.rate = .r1_32; l.drumNote = 36; l.swapOn = false; l.drumPadXParam = .feel; l.drumPadXValue = 6; l.riffNudge = 20; l.riffOutMask = i == 0 ? 0b0001 : 0; l.notesOutMask = 0
            }) { var s = EmitterCCSet(); for k in 0..<16 { s[k] = EmitterCC(on: true, ccNumber: 10 + k, valueMode: .hits, high: 100, low: 0, hold: 0, ramp: 0, driverLane: 1, part: .first) }; $0.euclideousEmitterCCs = s }
        }
        XCTAssertEqual(euclideousCCLaneFeelBeats(doc().euclideousLinesResolved[0]) + euclideousNudgeBeats(ms: 20, tempo: 120), 0.125 + 0.04, accuracy: 1e-9, "the note is more than a step (0.125) late")
        for frames: UInt32 in [64, 256, 1024] {
            let e = A.render([(doc(), 8)], frames: frames), end = Int64(8 * 24_000 - 4)
            let notes = M.notes(e, cable: 1).filter { $0.note == 36 && $0.t < end }.map { $0.t }
            XCTAssertEqual(notes.count, 63, "at \(frames): 64 hits in two bars, the last one's note after the end")
            for k in 0..<16 {
                let highs = Self.sent(e, cable: UInt8(k / 4 + 1), number: 10 + k).filter { $0.value == 100 && $0.t < end }.map { $0.t }
                XCTAssertEqual(highs, notes, "at \(frames) slot \(k): a hit that waited for its note was lost")
            }
        }
    }
    /// The page's side of §5's "at most one message every 10 ms, and always the last value" (the Router spaces by samples; the app's idle engine renders a buffer a call, so the audio unit spaces by the clock too).
    func testTheStoppedPreviewIsPacedByTheClockAndTheLastValueAlwaysGoes() {
        var p = EuclideousCCPreviewPacer(), sent: [(t: Double, v: Int)] = [], due: Double? = nil
        func take(_ now: Double) { if let w = p.take(now: now) { sent.append((now, w.value)) } }
        // a drag: a new value every millisecond for 45 ms, then nothing
        for ms in 0..<45 {
            let now = 100 + Double(ms) / 1000
            if let d = due, now >= d - 1e-12 { due = nil; take(d) }
            switch p.offer(slot: 9, value: ms, seq: ms + 1, now: now) {
            case .send: take(now)
            case .wait(let t): XCTAssertNil(due); XCTAssertGreaterThan(t, 0); XCTAssertLessThanOrEqual(t, 0.010 + 1e-12); due = now + t
            case .queued: XCTAssertNotNil(due, "queued only behind a send that is waiting for its time")
            }
        }
        if let d = due { take(d) }
        XCTAssertEqual(sent.first?.v, 0, "the first goes at once"); XCTAssertEqual(sent.last?.v, 44, "the last value always goes")
        XCTAssertEqual(sent.count, 6, "45 ms of dragging: one at once, then one every 10 ms, the last after the finger stopped")
        for (a, b) in zip(sent, sent.dropFirst()) { XCTAssertGreaterThanOrEqual(b.t - a.t, 0.010 - 1e-9, "two messages under 10 ms apart") }
        XCTAssertNil(p.take(now: 200), "nothing waits once it has gone")
        // slower than that: every value goes at once
        var q = EuclideousCCPreviewPacer()
        for i in 0..<5 { XCTAssertEqual(q.offer(slot: 1, value: i, seq: i, now: 50 + Double(i) * 0.02), .send); XCTAssertEqual(q.take(now: 50 + Double(i) * 0.02)?.value, i) }
    }
    /// Only the lanes that drive a new-order slot that is ON are asked for their parts' hits (the others' ticks pay nothing): the Router's own list of them, per window.
    func testOnlyTheLanesOfNewOrderSlotsAreAsked() {
        func lanes(_ set: EmitterCCSet, drum: Bool = false) -> (asked: UInt8, auto: Int) {
            let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag()
            for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
            let d = O.doc(drum: drum) { $0.euclideousEmitterCCs = set }
            router.process(box: O.box(d), pool: np, playing: true, beatPos: 0, tempo: 120, sampleRate: 48_000, timestampSample: 0, frameCount: 256, out: e, diag: &diag)
            return (router.ccFirstLanes, euclideousCCDriver(emitter: 2, slot: 1, driverLane: nil, laneRoutes: Self.routes(d)))      // (and the lane an auto FROM on output C, slot b, resolves to in this document)
        }
        var s = EmitterCCSet()
        XCTAssertEqual(lanes(s).asked, 0, "no slot on")
        s[0] = EmitterCC(on: true, ccNumber: 20, valueMode: .riff, driverLane: 2); s[5] = EmitterCC(on: true, ccNumber: 21)
        XCTAssertEqual(lanes(s).asked, 0, "slots of the old order alone: nothing is asked, as before the ferry")
        s[2] = EmitterCC(on: true, ccNumber: 22, driverLane: 4, part: .second)                      // lane 4's stack
        s[12] = EmitterCC(on: false, ccNumber: 24, driverLane: 1, part: .first)                     // off: not asked
        for drum in [false, true] {
            XCTAssertEqual(lanes(s, drum: drum).asked, 0b1000, "lane 4 alone: the old slots' lanes (2, and slot b's) and the off slot's (1) are not asked")
            var t = s; t[9] = EmitterCC(on: true, ccNumber: 23, walkValue: .gate)                   // auto FROM on output C, slot b
            let x = lanes(t, drum: drum); XCTAssertEqual(x.asked, 0b1000 | UInt8(1) << UInt8(x.auto - 1), "lane 4 and the lane the auto FROM resolves to (\(x.auto))")
            t[12].on = true
            XCTAssertEqual(lanes(t, drum: drum).asked, 0b1001 | UInt8(1) << UInt8(x.auto - 1))
        }
    }
    /// The trace reads the lane's own step, also where it is shorter than a 16th: a bar of an 8-of-8 lane at 1/32 has its 32 hits (with the step taken for a 16th at the least, as the page had it before the
    /// review, the trace's ticks ran out half-way through the bar).
    func testAFastLanesTraceHasItsWholeBar() {
        for (rate, hits) in [(ArpRate.r1_32, 32), (.r1_32t, 48), (.r1_16, 16)] {
            for part in [nil, EmitterCCPart.first] as [EmitterCCPart?] {
                let cc = EmitterCC(on: true, ccNumber: 36, valueMode: .pingPong, high: 100, low: 0, hold: 100, driverLane: 1, part: part)
                let d = Self.melodic({ l, i in l.steps = 8; l.pulses = 8; l.rate = rate }, cc: cc)
                for bar in [0, 5] {
                    let tr = euclideousCCSlotTrace(cc, lane: M.lane(d, 0), bar: bar, barBeats: 4, riffSpan: .full).trace
                    XCTAssertEqual(tr.ticks.count, hits, "\(rate.rawValue) bar \(bar + 1)"); XCTAssertEqual(tr.dots.count, hits); XCTAssertEqual(tr.ticks.last ?? 0, 4 - 4 / Double(hits), accuracy: 1e-6)
                }
                if rate != .r1_32t { assertTheBarsAreWhatIsSent(d, slot: 0, bars: 8, "\(rate.rawValue) \(part == nil ? "old" : "new")") }
            }
        }
    }

    // MARK: the stage

    final class TagRec: MIDIEmitter {
        var log: [String] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { log.append("\(sampleTime) \(cable) \(String(b0, radix: 16)) \(b1) \(b2)") }
        func markHue(_ hue: UInt32) { log.append("hue \(hue)") }
        func markCell(_ idx: Int) { log.append("cell \(idx)") }
        func markLane(_ lane: Int) { log.append("lane \(lane)") }
        func markOnset(_ beat: Double) { log.append("onset \(beat)") }
    }
    func testTheStageMovesOnlyAHitsOwnMessagesAheadOfTheNotesOfItsSample() {
        let host = TagRec(), stage = CCFirstStage(); stage.target = host
        func note(_ t: Int64, _ cable: UInt8, _ n: UInt8, ch: UInt8 = 0) { stage.emit(sampleTime: t, cable: cable, 0x90 | ch, n, 100) }
        func cc(_ t: Int64, _ cable: UInt8, _ v: UInt8, ch: UInt8 = 0) { stage.emit(sampleTime: t, cable: cable, 0xB0 | ch, 74, v) }
        func hit(_ sample: Int64, _ sends: () -> Void) { stage.beginGroup(); sends(); stage.endGroup(sample: sample, cable: 1, channel: 0) }
        // a note with its tags, as the Router sends one
        stage.markHue(7); stage.markLane(0); stage.markOnset(1.5); stage.markCell(3); note(100, 1, 60); note(100, 0, 60)
        note(100, 2, 61); note(100, 0, 61, ch: 1); stage.emit(sampleTime: 100, cable: 1, 0x80, 59, 0)
        cc(50, 1, 9)                                // a ramp message of no hit: stays where it was sent
        hit(100) { cc(90, 1, 1); cc(90, 0, 1); cc(100, 1, 2); cc(100, 0, 2) }                                       // a hit on output A: the end of its shape, then its value
        stage.markLane(2); note(100, 1, 62); note(200, 1, 63)
        hit(200) { cc(200, 1, 3); cc(200, 0, 3) }
        hit(260) { cc(250, 1, 5); cc(250, 0, 5) }                                                                   // a hit whose value did not change: only its shape was sent
        hit(300) { cc(300, 1, 4); cc(300, 0, 4) }; note(300, 1, 64)
        stage.flush()
        XCTAssertEqual(host.log, ["90 1 b0 74 1", "90 0 b0 74 1", "100 1 b0 74 2", "100 0 b0 74 2",                 // the hit's group, ahead of the note of its sample AND of that note's tags
                                  "hue 7", "lane 0", "onset 1.5", "cell 3", "100 1 90 60 100", "100 0 90 60 100", "100 2 90 61 100", "100 0 91 61 100", "100 1 80 59 0", "50 1 b0 74 9",
                                  "lane 2", "100 1 90 62 100",
                                  "200 1 b0 74 3", "200 0 b0 74 3", "200 1 90 63 100", "250 1 b0 74 5", "250 0 b0 74 5", "300 1 b0 74 4", "300 0 b0 74 4", "300 1 90 64 100"])
        // a slot's own messages keep their order: when a later hit's group goes ahead of a note, the earlier hit's goes with it (a long buffer holding two hits of the slot, the second on another lane's note)
        let two = TagRec(); stage.target = two
        note(3100, 1, 60)
        hit(100) { cc(100, 1, 10) }; hit(3100) { cc(1100, 1, 11); cc(2100, 1, 12); cc(3100, 1, 13) }
        stage.flush()
        XCTAssertEqual(two.log, ["100 1 b0 74 10", "1100 1 b0 74 11", "2100 1 b0 74 12", "3100 1 b0 74 13", "3100 1 90 60 100"])
        // a note of another output's channel on ALL, and of another cable, pull nothing ahead
        let other = TagRec(); stage.target = other
        note(100, 0, 61, ch: 3); note(100, 2, 61)
        hit(100) { cc(100, 1, 2); cc(100, 0, 2) }
        stage.flush(); XCTAssertEqual(other.log.map { String($0.split(separator: " ")[2]) }, ["93", "90", "b0", "b0"])
        let host2 = G.Rec(); stage.target = host2
        // more than it holds: nothing is lost
        let big = host2
        for i in 0..<(CCFirstStage.capacity * 2 + 7) { note(Int64(i), 1, UInt8(i % 128)) }
        stage.flush(); XCTAssertEqual(big.ev.count, CCFirstStage.capacity * 2 + 7); XCTAssertEqual(big.ev.map { $0.t }, (0..<Int64(CCFirstStage.capacity * 2 + 7)).map { $0 })
    }
}
