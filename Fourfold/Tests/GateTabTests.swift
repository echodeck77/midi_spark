// GATE TAB (2026-12-09) tests 15–18 (UI half) and §6 VoiceOver: the GATE tab is the VELOCITY tab frame for frame, its SHORT / LONG
// keys and stops, the tiles, the strip, the removals, and the spoken strings. Spec: Docs/ferry-gate-tab.md.
import XCTest
import CoreGraphics
import AppKit

final class GateTabTests: XCTestCase {
    private var repo: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    private func source(_ path: String) throws -> String { try String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8) }

    // MARK: 15 — the GATE tab is the VELOCITY tab, frame for frame

    /// §3.2: one view, one layout — the GATE case mounts the VELOCITY tab's own builder with `gate: true`, so every frame is `euclideousVelTabV2Layout`'s.
    /// The layout is checked inside every card area (VelocityTabV2Tests pins the frames themselves), and the slider frames carry SHORT / LONG
    /// exactly where LEVEL / ACCENT sit.
    func testGateTabUsesTheVelocityTabsFrames() throws {
        let page = try source("Fourfold/UI/EuclideousPage.swift")
        XCTAssertTrue(page.contains("case .gate:\n            // GATE TAB §3.2 (2026-12-09): both modes — the VELOCITY tab frame for frame on the gate walks and SHORT / LONG.\n            drumVelTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth, gate: true)"),
                      "the GATE tab is the VELOCITY tab's builder")
        for (name, w, h) in DrumKitTabCardTests.cardAreas() {
            let L = euclideousVelTabV2Layout(width: w, height: h)
            let card = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: -0.01, dy: -0.01)
            for r in L.allFrames { XCTAssertTrue(card.contains(r), "\(name): inside the card") }
            // §3.4: SHORT on the LEVEL track, LONG on the ACCENT track — 20 stops over each track's height
            for track in [L.levelTrack, L.accentTrack] {
                let hgt = track.height
                XCTAssertEqual(euclideousGateSliderY(.s64t, height: hgt), hgt, accuracy: 1e-9, "\(name): the shortest stop at the bottom")
                XCTAssertEqual(euclideousGateSliderY(.next, height: hgt), 0, accuracy: 1e-9, "\(name): NEXT at the top")
                for s in EuclideousGateStop.allCases {
                    XCTAssertEqual(euclideousGateSliderStop(y: euclideousGateSliderY(s, height: hgt), height: hgt), s, "\(name): a drag to \(s.label)'s y lands on it")
                }
            }
        }
    }

    // MARK: 16 — SHORT / LONG keys, stops and labels

    func testShortLongKeysPushEachOtherAndTheLabelsFit() {
        // §3.4: SHORT never above LONG — a SHORT drag above LONG pushes LONG up; a LONG drag below SHORT pushes SHORT down
        XCTAssertEqual(euclideousGateSetShort(.s4, short: .s16, long: .s8).long, .s4)
        XCTAssertEqual(euclideousGateSetShort(.s32, short: .s16, long: .s8).long, .s8)
        XCTAssertEqual(euclideousGateSetLong(.s32, short: .s16, long: .s8).short, .s32)
        XCTAssertEqual(euclideousGateSetLong(.bar, short: .s16, long: .s8).short, .s16)
        XCTAssertEqual(EuclideousGateStop.allCases.count, 20, "20 stops")
        // §3.4: the value font fits the widest label ("1/64T", "1/32T", "NEXT") in the 40-wide value column, never below 9 pt
        let valueW: CGFloat = 40
        let fs = euclideousGateValueFont(columnWidth: valueW)
        XCTAssertGreaterThanOrEqual(fs, 9)
        let font = NSFont.monospacedSystemFont(ofSize: fs, weight: .heavy)
        var widest: (String, CGFloat) = ("", 0)
        for s in EuclideousGateStop.allCases {
            let w = (s.label as NSString).size(withAttributes: [.font: font]).width
            if w > widest.1 { widest = (s.label, w) }
            XCTAssertLessThanOrEqual(w, valueW, "\(s.label) at \(fs) pt is \(w) wide")
        }
        print(String(format: "GATE TAB value font: %.0f pt; widest label %@ = %.1f pt of %.0f", fs, widest.0, widest.1, valueW))
        // the band: SHORT…LONG, at least 2 tall
        let b = euclideousGateBand(short: .s16, long: .s16, height: 200)
        XCTAssertGreaterThanOrEqual(b.upperBound - b.lowerBound, 2)
        let wide = euclideousGateBand(short: .s64t, long: .next, height: 200)
        XCTAssertEqual(wide.lowerBound, 0, accuracy: 1e-9); XCTAssertEqual(wide.upperBound, 200, accuracy: 1e-9)
        // the meter: nothing before a note, the stop's height after, never a zero-height bar
        XCTAssertEqual(euclideousGateMeterFraction(nil), 0)
        XCTAssertEqual(euclideousGateMeterFraction(.next), 1, accuracy: 1e-9)
        XCTAssertGreaterThan(euclideousGateMeterFraction(.s64t), 0)
    }

    // MARK: 17 — tiles and strip

    func testTilesShowEightByFourAndTheStripHasGate() {
        for (w, h) in [(CGFloat(120), CGFloat(30)), (160, 40), (90, 28)] {
            let g = euclideousVelGateTileGeometry(width: w, height: h)
            let tile = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: -0.01, dy: -0.01)
            for c in 0..<8 { for r in 1...4 {
                XCTAssertTrue(tile.contains(g.cell(col: c, row: r)), "\(w)×\(h): cell \(c),\(r) inside the tile")
                if let l = g.line(col: c, row: r, level: r) { XCTAssertTrue(g.cell(col: c, row: r).insetBy(dx: -0.01, dy: -0.01).contains(l.rect), "the length line inside its cell") }
            } }
            XCTAssertLessThan(g.cell(col: 0, row: 4).minY, g.cell(col: 0, row: 1).minY, "row 4 on top")
            XCTAssertLessThan(g.cell(col: 0, row: 1).maxX, g.cell(col: 1, row: 1).minX + 0.01, "columns left to right")
            XCTAssertNotNil(g.playhead(column: 3, height: h)); XCTAssertNil(g.playhead(column: -1, height: h)); XCTAssertNil(g.playhead(column: 8, height: h))
        }
        // §3.1: GATE after VELOCITY in both modes
        let mel = euclideousLaneStripOrder(), dr = euclideousLaneStripOrder(drum: true)
        XCTAssertEqual(mel.firstIndex(of: .gate), mel.firstIndex(of: .velocity).map { $0 + 1 })
        XCTAssertEqual(dr.firstIndex(of: .gate), dr.firstIndex(of: .riff).map { $0 + 1 }, "DRUM: after its VELOCITY (the .riff case)")
        XCTAssertEqual(EuclideousPageTab.gate.rawValue, 10); XCTAssertEqual(EuclideousTabKind.gate.rawValue, 10)
        XCTAssertEqual(EuclideousPageTab.gate.label, "GATE"); XCTAssertEqual(EuclideousPageTab.gate.label(drum: true), "GATE")
    }

    // MARK: 18 — removals (UI half; the engine half is GateEngineTests.testMixGateIsInertAndMixVelStillScales)

    func testMixGateTilesAndTheFXPanelAreGone() throws {
        let mix = try source("Fourfold/UI/MixPanelV2Views.swift")
        XCTAssertFalse(mix.contains("EuclideousMixV2FieldTile(kind: .gate"), "§5.2: no MIX GATE tile on MELODIC or DRUM rows")
        XCTAssertTrue(mix.contains("EuclideousMixV2FieldTile(kind: .velocity"), "MIX VEL stays")
        let page = try source("Fourfold/UI/EuclideousPage.swift")
        let fxCase = page.range(of: "            case .fx:\n").map { String(page[$0.upperBound...].prefix(600)) } ?? ""
        XCTAssertFalse(fxCase.contains("fxTab("), "§5.1: the FX panel is not mounted")
        // §5.3: MIN NOTE on the settings page, kept across preset loads
        let sheet = try source("Fourfold/UI/EuclideousSettingsSheet.swift")
        XCTAssertTrue(sheet.contains("block(name: \"MIN NOTE\""))
        let au = try source("Fourfold/Engine/FourfoldAudioUnit.swift")
        XCTAssertEqual(au.components(separatedBy: "$0.minNoteMs = keepMinNote").count - 1, 2, "both preset paths keep MIN NOTE")
    }

    // MARK: §6 VoiceOver

    func testSpokenStrings() {
        XCTAssertEqual(EuclideousPageTab.gate.spokenName, "Gate")
        XCTAssertEqual(EuclideousGateStop.s16.spoken, "one sixteenth")
        XCTAssertEqual(EuclideousGateStop.s8d.spoken, "one eighth dotted")
        XCTAssertEqual(EuclideousGateStop.s4t.spoken, "one quarter triplet")
        XCTAssertEqual(EuclideousGateStop.bar.spoken, "bar"); XCTAssertEqual(EuclideousGateStop.next.spoken, "next")
        XCTAssertEqual(Set(EuclideousGateStop.allCases.map(\.spoken)).count, 20, "every stop says something different")
        XCTAssertEqual(euclideousGateSliderSpoken(drum: true, second: false, long: false), "Drum short")
        XCTAssertEqual(euclideousGateSliderSpoken(drum: false, second: true, long: true), "Stack long")
        XCTAssertEqual(euclideousGateLiveSpoken(drum: true, second: false, stop: .s16), "Drum gate one sixteenth")
        XCTAssertEqual(euclideousGateLiveSpoken(drum: false, second: false, stop: nil), "Riff gate")
        XCTAssertEqual(euclideousGateGridColumnSpoken(0), "Gate column 1")
        XCTAssertEqual(euclideousMinNoteSpokenLabel, "Minimum note length")
        XCTAssertEqual(euclideousMinNoteSpokenValue(10), "10 milliseconds"); XCTAssertEqual(euclideousMinNoteSpokenValue(1), "1 millisecond")
    }
}
