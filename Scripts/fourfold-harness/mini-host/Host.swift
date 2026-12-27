//  Host.swift — the host of `Scripts/fourfold-harness/mini-host.sh` (FOURFOLD MINI, ferry 2026-12-25, §1, §2.6 and §10). A real host on an iPhone simulator, as `two-plugins/Host.swift` is on an iPad's: it knows nothing of Fourfold's code, finds the
//  Mini in the system's list, loads it out of process as AUM does, shows its page at sizes a host may give, plays it, saves it, opens it again, and hands it a session of the other mode. Only AUM on a phone can say how it is there.
//  FOURFOLD MINIS (2026-12-27): `PRODUCT=FourfoldMiniDrums` hosts Mini Drums the same way.
//  With `PRODUCT=Fourfold` it hosts Fourfold's own plug-in on an iPad simulator, for its page while nothing plays alone: windows opened then, and a song moved then (`two-plugins.sh` hosts it for the rest).

import AVFoundation
import CoreAudioKit
import UIKit

func code(_ s: String) -> OSType { s.utf8.reduce(0) { $0 << 8 | OSType($1) } }
func letters(_ c: OSType) -> String { String(bytes: [24, 16, 8, 0].map { UInt8(c >> $0 & 255) }, encoding: .ascii) ?? "?" }

/// A host's engine: 512 frames at a time at 48 kHz and 120 beats a minute, in real time, and what comes out of the five MIDI outputs.
final class Player {
    let au: AUAudioUnit, rate = 48_000.0, size = 512
    private let lock = NSLock()
    private var moving = false, sample = 0.0, beat = 0.0, alive = true
    private var sounding: [Int: Int] = [:]
    private(set) var ons = [Int](repeating: 0, count: 5), worst = 0, errors = 0
    init(_ au: AUAudioUnit) throws {
        self.au = au
        au.transportStateBlock = { [unowned self] flags, position, _, _ in
            lock.lock(); defer { lock.unlock() }
            flags?.pointee = moving ? .moving : []; position?.pointee = sample; return true
        }
        au.musicalContextBlock = { [unowned self] tempo, upper, lower, position, toNext, downbeat in
            lock.lock(); defer { lock.unlock() }
            tempo?.pointee = 120; upper?.pointee = 4; lower?.pointee = 4; position?.pointee = beat; downbeat?.pointee = (beat / 4).rounded(.down) * 4
            toNext?.pointee = Int(((beat.rounded(.up) - beat) * rate / 2).rounded()); return true
        }
        au.midiOutputEventBlock = { [unowned self] _, cable, count, bytes in
            guard count == 3 else { return noErr }
            let kind = bytes[0] & 0xF0, key = Int(cable) << 16 | Int(bytes[0] & 15) << 8 | Int(bytes[1])
            lock.lock(); defer { lock.unlock() }
            if kind == 0x90, bytes[2] > 0 { ons[Int(cable)] += 1; sounding[key, default: 0] += 1 } else if kind == 0x80 || kind == 0x90 { sounding[key, default: 0] -= 1 }
            worst = min(worst, sounding[key, default: 0]); return noErr
        }
        au.maximumFramesToRender = AUAudioFrameCount(size)
        try au.allocateRenderResources()
        let render = au.renderBlock, format = au.outputBusses.count > 0 ? au.outputBusses[0].format : AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        let thread = Thread { [weak self] in
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!; buffer.frameLength = 512
            var next = CFAbsoluteTimeGetCurrent(), at = 0.0
            let ahead = AVAudioTime.hostTime(forSeconds: 2 * Double(self?.size ?? 512) / 48_000)      // a window is stamped with the time it will be HEARD, as a real host does: iPadOS 17 and 18 take their deadline from it, and stamped "now" some renders were given up, with their note-offs
            while let self, self.running {
                var flags = AudioUnitRenderActionFlags(), stamp = AudioTimeStamp(); stamp.mSampleTime = at; stamp.mHostTime = mach_absolute_time() + ahead; stamp.mFlags = [.sampleTimeValid, .hostTimeValid]
                let status = render(&flags, &stamp, AUAudioFrameCount(self.size), 0, buffer.mutableAudioBufferList, nil)
                at += Double(self.size); self.step(status)
                next += Double(self.size) / self.rate; let left = next - CFAbsoluteTimeGetCurrent(); if left > 0 { Thread.sleep(forTimeInterval: left) } else { next = CFAbsoluteTimeGetCurrent() }
            }
        }
        thread.qualityOfService = .userInteractive; thread.start()
    }
    private var running: Bool { lock.lock(); defer { lock.unlock() }; return alive }
    private func step(_ status: OSStatus) { lock.lock(); defer { lock.unlock() }; if status != noErr { errors += 1 }; sample += Double(size); if moving { beat += Double(size) / rate * 2 } }
    func play(_ on: Bool, from start: Double = 0) { lock.lock(); moving = on; if on { beat = start }; lock.unlock() }
    /// The song's position set while it stands still: "back to the start", or a tap on the host's ruler.
    func move(to place: Double) { lock.lock(); beat = place; lock.unlock() }
    var held: Int { lock.lock(); defer { lock.unlock() }; return sounding.values.filter { $0 != 0 }.count }
    func end() { lock.lock(); alive = false; lock.unlock() }
}

@main final class Host: UIResponder, UIApplicationDelegate {
    var window: UIWindow?, checks = 0, fails = 0
    let fourfold = ProcessInfo.processInfo.environment["HOST_PRODUCT"] == "Fourfold", drums = ProcessInfo.processInfo.environment["HOST_PRODUCT"] == "FourfoldMiniDrums"
    let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0], key = "com.paulbarrett.fourfold.document"

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds); window!.rootViewController = UIViewController(); window!.rootViewController!.view.backgroundColor = .darkGray; window!.makeKeyAndVisible()
        Task { @MainActor in
            do { try await self.run() } catch { self.check(false, "stopped: \(error)") }
            print("MHOST \(self.fails == 0 ? "PASS" : "FAIL (\(self.fails))") — \(self.checks) checks\nMHOST DONE"); fflush(stdout)
        }
        return true
    }
    func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { fails += 1 }; print("MHOST \(ok ? "ok  " : "FAIL") \(what)"); fflush(stdout) }
    func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    /// The script takes the picture (a plug-in's page is in another process: only the screen has it) and says so with a file.
    func picture(_ name: String) async {
        await wait(0.8); print("MHOST SHOT \(name)"); fflush(stdout)
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: documents.appendingPathComponent(name).path) { await wait(0.1) }
    }
    func load(_ state: [String: Any]? = nil) async throws -> AUAudioUnit {
        let ours = AudioComponentDescription(componentType: code("aumi"), componentSubType: code(fourfold ? "Frfd" : drums ? "Frfk" : "Frfm"), componentManufacturer: code("PBrt"), componentFlags: 0, componentFlagsMask: 0)
        let au = try await AUAudioUnit.instantiate(with: ours, options: .loadOutOfProcess)
        if let state { au.fullState = state }
        return au
    }
    /// The plug-in's own page in this host's window. A view wider than the screen is shown smaller, whole.
    func open(_ au: AUAudioUnit) async -> UIViewController? {
        let vc = await withCheckedContinuation { c in au.requestViewController { c.resume(returning: $0) } }
        guard let vc, let root = window?.rootViewController else { return nil }
        root.addChild(vc); root.view.addSubview(vc.view); vc.didMove(toParent: root); return vc
    }
    func place(_ vc: UIViewController, _ w: CGFloat, _ h: CGFloat) {
        let screen = window!.bounds, top = window!.safeAreaInsets.top, k = min(1, screen.width / w)
        vc.view.transform = .identity; vc.view.bounds = CGRect(x: 0, y: 0, width: w, height: h); vc.view.center = CGPoint(x: screen.midX, y: top + h * k / 2); vc.view.transform = CGAffineTransform(scaleX: k, y: k)
    }
    func close(_ vc: UIViewController) { vc.willMove(toParent: nil); vc.view.removeFromSuperview(); vc.removeFromParent() }
    func document(_ au: AUAudioUnit) -> Data? { au.fullState?[key] as? Data }
    /// What a document says. Its encoder writes the keys in no fixed order, and Fourfold soon writes a restart chain nobody has set down as an empty one (`pinUnpinnedRestartChains`): the same thing.
    func fields(_ d: Data?) -> NSDictionary? {
        guard var o = d.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) else { return nil }
        if let lanes = o["euclideousLines"] as? [[String: Any]] { o["euclideousLines"] = lanes.map { lane in lane.filter { !($0.key.hasPrefix("restart") && ($0.value as? [Any])?.isEmpty == true) } } }
        return o as NSDictionary
    }
    /// The page as it is drawn while its window opens, nothing playing: opened `times` over, at each size in turn, and each time drawn once more from nothing (another height and back). The script compares the two pictures.
    /// Before each the song stops in another bar than the last time, so that every strip's ranks are other ones: a page that shows the old ones is seen. Every fourth time nothing is played in between: then the page has no news to draw, and only its size is another.
    func openWhileStopped(_ au: AUAudioUnit, _ player: Player, times: Int, sizes: [CGSize]) async {
        for i in 1...times {
            if i % 4 != 0 { player.play(true, from: Double(i % 3) * 4); await wait(1.1); player.play(false) }
            await wait(1.2)
            guard let page = await open(au) else { check(false, "the window doesn't open again"); return }
            let s = sizes[(i - 1) % sizes.count]
            place(page, s.width, s.height); await wait(1.8); await picture("again-\(i)")
            place(page, s.width, s.height - 40); await wait(0.6); place(page, s.width, s.height); await wait(0.6); await picture("redrawn-\(i)"); close(page); await wait(0.5)
        }
    }
    /// The page under a song that is moved while it stands still, its window open all the time (2026-12-26): the strips' numbers and the header's chord are those of the new place. To the start, to another bar, along the ruler and to the start again; `first` is the first picture's number, and the script compares these as it does the openings'.
    func moveWhileStopped(_ au: AUAudioUnit, _ player: Player, first: Int, sizes: [CGSize]) async {
        guard let page = await open(au) else { check(false, "the window doesn't open again"); return }
        for (n, way) in [[0.0], [9], [2, 4, 6, 7.5, 9, 13], [0]].enumerated() {
            let s = sizes[n % sizes.count], i = first + n; place(page, s.width, s.height); await wait(0.8)
            player.play(true, from: n % 2 == 0 ? 4 : 8); await wait(1.1); player.play(false); await wait(2.4)      // (the last strike's light is out, and the page has long drawn the stop)
            for place in way { player.move(to: place); await wait(0.2) }
            await wait(1); await picture("again-\(i)")
            place(page, s.width, s.height - 40); await wait(0.6); place(page, s.width, s.height); await wait(0.6); await picture("redrawn-\(i)")
        }
        close(page); await wait(0.5)
    }
    /// For a finger, which only a UI test has (`DRAG=1`, FourfoldHeldCellUITests): the plug-in's window stays open on a DRUM session, a line over it says lane 1's DELAY and HITS as the plug-in's document has them, and once the test has said so Settings comes forward 0.7 s after that next changes.
    func stage() async throws {
        let au = try await load(), line = UILabel(frame: CGRect(x: 20, y: window!.safeAreaInsets.top, width: 300, height: 20)); line.accessibilityIdentifier = "stage.line"; line.textColor = .white
        au.currentPreset = au.factoryPresets?.first { $0.number == 50 }
        guard let page = await open(au) else { line.text = "no window"; return }
        place(page, 834, 1000); page.view.center.y += 24; window!.addSubview(line)
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in Host.leaves = true }, "com.example.MiniHost.leaveAtEdit" as CFString, nil, .deliverImmediately)
        var was: String?
        while true {
            let lane = (fields(document(au))?["euclideousLines"] as? [[String: Any]])?.first, says = "delay \(lane?["swapDelay"] as? Int ?? 0) hits \(lane?["pulses"] as? Int ?? -1)"; line.text = says
            if let was, was != says, Host.leaves { Host.leaves = false; await wait(0.7); _ = await UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
            was = says; await wait(0.1)
        }
    }
    static var leaves = false

    func run() async throws {
        let ours = { AVAudioUnitComponentManager.shared().components { c, _ in c.audioComponentDescription.componentManufacturer == code("PBrt") } }
        for _ in 0..<60 where ours().isEmpty { await wait(0.5) }
        if ProcessInfo.processInfo.arguments.contains("--drag") { return try await stage() }
        if fourfold {
            let au = try await load(), player = try Player(au)
            let sizes = [CGSize(width: 800, height: 560), CGSize(width: 820, height: 1000)]
            await openWhileStopped(au, player, times: 8, sizes: sizes); await moveWhileStopped(au, player, first: 9, sizes: sizes)
            check(player.ons[0] > 0 && player.held == 0 && player.errors == 0, "it played between the windows (\(player.ons[0]) notes, \(player.errors) failed renders) and nothing is left sounding (\(player.held) held)"); player.end(); await wait(0.3); return
        }
        let list = ours().map { "\(letters($0.audioComponentDescription.componentType)) \(letters($0.audioComponentDescription.componentSubType)) \($0.manufacturerName): \($0.name)" }
        check(list == ["aumi \(drums ? "Frfk" : "Frfm") Paul Barrett: Fourfold Mini \(drums ? "Drums" : "Melodic")"], "the system lists one plug-in: \(list)")

        let au = try await load(), player = try Player(au)
        check(au.midiOutputNames == ["All", "Out_A", "Out_B", "Out_C", "Out_D"], "Fourfold's five outputs: \(au.midiOutputNames)")
        check(au.parameterTree?.allParameters.count == 72, "Fourfold's 72 host parameters (\(au.parameterTree?.allParameters.count ?? 0))")
        let factory = au.factoryPresets ?? []
let numbers = factory.map { $0.number }, own = drums ? 50..<63 : 0..<50
        check(!factory.isEmpty && numbers == numbers.sorted() && numbers.allSatisfy(own.contains), "\(factory.count) factory presets, all of its mode, under Fourfold's numbers: \(zip(numbers, factory).map { "\($0) \($1.name)" }.joined(separator: ", "))")
        let offered = [(402.0, 712.0), (844, 320), (1194, 270), (320, 200), (1366, 1024)].map { AUAudioUnitViewConfiguration(width: $0.0, height: $0.1, hostHasController: false) }
        check(au.supportedViewConfigurations(offered) == IndexSet(offered.indices), "it takes every size a host offers: \(au.supportedViewConfigurations(offered).count) of \(offered.count)")

        guard let vc = await open(au) else { check(false, "the plug-in has no window"); return }
        for _ in 0..<20 where vc.preferredContentSize == .zero { await wait(0.1) }
        check(vc.preferredContentSize == CGSize(width: 402, height: 712), "it asks for a window of 402 × 712 (\(vc.preferredContentSize))")
        let w = window!.bounds.width
        for (name, width, height) in [("1-window-tall", w, 710), ("2-window-short", w, 620), ("3-window-lower", w, 480), ("4-window-side", 844, 330), ("5-window-strip", 1194, 270)] as [(String, CGFloat, CGFloat)] { place(vc, width, height); await picture(name) }
        place(vc, w, min(710, window!.bounds.height - window!.safeAreaInsets.top - window!.safeAreaInsets.bottom))

        player.play(true); await wait(4.6); await picture("6-playing"); player.play(false); await wait(1.2)
        check(player.ons[0] > 0 && player.ons[0] == player.ons[1...].reduce(0, +), "it plays: \(player.ons) notes on All and A to D")
        check(player.held == 0 && player.worst == 0 && player.errors == 0, "stopped, nothing is left sounding (\(player.held) notes; \(player.errors) render errors)")

        close(vc); await wait(0.5); player.play(true); let before = player.ons[0]; await wait(2.5); player.play(false); await wait(1)
        check(player.ons[0] > before && player.held == 0, "with its window closed it plays on (\(player.ons[0] - before) notes)")
        if let again = await open(au) { place(again, w, 620); await picture("7-window-again"); close(again) } else { check(false, "the window doesn't open again") }
        let sizes = [CGSize(width: w, height: 620), CGSize(width: w, height: 710)]
        await openWhileStopped(au, player, times: 4, sizes: sizes); await moveWhileStopped(au, player, first: 5, sizes: sizes)

        au.currentPreset = factory[min(4, factory.count - 1)]; await wait(0.5)
        guard let saved = au.fullState, let bytes = saved[key] as? Data else { check(false, "nothing to save"); return }
        let second = try await load(saved)
        for _ in 0..<20 where fields(document(second)) != fields(bytes) { await wait(0.1) }      // a plug-in takes a session in on its main thread, a moment after the host gave it
        check(fields(document(second)) != nil && fields(document(second)) == fields(bytes), "saved with a factory preset on and opened in a second instance: the same document (\(bytes.count) bytes)")

        // A session of the other mode as Fourfold saves one: this session's document with its lanes on it.
        guard var d = try JSONSerialization.jsonObject(with: bytes) as? [String: Any], let lanes = d["euclideousLines"] as? [[String: Any]] else { check(false, "the document isn't what this host knows"); return }
        d["euclideousLines"] = lanes.map { l in var l = l; l["laneMode"] = drums ? "MELODIC" : "DRUM"; return l }
        var drum = saved; drum[key] = try JSONSerialization.data(withJSONObject: d, options: [.sortedKeys])
        let refused = try await load(drum), other = try Player(refused)
        if let page = await open(refused) { place(page, w, 620); await picture("8-other-mode"); close(page) } else { check(false, "no window for the session of the other mode") }
        check(document(refused) == drum[key] as? Data, "a session of the other mode isn't opened, and the host gets its own data back when it saves")
        other.play(true); await wait(2.5); other.play(false); await wait(1); check(other.held == 0, "a new session is in its place and plays (\(other.ons[0]) notes)")
        player.end(); other.end(); await wait(0.3)
    }
}
