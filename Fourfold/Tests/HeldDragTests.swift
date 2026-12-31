//  HeldDragTests.swift — a drag whose touch the system takes away (Paul 2026-12-26: "protect its other drags when another app opens"). The rule for what such a drag is still said to do (`EuclideousFrontWatch`), and a look through the sources for
//  a drag that doesn't have it. What a finger sees of it: `FourfoldTakenDragUITests`, `FourfoldHeldCellUITests`.

import XCTest

final class HeldDragTests: XCTestCase {

    /// As the app goes, SwiftUI tells the drag under a finger of one more move that isn't one. The system has said before it that the app is going.
    func testADragIsHeardUntilTheAppStopsBeingInFront() {
        var front = EuclideousFrontWatch()
        let drag = front.mark(at: 10, waits: false), slow = front.mark(at: 10, waits: true)
        XCTAssertTrue(front.hears(drag)); XCTAssertTrue(front.hears(slow))
        front.leaves(at: 11)
        XCTAssertFalse(front.hears(drag), "the move that comes then is not the finger's"); XCTAssertFalse(front.hears(slow))
        front.isBack()
        XCTAssertFalse(front.hears(drag), "that touch is over, whatever is still said of it")
        XCTAssertTrue(front.hears(front.mark(at: 12, waits: false))); XCTAssertTrue(front.hears(front.mark(at: 12, waits: true)), "the next one is an ordinary drag")
    }

    /// A drag that waits for the finger to move can begin with that very move, under a finger that only rested there: it had nothing to be marked before.
    func testADragThatWaitsForAMoveDoesNotBeginWhileTheAppIsGoing() {
        var front = EuclideousFrontWatch()
        front.leaves(at: 20)
        let begun = front.mark(at: 20.1, waits: true)
        XCTAssertEqual(begun, EuclideousFrontWatch.deaf); XCTAssertFalse(front.hears(begun))
        XCTAssertTrue(front.hears(front.mark(at: 20.1, waits: false)), "a drag that begins as the finger lands is a finger landing (another window of the same plug-in, say)")
        front.isBack(); XCTAssertFalse(front.hears(begun), "deaf to its end"); XCTAssertTrue(front.hears(front.mark(at: 20.2, waits: true)))
        // a plug-in may not be told that its host is back
        front.leaves(at: 30)
        XCTAssertFalse(front.hears(front.mark(at: 30 + EuclideousFrontWatch.leavingSeconds - 0.01, waits: true)))
        XCTAssertTrue(front.hears(front.mark(at: 30 + EuclideousFrontWatch.leavingSeconds, waits: true)))
    }
    /// A control of the system's shows nobody its touches: all it can be asked is whether the app is leaving.
    func testTheAppIsLeavingUntilItIsBackAndNotForLong() {
        var front = EuclideousFrontWatch(); XCTAssertFalse(front.isLeaving(at: 5))
        front.leaves(at: 10); XCTAssertTrue(front.isLeaving(at: 10)); XCTAssertTrue(front.isLeaving(at: 11.9)); XCTAssertFalse(front.isLeaving(at: 12))
        front.leaves(at: 20); front.isBack(); XCTAssertFalse(front.isLeaving(at: 20.1))
    }

    // MARK: the sources

    private static let itself = ["LockModePainter.EuclideousHoldDrag"]
    /// Plain, and no harm in it: they read the lift alone, or only hold something, so a move that isn't one has nothing to change.
    private static let tapsAndHolds = ["EuclideousPage.EuclideousSplitPlayPress", "EuclideousPage.altCountStepper", "FourfoldReel.roll", "HarmonyPage.catcher", "LaneRatchetTab.strip", "RatchPanelPainter.bigStrip", "LaneSoloPainter.EuclideousSoloPressable", "LockModePainter.EuclideousLaneTap",
        "LockModePainter.EuclideousLockPressable", "PartPlayButton.EuclideousPartPlayButton", "RandomModePainter.EuclideousRandomHoldModifier", "ScenesPanelViews.FourfoldSceneSlotView", "SharedUIHelpers.EuclideousHeaderMasterTouch"]
    /// Plain, and nothing shows them any more: hidden tabs and modes whose code stays. To bring one back, give it `EuclideousHoldDrag` first.
    private static let notShown = ["CardBackViews.EuclideousCardPitchPad", "CardBackViews.EuclideousCardXYPad", "DrumGridViews.EuclideousDrumPad", "EuclideousPage.EuclideousPressHold", "EuclideousPage.MaskDragChip", "EuclideousPage.drumHeadphoneButton",
        "EuclideousPage.dynBox", "EuclideousPage.kitHeadphoneButton", "EuclideousPage.kitNoteChevron", "EuclideousPage.kitNoteField", "EuclideousPage.kitRanksRow", "EuclideousPage.partOctaveControl", "EuclideousPage.swapBox", "EuclideousPage.swapChevron",
        "EuclideousPage.swapField", "EuclideousPage.swapPatternRow", "FXPanelPainter.cellGesture", "FXPanelPainter.stepper", "FillBlockViews.EuclideousFillFieldTile", "KitEditorViews.EuclideousDrumVelSlider", "KitEditorViews.EuclideousKitVelSlider",
        "KitEditorViews.keyboard", "KitEditorViews.nameVel", "LanesPanelPainter.gestureLayer", "MixPadPainter.enabledBody", "MixPanelV2Views.EuclideousMixV2EmitterTouch", "MixPanelV2Views.EuclideousMixV2FieldTile", "MixPanelV2Views.EuclideousMixV2NudgeTile",
        "MixPanelViews.EuclideousMixSliderTile", "MutePanelViews.gestureLayer", "RestartEditorViews.EuclideousAllCountChip", "RestartEditorViews.EuclideousCountChipView", "SeqEditorViews.FourfoldSeqRepeatTap"]

    /// A plain `DragGesture` that sets a value from where the finger is loses that value when another app comes forward, and the next drag goes on from the lost one. So every plain one is named above, with why it may be one. This fails for a new one:
    /// use `EuclideousHoldDrag` (it says why), or name it above.
    func testEveryDragOfAValueIsAHoldDrag() throws {
        let known = Self.itself + Self.tapsAndHolds + Self.notShown, found = try Self.plainDrags()
        XCTAssertGreaterThan(found.count, 20, "the sources were read")
        XCTAssertEqual(found.subtracting(known).sorted(), [], "a new plain DragGesture: EuclideousHoldDrag, if it takes a value from the finger's place")
        XCTAssertEqual(Set(known).subtracting(found).sorted(), [], "gone from the sources: take it off the list")
    }

    /// UIKit's own drags are told of that move too (a lane's step strip, a ratchet's): a recogniser's `.changed` asks before anything else.
    func testUIKitsOwnDragsAskAsWell() throws {
        var asked: [String: Int] = [:]
        for (file, lines) in try Self.sources() {
            for (i, line) in lines.enumerated() where line.contains("case .changed") { asked[file, default: 0] += 1; XCTAssertTrue(lines[i + 1].contains("guard front.hears("), "\(file):\(i + 1)") }
        }
        XCTAssertEqual(asked, ["EuclidLaneUI": 2], "the pan and the pinch of `EuclidGesturePad`")
        // …and so is a slider of the system's: the app's tempo ran to 300
        var sliders = 0
        for (file, lines) in try Self.sources() { for (i, line) in lines.enumerated() where line.contains(" Slider(value") { sliders += 1; XCTAssertTrue(line.contains("if !front.leaving {"), "\(file):\(i + 1)") } }
        XCTAssertEqual(sliders, 1, "the app's tempo")
    }

    /// Before iPadOS 18 a tap that a view gets BEFORE its drag holds that drag back: it hears nothing until the finger has gone some 45 points, and of a shorter one nothing at all (a ratchet's value cell, 2026-12-26). A tap on the same view comes after the drag.
    func testNoTapStandsBeforeADragOnTheSameView() throws {
        var drags = 0, wrong: [String] = []
        for (file, lines) in try Self.sources() {
            for (i, line) in lines.enumerated() where line.contains(".modifier(EuclideousHoldDrag(") {
                drags += 1; let at = Self.indent(line)
                for (k, l) in lines[..<i].enumerated().reversed() where Self.indent(l) <= at {      // up along the view's other modifiers to the view itself
                    if Self.indent(l) < at { break }
                    if l.contains("TapGesture") || l.contains("LongPressGesture") { wrong.append("\(file):\(k + 1), before the drag in line \(i + 1)") }
                    if ![".", "}", ")"].contains(l.trimmingCharacters(in: .whitespaces).prefix(1)) { break }
                }
            }
        }
        XCTAssertGreaterThan(drags, 25, "the sources were read"); XCTAssertEqual(wrong, [])
    }

    /// …and no tap is given PRIORITY over a view's other gestures. `.highPriorityGesture(TapGesture…)` holds a drag on the same view back before iPadOS 18 just as a tap attached before it does: ALT's sliders had it for the double tap that puts them back,
    /// once they were on (2026-12-27, found by `FourfoldShortDragUITests` on the 17.5 simulator). The test above cannot see it: it looks up from the drag, and the sliders' drag comes from a function of its own.
    func testNoTapIsGivenPriorityOverAViewsOtherGestures() throws {
        var seen = 0, wrong: [String] = []
        for (file, lines) in try Self.sources() {
            for (i, line) in lines.enumerated() {
                guard let from = line.range(of: ".highPriorityGesture(") else { continue }
                seen += 1
                var text = "", depth = 0, k = i
                repeat {      // to the bracket that closes it
                    let l = k == i ? String(line[from.lowerBound...]) : lines[k]
                    for ch in l { if ch == "(" { depth += 1 } else if ch == ")" { depth -= 1; if depth == 0 { break } } }
                    text += l; k += 1
                } while depth > 0 && k < lines.count
                if text.contains("TapGesture") || text.contains("LongPressGesture") { wrong.append("\(file):\(i + 1)") }
            }
        }
        XCTAssertGreaterThan(seen, 1, "the sources were read")
        XCTAssertEqual(wrong, [], "a tap with priority over the drag on the same view: attach it after the drag with `.gesture` or `.onTapGesture`, without priority")
    }

    /// The views, the app and the Controller, line by line, without their comments.
    private static func sources() throws -> [(file: String, lines: [String])] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try ["App", "Controller", "Shared", "UI"].flatMap { folder in
            try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }.map { file in
                (file.deletingPathExtension().lastPathComponent, try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").map { $0.components(separatedBy: "//")[0] })
            }
        }
    }
    /// How far a line is set in; an empty one is no line.
    private static func indent(_ l: String) -> Int { let n = l.prefix { $0 == " " }.count; return n < l.count ? n : Int.max }

    /// "File.declaration" of every `DragGesture(`. The declaration is the nearest one round it that has a name of its own (not `body`), found by the indentation.
    private static func plainDrags() throws -> Set<String> {
        let name = try NSRegularExpression(pattern: #"\b(?:func|struct|class|enum|extension|var) (\w+)"#)
        var out: Set<String> = []
        for (file, lines) in try sources() {
            for (i, line) in lines.enumerated() where line.contains("DragGesture(") {
                var inner = Int.max, owner = "?"
                for l in lines[...i].reversed() where indent(l) < inner {
                    inner = indent(l)
                    if let m = name.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)), let r = Range(m.range(at: 1), in: l), l[r] != "body" { owner = String(l[r]); break }
                }
                out.insert("\(file).\(owner)")
            }
        }
        return out
    }

    /// Before iPadOS 18 the lane strip's pan went deaf once the box round it had been scaled (Paul 2026-12-27): the pad lies over the box after its scale, never in it.
    func testTheLaneStripsPadIsOutsideWhatGrows() throws {
        let src = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("UI/EuclidLaneUI.swift"), encoding: .utf8)
        let scale = try XCTUnwrap(src.range(of: ".scaleEffect(touched")), pad = try XCTUnwrap(src.range(of: "bar.gesturePad"))
        XCTAssertLessThan(scale.lowerBound, pad.lowerBound); XCTAssertTrue(src.contains("padApart: compact"))
        XCTAssertEqual(src.components(separatedBy: "bar.gesturePad").count, 2)
    }
}
