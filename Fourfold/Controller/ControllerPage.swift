//  ControllerPage.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) — the Controller's window. Step 2 of the ferry: the ground, and in dev builds the readout of §2.7. The selectors (§3) and the scene grids (§4) come after Paul's check in AUM.

import SwiftUI

struct FourfoldControllerPage: View {
    @AppStorage(FourfoldAppearance.key) private var appearance = FourfoldAppearance.dark.rawValue
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.fourfoldThemed(red: 0.066, green: 0.075, blue: 0.094).ignoresSafeArea()
            #if DEBUG
            FourfoldInstanceReadout().padding(16)
            #endif
        }
        .background(FourfoldAppearanceAnchor(raw: appearance).frame(width: 0, height: 0))      // the window's dark or light, as Fourfold's own page sets it: with no page of Fourfold's in this window nothing else does
    }
}
