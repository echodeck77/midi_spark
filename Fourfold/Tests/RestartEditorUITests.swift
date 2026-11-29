//  RestartEditorUITests.swift — RESTART UNITS ferry (2026-11-04), tests 16–19, updated by RESTARTS EDITOR V2 (2026-11-06) §2: the editor's edits (unit changes in the new PASS·BAR·RIFF / HIT·PASS·BAR chip order, link stepping, the FREE pill toggle),
//  the tile's text, the timeline's windows and marks (the axis label is now the unit alone), and the editor's §2.2 frames (FREE pill, link row, count chips, no switch) at the reference and at the sizes the page really gives it.

import XCTest

final class RestartEditorUITests: XCTestCase {
    private func settings(_ build: (inout EuclidLine) -> Void, lane: Int = 0) -> EuclideousRestartSettings {
        var l = EuclidLine(); l.restartRhythmBars = []; l.restartMelodyPasses = []; build(&l)
        return euclideousRestartSettings(line: l, lane: lane)
    }
    private func pinned() -> EuclidLine { var l = EuclidLine(); l.restartRhythmBars = []; l.restartMelodyPasses = []; return l }

    // MARK: test 17 — the tile's text

    func testTheTilesText() {
        func rhythm(_ s: EuclideousRestartSettings, lane: Int = 0) -> EuclideousRestartTileSpec { euclideousRestartTileSpec(rhythm: true, settings: s, ownLane: lane) }
        func melody(_ s: EuclideousRestartSettings, lane: Int = 0) -> EuclideousRestartTileSpec { euclideousRestartTileSpec(rhythm: false, settings: s, ownLane: lane) }
        let a = rhythm(settings { $0.restartRhythmBars = [2, 1, 1]; $0.restartRhythmUnit = .pass; $0.restartRhythmSource = 1 })
        XCTAssertEqual(a.text, "2·1·1 PASS"); XCTAssertEqual(a.sourceLane, 1); XCTAssertEqual(a.fillLane, 1)
        let b = rhythm(settings { $0.restartRhythmBars = [1]; $0.restartRhythmUnit = .riff; $0.restartRhythmSource = 0 })
        XCTAssertEqual(b.text, "1 RIFF"); XCTAssertNil(b.sourceLane, "no square for the lane itself"); XCTAssertEqual(b.fillLane, 0)
        let c = melody(settings { $0.restartMelodyPasses = [1]; $0.restartMelodyUnit = .pass; $0.restartMelodySource = 1 })
        XCTAssertEqual(c.text, "1 PASS"); XCTAssertEqual(c.sourceLane, 1); XCTAssertFalse(c.showsLinkGlyph)
        let d = melody(settings { $0.restartMelodyPasses = [3]; $0.restartMelodyUnit = .hit })
        XCTAssertEqual(d.text, "3 HIT"); XCTAssertNil(d.sourceLane, "HIT reads no source")
        let e = melody(settings { $0.restartMelodyWithRhythm = true })
        XCTAssertEqual(e.text, "RHYTHM"); XCTAssertFalse(e.showsLinkGlyph, "§4.2: no glyph when the melody chain is inactive"); XCTAssertTrue(e.isSet); XCTAssertNil(e.unitText)
        let f = melody(settings { $0.restartMelodyPasses = [2]; $0.restartMelodyUnit = .pass; $0.restartMelodySource = 1; $0.restartMelodyWithRhythm = true })
        XCTAssertEqual(f.text, "2 PASS"); XCTAssertTrue(f.showsLinkGlyph, "§4.2: the glyph shows when the chain is active and WITH RHYTHM is on"); XCTAssertEqual(f.sourceLane, 1)
        let g = rhythm(settings { $0.restartRhythmBars = [2, 1, 1, 1] })
        XCTAssertEqual(g.text, "2·1·1·1", "four links: no unit"); XCTAssertNil(g.unitText)
        let h = rhythm(settings { _ in })
        XCTAssertEqual(h.text, "FREE"); XCTAssertFalse(h.isSet); XCTAssertEqual(melody(settings { _ in }).text, "FREE")
        // a rhythm tile is set when its chain is active (the switch off leaves the links but not the look); a melody tile also when WITH RHYTHM is on
        XCTAssertFalse(rhythm(settings { $0.restartRhythmBars = [2]; $0.restartRhythmOn = false }).isSet); XCTAssertEqual(rhythm(settings { $0.restartRhythmBars = [2]; $0.restartRhythmOn = false }).text, "FREE")
        XCTAssertTrue(melody(settings { $0.restartMelodyPasses = [2]; $0.restartMelodyOn = false; $0.restartMelodyWithRhythm = true }).isSet)
        // the pre-feature tile reads exactly as it did: "2·1·1 BAR", "1 PASS"
        XCTAssertEqual(rhythm(settings { $0.restartRhythmBars = [2, 1, 1] }).text, "2·1·1 BAR"); XCTAssertEqual(melody(settings { $0.restartMelodyPasses = [1] }).text, "1 PASS")
    }
    func testTheTilesVoiceOverLabels() {
        func r(_ b: (inout EuclidLine) -> Void, lane: Int = 0) -> String { euclideousRestartTileLabel(rhythm: true, settings: settings(b, lane: lane), ownLane: lane) }
        func m(_ b: (inout EuclidLine) -> Void, lane: Int = 0) -> String { euclideousRestartTileLabel(rhythm: false, settings: settings(b, lane: lane), ownLane: lane) }
        XCTAssertEqual(r { _ in }, "Rhythm restarts, free")
        XCTAssertEqual(r { $0.restartRhythmBars = [2] }, "Rhythm restarts every 2 bars")
        XCTAssertEqual(r { $0.restartRhythmBars = [1] }, "Rhythm restarts every bar")
        XCTAssertEqual(r { $0.restartRhythmBars = [1]; $0.restartRhythmUnit = .pass; $0.restartRhythmSource = 1 }, "Rhythm restarts every pass of lane 2")
        XCTAssertEqual(r { $0.restartRhythmBars = [1]; $0.restartRhythmUnit = .riff; $0.restartRhythmSource = 0 }, "Rhythm restarts every riff")
        XCTAssertEqual(r { $0.restartRhythmBars = [2]; $0.restartRhythmUnit = .riff; $0.restartRhythmSource = 2 }, "Rhythm restarts every 2 riffs of lane 3")
        XCTAssertEqual(m { $0.restartMelodyPasses = [1] }, "Melody restarts every pass")
        XCTAssertEqual(m { $0.restartMelodyPasses = [3]; $0.restartMelodyUnit = .hit }, "Melody restarts every 3 hits")
        XCTAssertEqual(m { $0.restartMelodyWithRhythm = true }, "Melody restarts with the rhythm")
        XCTAssertEqual(m { $0.restartMelodyPasses = [2]; $0.restartMelodyUnit = .pass; $0.restartMelodySource = 1; $0.restartMelodyWithRhythm = true }, "Melody restarts every 2 passes of lane 2, and with the rhythm")
        XCTAssertEqual(r { $0.restartRhythmBars = [2, 1, 1] }, "Rhythm restarts after 2 bars, then 1, then 1, repeating")
        XCTAssertEqual(m { _ in }, "Melody restarts, free")
    }
    func testTheTileFitDropsTheUnitFirstThenTruncatesTheName() {
        // §4.1: the name is now "RHYTHM" / "MELODY" alone (no " RESTART"), so the group has more room
        let wide = euclideousRestartTileFit(spec: euclideousRestartTileSpec(rhythm: true, settings: settings { $0.restartRhythmBars = [2] }, ownLane: 0), name: "RHYTHM", tileWidth: 300)
        XCTAssertTrue(wide.showsUnit); XCTAssertFalse(wide.nameTruncates)
        // "2" PASS with the glyph (active + WITH RHYTHM) and lane 2's square — the "drop the unit first, then truncate the name" ladder at descending widths
        let short = euclideousRestartTileSpec(rhythm: false, settings: settings { $0.restartMelodyPasses = [2]; $0.restartMelodyUnit = .pass; $0.restartMelodySource = 1; $0.restartMelodyWithRhythm = true }, ownLane: 0)
        XCTAssertTrue(short.showsLinkGlyph, "active + WITH RHYTHM: the glyph is in the group")
        let fits = euclideousRestartTileFit(spec: short, name: "MELODY", tileWidth: 130)
        XCTAssertTrue(fits.showsUnit); XCTAssertFalse(fits.nameTruncates, "wide enough for the unit and the whole name")
        let dropped = euclideousRestartTileFit(spec: short, name: "MELODY", tileWidth: 110)
        XCTAssertFalse(dropped.showsUnit, "the unit drops first"); XCTAssertFalse(dropped.nameTruncates, "the name still fits")
        let tiny = euclideousRestartTileFit(spec: short, name: "MELODY", tileWidth: 90)
        XCTAssertFalse(tiny.showsUnit); XCTAssertTrue(tiny.nameTruncates, "…then the name truncates")
    }
    /// §4.2 (test 33): the melody tile's link glyph shows only with WITH RHYTHM on AND the chain active; a rhythm tile never shows it.
    func testTest33TheMelodyTileGlyphFollowsWithRhythmAndActivity() {
        func m(_ b: @escaping (inout EuclidLine) -> Void) -> EuclideousRestartTileSpec { euclideousRestartTileSpec(rhythm: false, settings: settings(b), ownLane: 0) }
        let inactive = m { $0.restartMelodyWithRhythm = true }
        XCTAssertEqual(inactive.valueText, "RHYTHM"); XCTAssertFalse(inactive.showsLinkGlyph, "inactive + WITH RHYTHM: 'RHYTHM', no glyph")
        let active = m { $0.restartMelodyPasses = [3]; $0.restartMelodyUnit = .hit; $0.restartMelodyWithRhythm = true }
        XCTAssertEqual(active.valueText, "3"); XCTAssertTrue(active.showsLinkGlyph, "active + WITH RHYTHM: the links with the glyph")
        XCTAssertFalse(m { $0.restartMelodyPasses = [3]; $0.restartMelodyUnit = .hit }.showsLinkGlyph, "active, no WITH RHYTHM: no glyph")
        XCTAssertFalse(euclideousRestartTileSpec(rhythm: true, settings: settings { $0.restartRhythmBars = [2] }, ownLane: 0).showsLinkGlyph, "a rhythm tile never shows the glyph")
    }
    /// §5 (test 34): the editor's VoiceOver strings — the FREE pill, the link-row WITH RHYTHM, the reordered unit chips and a count chip's adjustable label and hint.
    func testTest34VoiceOverStrings() {
        XCTAssertEqual(EuclideousRestartEditorAX.freePill(rhythm: true, free: true), "Rhythm free, on")
        XCTAssertEqual(EuclideousRestartEditorAX.freePill(rhythm: false, free: false), "Melody free, off")
        XCTAssertEqual(EuclideousRestartEditorAX.withRhythm(on: true), "Melody restarts with the rhythm, on")
        // RESETS V2 §3.1 chip order: RHYTHM = PASS · BAR · RIFF, MELODY = PASS · BAR · HIT
        XCTAssertEqual(EuclideousRestartEditorAX.unitChip(rhythm: true, index: 0), "Count passes")
        XCTAssertEqual(EuclideousRestartEditorAX.unitChip(rhythm: true, index: 2), "Count riffs")
        XCTAssertEqual(EuclideousRestartEditorAX.unitChip(rhythm: false, index: 0), "Count passes")
        XCTAssertEqual(EuclideousRestartEditorAX.unitChip(rhythm: false, index: 2), "Count hits")
        XCTAssertEqual(EuclideousRestartEditorAX.link(rhythm: true, slot: 0, value: 2, unitWord: "bar"), "Rhythm link 1, 2 bars")
        XCTAssertEqual(EuclideousRestartEditorAX.link(rhythm: false, slot: 1, value: 1, unitWord: "hit"), "Melody link 2, 1 hit")
        XCTAssertEqual(EuclideousRestartEditorAX.linkHint, "Swipe up or down to change the length")
    }

    // MARK: test 16 — the editor's logic

    func testAUnitChangeIsOneEditAndFixesWhatItMust() {
        // RESETS V2 §3.1 chip order: RHYTHM = PASS(0) · BAR(1) · RIFF(2); MELODY = PASS(0) · BAR(1) · HIT(2)
        var l = pinned(); l.restartRhythmBars = [2]   // default unit BAR = index 1
        XCTAssertFalse(euclideousApplyRestartEdit(.unit(rhythm: true, index: 1), to: &l, lane: 0, pin: nil), "selecting the selected unit (BAR) does nothing")
        XCTAssertTrue(euclideousApplyRestartEdit(.unit(rhythm: true, index: 0), to: &l, lane: 0, pin: nil))
        XCTAssertEqual(l.restartRhythmUnit, .pass); XCTAssertEqual(l.restartRhythmSource, 1, "RHYTHM PASS on the lane itself moves the source to the next lane, in the same step")
        var l4 = pinned(); l4.restartRhythmBars = [1]
        euclideousApplyRestartEdit(.unit(rhythm: true, index: 0), to: &l4, lane: 3, pin: nil)
        XCTAssertEqual(l4.restartRhythmSource, 0, "lane 4 wraps to lane 1")
        var keep = pinned(); keep.restartRhythmBars = [1]; keep.restartRhythmSource = 2
        euclideousApplyRestartEdit(.unit(rhythm: true, index: 0), to: &keep, lane: 0, pin: nil)   // → PASS
        XCTAssertEqual(keep.restartRhythmSource, 2, "another lane's source is kept")
        // leaving HIT (index 0 = PASS) maps links 5 → 6 and 7 → 8
        var m = pinned(); m.restartMelodyUnit = .hit; m.restartMelodyPasses = [5, 7, 3, 8]
        XCTAssertTrue(euclideousApplyRestartEdit(.unit(rhythm: false, index: 0), to: &m, lane: 0, pin: nil))
        XCTAssertEqual(m.restartMelodyUnit, .pass); XCTAssertEqual(m.restartMelodyPasses, [6, 8, 3, 8])
        var toBar = pinned(); toBar.restartMelodyUnit = .hit; toBar.restartMelodyPasses = [5]
        euclideousApplyRestartEdit(.unit(rhythm: false, index: 1), to: &toBar, lane: 0, pin: nil)   // index 1 = BAR
        XCTAssertEqual(toBar.restartMelodyPasses, [6])
        var toHit = pinned(); toHit.restartMelodyPasses = [6]   // default unit PASS
        euclideousApplyRestartEdit(.unit(rhythm: false, index: 2), to: &toHit, lane: 0, pin: nil)   // index 2 = HIT
        XCTAssertEqual(toHit.restartMelodyUnit, .hit); XCTAssertEqual(toHit.restartMelodyPasses, [6], "entering HIT keeps its links (all valid there)")
    }
    func testTheSourceSquares() {
        var l = pinned(); l.restartRhythmBars = [1]; l.restartRhythmUnit = .pass; l.restartRhythmSource = 2
        XCTAssertTrue(euclideousRestartSourceUnavailable(rhythm: true, line: l, ownLane: 0, square: 0), "the lane itself, on RHYTHM PASS")
        XCTAssertFalse(euclideousRestartSourceUnavailable(rhythm: true, line: l, ownLane: 0, square: 1))
        XCTAssertFalse(euclideousApplyRestartEdit(.source(rhythm: true, lane: 0), to: &l, lane: 0, pin: nil), "an unavailable square takes no taps")
        XCTAssertTrue(euclideousApplyRestartEdit(.source(rhythm: true, lane: 3), to: &l, lane: 0, pin: nil)); XCTAssertEqual(l.restartRhythmSource, 3)
        XCTAssertFalse(euclideousApplyRestartEdit(.source(rhythm: true, lane: 3), to: &l, lane: 0, pin: nil), "tapping the selected square changes nothing")
        l.restartRhythmUnit = .riff
        XCTAssertFalse(euclideousRestartSourceUnavailable(rhythm: true, line: l, ownLane: 0, square: 0), "RIFF may count the lane itself")
        XCTAssertTrue(euclideousApplyRestartEdit(.source(rhythm: true, lane: 0), to: &l, lane: 0, pin: nil))
        var bar = pinned(); bar.restartRhythmBars = [1]
        XCTAssertFalse(euclideousApplyRestartEdit(.source(rhythm: true, lane: 2), to: &bar, lane: 0, pin: nil), "BAR reads no source: the squares are not shown")
    }
    func testLinkSteppingForBothValueSets() {
        // RESTARTS EDITOR V2 §3: a tap WRAPS (8 → 1) and never removes
        var l = pinned(); l.restartRhythmBars = [1]
        var seen: [[UInt8]] = []
        for _ in 0..<7 { euclideousApplyRestartEdit(.tapLink(rhythm: true, slot: 0), to: &l, lane: 0, pin: nil); seen.append(l.restartRhythmBars ?? []) }
        XCTAssertEqual(seen, [[2], [3], [4], [6], [8], [1], [2]], "1 → 2 → 3 → 4 → 6 → 8 → wraps to 1 → 2 (never removed)")
        var h = pinned(); h.restartMelodyUnit = .hit; h.restartMelodyPasses = [1]
        var hs: [[UInt8]] = []
        for _ in 0..<8 { euclideousApplyRestartEdit(.tapLink(rhythm: false, slot: 0), to: &h, lane: 0, pin: nil); hs.append(h.restartMelodyPasses ?? []) }
        XCTAssertEqual(hs, [[2], [3], [4], [5], [6], [7], [8], [1]], "HIT steps 1 … 8 then wraps to 1")
        // a later link is untouched by a wrap of an earlier one
        var m = pinned(); m.restartRhythmBars = [8, 3]
        euclideousApplyRestartEdit(.tapLink(rhythm: true, slot: 0), to: &m, lane: 0, pin: nil)
        XCTAssertEqual(m.restartRhythmBars, [1, 3], "[8, 3] → link 1 wraps 8 → 1, link 2 stays"); XCTAssertNotEqual(m.restartRhythmOn, false)
        var last = pinned(); last.restartRhythmBars = [8]
        euclideousApplyRestartEdit(.tapLink(rhythm: true, slot: 0), to: &last, lane: 0, pin: nil)
        XCTAssertEqual(last.restartRhythmBars, [1], "the only link wraps, never removed"); XCTAssertTrue(last.restartRhythmOnResolved, "and stays on")
        // + appends a 1, up to six (AMEND 1 §1.1, was four)
        var p = pinned()
        for _ in 0..<8 { euclideousApplyRestartEdit(.addLink(rhythm: false), to: &p, lane: 0, pin: nil) }
        XCTAssertEqual(p.restartMelodyPasses, [1, 1, 1, 1, 1, 1])
    }
    func testTheFreePillAndWithRhythm() {
        var l = pinned()
        XCTAssertTrue(euclideousApplyRestartEdit(.toggleOn(rhythm: true), to: &l, lane: 0, pin: nil))
        XCTAssertEqual(l.restartRhythmBars, [1], "turning on a chain with no links also appends a 1"); XCTAssertTrue(l.restartRhythmOnResolved)
        XCTAssertTrue(euclideousApplyRestartEdit(.toggleOn(rhythm: true), to: &l, lane: 0, pin: nil))
        XCTAssertEqual(l.restartRhythmBars, [1], "off keeps its links"); XCTAssertFalse(l.restartRhythmOnResolved)
        // §3: a tap on the FREE (switched-off) row now turns it LIVE (and steps the link)
        euclideousApplyRestartEdit(.tapLink(rhythm: true, slot: 0), to: &l, lane: 0, pin: nil)
        XCTAssertTrue(l.restartRhythmOnResolved, "§3: a FREE-row edit turns it live"); XCTAssertEqual(l.restartRhythmBars, [2])
        var m = pinned()
        XCTAssertTrue(euclideousApplyRestartEdit(.withRhythm, to: &m, lane: 0, pin: nil)); XCTAssertTrue(m.restartMelodyWithRhythmResolved)
        XCTAssertTrue(euclideousApplyRestartEdit(.withRhythm, to: &m, lane: 0, pin: nil)); XCTAssertFalse(m.restartMelodyWithRhythmResolved)
        // AMEND 1 §2.2: turning withRhythm ON deactivates an active melody chain and keeps its links.
        var w = pinned(); w.restartMelodyPasses = [4, 2]; w.restartMelodyOn = true
        XCTAssertTrue(w.restartMelodyOnResolved)
        XCTAssertTrue(euclideousApplyRestartEdit(.withRhythm, to: &w, lane: 0, pin: nil))
        XCTAssertTrue(w.restartMelodyWithRhythmResolved); XCTAssertFalse(w.restartMelodyOnResolved, "withRhythm on ⇒ the melody chain is inactive")
        XCTAssertEqual(w.restartMelodyPasses, [4, 2], "its stored links are kept")
    }
    func testLinkOnAlwaysShowsLinkedView() {
        // AMEND 1 §2.1: linked ⇔ withRhythm on, regardless of the melody chain's active flag (§8: a lit link never sits beside a split view).
        let sz = CGSize(width: 360, height: 400)
        XCTAssertTrue(euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: true, withRhythm: true).linked, "withRhythm on ⇒ linked even if melodyActive is somehow true")
        XCTAssertTrue(euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: false, withRhythm: true).linked)
        XCTAssertFalse(euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: false, withRhythm: false).linked, "withRhythm off ⇒ split")
    }
    func testValueStripLayout() {
        // AMEND 1 §3.3: value buttons share the width less the ⌫ (28) and its gap (4), clamped [26, 40]; the ⌫ sits sp4 after the last value.
        let wide = euclideousRestartValueStripLayout(width: 400, count: 6)
        XCTAssertEqual(wide.buttons.count, 6); XCTAssertEqual(wide.buttonW, 40, "clamped to 40 on a wide strip"); XCTAssertFalse(wide.under26)
        XCTAssertEqual(wide.backspace.width, 28); XCTAssertEqual(wide.backspace.height, 28)
        XCTAssertEqual(wide.backspace.minX, wide.buttons.last!.maxX + 4, "⌫ is sp4 after the last value")
        let mid = euclideousRestartValueStripLayout(width: 240, count: 6)   // (240 − 28 − 4 − 5·4)/6 = 31.33
        XCTAssertEqual(mid.buttonW, 188.0 / 6.0, accuracy: 1e-6); XCTAssertFalse(mid.under26)
        let narrow = euclideousRestartValueStripLayout(width: 150, count: 8)   // the share < 26
        XCTAssertEqual(narrow.buttonW, 26); XCTAssertTrue(narrow.under26, "§3.3: a share below 26 is reported")
    }
    func testCardLayoutStripRow() {
        // AMEND 1 §3.5: an open RHYTHM strip sits sp8 below the rhythm counts row and pushes the melody section down by 36 (28 + sp8).
        let sz = CGSize(width: 360, height: 420)
        let plain = euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: true, withRhythm: false)
        let openR = euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: true, withRhythm: false, openStrip: .rhythm)
        XCTAssertEqual(openR.stripRow.height, 28)
        XCTAssertEqual(openR.stripRow.minX, plain.rhythm.countChips[0].minX, "the strip starts at the counts' x")
        XCTAssertEqual(openR.stripRow.maxX, sz.width, "… to TW")
        XCTAssertEqual(openR.stripRow.minY, plain.rhythm.countChips[0].maxY + 8, "sp8 below the counts row")
        XCTAssertEqual(openR.melody.top, plain.melody.top + 36, "the melody section moved down by 28 + sp8")
        let openM = euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: true, withRhythm: false, openStrip: .melody)
        XCTAssertEqual(openM.melody.top, plain.melody.top, "the melody section is unmoved under a melody strip")
        XCTAssertEqual(openM.stripRow.minY, plain.melody.countChips[0].maxY + 8)
        XCTAssertGreaterThan(openM.contentBottom, plain.contentBottom, "a melody strip extends the content down")
        XCTAssertEqual(plain.stripRow, .zero, "no strip row when none open")
    }
    func testDeleteLinkEdit() {
        // AMEND 1 §3.4: ⌫ removes any slot (later links shift up).
        var a = pinned(); a.restartMelodyPasses = [2, 1, 3]; a.restartMelodyOn = true
        XCTAssertTrue(euclideousApplyRestartEdit(.deleteLink(rhythm: false, slot: 1), to: &a, lane: 0, pin: nil))
        XCTAssertEqual(a.restartMelodyPasses, [2, 3], "deleting slot 1 of [2,1,3] gives [2,3]")
        // deleting the only link makes the chain inactive and resets its stored links to [1]
        var b = pinned(); b.restartRhythmBars = [6]; b.restartRhythmOn = true
        XCTAssertTrue(euclideousApplyRestartEdit(.deleteLink(rhythm: true, slot: 0), to: &b, lane: 0, pin: nil))
        XCTAssertEqual(b.restartRhythmBars, [1]); XCTAssertFalse(b.restartRhythmOnResolved, "the only-link delete deactivates the chain")
    }
    func testEnteringThreeCountsIsFourEdits() {
        // AMEND 1 §7.4: from free — + (a 1), set it to 2, +, + → [2,1,1]; each is one edit (opening the strip between is UI, not an edit).
        var l = pinned()
        XCTAssertTrue(euclideousApplyRestartEdit(.addLink(rhythm: false), to: &l, lane: 0, pin: nil))
        XCTAssertTrue(euclideousApplyRestartEdit(.setLink(rhythm: false, slot: 0, value: 2), to: &l, lane: 0, pin: nil))
        XCTAssertTrue(euclideousApplyRestartEdit(.addLink(rhythm: false), to: &l, lane: 0, pin: nil))
        XCTAssertTrue(euclideousApplyRestartEdit(.addLink(rhythm: false), to: &l, lane: 0, pin: nil))
        XCTAssertEqual(l.restartMelodyPasses, [2, 1, 1])
    }
    func testAllRowLayout() {
        let W: CGFloat = 600, H: CGFloat = 46
        // §4.2 free: eight slots fill between "ALL" and the value; a 64 pt value sits trailing; no ruler, no chips.
        let free = euclideousAllRowLayout(width: W, height: H, count: 0)
        XCTAssertTrue(free.free); XCTAssertEqual(free.slots.count, 8); XCTAssertTrue(free.chips.isEmpty); XCTAssertEqual(free.ruler, .zero); XCTAssertNil(free.addBox)
        XCTAssertEqual(free.value.maxX, W - 12, accuracy: 1e-6); XCTAssertEqual(free.value.width, 64)
        XCTAssertEqual(free.slots.first!.minX, 12 + 52 + 6, accuracy: 1e-6, "slots start after ALL (52) + sp6")
        XCTAssertEqual(free.slots.last!.maxX, free.value.minX - 6, accuracy: 1e-6, "… filling to the value − sp6")
        // §4.3 set: the ruler fills to the value and shrinks by 40 (a chip's 36 + sp4) per added chip while the + is shown.
        let one = euclideousAllRowLayout(width: W, height: H, count: 1), two = euclideousAllRowLayout(width: W, height: H, count: 2)
        XCTAssertFalse(one.free); XCTAssertEqual(one.chips.count, 1); XCTAssertNotNil(one.addBox); XCTAssertEqual(one.ruler.height, 10)
        XCTAssertEqual(one.ruler.maxX, one.value.minX - 6, accuracy: 1e-6, "the ruler fills to the value − sp6")
        XCTAssertEqual(one.ruler.width - two.ruler.width, 40, accuracy: 1e-6, "one more chip ⇒ 40 narrower")
        for c in 1..<5 {
            let a = euclideousAllRowLayout(width: W, height: H, count: c), b = euclideousAllRowLayout(width: W, height: H, count: c + 1)
            XCTAssertEqual(a.ruler.width - b.ruler.width, 40, accuracy: 1e-6, "\(c)→\(c+1) shrinks 40")
        }
        let six = euclideousAllRowLayout(width: W, height: H, count: 6)
        XCTAssertNil(six.addBox, "no + at six links"); XCTAssertGreaterThan(six.ruler.width, 0); XCTAssertEqual(six.ruler.maxX, six.value.minX - 6, accuracy: 1e-6, "the ruler still fills to the value at six")
        // §4.3 report: a narrow row drops the ruler below its 80 pt minimum
        let narrow = euclideousAllRowLayout(width: 360, height: H, count: 6)
        XCTAssertEqual(narrow.rulerUnder80, narrow.ruler.width < 80)
    }
    func testNotchKeepDropsCrowdedNotches() {
        // AMEND 1 §5.1/§2.8: a notch is dropped when it is under 3 pt from the previous KEPT one.
        var last = -CGFloat.greatestFiniteMagnitude
        let a = euclideousNotchKeep(x: 10, lastKept: last); XCTAssertTrue(a.keep); last = a.lastKept
        let b = euclideousNotchKeep(x: 12, lastKept: last); XCTAssertFalse(b.keep, "2 pt apart is dropped"); last = b.lastKept
        XCTAssertEqual(last, 10, "a dropped notch doesn't advance the last-kept x")
        let c = euclideousNotchKeep(x: 13, lastKept: last); XCTAssertTrue(c.keep, "3 pt from the last KEPT is kept"); last = c.lastKept
        XCTAssertEqual(last, 13)
    }
    func testSplitLabelsAlignToTileAtX10() {
        // AMEND 1 §5.2: split row labels at x 10 (the tile's label x), their controls from x 64; linked rows unchanged (x 0).
        let sz = CGSize(width: 440, height: 400)
        let split = euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: true, withRhythm: false)
        XCTAssertEqual(split.rhythm.labelColumn.minX, 10); XCTAssertEqual(split.melody.labelColumn.minX, 10)
        XCTAssertEqual(split.rhythm.chips.first!.minX, 64); XCTAssertEqual(split.melody.chips.first!.minX, 64)
        XCTAssertEqual(split.rhythm.countChips.first!.minX, 64, "count rows start at x 64 too")
        XCTAssertEqual(EuclideousResetsTileMetrics.labelX, 10, "the tile's label x the split rows align to")
        let linked = euclideousResetsCardLayoutV3(size: sz, rhythmActive: true, melodyActive: false, withRhythm: true)
        XCTAssertEqual(linked.rhythm.chips.first!.minX, 0, "linked controls from x 0")
    }
    func testEveryVoiceOverLabel() {
        // AMEND 1 §6.1: the chip reads "Every N <unit>", no "link N", no hint.
        XCTAssertEqual(EuclideousRestartEditorAX.every(value: 2, unitWord: "bar"), "Every 2 bars")
        XCTAssertEqual(EuclideousRestartEditorAX.every(value: 1, unitWord: "bar"), "Every 1 bar")
        XCTAssertEqual(EuclideousRestartEditorAX.every(value: 3, unitWord: "pass"), "Every 3 passes")
        XCTAssertEqual(EuclideousRestartEditorAX.every(value: 4, unitWord: "hit"), "Every 4 hits")
    }
    func testStripLadders() {
        // AMEND 1 §7.5: the strip shows the unit's valid values — HIT 1…8, BAR/PASS {1,2,3,4,6,8}, ALL {1,2,3,4,6,8,12,16}.
        XCTAssertEqual(euclideousRestartLinkLadder(hit: true).map { Int($0) }, [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(euclideousRestartLinkLadder(hit: false).map { Int($0) }, [1, 2, 3, 4, 6, 8])
        XCTAssertEqual(euclideousAllChainLadder, [1, 2, 3, 4, 6, 8, 12, 16])
    }
    /// §3 interaction: the count-chip drag helper, the wrap, and "any FREE-row edit turns it live".
    func testTest31TheCountChipDragWrapAndFreeRowWaking() {
        // the drag helper: 6 pt to begin, 12 pt a step, up increases, clamped to the ladder's ends
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 2, translationY: 0, hit: false), 2, "under 6 pt: no change")
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 2, translationY: -6, hit: false), 3, "one step up at 6 pt (2 → 3)")
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 2, translationY: -18, hit: false), 4, "two steps (2 → 3 → 4)")
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 4, translationY: -6, hit: false), 6, "the non-HIT ladder skips 5 (4 → 6)")
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 4, translationY: -6, hit: true), 5, "the HIT ladder includes 5 (4 → 5)")
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 2, translationY: 6, hit: false), 1, "down one step (2 → 1)")
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 1, translationY: 200, hit: false), 1, "clamped at the bottom")
        XCTAssertEqual(euclideousRestartCountChipDragValue(startValue: 8, translationY: -200, hit: true), 8, "clamped at the top")
        // .setLink snaps to the ladder and wakes a switched-off (FREE) row
        var d = pinned(); d.restartRhythmBars = [2]; d.restartRhythmOn = false
        XCTAssertTrue(euclideousApplyRestartEdit(.setLink(rhythm: true, slot: 0, value: 6), to: &d, lane: 0, pin: nil))
        XCTAssertEqual(d.restartRhythmBars, [6]); XCTAssertTrue(d.restartRhythmOnResolved, "a drag on a FREE row turns it live")
        XCTAssertFalse(euclideousApplyRestartEdit(.setLink(rhythm: true, slot: 0, value: 6), to: &d, lane: 0, pin: nil), "setting the same value is a no-op (one undo step, no redundant write)")
        // a unit tap on an empty free chain activates it with a 1 (index 2 = HIT, differs from the PASS default so it wakes)
        var u = pinned()
        XCTAssertTrue(euclideousApplyRestartEdit(.unit(rhythm: false, index: 2), to: &u, lane: 0, pin: nil))
        XCTAssertEqual(u.restartMelodyUnit, .hit); XCTAssertEqual(u.restartMelodyPasses, [1]); XCTAssertTrue(u.restartMelodyOnResolved, "a unit tap woke the empty chain")
        // the only link is never removed by a long-press
        var one = pinned(); one.restartRhythmBars = [3]; one.restartRhythmOn = true
        XCTAssertFalse(euclideousApplyRestartEdit(.removeLink(rhythm: true, slot: 0), to: &one, lane: 0, pin: nil), "the only link stays"); XCTAssertEqual(one.restartRhythmBars, [3])
    }
    func testTheFirstEditOfAnUnpinnedLanePinsItsChainsInTheSameStep() {
        var l = EuclidLine()   // a pre-feature lane: both chains nil
        XCTAssertFalse(l.usesRestartChains)
        let pin = (rhythm: EuclideousRestartChain.from([2, 1]), melody: EuclideousRestartChain.from([4]))
        XCTAssertTrue(euclideousApplyRestartEdit(.withRhythm, to: &l, lane: 0, pin: pin))
        XCTAssertEqual(l.restartRhythmBars, [2, 1]); XCTAssertEqual(l.restartMelodyPasses, [4]); XCTAssertTrue(l.restartMelodyWithRhythmResolved)
        // an edit that changes nothing leaves even the pin undone — no step is recorded for it
        var untouched = EuclidLine()
        XCTAssertFalse(euclideousApplyRestartEdit(.source(rhythm: true, lane: 2), to: &untouched, lane: 0, pin: nil))
    }

    // MARK: test 18 — the timeline

    func testTheTimelineWindowsLabelsAndMarks() {
        let units: [(String, Bool)] = [("bar", true), ("pass", true), ("riff", true), ("hit", false)]
        for (word, rhythm) in units {
            let chain = EuclideousRestartChain.from([2, 1, 1])
            let t0 = euclideousRestartTimeline(chain: chain, active: true, unitWord: word, current: 0, rhythm: rhythm)
            XCTAssertEqual(t0.axisLabel, word.uppercased(), "§2.2: the axis label is the unit only"); XCTAssertEqual(t0.windowStart, 0); XCTAssertEqual(t0.currentCell, 0)
            // [2,1,1] restarts at units 0, 2, 3, then 4, 6, 7, 8, 10, 11, 12, 14, 15 …
            XCTAssertEqual(t0.cells.enumerated().filter { $0.element.isMark }.map { $0.offset }, [0, 2, 3, 4, 6, 7, 8, 10, 11, 12, 14, 15], word)
            // the shade: the window's first cell is high; it switches at each later mark
            XCTAssertEqual(t0.cells.map { $0.shadeHigh }, [true, true, false, true, false, false, true, false, true, true, false, true, false, false, true, false], word)
        }
        let t2 = euclideousRestartTimeline(chain: EuclideousRestartChain.from([2, 1, 1]), active: true, unitWord: "pass", current: 20, rhythm: true)
        XCTAssertEqual(t2.axisLabel, "PASS"); XCTAssertEqual(t2.windowStart, 16, "the window still advances past the first 16"); XCTAssertEqual(t2.currentCell, 4)
        XCTAssertEqual(euclideousRestartTimeline(chain: .from([3]), active: true, unitWord: "hit", current: 40, rhythm: false).axisLabel, "HIT")
        XCTAssertEqual(euclideousRestartTimeline(chain: .from([1]), active: true, unitWord: "riff", current: 5, rhythm: true).cells.filter { $0.isMark }.count, 16, "[1] marks every cell")
        // inactive: every cell flat, nothing to speak
        let off = euclideousRestartTimeline(chain: EuclideousRestartChain.from([2]), active: false, unitWord: "bar", current: 3, rhythm: true)
        XCTAssertTrue(off.cells.allSatisfy { !$0.isMark }); XCTAssertEqual(off.spoken, "No restarts")
        XCTAssertEqual(euclideousRestartTimeline(chain: .from([1]), active: true, unitWord: "riff", current: 0, rhythm: true).spoken, "Rhythm restarts at riffs 1, 2, 3, 4, …")
    }
    func testTheCurrentUnitFromTheScheduleForEveryUnit() {
        var a = EuclidLine(target: 0, pulses: 3, steps: 8); a.rate = .r1_8; a.restartRhythmBars = [1]; a.restartRhythmUnit = .riff; a.restartRhythmSource = 0
        var b = EuclidLine(target: 0, pulses: 5, steps: 12); b.rate = .r1_16; b.restartRhythmBars = []; b.restartMelodyPasses = []
        let lines = [a, b, EuclidLine(), EuclidLine()].map { l -> EuclidLine in var x = l; if x.restartRhythmBars == nil { x.restartRhythmBars = [] }; x.restartMelodyPasses = x.restartMelodyPasses ?? []; return x }
        let set = euclideousRestartScheduleSet(lines: lines, barBeats: 4, defaultRateBeats: 0.25, riffColumns: 8)
        let s = euclideousRestartSettings(line: lines[0], lane: 0)
        func unit(_ rhythm: Bool, _ st: EuclideousRestartSettings, beat: Double) -> Int { euclideousRestartCurrentUnit(rhythm: rhythm, settings: st, ownLane: 0, beat: beat, barBeats: 4, set: set) }
        XCTAssertEqual(unit(true, s, beat: 9.9), 0, "RIFF: the lane's riff completes at 9.5 → the event is at 10, so before 10 none have completed")
        XCTAssertEqual(unit(true, s, beat: 10.1), 1); XCTAssertEqual(unit(true, s, beat: 20.1), 2)
        var bar = s; bar.rhythmUnit = .bar
        XCTAssertEqual(unit(true, bar, beat: 9.9), 2, "BAR: the bar holding now"); XCTAssertEqual(unit(true, bar, beat: 16.0), 4)
        var pass = s; pass.rhythmUnit = .pass; pass.rhythmSource = 1
        XCTAssertEqual(unit(true, pass, beat: 7.0), 2, "PASS: lane 2's pass index (a pass every 3 beats)")
        var hit = s; hit.melodyUnit = .hit
        XCTAssertEqual(unit(false, hit, beat: 0.1), 0, "HIT: never below 0 (one hit played → cell 0)"); XCTAssertEqual(unit(false, hit, beat: 1.6), 1, "two hits played → cell 1")
        XCTAssertEqual(euclideousRestartCurrentUnit(rhythm: true, settings: s, ownLane: 0, beat: 50, barBeats: 4, set: nil), 0, "no schedule yet reads 0")
    }

    // MARK: test 19 — geometry

    func testTheEditorsFramesAtTheReference() {
        typealias M = EuclideousRestartEditorMetricsV2
        let f = euclideousRestartEditorFramesV2(size: CGSize(width: 338.5, height: 208))
        XCTAssertEqual(f.header, CGRect(x: 8, y: 8, width: 322.5, height: 20)); XCTAssertEqual(f.rightWidth, 262.5, accuracy: 1e-9); XCTAssertTrue(f.showsTimelines); XCTAssertTrue(f.row1Fits)
        // §2.2: RHYTHM y32–106, link row y108–128, MELODY y130–204
        XCTAssertEqual(f.rhythm.top, 32); XCTAssertEqual(f.melody.top, 130); XCTAssertEqual(f.melody.top + M.sectionH, 204, "ends at y 204")
        XCTAssertEqual(f.linkButton, CGRect(x: 8, y: 108, width: 34, height: 20), "the WITH RHYTHM button in the label column")
        XCTAssertEqual(f.linkLine, CGRect(x: 68, y: 117, width: 262.5, height: 2), "the tie line across the right block")
        for sec in [f.rhythm, f.melody] {
            XCTAssertEqual(sec.labelColumn, CGRect(x: 8, y: sec.top, width: 56, height: 24))
            XCTAssertEqual(sec.freePill, CGRect(x: 68, y: sec.top, width: 40, height: 24), "the FREE pill at the head of row 1")
            XCTAssertEqual(sec.chips.map { $0.minX }, [116, 160, 204], "the three unit chips, after the FREE pill"); XCTAssertTrue(sec.chips.allSatisfy { $0.width == 40 && $0.height == 24 })
            XCTAssertEqual(sec.sources.map { $0.minX }, [246.5, 268.5, 290.5, 312.5], "the source squares, right-aligned"); XCTAssertTrue(sec.sources.allSatisfy { $0.width == 18 && $0.height == 24 }); XCTAssertEqual(sec.sources.last!.maxX, 330.5)
            XCTAssertEqual(sec.countChips.map { $0.minX }, [68, 116, 164, 212], "the fixed 44 pt count-chip slots"); XCTAssertTrue(sec.countChips.allSatisfy { $0.width == 44 && $0.height == 28 && $0.minY == sec.top + 28 })
            // the + box sits at count-chip slot `count`, 28 wide
            XCTAssertEqual(sec.addBox(count: 0), CGRect(x: 68, y: sec.top + 28, width: 28, height: 28)); XCTAssertEqual(sec.addBox(count: 2), CGRect(x: 164, y: sec.top + 28, width: 28, height: 28))
            XCTAssertNil(sec.addBox(count: 4), "no + box at four links")
            XCTAssertEqual(sec.axisLabel, CGRect(x: 8, y: sec.top + 60, width: 56, height: 14))
            XCTAssertEqual(sec.cells.count, 16); XCTAssertEqual(sec.cells[0].width, 14.53125, accuracy: 1e-9, "(262.5 − 30) ÷ 16 = 14.53"); XCTAssertEqual(sec.cells[1].minX - sec.cells[0].maxX, 2, accuracy: 1e-9)
            XCTAssertTrue(sec.cells.allSatisfy { $0.height == 14 && $0.minY == sec.top + 60 }); XCTAssertEqual(sec.cells.last!.maxX, 330.5, accuracy: 1e-9)
        }
        XCTAssertFalse(f.clipsBottom)
    }
    func testTheEditorAtZoneTotals208And172AndTheLiveSizes() {
        let tall = euclideousRestartEditorFramesV2(size: CGSize(width: 338.5, height: 229))
        XCTAssertTrue(tall.showsTimelines); XCTAssertEqual(tall.rhythm.top, 32 + 10.5, accuracy: 1e-9); XCTAssertEqual(tall.melody.top, 130 + 21, accuracy: 1e-9, "the 21 pt over the reference is shared above RHYTHM and before MELODY")
        XCTAssertEqual(tall.melody.top + 74, 229 - 4, accuracy: 1e-9, "the bottom padding stays 4")
        let under = euclideousRestartEditorFramesV2(size: CGSize(width: 338.5, height: 207))
        XCTAssertFalse(under.showsTimelines, "under 208: each section's timeline (and the row before it) is dropped"); XCTAssertTrue(under.rhythm.cells.isEmpty); XCTAssertNil(under.rhythm.axisLabel)
        XCTAssertEqual(under.rhythm.top, 32); XCTAssertEqual(under.melody.top, 32 + 56 + 2 + 20 + 2, "RHYTHM 56 tall, link row 20, 2 pt gaps")
        let compact = euclideousRestartEditorFramesV2(size: CGSize(width: 338.5, height: 172))
        XCTAssertFalse(compact.clipsBottom, "the editor then needs 172"); XCTAssertEqual(compact.melody.top + 56 + 4, 172, accuracy: 1e-9)
        XCTAssertTrue(euclideousRestartEditorFramesV2(size: CGSize(width: 338.5, height: 171)).clipsBottom, "below that its bottom edge clips")
        // the sizes the page gives it
        let land = euclideousRestartEditorFramesV2(size: CGSize(width: 360.67, height: 229)), port = euclideousRestartEditorFramesV2(size: CGSize(width: 367, height: 229.67))
        XCTAssertEqual(land.rightWidth, 360.67 - 8 - 68, accuracy: 1e-9); XCTAssertEqual(land.rhythm.cells[0].width, (land.rightWidth - 30) / 16, accuracy: 1e-9)
        XCTAssertEqual(land.rhythm.sources.last!.maxX, 360.67 - 8, accuracy: 1e-9, "the source squares stay at the trailing edge"); XCTAssertTrue(land.row1Fits); XCTAssertTrue(port.row1Fits)
        let narrow = euclideousRestartEditorFramesV2(size: CGSize(width: 300, height: 229))
        XCTAssertFalse(narrow.row1Fits, "RW below 260 is reported, never shrunk"); XCTAssertEqual(narrow.rhythm.chips[0].width, 40)
    }
    /// RESETS TAB §1.7/§1.8: the RESETS card's body at every page layout the layout tests pin (card height − chromeH 68, card width − 20), and what the card layout does there. The full layout fits everywhere the page draws; the `.restartEditor` floor tracks it.
    func testTheEditorSizeAtEveryPageLayout() {
        var rows: [String] = []
        for v in [CGSize(width: 1190, height: 726), CGSize(width: 1400, height: 900), CGSize(width: 814, height: 1102), CGSize(width: 1000, height: 1300), CGSize(width: 744, height: 1133), CGSize(width: 1024, height: 768), CGSize(width: 1366, height: 1024)] {
            let lay = euclideousPageLayout(size: v)
            let box = lay.laneBox
            let ed = CGSize(width: EuclideousLaneCardMetrics.innerWidth(cardWidth: box.width), height: EuclideousLaneCardMetrics.contentAreaH(cardHeight: box.height))
            let f = euclideousRestartEditorFramesV2(size: ed)
            // RESETS TAB (2026-11-13): the controls moved from the overlay editor onto the card, so the `.restartEditor` floor now tracks the CARD layout, not the editor frames (which are no longer drawn — printed only as a reference).
            let card = euclideousResetsCardLayout(size: ed)
            rows.append("view \(Int(v.width))×\(Int(v.height)) card \(String(format: "%.2f×%.2f", box.width, box.height)) body \(String(format: "%.2f×%.2f", ed.width, ed.height)) case \(card.appliedCase) row1Fits \(card.row1Fits) (editor row1Fits \(f.row1Fits) rightW \(String(format: "%.2f", f.rightWidth)))")
            XCTAssertEqual(card.appliedCase, .full, "the RESETS card's full layout fits at every page layout the page draws: \(rows.last!)")
            XCTAssertEqual(lay.floors.contains(.restartEditor), !card.row1Fits || card.appliedCase == .cantFit, "the page's floors report exactly what the RESETS card layout says: \(rows.last!)")
        }
        print("RESTART UNITS editor sizes:\n" + rows.joined(separator: "\n"))
    }

    // MARK: adversarial review (2026-11-04)

    /// "Remove link" is ONE edit: the neighbouring link keeps its value (the old walk of taps stepped it on: [2, 3] → [4]). §3: it never removes the ONLY link (the chain is turned off with the FREE pill, not by emptying it).
    func testRemoveLinkRemovesExactlyThatLinkAndNothingElse() {
        var l = EuclidLine(); l.restartRhythmBars = [2, 3]; l.restartRhythmOn = true
        XCTAssertTrue(euclideousApplyRestartEdit(.removeLink(rhythm: true, slot: 0), to: &l, lane: 0, pin: nil))
        XCTAssertEqual(l.restartRhythmBars, [3]); XCTAssertEqual(l.restartRhythmOn, true, "the switch stays on while a link remains")
        XCTAssertFalse(euclideousApplyRestartEdit(.removeLink(rhythm: true, slot: 0), to: &l, lane: 0, pin: nil), "§3: the only link is never removed")
        XCTAssertEqual(l.restartRhythmBars, [3]); XCTAssertEqual(l.restartRhythmOn, true, "and the chain stays on")
        var m = EuclidLine(); m.restartMelodyPasses = [5, 7]; m.restartMelodyUnit = .hit; m.restartMelodyOn = true
        XCTAssertTrue(euclideousApplyRestartEdit(.removeLink(rhythm: false, slot: 1), to: &m, lane: 1, pin: nil))
        XCTAssertEqual(m.restartMelodyPasses, [5], "a HIT link keeps its value")
    }
    /// The lane's own square is stored as nil (the default), so a source set back to the lane's own is the same document as one never set.
    func testTheLanesOwnSourceIsStoredAsNilAndSoCannotLookLikeALockDeviation() {
        var l = EuclidLine(); l.restartRhythmBars = [1]; l.restartRhythmUnit = .riff
        let f = LaneLockFields(line: l)
        euclideousApplyRestartEdit(.source(rhythm: true, lane: 2), to: &l, lane: 2, pin: nil)   // lane 3's own square: already selected — no edit
        XCTAssertNil(l.restartRhythmSource)
        euclideousApplyRestartEdit(.source(rhythm: true, lane: 0), to: &l, lane: 2, pin: nil)
        XCTAssertEqual(l.restartRhythmSource, 0); XCTAssertTrue(euclideousLockDeviated(line: l, from: f), "lane 1's riff is a different restart")
        euclideousApplyRestartEdit(.source(rhythm: true, lane: 2), to: &l, lane: 2, pin: nil)   // back to the lane's own
        XCTAssertNil(l.restartRhythmSource, "stored as nil, not as an explicit own lane"); XCTAssertFalse(euclideousLockDeviated(line: l, from: f))
    }

    // MARK: AMEND 2 — the reset buttons (§2 / §5)
    private func lit(_ l: EuclidLine, lane: Int = 0) -> (lane: Bool, rhythm: Bool, melody: Bool) { euclideousResetsButtonsLit(euclideousRestartSettings(line: l, lane: lane)) }
    private func tap(_ b: EuclideousResetsButton, _ l: EuclidLine, lane: Int = 0) -> EuclidLine { var m = l; euclideousApplyResetsButton(b, to: &m, lane: lane); return m }

    func testResetsButtonLitStates() {   // §5.1 / §1.3
        XCTAssertFalse(lit(pinned()).lane || lit(pinned()).rhythm || lit(pinned()).melody, "none lit = free")
        var r = pinned(); r.restartRhythmBars = [2]; r.restartRhythmOn = true
        XCTAssertEqual([lit(r).lane, lit(r).rhythm, lit(r).melody], [false, true, false], "RHYTHM: withRhythm off + active rhythm")
        var la = r; la.restartMelodyWithRhythm = true
        XCTAssertEqual([lit(la).lane, lit(la).rhythm, lit(la).melody], [true, false, false], "LANE: withRhythm on + active rhythm")
        var me = pinned(); me.restartMelodyPasses = [2]; me.restartMelodyOn = true
        XCTAssertEqual([lit(me).lane, lit(me).rhythm, lit(me).melody], [false, false, true], "MELODY: active melody")
        var both = r; both.restartMelodyPasses = [3]; both.restartMelodyOn = true
        XCTAssertEqual([lit(both).lane, lit(both).rhythm, lit(both).melody], [false, true, true], "RHYTHM + MELODY can both be lit")
    }
    func testResetsFromNone() {   // §5.2
        let la = tap(.lane, pinned())
        XCTAssertEqual(la.restartRhythmChainResolved.links, [1]); XCTAssertTrue(la.restartMelodyWithRhythmResolved); XCTAssertTrue(lit(la).lane)
        XCTAssertEqual(euclideousResetsButtonStripTarget(.lane, line: pinned(), lane: 0)?.rhythm, true, "LANE from none opens the rhythm strip")
        let r = tap(.rhythm, pinned())
        XCTAssertEqual(r.restartRhythmChainResolved.links, [1]); XCTAssertFalse(r.restartMelodyWithRhythmResolved); XCTAssertTrue(lit(r).rhythm)
        XCTAssertEqual(euclideousResetsButtonStripTarget(.rhythm, line: pinned(), lane: 0)?.rhythm, true)
        let m = tap(.melody, pinned())
        XCTAssertEqual(m.restartMelodyChainResolved.links, [1]); XCTAssertFalse(m.restartMelodyWithRhythmResolved); XCTAssertTrue(lit(m).melody)
        XCTAssertEqual(euclideousResetsButtonStripTarget(.melody, line: pinned(), lane: 0)?.rhythm, false)
    }
    func testResetsLaneCarryOver() {   // §5.3
        var lane = pinned(); lane.restartRhythmBars = [2, 1, 1]; lane.restartRhythmUnit = .bar; lane.restartRhythmOn = true; lane.restartMelodyWithRhythm = true
        let r = tap(.rhythm, lane)   // LANE [2,1,1] BAR → RHYTHM: rhythm kept, melody free, no strip
        XCTAssertEqual(r.restartRhythmChainResolved.links, [2, 1, 1]); XCTAssertEqual(r.restartRhythmUnitResolved, .bar)
        XCTAssertEqual([lit(r).rhythm, lit(r).melody, lit(r).lane], [true, false, false]); XCTAssertNil(euclideousResetsButtonStripTarget(.rhythm, line: lane, lane: 0))
        var lp = pinned(); lp.restartRhythmBars = [2, 1, 1]; lp.restartRhythmUnit = .pass; lp.restartRhythmSource = 1; lp.restartRhythmOn = true; lp.restartMelodyWithRhythm = true
        let mp = tap(.melody, lp)   // LANE [2,1,1] PASS of lane 2 → MELODY: melody PASS of lane 2, rhythm free
        XCTAssertEqual(mp.restartMelodyChainResolved.links, [2, 1, 1]); XCTAssertEqual(mp.restartMelodyUnitResolved, .pass); XCTAssertEqual(mp.restartMelodySourceResolved(ownLane: 0), 1)
        XCTAssertTrue(lit(mp).melody); XCTAssertFalse(lit(mp).rhythm)
        var lr = pinned(); lr.restartRhythmBars = [1]; lr.restartRhythmUnit = .riff; lr.restartRhythmOn = true; lr.restartMelodyWithRhythm = true
        let mr = tap(.melody, lr)   // LANE RIFF [1] → MELODY: melody BAR [1]
        XCTAssertEqual(mr.restartMelodyUnitResolved, .bar); XCTAssertEqual(mr.restartMelodyChainResolved.links, [1])
    }
    func testResetsToLane() {   // §5.4
        var l = pinned(); l.restartRhythmBars = [2]; l.restartRhythmUnit = .bar; l.restartRhythmOn = true
        l.restartMelodyPasses = [3]; l.restartMelodyUnit = .hit; l.restartMelodyOn = true
        let la = tap(.lane, l)   // RHYTHM BAR [2] + MELODY HIT [3] → LANE: rhythm [2], withRhythm on, melody inactive w/ [3] kept
        XCTAssertEqual(la.restartRhythmChainResolved.links, [2]); XCTAssertEqual(la.restartRhythmUnitResolved, .bar); XCTAssertTrue(la.restartMelodyWithRhythmResolved)
        XCTAssertTrue(lit(la).lane); XCTAssertFalse(lit(la).melody); XCTAssertEqual(la.restartMelodyPasses, [3], "melody keeps its stored [3]")
        var m = pinned(); m.restartMelodyPasses = [3]; m.restartMelodyUnit = .hit; m.restartMelodyOn = true
        XCTAssertEqual(tap(.lane, m).restartRhythmChainResolved.links, [3], "MELODY HIT [3] alone → LANE: rhythm BAR [3]")
        XCTAssertEqual(tap(.lane, m).restartRhythmUnitResolved, .bar)
        var h = pinned(); h.restartMelodyPasses = [5]; h.restartMelodyUnit = .hit; h.restartMelodyOn = true
        XCTAssertEqual(tap(.lane, h).restartRhythmChainResolved.links, [6], "§2.5: a HIT 5 → BAR 6")
    }
    func testResetsLitOff() {   // §5.5
        var la = pinned(); la.restartRhythmBars = [2, 1, 1]; la.restartRhythmOn = true; la.restartMelodyWithRhythm = true
        let off = tap(.lane, la)
        XCTAssertEqual(off.restartRhythmBars, [1]); XCTAssertFalse(off.restartRhythmOnResolved); XCTAssertTrue(off.restartMelodyWithRhythmResolved, "withRhythm stays on")
        XCTAssertFalse(lit(off).lane || lit(off).rhythm || lit(off).melody, "LANE off leaves none lit")
        XCTAssertNil(euclideousResetsButtonStripTarget(.lane, line: la, lane: 0))
        var m = pinned(); m.restartMelodyPasses = [4]; m.restartMelodyOn = true
        let mOff = tap(.melody, m)
        XCTAssertEqual(mOff.restartMelodyPasses, [1]); XCTAssertFalse(mOff.restartMelodyOnResolved)
    }
}
