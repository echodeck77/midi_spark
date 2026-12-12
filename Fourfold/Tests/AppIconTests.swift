//  AppIconTests.swift — the app icon must reach a HOST, not only the home screen (2026-11-01; the icon is the Tilt mark since 2026-12-12, Canon before).
//  The standalone app's icon worked while AUM showed the wrong one: the extension carried no icon of its own, and the container's old bundle id (`com.paulbarrett.Fourfold`, no icon) can still sit next to the new one. These are cheap tripwires over
//  the project definition and the master image, so the icon cannot quietly vanish from either target again (project.yml says the same of the app's own line: "explicit so it cannot vanish").

import XCTest
import ImageIO

final class AppIconTests: XCTestCase {
    private var repo: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }

    /// The text of one top-level target in project.yml (from `  Name:` to the next two-space-indented key).
    private func target(_ name: String) throws -> String {
        let yml = try String(contentsOf: repo.appendingPathComponent("project.yml"), encoding: .utf8)
        let lines = yml.components(separatedBy: "\n")
        guard let start = lines.firstIndex(of: "  \(name):") else { XCTFail("no target \(name)"); return "" }
        var out: [String] = []
        for l in lines[(start + 1)...] {
            if l.hasPrefix("  ") && !l.hasPrefix("   ") && !l.hasPrefix("  #") && l.contains(":") { break }
            out.append(l)
        }
        return out.joined(separator: "\n")
    }

    func testBothTheAppAndTheExtensionCarryTheAppIcon() throws {
        for name in ["Fourfold", "FourfoldAU"] {
            let t = try target(name)
            XCTAssertTrue(t.contains("ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon"), "\(name) must name the AppIcon set")
        }
        // 2026-11-19: the extension carries its OWN full classic size set (AUAssets.xcassets) — the on-device AU ICON
        // PROBE showed the system registers NO icon for the component from the app's single-1024 "universal" set.
        XCTAssertTrue(try target("FourfoldAU").contains("Fourfold/AU/AUAssets.xcassets"), "the extension compiles its own full-size icon catalog")
        XCTAssertFalse(try target("FourfoldAU").contains("\n    info:"), "the extension's Info.plist stays hand-maintained (an `info:` block would drop its aumi AudioComponents)")
    }

    /// The extension's set is a FULL classic ladder generated from the same 1024 master — every entry's file exists at its exact pixel size.
    func testTheExtensionsIconSetIsAFullSizeLadderFromTheMaster() throws {
        let set = repo.appendingPathComponent("Fourfold/AU/AUAssets.xcassets/AppIcon.appiconset")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: set.appendingPathComponent("Contents.json"))) as? [String: Any]
        let images = json?["images"] as? [[String: Any]] ?? []
        XCTAssertGreaterThanOrEqual(images.count, 18, "iPhone + iPad + marketing entries")
        for e in images {
            let file = try XCTUnwrap(e["filename"] as? String)
            let size = try XCTUnwrap(e["size"] as? String).components(separatedBy: "x")
            let scale = Double((e["scale"] as? String ?? "1x").dropLast()) ?? 1
            let px = Int((Double(size[0]) ?? 0) * scale)
            let src = try XCTUnwrap(CGImageSourceCreateWithURL(set.appendingPathComponent(file) as CFURL, nil), "\(file) missing")
            let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
            XCTAssertEqual(img.width, px, "\(file) must be \(px)px for \(e["size"] ?? "?")@\(scale)x")
            XCTAssertEqual(img.width, img.height, "\(file) square")
        }
    }

    func testTheMasterIconIsA1024SquareWithNoAlpha() throws {
        let set = repo.appendingPathComponent("Fourfold/App/Assets.xcassets/AppIcon.appiconset")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: set.appendingPathComponent("Contents.json"))) as? [String: Any]
        let images = json?["images"] as? [[String: Any]] ?? []
        XCTAssertEqual(images.count, 1, "a single-size set")
        XCTAssertEqual(images.first?["size"] as? String, "1024x1024")
        let file = try XCTUnwrap(images.first?["filename"] as? String)
        let src = try XCTUnwrap(CGImageSourceCreateWithURL(set.appendingPathComponent(file) as CFURL, nil))
        let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
        XCTAssertEqual(img.width, 1024); XCTAssertEqual(img.height, 1024)
        XCTAssertTrue([CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(img.alphaInfo), "an icon with an alpha channel draws black corners in a host that masks it itself (and the App Store refuses it)")
    }

    /// ONE master (Design/Brand/fourfold-icon-1024.png, written everywhere by Scripts/make-fourfold-icons.sh): the app's set and the extension's
    /// 1024 are byte-for-byte copies of it, so a brand swap cannot leave a host showing the old mark while the home screen shows the new one.
    func testTheAppAndTheExtensionShipTheBrandFoldersMaster() throws {
        let master = try Data(contentsOf: repo.appendingPathComponent("Design/Brand/fourfold-icon-1024.png"))
        let app = try Data(contentsOf: repo.appendingPathComponent("Fourfold/App/Assets.xcassets/AppIcon.appiconset/fourfold-icon-1024.png"))
        let au = try Data(contentsOf: repo.appendingPathComponent("Fourfold/AU/AUAssets.xcassets/AppIcon.appiconset/icon-1024.png"))
        XCTAssertEqual(app, master, "the app's icon is the brand master — run Scripts/make-fourfold-icons.sh")
        XCTAssertEqual(au, master, "the extension's 1024 is the brand master — run Scripts/make-fourfold-icons.sh")
    }

    /// TILT MARK (Paul 2026-12-12): the mark the app's header draws IS the brand folder's — the same eight triangles, colours and order as
    /// Design/Brand/fourfold-mark.svg, in its viewBox — and the header draws it (not the four squares it showed until then) in the unchanged 13 slot.
    func testTheHeaderMarkIsTheBrandFoldersTiltMark() throws {
        let svg = try String(contentsOf: repo.appendingPathComponent("Design/Brand/fourfold-mark.svg"), encoding: .utf8)
        XCTAssertTrue(svg.contains("viewBox=\"0 0 983.23 802.49\""), "the brand file's viewBox")
        XCTAssertEqual(FourfoldTiltMark.size.width, 983.23, accuracy: 1e-9); XCTAssertEqual(FourfoldTiltMark.size.height, 802.49, accuracy: 1e-9)
        let re = try NSRegularExpression(pattern: ##"<path fill="#([0-9A-Fa-f]{6})" d="M([0-9.]+) ([0-9.]+) L([0-9.]+) ([0-9.]+) L([0-9.]+) ([0-9.]+) Z"/>"##)
        let ns = svg as NSString
        let found: [(hex: UInt32, pts: [CGPoint])] = re.matches(in: svg, range: NSRange(location: 0, length: ns.length)).map { m in
            let n = (2...7).map { Double(ns.substring(with: m.range(at: $0)))! }
            return (UInt32(ns.substring(with: m.range(at: 1)), radix: 16)!, [CGPoint(x: n[0], y: n[1]), CGPoint(x: n[2], y: n[3]), CGPoint(x: n[4], y: n[5])])
        }
        XCTAssertEqual(found.count, 8, "eight faces in the brand file"); XCTAssertEqual(FourfoldTiltMark.faces.count, 8)
        for (i, f) in FourfoldTiltMark.faces.enumerated() where i < found.count {
            XCTAssertEqual(f.hex, found[i].hex, "face \(i) colour")
            for (a, b) in zip(f.points, found[i].pts) { XCTAssertEqual(a.x, b.x, accuracy: 1e-9, "face \(i)"); XCTAssertEqual(a.y, b.y, accuracy: 1e-9, "face \(i)") }
            XCTAssertEqual(f.lane, i / 2 + 1, "two faces a lane, lanes 1 … 4 in order")
        }
        XCTAssertEqual(FourfoldTiltMark.aspect, 1.225, accuracy: 0.001)
        XCTAssertEqual(EuclideousHeaderMetrics.markSize, 13); XCTAssertEqual(EuclideousHeaderMetrics.markDrawnWidth, 15.93, accuracy: 0.01)
        XCTAssertLessThan(EuclideousHeaderMetrics.markDrawnWidth - EuclideousHeaderMetrics.markSize, EuclideousHeaderMetrics.sp8 - 4, "the mark's extra width stays well inside the gap before the wordmark")
        let view = try String(contentsOf: repo.appendingPathComponent("Fourfold/UI/FourfoldMark.swift"), encoding: .utf8)
        XCTAssertTrue(view.contains("for face in FourfoldTiltMark.faces"), "the header's mark draws the brand faces")
        XCTAssertFalse(view.contains("roundedRect"), "the four squares are gone")
        let page = try String(contentsOf: repo.appendingPathComponent("Fourfold/UI/EuclideousPage.swift"), encoding: .utf8)
        XCTAssertTrue(page.contains("FourfoldMark()"), "the header shows the mark")
    }

    func testTheExtensionsHandMaintainedPlistDoesNotOverrideTheIcon() throws {
        let plist = try String(contentsOf: repo.appendingPathComponent("Fourfold/AU/Info.plist"), encoding: .utf8)
        XCTAssertFalse(plist.contains("CFBundleIcons"), "the build merges CFBundleIcons from the asset catalog; a hand-written one would fight it")
        XCTAssertTrue(plist.contains("<string>Frfd</string>") && plist.contains("<string>PBrt</string>"), "the component identity the icon belongs to: aumi / Frfd / PBrt")
    }
}
