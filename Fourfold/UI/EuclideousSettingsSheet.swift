//  EuclideousSettingsSheet.swift
//  "Fourfold settings (a gear, one sheet, three tabs)" (ferry 2026-10-15). A plain overlay on
//  EuclideousPage, the same presentation idiom as its key pop-up/chord grid — the engine never stops.
//  SwiftUI-only, a standalone View struct taking every callback it needs (no implicit page-global
//  access), same shape as CogPage/EuclidLaneBox.

import SwiftUI

/// §2.3: "one fixed height for all three tabs: the tallest tab's natural height at that width" — measured
/// live (not hand-derived as a text-wrap-aware formula, which would drift from real font metrics the first
/// time a description's wording changes) via a hidden copy of PORTS' own content, always rendered
/// off-screen regardless of which tab is actually showing. A disclosed implementation choice: §2.3's own
/// words ask for "one formula, like the header ladder," but the header ladder's own inputs are all fixed
/// numeric constants — these rows include wrapped prose, which a live measurement reproduces exactly and a
/// hand-rolled formula could only approximate.
private struct FFSHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
/// RATCH tab ferry (2026-10-28) §7.4: the CLOCK tab's natural height, measured only in DEBUG (the FX COUNTS block makes it as tall as the others, so the sheet must size to it or it would silently scroll).
private struct FFSClockHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
/// SOURCES STACK ferry (2026-10-26) §6.3: the MIDI IN tab's natural height, measured only in DEBUG (the CLASHES
/// block makes it the tallest tab, so the sheet must size to it or it would silently scroll).
private struct FFSMidiInHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct EuclideousSettingsSheet: View {
    @Binding var tab: Int   // 0 MIDI IN · 1 PORTS · 2 CLOCK — owned by the caller so it persists in memory, not saved (§2.6)
    let containerW: CGFloat
    let containerH: CGFloat
    let headerBottomY: CGFloat
    let onCloseSheet: () -> Void

    // MIDI IN (§3)
    let midiInMask: UInt16
    let onSetMidiInMask: (UInt16) -> Void
    let ignoreAllNotesOff: Bool
    let onSetIgnoreAllNotesOff: (Bool) -> Void

    // PORTS (CARD BACKS, 2026-10-28 — the nine ports' eight steppers are four again): one channel per OUTPUT, A–D in order
    let busChannels: [Int]        // 1-based, one per output: A, B, C, D (index = output, `FourfoldPorts`)
    let allOutputName: String     // the REAL host-visible name for the "All" cable — NOT assumed "FOURFOLD ALL"
    let onSetBusChannel: (Int, Int) -> Void   // (output 0...3, new 1-based channel)
    let onAllNotesOff: () -> Void

    // CLOCK (§5)
    let hostStopBehavior: EuclideousHostStopBehavior
    let onSetHostStopBehavior: (EuclideousHostStopBehavior) -> Void
    /// false (the standalone Fourfold app, 2026-10-23): the app's own transport is the clock, so "when the host stops" has no meaning and the row is not shown.
    var showsHostStopBehavior: Bool = true

    // SAME-NOTE GAP GUARD (2026-10-31): default ON. Shortens a riff note whose next hit repeats its pitch so a host that
    // delivers MIDI at buffer granularity (AUM at a large buffer) can't merge the off with the identical next on.
    let sameNoteGuard: Bool
    let onSetSameNoteGuard: (Bool) -> Void
    // GATE TAB §5.3 (2026-12-09): MIN NOTE — no note is shorter than this (1–50 ms, default 10). A session setting (undoable, kept across preset loads).
    var minNoteMs: Int = euclideousMinNoteMsDefault
    var onSetMinNoteMs: (Int) -> Void = { _ in }
    // SEQ ferry 1 (2026-12-18) §5: dev-only — the sequence's switch and the button that builds a test sequence. The controls are `#if DEBUG`.

    // PULSE (ferry 2026-10-20, §7.1): a device-wide display preference — 0 OFF · 1 SUBTLE · 2 FULL — shown beside CLOCK's own row. Not in the document, no undo.
    let pulseLevel: Int
    let onSetPulseLevel: (Int) -> Void

    // SOURCES STACK ferry (2026-10-26) §6: CLASHES — a DEV-build-only rig setting (ALLOW/DROP, judged by ear).
    // The inputs are carried unconditionally; the control + the second height-measure below are `#if DEBUG`.
    let clashPolicy: ClashPolicy
    let onSetClashPolicy: (ClashPolicy) -> Void
    // RATCH tab ferry (2026-10-28) §7: FX COUNTS — a DEV-build-only rig setting (HITS · STEPS, judged by ear), on the CLOCK tab. Carried unconditionally; the control + the third height measure are `#if DEBUG`.
    let fxCounts: FxCountsMode
    let onSetFxCounts: (FxCountsMode) -> Void
    // CHORD CANON ferry (2026-10-31): ENTRY — a DEV-build-only rig setting (WRAP · CHORD 1 · WAIT, judged by ear), on the CLOCK tab. Carried unconditionally; the control is `#if DEBUG`.
    let canonEntry: CanonEntry
    let onSetCanonEntry: (CanonEntry) -> Void
    /// FOURFOLD MINI §7.3: the card is the phone's page, everything below the header, with nothing dimmed behind it; its tabs and rows as built, without their explanations (labels and values only), and no dev row for a thing the Mini hasn't got.
    var phone: Bool = false

    // MIX ROWS (2026-11-03): the dev-only MIX STRIP choice (a rig setting in UserDefaults, read by the page too).
    @AppStorage(euclideousMixStripModeKey) private var mixStripModeRaw: String = EuclideousMixStripMode.fit.rawValue
    // MIX v2 (2026-11-05) §8.1: the dev-only MIX TOGGLES choice (FILLED | OUTLINE), a rig setting like MIX STRIP.
    @AppStorage(euclideousMixToggleModeKey) private var mixToggleModeRaw: String = EuclideousMixToggleMode.filled.rawValue
    // LANE STRIP BANDS (2026-11-12) §5.7: the dev-only STRIP CC toggle (the faint CC trace on each lane strip), a rig setting like MIX STRIP; release builds always draw it.
    @AppStorage("fourfold.stripCC") private var stripCCOn: Bool = true
    @AppStorage("fourfold.compactMode") private var compactModeRaw: String = "off"   // COMPACT (2026-11-26): dev-only OFF (default) · AUTO · ALWAYS; the page reads the same key
    @AppStorage(FourfoldAppearance.key) private var appearanceRaw: Int = FourfoldAppearance.dark.rawValue   // LIGHT MODE SPIKE (2026-12-13): DARK (default) · LIGHT · SYSTEM; the root view reads the same key
    // DEMO MODE ferry (2026-12-18) §4: TOUCH MARKS (OFF · ON; every build since 2026-12-22) and dev-only RANDOM (FREE · FIXED) — device settings in UserDefaults;
    // RANDOM is read through `fourfoldDemoRandomFixed`, which a release build always reads as FREE.
    @AppStorage(fourfoldDemoTouchMarksKey) private var demoTouchMarks: Bool = false
    @AppStorage(fourfoldDemoRandomFixedKey) private var demoRandomFixed: Bool = false
    @State private var portsNaturalHeight: CGFloat = 0
    @State private var midiInNaturalHeight: CGFloat = 0   // §6.3: measured only in DEBUG (the CLASHES block makes MIDI IN the tallest tab)
    @State private var clockNaturalHeight: CGFloat = 0    // RATCH tab §7.4: measured only in DEBUG (the FX COUNTS block grows CLOCK)
    @State private var allNotesOffSentAt: Date? = nil
    #if DEBUG
    @State private var iconProbeResult = ""   // AU ICON PROBE (2026-11-18): the last run's per-identity report
    #endif

    private let laneColours = EuclideousRingPalette.laneMark

    var body: some View {
        let cardW = euclideousSettingsSheetWidth(containerW: containerW, phone: phone)
        let fixedChrome: CGFloat = 44 + 8 + 36 + 8 + 16 + 8 /* title+gap+tabs+gap+footer+gap-before-footer */ + 16 /* card padding ×2, sp8 each side */
        // §6.3: PORTS is normally the tallest tab, but in DEBUG the CLASHES block makes MIDI IN taller — size to the max.
        #if DEBUG
        let desired = max(1, max(portsNaturalHeight, max(midiInNaturalHeight, clockNaturalHeight))) + fixedChrome
        #else
        let desired = max(1, max(portsNaturalHeight, clockNaturalHeight)) + fixedChrome   // GATE TAB §5.3: MIN NOTE grows CLOCK — measured in release too
        #endif
        let available = max(1, containerH - headerBottomY - 16)
        let cardH = phone ? max(1, containerH - headerBottomY) : min(desired, available)

        return ZStack(alignment: .topTrailing) {
            if !phone {
                Color(hex: 0x0C0E12).opacity(0.58)
                    .frame(width: containerW, height: max(0, containerH - headerBottomY))
                    .offset(y: headerBottomY)
                    .contentShape(Rectangle())
                    .onTapGesture { onCloseSheet() }
                    .accessibilityHidden(true)
            }

            card(width: cardW, height: cardH)
                .offset(y: headerBottomY + (phone ? 0 : 8))
                .background(Group { if !phone {   // PHONE: the card is as tall as the page, so there is nothing to measure
                    // Hidden PORTS measurement — always rendered, never shown, drives the ONE fixed height.
                    portsTabContent(measuring: true)
                        .frame(width: cardW - 16, alignment: .top)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(GeometryReader { g in Color.clear.preference(key: FFSHeightKey.self, value: g.size.height) })
                        .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
                } })
                .onPreferenceChange(FFSHeightKey.self) { portsNaturalHeight = $0 }
                #if DEBUG
                .background(Group { if !phone {   // §6.3: the DEBUG-only second measure — MIDI IN (with its CLASHES block) is now the tallest tab
                    midiInTabContent
                        .frame(width: cardW - 16, alignment: .top)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(GeometryReader { g in Color.clear.preference(key: FFSMidiInHeightKey.self, value: g.size.height) })
                        .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
                } })
                .onPreferenceChange(FFSMidiInHeightKey.self) { midiInNaturalHeight = $0 }
                #endif
                .background(Group { if !phone {   // RATCH tab §7.4: the third measure — CLOCK (its FX COUNTS block in DEBUG; GATE TAB §5.3: its MIN NOTE row in every build)
                    clockTabContent
                        .frame(width: cardW - 16, alignment: .top)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(GeometryReader { g in Color.clear.preference(key: FFSClockHeightKey.self, value: g.size.height) })
                        .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
                } })
                .onPreferenceChange(FFSClockHeightKey.self) { clockNaturalHeight = $0 }
        }
    }

    private func card(width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 8) {
            titleRow
            tabRow
            ScrollView(.vertical, showsIndicators: phone) {
                Group {
                    switch tab {
                    case 0: midiInTabContent
                    case 1: portsTabContent(measuring: false)
                    default: clockTabContent
                    }
                }
            }
            .frame(maxHeight: .infinity)
            footerRow
        }
        .padding(8)
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1B1D23)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x3A3E47), lineWidth: 1))
        .shadow(color: .black.opacity(phone ? 0 : 0.45), radius: 20, y: 16)   // the phone's page lies on nothing
        // `.contain` makes the card ONE labelled group around its children; without it SwiftUI stamps "Settings" over every child's own label (the tabs, the close button, the scroll view all read "Settings").
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings")
    }

    // MARK: - Title row (§2.5)

    private var titleRow: some View {
        HStack {
            Text("SETTINGS").font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.16 * 11)
                .foregroundColor(Color(hex: 0xF2F4F7))
            Spacer()
            Image(systemName: "xmark").font(.system(size: 18, weight: .regular)).foregroundColor(Color(hex: 0x8A909A))
                .frame(width: 44, height: 44).contentShape(Rectangle())
                .onTapGesture { onCloseSheet() }
                .accessibilityLabel("Close settings").accessibilityAddTraits(.isButton)
        }
        .padding(.leading, 8)
        .frame(height: 44)
    }

    // MARK: - Tab row (§2.6)

    private var tabRow: some View {
        HStack(spacing: 4) {
            ForEach(FourfoldFeatures.current.input ? [0, 1, 2] : [1, 2], id: \.self) { i in   // FOURFOLD MINIS §10.3: no MIDI IN tab without input
                let selected = tab == i
                let name = ["MIDI IN", "PORTS", "CLOCK"][i]
                VStack(spacing: 0) {
                    Text(name).font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.08 * 11)
                        .foregroundColor(selected ? Color(hex: 0xF2F4F7) : Color(hex: 0xAAB0BA))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Rectangle().fill(Color(hex: FourfoldSelect.switchFill(selected))).frame(height: 2)
                }
                .contentShape(Rectangle())
                .onTapGesture { tab = i }
                .accessibilityAddTraits(.isButton)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityLabel(name)
            }
        }
        .frame(height: 36)
    }

    // MARK: - Shared block/control chrome (§2.7/§2.8)

    private func block<Content: View>(name: String, value: String? = nil, description: String? = nil, @ViewBuilder control: () -> Content) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(name).font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(0.14 * 9)
                    .foregroundColor(Color(hex: 0x8A909A))
                if let value {
                    Spacer()
                    Text(value).font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.06 * 11)
                        .foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).truncationMode(.tail)
                }
            }
            .frame(height: 16)
            .frame(maxWidth: phone ? .infinity : nil)   // PHONE §7.3: every block at the page width; elsewhere the description makes it so
            control()
            if let description, !phone {   // SOURCES STACK §6.2: the DEBUG CLASHES block passes none — no description line
                Text(description).font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(Color(hex: 0xAAB0BA)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x22252C)))
    }

    /// §2.8: the header source control's own segmented shape — container 32 tall #2A2D34 radius 8 sp4 inset;
    /// segments 24 tall radius 6 fixed widths; selected #DFE3EA/ink, unselected no-fill/#AAB0BA. Leading-
    /// aligned, never stretched.
    private func segmented(_ items: [(label: String, width: CGFloat)], selected: Int, onSelect: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                let sel = selected == i
                Text(items[i].label).font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(0.06 * 10)
                    .foregroundColor(sel ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA))
                    .frame(width: items[i].width, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6).fill(sel ? Color(hex: 0xDFE3EA) : Color.clear))
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(i) }
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x2A2D34)))
    }

    // MARK: - MIDI IN tab (§3)

    private var midiInTabContent: some View {
        VStack(spacing: 8) {
            block(name: "LISTEN ON", value: euclideousListenOnValueLabel(mask: midiInMask),
                  description: "MIDI IN plays notes from these channels.") {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        let allOn = euclideousListenOnAllIsLit(midiInMask)
                        Text("ALL").font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(0.06 * 10)
                            .foregroundColor(allOn ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA))
                            .frame(width: 44, height: 68)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(allOn))))
                            .contentShape(Rectangle())
                            .onTapGesture { onSetMidiInMask(euclideousListenOnAfterAllTap()) }
                            .accessibilityLabel("All channels").accessibilityAddTraits(.isButton).accessibilityAddTraits(allOn ? .isSelected : [])
                        channelGrid
                    }
                }
            }
            block(name: "ALL-NOTES-OFF", description: "Some apps send all-notes-off between chords. IGNORE keeps your chord; real note-offs still work.") {
                segmented([("IGNORE", 64), ("OBEY", 48)], selected: ignoreAllNotesOff ? 0 : 1) { i in
                    onSetIgnoreAllNotesOff(i == 0)
                }
            }
            #if DEBUG
            // SOURCES STACK ferry (2026-10-26) §6: dev-only CLASHES — ALLOW keeps every stacked note, DROP thins a
            // lower layer's note a semitone from a higher layer's. No description line (§6.2 overrides §2.7 here).
            block(name: "CLASHES") {
                segmented([("ALLOW", 56), ("DROP", 48)], selected: clashPolicy == .allow ? 0 : 1) { i in
                    onSetClashPolicy(i == 0 ? .allow : .drop)
                }
            }
            // DEMO MODE ferry (2026-12-18) §4.2: beside CLASHES, no description line. Takes effect at once (§4.3). (TOUCH MARKS moved to CLOCK, in every build, 2026-12-22.)
            if !phone {   // the Mini has no dice
                block(name: "RANDOM") {
                    segmented([("FREE", 48), ("FIXED", 56)], selected: demoRandomFixed ? 1 : 0) { i in setDemoRandomFixed(i == 1) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Random")
                .accessibilityValue(demoRandomFixed ? "FIXED" : "FREE")
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { _ in setDemoRandomFixed(!demoRandomFixed) }
            }
            // SEQ v2 §4.7: SEQ TEST sat here. BUILD on the empty SEQ tab replaces it.
            #endif
        }
    }
    #if DEBUG
    /// §3.4: switching FIXED on starts the fixed generator over, so the next dice press after it is always the same one.
    private func setDemoRandomFixed(_ on: Bool) {
        if on && !demoRandomFixed { FourfoldDemoRandom.shared.reseed() }
        demoRandomFixed = on
    }
    #endif
    private var channelGrid: some View {
        VStack(spacing: 4) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(1...8, id: \.self) { col in
                        let ch = row * 8 + col
                        let lit = euclideousListenOnChannelIsLit(mask: midiInMask, channel1based: ch)
                        Text("\(ch)").font(.system(size: 11, weight: .heavy, design: .monospaced)).monospacedDigit()
                            .foregroundColor(lit ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA))
                            .frame(maxWidth: .infinity).frame(height: 32)
                            .background(RoundedRectangle(cornerRadius: 6).fill(lit ? Color(hex: 0xDFE3EA) : Color(hex: 0x2A2D34)))
                            .contentShape(Rectangle())
                            .onTapGesture { onSetMidiInMask(euclideousListenOnAfterChannelTap(mask: midiInMask, channel1based: ch)) }
                            .accessibilityLabel("Channel \(ch)").accessibilityAddTraits(.isButton).accessibilityAddTraits(lit ? .isSelected : [])
                    }
                }
            }
        }
    }

    // MARK: - PORTS tab (CARD BACKS, 2026-10-28: one channel stepper per output A–D)

    private func portsTabContent(measuring: Bool) -> some View {
        VStack(spacing: 8) {
            block(name: "CHANNELS", description: "Each output stamps its notes with its own channel. \(allOutputName.uppercased()) carries all four together, told apart by these.") {
                VStack(spacing: 4) {
                    ForEach(euclideousPortsTabRows(), id: \.lane) { row in
                        portsLaneRow(row, interactive: !measuring)
                    }
                }
            }
            block(name: "STUCK NOTES", value: (allNotesOffSentAt.map { Date().timeIntervalSince($0) < 0.9 } ?? false) ? "SENT" : nil,
                  description: "Ends every note Fourfold is sounding.") {
                let sent = allNotesOffSentAt.map { Date().timeIntervalSince($0) < 0.9 } ?? false
                Text("ALL NOTES OFF").font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(0.06 * 10)
                    .foregroundColor(sent ? Color(hex: 0x0D0F14) : Color(hex: 0xF2F4F7))
                    .frame(height: 32).padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: 8).fill(sent ? Color(hex: 0xDFE3EA) : Color(hex: 0x2A2D34)))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard measuring == false else { return }
                        onAllNotesOff()
                        withAnimation(.easeInOut(duration: 0.15)) { allNotesOffSentAt = Date() }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                            withAnimation(.easeInOut(duration: 0.15)) { allNotesOffSentAt = nil }
                        }
                    }
                    .accessibilityLabel("All notes off")
            }
        }
    }
    /// One output's row: its letter in the lane colour, then its channel stepper.
    private func portsLaneRow(_ row: EuclideousPortsTabRow, interactive: Bool) -> some View {
        let letter = Text(row.letter).font(.system(size: 12, weight: .heavy, design: .monospaced))
            .foregroundColor(row.lane < laneColours.count ? laneColours[row.lane] : Color(hex: 0xF2F4F7))
            .frame(width: EuclideousPortsRowMetrics.letterW)
            .accessibilityHidden(true)
        return HStack(spacing: EuclideousPortsRowMetrics.gap) {
            letter
            ForEach(row.ports, id: \.bus) { port in portsStepper(port, interactive: interactive) }
        }
        .frame(height: 32)
    }
    /// GATE TAB §5.3: the PORTS stepper's looks (chevrons, value, #2A2D34 well) for a millisecond value.
    private func msStepper(_ v: Int, range: ClosedRange<Int>, _ set: @escaping (Int) -> Void) -> some View {
        let atMin = v <= range.lowerBound, atMax = v >= range.upperBound
        return HStack(spacing: 0) {
            Image(systemName: "chevron.left").font(.system(size: 12, weight: .heavy))
                .foregroundColor(Color(hex: 0xAAB0BA)).opacity(atMin ? 0.4 : 1)
                .frame(width: 32, height: 32).contentShape(Rectangle())
                .onTapGesture { if !atMin { set(v - 1) } }
            Text("\(v) ms").font(.system(size: 12, weight: .heavy, design: .monospaced)).monospacedDigit()
                .foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).frame(width: 48)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .heavy))
                .foregroundColor(Color(hex: 0xAAB0BA)).opacity(atMax ? 0.4 : 1)
                .frame(width: 32, height: 32).contentShape(Rectangle())
                .onTapGesture { if !atMax { set(v + 1) } }
        }
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x2A2D34)))
    }
    private func portsStepper(_ port: EuclideousPortsTabPort, interactive: Bool) -> some View {
        let ch = port.bus < busChannels.count ? busChannels[port.bus] : port.bus + 1
        let atMin = ch <= 1, atMax = ch >= 16
        return HStack(spacing: 4) {
            Text(port.label).font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(0.14 * 9)
                .foregroundColor(Color(hex: 0x8A909A)).lineLimit(1)
                .frame(width: 36, alignment: .leading)
            HStack(spacing: 0) {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .heavy))
                    .foregroundColor(Color(hex: 0xAAB0BA)).opacity(atMin ? 0.4 : 1)
                    .frame(width: 32, height: 32).contentShape(Rectangle())
                    .onTapGesture { if interactive, !atMin { onSetBusChannel(port.bus, ch - 1) } }
                    .accessibilityLabel("Decrease channel")
                Text("\(ch)").font(.system(size: 12, weight: .heavy, design: .monospaced)).monospacedDigit()
                    .foregroundColor(Color(hex: 0xF2F4F7)).frame(width: 20)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .heavy))
                    .foregroundColor(Color(hex: 0xAAB0BA)).opacity(atMax ? 0.4 : 1)
                    .frame(width: 32, height: 32).contentShape(Rectangle())
                    .onTapGesture { if interactive, !atMax { onSetBusChannel(port.bus, ch + 1) } }
                    .accessibilityLabel("Increase channel")
            }
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x2A2D34)))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(euclideousPortChannelAccessibilityLabel(bus: port.bus, channel: ch))
    }

    // MARK: - CLOCK tab (§5)

    private var clockTabContent: some View {
        VStack(spacing: 8) {
            if showsHostStopBehavior {
                block(name: "WHEN THE HOST STOPS",
                      description: "KEEP PLAYING runs Fourfold on its own clock while the host is stopped. STOP waits for the host.") {
                    segmented([("KEEP PLAYING", 104), ("STOP", 48)], selected: hostStopBehavior == .keepPlaying ? 0 : 1) { i in
                        onSetHostStopBehavior(i == 0 ? .keepPlaying : .stop)
                    }
                }
            }
            block(name: "SAME-NOTE GAP",
                  description: "When a riff note is immediately followed by the same pitch, leave a tiny gap before the repeat so a host delivering MIDI in large buffers can't merge them into a clipped or stuck note. ON unless a host times finely.") {
                segmented([("ON", 48), ("OFF", 48)], selected: sameNoteGuard ? 0 : 1) { i in
                    onSetSameNoteGuard(i == 0)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Same-note gap")
            .accessibilityValue(sameNoteGuard ? "on" : "off")
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { _ in onSetSameNoteGuard(!sameNoteGuard) }
            block(name: "MIN NOTE",
                  description: "The shortest a gate length can be.") {   // Paul 2026-12-09 (review): a part's next note may still end a note sooner — the floor is on the gate length, not a promise about every note
                msStepper(minNoteMs, range: euclideousMinNoteMsRange) { onSetMinNoteMs($0) }
            }
            .accessibilityElement(children: .ignore)   // §6.3: one adjustable element
            .accessibilityLabel(euclideousMinNoteSpokenLabel)
            .accessibilityValue(euclideousMinNoteSpokenValue(minNoteMs))
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: onSetMinNoteMs(min(euclideousMinNoteMsRange.upperBound, minNoteMs + 1))
                case .decrement: onSetMinNoteMs(max(euclideousMinNoteMsRange.lowerBound, minNoteMs - 1))
                @unknown default: break
                }
            }
            #if DEBUG
            // RATCH tab ferry (2026-10-28) §7: dev-only FX COUNTS — what an output's ratchet counts: HITS (the emitter hits that leave on the output) or STEPS (the striking lane's pattern step). No value, no description line.
            if FourfoldFeatures.current.ratch {
                block(name: "FX COUNTS") {
                    segmented([("HITS", 48), ("STEPS", 56)], selected: fxCounts == .hits ? 0 : 1) { i in
                        onSetFxCounts(i == 0 ? .hits : .steps)
                    }
                }
                // §8.5: the WHOLE block is ONE element, "FX counts" — its caption would otherwise be read as well — with the selected state as the value; a swipe up / down flips it
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("FX counts")
                .accessibilityValue(fxCounts == .hits ? "HITS" : "STEPS")
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { _ in onSetFxCounts(fxCounts == .hits ? .steps : .hits) }
            }
            #endif
            #if DEBUG
            // CHORD CANON ferry (2026-10-31): dev-only ENTRY — what a delayed lane does before its delay has run out from the host's beat 0. WRAP reads the end of the progression (as if the loop had been running); CHORD 1
            // holds the first chord until the lane's turn; WAIT plays no chord until then (a chord REST). Release builds always WRAP.
            if FourfoldFeatures.current.harmony {
                block(name: "CANON ENTRY",
                      description: "A delayed lane in the first beats of a run, before its delay has run out. WRAP: the end of the chord progression, as if it were already running. CHORD 1: what was sounding at the start, held until its turn. WAIT: silent until its turn.") {
                    segmented([("WRAP", 48), ("CHORD 1", 72), ("WAIT", 48)], selected: CanonEntry.allCases.firstIndex(of: canonEntry) ?? 0) { i in
                        onSetCanonEntry(CanonEntry.allCases[max(0, min(CanonEntry.allCases.count - 1, i))])
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Canon entry")
                .accessibilityValue(canonEntry.rawValue.lowercased())
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { dir in
                    let all = CanonEntry.allCases, i = all.firstIndex(of: canonEntry) ?? 0
                    onSetCanonEntry(all[max(0, min(all.count - 1, i + (dir == .increment ? 1 : -1)))])
                }
            }
            #endif
            #if DEBUG
            // AU ICON PROBE (2026-11-18): the ground truth for the missing host icon — asks the DEVICE the exact question a
            // host asks (`AudioComponentGetIcon`) for every registered Fourfold identity and prints the answers. Run on the
            // iPad; the simulator has no positive control. One line per identity + a warning when more than one is registered.
            block(name: "AU ICON PROBE", description: "What the system hands a host for this plug-in's icon, per registered identity. Run in the STANDALONE app on the iPad — inside a host the extension's sandbox hides every other plug-in, so the control comparison can't run.") {
                VStack(alignment: .leading, spacing: 6) {
                    Button { iconProbeResult = fourfoldIconProbeReport() } label: {
                        Text("RUN").font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(1)
                            .foregroundColor(Color(hex: 0xF2F4F7)).padding(.horizontal, 14).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x2A2D34)))
                    }
                    if !iconProbeResult.isEmpty {
                        Text(iconProbeResult).font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(Color(hex: 0xC9CDD5)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("A U icon probe")
            #endif
            #if DEBUG
            // FOURFOLD CONTROLLER (2026-12-24) §2.7: dev-only — the process this plug-in runs in, and the Fourfolds in it that a Controller beside them finds. (The standalone app: 0, its one Fourfold joins no list.)
            if FourfoldProduct.current.hasController {
                block(name: "CONTROLLER", description: "The process this Fourfold runs in, and the Fourfolds a Controller in the same host can find.") { FourfoldInstanceReadout() }
                    .accessibilityElement(children: .contain)
            }
            #endif
            #if DEBUG
            // MIX ROWS (2026-11-03): dev-only MIX STRIP — FIT spreads each lane's steps across its rhythm strip; ALIGNED puts every lane on one 16-column grid so steps line up down the panel (a lane over 16 steps falls back to FIT).
            // A rig setting kept in UserDefaults like the PULSE level: not in a session or a preset, no undo. Release builds always FIT.
            if euclideousMixTabVisible {      // the two act on the MIX panel only, so they come and go with its tab
                block(name: "MIX STRIP") {
                    segmented([("FIT", 48), ("ALIGNED", 72)], selected: mixStripModeRaw == EuclideousMixStripMode.aligned.rawValue ? 1 : 0) { i in
                        mixStripModeRaw = (i == 0 ? EuclideousMixStripMode.fit : EuclideousMixStripMode.aligned).rawValue
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Mix strip")
                .accessibilityValue(mixStripModeRaw == EuclideousMixStripMode.aligned.rawValue ? "ALIGNED" : "FIT")
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { _ in
                    mixStripModeRaw = (mixStripModeRaw == EuclideousMixStripMode.aligned.rawValue ? EuclideousMixStripMode.fit : EuclideousMixStripMode.aligned).rawValue
                }
                // MIX v2 §8.1: dev-only MIX TOGGLES — FILLED draws an ON part toggle as a lane-coloured tile; OUTLINE as a dark tile with a lane-coloured border and glyph. A rig setting (UserDefaults), not in a session or preset, no undo.
                block(name: "MIX TOGGLES") {
                    segmented([("FILLED", 64), ("OUTLINE", 72)], selected: mixToggleModeRaw == EuclideousMixToggleMode.outline.rawValue ? 1 : 0) { i in
                        mixToggleModeRaw = (i == 0 ? EuclideousMixToggleMode.filled : EuclideousMixToggleMode.outline).rawValue
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Mix toggles")
                .accessibilityValue(mixToggleModeRaw == EuclideousMixToggleMode.outline.rawValue ? "OUTLINE" : "FILLED")
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { _ in
                    mixToggleModeRaw = (mixToggleModeRaw == EuclideousMixToggleMode.outline.rawValue ? EuclideousMixToggleMode.filled : EuclideousMixToggleMode.outline).rawValue
                }
            }
            // LANE STRIP BANDS §5.7: dev-only STRIP CC — the faint CC trace on each lane strip. ON by default; release builds always draw it. A rig setting (UserDefaults), not in a session or preset, no undo.
            if FourfoldFeatures.current.cc {
                block(name: "STRIP CC") {
                    segmented([("ON", 40), ("OFF", 48)], selected: stripCCOn ? 0 : 1) { i in stripCCOn = (i == 0) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Strip CC")
                .accessibilityValue(stripCCOn ? "ON" : "OFF")
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { _ in stripCCOn.toggle() }
            }
            // COMPACT (2026-11-26, Paul): dev-only, OFF by default — the Compact layout is NOT a launch feature. OFF ⇒ the page is
            // always FULL (as before the ferry). AUTO ⇒ Compact when a landscape window is below the full design minimum. ALWAYS ⇒
            // Compact at any landscape size. A rig setting (UserDefaults), not in a session or preset, no undo. Release builds have no toggle (always OFF).
            if !phone {   // the phone's page is never COMPACT
                block(name: "COMPACT") {
                    let sel = compactModeRaw == "always" ? 2 : (compactModeRaw == "auto" ? 1 : 0)
                    segmented([("OFF", 40), ("AUTO", 48), ("ALWAYS", 64)], selected: sel) { i in compactModeRaw = (i == 2 ? "always" : (i == 1 ? "auto" : "off")) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Compact")
                .accessibilityValue(compactModeRaw == "always" ? "ALWAYS" : (compactModeRaw == "auto" ? "AUTO" : "OFF"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { _ in compactModeRaw = (compactModeRaw == "off" ? "auto" : (compactModeRaw == "auto" ? "always" : "off")) }
            }
            #endif
            // PULSE §7.1: how strongly a strike shows on the comet bars, riff arrows and MIX pads. OFF shows none (gaps still draw); SUBTLE is 60%. Reduce Motion is honoured on top of this.
            block(name: "STRIKE PULSE",
                  description: "How strongly each strike shows, by how hard it played. OFF shows none; SUBTLE is softer. Reduce Motion also turns off dips, swells, tails and ripples.") {
                segmented([("OFF", 48), ("SUBTLE", 64), ("FULL", 56)], selected: max(0, min(2, pulseLevel))) { i in onSetPulseLevel(i) }
            }
            // TOUCH MARKS (Paul 2026-12-22: "off but available in settings"): in every build, OFF until switched on; takes effect at once. A device setting like STRIKE PULSE: not in a session or a preset, no undo.
            block(name: "TOUCH MARKS",
                  description: "Shows a ring under each finger and a trail behind a drag, for screen recordings.") {
                segmented([("OFF", 40), ("ON", 40)], selected: demoTouchMarks ? 1 : 0) { i in demoTouchMarks = (i == 1) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Touch marks")
            .accessibilityValue(demoTouchMarks ? "ON" : "OFF")
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { _ in demoTouchMarks.toggle() }
            // LIGHT MODE SPIKE (2026-12-13): a device-wide display preference like STRIKE PULSE — not in a session or a preset, no undo.
            // RELEASE IS DARK ONLY (Paul 2026-12-16): the row exists in Debug builds only (see `FourfoldAppearanceAnchor`).
            #if DEBUG
            block(name: "APPEARANCE") {
                segmented([("DARK", 48), ("LIGHT", 56), ("SYSTEM", 64)], selected: max(0, min(2, appearanceRaw))) { i in appearanceRaw = i }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Appearance")
            .accessibilityValue((FourfoldAppearance(rawValue: appearanceRaw) ?? .dark).name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { _ in appearanceRaw = (appearanceRaw + 1) % 3 }
            #endif
        }
    }

    // MARK: - Footer (§2.9/§7.1)

    private var footerRow: some View {
        HStack {
            let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
            let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
            Text("\(FourfoldProduct.current.name.uppercased()) \(v) (\(b))").font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(0.14 * 9)
                .foregroundColor(Color(hex: 0x8A909A))
            Spacer()
        }
        .padding(.leading, 8)
        .frame(height: 16)
    }
}
