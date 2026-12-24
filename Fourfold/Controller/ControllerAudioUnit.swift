//  ControllerAudioUnit.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §1: the second plug-in in Fourfold's extension. It has NO engine: it renders silence, sends nothing, and has no parameters and no presets. What it shows and works on are the
//  Fourfolds beside it in the same process (`FourfoldInstanceList`). Compiled into the extension only; the standalone app has no Controller.

import AVFoundation
import AudioToolbox

final class FourfoldControllerAudioUnit: AUAudioUnit {
    /// §1.2. **PROVISIONAL until Paul confirms it, and for ever once a build with it is released.** Type and maker are Fourfold's. Keep in step with the second entry in `Fourfold/AU/Info.plist`.
    static let subType = "Frfc".utf8.reduce(OSType(0)) { $0 << 8 | OSType($1) }

    private var inBusses: AUAudioUnitBusArray!, outBusses: AUAudioUnitBusArray!

    override init(componentDescription: AudioComponentDescription, options: AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription: componentDescription, options: options)
        // a MIDI processor still needs audio busses: a silent stereo pair, as Fourfold has
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        inBusses = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [try AUAudioUnitBus(format: format)])
        outBusses = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [try AUAudioUnitBus(format: format)])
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
    override func messageChannel(for channelName: String) -> AUMessageChannel { channelName == Self.fourfoldReadoutChannel ? FourfoldReadoutChannel() : super.messageChannel(for: channelName) }
    #endif
}
