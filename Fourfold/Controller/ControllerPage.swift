//  ControllerPage.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) — the Controller's window: two sides, each a selector (§3) over a card, where the scene grid will go (§4, after Paul's check). Frames, names and choices come from `ControllerModel.swift`; this paints and passes on taps.

import SwiftUI

struct FourfoldControllerPage: View {
    @ObservedObject var state: FourfoldControllerState
    @AppStorage(FourfoldAppearance.key) private var appearance = FourfoldAppearance.dark.rawValue
    @State private var open: FourfoldControllerSide?
    /// `open`: the menu that is open as it appears (pictures only: a window opens with none).
    init(state: FourfoldControllerState, open: FourfoldControllerSide? = nil) { self.state = state; _open = State(initialValue: open) }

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
        .background(FourfoldAppearanceAnchor(raw: appearance).frame(width: 0, height: 0))      // the window's dark or light, as Fourfold's own page sets it: with no page of Fourfold's in this window nothing else does
    }

    private func placed<V: View>(_ v: V, _ r: CGRect) -> AnyView { AnyView(v.frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)) }

    // MARK: §3 the selectors

    private func called(_ i: FourfoldControllerInstance?) -> String? { i.flatMap { state.list.firstIndex(of: $0) }.map { fourfoldControllerNames(state.list)[$0] } }
    private func selector(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        let i = state.connected(s), name = called(i)
        return placed(
            FourfoldDropDownFace(value: name ?? "\u{2013}", valueFont: 15, mark: i?.mode, markFont: 12)
                .onTapGesture { open = open == s ? nil : s }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(s == .left ? "Left instance" : "Right instance").accessibilityValue(name.map { "\($0), \(i!.mode.lowercased())" } ?? "none")
                .accessibilityHint("Opens a list").accessibilityAddTraits(.isButton), L.selectors[s.rawValue])
    }
    /// §3.3: every instance, the chosen one marked.
    private func menu(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout, _ size: CGSize) -> AnyView {
        let names = fourfoldControllerNames(state.list), chosen = state.connected(s)
        return placed(
            FourfoldDropDownList {
                ForEach(Array(zip(names, state.list).enumerated()), id: \.offset) { _, x in
                    FourfoldDropDownRow(name: x.0, lit: x.1 == chosen, dot: Color(hex: 0x0D0F14), detail: x.1.mode, height: FourfoldControllerLayout.listRowH) { state.choose(x.1.id, s); open = nil }
                }
            }
            .accessibilityElement(children: .contain).accessibilityLabel("Instances"), L.menu(s, rows: state.list.count, in: size))
    }

    // MARK: the cards

    private func card(_ s: FourfoldControllerSide, _ L: FourfoldControllerLayout) -> AnyView {
        placed(
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card))
                #if DEBUG
                if s == .left { FourfoldInstanceReadout().padding(16) }      // §2.7
                #endif
            }, L.cards[s.rawValue])
    }
}
