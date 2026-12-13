//  KitTemplatesTests.swift — KIT TEMPLATES ferry (2026-11-25): the static table invariants (§7.1) + GM equivalence (§7.2).

import XCTest

final class KitTemplatesTests: XCTestCase {

    // §7.1 — every template: 8 ranks, notes 0–127, names ≤6 upper, each rank note in `keys` with the same name, unique ids.
    func testTableInvariants() {
        var ids = Set<String>()
        for t in euclideousKitTemplates {
            XCTAssertTrue(ids.insert(t.id).inserted, "duplicate id \(t.id)")
            XCTAssertEqual(t.ranks.count, 8, "\(t.id) needs 8 ranks")
            for r in t.ranks {
                XCTAssertTrue(r.note <= 127, "\(t.id) note \(r.note) out of range")
                XCTAssertLessThanOrEqual(r.name.count, 6, "\(t.id) name '\(r.name)' > 6 chars")
                XCTAssertEqual(r.name, r.name.uppercased(), "\(t.id) name '\(r.name)' not uppercase")
                // the rank note appears in keys with the SAME name (§1.4)
                let kn = t.keyName(r.note)
                XCTAssertEqual(kn, r.name, "\(t.id) rank note \(r.note) (\(r.name)) absent/mismatched in keys (\(kn ?? "nil"))")
            }
            for k in t.keys { XCTAssertLessThanOrEqual(k.name.count, 6, "\(t.id) key '\(k.name)' > 6"); XCTAssertEqual(k.name, k.name.uppercased()) }
        }
    }

    // §7.2 — GM's ranks equal the kit ferry's default kit exactly.
    func testGMEqualsDefaultKit() {
        let gm = euclideousKitTemplate(id: "gm")
        XCTAssertEqual(gm.notes, euclideousKitDefaultNotes)
        XCTAssertEqual(gm.names, euclideousKitNamesResolved(nil, notes: euclideousKitDefaultNotes))
        XCTAssertEqual(euclideousKitTemplate(id: nil).id, "gm")       // §1.1 nil ⇒ gm
        XCTAssertEqual(euclideousKitTemplate(id: "nope").id, "gm")    // unknown ⇒ gm
    }

    // QUALITY PASS (2026-11-26): ABLETON + MICROTONIC removed (not on iOS); the verified iOS apps now show in release; only
    // the unverified ones (AR-909, GADGET, SP-404MKII) stay DEBUG-only.
    func testCommunityFilter() {
        let ids = euclideousKitTemplates.map { $0.id }
        XCTAssertFalse(ids.contains("ableton"), "Ableton (not an iOS app) removed")
        XCTAssertFalse(ids.contains("microtonic"), "Microtonic (desktop only) removed")
        let release = Set(euclideousKitTemplatesForPicker(includeCommunity: false).map { $0.id })
        for v in ["ruismaker", "ruismaker-fm", "egdr808", "egpulse", "hammerhead", "ielectribe", "mv08", "beathawk", "fac-drumkit", "gr16", "koala", "digistix", "va-drum-sm", "va-drum2"] {
            XCTAssertTrue(release.contains(v), "\(v) should be release-visible after verification")
        }
        let dev = Set(euclideousKitTemplatesForPicker(includeCommunity: true).map { $0.id })
        // HIDDEN ROWS SHOWN (Paul 2026-12-12): the four with a plausible source now show in release
        for v in ["ar909", "gadget-gladstone", "gadget-tokyo", "circuit"] { XCTAssertTrue(release.contains(v), "\(v) shows in release") }
        for c in ["gadget", "sp404mk2", "axon2", "beatmaker3", "vatanator"] {   // the placeholders and the doubtful three stay DEBUG-only
            XCTAssertFalse(release.contains(c), "\(c) stays community/hidden in release")
            XCTAssertTrue(dev.contains(c), "\(c) still shows in a DEBUG build")
        }
        // HARDWARE unchanged by the pass — all verified, SP-404MKII still community.
        let relHw = release.filter { ["tr8s", "mpc-classic", "tr06", "volca-beats"].contains($0) }
        XCTAssertEqual(relHw.count, 4)
    }

    // DRUM TEMPLATE ON HARMONY (2026-12-04) — the session template as a note filter + the GENERAL MIDI label.
    func testDrumTemplateFilter() {
        XCTAssertNil(euclideousDrumTemplateNotes(id: nil), "nil ⇒ ALL NOTES (no filter)")
        XCTAssertNil(euclideousDrumTemplateNotes(id: "all"))
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "ielectribe"), [36, 38, 39, 40, 41, 42, 46, 49], "ascending, from keys")
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "gadget-tokyo"), [36, 37, 38, 39])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "gadget-gladstone"), [36, 37, 38, 39, 40, 41, 42, 43, 44, 45], "all 10 keys incl. CRASH/RIDE")
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "gm"), (UInt8(35)...UInt8(81)).map { $0 }, "GM = its whole key table")
        // picker items: ALL NOTES first, GENERAL MIDI second; community gated
        let rel = euclideousDrumTemplatePickerItems(includeCommunity: false)
        XCTAssertEqual(rel.first?.id, "all"); XCTAssertEqual(rel.first?.name, "ALL NOTES")
        XCTAssertEqual(rel[1].id, "gm"); XCTAssertEqual(rel[1].name, "GENERAL MIDI", "GM is written GENERAL MIDI in full")
        XCTAssertTrue(rel.contains { $0.id == "gadget-tokyo" }, "GADGET TOKYO shows in release (2026-12-12)")
        XCTAssertFalse(rel.contains { $0.id == "gadget" }, "community hidden in release")
        XCTAssertTrue(euclideousDrumTemplatePickerItems(includeCommunity: true).contains { $0.id == "gadget" })
    }
    // off-template snap/step through a template set (IELECTRIBE = {36,38,39,40,41,42,46,49}).
    func testDrumTemplateSnapAndStep() {
        let set = euclideousDrumTemplateNotes(id: "ielectribe")!
        // the ferry's example: off-template 37 snaps by direction
        XCTAssertEqual(euclideousSnapInDirection(note: 37, set: set, up: true), 38)
        XCTAssertEqual(euclideousSnapInDirection(note: 37, set: set, up: false), 36)
        // scrub: off-template 37, one step up ⇒ 38; one down ⇒ 36 (startY−y = ±12)
        XCTAssertEqual(euclideousDrumScrubNote(startNote: 37, startY: 100, y: 88, set: set), 38)
        XCTAssertEqual(euclideousDrumScrubNote(startNote: 37, startY: 100, y: 112, set: set), 36)
        XCTAssertEqual(euclideousDrumScrubNote(startNote: 37, startY: 100, y: 100, set: set), 37, "no drag ⇒ the off-template note stays put")
        // scrub in-set: 36 (idx 0) up two members ⇒ 39
        XCTAssertEqual(euclideousDrumScrubNote(startNote: 36, startY: 100, y: 76, set: set), 39)
        // clamp at the ends
        XCTAssertEqual(euclideousDrumScrubNote(startNote: 49, startY: 100, y: 40, set: set), 49)
        // chevron step
        XCTAssertEqual(euclideousDrumStepInSet(note: 38, up: true, set: set), 39)
        XCTAssertEqual(euclideousDrumStepInSet(note: 38, up: false, set: set), 36)
        XCTAssertEqual(euclideousDrumStepInSet(note: 37, up: true, set: set), 38, "off-template chevron snaps in direction")
        // ALL NOTES (nil) ⇒ free ±1, byte-identical to the old scrub
        XCTAssertEqual(euclideousDrumScrubNote(startNote: 60, startY: 100, y: 88, set: nil),
                       euclideousDrumScrubNote(startNote: 60, startY: 100, y: 88))
        XCTAssertEqual(euclideousDrumStepInSet(note: 60, up: true, set: nil), 61)
        XCTAssertTrue(euclideousDrumNoteOffTemplate(37, set: set)); XCTAssertFalse(euclideousDrumNoteOffTemplate(38, set: set))
        XCTAssertFalse(euclideousDrumNoteOffTemplate(37, set: nil), "ALL NOTES ⇒ nothing off-template")
    }
    func testDrumTemplateRoundTrips() throws {
        var st = PluginState.makeInit()
        XCTAssertNil(st.euclideousDrumTemplate, "DRUM KIT TAB §5: nothing reads the session template; it only decodes and round-trips")
        st.euclideousDrumTemplate = "ielectribe"
        let back = try JSONDecoder().decode(PluginState.self, from: try JSONEncoder().encode(st))
        XCTAssertEqual(back.euclideousDrumTemplate, "ielectribe")
    }

    // §7.5 — shared maps: TR-8 and TR-909 have identical ranks; TR-1000's key 47 is NOT in its keys (so the UI shows the GM name).
    func testSharedMaps() {
        XCTAssertEqual(euclideousKitTemplate(id: "tr8").notes, euclideousKitTemplate(id: "tr909").notes)
        XCTAssertEqual(euclideousKitTemplate(id: "tr8").names, euclideousKitTemplate(id: "tr909").names)
        XCTAssertEqual(euclideousKitTemplate(id: "tr8s").notes, euclideousKitTemplate(id: "tr09").notes)
        XCTAssertNil(euclideousKitTemplate(id: "tr1000").keyName(47), "TR-1000 drops key 47 ⇒ it reads its GM name")
        XCTAssertEqual(euclideousKitTemplate(id: "tr8").keyName(47), "MT")   // TR-8 keeps 47 MT
        // §7.5 (Ruismaker names, role order): key 49 KICK, 50 is not Ruismaker's (GM fallback), rank note set
        XCTAssertEqual(euclideousKitTemplate(id: "ruismaker").keyName(49), "KICK")
        XCTAssertNil(euclideousKitTemplate(id: "ruismaker").keyName(50))   // 50 not in its keys ⇒ GM (H TOM)
    }

    // DRUM TEMPLATES v2 (2026-12-05): new rows, shared maps, and release/DEBUG visibility.
    func testTemplatesV2() {
        let all = Set(euclideousKitTemplates.map { $0.id })
        // shared maps give identical note sets (acceptance)
        XCTAssertEqual(euclideousKitTemplate(id: "egdr909").notes, euclideousKitTemplate(id: "egdr808").notes)
        XCTAssertEqual(euclideousKitTemplate(id: "egdr909").names, euclideousKitTemplate(id: "egdr808").names)
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "egdr909"), euclideousDrumTemplateNotes(id: "egdr808"))
        XCTAssertEqual(euclideousKitTemplate(id: "tr08").notes, euclideousKitTemplate(id: "tr8").notes)   // TR-08 = tr map
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "tr08"), euclideousDrumTemplateNotes(id: "tr8"))

        // filter sets = exactly the ferry's listed notes (ascending)
        XCTAssertEqual(euclideousKitTemplate(id: "ruismaker-gm").id, "gm", "RUISMAKER GM removed (Paul 2026-12-06): a stored id falls back to GENERAL MIDI")
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "ruismaker-noir"), [24, 48, 60, 72, 84, 96, 108, 120])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "seekbeats"), [48, 49, 50, 51, 52, 53, 54, 55])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "funkbox"), [36, 37, 38, 39, 42, 43, 46, 48])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "dm1-dm2"), [36, 37, 38, 39, 42, 43, 46, 56])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "boom808"), [36, 37, 42, 50, 51, 52, 57, 58])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "boom909"), [36, 37, 42, 50, 51, 52, 67, 68])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "patterning2"), [60, 62, 64, 65, 67, 69, 71, 72])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "ispark"), [60, 61, 62, 63, 64, 65, 66, 68])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "elastic-drums"), [36, 37, 38, 39, 40, 41], "6 voices only; 42/43 left out")
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "drumbrute"), [36, 38, 39, 40, 42, 43, 45, 47])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "axon2"), [36, 37, 38, 39, 40, 41, 42, 43])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "beatmaker3"), [0, 1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "vatanator"), [48, 51, 54, 57, 60, 63, 66, 69])
        XCTAssertEqual(euclideousDrumTemplateNotes(id: "circuit"), [60, 62, 64, 65, 67, 69, 71, 82])

        // release vs DEBUG-only
        let release = Set(euclideousKitTemplatesForPicker(includeCommunity: false).map { $0.id })
        for r in ["ruismaker-noir", "seekbeats", "funkbox", "dm1-dm2", "boom808", "boom909",
                  "patterning2", "ispark", "elastic-drums", "egdr909", "tr08", "drumbrute"] {
            XCTAssertTrue(all.contains(r), "\(r) added"); XCTAssertTrue(release.contains(r), "\(r) is release-visible")
        }
        XCTAssertTrue(release.contains("circuit"), "CIRCUIT shows in release (HIDDEN ROWS SHOWN, Paul 2026-12-12)")
        for d in ["axon2", "beatmaker3", "vatanator"] {
            XCTAssertTrue(all.contains(d), "\(d) added")
            XCTAssertFalse(release.contains(d), "\(d) stays DEBUG-only")
            XCTAssertTrue(euclideousKitTemplatesForPicker(includeCommunity: true).contains { $0.id == d })
        }
    }
}
