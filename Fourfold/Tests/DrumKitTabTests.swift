import XCTest
import Foundation

/// DRUM KIT TAB ferry (2026-12-07) §7 tests 1–5 — the KIT's own template (kitTemplate), the KIT list of templates, loading,
/// separation from the main drum's template, and following both templates. Ferry text: Docs/ferry-drum-kit-tab.md.
final class DrumKitTabTests: XCTestCase {

    private let gm: [UInt8] = [36, 37, 38, 39, 42, 44, 46, 49]   // the lane's own default kit (GENERAL MIDI's ranks, ascending)

    private func drumLines(_ n: Int = 4) -> [EuclidLine] {
        (0..<n).map { _ in var l = EuclidLine(); l.laneMode = .drum; l.ensureKitWalk(); return l }   // as every production path makes a DRUM lane (DRUM VELOCITY TAB §1.2: the KIT walk stored at creation)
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

    // 2. The KIT list: templates in picker order, ONE row each under its plain name (KIT LIST ONE ROW 2026-12-12 — no 1–8 / 9–16); DEBUG-only rows only with community.
    func testKitList() {
        let rel = euclideousDrumKitListItems(includeCommunity: false)
        let picker = euclideousDrumTemplateDropDownItems(includeCommunity: false)
        XCTAssertEqual(rel.map { $0.id }, picker.map { $0.id }, "the template picker's order, each template once")
        XCTAssertEqual(rel.prefix(2).map { $0.name }, ["ALL NOTES", "GENERAL MIDI"])
        // VOLCA BEATS has ten notes
        XCTAssertEqual(euclideousDrumKitDeviceNotes("volca-beats").count, 10)
        let vb = rel.filter { $0.id == "volca-beats" }
        XCTAssertEqual(vb.map { $0.name }, ["VOLCA BEATS"])
        for r in rel { XCTAssertEqual(r.name, euclideousDrumTemplateName(r.id), "listed once, plain name") }
        XCTAssertTrue(rel.allSatisfy { !$0.name.contains("1–8") && !$0.name.contains("9–16") })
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
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 1), [36, 38, 39, 42, 43, 46, 49, 50], "the template's own eight ranks, ascending")
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 1), "VOLCA BEATS")
        XCTAssertEqual(all.count, 10)
        // KIT LIST ONE ROW: a device's kit is its hand-picked eight, not its eight lowest notes — VA DRUM SM keeps its open hat and cymbal
        XCTAssertEqual(euclideousDrumKitLoad(template: "va-drum-sm", lane: 0), [36, 37, 38, 39, 42, 45, 46, 49])
        XCTAssertEqual(euclideousDrumKitLoad(template: "tr909", lane: 0), [36, 37, 38, 39, 42, 43, 46, 49])
        XCTAssertEqual(euclideousDrumKitLoad(template: "gadget-tokyo", lane: 0), [36, 37, 38, 39, 39, 39, 39, 39], "four voices: the last repeated")
        XCTAssertEqual(euclideousDrumKitLoad(template: "tr06", lane: 0), [36, 38, 42, 46, 47, 49, 50, 50], "a repeated rank counts once")
        for t in euclideousKitTemplates where euclideousDrumKitIsDevice(t.id) {
            let set = Set(euclideousDrumKitDeviceNotes(t.id))
            XCTAssertTrue(euclideousDrumKitLoad(template: t.id, lane: 0).allSatisfy { set.contains($0) }, "\(t.id): every loaded note is on the template")
        }
        // a kit an older build stored: "9–16" (k2), or a first-eight that isn't the template's eight any more, keeps its notes and reads CUSTOM
        var old = drumLines()
        old[0].drumKitTemplate = "tr909"; old[0].drumPool = [47, 49, 50, 51, 51, 51, 51, 51]; old[0].drumKitID = "k2"; old[0].drumKitTouched = true
        old[1].drumKitTemplate = "tr909"; old[1].drumPool = [36, 37, 38, 39, 42, 43, 46, 47]; old[1].drumKitID = "k1"; old[1].drumKitTouched = true
        XCTAssertEqual(euclideousDrumKitLabel(old, lane: 0), "CUSTOM"); XCTAssertEqual(euclideousDrumEffectiveKit(old, lane: 0), [47, 49, 50, 51, 51, 51, 51, 51])
        XCTAssertEqual(euclideousDrumKitLabel(old, lane: 1), "CUSTOM"); XCTAssertEqual(euclideousDrumEffectiveKit(old, lane: 1), [36, 37, 38, 39, 42, 43, 46, 47])
        XCTAssertEqual(euclideousDrumKitSpoken(old, lane: 0), "Kit, custom")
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

/// DRUM KIT TAB §7 tests 6–8 — the card's frames (every device layout), the off-template look and the lane-colour budget.
final class DrumKitTabCardTests: XCTestCase {

    /// Every layout the card is drawn in: the two scale-to-fit references (every real iPad at or below them lays out AT them and
    /// scales), the larger iPads at their own size, and Compact at its reference and a large ALWAYS window (§ every device layout).
    static func cardAreas() -> [(String, CGFloat, CGFloat)] {
        var out: [(String, CGFloat, CGFloat)] = []
        for (name, size) in [("landscape ref 1190×726", EuclideousScaleToFit.landscapeRef), ("portrait ref 814×1102", EuclideousScaleToFit.portraitRef),
                             ("Pro 11 1210×834", CGSize(width: 1210, height: 834)), ("Air 13 1366×1024", CGSize(width: 1366, height: 1024)),
                             ("Pro 13 1376×1032", CGSize(width: 1376, height: 1032)), ("Pro 11 portrait 834×1210", CGSize(width: 834, height: 1210)),
                             ("Air 13 portrait 1024×1366", CGSize(width: 1024, height: 1366)), ("Pro 13 portrait 1032×1376", CGSize(width: 1032, height: 1376))] {
            let p = euclideousPageLayout(size: size)
            let lb = p.laneBox
            out.append((name, EuclideousLaneCardMetrics.innerWidth(cardWidth: lb.width), EuclideousLaneCardMetrics.contentAreaH(cardHeight: lb.height)))
        }
        for (name, size) in [("compact ref 730×594", EuclideousScaleToFit.compactRef), ("compact 1366×1024", CGSize(width: 1366, height: 1024))] {
            let c = euclideousCompactLayout(size: size, headerKind: .a)
            out.append((name, EuclideousLaneCardMetrics.innerWidth(cardWidth: c.card.width), max(1, c.card.height - EuclideousLaneCardMetrics.inset * 2)))
        }
        return out
    }

    // 6. Card: DRUM label, the half-width template with the pitch selector beside it, the KIT well (half-width drop-down, eight selectors),
    //    the outputs row; no label column; every frame inside the card everywhere; nothing clipped.
    func testCardFrames() {
        for (name, w, h) in Self.cardAreas() {
            let L = euclideousDrumKitCardLayout(width: w, height: h)
            print(String(format: "DRUM KIT TAB CARD %@ (%.2f × %.2f, k %.4f, natural %.1f): ", name, w, h, L.k, L.naturalHeight)
                  + "drumLabel \(L.drumLabel) template \(L.template) drum \(L.drum) well \(L.well) kitLabel \(L.kitLabel) kit \(L.kit) cell0 \(L.cells[0]) cell7 \(L.cells[7]) out \(L.out) token \(L.token) fonts label \(L.labelFont) value \(L.valueFont) note \(L.noteFont)/\(L.nameFont) cell \(L.cellRankFont)/\(L.cellNoteFont)/\(L.cellNameFont) floors \(L.floors)")
            let card = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: -0.01, dy: -0.01)
            for r in [L.drumLabel, L.template, L.drum, L.well, L.kitLabel, L.kit, L.out] + L.cells { XCTAssertTrue(card.contains(r), "\(name): \(r) inside the card") }
            XCTAssertEqual(L.template.minX, 0, "\(name): no label column")
            XCTAssertEqual(L.template.width, L.drum.width, accuracy: 0.01, "\(name): two equal halves")
            XCTAssertEqual(L.template.minY, L.drum.minY)
            XCTAssertGreaterThan(L.template.minY, L.drumLabel.minY, "DRUM label above")
            XCTAssertTrue(L.well.contains(L.kitLabel) && L.well.contains(L.kit) && L.cells.allSatisfy { L.well.contains($0) }, "\(name): the KIT section is inside the well")
            XCTAssertEqual(L.kit.width, (L.well.width - 2 * L.kit.minX - 10 * L.k) / 2, accuracy: 0.01, "\(name): the KIT drop-down is half the well")
            XCTAssertGreaterThan(L.well.minY, L.template.maxY); XCTAssertGreaterThan(L.out.minY, L.well.maxY)
            XCTAssertEqual(L.cells.count, 8)
            for a in 0..<8 { for b in (a + 1)..<8 { XCTAssertFalse(L.cells[a].intersects(L.cells[b])) } }
            XCTAssertFalse(L.floors.contains { $0.hasPrefix("outputs clip") }, "\(name): outputs never clip")
            // the outputs row fits: two labels, gaps, eight tokens
            let used = 2 * (L.outLabelW + L.outLabelGap + 4 * L.token + 3 * L.tokenGap)
            XCTAssertLessThanOrEqual(used, w + 0.01, "\(name): DRUM OUT / KIT OUT and their tokens fit")
            XCTAssertGreaterThanOrEqual(L.token, EuclideousDrumKitCardMetrics.tokenMinW * L.k - 0.01)
            XCTAssertLessThanOrEqual(L.token, L.out.height + 0.01, "\(name): a token fits its row")
        }
        // OUT LABELS (Paul 2026-12-12): the tokens are bigger than before wherever the card has the room, and nothing above the row moved
        // (the frames match a layout whose card ends at the old row's foot, where the tokens cannot grow).
        typealias M = EuclideousDrumKitCardMetrics
        for (name, w, h) in Self.cardAreas() {
            let L = euclideousDrumKitCardLayout(width: w, height: h)
            // the pre-2026-12-12 token: "DRUM OUTPUT" / "KIT OUTPUT", capped at the row's natural height
            let oldLabelW = max(M.outLabelWidth("DRUM OUTPUT", font: L.labelFont), M.outLabelWidth("KIT OUTPUT", font: L.labelFont))
            let oldRoom = (w - 2 * (oldLabelW + L.outLabelGap + 3 * L.tokenGap) - M.halfGap * L.k) / 8
            let old = min(M.tokenW * L.k, M.tokenW * L.k * min(1, h / L.naturalHeight), max(M.tokenMinW * L.k, oldRoom))
            let tight = euclideousDrumKitCardLayout(width: w, height: min(h, L.naturalHeight))
            XCTAssertEqual(L.well, tight.well); XCTAssertEqual(L.drum, tight.drum); XCTAssertEqual(L.cells, tight.cells); XCTAssertEqual(L.out.minY, tight.out.minY, accuracy: 0.001, "\(name): nothing above the outputs moves")
            if L.naturalHeight < h - 4 { XCTAssertGreaterThan(L.token, old * 1.15, "\(name): spare height ⇒ bigger tokens (\(L.token) vs \(old))") }
            XCTAssertLessThanOrEqual(L.token, M.tokenMaxW * L.k + 0.001, "\(name): only slightly bigger")
            XCTAssertGreaterThanOrEqual(L.cells[0].width, EuclideousDrumKitCardMetrics.cellMinW, "\(name): cell width floor")
        }
        // the references: the natural layout fits without scaling (spare height below the outputs)
        for (w, h) in [(CGFloat(360.67), CGFloat(233)), (367, 233.67)] {   // the real reference card areas (were 4 pt short)
            let L = euclideousDrumKitCardLayout(width: w, height: h)
            XCTAssertLessThanOrEqual(L.naturalHeight, h, "the reference keeps the canvas proportions unscaled")
        }
    }

    // 6b. Labels: "DRUM OUT", "KIT OUT", "CUSTOM" and long template names fit or take an ellipsis (truncation, never shrinking).
    func testLabelsNeverClipOrShrink() throws {
        let src = try Self.cardSource()
        XCTAssertFalse(src.contains("minimumScaleFactor"), "truncate, never shrink")
        XCTAssertTrue(try Self.dropDownFace().contains(".truncationMode(keepsEnd ? .middle : .tail)") && Self.dropDownFace().contains("var keepsEnd = false"), "a long template name takes an ellipsis"); XCTAssertTrue(try Self.function("drumDropDown").contains("FourfoldDropDownFace("), "…in the card's drop-downs")
        XCTAssertFalse(try Self.function("drumDropDown").contains("keepsEnd"), "…at its end: only the Controller's selectors keep theirs")
        XCTAssertTrue(src.contains("\"DRUM OUT\"") && src.contains("\"KIT OUT\""))
        XCTAssertFalse(src.contains("\"DRUM OUTPUT\"") || src.contains("\"KIT OUTPUT\""), "OUT LABELS (2026-12-12): the short labels")
        XCTAssertTrue(src.contains("spoken: \"Drum output\"") && src.contains("spoken: \"Kit output\""), "VoiceOver keeps the full word")
        // MAIN DRUM ONE LINE (2026-12-12): the main selector draws number and name on one line at the stacked sizes; the kit cells stay stacked.
        XCTAssertTrue(try Self.function("drumMainSelector").contains("stacked: (L.noteFont, L.nameFont, 24 * L.k), inline: true"))
        XCTAssertTrue(try Self.function("drumNoteStack").contains("HStack(alignment: .firstTextBaseline"))
        XCTAssertFalse(try Self.function("drumKitCell").contains("inline: true"), "kit cells keep number over name")
        // ALL NOTES PINNED (2026-12-12): the DRUM template list always starts with ALL NOTES, before RECENT and the LANE rows, and lists it once.
        let list = try Self.function("drumDropDownList")
        XCTAssertTrue(list.contains("pinned.append((all,"), "ALL NOTES is pinned")
        XCTAssertTrue(list.contains("where id != all") && list.contains("where it.id != all"), "…and not repeated in RECENT or the full list")
        let p = list.range(of: "ForEach(pinned.indices")!.lowerBound, r = list.range(of: "ForEach(recent.indices")!.lowerBound, l = list.range(of: "ForEach(links.indices")!.lowerBound
        XCTAssertTrue(p < r && r < l, "ALL NOTES first, then RECENT, then the lanes")
        XCTAssertFalse(src.contains("\"GM\""), "GM is never written")
    }

    // 7. Off-template looks: no dashed border on the card; dimmed number and name with the dashed line under the number; first drag snaps by direction.
    func testOffTemplateLook() throws {
        let src = try Self.cardSource()
        XCTAssertFalse(src.contains("strokeBorder(Color(hex: 0x8A909A), style: StrokeStyle(lineWidth: 1, dash"), "no dashed border on the KIT tab's card")
        let stack = try Self.function("drumNoteStack")
        XCTAssertTrue(stack.contains("0x6E7480") && stack.contains("0x55565C") && stack.contains("lineWidth: 1.5, dash"), "number #6E7480, name #55565C, a 1.5 dashed line")
        let set: [UInt8] = [36, 38, 42]
        XCTAssertTrue(euclideousDrumNoteOffTemplate(40, set: set))
        XCTAssertEqual(euclideousDrumStepInSet(note: 40, up: true, set: set), 42, "first step up snaps up")
        XCTAssertEqual(euclideousDrumStepInSet(note: 40, up: false, set: set), 38, "first step down snaps down")
    }

    // 8. Colour: the kit chevrons are #6E7480 in every state; lane colour only on the pitch selector, the L mark and the following borders.
    func testColour() throws {
        // DRUM HOLD AND KIT TRIM (2026-12-10): the kit chevron moved to `kitCellChevron`, shared by the NOTE and VEL views — still #6E7480 in every state.
        let cell = try Self.function("kitCellChevron")
        XCTAssertTrue(cell.contains("stroke(Color(hex: 0x6E7480)"))
        XCTAssertFalse(cell.contains("laneCol") || cell.contains("linked"), "never grey/lane by state")
        let dd = try Self.function("drumDropDown")
        XCTAssertTrue(dd.contains("laneCol.opacity(0.4)"), "following border at 40 %")
        let card = try Self.function("drumKitCard")
        XCTAssertFalse(card.contains("laneCol"), "the card body itself draws nothing in the lane colour")
        let out = try Self.function("drumKitOutputsRow")
        XCTAssertFalse(out.contains("lane100("), "outputs use the built token looks only")
    }

    // MARK: source helpers (the SwiftUI card has no unit-test reach — these read the view source, as the HARMONY tripwire does)
    static func pageSource() throws -> String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("UI/EuclideousPage.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }
    static func function(_ name: String) throws -> String {
        let s = try pageSource()
        guard let a = s.range(of: "private func \(name)(") else { XCTFail("no \(name)"); return "" }
        let rest = s[a.upperBound...]
        let b = rest.range(of: "\n    private func ")?.lowerBound ?? rest.endIndex
        return String(s[a.lowerBound..<b])
    }
    /// The closed drop-down draws itself in a file of its own since FOURFOLD CONTROLLER step 3 (2026-12-25: the Controller's selectors are the same control). What these tests ask of the card, they ask of it too.
    static func dropDownFace() throws -> String {
        let s = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("UI/FourfoldDropDown.swift"), encoding: .utf8)
        let a = try XCTUnwrap(s.range(of: "struct FourfoldDropDownFace")), b = try XCTUnwrap(s.range(of: "struct FourfoldDropDownRow"))
        return String(s[a.lowerBound..<b.lowerBound])
    }
    static func cardSource() throws -> String {
        try (["drumKitCard", "drumCardSectionLabel", "drumKitOutputsRow", "drumDropDown", "drumMainSelector", "drumKitCell", "drumNoteStack", "kitTrimSwitch", "kitCellChevron", "kitNoteCellBody", "kitTrimCellBody"].map { try function($0) } + [dropDownFace()]).joined(separator: "\n")
    }
}

/// DRUM KIT TAB §7 tests 9–10 — the header (MELODIC | DRUM after undo and redo at the masters' size; DRUM mode hides the harmony
/// button, HOLD and LATCH) and the drum tab names.
final class DrumKitTabHeaderTests: XCTestCase {

    // 9. Header.
    func testHeader() throws {
        typealias HM = EuclideousHeaderMetrics
        XCTAssertEqual(HM.modeSwitchW, HM.masterW, "the masters' size (124 wide; drawn 24 tall like a master)")
        XCTAssertEqual(HM.modeSwitchSegW[0] + HM.modeSwitchSegW[1] + 2 * HM.modeSwitchInset, HM.modeSwitchW, accuracy: 1e-9)
        XCTAssertEqual(HM.modeSwitchSegW[0] / HM.modeSwitchSegW[1], 150.0 / 130.0, accuracy: 1e-9, "MELODIC : DRUM as the canvas's 150 : 130")
        // BRAND carries it now; UTILITIES no longer does
        let full = euclideousHeaderGroupWidths(compact: false), bare = euclideousHeaderGroupWidths(compact: false, modeSwitch: false)
        XCTAssertEqual(full.brand - bare.brand, HM.modeSwitchLead + HM.modeSwitchW, accuracy: 1e-9)
        XCTAssertEqual(full.utilities, bare.utilities)
        // the references keep their header layouts: A at 1190 landscape, B at 814 portrait
        XCTAssertEqual(euclideousPageLayout(size: EuclideousScaleToFit.landscapeRef).headerKind, .a)
        XCTAssertEqual(euclideousPageLayout(size: EuclideousScaleToFit.portraitRef).headerKind, .b)
        // the view: right after redo in BRAND (before anything else), out of UTILITIES; DRUM mode skips NOTES (the harmony button + HOLD/LATCH)
        let brand = try DrumKitTabCardTests.function("headerBrand")
        let redo = try XCTUnwrap(brand.range(of: "headerRedoButton(")), sw = try XCTUnwrap(brand.range(of: "headerModeSwitch()"))   // the button is a function of its own since FOURFOLD MINI (its header draws it too)
        XCTAssertLessThan(redo.lowerBound, sw.lowerBound, "after undo and redo")
        XCTAssertFalse(try DrumKitTabCardTests.function("headerUtilities").contains("headerModeSwitch()"))
        let header = try DrumKitTabCardTests.function("fourfoldHeader")
        XCTAssertTrue(header.contains("if !sessionDrum {"), "the harmony button, HOLD and LATCH aren't drawn in DRUM mode")
        // switching mode never touches HOLD / LATCH (page state, not the lines): back to MELODIC restores them as they were
        let m = (0..<4).map { _ in EuclidLine() }
        let back = euclideousSetSessionMode(euclideousSetSessionMode(m, drum: true), drum: false)
        XCTAssertEqual(back.map { $0.laneModeResolved }, [.melodic, .melodic, .melodic, .melodic])
        XCTAssertFalse(try DrumKitTabCardTests.function("headerModeSwitch").contains("holdLatch"), "the switch writes only the lanes")
    }

    // 10. Tabs (Paul 2026-12-08): DRUM mode reads POOL · EUCLID · KIT · VELOCITY · GATE · RESETS · FILL; the panel VELOCITY · KIT; MELODIC unchanged.
    func testTabs() {
        let strip = euclideousLaneStripOrder(answerVisible: false, drum: true)
        XCTAssertEqual(strip.map { $0.label(drum: true) }, ["POOL", "EUCLID", "KIT", "VELOCITY", "GATE", "RATCH", "RESETS", "FILL"])   // RATCH after GATE (DRUM RATCH ON THE LANES, 2026-12-24) · RELEASE TABS (Paul 2026-12-09; no ALT and no MIX in any build since 2026-12-24): KIT before VELOCITY · GATE · GATE TAB §3.1 · Paul 2026-12-08: POOL stays POOL; the stack tab is KIT
        XCTAssertEqual(euclideousLaneStripOrder(answerVisible: false).map { $0.label(drum: false) }, ["POOL", "EUCLID", "RIFF", "STACK", "VELOCITY", "GATE", "RESETS", "FILL", "ALT"], "MELODIC: VELOCITY GRID §3.2 adds VELOCITY after RIFF, GATE TAB §3.1 GATE after it")
        XCTAssertEqual(euclideousRiffPanelTabs(drum: true, drumGridVisible: false).map { $0.label(drum: true) }, ["KIT", "VEL/GATE"], "release: no DRUM grid tab")
        XCTAssertEqual(euclideousRiffPanelTabs(drum: false, drumGridVisible: false).map { $0.label(drum: false) }, ["RIFF", "STACK", "VEL/GATE"], "VELOCITY GRID §4.1")
        XCTAssertEqual(EuclideousPageTab.pool.spokenName(drum: true), "Pool")
        XCTAssertEqual(EuclideousPageTab.notes.spokenName(drum: true), "Kit")
    }
}

/// DRUM KIT TAB §7 test 11 — the session-wide template is gone: no HARMONY drum controls, no header template segment, and no reader of
/// `PluginState.euclideousDrumTemplate` anywhere in the shipped sources (it only decodes and round-trips, so old sessions open).
final class DrumKitTabGlobalTemplateTests: XCTestCase {
    private static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    private static func sources() throws -> [(name: String, text: String)] {
        var out: [(String, String)] = []
        for dir in ["Engine", "UI", "Shared", "AU", "App"] {
            let d = root.appendingPathComponent(dir)
            guard let e = FileManager.default.enumerator(at: d, includingPropertiesForKeys: nil) else { continue }
            for case let u as URL in e where u.pathExtension == "swift" { out.append((dir + "/" + u.lastPathComponent, try String(contentsOf: u, encoding: .utf8))) }
        }
        return out
    }

    func testGlobalTemplate() throws {
        let src = try Self.sources()
        XCTAssertGreaterThan(src.count, 20)
        // no reader: in CODE (comments stripped) the one declaration in Models.swift is the only mention of the field
        func code(_ t: String) -> [String] { t.components(separatedBy: "\n").map { l in l.range(of: "//").map { String(l[..<$0.lowerBound]) } ?? l } }
        let word = try NSRegularExpression(pattern: "euclideousDrumTemplate\\b")
        let mentions = src.flatMap { f in code(f.text).filter { word.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }.map { (f.name, $0) } }
        XCTAssertEqual(mentions.map(\.0), ["Engine/Models.swift"], "only the decodable field's declaration: \(mentions.map { "\($0.0): \($0.1.trimmingCharacters(in: .whitespaces).prefix(90))" })")
        XCTAssertTrue(mentions.first?.1.contains("var euclideousDrumTemplate: String? = nil") ?? false)
        for gone in ["euclideousDrumTemplateResolved", "normalizeDrumTemplatesAtLoad", "uiEuclideousDrumTemplate", "onSetDrumTemplate", "showDrumTemplate", "drumPrep(", "EuclideousHarmonyDrumLayout", "hasDrums"] {
            let hits = src.filter { code($0.text).contains { $0.contains(gone) } }.map(\.name)
            XCTAssertTrue(hits.isEmpty, "\(gone) is still in \(hits)")
        }
        // HARMONY: no drum control
        let harmony = try XCTUnwrap(src.first { $0.name == "UI/HarmonyPage.swift" }).text
        for word in ["drumTemplate", "drumsStrip", "drumPicker", "allDrum"] { XCTAssertFalse(harmony.contains(word), "HarmonyPage mentions \(word)") }
        // header: no template segment
        let header = try DrumKitTabCardTests.function("headerSourceButton") + DrumKitTabCardTests.function("fourfoldHeader")
        XCTAssertFalse(header.contains("Template"), "no drum template segment in the header")
        // the undo snapshot no longer carries it
        XCTAssertFalse(Mirror(reflecting: EuclideousUndoSnapshot(lines: [], riff: EuclideousRiff(), resetSpanBars: 0, keyRoot: 0, keyType: .major, chordSets: [], activeChordSet: 0, noteSource: .midi, riffs: [], activeRiff: 0, lanesSeq: EuclideousLanesSeq(), riffsSeq: EuclideousRiffsSeq())).children.contains { $0.label == "drumTemplate" })
        // a session-wide value saved by an older build still decodes, and changes nothing a lane plays
        var doc = PluginState.makeInit(); doc.euclideousDrumTemplate = "tr909"
        var lines = (0..<4).map { _ -> EuclidLine in var l = EuclidLine(); l.laneMode = .drum; return l }
        doc.euclideousLines = lines
        let back = try JSONDecoder().decode(PluginState.self, from: try JSONEncoder().encode(doc))
        XCTAssertEqual(back.euclideousDrumTemplate, "tr909")
        lines = try XCTUnwrap(back.euclideousLines)
        for i in 0..<4 { XCTAssertEqual(euclideousDrumEffectiveTemplate(lines, lane: i), euclideousDrumTemplateAllNotes) }
    }
}
