//  EmitterGate.swift — EMITTER TOGGLES ON THE CONTROLLER (Docs/ferry-controller-toggles.md, ferry of 2027-01-02; four decks, step 1).
//  A Controller can put any of an instance's four outputs out. This file has what the engine and every display share of it: the one word the render thread reads, and the one function that says a shut output has no cells (§2.1).
//  Foundation only.

import Foundation

/// §2.1 — the word: the outputs that are out before the line, those that are out from it on, and the line. Written by the main thread (`Kernel.setEmitterWord`), read once a window. 0 = every output in and nothing waiting, which is also what there
/// is with no Controller: nothing is read then. (It names what is OUT, where the ferry says "open", so that the empty word means every output is in.)
struct FourfoldEmitterWord: Equatable {
    /// Bit o = output o (A = 0) is out: before the line, and from the line on.
    var out: UInt8 = 0, after: UInt8 = 0
    /// The line, in the host's beats. nil: `after` holds at once.
    var line: Double? = nil
    /// Which cue this is (1…255): one that has landed never comes back (§3.3).
    var serial: UInt8 = 0
    /// The transport's run it was made in (`Router.gateRun`): a stop, a loop or a jump since then lands it where that happened (§3.3).
    var run: UInt8 = 0
    /// §2.4 — how early, in beats, a note of the emitters coming in on this line can sound (FEEL, NUDGE): this instance ends its own notes that much sooner, a buffer at the most.
    var lead: Double = 0

    static let lineGrid = 64.0, leadGrid = 128.0
    static let maxLead = 63.0 / leadGrid
    init(out: UInt8 = 0, after: UInt8 = 0, line: Double? = nil, serial: UInt8 = 0, run: UInt8 = 0, lead: Double = 0) {
        self.out = out & 0x0F; self.after = after & 0x0F; self.line = line; self.serial = serial; self.run = run; self.lead = lead
    }
    init(_ w: UInt64) {
        out = UInt8(w & 0x0F); after = UInt8((w >> 4) & 0x0F); serial = UInt8((w >> 8) & 0xFF); run = UInt8((w >> 16) & 0xFF)
        lead = Double((w >> 24) & 0x3F) / Self.leadGrid
        let l = w >> 32; line = l == 0 ? nil : Double(l - 1) / Self.lineGrid
    }
    /// A bar line is a whole number of 64ths of a beat in every metre a host can have (down to /256), so nothing is lost; the last one that fits is 67 million beats on. The lead is rounded up.
    var packed: UInt64 {
        guard out | after != 0 else { return 0 }
        let l = line.map { UInt64(min(Double(UInt32.max - 1), max(0, ($0 * Self.lineGrid).rounded()))) + 1 } ?? 0
        return UInt64(out) | UInt64(after) << 4 | UInt64(serial) << 8 | UInt64(run) << 16 | UInt64(min(63, max(0, (lead * Self.leadGrid - 1e-6).rounded(.up)))) << 24 | l << 32
    }
}

/// The word as a loop of the reel needs it for one window (`Router.gateForReel`): the outputs that are out, and from host beat `line` on those that are out then. An output going out is let go, and strikes nothing more, from `end` on (§2.3).
struct ReelShut { var out: UInt8 = 0, after: UInt8 = 0, line = Double.infinity, end = Double.infinity }

/// What the render thread says back, as one word: the outputs that are out now, and the last cue that landed.
struct FourfoldEmitterSeen: Equatable {
    var out: UInt8 = 0, serial: UInt8 = 0
    init(out: UInt8 = 0, serial: UInt8 = 0) { self.out = out; self.serial = serial }
    init(_ w: UInt32) { out = UInt8(w & 0x0F); serial = UInt8((w >> 8) & 0xFF) }
    var packed: UInt32 { UInt32(out) | UInt32(serial) << 8 }
}

/// §2.1 — THE one function: an output a Controller has put out has no cells, whatever its own mute says. The engine lays it over the mutes where it reads them, and every display over the outputs heard (`outOutputsHeard`).
/// With none out it returns `mutes` untouched.
func outOutputsIn(_ mutes: EuclideousOutputMutes, out: UInt8) -> EuclideousOutputMutes {
    guard out & 0x0F != 0 else { return mutes }
    var m = mutes
    for o in 0..<4 where out & (UInt8(1) << UInt8(o)) != 0 && !m[o].isFullyMuted { var x = m[o]; x.cells16 = 0; m[o] = x }
    return m
}

/// §2.3 — "just before": how far before the line an emitter that is going out ends its notes. A millisecond: 44 to 96 samples, far more than two plug-ins' stamps for one line can differ by (one sample), and the time a note-off
/// takes on a MIDI cable.
enum EmitterGateTiming { static let beforeLine = 0.001 }
