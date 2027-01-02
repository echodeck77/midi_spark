//  ControllerAudioUnit.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §1: the second plug-in in Fourfold's extension. It has NO engine: it renders silence, sends nothing, and has no parameters and no presets. What it shows and works on are the
//  Fourfolds beside it in the same process (`FourfoldInstanceList`). Compiled into the extension only; the standalone app has no Controller.

import AVFoundation
import AudioToolbox

final class FourfoldControllerAudioUnit: AUAudioUnit {
    /// §1.2. **FINAL (Paul 2027-01-02): never change it.** Type and maker are Fourfold's. Keep in step with the second entry in `Fourfold/AU/Info.plist`.
    static let subType = "Frfc".utf8.reduce(OSType(0)) { $0 << 8 | OSType($1) }

    private var inBusses: AUAudioUnitBusArray!, outBusses: AUAudioUnitBusArray!
    /// §3: which two instances it shows. Main thread; made there a moment after the unit, before its page.
    private(set) lazy var state = makeState()

    override init(componentDescription: AudioComponentDescription, options: AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription: componentDescription, options: options)
        // a MIDI processor still needs audio busses: a silent stereo pair, as Fourfold has
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        inBusses = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [try AUAudioUnitBus(format: format)])
        outBusses = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [try AUAudioUnitBus(format: format)])
        DispatchQueue.main.async { [weak self] in _ = self?.state }      // it watches the list from here on, window or no window (this initialiser may run on any thread)
    }
    private func makeState() -> FourfoldControllerState {
        let s = FourfoldControllerState()
        s.changed = { [weak self, weak s] in if let self, let s { self.saved.set(s.choice.saved) } }
        saved.set(s.choice.saved)
        return s
    }

    // MARK: §3.5 what its host saves: the two chosen IDs, and the outputs of each that are out (EMITTER TOGGLES §3.5)
    private static let stateKey = "com.paulbarrett.fourfold.controller"
    /// The host reads it on its own thread, as it saves.
    private final class Saved {
        private let lock = NSLock()
        private var value: [String: Any] = [:]
        func get() -> [String: Any] { lock.lock(); defer { lock.unlock() }; return value }
        func set(_ v: [String: Any]) { lock.lock(); value = v; lock.unlock() }
    }
    private let saved = Saved()
    override var fullState: [String: Any]? {
        get { var s = super.fullState ?? [:]; s[Self.stateKey] = saved.get(); return s }
        set {
            guard let ids = newValue?[Self.stateKey] as? [String: Any] else { return }
            saved.set(ids)                                                 // (asked for again at once, on this thread, it is what was given)
            FourfoldControllerState.brought(ids)
            if Thread.isMainThread { state.restore(ids) } else { DispatchQueue.main.async { [weak self] in self?.state.restore(ids) } }
        }
    }
    override var inputBusses: AUAudioUnitBusArray { inBusses }
    override var outputBusses: AUAudioUnitBusArray { outBusses }
    /// §1.4: one output, which stays silent for now, and the one MIDI input every MIDI processor has, which is ignored. They are here so that using them later doesn't disturb a saved routing.
    override var midiOutputNames: [String] { ["CONTROL"] }

    /// §1.3: silence. It captures nothing, allocates nothing and takes no lock. (A plain loop on purpose: `for … in` makes the unoptimised runtime build a type the first time, which allocates.)
    override var internalRenderBlock: AUInternalRenderBlock {
        { _, _, _, _, outputData, _, _ in
            let list = UnsafeMutableAudioBufferListPointer(outputData)
            var i = 0
            while i < list.count { if let data = list[i].mData { memset(data, 0, Int(list[i].mDataByteSize)) }; i += 1 }
            return noErr
        }
    }
    #if DEBUG
    @available(iOS 16.0, *)
    override func messageChannel(for channelName: String) -> AUMessageChannel { channelName == Self.fourfoldReadoutChannel ? FourfoldReadoutChannel { [weak self] in ["left": self?.state.connected(.left)?.id ?? "", "right": self?.state.connected(.right)?.id ?? ""] } : super.messageChannel(for: channelName) }
    #endif
}
