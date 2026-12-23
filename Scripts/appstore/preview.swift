#!/usr/bin/env -S xcrun swift -suppress-warnings
// Turns an edited screen recording into an App Store app preview for iPad, then checks the result against every limit (ferry 2026-12-23 §5.1, §5.4).
//
//   Scripts/appstore/preview.swift convert <edited.mov> <preview.mp4> [--crop]
//   Scripts/appstore/preview.swift check <preview.mp4>
//
// Out: 1600 × 1200, 30 frames a second, H.264 aimed at 11 Mbps, stereo AAC at 256 kbps, 48 kHz (silence if the recording has no sound: a preview without a sound track is refused).
// The recording is never stretched. An 11-inch iPad records a wider shape than 1600 × 1200, so by default it gets bars top and bottom in the app's own ground colour; --crop fills the frame and trims the sides instead.
// It does not cut: a file outside 15 to 30 seconds is refused before converting. Apple's own frameworks only, nothing to install.
import AVFoundation
import VideoToolbox

let size = CGSize(width: 1600, height: 1200), fps: Int32 = 30, videoRate = 11_000_000, audioRate = 256_000, sampleRate = 48_000.0
let seconds = 15.0...30.0
func stop(_ s: String) -> Never { FileHandle.standardError.write(Data((s + "\n").utf8)); exit(1) }

func check(_ url: URL) async throws -> Bool {
    let asset = AVURLAsset(url: url); var good = true
    func row(_ ok: Bool, _ what: String, _ found: String, _ rule: String) { good = good && ok; print("  \(ok ? "ok  " : "FAIL") \(what.padding(toLength: 14, withPad: " ", startingAt: 0)) \(found)   (\(rule))") }
    let length = try await asset.load(.duration).seconds
    row(seconds.contains(length), "length", String(format: "%.2f s", length), "15 to 30 s")
    let bytes = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    row(bytes <= 500_000_000, "file size", String(format: "%.1f MB", Double(bytes) / 1e6), "500 MB at most")
    row(["mp4", "mov", "m4v"].contains(url.pathExtension.lowercased()), "file type", "." + url.pathExtension, ".mp4, .mov or .m4v")
    guard let v = try await asset.loadTracks(withMediaType: .video).first else { row(false, "picture", "none", "one video track"); return false }
    let (natural, turn, rate, bits, formats) = try await v.load(.naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate, .formatDescriptions)
    let shown = natural.applying(turn); let w = Int(abs(shown.width).rounded()), h = Int(abs(shown.height).rounded())
    row(w == 1600 && h == 1200, "picture", "\(w) × \(h)", "1600 × 1200")
    row(rate <= 30.01, "frame rate", String(format: "%.2f", rate), "30 at most")
    row(formats.allSatisfy { CMFormatDescriptionGetMediaSubType($0) == kCMVideoCodecType_H264 } && !formats.isEmpty, "codec", formats.map { fourcc(CMFormatDescriptionGetMediaSubType($0)) }.joined(separator: ","), "H.264")
    row((10_000_000...12_000_000).contains(Double(bits)), "picture rate", String(format: "%.1f Mbps", bits / 1e6), "10 to 12 Mbps")
    let sound = try await asset.loadTracks(withMediaType: .audio)
    guard sound.count == 1, let a = sound.first else { row(false, "sound", "\(sound.count) tracks", "one stereo track"); return false }
    let (abits, aforms) = try await a.load(.estimatedDataRate, .formatDescriptions)
    let d = aforms.first.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }
    row(d?.mFormatID == kAudioFormatMPEG4AAC && d?.mChannelsPerFrame == 2, "sound", "\(d.map { fourcc($0.mFormatID) } ?? "?"), \(d?.mChannelsPerFrame ?? 0) channels", "stereo AAC")
    row(d?.mSampleRate == 48_000 || d?.mSampleRate == 44_100, "sample rate", "\(Int(d?.mSampleRate ?? 0)) Hz", "44,100 or 48,000 Hz")
    row((230_000...280_000).contains(Double(abits)), "sound rate", String(format: "%.0f kbps", abits / 1000), "256 kbps")
    return good
}
func fourcc(_ c: FourCharCode) -> String { String(bytes: [24, 16, 8, 0].map { UInt8((c >> $0) & 255) }, encoding: .ascii)?.trimmingCharacters(in: .whitespaces) ?? "?" }

/// Half a second of silence at a time, for a recording with no sound.
func silence(at frame: Int64, frames: Int) -> CMSampleBuffer {
    var d = AudioStreamBasicDescription(mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
    var form: CMAudioFormatDescription?, block: CMBlockBuffer?, out: CMSampleBuffer?
    CMAudioFormatDescriptionCreate(allocator: nil, asbd: &d, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &form)
    CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: frames * 4, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: frames * 4, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    CMBlockBufferFillDataBytes(with: 0, blockBuffer: block!, offsetIntoDestination: 0, dataLength: frames * 4)
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block!, formatDescription: form!, sampleCount: frames, presentationTimeStamp: CMTime(value: frame, timescale: Int32(sampleRate)), packetDescriptions: nil, sampleBufferOut: &out)
    return out!
}

func convert(_ from: URL, _ to: URL, crop: Bool) async throws {
    let asset = AVURLAsset(url: from), length = try await asset.load(.duration)
    guard seconds.contains(length.seconds) else { stop(String(format: "the recording is %.2f s long: a preview must be 15 to 30 s. Trim it first.", length.seconds)) }
    guard let v = try await asset.loadTracks(withMediaType: .video).first else { stop("no picture in \(from.lastPathComponent)") }
    let (natural, turn) = try await v.load(.naturalSize, .preferredTransform)
    let box = CGRect(origin: .zero, size: natural).applying(turn)
    let k = (crop ? max : min)(size.width / box.width, size.height / box.height)
    let place = turn.concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY)).concatenating(CGAffineTransform(scaleX: k, y: k))
        .concatenating(CGAffineTransform(translationX: (size.width - box.width * k) / 2, y: (size.height - box.height * k) / 2))
    print(String(format: "recording %.0f × %.0f, %.2f s → %@", box.width, box.height, length.seconds, abs(box.width / box.height - 4 / 3) < 0.002 ? "fills the frame" : crop ? String(format: "cropped, %.0f%% of the width kept", min(1, size.width / (box.width * k)) * 100) : String(format: "bars of %.0f px top and bottom, %.0f px at the sides", (size.height - box.height * k) / 2, (size.width - box.width * k) / 2)))

    let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: v); layer.setTransform(place, at: .zero)
    let part = AVMutableVideoCompositionInstruction(); part.timeRange = CMTimeRange(start: .zero, duration: length); part.layerInstructions = [layer]
    part.backgroundColor = CGColor(srgbRed: 0x0D / 255, green: 0x0E / 255, blue: 0x12 / 255, alpha: 1)     // the app's ground
    let plan = AVMutableVideoComposition(); plan.renderSize = size; plan.frameDuration = CMTime(value: 1, timescale: fps); plan.instructions = [part]
    let reader = try AVAssetReader(asset: asset)
    let pictures = AVAssetReaderVideoCompositionOutput(videoTracks: [v], videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
    pictures.videoComposition = plan; reader.add(pictures)
    let tracks = try await asset.loadTracks(withMediaType: .audio); var sounds: AVAssetReaderAudioMixOutput?
    if !tracks.isEmpty {
        sounds = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        reader.add(sounds!)
    } else { print("no sound in the recording: adding a silent stereo track") }

    try? FileManager.default.removeItem(at: to)
    let writer = try AVAssetWriter(outputURL: to, fileType: to.pathExtension.lowercased() == "mov" ? .mov : .mp4); writer.shouldOptimizeForNetworkUse = true
    // Steady rates, not averages: a page that is mostly still would otherwise come out far under Apple's 10 Mbps, and quiet sound far under 256 kbps.
    let vin = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
        AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        AVVideoCompressionPropertiesKey: [kVTCompressionPropertyKey_ConstantBitRate as String: videoRate, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel, AVVideoExpectedSourceFrameRateKey: Int(fps), AVVideoMaxKeyFrameIntervalKey: Int(fps) * 2]])
    let ain = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: audioRate, AVEncoderBitRateStrategyKey: AVAudioBitRateStrategy_Constant])
    vin.expectsMediaDataInRealTime = false; ain.expectsMediaDataInRealTime = false; writer.add(vin); writer.add(ain)
    guard reader.startReading() else { stop("could not read: \(reader.error?.localizedDescription ?? "?")") }
    guard writer.startWriting() else { stop("could not write: \(writer.error?.localizedDescription ?? "?")") }
    writer.startSession(atSourceTime: .zero)
    let work = DispatchGroup(); work.enter(); work.enter()
    vin.requestMediaDataWhenReady(on: DispatchQueue(label: "pictures")) {
        while vin.isReadyForMoreMediaData { if let b = pictures.copyNextSampleBuffer(), vin.append(b) { continue }; vin.markAsFinished(); work.leave(); return }
    }
    var frame: Int64 = 0; let last = Int64(length.seconds * sampleRate)
    ain.requestMediaDataWhenReady(on: DispatchQueue(label: "sound")) {
        while ain.isReadyForMoreMediaData {
            if let s = sounds { if let b = s.copyNextSampleBuffer(), ain.append(b) { continue } }
            else if frame < last { let n = Int(min(24_000, last - frame)); if ain.append(silence(at: frame, frames: n)) { frame += Int64(n); continue } }
            ain.markAsFinished(); work.leave(); return
        }
    }
    await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in work.notify(queue: .global()) { c.resume() } }
    writer.endSession(atSourceTime: length); await writer.finishWriting()
    if reader.status == .failed || writer.status != .completed { stop("conversion failed: \(writer.error?.localizedDescription ?? reader.error?.localizedDescription ?? "?")") }
}

let a = Array(CommandLine.arguments.dropFirst()).filter { $0 != "--crop" }
switch a.first {
case "convert" where a.count == 3:
    try await convert(URL(fileURLWithPath: a[1]), URL(fileURLWithPath: a[2]), crop: CommandLine.arguments.contains("--crop"))
    fallthrough
case "check" where a.count == 2:
    let ok = try await check(URL(fileURLWithPath: a.last!)); print(ok ? "PREVIEW CHECK PASSED" : "PREVIEW CHECK FAILED"); exit(ok ? 0 : 1)
default: stop("convert <edited.mov> <preview.mp4> [--crop]   |   check <preview.mp4>")
}
