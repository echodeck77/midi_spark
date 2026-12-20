//  FourfoldSeqTake.swift
//  SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §1.8 — a take: the scene changes played while REC is armed. Foundation only, pure. DEV BUILDS ONLY (`fourfoldScenesEnabled`).
//
//  The take is kept in the audio unit and written into the sequence ONCE, when it ends (D2) — so the saved sequence is replaced only by a finished take, and every scene load made during it stays
//  an ordinary undo step. Only scene changes are recorded: each landing closes the row being written and begins the next.

import Foundation

struct FourfoldSeqTake: Equatable {
    /// A row of the take: its scene slot, the host bar it began on, and its length once it is closed (nil: the row being written).
    struct Row: Equatable { var scene: Int, startBar: Int, bars: Int? = nil }
    private(set) var rows: [Row] = []
    /// A scene landed while row 16 was being written: row 16 is closed, and nothing more is recorded.
    private(set) var full = false
    /// D14: a TAPPED scene landed during it. A take that only ever held the scene that was already playing changes nothing.
    private(set) var tapped = false

    var started: Bool { !rows.isEmpty }
    /// The row being written (nil: not started, or full).
    var writing: Int? { if let last = rows.last, last.bars == nil { return rows.count - 1 }; return nil }

    /// D12 — the take's first line: the scene that was already playing starts again there and is row 1. Not a tap.
    mutating func begin(scene: Int, bar: Int) {
        guard rows.isEmpty else { return }
        rows = [Row(scene: scene, startBar: bar)]
    }
    /// A tapped scene landed on the bar line `bar`: the row being written is closed with the whole bars since it began (1–64; a longer stretch stays 64), and the next row begins — also when it is
    /// the scene already playing (D16). The first landing of a take that has not started is its row 1.
    mutating func landed(scene: Int, bar: Int) {
        guard !full else { return }
        tapped = true
        guard let i = writing else { rows = [Row(scene: scene, startBar: bar)]; return }
        if bar <= rows[i].startBar { rows[i].scene = scene; return }                    // two landings on one line: the later scene is the row's
        rows[i].bars = Self.clamp(bar - rows[i].startBar)
        if rows.count >= fourfoldSeqBoxCount { full = true; return }
        rows.append(Row(scene: scene, startBar: bar))
    }
    static func clamp(_ bars: Int) -> Int { min(fourfoldSeqBarsMax, max(1, bars)) }

    /// The rows as they stand at the host bar `bar`: the row being written runs to the END of that bar — the bar line where a sequence started now would begin, so what is shown while the take
    /// runs is exactly what is written if it ends now ("rounded up to a whole bar"). Every next is none. The editor and the SEQ tab show this; `written` is the same rows, or nothing.
    func shown(bar: Int) -> FourfoldSeqBoxes {
        var b = FourfoldSeqBoxes()
        for (i, r) in rows.enumerated() where i < fourfoldSeqBoxCount { b[i] = FourfoldSeqBox(scene: r.scene, bars: r.bars ?? Self.clamp(bar - r.startBar + 1)) }
        return b
    }
    /// What the take writes when it ends in the host bar `bar`; nil: nothing — it never started, or no tapped scene landed in it (D14).
    func written(bar: Int) -> FourfoldSeqBoxes? { started && tapped ? shown(bar: bar) : nil }
}

/// What the page reads back while REC is armed (nil in the tab's state: not armed).
struct FourfoldSeqRecState: Equatable {
    var started = false, full = false
    /// The take's rows so far (`FourfoldSeqTake.shown`).
    var rows = FourfoldSeqBoxes()
    /// The row being written and the host bar it began on.
    var writing: Int? = nil, startBar: Int? = nil
}
