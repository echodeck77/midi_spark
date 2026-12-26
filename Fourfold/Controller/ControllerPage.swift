//  ControllerPage.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) — the Controller's window: two sides, each a selector (§3) over a card with the chosen instance's scenes (§4) or, on its other tabs (Paul 2026-12-25), one of the grids of its page: RIFF, STACK, and KIT for a
//  DRUM session. Frames, names, tabs and choices come from `ControllerModel.swift`; what a side's scenes show and do from `ControllerScenes.swift`; a grid IS the instance's own page (`FourfoldRootView`, `alone`). This paints and passes on touches.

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
                ForEach(FourfoldControllerSide.allCases, id: \.rawValue) { s in selector(s, L); arrow(s, redo: false, L); arrow(s, redo: true, L) }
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
    /// ↶ and ↷ of the side's instance (2026-12-26): the ones its own page has, for whatever was done to it, here or there.
    private func arrow(_ s: FourfoldControllerSide, redo: Bool, _ L: FourfoldControllerLayout) -> AnyView {
        let scenes = s == .left ? left : right, steps = scenes.steps, on = redo ? steps.redo : steps.undo
        return placed(
            FourfoldUndoArrow(redo: redo, on: on).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                .onTapGesture { if redo { scenes.redo() } else { scenes.undo() } }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(redo ? "Redo" : "Undo"), \(s == .left ? "left" : "right") instance").accessibilityAddTraits(.isButton)
                .disabled(!on), redo ? L.redo(s) : L.undo(s))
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

    // MARK: §4 the scenes, and the grids

    private func card(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        let c = L.cards[s.rawValue], i = state.connected(s), g = L.grid(s)
        func inCard(_ r: CGRect) -> CGRect { r.offsetBy(dx: -c.minX, dy: -c.minY) }
        return placed(FourfoldControllerCard(scenes: s == .left ? left : right, window: visibility, name: called(i) ?? "", drum: i?.drum ?? false, tab: state.tab(s),
                                             tabs: inCard(L.tabs(s)), body: inCard(L.body(s)), grid: inCard(g.frame), above: g.above) { state.show($0, s) }, c)
    }
}

/// §4.1: one side's card: the tabs, and under them its instance's SCENES, by the very view Fourfold's own tab is, or a grid of its page, which is that page.
private struct FourfoldControllerCard: View {
    @ObservedObject var scenes: FourfoldControllerScenes
    let window: FourfoldViewVisibility
    let name: String, drum: Bool, tab: FourfoldControllerTab
    let tabs: CGRect, inner: CGRect, grid: CGRect, above: CGFloat
    let onTab: (FourfoldControllerTab) -> Void
    /// The grid needs the tabs' place (the STACK grid's chance editor).
    @State private var covered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    init(scenes: FourfoldControllerScenes, window: FourfoldViewVisibility, name: String, drum: Bool, tab: FourfoldControllerTab, tabs: CGRect, body: CGRect, grid: CGRect, above: CGFloat, onTab: @escaping (FourfoldControllerTab) -> Void) {
        self.scenes = scenes; self.window = window; self.name = name; self.drum = drum; self.tab = tab; self.tabs = tabs; inner = body; self.grid = grid; self.above = above; self.onTab = onTab
    }
    var body: some View {
        let look = scenes.look
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card))
            ZStack(alignment: .topLeading) {
                if let t = tab.grid, let unit = scenes.unit {
                    let page = FourfoldModel.of(unit).number                                          // another instance: another page
                    Grid(unit: unit, page: page, alone: EuclideousGridAlone(tab: t, above: above), window: window, covered: $covered).equatable().id(page)
                        .frame(width: grid.width, height: grid.height).offset(x: grid.minX, y: grid.minY)
                } else {
                    Panel(scenes: scenes, look: look ?? .init(), size: inner.size, reduceMotion: reduceMotion).equatable()
                        .opacity(look == nil ? 0.32 : look!.paused ? 0.38 : 1)                        // §4.11, §4.10
                        .allowsHitTesting(look.map { !$0.paused } ?? false)
                        .offset(x: inner.minX, y: inner.minY)
                }
                if !(covered && tab.grid != nil) {
                    FourfoldControllerTabs(drum: drum, shown: tab, onTab: onTab)
                        .opacity(look == nil ? 0.32 : 1).allowsHitTesting(look != nil)
                        .frame(width: tabs.width, height: tabs.height).offset(x: tabs.minX, y: tabs.minY)
                }
            }
            .accessibilityElement(children: .contain).accessibilityLabel(name).accessibilityHidden(look == nil)      // §7.2
        }
        .background(FourfoldTouchWatcher(topInset: 0) { scenes.touched($0) })
    }
    /// A grid of the instance's page: that page, in this window. It draws itself; it is made anew only when it is another one, because the card is told of every edit, and the page's timers must not begin again with each.
    private struct Grid: View, Equatable {
        weak var unit: FourfoldAudioUnit?
        let page: Int, alone: EuclideousGridAlone, window: FourfoldViewVisibility
        @Binding var covered: Bool
        static func == (a: Grid, b: Grid) -> Bool { a.page == b.page && a.alone == b.alone && a.window === b.window }
        var body: some View { let c = $covered; return EuclideousStackBreak { AnyView(FourfoldRootView(au: unit, visibility: window, alone: alone, onAloneCover: { c.wrappedValue = $0 })) } }
    }
    /// Drawn again only when what it shows has changed: an instance that is being edited tells its Controllers of every edit, and few of them show here.
    private struct Panel: View, Equatable {
        let scenes: FourfoldControllerScenes, look: FourfoldControllerScenes.Look, size: CGSize, reduceMotion: Bool
        static func == (a: Panel, b: Panel) -> Bool { a.scenes === b.scenes && a.look == b.look && a.size == b.size && a.reduceMotion == b.reduceMotion }
        private static let laneColours = FourfoldLaneTone.dark.map { Color(hex: $0) }
        var body: some View {
            FourfoldScenesPanel(state: look.scenes, size: size, laneColours: Panel.laneColours, running: look.running, barBeats: look.barBeats, paused: look.paused, reduceMotion: reduceMotion, beatAt: { scenes.beat(at: $0) },
                                onTap: { scenes.tap($0) }, onCapture: { scenes.capture($0) }, onSwitch: { scenes.set($0) }, onPlayheads: { scenes.set($0) }, onRevert: { scenes.setRevert($0) },
                                showsRec: false, reach: FourfoldControllerLayout.settingsReach)
        }
    }
}

/// A side's tabs, in the look of the page's own RIFF | STACK row and in its place. 44 to a finger.
private struct FourfoldControllerTabs: View {
    let drum: Bool, shown: FourfoldControllerTab
    let onTab: (FourfoldControllerTab) -> Void
    private typealias L = FourfoldControllerLayout
    var body: some View {
        HStack(spacing: 2) {
            ForEach(FourfoldControllerTab.tabs(drum: drum), id: \.rawValue) { t in
                let sel = t == shown
                Text(t.label(drum: drum)).font(.system(size: FourfoldScenesLayout.settingText, weight: .heavy, design: .monospaced)).tracking(1.1).lineLimit(1).fixedSize()
                    .foregroundColor(Color(hex: sel ? 0x0D0F14 : FourfoldStyle.label))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.segmentRadius).fill(sel ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))
                    .contentShape(FourfoldReach(up: L.tabsUp + 2, down: L.tabsDown + 2))              // (from the segment, 2 inside the strip)
                    .onTapGesture { if !sel { onTab(t) } }
                    .accessibilityElement(children: .ignore).accessibilityLabel(t.spoken(drum: drum)).accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("controller.tab.\(t.rawValue)")
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.containerRadius).fill(Color(hex: FourfoldStyle.control)).fourfoldLip())
    }
}
