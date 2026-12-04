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
        for c in ["ar909", "gadget", "gadget-gladstone", "gadget-tokyo", "sp404mk2"] {   // IELECTRIBE is release (official spec); the two GADGET maps are community/DEBUG-only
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
        XCTAssertFalse(rel.contains { $0.id == "gadget-tokyo" }, "community hidden in release")
        XCTAssertTrue(euclideousDrumTemplatePickerItems(includeCommunity: true).contains { $0.id == "gadget-tokyo" })
    }
    func testDrumTemplateRoundTrips() throws {
        var st = PluginState.makeInit()
        XCTAssertEqual(st.euclideousDrumTemplateResolved, "all", "a new session ⇒ ALL NOTES")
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
}
