//  EmitterRow.swift
//  EMITTER TOGGLES ON THE CONTROLLER (ferry 2027-01-02) §4: the row of four toggles under a side's selector, for the view that paints it — what each output shows, its frames, its colours, its lights, its words. No view code here, and nothing that
//  decides what is heard: which outputs are out is the instance's (`FourfoldEmitters`), and what the scene silences is asked of `outGridState`, the function OUT is drawn from.

import CoreGraphics
import Foundation

/// What a side's row shows of its instance, but for the lights. Bit l of a mask is lane l, bit o output o.
struct FourfoldEmitterRowLook: Equatable {
    /// §4.3 — the lanes routed to each output, by either of their halves.
    var lanes: [UInt8] = [0, 0, 0, 0]
    /// §4.7 — …and of those the lanes the scene keeps silent there: each half that is routed there is off (its PLAY, its header's master) or silenced by a solo, or the output itself is muted or silenced by one.
    var silent: [UInt8] = [0, 0, 0, 0]
    var out: UInt8 = 0, cued: UInt8 = 0
    func isOut(_ o: Int) -> Bool { out & (UInt8(1) << UInt8(o)) != 0 }
    func isCued(_ o: Int) -> Bool { cued & (UInt8(1) << UInt8(o)) != 0 }
    func routed(_ o: Int) -> [Int] { (0..<4).filter { lanes[o] & (UInt8(1) << UInt8($0)) != 0 } }
    func isSilent(_ lane: Int, _ o: Int) -> Bool { silent[o] & (UInt8(1) << UInt8(lane)) != 0 }

    /// §4.8 — the cued toggles in their other look.
    var turned: FourfoldEmitterRowLook { var x = self; x.out ^= cued; return x }

    init() {}
    init(lines: [EuclidLine], masters: OutGridMasters, mutes: EuclideousOutputMutes, laneSolo: UInt8, partSolo: UInt8, outSolo: UInt8, out: UInt8, cued: UInt8) {
        let s = outGridState(lines: lines, masters: masters, mutes: mutes, soloSilenced: { euclideousPartSoloSilences(lane: $0, part: $1, soloMask: laneSolo, partMask: partSolo) }, ranks: { _, _ in 0 }, outSolo: outSolo, layout: .keys)
        self.out = out & 0x0F; self.cued = cued & 0x0F
        for o in 0..<4 { for lane in 0..<4 {
            let here = [lane * 2, lane * 2 + 1].filter { s.routed[$0] & (UInt8(1) << UInt8(o)) != 0 }, bit = UInt8(1) << UInt8(lane)
            guard !here.isEmpty else { continue }
            lanes[o] |= bit
            if s.notHeard(o) || here.allSatisfy({ !s.plays[$0] || s.soloSilenced[$0] }) { silent[o] |= bit }
        } }
    }
}

/// §4.1 to §4.3 — the frames, from the row's own corner.
struct FourfoldEmitterRowFrames: Equatable {
    static let height: CGFloat = 44, outerRadius: CGFloat = 12, innerRadius: CGFloat = 3
    static let mark = CGSize(width: 6, height: 7), markGap: CGFloat = 5, lettersY: CGFloat = 14, letterSize: CGFloat = 15
    static let light: CGFloat = 8, lightRadius: CGFloat = 1.5, lightsUp: CGFloat = 11, flat: CGFloat = 2, border: CGFloat = 2
    var toggles: [CGRect]
    /// The ferry's two rows: 7 between toggles in a side 577 wide, 6 in one 362 wide. Another width takes the nearer's.
    init(width: CGFloat) {
        let gap: CGFloat = width >= 470 ? 7 : 6, w = max(1, (width - 3 * gap) / 4)
        toggles = (0..<4).map { CGRect(x: CGFloat($0) * (w + gap), y: 0, width: w, height: Self.height) }
    }
    /// §4.2 — top left, top right, bottom right, bottom left.
    func radii(_ o: Int) -> [CGFloat] { let l = o == 0 ? Self.outerRadius : Self.innerRadius, r = o == 3 ? Self.outerRadius : Self.innerRadius; return [l, r, r, l] }
    /// The share of lane `k` of the `n` routed there: the toggle's whole height, and equal parts of its width.
    func share(_ o: Int, _ k: Int, of n: Int) -> CGRect { let t = toggles[o], w = t.width / CGFloat(max(1, n)); return CGRect(x: t.minX + CGFloat(k) * w, y: t.minY, width: w, height: t.height) }
    /// A light in its lane's share; `flat`: the line of a lane the scene silences there.
    func light(_ o: Int, _ k: Int, of n: Int, flat: Bool) -> CGRect {
        let s = share(o, k, of: n), h = flat ? Self.flat : Self.light
        return CGRect(x: s.midX - Self.light / 2, y: s.maxY - Self.lightsUp - h / 2, width: Self.light, height: h)
    }
    /// The play mark and the letter, centred together. The letter's width is its font's: 15 heavy monospaced.
    static let letterW: CGFloat = 9.3
    func mark(_ o: Int) -> CGRect { let t = toggles[o], w = Self.mark.width + Self.markGap + Self.letterW; return CGRect(x: t.midX - w / 2, y: t.minY + Self.lettersY - Self.mark.height / 2, width: Self.mark.width, height: Self.mark.height) }
    func letter(_ o: Int) -> CGPoint { let m = mark(o); return CGPoint(x: m.maxX + Self.markGap + Self.letterW / 2, y: m.midY) }
}

/// §4.4 to §4.11 — the colours: dark as the ferry has them, light from LIGHT MODE §1's tokens.
enum FourfoldEmitterRowStyle {
    typealias T = FourfoldStyle.Tone
    static let outGround = FourfoldTone(dark: 0x22252B, light: T.control.light), emptyGround = FourfoldTone(dark: 0x1D1F24, light: T.card.light)
    static let inInk = FourfoldTone(dark: 0x0D0F14, light: T.value.light), outInk = FourfoldTone(dark: 0xB4BAC4, light: T.label.light), emptyInk = FourfoldTone(dark: 0x808793, light: T.key.light)
    static let inHit = FourfoldTone(dark: 0xFFFFFF, light: T.value.light), border = T.sounding
    /// A light at rest: on a toggle that is in, and in dark on one that is out (the lane's colour there; in light it is the lane's fill, whole).
    static let restIn = 0.30, restOut = 0.28, noInstance = 0.32
}

/// §4.12.
enum FourfoldEmitterAX {
    static func label(_ side: FourfoldControllerSide, _ o: Int) -> String { "\(side == .left ? "Left" : "Right") output \(["A", "B", "C", "D"][o])" }
    static func value(out: Bool, cued: Bool) -> String { (out ? "out" : "in") + (cued ? ", cued" : "") }
}

/// §4.8 — the toggle that is cued shows its other look in every second half beat, so that toggles cued together blink together.
func fourfoldEmitterBlinks(beat: Double) -> Bool { let h = (beat * 2).rounded(.down); return h - 2 * (h / 2).rounded(.down) == 1 }

/// §4.7 — the lights: the hits of each lane at each output, on the timing of the built flare (`outGlow`, an output's token on OUT). One that only a Controller held back lights here as one that went out does (§4.5); one the scene held back
/// doesn't. They are OUT's own notes (`OutGridModel`), from the instance's records read from a place of this one's own.
final class FourfoldEmitterLights {
    private(set) var model = OutGridModel()
    private var last = -Double.infinity
    /// `now` and the feed's `at` on one clock, in seconds.
    func take(_ records: [NoteRollRecord], beat: Double, tempo: Double, now: Double, playing: Bool) {
        let gap = last.isFinite ? now - last : 0; last = now
        guard playing else { if model != OutGridModel() { model = OutGridModel() }; return }
        if records.count > NoteRollRing.capacity / 2 { model.close(at: now) }
        if !records.isEmpty {
            var f = OutGridFeed(); f.beat = beat; f.at = now; f.tempo = tempo
            model.ingest(records.map { r in var x = r; if !r.isEnd { x.mutedOuts = r.emitterOuts }; return x }, feed: f, now: now, gap: gap)
        }
        model.prune(at: now)
    }
    func forget() { model = OutGridModel(); last = -.infinity }
    func light(_ lane: Int, _ o: Int, at t: Double) -> Double {
        var l = 0.0
        for p in [lane * 2, lane * 2 + 1] { for n in model.notes[OutGridModel.button(part: p, output: o)] { l = max(l, n.glow(at: t)) } }
        return l
    }
}
