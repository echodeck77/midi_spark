//  FourfoldLaneLog.swift — LOADED LANES PLAY (ferry 2026-12-24) §2.5. One line in the device log for every session or preset load and every transport start: what each lane's PLAY buttons say in the document, and in the snapshot the
//  engine is playing from. Written on the MAIN thread by the audio unit's 2 Hz timer, so with the window closed too; the render thread only copies plain words into its `KernelDiag` (`lanePlay`, `documentLoad`, `transportStarts`).
//  Read it in Console with the iPad connected: subsystem com.paulbarrett.Fourfold, category lanes.

import Foundation

/// What each lane's PLAY buttons say, in one word. THE one function for both sides of the line: the document's lanes, and (`kit`) the snapshot's, where a drum lane and its second drum are what the kit says, as for the engine.
/// Bits 0–7 the parts (2 · lane, + 1 for the second: RIFF, STACK, or DRUM, KIT); bits 8–11 the lane's own PLAY, which has had no button since the MIX tab was hidden; bits 12–15 a drum lane.
func fourfoldLanePlay(_ lines: [EuclidLine], kit: EuclideousKitSnap? = nil) -> UInt16 {
    var w: UInt16 = 0
    for i in 0..<min(4, lines.count) {
        var l = lines[i]
        if let kit { l.laneMode = kit.on[i] ? .drum : .melodic; l.swapOn = kit.swapOn[i] }
        for second in [false, true] where euclideousPartPlayIsOn(l, second: second) { w |= UInt16(1) << UInt16(2 * i + (second ? 1 : 0)) }
        if l.enabledResolved { w |= UInt16(1) << UInt16(8 + i) }
        if l.laneModeResolved == .drum { w |= UInt16(1) << UInt16(12 + i) }
    }
    return w
}

/// What to log, decided from what the timer sees. No clock and no logging of its own, so the tests can run it.
struct FourfoldLaneLog {
    private var loads = 0, starts: UInt64 = 0, waiting: (load: Int, renders: UInt64)? = nil
    private var strikes: UInt64 = 0, heard: UInt8 = 0, on: UInt8 = 0xFF, looks = 0      // the run under way: the parts that struck, the parts on all through it, how often the timer has looked
    private(set) var recent: [String] = []                                               // the last few lines

    /// One look (twice a second). `strikes`: the engine's strike counters, one byte a part. Returns the lines to log: for a load once the engine has run since (it may be standing still), for a start at the next look.
    mutating func look(_ d: KernelDiag, strikes now: UInt64, loads count: Int, lines: [EuclidLine]) -> [String] {
        let document = fourfoldLanePlay(lines)
        var out: [String] = [], struck: UInt8 = 0
        for part in 0..<8 where (strikes >> UInt64(8 * part)) & 0xFF != (now >> UInt64(8 * part)) & 0xFF { struck |= UInt8(1) << UInt8(part) }
        strikes = now
        if count != loads { loads = count; waiting = (count, d.renderCount); heard = 0; on = 0xFF; looks = 0 }
        if let w = waiting, d.documentLoad == w.load || d.renderCount != w.renders {
            waiting = nil; out.append(Self.line("load \(w.load)", document: document, engine: d.lanePlay, lines: lines))
        }
        if d.transportStarts != starts {
            starts = d.transportStarts
            let quiet = looks >= 8 ? on & ~heard : 0                                     // (four seconds or more: long enough to have heard a lane)
            out.append(Self.line("start \(starts)", document: document, engine: d.lanePlay, lines: lines) + (quiet == 0 ? "" : "; on all through the run before and never heard: \(Self.names(quiet, document))"))
            heard = 0; on = 0xFF; looks = 0
        } else if d.playing { heard |= struck; on &= UInt8(document & 0xFF); looks += 1 }
        recent = Array((recent + out).suffix(8))
        return out
    }

    /// "document/engine" for every part; what is counted is every bit of the two words, so a lane's own PLAY and its mode are named where they matter.
    static func line(_ why: String, document: UInt16, engine: UInt16, lines: [EuclidLine]) -> String {
        func bit(_ w: UInt16, _ i: Int) -> Bool { (w >> UInt16(i)) & 1 != 0 }
        func pair(_ i: Int) -> String { (bit(document, i) ? "on" : "off") + "/" + (bit(engine, i) ? "on" : "off") }
        var lanes: [String] = []
        for i in 0..<4 {
            let drum = bit(document, 12 + i)
            var s = "\(i + 1) \(drum ? "DRUM" : "RIFF") \(pair(2 * i)) \(drum ? "KIT" : "STACK") \(pair(2 * i + 1))"
            if bit(engine, 12 + i) != drum { s += " (\(drum ? "melodic" : "drum") in the engine)" }
            if !bit(document, 8 + i) || !bit(engine, 8 + i) { s += " (the lane's own PLAY \(pair(8 + i)))" }
            if i < lines.count, (lines[i].muteCells16 ?? 0xFFFF) != 0xFFFF { s += " (it has mute cells)" }
            lanes.append(s)
        }
        return "LANES \(why), document/engine: \(lanes.joined(separator: " · ")); \((document ^ engine).nonzeroBitCount) mismatches"
    }
    private static func names(_ parts: UInt8, _ document: UInt16) -> String {
        var out: [String] = []
        for part in 0..<8 where parts & (UInt8(1) << UInt8(part)) != 0 {
            let drum = (document >> UInt16(12 + part / 2)) & 1 != 0
            out.append("\(part / 2 + 1) " + (part % 2 == 0 ? (drum ? "DRUM" : "RIFF") : (drum ? "KIT" : "STACK")))
        }
        return out.joined(separator: ", ")
    }
}
