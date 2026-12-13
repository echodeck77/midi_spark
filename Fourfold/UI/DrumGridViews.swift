//  DrumGridViews.swift — DRUM GRID ferry (2026-12-01), §2: the four XY pads, the LINK / LATCH tiles and the settings gear.
//  The pad reports touch FRACTIONS (0…1); all value/snap/link logic lives in EuclideousPage (which knows every lane + the axes).
//  Pure layout/looks are in Fourfold/Engine/Derivations.swift (`euclideousDrumPad*`). Device-owed: the feel, legibility, sizes.

import SwiftUI

/// §2.3 — one XY pad for a drum lane. A MELODIC lane's pad draws at 42 % with no puck and ignores touch (§2.6).
/// AMD 2 (§2/§3): two tappable corner labels (Y top-left, X bottom-right) each open that axis's PICKER in place of the pad.
struct EuclideousDrumPad: View {
    let lane: Int
    let accent: Color
    let isDrum: Bool
    let link: Bool
    /// §2.1 the two labels: each axis's parameter NAME and its VALUE string (X at the bottom-right, Y at the top-left).
    let xName: String
    let xValue: String
    let yName: String
    let yValue: String
    /// The puck's position as 0…1 fractions along each axis (0 = left/bottom, 1 = right/top).
    let fracX: Double
    let fracY: Double
    /// Grid-line fractions per axis (the parameter's steps) and whether each axis draws a centre line (centre-neutral).
    let gridX: [Double]
    let gridY: [Double]
    let centreX: Bool
    let centreY: Bool
    let reduceMotion: Bool
    /// The STRIKE PULSE feed (shared with the lane strip / riff) — the puck swells + glows accurately on each of this lane's hits, decaying on the same dejittered beat clock. `pulseScale` is the device's PULSE level (0 off · 0.6 subtle · 1 full); `pulseLive` keeps the 60 fps clock running for 1.5 s after the transport stops.
    let pulseFeed: EuclideousPulseFeed
    let pulseLane: Int
    let pulseScale: Double
    let pulseLive: Bool
    /// §5.8 while the grid's LOCK is on, draw a dashed lock RING at the lock values (its 0…1 fractions on this pad's axes), under the puck.
    let lockOn: Bool
    let lockFracX: Double
    let lockFracY: Double
    /// §3 the picker: which axis is open on THIS pad (0 none · 1 X · 2 Y), the choices for the open axis, and the selected index.
    let openAxis: Int
    let pickerChoices: [String]
    let pickerSelected: Int
    /// Touch reporting (all 0…1, origin top-left; the page inverts Y and snaps). The page owns link/latch/baseline.
    let onDown: () -> Void
    let onDrag: (_ fracX: Double, _ fracY: Double) -> Void
    let onUp: () -> Void
    let onDoubleTap: () -> Void
    /// §2.3 a corner label tap opens/closes that axis's picker (1 X · 2 Y). §3.2 a picker choice is picked by index; the axis letter tap closes it.
    let onLabelTap: (_ axis: Int) -> Void
    let onPick: (_ index: Int) -> Void

    @GestureState private var live = false
    @State private var touching = false
    @State private var lastTapAt: Date? = nil

    // §2.1 one corner label: NAME (9 pt heavy, 0.04 em, #9BA1AB) + 5 pt + VALUE (9 pt heavy, #F2F4F7). Touch = text + 6 all sides, ≥ 22 tall; a tap opens/closes the picker (never moves the puck).
    private func cornerLabel(name: String, value: String, axis: Int, trailing: Bool) -> some View {
        HStack(spacing: 5) {
            Text(name).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.04 * 9).foregroundColor(Color(hex: 0x9BA1AB))
            Text(value).font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
        }
        .padding(6).frame(minHeight: euclideousDrumLabelTouchHeight, alignment: trailing ? .trailing : .leading)
        .contentShape(Rectangle())
        .onTapGesture { onLabelTap(axis) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lane \(lane + 1) \(axis == 1 ? "X" : "Y") axis").accessibilityValue(name.lowercased()).accessibilityAddTraits(.isButton)
    }

    /// The puck's 0…1 pulse at `now`: the louder of this lane's latest riff + notes strike envelopes, on the shared STRIKE PULSE clock. 0 when PULSE is off (`pulseScale == 0`).
    private func puckPulse(now: Double) -> Double {
        guard pulseScale > 0 else { return 0 }
        var f = 0.0
        if let s = pulseFeed.latestHappened(lane: pulseLane, now: now, riff: true) { f = max(f, euclideousPulseEnvelopes(velocity: Int(s.riffVel), seconds: now - s.onsetAt, scale: pulseScale).f) }
        if let s = pulseFeed.latestHappened(lane: pulseLane, now: now, riff: false) { f = max(f, euclideousPulseEnvelopes(velocity: Int(s.notesVel), seconds: now - s.onsetAt, scale: pulseScale).f) }
        return f
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x14161A))
                RoundedRectangle(cornerRadius: 8).strokeBorder(accent.opacity(link ? 0.75 : 0.35), lineWidth: 1)   // §2.2: 35 %, 75 % while LINK is on
                if isDrum && openAxis != 0 {
                    pickerBody(size: geo.size)           // §3 the picker replaces the grid / labels / puck
                } else if isDrum {
                    Canvas { ctx, size in
                        // §2.2 faint grid lines at the parameters' steps + a centre line on any centre-neutral axis
                        for f in gridX { let x = CGFloat(f) * size.width
                            ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }, with: .color(Color.fourfoldOverlay(0.035)), lineWidth: 1) }
                        for f in gridY { let y = (1 - CGFloat(f)) * size.height
                            ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(Color.fourfoldOverlay(0.05)), lineWidth: 1) }
                        if centreX { let x = size.width / 2
                            ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }, with: .color(Color.fourfoldOverlay(0.12)), lineWidth: 1) }
                        if centreY { let y = size.height / 2
                            ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(Color.fourfoldOverlay(0.12)), lineWidth: 1) }
                    }
                    // §2.1 Y label top-left, X label bottom-right
                    cornerLabel(name: yName, value: yValue, axis: 2, trailing: false)
                    cornerLabel(name: xName, value: xValue, axis: 1, trailing: true)
                        .frame(width: w, height: h, alignment: .bottomTrailing)
                    // §5.8 the lock ring: 22 pt, no fill, 1.5 pt lane colour, dashed 3-on-2.5, at the lock values, UNDER the puck
                    if lockOn {
                        Circle().strokeBorder(accent, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5])).frame(width: 22, height: 22)
                            .position(x: min(max(11, CGFloat(lockFracX) * w), w - 11), y: min(max(11, (1 - CGFloat(lockFracY)) * h), h - 11))
                    }
                    // §2.3 the puck: 22 pt lane-colour circle, 2 pt #F2F4F7 border + shadow, centred on X / Y — drawn OVER the labels (§2.3).
                    // It SWELLS + glows (lane colour) on each of this lane's hits via the shared STRIKE PULSE feed — accurate to the beat, decaying on the dejittered clock.
                    let px = CGFloat(fracX) * w, py = (1 - CGFloat(fracY)) * h
                    TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
                        let f = reduceMotion ? 0 : puckPulse(now: tl.date.timeIntervalSinceReferenceDate)   // 0…1 strike envelope (0 when PULSE is off)
                        Circle().fill(accent).overlay(Circle().strokeBorder(Color(hex: 0xF2F4F7), lineWidth: 2))
                            .frame(width: 22, height: 22)
                            .shadow(color: accent.opacity(0.7 * f), radius: 4 + 11 * f)              // the strike glow, in the lane's colour
                            .shadow(color: Color.fourfoldShade(0.55), radius: 10, x: 0, y: 3)
                            .scaleEffect((touching && !reduceMotion ? 1.12 : 1.0) * (1 + 0.24 * f))   // a velocity-scaled swell on the hit
                            .position(x: min(max(11, px), w - 11), y: min(max(11, py), h - 11))
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture((isDrum && openAxis == 0) ? DragGesture(minimumDistance: 0)   // §3.4: no puck move while a picker is open
                .updating($live) { _, s, _ in s = true }
                .onChanged { g in
                    if !touching { touching = true; onDown() }
                    onDrag(Double(g.location.x / max(1, w)), Double(1 - g.location.y / max(1, h)))
                }
                .onEnded { g in
                    let moved = hypot(g.translation.width, g.translation.height)
                    touching = false
                    if moved <= 4 {   // a tap — a second within 0.35 s is a double tap → neutral (§2.4)
                        let now = Date()
                        if let last = lastTapAt, now.timeIntervalSince(last) < 0.35 { onDoubleTap(); lastTapAt = nil } else { lastTapAt = now; onUp() }
                    } else { onUp() }
                } : nil)
            .onChange(of: live) { v in if !v && touching { touching = false; onUp() } }   // a system-cancelled touch still releases (latch/neutral)
            .opacity(isDrum ? 1 : 0.42)   // §2.6 a MELODIC lane is inert at 42 %
            .accessibilityElement(children: .contain)   // §8.1/§8.2: the pad groups its two axis-label buttons (each reads its parameter + value); a melodic pad reads "melodic"
            .accessibilityLabel("Lane \(lane + 1) pad")
            .accessibilityValue(isDrum ? "" : "melodic")
        }
    }

    // §3.2 — the picker inside the pad: the axis letter (top-left, tap = close) + a 2-column grid of choices.
    @ViewBuilder private func pickerBody(size: CGSize) -> some View {
        let L = euclideousDrumPickerLayout(pad: size, count: pickerChoices.count)
        ZStack(alignment: .topLeading) {
            Text(openAxis == 1 ? "X" : "Y").font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x9BA1AB))
                .frame(width: L.letter.width, height: L.letter.height, alignment: .leading)
                .contentShape(Rectangle()).onTapGesture { onLabelTap(openAxis) }   // §3.4 a tap on the axis letter closes — gesture BEFORE .offset (a tap handler after .offset leaves the hit area at the un-offset origin)
                .accessibilityLabel("Close \(openAxis == 1 ? "X" : "Y") axis picker").accessibilityAddTraits(.isButton)
                .offset(x: L.letter.minX, y: L.letter.minY)
            ForEach(0..<pickerChoices.count, id: \.self) { i in
                let r = L.buttons[i], sel = i == pickerSelected
                Text(pickerChoices[i]).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.12 * 9).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundColor(sel ? Color(hex: 0x0D0F14) : Color(hex: 0xC9CDD4))
                    .frame(width: r.width, height: r.height)
                    .background(RoundedRectangle(cornerRadius: 6).fill(sel ? Color(hex: 0xEDEFF3) : .clear))
                    .overlay(sel ? nil : RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x33363E), lineWidth: 1))
                    .contentShape(Rectangle()).onTapGesture { onPick(i) }   // gesture BEFORE .offset (else the tap target stays at the un-offset origin — the bug that made choices unselectable)
                    .accessibilityLabel(pickerChoices[i].lowercased()).accessibilityAddTraits(sel ? [.isButton, .isSelected] : [.isButton])
                    .offset(x: r.minX, y: r.minY)
            }
        }.frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// §2.1 — a LINK / LATCH tile: on = #EDEFF3 fill / ink; off = control border / label. 22 tall, padding 0 10, radius 6, 9 pt heavy.
struct EuclideousDrumHeaderTile: View {
    let label: String
    let on: Bool
    let tap: () -> Void
    var body: some View {
        Text(label).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.12 * 9)
            .foregroundColor(on ? Color(hex: 0x0D0F14) : Color(hex: 0x9BA1AB))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color(hex: 0xEDEFF3) : .clear))
            .overlay(on ? nil : RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x33363E), lineWidth: 1))
            .contentShape(Rectangle())
            .onTapGesture(perform: tap)
            .accessibilityLabel(label.prefix(1).uppercased() + label.dropFirst().lowercased())   // "Link" / "Latch" / "Lock"
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
    }
}
