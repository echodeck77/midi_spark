import XCTest
import Foundation

/// DRUM KIT ferry (2026-12-06) §7 tests 1–6 — the pure per-lane TEMPLATE / KIT model: following the first lane set up, LANE n links,
/// the built-in kits, and templates never moving a note.
final class DrumKitTests: XCTestCase {

    private let gm: [UInt8] = [36, 37, 38, 39, 42, 44, 46, 49]   // GENERAL MIDI's ranks, ascending (D2)

    private func drumLines(_ n: Int = 4) -> [EuclidLine] {
        (0..<n).map { _ in var l = EuclidLine(); l.laneMode = .drum; return l }
    }

    // 1. Defaults: each lane on its own default kit (GENERAL MIDI's ranks, ascending) and ALL NOTES (DRUM KIT TAB §1.2, was GENERAL MIDI); no leader.
    func testDefaults() throws {
        let L = drumLines()
        XCTAssertNil(euclideousDrumLeader(L))
        for i in 0..<4 {
            XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: i), "all")
            XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: i), gm)
            XCTAssertEqual(euclideousDrumTemplateLabel(L, lane: i), "ALL NOTES")
            XCTAssertEqual(euclideousDrumKitLabel(L, lane: i), "ALL NOTES")
            XCTAssertNil(euclideousDrumKitSourceLane(L, lane: i))
            XCTAssertNil(euclideousDrumTemplateSourceLane(L, lane: i))
        }
        // DRUM KIT TAB §5.2 (2026-12-07): the §1.4 load step is gone with the session template — an old session-wide value no longer
        // reaches the lanes (they stay at their own ALL NOTES); the field still decodes.
        var doc = PluginState.makeInit(); doc.euclideousLines = L; doc.euclideousDrumTemplate = "tr909"
        let M = try XCTUnwrap(try JSONDecoder().decode(PluginState.self, from: try JSONEncoder().encode(doc)).euclideousLines)
        XCTAssertTrue(M.allSatisfy { $0.drumTemplate == nil && $0.drumTemplateResolvedOwn == euclideousDrumTemplateAllNotes })
        // a pool stored before the ferry counts as set up (never silently replaced by a leader's kit)
        var old = EuclidLine(); old.drumPool = [1, 2, 3, 4, 5, 6, 7, 8]
        XCTAssertTrue(old.drumKitTouchedResolved)
    }

    // 2. Following: untouched lanes read the leader's notes and template live; the leader moves when it goes MELODIC.
    func testFollowing() {
        var L = drumLines()
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "tr909")
        L = euclideousDrumEditKitNote(L, lane: 0, slot: 0, note: 35)
        let lead = euclideousDrumEffectiveKit(L, lane: 0)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 0), "CUSTOM")
        XCTAssertEqual(euclideousDrumLeader(L), 0)
        for i in 1..<4 {
            XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: i), lead, "lane \(i + 1) follows lane 1's kit")
            XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: i), "tr909", "and its template")
            XCTAssertEqual(euclideousDrumKitLabel(L, lane: i), "LANE 1")
            XCTAssertEqual(euclideousDrumTemplateLabel(L, lane: i), "LANE 1")
        }
        // edit lane 1 again: the followers update (live, nothing copied)
        L = euclideousDrumEditKitNote(L, lane: 0, slot: 7, note: 51)
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 2)[7], 51)
        XCTAssertNil(L[2].drumPool, "a follower stores nothing")
        // set lane 3's kit: lanes 2 and 4 still follow lane 1
        L = euclideousDrumChooseKitTemplate(L, lane: 2, id: "gm")
        XCTAssertEqual(euclideousDrumKitSourceLane(L, lane: 1), 0)
        XCTAssertEqual(euclideousDrumKitSourceLane(L, lane: 3), 0)
        XCTAssertNil(euclideousDrumKitSourceLane(L, lane: 2))
        // lane 1 back to MELODIC: lane 3 leads
        L[0].laneMode = .melodic
        L = euclideousDrumLinksSettled(old: L, new: L)
        XCTAssertEqual(euclideousDrumLeader(L), 2)
        XCTAssertEqual(euclideousDrumKitSourceLane(L, lane: 1), 2)
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 3), euclideousDrumEffectiveKit(L, lane: 2))
        // MELODIC lanes never lead and never follow
        XCTAssertNil(euclideousDrumKitSourceLane(L, lane: 0))
    }

    // 3. Linking kits: LANE 3 is read live; a note edit copies, applies and goes CUSTOM in ONE write (one undo step = the funnel's one edit).
    func testLinkingKits() {
        var L = drumLines()
        L = euclideousDrumChooseKitTemplate(L, lane: 2, id: "tr909")
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats")   // lane 1 leads; lane 2 would follow it
        let beforeLink = L
        L = euclideousDrumChooseKitLink(L, lane: 1, to: 2)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 1), "LANE 3")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 1), euclideousDrumKitLoad(template: "tr909", lane: 2))
        L = euclideousDrumEditKitNote(L, lane: 2, slot: 0, note: 40)
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 1)[0], 40, "live")
        let linked = L
        L = euclideousDrumEditKitNote(L, lane: 1, slot: 3, note: 60)
        var expect = euclideousDrumEffectiveKit(linked, lane: 2); expect[3] = 60
        XCTAssertEqual(L[1].drumPool, expect)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 1), "CUSTOM")
        XCTAssertNil(L[1].drumKitLink)
        // undo = putting the previous lines back restores the link exactly
        XCTAssertEqual(euclideousDrumKitLabel(linked, lane: 1), "LANE 3")
        XCTAssertNotEqual(beforeLink[1], linked[1])
    }

    // 4. Linking templates: LANE 1 read live; when lane 1 links elsewhere or goes MELODIC, lane 2 keeps the last template as its own.
    func testLinkingTemplates() {
        var L = drumLines()
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "tr909")
        L = euclideousDrumChooseTemplate(L, lane: 2, id: "volca-beats")
        L = euclideousDrumChooseTemplateLink(L, lane: 1, to: 0)
        XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: 1), "tr909")
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "beathawk")
        XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: 1), "beathawk", "live")
        // lane 1 links elsewhere ⇒ lane 2 keeps "beathawk" as its own
        let A = euclideousDrumChooseTemplateLink(L, lane: 0, to: 2)
        XCTAssertNil(A[1].drumTemplateLink)
        XCTAssertEqual(A[1].drumTemplate, "beathawk")
        XCTAssertEqual(euclideousDrumEffectiveTemplate(A, lane: 1), "beathawk")
        // lane 1 goes MELODIC ⇒ the same
        var B = L; B[0].laneMode = .melodic
        B = euclideousDrumLinksSettled(old: L, new: B)
        XCTAssertNil(B[1].drumTemplateLink)
        XCTAssertEqual(B[1].drumTemplate, "beathawk")
    }

    // 5. Offers (Paul 2026-12-06): every other DRUM lane that isn't itself linked; picking one that isn't set up pins it first; no chain or loop.
    func testOffers() {
        var L = drumLines()
        XCTAssertEqual(euclideousDrumKitLinkOffers(L, lane: 0), [1, 2, 3], "every other drum lane, set up or not")
        XCTAssertEqual(euclideousDrumTemplateLinkOffers(L, lane: 2), [0, 1, 3])
        // picking an untouched lane pins it (its current kit + template become its own), then links
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "hammerhead")
        let before = euclideousDrumEffectiveKit(L, lane: 2)
        L = euclideousDrumChooseKitLink(L, lane: 0, to: 2)
        XCTAssertTrue(L[2].drumKitTouchedResolved)
        XCTAssertNil(L[2].drumKitLink)
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 2), before, "the pinned lane keeps exactly what it played")
        XCTAssertEqual(euclideousDrumKitSourceLane(L, lane: 0), 2)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 0), "LANE 3")
        // a linked lane is never offered, so no chain or loop can be built
        XCTAssertFalse(euclideousDrumKitLinkOffers(L, lane: 2).contains(0))
        XCTAssertEqual(euclideousDrumChooseKitLink(L, lane: 2, to: 0), L, "a refused link changes nothing")
        // exhaustive: from any sequence of two links, following a lane's source never revisits a lane
        for a in 0..<4 { for b in 0..<4 { for c in 0..<4 { for d in 0..<4 {
            var M = drumLines()
            M = euclideousDrumChooseKitLink(M, lane: a, to: b)
            M = euclideousDrumChooseKitLink(M, lane: c, to: d)
            for s in 0..<4 {
                var seen: Set<Int> = [s], cur = s
                while let n = euclideousDrumKitSourceLane(M, lane: cur) { XCTAssertFalse(seen.contains(n), "loop \(a)→\(b), \(c)→\(d)"); seen.insert(n); cur = n }
            }
        } } } }
        // a MELODIC lane is never offered
        var N = drumLines(); N[1].laneMode = .melodic
        XCTAssertEqual(euclideousDrumKitLinkOffers(N, lane: 0), [2, 3])
    }

    // RECENT (the TEMPLATE list keeps it): newest first, no repeats, at most 4. DRUM KIT TAB retired the KIT list's built-in kits (tests in DrumKitTabTests).
    func testRecentRows() {
        var r: [String] = []
        for id in ["a", "b", "c", "a", "d", "e"] { r = euclideousDrumRecentPushed(r, id) }
        XCTAssertEqual(r, ["e", "d", "a", "c"])
    }

    // 6b. Templates: a lane's template change never changes a note; off-template is judged per lane, and snapping is by direction.
    func testTemplatesNeverMoveANote() {
        var L = drumLines()
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "tr909")
        L = euclideousDrumChooseKitTemplate(L, lane: 1, id: "tr909")
        L = euclideousDrumChooseTemplate(L, lane: 1, id: "gm")   // lane 2 sets its own template, so it no longer follows lane 1's
        let before = (0..<4).map { euclideousDrumEffectiveKit(L, lane: $0) }
        let lit = L.map { $0.drumPoolLit }, main = L.map { $0.drumNote }
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "volca-beats")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 0), before[0], "no remap")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 1), before[1])
        XCTAssertEqual(L.map { $0.drumPoolLit }, lit, "§2.8 lit untouched")
        XCTAssertEqual(L.map { $0.drumNote }, main, "§2.8 main drum untouched")
        // per lane: 35 is off VOLCA BEATS for lane 1, but on GENERAL MIDI for lane 2 (lane 2 is set up, so it keeps its own template)
        let set0 = euclideousDrumTemplateNotes(id: euclideousDrumEffectiveTemplate(L, lane: 0))
        let set1 = euclideousDrumTemplateNotes(id: euclideousDrumEffectiveTemplate(L, lane: 1))
        XCTAssertTrue(euclideousDrumNoteOffTemplate(35, set: set0))
        XCTAssertFalse(euclideousDrumNoteOffTemplate(35, set: set1))
        XCTAssertEqual(euclideousDrumStepInSet(note: 35, up: true, set: set0), 36, "first move snaps up onto the template")
    }

    // 7. (DRUM KIT §3's card) — replaced by DRUM KIT TAB §3; its frames are tested in DrumKitTabCardTests.testCardFrames.

    // HEADER MODE (Paul 2026-12-06): the header's MELODIC | DRUM switch sets every lane; lane 1 decides what the session shows.
    func testSessionModeSwitch() {
        var mel = (0..<4).map { _ in EuclidLine() }
        XCTAssertFalse(euclideousSessionIsDrum(mel), "a new session is MELODIC")
        mel[1].riffOn = false; mel[2].notesOn = false
        let drum = euclideousSetSessionMode(mel, drum: true)
        XCTAssertTrue(euclideousSessionIsDrum(drum))
        XCTAssertEqual(drum.map { $0.laneModeResolved }, [.drum, .drum, .drum, .drum], "every lane switches")
        XCTAssertTrue(drum.allSatisfy { $0.riffOn != false && $0.notesOn != false }, "TO DRUM turns both play flags on (DRUM LANE STRIP §1.1)")
        XCTAssertEqual(euclideousSetSessionMode(drum, drum: true), drum, "already DRUM: unchanged")
        let back = euclideousSetSessionMode(drum, drum: false)
        XCTAssertFalse(euclideousSessionIsDrum(back))
        XCTAssertEqual(back.map { $0.laneModeResolved }, [.melodic, .melodic, .melodic, .melodic])
        XCTAssertTrue(back.allSatisfy { $0.riffOn != false && $0.notesOn != false }, "DRUM → MELODIC leaves the play flags")
        XCTAssertFalse(euclideousSessionIsDrum([]), "no lanes: MELODIC")
        // a kit link to a lane that goes MELODIC settles in the same edit (DRUM KIT §2.6) — here the whole session goes, so no DRUM lane is left to hold a link
        var linked = drumLines()
        linked = euclideousDrumChooseKitTemplate(linked, lane: 2, id: "gm")
        linked = euclideousDrumChooseKitLink(linked, lane: 1, to: 2)
        XCTAssertEqual(linked[1].drumKitLink, 2)
        let off = euclideousSetSessionMode(linked, drum: false)
        XCTAssertTrue(off.allSatisfy { $0.laneModeResolved == .melodic })
    }

    // 8. The TEMPLATE list: ALL NOTES, GENERAL MIDI, then devices in one alphabetical run, community rows only in DEBUG.
    func testTemplateList() {
        let rel = euclideousDrumTemplateDropDownItems(includeCommunity: false)
        XCTAssertEqual(rel.prefix(2).map { $0.name }, ["ALL NOTES", "GENERAL MIDI"])
        let dev = rel.dropFirst(2).map { $0.name }
        XCTAssertEqual(Array(dev), dev.sorted(), "one alphabetical run")
        XCTAssertFalse(dev.contains("GENERAL MIDI"))
        let dbg = euclideousDrumTemplateDropDownItems(includeCommunity: true)
        XCTAssertGreaterThanOrEqual(dbg.count, rel.count)
        let community = Set(euclideousKitTemplates.filter { $0.confidence == .community }.map { $0.id })
        XCTAssertTrue(rel.allSatisfy { !community.contains($0.id) }, "no community rows in release")
        XCTAssertEqual(Set(dbg.map { $0.id }).count, dbg.count, "no duplicates")
    }

    // 10. HARMONY: no drum control on the page or in its header button; nothing there reads or writes a drum template (a source tripwire).
    func testHarmonyHasNoDrumControls() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("UI/HarmonyPage.swift")
        let src = try String(contentsOf: url, encoding: .utf8)
        for word in ["drumTemplate", "onSetDrumTemplate", "drumsStrip", "drumBody", "drumPicker", "euclideousDrumTemplatePickerItems", "allDrum", "showDrumTemplate"] {
            XCTAssertFalse(src.contains(word), "HarmonyPage.swift still mentions \(word)")
        }
    }

    // 9. Unaffected: template / kit changes never touch drumPoolLit, drumNote, the STACK / RIFF settings or a MELODIC lane.
    func testTemplateAndKitChangesTouchNothingElse() {
        var L = drumLines()
        L[3].laneMode = .melodic; L[3].riffOctave = 1
        L[0].drumNote = 40; L[0].drumPoolLit = [true, false, true, false, false, false, false, false]; L[0].swapOn = true; L[0].drumRungLo = 2
        let before = L
        var M = euclideousDrumChooseTemplate(L, lane: 0, id: "beathawk")
        M = euclideousDrumChooseKitTemplate(M, lane: 0, id: "beathawk", half: 2)
        M = euclideousDrumChooseKitLink(M, lane: 1, to: 0)
        M = euclideousDrumEditKitNote(M, lane: 2, slot: 4, note: 70)
        M = euclideousDrumChooseTemplateLink(M, lane: 2, to: 0)
        for i in 0..<4 {
            var a = M[i], b = before[i]
            a.drumTemplate = nil; a.drumTemplateLink = nil; a.drumKitID = nil; a.drumKitLink = nil; a.drumKitTouched = nil; a.drumTemplateTouched = nil; a.drumPool = nil; a.drumKitTemplate = nil
            b.drumTemplate = nil; b.drumTemplateLink = nil; b.drumKitID = nil; b.drumKitLink = nil; b.drumKitTouched = nil; b.drumTemplateTouched = nil; b.drumPool = nil; b.drumKitTemplate = nil
            XCTAssertEqual(a, b, "lane \(i + 1): only the template / kit fields changed")
        }
        XCTAssertEqual(M[3], before[3], "the MELODIC lane is untouched")
    }

    // 6.x VoiceOver strings (§6.1 / §6.3).
    func testSpoken() {
        var L = drumLines()
        // DRUM KIT TAB §6.1
        XCTAssertEqual(euclideousDrumTemplateSpoken(L, lane: 0), "Drum template, ALL NOTES")
        XCTAssertEqual(euclideousDrumKitSpoken(L, lane: 0), "Kit template, ALL NOTES")
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats")
        XCTAssertEqual(euclideousDrumKitSpoken(L, lane: 0), "Kit template, " + euclideousDrumKitRowName(template: "volca-beats", half: 1))
        XCTAssertEqual(euclideousDrumKitSpoken(L, lane: 1), "Kit, lane 1")
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "volca-beats")
        XCTAssertEqual(euclideousDrumTemplateSpoken(L, lane: 1), "Drum template, " + euclideousDrumTemplateName("volca-beats") + ", following lane 1")
        L = euclideousDrumEditKitNote(L, lane: 0, slot: 0, note: 35)
        XCTAssertEqual(euclideousDrumKitSpoken(L, lane: 0), "Kit, custom")
    }
}
