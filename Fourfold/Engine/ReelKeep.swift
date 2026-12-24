//  ReelKeep.swift — REEL redesign Phase 4 (keep + export), slice 4a: the pure KEEP model + its naming and list ops (Foundation-only, in the FourfoldTests target).
//  A KEEP is a named tape range the user marked to export, stored WITH the session (`PluginState.reelKeeps`). It is NOT render data — the engine never reads it — so it is never threaded into the snapshot and never moves the golden.
//  Beats are session-absolute. Auto-names reuse the existing `reelExportStamp` (Derivations.swift). The beat-range EXPORT itself is slice 4b (`ReelTapeAdapter`), the UI slice 4c (`FourfoldReel`).

import Foundation

struct ReelKeep: Codable, Equatable {
    var startBeat: Double
    var endBeat: Double
    var name: String
    var tape: UInt32? = nil         // REEL PAGE §6.6: the tape its beats are on (`SessionTape.id`). nil: kept before tapes had one
    var spanBeats: Double { max(0, endBeat - startBeat) }
    /// It lies where a tape can be (its ticks are 32 bits), so its beats can be counted in bars and ticks.
    var isSound: Bool { startBeat >= 0 && endBeat > startBeat && endBeat <= reelLastBeat }
}
let reelLastBeat = Double(UInt32.max) / Double(SessionTape.ppq)
extension ReelKeep {
    /// Nothing in it can fail to decode: a damaged keep costs itself, not the session it is saved with (`PluginState.reelKeepsResolved` leaves out one that is not sound).
    init(from decoder: Decoder) throws {
        let c = try? decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ k: CodingKeys) -> T? { c.flatMap { (try? $0.decodeIfPresent(T.self, forKey: k)) ?? nil } }
        self.init(startBeat: read(.startBeat) ?? 0, endBeat: read(.endBeat) ?? 0, name: read(.name) ?? "", tape: read(.tape))
    }
}

/// The 1-based bar label for a keep's range, e.g. "5–12" (or "5" for one bar).
func reelKeepBarLabel(startBeat: Double, endBeat: Double, beatsPerBar: Double) -> String {
    let bpb = max(0.0001, beatsPerBar)
    let b0 = Int(startBeat / bpb) + 1
    let n = max(1, Int((max(0, endBeat - startBeat) / bpb).rounded()))
    return n == 1 ? "\(b0)" : "\(b0)\u{2013}\(b0 + n - 1)"
}

/// A keep's auto name: "Keep · bars 5–12 · 14-52-07" — the time keeps two keeps of the same bars apart.
func reelKeepName(startBeat: Double, endBeat: Double, beatsPerBar: Double, at date: Date, timeZone: TimeZone = .current) -> String {
    let stamp = reelExportStamp(date, timeZone: timeZone)                        // "YYYY-MM-DD HH-MM-SS"
    let time = stamp.split(separator: " ").last.map(String.init) ?? stamp        // HH-MM-SS
    return "Keep \u{b7} bars \(reelKeepBarLabel(startBeat: startBeat, endBeat: endBeat, beatsPerBar: beatsPerBar)) \u{b7} \(time)"
}

/// Add a keep for `[startBeat, endBeat]` with an auto name. An empty range is ignored; a range within half a bar of an existing keep (both ends) is treated as a duplicate and dropped.
/// One of another tape is none: its bars are not these.
func reelAddKeep(_ keeps: [ReelKeep], startBeat: Double, endBeat: Double, beatsPerBar: Double, at date: Date, tape: UInt32? = nil, lasts: Bool = true) -> [ReelKeep] {
    guard endBeat > startBeat else { return keeps }
    let eps = max(0.0001, beatsPerBar) / 2
    if keeps.contains(where: { abs($0.startBeat - startBeat) < eps && abs($0.endBeat - endBeat) < eps && (tape == nil || reelKeepIsOf($0, tape: tape!, lasts: lasts)) }) { return keeps }
    return keeps + [ReelKeep(startBeat: startBeat, endBeat: endBeat, name: reelKeepName(startBeat: startBeat, endBeat: endBeat, beatsPerBar: beatsPerBar, at: date), tape: tape)]
}
/// Is this keep of the tape with id `tape`? One from before tapes had ids is, if the tape `lasts`: the app's is the one it always was, a plug-in's is never the one an old session was kept on.
func reelKeepIsOf(_ k: ReelKeep, tape: UInt32, lasts: Bool) -> Bool { k.tape.map { $0 == tape } ?? lasts }
/// Remove the keep at `index` (no-op if out of range).
func reelRemoveKeep(_ keeps: [ReelKeep], at index: Int) -> [ReelKeep] {
    guard index >= 0, index < keeps.count else { return keeps }
    var k = keeps; k.remove(at: index); return k
}

/// The export FILENAME for a keep: "Fourfold 2026-11-16 14-52-07 bars 5–12 <label>.mid" (`label` = All / A / B / …). Reuses `reelExportStamp`; `reelUniqueFileName` (Derivations) still de-dupes on disk.
func reelKeepExportFileName(stamp: String, startBeat: Double, endBeat: Double, beatsPerBar: Double, label: String) -> String {
    "Fourfold \(stamp) bars \(reelKeepBarLabel(startBeat: startBeat, endBeat: endBeat, beatsPerBar: beatsPerBar)) \(label).mid"
}
