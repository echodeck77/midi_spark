//  FourfoldProductTests.swift
//  FOURFOLD MINIS (ferry 2026-12-27, `Docs/ferry-minis.md`) §1, §2, §9 and tests 5 and 14: which product, what it offers, what it opens. The real audio unit's side of the same rules
//  (the round trip, the refusals, the identity it registers) is `Scripts/fourfold-harness/run.sh --mini`, run through all three products' builds.

import XCTest

final class FourfoldProductTests: XCTestCase {
    private var repo: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    private func text(_ path: String) throws -> String { try String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8) }
    private func preset(_ name: String) throws -> PluginState { try XCTUnwrap(EuclideousPresets.roster.first { $0.name == name }, name).make() }
    /// One top-level block of project.yml (a target or a template), as `AppIconTests` reads it.
    private func block(_ name: String) throws -> String {
        let lines = try text("project.yml").components(separatedBy: "\n")
        let start = try XCTUnwrap(lines.firstIndex(of: "  \(name):"), "no \(name) in project.yml")
        return lines[(start + 1)...].prefix { l in !(l.hasPrefix("  ") && !l.hasPrefix("   ") && !l.hasPrefix("  #") && l.contains(":")) && !(l.hasSuffix(":") && !l.hasPrefix(" ")) }.joined(separator: "\n")
    }

    // MARK: §2.1 the feature set (test 3)

    /// §2.4: everything on in Fourfold; of the list in 2.4 nothing on in a Mini, which has one mode.
    func testFourfoldHasEveryFeatureAndAMiniOneMode() {
        // MINI MELODIC 2 §1.1: six more, which Mini Melodic alone turns off (Mini Drums keeps them), and the page with the grid bar, which it alone has
        // GRIDS OVER THE LANES (Paul 2026-12-30): a lane's tab shows its grid over the lanes: both Minis, never Fourfold
        // MINI SPLIT (ferry 2026-12-31) §1.1: the second fill, which only Fourfold has, and the split, which only Mini Melodic has (and with it no grids over the lanes: Mini Drums alone keeps those)
        let second = ["chordsTab", "tilt", "euclidFrom", "flipHits", "letRing", "partRowsOnTabs"], page = "gridBar", overs = "gridsOverLanes", fill2 = "secondFill", split = "split", resets = "resets", fill = "fill"      // (the last two: Paul, no RESETS in either Mini (2026-12-31, 2027-01-01), and FILL in Mini Drums alone of the two)
        for f in Mirror(reflecting: FourfoldProduct.fourfold.features).children { XCTAssertEqual(f.value as? Bool, f.label != page && f.label != overs && f.label != split, f.label ?? "") }
        for (p, mode) in [(FourfoldProduct.miniMelodic, "melodicMode"), (.miniDrums, "drumMode")] {
            for f in Mirror(reflecting: p.features).children {
                let label = f.label ?? "", on = label == mode || (p == .miniDrums && (second.contains(label) || label == fill)) || label == page || label == split
                XCTAssertEqual(f.value as? Bool, on, "\(p): \(label)")
            }
        }
        XCTAssertEqual(Mirror(reflecting: FourfoldFeatures.fourfold).children.map { $0.label }, ["melodicMode", "drumMode", "mix", "alt", "ratch", "cc", "scenes", "reel", "harmony", "input", "randomAndLock"] + second + [page, overs, fill2, split, resets, fill])
        XCTAssertEqual(FourfoldProduct.current, .fourfold, "this target defines no product flag")
        XCTAssertEqual(FourfoldFeatures.current, .fourfold)
        XCTAssertEqual(FourfoldProduct.allCases.map { $0.isMini }, [false, true, true])
    }

    /// §2.1: "read in one place".
    func testTheProductFlagIsReadInOnePlace() throws {
        var readers: [String] = []
        for folder in ["Fourfold/Engine", "Fourfold/UI", "Fourfold/Shared", "Fourfold/App", "Fourfold/AU", "Fourfold/Controller"] {
            for f in try FileManager.default.contentsOfDirectory(atPath: repo.appendingPathComponent(folder).path).sorted() where f.hasSuffix(".swift") {
                let code = try text(folder + "/" + f).components(separatedBy: "\n").filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
                if code.contains(where: { $0.contains("FOURFOLD_MINI") }) { readers.append(f) }
            }
        }
        XCTAssertEqual(readers, ["FourfoldProduct.swift"])
    }

    /// §1.6: "The render code never reads it" — a document sounds the same in every product because nothing that makes sound asks which one is running.
    func testTheSoundEngineNeverReadsTheProduct() throws {
        // Every engine file, so that a new one can't slip by: these ask, for the page, the presets or a document's opening, and no other does.
        let ask: Set<String> = ["FourfoldProduct", "FourfoldAudioUnit", "UnreadableState", "EuclideousPresetsExtended", "PhoneLayout", "LaneViewStrip", "ScenesPanelLayout", "LaneStripTidy", "FillTabV2", "KitCardRows", "PlayAsRowsUI", "PolyRiffEdit", "Derivations"]
        var found = Set<String>()
        for f in try FileManager.default.contentsOfDirectory(atPath: repo.appendingPathComponent("Fourfold/Engine").path) where f.hasSuffix(".swift") {
            let s = try text("Fourfold/Engine/\(f)"); if s.contains("FourfoldProduct") || s.contains("FourfoldFeatures") { found.insert(String(f.dropLast(6))) }
        }
        XCTAssertEqual(found, ask)
        // Derivations.swift holds the engine's sums and the page's in one file: there the product may only be a page function's default, or the page's own question.
        let page = ["func euclideousRiffPanelLayout(", "static func visible(fxAvailable:", "func euclideousRiffTabLayout(", "func euclideousDrumKitCardLayout(", "func euclideousVelGatePanelLayout(", "func euclideousVelTabV2Layout(", "func euclideousGateModeLayout("]      // (the last two: MINI SPLIT §4.5, an open lane's VEL and GATE)
        for l in try text("Fourfold/Engine/Derivations.swift").components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where l.contains("FourfoldProduct") || l.contains("FourfoldFeatures") {
            XCTAssertTrue(page.contains { l.hasPrefix($0) }, l)
        }
    }

    /// §2.2, §2.3: Mini Melodic's five lane tabs and Mini Drums' seven, in Fourfold's order, whatever the build's own flags say.
    func testTheMinisLaneTabs() {
        func words(_ drum: Bool, _ f: FourfoldFeatures) -> [String] { euclideousLaneStripOrder(answerVisible: false, drum: drum, mixVisible: true, drumAltVisible: true, features: f).map { $0.label(drum: drum) } }
        XCTAssertEqual(words(false, .miniMelodic), ["EUCLID", "RIFF", "STACK", "VELOCITY", "GATE"], "no RESETS and no FILL (Paul 2026-12-31)")
        XCTAssertEqual(words(true, .miniDrums), ["POOL", "EUCLID", "KIT", "VELOCITY", "GATE", "FILL"])
        XCTAssertEqual(words(false, .fourfold), ["POOL", "EUCLID", "RIFF", "STACK", "VELOCITY", "GATE", "RESETS", "FILL", "ALT", "MIX"]); XCTAssertTrue(words(true, .fourfold).contains("RATCH"), "Fourfold's are as built")
        // §6.5: the first lane tab shown is one the product has
        for p in FourfoldProduct.allCases { XCTAssertTrue(euclideousLaneStripOrder(drum: !p.features.melodicMode, features: p.features).contains(p.openingLaneTab)) }
        XCTAssertEqual(FourfoldProduct.miniMelodic.openingLaneTab.label, "EUCLID"); XCTAssertEqual(FourfoldProduct.miniDrums.openingLaneTab.label(drum: true), "KIT"); XCTAssertEqual(FourfoldProduct.fourfold.openingLaneTab, .pool)
    }

    /// §2.1: of the lower-right panel's tabs a Mini has OUT, and a remembered RATCH, CC or SCENES opens OUT.
    func testTheMinisPanelTabs() {
        for f in [FourfoldFeatures.miniMelodic, .miniDrums] {
            XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: true, seqVisible: true, ratch: true, features: f), [.out])
            for t in EuclideousSeqTab.allCases where t != .riffs { XCTAssertEqual(euclideousShownSeqTab(t, before: .cc, scenes: true, seqEnabled: true, features: f), .out, "\(t)") }
        }
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true), [.out, .ratch, .cc, .scenes], "Fourfold's are as built")
    }

    // MARK: §9.5 the factory presets

    func testAMiniListsPresetsOfItsModeAlone() {
        let all = EuclideousPresets.listed(.fourfold), melodic = EuclideousPresets.listed(.miniMelodic), drums = EuclideousPresets.listed(.miniDrums)
        XCTAssertEqual(all.map { $0.name }, EuclideousPresets.roster.map { $0.name })
        XCTAssertGreaterThanOrEqual(melodic.count, 8); XCTAssertGreaterThanOrEqual(drums.count, 8)
        for p in melodic { XCTAssertTrue(fourfoldOpens(p.make(), features: .miniMelodic), p.name) }
        for p in drums { XCTAssertTrue(fourfoldOpens(p.make(), features: .miniDrums), p.name) }
        XCTAssertTrue(Set(melodic.map { $0.name }).isDisjoint(with: drums.map { $0.name }))
        for n in EuclideousPresets.notInAMini { XCTAssertTrue(all.contains { $0.name == n }, "\(n) is no preset"); XCTAssertFalse((melodic + drums).contains { $0.name == n }, n) }
        for n in EuclideousPresets.onResets { XCTAssertTrue(all.contains { $0.name == n } && !(melodic + drums).contains { $0.name == n }, n) }
        for n in EuclideousPresets.onFill { XCTAssertTrue(all.contains { $0.name == n } && !melodic.contains { $0.name == n }, n) }; XCTAssertEqual(melodic.count, 21); XCTAssertEqual(drums.count, 10)
        for (i, p) in all.enumerated() { XCTAssertEqual(EuclideousPresets.number(of: p.name), i, "a host's number names the same preset in every product") }
    }

    /// Paul 2026-12-28, "Remove presets with unreachable controls": what a listed preset is built on can be changed in the Mini that lists it.
    func testAListedPresetUsesNothingAMiniCantReach() {
        for f in [FourfoldFeatures.miniMelodic, .miniDrums] { for p in EuclideousPresets.listed(f) {
            let d = p.make(), lanes = d.euclideousLinesResolved
            if f.melodicMode {
                let g = d.euclideousChordSetsResolved[0], n = g.chordsStepsResolved
                XCTAssertTrue(g.chordsDegreesResolved16().prefix(n).allSatisfy { (0...7).contains($0) }, "\(p.name): a borrowed chord"); XCTAssertTrue(g.chordsColoursResolved16().prefix(n).allSatisfy { $0 == 0 }, "\(p.name): a coloured chord")
                XCTAssertNotEqual(g.chordsVoicing, .add9, p.name); XCTAssertEqual(d.euclideousKeyTypeResolved.intervals.count, 7, "\(p.name): a scale the key panel hasn't got")
            }
            for l in lanes {
                XCTAssertTrue(l.midiMode == nil || l.midiMode == .add, "\(p.name): MIDI IN"); XCTAssertEqual(l.chordDelayResolved, 0, "\(p.name): the canon"); XCTAssertNotEqual(l.riffOnRestResolved, .tie, "\(p.name): held rests")
                if !f.fill { XCTAssertFalse(l.fillOnResolved && l.fillBarsResolved.contains(true), "\(p.name): FILL") }
                if !f.resets { XCTAssertFalse(l.restartRhythmOnResolved || l.restartMelodyOnResolved, "\(p.name): RESETS") }
                XCTAssertTrue(l.altRiff == nil && l.altNotes == nil, "\(p.name): ALT")
            }
            XCTAssertTrue((d.euclideousOutputMutes ?? EuclideousOutputMutes()).asArray.allSatisfy { $0 == EuclideousOutputMute() }, "\(p.name): painted mutes")
        } }
    }

    // MARK: §9.4 a document of the other mode (test 14's pure half)

    func testOneDrumLaneMakesADrumDocument() throws {
        XCTAssertFalse(fourfoldDocumentIsDrum(PluginState.makeInit()))
        var bare = PluginState.makeInit(); bare.euclideousLines = nil
        XCTAssertFalse(fourfoldDocumentIsDrum(bare), "a document that names no lanes opens on MELODIC ones")
        for lane in 0..<4 {
            var d = PluginState.makeInit(), ls = d.euclideousLinesResolved
            ls[lane].laneMode = .drum; d.euclideousLines = ls
            XCTAssertTrue(fourfoldDocumentIsDrum(d), "lane \(lane + 1)")
            XCTAssertFalse(fourfoldOpens(d, features: .miniMelodic)); XCTAssertTrue(fourfoldOpens(d, features: .fourfold)); XCTAssertFalse(fourfoldOpens(d, features: .miniDrums), "one DRUM lane of four")
        }
        var kit = PluginState.makeInit(), ls = kit.euclideousLinesResolved
        ls[2].laneMode = nil; ls[2].kitOn = true; kit.euclideousLines = ls
        XCTAssertTrue(fourfoldDocumentIsDrum(kit), "an old session's KIT lane opens as DRUM")
        XCTAssertFalse(fourfoldOpens(PluginState.makeInit(), features: .miniDrums), "a MELODIC session")
    }
    /// A new session is the product's own mode, and Fourfold's is what it always was.
    func testANewSessionIsTheProductsMode() {
        for f in [FourfoldFeatures.fourfold, .miniMelodic, .miniDrums] {
            var d = PluginState.makeInit(); fourfoldFitNewSession(&d, features: f)
            XCTAssertTrue(fourfoldOpens(d, features: f)); XCTAssertEqual(fourfoldDocumentIsDrum(d), !f.melodicMode); if f == .fourfold { XCTAssertEqual(d, PluginState.makeInit()) }
            if !f.input { XCTAssertFalse(fourfoldTakeIn(&d, features: f), "§8.2: it opens as any document does") }
        }
    }

    /// The page names the session's mode after lane 1 and reads DRUM lanes from it; the refusal must cover every document the page would show anything of DRUM for.
    func testWhatThePageCallsDrumIsRefused() {
        for p in EuclideousPresets.roster { let d = p.make(); if euclideousSessionIsDrum(d.euclideousLinesResolved) { XCTAssertFalse(fourfoldOpens(d, features: .miniMelodic), p.name) } else { XCTAssertFalse(fourfoldOpens(d, features: .miniDrums), p.name) } }
    }

    // MARK: §8.3, §9.3 what a Mini changes as a document opens (tests 3 and 6, the pure half)

    func testEveryLaneOnChordGridOne() {
        let one = euclideousPoolSrcChords1
        for masks in [[UInt8(1), 1, 1, 1], [4, 4, 4, 4], [8, 8, 8, 8], [16, 16, 16, 16], [1, 4, 8, 16], [17, 13, 10, 15], [0, 0, 0, 0], [one, one, one, one]] {
            var d = PluginState.makeInit(), ls = d.euclideousLinesResolved
            for i in 0..<4 { ls[i].poolSrcMask = masks[i] }; d.euclideousLines = ls
            let was = d
            XCTAssertFalse(fourfoldTakeIn(&d, features: .fourfold)); XCTAssertEqual(d, was, "Fourfold changes nothing")
            XCTAssertEqual(fourfoldTakeIn(&d, features: .miniMelodic), masks != [one, one, one, one], "\(masks)")
            XCTAssertEqual(d.euclideousLinesResolved.map { $0.poolSrcMaskResolved }, [one, one, one, one])
            XCTAssertFalse(fourfoldTakeIn(&d, features: .miniMelodic), "run again it changes nothing")
            // …and nothing but the sources
            var back = d.euclideousLinesResolved; for i in 0..<4 { back[i].poolSrcMask = masks[i] }; d.euclideousLines = back; XCTAssertEqual(d, was)
            var drums = was; XCTAssertFalse(fourfoldTakeIn(&drums, features: .miniDrums)); XCTAssertEqual(drums, was)
        }
    }
    func testNothingHiddenBites() throws {
        for f in [FourfoldFeatures.miniMelodic, .miniDrums] {
            var d = try preset(f.melodicMode ? "STACK ROLES" : "DRUM LIMBS"); fourfoldTakeIn(&d, features: f)
            let plain = d, ls = d.euclideousLinesResolved
            d.euclideousLocks = (0..<4).map { $0 % 2 == 0 ? .locking(ls[$0], grid: .bars4) : EuclideousLaneLock() }; d.fourfoldSceneRevert = 1; d.fourfoldSeqOn = true
            let was = d
            XCTAssertFalse(fourfoldTakeIn(&d, features: .fourfold)); XCTAssertEqual(d, was)
            XCTAssertTrue(fourfoldTakeIn(&d, features: f))
            XCTAssertFalse(d.euclideousLocksResolved.contains { $0.isLocked }); XCTAssertEqual(d.euclideousLocksResolved[0].grid, .bars4, "the grid a lock had is kept, as unlocking keeps it")
            XCTAssertNil(d.fourfoldSceneRevert); XCTAssertNil(d.fourfoldSeqOn)
            d.euclideousLocks = plain.euclideousLocks; XCTAssertEqual(d, plain, "and nothing else")
        }
    }
    /// §9.2: MIX, ALT, RATCH, CC, painted mutes and coloured chords are the document's: no preset loses any of them.
    func testWhatPlaysOnIsKept() {
        for p in EuclideousPresets.roster {
            var was = p.make(); was.euclideousLines = was.euclideousLinesResolved
            let f: FourfoldFeatures = fourfoldDocumentIsDrum(was) ? .miniDrums : .miniMelodic; var d = was
            fourfoldTakeIn(&d, features: f)
            var a = d.euclideousLinesResolved; let b = was.euclideousLinesResolved
            for i in 0..<4 {
                a[i].poolSrcMask = b[i].poolSrcMask
                // MINI MELODIC 2 §9.2: …and the rhythm of a lane that used FROM, FLIP HITS or TILT, which Mini Melodic stores as the lane's own hits (`MiniMelodic2FoldTests`)
                a[i].steps = b[i].steps; a[i].pulses = b[i].pulses; a[i].rotate = b[i].rotate; a[i].customHits = b[i].customHits; a[i].offsetFraction = b[i].offsetFraction; a[i].hitsRequested = b[i].hitsRequested; a[i].offsetRequested = b[i].offsetRequested
                a[i].euclidFrom = b[i].euclidFrom; a[i].euclidFromOffset = b[i].euclidFromOffset; a[i].patternMiss = b[i].patternMiss; a[i].tilt = b[i].tilt; a[i].tiltFine = b[i].tiltFine
            }
            d.euclideousLines = a
            XCTAssertEqual(d, was, p.name)
        }
    }

    func testADrumSceneNeverRevertsIntoTheMini() throws {
        var bank = FourfoldSceneBank()
        bank[1] = FourfoldSceneFields(document: try preset("DRUM LIMBS")); bank[2] = FourfoldSceneFields(document: try preset("STACK STRUM"))
        XCTAssertNil(fourfoldRevertSlot(active: 1, scenes: bank, features: .miniMelodic))
        XCTAssertEqual(fourfoldRevertSlot(active: 2, scenes: bank, features: .miniMelodic), 2, "a MELODIC scene reverts as in Fourfold")
        XCTAssertEqual(fourfoldRevertSlot(active: 1, scenes: bank, features: .miniDrums), 1); XCTAssertNil(fourfoldRevertSlot(active: 2, scenes: bank, features: .miniDrums), "nor a MELODIC one into Mini Drums")
        for i in [nil, 1, 2, 5] { XCTAssertEqual(fourfoldRevertSlot(active: i, scenes: bank, features: .fourfold), i) }
        XCTAssertNil(fourfoldRevertSlot(active: nil, scenes: bank, features: .miniMelodic))
    }

    /// Paul 2026-12-28.
    func testTheWordsForADrumSession() {
        func notice(_ d: UnreadableStateNotice.Drum, held: Bool, _ mode: String, mixed: Bool = false) -> UnreadableStateNotice { UnreadableStateNotice(heldInPlace: held, copied: held, copyIsInFiles: false, drum: d, otherMode: mode, mixed: mixed) }
        let held = notice(.session, held: true, "DRUM"), preset = notice(.preset, held: false, "DRUM")
        XCTAssertEqual(held.heading, "This session could not be opened"); XCTAssertEqual(preset.heading, "This preset could not be opened")
        XCTAssertEqual(held.message, "This is a DRUM session. Open it in Fourfold or Fourfold Mini Drums. The original is kept until you change something.")
        XCTAssertEqual(notice(.session, held: false, "DRUM").message, "This is a DRUM session. Open it in Fourfold or Fourfold Mini Drums.", "nothing is promised that isn't so")
        XCTAssertEqual(notice(.session, held: true, "MELODIC").message, "This is a MELODIC session. Open it in Fourfold or Fourfold Mini Melodic. The original is kept until you change something.")
        XCTAssertEqual(preset.message, "This is a DRUM preset. Open it in Fourfold or Fourfold Mini Drums.")
        for m in ["DRUM", "MELODIC"] { XCTAssertEqual(notice(.session, held: true, m, mixed: true).message, "This session has DRUM and MELODIC lanes. Open it in Fourfold. The original is kept until you change something.") }
        var d = PluginState.makeInit(), ls = d.euclideousLinesResolved; XCTAssertFalse(fourfoldDocumentIsMixed(d))
        for i in 0..<4 { ls[i].laneMode = .drum; d.euclideousLines = ls; XCTAssertEqual(fourfoldDocumentIsMixed(d), i < 3) }
        // Fourfold's own notice, word for word as it was
        let was = UnreadableStateNotice(heldInPlace: true, copied: true, copyIsInFiles: true)
        XCTAssertEqual(was.heading, UnreadableStateNotice.title)
        XCTAssertEqual(was.message, "It was saved by a newer version of Fourfold, or its data is damaged. Nothing has been lost: the saved session stays as it is until you change something here. A copy is in the Files app, in Fourfold’s “Unreadable sessions” folder.")
        XCTAssertEqual(UnreadableStateNotice(heldInPlace: false, copied: false, copyIsInFiles: false, product: "Fourfold Mini Drums").message,
                       "It was saved by a newer version of Fourfold Mini Drums, or its data is damaged. If a newer version saved it, update Fourfold Mini Drums and open it again.")
    }

    // MARK: §1 the identity

    func testEachProductsIdentityIsItsOwn() throws {
        let full = FourfoldProduct.fourfold, plist: [(FourfoldProduct, String, String)] = [(.miniMelodic, "Fourfold/MiniAU/Info.plist", "Paul Barrett: Fourfold Mini Melodic"), (.miniDrums, "Fourfold/MiniDrumsAU/Info.plist", "Paul Barrett: Fourfold Mini Drums")]
        XCTAssertEqual(FourfoldProduct.allCases.map { $0.audioUnitSubtype }, ["Frfd", "Frfm", "Frfk"]); XCTAssertEqual(FourfoldProduct.allCases.map { $0.name }, ["Fourfold", "Fourfold Mini Melodic", "Fourfold Mini Drums"])
        func components(_ path: String) throws -> [[String: Any]] {
            let p = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: repo.appendingPathComponent(path)), format: nil) as? [String: Any])
            return try XCTUnwrap(((p["NSExtension"] as? [String: Any])?["NSExtensionAttributes"] as? [String: Any])?["AudioComponents"] as? [[String: Any]])
        }
        let fourfolds = try components("Fourfold/AU/Info.plist"), a = try XCTUnwrap(fourfolds.first)
        XCTAssertEqual(a["subtype"] as? String, full.audioUnitSubtype); XCTAssertEqual(a["name"] as? String, "Paul Barrett: Fourfold Euclidean Sequencer"); XCTAssertEqual(full.hasController, fourfoldControllerShips); XCTAssertEqual(fourfolds.count, fourfoldControllerShips ? 2 : 1, "the plist and the switch agree (Scripts/controller-switch.sh)")
        for (mini, path, name) in plist {
            let its = try components(path), b = try XCTUnwrap(its.first)
            XCTAssertEqual(its.count, 1, "§1.5: one plug-in, no Controller entry"); XCTAssertFalse(mini.hasController, "…and none of its instances joins a list for one")
            XCTAssertEqual(b["subtype"] as? String, mini.audioUnitSubtype); XCTAssertEqual(b["type"] as? String, "aumi"); XCTAssertEqual(b["manufacturer"] as? String, a["manufacturer"] as? String); XCTAssertEqual(b["name"] as? String, name)
            XCTAssertFalse(fourfolds.contains { $0["subtype"] as? String == mini.audioUnitSubtype }, "nor the Controller's")
        }
        // an iPad can run all three apps: no two ports may share an id
        let ids = FourfoldProduct.allCases.flatMap { p in (0...10).map { p.midiUniqueIDBase + $0 } }
        XCTAssertEqual(Set(ids).count, ids.count); XCTAssertEqual(full.midiUniqueIDBase, 0x4652_4644, "Fourfold's ids never move"); XCTAssertEqual(full.plugInSize, CGSize(width: 760, height: 480))
    }

    func testTheMinisTargets() throws {
        let shared = try block("FourfoldMiniEngine")
        XCTAssertTrue(shared.contains("TARGETED_DEVICE_FAMILY: \"1,2\""), "§1.4: iPhone and iPad"); XCTAssertFalse(shared.contains("SWIFT_ACTIVE_COMPILATION_CONDITIONS"), "each target sets its product's flag")
        for (name, id, icon, flag) in [("FourfoldMini", "com.paulbarrett.FourfoldMini", "Mini Melodic", "FOURFOLD_MINI_MELODIC"), ("FourfoldMiniDrums", "com.paulbarrett.FourfoldMiniDrums", "Mini Drums", "FOURFOLD_MINI_DRUMS")] {
            let app = try block(name), au = try block(name + "AU")
            XCTAssertTrue(app.contains("PRODUCT_BUNDLE_IDENTIFIER: \(id)\n") && au.contains("PRODUCT_BUNDLE_IDENTIFIER: \(id).AU\n")); XCTAssertTrue(app.contains("CFBundleDisplayName: \"\(icon)\"")); XCTAssertTrue(FourfoldProduct.allCases.contains { $0.iconName == icon })
            for t in [app, au] { XCTAssertTrue(t.contains("\"$(inherited) FOURFOLD \(flag)\"") && t.contains("deploymentTarget: \"15.0\"") && t.contains("ASSETCATALOG_COMPILER_APPICON_NAME: MiniAppIcon")) }
            XCTAssertFalse(au.contains("\n    info:"), "the extension's Info.plist stays hand-maintained"); XCTAssertTrue(app.contains("- target: \(name)AU\n"))
            // §1.4: upright and both sides on iPhone, every way up on iPad
            let ways = app.components(separatedBy: "UISupportedInterfaceOrientations~ipad:"); XCTAssertEqual(ways.count, 2)
            func has(_ s: String) -> [Bool] { ["UIInterfaceOrientationPortrait\n", "LandscapeLeft", "LandscapeRight", "UpsideDown"].map { s.contains($0) } }
            XCTAssertEqual(has(ways[0]), [true, true, true, false]); XCTAssertEqual(has(ways[1]), [true, true, true, true])
        }
        for f in ["Fourfold/MiniApp/MiniAssets.xcassets/MiniAppIcon.appiconset", "Fourfold/MiniAU/MiniAUAssets.xcassets/MiniAppIcon.appiconset"] {
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: repo.appendingPathComponent(f + "/Contents.json"))) as? [String: Any])
            let images = try XCTUnwrap(json["images"] as? [[String: Any]]); XCTAssertFalse(images.isEmpty)
            for i in images { let n = try XCTUnwrap(i["filename"] as? String); XCTAssertTrue(FileManager.default.fileExists(atPath: repo.appendingPathComponent(f + "/" + n).path), n) }
        }
    }

    /// The rule above all others: Fourfold's own targets are what they were — no flag, its own version, still the first build number in the file (`bump-build.sh` raises that one).
    func testFourfoldsTargetsAreUntouched() throws {
        let shared = try block("FourfoldEngine"), app = try block("Fourfold"), au = try block("FourfoldAU")
        for t in [shared, app, au] { XCTAssertFalse(t.components(separatedBy: "\n").contains { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") && $0.lowercased().contains("mini") }, "no setting of Fourfold's names the Mini") }
        XCTAssertTrue(shared.contains("SWIFT_ACTIVE_COMPILATION_CONDITIONS: \"$(inherited) FOURFOLD\"") && shared.contains("TARGETED_DEVICE_FAMILY: \"2\""))
        XCTAssertTrue(app.contains("PRODUCT_BUNDLE_IDENTIFIER: com.paulbarrett.Fourfold\n") && au.contains("PRODUCT_BUNDLE_IDENTIFIER: com.paulbarrett.Fourfold.AU\n"))
        let yml = try text("project.yml")
        XCTAssertLessThan(try XCTUnwrap(yml.range(of: "  FourfoldEngine:")).lowerBound, try XCTUnwrap(yml.range(of: "  FourfoldMiniEngine:")).lowerBound)
    }
}
