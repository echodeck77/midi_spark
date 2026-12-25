//  AudioUnitTestShim.swift — LOADED LANES PLAY (2026-12-24). `FourfoldAudioUnit` compiles into this macOS target so its real load path can be tested with no view. It names three things that live in the
//  SwiftUI folders, which this target does not compile: the display hue of a machine (paint only, never the sound) and the UNDO AUDIT probe's hash. These stand in for them, here only.

import Foundation

let machineHexes: [UInt32] = [UInt32](repeating: 0x808080, count: 16)
var machineHueOverride: [String: UInt32] = [:]
enum FourfoldUndoProbe {
    static func fnv(_ s: String) -> UInt64 { s.utf8.reduce(0xcbf29ce484222325) { ($0 ^ UInt64($1)) &* 0x100000001b3 } }
}
