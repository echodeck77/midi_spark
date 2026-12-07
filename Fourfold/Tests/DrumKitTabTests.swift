import XCTest
import Foundation

/// DRUM KIT TAB ferry (2026-12-07) §7 tests 1–5 — the KIT's own template (kitTemplate), the KIT list of templates, loading,
/// separation from the main drum's template, and following both templates. Ferry text: Docs/ferry-drum-kit-tab.md.
final class DrumKitTabTests: XCTestCase {

    private let gm: [UInt8] = [36, 37, 38, 39, 42, 44, 46, 49]   // the lane's own default kit (GENERAL MIDI's ranks, ascending)

    private func drumLines(_ n: Int = 4) -> [EuclidLine] {
        (0..<n).map { _ in var l = EuclidLine(); l.laneMode = .drum; return l }
    }
    private func decode(_ json: String) throws -> EuclidLine {
        try JSONDecoder().decode(EuclidLine.self, from: Data(json.utf8))
    }

    // 1. Defaults: kitTemplate and drumTemplate ALL NOTES; each lane on its own default kit; an old session without kitTemplate takes drumTemplate.
    func testDefaults() throws {
        let L = drumLines()
        for i in 0..<4 {
            XCTAssertNil(L[i].drumKitTemplate)
            XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: i), "all")
            XCTAssertEqual(euclideousDrumEffectiveKitTemplate(L, lane: i), "all")
            XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: i), gm)
            XCTAssertEqual(euclideousDrumKitLabel(L, lane: i), "ALL NOTES")
        }
        XCTAssertNil(PluginState.makeInit().euclideousLinesResolved.first?.drumKitTemplate, "a new session")
        // §1.3: no kitTemplate key ⇒ the lane's drumTemplate
        XCTAssertEqual(try decode(#"{"drumTemplate":"tr909"}"#).drumKitTemplate, "tr909")
        XCTAssertNil(try decode(#"{}"#).drumKitTemplate)
        XCTAssertEqual(try decode(#"{"drumTemplate":"tr909","drumKitTemplate":"volca-beats"}"#).drumKitTemplate, "volca-beats", "a stored kitTemplate wins")
        // a lane written now round-trips exactly: wherever drumTemplate is set, kitTemplate is stored explicitly, so the copy never re-fires
        var M = drumLines()
        M = euclideousDrumChooseTemplate(M, lane: 0, id: "tr909")
        XCTAssertEqual(M[0].drumKitTemplate, "all")
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(M[0]))
        XCTAssertEqual(back, M[0])
        XCTAssertEqual(euclideousDrumEffectiveKitTemplate([back], lane: 0), "all", "the kit keeps ALL NOTES after a round trip")
    }

    // 2. The KIT list: templates in picker order, a device with more than eight notes as 1–8 and 9–16; DEBUG-only rows only with community.
    func testKitList() {
        let rel = euclideousDrumKitListItems(includeCommunity: false)
        let picker = euclideousDrumTemplateDropDownItems(includeCommunity: false)
        var seen: [String] = []
        for r in rel where seen.last != r.id { seen.append(r.id) }
        XCTAssertEqual(seen, picker.map { $0.id }, "the template picker's order")
        XCTAssertEqual(rel.prefix(2).map { $0.name }, ["ALL NOTES", "GENERAL MIDI"])
        // VOLCA BEATS has ten notes
        XCTAssertEqual(euclideousDrumKitDeviceNotes("volca-beats").count, 10)
        let vb = rel.filter { $0.id == "volca-beats" }
        XCTAssertEqual(vb.map { $0.name }, ["VOLCA BEATS 1–8", "VOLCA BEATS 9–16"])
        XCTAssertEqual(vb.map { $0.half }, [1, 2])
        for r in rel where euclideousDrumKitIsDevice(r.id) && euclideousDrumKitDeviceNotes(r.id).count <= 8 {
            XCTAssertEqual(r.name, euclideousDrumTemplateName(r.id), "eight or fewer notes: listed once, plain name")
        }
        let community = Set(euclideousKitTemplates.filter { $0.confidence == .community }.map { $0.id })
        XCTAssertTrue(rel.allSatisfy { !community.contains($0.id) }, "no DEBUG-only rows in release")
        XCTAssertTrue(euclideousDrumKitListItems(includeCommunity: true).contains { community.contains($0.id) })
        XCTAssertTrue(rel.allSatisfy { !$0.name.contains("GM") }, "GM is never written")
    }

    // 3. Loading: GENERAL MIDI loads the lane's default kit; a device its notes ascending; a short device repeats its last note;
    //    the value reads the template; one note edit reads CUSTOM and the kit still filters by kitTemplate.
    func testLoading() {
        var L = drumLines()
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "gm")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 0), gm)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 0), "GENERAL MIDI")
        L = euclideousDrumChooseKitTemplate(L, lane: 1, id: "volca-beats")
        let all = euclideousDrumKitDeviceNotes("volca-beats")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 1), Array(all.prefix(8)))
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 1), "VOLCA BEATS 1–8")
        L = euclideousDrumChooseKitTemplate(L, lane: 2, id: "volca-beats", half: 2)
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 2), [all[8], all[9], all[9], all[9], all[9], all[9], all[9], all[9]], "the next eight, last repeated")
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 2), "VOLCA BEATS 9–16")
        // a device with fewer than eight notes repeats its last
        if let short = euclideousKitTemplates.first(where: { euclideousDrumKitIsDevice($0.id) && euclideousDrumKitDeviceNotes($0.id).count < 8 }) {
            let n = euclideousDrumKitDeviceNotes(short.id)
            let k = euclideousDrumKitLoad(template: short.id, lane: 0)
            XCTAssertEqual(Array(k.prefix(n.count)), n)
            XCTAssertTrue(k.dropFirst(n.count).allSatisfy { $0 == n.last })
        }
        // synthetic six-note device, through the same rule
        for t in euclideousKitTemplates where euclideousDrumKitIsDevice(t.id) {
            let k = euclideousDrumKitLoad(template: t.id, lane: 0)
            XCTAssertEqual(k.count, 8); XCTAssertEqual(k, k.sorted(), "\(t.id) ascending")
        }
        // one note edit ⇒ CUSTOM, kitTemplate unchanged and still filtering
        L = euclideousDrumEditKitNote(L, lane: 1, slot: 0, note: 60)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 1), "CUSTOM")
        XCTAssertEqual(L[1].drumKitTemplate, "volca-beats")
        XCTAssertEqual(euclideousDrumEffectiveKitTemplate(L, lane: 1), "volca-beats")
        XCTAssertTrue(euclideousDrumNoteOffTemplate(60, set: euclideousDrumTemplateNotes(id: euclideousDrumEffectiveKitTemplate(L, lane: 1))))
    }

    // 4. Separation: drumTemplate filters only the main drum and never changes the kit; kitTemplate only the eight and never the main drum.
    func testSeparation() {
        var L = drumLines()
        L[0].drumNote = 40
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats")
        let kit = euclideousDrumEffectiveKit(L, lane: 0), kitLit = L[0].drumPoolLit
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "tr909")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 0), kit, "a DRUM template never changes the kit")
        XCTAssertEqual(L[0].drumPoolLit, kitLit)
        XCTAssertEqual(euclideousDrumEffectiveKitTemplate(L, lane: 0), "volca-beats", "nor the kit's template")
        XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: 0), "tr909")
        let main = L[0].drumNote, tpl = L[0].drumTemplate
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "gm")
        XCTAssertEqual(L[0].drumNote, main, "a KIT template never changes the main drum")
        XCTAssertEqual(L[0].drumTemplate, tpl, "nor its template")
        // each filters only its own: 75 (CLAVE) is on VOLCA BEATS, off TR-909
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats")
        let drumSet = euclideousDrumTemplateNotes(id: euclideousDrumEffectiveTemplate(L, lane: 0))
        let kitSet = euclideousDrumTemplateNotes(id: euclideousDrumEffectiveKitTemplate(L, lane: 0))
        XCTAssertTrue(euclideousDrumNoteOffTemplate(75, set: drumSet))
        XCTAssertFalse(euclideousDrumNoteOffTemplate(75, set: kitSet))
    }

    // 5. Following: an untouched lane follows the leader's drumTemplate, kitTemplate and kit, live; a choice in one drop-down stops only that one.
    func testFollowingBothTemplates() {
        var L = drumLines()
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "tr909")
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats")
        for i in 1..<4 {
            XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: i), "tr909")
            XCTAssertEqual(euclideousDrumEffectiveKitTemplate(L, lane: i), "volca-beats")
            XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: i), euclideousDrumEffectiveKit(L, lane: 0))
            XCTAssertEqual(euclideousDrumKitLabel(L, lane: i), "LANE 1")
        }
        // live
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "gm")
        XCTAssertEqual(euclideousDrumEffectiveKitTemplate(L, lane: 2), "gm")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 2), gm)
        // a DRUM template choice on lane 2 stops it following the template only
        L = euclideousDrumChooseTemplate(L, lane: 1, id: "hammerhead")
        XCTAssertNil(euclideousDrumTemplateSourceLane(L, lane: 1))
        XCTAssertEqual(euclideousDrumKitSourceLane(L, lane: 1), 0, "still follows the kit")
        XCTAssertEqual(euclideousDrumEffectiveKitTemplate(L, lane: 1), "gm")
        // a KIT choice on lane 3 stops it following the kit only
        L = euclideousDrumChooseKitTemplate(L, lane: 2, id: "volca-beats")
        XCTAssertNil(euclideousDrumKitSourceLane(L, lane: 2))
        XCTAssertEqual(euclideousDrumTemplateSourceLane(L, lane: 2), 0, "still follows the template")
        // LANE n: takes n's effective kit template with the notes, and keeps it if the link breaks
        L = euclideousDrumChooseKitLink(L, lane: 3, to: 2)
        XCTAssertEqual(L[3].drumKitTemplate, "volca-beats")
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 3), "LANE 3")
        var M = L; M[2].laneMode = .melodic
        M = euclideousDrumLinksSettled(old: L, new: M)
        XCTAssertNil(M[3].drumKitLink)
        XCTAssertEqual(euclideousDrumEffectiveKitTemplate(M, lane: 3), "volca-beats")
        XCTAssertEqual(euclideousDrumKitLabel(M, lane: 3), "CUSTOM")
    }
}
