//  FourfoldAppView.swift
//  FOURFOLD Step 3 (2026-10-23): the standalone app's window — a slim TRANSPORT BAR (what AUM's transport is to the plugin: PLAY/STOP, tempo, bar/beat) above the same `FourfoldRootView` the extension shows.

import SwiftUI
import UIKit

struct FourfoldAppView: View {
    @StateObject private var model = FourfoldAppModel()
    @StateObject private var visibility = FourfoldViewVisibility()   // UI-CPU fix (2026-11-20): driven by scenePhase; false while backgrounded → the page freezes its animations
    @Environment(\.scenePhase) private var scenePhase
    @State private var showBluetooth = false
    private let autosave = Timer.publish(every: 3, on: .main, in: .common).autoconnect()
    #if FOURFOLD_LINK   // ABLETON LINK is OFF until after release — see `Docs/standalone-plan.md` "Ableton Link" for the switch
    // One tap opens Ableton's own pane, which holds the only on/off switch (Ableton's UI guidelines).
    @State private var showLinkSettings = false
    #endif

    private let bg = Color.fourfoldThemed(red: 0.066, green: 0.075, blue: 0.094)
    private let panel = Color.fourfoldThemed(red: 0.10, green: 0.11, blue: 0.14)
    private let text = Color.fourfoldThemed(red: 0.949, green: 0.957, blue: 0.969)
    private let dim = Color.fourfoldThemed(red: 0.541, green: 0.565, blue: 0.604)
    private let accent = Color.fourfoldThemed(red: 0.31, green: 0.82, blue: 0.91)
    /// FOURFOLD MINIS §3.2, §4.7: a Mini's page keeps room for the transport row, which is drawn over it, and one ground runs behind both.
    private let phone = FourfoldProduct.current.isMini
    private let pageGround = Color.fourfoldThemed(red: 0.05, green: 0.055, blue: 0.07)   // `EuclideousPage`'s own
    @State private var tempoDrag: (start: CGPoint, tempo: Double, moved: CGSize)? = nil
    private let front = EuclideousFront.shared

    var body: some View {
        ZStack(alignment: .top) {
            (phone ? pageGround : bg).ignoresSafeArea()
            if phone { phoneWindow } else {
            VStack(spacing: 0) {
                transportBar
                if let au = model.engine?.au {
                    #if DEBUG
                    if FourfoldPageHeightTestView.requested { FourfoldPageHeightTestView(au: au).ignoresSafeArea(.keyboard) } else {
                        FourfoldRootView(au: au, internalTransport: true, visibility: visibility).modifier(FourfoldTestWindowSize())
                    }
                    #else
                    FourfoldRootView(au: au, internalTransport: true, visibility: visibility).modifier(FourfoldTestWindowSize())
                    #endif
                } else {
                    Spacer()
                    Text(model.launchError ?? "NO ENGINE").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(dim)
                    Spacer()
                }
            }
            }
        }
        // A best-effort ask that the window not shrink below the plugin's own preferred size. Apple's docs call `sizeRestrictions` "a preference, not a guarantee" (it can still let the
        // window go smaller, and on some iPadOS versions resets to 0), so the page itself stays live and interactive at whatever size it is given (the old "RESIZE TO CONTINUE" fallback was removed).
        .onAppear {
            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                scene.sizeRestrictions?.minimumSize = phone ? EuclideousPhoneMetrics.minSize(.upright, app: true) : CGSize(width: 760, height: 480)
            }
        }
        .onChange(of: scenePhase) { phase in visibility.onScreen = (phase == .active); if phase != .active { model.saveState() } }
        .onReceive(autosave) { _ in model.saveState() }
        #if FOURFOLD_LINK
        .sheet(isPresented: $showLinkSettings) {
            if let link = model.engine?.link {
                NavigationView {
                    FourfoldLinkSettingsView(link: link)
                        .navigationTitle("Ableton Link").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showLinkSettings = false } } }
                }
                .navigationViewStyle(.stack)
            }
        }
        #endif
    }

    private var transportBar: some View {
        HStack(spacing: 12) {
            // HEADER v2 §6.2: separate ▶ and ■. ▶ starts (does nothing while playing); ■ stops while playing, and while
            // stopped returns to bar 1 beat 1 + silences every output. sp4 between them.
            HStack(spacing: 4) {
                playButton()
                stopButton()
            }

            HStack(spacing: 4) {
                stepButton("minus") { model.stepTempo(up: false) }
                tempoReadout
                .frame(width: 56)
                stepButton("plus") { model.stepTempo(up: true) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tempo, \(fourfoldTempoText(model.tempo)) beats per minute")
            .accessibilityAdjustableAction { dir in model.stepTempo(up: dir == .increment) }

            // As the app leaves, the system's slider takes one more move that isn't the finger's (`EuclideousFrontWatch`): it ran to 300 under a finger at rest, and the music with it. What it says then is not heard. (Not by `onEditingChanged`: on iPadOS 26 that comes in the wrong order from the second drag on.)
            Slider(value: Binding(get: { model.tempo }, set: { if !front.leaving { model.setTempo($0) } }), in: FourfoldTransportClock.tempoRange)
                .tint(accent).frame(maxWidth: 260)
                .accessibilityHidden(true)

            bluetoothButton()

            #if FOURFOLD_LINK
            linkButton
            #endif

            Spacer(minLength: 0)

            // HEADER v2 §6.6: two lines — "<bar> · <beat>" over one pip per beat of the bar (4/4). "BAR" is gone.
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                positionReadout(width: 84)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .background(panel.opacity(0.6))
    }

    /// `slot` (FOURFOLD MINIS §4.7): what a finger gets of a button in a Mini's row; nil: the button as drawn, Fourfold's.
    private func playButton(_ slot: CGSize? = nil) -> some View {
        Button { if !model.playing { model.togglePlaying() } } label: {
            Image(systemName: "play.fill").font(.system(size: 18))
                .foregroundColor(model.playing ? bg : accent)
                .frame(width: slot?.width ?? 52, height: 40)
                .background(RoundedRectangle(cornerRadius: 8).fill(model.playing ? accent : Color.fourfoldThemed(red: 0.137, green: 0.149, blue: 0.176)))   // playing: cyan/bg triangle · stopped: #23262D/#AAB0BA
                .modifier(PhoneTransportSlot(slot: slot))
        }
        .accessibilityLabel("Play")
    }
    private func stopButton(_ slot: CGSize? = nil) -> some View {
        Button { if model.playing { model.togglePlaying() } else { model.returnToStart() } } label: {
            Image(systemName: "stop.fill").font(.system(size: 18))
                .foregroundColor(model.playing ? Color.fourfoldThemed(red: 0.874, green: 0.890, blue: 0.918) : dim)   // #DFE3EA playing · #8A909A stopped
                .frame(width: slot?.width ?? 52, height: 40)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.fourfoldThemed(red: 0.137, green: 0.149, blue: 0.176)))   // always #23262D
                .modifier(PhoneTransportSlot(slot: slot))
        }
        .accessibilityLabel(model.playing ? "Stop" : "Return to start")
    }
    private var tempoReadout: some View {
        VStack(spacing: 0) {
            Text(fourfoldTempoText(model.tempo)).lineLimit(1).minimumScaleFactor(0.7).font(.system(size: 18, weight: .heavy, design: .monospaced)).foregroundColor(text)
            Text("BPM").font(.system(size: 8, weight: .bold, design: .monospaced)).tracking(1.2).foregroundColor(dim)
        }
    }

    /// UI-test seam, Debug builds only: `--as-plug-in` shows the page as a host's window has it, with no transport row (STRIP is a plug-in's alone). With `--window-size=`.
    private static let asPlugIn: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--as-plug-in")
        #else
        return false
        #endif
    }()
    /// FOURFOLD MINIS §3: the page fills the window, and the row lies at its place in the page's own layout, at the page's scale. A reader that ignores the keyboard, as the page's does.
    @ViewBuilder private var phoneWindow: some View {
        if let au = model.engine?.au {
            ZStack(alignment: .topLeading) {
                FourfoldRootView(au: au, internalTransport: !Self.asPlugIn, visibility: visibility)
                if !Self.asPlugIn { GeometryReader { geo in
                    let bottom = geo.safeAreaInsets.bottom
                    if let L = fourfoldPageSizing(view: fourfoldPageViewSize(safeSize: geo.size, bottomInset: bottom), bottomInset: bottom, compactMode: .off,
                                                  insetLeading: geo.safeAreaInsets.leading > 0, insetTrailing: geo.safeAreaInsets.trailing > 0, app: true).phone {
                        phoneTransportBar(L.transport.size).scaleEffect(L.scale, anchor: .topLeading).offset(x: L.transport.minX * L.scale, y: L.transport.minY * L.scale)
                    }
                }
                .ignoresSafeArea(.keyboard)
                .accessibilitySortPriority(3) }   // §11.1: first, then the page
            }
            .modifier(FourfoldTestWindowSize())
        } else {
            Text(model.launchError ?? "NO ENGINE").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(dim).frame(maxHeight: .infinity)
        }
    }
    /// §4.7: the same controls in one 44 pt line, every frame from `euclideousPhoneTransport`. A drag on the tempo changes it; − and + step as ever.
    private func phoneTransportBar(_ size: CGSize) -> some View {
        let t = euclideousPhoneTransport(width: size.width), group = t.minus.union(t.plus)
        return ZStack(alignment: .topLeading) {
            playButton(t.play.size).offset(x: t.play.minX)
            stopButton(t.stop.size).offset(x: t.stop.minX)
            ZStack(alignment: .topLeading) {
                stepButton("minus", slot: t.minus.size) { model.stepTempo(up: false) }
                tempoReadout
                    .frame(width: t.tempo.width, height: t.tempo.height).contentShape(Rectangle())
                    .modifier(EuclideousHoldDrag(minimum: 4, onChanged: dragTempo, onEnd: { _ in tempoDrag = nil }))
                    .offset(x: t.tempo.minX - group.minX)
                stepButton("plus", slot: t.plus.size) { model.stepTempo(up: true) }.offset(x: t.plus.minX - group.minX)
            }
            .frame(width: group.width, height: t.tempo.height, alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tempo, \(fourfoldTempoText(model.tempo)) beats per minute")
            .accessibilityAdjustableAction { dir in model.stepTempo(up: dir == .increment) }
            .offset(x: group.minX)
            bluetoothButton(t.bluetooth.size).offset(x: t.bluetooth.minX)
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in positionReadout(width: t.position.width) }
                .frame(width: t.position.width, height: t.position.height)
                .offset(x: t.position.minX)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
    /// One finger, one drag: a new place to start from is a new drag, so a drag the system took away leaves nothing behind. The first movement is where it counts from, not a jump.
    private func dragTempo(_ g: DragGesture.Value) {
        let d = tempoDrag.flatMap { $0.start == g.startLocation ? $0 : nil } ?? (start: g.startLocation, tempo: model.tempo, moved: g.translation)
        tempoDrag = d
        model.setTempo(euclideousPhoneTempoDrag(from: d.tempo, dx: g.translation.width - d.moved.width, dy: g.translation.height - d.moved.height, range: FourfoldTransportClock.tempoRange))
    }

    // HEADER v2 §6.6: the position — two lines (84 wide, 5 apart). Numbers #AAB0BA playing / #5C626C stopped; the " · "
    // always #5C626C. Below, one 6×6 pip per beat of the bar: the current beat #DFE3EA while playing, the rest #3A3E47;
    // all #3A3E47 while stopped. Beats per bar = 4 (Fourfold's internal clock is 4/4).
    private func positionReadout(width: CGFloat) -> some View {
        let beatsPerBar = 4
        let beat = model.engine?.au.kernelDiagnostics().beat ?? 0
        let pos = euclideousTransportPosition(beat: beat, beatsPerBar: beatsPerBar)
        let numC = model.playing ? Color.fourfoldThemed(red: 0.667, green: 0.690, blue: 0.729) : Color.fourfoldThemed(red: 0.361, green: 0.384, blue: 0.424)
        let sepC = Color.fourfoldThemed(red: 0.361, green: 0.384, blue: 0.424)
        let dot = Color.fourfoldThemed(red: 0.227, green: 0.243, blue: 0.278), live = Color.fourfoldThemed(red: 0.874, green: 0.890, blue: 0.918)
        return VStack(alignment: .leading, spacing: 5) {
            (Text("\(pos.bar)").foregroundColor(numC) + Text(" · ").foregroundColor(sepC) + Text("\(pos.beatInBar)").foregroundColor(numC))
                .font(.system(size: 13, weight: .heavy, design: .monospaced)).tracking(0.06 * 13)
            HStack(spacing: 4) {
                ForEach(0..<beatsPerBar, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill((model.playing && i == pos.beatInBar - 1) ? live : dot).frame(width: 6, height: 6)
                }
            }.accessibilityHidden(true)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("bar \(pos.bar), beat \(pos.beatInBar)")
    }

    #if FOURFOLD_LINK
    /// ABLETON LINK: Ableton's UI guidelines, the text form — the words "Ableton Link" exactly so, with Enabled / Disabled under them; a tap opens Ableton's own pane. (Their drawn button is not used: the artwork is
    /// part of the SDK and this repository is public.)
    private var linkButton: some View {
        let on = model.linkEnabled
        return Button { showLinkSettings = true } label: {
            VStack(spacing: 2) {
                Text("Ableton Link").font(.system(size: 11, weight: .bold)).foregroundColor(on ? text : dim)
                Text(on ? "Enabled" : "Disabled").font(.system(size: 9, weight: .semibold)).foregroundColor(on ? accent : dim)
            }
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 8).fill(panel))
        }
        .accessibilityLabel("Ableton Link")
        .accessibilityValue(on ? "Enabled, \(model.linkPeerCount) other \(model.linkPeerCount == 1 ? "app" : "apps") connected" : "Disabled")
        .accessibilityHint("Opens the Ableton Link settings.")
    }
    #endif

    /// Opens Apple's Bluetooth MIDI pairing screen (a sheet, in a navigation bar with Done — the way CoreAudioKit wants it shown).
    private func bluetoothButton(_ slot: CGSize? = nil) -> some View {
        Button { showBluetooth = true } label: {
            Image(systemName: "antenna.radiowaves.left.and.right").font(.system(size: 14, weight: .bold)).foregroundColor(dim)
                .frame(width: slot?.width ?? 44, height: 36)
                .background(RoundedRectangle(cornerRadius: 8).fill(panel))
                .modifier(PhoneTransportSlot(slot: slot))
        }
        .accessibilityLabel("Bluetooth MIDI devices")
        .accessibilityHint(FourfoldFeatures.current.input ? "Opens the screen for pairing a Bluetooth MIDI keyboard or controller." : "Opens the screen for pairing Bluetooth MIDI devices.")
        .sheet(isPresented: $showBluetooth) {   // on the button itself: SwiftUI before iOS 16 keeps only the last .sheet on one view
            NavigationView {
                FourfoldBluetoothMIDIView()
                    .navigationTitle("Bluetooth MIDI").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showBluetooth = false } } }
            }
            .navigationViewStyle(.stack)
        }
    }

    private func stepButton(_ symbol: String, slot: CGSize? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundColor(text)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 8).fill(panel))
                .modifier(PhoneTransportSlot(slot: slot))
        }
        .accessibilityHidden(true)
    }
}

/// A button's look centred in what a finger gets of it. nil: as drawn.
private struct PhoneTransportSlot: ViewModifier {
    let slot: CGSize?
    @ViewBuilder func body(content: Content) -> some View { if let s = slot { content.frame(width: s.width, height: s.height).contentShape(Rectangle()) } else { content } }
}

/// UI-test seam: the launch argument `--window-size=480x320` frames the page to that size, as a small host window would. It does nothing without the argument.
struct FourfoldTestWindowSize: ViewModifier {
    static let size: CGSize? = {
        guard let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--window-size=") }) else { return nil }
        let wh = arg.dropFirst("--window-size=".count).split(separator: "x").compactMap { Double($0) }
        return wh.count == 2 ? CGSize(width: wh[0], height: wh[1]) : nil
    }()
    @ViewBuilder func body(content: Content) -> some View {
        if let s = Self.size { content.frame(width: s.width, height: s.height, alignment: .topLeading).clipped() } else { content }
    }
}
