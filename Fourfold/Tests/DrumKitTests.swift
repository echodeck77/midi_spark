import XCTest
import Foundation

/// DRUM KIT ferry (2026-12-06) §7 tests 1–6 — the pure per-lane TEMPLATE / KIT model: following the first lane set up, LANE n links,
/// the built-in kits, and templates never moving a note.
final class DrumKitTests: XCTestCase {

    private let gm: [UInt8] = [36, 37, 38, 39, 42, 44, 46, 49]   // GENERAL MIDI's ranks, ascending (D2)

    private func drumLines(_ n: Int = 4) -> [EuclidLine] {
        (0..<n).map { _ in var l = EuclidLine(); l.laneMode = .drum; return l }
    }

    // 1. Defaults: each lane on its template's own kit (ascending, D2) and GENERAL MIDI (D1); no leader.
    func testDefaults() {
        let L = drumLines()
        XCTAssertNil(euclideousDrumLeader(L))
        for i in 0..<4 {
            XCTAssertEqual(euclideousDrumEffectiveTemplate(L, lane: i), "gm")
            XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: i), gm)
            XCTAssertEqual(euclideousDrumTemplateLabel(L, lane: i), "GENERAL MIDI")
            XCTAssertEqual(euclideousDrumKitLabel(L, lane: i), "GENERAL MIDI")
            XCTAssertNil(euclideousDrumKitSourceLane(L, lane: i))
            XCTAssertNil(euclideousDrumTemplateSourceLane(L, lane: i))
        }
        // §1.4: an old session-wide template lands on every lane, OWN, not set up.
        var doc = PluginState.makeInit(); doc.euclideousLines = L; doc.euclideousDrumTemplate = "tr909"
        XCTAssertTrue(doc.normalizeDrumTemplatesAtLoad())
        let M = doc.euclideousLines!
        XCTAssertTrue(M.allSatisfy { $0.drumTemplate == "tr909" && !$0.drumTemplateTouchedResolved })
        XCTAssertNil(euclideousDrumLeader(M))
        XCTAssertFalse(doc.normalizeDrumTemplatesAtLoad(), "idempotent")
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
        L = euclideousDrumChooseKit(L, lane: 2, kit: euclideousDrumBuiltinKits(template: "gm")[0])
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
        L = euclideousDrumChooseKit(L, lane: 2, kit: euclideousDrumNamedGMKits[2])
        L = euclideousDrumChooseKit(L, lane: 0, kit: euclideousDrumNamedGMKits[0])   // lane 1 leads; lane 2 would follow it
        let beforeLink = L
        L = euclideousDrumChooseKitLink(L, lane: 1, to: 2)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 1), "LANE 3")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 1), euclideousDrumNamedGMKits[2].notes)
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

    // 5. Offers: only set-up, unlinked DRUM lanes, never the lane itself; no chain or loop can be built in either list.
    func testOffers() {
        var L = drumLines()
        XCTAssertEqual(euclideousDrumKitLinkOffers(L, lane: 0), [], "nothing set up ⇒ nothing offered")
        L = euclideousDrumChooseKit(L, lane: 1, kit: euclideousDrumNamedGMKits[1])
        L = euclideousDrumChooseTemplate(L, lane: 3, id: "gm")
        XCTAssertEqual(euclideousDrumKitLinkOffers(L, lane: 0), [1])
        XCTAssertEqual(euclideousDrumKitLinkOffers(L, lane: 1), [], "never the lane itself")
        XCTAssertEqual(euclideousDrumTemplateLinkOffers(L, lane: 0), [3])
        // lane 1 links to 2 ⇒ lane 2 can no longer link to 1 (1 is linked) — no loop
        L = euclideousDrumChooseKitLink(L, lane: 0, to: 1)
        XCTAssertFalse(euclideousDrumKitLinkOffers(L, lane: 1).contains(0))
        XCTAssertEqual(euclideousDrumChooseKitLink(L, lane: 1, to: 0), L, "a refused link changes nothing")
        // a third lane can't chain through a linked lane
        L = euclideousDrumChooseKit(L, lane: 2, kit: euclideousDrumNamedGMKits[2])
        XCTAssertFalse(euclideousDrumKitLinkOffers(L, lane: 2).contains(0))
        // exhaustive: from every reachable link state, following a lane's source never revisits a lane
        for a in 0..<4 { for b in 0..<4 {
            var M = drumLines()
            for i in 0..<4 { M = euclideousDrumChooseKit(M, lane: i, kit: euclideousDrumNamedGMKits[i]) }
            M = euclideousDrumChooseKitLink(M, lane: a, to: b)
            M = euclideousDrumChooseKitLink(M, lane: b, to: a)
            for s in 0..<4 {
                var seen: Set<Int> = [s], cur = s
                while let n = euclideousDrumKitSourceLane(M, lane: cur) { XCTAssertFalse(seen.contains(n), "loop \(a)↔\(b)"); seen.insert(n); cur = n }
            }
        } }
        // a MELODIC lane is never offered
        var N = drumLines(); N = euclideousDrumChooseKit(N, lane: 1, kit: euclideousDrumNamedGMKits[1]); N[1].laneMode = .melodic
        XCTAssertEqual(euclideousDrumKitLinkOffers(N, lane: 0), [])
    }

    // 6. Built-in kits per template (findings decision 1 + D2): all ascending.
    func testBuiltinKits() {
        for t in ["gm", "all"] {
            let k = euclideousDrumBuiltinKits(template: t)
            XCTAssertEqual(k.map { $0.name }, ["GENERAL MIDI", "KICK · TOMS", "SNARE · PERC", "HATS · CYMBALS", "HAND PERC"])
            XCTAssertEqual(k[0].notes, gm)
        }
        let pads = euclideousDrumBuiltinKits(template: "beathawk")
        XCTAssertEqual(pads.map { $0.name }, ["BEATHAWK", "PADS 9–16"])
        XCTAssertEqual(pads[0].notes, Array(UInt8(36)...UInt8(43)))
        XCTAssertEqual(pads[1].notes, Array(UInt8(44)...UInt8(51)))
        XCTAssertEqual(euclideousDrumBuiltinKits(template: "volca-beats").map { $0.name }, ["VOLCA BEATS"], "a named 10-note map has no PADS 9–16")
        for t in euclideousKitTemplates { for k in euclideousDrumBuiltinKits(template: t.id) {
            XCTAssertEqual(k.notes, k.notes.sorted(), "\(t.id) \(k.name) ascending")
            XCTAssertEqual(k.notes.count, 8)
            if k.id != "tpl" { XCTAssertFalse(k.name.contains("GM"), "never written GM") }   // "tpl" carries the table's own row name (RUISMAKER GM is reported, not renamed here)
        } }
        // the template kit IS every lane's default kit
        var L = drumLines(); L = euclideousDrumChooseTemplate(L, lane: 0, id: "beathawk")
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 0), pads[0].notes)
    }

    // 6b. Templates: a lane's template change never changes a note; off-template is judged per lane, and snapping is by direction.
    func testTemplatesNeverMoveANote() {
        var L = drumLines()
        L = euclideousDrumChooseKit(L, lane: 0, kit: euclideousDrumNamedGMKits[0])
        L = euclideousDrumChooseKit(L, lane: 1, kit: euclideousDrumNamedGMKits[0])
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

    // 7. Card: row A, row B, OUT fit (HEADER MODE 2026-12-06: no MODE row — row A starts the card) at both references; floors met there; every frame printed (and smaller areas reported).
    func testCardLayout() {
        for (w, h) in [(CGFloat(360.67), CGFloat(229)), (367, 229.67)] {
            let L = euclideousDrumKitCardLayout(width: w, height: h)
            XCTAssertEqual(L.template.minY, 0, "no MODE row above row A")
            print("DRUMKIT CARD \(w)×\(h): template \(L.template) drum \(L.drum) kit \(L.kit) cell0 \(L.cells[0]) cell7 \(L.cells[7]) out \(L.out) floors \(L.floors)")
            XCTAssertLessThanOrEqual(L.out.maxY, h + 0.01, "fits the area")
            XCTAssertEqual(L.floors, [], "floors met at the reference")
            XCTAssertEqual(L.cells.count, 8)
            XCTAssertLessThanOrEqual(L.cells[7].maxX, w + 0.01)
            XCTAssertEqual(L.kit.width, L.template.width)
            XCTAssertGreaterThanOrEqual(L.cells[0].width, EuclideousDrumKitCardMetrics.cellMinW)
            XCTAssertGreaterThan(L.template.minX + L.template.width, 0)
            for a in 0..<8 { for b in (a + 1)..<8 { XCTAssertFalse(L.cells[a].intersects(L.cells[b])) } }
            XCTAssertFalse(L.kit.intersects(L.cells[0]))
        }
        for (w, h) in [(CGFloat(330), CGFloat(200)), (300, 180), (343, 214)] {
            print("DRUMKIT CARD \(w)×\(h): floors \(euclideousDrumKitCardLayout(width: w, height: h).floors)")
        }
    }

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
        linked = euclideousDrumChooseKit(linked, lane: 2, kit: euclideousDrumBuiltinKits(template: "gm")[1])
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
        M = euclideousDrumChooseKit(M, lane: 0, kit: euclideousDrumBuiltinKits(template: "beathawk")[1])
        M = euclideousDrumChooseKitLink(M, lane: 1, to: 0)
        M = euclideousDrumEditKitNote(M, lane: 2, slot: 4, note: 70)
        M = euclideousDrumChooseTemplateLink(M, lane: 2, to: 0)
        for i in 0..<4 {
            var a = M[i], b = before[i]
            a.drumTemplate = nil; a.drumTemplateLink = nil; a.drumKitID = nil; a.drumKitLink = nil; a.drumKitTouched = nil; a.drumTemplateTouched = nil; a.drumPool = nil
            b.drumTemplate = nil; b.drumTemplateLink = nil; b.drumKitID = nil; b.drumKitLink = nil; b.drumKitTouched = nil; b.drumTemplateTouched = nil; b.drumPool = nil
            XCTAssertEqual(a, b, "lane \(i + 1): only the template / kit fields changed")
        }
        XCTAssertEqual(M[3], before[3], "the MELODIC lane is untouched")
    }

    // 6.x VoiceOver strings (§6.1 / §6.3).
    func testSpoken() {
        var L = drumLines()
        XCTAssertEqual(euclideousDrumTemplateSpoken(L, lane: 0), "Template, GENERAL MIDI")
        L = euclideousDrumChooseKit(L, lane: 0, kit: euclideousDrumNamedGMKits[2])
        XCTAssertEqual(euclideousDrumKitSpoken(L, lane: 0), "Kit, hats and cymbals")
        XCTAssertEqual(euclideousDrumKitSpoken(L, lane: 1), "Kit, lane 1")
        XCTAssertEqual(euclideousDrumTemplateSpoken(L, lane: 1), "Template, lane 1")
        L = euclideousDrumEditKitNote(L, lane: 0, slot: 0, note: 35)
        XCTAssertEqual(euclideousDrumKitSpoken(L, lane: 0), "Kit, custom")
    }
}
