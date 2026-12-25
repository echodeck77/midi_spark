//  FourfoldProduct.swift
//  FOURFOLD MINI MELODIC SEQUENCER 1 (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §1, §2 — which product this build is, what it offers, and what it opens. Foundation only; § numbers are the ferry's.
//
//  Two products are built from these sources: Fourfold (iPad) and Fourfold Mini Melodic Sequencer (iPhone). `FourfoldProduct.current` is the ONE value that says which is running. The Mini's targets define
//  `FOURFOLD_MINI` (project.yml), and that flag is read HERE and nowhere else; everything a product shows or leaves out reads the FEATURE SET made from it. The pure functions take the features as a
//  parameter that defaults to the running product's, so the macOS tests check both.
//
//  §2.3: THE SOUND ENGINE NEVER READS THIS FILE. Router, Kernel, SnapshotBuilder and the document's own code play and save every stored field in both products. What reads it: the page, the app, and the
//  audio unit's identity, preset list and loading (`FourfoldProductTests.testTheSoundEngineNeverReadsTheProduct`).

import Foundation

// MARK: - §2.1 the feature set

/// What a product offers. A feature that is off is HIDDEN, never deleted: a document that uses it still plays it and keeps it (§2.2, §2.3).
struct FourfoldFeatures: Equatable {
    var drumMode: Bool     // the MELODIC | DRUM switch, everything DRUM, the DRUM factory presets, HARMONY's drum template
    var mix: Bool          // the MIX tab and page
    var ratch: Bool        // the RATCH tabs
    var cc: Bool           // the CC tab
    var scenes: Bool       // the SCENES tab
    var reel: Bool         // the reel button and page

    static let fourfold = FourfoldFeatures(drumMode: true, mix: true, ratch: true, cc: true, scenes: true, reel: true)
    static let miniMelodic = FourfoldFeatures(drumMode: false, mix: false, ratch: false, cc: false, scenes: false, reel: false)
    /// The running product's.
    static let current = FourfoldProduct.current.features
}

// MARK: - §1 the product

enum FourfoldProduct: CaseIterable {
    case fourfold, miniMelodic

    #if FOURFOLD_MINI
    static let current: FourfoldProduct = .miniMelodic
    #else
    static let current: FourfoldProduct = .fourfold
    #endif

    var features: FourfoldFeatures { self == .fourfold ? .fourfold : .miniMelodic }

    /// The name in a sentence, on the home screen, and in front of the app's MIDI ports.
    var name: String { self == .fourfold ? "Fourfold" : "Fourfold Mini" }
    /// §1.3 — the audio unit's subtype: the same four letters as the product's own `Info.plist`. PROVISIONAL for the Mini until Paul confirms it: it can never change once released, and is never Fourfold's.
    var audioUnitSubtype: String { self == .fourfold ? "Frfd" : "Frfm" }
    /// The first of the app's fixed CoreMIDI ids (+0…4 the sources, +10 the destination): another app remembers a connection by them, and an iPad can run both apps at once, so the two ranges never touch.
    var midiUniqueIDBase: Int32 { self == .fourfold ? 0x4652_4644 : 0x4652_4D00 }   // "FRFD" · "FRM\0"
    /// §1.5: Fourfold's extension holds a second plug-in, the Controller. The Mini's holds one and has nothing for a Controller to find: its instances join no list and save no ID (FOURFOLD CONTROLLER §2).
    var hasController: Bool { self == .fourfold }
    /// The plug-in view's size when the host asks for one. The host has the last word (§1.4). The Mini's: the width the ferry is drawn at, and tall enough for the TALL strips with 4 to spare.
    var plugInSize: CGSize { self == .fourfold ? CGSize(width: 760, height: 480) : CGSize(width: 402, height: 712) }
}

// MARK: - §2.6 DRUM documents

/// Is this a DRUM document? One DRUM lane is enough: the page names a session's mode after lane 1, but each lane plays its own. Its captured scenes don't count — see `fourfoldRevertSlot`.
func fourfoldDocumentIsDrum(_ d: PluginState) -> Bool { d.euclideousLinesResolved.contains { $0.laneModeResolved == .drum } }

/// Does this product open the document? The ONE question every road a document arrives by asks: a user preset, a host session, a host's stored preset, the app's own session file.
func fourfoldOpens(_ d: PluginState, features: FourfoldFeatures = .current) -> Bool { features.drumMode || !fourfoldDocumentIsDrum(d) }

/// The scene a REVERT returns to, for the scene clock: the active one — except, in a product without DRUM, a scene that holds a DRUM lane (captured in Fourfold before the session was turned MELODIC), which would
/// bring DRUM into the session by itself. nil ⇒ nothing reverts.
func fourfoldRevertSlot(active: Int?, scenes: FourfoldSceneBank, features: FourfoldFeatures = .current) -> Int? {
    guard let active, !features.drumMode, let s = scenes[active] else { return active }
    return s.lines.contains { $0.laneModeResolved == .drum } ? nil : active
}
