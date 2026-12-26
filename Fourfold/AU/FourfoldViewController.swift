//  FourfoldViewController.swift
//  FOURFOLD Step 1c (2026-10-23, Docs/standalone-plan.md): the Fourfold extension's principal class. Replaces AudioUnitViewController.swift (the 8x8 State host, DiagView), which the FourfoldAU target excludes.
//  The UI is `FourfoldRootView` (Fourfold/Shared): the Fourfold half of DiagView, ported in Step 2.

import CoreAudioKit
import SwiftUI
import UIKit

public class AudioUnitViewController: AUViewController, AUAudioUnitFactory {
    var audioUnit: FourfoldAudioUnit?
    /// FOURFOLD CONTROLLER (2026-12-24) §1.1: the extension holds two plug-ins, and one principal class makes both. Set instead of `audioUnit` when the host asked for the Controller.
    private var controller: FourfoldControllerAudioUnit?
    // UI-CPU fix (2026-11-20): the host calls these appearance callbacks when it shows / hides the plugin view — the
    // reliable "on screen" signal for the AUv3 (SwiftUI's own `.onDisappear` may not fire when a host hides rather than
    // removes the view). While off screen the page freezes its animations; the audio render thread is unaffected.
    private let visibility = FourfoldViewVisibility()

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        if componentDescription.componentSubType == FourfoldControllerAudioUnit.subType {
            let unit = try FourfoldControllerAudioUnit(componentDescription: componentDescription, options: [])
            controller = unit
            DispatchQueue.main.async { [weak self] in self?.embedUI() }
            return unit
        }
        let au = try FourfoldAudioUnit(componentDescription: componentDescription, options: [])
        au.joinsInstances = FourfoldProduct.current.hasController      // …and a Controller beside it can find it
        audioUnit = au
        DispatchQueue.main.async { [weak self] in self?.embedUI() }
        return au
    }

    public override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); FourfoldHostEmbedding.willAppear(self, visibility: visibility); visibility.onScreen = true }
    // PAGE HEIGHT (2026-12-24) §2.4: every change of this view's bounds (the host's window opening, growing, rotating — on screen or not) lays the page out again.
    public override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); FourfoldHostEmbedding.measured(self, visibility: visibility) }
    public override func viewSafeAreaInsetsDidChange() { super.viewSafeAreaInsetsDidChange(); FourfoldHostEmbedding.measured(self, visibility: visibility) }
    /// The page hears of it through `visibility`; the engine is told here as well, in case the hidden page is not being updated: a cell held as the window closes must not stay the only one that sounds. (The Controller's sides hear `visibility` themselves, `FourfoldControllerScenes`.)
    public override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); visibility.onScreen = false; if let audioUnit { FourfoldRootView.letGo(audioUnit, of: visibility) } }

    public override func viewDidLoad() {
        super.viewDidLoad()
        preferredContentSize = FourfoldProduct.current.plugInSize
        // DARK DEFAULT (2026-12-14, Paul): no pin here — the APPEARANCE setting (`FourfoldAppearanceAnchor` on the root view, DARK by default) sets the
        // window's style, which the alert, keyboard, share sheet and menus follow. A view-controller pin would sit BELOW the window and override LIGHT / SYSTEM.
        if audioUnit != nil || controller != nil { embedUI() }
    }

    private func embedUI() {
        guard children.isEmpty else { return }
        if let controller { FourfoldHostEmbedding.embed(FourfoldControllerPage(state: controller.state, visibility: visibility), in: self, visibility: visibility); return }      // (which page can only be told here: a host may load the view before it asks for a unit)
        FourfoldHostEmbedding.embed(FourfoldRootView(au: audioUnit, visibility: visibility), in: self, visibility: visibility)
    }
}
