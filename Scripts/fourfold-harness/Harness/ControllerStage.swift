//  ControllerStage.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24): the Controller's window on real Fourfolds, for pictures (`sh Scripts/fourfold-harness/run.sh --controller WIDTHxHEIGHT [--menu left|right] [--alone] [--light]`). Four instances: a MELODIC one with a name from its
//  host, a DRUM one, and two that would read the same.

import SwiftUI

struct ControllerStage: View {
    private static let units: [FourfoldAudioUnit] = {
        guard !CommandLine.arguments.contains("--alone") else { return [] }
        return [(false, "Lead" as String?), (true, nil), (false, "Bass"), (false, "Bass")].map { drum, name in
            let u = try! FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: [])
            u.joinsInstances = true; if drum { u.editDocument { $0.euclideousLines = euclideousSetSessionMode($0.euclideousLinesResolved, drum: true) } }
            u.contextName = name; try! u.allocateRenderResources(); return u
        }
    }()
    @StateObject private var state: FourfoldControllerState = { _ = ControllerStage.units; return FourfoldControllerState() }()
    static let size: CGSize = {
        guard let i = CommandLine.arguments.firstIndex(of: "--controller"), CommandLine.arguments.count > i + 1 else { return CGSize(width: 1190, height: 726) }
        let n = CommandLine.arguments[i + 1].split(separator: "x").compactMap { Double($0) }; return n.count == 2 ? CGSize(width: n[0], height: n[1]) : CGSize(width: 1190, height: 726)
    }()
    private static let menu: FourfoldControllerSide? = CommandLine.arguments.firstIndex(of: "--menu").flatMap { CommandLine.arguments.count > $0 + 1 ? (CommandLine.arguments[$0 + 1] == "right" ? .right : .left) : nil }
    var body: some View {
        GeometryReader { geo in
            FourfoldControllerPage(state: state, open: ControllerStage.menu).frame(width: ControllerStage.size.width, height: ControllerStage.size.height).border(Color.gray)
                .scaleEffect(min(1, geo.size.width / ControllerStage.size.width, geo.size.height / ControllerStage.size.height), anchor: .topLeading)
        }
        .onAppear { fputs("CONTROLLER on stage: \(FourfoldInstanceList.shared.count) instances, \(ControllerStage.size)\n", stderr) }
    }
}
