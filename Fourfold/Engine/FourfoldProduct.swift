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

    static let fourfold = FourfoldFeatures(melodicMode: true, drumMode: true, mix: true, alt: true, ratch: true, cc: true, scenes: true, reel: true, harmony: true, input: true, randomAndLock: true)
    static let miniMelodic = FourfoldFeatures(melodicMode: true, drumMode: false, mix: false, alt: false, ratch: false, cc: false, scenes: false, reel: false, harmony: false, input: false, randomAndLock: false)
    static let miniDrums = FourfoldFeatures(melodicMode: false, drumMode: true, mix: false, alt: false, ratch: false, cc: false, scenes: false, reel: false, harmony: false, input: false, randomAndLock: false)
    /// The running product's.
    static let current = FourfoldProduct.current.features
    /// §9.4: the mode a Mini hasn't got, as the header's switch writes it: DRUM in Mini Melodic, MELODIC in Mini Drums.
    var otherMode: String { melodicMode ? "DRUM" : "MELODIC" }
}

// MARK: - §1 the product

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
    var hasController: Bool { self == .fourfold }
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
    if !features.randomAndLock, d.euclideousLocksResolved.contains(where: { $0.isLocked }) {      // a lock would snap an edit back
        d.euclideousLocks = d.euclideousLocksResolved.map { EuclideousLaneLock(on: nil, grid: $0.grid, state: nil) }; changed = true
    }
    if !features.scenes {
        if d.fourfoldSceneRevert != nil { d.fourfoldSceneRevert = nil; changed = true }      // …and so would REVERT
        if d.fourfoldSeqOn != nil { d.fourfoldSeqOn = nil; changed = true }                  // …and a sequence
    }
    return changed
}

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
