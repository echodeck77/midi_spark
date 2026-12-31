//  PageLiveViews.swift — PAGE BUILDS (2026-12-31, Docs/plan-page-builds.md): what the music moves on the page, without the page being built for it.
//  The page is built for an edit, a chord or pool change, the transport. What a hit changes is in `EuclideousWalkLive`, which nothing publishes: a view with a frame clock reads it at each frame. A part of the page that has no frame clock of
//  its own is wrapped in an `EuclideousLiveLeaf`, which is drawn again by itself when its tick moves.

import Combine
import SwiftUI

/// Each lane's riff step and hit count, as the engine last published them (the 30 Hz poll). One for each instance: every window that shows its page reads the same.
final class EuclideousWalkLive {
    private(set) var positions: [Int] = [-1, -1, -1, -1]
    private(set) var state: [Int64] = [0, 0, 0, 0]
    /// True: a lane has hit since the last look.
    func update(positions p: [Int], state s: [Int64]) -> Bool {
        guard p != positions || s != state else { return false }
        positions = p; state = s; return true
    }
    /// The words VoiceOver and Switch Control read (which lane's arrow is on a cell, which step a strip is on) are worked out as the page is built. While one of them runs, the page is built at every hit, as it always was before.
    /// `--page-on-hits` holds it so: for the UI tests that read those words, and to compare.
    static var buildsPage: Bool { forced || UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning }
    private static let forced = ProcessInfo.processInfo.arguments.contains("--page-on-hits")
    #if DEBUG
    /// Each lane's latest event with a riff column, for the walk's timing log.
    private(set) var latest: [Router.EuclideousNoteViewEventSnapshot?] = [nil, nil, nil, nil]
    func note(_ events: [[Router.EuclideousNoteViewEventSnapshot]]) { for lane in 0..<4 { if let e = events[lane].last(where: { $0.column >= 0 }) { latest[lane] = e } } }
    #endif
}

/// "Draw again", for the leaves that look at it.
final class EuclideousLiveTick: ObservableObject {
    @Published private(set) var count = 0
    func tick() { if !FourfoldLiveCheck.deaf { count &+= 1 } }
}

/// What one view of a page follows by itself (each has its own, `FourfoldPagePlace`: a page that is away must not be drawn, unseen, by what moves for another).
final class EuclideousPageTicks {
    let hits = EuclideousLiveTick()            // a lane has hit
    let passes = EuclideousLiveTick()          // a lane has begun another pass: its strip shows other notes
    let polled = PassthroughSubject<Void, Never>()      // the 30 Hz poll is done: the page looks whether a pass has begun
}

/// The RIFF tab's walk: what each lane's trail shows and when its reset last ticked. The strip reads it at each frame.
final class EuclideousWalkTrails {
    var trails = [EuclideousRiffWalkTrail](repeating: EuclideousRiffWalkTrail(), count: 4)
    var prevStep = [Int](repeating: -1, count: 4)
    var tickAt = [Date?](repeating: nil, count: 4)
    var prevBeat = -1.0
}

/// The pass each lane was in at the page's last look.
final class EuclideousPassSeen {
    struct Pass: Equatable { var start: Int64 = 0, ordinal: Int64 = 0, step: Int64 = 0 }
    private var last: [Pass] = []
    func changed(to now: [Pass]) -> Bool { defer { last = now }; return now != last }
}

/// A part of the page that is drawn again by itself when its tick moves, and with the page as before. Like `EuclideousStackBreak`, whose place it takes, it starts its content from a shallow stack.
struct EuclideousLiveLeaf: View {
    @ObservedObject private var tick: EuclideousLiveTick
    private let content: () -> AnyView
    init(_ tick: EuclideousLiveTick, _ content: @escaping () -> AnyView) { _tick = ObservedObject(wrappedValue: tick); self.content = content }
    var body: some View { FourfoldStackProbe.note(); FourfoldBuildMeter.leafDrawn(); return content() }
}
