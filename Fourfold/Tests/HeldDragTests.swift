//  HeldDragTests.swift — a drag whose touch the system takes away (Paul 2026-12-26: "protect its other drags when another app opens"). The rule for what such a drag is still said to do (`EuclideousFrontWatch`), and a look through the sources for
//  a drag that doesn't have it. What a finger sees of it: `FourfoldHeldCellUITests`, `FourfoldUndoAuditTests`.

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

    // MARK: the sources

    private static let itself = ["LockModePainter.EuclideousHoldDrag"]
    /// Plain, and no harm in it: they read the lift alone, or only hold something, so a move that isn't one has nothing to change.
    private static let tapsAndHolds = ["EuclideousPage.altCountStepper", "FourfoldReel.roll", "HarmonyPage.catcher", "LaneRatchetTab.strip", "RatchPanelPainter.bigStrip", "LaneSoloPainter.EuclideousSoloPressable", "LockModePainter.EuclideousLaneTap",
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

    /// "File.declaration" of every `DragGesture(` in the views, the app and the Controller. The declaration is the nearest one round it that has a name of its own (not `body`), found by the indentation.
    private static func plainDrags() throws -> Set<String> {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let name = try NSRegularExpression(pattern: #"\b(?:func|struct|class|enum|extension|var) (\w+)"#)
        var out: Set<String> = []
        for folder in ["App", "Controller", "Shared", "UI"] {
            for file in try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
                let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").map { $0.components(separatedBy: "//")[0] }
                for (i, line) in lines.enumerated() where line.contains("DragGesture(") {
                    var indent = Int.max, owner = "?"
                    for l in lines[...i].reversed() {
                        let n = l.prefix { $0 == " " }.count
                        guard n < indent, n < l.count else { continue }
                        indent = n
                        if let m = name.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)), let r = Range(m.range(at: 1), in: l), l[r] != "body" { owner = String(l[r]); break }
                    }
                    out.insert("\(file.deletingPathExtension().lastPathComponent).\(owner)")
                }
            }
        }
        return out
    }
}
