//  FourfoldTransportClock.swift
//  FOURFOLD Step 3 (2026-10-23, Docs/standalone-plan.md): the standalone app's INTERNAL TRANSPORT as a pure value — the second source of the one beat the Kernel consumes (seam rule 2: the host's beat is the clock; in the
//  standalone app the app is the host). Foundation-only, no audio, no atomics: the app's audio thread owns one of these and feeds it the render timeline; the UI reaches it through the engine's mailbox as DESIRED state.
//
//  Derived, never accumulated: the beat is a pure function of (anchor beat, anchor sample, tempo, the buffer's sample time). A tempo change re-anchors at the buffer start, so the beat is continuous across it. PLAY always starts at
//  beat 0 (like a hardware sequencer; the engine sees an ordinary transport start edge), STOP freezes the beat where it was.

import Foundation

struct FourfoldTransportClock: Equatable {
    static let tempoRange: ClosedRange<Double> = 30...300

    private(set) var sampleRate: Double
    private(set) var tempo: Double
    private(set) var playing = false
    private var anchorBeat = 0.0
    private var anchorSample = 0.0
    /// After the audio timeline restarts (engine restart / route change the sample time begins again from ~0) the NEXT buffer re-anchors here so the beat carries on instead of jumping.
    private var pendingRestartBeat: Double? = nil
    /// ABLETON LINK: where the last buffer that followed Link ended — the next one starts exactly there. nil whenever Link is not driving a running clock.
    private var linkEnd: Double? = nil

    init(sampleRate: Double, tempo: Double = 120) {
        self.sampleRate = sampleRate
        self.tempo = Self.clamped(tempo)
    }

    static func clamped(_ t: Double) -> Double { t.isFinite ? min(max(t, tempoRange.lowerBound), tempoRange.upperBound) : 120 }

    /// The beat at `sampleTime` (a buffer's start): moving while playing, frozen at the stop position otherwise.
    func beat(at sampleTime: Double) -> Double {
        guard playing, sampleRate > 0 else { return anchorBeat }
        return anchorBeat + (sampleTime - anchorSample) / sampleRate * tempo / 60.0
    }

    /// Samples from `sampleTime` to the next whole beat (the musical-context block's `sampleOffsetToNextBeat`); 0 when stopped.
    func samplesToNextBeat(at sampleTime: Double) -> Int {
        guard playing, tempo > 0 else { return 0 }
        let b = beat(at: sampleTime)
        let frac = b - b.rounded(.down)
        return Int(((1.0 - frac) * sampleRate * 60.0 / tempo).rounded(.down))
    }

    /// Bring the clock to the DESIRED state at the START of the buffer at `sampleTime`. Level-triggered on purpose: a UI command can never be lost, only coalesced (PLAY then STOP inside one buffer is nothing).
    mutating func sync(desiredPlaying: Bool, desiredTempo: Double, at sampleTime: Double) {
        if let b = pendingRestartBeat {                       // the timeline restarted: carry the beat over
            anchorBeat = b; anchorSample = sampleTime; pendingRestartBeat = nil
        }
        let want = Self.clamped(desiredTempo)
        if want != tempo {
            anchorBeat = beat(at: sampleTime); anchorSample = sampleTime   // re-anchor so the beat is continuous across the change
            tempo = want
        }
        if desiredPlaying != playing {
            if desiredPlaying { playing = true; anchorBeat = 0; anchorSample = sampleTime }   // a start edge: from the top
            else { anchorBeat = beat(at: sampleTime); playing = false }                         // a stop edge: freeze
        }
    }
    /// HEADER v2 §6.2: ■ while stopped — put the frozen position back at bar 1 beat 1. A no-op while playing (PLAY already
    /// starts from beat 0; the next PLAY re-anchors regardless). No sample arg needed: a stopped `beat(at:)` returns `anchorBeat`.
    mutating func returnToStart() {
        guard !playing else { return }
        anchorBeat = 0; pendingRestartBeat = nil; linkEnd = nil
    }

    // MARK: - ABLETON LINK (2026-12-22): follow the session's shared beat

    /// What one buffer does while Link is in charge: `start` = the frame at which the transport starts running inside it (the shared bar line). nil = no start edge inside it.
    /// Frames before `start` are rendered STOPPED and the rest PLAYING from beat 0, so the engine never sees a negative beat (the count-in) and the first step lands on its sample.
    struct LinkWindow: Equatable { var start: Int? = nil }

    /// Beats the clock may be away from Link before it is corrected at all (a quarter of a millisecond at 120). Below it the tempo stays exactly the session's.
    static let linkDeadband = 0.0005
    /// Beats of error that are caught up by running briefly faster or slower; more than this (joining a session, a seek) is a jump to Link's position.
    static let linkSlewLimit = 0.25

    /// Follow Link for the buffer of `frames` samples at `sampleTime`. `startBeat`/`endBeat` are Link's beat at the buffer's first sample and just past its last, already in Fourfold's beats (`FourfoldLinkTempo`);
    /// `tempo` is the session tempo, likewise. Buffers are CHAINED: each starts exactly where the last ended, and the error against Link is taken out through the buffer's own tempo. The engine treats a gap of a
    /// thousandth of a beat as a seek and tests its windows half-open, so raw per-buffer readings (which carry the host clock's jitter) would drop or double steps.
    /// On a `start` the caller renders the first part with the clock still stopped, then calls `beginLink` for the rest.
    mutating func follow(linkPlaying: Bool, startBeat: Double, endBeat: Double, tempo session: Double, frames: Int, at sampleTime: Double) -> LinkWindow {
        pendingRestartBeat = nil
        let nominal = Self.clamped(session)
        guard linkPlaying, frames > 0, sampleRate > 0, startBeat.isFinite, endBeat.isFinite, endBeat > startBeat else {
            if playing { anchorBeat = linkEnd ?? beat(at: sampleTime); playing = false }     // a stop edge: freeze
            linkEnd = nil; tempo = nominal
            return LinkWindow()
        }
        if endBeat <= 0 {                                                                    // the count-in: hold at the top, stopped
            playing = false; anchorBeat = 0; linkEnd = nil; tempo = nominal
            return LinkWindow()
        }
        guard playing, startBeat > -Self.linkSlewLimit else {
            playing = false; anchorBeat = 0; linkEnd = nil; tempo = nominal
            guard startBeat < 0 else { return LinkWindow(start: 0) }
            return LinkWindow(start: min(frames - 1, Int((-startBeat / (endBeat - startBeat) * Double(frames)).rounded(.up))))
        }
        let from = linkEnd ?? beat(at: sampleTime)                                           // the first buffer after the internal clock: carry on from where it was
        anchorLink(from: from, startBeat: startBeat, endBeat: endBeat, nominal: nominal, frames: frames, at: sampleTime)
        return LinkWindow()
    }

    /// The start edge found by `follow`: play the buffer's remaining `frames` from `sampleTime`. A start seen within a slew of the bar line begins at beat 0, so step 1 is never skipped by a rounding error;
    /// a later one (another app started while the audio was still coming up) joins at Link's position.
    mutating func beginLink(startBeat: Double, endBeat: Double, tempo session: Double, frames: Int, at sampleTime: Double) {
        playing = true
        let from = startBeat < Self.linkSlewLimit ? 0 : startBeat
        anchorLink(from: from, startBeat: startBeat, endBeat: endBeat, nominal: Self.clamped(session), frames: frames, at: sampleTime)
    }

    private mutating func anchorLink(from: Double, startBeat: Double, endBeat: Double, nominal: Double, frames: Int, at sampleTime: Double) {
        anchorSample = sampleTime; tempo = nominal
        let error = startBeat - from
        if abs(error) > Self.linkSlewLimit { anchorBeat = max(0, startBeat) } else { anchorBeat = from }
        let minutes = Double(frames) / sampleRate / 60
        if abs(endBeat - (anchorBeat + minutes * nominal)) > Self.linkDeadband {
            tempo = min(max((endBeat - anchorBeat) / minutes, nominal / 2), nominal * 2)
        }
        linkEnd = anchorBeat + minutes * tempo
    }

    /// Link has been switched off: the internal clock carries on from exactly where Link left it.
    mutating func leaveLink(at sampleTime: Double) {
        guard let end = linkEnd else { return }
        anchorBeat = end; anchorSample = sampleTime; linkEnd = nil
    }

    /// The audio timeline is about to restart (engine restart, possibly at another sample rate): remember where the beat is, and re-anchor on the next buffer.
    mutating func timelineWillRestart(lastSampleTime: Double, newSampleRate: Double) {
        pendingRestartBeat = beat(at: lastSampleTime)
        sampleRate = newSampleRate
    }
}

/// ABLETON LINK: a session may run at 20…999 BPM, Fourfold at 30…300. Outside its range Fourfold runs at the session tempo halved or doubled until it fits (Ableton's TEMPO-4 rule), and its beats scale the same way.
enum FourfoldLinkTempo {
    /// Fourfold beats per session beat: 1 whenever the session tempo is in range.
    static func ratio(session: Double) -> Double {
        guard session.isFinite, session > 0 else { return 1 }
        var r = 1.0
        while session * r > FourfoldTransportClock.tempoRange.upperBound, r > 1.0 / 64 { r /= 2 }
        while session * r < FourfoldTransportClock.tempoRange.lowerBound, r < 64 { r *= 2 }
        return r
    }
    /// The tempo Fourfold plays and shows for a session tempo (never rounded: a peer's 120.5 is 120.5).
    static func local(session: Double) -> Double { FourfoldTransportClock.clamped(session * ratio(session: session)) }
    /// The same, for the readout and for keeping: Link stores whole microseconds per beat, so a 130.5 comes back as 130.50003. Cleaned to two decimals; the clock itself uses `local`.
    static func shown(session: Double) -> Double { (local(session: session) * 100).rounded() / 100 }
    /// The session tempo to propose when the user picks `local`: scaled back up when the session is running at a multiple AND the result reads as what they picked; otherwise the picked tempo itself.
    static func proposal(local: Double, session: Double) -> Double {
        let scaled = local / ratio(session: session)
        return (20...999).contains(scaled) && abs(Self.local(session: scaled) - local) < 1e-6 ? scaled : local
    }
    /// One 4/4 bar of Fourfold's, in session beats: what "the next bar" means when PLAY waits for the others.
    static func quantum(session: Double) -> Double { 4 / ratio(session: session) }
}

/// The BPM readout: a whole number, or one decimal place when the tempo (a Link peer's) is not whole.
func fourfoldTempoText(_ bpm: Double) -> String {
    let tenths = (bpm * 10).rounded() / 10
    return tenths == tenths.rounded() ? "\(Int(tenths))" : String(format: "%.1f", tenths)
}
/// − and +: the next whole tempo in that direction (120.5 goes to 120 or 121; 120 to 119 or 121). Judged on the tempo as SHOWN, so 120.04 steps like 120.
func fourfoldTempoStep(_ bpm: Double, up: Bool) -> Double {
    let shown = (bpm * 10).rounded() / 10
    return FourfoldTransportClock.clamped(up ? shown.rounded(.down) + 1 : shown.rounded(.up) - 1)
}

/// ABLETON LINK: who needs what while Fourfold is stopped or in the background (Ableton's BACKGROUND-1…3).
struct FourfoldLinkPresence: Equatable {
    var playing = false, foreground = true, linkEnabled = false, startStopSync = false
    /// Another app may start Fourfold at any moment.
    var awaitsRemoteStart: Bool { linkEnabled && startStopSync }
    /// Keep the silent audio running: while playing, or while a remote start must be answered on its bar line.
    var holdsAudio: Bool { playing || awaitsRemoteStart }
    /// Stay visible to the other Link apps.
    var linkActive: Bool { foreground || holdsAudio }
}

/// Where an event the AU stamped at `eventSample` (the render timeline) falls on the mach host clock, given the buffer's own (sample, host) stamp — what CoreMIDI wants on a packet so the receiver sees sample-accurate spacing.
/// `numer`/`denom` are `mach_timebase_info`. An event before the buffer, absurdly far past it, or `AUEventSampleTimeImmediate` (0xFFFFFFFF00000000 — a NEGATIVE Int64) is stamped at the buffer start.
func fourfoldHostTime(eventSample: Int64, baseSample: Double, baseHost: UInt64, sampleRate: Double, numer: UInt32, denom: UInt32) -> UInt64 {
    guard sampleRate > 0, numer > 0 else { return baseHost }
    let delta = Double(eventSample) - baseSample
    guard delta > 0, delta < sampleRate * 4 else { return baseHost }
    let nanos = delta / sampleRate * 1_000_000_000
    return baseHost &+ UInt64(nanos * Double(denom) / Double(numer))
}
