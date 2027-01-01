//  LaneViewStrip.swift
//  TAB STRIP ferry (2026-10-29; MIX folded into the one control 2026-10-30): the pure functions behind the page's one tab strip — the segmented RHYTHM · RIFF · NOTES · LISTEN · MIX control, then the dice and the padlock — and the page's one tab value.
//  Foundation only, on purpose (the macOS test target compiles this file directly): every frame, colour, state and word the strip draws is decided — and tested — here; the views paint these and nothing else.
//
//  The strip sits in the lane area, 28 tall, above the four lane cards. All four cards show the one selected tab; MIX shows their backs. A strip is NOT the bottom-right panel's tab row or the riff panel's riff tabs (those keep their names).
//  Where the ferry's numbers disagree with each other the layout follows its rule: the landscape strip spans the lane area (769.33 at the 1190 reference, flush with lane 2's right edge), not the ferry's 753.33 (Paul, asked).

import Foundation

// MARK: - the page's one tab

/// The tab all four lane cards show. MIX is the sixth: whatever is lit is what you see. ANSWER FERRY (2026-11-02): LISTEN is renamed ANSWER (the case keeps its code name `.listen`) and POOL joins between NOTES and ANSWER:
/// INPUTS · EUCLID · RIFF · STACK · RESETS · ANSWER · MIX (display order in `euclideousPageTabOrder`; RESETS moved after RIFF + STACK, Paul 2026-11-19). The raw values are coupled with `EuclideousTabKind` and the page's `EuclideousLaneTab` — reorder all three together. RESETS (2026-11-11) = rawValue 5 in all three; MIX moved to 6 so it stays the one tab with no `front` (the backs).
enum EuclideousPageTab: Int, CaseIterable, Equatable {
    case rhythm = 0, riff = 1, notes = 2, pool = 3, listen = 4, resets = 5, mix = 6, fill = 7, alt = 8, velocity = 9, gate = 10, ratch = 11   // DRUM RATCH ON THE LANES §4.1: RATCH, a DRUM session's tab after GATE (11 in all three coupled enums)
      // GATE TAB §3.1 (2026-12-09): GATE right after VELOCITY in both modes · VELOCITY GRID (2026-12-08): the MELODIC VELOCITY tab after RIFF (a DRUM session's VELOCITY is `.riff`, so `.velocity` is MELODIC-only) · FILL (2026-11-13) rawValue 7; ALT (2026-11-14) rawValue 8 in all three coupled enums (mix stays 6 as the only front-less tab); display position is set by `euclideousPageTabOrder`
    /// The page opens on the MODE tab (`.pool`), never on MIX (the tab is not saved, so every open is this). (Paul 2026-11-27: was `.rhythm`.)
    static let opening: EuclideousPageTab = FourfoldProduct.current.openingLaneTab
    /// The front tab this page tab shows on the cards; nil for MIX (the backs). RESETS is a front tab (rawValue 5 → `EuclideousTabKind.resets`).
    var front: EuclideousTabKind? { self == .mix ? nil : EuclideousTabKind(rawValue: rawValue) }
    var isMix: Bool { self == .mix }
    var spokenName: String { spokenName(drum: false) }
    var label: String { label(drum: false) }
    /// HEADER MODE (Paul 2026-12-06): MODE → POOL in every session; in a DRUM session RIFF reads VELOCITY and STACK reads KIT (display only — the code names stay).
    func label(drum: Bool) -> String { spokenName(drum: drum).uppercased() }
    func spokenName(drum: Bool) -> String {
        // Paul 2026-12-08 (supersedes DRUM KIT TAB §4.3's KIT / SWAP): in DRUM mode POOL stays POOL (as MELODIC) and the stack's tab reads KIT.
        if drum, self == .riff { return "Velocity" }
        if drum, self == .notes { return "Kit" }
        if self == .velocity { return "Velocity" }
        switch self { case .rhythm: return "Euclid"; case .riff: return "Riff"; case .notes: return "Stack"; case .pool: return "Pool"; case .listen: return "Answer"; case .resets: return "Resets"; case .mix: return "Mix"; case .fill: return "Fill"; case .alt: return "Alt"; case .velocity: return "Velocity"; case .ratch: return "Ratch"; case .gate: return "Gate" }   // RHYTHM → EUCLID; POOL → INPUTS → LANE MODE → MODE (Paul 2026-11-26) → POOL (Paul 2026-12-06); both cases keep their code names `.rhythm` / `.pool`, so the rawValue coupling is untouched; ALT (2026-11-14)
    }
}
/// The LEFT-TO-RIGHT order the strip draws its segments (Paul 2026-11-05: INPUTS first, before RHYTHM). This is DELIBERATELY separate from the raw values — `.pool`'s rawValue (3) still drives the `.front` / `EuclideousTabKind` coupling and must not move; only the display position changes.
let euclideousPageTabOrder: [EuclideousPageTab] = [.pool, .rhythm, .riff, .notes, .velocity, .gate, .ratch, .resets, .fill, .listen, .alt, .mix]   // RELEASE TABS (Paul 2026-12-09): RIFF · STACK before VELOCITY · GATE (the DRUM order is in `euclideousLaneStripOrder`)   // VELOCITY GRID §3.2: VELOCITY after RIFF (MELODIC only — filtered in a DRUM session)   // RESETS moved after RIFF + STACK (Paul 2026-11-19); FILL after STACK (2026-11-13); ALT between ANSWER and MIX (2026-11-14)

/// ANSWER tab REMOVED from the strip (Paul 2026-11-25): the ANSWER (`.listen`) tab no longer shows in ANY build (it was dev-only since 2026-11-16, hidden in release). The engine is untouched, so a saved document's ANSWER
/// (CYCLE / TRADE / COPY / FILL) settings still PLAY; only the editing tab is gone. The `.listen` case stays in all three coupled enums (rawValue coupling + saved-document playback); `euclideousPageTabOrder` keeps it (the raw order) and `euclideousLaneStripOrder` filters it out. Flip to `true` to bring the editor back.
let euclideousAnswerTabVisible = false
/// REEL = DEV-only (Paul 2026-11-19): shown in the DEBUG dev build, hidden in release — the same convention as the ANSWER
/// tab above. The reel's pass-browser / recorder icon (and its popup) leave the shipping UI; all their code — the browser and
/// the `SessionTape` recorder — stays compiled and runs. The macOS test target is DEBUG, so the header-width tests still see
/// it (and the dedicated tests check the hidden state via the explicit parameters). Flip to a plain `true` / `false` to force
/// it on / off in both builds. (The emitter VEL sequencer tab that shared this switch was REMOVED 2026-12-17.)
/// FOURFOLD MINI §2.1: a product without the reel shows it in no build; its recording goes on (the kernel records in every render window).
#if DEBUG
let euclideousReelVisible = FourfoldFeatures.current.reel
#else
let euclideousReelVisible = false
#endif
/// The strip's left-to-right tabs with ANSWER dropped when it is hidden (release) — the ONE list the layout's segment count, the painter's per-segment tab and the tap mapping all read, so they can never disagree. `answerVisible` is a parameter only so the tests can check both builds.
/// VELOCITY GRID §3.2: a DRUM session drops `.velocity` (its VELOCITY is `.riff`, the DRUM VELOCITY TAB).
/// RELEASE TABS (Paul 2026-12-09), in every build since 2026-12-24 (Paul, once OUT routes and mutes): MIX has no tab in either mode, ALT none in a DRUM session. Hidden, not deleted: the MIX panel and the ALT engine stay
/// compiled, and a saved document's settings keep playing. Turn one on here and its tab, its rig settings and its UI tests are back.
let euclideousMixTabVisible = false
let euclideousDrumAltTabVisible = false
/// RELEASE TABS (Paul 2026-12-09): the parts come before VELOCITY · GATE — MELODIC POOL · EUCLID · RIFF · STACK · VELOCITY · GATE · …;
/// DRUM POOL · EUCLID · KIT · VELOCITY · GATE · … (a DRUM session's VELOCITY is `.riff`, the DRUM VELOCITY TAB, so `.velocity` is dropped).
/// FOURFOLD MINI §2.2: MIX, ALT and DRUM's RATCH also need the product's feature — off in the Mini whatever the build's own flag says.
func euclideousLaneStripOrder(answerVisible: Bool = euclideousAnswerTabVisible, drum: Bool = false,
                              mixVisible: Bool = euclideousMixTabVisible, drumAltVisible: Bool = euclideousDrumAltTabVisible, features: FourfoldFeatures = .current) -> [EuclideousPageTab] {
    let order: [EuclideousPageTab] = drum ? [.pool, .rhythm, .notes, .riff, .gate, .ratch, .resets, .fill, .listen, .alt, .mix] : euclideousPageTabOrder   // DRUM RATCH ON THE LANES §4.1: RATCH after GATE, DRUM only
    return order.filter { t in
        if t == .listen { return answerVisible }
        if t == .mix { return mixVisible && features.mix }
        if t == .alt { return features.alt && (!drum || drumAltVisible) }
        if t == .pool { return drum || features.input }   // FOURFOLD MINIS §2.3: without sources a MELODIC lane's POOL has nothing the RIFF and STACK tabs and OUT don't
        if t == .resets { return features.resets }   // neither Mini has it (Paul 2026-12-31, 2027-01-01)…
        if t == .fill { return features.fill }       // …and Mini Melodic has no FILL
        if t == .ratch { return drum && features.ratch }   // DRUM RATCH ON THE LANES §4.1: MELODIC's strip is unchanged
        return !(drum && t == .velocity)
    }
}
/// RELEASE TABS: the tab the page shows when the open one has left the strip (ALT when the session turns DRUM; MIX never opens) —
/// POOL, the opening tab. MELODIC VELOCITY in a DRUM session stays (the strip lights `.riff` for it, VELOCITY GRID).
func euclideousVisiblePageTab(_ tab: EuclideousPageTab, drum: Bool, order: [EuclideousPageTab]) -> EuclideousPageTab {
    if order.contains(tab) || (drum && tab == .velocity) { return tab }
    return .opening
}

/// What a tap on the strip does: nothing when the segment is already selected; otherwise the new tab, which ALWAYS
/// turns the cards over (the flip). Paul, 2026-10-30: MIX lives in the one segmented control now, and every tab
/// change — front → front as well as front ↔ MIX — used the same card flip. MIX ROWS (2026-11-03): MIX is a panel of its own now, not the cards' backs, so a change to or from MIX is instant (no flip, Paul's call); front → front still flips.
struct EuclideousPageTabChange: Equatable {
    var tab: EuclideousPageTab
    var flips: Bool
}
func euclideousPageTabTap(current: EuclideousPageTab, tapped: EuclideousPageTab) -> EuclideousPageTabChange? {
    guard tapped != current else { return nil }
    return EuclideousPageTabChange(tab: tapped, flips: current != .mix && tapped != .mix)
}
/// Which tab a random card's selector starts on when random mode begins: the page tab, or RHYTHM when the page tab is POOL, ANSWER or MIX (random mode throws RHYTHM, RIFF or NOTES).
func euclideousRandomStartTab(_ tab: EuclideousPageTab) -> EuclideousRandomTab {
    switch tab { case .rhythm: return .rhythm; case .riff: return .riff; case .notes: return .notes; case .pool, .listen, .resets, .mix, .fill, .alt, .velocity, .gate, .ratch: return .rhythm }
}

/// What a touch on a strip TAB (a RHYTHM · RIFF · NOTES · LISTEN segment, or MIX) does (TAB STRIP §6): ordinarily it selects the tab; while random mode is on it finishes random mode, and while lock mode is on it finishes lock mode —
/// either way the touch is consumed (the tab does not change). Random mode wins when both are on (the random faces are what is showing). The dice and the padlock are not tabs: they toggle their own modes.
enum EuclideousStripTapAction: Equatable { case selectTab, finishRandom, finishLock }
func euclideousStripTapAction(randomMode: Bool, lockMode: Bool) -> EuclideousStripTapAction {
    randomMode ? .finishRandom : (lockMode ? .finishLock : .selectTab)
}

// MARK: - the strip's frames

enum EuclideousLaneStripMetrics {
    static let height: CGFloat = 28
    static let containerInset: CGFloat = 3, containerRadius: CGFloat = 8
    static let segmentHeight: CGFloat = 22, segmentRadius: CGFloat = 6, segmentGap: CGFloat = 3
    static let tileSize: CGFloat = 28, tilePlateRadius: CGFloat = 8, tileGlyph: CGFloat = 16
    static let tileTargetWidth: CGFloat = 36, targetHeight: CGFloat = 44
    static let sp4: CGFloat = 4, sp8: CGFloat = 8
    /// The dice's marching-ants ring round its 28 plate (the header's was 40 round a 36 plate).
    static let diceRingSize: CGFloat = 32, diceRingRadius: CGFloat = 10
    /// Below this a segment hides the four glyph clusters (all four together) before any label truncates.
    static let segmentFloor: CGFloat = 96
    static let labelFont: CGFloat = 10, labelTracking: CGFloat = 0.12, monoAdvance: CGFloat = 0.66   // SF Mono Heavy measures ≈ 0.66 em an advance on device (the card back's label metric)
    static let labelClusterGap: CGFloat = 8
    static let glyphGap: CGFloat = 4
    static let squareSize = CGSize(width: 6, height: 6), squareRadius: CGFloat = 1.5
    static let barSize = CGSize(width: 3, height: 8), barRadius: CGFloat = 1
    static let circleSize = CGSize(width: 6, height: 6)
    static let outlineWidth: CGFloat = 1
    // STYLE PASS 1: the selected pair reads the tokens (§1.5); the unselected label is the label tone (§3.1, was #AAB0BA);
    // the container is re-toned by §2.5 (the shared strip sits on the ground ⇒ card).
    static let container = FourfoldColor(FourfoldStyle.card), selectedFill = FourfoldColor(FourfoldStyle.selectedFill), selectedText = FourfoldColor(FourfoldStyle.selectedInk), unselectedText = FourfoldColor(FourfoldStyle.label)
    static let outlineOnSelected = FourfoldColor(0x8A909A), outlineOnUnselected = FourfoldColor(0x4A4E57)
    static func labelWidth(_ chars: Int) -> CGFloat { CGFloat(chars) * labelFont * (monoAdvance + labelTracking) }
    static func glyphSize(_ shape: EuclideousGlyphShape) -> CGSize {
        switch shape { case .square: return squareSize; case .bar: return barSize; case .circle: return circleSize; case .none: return .zero }
    }
}
/// The width of one tab's four-glyph cluster: four glyphs, 4 pt apart.
func euclideousLaneStripClusterWidth(_ shape: EuclideousGlyphShape) -> CGFloat {
    typealias M = EuclideousLaneStripMetrics
    guard shape != .none else { return 0 }
    return M.glyphSize(shape).width * 4 + M.glyphGap * 3
}

struct EuclideousLaneStripLayout: Equatable {
    var bounds: CGRect                   // (0, 0, width, 28) — strip coordinates throughout
    var tabControl: CGRect               // the container of the six segments
    var segments: [CGRect]               // RHYTHM, RIFF, NOTES, POOL, ANSWER, MIX — the drawn segments (22 tall)
    var segmentTargets: [CGRect]         // each its width by 44 tall, centred on the segment
    var dice: CGRect, padlock: CGRect    // 28 × 28 plates
    var diceTarget: CGRect, padlockTarget: CGRect   // 36 × 44, centred on the plate
    /// The glyph clusters show only while every segment is at least 96 wide.
    var clustersVisible: Bool
    var segmentWidth: CGFloat { segments.first?.width ?? 0 }
    var belowFloor: Bool { segmentWidth < EuclideousLaneStripMetrics.segmentFloor }
}
/// DICE + PADLOCK = DEV-only (Paul 2026-11-17): the random dice and the lane-lock padlock show in the strip only in DEBUG
/// builds, hidden in release — the same convention as the ANSWER tab / CLASHES / FX COUNTS. The engine, the stored lock
/// state and a locked lane's own card BADGE (which still unlocks) are untouched; release just cannot start the modes from
/// the strip, and the tab control takes the freed width.
#if DEBUG
let euclideousStripTilesVisible = true
#else
let euclideousStripTilesVisible = false
#endif

/// The strip's frames for a lane area `width` wide (landscape: columns 1–2; portrait: the page): the tab control takes what the dice and the padlock (28 each) and their gaps (sp8, sp4) leave — or, with the tiles hidden
/// (release, dice+padlock dev-only 2026-11-17), the full width (the tile frames come back `.zero`; `tilesVisible` is a parameter only so the tests can check both builds).
/// MIX is the last segment of the one control now (Paul, 2026-10-30), not its own container. Landscape reference 769.33 → control 701.33, six segments (ANSWER ferry) 113.39; portrait 782 → 714, 115.5 (DEBUG; release spans the width).
func euclideousLaneStripLayout(width: CGFloat, tabCount: Int = euclideousLaneStripOrder().count, tilesVisible: Bool = euclideousStripTilesVisible) -> EuclideousLaneStripLayout {
    typealias M = EuclideousLaneStripMetrics
    let w = max(1, width)
    let padlockX = w - M.tileSize
    let diceX = padlockX - M.sp4 - M.tileSize
    let controlW = tilesVisible ? max(1, diceX - M.sp8) : w
    let control = CGRect(x: 0, y: 0, width: controlW, height: M.height)
    let count = max(1, tabCount)                          // the VISIBLE tabs (euclideousLaneStripOrder)
    let segW = max(1, (controlW - 2 * M.containerInset - CGFloat(count - 1) * M.segmentGap) / CGFloat(count))
    let segY = (M.height - M.segmentHeight) / 2
    var segs: [CGRect] = [], targets: [CGRect] = []
    for i in 0..<count {
        let r = CGRect(x: M.containerInset + CGFloat(i) * (segW + M.segmentGap), y: segY, width: segW, height: M.segmentHeight)
        segs.append(r)
        targets.append(CGRect(x: r.minX, y: r.midY - M.targetHeight / 2, width: r.width, height: M.targetHeight))
    }
    let dice = tilesVisible ? CGRect(x: diceX, y: 0, width: M.tileSize, height: M.tileSize) : .zero
    let padlock = tilesVisible ? CGRect(x: padlockX, y: 0, width: M.tileSize, height: M.tileSize) : .zero
    func target(_ tile: CGRect) -> CGRect { tile == .zero ? .zero : CGRect(x: tile.midX - M.tileTargetWidth / 2, y: tile.midY - M.targetHeight / 2, width: M.tileTargetWidth, height: M.targetHeight) }
    return EuclideousLaneStripLayout(bounds: CGRect(x: 0, y: 0, width: w, height: M.height), tabControl: control, segments: segs, segmentTargets: targets,
                                     dice: dice, padlock: padlock, diceTarget: target(dice), padlockTarget: target(padlock), clustersVisible: segW >= M.segmentFloor)
}

/// Where one segment's label and glyph cluster sit: the two as ONE group, sp8 apart, centred in the segment (a segment with no cluster, or with clusters hidden, centres its label alone). The label's frame is its estimated
/// text box; the view draws the same group with a centred stack.
struct EuclideousLaneStripSegmentContent: Equatable {
    var label: CGRect
    var cluster: CGRect?          // nil: RHYTHM, or the clusters are hidden
    var glyphs: [CGRect]          // the four glyph frames (empty when there is no cluster)
}
func euclideousLaneStripSegmentContent(segment: CGRect, tab: EuclideousPageTab, clustersVisible: Bool, drum: Bool = false) -> EuclideousLaneStripSegmentContent {
    typealias M = EuclideousLaneStripMetrics
    let shape = euclideousLaneStripShape(tab)
    let labelW = min(segment.width, M.labelWidth(tab.label(drum: drum).count))
    let hasCluster = clustersVisible && shape != .none
    let clusterW = hasCluster ? euclideousLaneStripClusterWidth(shape) : 0
    let groupW = labelW + (hasCluster ? M.labelClusterGap + clusterW : 0)
    let x0 = segment.midX - groupW / 2
    let label = CGRect(x: x0, y: segment.midY - M.labelFont / 2, width: labelW, height: M.labelFont)
    guard hasCluster else { return EuclideousLaneStripSegmentContent(label: label, cluster: nil, glyphs: []) }
    let g = M.glyphSize(shape)
    let cx = label.maxX + M.labelClusterGap
    var frames: [CGRect] = []
    for i in 0..<4 { frames.append(CGRect(x: cx + CGFloat(i) * (g.width + M.glyphGap), y: segment.midY - g.height / 2, width: g.width, height: g.height)) }
    return EuclideousLaneStripSegmentContent(label: label, cluster: CGRect(x: cx, y: segment.midY - g.height / 2, width: clusterW, height: g.height), glyphs: frames)
}

// MARK: - the glyph clusters

/// The shape a tab's cluster draws: RIFF square, NOTES bar, POOL and ANSWER circles; RHYTHM and MIX have none. (The same shapes as the lane tab-row glyphs had, at the strip's size.)
func euclideousLaneStripShape(_ tab: EuclideousPageTab) -> EuclideousGlyphShape {
    switch tab { case .riff: return .square; case .notes: return .bar; case .pool, .listen: return .circle; case .rhythm, .resets, .mix, .fill, .alt, .velocity, .gate, .ratch: return .none }
}
/// The four lanes' glyph states for a tab — one call of the clarity pass's glyph-state function per lane (`euclideousTabGlyph`, Derivations.swift), never a second derivation. Empty for RHYTHM and MIX.
func euclideousLaneStripGlyphs(tab: EuclideousPageTab, lines: [EuclidLine], planMode: MidiMode = .add) -> [EuclideousTabGlyph] {
    guard let kind = tab.front, euclideousLaneStripShape(tab) != .none else { return [] }
    return (0..<4).map { lane in euclideousTabGlyph(tab: kind, line: lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all), lane: lane, planMode: planMode) }
}
/// How one strip glyph draws: filled in a lane's colour (`filledLane`: its own lane, or — LISTEN following a source — the source's), or a 1 pt inner outline with no fill (#8A909A on the selected segment, #4A4E57 on an unselected one).
struct EuclideousLaneStripGlyphLook: Equatable {
    var filledLane: Int?
    var outline: FourfoldColor?
}
func euclideousLaneStripGlyphLook(_ glyph: EuclideousTabGlyph, selected: Bool) -> EuclideousLaneStripGlyphLook {
    typealias M = EuclideousLaneStripMetrics
    guard glyph.on else { return EuclideousLaneStripGlyphLook(filledLane: nil, outline: selected ? M.outlineOnSelected : M.outlineOnUnselected) }
    switch glyph.fill { case .lane(let n): return EuclideousLaneStripGlyphLook(filledLane: n, outline: nil) }
}

// MARK: - VoiceOver (U+2019 for apostrophes — none here)

/// "Lane view" is the strip's group label.
let euclideousLaneStripGroupLabel = "Lane view"
/// A segment's spoken name: "Rhythm"; "Riff, lanes 1, 2 and 4 on" / "Riff, all on" / "Riff, all off" (NOTES likewise); "Pool, lanes 1 and 3 set" / "Pool, nothing set"; "Answer, lane 3 following lane 2" (several:
/// "…, lane 1 following lane 2 and lane 3 following lane 4") / "Answer, all off"; "Mix". `glyphs` are the four lanes' states for the tab (empty for RHYTHM and MIX).
func euclideousLaneStripLabel(tab: EuclideousPageTab, glyphs: [EuclideousTabGlyph], drum: Bool = false) -> String {
    let name = tab.spokenName(drum: drum)
    guard euclideousLaneStripShape(tab) != .none, glyphs.count == 4 else { return name }
    let onLanes = glyphs.enumerated().filter { $0.element.on }.map { $0.offset + 1 }
    func joined(_ parts: [String]) -> String {
        switch parts.count { case 0: return ""; case 1: return parts[0]; case 2: return "\(parts[0]) and \(parts[1])"
        default: return parts.dropLast().joined(separator: ", ") + " and " + parts.last! }
    }
    if tab == .pool {
        if onLanes.isEmpty { return "\(name), nothing set" }
        return "\(name), \(onLanes.count == 1 ? "lane" : "lanes") \(joined(onLanes.map(String.init))) set"
    }
    if onLanes.isEmpty { return "\(name), all off" }
    if tab == .listen {
        let follows = glyphs.enumerated().filter { $0.element.on }.map { (lane, g) -> String in
            if case .lane(let src) = g.fill { return "lane \(lane + 1) following lane \(src + 1)" }
            return "lane \(lane + 1)"
        }
        return "\(name), \(joined(follows))"
    }
    if onLanes.count == 4 { return "\(name), all on" }
    let nums = joined(onLanes.map(String.init))
    return "\(name), \(onLanes.count == 1 ? "lane" : "lanes") \(nums) on"
}
