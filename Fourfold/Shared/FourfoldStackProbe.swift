//  FourfoldStackProbe.swift — STACK BUDGET GUARD (2026-10-25, after `FourfoldAU-2026-10-25-213535.ips`): a TEST-ONLY seam, the third stack overflow of this class (2026-10-13, 10-21, 10-25).
//  The AU extension's main thread has a 1 MB stack and the page builds its views by eager, nested calls (`pageBody` → `laneCard` → `tabContent` → a tab's builder); in a Debug build every
//  `some View` temporary is a stack slot, so a few more controls could tip it over — and nothing but a device run could see it. `note()` samples how deep the main thread's stack is at a few
//  places on the deep chains (every `EuclideousStackBreak` body, and `lockLocked`, which every lane control calls); the largest sample is shown by `FourfoldStackProbeView`, one all-but-invisible
//  accessibility element ("Stack probe", value "deepest=NNN KB"), which `FourfoldStackBudgetTests` reads after walking every tab. Debug builds only, and only with the launch argument `--stack-probe`;
//  without it `note()` is one boolean test. It reads the stack pointer; it never writes the document, the engine or any state the page draws from.

//  RELEASE READINGS (2026-12-14): build with `OTHER_SWIFT_FLAGS='$(inherited) -DSTACKPROBE' -configuration Release` to compile the probe into a Release
//  build too (the shipping configuration; never set in project.yml).

import SwiftUI
import Darwin

enum FourfoldStackProbe {
    static let enabled = ProcessInfo.processInfo.arguments.contains("--stack-probe")
    private static var deepest = 0

    @inline(__always) static func note() {
        #if DEBUG || STACKPROBE
        if enabled { record() }
        #endif
    }

    #if DEBUG || STACKPROBE
    @inline(never) private static func record() {
        guard pthread_main_np() != 0 else { return }
        var marker = 0
        let sp = withUnsafeMutablePointer(to: &marker) { Int(bitPattern: $0) }
        let top = Int(bitPattern: pthread_get_stackaddr_np(pthread_self()))
        if top - sp > deepest { deepest = top - sp; chain = captureChain(sp: sp, top: top) }
    }
    /// STACK CHAIN (2026-12-14): at each new deepest sample, the frame chain from this sample up to the thread's top — each frame's return address and the
    /// bytes its caller's frame takes (the gap to the next frame record) — so a reading can be attributed function by function, SwiftUI's own frames included.
    /// Written by `FourfoldStackProbeView` to `tmp/fourfold-stack-chain.txt` (the app's container; `xcrun simctl get_app_container … data`), symbolised there.
    private static var chain: [(ret: UInt, bytes: Int)] = []
    private static var chainWritten = 0

    /// Walks the arm64 frame-pointer chain. The first record is found by scanning up from `sp` for a word pair (previous fp, return address) whose fp
    /// points further up the stack and whose address `dladdr` resolves; every later record must do the same, or the walk stops. Reads only [sp, top).
    @inline(never) private static func captureChain(sp: Int, top: Int) -> [(ret: UInt, bytes: Int)] {
        func word(_ a: Int) -> Int { UnsafePointer<Int>(bitPattern: a)!.pointee }
        func isCode(_ a: Int) -> Bool { var info = Dl_info(); return a > 0x1000 && dladdr(UnsafeRawPointer(bitPattern: a), &info) != 0 }
        func validRecord(_ fp: Int) -> Bool { let n = word(fp); return n > fp && n < top && n & 7 == 0 && isCode(word(fp + 8) & 0x0000_7FFF_FFFF_FFFF) }
        var fp = sp & ~7
        while fp + 16 < top, !(validRecord(fp) && validRecord(word(fp))) { fp += 8 }
        var out: [(ret: UInt, bytes: Int)] = []
        while fp + 16 < top, validRecord(fp), out.count < 2000 {
            let next = word(fp)
            out.append((UInt(word(fp + 8) & 0x0000_7FFF_FFFF_FFFF), next - fp))
            fp = next
        }
        return out
    }

    /// The text of the deepest chain: one line per frame, from the sample to the top — `depth KB · frame bytes · image · symbol (mangled)`.
    static func chainReport() -> String? {
        guard chainWritten != deepest, !chain.isEmpty else { return nil }
        chainWritten = deepest
        var lines = ["deepest=\(deepest) bytes, \(chain.count) frames"]
        var depth = deepest
        for f in chain {
            var info = Dl_info()
            var sym = "?", image = "?"
            if dladdr(UnsafeRawPointer(bitPattern: f.ret), &info) != 0 {
                if let s = info.dli_sname { sym = String(cString: s) }
                if let i = info.dli_fname { image = (String(cString: i) as NSString).lastPathComponent }
            }
            lines.append("\(depth / 1024)\t\(f.bytes)\t\(image)\t\(sym)")
            depth -= f.bytes
        }
        return lines.joined(separator: "\n")
    }
    #endif

    static var deepestKB: Int { deepest / 1024 }
}

struct FourfoldStackProbeView: View {
    /// STACK CHAIN: the deepest sample's frame chain, rewritten whenever the deepest reading grows (Debug + `--stack-probe` only).
    static func writeChain() {
        #if DEBUG || STACKPROBE
        if let r = FourfoldStackProbe.chainReport() {
            try? r.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("fourfold-stack-chain.txt"), atomically: true, encoding: .utf8)
        }
        #endif
    }
    var body: some View {
        if FourfoldStackProbe.enabled {
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                let _ = Self.writeChain()
                Rectangle().fill(Color.white.opacity(0.01)).frame(width: 3, height: 3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityIdentifier("stackProbe")
                    .accessibilityLabel("Stack probe")
                    .accessibilityValue("deepest=\(FourfoldStackProbe.deepestKB) KB")
                    .allowsHitTesting(false)
            }
        }
    }
}
