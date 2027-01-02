//  ControllerEmitters.swift
//  EMITTER TOGGLES ON THE CONTROLLER (ferry 2027-01-02) §4: the row under a side's selector, A to D. Frames, colours, lights and words come from `EmitterRow.swift`; which outputs are out, and what a tap does, from `FourfoldEmitterDesk`. This paints
//  and passes on taps. It stands above the scenes: random mode and lock mode, which dim the card under it, leave it alone (§3.8).

import SwiftUI

struct FourfoldControllerEmitters: View {
    /// (Told when the instance changes, when its transport does, and when another is on the side.)
    @ObservedObject var scenes: FourfoldControllerScenes
    let side: FourfoldControllerSide, size: CGSize
    let onTap: (Int) -> Void
    @StateObject private var eye = Eye()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.fourfoldViewAppeared) private var appeared

    #if DEBUG
    @ObservedObject private var busy = FourfoldBusy.shared
    private var lit: Bool { busy.lights }      // §8.2: without them the row stands still
    #else
    private var lit: Bool { true }
    #endif

    /// What looks at the instance as a frame is drawn: its clock, and the notes it has sent since the last look. Nothing is published, and nothing here draws a page.
    private final class Eye: ObservableObject {
        private weak var unit: FourfoldAudioUnit?
        private var place: UInt64 = 0, clock = FourfoldBeatAnchor(), at = -Double.infinity
        let lights = FourfoldEmitterLights()
        func look(at u: FourfoldAudioUnit?, _ date: Date) -> Double {
            guard let u else { unit = nil; return 0 }
            if unit !== u { unit = u; place = u.noteRollNow; lights.forget(); clock = FourfoldBeatAnchor(); at = -.infinity }
            let now = Date(), t = now.timeIntervalSinceReferenceDate
            if t - at > 0.02 {      // (one frame is drawn in two layers)
                at = t
                let c = u.uiSceneClock; clock.sync(c.beat, tempo: c.tempo, playing: c.running, at: now)
                lights.take(u.readNoteRoll(from: &place), beat: clock.beat(on: now), tempo: c.tempo, now: t, playing: c.running)
            }
            return clock.beat(on: date)
        }
    }

    var body: some View {
        let u = scenes.unit, look = Self.look(u), running = u?.uiSceneClock.running ?? false, moves = running && (lit || look.cued != 0), f = FourfoldEmitterRowFrames(width: size.width)
        return ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !moves || !appeared)) { tl in
                // (`scenes.unit`, which is weak, and never `u`: SwiftUI keeps this closure, and with it an instance its host has removed. Found by `--grids`, 2027-01-02.)
                let beat = eye.look(at: scenes.unit, tl.date), other = running && !reduceMotion && look.cued != 0 && fourfoldEmitterBlinks(beat: beat)
                let shown = other ? look.turned : look
                ZStack(alignment: .topLeading) {
                    Ground(look: shown, size: size).equatable()
                    Canvas { ctx, _ in Self.lights(&ctx, shown, f, eye.lights, at: running ? tl.date.timeIntervalSinceReferenceDate : nil) }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            ForEach(0..<4, id: \.self) { o in
                Color.clear.contentShape(Rectangle()).onTapGesture { onTap(o) }
                    .accessibilityElement(children: .ignore).accessibilityLabel(FourfoldEmitterAX.label(side, o)).accessibilityValue(FourfoldEmitterAX.value(out: look.isOut(o), cued: look.isCued(o)))
                    .accessibilityAddTraits(.isButton).accessibilityAction { onTap(o) }.accessibilityIdentifier("controller.emitter.\(side == .left ? "left" : "right").\(o + 1)")
                    .frame(width: f.toggles[o].width, height: f.toggles[o].height).offset(x: f.toggles[o].minX, y: f.toggles[o].minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .opacity(u == nil ? FourfoldEmitterRowStyle.noInstance : 1).disabled(u == nil)      // §4.10
    }

    static func look(_ u: FourfoldAudioUnit?) -> FourfoldEmitterRowLook {
        guard let u else { return FourfoldEmitterRowLook() }
        return FourfoldEmitterRowLook(lines: u.uiEuclideousLines(), masters: OutGridMasters(riff: u.uiRiffMaster(), stack: u.uiStackMaster(), drum: u.uiDrumMaster(), kit: u.uiSwapMaster()), mutes: u.uiEuclideousOutputMutes(),
                                      laneSolo: u.uiEuclideousSoloMask(), partSolo: u.uiEuclideousPartSoloMask(), outSolo: u.uiEuclideousOutputSoloMask(), out: u.emitters.out, cued: u.emitters.cued)
    }

    // MARK: the paint

    /// §4.2 — a toggle's shape, `by` inside its edge.
    private static func shape(_ r: CGRect, _ radii: [CGFloat], by d: CGFloat = 0) -> Path {
        let b = r.insetBy(dx: d, dy: d), q = radii.map { max(0, $0 - d) }
        return Path { p in
            p.move(to: CGPoint(x: b.minX + q[0], y: b.minY))
            p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.maxY), radius: q[1])
            p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.maxY), tangent2End: CGPoint(x: b.minX, y: b.maxY), radius: q[2])
            p.addArc(tangent1End: CGPoint(x: b.minX, y: b.maxY), tangent2End: CGPoint(x: b.minX, y: b.minY), radius: q[3])
            p.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: q[0])
            p.closeSubpath()
        }
    }
    private static func triangle(_ r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() } }

    /// Everything but the lights. It is drawn again when what it shows changes, not with every frame.
    private struct Ground: View, Equatable {
        let look: FourfoldEmitterRowLook, size: CGSize
        var body: some View {
            typealias S = FourfoldEmitterRowStyle
            let f = FourfoldEmitterRowFrames(width: size.width), lip = Color.fourfoldThemed(dark: 0x000000, light: FourfoldStyle.lipInk, darkAlpha: 0, lightAlpha: FourfoldStyle.lipAlpha)
            return Canvas { ctx, _ in
                for o in 0..<4 {
                    let r = f.toggles[o], q = f.radii(o), lanes = look.routed(o), out = look.isOut(o), path = FourfoldControllerEmitters.shape(r, q)
                    let ink = Color(tone: lanes.isEmpty ? S.emptyInk : out ? S.outInk : S.inInk)
                    if lanes.isEmpty { ctx.fill(path, with: .color(Color(tone: S.emptyGround))) }
                    else if out { ctx.fill(path.offsetBy(dx: 0, dy: FourfoldStyle.lipOffset), with: .color(lip)); ctx.fill(path, with: .color(Color(tone: S.outGround))) }
                    else {
                        var c = ctx; c.clip(to: path)
                        for (k, l) in lanes.enumerated() { c.fill(Path(f.share(o, k, of: lanes.count)), with: .color(Color.fourfoldLaneThemed(l, .fill))) }
                    }
                    let m = f.mark(o)
                    if out { ctx.stroke(FourfoldControllerEmitters.triangle(m.insetBy(dx: 0.5, dy: 0.5)), with: .color(ink), style: StrokeStyle(lineWidth: 1, lineJoin: .round)) } else { ctx.fill(FourfoldControllerEmitters.triangle(m), with: .color(ink)) }
                    ctx.draw(Text(["A", "B", "C", "D"][o]).font(.system(size: FourfoldEmitterRowFrames.letterSize, weight: .heavy, design: .monospaced)).foregroundColor(ink), at: f.letter(o), anchor: .center)
                    if look.isCued(o) { let w = FourfoldEmitterRowFrames.border; ctx.stroke(FourfoldControllerEmitters.shape(r, q, by: w / 2), with: .color(Color(tone: S.border)), lineWidth: w) }
                }
            }
            .frame(width: size.width, height: size.height + FourfoldStyle.lipOffset)
        }
    }
    /// §4.4, §4.5, §4.7, §4.11. `at`: nil while the transport stands, when nothing is lit.
    private static func lights(_ ctx: inout GraphicsContext, _ look: FourfoldEmitterRowLook, _ f: FourfoldEmitterRowFrames, _ lights: FourfoldEmitterLights, at t: Double?) {
        typealias S = FourfoldEmitterRowStyle
        #if DEBUG
        let t = FourfoldBusy.shared.lights ? t : nil      // §8.2
        #endif
        for o in 0..<4 {
            let lanes = look.routed(o), out = look.isOut(o)
            for (k, l) in lanes.enumerated() {
                let flat = look.isSilent(l, o), r = f.light(o, k, of: lanes.count, flat: flat), p = Path(roundedRect: r, cornerRadius: min(FourfoldEmitterRowFrames.lightRadius, r.height / 2))
                ctx.fill(p, with: .color(out ? Color.fourfoldLaneThemed(l, .fill, darkAlpha: S.restOut) : Color(tone: S.inInk, alpha: S.restIn)))
                guard !flat, let t else { continue }
                let g = lights.light(l, o, at: t); guard g > 0.004 else { continue }
                var c = ctx; c.opacity = g
                c.fill(p, with: .color(out ? Color.fourfoldLaneThemed(l, .ink) : Color(tone: S.inHit)))
            }
        }
    }
}
