//  MixDrumsLayoutTests.swift — MIX DRUMS ferry (2026-12-03) §7 test 1: the DRUM band's frames at both references,
//  V = 158.665 / 173 (source's 92 pt emitter column, NOT the spec §3.4 numbers — reported in Docs/mix-drums-findings.md),
//  A–D's right edge identical on DRUM and MELODIC bands (§3.5), and the floor (§3.6).

import XCTest

final class MixDrumsLayoutTests: XCTestCase {

    private let land = CGSize(width: 753.33, height: 610)       // landscape reference
    private let port = CGSize(width: 782, height: 611.33)       // portrait reference
    private let eps: CGFloat = 0.01

    private func drumBand(_ size: CGSize, n: Int = 0) -> (EuclideousMixV2DrumBandFrames, EuclideousMixV2Layout) {
        let lay = euclideousMixV2Layout(size: size)
        return (euclideousMixV2DrumBand(lay.bands[n], innerW: lay.innerW, rowH: lay.rowH, tileH: lay.tileH), lay)
    }

    func testSliderWidthAtBothReferences() {
        XCTAssertEqual(drumBand(land).0.sliderW, 158.665, accuracy: eps, "landscape V = (649.33 − 6 − 326)/2")
        XCTAssertEqual(drumBand(port).0.sliderW, 173, accuracy: eps, "portrait V = (678 − 6 − 326)/2")
    }

    func testRowOrderAndWidths() {
        let (b, _) = drumBand(land)
        let r = b.drum
        XCTAssertEqual(r.plate.minX, 0); XCTAssertEqual(r.plate.width, 649.33, accuracy: eps, "plate = full innerW")
        XCTAssertEqual(r.solo.minX, 3, accuracy: eps); XCTAssertEqual(r.solo.width, 22)
        XCTAssertEqual(r.pitch.minX, 29, accuracy: eps); XCTAssertEqual(r.pitch.width, 48)          // 3+22+4
        XCTAssertEqual(r.stack.minX, 83, accuracy: eps); XCTAssertEqual(r.stack.width, 30)          // +48+6
        XCTAssertEqual(r.vel.minX, 119, accuracy: eps); XCTAssertEqual(r.vel.width, 158.665, accuracy: eps)  // +30+6
        XCTAssertEqual(r.gate.minX, r.vel.maxX + 4, accuracy: eps); XCTAssertEqual(r.gate.width, 158.665, accuracy: eps)
        XCTAssertEqual(r.nudge.minX, r.gate.maxX + 4, accuracy: eps); XCTAssertEqual(r.nudge.width, 92)
        XCTAssertEqual(r.outs.minX, r.nudge.maxX + 6, accuracy: eps); XCTAssertEqual(r.outs.width, 104)
        XCTAssertEqual(r.tileH, 41, accuracy: eps)
    }

    func testTwoRowTops() {
        let (b, lay) = drumBand(land)
        XCTAssertEqual(b.drum.plate.minY, 36, accuracy: eps, "DRUM row at y 36")
        XCTAssertEqual(b.second.plate.minY, 42 + lay.rowH, accuracy: eps, "SECOND row at 42 + rowH")
        XCTAssertEqual(b.stripFrame.minY, 0); XCTAssertEqual(b.stripFrame.height, 30, "strip top 30")
    }

    // §3.5 — A–D's right edge is the same on a DRUM band and a MELODIC band (so every A–D column lines up, lines' origins unmoved).
    func testADRightEdgeMatchesMelodic() {
        for size in [land, port] {
            let (b, lay) = drumBand(size)
            let melodicOutsMaxX = lay.bands[0].riff.outs.maxX
            XCTAssertEqual(b.drum.outs.maxX, melodicOutsMaxX, accuracy: eps, "A–D right edge aligns (\(size))")
            XCTAssertEqual(b.drum.outs.maxX, lay.innerW - 3, accuracy: eps, "= inner right edge − plate inset")
            XCTAssertEqual(b.second.outs.maxX, b.drum.outs.maxX, accuracy: eps, "both rows align")
        }
    }

    // §3.6 — the floor flags V < 120; at both references V ≥ 120 so it does not fire. (A narrow panel flags it; the layout stays at the formula's values.)
    func testFloor() {
        XCTAssertFalse(drumBand(land).0.floored); XCTAssertFalse(drumBand(port).0.floored)
        let narrow = euclideousMixV2Layout(size: CGSize(width: 560, height: 610))   // innerW 456 ⇒ V = (456−332)/2 = 62 < 120
        let b = euclideousMixV2DrumBand(narrow.bands[0], innerW: narrow.innerW, rowH: narrow.rowH, tileH: narrow.tileH)
        XCTAssertTrue(b.floored, "a narrow panel flags the floor")
    }

    // the four bands' panel-space tops are the shared layout's (unchanged).
    func testBandFramesAreTheSharedBand() {
        let lay = euclideousMixV2Layout(size: land)
        for n in 0..<4 {
            let b = euclideousMixV2DrumBand(lay.bands[n], innerW: lay.innerW, rowH: lay.rowH, tileH: lay.tileH)
            XCTAssertEqual(b.frame, lay.bands[n].frame); XCTAssertEqual(b.inner, lay.bands[n].inner)
            XCTAssertEqual(b.play, lay.bands[n].play)
        }
    }
}
