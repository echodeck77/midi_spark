//  LightModeTests.swift — LIGHT MODE PASS 1 (2026-12-13) §10: the tokens, the lane roles, the maps and ramps, on the pure
//  layer (the macOS target compiles no view; what a view draws is pictured by FourfoldAppearanceCaptureTests).
import XCTest

final class LightModeTests: XCTestCase {
    typealias T = FourfoldStyle.Tone
    private func rgb(_ h: UInt32) -> EuclideousRGB { EuclideousRGB(r: Int((h >> 16) & 0xFF), g: Int((h >> 8) & 0xFF), b: Int(h & 0xFF)) }
    private func hex(_ c: EuclideousRGB) -> UInt32 { (UInt32(c.r) << 16) | (UInt32(c.g) << 8) | UInt32(c.b) }
    private func contrast(_ a: UInt32, _ b: UInt32) -> Double { euclideousWCAGContrast(rgb(a), rgb(b)) }
    private func luma(_ c: EuclideousRGB) -> Double { euclideousWCAGContrast(c, EuclideousRGB(r: 0, g: 0, b: 0)) }
    private func s(_ h: UInt32) -> String { String(format: "#%06X", h) }

    // MARK: §10 test 2 — each §1 value resolves from one definition, in both modes
    func testTokensResolveInBothModes() {
        let want: [(FourfoldTone, UInt32, UInt32)] = [
            (T.ground, 0x111318, 0xD9DCE1), (T.card, 0x17191E, 0xEBEDF0), (T.control, 0x23262D, 0xFFFFFF), (T.controlPressed, 0x2E323A, 0xDADDE3),
            (T.selectedFill, 0xDFE3EA, 0x474C56), (T.selectedInk, 0x0D0F14, 0xF7F8FA),
            (T.value, 0xF2F4F7, 0x15171C), (T.label, 0xB4BAC4, 0x3F444D), (T.key, 0x959BA6, 0x626873), (T.disabled, 0x4A4E57, 0xA7ACB5),
            (T.hairline, 0x23262D, 0xD3D7DD), (T.staticMark, 0x3A3E47, 0xA3A8B1), (T.restA, 0x41454F, 0xD3D6DC), (T.restB, 0x30333A, 0xDFE2E7),
            (T.amber, 0xFFB454, 0x9A5B00), (T.sounding, 0xF2F4F7, 0x15171C), (T.soundingInner, 0x0D0F14, 0xFFFFFF), (T.tapeDot, 0xF0475B, 0xF0475B),
        ]
        for (tone, dark, light) in want { XCTAssertEqual(tone.dark, dark, s(dark)); XCTAssertEqual(tone.light, light, s(light)) }
        // a bare token hex (the hundreds of literal sites) resolves to the same light value the token names
        for tone in [T.ground, T.card, T.control, T.controlPressed, T.selectedFill, T.selectedInk, T.value, T.label, T.key, T.disabled, T.amber, T.tapeDot] {
            XCTAssertEqual(fourfoldLightHex(tone.dark), tone.light, s(tone.dark))
        }
        // the pre-style-pass literals that hold the same roles
        XCTAssertEqual(fourfoldLightHex(0x2A2D34), T.control.light); XCTAssertEqual(fourfoldLightHex(0xAAB0BA), T.label.light)
        XCTAssertEqual(fourfoldLightHex(0x8A909A), T.key.light); XCTAssertEqual(fourfoldLightHex(0x1B1D23), T.card.light)
        // §1.7 lane roles
        XCTAssertEqual(FourfoldLaneTone.light[0], [0xAB4140, 0xFDB1AB, 0xFFC7C3, 0xFFDFDD]); XCTAssertEqual(FourfoldLaneTone.light[1], [0x0073A2, 0x8AD2F9, 0xADE0FC, 0xD2EDFC])
        XCTAssertEqual(FourfoldLaneTone.light[2], [0x8C6000, 0xE1C482, 0xEBD5A7, 0xF2E7CE]); XCTAssertEqual(FourfoldLaneTone.light[3], [0x3A7B20, 0xAAD69D, 0xC3E2B9, 0xDDEED8])
        for l in 0..<4 { XCTAssertEqual(fourfoldLightHex(FourfoldLaneTone.dark[l]), FourfoldLaneTone.lightHex(lane: l, role: .ink), "a bare lane hex is lane ink") }
        XCTAssertEqual(FourfoldLaneTone.dark.map { hex(euclideousLaneTokens[FourfoldLaneTone.dark.firstIndex(of: $0)!]) }, FourfoldLaneTone.dark, "the lane hexes are the page's lane tokens")
    }
    /// §3.4: nothing named is pure black in light, and light surfaces rise: ground < card < control.
    func testNothingNamedIsBlackAndSurfacesRise() {
        for (dark, light) in fourfoldLightTable { XCTAssertNotEqual(light, 0x000000, s(dark)) }
        XCTAssertLessThan(luma(rgb(T.ground.light)), luma(rgb(T.card.light))); XCTAssertLessThan(luma(rgb(T.card.light)), luma(rgb(T.control.light)))
    }
    /// The mirror stays the fallback for an un-named colour, and never touches a named one.
    func testTheMirrorIsOnlyTheFallback() {
        XCTAssertNil(fourfoldLightTable[0x20232A]); XCTAssertEqual(fourfoldLightHex(0x20232A), fourfoldMirroredHex(0x20232A))
        XCTAssertEqual(fourfoldMirroredHex(0x000000), 0xFFFFFF)
    }

    // MARK: §10 test 4 — contrast, light
    func testContrastLight() {
        for (name, text) in [("value", T.value.light), ("label", T.label.light), ("key", T.key.light)] {
            XCTAssertGreaterThanOrEqual(contrast(text, T.card.light), 4.5, "\(name) on card"); XCTAssertGreaterThanOrEqual(contrast(text, T.control.light), 4.5, "\(name) on control")
        }
        XCTAssertGreaterThanOrEqual(contrast(T.selectedInk.light, T.selectedFill.light), 4.5)
        for l in 0..<4 {
            let ink = FourfoldLaneTone.lightHex(lane: l, role: .ink)
            XCTAssertGreaterThanOrEqual(contrast(ink, T.control.light), 4.5, "lane \(l + 1) ink on control"); XCTAssertGreaterThanOrEqual(contrast(ink, T.card.light), 4.4, "lane \(l + 1) ink on card")
        }
        XCTAssertGreaterThanOrEqual(contrast(T.amber.light, T.card.light), 4.5)
    }

    // MARK: §10 test 6 (the pure half) — the strip's hit tones resolve to the lane's fill 2 → fill, the rests to the rest cells
    func testLaneStripTonesLight() {
        for l in 0..<4 {
            XCTAssertEqual(fourfoldLightHex(hex(stripHitMidColour(lane: l))), FourfoldLaneTone.lightHex(lane: l, role: .fill2))
            XCTAssertEqual(fourfoldLightHex(hex(stripHitColour(lane: l, atPlayhead: false))), FourfoldLaneTone.lightHex(lane: l, role: .fill))
        }
        XCTAssertEqual(fourfoldLightHex(hex(LaneStripBandMetrics.stepFill)), T.restB.light); XCTAssertEqual(fourfoldLightHex(hex(LaneStripBandMetrics.playheadStepFill)), T.restA.light)
        // the four fills match in lightness (the lanes look equally strong): OKLCH L within 0.02 of each other
        let Ls = (0..<4).map { euclideousOKLCH(rgb(FourfoldLaneTone.lightHex(lane: $0, role: .fill))).L }
        XCTAssertLessThan(Ls.max()! - Ls.min()!, 0.02, "\(Ls)")
    }

    // MARK: §10 test 7 — riff map, light
    func testRiffMapLight() {
        XCTAssertEqual(s(hex(riffMapLightColour(column: 1, rank: 1))), "#B8636B"); XCTAssertEqual(s(hex(riffMapLightColour(column: 2, rank: 3))), "#C6844A")
        XCTAssertEqual(s(hex(riffMapLightColour(column: 2, rank: 6))), "#E8A46A"); XCTAssertEqual(s(hex(riffMapLightColour(column: 8, rank: 8))), "#F4B0ED")
        var below: [String] = []
        for c in 1...8 {
            for r in 2...8 { XCTAssertGreaterThan(luma(riffMapLightColour(column: c, rank: r)), luma(riffMapLightColour(column: c, rank: r - 1)), "column \(c) rank \(r)") }
            for r in 1...8 {
                // every dark map and faint colour pairs with the light one for the same cell
                XCTAssertEqual(fourfoldLightHex(hex(riffMapColour(column: c, rank: r))), hex(riffMapLightColour(column: c, rank: r)), "map \(c),\(r)")
                XCTAssertEqual(fourfoldLightHex(hex(riffMapFaint(column: c, rank: r))), hex(riffMapLightFaint(column: c, rank: r)), "faint \(c),\(r)")
                let k = euclideousWCAGContrast(riffMapLightColour(column: c, rank: r), riffMapLightInk(column: c, rank: r))
                if k < 4.5 { below.append("col \(c) rank \(r) \(String(format: "%.2f", k))") }
                XCTAssertEqual(hex(riffMapLightInk(column: c, rank: r)), T.onFill.light, "§6.3: dark ink wins on every light cell")
            }
        }
        print("LIGHT RIFF MAP cells below 4.5:1 —", below)
        XCTAssertLessThanOrEqual(below.count, 8)
        // §6.2: 28 % over white, per channel, rounded
        let m = riffMapLightColour(column: 1, rank: 1), f = riffMapLightFaint(column: 1, rank: 1)
        XCTAssertEqual(f.r, Int((0.28 * Double(m.r) + 0.72 * 255).rounded())); XCTAssertEqual(f.b, Int((0.28 * Double(m.b) + 0.72 * 255).rounded()))
        XCTAssertEqual(fourfoldLightHex(hex(RiffMapTuning.emptyFill)), 0xFFFFFF)
        XCTAssertEqual(riffMapConversionCount, 64, "the dark table's 64 conversions, no more")
    }

    // MARK: §10 test 8 — stack ramp, light
    func testStackRampLight() {
        XCTAssertEqual(s(hex(stackRankLightColour(rank: 1))), "#3D3D3D"); XCTAssertEqual(s(hex(stackRankLightColour(rank: 8))), "#C4C4C4")
        var lightInk: [Int] = []
        for r in 1...8 {
            let c = stackRankLightColour(rank: r)
            XCTAssertTrue(c.r == c.g && c.g == c.b)
            if r > 1 { XCTAssertGreaterThan(luma(c), luma(stackRankLightColour(rank: r - 1))) }
            XCTAssertEqual(fourfoldLightHex(hex(stackRankColour(rank: r))), hex(c), "rank \(r)")
            let ink = fourfoldLightHex(hex(stackRankInk(rank: r)))
            if ink == 0xFFFFFF { lightInk.append(r) } else { XCTAssertEqual(ink, T.onFill.light) }
        }
        XCTAssertEqual(lightInk, [1, 2, 3, 4], "§6.4: the ranks that take light ink")
    }

    // MARK: §10 test 9 (the pure half) — sounding marks are ink in light
    func testSoundingLight() {
        XCTAssertEqual(fourfoldLightHex(hex(LaneStripBandMetrics.soundStroke)), 0x15171C)
        XCTAssertEqual(T.sounding.light, 0x15171C); XCTAssertEqual(T.soundingInner.light, 0xFFFFFF)
        XCTAssertEqual(fourfoldLightHex(0xFFFFFF), 0x15171C, "a white playhead (the KIT card's) is a sounding mark")
    }

    // MARK: §10 test 3 — stray colours: on the main page nothing is drawn in a colour that bypasses the tokens
    /// The files below are the pages OVER the main page (§8.3: reported, not changed by hand), retired views nothing mounts,
    /// and two 3 pt test probes. Every other UI file must hold no `Color.white` / `Color.black` / `.white.opacity` /
    /// `.black.opacity` / `.primary` / `.secondary`: an overlay reads `Color.fourfoldOverlay`, a shade `Color.fourfoldShade`.
    func testNoStrayColoursOnTheMainPage() throws {
        let exempt: Set<String> = ["PresetBrowser.swift", "EuclideousSettingsSheet.swift", "KitEditorViews.swift", "HarmonyPage.swift", "RestartEditorViews.swift",
                                   "FourfoldReel.swift", "FourfoldHelpView.swift",                                    // pages over the main page
                                   "CardBackViews.swift", "FXPanelPainter.swift", "RestartFlashPainter.swift", "MixPanelViews.swift", "LaneStripPainter.swift", "MixPadPainter.swift",   // retired, unmounted
                                   "FourfoldUndoProbe.swift", "FourfoldStackProbe.swift", "SharedUIHelpers.swift"]
        let stray = ["Color.white", "Color.black", ".white.opacity(", ".black.opacity(", "Color.primary", "Color.secondary", "(.primary)", "(.secondary)", "foregroundColor(.white)", "foregroundColor(.black)"]
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var found: [String] = []
        for sub in ["UI", "Shared", "Controller"] {
            for name in try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(sub).path) where name.hasSuffix(".swift") && !exempt.contains(name) {
                let text = try String(contentsOf: root.appendingPathComponent(sub).appendingPathComponent(name), encoding: .utf8)
                for (n, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                    let code = line.components(separatedBy: "//").first ?? ""
                    for v in stray where code.contains(v) { found.append("\(name):\(n + 1) \(v)") }
                }
            }
        }
        XCTAssertEqual(found, [], "stray colours on the main page")
    }
}
