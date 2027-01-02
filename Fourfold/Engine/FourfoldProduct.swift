//  FourfoldProduct.swift
//  FOURFOLD MINIS (ferry 2026-12-27, `Docs/ferry-minis.md`) §1, §2, §8, §9 — which product this build is, what it offers, what it opens, and how it takes a document in. Foundation only; § numbers are that ferry's.
//  (The first Mini, `Docs/ferry-mini-melodic.md`, made this file. Where a comment elsewhere says FOURFOLD MINI it means that ferry's §.)
//
//  Three products are built from these sources: Fourfold (iPad), Fourfold Mini Melodic and Fourfold Mini Drums (iPhone and iPad). `FourfoldProduct.current` is the ONE value that says which is running. A Mini's targets
//  define `FOURFOLD_MINI_MELODIC` or `FOURFOLD_MINI_DRUMS` (project.yml), and those flags are read HERE and nowhere else; everything a product shows or leaves out reads the FEATURE SET made from it. The pure functions
//  take the features as a parameter that defaults to the running product's, so the macOS tests check all three.
//
//  §1.6: THE SOUND ENGINE NEVER READS THIS FILE. Router, Kernel, SnapshotBuilder and the document's own code play and save every stored field in every product. What reads it: the page, the app, and the audio unit's
//  identity, preset list and loading (`FourfoldProductTests.testTheSoundEngineNeverReadsTheProduct`).

import Foundation

// MARK: - §2 the feature set

/// What a product offers. A feature that is off is HIDDEN, never deleted: a document that uses it still plays it and keeps it (§2.4, §9.2).
struct FourfoldFeatures: Equatable {
    var melodicMode: Bool  // MELODIC sessions…
    var drumMode: Bool     // …and DRUM ones. Both: the header's MELODIC | DRUM switch
    var mix: Bool          // the MIX tab and page
    var alt: Bool          // the ALT tab
    var ratch: Bool        // the RATCH tabs, the panel's and the DRUM lanes'
    var cc: Bool           // the CC tab
    var scenes: Bool       // the SCENES tab, and SEQ in it
    var reel: Bool         // the reel button and page
    var harmony: Bool      // the HARMONY page
    var input: Bool        // MIDI coming in, and everything that chooses a lane's source or keeps what was played: POOL in MELODIC, HOLD, LATCH, the lamp, settings' MIDI IN
    var randomAndLock: Bool
    // MINI MELODIC 2 (ferry 2026-12-29, `Docs/ferry-mini-melodic-2.md`) §1.1. Fourfold and Mini Drums keep all of these.
    var chordsTab = true   // CHORDS as one of a Mini's grid tabs. Off: the key button opens the key and the chords together, over the lanes and the box (§6)
    var tilt = true        // TILT on EUCLID…
    var euclidFrom = true  // …FROM…
    var flipHits = true    // …FLIP HITS…
    var letRing = true     // …and LET RING
    var partRowsOnTabs = true   // the row with A to D and OCT on the RIFF tab, and EMIT and OCT on STACK. Off: both are on EUCLID (§7.6, §7.7)
    /// §2: a Mini's page with the grids' buttons in a bar of their own, always on it: SHORT strips, the lanes' numbers 34 wide over their rates. Both Minis, since both have the split (which needs it).
    var gridBar = false
    /// GRIDS OVER THE LANES (Paul 2026-12-30): a lane's tab can show its grid over the lanes (`EuclideousPhoneOver`). No product since the split puts a lane beside its grid (Mini Drums until 2027-01-01); kept, not deleted.
    var gridsOverLanes = false
    // MINI SPLIT (ferry 2026-12-31, `Docs/ferry-mini-split.md`) §1.1
    /// A lane's second fill (FILL TWO). Fourfold alone: in a Mini each lane has one fill, and a second one saved in Fourfold is cleared as the document loads (§8, `fourfoldTakeIn`).
    var secondFill = true
    /// §1.1, §2: the page with one row of tabs, where a lane's number puts its settings next to the grid they belong to (`euclideousPhoneSplitLayout`, `EuclideousPhoneSplit`). Both Minis: Mini Drums since 2027-01-01 (Paul: "1, yes", and his pick B). With it the
    /// grid bar's own buttons and the lane tabs' row are not drawn, and neither are the grids over the lanes.
    var split = false
    /// RESETS as a tab, and FILL (Paul 2026-12-31: "Maybe we could lose fill and resets from mini?"). Mini Melodic has neither; Mini Drums has FILL (Paul 2027-01-01, pick B: seven tabs). A session that has one the product leaves out plays it as
    /// saved and keeps it, with no control for it.
    var resets = true, fill = true

    static let fourfold = FourfoldFeatures(melodicMode: true, drumMode: true, mix: true, alt: true, ratch: true, cc: true, scenes: true, reel: true, harmony: true, input: true, randomAndLock: true)
    static let miniMelodic = FourfoldFeatures(melodicMode: true, drumMode: false, mix: false, alt: false, ratch: false, cc: false, scenes: false, reel: false, harmony: false, input: false, randomAndLock: false,
                                              chordsTab: false, tilt: false, euclidFrom: false, flipHits: false, letRing: false, partRowsOnTabs: false, gridBar: true, gridsOverLanes: false, secondFill: false, split: true, resets: false, fill: false)
    static let miniDrums = FourfoldFeatures(melodicMode: false, drumMode: true, mix: false, alt: false, ratch: false, cc: false, scenes: false, reel: false, harmony: false, input: false, randomAndLock: false,
                                            gridBar: true, secondFill: false, split: true, resets: false)
    /// The running product's.
    static let current = FourfoldProduct.current.features
    /// §9.4: the mode a Mini hasn't got, as the header's switch writes it: DRUM in Mini Melodic, MELODIC in Mini Drums.
    var otherMode: String { melodicMode ? "DRUM" : "MELODIC" }
}

// MARK: - §1 the product

/// Whether a host lists Fourfold Controller beside Fourfold (Paul, 2027-01-02: "Fourfold controller should be removed from this release"). Never edit it by hand: `Scripts/controller-switch.sh on|off` changes it together with the
/// extension's `Info.plist`. Off, no Fourfold joins the Controller's list or saves an ID for it, as in the Minis; a session that has an ID opens as ever.
let fourfoldControllerShips = false

enum FourfoldProduct: CaseIterable {
    case fourfold, miniMelodic, miniDrums

    #if FOURFOLD_MINI_MELODIC
    static let current: FourfoldProduct = .miniMelodic
    #elseif FOURFOLD_MINI_DRUMS
    static let current: FourfoldProduct = .miniDrums
    #else
    static let current: FourfoldProduct = .fourfold
    #endif

    var features: FourfoldFeatures { switch self { case .fourfold: return .fourfold; case .miniMelodic: return .miniMelodic; case .miniDrums: return .miniDrums } }
    /// The Minis have a page of their own at every size (§3.1); Fourfold never has it.
    var isMini: Bool { self != .fourfold }

    /// The name in a sentence, and in front of the app's MIDI ports (§1.3).
    var name: String { switch self { case .fourfold: return "Fourfold"; case .miniMelodic: return "Fourfold Mini Melodic"; case .miniDrums: return "Fourfold Mini Drums" } }
    /// The name under the icon (1.3), which the Files app gives the app's folder too: `CFBundleDisplayName`.
    var iconName: String { switch self { case .fourfold: return "Fourfold"; case .miniMelodic: return "Mini Melodic"; case .miniDrums: return "Mini Drums" } }
    /// §1.2 — the audio unit's subtype: the same four letters as the product's own `Info.plist`. FINAL, the Minis' too (Paul 2026-12-28): they can never change, and no two products share one.
    var audioUnitSubtype: String { switch self { case .fourfold: return "Frfd"; case .miniMelodic: return "Frfm"; case .miniDrums: return "Frfk" } }
    /// The first of the app's fixed CoreMIDI ids (+0…4 the sources, +10 Fourfold's destination): another app remembers a connection by them, and an iPad can run all three apps at once, so the ranges never touch.
    var midiUniqueIDBase: Int32 { switch self { case .fourfold: return 0x4652_4644; case .miniMelodic: return 0x4652_4D00; case .miniDrums: return 0x4652_4B00 } }   // "FRFD" · "FRM\0" · "FRK\0"
    /// §1.5: Fourfold's extension holds a second plug-in, the Controller. A Mini's holds one and has nothing for a Controller to find: its instances join no list and save no ID (FOURFOLD CONTROLLER §2).
    /// Out of every build since 2027-01-02 (Paul): see `fourfoldControllerShips`.
    var hasController: Bool { self == .fourfold && fourfoldControllerShips }
    /// The plug-in view's size when the host asks for one. The host has the last word (§1.5). The Minis': the width the first ferry is drawn at, and tall enough for the TALL strips with 4 to spare.
    var plugInSize: CGSize { self == .fourfold ? CGSize(width: 760, height: 480) : CGSize(width: 402, height: 712) }
    /// The lane tab shown first: POOL (Fourfold, OPENING VIEW); EUCLID, or KIT in Mini Drums (§6.5).
    var openingLaneTab: EuclideousPageTab { switch self { case .fourfold: return .pool; case .miniMelodic: return .rhythm; case .miniDrums: return .notes } }
}

// MARK: - §9.4 a document's mode

/// Is this a DRUM document? One DRUM lane is enough: the page names a session's mode after lane 1, but each lane plays its own. Its captured scenes don't count — see `fourfoldRevertSlot`.
func fourfoldDocumentIsDrum(_ d: PluginState) -> Bool { d.euclideousLinesResolved.contains { $0.laneModeResolved == .drum } }

/// …and one with lanes of both modes, which only Fourfold opens.
func fourfoldDocumentIsMixed(_ d: PluginState) -> Bool { fourfoldDocumentIsDrum(d) && !d.euclideousLinesResolved.allSatisfy { $0.laneModeResolved == .drum } }

/// Does this product open the document? The ONE question every road a document arrives by asks: a user preset, a host session, a host's stored preset, the app's own session file.
/// A session from before 2026-12-06 can hold lanes of both modes. No Mini opens one: each would have lanes it can't show.
func fourfoldOpens(_ d: PluginState, features: FourfoldFeatures = .current) -> Bool {
    if features.melodicMode && features.drumMode { return true }
    return features.drumMode ? d.euclideousLinesResolved.allSatisfy { $0.laneModeResolved == .drum } : !fourfoldDocumentIsDrum(d)
}

/// §8.3, §9.3: what a Mini changes in a document as it opens it — in memory: no undo step, and the file is as it was unless the user saves over it. Every road a document arrives by ends here, after the load normalisers (a locked
/// lane is already at its locked state by then). In Fourfold it does nothing. Everything else a Mini hides plays as saved and is saved back unchanged (§9.2). Returns whether anything changed; run again, nothing does.
@discardableResult func fourfoldTakeIn(_ d: inout PluginState, features: FourfoldFeatures = .current) -> Bool {
    var changed = false
    if !features.input, features.melodicMode {      // §8.1: every lane plays chord grid 1 and nothing else
        var ls = d.euclideousLinesResolved
        for i in ls.indices where ls[i].poolSrcMaskResolved != euclideousPoolSrcChords1 { ls[i].poolSrcMask = euclideousPoolSrcChords1; changed = true }
        if changed { d.euclideousLines = ls }
    }
    if !features.euclidFrom || !features.flipHits || !features.tilt {      // MINI MELODIC 2 §9.2: a lane that uses FROM, FLIP HITS or TILT is given the hits it plays as its own
        let ls = d.euclideousLinesResolved, folded = fourfoldFoldLanes(ls)
        if folded != ls { d.euclideousLines = folded; changed = true }
    }
    if !features.randomAndLock, d.euclideousLocksResolved.contains(where: { $0.isLocked }) {      // a lock would snap an edit back
        d.euclideousLocks = d.euclideousLocksResolved.map { EuclideousLaneLock(on: nil, grid: $0.grid, state: nil) }; changed = true
    }
    if !features.secondFill {      // MINI SPLIT §8.2: each lane has one fill. A bar lit only for fill 2 then has no fill, and a bar lit for both plays fill 1 every time
        var ls = d.euclideousLinesResolved, cleared = false
        for i in ls.indices where ls[i].fill2 != nil { ls[i].fill2 = nil; cleared = true }
        if cleared { d.euclideousLines = ls; changed = true }
    }
    if !features.scenes {
        if d.fourfoldSceneRevert != nil { d.fourfoldSceneRevert = nil; changed = true }      // …and so would REVERT
        if d.fourfoldSeqOn != nil { d.fourfoldSeqOn = nil; changed = true }                  // …and a sequence
    }
    return changed
}

// MARK: - MINI MELODIC 2 §9 the fold

/// What lane `lane` plays, as the engine builds it (`euclideousHitPatternInto` from `euclideousEffectiveEuclid`'s ingredients, exactly as `Router` hands them over): hand edits, or the Euclid hits and then TILT; OFFSET; FLIP.
/// With FROM the shape is the lane's at the end of its chain, every relative offset added. Before FILL and RESETS.
/// `exact`: every hit stands on a step's start; false only under a TILT the slider set (`tiltFine`), which plays between steps.
/// `runs`: the engine's own test for a lane it plays at all (HITS above 0, or FLIP on). A lane that runs with no hit of its own still sounds wherever something plays on its rests (a fill, the stack's GAP); one that doesn't run never does.
struct FourfoldLanePattern: Equatable { var steps: Int, cells: [Bool], exact: Bool, runs: Bool, rotate: Int, root: Int }
func fourfoldLanePattern(_ lines: [EuclidLine], _ lane: Int) -> FourfoldLanePattern {
    let L = lines[lane], eff = euclideousEffectiveEuclid(lines, lane), following = eff.root != lane, n = eff.steps
    var cells = [Bool](repeating: false, count: 16), micro = [Double](repeating: 0, count: 16)
    let runs = (following ? eff.pulses : L.pulses) > 0 || L.patternMissResolved
    if runs { euclideousHitPatternInto(pulses: eff.pulses, steps: n, rotate: eff.rotate, tilt: L.tiltResolved, fine: L.tiltIsFine, customHits: lines[eff.root].customHits, patternMiss: L.patternMissResolved, cells: &cells, micro: &micro) }
    return FourfoldLanePattern(steps: n, cells: Array(cells.prefix(n)), exact: !micro.prefix(n).contains { $0 != 0 }, runs: runs, rotate: ((eff.rotate % n) + n) % n, root: eff.root)
}

/// §9.2, §9.3 THE FOLD: each lane that uses FROM, FLIP HITS or TILT gets the hits it plays as its own, and those three are cleared on it: it sounds as it did, HITS counts what the strip shows and an edit changes that lane alone.
/// All four are worked out from the lanes as saved. STEPS is the one it plays and HITS the count. A plain Euclid pattern that gives those hits at some OFFSET is stored so (the lane's own OFFSET if that is one, otherwise the lowest);
/// otherwise the hits are hand edits, stored before OFFSET as a tap on the strip stores them. The requested HITS and OFFSET take the new values. A lane that uses none of the three is returned untouched. Pure; run again it changes nothing.
/// TWO KINDS OF LANE CAN'T BE STORED SO AND STILL SOUND THE SAME (reported, findings 1 and 8). Both keep what they play, and FROM alone is folded on them (the lane takes its source's shape as its own):
///  · a TILT set by the slider plays between steps, which hand edits can't hold: the lane keeps its TILT;
///  · a lane whose every hit FLIP takes away still runs, and sounds in its fills and its stack's GAPs; with HITS at 0 the engine wouldn't run it: the lane keeps its FLIP.
func fourfoldFoldLanes(_ lines: [EuclidLine]) -> [EuclidLine] {
    var out = lines
    for i in lines.indices where i < 4 {
        let L = lines[i], P = fourfoldLanePattern(lines, i), following = P.root != i, n = P.steps
        guard following || L.patternMissResolved || L.tiltResolved != 0 else { continue }
        let count = P.cells.filter { $0 }.count
        var l = L
        if !P.exact || (P.runs && count == 0) {
            guard following else { continue }                                                        // its own shape already
            l.pulses = max(0, min(n, lines[P.root].pulses)); l.rotate = P.rotate; l.customHits = lines[P.root].customHits
        } else {
            var probe = [Bool](repeating: false, count: 16), plain: Int? = nil
            for r in [P.rotate] + (0..<n).map({ (n - $0) % n }) {                                     // its own OFFSET, then from the lowest shown
                euclidPatternInto(&probe, pulses: count, steps: n, rotation: 0); euclidRotateBuffer(&probe, steps: n, rotation: r)
                if Array(probe.prefix(n)) == P.cells { plain = r; break }
            }
            if let r = plain { l.rotate = r; l.customHits = nil } else {
                var c = P.cells + [Bool](repeating: false, count: 16 - n)
                euclidRotateBuffer(&c, steps: n, rotation: -P.rotate)
                l.rotate = P.rotate; l.customHits = Array(c.prefix(n))
            }
            l.pulses = count; l.patternMiss = nil; l.tilt = nil; l.tiltFine = nil
        }
        l.steps = n; l.offsetFraction = lines[P.root].offsetFraction; l.euclidFrom = nil; l.euclidFromOffset = nil
        l.hitsRequested = l.pulses; l.offsetRequested = (n - l.rotate) % n
        out[i] = l
    }
    return out
}

/// §9.6: LET RING has no control in Mini Melodic, and while it is on it holds the stack's notes whatever GATE says. It plays as saved until the user changes something on that lane's GATE tab: that change turns it off, in the same
/// undo step. Every writer of the GATE tab ends with this. In Fourfold and Mini Drums it does nothing.
func fourfoldGateTabChanged(_ l: inout EuclidLine, features: FourfoldFeatures = .current) { if !features.letRing, l.notesRing != nil { l.notesRing = nil } }

/// A new session in this product: Fourfold's own; in Mini Melodic with every lane on chord grid 1 alone, in Mini Drums what the header's DRUM switch makes of it. `d` is `makeInit()` with the load normalisers run.
func fourfoldFitNewSession(_ d: inout PluginState, features: FourfoldFeatures = .current) {
    if !features.melodicMode { d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true) }
    fourfoldTakeIn(&d, features: features)      // §8.2
}

/// The scene a REVERT returns to, for the scene clock: the active one — except, in a product with one mode, a scene of the other (captured in Fourfold before the session's mode was turned), which would
/// bring that mode into the session by itself. nil ⇒ nothing reverts.
func fourfoldRevertSlot(active: Int?, scenes: FourfoldSceneBank, features: FourfoldFeatures = .current) -> Int? {
    guard let active, !(features.drumMode && features.melodicMode), let s = scenes[active] else { return active }
    return s.lines.allSatisfy { ($0.laneModeResolved == .drum) == features.drumMode } ? active : nil
}
