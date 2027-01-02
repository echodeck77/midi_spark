//  ControllerPage.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) — the Controller's window: two sides, each a selector (§3), with its instance's ↶ and ↷ beside it (2026-12-26) and its four EMITTER TOGGLES under it (2027-01-02, `ControllerEmitters.swift`), over a card with the chosen instance's scenes (§4) or, on its other tabs, a part of its page: the lanes
//  (LANES, 2026-12-26: with all their tabs, POOL to ALT), the grids, RIFF, STACK (KIT in a DRUM session) and VEL/GATE, and the rest of the lower-right panel (OUT, 2026-12-26: OUT, RATCH and CC). Frames, names, tabs and choices come from `ControllerModel.swift`; what a
//  side's scenes show and do from `ControllerScenes.swift`; a part of the page IS the instance's own page (`FourfoldRootView`, `alone`). This paints and passes on touches.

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
                ForEach(FourfoldControllerSide.allCases, id: \.rawValue) { s in selector(s, L); emitters(s, L); arrow(s, redo: false, L); arrow(s, redo: true, L) }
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

    /// EMITTER TOGGLES §4.12: VoiceOver goes down one side and then the other: its name, its toggles, its arrows, its card. (The open menu before all of it.)
    private static func order(_ s: FourfoldControllerSide, _ n: Double) -> Double { (s == .left ? 10 : 0) + n }
    private func placed<V: View>(_ v: V, _ r: CGRect) -> AnyView { AnyView(v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)) }

    // MARK: §3 the selectors

    private func called(_ i: FourfoldControllerInstance?) -> String? { i.flatMap { state.list.firstIndex(of: $0) }.map { fourfoldControllerNames(state.list)[$0] } }
    private func selector(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        let i = state.connected(s), name = called(i)
        return placed(
            FourfoldDropDownFace(value: name ?? "\u{2013}", valueFont: 15, mark: i?.mode, markFont: 12, keepsEnd: true, raised: true)
                .onTapGesture { open = open == s || !Self.opens(state.list.count) ? nil : s }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(s == .left ? "Left instance" : "Right instance").accessibilityValue(name.map { "\($0), \(i!.mode.lowercased())" } ?? "none")
                .accessibilityHint("Opens a list").accessibilityAddTraits(.isButton).accessibilitySortPriority(Self.order(s, 9)), L.selectors[s.rawValue])
    }
    /// EMITTER TOGGLES (2027-01-02) §4: A to D of the side's instance, straight under its name.
    private func emitters(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        let r = L.emitters(s)
        return placed(FourfoldControllerEmitters(scenes: s == .left ? left : right, side: s, size: r.size, onTap: { state.tapEmitter($0, s) }).accessibilityElement(children: .contain).accessibilitySortPriority(Self.order(s, 8)), r)
    }
    /// ↶ and ↷ of the side's instance (2026-12-26): the ones its own page has, for whatever was done to it, here or there.
    private func arrow(_ s: FourfoldControllerSide, redo: Bool, _ L: FourfoldControllerLayout) -> AnyView {
        let scenes = s == .left ? left : right, steps = scenes.steps, on = redo ? steps.redo : steps.undo
        return placed(
            FourfoldUndoArrow(redo: redo, on: on).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                .onTapGesture { if redo { scenes.redo() } else { scenes.undo() } }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(redo ? "Redo" : "Undo"), \(s == .left ? "left" : "right") instance").accessibilityAddTraits(.isButton)
                .disabled(!on).accessibilitySortPriority(Self.order(s, redo ? 6 : 7)), redo ? L.redo(s) : L.undo(s))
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
                    FourfoldDropDownRow(name: x.0, lit: x.1 == chosen, dot: Color(hex: 0x0D0F14), keepsEnd: true, detail: x.1.mode, height: FourfoldControllerLayout.listRowH, smallest: 1) { state.choose(x.1.id, s); open = nil }
                }
                #if DEBUG
                FourfoldDropDownDivider()                                                             // §2.7: the dev readout. The window itself has no room for it now, and is the same in every build
                FourfoldInstanceReadout().padding(10).frame(maxWidth: .infinity, alignment: .leading)
                FourfoldTimesRows { left.unit }                                                       // §5.2
                #endif
            }
            .accessibilityElement(children: .contain).accessibilityLabel("Instances").accessibilitySortPriority(20), L.menu(s, rows: state.list.count, extra: Self.readoutH(state.list.count), in: size))
    }

    // MARK: §4 the scenes, and the grids

    private func card(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        let c = L.cards[s.rawValue], i = state.connected(s), g = L.grid(s), tab = state.tab(s)
        func inCard(_ r: CGRect) -> CGRect { r.offsetBy(dx: -c.minX, dy: -c.minY) }
        let part = tab.part.map { p in
            p == .lanes ? (EuclideousPageAlone(part: p, lane: state.lanes[s.rawValue], tab: state.laneTab(s)), inCard(L.lanes(s)))
                : p == .panel ? (EuclideousPageAlone(part: p, panel: state.panelTab(s)), inCard(L.panel(s))) : (EuclideousPageAlone(part: p, above: g.above), inCard(g.frame))
        }
        return placed(FourfoldControllerCard(scenes: s == .left ? left : right, window: visibility, name: called(i) ?? "", drum: i?.drum ?? false, tab: tab, tabs: inCard(L.tabs(s)), body: inCard(L.body(s)), part: part,
                                             onTab: { state.show($0, s) }, onLane: { state.show(lane: $0, s) }, onLaneTab: { state.show(laneTab: $0, s) }, onPanelTab: { state.show(panelTab: $0, s) }).accessibilitySortPriority(Self.order(s, 5)), c)
    }
}

/// §4.1: one side's card: the tabs, and under them its instance's SCENES, by the very view Fourfold's own tab is, or a part of its page, which is that page.
private struct FourfoldControllerCard: View {
    @ObservedObject var scenes: FourfoldControllerScenes
    let window: FourfoldViewVisibility
    let name: String, drum: Bool, tab: FourfoldControllerTab
    let tabs: CGRect, inner: CGRect
    /// The part of the page this tab is, and where it goes; nil: the scenes.
    let part: (alone: EuclideousPageAlone, frame: CGRect)?
    let onTab: (FourfoldControllerTab) -> Void, onLane: (Int?) -> Void, onLaneTab: (EuclideousPageTab) -> Void, onPanelTab: (EuclideousSeqTab) -> Void
    /// The part needs the tabs' place (the STACK grid's chance editor).
    @State private var covered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    init(scenes: FourfoldControllerScenes, window: FourfoldViewVisibility, name: String, drum: Bool, tab: FourfoldControllerTab, tabs: CGRect, body: CGRect, part: (alone: EuclideousPageAlone, frame: CGRect)?, onTab: @escaping (FourfoldControllerTab) -> Void, onLane: @escaping (Int?) -> Void, onLaneTab: @escaping (EuclideousPageTab) -> Void, onPanelTab: @escaping (EuclideousSeqTab) -> Void) {
        self.scenes = scenes; self.window = window; self.name = name; self.drum = drum; self.tab = tab; self.tabs = tabs; inner = body; self.part = part; self.onTab = onTab; self.onLane = onLane; self.onLaneTab = onLaneTab; self.onPanelTab = onPanelTab
    }
    var body: some View {
        let look = scenes.look
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card))
            ZStack(alignment: .topLeading) {
                let page = scenes.unit.map { FourfoldModel.of($0).number } ?? 0                       // another instance: another page, and no finger that was on the last one's
                if let p = part, let unit = scenes.unit {
                    Part(unit: unit, page: page, alone: p.alone, window: window, covered: $covered, onLane: onLane, onLaneTab: onLaneTab, onPanelTab: onPanelTab, onPerforming: { scenes.performs($0) }).equatable().id(page)
                        .opacity(scenes.closed ? 0.38 : 1).disabled(scenes.closed).allowsHitTesting(!scenes.closed)      // (`disabled` alone keeps the fingers off the parts that take their touches themselves, OUT's grid and the lanes' strips, on iPadOS 17.5 and 26.5: `testADimmedSideTakesNoTouch`. Nothing here can try iPadOS 15 or 16.)
                        .frame(width: p.frame.width, height: p.frame.height).offset(x: p.frame.minX, y: p.frame.minY)
                } else {
                    Panel(scenes: scenes, page: page, look: look ?? .init(), size: inner.size, reduceMotion: reduceMotion).equatable().id(page)
                        .opacity(look == nil ? 0.32 : look!.paused ? 0.38 : 1)                        // §4.11, §4.10
                        .disabled(look?.paused ?? true)                                               // (VoiceOver says so too)
                        .offset(x: inner.minX, y: inner.minY)
                }
                if !(covered && part != nil) {
                    FourfoldControllerTabs(row: FourfoldControllerTabRow(width: tabs.width, drum: drum), drum: drum, shown: tab, onTab: onTab)
                        .opacity(look == nil ? 0.32 : 1).disabled(look == nil)
                        .frame(width: tabs.width, height: tabs.height).offset(x: tabs.minX, y: tabs.minY)
                }
            }
            .accessibilityElement(children: .contain).accessibilityLabel(name).modifier(FourfoldUnheard(look == nil))      // §7.2
        }
        .background(FourfoldTouchWatcher(topInset: 0) { scenes.touched($0) })
    }
    /// A part of the instance's page: that page, in this window. It draws itself; it is made anew only when it is another one, because the card is told of every edit, and the page's timers must not begin again with each.
    private struct Part: View, Equatable {
        weak var unit: FourfoldAudioUnit?
        let page: Int, alone: EuclideousPageAlone, window: FourfoldViewVisibility
        @Binding var covered: Bool
        let onLane: (Int?) -> Void, onLaneTab: (EuclideousPageTab) -> Void, onPanelTab: (EuclideousSeqTab) -> Void, onPerforming: (Int) -> Void
        static func == (a: Part, b: Part) -> Bool { a.page == b.page && a.alone == b.alone && a.window === b.window }
        var body: some View { let c = $covered; return EuclideousStackBreak { AnyView(FourfoldRootView(au: unit, visibility: window, alone: alone, onAloneCover: { c.wrappedValue = $0 }, onAloneLane: onLane, onAloneTab: onLaneTab, onAlonePanel: onPanelTab, onAlonePerforming: onPerforming)) } }
    }
    /// Drawn again only when what it shows has changed: an instance that is being edited tells its Controllers of every edit, and few of them show here.
    private struct Panel: View, Equatable {
        let scenes: FourfoldControllerScenes, page: Int, look: FourfoldControllerScenes.Look, size: CGSize, reduceMotion: Bool
        static func == (a: Panel, b: Panel) -> Bool { a.scenes === b.scenes && a.page == b.page && a.look == b.look && a.size == b.size && a.reduceMotion == b.reduceMotion }
        private static let laneColours = FourfoldLaneTone.dark.map { Color(hex: $0) }
        var body: some View {
            FourfoldScenesPanel(state: look.scenes, size: size, laneColours: Panel.laneColours, running: look.running, barBeats: look.barBeats, paused: look.paused, reduceMotion: reduceMotion, beatAt: { scenes.beat(at: $0) },
                                onTap: { scenes.tap($0, of: page) }, onCapture: { scenes.capture($0, of: page) }, onSwitch: { scenes.set($0) }, onPlayheads: { scenes.set($0) }, onRevert: { scenes.setRevert($0) },
                                showsRec: false, reach: FourfoldControllerLayout.settingsReach)
        }
    }
}

/// Out of VoiceOver's reach while `off`. Not a plain `accessibilityHidden(off)`: its `false` brings back everything that is hidden inside.
private struct FourfoldUnheard: ViewModifier {
    let off: Bool
    init(_ off: Bool) { self.off = off }
    @ViewBuilder func body(content: Content) -> some View { if off { content.accessibilityHidden(true) } else { content } }
}

/// A side's tabs, in the look of the page's own RIFF | STACK row and in its place. 44 to a finger.
private struct FourfoldControllerTabs: View {
    let row: FourfoldControllerTabRow
    let drum: Bool, shown: FourfoldControllerTab
    let onTab: (FourfoldControllerTab) -> Void
    private typealias L = FourfoldControllerLayout
    private typealias R = FourfoldControllerTabRow
    var body: some View {
        HStack(spacing: R.gap) {
            ForEach(row.tabs.indices, id: \.self) { i in
                let t = row.tabs[i], sel = t == shown
                Text(row.words[i]).font(.system(size: FourfoldScenesLayout.settingText, weight: .heavy, design: .monospaced)).tracking(row.tracking).lineLimit(1).fixedSize()
                    .foregroundColor(Color(hex: sel ? 0x0D0F14 : FourfoldStyle.label))
                    .frame(width: row.widths[i]).frame(maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.segmentRadius).fill(sel ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))
                    .contentShape(FourfoldReach(up: L.tabsUp + R.rim, down: L.tabsDown + R.rim))      // (from the segment, 2 inside the strip)
                    .onTapGesture { if !sel { onTab(t) } }
                    .accessibilityElement(children: .ignore).accessibilityLabel(t.spoken(drum: drum)).accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("controller.tab.\(t)")
            }
        }
        .padding(R.rim)
        .background(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.containerRadius).fill(Color(hex: FourfoldStyle.control)).fourfoldLip())
    }
}
