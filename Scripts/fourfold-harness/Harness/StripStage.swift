//  StripStage.swift
//  LANE STRIP TIDY (ferry 2026-12-26) §10 test 5: the lane strip in set states, for pictures taken before and after the ferry.
//    sh Scripts/fourfold-harness/run.sh --strips m8|m12|m16|drum|x [--light]      a picture: build/fourfold-harness/strips-<page>[-light].png
//  Page `x` is what else the strip draws (ferry 9.2): ALT's outline, the CC trace, REPEAT's hollow chip, a slot not yet known, a reader lane, POLY's other notes, withheld notes, a soloed-out lane, a follower's
//  hits, RATCH's ticks.
//  The picture is the stage's OWN: its window as the screen draws it, at the screen's own pixels (two a point). A simulator's screenshot of this landscape app on an upright iPad is scaled down to 1.39 pixels a point, too
//  coarse to judge a half point by; it is kept only as the fallback.
//  Every row is the REAL `EuclidLaneBox` with the real `EuclideousPartPlayButton`s, as the lane card mounts them, given a hand-made plan, hand-made notes and a clock at tempo 0, which holds the playhead on one step: the
//  same frame at every launch. Left column: a card's ground at the FULL card's width. Right column: Compact's ground at Compact's width. The grey captions are the harness's own, outside the strips.
//  What it cannot show is the page's own wiring (its strip plan is private to the page): stopped shots of the real page go beside these pictures.

import SwiftUI
import UIKit

struct StripStage: View {
    private static func has(_ a: String) -> Bool { CommandLine.arguments.contains(a) }
    private static let page: String = CommandLine.arguments.firstIndex(of: "--strips").flatMap { CommandLine.arguments.count > $0 + 1 ? CommandLine.arguments[$0 + 1] : nil } ?? "m8"
    private static let sub = 0.25                                                    // a step is a sixteenth
    /// Written before any colour is asked for: the theme reads the stored choice.
    private static let appearance: Int = { let v = has("--light") ? FourfoldAppearance.light.rawValue : FourfoldAppearance.dark.rawValue; UserDefaults.standard.set(v, forKey: FourfoldAppearance.key); return v }()

    /// One strip's state.
    struct Case {
        var name: String
        var lane = 0
        var hits: [Bool]
        var drum = false
        var riffOn = true, stackOn = true                // the lane's two PLAY buttons (a drum lane: DRUM and KIT)
        var playhead: Int? = 0                           // the step the clock is held on; nil: stopped
        var riffRanks: [Int] = [8, 6, 3, 1, 5, 2, 7, 4]  // the rank of each hit's riff chip, hit by hit
        var stackRanks: [[Int]] = [[3]]                  // the stack's ranks on each hit, hit by hit (a NOTE and GAP lane: step by step)
        var gaps = false                                 // the stack plays on the rests too
        var kit: [Int] = []                              // DRUM: the steps the kit is sent on
        var layer = false                                // DRUM: on those steps the main drum sounds too (LAYER); false: the kit takes them (SWAP)
        var kitOn = true                                 // DRUM: SWAP | LAYER is on
        // page x: what else the strip draws (hits are counted from 0, steps are steps)
        var alt: Set<Int> = []                           // ALT: the steps whose hit plays in the ALT state
        var cc = false                                   // the CC trace over the hits
        var hollow: Set<Int> = []                        // REPEAT: the hits whose riff chip is hollow
        var unknown: Set<Int> = []                       // the hits whose stack slot can't be predicted
        var source: Int? = nil                           // a reader lane: the lane its riff is read from
        var extra: [Int: [Int]] = [:]                    // POLY: the other riff ranks that start on a hit
        var riffOff: Set<Int> = [], stackOff: Set<Int> = []   // GATE OFF: the hits whose riff note, or stack notes, are withheld
        var soloedOut = false                            // another lane is soloed
        var hitLane: Int? = nil                          // EUCLID FROM: the lane whose colour the hits take
        var ratchDrum: [UInt8]? = nil, ratchKit: [UInt8]? = nil   // DRUM on the RATCH tab: the strikes of each step's drum hit and kit hit
        var steps: Int { hits.count }
    }
    private static func euclid(_ k: Int, _ n: Int, _ rot: Int = 0) -> [Bool] { (0..<n).map { (($0 + n - rot % n) % n * k) % n < k } }

    private static func melodic(_ n: Int) -> [Case] {
        let h = euclid(n == 8 ? 5 : (n == 12 ? 7 : 9), n), onRest = h.firstIndex(of: false) ?? 0, late = h.lastIndex(of: true) ?? 0
        return [Case(name: "both parts, playhead on a hit", hits: h, playhead: late),
                Case(name: "riff alone", lane: 1, hits: h, stackOn: false, playhead: late),
                Case(name: "stack alone", lane: 2, hits: h, riffOn: false, playhead: late),
                Case(name: "neither", lane: 3, hits: h, riffOn: false, stackOn: false, playhead: late),
                Case(name: "stopped", hits: h, playhead: nil),
                Case(name: "playhead on a rest", lane: 1, hits: h, playhead: onRest == 0 ? h.dropFirst().firstIndex(of: false) ?? onRest : onRest),
                Case(name: "two voices", lane: 2, hits: h, playhead: late, stackRanks: [[2, 5]]),
                Case(name: "three voices", lane: 3, hits: h, playhead: late, stackRanks: [[1, 4, 7]]),
                Case(name: "stack on NOTE and GAP, ranks 5 and 7", hits: h, playhead: n - 1, stackRanks: [[5], [7]], gaps: true)]
    }
    private static func drums() -> [Case] {
        let h = euclid(5, 8), rest = h.firstIndex(of: false) ?? 1, hitsAt = (0..<8).filter { h[$0] }
        return [Case(name: "LAYER: the kit with the drum on two hits", hits: h, drum: true, playhead: hitsAt[3], kit: [hitsAt[1], hitsAt[3]], layer: true),
                Case(name: "SWAP: the kit takes two hits", lane: 1, hits: h, drum: true, playhead: hitsAt[3], kit: [hitsAt[1], hitsAt[3]]),
                Case(name: "a kit drum on a rest", lane: 2, hits: h, drum: true, playhead: 7, kit: [rest]),
                Case(name: "PLAY KIT off", lane: 3, hits: h, drum: true, stackOn: false, playhead: hitsAt[3], kit: [hitsAt[1]]),
                Case(name: "PLAY DRUM off", hits: h, drum: true, riffOn: false, playhead: hitsAt[3], kit: [hitsAt[1], hitsAt[3]]),
                Case(name: "SWAP | LAYER off", lane: 1, hits: h, drum: true, playhead: hitsAt[3], kitOn: false),
                Case(name: "stopped", lane: 2, hits: h, drum: true, playhead: nil, kit: [hitsAt[1]]),
                Case(name: "12 steps, LAYER", lane: 3, hits: euclid(7, 12), drum: true, playhead: 9, kit: [3, 9], layer: true),
                Case(name: "16 steps, SWAP", hits: euclid(9, 16), drum: true, playhead: 14, kit: [4, 14])]
    }
    private static func extras() -> [Case] {
        let h = euclid(5, 8)                             // hits on steps 0 2 4 5 7
        return [Case(name: "ALT: three hits play in the ALT state", hits: h, playhead: 5, alt: [2, 5, 7]),
                Case(name: "the CC trace", lane: 1, hits: h, playhead: 4, cc: true),
                Case(name: "REPEAT's hollow chip on two hits; two stack slots not yet known", lane: 2, hits: h, playhead: 2, hollow: [1, 3], unknown: [3, 4]),
                Case(name: "a reader lane (lane 2's riff) with POLY's other notes", lane: 3, hits: h, playhead: 4, source: 1, extra: [0: [5, 2], 2: [7]]),
                Case(name: "GATE OFF: the riff withheld on hits 2 and 4, the stack on 3 and 4", hits: h, playhead: 7, riffOff: [1, 3], stackOff: [2, 3]),
                Case(name: "a soloed-out lane", lane: 1, hits: h, playhead: 4, soloedOut: true),
                Case(name: "EUCLID FROM: lane 1's card, the hits in lane 3's colour", hits: h, playhead: 4, hitLane: 2),
                Case(name: "DRUM on the RATCH tab: ticks for the drum and the kit", lane: 2, hits: h, drum: true, playhead: 5, kit: [2, 5], layer: true, ratchDrum: [2, 0, 3, 0, 4, 2, 0, 3], ratchKit: [0, 0, 2, 0, 0, 3, 0, 0]),
                Case(name: "DRUM on the RATCH tab, PLAY KIT off", lane: 3, hits: h, drum: true, stackOn: false, playhead: 5, kit: [2, 5], layer: true, ratchDrum: [2, 0, 3, 0, 4, 2, 0, 3],
                     ratchKit: [0, 0, 0, 0, 0, 0, 0, 0])]   // a kit that cannot sound has no ticks: the page gives none (`laneRatchetStripTicks`)
    }
    /// `cost` (with `--strip-probe`): four lanes at 16 steps with both parts on, the playhead on a hit — §10 test 7. The clock runs (tempo 120), so the strips redraw every frame; after 20 s the mean time of a draw goes to the
    /// console.
    private static func cost() -> [Case] { (0..<4).map { Case(name: "lane \($0 + 1), 16 steps, both parts", lane: $0, hits: euclid(9, 16, $0), playhead: 14, stackRanks: [[2, 5]]) } }
    private static let cases: [Case] = page == "cost" ? cost() : (page == "x" ? extras() : (page == "drum" ? drums() : melodic(page == "m16" ? 16 : (page == "m12" ? 12 : 8))))

    /// The plan the page would hand the strip, by hand.
    private static func plan(_ c: Case) -> EuclideousStripPlan {
        var hits = [EuclideousStripHit](repeating: EuclideousStripHit(), count: c.steps), k = 0
        for i in 0..<c.steps where c.hits[i] {
            var h = EuclideousStripHit(); h.kind = .hit; h.tick = i; h.column = k % 8 + 1
            if !c.drum {
                if c.riffOn { h.chip = EuclideousStripChip(rank: c.riffRanks[k % c.riffRanks.count], column: k % 8 + 1, hollow: c.hollow.contains(k), grey: false); h.extraRanks = c.extra[k] ?? [] }
                if c.stackOn, !c.unknown.contains(k) { h.predictedStackRanks = c.stackRanks[(c.gaps ? i : k) % c.stackRanks.count] }
                h.off = EuclideousStripOff(riffDue: c.riffOn, riffOff: c.riffOff.contains(k), stackDue: c.stackOn, stackOff: c.stackOff.contains(k))
            }
            hits[i] = h; k += 1
        }
        var p = EuclideousStripPlan(legs: [EuclideousStripLeg(hitSteps: (0..<c.steps).filter { c.hits[$0] }.map { EuclidHitStep(tick: $0, bufIdx: $0) }, hits: hits)], sweepLength: c.steps, cfg: nil, lapStartTick: nil,
                                    riffPlays: c.riffOn, shadowed: false, hitsPhrase: "", lane: c.lane)
        p.notesGaps = c.gaps; p.drum = c.drum; p.playDrumOn = c.riffOn; p.playSwapOn = c.stackOn
        p.altHitSteps = c.alt; p.riffSourceColor = c.source.map { euclideousLaneTokens[$0 % 4] }; p.ratchDrumTicks = c.ratchDrum; p.ratchKitTicks = c.ratchKit
        // which rows are there: a MELODIC lane's by its parts; a DRUM lane's by `LaneStripTidy.drumRows`, as the page passes them (`EuclideousPage.laneStripPlan`)
        var drumLine = EuclidLine(); drumLine.laneMode = .drum; drumLine.riffOn = c.riffOn; drumLine.swapOn = c.kitOn; drumLine.notesOn = c.stackOn
        let rows = LaneStripTidy.drumRows(drumLine)
        p.riffPartOn = c.drum ? rows.drum : c.riffOn; p.notesPartOn = c.drum ? rows.kit : c.stackOn
        return p
    }
    /// What has been sent so far in this pass: a note that ended on each step before the playhead's, and one still held on the playhead's own.
    private static func notes(_ c: Case) -> (riff: [NoteRollNote], stack: [NoteRollNote]) {
        guard let ph = c.playhead else { return ([], []) }
        var riff: [NoteRollNote] = [], stack: [NoteRollNote] = [], k = 0
        for i in 0...min(ph, c.steps - 1) {
            let on = Double(i) * sub, end: Double? = i == ph ? nil : on + sub * 0.5
            func note(_ pitch: Int, rank: Int = 0, second: Bool = false) -> NoteRollNote { NoteRollNote(onBeat: on, endBeat: end, pitch: UInt8(pitch), velocity: 100, outs: 1, rank: UInt8(rank), secondDrum: second) }
            if c.drum {
                let kit = c.stackOn && c.kitOn && c.kit.contains(i)
                if c.hits[i], c.riffOn, !(kit && !c.layer) { riff.append(note(36 + c.lane)) }
                if kit { stack.append(note(42 + c.lane, second: true)) }
            } else if c.hits[i] {
                if c.riffOn, !c.riffOff.contains(k) { riff.append(note(60, rank: c.riffRanks[k % c.riffRanks.count])) }
                if c.stackOn, !c.stackOff.contains(k) { for r in c.stackRanks[(c.gaps ? i : k) % c.stackRanks.count] { stack.append(note(60 + r, rank: r)) } }
            } else if c.gaps, c.stackOn {
                for r in c.stackRanks[i % c.stackRanks.count] { stack.append(note(60 + r, rank: r)) }
            }
            if c.hits[i] { k += 1 }
        }
        return (riff, stack)
    }
    /// One row: the lane card's top row, as `laneCometRowBody` mounts it.
    private static func row(_ c: Case, width: CGFloat, ground: EuclideousRGB = LaneStripTidy.cardGround) -> some View {
        let p = plan(c), held = notes(c), accent = Color(hex: FourfoldLaneTone.dark[c.lane % 4]), now = c.playhead.map { (Double($0) + 0.5) * sub } ?? 0
        let hitSteps = (0..<c.steps).filter { c.hits[$0] }, stepOf: (Double) -> Int = { Int(($0 / sub).rounded()) }
        var line = EuclidLine(); line.steps = c.steps; line.pulses = hitSteps.count
        // page x: a CC curve over the pass (a value 0…127 by beat), with a dot at each hit
        let ccPoints: [CGPoint] = (0...16).map { CGPoint(x: Double($0) / 16 * Double(c.steps) * sub, y: 64 + 52 * sin(Double($0) / 16 * 2 * .pi * 1.5)) }
        let cc: EuclideousStripCCInput? = c.cc ? EuclideousStripCCInput(points: ccPoints, dots: hitSteps.map { CGPoint(x: Double($0) * sub, y: emitterCCTraceValue(ccPoints, atBeat: Double($0) * sub) ?? 64) }, barBeats: Double(c.steps) * sub) : nil
        func button(_ second: Bool) -> AnyView {
            let on = second ? c.stackOn : c.riffOn, mine = second ? held.stack : held.riff
            var chip: EuclideousPartNoteChip? = nil, drumChip: EuclideousDrumPlayChip? = nil
            if on, c.playhead != nil, !c.drum { chip = euclideousPartNoteChip(held: mine, hits: p.legs[0].hits, stepOf: stepOf, hitSteps: second && c.gaps ? Array(0..<c.steps) : hitSteps, now: now) }
            if on, c.playhead != nil, c.drum, let pitch = euclideousDrumPlayPitch(held: mine, secondDrum: second, now: now) {
                drumChip = EuclideousDrumPlayChip(label: "\(pitch)", fill: euclideousDrumPlayChipFill(lane: c.lane, f: 1), sounding: mine.contains { $0.endBeat == nil })
            }
            return AnyView(EuclideousPartPlayButton(isNotes: second, accent: accent, on: on, sounding: on && mine.contains { $0.endBeat == nil }, noteChip: chip, drumNoteChip: drumChip, railEdge: second ? .bottom : .top,
                                                    nameOverride: c.drum ? (second ? "KIT" : "DRUM") : nil, inert: c.drum && second && !c.kitOn, lane: c.lane, ground: ground, onTap: { }))
        }
        return EuclidLaneBox(idx: c.lane, line: line, width: width, height: EuclideousLaneCardMetrics.cometRowH, accent: accent, selected: false, touched: false,
                             clock: EuclidLiveClock(stepBeats: sub, cols: 8, anchor: now, anchorAt: Date(), tempo: page == "cost" ? 120 : 0, playing: c.playhead != nil), rate: .r1_16, spanN: 0,
                             onRotateDelta: { _ in }, onHitsDelta: { _ in }, onStepsDelta: { _ in }, onAllRotateDelta: { _ in }, onAllHitsDelta: { _ in }, onDragState: { _, _ in },
                             onSelect: { }, onToggleEnabled: { },
                             strip: p, riffHeld: { held.riff }, stackHeld: { held.stack }, ccInput: cc, pulseLane: c.lane, hitColourLane: c.hitLane, soloButton: button(true), soloButtonWidth: EuclideousLaneCardMetrics.playButtonW,
                             soloDim: c.soloedOut, leadTile: button(false),
                             partsOffDim: !c.riffOn && !c.stackOn, compact: true, grouped: true, patternOverride: c.hits, tidyGround: ground)
            .frame(width: width, height: EuclideousLaneCardMetrics.cometRowH)
    }
    /// The stage's own picture, written to the app's temporary folder (a folder of the Mac's under a simulator); `run.sh` copies it out. Cropped to the rows, at the screen's own pixels.
    private static func writePicture() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { print("STRIPS png: none (no window)"); return }
        let format = UIGraphicsImageRendererFormat(); format.scale = window.screen.scale; format.opaque = true; format.preferredRange = .standard   // plain sRGB, eight bits a channel: a colour in the file is the colour asked for
        let area = CGRect(x: 0, y: 0, width: min(window.bounds.width, pictureSize.width), height: min(window.bounds.height, pictureSize.height))
        let image = UIGraphicsImageRenderer(bounds: area, format: format).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("strips-\(page)\(has("--light") ? "-light" : "").png")
        do {
            guard let png = image.pngData() else { print("STRIPS png: none (no data)"); return }
            try png.write(to: url)
            print("STRIPS png: \(url.path)")
            print("STRIPS png size: \(Int(area.width * format.scale)) x \(Int(area.height * format.scale)) px, window \(Int(window.bounds.width)) x \(Int(window.bounds.height)) pt at \(format.scale)x")
        } catch { print("STRIPS png: none (\(error))") }
    }
    private static let pictureSize = CGSize(width: 748, height: 812)                 // the two columns and nine rows, with the stage's margins
    private static let fullWidth: CGFloat = 360.667                                  // the FULL card's content width at the landscape reference (380.667 less 10 a side)
    private static let compactWidth: CGFloat = 300                                   // PLAY RIFF, steps and PLAY STACK of a Compact strip (sixteen steps are slim there)
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("LANE STRIP TIDY stage \u{00B7} \(Self.page)\(Self.has("--light") ? " \u{00B7} light" : "")").font(.system(size: 11, design: .monospaced)).foregroundColor(.gray)
            ForEach(Self.cases.indices, id: \.self) { i in
                let c = Self.cases[i]
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(i + 1)  \(c.name)").font(.system(size: 10, design: .monospaced)).foregroundColor(.gray)
                    HStack(spacing: 28) {
                        Self.row(c, width: Self.fullWidth).padding(10).background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))
                        Self.row(c, width: Self.compactWidth, ground: LaneStripTidy.compactGround).padding(.horizontal, 3).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1D1E22)))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(hex: 0x111318).ignoresSafeArea())                                       // the root's ground
        .background(FourfoldAppearanceAnchor(raw: Self.appearance).frame(width: 0, height: 0))    // dark or light, as the root view sets it
        .onAppear {
            print("STRIPS on stage: \(Self.page), \(Self.cases.count) rows")
            if Self.page != "cost" { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { Self.writePicture() } }   // once the strips have drawn their held frame
            #if DEBUG
            if EuclideousStripDrawProbe.enabled {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { EuclideousStripDrawProbe.reset() }       // after the launch has settled
                DispatchQueue.main.asyncAfter(deadline: .now() + 23) {
                    let n = max(1, EuclideousStripDrawProbe.draws)
                    print("STRIPS cost: \(String(format: "%.1f", EuclideousStripDrawProbe.seconds / Double(n) * 1e6)) us a draw over \(EuclideousStripDrawProbe.draws) draws in 20 s (\(String(format: "%.2f", EuclideousStripDrawProbe.seconds * 1000 / 20)) ms of drawing a second)")
                }
            }
            #endif
        }
    }
}
