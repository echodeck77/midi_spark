//  FourfoldInstanceReadout.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §2.7: the dev readout, on the Controller and among the dev rows of Fourfold's settings. PROCESS and INSTANCES are the ferry's; under them a line for each instance, with what its host calls it (what AUM
//  passes as `contextName` was not known), its mode and the end of its ID. DEV BUILDS ONLY.

#if DEBUG
import AudioToolbox
import SwiftUI

/// What the list holds, as text. It follows the list at once.
final class FourfoldInstanceWatch: ObservableObject {
    @Published private(set) var lines: [String] = []
    @Published private(set) var count = 0
    init(_ list: FourfoldInstanceList = .shared) {
        read(list)
        list.watch(self) { [weak self, weak list] in if let list { self?.read(list) } }
    }
    private func read(_ list: FourfoldInstanceList) {
        count = list.count
        lines = list.live.enumerated().map { i, u in "\(i + 1)  \(u.isDrumSession ? "DRUM" : "MELODIC")  \(u.hostName.map { "\u{201C}\($0)\u{201D}" } ?? "–")  \(u.instanceID?.suffix(4) ?? "–")" }
    }
}

struct FourfoldInstanceReadout: View {
    @StateObject private var watch = FourfoldInstanceWatch()
    private func row(_ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(label).foregroundColor(Color(hex: FourfoldStyle.label)).frame(width: 88, alignment: .leading)
            Text(value).foregroundColor(Color(hex: FourfoldStyle.value))
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(label.capitalized).accessibilityValue(value)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            row("PROCESS", String(ProcessInfo.processInfo.processIdentifier))
            row("INSTANCES", String(watch.count))
            ForEach(Array(watch.lines.enumerated()), id: \.offset) { _, l in Text(l).foregroundColor(Color(hex: FourfoldStyle.label)) }
        }
        .font(.system(size: 13, weight: .heavy, design: .monospaced)).lineLimit(1).fixedSize()
    }
}

/// The same for a test host (`Scripts/fourfold-harness/two-plugins.sh`): it cannot see into the plug-ins' process, so it asks over an audio unit's message channel, on the Controller or on a Fourfold.
@available(iOS 16.0, *)
final class FourfoldReadoutChannel: NSObject, AUMessageChannel {
    var callHostBlock: CallHostBlock?
    /// What this plug-in adds of its own (the Controller: its two sides). Main thread.
    private let more: () -> [AnyHashable: Any]
    init(_ more: @escaping () -> [AnyHashable: Any] = { [:] }) { self.more = more }
    func callAudioUnit(_ message: [AnyHashable: Any]) -> [AnyHashable: Any] {
        func read() -> [AnyHashable: Any] {
            let l = FourfoldInstanceList.shared.live
            return more().merging(["process": Int(ProcessInfo.processInfo.processIdentifier), "instances": l.count, "ids": l.map { $0.instanceID ?? "" }, "names": l.map { $0.hostName ?? "" }, "drum": l.map { $0.isDrumSession }]) { $1 }
        }
        return Thread.isMainThread ? read() : DispatchQueue.main.sync(execute: read)
    }
}
extension AUAudioUnit {
    static let fourfoldReadoutChannel = "fourfold.readout"
}
#endif
