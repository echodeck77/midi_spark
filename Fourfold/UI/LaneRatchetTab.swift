//  LaneRatchetTab.swift — DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md) §4: one part (DRUM or KIT) of a lane's RATCH tab, closed, slim or open. It places the RATCH tab's own built views
//  (RatchPanelPainter.swift) in `laneRatchetFrames`' frames and feeds them the lane's ratchet: no control here is new except the DRUM / KIT toggle (§4.5).

import SwiftUI

struct LaneRatchetPartView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lane: Int
    let part: Int                       // 0 the drum, 1 the kit
    let r: EmitterRatchet
    let f: LaneRatchetPartFrames        // in the tab body's coordinates
    let accent: Color                   // lane100
    let playing: Bool
    let pulseScale: Double
    let strikes: () -> [EuclideousPulseStrike]
    @ObservedObject var live: LaneRatchetLive
    let onEdit: (Bool, @escaping (inout EmitterRatchet) -> Void) -> Void   // (a new undo step, the change)
    let onDragEnd: () -> Void
    let onSettings: () -> Void          // open or close this part's settings
    let onOpen: () -> Void              // open them (the PER HIT chip)

    private var slot: Int { lane * 2 + part }
    private var owner: Int { 8 + slot }                                       // how the built views name and index it (`emitterRatchetOwner`)
    private var dim: Double { r.on ? 1 : LaneRatchetMetrics.offDim }          // §4.8: off ⇒ strip, values and chips at 42 %, still editable
    private func setEdit(_ first: Bool, _ m: @escaping (inout EmitterRatchetSet) -> Void) { let o = owner; onEdit(first) { $0 = laneRatchetEdited($0, owner: o, m) } }
    private func at<V: View>(_ v: V, _ rect: CGRect) -> some View { v.frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY) }
    /// A slim part's control: the same look, taking touches a little above and below it (§4.7).
    private func touch<V: View>(_ v: V, _ rect: CGRect, _ action: @escaping () -> Void) -> some View {
        v.frame(width: rect.width, height: rect.height).padding(.top, f.touchUp).padding(.bottom, f.touchDown).contentShape(Rectangle()).onTapGesture(perform: action)
            .offset(x: rect.minX, y: rect.minY - f.touchUp)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            touch(toggle, f.toggle) { onEdit(true) { $0 = $0.toggledOn() } }
                .accessibilityElement(children: .ignore).accessibilityLabel(emitterRatchetToggleLabel(output: owner)).accessibilityValue(emitterRatchetToggleValue(on: r.on)).accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("laneRatch.toggle.\(lane).\(part)")
            at(strip, f.strip).opacity(dim)
            touch(settingsArt, f.settings, onSettings)
                .accessibilityElement(children: .ignore).accessibilityLabel(emitterRatchetConfigLabel(output: owner)).accessibilityValue(emitterRatchetConfigValue(open: f.mode == .open)).accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("laneRatch.settings.\(lane).\(part)")
            if f.mode != .slim { values.opacity(dim) }
            if let c = f.chips {
                at(EmitterRatchetChipGroup(r: r, size: c.size, output: owner, chipH: c.height, fontSize: 12, onChip: { n in onEdit(true) { $0 = $0.togglingCount(n) } }, onPerHitChip: onOpen), c).opacity(dim)
            }
            if f.rows.count == 3 { rows.opacity(dim) }
        }
    }

    // §4.5 the toggle: on ⇒ the card's fill mixed 30 % towards lane100 with a lane100 border; off ⇒ #1D1F24 with a #33373F border. §4.8: a hit that ratchets lifts the fill towards lane100 on the flare's timing.
    private var toggle: some View {
        TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60, reduceMotion: reduceMotion), paused: !playing)) { tl in
            let fl = laneRatchetFlare(lane: lane, part: part, strikes: strikes(), now: tl.date.timeIntervalSinceReferenceDate, scale: pulseScale)
            let lift = (fl?.ratcheted ?? false) ? (fl?.f ?? 0) : 0
            ZStack {
                RoundedRectangle(cornerRadius: LaneRatchetMetrics.radius).fill(Color(hex: r.on ? FourfoldStyle.card : 0x1D1F24))
                if r.on { RoundedRectangle(cornerRadius: LaneRatchetMetrics.radius).fill(accent.opacity(0.30 + 0.45 * lift)) }
                RoundedRectangle(cornerRadius: LaneRatchetMetrics.radius).strokeBorder(r.on ? accent : Color(hex: 0x33373F), lineWidth: 1)
                Text(part == 0 ? "DRUM" : "KIT").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: r.on ? 0xF2F4F7 : 0x9299A4)).lineLimit(1).fixedSize()
            }
        }
    }
    private var settingsArt: some View { EmitterRatchetConfigButton(output: owner, open: f.mode == .open, onTap: onSettings).allowsHitTesting(false) }

    // §4.6 the pattern strip: the RATCH strip as built, with the lane tab's hit fill and padding. It takes no touches except PER HIT's counts, with the settings open (a tap on a hit: 1 → 2 → 3 → 4, as built).
    private var strip: some View {
        let size = f.strip.size, open = f.mode == .open, pad = LaneRatchetMetrics.stripPad(steps: r.steps)
        let current = live.index(slot) ?? -1, flareSlot = live.flareIndex(slot) ?? current
        let s = euclideousRatchetStripV2(size: size, r: r, current: current, expanded: open, pad: pad)
        let maskNoOffset = emitterRatchetEffectiveMaskNoOffset(r)
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60, reduceMotion: reduceMotion), paused: !playing)) { tl in
            let fl = laneRatchetFlare(lane: lane, part: part, strikes: strikes(), now: tl.date.timeIntervalSinceReferenceDate, scale: pulseScale)
            EmitterRatchetStripV2View(size: size, r: r, current: current, expanded: open, flare: fl, flareSlot: flareSlot, accent: accent, hitFill: Color(hex: 0x2B2E36), hitTint: accent, pad: pad)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onEnded { v in
            guard let i = s.slots.firstIndex(where: { v.location.x >= $0.rect.minX && v.location.x <= $0.rect.maxX }), s.slots[i].isHit else { return }
            let ord = emitterRatchetHitOrdinal(index: i, steps: r.steps, offset: r.offset, patternMaskNoOffset: maskNoOffset), next = r.hitCount(ord) % 4 + 1
            onEdit(true) { $0 = $0.settingHitCount(ord, next) }
        }, including: open && r.perHitResolved ? .all : .none)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(emitterRatchetStripLabel(output: owner, r, counts: nil))
        .accessibilityIdentifier("laneRatch.strip.\(lane).\(part)")
    }

    // STEPS · HITS · OFFSET · CHANCE, and RESTART with the settings open: the built value cells.
    private var values: some View {
        let fields: [EmitterRatchetField] = f.values.count == 5 ? [.steps, .hits, .offset, .chance, .restart] : [.steps, .hits, .offset, .chance]
        return ForEach(Array(fields.enumerated()), id: \.offset) { c, field in
            if c < f.values.count {
                at(EmitterRatchetCell(output: owner, field: field, r: r, size: f.values[c].size, leadingRule: c > 0, onEdit: setEdit, onDragEnd: onDragEnd), f.values[c])
            }
        }
    }

    // §4.7 the three rows of an open part: STRIKES (×2 ×3 ×4; PER HIT), SPREAD (AUTO ½ 1 2 3 4; BEND), VEL (FLAT FADE SWELL; DEPTH) — the built controls.
    private func key(_ s: String) -> some View {
        Text(s).font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(8 * 0.08).foregroundColor(EmitterRatchetPalette.muted).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
    }
    private var rows: some View {
        let lengths: [EmitterStrikeLength] = [.auto, .half, .one, .two, .three, .four], vels: [EmitterStrikeVel] = [.flat, .fade, .swell]
        let who = emitterRatchetOwner(owner)
        return Group {
            at(key("STRIKES"), f.rows[0].key)
            at(EmitterRatchetChipGroup(r: r, size: f.rows[0].segments.size, output: owner, chipH: f.rows[0].segments.height, fontSize: 14, onChip: { n in onEdit(true) { $0 = $0.togglingCount(n) } })
                .opacity(r.perHitResolved ? 0.38 : 1).allowsHitTesting(!r.perHitResolved), f.rows[0].segments)
            at(EmitterRatchetPerHitSwitch(on: r.perHitResolved, output: owner) { onEdit(true) { $0 = $0.togglingPerHit() } }, f.rows[0].control)
            at(key("SPREAD"), f.rows[1].key)
            at(EmitterRatchetSegmented(options: ["AUTO", "\u{00BD}", "1", "2", "3", "4"], selected: lengths.firstIndex(of: r.lengthResolved) ?? 2, height: f.rows[1].segments.height, groupLabel: "\(who) strike length") { i in
                onEdit(true) { $0.length = lengths[i] } }, f.rows[1].segments)
            at(EmitterRatchetValueDragCell(label: "BEND", value: r.bendResolved, valueText: emitterRatchetBendText(r.bendResolved), map: emitterRatchetBendFromDrag, resetValue: 0, a11y: "\(who) bend",
                                           a11yValue: emitterRatchetBendText(r.bendResolved).lowercased(), step: EmitterRatchet.bendStep, onSet: { first, v in onEdit(first) { $0.bend = v } }, onDragEnd: onDragEnd), f.rows[1].control)
            at(key("VEL"), f.rows[2].key)
            at(EmitterRatchetSegmented(options: ["FLAT", "FADE", "SWELL"], selected: vels.firstIndex(of: r.velResolved) ?? 0, height: f.rows[2].segments.height, groupLabel: "\(who) strike velocity") { i in
                onEdit(true) { $0.vel = vels[i] } }, f.rows[2].segments)
            at(EmitterRatchetValueDragCell(label: "DEPTH", value: r.depthResolved, valueText: emitterRatchetDepthText(r.depthResolved), map: emitterRatchetDepthFromDrag, resetValue: 50, a11y: "\(who) velocity depth",
                                           a11yValue: "\(r.depthResolved) percent", step: EmitterRatchet.depthStep, onSet: { first, v in onEdit(first) { $0.depth = v } }, onDragEnd: onDragEnd)
                .opacity(r.velResolved == .flat ? 0.38 : 1), f.rows[2].control)
        }
    }
}
