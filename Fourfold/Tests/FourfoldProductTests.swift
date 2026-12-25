//  FourfoldProductTests.swift
//  FOURFOLD MINI MELODIC SEQUENCER 1 (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §1, §2 and §9 tests 3 and 11: which product, what it offers, what it opens. The real audio unit's side of the same rules
//  (the round trip, the refusals, the identity it registers) is `Scripts/fourfold-harness/run.sh --mini`, run through both products' builds.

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

    func testFourfoldHasEveryFeatureAndTheMiniNone() {
        for f in Mirror(reflecting: FourfoldProduct.fourfold.features).children { XCTAssertEqual(f.value as? Bool, true, f.label ?? "") }
        for f in Mirror(reflecting: FourfoldProduct.miniMelodic.features).children { XCTAssertEqual(f.value as? Bool, false, f.label ?? "") }
        XCTAssertEqual(Mirror(reflecting: FourfoldFeatures.fourfold).children.map { $0.label }, ["drumMode", "mix", "ratch", "cc", "scenes", "reel"], "§2.1's six")
        XCTAssertEqual(FourfoldProduct.current, .fourfold, "this target defines no product flag")
        XCTAssertEqual(FourfoldFeatures.current, .fourfold)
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

    /// §2.3: "The engine doesn't read the feature set" — a MELODIC document sounds the same in both products because nothing that makes sound asks which one is running.
    func testTheSoundEngineNeverReadsTheProduct() throws {
        for f in ["Router", "Kernel", "SnapshotBuilder", "Snapshot", "SnapshotStore", "Emission", "Models", "FourfoldCompose", "PolyRiff", "CanonHistory", "OutputMute", "EuclideousLock", "RestartSchedule", "RestartUnits", "PlayAsRows",
                  "FillRegion", "DrumRiff", "DrumKitPhrase", "SessionTape", "ReelLooper", "FourfoldScenes", "FourfoldSeq", "FourfoldParam", "PresetStore", "MidiFile"] {
            let s = try text("Fourfold/Engine/\(f).swift")
            XCTAssertFalse(s.contains("FourfoldProduct") || s.contains("FourfoldFeatures"), "\(f).swift asks which product is running")
        }
    }

    /// §2.2 and §6.4: nine lane tabs, in Fourfold's order, whatever the build's own flags say.
    func testTheMinisLaneTabs() {
        let mini = euclideousLaneStripOrder(features: .miniMelodic)
        XCTAssertEqual(mini.map { $0.label }, ["POOL", "EUCLID", "RIFF", "STACK", "VELOCITY", "GATE", "RESETS", "FILL", "ALT"])
        XCTAssertEqual(mini, euclideousLaneStripOrder(), "Fourfold's MELODIC strip")
        XCTAssertEqual(euclideousLaneStripOrder(mixVisible: true, features: .miniMelodic), mini, "MIX stays out even in a build that shows its tab")
        XCTAssertFalse(euclideousLaneStripOrder(drum: true, features: .miniMelodic).contains(.ratch))
        XCTAssertTrue(euclideousLaneStripOrder(mixVisible: true).contains(.mix) && euclideousLaneStripOrder(drum: true).contains(.ratch), "Fourfold's are as built")
    }

    /// §2.2: of the lower-right panel's tabs the Mini has OUT, and a remembered RATCH, CC or SCENES opens OUT.
    func testTheMinisPanelTabs() {
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: true, seqVisible: true, ratch: true, features: .miniMelodic), [.out])
        for t in EuclideousSeqTab.allCases where t != .riffs { XCTAssertEqual(euclideousShownSeqTab(t, before: .cc, scenes: true, seqEnabled: true, features: .miniMelodic), .out, "\(t)") }
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true), [.out, .ratch, .cc, .scenes], "Fourfold's are as built")
    }

    // MARK: §2.5 the factory presets

    func testTheMiniListsTheMelodicPresetsUnderFourfoldsNumbers() {
        let all = EuclideousPresets.listed(.fourfold), mini = EuclideousPresets.listed(.miniMelodic)
        XCTAssertEqual(all.map { $0.name }, EuclideousPresets.roster.map { $0.name })
        XCTAssertEqual(mini.count, 50)
        for (i, p) in mini.enumerated() { XCTAssertEqual(p.name, all[i].name, "number \(i) names the same preset in both products"); XCTAssertFalse(fourfoldDocumentIsDrum(p.make()), p.name) }
        for p in all.dropFirst(mini.count) { XCTAssertTrue(fourfoldDocumentIsDrum(p.make()), "\(p.name) is left out, so it must be DRUM") }
    }

    // MARK: §2.6 DRUM documents (test 11's pure half)

    func testOneDrumLaneMakesADrumDocument() throws {
        XCTAssertFalse(fourfoldDocumentIsDrum(PluginState.makeInit()))
        var bare = PluginState.makeInit(); bare.euclideousLines = nil
        XCTAssertFalse(fourfoldDocumentIsDrum(bare), "a document that names no lanes opens on MELODIC ones")
        for lane in 0..<4 {
            var d = PluginState.makeInit(), ls = d.euclideousLinesResolved
            ls[lane].laneMode = .drum; d.euclideousLines = ls
            XCTAssertTrue(fourfoldDocumentIsDrum(d), "lane \(lane + 1)")
            XCTAssertFalse(fourfoldOpens(d, features: .miniMelodic)); XCTAssertTrue(fourfoldOpens(d, features: .fourfold))
        }
        var kit = PluginState.makeInit(), ls = kit.euclideousLinesResolved
        ls[2].laneMode = nil; ls[2].kitOn = true; kit.euclideousLines = ls
        XCTAssertTrue(fourfoldDocumentIsDrum(kit), "an old session's KIT lane opens as DRUM")
        for p in EuclideousPresets.listed(.miniMelodic) { XCTAssertTrue(fourfoldOpens(p.make(), features: .miniMelodic), p.name) }
    }

    /// The page names the session's mode after lane 1 and reads DRUM lanes from it; the refusal must cover every document the page would show anything of DRUM for.
    func testWhatThePageCallsDrumIsRefused() {
        for p in EuclideousPresets.roster { let d = p.make(); if euclideousSessionIsDrum(d.euclideousLinesResolved) { XCTAssertFalse(fourfoldOpens(d, features: .miniMelodic), p.name) } }
    }

    func testADrumSceneNeverRevertsIntoTheMini() throws {
        var bank = FourfoldSceneBank()
        bank[1] = FourfoldSceneFields(document: try preset("DRUM LIMBS")); bank[2] = FourfoldSceneFields(document: try preset("STACK STRUM"))
        XCTAssertNil(fourfoldRevertSlot(active: 1, scenes: bank, features: .miniMelodic))
        XCTAssertEqual(fourfoldRevertSlot(active: 2, scenes: bank, features: .miniMelodic), 2, "a MELODIC scene reverts as in Fourfold")
        for i in [nil, 1, 2, 5] { XCTAssertEqual(fourfoldRevertSlot(active: i, scenes: bank, features: .fourfold), i) }
        XCTAssertNil(fourfoldRevertSlot(active: nil, scenes: bank, features: .miniMelodic))
    }

    func testTheWordsForADrumSession() {
        let held = UnreadableStateNotice(heldInPlace: true, copied: true, copyIsInFiles: false, drum: .session)
        XCTAssertEqual(held.heading, "This session could not be opened")
        XCTAssertEqual(held.message, "This session uses DRUM, which is in Fourfold. The original is kept until you change something.")
        XCTAssertEqual(UnreadableStateNotice(heldInPlace: false, copied: true, copyIsInFiles: false, drum: .session).message, "This session uses DRUM, which is in Fourfold.", "nothing is promised that isn't so")
        let preset = UnreadableStateNotice(heldInPlace: false, copied: false, copyIsInFiles: false, drum: .preset)
        XCTAssertEqual(preset.heading, "This preset could not be opened"); XCTAssertEqual(preset.message, "This preset uses DRUM, which is in Fourfold.")
        // Fourfold's own notice, word for word as it was
        let was = UnreadableStateNotice(heldInPlace: true, copied: true, copyIsInFiles: true)
        XCTAssertEqual(was.heading, UnreadableStateNotice.title)
        XCTAssertEqual(was.message, "It was saved by a newer version of Fourfold, or its data is damaged. Nothing has been lost: the saved session stays as it is until you change something here. A copy is in the Files app, in Fourfold’s “Unreadable sessions” folder.")
        XCTAssertEqual(UnreadableStateNotice(heldInPlace: false, copied: false, copyIsInFiles: false, product: "Fourfold Mini").message,
                       "It was saved by a newer version of Fourfold Mini, or its data is damaged. If a newer version saved it, update Fourfold Mini and open it again.")
    }

    // MARK: §1 the identity

    func testTheMinisIdentityIsItsOwn() throws {
        let mini = FourfoldProduct.miniMelodic, full = FourfoldProduct.fourfold
        XCTAssertEqual(mini.audioUnitSubtype, "Frfm"); XCTAssertEqual(full.audioUnitSubtype, "Frfd"); XCTAssertEqual(mini.name, "Fourfold Mini"); XCTAssertEqual(full.name, "Fourfold")
        func components(_ path: String) throws -> [[String: Any]] {
            let p = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: repo.appendingPathComponent(path)), format: nil) as? [String: Any])
            return try XCTUnwrap(((p["NSExtension"] as? [String: Any])?["NSExtensionAttributes"] as? [String: Any])?["AudioComponents"] as? [[String: Any]])
        }
        let fourfolds = try components("Fourfold/AU/Info.plist"), minis = try components("Fourfold/MiniAU/Info.plist"), a = try XCTUnwrap(fourfolds.first), b = try XCTUnwrap(minis.first)
        XCTAssertEqual(minis.count, 1, "§1.5: one plug-in, no Controller entry"); XCTAssertFalse(mini.hasController, "…and none of its instances joins a list for one"); XCTAssertTrue(full.hasController); XCTAssertEqual(fourfolds.count, 2)
        XCTAssertEqual(a["subtype"] as? String, full.audioUnitSubtype); XCTAssertEqual(b["subtype"] as? String, mini.audioUnitSubtype)
        XCTAssertEqual(b["type"] as? String, "aumi"); XCTAssertEqual(b["manufacturer"] as? String, a["manufacturer"] as? String)
        XCTAssertEqual(a["name"] as? String, "Paul Barrett: Fourfold Euclidean Sequencer"); XCTAssertEqual(b["name"] as? String, "Paul Barrett: Fourfold Mini Melodic Sequencer")
        XCTAssertFalse((full.midiUniqueIDBase...(full.midiUniqueIDBase + 10)).overlaps(mini.midiUniqueIDBase...(mini.midiUniqueIDBase + 10)), "an iPad can run both apps: no two ports may share an id")
        XCTAssertEqual(full.midiUniqueIDBase, 0x4652_4644, "Fourfold's ids never move"); XCTAssertEqual(full.plugInSize, CGSize(width: 760, height: 480))
    }

    func testTheMinisTargets() throws {
        let app = try block("FourfoldMini"), au = try block("FourfoldMiniAU"), shared = try block("FourfoldMiniEngine")
        XCTAssertTrue(app.contains("PRODUCT_BUNDLE_IDENTIFIER: com.paulbarrett.FourfoldMini\n")); XCTAssertTrue(au.contains("PRODUCT_BUNDLE_IDENTIFIER: com.paulbarrett.FourfoldMini.AU\n"))
        XCTAssertTrue(app.contains("CFBundleDisplayName: \"Fourfold Mini\""))
        XCTAssertTrue(shared.contains("TARGETED_DEVICE_FAMILY: \"1\"") && shared.contains("FOURFOLD FOURFOLD_MINI\"")); XCTAssertTrue(app.contains("deploymentTarget: \"15.0\"") && au.contains("deploymentTarget: \"15.0\""))
        for t in [app, au] { XCTAssertTrue(t.contains("ASSETCATALOG_COMPILER_APPICON_NAME: MiniAppIcon")) }
        XCTAssertTrue(app.contains("UISupportedInterfaceOrientations:") && app.contains("UIInterfaceOrientationPortrait") && !app.contains("Landscape") && !app.contains("UpsideDown"), "§1.4: portrait only")
        XCTAssertFalse(au.contains("\n    info:"), "the extension's Info.plist stays hand-maintained")
        for f in ["Fourfold/MiniApp/MiniAssets.xcassets/MiniAppIcon.appiconset", "Fourfold/MiniAU/MiniAUAssets.xcassets/MiniAppIcon.appiconset"] {
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: repo.appendingPathComponent(f + "/Contents.json"))) as? [String: Any])
            for i in try XCTUnwrap(json["images"] as? [[String: Any]]) { let n = try XCTUnwrap(i["filename"] as? String); XCTAssertTrue(FileManager.default.fileExists(atPath: repo.appendingPathComponent(f + "/" + n).path), n) }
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
