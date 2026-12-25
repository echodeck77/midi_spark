//  ControllerPage.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) — the Controller's window: two sides, each a selector (§3) over the chosen instance's scenes (§4). Frames, names and choices come from `ControllerModel.swift`; what a side shows and does from
//  `ControllerScenes.swift`; this paints and passes on touches.

import SwiftUI

struct FourfoldControllerPage: View {
    @ObservedObject var state: FourfoldControllerState
    @ObservedObject var visibility: FourfoldViewVisibility
    @AppStorage(FourfoldAppearance.key) private var appearance = FourfoldAppearance.dark.rawValue
    @StateObject private var left: FourfoldControllerScenes
    @StateObject private var right: FourfoldControllerScenes
    @State private var open: FourfoldControllerSide?
    @State private var appActive = true
    /// `open`: the menu that is open as it appears (pictures only: a window opens with none).
    init(state: FourfoldControllerState, visibility: FourfoldViewVisibility, open: FourfoldControllerSide? = nil) {
        self.state = state; self.visibility = visibility; _open = State(initialValue: open)
        _left = StateObject(wrappedValue: FourfoldControllerScenes(state, .left, window: visibility)); _right = StateObject(wrappedValue: FourfoldControllerScenes(state, .right, window: visibility))
    }

    var body: some View {
        GeometryReader { geo in
            let L = FourfoldControllerLayout(size: geo.size)
            ZStack(alignment: .topLeading) {
                Color.fourfoldThemed(red: 0.066, green: 0.075, blue: 0.094).ignoresSafeArea()
                ForEach(FourfoldControllerSide.allCases, id: \.rawValue) { s in card(s, L) }
                ForEach(FourfoldControllerSide.allCases, id: \.rawValue) { s in selector(s, L) }
                if let s = open {
                    Color.fourfoldShade(0.001).frame(width: geo.size.width, height: geo.size.height).onTapGesture { open = nil }.accessibilityHidden(true)      // a tap anywhere else closes the menu
                    menu(s, L, geo.size)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in appActive = false }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in appActive = true }
        .environment(\.fourfoldViewAppeared, visibility.onScreen && appActive)                  // away, nothing in it animates (as Fourfold's page)
        .background(FourfoldAppearanceAnchor(raw: appearance).frame(width: 0, height: 0))      // the window's dark or light, as Fourfold's own page sets it: with no page of Fourfold's in this window nothing else does
    }

    private func placed<V: View>(_ v: V, _ r: CGRect) -> AnyView { AnyView(v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)) }

    // MARK: §3 the selectors

    private func called(_ i: FourfoldControllerInstance?) -> String? { i.flatMap { state.list.firstIndex(of: $0) }.map { fourfoldControllerNames(state.list)[$0] } }
    private func selector(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        let i = state.connected(s), name = called(i)
        return placed(
            FourfoldDropDownFace(value: name ?? "\u{2013}", valueFont: 15, mark: i?.mode, markFont: 12, raised: true)
                .onTapGesture { open = open == s || !Self.opens(state.list.count) ? nil : s }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(s == .left ? "Left instance" : "Right instance").accessibilityValue(name.map { "\($0), \(i!.mode.lowercased())" } ?? "none")
                .accessibilityHint("Opens a list").accessibilityAddTraits(.isButton), L.selectors[s.rawValue])
    }
    /// With no Fourfold in the host there is nothing to choose, and nothing opens (a dev build still shows its readout).
    private static func opens(_ instances: Int) -> Bool {
        #if DEBUG
        return true
        #else
        return instances > 0
        #endif
    }
    private static func readoutH(_ instances: Int) -> CGFloat {
        #if DEBUG
        return 31 + CGFloat(2 + instances) * 22 + FourfoldTimesRows.height
        #else
        return 0
        #endif
    }
    /// §3.3: every instance, the chosen one marked.
    private func menu(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout, _ size: CGSize) -> AnyView {
        let names = fourfoldControllerNames(state.list), chosen = state.connected(s)
        return placed(
            FourfoldDropDownList {
                ForEach(Array(zip(names, state.list).enumerated()), id: \.offset) { _, x in
                    FourfoldDropDownRow(name: x.0, lit: x.1 == chosen, dot: Color(hex: 0x0D0F14), detail: x.1.mode, height: FourfoldControllerLayout.listRowH, smallest: 1) { state.choose(x.1.id, s); open = nil }
                }
                #if DEBUG
                FourfoldDropDownDivider()                                                             // §2.7: the dev readout. The window itself has no room for it now, and is the same in every build
                FourfoldInstanceReadout().padding(10).frame(maxWidth: .infinity, alignment: .leading)
                FourfoldTimesRows { left.unit }                                                       // §5.2
                #endif
            }
            .accessibilityElement(children: .contain).accessibilityLabel("Instances"), L.menu(s, rows: state.list.count, extra: Self.readoutH(state.list.count), in: size))
    }

    // MARK: §4 the scenes

    private func card(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        let c = L.cards[s.rawValue], b = L.body(s)
        return placed(FourfoldControllerCard(scenes: s == .left ? left : right, name: called(state.connected(s)) ?? "", inner: b.offsetBy(dx: -c.minX, dy: -c.minY)), c)
    }
}

/// §4.1: one side's card: its instance's SCENES, by the very view Fourfold's own tab is.
private struct FourfoldControllerCard: View {
    @ObservedObject var scenes: FourfoldControllerScenes
    let name: String, inner: CGRect
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let look = scenes.look
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card))
            Panel(scenes: scenes, look: look ?? .init(), size: inner.size, reduceMotion: reduceMotion).equatable()
                .opacity(look == nil ? 0.32 : look!.paused ? 0.38 : 1)                                // §4.11, §4.10
                .allowsHitTesting(look.map { !$0.paused } ?? false)
                .accessibilityElement(children: .contain).accessibilityLabel(name).accessibilityHidden(look == nil)      // §7.2
                .offset(x: inner.minX, y: inner.minY)
        }
        .background(FourfoldTouchWatcher(topInset: 0) { scenes.touched($0) })
    }
    /// Drawn again only when what it shows has changed: an instance that is being edited tells its Controllers of every edit, and few of them show here.
    private struct Panel: View, Equatable {
        let scenes: FourfoldControllerScenes, look: FourfoldControllerScenes.Look, size: CGSize, reduceMotion: Bool
        static func == (a: Panel, b: Panel) -> Bool { a.scenes === b.scenes && a.look == b.look && a.size == b.size && a.reduceMotion == b.reduceMotion }
        private static let laneColours = FourfoldLaneTone.dark.map { Color(hex: $0) }
        var body: some View {
            FourfoldScenesPanel(state: look.scenes, size: size, laneColours: Panel.laneColours, running: look.running, barBeats: look.barBeats, paused: look.paused, reduceMotion: reduceMotion, beatAt: { scenes.beat(at: $0) },
                                onTap: { scenes.tap($0) }, onCapture: { _ in }, onSwitch: { scenes.set($0) }, onPlayheads: { scenes.set($0) }, onRevert: { scenes.setRevert($0) },
                                captureHeld: true,             // Paul 2026-12-25: no capture from here until it and the undo history have moved out of Fourfold's page. A long press does nothing, and does not load either
                                showsRec: false, reach: FourfoldControllerLayout.settingsReach)
        }
    }
}
