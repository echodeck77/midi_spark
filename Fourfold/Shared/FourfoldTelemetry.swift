//  FourfoldTelemetry.swift
//  FOURFOLD Step 2 (2026-10-23): the fast-changing display clock Fourfold's page reads — the part of the 8x8 host's `LiveTelemetry` (AudioUnitViewController.swift) that the Fourfold page uses, and nothing else.
//  A plain class held by the root view via @State: @State tracks the REFERENCE, so the 4 Hz re-anchor and the 30 Hz strike feed mutate it WITHOUT re-running the page body (the CPU lesson that class was made for).

import Foundation

/// The STANDALONE app's own tempo (main thread only; `FourfoldAppModel` keeps it current); nil in a host. Read through `euclideousPageTempo`.
var fourfoldAppTempo: Double? = nil
extension KernelDiag {
    /// The polled diagnostics with the tempo the page works with (`euclideousPageTempo`).
    func withPageTempo() -> KernelDiag { var d = self; d.tempo = euclideousPageTempo(engine: tempo, app: fourfoldAppTempo, playing: effectivePlaying); return d }
}

final class FourfoldTelemetry {
    /// CARD BACKS §5: the notes each part struck (the rolls) and when each output last took one (the jack lights).
    let rolls = NoteRollLive()
    /// OUT GRID (2026-12-24): the same notes as the OUT tab shows them (kept in seconds, so a host loop doesn't wipe its labels), and what its two mute taps remember.
    let out = OutGridLive()
    /// GRID CHANCE amendment 2 (2026-11-24): the chance rolls that fired / dropped, flashing the % toggle's cells — observed by the toggle's own frame clock only.
    let gridChanceFlash = GridChanceFlashLive()
    /// (RATCH tab §3.10, each output's pattern index at its latest emitter hit, is each view's own since 2026-12-26: `FourfoldPagePlace.emitters`.)
    let cc = EmitterRatchetLive()
    /// DRUM VELOCITY TAB §2.6: each DRUM lane's last sent DRUM / KIT velocity and last KIT note — plain values the tab's TimelineView reads (never the page body).
    let drumVel = DrumLiveVelModel()   // CC tab (Nov 2026): each output's current CC value (reuses the packed one-byte-per-output live model)
    // The BEAT anchor (4 Hz): the playheads extrapolate the beat from (anchor, anchorAt) at 30 fps, so it only needs re-anchoring periodically.
    private var clock = FourfoldBeatAnchor()
    var beatAnchor: Double { clock.beat }
    var beatAnchorAt: Date { clock.at }
    var tempo: Double { clock.tempo }
    private(set) var beat = 0.0
    /// PAGE BUILDS (2026-12-31): each lane's riff step and hit count. The page reads it where it draws; nothing is built for it.
    let walk = EuclideousWalkLive()
    var beatsPerBar = 4.0         // the host's real bar length (quarter notes), re-read every 4 Hz poll — see `Router.beatsPerBar`

    private var stopped = FourfoldStoppedBeat()
    /// The rule, with why, is `FourfoldBeatAnchor`'s. True: a song that stands still has been moved, and the page has to be drawn for it (`FourfoldStoppedBeat`). What was struck where it stood before is forgotten first: in that one picture a PLAY button's
    /// triangle would be lit for a note the song stands on again but doesn't sound (the 30 Hz poll forgets it a moment too late, and after a step back of half a beat or less not at all).
    @discardableResult func syncBeat(_ b: Double, tempo t: Double, playing: Bool, at when: Date) -> Bool {
        beat = b; clock.sync(b, tempo: t, playing: playing, at: when)
        guard stopped.moved(to: b, playing: playing) else { return false }
        rolls.clear(); return true
    }

    /// PULSE (ferry 2026-10-20, §9.2): the strike feed every strike effect reads.
    let pulse = EuclideousPulseFeed()
}

