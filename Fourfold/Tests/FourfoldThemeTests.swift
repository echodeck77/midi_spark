//  FourfoldThemeTests.swift — LIGHT MODE SPIKE (2026-12-13): the dark→light mapping keeps what the page relies on.
import XCTest

final class FourfoldThemeTests: XCTestCase {
    private func luma(_ h: UInt32) -> Double {
        func lin(_ v: UInt32) -> Double { let c = Double(v) / 255; return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin((h >> 16) & 0xFF) + 0.7152 * lin((h >> 8) & 0xFF) + 0.0722 * lin(h & 0xFF)
    }
    private func contrast(_ a: UInt32, _ b: UInt32) -> Double { let x = luma(a), y = luma(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }

    func testBlackAndWhiteSwap() {
        XCTAssertEqual(fourfoldLightHex(0x000000), 0xFFFFFF)
        XCTAssertEqual(fourfoldLightHex(0xFFFFFF), 0x000000)
    }
    /// (Greys and tints.) Flipping twice lands within a rounding step of the start, so the mapping loses no information.
    func testFlipIsItsOwnInverseWithinRounding() {
        for h: UInt32 in [FourfoldStyle.card, FourfoldStyle.control, FourfoldStyle.value, FourfoldStyle.key, 0x3A2023] {   // greys and a dark tint; a bright accent is darkened further on purpose, so it does not mirror back
            let back = fourfoldLightHex(fourfoldLightHex(h))
            for shift in [16, 8, 0] as [UInt32] { XCTAssertLessThanOrEqual(abs(Int((back >> shift) & 0xFF) - Int((h >> shift) & 0xFF)), 2, String(h, radix: 16)) }
        }
    }
    /// The surfaces become light and the text dark, and text on a card stays readable (4.5:1 or better).
    func testTokensInvertAndTextStaysReadable() {
        XCTAssertGreaterThan(luma(fourfoldLightHex(FourfoldStyle.card)), 0.7)
        XCTAssertLessThan(luma(fourfoldLightHex(FourfoldStyle.value)), 0.05)
        XCTAssertGreaterThanOrEqual(contrast(fourfoldLightHex(FourfoldStyle.value), fourfoldLightHex(FourfoldStyle.card)), 4.5)
        XCTAssertGreaterThanOrEqual(contrast(fourfoldLightHex(FourfoldStyle.selectedInk), fourfoldLightHex(FourfoldStyle.selectedFill)), 4.5)
    }
    /// Each lane colour is readable on the light card (3:1 or better, the bar for graphics and large text).
    func testLaneColoursReadOnTheLightCard() {
        let card = fourfoldLightHex(FourfoldStyle.card)
        for h: UInt32 in [0xF25959, 0x59BFF2, 0xF2BF40, 0x8CD973] { XCTAssertGreaterThanOrEqual(contrast(fourfoldLightHex(h), card), 3, String(h, radix: 16)) }
    }
}
