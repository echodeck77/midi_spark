//  MutationOracleTests.swift — ENGINE HARDENING 1 (2026-11-21), §6 kill oracle.
//  A FAST, high-coverage pin of the rendered MIDI stream for a spread of corpus documents — the oracle the
//  mutation check (Scripts/mutation-check.py) runs after each one-line mutation of Derivations/Router/
//  SnapshotBuilder. Any mutation that changes a single emitted byte for any of these documents moves a hash
//  and fails here (the mutant is KILLED). It renders in a few seconds so a mutant costs ~a rebuild, not a
//  20-minute suite. It is also a plain regression pin in the normal suite.
//
//  Re-pin after an INTENTIONAL engine change (same CAPTURE-line workflow as the other goldens): run it, paste
//  the printed CAPTURE values, note why. These are NOT a second sound oracle — the harness golden is that —
//  they exist to be dense and fast for mutation scoring.

import XCTest

final class MutationOracleTests: XCTestCase {

    /// FNV-1a over every emitted (sample, cable, b0, b1, b2) of an 8-bar render under a held C-major chord.
    private func hash(_ name: String) -> (UInt64, Int) {
        let doc = (HardeningCorpus.presets + HardeningCorpus.authored).first { $0.name == name }!.make()
        let rec = HardeningCorpus.renderContinuous(doc, beats: 32)
        var h: UInt64 = 0xcbf29ce484222325
        func mix(_ v: UInt64) { h = (h ^ v) &* 0x100000001b3 }
        for e in rec.events { mix(UInt64(bitPattern: e.sample)); mix(UInt64(e.cable)); mix(UInt64(e.b0)); mix(UInt64(e.b1)); mix(UInt64(e.b2)) }
        return (h, rec.events.count)
    }

    // A spread across the feature map incl. the mutation-targeted edges (tilt/custom/tie/root).
    // GATE TAB (2026-12-09): 13 hashes re-pinned — lengths come from the gate walks (+ the SAME-NOTE GAP on a note reaching its repeat); every event count is unchanged.
    private let pins: [String: (UInt64, Int)] = [
        "(default)": (5770477147280114621, 264),
        "CHORD ARP": (17750818119269804527, 560),
        "EUCLID directions": (10738020819260587581, 700),
        "EUCLID custom tiny": (7659236097281459359, 864),
        "FIVE ON EIGHT": (11004653140067573815, 356),
        "INPUTS lanes apart": (3800877131551234889, 264),
        "INPUTS root transpose": (13505424057929335565, 264),
        "MIX routing": (16521783781682598485, 200),
        "RIFF LEAD": (13990756770323983739, 240),
        "RIFF tie advance": (3561081108132399161, 264),
        "RIFF walks": (12735453925955962861, 264),
        "STACK ARP": (17353046469984731783, 560),
        "STACK lit": (14082956244866600681, 348),
        ]

    func testTheMutationOraclePinsHold() {
        var captures: [String] = []
        var failed = false
        for (name, want) in pins.sorted(by: { $0.key < $1.key }) {
            let (h, n) = hash(name)
            captures.append("        \"\(name)\": (\(h), \(n)),")
            if want.0 == 0 { failed = true; continue }   // uncaptured pin
            if (h, n) != want { failed = true; XCTFail("\(name): (\(h), \(n)) != pinned \(want)") }
        }
        if failed { print("MUTATION ORACLE CAPTURE:\n" + captures.joined(separator: "\n")) }
        XCTAssertFalse(pins.values.contains { $0.0 == 0 }, "mutation oracle has uncaptured pins — paste the CAPTURE block")
    }
}
