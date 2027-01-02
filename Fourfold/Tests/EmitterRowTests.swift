//  EmitterRowTests.swift
//  EMITTER TOGGLES ON THE CONTROLLER (ferry 2027-01-02) §7 test 10, its frames, and §4: what the row under a side's selector shows, lights and says.

import XCTest

final class EmitterRowTests: XCTestCase {
    private typealias F = FourfoldEmitterRowFrames
    private typealias L = FourfoldControllerLayout

    func testTheFerrysTwoRows() {
        for (w, h, wide, gap) in [(1190, 726, 139, 7), (760, 480, 86, 6)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            let l = L(size: CGSize(width: w, height: h)), r = l.emitters(.left), f = F(width: r.width)
            XCTAssertEqual(r.minY, 64); XCTAssertEqual(r.height, 44); XCTAssertEqual(r.width, l.cards[0].width); XCTAssertEqual(l.cards[0].minY, 116); XCTAssertEqual(l.emitters(.right).minX, l.cards[1].minX)
            XCTAssertEqual(f.toggles.map(\.width), [wide, wide, wide, wide]); for i in 1..<4 { XCTAssertEqual(f.toggles[i].minX - f.toggles[i - 1].maxX, gap, accuracy: 1e-9) }
        }
        let f = F(width: 577); XCTAssertEqual(f.radii(0), [12, 3, 3, 12]); XCTAssertEqual(f.radii(1), [3, 3, 3, 3]); XCTAssertEqual(f.radii(3), [3, 12, 12, 3])
        XCTAssertEqual(f.mark(1).size, CGSize(width: 6, height: 7)); XCTAssertEqual(f.mark(1).midY, 14); XCTAssertEqual(f.letter(1).y, 14); XCTAssertEqual((f.mark(1).minX + f.letter(1).x + F.letterW / 2) / 2, f.toggles[1].midX, accuracy: 1e-9)
        XCTAssertEqual(f.light(0, 1, of: 2, flat: false), CGRect(x: 139 * 0.75 - 4, y: 29, width: 8, height: 8)); XCTAssertEqual(f.light(0, 0, of: 1, flat: true), CGRect(x: 139 * 0.5 - 4, y: 32, width: 8, height: 2))
    }
    /// At every size of the Controller's own sweep: inside the side, nothing over anything else, and a toggle under 44 is flagged.
    func testEveryFrameAtEverySize() {
        for w in stride(from: 320, through: 1376, by: 8) { for h in stride(from: 320, through: 1376, by: 8) { for stacked in [false, true] {
            let l = L(size: CGSize(width: w, height: h), stacked: stacked), at = "\(w)\u{00D7}\(h) \(stacked)"
            for s in FourfoldControllerSide.allCases {
                let r = l.emitters(s), a = l.selectors[s.rawValue], c = l.cards[s.rawValue], f = F(width: r.width)
                XCTAssertEqual(r.minY - a.maxY, 8, accuracy: 1e-9); XCTAssertEqual(c.minY - r.maxY, 8, accuracy: 1e-9); XCTAssertEqual(r.minX, c.minX); XCTAssertEqual(r.width, c.width)
                XCTAssertGreaterThanOrEqual(l.tabs(s).minY - L.tabsUp, r.maxY, "\(at): the tabs' reach is clear of the toggles")
                XCTAssertEqual(f.toggles[3].maxX, r.width, accuracy: 1e-6); XCTAssertEqual(l.flags.contains(.toggle), f.toggles[0].width < 44, at)
                guard h % 64 == 0 else { continue }
                for o in 0..<4 { let t = f.toggles[o].insetBy(dx: -0.01, dy: -0.01); XCTAssertTrue(t.contains(f.mark(o))); XCTAssertLessThan(f.letter(o).x + F.letterW / 2, t.maxX)
                    for n in 1...4 { var last = -CGFloat.infinity; for k in 0..<n { let d = f.light(o, k, of: n, flat: false); if t.width >= 44 { XCTAssertTrue(t.contains(d), at); XCTAssertGreaterThan(d.minX, last + 1, at) }; last = d.maxX; XCTAssertGreaterThan(d.minY, f.mark(o).maxY + 2) } } }
            }
        } } }
        for size in MixPanelV2Tests.pageSizes.map({ $0.1 }) + [CGSize(width: 760, height: 480), CGSize(width: 480, height: 760), CGSize(width: 640, height: 480)] { XCTAssertFalse(L(size: size).flags.contains(.toggle), "\(size)") }
    }

    // MARK: what it shows

    private struct Dice { var s: UInt64; mutating func n(_ k: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(k)) }; mutating func yes(_ k: Int) -> Bool { n(k) == 0 } }
    private func document(_ r: inout Dice, painted: Bool = false) -> PluginState {
        var d = FourfoldScenesTests.fresh(), l = d.euclideousLinesResolved
        for i in 0..<4 { l[i].enabled = true; l[i].steps = 4; l[i].pulses = 2 + r.n(3); l[i].riffOn = !r.yes(3); l[i].notesOn = r.yes(2); l[i].litNotes = 0b101; l[i].riffOutMask = UInt8(r.n(16)); l[i].notesOutMask = UInt8(r.n(16)) }
        d.euclideousLines = l
        var m = EuclideousOutputMutes(); for o in 0..<4 where r.yes(3) { m[o] = EuclideousOutputMute(cells16: painted ? 0x3C3C : 0) }; d.euclideousOutputMutes = m
        if r.yes(3) { d.euclideousPartSoloMask = UInt8(r.n(256)) }; if r.yes(3) { d.euclideousOutputSoloMask = UInt8(r.n(16)) }; if r.yes(4) { d.riffMaster = false }; if r.yes(4) { d.stackMaster = false }
        return d
    }
    private func look(_ d: PluginState, out: UInt8 = 0, cued: UInt8 = 0) -> FourfoldEmitterRowLook {
        FourfoldEmitterRowLook(lines: d.euclideousLinesResolved, masters: OutGridMasters(riff: d.riffMasterResolved, stack: d.stackMasterResolved, drum: d.drumMasterResolved, kit: d.swapMasterResolved), mutes: d.euclideousOutputMutesResolved,
                               laneSolo: d.euclideousSoloMaskResolved, partSolo: d.euclideousPartSoloMaskResolved, outSolo: d.euclideousOutputSoloMaskResolved, out: out, cued: cued)
    }
    /// §4.3, §4.7: a lane has a light where it is routed, and a flat line exactly where the engine lets nothing of it out.
    func testALaneIsFlatExactlyWhereTheSceneSilencesIt() {
        var r = Dice(s: 7), flats = 0, lit = 0
        for n in 0..<300 {
            let d = document(&r), v = look(d), rig = GateRig(d); rig.partSolo = 0x100 | UInt16(d.euclideousPartSoloMaskResolved); rig.run(to: 4, frames: 512)
            var heard = [UInt8](repeating: 0, count: 4); for x in rig.router.rollRing.drain() where !x.isEnd { for o in 0..<4 where x.outs & (1 << UInt8(o)) != 0 { heard[o] |= 1 << (x.part >> 1) } }
            for o in 0..<4 { for lane in 0..<4 {
                let l = d.euclideousLinesResolved[lane], here = (l.riffOutMaskResolved(lane: lane) | l.notesOutMaskResolved(lane: lane)) & (1 << UInt8(o)) != 0
                XCTAssertEqual(v.routed(o).contains(lane), here, "\(n)"); guard here else { XCTAssertFalse(v.isSilent(lane, o)); continue }
                XCTAssertEqual(v.isSilent(lane, o), heard[o] & (1 << UInt8(lane)) == 0, "document \(n), lane \(lane + 1), output \(o)"); if v.isSilent(lane, o) { flats += 1 } else { lit += 1 }
            } }
        }
        XCTAssertGreaterThan(flats, 300); XCTAssertGreaterThan(lit, 300)
    }
    /// §4.5: an output that is out lights for the very hits it would send, and not for one that its own painted cells hold back.
    func testADeckThatIsOutLightsAsItWouldSound() {
        var r = Dice(s: 21), held = 0
        for n in 0..<60 {
            let d = document(&r, painted: true), a = GateRig(d), b = GateRig(d); b.put(0b0111); let lightsA = FourfoldEmitterLights(), lightsB = FourfoldEmitterLights(); var t = 0.0
            while a.beat < 8 {
                a.window(512); b.window(512); t += 512 / GateRig.sr
                let x = a.router.rollRing.drain(), y = b.router.rollRing.drain(), sx = x.filter { !$0.isEnd && $0.outs != 0 }, sy = y.filter { !$0.isEnd && $0.outs | $0.emitterOuts != 0 }
                XCTAssertEqual(sx.map { [$0.onBeat, Double($0.part), Double($0.pitch), Double($0.outs)] }, sy.map { [$0.onBeat, Double($0.part), Double($0.pitch), Double($0.outs | $0.emitterOuts)] }, "document \(n)"); held += sy.filter { $0.emitterOuts != 0 }.count
                XCTAssertTrue(y.allSatisfy { $0.isEnd || $0.outs & 0b0111 == 0 && $0.outs & $0.mutedOuts == 0 }); XCTAssertTrue(x.allSatisfy { $0.emitterOuts == 0 })
                lightsA.take(x, beat: a.beat, tempo: 120, now: t, playing: true); lightsB.take(y, beat: b.beat, tempo: 120, now: t, playing: true)
                for lane in 0..<4 { for o in 0..<4 where lightsA.light(lane, o, at: t) > 0 { XCTAssertGreaterThan(lightsB.light(lane, o, at: t), 0, "document \(n) at \(a.beat)") } }
            }
            lightsB.take([], beat: 8, tempo: 120, now: t, playing: false); for lane in 0..<4 { for o in 0..<4 { XCTAssertEqual(lightsB.light(lane, o, at: t), 0, "nothing is lit once it stops") } }
        }
        XCTAssertGreaterThan(held, 500)
    }
    func testALightRisesAndFallsAsAnOutputsTokenDoes() {
        let l = FourfoldEmitterLights(); l.take([], beat: 0, tempo: 120, now: 100, playing: true)
        l.take([NoteRollRecord(onBeat: 1, length: 0.5, pitch: 60, velocity: 100, part: 3, flags: 0b0010, rank: 1)], beat: 1, tempo: 120, now: 100.03, playing: true)
        for age in [0.0, 0.02, 0.05, 0.2, 0.26, 0.4, 0.6] { XCTAssertEqual(l.light(1, 1, at: 100.03 + age), outGlow(age: age, gate: 0.25), accuracy: 1e-9) }; XCTAssertEqual(l.light(1, 0, at: 100.1), 0); XCTAssertEqual(l.light(0, 1, at: 100.1), 0)
    }
    /// The page's feed is the page's: the row reads beside it.
    func testASecondReaderTakesNothingFromThePage() {
        func rec(_ i: Int) -> NoteRollRecord { NoteRollRecord(onBeat: Double(i), length: 1, pitch: 60, velocity: 1, part: 0, flags: 1, rank: 0) }
        let ring = NoteRollRing(); ring.push(rec(0)); var place = ring.now; XCTAssertEqual(ring.read(from: &place).records.count, 0, "it begins where the ring is"); for i in 1...5 { ring.push(rec(i)) }
        XCTAssertEqual(ring.read(from: &place).records.map(\.onBeat), [1, 2, 3, 4, 5]); XCTAssertEqual(ring.drain().map(\.onBeat), [0, 1, 2, 3, 4, 5]); ring.push(rec(6)); XCTAssertEqual(ring.drain().count, 1); XCTAssertEqual(ring.read(from: &place).records.count, 1); XCTAssertEqual(ring.read(from: &place).records.count, 0)
        for i in 0..<5000 { ring.push(rec(i)) }; let r = ring.read(from: &place); XCTAssertEqual(r.records.count, 4095); XCTAssertEqual(r.lost, 905); XCTAssertEqual(ring.dropped, 0); XCTAssertEqual(ring.drain().count, 4095); XCTAssertEqual(ring.dropped, 905)
    }
    func testTheCuedLookAndTheWords() {
        var v = FourfoldEmitterRowLook(); v.out = 0b0011; v.cued = 0b0110; XCTAssertEqual(v.turned.out, 0b0101); XCTAssertEqual(v.turned.cued, v.cued); XCTAssertEqual(v.turned.turned, v)
        XCTAssertEqual([0.0, 0.49, 0.5, 0.99, 1, 1.5, -0.25].map(fourfoldEmitterBlinks(beat:)), [false, false, true, true, false, true, true])
        typealias A = FourfoldEmitterAX
        XCTAssertEqual(A.label(.left, 0), "Left output A"); XCTAssertEqual(A.label(.right, 3), "Right output D"); XCTAssertEqual(A.value(out: false, cued: false), "in"); XCTAssertEqual(A.value(out: true, cued: false), "out"); XCTAssertEqual(A.value(out: true, cued: true), "out, cued")
    }
    /// §4.4 to §4.11, the numbers.
    func testTheColours() {
        typealias S = FourfoldEmitterRowStyle; typealias T = FourfoldStyle.Tone
        XCTAssertEqual([S.outGround, S.emptyGround, S.inInk, S.outInk, S.emptyInk, S.border].map(\.dark), [0x22252B, 0x1D1F24, 0x0D0F14, 0xB4BAC4, 0x808793, 0xF2F4F7]); XCTAssertEqual(S.inHit.dark, 0xFFFFFF)
        XCTAssertEqual([S.outGround, S.emptyGround, S.inInk, S.outInk, S.emptyInk, S.border].map(\.light), [T.control, T.card, T.value, T.label, T.key, T.sounding].map(\.light)); XCTAssertEqual(S.inHit.light, T.value.light)
    }

    // MARK: §5 Fourfold's own OUT

    /// An output that a Controller has put out looks as under its own mute in both of OUT's layouts, but its M isn't lit; and nothing else on the page moves.
    func testOUTShowsItAsAMuteWithItsMUnlit() {
        var r = Dice(s: 5)
        for _ in 0..<300 {
            let d = document(&r), shut = UInt8(r.n(16)); var muted = d.euclideousOutputMutesResolved; for o in 0..<4 where shut & (1 << UInt8(o)) != 0 { muted[o] = EuclideousOutputMute(cells16: 0, muteUnit: muted[o].muteUnit) }
            func state(_ m: EuclideousOutputMutes, _ shut: UInt8, _ y: FourfoldEmitterY) -> OutGridState {
                outGridState(lines: d.euclideousLinesResolved, masters: OutGridMasters(), mutes: m, soloSilenced: { _, _ in false }, ranks: { _, _ in 0xFF }, outSolo: d.euclideousOutputSoloMaskResolved, layout: y == .keys ? .keys : .headers, shut: shut)
            }
            for y in [FourfoldEmitterY.keys, .headers] {
                let is_ = state(d.euclideousOutputMutesResolved, shut, y), as_ = state(muted, 0, y)
                XCTAssertEqual(outButtonKinds(is_), outButtonKinds(as_))
                for o in 0..<4 { XCTAssertEqual(is_.isGrey(o), as_.isGrey(o)); XCTAssertEqual(is_.notHeard(o), as_.notHeard(o)); XCTAssertEqual(is_.heard[o].isFullyMuted, as_.heard[o].isFullyMuted); XCTAssertEqual(is_.isLit(.outMute(o)), d.euclideousOutputMutesResolved[o].isFullyMuted, "M is the session's") }
            }
            let seen = OutKeysSeen(mutes: d.euclideousOutputMutesResolved, laneSolo: 0, partSolo: 0, outSolo: d.euclideousOutputSoloMaskResolved, held: .none, shut: shut), as_ = OutKeysSeen(mutes: muted, laneSolo: 0, partSolo: 0, outSolo: d.euclideousOutputSoloMaskResolved, held: .none)
            for o in 0..<4 { XCTAssertEqual(seen.heard[o].isFullyMuted, as_.heard[o].isFullyMuted, "what every other tab reads") }
        }
    }
    private enum FourfoldEmitterY { case keys, headers }
}
