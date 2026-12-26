//  StackGrid.swift — STACK GRID ferry (2026-11-08): the riff grid panel's second tab. Four columns (one per Euclid lane, in lane-card order) by eleven rows — TOP, TOP−1, TOP−2, then ranks 8 … 1 — of toggle cells that read and write the SAME lit order
//  (`EuclidLine.litOrderResolved`, `euclideousToggleLitPosition`) the NOTES tab's keys do: there is no state of the grid's own. Foundation only, on purpose (the macOS test target compiles this file directly): which stored position a cell stands for, whether
//  it is on, what it writes, which note it names and where every frame goes are decided — and tested — here; the views paint these and nothing else.

import Foundation

// MARK: - the rows

/// One row of the grid. `.rank(r)` is the lane's pool rank r (1 … 8, the same ranks the NOTES keys and the riff grid's label column name); `.top` is the NOTES tab's TOP key (the highest received note, however many are held); `.topMinus1` and
/// `.topMinus2` are the second and third highest received notes.
enum EuclideousStackRow: Equatable {
    case top, topMinus1, topMinus2
    case rank(Int)

    /// The axis label: "TOP", "TOP−1", "TOP−2", "8" … "1".
    var label: String {
        switch self { case .top: return "TOP"; case .topMinus1: return "TOP\u{2212}1"; case .topMinus2: return "TOP\u{2212}2"; case .rank(let r): return String(r) }
    }
    /// How far below the highest received note a TOP row sits (0, 1, 2); nil for a rank row.
    var belowTop: Int? {
        switch self { case .top: return 0; case .topMinus1: return 1; case .topMinus2: return 2; case .rank: return nil }
    }
    /// VoiceOver: "top", "top minus 1", "top minus 2", "rank 3".
    var spoken: String {
        switch self { case .top: return "top"; case .topMinus1: return "top minus 1"; case .topMinus2: return "top minus 2"; case .rank(let r): return "rank \(r)" }
    }
}
/// Top to bottom: ranks 8 down to 1. (TOP / TOP−1 / TOP−2 were removed 2026-11-09 — Paul: the stack shows only ranks; the `.top` / `.topMinus1` / `.topMinus2` cases and their helpers stay compiled but are no longer in the grid.)
let euclideousStackGridRows: [EuclideousStackRow] = (1...8).reversed().map { EuclideousStackRow.rank($0) }

// MARK: - what a cell stands for

extension EuclideousStackRow {
    /// The lit-order position this cell reads and writes (0-7 = ranks 1-8, 9 = TOP — the NOTES keys' own numbering), for a lane whose pool holds `poolCount` received notes. A rank row is its rank; TOP is the TOP key; TOP−1 and TOP−2 are the pool ranks
    /// n − 1 and n − 2 — nil (no cell can be lit or written) when the pool has no such rank, or when it lies beyond rank 8 (the selection holds ranks 1-8 and TOP only). TOP 2, the NOTES tab's pair key, has no row of its own.
    func position(poolCount n: Int) -> Int? {
        switch self {
        case .rank(let r): return (1...8).contains(r) ? r - 1 : nil
        case .top: return EuclideousLitOrder.topPosition
        case .topMinus1, .topMinus2:
            let rank = n - (belowTop ?? 0)
            return (1...8).contains(rank) ? rank - 1 : nil
        }
    }
    /// The raw MIDI note this cell names for a lane's pool (nil: nothing to name — the cell shows an en dash). A rank row names the pool's rank as the NOTES keys do (past the received notes it is an octave copy); the TOP rows name the highest,
    /// second-highest and third-highest received notes.
    func note(pool: EuclideousLanePoolNotes) -> Int? {
        let sorted = pool.notes.sorted()
        switch self {
        case .rank(let r):
            let extended = euclideousGlobalPoolExtended(sortedRaw: sorted.map { Int($0) })
            return r >= 1 && r <= extended.count ? extended[r - 1] : nil
        case .top:       return pool.count >= 1 ? Int(pool.top) : nil
        case .topMinus1: return pool.count >= 2 ? Int(pool.top2) : nil
        case .topMinus2: return pool.count >= 3 && sorted.count >= 3 ? Int(sorted[sorted.count - 3]) : nil
        }
    }
}

/// Is this cell on: the lane's lit order holds the position the cell stands for.
func euclideousStackCellIsOn(_ line: EuclidLine, row: EuclideousStackRow, poolCount: Int) -> Bool {
    guard let p = row.position(poolCount: poolCount) else { return false }
    return line.litOrderResolved.contains(p)
}
/// A tap on a cell: the NOTES tab's own action on the position the cell stands for (so a tap on an off notes layer also turns it on, exactly as a NOTES key does). A cell with no position writes nothing. Returns whether it wrote.
@discardableResult
func euclideousStackCellToggle(_ line: inout EuclidLine, row: EuclideousStackRow, poolCount: Int) -> Bool {
    guard let p = row.position(poolCount: poolCount) else { return false }
    euclideousToggleLitPosition(&line, position: p)
    return true
}

// MARK: - STACK GRID LIVE (ferry 2026-11-10): true note names, which ranks sound, each cell's look

/// §8 tunables (named so device can change them; none changed in this ferry). The ring WIDTH is shared with the lane strip (`RiffMapTuning.ringWidth` 1.5) and the glow FADE with the PLAY STACK lamp (`EuclideousGlow.fadeSeconds` 0.15).
enum EuclideousStackTuning {
    static let restFillAlpha = 0.5         // §2.1 a selected cell at rest
    static let glowBlur: CGFloat = 4       // §2.2 the note-on glow blur (the lamp's floor)
    static let ringGap: CGFloat = 1        // §3.1 the ghost ring's inner edge, 1 pt outside the cell frame (STACK GRID RIFF ARROW 2026-11-12: the ring is gone; kept for the compiled-out view code)
}

// MARK: - STACK GRID RIFF ARROW (ferry 2026-11-12): the riff's position drawn as the riff grid's arrow, in riff-map colour, labelled with the column

/// §8 tunables (named so device can change them; none changed in this ferry). The EDGE width is the lane strip's current-chip ring width (`RiffMapTuning.ringWidth` 1.5), shared on purpose.
enum EuclideousStackArrowTuning {
    static let width: CGFloat = 23, height: CGFloat = 17      // §2.2 the arrow, 23 × 17
    static let leftInset: CGFloat = 3                          // §2.1 the left edge 3 pt in from the cell's inner left edge
    static let edgeWidth: CGFloat = RiffMapTuning.ringWidth    // §2.3 the 1.5 pt lane100 edge
    static let labelInset: CGFloat = 4.5                       // §2.5 the label 4.5 pt in from the fill's left edge
    static let labelSize: CGFloat = 7                          // §2.5 7 pt heavy (the strip chip's label font)
    static let nameInset: CGFloat = 22                         // §3.1 every name centres in the cell width minus this left inset
    static let offFill = EuclideousRGB(r: 0x1F, g: 0x21, b: 0x27)   // §2.6 REPEAT's body — the grid's off-cell fill
    static let ink = EuclideousRGB(r: 0x0D, g: 0x0F, b: 0x14)       // §2.5 the label ink
}

/// §2 the arrow for a lane's current chip, in the cell at its rank: its FRAME (23 × 17 at the cell's left inset, vertically centred), its BODY fill (the riff map colour, or the off-cell fill for a REPEAT), its LABEL (the riff
/// column) and the label colour (ink, or the map colour for a REPEAT). The lane100 EDGE and the arrow SHAPE are the view's (the reused riff-grid `EuclideousArrowShape`). Only built for a real current chip, so `column`/`rank` are valid.
struct EuclideousStackRiffArrow: Equatable {
    var frame: CGRect
    var fill: EuclideousRGB
    var label: String
    var labelColour: EuclideousRGB
    var isRepeat: Bool
}
func euclideousStackRiffArrow(cell: CGRect, column: Int, rank: Int, isRepeat: Bool) -> EuclideousStackRiffArrow {
    typealias T = EuclideousStackArrowTuning
    let map = riffMapColour(column: column, rank: rank)            // §2.4 the colour of the riff grid cell the lane reads
    return EuclideousStackRiffArrow(frame: CGRect(x: cell.minX + T.leftInset, y: cell.midY - T.height / 2, width: T.width, height: T.height),
                                    fill: isRepeat ? T.offFill : map,        // §2.6 REPEAT: the off-cell ground
                                    label: "\(column)",                       // §2.5 the column number
                                    labelColour: isRepeat ? map : T.ink,      // §2.6 REPEAT: the map-colour label
                                    isRepeat: isRepeat)
}

/// §4 / §5.3 — the MIDI note a lane's NOTES part would send for `row` right now: the pool note (already carrying the lane's MIDI-IN-ROOT / KEY / CANON, applied upstream in the pool) shifted by the NOTES OCT, via the engine's own
/// `riffResolve` map (the exact call `runEuclidLine`'s notes layer makes). nil when the pool has no such rank OR the result leaves 0…127 — the engine DROPS an out-of-range notes-layer note (strikeOne's guard), so the cell shows "–" (§4.3).
/// Applies ONLY the NOTES OCT (`EuclidLine.octave`); the riff OCT, TRANS (`melodyTranspose`) and the retired out-transpose never touch the notes part.
func euclideousStackCellNote(row: EuclideousStackRow, pool: EuclideousLanePoolNotes, notesOct: Int) -> Int? {
    let oct = max(-2, min(2, notesOct))
    let n: Int?
    switch row {
    case .rank(let r):
        let sorted = pool.notes.sorted().map { Int($0) }
        n = riffResolve(rank: r, oct: oct, n: sorted.count, wrap: .fold, asc: { sorted[$0] })
    default:                                 // the TOP rows (not gridded today): the received note + the NOTES OCT
        n = row.note(pool: pool).map { $0 + 12 * oct }
    }
    guard let v = n, (0...127).contains(v) else { return nil }
    return v
}

/// INPUTS v2 §5.1: the note a lane's rank SOUNDS, named — the ONE function the STACK grid AND the POOL row call, so a rank
/// reads the same note in both places. The note is `euclideousStackCellNote` (the engine-proven NOTES-layer pitch for the
/// rank + the lane's NOTES octave); the name is `euclideousDisplayNoteName`. "–" when the engine would drop it out of 0…127.
/// ROOT's `t` is already baked into `pool`. (This is why NOW used to disagree with the grid on lanes 3/4: NOW named the raw
/// pool note with no octave; the grid applied the octave. Now both go through here.)
func rankNoteName(rank: Int, pool: EuclideousLanePoolNotes, octave: Int, source: EuclideousLaneSource, keyRoot: Int, keyType: ScaleType) -> String {
    guard let note = euclideousStackCellNote(row: .rank(rank), pool: pool, notesOct: octave) else { return "\u{2013}" }
    return euclideousDisplayNoteName(UInt8(note), source: source, pool: pool.notes, keyRoot: keyRoot, keyType: keyType)
}
/// §5.1 / §2.8a: the spoken form of `rankNoteName` — "no note" when the engine drops it.
func rankNoteNameSpoken(rank: Int, pool: EuclideousLanePoolNotes, octave: Int, source: EuclideousLaneSource, keyRoot: Int, keyType: ScaleType) -> String {
    guard let note = euclideousStackCellNote(row: .rank(rank), pool: pool, notesOct: octave) else { return "no note" }
    return euclideousAccessibleDisplayNoteName(UInt8(note), source: source, pool: pool.notes, keyRoot: keyRoot, keyType: keyType)
}

/// §1.1 / §2 — is rank `r` sounding now, and the beat of its newest routed note-on (for the glow). A note counts only if it reached ≥1 emitter (`outs != 0` — it passed routing / mute / solo, exactly what the lamp flashes on).
/// The held set + overlaps ARE the NoteRollModel's own `notes` (its ingest is the event→held accumulator, §5.1); this is a per-frame query reusing `euclideousMixNoteSounds` — no second derivation.
/// RIFF SHARES THE RANK (Paul 2026-11-22): a LIT stack cell also flashes when the RIFF part plays the same rank — whether on its own, or because the engine merged a lit notes pitch INTO the riff
/// strike (the §2.5 same-output dedup drops the duplicate notes note, so the NOTES part carries nothing for it). The caller passes `riffPart` ONLY for a lit/selected cell (an unlit rank the riff happens
/// to read never lights a stack cell); an empty `riffPart` ⇒ the old NOTES-only behaviour (§2.6).
struct EuclideousStackSounding: Equatable { var sounding: Bool; var glowOnset: Double? }
/// DRUM POOL AMENDMENT 1 (2026-12-06) §1.2: on a DRUM lane the grid/RANKS cell takes the sounding look ONLY for a SECOND-DRUM note
/// on THIS cell's pool rank — pass `drumSecondPitch` = the cell's pool note; then only `secondDrum` notes whose pitch matches light
/// it (the feed carries the rung as `rank`, not the pool rank, so the pitch — which IS `drumPool[rank]` — is the key). Main-drum
/// notes (not `secondDrum`) never mark a drum cell, so a lane with no second drum is static. `riffPart` is ignored in this mode.
/// (Known: two lit ranks sharing one pool note both light — the pitch can't tell them apart; device-owed, the default pools are unique.)
func euclideousStackSounding(notesPart: [NoteRollNote], riffPart: [NoteRollNote] = [], rank: Int, nowBeat: Double, drumSecondPitch: Int? = nil) -> EuclideousStackSounding {
    var sounding = false, newestOn = -Double.infinity
    if let pitch = drumSecondPitch {
        for n in notesPart where n.secondDrum && Int(n.pitch) == pitch && n.outs != 0 && n.onBeat <= nowBeat {
            if euclideousMixNoteSounds(n, at: nowBeat) { sounding = true }
            newestOn = max(newestOn, n.onBeat)
        }
        return EuclideousStackSounding(sounding: sounding, glowOnset: newestOn.isFinite ? newestOn : nil)
    }
    for n in notesPart where Int(n.rank) == rank && n.outs != 0 && n.onBeat <= nowBeat {
        if euclideousMixNoteSounds(n, at: nowBeat) { sounding = true }
        newestOn = max(newestOn, n.onBeat)
    }
    for n in riffPart where Int(n.rank) == rank && n.outs != 0 && n.onBeat <= nowBeat {
        if euclideousMixNoteSounds(n, at: nowBeat) { sounding = true }
        newestOn = max(newestOn, n.onBeat)
    }
    return EuclideousStackSounding(sounding: sounding, glowOnset: newestOn.isFinite ? newestOn : nil)
}

/// A STACK CELL TURNED OFF GOES DARK AT ONCE (Paul 2026-12-22: "my preference would be for it to disappear as soon as it's pressed"): the note it was playing rings to its own end — long, with an ABS or REL gate — and used to keep the
/// cell lit. The grid tells this which cells are on, every time it draws; an OFF cell then leaves out the notes struck before it went off, and `grace` after (a strike already on its way). Later strikes still light an OFF cell
/// (the held STACK ribbon plays ranks that aren't lit). However it went off: a tap, the NOTES tab, undo, a scene. Kept in seconds, so a host loop jumping back doesn't matter. Main thread only; not saved.
final class EuclideousStackOffWatch {
    static let grace = 0.15
    private var on = Set<Int>(), offAt: [Int: Double] = [:]
    /// The beat a strike must be later than to light the cell (−∞ = any). `now` in seconds, `beat` the playhead there.
    func struckAfter(cell: Int, isOn: Bool, now: Double, beat: Double, tempo: Double) -> Double {
        if isOn { on.insert(cell); offAt[cell] = nil; return -.infinity }
        if on.remove(cell) != nil { offAt[cell] = now }
        guard let t = offAt[cell] else { return -.infinity }
        return beat - (now - t - Self.grace) * max(1, tempo) / 60
    }
}
func euclideousNotesStruck(after b: Double, _ notes: [NoteRollNote]) -> [NoteRollNote] { b == -.infinity ? notes : notes.filter { $0.onBeat > b } }
/// KIT GRID PLAY §5.1 (Paul 2026-12-12): a DRUM lane's KIT cell / RANKS tile sounds ONLY for a second-drum note whose kit rank (the pass entry that
/// produced it, `NoteRollNote.kitRank`) is `kitRank`, from note-on to note-off — never by matching note numbers. Main-drum, FILL and hold-preview notes
/// carry kit rank 0 and never mark (§5.2). The glow onset is the newest such note-on (as `euclideousStackSounding`).
/// `drumPart` = the same lane's DRUM part while its KIT plays ([] otherwise). BUGFIX Paul 2026-12-23: when ORDER picks the very drum the lane is playing on that hit, on the same output, the two are ONE note and the DRUM part
/// keeps it (`Router.addPitch`, §2.5); its record still names the kit rank. Reading the KIT part alone, the cell that is the lane's own drum never lit.
func euclideousKitRankSounding(notesPart: [NoteRollNote], drumPart: [NoteRollNote], kitRank r: Int, nowBeat: Double) -> EuclideousStackSounding {
    var sounding = false, newestOn = -Double.infinity
    guard (1...8).contains(r) else { return EuclideousStackSounding(sounding: false, glowOnset: nil) }
    func read(_ part: [NoteRollNote]) {
        for n in part where n.secondDrum && Int(n.kitRank) == r && n.outs != 0 && n.onBeat <= nowBeat {
            if euclideousMixNoteSounds(n, at: nowBeat) { sounding = true }
            newestOn = max(newestOn, n.onBeat)
        }
    }
    read(notesPart); read(drumPart)
    return EuclideousStackSounding(sounding: sounding, glowOnset: newestOn.isFinite ? newestOn : nil)
}
/// KIT GRID PLAY §5.3: while some OTHER rank r′ of the same lane sounds (5.1), rank `rank` "matches" when its kit note equals r′'s kit note — the faint
/// outline, for that note's on-to-off. `pool` is the lane's effective kit (8 notes, rank k at index k−1). Only this lane's own feed is read.
func euclideousKitRankMatching(notesPart: [NoteRollNote], drumPart: [NoteRollNote], pool: [UInt8], rank r: Int, nowBeat: Double) -> Bool {
    guard (1...8).contains(r), r - 1 < pool.count else { return false }
    let mine = pool[r - 1]
    func read(_ part: [NoteRollNote]) -> Bool {
        for n in part where n.secondDrum && n.outs != 0 && n.onBeat <= nowBeat {
            let o = Int(n.kitRank)
            guard o != r, (1...8).contains(o), o - 1 < pool.count, pool[o - 1] == mine else { continue }
            if euclideousMixNoteSounds(n, at: nowBeat) { return true }
        }
        return false
    }
    return read(notesPart) || read(drumPart)
}

/// §2.1 / §5.2 — the cell's look from selection + sounding + the glow age (seconds since the newest routed note-on; nil = none). `fillAlpha` over lane100: sounding = 1 (today's on look, ink label); selected-at-rest = 50 % (#F2F4F7 label);
/// else 0 (the view draws the OFF look). `glowAlpha` from the shared lamp envelope. No ease on the fill — only the glow fades (the view animates it).
struct EuclideousStackCellLook: Equatable { var fillAlpha: Double; var labelInk: Bool; var glowAlpha: Double }
/// KIT GRID PLAY §3.4: a lit (not sounding) KIT cell that is next to drop draws its lit fill at `nextToDropOpacity` (the grid's lit cell has no border);
/// the label and glow are unchanged.
func euclideousKitCellLookNextToDrop(_ look: EuclideousStackCellLook, nextToDrop: Bool) -> EuclideousStackCellLook {
    guard nextToDrop, !look.labelInk, look.fillAlpha > 0 else { return look }
    var l = look; l.fillAlpha *= EuclideousKitCardLook.nextToDropOpacity; return l
}
func euclideousStackCellLook(selected: Bool, sounding: Bool, glowAgeSeconds: Double?, reduceMotion: Bool) -> EuclideousStackCellLook {
    let glow = glowAgeSeconds.map { euclideousGlowEnvelope(ageSeconds: $0, reduceMotion: reduceMotion) } ?? 0
    if sounding { return EuclideousStackCellLook(fillAlpha: 1, labelInk: true, glowAlpha: glow) }
    if selected { return EuclideousStackCellLook(fillAlpha: EuclideousStackTuning.restFillAlpha, labelInk: false, glowAlpha: glow) }
    return EuclideousStackCellLook(fillAlpha: 0, labelInk: false, glowAlpha: glow)
}

// MARK: - the frames

/// The grid inside the riff panel's box (`euclideousRiffPanelLayout`'s own chrome — the 8 pt padding, the switch row, the 6 pt under it): the lane column headers, the axis, 11 rows of 4 cells. Panel coordinates, (0,0) the panel's top-left.
struct EuclideousStackGridLayout: Equatable {
    var box: CGSize
    var labelW: CGFloat, tabRowH: CGFloat
    var headerH: CGFloat, headerGap: CGFloat
    var rowH: CGFloat, rowGap: CGFloat, colGap: CGFloat, colW: CGFloat
    /// Where the lane column headers start (y) and where the first row starts.
    var headerTop: CGFloat, rowsTop: CGFloat
    /// The first column's left edge: after the axis and its gap.
    var colsLeft: CGFloat
    var rowCount: Int { euclideousStackGridRows.count }
    func axis(_ row: Int) -> CGRect { CGRect(x: EuclideousRiffPanelMetrics.padding, y: rowsTop + CGFloat(row) * (rowH + rowGap), width: labelW, height: rowH) }
    func header(_ lane: Int) -> CGRect { CGRect(x: colsLeft + CGFloat(lane) * (colW + colGap), y: headerTop, width: colW, height: headerH) }
    func cell(row: Int, lane: Int) -> CGRect { CGRect(x: colsLeft + CGFloat(lane) * (colW + colGap), y: rowsTop + CGFloat(row) * (rowH + rowGap), width: colW, height: rowH) }
    /// The note name's size in a cell: 55 % of the row, 7 … 11 pt, to the half point.
    var cellFontSize: CGFloat { max(7, min(11, (rowH * 0.55 * 2).rounded() / 2)) }
    var headerFontSize: CGFloat { max(7, min(10, (headerH * 0.6 * 2).rounded() / 2)) }
    /// Height the panel's rows would need to reach `minRowH` — a box under this is drawn at the formula's values (nothing shrinks the rows below their share).
    static let minRowH: CGFloat = 14
    var belowFloor: Bool { rowH < Self.minRowH }
}
/// `phone` (FOURFOLD MINI §6.3): the box's tab row is a row of its own above this panel, so the lane headers take the tab row's room: the % button beside them and the % editor's LANE band over them keep Fourfold's 42.
func euclideousStackGridLayout(box: CGSize, phone: Bool = false) -> EuclideousStackGridLayout {
    typealias M = EuclideousRiffPanelMetrics
    let base = euclideousRiffPanelLayout(box: box)   // the label column's width and the switch row's height: the same fair-share rules as the riff grid, so the axis lines up with the riff grid's label column
    let headerH: CGFloat = 16 + (phone ? M.tabRowH + M.tabToGrid : 0), headerGap: CGFloat = 4, rowGap: CGFloat = 3, colGap: CGFloat = M.colGap
    let headerTop = phone ? M.padding : M.padding + base.tabRowH + M.tabToGrid
    let rowsTop = headerTop + headerH + headerGap
    let rows = CGFloat(euclideousStackGridRows.count)
    let avail = box.height - rowsTop - M.padding
    let rowH = max(1, (avail - rowGap * (rows - 1)) / rows)
    let colsLeft = M.padding + base.labelW + M.labelGap
    let colW = max(1, (box.width - M.padding - colsLeft - colGap * 3) / 4)
    return EuclideousStackGridLayout(box: box, labelW: base.labelW, tabRowH: base.tabRowH, headerH: headerH, headerGap: headerGap, rowH: rowH, rowGap: rowGap, colGap: colGap, colW: colW,
                                     headerTop: headerTop, rowsTop: rowsTop, colsLeft: colsLeft)
}

// MARK: - the panel's header switch

/// The riff panel's two views, in the header switch. RIFF is the default; the choice is UI state — never saved, never an undo step.
enum EuclideousRiffPanelTab: Int, CaseIterable, Equatable {
    case riff = 0, stack = 1, drum = 2   // DRUM GRID (2026-12-01): the third grid-panel tab — four XY pads
    case velocity = 3                    // VELOCITY GRID ferry (2026-12-08) §4.1: the session velocity grid (both modes)
    /// OPENING VIEW (Paul 2026-12-12): a MELODIC session's grid opens on RIFF, a DRUM session's on KIT (`.stack`'s drum name).
    /// (HEADER MODE 2026-12-06 opened both on `.stack`; RIFF was the opening view before that.)
    static func opening(drum: Bool) -> EuclideousRiffPanelTab { drum ? .stack : .riff }
    var label: String { label(drum: false) }
    var spoken: String { spoken(drum: false) }
    /// HEADER MODE (Paul 2026-12-06): in a DRUM session RIFF reads VELOCITY (the walk picks a velocity-ramp rung) and STACK reads KIT
    /// (it lights the drum kit); a MELODIC session keeps RIFF / STACK. Display only — the code names stay.
    /// VELOCITY GRID §4.1: VELOCITY is its own tab now (it showed the riff under RIFF's code name); RIFF reads RIFF (MELODIC only).
    func label(drum: Bool) -> String { switch self { case .riff: return "RIFF"; case .velocity: return "VEL/GATE"; case .stack: return drum ? "KIT" : "STACK"; case .drum: return "DRUM" } }   // GATE TAB §4.1
    func spoken(drum: Bool) -> String { switch self { case .riff: return "Riff"; case .velocity: return "Velocity and gate"; case .stack: return drum ? "Kit" : "Stack"; case .drum: return "Drum" } }
    /// VELOCITY GRID §4.1/§4.5: DRUM mode doesn't show the riff — a stray RIFF reads as VELOCITY there. OUT GRID §6.5: a remembered DRUM opens the panel's first tab, which is the mode's opening view.
    func resolved(drum: Bool, drumGridVisible: Bool = euclideousDrumGridVisible) -> EuclideousRiffPanelTab {
        if self == .drum, !drumGridVisible { return .opening(drum: drum) }
        return drum && self == .riff ? .velocity : self
    }
}
/// FOURFOLD CONTROLLER (Paul 2026-12-25): a part of the page by itself, in a window that isn't the page's own: one of the panel's grids, the lanes (2026-12-26), or the lower-right panel without its SCENES (`panel`, 2026-12-26: OUT, RATCH
/// and CC). The row of tabs over it is that window's.
enum EuclideousPagePart: Equatable { case grid(EuclideousRiffPanelTab), lanes, panel }
/// `above`: how much taller that row is than the one the grid panel keeps the place for. `lane`, `tab`: the lane whose card shows under the strips (`EuclideousLanesAlone`), and that card's tab, which that window remembers.
/// `panel`: the tab of the lower-right panel (`EuclideousPanelAlone`), remembered by that window too.
struct EuclideousPageAlone: Equatable {
    var part: EuclideousPagePart, above: CGFloat = 0, lane: Int? = nil, tab: EuclideousPageTab = .rhythm, panel: EuclideousSeqTab = .out
    var grid: EuclideousRiffPanelTab? { if case .grid(let g) = part { return g }; return nil }
    /// What it is a part of, whatever the window's size.
    var shows: EuclideousPageAlone { var a = self; a.above = 0; return a }
}
/// OPENING VIEW (Paul 2026-12-12): what the page shows when the session's mode CHANGES — the header's MELODIC | DRUM switch, an undo of it,
/// a loaded session of the other mode — which is the view a new session of that mode opens on: the POOL tab and the mode's own grid
/// (RIFF for MELODIC, KIT for DRUM). The ONE answer for the page's two `@State` defaults and its mode-change handler. View state only.
func euclideousSessionModeOpeningView(drum: Bool) -> (tab: EuclideousPageTab, grid: EuclideousRiffPanelTab) {
    (tab: .opening, grid: .opening(drum: drum))
}
/// OUT GRID ferry §6.3 (Paul 2026-12-24): the DRUM grid (the four XY pads) has no tab in any build (from 2026-12-06 it was in dev builds only). Hidden, not deleted: its view, its engine and the pad values a session stores are
/// untouched, and those keep sounding.
let euclideousDrumGridVisible = false
/// The grid panel's header tabs, left to right — MELODIC RIFF · STACK · VEL/GATE, DRUM KIT · VEL/GATE (Paul 2026-12-11: VEL/GATE always last); the hidden DRUM
/// tab would sit before VEL/GATE. `drumGridVisible` is a parameter only so the tests can check both.
func euclideousRiffPanelTabs(drum: Bool = false, drumGridVisible: Bool = euclideousDrumGridVisible) -> [EuclideousRiffPanelTab] {
    // VEL/GATE LAST (Paul 2026-12-11): "always put vel/gate last" — after the dev-only DRUM tab too.
    (drum ? [.stack] : [.riff, .stack]) + (drumGridVisible ? [.drum] : []) + [.velocity]
}

// MARK: - the axis

/// The axis chip for a row: a rank row is the chip's own rank-number look (the corner-less number in the label's type, as an empty pool draws every rank), a TOP row the chip's TOP label with the suffix — the same box as the NOTES keys and the riff grid's labels.
func euclideousStackAxisSpec(_ row: EuclideousStackRow) -> EuclideousRankChipSpec {
    switch row {
    case .rank(let r): return EuclideousRankChipSpec(rank: r, topKind: 0, received: true, lit: false, empty: true, name: String(r), cornerNumber: false, rankBar: true)   // STACK GREY §5.2: the axis carries the grey rank bar
    case .top:         return EuclideousRankChipSpec(rank: 0, topKind: 2, received: true, lit: false, empty: false, name: "", cornerNumber: false)
    case .topMinus1:   return EuclideousRankChipSpec(rank: 0, topKind: 3, received: true, lit: false, empty: false, name: "", cornerNumber: false)
    case .topMinus2:   return EuclideousRankChipSpec(rank: 0, topKind: 4, received: true, lit: false, empty: false, name: "", cornerNumber: false)
    }
}
