import XCTest

/// LANE STRIP TIDY (ferry 2026-12-26) §10 test 2: nothing moves. The pin (`Scripts/fourfold-harness/as-saved-strip/frames.txt`) was written on UNMODIFIED main (`cbb9acb5`), before any change of the ferry:
/// every frame the pure layout gives the lane strip in every layout — the FULL cards at the eight full sizes, Compact, the Mini's two variants, the Controller's LANES — and, for each, the strip's own rows and steps at every
/// step count, with each part on and off, plain and slim. The pin is never edited afterwards. (The note chip inside a PLAY button, 2.3, and which rows a DRUM lane shows, 7.4, are not frames of this layer: the first is the
/// button's own, the second chooses among the frames pinned here.)
final class LaneStripTidyFramesTests: XCTestCase {
    private static let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/fourfold-harness/as-saved-strip/frames.txt")
    private static func hash(_ s: String) -> String { String(s.utf8.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 }, radix: 16) }
    private static func r(_ x: CGRect) -> String { String(format: "%.3f %.3f %.3f %.3f", x.minX, x.minY, x.width, x.height) }
    /// The strip's rows and steps across `width`, `T` tall: one line a step count, the hash of all eight part and slim states.
    private static func rows(_ key: String, width: CGFloat, T: CGFloat) -> [String] {
        (2...16).map { n in
            let geo = euclidEvenBoxGeometry(n: n, g: 4, usableWidth: width)
            var all = "xs \(geo.xs.map { String(format: "%.4f", $0) }.joined(separator: ",")) w \(String(format: "%.4f", geo.stepW))"
            for (rf, sf) in [(1.0, 1.0), (0.0, 1.0), (1.0, 0.0), (0.0, 0.0)] { for slim in [false, true] {
                let b = laneStripBandFrames(xs: geo.xs, columnW: geo.stepW, T: T, riffFrac: rf, stackFrac: sf, slim: slim)
                all += " | \(rf) \(sf) \(slim): hH \(b.bands.hH) hC \(b.bands.hC) gap \(b.bands.gap) cellsY \(b.cellsY) headerY \(b.headerY) footerY \(b.footerY) rail \(b.railH)"
                all += " c \(b.cells.map(r).joined(separator: ";")) h \(b.header.map(r).joined(separator: ";")) f \(b.footer.map(r).joined(separator: ";"))"
            } }
            return "\(key) steps \(n): \(hash(all))"
        }
    }
    static func lines() -> [String] {
        var out: [String] = []
        // the FULL cards
        for (name, size) in [("landscape-ref", EuclideousScaleToFit.landscapeRef), ("portrait-ref", EuclideousScaleToFit.portraitRef), ("pro-11", CGSize(width: 1210, height: 834)), ("air-13", CGSize(width: 1366, height: 1024)),
                             ("pro-13", CGSize(width: 1376, height: 1032)), ("pro-11-portrait", CGSize(width: 834, height: 1210)), ("air-13-portrait", CGSize(width: 1024, height: 1366)), ("pro-13-portrait", CGSize(width: 1032, height: 1376))] {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize)
            out.append("full \(name) cards: \(page.lanes.map(r).joined(separator: " / "))")
            for badge in [false, true] {
                let f = euclideousLaneCardFrames(card: page.lanes[0].size, withBadge: badge)
                out.append("full \(name) badge \(badge): \(hash(String(describing: f))) lead \(r(f.lead)) strip \(r(f.strip))")
                out += rows("full \(name) badge \(badge)", width: f.strip.width, T: f.strip.height)
            }
        }
        // Compact
        for (w, h) in [(900.0, 600.0), (760.0, 480.0), (640.0, 480.0), (1180.0, 520.0), (834.0, 500.0)] {
            let L = euclideousCompactLayout(size: CGSize(width: w, height: h), headerKind: euclideousHeaderKind(containerW: w - 32, isLandscape: true))
            for (i, s) in L.laneStrips.enumerated() {
                let p = euclideousCompactStripParts(stripRect: s)
                out.append("compact \(Int(w))x\(Int(h)) lane \(i): strip \(r(s)) chip \(r(p.chip)) hit \(r(p.chipHit)) riff \(r(p.playRiff)) steps \(r(p.steps)) stack \(r(p.playStack))")
                if i == 0 { out += rows("compact \(Int(w))x\(Int(h))", width: p.steps.width, T: p.steps.height) }
            }
        }
        // the Mini's two variants
        for (w, h) in [(375.0, 708.0), (393.0, 760.0), (430.0, 840.0), (320.0, 520.0), (402.0, 620.0)] { for v in EuclideousPhoneVariant.allCases {
            let L = euclideousPhoneLayout(size: CGSize(width: w, height: h), variant: v)
            for (i, s) in L.strips.enumerated() {
                let p = euclideousPhoneStripParts(s, variant: v)
                out.append("phone \(Int(w))x\(Int(h)) \(v) lane \(i): strip \(r(s)) edit \(r(p.edit)) hit \(r(p.editHit)) riff \(r(p.playRiff)) steps \(r(p.steps)) count \(r(p.count)) stack \(r(p.playStack))")
                if i == 0 { out += rows("phone \(Int(w))x\(Int(h)) \(v)", width: p.steps.width, T: p.steps.height) }
            }
        } }
        // the Controller's LANES
        for (w, h) in [(364.0, 380.0), (560.0, 520.0), (300.0, 300.0)] { for lane in [nil, 0, 3] as [Int?] { for drum in [false, true] {
            let A = EuclideousLanesAlone(size: CGSize(width: w, height: h), lane: lane, drum: drum)
            out.append("controller \(Int(w))x\(Int(h)) lane \(lane.map(String.init) ?? "-") drum \(drum): \(hash(String(describing: A)))")
        } } }
        return out
    }
    /// Writes the pin. Only under `FF_PIN_STRIP_FRAMES=1` (xcodebuild: `TEST_RUNNER_FF_PIN_STRIP_FRAMES=1`), and only on unmodified main.
    func testCaptureThePin() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FF_PIN_STRIP_FRAMES"] == "1", "the capture runs only under FF_PIN_STRIP_FRAMES=1")
        try FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (Self.lines().joined(separator: "\n") + "\n").write(to: Self.file, atomically: true, encoding: .utf8)
    }
    func testEveryFrameIsWhereItWas() throws {
        let pinned = try String(contentsOf: Self.file, encoding: .utf8).split(separator: "\n").map(String.init), now = Self.lines()
        XCTAssertEqual(now.count, pinned.count, "the number of pinned frames")
        for (a, b) in zip(now, pinned) where a != b { XCTFail("moved: \(a)\n   was: \(b)") }
        XCTAssertEqual(pinned.count, 567, "the pin as it was captured")
    }
}
