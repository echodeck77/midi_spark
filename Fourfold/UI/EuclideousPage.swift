//  EuclideousPage.swift
//  MidiSpark — EUCLIDEOUS (Paul 2026-10-05): a standalone, playable 4-lane EUCLID instrument.
//  Reuses the EXACT lane box/comet bar/gesture pad ProcessorBox's own EUCLID editor uses
//  (EuclidLaneUI.swift), sized generously to fill the screen rather than squeezed into a small
//  inline processor panel — "four Euclid lanes in the centre of the screen... a playable,
//  grabbable instrument." Presented as a plain overlay (DiagView's root ZStack), the same
//  mechanism CogPage uses (engine never stops), but NOT CogPage's small bounded-card sizing.
//  Foundation/SwiftUI/UIKit-only, same seam as every other GridUI/BuildPage file.
//
//  PAGE REWORK (Paul 2026-10-07, ratified spec `Docs/SPEC-euclideous-rework.md` + mockup
//  `Docs/euclideous-rework-mockup-2026-10-07.html`): the riff editor moved onto the page itself
//  (fixed 8 steps, no popup); new GLOBAL reset-span/main-out/key+scale/source-mode controls;
//  the old IN A/B/C/D selector is gone (MIDI mode now reads receivers 1 and 4 behind the
//  scenes — see BuildSceneLogic.swift/SnapshotBuilder.swift); each lane gained PATTERN/RIFF/MASK
//  tabs under its XY pads; a brand-new per-lane EUCLID MASK (pattern/transport only — its
//  actual effect is explicitly deferred, §4 of the spec); lane boxes are now square; hit/miss
//  beacons are removed.
//
//  RESET SPAN (Paul 2026-10-08, direct follow-up): reset span is a real engine feature — it
//  re-anchors every lane's own K/N/rotate pattern AND the riff's own advance ordinal every N
//  bars (Router.swift, `runEuclidLine`'s span override), including a hard reset of DRUNK's walk.
//
//  FERRY — riff control, riff display, portrait + landscape (Paul 2026-10-08, rulings, supersedes
//  the single-row riff + note-name display from the entry above): (1) the riff grid is BACK to the
//  original 8-column × 8-rank MATRIX (tap to set a step's rank, tap the same cell again to clear to
//  rest), neutral-coloured cells, not lane-coloured — the single-row level-bar design and its
//  rank/note-name readout are GONE entirely, not relocated. (2) the whole page is now genuinely
//  orientation-aware: PORTRAIT stacks header → 2×2 lane grid → riff grid; LANDSCAPE puts the lane
//  grid on the left and the riff grid on the right, filling the height below a shared header — both
//  computed fresh from the real view bounds on every size change, no fixed widths/heights. Lane
//  boxes stay square in both; XY pads and riff cells have protected minimum sizes that spacing and
//  text shrink around, never the reverse. The HITS/OFFS pad's old verbose face text ("N HITS OUT OF
//  M") truncated under pressure — replaced with a compact "K/N · ±R" format, matching the format
//  VEL/GATE already used and the ratified mockup's own literal example string.

import SwiftUI
import UIKit

/// KIT CARD V2 §4.3/§4.5 — a pending SAVE/RENAME text prompt.
struct KitNameAlertRequest: Identifiable { let id = UUID(); let title: String; let prefill: String; let onSave: (String) -> Void }

/// Presents a UIAlertController text prompt from its OWN window (extension-safe — no `UIApplication.shared`). Mounted
/// 0-size in `pageBody`; set `request` to show it. iOS-15 safe (SwiftUI's TextField-in-.alert is iOS 16).
struct KitNameAlertPresenter: UIViewRepresentable {
    @Binding var request: KitNameAlertRequest?
    func makeUIView(context: Context) -> UIView { let v = UIView(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: UIView, context: Context) {
        guard let req = request else { return }
        DispatchQueue.main.async {
            request = nil
            guard var top = v.window?.rootViewController else { return }
            while let p = top.presentedViewController { top = p }
            guard !(top is UIAlertController) else { return }
            let a = UIAlertController(title: req.title, message: nil, preferredStyle: .alert)
            a.addTextField { tf in tf.text = req.prefill; tf.autocapitalizationType = .allCharacters; tf.clearButtonMode = .whileEditing }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            a.addAction(UIAlertAction(title: "Save", style: .default) { _ in req.onSave(a.textFields?.first?.text ?? "") })
            top.present(a, animated: true)
        }
    }
}

// EUCLIDEOUS INVERT (euclideousInvertLine/euclideousEnsureMissDefaults) and the NOTE/OCTAVE cycle
// (euclideousNoteSelCycle/euclideousStepNoteSel) live in Derivations.swift (Paul 2026-10-05) —
// Foundation-only, so they reach the macOS unit-test target; this file only CALLS them. (The rate
// stepper, euclideousNextRate, was REMOVED 2026-10-06 — superseded by ratePopupCard below.)

// The 4 two-axis gesture pads (EuclideousGestureTab/EuclideousXYAxis/EuclideousXYPad/
// EuclideousPadFramePreferenceKey/EuclideousPadValues et al.) that used to live here — HITS/OFFSET
// sharing one pad, OFFSET/STEPS another, GATE/VELOCITY a third, plus NOTE/OCT or SHIFT/OCT — were
// REMOVED WHOLESALE 2026-10-12 (usability ferry), replaced by six independent single-axis sliders
// (`EuclideousSliderField`/`EuclideousSlider`, defined further below, right beside
// `EuclideousPage.sliderRow` which lays them out — 3 vertical on the left, 3 horizontal on the right,
// per the same-day rearrangement). The ferry's own Engineering section asked for this literally: "delete
// the XY pad view code and its gesture recognisers. Leave no dead code paths."

/// The KEY tab's own on-screen frame (Paul 2026-10-12, second same-day ferry) — lets the key picker
/// anchor itself near the tab that opened it (the melody pop-up's own `EuclideousStripFramePreferenceKey`
/// solved this same "a view learns its own frame" need; that pop-up — and its preference key — is retired
/// 2026-10-13, this one stands alone now, a single rect, not a dictionary).
struct EuclideousRiffTabFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        if let v = nextValue() { value = v }
    }
}

/// PER-LANE RESET (2026-10-14 ferry §3) — a DICTIONARY, not a single rect like the key-tab key above: all 4
/// lanes' own reset chips publish their frame every frame (there are 4 simultaneous controls, not one), and
/// the popup looks up whichever lane is actually open by index — merged, not last-write-wins, so one lane
/// publishing doesn't clobber another's already-known frame.
struct EuclideousResetChipFramePreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// LONG-PRESS HELP (usability ferry §3.3, literal): "long-pressing any control for 0.5s shows a small
/// bubble above it with a one-line plain-English explanation; it disappears on release... must never also
/// change the control's value." Attached ALONGSIDE a control's own `.onTapGesture`, never replacing it —
/// SwiftUI's own gesture-recognizer exclusivity (the same mechanism UIKit's tap/long-press recognizers use
/// underneath) ensures only one of the two ever actually fires for a given touch: a quick release satisfies
/// the sibling `TapGesture` before this one's 0.5s threshold is reached, so the long-press's `perform` never
/// runs and the control's own tap action fires completely unaffected; a genuine 0.5s+ hold satisfies THIS
/// gesture first, which cancels the competing tap recognizer for that touch — the control's value never
/// changes on a long-press, by construction, not by a hand-rolled timing check. SCOPED DELIBERATELY: only
/// ever applied to a plain `.onTapGesture`-only control. The 4 XY pads (TILT/HITS/OFFSET/STEPS/GATE/VELOCITY)
/// and the mask's own drag-to-adjust parameter chips (CHANCE included) are NOT covered — both already own a
/// full-surface UIKit (`EuclideousXYPad`) or SwiftUI `DragGesture` of their own, and layering a THIRD,
/// competing gesture on top of either without a device to verify the result risked breaking a working drag/
/// pinch/double-tap interaction for a polish feature — flagged as a real, deliberate scope reduction, not an
/// oversight (two of the ferry's own 8 named examples, TILT/OFFSET and CHANCE, fall in this excluded set).
struct EuclideousHelpBubble: ViewModifier {
    let text: String
    @State private var showing = false
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if showing {
                    Text(text)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white).lineLimit(1).fixedSize()
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x22252C)))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.18), lineWidth: 1))
                        .offset(y: -28)
                        .transition(.opacity)
                        .zIndex(1000)
                        .allowsHitTesting(false)
                }
            }
            .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 30,
                                 pressing: { down in if !down { showing = false } },
                                 perform: { showing = true })
    }
}
extension View {
    /// Attach AFTER the control's own `.onTapGesture` (order doesn't affect gesture exclusivity, but keeps
    /// the call sites reading tap-then-help, matching the order the two actually resolve in).
    func euclideousHelp(_ text: String) -> some View { modifier(EuclideousHelpBubble(text: text)) }
}

/// ONE of the SIX sliders (usability ferry, 2026-10-12, REARRANGED 2026-10-12 follow-up — Paul: "3
/// vertical on the left (count, hits, velocity) and 3 horizontal on the right (offset, tilt and gate)")
/// — HITS · STEPS · OFFSET · TILT · GATE · VELOCITY (`EuclideousSliderField`, Derivations.swift),
/// replacing `EuclidGesturePad`'s own `EuclideousXYPad` bridge entirely. Absolute touch-down-sets-value,
/// single-axis, independently owned per slider: a plain SwiftUI `DragGesture` is scoped to the ONE view
/// it's attached to, so there's no shared axis-lock/dead-zone bridge left to build at all — a sideways
/// drift from one slider onto a neighbour can never hand the touch over, since SwiftUI's gesture
/// recognition commits to the view it began on for the whole gesture's lifetime (ferry Touch behaviour
/// §1: "a touch belongs to the slider it started on until it lifts... never passes to a neighbouring
/// slider").
///
/// ORIENTATION (`horizontal`): STEPS/HITS/VELOCITY stay the original vertical track (fill rises from the
/// bottom, drag reads Y); OFFSET/TILT/GATE are now horizontal (fill grows from the left, drag reads X) —
/// same pure range/frac/commit/revert/default logic either way (Derivations.swift is orientation-
/// agnostic by construction, since it only ever reasons about a 0...1 fraction), only the GEOMETRY
/// (which axis is "travel," which is "cross") and the touch-point axis read differ, all handled by
/// `travelPos`/`crossPos`/`frac(at:)` below rather than duplicating the view twice.
///
/// `onCommit` mirrors `EuclideousPage.edit(idx:_:)`'s own shape exactly — a MUTATION closure handed
/// upward, not a precomputed line value handed back — deliberately, not incidentally: `line` below is a
/// snapshot from the LAST SwiftUI render pass, so overwriting the live model with a value computed from
/// it could silently clobber a near-simultaneous edit from a DIFFERENT slider on the same lane (two
/// fingers, two sliders, one tick apart). Mutating the TRUE live line in place — read fresh at the
/// moment `edit` actually runs on the VC side — has no such race.
///
/// DOUBLE-TAP is detected manually (two short, non-moving touches inside a 0.35s window), not via a
/// sibling native `TapGesture(count: 2)` — this file's own history (`EuclidGesturePad`'s multi-
/// recognizer coexistence notes elsewhere in this codebase) treats UIKit/SwiftUI gesture-recognizer
/// coexistence as the single most device-uncertain class of bug in this exact area; a second gesture
/// layered on top of an always-live `DragGesture(minimumDistance: 0)` risks either never firing or
/// firing unpredictably, with no way to verify which off-device. Tracking it by hand inside the SAME
/// gesture's own `onEnded` removes that uncertainty entirely.
///
/// JUDGMENT CALL, flagged: the OLD pads' 2-finger "ALL LANES" drag (nudging every lane's own field at
/// once) has no equivalent anywhere in this ferry's Touch-behaviour spec — every rule describes a single
/// finger only — and the ferry's own Engineering section says to delete the old gesture code and "leave
/// no dead code paths," not to port one of its mechanisms onto a structurally different widget. Read as
/// a deliberate scope cut: multi-lane editing is still reachable by repeating the same drag on each lane
/// in turn, just no longer in one combined gesture.
/// EUCLID FROM amendment §2.3: which (root, follower) pair is mid-edit, so the root's card and the edited follower's card can
/// light up while the other followers of that root show only the quiet at-rest border.
struct EuclidEditPulse: Equatable { var root: Int; var follower: Int }

struct EuclideousSlider: View {
    let field: EuclideousSliderField
    let line: EuclidLine
    let accent: Color
    let width: CGFloat
    let height: CGFloat
    let horizontal: Bool
    var touchPad: CGFloat = 0   // 2026-10-14 ferry Fix 3: extra hit-testing margin, vertical only, horizontal
    // sliders. `var` (not `let`): a `let` property's own default value is NOT picked up by Swift's
    // synthesized memberwise init (SE-0242 only applies to `var`) — a `let` here would make every existing
    // call site that omits this param fail to compile, confirmed by the real build before landing on `var`.
    let onCommit: (@escaping (inout EuclidLine) -> Void) -> Void
    let onDoubleTap: () -> Void
    let onRevertToEuclid: () -> Void
    // LISTEN/FOLLOW (§5, adversarial-review fix, 2026-10-15): "HITS, STEPS and TILT show the partner's
    // values at 42% opacity and can't be dragged" — `displayOverrideLine` (the partner's own EuclidLine,
    // when FOLLOW is lit for this lane) makes every display computation below read the PARTNER's value
    // instead of this line's own; `listenFollowLocked` (true for exactly those 3 fields while following)
    // dims the whole slider and disables its gesture/double-tap/accessibility-adjust, mirroring the
    // EXISTING `edited` mechanism's own disable-the-gesture shape rather than inventing a second one.
    // Both default nil/false — every pre-existing call site (every OTHER field, every non-Euclideous
    // caller — there are none, but the principle holds) is byte-identical.
    var displayOverrideLine: EuclidLine? = nil
    var listenFollowLocked: Bool = false
    // RESTART CHAINS ferry §2.3: "the label-and-value row sits with its top 9 pt below the tile's top
    // instead of centred" — the component can only centre that row today (see `body`'s horizontal branch),
    // so this is the backward-compatible parameter the ferry's own text anticipates: default false keeps
    // every pre-existing call site byte-identical; only the RHYTHM tab's new OFFSET/TILT frames pass true.
    var topAlignLabelRow: Bool = false
    // §2.4: TILT's new EARLY/LATE end labels, drawn only when non-nil (every other field/call site stays
    // byte-identical). (leading, trailing) — RHYTHM tab passes ("EARLY", "LATE"); nothing else does.
    var endLabels: (String, String)? = nil
    // LANE LOCK (2026-10-22): handled INSIDE the control rather than by wrapping modifiers — a `ModifiedContent<EuclideousSlider, …>` temporary would hold this ~4 KB view by value on the 1 MB debug stack.
    // `lockActive` (its lane is locked) counts a finger on it as HELD (6.2); `lockOutline` (the lane colour) draws the dashed "differs from L" frame (5.4). Defaults leave the control exactly as it was.
    var lockActive: Bool = false
    var lockOutline: Color? = nil
    var onLockTouch: ((Bool) -> Void)? = nil
    // RHYTHM POLISH (2026-10-22) §2.1: non-nil (the caption colour) turns the VERTICAL value text into the hero — the number at 36 pt in the middle of the filled part with "OF n" under it (HITS only); every other slider leaves it nil.
    var heroCaption: Color? = nil

    @State private var lockDown = false
    @State private var snapshot: EuclidLine? = nil
    @State private var lastCommitted: Double? = nil
    @State private var helpActive = false
    @State private var helpWorkItem: DispatchWorkItem? = nil
    @State private var startLocation: CGPoint? = nil
    @State private var lastShortTapAt: Date? = nil

    private let inset: CGFloat = 6

    /// The coordinate along the TRAVEL axis (x if horizontal, y if vertical) a given fraction maps to,
    /// within a track of the given travel-axis length — shared by the Canvas drawing and the touch
    /// mapping below, so the drawn fill/ticks and the gesture can never disagree about where a value
    /// sits (ferry Touch behaviour §2: "a touch inside the insets clamps to the end value").
    private func travelPos(_ frac: Double, length: CGFloat) -> CGFloat {
        let travel = max(1, length - inset * 2)
        let f = CGFloat(max(0, min(1, frac)))
        return horizontal ? inset + f * travel : inset + (1 - f) * travel
    }
    /// The inverse of `travelPos` — a raw touch coordinate along the travel axis → 0 (min) ... 1 (max).
    private func frac(atTravel p: CGFloat, length: CGFloat) -> Double {
        let travel = max(1, length - inset * 2)
        let clamped = max(inset, min(length - inset, p))
        return horizontal ? Double((clamped - inset) / travel) : Double(1 - (clamped - inset) / travel)
    }

    /// EUCLID tab v2 (2026-11-15) §3: the EDITED chip is GONE — TILT always shows its value now, and a hand-edited lane is signalled by the §4 inert 42 % dim (`euclideousTiltIsInert` is true there) rather than a chip that hid
    /// the value. So `edited` is now always false: the chip branches and the in-place double-tap-to-revert (`onRevertToEuclid`) below are kept COMPILED but never taken (a real STEPS change still reverts a hand edit — §3.3, Paul
    /// confirmed losing the in-place revert). The TILT commit itself still no-ops on a hand-edited lane (`euclideousSliderCommit(.tilt)` guards `customHits == nil`), so dragging the now-live-looking TILT writes nothing — which is
    /// exactly what the 42 % inert dim is telling the user. (Was: `field == .tilt && line.customHits != nil && !listenFollowLocked`.)
    private var edited: Bool { false }
    /// §5: display FROM the partner while locked, otherwise this line's own value — the one switch every
    /// display computation below reads through, so the two can never independently drift.
    private var effectiveLine: EuclidLine { displayOverrideLine ?? line }

    /// A small opaque backing — the colour of the EMPTY track, so the value/label text reads as sitting
    /// on an island the fill/value-line never crosses (2026-10-14 fixes-after-build ferry §4): GATE at 90%
    /// put the value line through "90%"; HITS at 0 put it along the bottom of "HITS"; VEL near 127 would
    /// cross its value at the top. Drawn AFTER the Canvas (so it sits above the fill/line) but is itself
    /// just padding, not a visual box — it reads as "the text has its own small opaque patch," not a chip.
    private func backed<V: View>(_ content: V) -> some View {
        content
            .padding(.horizontal, 3).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x22252C)))
    }

    var body: some View {
        let curFrac = euclideousSliderFrac(field, effectiveLine)
        ZStack {
            Canvas { ctx, size in
                ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8), with: .color(Color(hex: 0x22252C)))
                let len = horizontal ? size.width : size.height
                func pos(_ f: Double) -> CGFloat { travelPos(f, length: len) }
                /// A rect spanning the FULL cross-axis, from one travel-axis coordinate to another —
                /// `a`/`b` in travel-axis order (either may be the lesser), so callers never need to
                /// know which end is "start."
                func bar(_ a: CGFloat, _ b: CGFloat) -> CGRect {
                    let lo = min(a, b), hi = max(a, b)
                    return horizontal ? CGRect(x: lo, y: 0, width: hi - lo, height: size.height)
                                      : CGRect(x: 0, y: lo, width: size.width, height: hi - lo)
                }
                /// A thin 2pt edge/centre LINE across the cross-axis, centred at one travel-axis coordinate.
                func edgeLine(_ p: CGFloat) -> CGRect { bar(p - 1, p + 1) }
                if !edited {
                    // TICKS (ferry, literal): "1pt high, 5pt long, at the left edge of the track" — HITS/
                    // OFFSET only. Rotated for a horizontal track: 1pt wide, 5pt long, at the BOTTOM edge.
                    for tf in euclideousSliderTickFracs(field, effectiveLine) {
                        let tp = pos(tf)
                        let tick: CGRect = horizontal ? CGRect(x: tp - 0.5, y: size.height - 5, width: 1, height: 5)
                                                       : CGRect(x: 0, y: tp - 0.5, width: 5, height: 1)
                        ctx.fill(Path(tick), with: .color(Color(hex: 0x4A4E57)))
                    }
                }
                if edited {
                    // DISABLED (ferry, literal): "no fill, a grey centre edge."
                    ctx.fill(Path(edgeLine(len / 2)), with: .color(.white.opacity(0.25)))
                } else if field == .tilt {
                    // BIPOLAR (ferry, literal): "the fill runs from the centre line to the value" — up
                    // for positive / down for negative when vertical, left/right when horizontal.
                    // "A centre tick is always visible."
                    let center = len / 2, value = pos(curFrac)
                    // FIX 2 (2026-10-14 ferry, "RHYTHM tab sliders: keep the mix"): the zero line is now
                    // drawn BEHIND the fill, not on top of it — "1pt #3a3e47, full height, at the centre,
                    // behind everything" — a plain draw-order swap (was fill-then-zero-line-then-value-
                    // edge; now zero-line-then-fill-then-value-edge). Still the same neutral grey as every
                    // other slider's static ticks, distinguishing "where centre is" (static) from "where
                    // the value sits" (the accent edgeLine(value) line, still live-coloured, drawn last).
                    ctx.fill(Path(edgeLine(center)), with: .color(Color(hex: 0x3A3E47)))
                    ctx.fill(Path(bar(center, value)), with: .color(accent.opacity(0.2)))
                    ctx.fill(Path(edgeLine(value)), with: .color(accent))
                } else {
                    // UNIPOLAR (ferry, literal): "rises from the bottom of the track to the value" —
                    // grows from the LEFT when horizontal.
                    let value = pos(curFrac)
                    ctx.fill(Path(bar(horizontal ? 0 : len, value)), with: .color(accent.opacity(0.2)))
                    ctx.fill(Path(edgeLine(value)), with: .color(accent))
                }
            }
            if horizontal {
                // FIX 1 (2026-10-14 ferry, "RHYTHM tab sliders: keep the mix"): one line, vertically
                // centred, matching the NOTES VEL bar's own established convention exactly — name left,
                // value right, nothing in the middle of the bar. Replaces the vertical sliders' own
                // stacked value-over-label layout, which crossed the TILT zero line when used here.
                let labelRow = HStack {
                    backed(
                        Text(euclideousSliderLabelText(field, effectiveLine))
                            .font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(0.8)
                            .foregroundColor(Color(hex: FourfoldStyle.key)).lineLimit(1)
                    )
                    Spacer(minLength: 4)
                    if edited {
                        // THE EDITED CHIP (ferry, literal): "LANE-20 fill, LANE-100 border, 10pt... in
                        // the value position." Its own hit area is the overlay below, not this label.
                        // Already opaque-backed by its own fill — no additional text backing needed.
                        Text("EDITED").font(.system(size: 10, weight: .heavy, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(accent.opacity(0.2)))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(accent, lineWidth: 1))
                    } else {
                        backed(
                            Text(euclideousSliderValueText(field, effectiveLine))
                                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                                .foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)   // §1.8: truncate, never shrink — no .minimumScaleFactor anywhere
                        )
                    }
                }
                .padding(.horizontal, 10)
                // §2.3: RHYTHM's new OFFSET/TILT frames pin this row 9pt below the tile's top instead of centring it.
                if topAlignLabelRow {
                    VStack(spacing: 0) { labelRow.padding(.top, 9); Spacer(minLength: 0) }
                } else {
                    labelRow
                }
                // §2.4: TILT's EARLY/LATE end labels — each on the tile's own opaque backing, 8pt in from the
                // tile's side, bottom 5pt above the tile's bottom edge. Visual only: never intercepts touches.
                if let (early, late) = endLabels {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        HStack {
                            Text(early).font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(0.8)
                                .foregroundColor(Color(hex: FourfoldStyle.key))
                                .padding(.horizontal, 4).background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x22252C)))
                            Spacer()
                            Text(late).font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(0.8)
                                .foregroundColor(Color(hex: FourfoldStyle.key))
                                .padding(.horizontal, 4).background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x22252C)))
                        }
                        .padding(.horizontal, 8).padding(.bottom, 4)   // RHYTHM POLISH §1.5: 4 pt above the tile's bottom (was 5) now the rows are 38.67 tall
                    }
                    .allowsHitTesting(false)
                }
            } else {
                VStack(spacing: 0) {
                    // Exact-dimensions ferry (2026-10-13): value text 14pt heavy TEXT, 6pt from the
                    // slider's top edge; label 10pt MUTED, 5pt from the bottom — no longer vertically
                    // centred as a pair, each pinned to its own edge via the Spacer between them.
                    if edited {
                        // THE EDITED CHIP (ferry, literal): "LANE-20 fill, LANE-100 border, 10pt... in the
                        // value position." Its own hit area is the overlay below, not this label. Already
                        // opaque-backed by its own fill — no additional text backing needed.
                        Text("EDITED").font(.system(size: 10, weight: .heavy, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(accent.opacity(0.2)))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(accent, lineWidth: 1))
                            .padding(.top, 6)
                    } else if heroCaption == nil {
                        backed(
                            Text(euclideousSliderValueText(field, effectiveLine))
                                .font(.system(size: 14, weight: .heavy, design: .monospaced))
                                .foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)   // §1.8: truncate, never shrink — no .minimumScaleFactor anywhere
                        )
                        .padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                    backed(
                        Text(euclideousSliderLabelText(field, effectiveLine)).font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundColor(Color(hex: FourfoldStyle.key)).lineLimit(1)
                    )
                    .padding(.bottom, 5)
                }
                if let cap = heroCaption { heroBlock(cap, fill: curFrac) }
            }
            if helpActive {
                Text(field.help).font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 6).padding(.vertical, 5)
                    .frame(width: 180)   // fixed, not width-derived — a wide horizontal slider would otherwise balloon the bubble
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x22252C)))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.18), lineWidth: 1))
                    .offset(y: -height / 2 - 30)
                    .zIndex(1000).allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height)
        // LISTEN/FOLLOW (§5): "HITS, STEPS and TILT show the partner's values at 42% opacity" —
        // a plain opacity multiply on the whole slider; `displayOverrideLine`/`effectiveLine` above
        // already make every drawn/text value the partner's own, so this is purely the dimming half.
        .opacity(listenFollowLocked ? 0.42 : 1)
        // THE 2pt TOUCH BORDER is REMOVED (Paul 2026-10-12: "when a slider is selected it has an outline
        // appear. Please remove this behaviour") — was the ferry's own original "while touched: a 2pt
        // LANE-100 border" spec; `touching` (the @State that drove it) is gone too, having no other use.
        // FIX 3 (2026-10-14 ferry): `touchPad` extends the HIT-TESTING area only — never the visual frame
        // above — by that many points above and below, so a touch landing in the gap between two stacked
        // horizontal sliders still lands on whichever one it's closer to, with no dead strip between them.
        // `DragGesture`'s own `g.location` stays relative to this view's UNCHANGED `width×height` frame
        // regardless (a contentShape extending beyond a view's bounds doesn't move its own coordinate
        // origin), and a horizontal slider's fraction math only ever reads `g.location.x` — so padding the
        // shape vertically can't perturb where a touch resolves along the travel axis, only widen where a
        // touch is still accepted as belonging to this slider at all.
        .contentShape(touchPad > 0 ? Path(CGRect(x: 0, y: -touchPad, width: width, height: height + touchPad * 2)) : Path(CGRect(x: 0, y: 0, width: width, height: height)))
        .overlay { if let c = lockOutline { RoundedRectangle(cornerRadius: 10).stroke(c, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).padding(-3).allowsHitTesting(false) } }
        .onDisappear { if lockDown { lockDown = false; onLockTouch?(false) } }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    guard !edited, !listenFollowLocked else { return }   // ferry, literal: "touches elsewhere on a disabled TILT do nothing" / "[HITS/STEPS/TILT] can't be dragged" while following
                    if lockActive && !lockDown { lockDown = true; onLockTouch?(true) }
                    if snapshot == nil {
                        snapshot = line
                        lastCommitted = euclideousSliderRange(field, line).value
                        startLocation = g.location
                        scheduleHelpCheck()
                    }
                    let start = startLocation ?? g.location
                    let moved = hypot(g.location.x - start.x, g.location.y - start.y)
                    if moved > 4 { cancelHelpCheck() }
                    guard !helpActive else { return }
                    let len = horizontal ? width : height
                    let f = frac(atTravel: horizontal ? g.location.x : g.location.y, length: len)
                    let v = euclideousSliderValueAtDetented(field, line, frac: f)   // RHYTHM POLISH §2.2: OFFSET snaps to a whole step within 0.08, TILT to 0 within 3 %
                    // "NO CHANGE, NO COMMIT" (ferry Touch behaviour §6) — a touch landing on (or staying
                    // within) the band of the value it started at writes nothing.
                    if v != lastCommitted, let snap = snapshot {
                        lastCommitted = v
                        onCommit { l in euclideousSliderCommit(field, &l, snapshot: snap, newValue: v) }
                    }
                }
                .onEnded { g in
                    if lockDown { lockDown = false; onLockTouch?(false) }
                    guard !edited, !listenFollowLocked else { return }
                    let start = startLocation ?? g.location
                    let totalMoved = hypot(g.location.x - start.x, g.location.y - start.y)
                    let wasShortTap = totalMoved <= 4 && !helpActive
                    cancelHelpCheck()
                    snapshot = nil; lastCommitted = nil; startLocation = nil; helpActive = false
                    if wasShortTap {
                        if let last = lastShortTapAt, Date().timeIntervalSince(last) <= 0.35 {
                            // DOUBLE-TAP (ferry §9): applied LAST, after whatever each individual tap's own
                            // touch-down already committed — so the default value is what's actually left
                            // once the gesture settles, even though two transient single-tap commits land
                            // first (both fold into the SAME undo coalesce burst as this one, so an UNDO
                            // afterward still restores cleanly to the state before the whole double-tap).
                            lastShortTapAt = nil
                            onDoubleTap()
                        } else {
                            lastShortTapAt = Date()
                        }
                    } else {
                        lastShortTapAt = nil
                    }
                }
        )
        .overlay(alignment: horizontal ? .trailing : .top) {
            if edited {
                // THE EDITED CHIP'S hit area (ferry, literal): "covers the top half of the slider" —
                // the TRAILING half (right) when horizontal, the natural rotation of "top" (the positive-
                // value end) for a track whose positive direction now runs left→right instead of bottom→top.
                Color.clear.frame(width: horizontal ? width / 2 : width, height: horizontal ? height : height / 2)
                    .contentShape(Rectangle())
                    .onTapGesture { onRevertToEuclid() }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(listenFollowLocked ? "\(field.name), following" : (edited ? "\(field.name), edited" : field.name))
        .accessibilityValue(euclideousLockAppendSnapWords(edited ? "double-tap to revert" : euclideousSliderAccessibilityValueText(field, effectiveLine), outlined: lockOutline != nil))
        .accessibilityAdjustableAction { direction in
            guard !edited, !listenFollowLocked else { return }
            let cur = euclideousSliderRange(field, line).value
            let target = euclideousSliderAccessibilityTarget(field, current: cur, increment: direction == .increment)
            onCommit { l in euclideousSliderCommit(field, &l, snapshot: line, newValue: target) }
        }
    }

    /// RHYTHM POLISH §2.1 — the hero: the value at 36 pt, "OF n" 2 pt under it in the lightened lane colour, centred horizontally, the block centred on the filled part and clamped (`euclideousHitsHeroTop`). Built as an
    /// `AnyView` (the 1 MB extension stack — Docs/claude-playbook.md); never takes a touch.
    private func heroBlock(_ cap: Color, fill: Double) -> AnyView {
        let top = euclideousHitsHeroTop(tileH: height, fillFraction: fill)
        return AnyView(VStack(spacing: 0) {
            Color.clear.frame(height: top)
            VStack(spacing: EuclideousHitsHero.gap) {
                Text("\(effectiveLine.pulses)").font(.system(size: EuclideousHitsHero.numberSize, weight: .heavy, design: .monospaced))
                    .foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).frame(height: EuclideousHitsHero.numberSize)
                Text("OF \(effectiveLine.steps)").font(.system(size: EuclideousHitsHero.captionSize, weight: .heavy, design: .monospaced)).tracking(0.8)
                    .foregroundColor(cap).lineLimit(1).frame(height: EuclideousHitsHero.captionBox)
            }
            Spacer(minLength: 0)
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false))
    }

    /// Long-press help (ferry Touch behaviour §10, literal): "restore the value from the touch-down
    /// snapshot, then show the help bubble." `snapshot` is still this slider's OWN captured touch-down
    /// state at the time this fires (≥0.5s after touch-down, <4pt of movement the whole time —
    /// `cancelHelpCheck()` is called the instant movement exceeds 4pt, which stops this from ever firing
    /// mid-drag).
    private func scheduleHelpCheck() {
        let item = DispatchWorkItem {
            helpActive = true
            if let snap = snapshot {
                onCommit { l in euclideousSliderRevert(field, &l, snapshot: snap) }
            }
        }
        helpWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: item)
    }
    private func cancelHelpCheck() { helpWorkItem?.cancel(); helpWorkItem = nil }
}

/// RESTART CHAINS ferry §2.2 — the STEPS +/− stepper replacing the old STEPS slider. The value box opens
/// the picker on a plain tap and changes STEPS live (1 per 12pt of vertical travel) on a drag; every write
/// (a +/− tap, a drag tick, a picker choice) goes through `euclideousSliderCommit(.steps, ...)` — §2.5's
/// "one setter" — via `onCommit`, which mirrors `editStep`'s own (newStep, mutate) shape so a whole drag
/// coalesces into ONE undo step (`newStep: true` on its first value-changing write only).
struct EuclideousStepsStepper: View {
    let line: EuclidLine
    let accent: Color
    let width: CGFloat
    let height: CGFloat
    let onCommit: (_ newStep: Bool, _ mutate: @escaping (inout EuclidLine) -> Void) -> Void
    let onToggleValueBoxTap: () -> Void
    // EUCLID FROM §6.1-6.2: while following, the value draws in the ROOT's lane100 and the box wears a 1 pt root-colour @50% border.
    var valueColour: Color? = nil
    var followBorder: Color? = nil
    var followBorderWidth: CGFloat = 1   // §2.3: 2 pt at full strength while this card is mid-edit (the pulse)
    var followSpeak: Int? = nil   // EUCLID FROM amendment §4.1: while following, the source lane number (1-based) for VoiceOver
    // LANE LOCK (2026-10-22): see EuclideousSlider — inside the control, not wrapping modifiers. `lockMomentary` (locked on the BEAT grid): + and − act at touch-down (6.9).
    var lockActive: Bool = false
    var lockMomentary: Bool = false
    var lockOutline: Color? = nil
    var onLockTouch: ((Bool) -> Void)? = nil

    @State private var lockDown = false
    @State private var dragStartLocation: CGPoint? = nil
    @State private var dragStartSteps: Int? = nil
    @State private var isDragging = false
    @State private var firstWriteDone = false

    private func commitSteps(_ target: Int) {
        guard target != line.steps else { return }
        onCommit(!firstWriteDone) { l in euclideousSliderCommit(.steps, &l, snapshot: l, newValue: Double(target)) }
        firstWriteDone = true
    }
    /// UNDO-1: a tap on + / − is ONE undo step of its own. (`firstWriteDone` belongs to the value-box DRAG and is only ever reset by it, so the buttons used to record their first tap and none after.)
    private func tapSteps(_ target: Int) {
        guard target != line.steps else { return }
        onCommit(true) { l in euclideousSliderCommit(.steps, &l, snapshot: l, newValue: Double(target)) }
    }

    var body: some View {
        let plusEnabled = line.steps < 16
        let minusEnabled = line.steps > 2
        // §1.3: + at top (36 tall), the value box filling the rest, − at bottom (36 tall), sp4 apart.
        let btnH: CGFloat = 36, gap: CGFloat = 4
        let valueBoxH = max(1, height - btnH * 2 - gap * 2)
        VStack(spacing: gap) {
            stepButton("plus", enabled: plusEnabled, height: btnH) { tapSteps(line.steps < 2 ? 2 : min(16, line.steps + 1)) }
                .accessibilityLabel(followSpeak.map { "More steps on lane \($0)" } ?? "More steps, now \(line.steps)")
            VStack(spacing: 2) {
                Text("\(line.steps)").font(.system(size: 32, weight: .heavy, design: .monospaced)).monospacedDigit()   // EUCLID v2 §2.2: neutral #F2F4F7 normally; the ROOT's lane100 while following (§6.1)
                    .foregroundColor(valueColour ?? Color(hex: 0xF2F4F7)).lineLimit(1).frame(height: 34)
                HStack(spacing: 4) {
                    Text("STEPS").font(.system(size: 8.5, weight: .medium, design: .monospaced)).tracking(0.85)
                        .foregroundColor(Color(hex: FourfoldStyle.key))
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .heavy))
                        .foregroundColor(Color(hex: 0x8A909A))
                }
            }
            .frame(width: width, height: valueBoxH)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x22252C)))
            .overlay { if let b = followBorder { RoundedRectangle(cornerRadius: 6).strokeBorder(b, lineWidth: followBorderWidth) } }   // EUCLID FROM §6.2 / §2.3
            .animation(.easeOut(duration: 0.3), value: followBorder).animation(.easeOut(duration: 0.3), value: followBorderWidth)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if lockActive && !lockDown { lockDown = true; onLockTouch?(true) }
                        if dragStartLocation == nil {
                            dragStartLocation = g.location
                            dragStartSteps = line.steps
                            firstWriteDone = false
                        }
                        let dy = g.location.y - (dragStartLocation?.y ?? g.location.y)
                        if abs(dy) > 4 { isDragging = true }
                        guard isDragging, let base = dragStartSteps else { return }
                        let delta = Int((-dy / 12).rounded())   // §2.2: up = more, 1 per 12pt
                        commitSteps(max(2, min(16, base + delta)))
                    }
                    .onEnded { _ in
                        if lockDown { lockDown = false; onLockTouch?(false) }
                        // §2.2: "a touch that became a drag never opens the picker" — only a plain tap (never exceeded 4pt) does.
                        if !isDragging { onToggleValueBoxTap() }
                        dragStartLocation = nil; dragStartSteps = nil; isDragging = false; firstWriteDone = false
                    }
            )
            .accessibilityLabel(followSpeak.map { "\(line.steps), lane \($0)'s" } ?? euclideousLockAppendSnapWords("Steps, \(line.steps)", outlined: lockOutline != nil))
            .accessibilityHint("Double-tap to pick a length")
            .accessibilityAdjustableAction { direction in
                // §6.2: each VoiceOver swipe is its own undo step, independent of firstWriteDone's
                // drag-gesture coalescing — mirrors the generic slider's own adjustable action.
                let target = direction == .increment ? min(16, line.steps + 1) : max(2, line.steps - 1)
                guard target != line.steps else { return }
                onCommit(true) { l in euclideousSliderCommit(.steps, &l, snapshot: l, newValue: Double(target)) }
            }
            stepButton("minus", enabled: minusEnabled, height: btnH) { tapSteps(line.steps > 16 ? 16 : max(2, line.steps - 1)) }
                .accessibilityLabel(followSpeak.map { "Fewer steps on lane \($0)" } ?? "Fewer steps, now \(line.steps)")
        }
        .frame(width: width, height: height)
        .overlay { if let c = lockOutline { RoundedRectangle(cornerRadius: 10).stroke(c, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).padding(-3).allowsHitTesting(false) } }   // LANE LOCK 5.4
        .onDisappear { if lockDown { lockDown = false; onLockTouch?(false) } }
    }
    /// + / −: a plain Button on every lane that isn't locked; a locked lane gets a tap that counts the finger (6.2) — and on the BEAT grid acts at touch-down (6.9).
    @ViewBuilder private func stepButton(_ glyph: String, enabled: Bool, height btnH: CGFloat, action: @escaping () -> Void) -> some View {
        let face = Image(systemName: glyph).font(.system(size: 14, weight: .heavy))
            .foregroundColor(enabled ? Color(hex: 0xAAB0BA) : Color(hex: 0x4A4E57))
            .frame(width: width, height: btnH)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control)))
        if lockActive {
            face.contentShape(Rectangle())
                .modifier(EuclideousLaneTap(locked: true, momentary: lockMomentary, onTouch: { onLockTouch?($0) }, action: { if enabled { action() } }))
                .accessibilityAddTraits(.isButton)
        } else {
            Button(action: action) { face }.disabled(!enabled)
        }
    }
}

/// EUCLID tab v2 (2026-11-15) §2.1: the HITS stepper — the SAME shape as `EuclideousStepsStepper` (+ 36 · value box · − 36, sp4), but the hero number is the HITS count in `heroColour` (lane100), 32 pt on a 34 pt line, over the plain key "HITS"
/// (no "OF n", no box, no chevron). + adds a hit (off at STEPS), − removes one (off at 0); a vertical drag on the value box changes HITS by one per 12 pt (up = more), held 0…STEPS; a move under 4 pt is a tap, and a tap on the value box does nothing.
/// Every change goes through the SAME `euclideousSliderCommit(.hits, snapshot:)` the fader used — the snapshot frozen at touch-down — so a hand-edited pattern rebuilds / round-trips exactly, and `onCommit` is the page's `edit(idx, mutate)`, so the undo
/// coalescing is the fader's (one step per tap, one per drag). Keyboard / AU / MIDI-learn are unchanged (they ride the lane's `pulses`).
struct EuclideousHitsStepper: View {
    let line: EuclidLine
    let width: CGFloat
    let height: CGFloat
    let heroColour: Color
    let onCommit: (@escaping (inout EuclidLine) -> Void) -> Void   // = edit(idx, mutate) — the fader's exact funnel
    var lockActive: Bool = false
    var lockMomentary: Bool = false
    var lockOutline: Color? = nil
    var onLockTouch: ((Bool) -> Void)? = nil
    var followBorder: Color? = nil   // EUCLID FROM §6.2: a 1 pt root-colour @50% border on the value box while following
    var followBorderWidth: CGFloat = 1   // §2.3: 2 pt at full strength while this card is mid-edit (the pulse)
    var followSpeak: Int? = nil   // EUCLID FROM amendment §4.1: while following, the source lane number (1-based) for VoiceOver

    @State private var dragStartLocation: CGPoint? = nil
    @State private var dragStartLine: EuclidLine? = nil
    @State private var dragStartHits: Int? = nil
    @State private var isDragging = false
    @State private var lockDown = false

    private var steps: Int { max(2, min(16, line.steps)) }
    private func commit(snapshot: EuclidLine, target: Int) {
        guard target != line.pulses else { return }
        onCommit { l in euclideousSliderCommit(.hits, &l, snapshot: snapshot, newValue: Double(target)) }
    }
    var body: some View {
        let plusEnabled = line.pulses < steps, minusEnabled = line.pulses > 0
        let btnH: CGFloat = 36, gap: CGFloat = 4
        let valueBoxH = max(1, height - btnH * 2 - gap * 2)
        VStack(spacing: gap) {
            stepButton("plus", enabled: plusEnabled, height: btnH) { commit(snapshot: line, target: min(steps, line.pulses + 1)) }
                .accessibilityLabel(followSpeak.map { "More hits on lane \($0)" } ?? "More hits, now \(line.pulses)")
            VStack(spacing: 2) {
                Text("\(line.pulses)").font(.system(size: 32, weight: .heavy, design: .monospaced)).monospacedDigit()
                    .foregroundColor(heroColour).lineLimit(1).frame(height: 34)
                Text("HITS").font(.system(size: 8.5, weight: .medium, design: .monospaced)).tracking(0.85)
                    .foregroundColor(Color(hex: FourfoldStyle.key)).frame(height: 10)
            }
            .frame(width: width, height: valueBoxH)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x22252C)))
            .overlay { if let b = followBorder { RoundedRectangle(cornerRadius: 6).strokeBorder(b, lineWidth: followBorderWidth) } }   // EUCLID FROM §6.2 / §2.3
            .animation(.easeOut(duration: 0.3), value: followBorder).animation(.easeOut(duration: 0.3), value: followBorderWidth)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if lockActive && !lockDown { lockDown = true; onLockTouch?(true) }
                    if dragStartLocation == nil { dragStartLocation = g.location; dragStartLine = line; dragStartHits = line.pulses }
                    let dy = g.location.y - (dragStartLocation?.y ?? g.location.y)
                    if abs(dy) > 4 { isDragging = true }   // §2.1: < 4 pt is a tap
                    guard isDragging, let base = dragStartHits, let snap = dragStartLine else { return }
                    commit(snapshot: snap, target: max(0, min(steps, base + Int((-dy / 12).rounded()))))   // §2.1: 12 pt per hit, up = more
                }
                .onEnded { _ in
                    if lockDown { lockDown = false; onLockTouch?(false) }
                    // a tap (never a drag) on the HITS value box does nothing (§2.1)
                    dragStartLocation = nil; dragStartLine = nil; dragStartHits = nil; isDragging = false
                })
            .accessibilityLabel(followSpeak.map { "\(line.pulses), lane \($0)'s" } ?? euclideousLockAppendSnapWords("Hits, \(line.pulses)", outlined: lockOutline != nil))
            .accessibilityAdjustableAction { dir in commit(snapshot: line, target: dir == .increment ? min(steps, line.pulses + 1) : max(0, line.pulses - 1)) }
            stepButton("minus", enabled: minusEnabled, height: btnH) { commit(snapshot: line, target: max(0, line.pulses - 1)) }
                .accessibilityLabel(followSpeak.map { "Fewer hits on lane \($0)" } ?? "Fewer hits, now \(line.pulses)")
        }
        .frame(width: width, height: height)
        .overlay { if let c = lockOutline { RoundedRectangle(cornerRadius: 10).stroke(c, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).padding(-3).allowsHitTesting(false) } }
        .onDisappear { if lockDown { lockDown = false; onLockTouch?(false) } }
    }
    @ViewBuilder private func stepButton(_ glyph: String, enabled: Bool, height btnH: CGFloat, action: @escaping () -> Void) -> some View {
        let face = Image(systemName: glyph).font(.system(size: 14, weight: .heavy))
            .foregroundColor(enabled ? Color(hex: 0xAAB0BA) : Color(hex: 0x4A4E57))
            .frame(width: width, height: btnH)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control)))
        if lockActive {
            face.contentShape(Rectangle())
                .modifier(EuclideousLaneTap(locked: true, momentary: lockMomentary, onTouch: { onLockTouch?($0) }, action: { if enabled { action() } }))
                .accessibilityAddTraits(.isButton)
        } else {
            Button(action: action) { face }.disabled(!enabled)
        }
    }
}

/// EUCLID tab v2 (2026-11-15) §2.6: the direction icons — a short upright playhead tick and where it goes, so they don't match the RIFF tab's arrows. Drawn from the ferry's path data in a 22 × 18 box (stroke 2, round caps/joins, no fill).
struct EuclideousEuclidDirIcon: Shape {
    let dir: EuclidDir
    /// Each subpath is a polyline in the 22 × 18 design space (the ferry's M/V/H/L commands expanded).
    private static func subpaths(_ d: EuclidDir) -> [[CGPoint]] {
        switch d {
        case .bkw:      return [[CGPoint(x: 20, y: 4), CGPoint(x: 20, y: 14)], [CGPoint(x: 16, y: 9), CGPoint(x: 3, y: 9)], [CGPoint(x: 7, y: 5), CGPoint(x: 3, y: 9), CGPoint(x: 7, y: 13)]]
        case .pingpong: return [[CGPoint(x: 1, y: 4), CGPoint(x: 1, y: 14)], [CGPoint(x: 21, y: 4), CGPoint(x: 21, y: 14)], [CGPoint(x: 5, y: 9), CGPoint(x: 17, y: 9)], [CGPoint(x: 8, y: 6), CGPoint(x: 5, y: 9), CGPoint(x: 8, y: 12)], [CGPoint(x: 14, y: 6), CGPoint(x: 17, y: 9), CGPoint(x: 14, y: 12)]]
        case .fwd:      return [[CGPoint(x: 2, y: 4), CGPoint(x: 2, y: 14)], [CGPoint(x: 6, y: 9), CGPoint(x: 19, y: 9)], [CGPoint(x: 15, y: 5), CGPoint(x: 19, y: 9), CGPoint(x: 15, y: 13)]]
        }
    }
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 22, sy = rect.height / 18
        var p = Path()
        for sub in Self.subpaths(dir) {
            guard let first = sub.first else { continue }
            p.move(to: CGPoint(x: rect.minX + first.x * sx, y: rect.minY + first.y * sy))
            for pt in sub.dropFirst() { p.addLine(to: CGPoint(x: rect.minX + pt.x * sx, y: rect.minY + pt.y * sy)) }
        }
        return p
    }
}

/// PER-LANE TABS (Paul 2026-10-07): PATTERN/RIFF/MASK, switching independently per lane — replaces
/// the old always-visible stacked DIRECTION/HIT-MISS-RATE/RIFF-direction rows with one tabbed slot.
/// Its value is derived from the page's one tab (`pageTab`, TAB STRIP 2026-10-29: `frontLaneTab`), which is purely ephemeral (never persisted), so reordering/removing its raw
/// values here has no migration concern — a fresh page open still starts on RHYTHM. (The per-lane `laneTab` state this comment first described is gone.)
// RIFF TAB RETIRED (Paul 2026-10-10 ferry §1.2) — its own direction/FREE-LOCK/INVERT/ON-REST controls moved
// to the melody pop-up's WALK section. `laneTab` is purely ephemeral (never persisted, never defaults to a
// removed case — confirmed by its own declaration), so there's no "stuck on a now-gone tab" migration needed.
// I/O TAB RETIRED (Paul 2026-10-11: "I want the io tab removed and for the output to be set in the
// pattern tab on the bottom right") — its sole remaining content (the per-lane OUT toggles, `laneOutRow`;
// the MIDI IN/KEY/CHORDS source selector had already moved to the melody pop-up on 2026-10-10) now shares
// the PATTERN tab's own bottom row with DIRECTION — see `patternControlBlock` (restyled again 2026-10-12,
// ratified PATTERN-tab-layout ferry).
// RHYTHM/MELODY/MASK (Paul 2026-10-13 ferry, "MELODY tab on the lane cards") — `pattern` renamed `rhythm`
// (display label only — "RHYTHM is PATTERN renamed," its content is unchanged); the melody pop-up (SOURCE/
// MODE/NOTE/WALK/PLACEMENT, shipped 2026-10-10) is retired entire in favour of this new tab, which holds
// every melodic setting a lane has: note choice, octave, and all riff settings.
// RIFF/NOTES SPLIT (Paul's third same-day ferry): MELODY is retired in favour of two dedicated tabs —
// RIFF (the whole riff editor + a mini-grid thumbnail that doubles as its own on/off switch) and NOTES
// (lit notes/TOP/TOP2 + the notes layer's own on/off, per-note octave shifts, octave, and velocity
// offset) — "this undoes the ruling that one OCT applies to both layers. Each layer now has its own
// octave." `laneTab` stays purely ephemeral (never persisted), so a lane saved with MELODY open opens
// on RHYTHM (the array's own fixed default) the instant this binary ships — no migration needed.
enum EuclideousLaneTab: Int, CaseIterable {
    // LISTEN REPLACES MASK (ferry 2026-10-14 §1): "Remove the MASK tab and stop the Euclid mask affecting
    // output. Keep the mask's code and saved data for now." — the tab ITSELF is gone (this case renamed,
    // not added alongside); `EuclidLine.mask`/`EuclidLineMask`/`runEuclidLine`'s own mask-application code
    // are all untouched, just never reachable from the UI and never fed a genuinely-enabled mask by the
    // one call site that used to (see Router.swift's own call-site comment).
    case rhythm = 0, riff = 1, notes = 2, pool = 3, listen = 4, resets = 5, fill = 7, alt = 8   // ANSWER FERRY: POOL joined, LISTEN is ANSWER on screen (the case keeps its code name); RESETS added 2026-11-11, FILL 2026-11-13, ALT 2026-11-14 (rawValues 7, 8 past MIX's 6); coupled by raw value with EuclideousTabKind / EuclideousPageTab
    var label: String { switch self { case .rhythm: "EUCLID"; case .riff: "RIFF"; case .notes: "NOTES"; case .pool: "MODE"; case .listen: "ANSWER"; case .resets: "RESETS"; case .fill: "FILL"; case .alt: "ALT" } }   // RHYTHM → EUCLID; POOL → INPUTS → LANE MODE → MODE (Paul 2026-11-26)
}

/// STACK BREAK (2026-10-25, crash `FourfoldAU-2026-10-25-213535.ips`): the extension's main thread has a 1 MB stack and building the page eagerly nests
/// `pageBody` → `laneCard` → `tabContent` → a tab's builder in ONE call chain, so every level's temporaries sat under the next. A view with its own `body` is
/// evaluated in its OWN AttributeGraph update after its parent's body has returned, so wrapping a big builder here restarts the chain from a shallow stack
/// (measured, Debug, every lane on NOTES: deepest point 1,130 KB → 372 KB; Release 932 KB → 359 KB). Use it around any new panel or tab; `FourfoldStackProbe` guards the result.
struct EuclideousStackBreak: View {
    let content: () -> AnyView
    init(_ content: @escaping () -> AnyView) { self.content = content }
    var body: some View { FourfoldStackProbe.note(); return content() }
}

/// KIT SOURCE (ferry 2026-11-23): the open kit editor's lane + selected rank (0-based). UI state, never saved.
struct KitEditorTarget: Equatable { var lane: Int; var rank: Int }

struct EuclideousPage: View {
    let lines: [EuclidLine]
    // FOUR RIFFS (2026-10-18 ferry, "drop the loop functionality in favour of four riff tabs... with a
    // glyph of the grid showing how it's populated... setup multiple riffs and switch between them") —
    // RESTORES the pre-looper "four riffs, picked by tabs" model (2026-10-14 sequencer-panel ferry),
    // REPLACING the looper's own single `liveGrid`/mode/passes/events entirely. `riffs` is all four
    // stored patterns; `activeRiff` is which one is both EDITED (this grid) and SOUNDING (every lane
    // reads the same shared pattern — "ONE GLOBAL RIFF" ferry, 2026-10-12). The looper's own model
    // fields (`PluginState.euclideousLiveGrid`, `euclideousLooperEvents`) stay decode-only — this page
    // simply never reads or writes them again, matching this project's own "hide, don't delete" rule.
    let riffs: [EuclideousRiff]
    let activeRiff: Int
    /// POLY RIFF (2026-10-29): the MONO | POLY mode and the POLY riff (the four riff boxes are gone; `riffs` / `activeRiff` are only the MONO riff now — the one that was active).
    let riffPoly: Bool
    let polyRiff: EuclideousPolyRiff
    let riffPositions: [Int]
    // RIFF POSITION MARKERS + LANE FOOTERS (Paul 2026-10-12 ferry): each lane's live hit-ordinal + DRUNK walk
    // state — the main-thread cycle prediction's own `startOrd`/`drunkLive` baseline, same live-poll class as
    // `riffPositions` above.
    let riffWalkState: [Int64]
    // EUCLID MASK — LIVE POSITION (Paul 2026-10-11 bugfix): each lane's own mask position, hit-driven
    // exactly like `riffPositions` above — NOT a self-clock. See `maskCometRow`'s own doc comment for the
    // bug this replaced (the mask's step-bar used to sweep at a hardcoded rate against the page clock,
    // completely unrelated to when the lane actually sounded a hit).
    let maskPositions: [Int]
    // RIFF PANEL — LIVE NOTES (Paul 2026-10-08): kept as a page property (the engine/poll plumbing stays — it's
    // genuinely useful state), but NO LONGER DISPLAYED (ferry ruling 2: "remove the note labels... do not move
    // them anywhere else"). Retained here rather than torn out end-to-end so a future ask to show it again
    // doesn't need the whole poll chain (Router/Kernel/MidiSparkAudioUnit/AudioUnitViewController) rebuilt.
    let riffLivePool: [UInt8]
    // SEQUENCER PANEL (2026-10-14 ferry §2/§3/§4) — the two independent step clocks (LANES: which lanes
    // sound each step; RIFFS: which of the four riffs plays each step), their CONFIG (§2/§3's own ON/RATE/
    // LEN/cells) and their live, continuously-running step position (§4: "the step clock always runs" —
    // polled regardless of either sequencer's own ON state, same class as `riffPositions` above).
    let lanesSeq: EuclideousLanesSeq
    let riffsSeq: EuclideousRiffsSeq
    // FX TAB (2026-10-18 ferry): the page-level FX rows (six rows × the riff's eight columns, per-row lane sets, PASSES / CC / BASE). Read-only here; every
    // edit goes through `onEditFX`, which the VC turns into one document write + one republish.
    let fx: EuclideousFX
    // HOCKET (2026-10-27): the document's rules ([] = none stored; the pop-up then shows an empty R1). Every edit goes through `onEditHocket`, which the VC turns into one document write + one republish.
    let hocketRules: [HocketRule]
    // EMITTER RATCHET (RATCH tab ferry, 2026-10-28): the document's four output ratchets (all defaults when nothing is stored). Every edit goes through `onEditEmitterRatchet`, which the VC turns into one document write + one republish.
    let emitterRatchets: EmitterRatchetSet
    // VELOCITY tab (2026-11-03): the document's four per-output velocity accents (edited via `onEditEmitterVelocity`). Declared beside the ratchets so the init's call order matches.
    let emitterVelocities: EmitterVelocitySet
    let emitterCCs: EmitterCCSet   // CC tab (Nov 2026): the document's four per-output CC emitters (edited via `onEditEmitterCC`)
    // MUTE TAB (2026-11-02): the document's four per-output mutes (the MUTE tab edits these via `onEditOutputMute`). All defaults = nothing muted.
    let outputMutes: EuclideousOutputMutes
    // GRID CHANCE (2026-11-22): the two grids' per-axis chance (edited via `onEditGridChance`). All 100 = nothing thinned.
    let gridChance: EuclideousGridChance
    let gridChanceFlash: GridChanceFlashLive   // GRID CHANCE amd 2 §1/§3: the % toggle's cell flashes — read ONLY inside the toggle's own frame clock
    var euclideousAllChain: [UInt8] = []       // RESETS V3 §1/§4: the document-level ALL reset chain (the ALL row edits it; the tile's span + the engine read it)
    var onSetAllChain: ([UInt8]) -> Void = { _ in }   // RESETS V3 §4: one undo step per ALL edit
    let hocketLive: HocketLiveModel      // HOCKET §8: the count of each lit rule as the Router last published it — read ONLY by leaf views that observe it
    let rollLive: NoteRollLive           // CARD BACKS §5: each part's recent notes and when each output last took one — read ONLY inside the card backs' own frame clocks
    let emitterLive: EmitterRatchetLive  // RATCH tab §3.10: each output's current pattern index — observed ONLY by the RATCH tab's own leaf views
    let emitterVelLive: EmitterRatchetLive  // VELOCITY tab (2026-11-03): each output's velocity-pattern index — observed ONLY by the VELOCITY tab's leaf views (declared here so the call order matches `emitterVelocities` beside it)
    let ccLive: EmitterRatchetLive  // CC tab (Nov 2026): each output's current CC value — observed ONLY by the CC tab's leaf views
    let lanesSeqStep: Int
    let riffsSeqStep: Int
    // RIFF-CELL WIPES (Paul 2026-10-10 ferry) — each lane's latest wipe-eligible event (column/rank >= 0).
    // The SIBLING NOTE VIEW panel state this queue used to ALSO feed (noteViewLastEvent/RestFlash) was
    // removed along with that panel (2026-10-14 sequencer-panel ferry) — this one survives, feeding the
    // riff grid's own walk-arrow markers, a genuinely separate feature.
    let wipeEvents: [Router.EuclideousNoteViewEventSnapshot?]
    // FOURFOLD HEADER (§4.8): each lane's latest real strike of any kind — read by the NOTES key flash (the header's output rings that first used it are gone).
    let strikeEvents: [Router.EuclideousNoteViewEventSnapshot?]
    // PULSE ferry (2026-10-20): the retained strike feed (velocities, display-clock onsets) every strike effect reads, and the PULSE level (0 OFF · 1 SUBTLE · 2 FULL).
    let pulseFeed: EuclideousPulseFeed
    let pulseLevel: Int
    // PAGE REWORK (Paul 2026-10-07): the new global reset-span/key/source-mode/main-out config (§2.2-§2.4).
    let resetSpanBars: Int
    let keyRoot: Int
    let keyType: ScaleType
    // SWING (2026-10-17, "put the swing control onto the header"): the SAME scene-wide `SceneState.swing`
    // (AUParameter 1, 50 straight … 75) the main workbench's own ArrangementBar slider already edits — this
    // is a second UI surface onto EXISTING live model, not new document state. Default stays 50 (the
    // minimum of its range, i.e. straight/no-warp) — this page doesn't touch that default, it just gives it
    // somewhere to be seen/changed without leaving Euclideous (diagnosed 2026-10-17: swing warps every row,
    // including Euclideous's, via the row's own `S`/`a`, not this lane's own RHYTHM rate — see the status log).
    let swing: Int
    let onSetSwing: (Int) -> Void
    // ONE GLOBAL RIFF/NOTE SOURCE (Paul 2026-10-12, second same-day ferry) — SUPERSEDES the per-lane
    // sourceMode entirely (the 2026-10-08 comment this replaces described per-lane I/O as the live model;
    // it no longer is). One page-level choice, same live-mirror/onSet convention as resetSpanBars/keyRoot
    // above.
    let noteSource: EuclideousLaneSource
    let sourceStatus: Router.EuclideousSourceStatus   // SOURCES STACK ferry (2026-10-26): lane-1's live source status for the header lights + SOURCES NOW column
    let answerPhases: [Bool]                             // ANSWER (2026-11-02): which lanes are in phase B right now — the displays show the lane as it PLAYS (`phaseLines`); changes once a unit
    let lanePools: [EuclideousLanePoolNotes]             // POOL (2026-11-02): each lane's pool (notes + the two highest), for the NOTES keys — changes only when a pool does, so the page is not re-run at the hit rate
    let answerLive: AnswerLiveModel                      // ANSWER (2026-11-02): each lane's running cycle (the CYCLE row's phase bar) and its pool as it is choosing from it (the POOL tab's NOW row) — leaf views observe it, the page does not
    let sourcePlan: SourcePlan                         // the RESOLVED v2 plan — drives the SOURCES button's pips + the panel's rows/MODE/PICK/KEY
    let onToggleSourceCell: (WritableKeyPath<SourcePlan, Bool>) -> Void   // (legacy SOURCES STACK cell flip — unused by the v2 panel, kept until the old pop-up is gone)
    let onSetSourcePlan: (SourcePlan) -> Void          // write a whole plan (a PICK key, OCTAVES) as ONE undo step — HARMONY's setter (the switches and MODE left the plan's UI with INPUTS + HARMONY)
    let onSetNoteSource: (EuclideousLaneSource) -> Void
    // HOLD/LATCH (Paul 2026-10-20): two mutually-exclusive header buttons beside the key pill, same live-
    // mirror/onSet convention as `noteSource` above. nil = off (plain live MIDI). SOURCES STACK ferry
    // (2026-10-26): always enabled now — MIDI IN always listens, so HOLD/LATCH always apply (they used to dim
    // unless the source was MIDI).
    let holdLatchMode: EuclideousHoldLatchMode?
    let onSetHoldLatchMode: (EuclideousHoldLatchMode?) -> Void
    // HEADER v2 §1 / §3: the two global PLAY-part masters (resolved on/off) + their setters (one undo step each).
    let riffMaster: Bool
    let stackMaster: Bool
    let onSetRiffMaster: (Bool) -> Void
    let onSetStackMaster: (Bool) -> Void
    // HEADER MASTER SOLO (Paul 2026-11-21): (isNotes, down) — press-and-hold a master momentarily solos that PART across all four lanes (sets/clears the held part-solo bits). Not a toggle, not per-lane; a tap still toggles the master.
    let onHeaderPartSoloHold: (Bool, Bool) -> Void
    // RE-ENABLE ON ENABLE (Paul 2026-11-20): (lane, isNotes) — turn this lane's part ON, every other lane's same part OFF, and the master ON, as ONE undo step.
    let onEnableLanePartSolo: (Int, Bool) -> Void
    // LANE SOLO (2026-10-21): the latched solo mask (saved) and the held one (a finger down; UI only). `soloEffective` is what every dim and the engine use.
    let soloMask: UInt8
    let soloHeld: UInt8
    // PER-PART SOLO (MIX v2, 2026-11-05): the part masks (bit 2n = lane n's riff, 2n + 1 = its notes) — latched (saved) and held (a finger down; UI only).
    let partSoloMask: UInt8
    let partSoloHeld: UInt8
    // INPUTS TEST (2026-11-08; MOMENTARY 2026-11-11): which lane is auditioning its pool (nil = none — the headphones button's running state), down/up for the press. Ephemeral UI only (a live word to the kernel); never saved, never undone.
    var testLane: Int? = nil
    var onTestDown: (Int) -> Void = { _ in }
    var onTestUp: (Int) -> Void = { _ in }
    // NOTES AUDITION (2026-11-11): a held STACK cell auditions its rank alone — (lane, position) on engage, (lane, nil) on release. Ephemeral live word.
    var onStackAudition: (Int, Int?) -> Void = { _, _ in }
    var onKitAudition: (Int, Int, Int) -> Void = { _, _, _ in }   // KIT SOURCE §4.8: a one-shot editor audition (lane, note, final velocity)
    var onScrubHolds: (Int, Int, Int) -> Void = { _, _, _ in }   // Scrub ferry (2026-11-16): the three ribbon holds (riffColumn, riffRank, stackRank; 0 = none, 1-8) → the kernel live words
    var onSetLoopSpan: (Int, Int) -> Void = { _, _ in }   // RIBBON SETTINGS §9: the loop span (columns lo, hi; 0 = none) → the kernel live word
    // CHORDS GRID ferry (Paul 2026-10-24): independently-stored progressions ("tabs"), replacing the single
    // grid the CHORDS BUTTON ferry (2026-10-08) first added. TWO CHORD GRIDS (2026-11-03): two of them, and each LANE
    // picks which one it plays (CHORD 1 | CHORD 2 on the INPUTS tab's SOURCES row) — `activeChordSet` is only the tab this
    // popup EDITS now (switched manually, at once: no queue-to-next-column-boundary). `onEditChordSet` mutates one set
    // by index; `onSwitchChordSet` changes which one is being edited.
    let chordSets: [MachineParams]
    let activeChordSet: Int
    let onEditChordSet: (Int, @escaping (inout MachineParams) -> Void) -> Void
    let onSwitchChordSet: (Int) -> Void
    let clock: EuclidLiveClock
    let onEdit: (@escaping (inout [EuclidLine]) -> Void) -> Void
    // RANDOM MODE ferry (§6): the live pending-roll array (AudioUnitViewController's own @State, never the
    // document) — read-only here; `onSetPendingRolls` queues a new one or clears a landed one. The commit
    // into `lines` itself happens on the VC's 4 Hz resync loop once a roll's landingBeat has passed.
    var pendingRolls = EuclideousPendingRollSlots()
    var onSetPendingRolls: (EuclideousPendingRollSlots) -> Void = { _ in }
    // §5.6: the hold's own higher-priority override, same shape, separate channel.
    var holdOverrides = EuclideousPendingRollSlots()
    var onSetHoldOverrides: (EuclideousPendingRollSlots) -> Void = { _ in }
    // §7.2: random mode finished — the ordered, already-filtered list of kept card-tabs to record as undo
    // steps (one each). Only AVC owns `euclideousUndo`/`euclideousSnapshot`, so it builds the actual
    // `EuclideousUndoSnapshot` sequence and pushes it.
    /// Moves on every ↶ ↷, preset load and replaced document (FourfoldModel.historyMoved): the random session's baselines and keeps describe a document that is gone.
    var historyEpoch = 0
    var onRandomFinish: ([EuclideousRandomUndoEntry]) -> Void = { _ in }
    // LANE LOCK ferry (2026-10-21): the four lanes' locks (the document's, mirrored by the VC), when each card last rang (a snap landed / a capture), which lanes a finger is on, and the two ways back to the VC —
    // a lock command (lock / capture / unlock / grid: document writes, no undo) and a finger down / up on a lock-field control (the HELD word the render thread reads). Defaults leave the page exactly as before.
    var locks: [EuclideousLaneLock] = Array(repeating: EuclideousLaneLock(), count: 4)
    var lockRingStart: [Date?] = [nil, nil, nil, nil]
    var lockHeld: [Bool] = [false, false, false, false]
    var onLockCommand: (Int, EuclideousLockCommand) -> Void = { _, _ in }
    var onLockHeld: (Int, Bool) -> Void = { _, _ in }
    // LANE LOCK §1.1: page-local, ephemeral — not in the document, not an undo step, not saved. Never on together with random mode.
    @State private var euclideousLockMode = false
    // MIX TAB (2026-10-18 §4.3): a lane edit that records ONE undo step per TOUCH. `onEdit`'s fixed coalesce key merges consecutive edits
    // across different touches into one step; a pad instead passes `newStep: true` on the first value-changing write of a touch (the VC
    // takes a `coalesceKey: nil` checkpoint) and `false` for the rest, so dragging is one step and two pads never flood the stack.
    let onEditStep: (Bool, @escaping (inout [EuclidLine]) -> Void) -> Void
    // FOUR RIFFS (2026-10-18 ferry) — `onEditRiffs` is the ONE write path for every grid edit (a tap,
    // each cell a drag-paint crosses) AND for the tab row's COPY/PASTE/CLEAR menu: a closure over the
    // whole `[EuclideousRiff]` array, one undo step per edit. `onSetActiveRiff` switches which of the
    // four is both edited and sounding (a discrete action, its own undo step — not routed through the
    // generic per-lane `onEdit` funnel, same reasoning as `onSetKeyRoot`).
    let onEditRiffs: (@escaping (inout [EuclideousRiff]) -> Void) -> Void
    let onSetActiveRiff: (Int) -> Void
    let onSetRiffPoly: (Bool) -> Void
    // RIFF SOURCE ferry (2026-11-22, §6.8): set lane `idx`'s riff source (nil = own), normalised, as ONE undo step.
    let onSetRiffSource: (Int, Int?) -> Void
    let onEditPolyRiff: (@escaping (inout EuclideousPolyRiff) -> Void) -> Void
    let onEditLanesSeq: (@escaping (inout EuclideousLanesSeq) -> Void) -> Void
    /// FX TAB: like `onEditStep` — `newStep: true` takes a `coalesceKey: nil` undo checkpoint (the first value-changing write of a tap / stroke / drag / toggle),
    /// `false` writes into the step already open (the rest of the stroke, a double-tap's second tap).
    let onEditFX: (Bool, @escaping (inout EuclideousFX) -> Void) -> Void
    /// HOCKET: like `onEditFX` — `newStep: true` takes a `coalesceKey: nil` undo checkpoint, `false` writes into the step already open. The closure edits the rules as the pop-up shows them (an empty R1 when none are stored).
    let onEditHocket: (Bool, @escaping (inout [HocketRule]) -> Void) -> Void
    /// EMITTER RATCHET: like `onEditFX` — `newStep: true` takes a `coalesceKey: nil` undo checkpoint (a toggle tap, a double-tap reset, a VoiceOver swipe, the first change of a value drag), `false` writes into the step already open.
    let onEditEmitterRatchet: (Bool, @escaping (inout EmitterRatchetSet) -> Void) -> Void
    /// A value drag on the RATCH tab ended (or was cancelled): the page drops its undo step if the drag ended exactly where it began (UNDO-6's rule for checkpoint funnels).
    let onEmitterRatchetDragEnd: () -> Void
    // VELOCITY tab (2026-11-03): the edit / drag-end funnels (same shape as the RATCH tab's). The data (`emitterVelocities`) and live (`emitterVelLive`) props are declared beside their ratchet siblings above, so the init's call order matches.
    let onEditEmitterVelocity: (Bool, @escaping (inout EmitterVelocitySet) -> Void) -> Void
    let onEditEmitterCC: (Bool, @escaping (inout EmitterCCSet) -> Void) -> Void   // CC tab (Nov 2026): one write + one republish, one undo step per burst
    let onEmitterVelocityDragEnd: () -> Void
    /// MUTE TAB (2026-11-02): one write + one republish — `newStep: true` opens an undo step (a pass ◀/▶ tap, the touch-down cell of a stroke), `false` writes into the step already open (the rest of the stroke).
    let onEditOutputMute: (Bool, @escaping (inout EuclideousOutputMutes) -> Void) -> Void
    // GRID CHANCE (2026-11-22): mutate the grid chance. `newStep` true starts a new undo burst (one step per slider drag / per CLR / per toggle-less change), like `onEditOutputMute`.
    let onEditGridChance: (Bool, @escaping (inout EuclideousGridChance) -> Void) -> Void
    let onEditRiffsSeq: (@escaping (inout EuclideousRiffsSeq) -> Void) -> Void
    // §4.8 (2026-10-15 ferry): "a preset pick is one undo step" — a DISCRETE action, same class as
    // `onSetActiveRiff`/`onSetKeyRoot` below, not a continuous gesture. Routing a preset pick through the
    // generic `edit()`/`onEdit` funnel would share ITS `coalesceKey: "euclideous"` with every other per-lane
    // field edit, letting a pick silently merge into whatever unrelated euclideous-line edit happened
    // immediately before it — a real adversarial-review finding, not a hypothetical. A dedicated setter with
    // its own `coalesceKey: nil` (same idiom as those two) guarantees its own undo step regardless of what
    // came before it.
    let onSetRestartMask: (Int, UInt8) -> Void
    let onSetResetSpanBars: (Int) -> Void
    let onSetKeyRoot: (Int) -> Void
    let onSetKeyType: (ScaleType) -> Void
    /// LANE SOLO §3: a finger lands on lane i's SOLO button / lifts off it (`latchToggles` = it was a tap).
    let onSoloDown: (Int) -> Void
    let onSoloUp: (Int, Bool) -> Void
    /// PER-PART SOLO (MIX v2): a part's S button (part index 2·lane + 0 riff / 1 notes) — down puts it in the held mask, up clears it and, for a tap, flips the latched bit (lane solo's rule).
    let onPartSoloDown: (Int) -> Void
    let onPartSoloUp: (Int, Bool) -> Void
    // FOURFOLD SETTINGS (2026-10-15 ferry) — the sheet's own 4 document fields, threaded in the same plain
    // live-mirror/onSet shape as every field above. `ignoreAllNotesOff`/`busChannels`/`allOutputName` are the
    // EXISTING, already-live fields/constants this ferry's MIDI IN/PORTS tabs give a SECOND UI surface to — not new model, new UI only.
    let midiInChannelMask: UInt16
    let onSetMidiInChannelMask: (UInt16) -> Void
    let ignoreAllNotesOff: Bool
    let onSetIgnoreAllNotesOff: (Bool) -> Void
    let clashPolicy: ClashPolicy                       // SOURCES STACK ferry (2026-10-26): dev-only CLASHES setting (DEBUG settings block)
    let onSetClashPolicy: (ClashPolicy) -> Void
    let fxCounts: FxCountsMode                         // RATCH tab ferry (2026-10-28): dev-only FX COUNTS (the DEBUG settings block; the RATCH strip's VoiceOver says what it counts)
    let onSetFxCounts: (FxCountsMode) -> Void
    let canonEntry: CanonEntry                         // CHORD CANON ferry (2026-10-31): dev-only ENTRY (WRAP · CHORD 1 · WAIT) — the DEBUG settings block
    let onSetCanonEntry: (CanonEntry) -> Void
    let canonUnit: CanonUnit                           // …and the page's DELAY unit (STEPS · PASSES · BARS), shared by the four lanes' CANON rows — an undoable page field
    let onSetCanonUnit: (CanonUnit) -> Void
    var ribbonSettings: RibbonSettings = .defaults     // RIBBON SETTINGS (2026-11-16): the saved ribbon settings — the settings tab reads/writes this
    var onSetRibbonSettings: (RibbonSettings) -> Void = { _ in }
    let busChannels: [Int]
    let allOutputName: String
    let onSetBusChannel: (Int, Int) -> Void
    let onAllNotesOff: () -> Void
    let hostStopBehavior: EuclideousHostStopBehavior
    let onSetHostStopBehavior: (EuclideousHostStopBehavior) -> Void
    let sameNoteGuard: Bool
    let onSetSameNoteGuard: (Bool) -> Void
    let onSetPulseLevel: (Int) -> Void   // PULSE §7.1: the settings sheet's STRIKE PULSE row (a device preference — `pulseLevel` above)
    let onOpenPresets: () -> Void   // (Paul 2026-10-11: "add a preset button on the euclidius page" — presets
                                     // were only reachable by leaving this page; opens the SAME browser overlay
                                     // the main header already uses, which the VC renders as a sibling z-above
                                     // this one, so it's reachable without ever closing Euclideous.
    /// FOURFOLD REEL LINK (2026-10-23): the tape icon in UTILITIES. `reelRecording` = the 8×8 header's own rule (host playing and not replaying); the VC mounts the pass browser above this page.
    let reelRecording: Bool
    let onOpenReel: () -> Void
    // UNDO/REDO (usability ferry §7.1): disabled (40% opacity) when there's nothing to undo/redo — driven by
    // the VC's own EuclideousUndoSnapshot stack (AudioUnitViewController.swift), not persisted here.
    let canUndo: Bool
    let canRedo: Bool
    let onUndo: () -> Void
    let onRedo: () -> Void
    /// The view's bottom safe-area inset (the home-indicator zone), read from the root `GeometryReader` in `DiagView` and passed in because the page is laid out on the
    /// view's FULL height (it ignores the bottom safe area, and a view whose frame sits inside the safe area reads its own inset as 0). The page's bottom margin is
    /// `max(16, inset)` (`EuclideousPageMetrics.bottomMargin`), so no box sits in that zone. 0 = nothing to avoid (the default).
    var pageBottomInset: CGFloat = 0
    /// false (the standalone Fourfold app): hides the settings sheet's "WHEN THE HOST STOPS" row — the app's own transport is the clock.
    var showsHostStopBehavior: Bool = true

    // FOUR RIFFS (2026-10-18 ferry): the grid shows `riffs[activeRiff]` directly — no looper, no
    // beat-dependent derivation. Every lane reads this SAME array via `activeRiff`, so editing the
    // grid here is editing exactly what's sounding ("ONE GLOBAL RIFF" ferry, 2026-10-12).
    /// The riff that is playing, one rank per column: the MONO riff's eight, or — in POLY — the highest rank STARTING on each of the sixteen (0 = a rest column; the arrows, the strip and the pictures read it as the column's rank).
    var effectiveGridRanks: [Int] {
        if riffPoly { return polyRiff.topRanks }
        return effectiveMonoRanks
    }
    private var effectiveMonoRanks: [Int] {
        riffs[max(0, min(3, activeRiff))].ranksResolved
    }
    /// POLY RIFF: the notes as the engine's snapshot holds them — every picture of a lane's walk (arrows, strip, LANES roll) asks it what a hit strikes (`PolyRiffSnap.triggerMask` under `euclideousPolyTrigger`, the Router's own call:
    /// which end of a held note a hit meets depends on the way the walk is moving at that hit), never the per-column `effectiveGridRanks`, which is the grid's own start-only reading. nil in MONO.
    private var polySnap: PolyRiffSnap? { riffPoly ? PolyRiffSnap(polyRiff, on: true) : nil }

    // SEQUENCER PANEL (2026-10-14 ferry §1; MIX ferry 2026-10-18 §1.5): which tab is showing — MIX first and the DEFAULT, LANES second,
    // RIFFS hidden — purely ephemeral, never persisted (so a fresh page always opens on MIX).
    @State private var sequencerTab: EuclideousSeqTab = .default
    // RATCH EXPAND ferry (§1.9): which emitter's config is open (nil = the four collapsed cards). View-state only — a sibling of `sequencerTab`, so it survives a tab switch but never a relaunch, and it is never in the document, undo or presets.
    @State private var ratchExpanded: Int? = nil
    @State private var ccExpanded: Int? = nil   // CC tab (Nov 2026): which emitter's full page is open (nil = the four collapsed rows)
    // RIFF v3 ferry (2026-11-14) §3.7: the per-lane walk trail (played/skipped/current), its last-seen walk step, and the reset-tick stamp. Display-only view state, driven from the 30 Hz walk poll; never saved, never undone.
    @State private var euclidFlipSpin = [0, 0, 0, 0]   // FLIP HITS: a per-lane counter bumped on each one-off flip, to spin the button
    @State private var walkTrails = [EuclideousRiffWalkTrail](repeating: EuclideousRiffWalkTrail(), count: 4)
    @State private var walkPrevStep = [Int](repeating: -1, count: 4)
    @State private var walkTickAt = [Date?](repeating: nil, count: 4)
    @State private var walkPrevBeat: Double = -1
    // LANES GRID (2026-10-18): the per-lane cache of the roll feed (recomputed only when its inputs or its
    // window change, never per frame). RESTART CHAINS ferry §8: the panel's own MUTE/RESTART sub-tab state
    // (`lanesSubTab`) is retired along with the RESTART view itself — the panel is mute-only now.
    @State private var lanesRollCache = EuclideousLanesRollCache()
    @State private var pulseSettleTick = 0   // PULSE §9.1: see `pulseLive`
    // CARD BACKS (2026-10-28) §3: which side the four lane cards show — PATTERN (the front, as before) or MIX (the back: the part rows). Ephemeral like the tabs, never persisted; `cardFlipStart` is when the switch was last tapped
    // (nil = never: no flip to draw) and `cardFlipTick` is bumped when the last card has finished turning, so the frame clock can pause.
    // TAB STRIP (2026-10-29): `pageTab` is the ONE tab all four cards show (it replaces the per-card `laneTab` and `cardSide`): any front tab shows the fronts on that tab, MIX shows the backs. `flipFrom` is the tab it left, so a front
    // card keeps showing the OLD front tab through the first half of its turn to MIX. Ephemeral like the tabs before it: a fresh page always opens on RHYTHM, never on MIX.
    @State private var pageTab: EuclideousPageTab = .opening
    /// MIX ROWS (2026-11-03): the dev-build MIX STRIP choice (FIT | ALIGNED, FIT by default) — a rig setting kept in UserDefaults like the PULSE level, never saved in a session or a preset.
    @AppStorage(euclideousMixStripModeKey) private var mixStripModeRaw: String = EuclideousMixStripMode.fit.rawValue
    @AppStorage(euclideousMixToggleModeKey) private var mixToggleModeRaw: String = EuclideousMixToggleMode.filled.rawValue
    /// LANE STRIP BANDS (2026-11-12) §5.7: the dev-build STRIP CC toggle (the faint CC trace on each lane strip, on by default); release builds always draw it.
    @AppStorage("fourfold.stripCC") private var stripCCOn: Bool = true
    /// POOL ferry 6.3: the lane whose notes the riff grid's label column names (UI state, never saved; starts at lane 1).
    @State private var gridLane = 0
    @StateObject private var fillV2Memo = EuclideousFillV2RollMemo()   // FILL TAB V2 §3.7: the roll row's per-bar prediction cache (recomputed on a key change — a setting, a bar line, a cycle move — never per frame)
    @State private var pageFitScale: CGFloat = 1   // LANE STRIP CLARITY §1.1: the page's scale-to-fit factor (euclideousScaleToFit), kept for the strip's on-screen slim decision
    // Scrub ferry (2026-11-16) §1.1: the three GLOBAL ribbon holds (0 = none, 1-8), ephemeral UI state → the kernel live words via `onScrubHolds`. Not saved/undone.
    @State private var riffColumnHold = 0
    @State private var riffRankHold = 0
    @State private var stackRankHold = 0
    // RIBBON SETTINGS (2026-11-16) §4/§5: whether the settings tab is open (replaces the grid/rails; ephemeral UI state, never saved/undone — the page opens with it closed).
    @State private var ribbonSettingsOpen = false
    // GRID CHANCE (2026-11-22, §1.3): the per-grid chance editor's live state — UI only, never saved, never undone.
    @State private var riffChanceOpen = false
    @State private var stackChanceOpen = false
    @State private var riffChanceAxis: EuclideousGridChanceAxis = .none
    @State private var stackChanceAxis: EuclideousGridChanceAxis = .none
    @State private var chanceDragActive = false   // one shared flag: the first onChanged of a slider drag starts a new undo burst (§1.4)
    // KIT SOURCE (ferry 2026-11-23, §4): the editor's live state — UI only, never saved, never undone.
    @State private var kitEditor: KitEditorTarget? = nil        // nil = closed; the open lane + selected rank
    @State private var kitEditorPrevNote: UInt8? = nil          // §4.7 the selected rank's note when it was last selected
    @State private var kitEditorRangeLow: Int = 36              // §4.9 the keyboard's low C (a multiple of 12)
    @State private var kitEditorNameDraft: String = ""          // §4.4 the NAME field's in-progress text
    @State private var kitEditorIsDrumPicker = false            // DRUM MODE §4.1: the open editor is the DRUM picker (no RESET / ranks / NAME; a key sets the lane's drum note)
    @State private var drumVelDragging = false                  // DRUM MODE §3.5: the two-thumb VEL drag's one-undo-step-per-drag flag
    // DRUM CARD V2 §1.2 (2026-11-26): the scrub's transient state (never saved, reset on mode/load). `drumScrubLane` nil = not scrubbing.
    @State private var drumScrubLane: Int? = nil
    @State private var drumScrubStartNote: Int = 0
    @State private var drumScrubNote: Int = 0                    // the current note under the finger (drives the field highlight)
    @State private var drumStepTask: Task<Void, Never>? = nil    // the ‹ › hold-repeat task (400 ms then 80 ms); cancelled on release
    @State private var drumScrubWrote = false                   // §1.3: whether this drag has recorded an undo step yet (first write = newStep)
    // DRUM SWAP (ferry 2026-11-29): the swap selector's scrub + the HITS/OF/OFFSET box drags + the pattern-row gesture — all transient (never saved).
    @State private var swapScrubLane: Int? = nil
    @State private var swapScrubStartNote: Int = 0
    @State private var swapScrubNote: Int = 0
    @State private var swapScrubWrote = false
    @State private var swapStepTask: Task<Void, Never>? = nil
    @State private var swapBoxDragLane: Int? = nil              // which lane's HITS/OF/OFFSET box is being dragged (field: 0 HITS · 1 OF · 2 OFFSET)
    @State private var swapBoxDragField: Int = 0
    @State private var swapBoxDragStart: Int = 0
    @State private var swapBoxDragWrote = false
    @State private var swapPatLane: Int? = nil                  // the swap-pattern row drag (axis latched on the first move)
    @State private var swapPatAxis: Int = 0                     // 0 undecided · 1 vertical (hits) · 2 horizontal (offset)
    @State private var swapPatStartHits = 0
    @State private var swapPatStartOffset = 0
    @State private var swapPatWrote = false
    // DRUM LADDER (ferry 2026-11-29): the DYN box's vertical drag (transient).
    @State private var dynDragLane: Int? = nil
    @State private var dynDragStart = 100
    @State private var dynDragWrote = false
    @State private var lastSelectedKitRank: [Int: Int] = [:]     // KIT CARD V2: the SELECTED rank per lane (NOTE / VEL edit it); 0 on load (§1.4)
    @State private var kitTemplatePickerOpen = false             // KIT TEMPLATES §3.2: the template picker over the kit editor body (UI only)
    // KIT CARD V2 §3.3 drag-to-copy state (transient, never saved): the lifted rank + its finger position + the cell under the finger.
    @State private var kitDragLane: Int? = nil
    @State private var kitDragRank: Int = 0
    @State private var kitDragStart: CGPoint = .zero
    @State private var kitDragPos: CGPoint = .zero
    @State private var kitDragTarget: Int? = nil
    @State private var kitDragMoved = false                      // ≥ 8 pt ⇒ a drag, not a tap (§3.3)
    @State private var kitPickerLane: Int? = nil                // KIT CARD V2 §4.2: the standalone picker overlay's lane (nil = closed)
    @State private var kitNameAlert: KitNameAlertRequest? = nil // KIT CARD V2 §4.3/§4.5: a pending SAVE/RENAME text prompt
    // RIBBON SETTINGS §6.1: in TUTTI mode a touch-down toggles ONE mark (the column/rank under the touch); the rest of the drag does nothing. This guards "only the first change of a drag acts".
    @State private var tuttiDragHandled = false
    // RIBBON SETTINGS §9: the live LOOP span (columns lo, hi; 0 = none) + the drag anchor (the column touched down on, fixed until lift). Ephemeral UI state mirroring the kernel live word; not saved/undone.
    @State private var loopLo = 0
    @State private var loopHi = 0
    @State private var loopAnchor: Int? = nil
    // RIBBON SETTINGS §8 (LATCH): per-touch tracking so a lift can tell a quick TAP on the already-latched value (clears it, §8.3) from a new latch. One touch at a time, so one shared set: when the touch started, the held value BEFORE it, and the first value touched (to detect a drag).
    @State private var ribbonDownAt: Date? = nil
    @State private var ribbonPreVal = 0
    @State private var ribbonFirstVal = 0
    // NOTES AUDITION (2026-11-11): the STACK cell held right now (lane / rank position, −1 = none) — drives the held cell's light and greys the lane's other lit cells. Ephemeral; mirrors the live word pushed to the engine.
    @State private var stackAuditionLane = -1
    @State private var stackAuditionPos = -1
    @State private var flipFrom: EuclideousPageTab? = nil
    @State private var cardFlipStart: Date? = nil
    @State private var cardFlipTick = 0
    /// The front tab the cards draw: the page tab, or — while MIX is showing (the backs; random / lock faces; the first half of a turn to MIX) — the tab it came from.
    private var frontLaneTab: EuclideousLaneTab { EuclideousLaneTab(rawValue: (pageTab.front ?? flipFrom?.front ?? .rhythm).rawValue) ?? .rhythm }
    @State private var notesPickerOpen: Set<Int> = []   // NOTES tab ferry §4.5: the lanes whose PLAY AS picker is open — not saved, not an undo step (retired; the live picker is the page-level pop-up below)
    struct PlayAsPopupTarget: Equatable { var lane: Int; var chip: Int }
    @State private var playAsPopup: PlayAsPopupTarget? = nil   // PLAY AS SEQUENCE (2026-11-08): the open mode pop-up's (lane, chip) — not saved, not an undo step
    // PLAY AS ROWS ferry (2026-11-11): the NOTES tab's own ephemeral UI state — never saved, never an undo step.
    enum EuclideousChainKind: Equatable { case order, voices, spread }
    struct NotesChainPopupTarget: Equatable { var lane: Int; var kind: EuclideousChainKind; var chip: Int }
    @State private var notesRepeatPopup: Int? = nil                     // §A3: the open REPEAT pop-up's lane (Amendment 1 — replaces the × mode's `notesXLane`)
    @State private var notesChainPopup: NotesChainPopupTarget? = nil    // §7: the open ORDER / VOICES / SPREAD pop-up
    @State private var notesShiftPopup: Int? = nil                      // §8: the open SHIFT pop-up's lane (retired by §A5.4 — folded into the ORDER pop-up; the mount stays for §0.2)
    @State private var scheduleHolder = EuclideousScheduleHolder()   // RESTART UNITS: the lanes' restart schedule, rebuilt only when the lines, the host bar or the walk's width change
    @State private var riffReadoutCache = EuclideousRiffReadoutCache()   // the riff readout / never-play set, memoised per lane on its inputs (RIFF WALK §7.2)
    // FX TAB (2026-10-18 §12.1/§12.5/§12.9): exactly one row selected (RATCH first; switching tabs never changes it), each row's brush (its default when the page
    // opens, changed only by value drags), the NOTE cell touched last (the strip's preview), the double-tap memory, and whether this touch has opened its undo step.
    @State private var fxSelectedRow = 0
    @State private var fxBrushes: [Int] = EuclideousFXRow.allCases.map { $0.defaultValue }
    @State private var fxNotePreviewCol: Int? = nil
    @State private var fxLastTap: (row: Int, col: Int, time: Double)? = nil
    @State private var fxStepOpen = false
    @State private var fxTouchDownTime = 0.0   // when the touch in flight began — a double-tap's second tap is measured from the first tap's LIFT to this touch-DOWN (§12.3)
    // §3.2's FIRST-RUN PAD HINT (the old XY pads' own animated ↕/↔ affordance) is RETIRED along with the
    // pads themselves (usability ferry, 2026-10-12) — not ported to the new sliders. Each slider's own
    // visible fill/track already reads as "drag me" far more directly than a flat 2D pad ever did (a
    // fill rising from the bottom of a track is a near-universal slider affordance; a blank square
    // wasn't), and the new ferry's own spec never mentions a hint mechanism at all. The now-orphaned
    // `midispark.euclideousPadHintSeen` @AppStorage key is simply never read again — harmless, not worth
    // a migration.
    @State private var singleTouchedLanes: Set<Int> = []
    @State private var allRowsTouched = false
    // RHYTHM GESTURE CONTROLS (Paul 2026-10-14: "pulling up add hits, down removes hits, left and right are
    // offset — these existing controls exist in euclid mask") — re-enables the main step-box row's own
    // `EuclidGesturePad` (NEUTERED back on 2026-10-09 when the 4 square pads, later the 6 sliders, took over
    // hits/rotate editing — `laneCard`'s own `onRotateDelta`/`onHitsDelta` were left as `{ _ in }` no-ops).
    // `rhythmGestureSnapshot` is the line as it stood at the START of the CURRENT gesture (nil = no gesture
    // in progress) — captured ONCE per gesture (the first non-nil `onDragState` point), not every tick, so
    // HITS' own edited-pattern rebuild can round-trip exactly like the slider's identical mechanism does
    // (`euclideousSliderCommit`'s own snapshot contract). `rhythmHitsAccum`/`rhythmOffsetAccum` accumulate
    // the raw deltas since that same gesture start.
    @State private var rhythmGestureSnapshot: [EuclidLine?] = [nil, nil, nil, nil]
    @State private var rhythmHitsAccum: [Int] = [0, 0, 0, 0]
    @State private var rhythmOffsetAccum: [Int] = [0, 0, 0, 0]
    // MELODY POP-UP RETIRED 2026-10-13 ("MELODY tab on the lane cards") — `melodyPopupLane`/
    // `melodyStripFrames` are gone with it, superseded by `laneTab` below (a lane shows its melody
    // settings in-card, on its own tab, not in a floating anchored popup).
    // HIT|MISS/RATE POPUP both RETIRED 2026-10-12 (ratified PATTERN-tab-layout ferry) — INV (one toggle, same
    // `patternMiss` field) and the RATE division×feel grid both now live directly in `patternControlBlock`,
    // with no local @State of their own left to track (no pop-up to open/collapse).
    // PER-LANE TABS: which of RHYTHM/MELODY/MASK each lane currently shows — purely local/ephemeral, same
    // convention as touchedPad above (not persisted; a fresh page open always starts every lane on RHYTHM).
    // RANDOM MODE ferry (§1.1): page-local, ephemeral — not in the document, not an undo step, not saved.
    @State private var euclideousRandomMode = false
    // The card's own tab while in random mode (RHYTHM/RIFF/NOTES only — LISTEN maps to RHYTHM, §3.3).
    @State private var euclideousRandomTab: [EuclideousRandomTab] = [.rhythm, .rhythm, .rhythm, .rhythm]
    // Per (lane, tab) bookkeeping — indexed [lane][tab.rawValue]. `original` non-nil ⇒ an undecided roll.
    @State private var euclideousRandomRolls: [[EuclideousRandomRollState]] = Array(repeating: Array(repeating: EuclideousRandomRollState(), count: 3), count: 4)
    // The RNG seed for the NEXT throw/tweak — reseeded (not reused) after every press so repeats differ.
    @State private var euclideousRandomSeed: UInt64 = UInt64(Date().timeIntervalSinceReferenceDate * 1000)
    // §5.6: the lane currently held (showing its original), nil when nothing is held.
    @State private var euclideousRandomHeldLane: Int? = nil
    // The deployment target (iOS 16) has no two-parameter `.onChange`, so the handler below diffs against
    // this itself to detect a slot's non-nil → nil landing transition.
    @State private var euclideousRandomPrevPendingRolls = EuclideousPendingRollSlots()
    // §5.6: the beat each in-flight hold's own override is scheduled to START at, keyed by pending-slot —
    // read back on release to decide "did the hold even start yet" (if not, cancel outright, nothing switches).
    @State private var euclideousRandomHoldStartBeat: [Int: Double] = [:]
    // §7.2: the order KEEP was pressed this session, (lane, tab) pairs — reset when a fresh session starts.
    @State private var euclideousRandomKeepOrder: [(lane: Int, tab: EuclideousRandomTab)] = []
    // §7.2: non-nil while finish() is waiting on one or more still-queued BACKs to land before the undo
    // recording (and the bookkeeping reset) can happen — the slots still outstanding.
    @State private var euclideousRandomAwaitingFinishSlots: Set<Int>? = nil
    // §7.3: when each lane's return highlight started (visual only — no state, no undo).
    @State private var euclideousRandomReturnHighlightStart: [Int: Date] = [:]
    // §6.8: the previous render's `lines`, to tell "our own landing wrote this field" apart from "something
    // else did" — same two-parameter-`.onChange`-workaround idiom as `euclideousRandomPrevPendingRolls` above.
    @State private var euclideousRandomPrevLines: [EuclidLine] = []

    // MARK: RANDOM MODE — actions (§5-§7). §7's full finishing/undo/return sequence is a later ferry step
    // (the status log/pending-tasks note which); `euclideousRandomFinish` here is §7.1's own drop/keep rule
    // only — no undo recording, no return highlights yet.

    private func euclideousRandomOtherLanes(except lane: Int) -> [EuclideousRandomOtherLane] {
        (0..<4).filter { $0 != lane }.map { i in
            let l = lines[i]
            let stepBeats = l.rate?.beats ?? 0.5
            return EuclideousRandomOtherLane(steps: l.steps, hits: l.pulses,
                                              offset: euclideousRandomDisplayedOffset(rotate: l.rotate, steps: l.steps),
                                              stepBeats: stepBeats, participates: l.riffOnResolved || euclideousNotesLayerIsOn(l),
                                              riffOn: l.riffOnResolved, riffDir: l.riffDirResolved,
                                              riffAdvanceStep: l.riffAdvanceStepResolved, riffAdvanceEvery: l.riffAdvanceEveryResolved,
                                              riffStride: l.riffStrideResolved, riffShift: l.riffShiftRequestedResolved)
        }
    }

    private func euclideousRandomNextSeed() -> UInt64 {
        var rng = EuclideousRandomRNG(seed: euclideousRandomSeed)
        euclideousRandomSeed = rng.next()
        return euclideousRandomSeed
    }

    /// §9.1: TWEAK (and a repeated press of either button) starts from what's PLAYING — this tab's own
    /// still-queued-or-landed roll if one exists, not necessarily the live document (which still shows the
    /// pre-roll state until a queued roll actually lands). Reuses the commit-write's own field overlay
    /// (Phase 3) as a non-destructive preview merge on a throwaway copy — never writes `lines`.
    private func euclideousRandomEffectiveLine(lane: Int) -> EuclidLine {
        var l = lines[lane]
        let tab = euclideousRandomTab[lane]
        let slot = euclideousRandomPendingSlot(lane: lane, tab: tab)
        if slot < pendingRolls.count, let roll = pendingRolls[slot] {
            euclideousRandomCommitPendingRoll(roll, into: &l)
        }
        return l
    }

    /// §6.1/§6.3: queues a roll for `lane`/`tab`, landing at the next bar/beat. Captures this tab's
    /// "original" on its first roll this session (§6.6) and bumps GOES (not for BACK, which doesn't start a
    /// new roll — it resolves the existing one).
    private func euclideousRandomQueue(lane: Int, tab: EuclideousRandomTab, waiting: EuclideousRandomRollState.Waiting, tag: String,
                                        fill: (inout EuclideousPendingRoll) -> Void) {
        let nowBeat = clock.playing ? clock.anchor + Date().timeIntervalSince(clock.anchorAt) * clock.tempo / 60.0 : clock.anchor
        let margin = euclideousRandomLandingMarginBeats(tempo: clock.tempo)
        let landingBeat = euclideousRandomQueuedLandingBeat(running: clock.playing, currentBeat: nowBeat, barBeats: clock.beatsPerBar, marginBeats: margin)
        var roll = EuclideousPendingRoll(tab: tab, landingBeat: landingBeat)
        fill(&roll)
        var rolls = pendingRolls
        rolls[euclideousRandomPendingSlot(lane: lane, tab: tab)] = roll
        onSetPendingRolls(rolls)
        var state = euclideousRandomRolls[lane][tab.rawValue]
        if state.decided { state.original = lines[lane]; state.decided = false }   // §6.6: a fresh roll's original is whatever was last decided (KEEP's own state, or the pre-session baseline)
        if state.sessionBaseline == nil { state.sessionBaseline = lines[lane] }     // §7.2: the ONE pre-session baseline, captured once, held for the whole session
        // GOES increments on LANDING (`euclideousRandomHandlePendingRollsChange`), not here — §6.6: "each
        // landing increments its GOES count." A second throw queued before the first lands only ever
        // contributes one landing, so it must only ever contribute one GOES.
        state.tag = tag
        state.waiting = waiting
        euclideousRandomRolls[lane][tab.rawValue] = state
    }

    /// §5.4: a throw/tweak that found nothing legal to change — stamps `decidedAt` too (even when the tab
    /// was already decided, the common case) so the caption's short display window picks it up either way.
    private func euclideousRandomMarkNothingToChange(lane: Int, tab: EuclideousRandomTab) {
        euclideousRandomRolls[lane][tab.rawValue].tag = "NOTHING TO CHANGE"
        euclideousRandomRolls[lane][tab.rawValue].decidedAt = Date()
    }

    private func euclideousRandomThrow(lane: Int) {
        let tab = euclideousRandomTab[lane]
        let l = lines[lane]
        // LISTEN REBUILT §7.3: "nothing writes the lane's own rhythm or riff settings while borrowed: not
        // the tab, not random mode, not MIDI or automation." THROW on a borrowed RHYTHM/RIFF/NOTES tab
        // no-ops (§0's own research found no such guard existed under the old model — this is new).
        let borrowed = euclideousAnswerBorrowedTabs(l, notesReadsRiff: true)
        // EUCLID FROM amendment §7.3: a RHYTHM roll on a FOLLOWING lane is a no-op too — random must leave its STEPS/HITS/OFFSET/
        // customHits (and FROM) alone so tapping the chip restores its untouched own pattern (§2.3). RIFF / NOTES rolls still apply.
        if (tab == .rhythm && (borrowed.rhythm || lines[lane].euclidFromResolved(ownLane: lane) != nil)) || (tab == .riff && borrowed.riff) || (tab == .notes && borrowed.notes) {
            euclideousRandomMarkNothingToChange(lane: lane, tab: tab)
            return
        }
        switch tab {
        case .rhythm:
            let stepBeats = l.rate?.beats ?? 0.5
            let current = (steps: l.steps, hits: l.pulses, offset: euclideousRandomDisplayedOffset(rotate: l.rotate, steps: l.steps), stepBeats: stepBeats)
            var rng = EuclideousRandomRNG(seed: euclideousRandomNextSeed())
            let r = euclideousRandomThrowRhythm(current: current, others: euclideousRandomOtherLanes(except: lane), rng: &rng)
            euclideousRandomQueue(lane: lane, tab: .rhythm, waiting: .throwing, tag: r.tag) { roll in
                roll.steps = r.steps; roll.pulses = r.hits
                roll.rotate = euclideousRandomRotateFromDisplayed(offset: r.offset, steps: r.steps)
            }
        case .riff:
            let writtenRanks = effectiveGridRanks
            let role = euclideousRandomRole(hits: l.pulses, steps: l.steps, stepBeats: l.rate?.beats ?? 0.5)
            let current = (dir: l.euclideousRiffDirResolved, advanceStep: l.riffAdvanceStepResolved, advanceEvery: l.riffAdvanceEveryResolved,
                           invert: l.riffInvertResolved, onRest: l.riffOnRestResolved, stride: l.riffStrideResolved,
                           shift: riffRandomShift(l), length: riffRandomLength(l), hits: l.pulses, role: role)
            var rng = EuclideousRandomRNG(seed: euclideousRandomNextSeed())
            guard let r = euclideousRandomThrowRiff(current: current, writtenRanks: writtenRanks, others: euclideousRandomOtherLanes(except: lane), columns: walkColumns, onRestFixed: riffPoly, rng: &rng) else {
                euclideousRandomMarkNothingToChange(lane: lane, tab: tab)
                return
            }
            euclideousRandomQueue(lane: lane, tab: .riff, waiting: .throwing, tag: r.tag) { roll in
                roll.riffDir = r.dir; roll.riffInvert = r.invert; roll.riffAdvanceEvery = r.advanceEvery
                roll.riffAdvanceStep = r.advanceStep; roll.riffOnRest = r.onRest; roll.riffRotate = r.shift; roll.riffStride = r.stride
            }
        case .notes:
            let writtenRanks = effectiveGridRanks
            let role = euclideousRandomRole(hits: l.pulses, steps: l.steps, stepBeats: l.rate?.beats ?? 0.5)
            let current = (litOrder: l.litOrderResolved, when: l.notesWhenResolved, chance: l.notesChanceResolved, playAs: l.notesPlayAsResolved)
            var rng = EuclideousRandomRNG(seed: euclideousRandomNextSeed())
            guard let r = euclideousRandomThrowNotes(role: role, current: current, riffOn: l.riffOnResolved, writtenRanks: writtenRanks,
                                                      length: riffRandomLength(l), receivedOnly: l.notesReceivedOnlyResolved,
                                                      receivedCount: 0, rng: &rng) else {
                euclideousRandomMarkNothingToChange(lane: lane, tab: tab)
                return
            }
            euclideousRandomQueue(lane: lane, tab: .notes, waiting: .throwing, tag: r.tag) { roll in
                roll.notesLitOrder = r.litOrder; roll.notesWhen = r.when; roll.notesChance = r.chance; roll.notesPlayAs = r.playAs
            }
        }
    }

    private func euclideousRandomTweak(lane: Int) {
        let tab = euclideousRandomTab[lane]
        let l = euclideousRandomEffectiveLine(lane: lane)
        // LISTEN REBUILT §7.3: same borrowed-tab guard as THROW above.
        let borrowed = euclideousAnswerBorrowedTabs(l, notesReadsRiff: true)
        // EUCLID FROM amendment §7.3: a RHYTHM roll on a FOLLOWING lane is a no-op too — random must leave its STEPS/HITS/OFFSET/
        // customHits (and FROM) alone so tapping the chip restores its untouched own pattern (§2.3). RIFF / NOTES rolls still apply.
        if (tab == .rhythm && (borrowed.rhythm || lines[lane].euclidFromResolved(ownLane: lane) != nil)) || (tab == .riff && borrowed.riff) || (tab == .notes && borrowed.notes) {
            euclideousRandomMarkNothingToChange(lane: lane, tab: tab)
            return
        }
        switch tab {
        case .rhythm:
            let stepBeats = l.rate?.beats ?? 0.5
            let current = (steps: l.steps, hits: l.pulses, offset: euclideousRandomDisplayedOffset(rotate: l.rotate, steps: l.steps), stepBeats: stepBeats, tilt: l.tiltResolved)
            var rng = EuclideousRandomRNG(seed: euclideousRandomNextSeed())
            let r = euclideousRandomTweakRhythm(current: current, others: euclideousRandomOtherLanes(except: lane), rng: &rng)
            guard !r.tag.isEmpty else { euclideousRandomMarkNothingToChange(lane: lane, tab: tab); return }
            euclideousRandomQueue(lane: lane, tab: .rhythm, waiting: .tweaking, tag: r.tag) { roll in
                roll.steps = r.steps; roll.pulses = r.hits
                roll.rotate = euclideousRandomRotateFromDisplayed(offset: r.offset, steps: r.steps)
            }
        case .riff:
            let writtenRanks = effectiveGridRanks
            let current = (dir: l.euclideousRiffDirResolved, advanceStep: l.riffAdvanceStepResolved, advanceEvery: l.riffAdvanceEveryResolved,
                           invert: l.riffInvertResolved, onRest: l.riffOnRestResolved, stride: l.riffStrideResolved,
                           shift: riffRandomShift(l), length: riffRandomLength(l), hits: l.pulses)
            var rng = EuclideousRandomRNG(seed: euclideousRandomNextSeed())
            guard let r = euclideousRandomTweakRiff(current: current, writtenRanks: writtenRanks, columns: walkColumns, onRestFixed: riffPoly, rng: &rng) else {
                euclideousRandomMarkNothingToChange(lane: lane, tab: tab); return
            }
            euclideousRandomQueue(lane: lane, tab: .riff, waiting: .tweaking, tag: r.tag) { roll in
                roll.riffDir = r.dir; roll.riffInvert = r.invert; roll.riffAdvanceEvery = r.advanceEvery
                roll.riffAdvanceStep = r.advanceStep; roll.riffOnRest = r.onRest; roll.riffRotate = r.shift; roll.riffStride = r.stride
            }
        case .notes:
            let writtenRanks = effectiveGridRanks
            let role = euclideousRandomRole(hits: l.pulses, steps: l.steps, stepBeats: l.rate?.beats ?? 0.5)
            let allowed = euclideousRandomAllowedNotesPositions(role: role, riffOn: l.riffOnResolved, writtenRanks: writtenRanks,
                                                                 length: riffRandomLength(l), receivedOnly: l.notesReceivedOnlyResolved, receivedCount: 0)
            let current = (litOrder: l.litOrderResolved, when: l.notesWhenResolved, chance: l.notesChanceResolved, playAs: l.notesPlayAsResolved)
            var rng = EuclideousRandomRNG(seed: euclideousRandomNextSeed())
            guard let r = euclideousRandomTweakNotes(role: role, current: current, allowed: allowed, riffOn: l.riffOnResolved,
                                                      writtenRanks: writtenRanks, length: riffRandomLength(l), rng: &rng) else {
                euclideousRandomMarkNothingToChange(lane: lane, tab: tab); return
            }
            euclideousRandomQueue(lane: lane, tab: .notes, waiting: .tweaking, tag: r.tag) { roll in
                roll.notesLitOrder = r.litOrder; roll.notesWhen = r.when; roll.notesChance = r.chance; roll.notesPlayAs = r.playAs
            }
        }
    }

    /// §5.2: BACK — asks for the tab's original, landing like any other roll, replacing anything waiting.
    private func euclideousRandomBack(lane: Int) {
        let tab = euclideousRandomTab[lane]
        let state = euclideousRandomRolls[lane][tab.rawValue]
        guard state.isUndecided, let original = state.original else { return }
        let nowBeat = clock.playing ? clock.anchor + Date().timeIntervalSince(clock.anchorAt) * clock.tempo / 60.0 : clock.anchor
        let margin = euclideousRandomLandingMarginBeats(tempo: clock.tempo)
        let landingBeat = euclideousRandomQueuedLandingBeat(running: clock.playing, currentBeat: nowBeat, barBeats: clock.beatsPerBar, marginBeats: margin)
        var roll = EuclideousPendingRoll(tab: tab, landingBeat: landingBeat)
        switch tab {
        case .rhythm:
            roll.steps = original.steps; roll.pulses = original.pulses; roll.rotate = original.rotate
        case .riff:
            roll.riffDir = original.euclideousRiffDirResolved; roll.riffInvert = original.riffInvertResolved
            roll.riffAdvanceEvery = original.riffAdvanceEveryResolved; roll.riffAdvanceStep = original.riffAdvanceStepResolved
            roll.riffOnRest = original.riffOnRestResolved; roll.riffRotate = original.riffRotateResolved; roll.riffStride = original.riffStrideResolved
        case .notes:
            roll.notesLitOrder = original.litOrderResolved; roll.notesWhen = original.notesWhenResolved
            roll.notesChance = original.notesChanceResolved; roll.notesPlayAs = original.notesPlayAsResolved
        }
        var rolls = pendingRolls
        rolls[euclideousRandomPendingSlot(lane: lane, tab: tab)] = roll
        onSetPendingRolls(rolls)
        var newState = state
        newState.waiting = .back
        newState.tag = ""
        euclideousRandomRolls[lane][tab.rawValue] = newState
    }

    /// §5.3: KEEP — decided at once; the sound doesn't change, anything waiting on this tab is dropped.
    private func euclideousRandomKeep(lane: Int) {
        let tab = euclideousRandomTab[lane]
        var rolls = pendingRolls
        rolls[euclideousRandomPendingSlot(lane: lane, tab: tab)] = nil
        onSetPendingRolls(rolls)
        var state = euclideousRandomRolls[lane][tab.rawValue]
        state.decided = true   // `original`/`sessionBaseline` stay — §6.6 needs the former for a later roll, §7.2 needs the latter at finish
        state.waiting = nil
        state.decidedAt = Date()
        euclideousRandomRolls[lane][tab.rawValue] = state
        euclideousRandomKeepOrder.append((lane, tab))   // §7.2: "tabs kept with KEEP, in the order KEEP was pressed"
    }

    /// §5.6: touch-down on the picture — asks for the original, from the next beat. Only while the selected
    /// tab has an undecided roll; a decided tab offers no hold (the picture view gates the gesture on this
    /// via `state.isUndecided`, but this guards too in case a stray event slips through).
    private func euclideousRandomHoldBegan(lane: Int) {
        let tab = euclideousRandomTab[lane]
        let state = euclideousRandomRolls[lane][tab.rawValue]
        guard state.isUndecided, let original = state.original else { return }
        let nowBeat = clock.playing ? clock.anchor + Date().timeIntervalSince(clock.anchorAt) * clock.tempo / 60.0 : clock.anchor
        let margin = euclideousRandomLandingMarginBeats(tempo: clock.tempo)
        let startBeat = euclideousRandomQueuedHoldBeat(running: clock.playing, currentBeat: nowBeat, marginBeats: margin)
        var roll = EuclideousPendingRoll(tab: tab, landingBeat: startBeat)
        switch tab {
        case .rhythm:
            roll.steps = original.steps; roll.pulses = original.pulses; roll.rotate = original.rotate
        case .riff:
            roll.riffDir = original.euclideousRiffDirResolved; roll.riffInvert = original.riffInvertResolved
            roll.riffAdvanceEvery = original.riffAdvanceEveryResolved; roll.riffAdvanceStep = original.riffAdvanceStepResolved
            roll.riffOnRest = original.riffOnRestResolved; roll.riffRotate = original.riffRotateResolved; roll.riffStride = original.riffStrideResolved
        case .notes:
            roll.notesLitOrder = original.litOrderResolved; roll.notesWhen = original.notesWhenResolved
            roll.notesChance = original.notesChanceResolved; roll.notesPlayAs = original.notesPlayAsResolved
        }
        let slot = euclideousRandomPendingSlot(lane: lane, tab: tab)
        euclideousRandomHoldStartBeat[slot] = startBeat
        var overrides = holdOverrides
        overrides[slot] = roll
        onSetHoldOverrides(overrides)
        euclideousRandomHeldLane = lane
    }

    /// §5.6: release — asks for the current state again, from the next beat; if the hold's OWN start beat
    /// hadn't passed yet, cancels outright ("if the touch lifts before the beat, nothing switches").
    private func euclideousRandomHoldEnded(lane: Int) {
        guard euclideousRandomHeldLane == lane else { return }
        euclideousRandomHeldLane = nil
        let tab = euclideousRandomTab[lane]
        let slot = euclideousRandomPendingSlot(lane: lane, tab: tab)
        let startBeat = euclideousRandomHoldStartBeat.removeValue(forKey: slot)
        let nowBeat = clock.playing ? clock.anchor + Date().timeIntervalSince(clock.anchorAt) * clock.tempo / 60.0 : clock.anchor
        if let startBeat, nowBeat < startBeat {
            var overrides = holdOverrides
            overrides[slot] = nil
            onSetHoldOverrides(overrides)
            return
        }
        guard clock.playing, clock.tempo > 0 else {
            var overrides = holdOverrides
            overrides[slot] = nil
            onSetHoldOverrides(overrides)
            return
        }
        let margin = euclideousRandomLandingMarginBeats(tempo: clock.tempo)
        let endBeat = euclideousRandomQueuedHoldBeat(running: true, currentBeat: nowBeat, marginBeats: margin)
        let delaySeconds = max(0, (endBeat - nowBeat) * 60.0 / clock.tempo)
        // ONE-SHOT, main-thread-only (the same idiom this file's own PULSE settle-tick already uses) — not a
        // render-thread mechanism; the render thread has nothing to clear, it just stops being handed an
        // override at the beat the UI itself determined.
        DispatchQueue.main.asyncAfter(deadline: .now() + delaySeconds) { [self] in
            var overrides = holdOverrides
            overrides[slot] = nil
            onSetHoldOverrides(overrides)
        }
    }

    /// ONE reconciliation step, called from BOTH `.onChange(of: pendingRolls)` and `.onChange(of: lines)` —
    /// deliberately idempotent and order-independent (two separate onChange closures on different tracked
    /// values have no documented relative firing order within the same SwiftUI update, so this must give
    /// the same result no matter which one calls it, or calls it twice): it reads only the CURRENT prop
    /// values (always fresh for this render, regardless of which onChange triggered it) against the single
    /// pair of snapshots it alone owns and advances at the end, so a redundant second call in the same
    /// render is a safe no-op (old == new on both by then).
    ///
    /// Two jobs: (1) a roll landing — its slot transitioning non-nil → nil in `pendingRolls`, which AVC's
    /// resync loop does once it commits — clears `waiting`, bumps GOES (§6.6: on the landing, not the
    /// press), and decides a landed BACK; (2) §6.8 — if a tab's own fields changed in `lines` WITHOUT that
    /// landing mechanism (no slot was in flight for it before or after), something else wrote them (host
    /// automation, MIDI learn, …) — that tab becomes decided at once, dropping anything waiting on it.
    private func euclideousRandomReconcile() {
        let oldPending = euclideousRandomPrevPendingRolls
        let newPending = pendingRolls
        let oldLines = euclideousRandomPrevLines
        let newLines = lines

        var anyLanded = false
        var landedSlots: Set<Int> = []
        for lane in 0..<4 {
            for tab in EuclideousRandomTab.allCases {
                let slot = euclideousRandomPendingSlot(lane: lane, tab: tab)
                guard slot < oldPending.count, slot < newPending.count, oldPending[slot] != nil, newPending[slot] == nil else { continue }
                landedSlots.insert(slot)
                var state = euclideousRandomRolls[lane][tab.rawValue]
                switch state.waiting {
                case .back: state.decided = true; state.decidedAt = Date()
                case .throwing, .tweaking: state.goes += 1   // §6.6: GOES counts the landing, not the press
                case nil: break
                }
                state.waiting = nil
                euclideousRandomRolls[lane][tab.rawValue] = state
                anyLanded = true
            }
        }

        if oldLines.count == 4, newLines.count == 4 {
            for lane in 0..<4 where oldLines[lane] != newLines[lane] {
                for tab in EuclideousRandomTab.allCases {
                    let slot = euclideousRandomPendingSlot(lane: lane, tab: tab)
                    guard !landedSlots.contains(slot) else { continue }   // that field change IS the landing just processed above
                    var state = euclideousRandomRolls[lane][tab.rawValue]
                    guard state.isUndecided else { continue }
                    guard slot >= newPending.count || newPending[slot] == nil else { continue }   // something's queued for it right now — let it land normally
                    guard !euclideousRandomTabFieldsEqual(oldLines[lane], newLines[lane], tab: tab) else { continue }   // only THIS tab's own fields matter
                    if euclideousRandomHeldLane == lane { euclideousRandomHoldEnded(lane: lane) }
                    state.decided = true
                    state.decidedAt = Date()
                    state.waiting = nil
                    euclideousRandomRolls[lane][tab.rawValue] = state
                }
            }
        }

        euclideousRandomPrevPendingRolls = newPending
        euclideousRandomPrevLines = newLines
        // §7.2: a finish deferred on one or more waiting BACKs completes once they've all landed.
        if anyLanded, euclideousRandomAwaitingFinishSlots != nil { euclideousRandomCheckAwaitingFinish() }
    }

    /// UNDO-4: ↶ / ↷ / a preset / a replaced document happened. Random mode stays on, but everything it remembered — each tab's original, the session baselines, the KEEP order, a hold — described a document that is gone; the model
    /// already cancelled the queued rolls. Starting over means the next throw takes its baseline from what is there now, and finishing never pushes a step that would take a lane back to a state the user had undone.
    private func euclideousRandomHistoryMoved() {
        if let held = euclideousRandomHeldLane { euclideousRandomHoldEnded(lane: held) }
        euclideousRandomRolls = Array(repeating: Array(repeating: EuclideousRandomRollState(), count: 3), count: 4)
        euclideousRandomKeepOrder = []
        euclideousRandomAwaitingFinishSlots = nil
    }

    /// §7.2's own ordered kept-tab list — KEEP's press order, then every other touched tab (lane, then
    /// RHYTHM/RIFF/NOTES), each kept only if its final state still differs from the session baseline (a
    /// landed BACK records nothing). Reads live state, so it's safe to call either at finish time (for
    /// tabs with nothing still waiting) or later, once a deferred BACK has landed.
    private func euclideousRandomBuildFinishEntries() -> [EuclideousRandomUndoEntry] {
        var order = euclideousRandomKeepOrder
        for lane in 0..<4 {
            for tab in EuclideousRandomTab.allCases where euclideousRandomRolls[lane][tab.rawValue].sessionBaseline != nil {
                if !order.contains(where: { $0.lane == lane && $0.tab == tab }) { order.append((lane, tab)) }
            }
        }
        return order.compactMap { (lane, tab) -> EuclideousRandomUndoEntry? in
            guard let baseline = euclideousRandomRolls[lane][tab.rawValue].sessionBaseline else { return nil }
            guard !euclideousRandomTabFieldsEqual(baseline, lines[lane], tab: tab) else { return nil }   // a landed BACK: no net change
            return EuclideousRandomUndoEntry(lane: lane, tab: tab, original: baseline)
        }
    }

    /// §7.3: visual only — no state, no undo. One Date per changed lane; the card reads it to show the
    /// ring pulse + "KEPT · UNDO TO GO BACK" tag for two bars (4 s if not running), then it's inert.
    private func euclideousRandomMarkReturnHighlights(_ entries: [EuclideousRandomUndoEntry]) {
        let now = Date()
        for lane in Set(entries.map { $0.lane }) { euclideousRandomReturnHighlightStart[lane] = now }
    }

    private func euclideousRandomCheckAwaitingFinish() {
        guard let awaiting = euclideousRandomAwaitingFinishSlots else { return }
        let stillWaiting = awaiting.filter { pendingRolls[$0] != nil }
        guard stillWaiting.isEmpty else { euclideousRandomAwaitingFinishSlots = stillWaiting; return }
        euclideousRandomAwaitingFinishSlots = nil
        let entries = euclideousRandomBuildFinishEntries()
        euclideousRandomMarkReturnHighlights(entries)
        onRandomFinish(entries)
        euclideousRandomRolls = Array(repeating: Array(repeating: EuclideousRandomRollState(), count: 3), count: 4)
        euclideousRandomKeepOrder = []
    }

    /// §7.1: drop every still-waiting THROW/TWEAK; keep every waiting BACK (it lands on its own bar); end
    /// any hold. §7.2's undo recording hands off to AVC (only it owns `euclideousUndo`/`euclideousSnapshot`)
    /// — immediately if nothing's still waiting on a BACK, else deferred until every one has landed.
    private func euclideousRandomFinish() {
        if let held = euclideousRandomHeldLane { euclideousRandomHoldEnded(lane: held) }
        var rolls = pendingRolls
        var awaitingSlots: Set<Int> = []
        for lane in 0..<4 {
            for tab in EuclideousRandomTab.allCases {
                let slot = euclideousRandomPendingSlot(lane: lane, tab: tab)
                guard slot < rolls.count else { continue }
                if euclideousRandomRolls[lane][tab.rawValue].waiting == .back { awaitingSlots.insert(slot) } else { rolls[slot] = nil }
            }
        }
        onSetPendingRolls(rolls)
        euclideousRandomMode = false

        if awaitingSlots.isEmpty {
            let entries = euclideousRandomBuildFinishEntries()
            euclideousRandomMarkReturnHighlights(entries)
            onRandomFinish(entries)
            euclideousRandomRolls = Array(repeating: Array(repeating: EuclideousRandomRollState(), count: 3), count: 4)
            euclideousRandomKeepOrder = []
        } else {
            // Deferred: keep the bookkeeping alive (sessionBaseline etc.) until every waiting BACK lands.
            euclideousRandomAwaitingFinishSlots = awaitingSlots
        }
    }
    // headerResetChip/resetSpanPopupOpen/resetSpanPopupCard RETIRED (2026-10-14 sequencer-panel ferry §3:
    // "RESET becomes per-lane... replacing the old machine-wide header RESET control") — the struct's own
    // `resetSpanBars`/`onSetResetSpanBars` properties stay in place, unreachable from any new UI, matching
    // how `euclideousReceiver` was handled when ITS control was dropped (decode-safety + the real migration
    // SOURCE `EuclidLine.resetStepsResolved` reads, per Models.swift's own doc comment there).
    @State private var resetPopupLane: Int? = nil
    @State private var resetChipFrames: [Int: CGRect] = [:]
    // FOUR RIFFS (restored 2026-10-18): a long press on a riff tab opens COPY/PASTE/CLEAR for that tab;
    // `riffClipboard` is the one-slot clipboard it shares across all four tabs.
    @State private var riffTabMenuLane: Int? = nil
    /// STACK GRID ferry (2026-11-08): which of the riff panel's two views shows — RIFF by default, never saved, never an undo step.
    @State private var riffPanelTab: EuclideousRiffPanelTab = .opening
    /// COMPACT LAYOUT (2026-11-26) §2.3/§3: which lane's card the Compact layout shows (chip-selected), and whether the Compact
    /// right column shows the RIFF/STACK grid (true) or an emitter tab (false). Both ephemeral — never saved, never an undo step;
    /// they survive a FULL↔COMPACT class switch (§1.4). The grid sub-tab lives on `riffPanelTab`, the emitter on `sequencerTab`.
    @State private var compactLane: Int = 0
    @State private var compactRightGrid: Bool = true
    #if DEBUG
    /// Compact is a DEV-only toggle (OFF · AUTO · ALWAYS), default OFF — the settings-sheet COMPACT row writes this key.
    @AppStorage("fourfold.compactMode") private var compactModeRaw = "off"
    private var euclideousCompactMode: EuclideousCompactMode { EuclideousCompactMode(storage: compactModeRaw) }
    #else
    private var euclideousCompactMode: EuclideousCompactMode { .off }   // Compact is never shown in release — always FULL
    #endif
    @State private var polyDrag: EuclideousPolyDrag? = nil      // POLY RIFF: the touch shaping a note right now
    @State private var polyDragLastCol: Int = -1
    @GestureState private var polyTouching = false   // true while a finger is down on the POLY grid; it resets on a CANCELLED touch too (`onEnded` does not fire then) — see `polyGridGesture`
    @State private var riffClipboard: EuclideousRiff? = nil
    // FOURFOLD SETTINGS (2026-10-15 ferry): `settingsTab` is explicitly NOT saved ("the sheet reopens on the
    // tab it was left on, in memory, MIDI IN the first time," §2.6) — plain ephemeral @State, same convention
    // as `laneTab` above.
    @State private var settingsOpen = false
    @State private var settingsTab = 0
    // HOCKET (2026-10-27): the pop-up's open state and which rule tab it shows — neither is saved; it opens on R1 (§2.4).
    @State private var hocketPopupOpen = false
    @State private var hocketShowing = 0
    // SWING (2026-10-17): the global, scene-wide SWING control (AUParameter 1 — shared with the rest of the
    // 8×8 grid, not Euclideous-specific data) gets its own anchored popover off a third UTILITIES icon, the
    // same "one overlay at a time" family as `settingsOpen`/`keyPopupOpen`/`chordsPopupOpen` below.
    // RESTART CHAINS (ferry 2026-10-19 §1.6): "Which is open is UI state: not saved, not undoable" — exactly
    // one of the STEPS picker (§3) and the restart editor (§6.2) open at a time, per lane; opening either
    // closes the other on that SAME lane (both close on a tab switch too, handled where `laneTab` is set).
    @State private var stepsPickerLane: Int? = nil
    // EUCLID FROM amendment §2.3: while a write-through edit is happening, light the ROOT's card and the edited FOLLOWER's
    // card. Ephemeral UI state (never saved / undone). Set on each write-through edit, faded 0.3 s after the last one.
    @State private var euclidPulse: EuclidEditPulse? = nil
    @State private var euclidPulseGen: Int = 0
    @State private var restartEditorLane: Int? = nil
    // AMEND 1 §3.2: which count chip (a lane card's or the ALL row's) has its value strip open — ONE per tab, ephemeral (never saved / undone; closed on a tab change and on any unit/source/+ edit).
    @State private var resetsStripOpen: EuclideousResetsStripTarget? = nil
    private func toggleResetsStrip(lane: Int, rhythm: Bool, slot: Int) {
        let t = EuclideousResetsStripTarget.lane(lane: lane, rhythm: rhythm, slot: slot)
        resetsStripOpen = (resetsStripOpen == t) ? nil : t   // §3.2: re-tapping the open chip closes it; tapping another opens it (closing the first)
    }
    private var resetsAllOpenSlot: Int? { if case let .all(s) = resetsStripOpen { return s }; return nil }
    private func toggleResetsAllStrip(slot: Int) { let t = EuclideousResetsStripTarget.all(slot: slot); resetsStripOpen = (resetsStripOpen == t) ? nil : t }
    @State private var riffSourcePickerLane: Int? = nil   // RIFF SOURCE ferry (§6): the lane whose riff-source picker is open (one at a time, §6.10). Ephemeral, never saved.
    private func closeOtherRiffPickerOverlays(except idx: Int) { stepsPickerLane = nil; restartEditorLane = nil; notesPickerOpen.removeAll() }   // §6.1: the picker replaces the tile/walk/MOVE area; close the other card overlays
    @State private var restartEditorOpenedFromRhythm = true   // RESTART UNITS: which tile opened the editor (VoiceOver focus goes to its section, and back to the tile on close)
    @AccessibilityFocusState private var restartFocus: EuclideousRestartFocus?
    // FOUR RIFFS — the tab row's own long-press COPY/PASTE/CLEAR menu (2026-10-14 ferry §7). No precedent
    // for a long-press CONTEXT MENU anywhere in this codebase (grepped first) — built as a 5th instance of
    // the scrim+centred-card family this page already uses 4 times (RESET/MASK MODE/CHORDS/KEY), not an
    // anchored popover like the per-lane RESET above, matching the plan's own "small 3-row scrim+card
    // popup" reading, not the anchored one.
    @State private var keyPopupOpen = false
    // ONE GLOBAL RIFF/NOTE SOURCE (Paul 2026-10-12, second same-day ferry): the KEY tab's own captured
    // on-screen frame (via EuclideousRiffTabFramePreferenceKey above), letting the picker open as a
    // popover anchored near the tab instead of centre-screen — nil until the tab has rendered at least
    // once, in which case the popup falls back to centre (handled at the render site).
    @State private var riffKeyTabFrame: CGRect? = nil
    @State private var chordsPopupOpen = false
    @State private var harmonyOpen = false                  // INPUTS + HARMONY ferry (2026-11-06): the HARMONY page over the lane cards (UI state, 1.6; one overlay at a time)
    @State private var headerLampAt: Double? = nil          // HEADER STATUS ferry (2026-11-15) §1.2b: the wall-clock time the MIDI-IN note-on counter last grew, so the lamp catches short notes
    @State private var harmonyRows: EuclideousHarmonyRows = .chords    // …which rows both grids show (opens on CHORDS)
    @State private var harmonyPopover: EuclideousHarmonyPopover = .none // …which popover is open (none on opening)
    @State private var octaveDragLanes: Set<Int> = []                  // NOTES-tab octave slider (2026-10-29): lanes with a drag in progress, so a drag is ONE undo burst
    @State private var riffOctaveDragLanes: Set<Int> = []              // RIFF-tab octave slider (2026-10-29): the same, for the riff part's own octave control
    @State private var pickEditorOctave: Int = 4                       // 1.6 / 5.11 the PICK editor's shown octave NUMBER (C4-convention, range 1…7 = C whose MIDI is 24…96); 4 = middle C (MIDI 60). UI state, not saved; set on open.
    // riffDirPopupLane RETIRED 2026-10-10 alongside the RIFF tab — direction selection lives inline in the
    // melody pop-up's WALK section now, no separate nested popup needed.
    // MASK MODE POPUP (Paul 2026-10-10, "Euclid mask, modes and settings" ferry §4): "tapping opens a picker
    // of the 11 modes, grouped" — same scrim+centred-card shape as `ratePopupCard`. nil = no popup open.
    @State private var maskModePopupLane: Int? = nil
    // LISTEN PARTNER POPUP (ferry 2026-10-14 §4): "tap opens a picker with the other three lane colours" —
    // same scrim+centred-card shape as `maskModePopupCard`. nil = no popup open; otherwise which lane's
    // which row is choosing a partner.
    // LISTEN REBUILT (2026-10-23): `listenPartnerPopup` deleted — no popup in the new design.
    // WALK TAGS WITH THREADS (ferry 2026-10-15) REPLACE the riff grid's retained `riffMarker` state and its 20Hz
    // refresh timer ENTIRELY. That state was the "arrows move late" prerequisite: a tag position derived through a
    // timer-sampled, retained copy of `riffPositions` can trail the RIFF-tab thumbnail, which reads
    // `riffPositions` straight off the view in the same render. A tag now has no state of its own — every frame
    // it is re-derived from the polled step (the thumbnail's own value) and the live beat (see
    // `euclideousWalkTagPlan`, Derivations.swift), so the two cannot disagree on a display tick and nothing is
    // debounced. `walkTagLog` only exists for the DEBUG device log.
    #if DEBUG
    @State private var walkTagLog = EuclideousWalkTagLog()
    #endif
    // DRAGGABLE RIFF GRID (Paul 2026-10-13, "make the grid draggable"): the matrix used to own one
    // `.onTapGesture` PER CELL — fine for a single tap, but a drag starting on one cell never reaches its
    // neighbours (a tap gesture doesn't track movement at all), so painting a shape across several columns
    // in one continuous stroke was impossible. Fixed the same way `sliderLane`'s own "drag to draw" lane
    // already fixed the identical bug (its own comment: "each bar owned its own gesture, so the first bar
    // touched captured the whole drag and the rest never responded") — ONE gesture over the WHOLE matrix,
    // hit-tested from the finger's (x,y) every `.onChanged` tick. `riffDragLastCell` is this gesture's own
    // "have I already written this exact cell" memory, nil between gestures: the FIRST cell a touch lands
    // on reuses the pre-existing TOGGLE behaviour (tap the already-set rank → clears to rest, preserving
    // every prior single-tap test/behaviour byte-for-byte); every DIFFERENT cell the finger crosses after
    // that is a plain PAINT (always sets, never toggles) — the natural way to draw a melodic shape across
    // the 8 columns without each new column accidentally re-clearing whatever the finger started on.
    @State private var riffDragLastCell: (col: Int, row: Int)? = nil
    // RIFF-CELL WIPES / RESET PROGRESS (Paul 2026-10-10 ferry "riff-cell wipes, reset progress on lane
    // cards" §5) — the first use of Reduce Motion anywhere in this codebase (grepped, zero prior
    // precedent). When on: the riff-cell wipe collapses to a single 150ms flash (no directional sweep, no
    // two-phase split); the lane-card progress FILL is hidden entirely (the fill's own TimelineView simply
    // never draws it); the header "IN n" countdown is UNAFFECTED — §5 explicitly says it "still shows."
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.fourfoldViewAppeared) private var viewAppeared   // UI-CPU fix (2026-11-20): false while the plugin UI is off screen → `pulseLive` false → every TimelineView(.animation) pauses (the render thread keeps playing)

    private let laneAccents: [Color] = [
        Color(red: 0.95, green: 0.35, blue: 0.35), Color(red: 0.35, green: 0.75, blue: 0.95),
        Color(red: 0.95, green: 0.75, blue: 0.25), Color(red: 0.55, green: 0.85, blue: 0.45),
    ]
    private let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    /// ANSWER 6.6: the lane whose own strikes lane `idx` EMITS right now — its WITH lane while it is in phase B with TRADE on, else itself. (The lane strip shows that lane's plan; the arrows in the riff panel keep showing each lane's own walk.)
    private func tradedWithLane(_ idx: Int) -> Int {
        guard idx >= 0, idx < lines.count, idx < answerPhases.count, answerPhases[idx], lines[idx].answerTradeOnResolved else { return idx }
        let w = lines[idx].answerTradeWithResolved(ownLane: idx)
        return w < lines.count ? w : idx
    }
    /// ANSWER (6.6): the lanes as they PLAY right now — a cycling row acts as off in phase B, so every display that asks "is this lane borrowing its rhythm / shadowing another lane's notes?" reads the lane in the phase it is in. Equal to `lines`
    /// whenever no lane is in phase B; the page reads the phase from the status feed (it changes once a unit, not per frame).
    private var phaseLines: [EuclidLine] {
        guard answerPhases.contains(true) else { return lines }
        return lines.enumerated().map { i, l in i < answerPhases.count && answerPhases[i] ? euclideousAnswerEffectiveLine(l, phase: .b) : l }
    }

    // ================================================================================================
    // THE LAYOUT SYSTEM (Paul 2026-10-09, ferry: "rebuild the layout on the system below; don't patch
    // individual views"). ONE spacing scale, ONE type scale, used everywhere on this page — every size
    // elsewhere in this file should trace back to one of the constants declared here, not a new ad-hoc
    // number. This REPLACES the previous "protected floor" / per-view responsive-scale approach entirely.
    // ================================================================================================

    // --- SPACING SCALE (ferry §3): exactly these three values, nothing else. ---
    private let sp4: CGFloat = 4     // gap between elements INSIDE a card: pads, segmented buttons, rows
    private let sp8: CGFloat = 8     // gap between lane cards; padding inside every card/panel, all 4 sides
    private let sp16: CGFloat = 16   // page margins; gap between header / lane grid / riff panel


    /// Edits ONE line by index — the shared mutation path every per-lane control below goes through.
    private func edit(_ idx: Int, _ mutate: @escaping (inout EuclidLine) -> Void) {
        onEdit { lines in guard idx >= 0, idx < lines.count else { return }; mutate(&lines[idx]) }
    }
    /// `edit`, but with the MIX pad's explicit per-touch undo checkpoint (`newStep`).
    private func editStep(_ idx: Int, _ newStep: Bool, _ mutate: @escaping (inout EuclidLine) -> Void) {
        onEditStep(newStep) { lines in guard idx >= 0, idx < lines.count else { return }; mutate(&lines[idx]) }
    }
    /// EUCLID FROM (Paul 2026-11-24): an OCTAVE edit on a FOLLOWING lane ALSO sets the lane it follows ("changing octaves on the
    /// follower also controls the followed lane"). Applies the mutation to BOTH this lane and its FROM root (one undo step), so the
    /// follower keeps a live OCT control (no snap-back) and the source tracks it. Non-following ⇒ root == idx ⇒ a single write.
    private func editOctave(_ idx: Int, _ newStep: Bool, _ mutate: @escaping (inout EuclidLine) -> Void) {
        let root = euclideousEuclidRoot(lines, idx).root
        onEditStep(newStep) { lines in
            guard idx >= 0, idx < lines.count else { return }
            mutate(&lines[idx])
            if root != idx, root >= 0, root < lines.count { mutate(&lines[root]) }
        }
    }
    private func editOctave(_ idx: Int, _ mutate: @escaping (inout EuclidLine) -> Void) {
        let root = euclideousEuclidRoot(lines, idx).root
        onEdit { lines in
            guard idx >= 0, idx < lines.count else { return }
            mutate(&lines[idx])
            if root != idx, root >= 0, root < lines.count { mutate(&lines[root]) }
        }
    }
    /// Edits ONE line's MASK by index — mirrors `edit` above, materializing a fresh `EuclidLineMask` the
    /// first time a lane's mask is ever touched (its own plain struct default, matching every other
    /// additive-Optional nested-struct precedent in this codebase, e.g. `Cell.chop`).
    private func editMask(_ idx: Int, _ mutate: @escaping (inout EuclidLineMask) -> Void) {
        edit(idx) { line in var m = line.mask ?? EuclidLineMask(); mutate(&m); line.mask = m }
    }
    // RESET MELODY RETIRED along with the melody pop-up it lived at the bottom of (Paul 2026-10-13 ferry,
    // "MELODY tab on the lane cards") — the ferry names no replacement slot for it anywhere in the new
    // tab layout, so it's treated as retired, not relocated (a disclosed interpretation, not a silent drop).

    var body: some View {
        GeometryReader { geo in
            // COMPACT LAYOUT §1 (2026-11-26): pick the size class first, then scale to the right reference. FULL / portrait use the
            // orientation reference (unchanged); COMPACT (landscape, below the full design minimum) uses `compactRef`.
            let compact = euclideousSizeClass(size: geo.size, compactMode: euclideousCompactMode) == .compact
            let fit = euclideousScaleToFit(geo.size, ref: compact ? EuclideousScaleToFit.compactRef : nil)   // GRACEFUL SCALE-TO-FIT: lay out at the reference when small, scale the whole page down
            let box = fit.renderSize
            // ORIENTATION (Paul 2026-10-08, ferry §3): recomputed from the view's OWN live bounds every time
            // SwiftUI re-lays-out (host rotation, AUM windowed ↔ full-screen, split-view resize, …) — never a
            // cached/fixed assumption. Landscape = strictly wider than tall (`euclideousPageLayout` owns the chooser).
            ZStack(alignment: .topLeading) {
                Color(red: 0.05, green: 0.055, blue: 0.07).ignoresSafeArea()
                    // PULSE §9.1: when the page stops playing, bump a tick once the 1.5 s settle window is over so the strike views re-evaluate and pause (they idle from then on)
                    .onChange(of: clock.playing) { playing in
                        if !playing { DispatchQueue.main.asyncAfter(deadline: .now() + euclideousPulseMaxAge + 0.1) { pulseSettleTick &+= 1 } }
                    }
                    // RANDOM MODE ferry: detect a roll's landing (its slot going non-nil → nil) to clear
                    // `waiting` and, for a landed BACK, decide the tab (§6.6/§5.2); and §6.8, an external
                    // write deciding an undecided tab. Both triggers share ONE idempotent reconciliation
                    // function — see its own doc comment for why.
                    .onChange(of: historyEpoch) { _ in euclideousRandomHistoryMoved() }
                    .onChange(of: pendingRolls) { _ in euclideousRandomReconcile() }
                    .onChange(of: lines) { _ in euclideousRandomReconcile() }
                    // §1.4: the view closing (or the host tearing it down) ends random mode as if finished,
                    // keeping whatever's currently playing — the same path the dice-off tap uses.
                    .onDisappear { if euclideousRandomMode { euclideousRandomFinish() } }
                if compact { compactBody(box) } else { pageBody(box) }
                // THE RATE POP-UP is RETIRED (ratified PATTERN-tab-layout ferry, 2026-10-12) — RATE now
                // lives directly in the tab as a division×feel grid, no overlay card needed.
                // MASK MODE POP-UP (Paul 2026-10-10 ferry §4) — same scrim+centred-card shape popups
                // elsewhere on this page already use.
                if let lane = maskModePopupLane {
                    Color.black.opacity(0.55).ignoresSafeArea()
                        .onTapGesture { maskModePopupLane = nil }
                        .zIndex(3)
                    maskModePopupCard(lane).position(x: box.width / 2, y: box.height / 2).zIndex(4)
                }
                // LISTEN REBUILT (2026-10-23): the old partner pop-up is gone — §2.1's FOLLOW row picks the
                // one shared source inline (chips), no anchored popup needed.
                // THE MELODY POP-UP IS RETIRED ENTIRE (Paul 2026-10-13 ferry, "MELODY tab on the lane cards"):
                // every setting it held (note choice, octave, all riff settings) now lives in the RIFF and
                // NOTES tabs on each lane's own card (`tabContent`'s `.riff`/`.notes` cases, RIFF/NOTES SPLIT
                // ferry) — there is no floating popup left to anchor. `melodyPopupLane`/`melodyStripFrames`/
                // `EuclideousStripFramePreferenceKey`/`euclideousMelodyAnchor`/`melodyPopupCard`/
                // `melodyPointer` are all deleted, not left dead — confirmed by grep before removing, zero
                // remaining readers.
                // RESET SPAN + KEY POPUPS (Paul 2026-10-07) — the SAME scrim+card shape, reused rather than
                // reinvented, for the two new global pickers.
                if let lane = resetPopupLane {
                    // ANCHORED, not centred (ferry §3: "anchored near the tapped reset box") — same
                    // non-dimming full-screen tap-catcher idiom as the KEY popup just above.
                    Color.clear.contentShape(Rectangle()).onTapGesture { resetPopupLane = nil }
                        .frame(width: box.width, height: box.height)
                        .zIndex(3)
                    let frame = resetChipFrames[lane]
                    let anchorX = frame.map { max(110, $0.midX) } ?? box.width / 2
                    let anchorY = frame.map { $0.maxY + 70 } ?? box.height / 2
                    resetPopupCard(lane).position(x: min(anchorX, box.width - 110), y: min(max(90, anchorY), box.height - 90)).zIndex(4)
                }
                // FOUR RIFFS (restored 2026-10-18): long-press a riff tab opens COPY/PASTE/CLEAR, same
                // dimming scrim+centred-card shape as the old riff-tab menu it's restoring.
                if let lane = riffTabMenuLane {
                    Color.black.opacity(0.55).ignoresSafeArea()
                        .onTapGesture { riffTabMenuLane = nil }
                        .zIndex(3)
                    riffTabMenuCard(lane).position(x: box.width / 2, y: box.height / 2).zIndex(4)
                }
                // THE XY PAD VALUE BUBBLE is RETIRED along with the pads themselves (usability ferry,
                // 2026-10-12) — each of the six new sliders shows its own value permanently, in place, so
                // there's no floating readout left to anchor anywhere.
                // FOURFOLD SETTINGS (2026-10-15 ferry §2): "a plain overlay on the page, the way CogPage and
                // the key pop-up are: the engine never stops" — rendered at the SAME nesting level as the key
                // pop-up above (NOT CogPage's own AudioUnitViewController-level overlay — the gear lives
                // inside this page). `headerH`/`containerW` recomputed via the SAME `pageGeometry` call the
                // two layout functions already use (one formula, not a parallel derivation).
                // SWING POPOVER REMOVED (HEADER v2 §6.4, 2026-11-19).
                if settingsOpen {
                    let pg = pageGeometry(box)
                    let containerW = pg.containerW, hdr = pg.hdr
                    EuclideousSettingsSheet(
                        tab: $settingsTab, containerW: containerW, containerH: box.height,
                        headerBottomY: HM.topMargin + hdr.height,
                        onCloseSheet: { settingsOpen = false },
                        midiInMask: midiInChannelMask, onSetMidiInMask: onSetMidiInChannelMask,
                        ignoreAllNotesOff: ignoreAllNotesOff, onSetIgnoreAllNotesOff: onSetIgnoreAllNotesOff,
                        busChannels: busChannels, allOutputName: allOutputName, onSetBusChannel: onSetBusChannel,
                        onAllNotesOff: onAllNotesOff,
                        hostStopBehavior: hostStopBehavior, onSetHostStopBehavior: onSetHostStopBehavior, showsHostStopBehavior: showsHostStopBehavior,
                        sameNoteGuard: sameNoteGuard, onSetSameNoteGuard: onSetSameNoteGuard,
                        pulseLevel: pulseLevel, onSetPulseLevel: onSetPulseLevel,
                        clashPolicy: clashPolicy, onSetClashPolicy: onSetClashPolicy,
                        fxCounts: fxCounts, onSetFxCounts: onSetFxCounts,
                        canonEntry: canonEntry, onSetCanonEntry: onSetCanonEntry
                    )
                    .padding(.horizontal, sp16)
                    .zIndex(5)
                }
                // HOCKET RETIRED (2026-11-17, Paul: "I now achieve the same thing with ALT"): the pop-up is no longer mounted (there is no button to open it; `hocketPopupOpen` can never be true). `HocketPopup` stays compiled, unmounted.
                // PLAY AS SEQUENCE (2026-11-08) §3: the 13-mode pop-up, opened by a chip. The scrim closes it; choosing a tile sets the chip's mode and closes.
                if let t = playAsPopup {
                    Color.black.opacity(0.55).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { playAsPopup = nil }.zIndex(4)
                    playAsPopupCard(t, box: box).zIndex(5)
                }
                // PLAY AS ROWS amend 1 (2026-11-13) §A3: the REPEAT pop-up — card-body scoped over the tapped lane, no dark scrim (nothing under it moves); a tap outside closes it.
                if let lane = notesRepeatPopup {
                    Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture { notesRepeatPopup = nil }.zIndex(4)
                    notesRepeatPopupCard(lane, page: pageGeometry(box).page).zIndex(5)
                }
                // PLAY AS ROWS (2026-11-11 / amend 1 §A5): the ORDER/VOICES/SPREAD pop-up, now card-body scoped (no dark scrim; a tap outside closes it).
                if let t = notesChainPopup {
                    Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture { notesChainPopup = nil }.zIndex(4)
                    notesChainPopupCard(t, page: pageGeometry(box).page).zIndex(5)
                }
                // §A5.4: the separate SHIFT pop-up is no longer opened from anywhere (folded into the ORDER pop-up). The mount stays compiled (§0.2 hide-don't-delete) — `notesShiftPopup` is never set.
                if let lane = notesShiftPopup {
                    Color.black.opacity(0.55).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { notesShiftPopup = nil }.zIndex(4)
                    notesShiftPopupCard(lane, box: box).zIndex(5)
                }
            }
            .coordinateSpace(name: "euclideousXY")
            .frame(width: box.width, height: box.height, alignment: .topLeading)
            .scaleEffect(fit.scale, anchor: .topLeading)   // GRACEFUL SCALE-TO-FIT: interactive (scaleEffect carries hit testing), no overlay message
            .offset(x: fit.origin.x, y: fit.origin.y)
            // LANE STRIP CLARITY §1.1: keep the fit scale in state so the strip's SLIM decision reads on-screen width.
            .onAppear { if pageFitScale != fit.scale { pageFitScale = fit.scale } }
            .onChange(of: geo.size) { sz in let c = euclideousSizeClass(size: sz, compactMode: euclideousCompactMode) == .compact; let s = euclideousScaleToFit(sz, ref: c ? EuclideousScaleToFit.compactRef : nil).scale; if pageFitScale != s { pageFitScale = s } }
            #if DEBUG
            .onAppear {
                let pg = euclideousPageLayout(size: geo.size, bottomInset: pageBottomInset)
                print("EUCLIDEOUS page size \(geo.size) bottomInset \(pageBottomInset) geo.safeAreaInsets \(geo.safeAreaInsets) → box \(pg.box) floors \(pg.floors)")
            }
            .onChange(of: geo.size) { sz in
                let pg = euclideousPageLayout(size: sz, bottomInset: pageBottomInset)
                print("EUCLIDEOUS page size \(sz) bottomInset \(pageBottomInset) geo.safeAreaInsets \(geo.safeAreaInsets) → box \(pg.box) floors \(pg.floors)")
            }
            #endif
            .onPreferenceChange(EuclideousRiffTabFramePreferenceKey.self) { if let f = $0 { riffKeyTabFrame = f } }
            .onPreferenceChange(EuclideousResetChipFramePreferenceKey.self) { resetChipFrames = $0 }
        }
        #if DEBUG
        .onChange(of: wipeEvents) { evs in logWalkTagHits(evs) }
        #endif
    }
    // (riffMarkerPointsRight / updateRiffMarkers REMOVED — superseded by the stateless walk-tag plan; see the
    // 2026-10-15 note on the old `riffMarker` state above.)

    // (The riff panel's height pair now lives in Derivations.swift — `euclideousRiffPanelHeight` / `euclideousRiffRowH`, PAGE LAYOUT ferry 2026-10-19.
    // The looper's 40pt loop row it used to budget was never built; the tab row it really draws is 29.)

    // --- LANE CARD'S OWN FIXED-HEIGHT ROWS — hoisted to struct level (not re-declared inside `laneCard`),
    // read by `laneCard` itself for its internal row math. ---
    // EXACT DIMENSIONS (2026-10-13, "lane card, exact dimensions" ferry — device-mocked, measured from the
    // real mockup): the card frame is 346×306 at reference size; an outer 10pt inset (a 2pt border, visible
    // only when selected, PLUS 8pt padding — modelled as one flat `cardInset` padding since a cosmetic
    // overlay stroke doesn't itself consume layout space in SwiftUI, and toggling selection must never shift
    // where the content sits) puts the content at 326×286. Three rows — step row (44) · tab row (28) · tab
    // content (202) — separated by two 6pt gaps: 44+6+28+6+202 = 286, matching exactly.
    private let cardInset: CGFloat = EuclideousLaneCardMetrics.inset   // PAGE LAYOUT ferry: the four lane-card rows live in Derivations.swift now,
    private let cardBodyGap: CGFloat = EuclideousLaneCardMetrics.bodyGap // so the page's floor list and the card draw from the same numbers
    private let cometRowH: CGFloat = EuclideousLaneCardMetrics.cometRowH

    // MARK: - THE PAGE (PAGE LAYOUT ferry, ratified 2026-10-19: "six equal boxes in both orientations, portrait fits the view, MIX fills in portrait")
    //
    // ONE arrangement for both orientations, entirely from `euclideousPageLayout` (Derivations.swift): the view's own size in, six boxes of ONE size out —
    // the four lane cards, the riff panel and the MIX | LANES | FX panel — landscape three columns by two rows, portrait two by three. SUPERSEDES the
    // landscape 36% column split and portrait's content-derived heights (the riff panel's 248 target and the lane cards' fixed-overhead floor): nothing
    // measured from content changes a box's size any more, and every panel lays itself out in its box with its own existing formulas. No ScrollView, nothing
    // clipped, no minimumScaleFactor: a box under some panel's floor is drawn at the formula's values and listed in `page.floors` (device/size reporting).
    //
    // Why `pageGeometry` exists: the body, the swing popover and the settings sheet all need the header's layout, which needs the page's riff-panel x and
    // lane-gutter x — so there is exactly ONE derivation of (container width, header layout, page layout), here.
    /// HEADER STATUS ferry (2026-11-15) §5: the stable in-use counts the ladder reserves for (change only on an edit, never while playing).
    private var headerStatusCounts: (tokenCount: Int, lampShown: Bool, readoutShown: Bool) {
        let n = min(4, lines.count)
        var g1 = false, g2 = false, midi = false, root = false
        for l in 0..<n {
            let line = lines[l]
            if line.poolChordsOn { if line.poolChordGrid == 0 { g1 = true } else { g2 = true } }
            if line.poolSrcMaskResolved & 1 != 0 {
                midi = true
                if euclideousLaneMidiMode(line.midiMode, planMode: sourcePlan.midiModeR) == .root { root = true }
            }
        }
        return ((g1 ? 1 : 0) + (g2 ? 1 : 0), midi, midi && root)
    }
    private var headerButtonLayoutWidth: CGFloat {
        let c = headerStatusCounts
        return euclideousHeaderLayoutButtonWidth(tokenCount: c.tokenCount, lampShown: c.lampShown, readoutShown: c.readoutShown, step: 0)
    }
    /// RESETS V3 §4.1: while RESETS is the selected tab, the page reserves a 46 pt ALL row below the strip (the cards shrink to fit).
    private var resetsAllRow: CGFloat { pageTab == .resets ? 46 : 0 }
    private func pageGeometry(_ size: CGSize) -> (containerW: CGFloat, hdr: EuclideousHeaderLayout, page: EuclideousPageLayout) {
        let containerW = size.width - sp16 * 2
        let page = euclideousPageLayout(size: size, bottomInset: pageBottomInset, allRow: resetsAllRow)
        let hdr = euclideousHeaderLayout(containerW: containerW, isLandscape: page.isLandscape, riffLeadingX: page.riffLeadingX, buttonWidth: headerButtonLayoutWidth)
        return (containerW, hdr, page)
    }
    private func pageBody(_ size: CGSize) -> some View {
        let g = pageGeometry(size)
        let page = g.page, box = page.box, laneBox = page.laneBox
        return ZStack(alignment: .topLeading) {
            EuclideousStackBreak { AnyView(fourfoldHeader(g.hdr, containerW: g.containerW)) }
                .offset(x: sp16, y: HM.topMargin)
            // TAB STRIP (2026-10-29): the lane area's one tab strip sits right after the header in the tree (VoiceOver reads header → strip → …) and below `modeFinishLayer`, so lock mode's full-page tap catcher swallows a touch on it.
            EuclideousStackBreak { AnyView(laneViewStrip(width: page.strip.width)) }
                .offset(x: page.strip.minX, y: page.strip.minY)
            // The overlays go on BEFORE the `.offset` (a SwiftUI `.offset` moves only the drawing: an overlay added after it is laid out at the UN-offset position — the "RANDOM" badge and its border
            // appeared at the page's top-left, over the header, instead of on the riff grid; the lock dim had the same fault).
            EuclideousStackBreak { AnyView(riffGridView(box: box)) }
                .frame(width: box.width, height: box.height)
                .overlay(euclideousRandomPanelDim(cornerRadius: 12))
                .overlay(euclideousRandomRiffGridOverlay(cornerRadius: 12))
                // GRID CHANCE (Paul 2026-11-27): the % toggle + editor ride the GRID's OWN frame as an overlay — exactly like the scrub ribbon and the riff arrows — so they share its padded geometry and can never drift from the cells (the earlier page-level mount sat a few points down+right of the grid). Added BEFORE `.offset` (see the offset-moves-only-drawing note above). Raised above the page-level close-catcher (z7) while open so its controls stay tappable; the catcher still closes a tap OUTSIDE the panel.
                .overlay(alignment: .topLeading) { gridChanceOverlay(box: box) }
                .allowsHitTesting(!euclideousLockMode)
                .offset(x: page.riff.minX, y: page.riff.minY)
                .zIndex((riffChanceOpen || stackChanceOpen) ? 8 : 0)
            EuclideousStackBreak { AnyView(sequencerPanel(maxWidth: box.width, maxHeight: box.height, fxAvailable: true, portrait: !page.isLandscape)) }   // FX in portrait too: its columns match the riff grid's (same width)
                .overlay(euclideousRandomPanelDim(cornerRadius: 12))
                .allowsHitTesting(!euclideousLockMode)
                .offset(x: page.seq.minX, y: page.seq.minY)
            // LANE LOCK §1.3: a tap ANYWHERE outside the four lane cards (header incl. the padlock, margins,
            // gutters, the dimmed panels above) finishes lock mode — sits above the header/panels but below
            // the lane cards in z-order, so a card's own controls still get first claim on their own area.
            // Random mode no longer finishes this way (lane-box buttons ferry, 2026-10-22).
            modeFinishLayer(size)
            // RIFF SOURCE §6.9: while the picker is open, a tap ANYWHERE outside it closes it with no change. Sits below the lane cards in z-order (so the picker's own rows inside the card get first claim), above everything else.
            if riffSourcePickerLane != nil {
                Color.clear.contentShape(Rectangle()).frame(width: size.width, height: size.height)
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.12)) { riffSourcePickerLane = nil } }
                    .accessibilityHidden(true)
            }
            // AnyView on each laneCard call (2026-10-13 crash fix, see the comment inside laneCard itself): the device crash named the frames "closure #1
            // in closure #1 in landscapeLayout/portraitLayout" resolving 4 laneCard copies' combined type — erasing here keeps each one independently resolvable.
            // MIX ROWS (2026-11-03): while the page tab is MIX the lane area (the cards' 2 × 2 box) holds the MIX panel instead of the four cards; random mode and lock mode show the cards with their own faces (as for any tab) and finishing
            // either returns to the panel at once.
            if mixPanelShows {
                EuclideousStackBreak { AnyView(mixPanel(size: page.lanes[0].union(page.lanes[3]).size)) }.offset(x: page.lanes[0].minX, y: page.lanes[0].minY)
            } else {
                EuclideousStackBreak { AnyView(laneCardSided(0, width: laneBox.width, height: laneBox.height)) }.offset(x: page.lanes[0].minX, y: page.lanes[0].minY)
                EuclideousStackBreak { AnyView(laneCardSided(1, width: laneBox.width, height: laneBox.height)) }.offset(x: page.lanes[1].minX, y: page.lanes[1].minY)
                EuclideousStackBreak { AnyView(laneCardSided(2, width: laneBox.width, height: laneBox.height)) }.offset(x: page.lanes[2].minX, y: page.lanes[2].minY)
                EuclideousStackBreak { AnyView(laneCardSided(3, width: laneBox.width, height: laneBox.height)) }.offset(x: page.lanes[3].minX, y: page.lanes[3].minY)
            }
            // RESETS V3 §4: the ALL row (the document-level reset chain) sits in the reserved rect above the four lane cards while the RESETS tab is selected.
            if pageTab == .resets, !mixPanelShows, page.allRowRect != .zero {
                EuclideousStackBreak { AnyView(EuclideousAllRowView(chain: euclideousAllChain, rect: page.allRowRect, barBeats: clock.beatsPerBar,
                                                                    beatAt: { lanesMusicalBeat(real: walkTagBeat(at: $0)) }, running: clock.playing, reduceMotion: reduceMotion,
                                                                    onSet: { onSetAllChain($0) },
                                                                    openSlot: resetsAllOpenSlot, onOpenToggle: { toggleResetsAllStrip(slot: $0) }, onCloseStrip: { resetsStripOpen = nil })) }
            }
            // HARMONY (INPUTS + HARMONY ferry 2026-11-06) §4.1: a full-size page over the four lane cards' block (it replaced the CHORDS page and the SOURCES panel) — the header, tab strip, riff panel and lower-right panel stay visible and live.
            if harmonyOpen {
                EuclideousStackBreak { AnyView(harmonyPageView(size: page.lanes[0].union(page.lanes[3]).size)) }
                    .offset(x: page.lanes[0].minX, y: page.lanes[0].minY)
                    .zIndex(6)
            }
            // KIT CARD V2 §4.2: the standalone kit PICKER over the four lane cards' block (the editor overlay is removed, §6). A
            // page-level catcher below it closes on an outside tap (the GRID CHANCE pattern).
            if let plane = kitPickerLane, plane >= 0, plane < lines.count {
                Color.clear.contentShape(Rectangle()).frame(width: size.width, height: size.height)
                    .onTapGesture { kitPickerLane = nil }
                    .accessibilityHidden(true).zIndex(9)
                EuclideousStackBreak { AnyView(kitPickerOverlay(lane: plane, block: page.lanes[0].union(page.lanes[3]).size)) }
                    .offset(x: page.lanes[0].minX, y: page.lanes[0].minY)
                    .zIndex(10)
            }
            KitNameAlertPresenter(request: $kitNameAlert).frame(width: 0, height: 0).zIndex(11)   // §4.3/§4.5 SAVE/RENAME text prompt
            // GRID CHANCE (Paul 2026-11-23): the editor lives at the PAGE level so a tap ANYWHERE outside the riff panel closes it (req 1). The full-page catcher (only while open) sits BELOW the overlay; the overlay covers just the riff panel box, so taps on the grid / ladders / toggle are consumed there and every other tap closes.
            if riffChanceOpen || stackChanceOpen {
                Color.clear.contentShape(Rectangle()).frame(width: size.width, height: size.height)
                    .onTapGesture { closeGridChanceAll() }
                    .accessibilityHidden(true).zIndex(7)
            }
            // GRID CHANCE (2026-11-27): the % toggle + editor moved onto the grid's own frame (an `.overlay`, above) so they line up with the cells; they no longer mount here at page level.
            // GRID CHANCE amendment 1 (A5): the riff arrows + stack dots paint ABOVE the chance sliders — the grid's own copy is beneath the chance overlay, so a second hit-test-free copy sits on top.
            EuclideousStackBreak { AnyView(chanceLiveIndicatorsAbove(box: box)) }
                .frame(width: box.width, height: box.height)
                .offset(x: page.riff.minX, y: page.riff.minY)
                .allowsHitTesting(false)
                .zIndex(9)
            modeHint(size)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onChange(of: lockOverlayMask) { new in
            for lane in 0..<4 {
                let now = (new >> lane) & 1 == 1
                if now != lockOverlayHeld[lane] { lockOverlayHeld[lane] = now; onLockHeld(lane, now) }
            }
        }
    }

    // MARK: - COMPACT LAYOUT (ferry 2026-11-26): the Compact body + its left/right columns
    //
    // §2/§3: below the full design minimum (landscape), the page shows the header as built, then a LEFT column (the tab
    // strip · the RESETS ALL row · a panel of four chip-led lane strips · the selected lane's card, no comet header) and a
    // RIGHT column (one 6-tab row over one panel = the RIFF/STACK grid or an emitter tab). Every piece reuses the full page's
    // own views; the frames come from `euclideousCompactLayout`. Known v1 gaps (device-owed / refinement): random & lock modes
    // and the grid-chance editor overlay are not wired in Compact (the dice/padlock are DEV-only; grid-chance is §3.4-owed).
    private func compactBody(_ size: CGSize) -> some View {
        let g = pageGeometry(size)                                             // the header is unchanged (§2) — reuse the full header layout
        let kind = euclideousHeaderKind(containerW: size.width - sp16 * 2, isLandscape: true)
        let L = euclideousCompactLayout(size: size, headerKind: kind, bottomInset: pageBottomInset, allRow: resetsAllRow)
        let coverLeft = mixPanelShows || harmonyOpen || (kitEditor != nil)     // §2.6: these overlays cover the card + strips panel
        return ZStack(alignment: .topLeading) {
            EuclideousStackBreak { AnyView(fourfoldHeader(g.hdr, containerW: g.containerW)) }.offset(x: sp16, y: HM.topMargin)
            EuclideousStackBreak { AnyView(laneViewStrip(width: L.strip.width)) }.offset(x: L.strip.minX, y: L.strip.minY)
            if pageTab == .resets, L.allRowRect != .zero {
                EuclideousStackBreak { AnyView(EuclideousAllRowView(chain: euclideousAllChain, rect: L.allRowRect, barBeats: clock.beatsPerBar,
                                                                    beatAt: { lanesMusicalBeat(real: walkTagBeat(at: $0)) }, running: clock.playing, reduceMotion: reduceMotion,
                                                                    onSet: { onSetAllChain($0) },
                                                                    openSlot: resetsAllOpenSlot, onOpenToggle: { toggleResetsAllStrip(slot: $0) }, onCloseStrip: { resetsStripOpen = nil })) }
            }
            EuclideousStackBreak { AnyView(compactLaneStripsPanel(L)) }.offset(x: L.stripsPanel.minX, y: L.stripsPanel.minY)
            if !coverLeft {
                EuclideousStackBreak { AnyView(compactSelectedCard(L)) }.offset(x: L.card.minX, y: L.card.minY)
            }
            EuclideousStackBreak { AnyView(compactRightTabRow(L)) }.offset(x: L.rightTab.minX, y: L.rightTab.minY)
            EuclideousStackBreak { AnyView(compactRightPanel(L)) }.offset(x: L.rightPanel.minX, y: L.rightPanel.minY)
            compactLeftOverlays(L, size: size)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// §2.3: the four chip-led lane strips in their panel (fill #141518, r12, pad 5, four 50-tall strips sp3). The strip
    /// positions (`L.laneStrips`) are page coords; here they're drawn panel-local.
    private func compactLaneStripsPanel(_ L: EuclideousCompactLayout) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: EuclideousCompactMetrics.panelRadius).fill(Color(hex: 0x141518))
            ForEach(0..<4, id: \.self) { i in
                let r = L.laneStrips[i]
                compactLaneStrip(i, size: r.size)
                    .offset(x: r.minX - L.stripsPanel.minX, y: r.minY - L.stripsPanel.minY)
            }
        }
        .frame(width: L.stripsPanel.width, height: L.stripsPanel.height, alignment: .topLeading)
        .accessibilityElement(children: .contain).accessibilityLabel("Lanes")   // §5.2: the lane strips panel is one "Lanes" group (each strip inside, its chip first)
    }

    /// §2.3: one lane strip — the selected/unselected background, the lane chip (tap selects), and the built lane strip
    /// (`laneCometRow`: PLAY RIFF | steps | PLAY STACK) in the remaining width, vertically centred.
    private func compactLaneStrip(_ idx: Int, size: CGSize) -> some View {
        let parts = euclideousCompactStripParts(stripRect: CGRect(origin: .zero, size: size))
        let accent = laneAccents[idx % laneAccents.count]
        let selected = compactLane == idx
        let radius = EuclideousCompactMetrics.laneStripRadius
        let cometW = max(1, parts.playStack.maxX - parts.playRiff.minX)
        let cometH = EuclideousLaneCardMetrics.cometRowH
        return ZStack(alignment: .topLeading) {
            // §2.3 background: unselected #1D1E22; selected a leading lane100@18 % → #1D1E22@55 % gradient + a 1 pt inner lane100@55 % stroke
            if selected {
                RoundedRectangle(cornerRadius: radius).fill(LinearGradient(gradient: Gradient(stops: [
                    .init(color: lane100(accent).opacity(0.18), location: 0),
                    .init(color: Color(hex: 0x1D1E22), location: 0.55)]), startPoint: .leading, endPoint: .trailing))
                RoundedRectangle(cornerRadius: radius).strokeBorder(lane100(accent).opacity(0.55), lineWidth: 1)
            } else {
                RoundedRectangle(cornerRadius: radius).fill(Color(hex: 0x1D1E22))
            }
            // the built lane strip (PLAY RIFF | steps | PLAY STACK), vertically centred
            compactStripRow(idx, innerWidth: cometW)
                .frame(width: cometW, height: cometH)
                .offset(x: parts.playRiff.minX, y: (size.height - cometH) / 2)
            // the lane chip (visual)
            compactLaneChip(idx, size: parts.chip.size, accent: accent, selected: selected)
                .offset(x: parts.chip.minX, y: parts.chip.minY)
            // §2.3 the tap target: the chip's full height, leading edge → PLAY RIFF (under 44, a reported FLOOR). A tap selects.
            Color.clear.contentShape(Rectangle()).frame(width: parts.chipHit.width, height: parts.chipHit.height)
                .offset(x: parts.chipHit.minX, y: parts.chipHit.minY)
                .onTapGesture { if compactLane != idx { compactLane = idx } }
                .accessibilityElement(children: .ignore).accessibilityLabel("Lane \(idx + 1)")
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// §2.3 the lane chip: r7, the lane number centred 12 pt heavy. Selected = fill lane100 + number #111214; else no fill, number lane100.
    private func compactLaneChip(_ idx: Int, size: CGSize, accent: Color, selected: Bool) -> some View {
        ZStack {
            if selected { RoundedRectangle(cornerRadius: 7).fill(lane100(accent)) }
            Text("\(idx + 1)").font(.system(size: 12, weight: .heavy, design: .monospaced))
                .foregroundColor(selected ? Color(hex: 0x111214) : lane100(accent))
        }
        .frame(width: size.width, height: size.height)
    }

    /// The built lane strip for a lane (mirrors `laneCard`'s own setup of `laneCometRow`), so a Compact strip reads exactly as the card header strip.
    private func compactStripRow(_ idx: Int, innerWidth: CGFloat) -> AnyView {
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
        let accent = laneAccents[idx % laneAccents.count]
        let planLane = tradedWithLane(idx)
        let stripPlan = laneStripPlan(planLane, euclideousDisplayLine(planLane, planLane < lines.count ? phaseLines[planLane] : line))
        let soloDimContent = soloSilenced(idx)
        let cometLine = euclideousEuclidRoot(lines, idx).root != idx ? euclideousEffectiveLine(lines, idx) : line
        return laneCometRow(idx, line: cometLine, accent: accent, innerWidth: innerWidth, stripPlan: stripPlan, soloDimContent: soloDimContent)
    }

    /// §2.4/§2.5: the selected lane's card — the same per-tab `tabContent` as the full card, WITHOUT the comet row header
    /// (the strips panel above shows all four), in a card frame with a 2 pt lane-colour line along the top inner edge.
    private func compactSelectedCard(_ L: EuclideousCompactLayout) -> some View {
        let idx = max(0, min(3, compactLane))
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
        let accent = laneAccents[idx % laneAccents.count]
        let tab = frontLaneTab
        let innerWidth = EuclideousLaneCardMetrics.innerWidth(cardWidth: L.card.width)
        let contentAreaH = max(1, L.card.height - cardInset * 2)              // no comet row in Compact (§2.5)
        let tabDimContent = soloSilenced(idx) || (laneTabPart(tab).map { partOnlySilenced(idx, part: $0) } ?? false)
        return EuclideousStackBreak { AnyView(tabContent(idx, line, tab, accent, contentAreaH: contentAreaH, fullWidth: innerWidth)) }
            .opacity(tabDimContent ? EuclideousLaneDimStyle.opacity : 1)
            .padding(cardInset)
            .frame(width: L.card.width, height: L.card.height, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))
            .overlay(alignment: .top) {   // §2.4: the 2 pt lane-colour top inner line
                RoundedRectangle(cornerRadius: 1).fill(lane100(accent)).frame(height: 2).padding(.horizontal, cardInset).padding(.top, cardInset)
            }
            .clipped()
            .accessibilityElement(children: .contain).accessibilityLabel("Lane \(idx + 1) \(frontCardPageTab.spokenName)")   // §5.2: the card is one "Lane N TAB" group
    }
    /// The page tab the Compact card shows (for its §5.2 VoiceOver label) — the front tab, not MIX (the MIX overlay covers the card).
    private var frontCardPageTab: EuclideousPageTab { pageTab.isMix ? .rhythm : pageTab }

    /// §3.2: the right column's ONE 6-tab row — RIFF STACK │ MUTE RATCH VEL CC (VEL dev-only). RIFF/STACK drive the grid
    /// (`compactRightGrid` true + `riffPanelTab`); the emitters drive `sequencerTab` (`compactRightGrid` false). The look is the
    /// sequencer panel's pill. An extra sp10 sits before MUTE.
    private func compactRightTabRow(_ L: EuclideousCompactLayout) -> some View {
        let emitters = EuclideousSeqTab.visible(fxAvailable: true)             // [.lanes, .ratch, (.velocity dev), .cc]
        func gridSeg(_ t: EuclideousRiffPanelTab, _ label: String) -> some View {
            let sel = compactRightGrid && riffPanelTab == t
            return compactTabSegment(label: label, selected: sel) { compactRightGrid = true; if riffPanelTab != t { riffPanelTab = t } }
        }
        func emitterSeg(_ t: EuclideousSeqTab) -> some View {
            let sel = !compactRightGrid && sequencerTab == t
            return compactTabSegment(label: t.label, selected: sel) { compactRightGrid = false; if sequencerTab != t { sequencerTab = t }; if t != .cc { ccExpanded = nil } }
        }
        return HStack(spacing: 2) {
            gridSeg(.riff, "RIFF"); gridSeg(.stack, "STACK")
            Color.clear.frame(width: 8)                                        // the extra sp10 before MUTE (2 already between)
            ForEach(Array(emitters.enumerated()), id: \.element.rawValue) { _, t in emitterSeg(t) }
        }
        .frame(width: L.rightTab.width, height: L.rightTab.height)
        .background(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.containerRadius).fill(Color(hex: FourfoldStyle.control)))
        .accessibilityElement(children: .contain)
    }
    /// One pill segment of the Compact right tab row (equal share of the row width).
    private func compactTabSegment(label: String, selected: Bool, tap: @escaping () -> Void) -> some View {
        ZStack {
            if selected { RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.segmentRadius).fill(Color(hex: FourfoldStyle.selectedFill)) }
            Text(label).font(.system(size: 11, weight: .heavy, design: .monospaced)).lineLimit(1)
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(selected)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .accessibilityElement(children: .ignore).accessibilityLabel(label)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    /// §3.3: the right panel — the selected view at the panel's full size (its own tab row omitted, §3.2). RIFF/STACK = the
    /// grid; the emitters = the sequencer panel body.
    private func compactRightPanel(_ L: EuclideousCompactLayout) -> some View {
        Group {
            if compactRightGrid {
                riffGridView(box: L.rightPanel.size, showTabRow: false)
            } else {
                sequencerPanel(maxWidth: L.rightPanel.size.width, maxHeight: L.rightPanel.size.height, fxAvailable: true, portrait: false, showTabRow: false)
            }
        }
        .frame(width: L.rightPanel.width, height: L.rightPanel.height, alignment: .topLeading)
    }

    /// §2.6 (+ Paul's decision #2): MIX / HARMONY / KIT cover the left column below the tab strip — laid out at their designed
    /// block size and scaled to fit the left region (the strips panel + card together).
    @ViewBuilder private func compactLeftOverlays(_ L: EuclideousCompactLayout, size: CGSize) -> some View {
        let region = CGRect(x: L.stripsPanel.minX, y: L.stripsPanel.minY, width: L.leftW, height: max(1, L.card.maxY - L.stripsPanel.minY))
        let full = euclideousPageLayout(size: EuclideousScaleToFit.landscapeRef)
        let block = full.lanes[0].union(full.lanes[3]).size
        let scale = max(0.05, min(region.width / max(1, block.width), region.height / max(1, block.height)))
        let ox = region.minX + (region.width - block.width * scale) / 2
        let oy = region.minY + (region.height - block.height * scale) / 2
        if mixPanelShows {
            EuclideousStackBreak { AnyView(mixPanel(size: block)) }
                .frame(width: block.width, height: block.height, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading).offset(x: ox, y: oy)
        }
        if harmonyOpen {
            EuclideousStackBreak { AnyView(harmonyPageView(size: block)) }
                .frame(width: block.width, height: block.height, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading).offset(x: ox, y: oy).zIndex(6)
        }
        if let plane = kitPickerLane, plane >= 0, plane < lines.count {
            Color.clear.contentShape(Rectangle()).frame(width: size.width, height: size.height)
                .onTapGesture { kitPickerLane = nil }
                .accessibilityHidden(true).zIndex(9)
            EuclideousStackBreak { AnyView(kitPickerOverlay(lane: plane, block: block)) }
                .frame(width: block.width, height: block.height, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading).offset(x: ox, y: oy).zIndex(10)
        }
        KitNameAlertPresenter(request: $kitNameAlert).frame(width: 0, height: 0).zIndex(11)
    }

    /// LANE LOCK §1.3: a tap ANYWHERE outside the four lane cards (header incl. the padlock, margins, gutters, the dimmed panels) finishes lock mode — sits above the header/panels but below the lane cards in z-order,
    /// so a card's own controls still get first claim on their own area. Lane-box buttons ferry (2026-10-22): RANDOM MODE no longer finishes this way — Paul wants the riff grid/MIX/LANES/FX reachable while rolling, so
    /// this layer (and the dim wash / hit-test block below) is lock-mode-only now; the dice itself is the only way to end random mode.
    private func modeFinishLayer(_ size: CGSize) -> AnyView {
        guard euclideousLockMode else { return AnyView(EmptyView()) }
        return AnyView(Color.clear.contentShape(Rectangle()).frame(width: size.width, height: size.height)
            .onTapGesture { euclideousFinishActiveMode() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Finish lock mode")
            .accessibilityAddTraits(.isButton))
    }
    /// The page-bottom hint for lock mode (1.5's words) — random mode no longer shows one (it has nothing
    /// to say now that tapping away doesn't finish it).
    private func modeHint(_ size: CGSize) -> AnyView {
        guard euclideousLockMode else { return AnyView(EmptyView()) }
        return AnyView(Text("TAP OFF THE LANE CARDS TO FINISH")
            .font(.system(size: 8.5, weight: .heavy)).tracking(0.85)
            .foregroundColor(Color(hex: 0x8A909A)).lineLimit(1).truncationMode(.tail)
            .frame(width: size.width, height: 14)
            .position(x: size.width / 2, y: size.height - 1 - 7)
            .allowsHitTesting(false))
    }

    /// §1.2: the riff panel + bottom-right panel sit under this wash while LOCK mode is on. Lane-box buttons
    /// ferry (2026-10-22): random mode no longer dims or blocks these panels at all — see
    /// `euclideousRandomRiffGridOverlay` for its own, non-blocking indicator on the riff grid only.
    @ViewBuilder private func euclideousRandomPanelDim(cornerRadius: CGFloat) -> some View {
        if euclideousLockMode {
            RoundedRectangle(cornerRadius: cornerRadius).fill(Color(red: 12.0/255, green: 14.0/255, blue: 18.0/255, opacity: 0.62))
                .allowsHitTesting(false)
        }
    }

    /// Lane-box buttons ferry (2026-10-22): a light, NON-blocking indicator that random mode is on, over
    /// the riff grid only (Paul: "Add a randomization mode/overlay to the riff grid") — a judgment call on
    /// the exact look (a thin border + a small badge, in the dice's own "on" colours) since no design was
    /// given; flag if it should look different.
    @ViewBuilder private func euclideousRandomRiffGridOverlay(cornerRadius: CGFloat) -> some View {
        if euclideousRandomMode {
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(Color(hex: 0xDFE3EA).opacity(0.4), lineWidth: 1.5)
                .allowsHitTesting(false)
                .overlay(alignment: .bottomTrailing) {
                    Text("RANDOM").font(.system(size: 8.5, weight: .heavy)).tracking(0.85)
                        .foregroundColor(Color(hex: 0x0D0F14)).lineLimit(1)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: FourfoldStyle.selectedFill)))
                        .padding(.bottom, 6).padding(.trailing, 10)   // POLY RIFF: bottom-right, over the rails' end — the MONO | POLY control owns the top row and the grid's notes stay clear
                        .allowsHitTesting(false)
                }
        }
    }

    // MARK: - FOURFOLD HEADER (ferry "Fourfold header", approved by Paul 2026-10-15) — replaces the old one-row-or-two
    // header (title · undo/redo · MIDI IN/CHORD/KEY chips · CHORDS chip · MAIN OUT circles · ON · presets · close) with four
    // GROUPS that each sit over what they control: BRAND (mark, FOURFOLD, undo/redo) · OUTPUTS (the four output rings) ·
    // NOTES (the source control + the key pill) · UTILITIES (presets, close). ON is gone — the page always runs.
    //
    // ONE FORMULA: every position/size below comes from `euclideousHeaderLayout` / `EuclideousHeaderMetrics`
    // (Derivations.swift, unit-tested) — the layout (A one row / B two rows / C compact two rows) is CHOSEN from the same
    // numbers the views are DRAWN with, and `pageBody` reads this header's kind and takes the header's positional inputs (the
    // riff panel's x, the lane gutter's x) from `euclideousPageLayout`, so the body and the header can never disagree. No ScrollView, no
    // `.minimumScaleFactor` (house rules): text that doesn't fit truncates.
    private typealias HM = EuclideousHeaderMetrics
    private var headerInk: Color { Color(hex: FourfoldStyle.selectedInk) }
    private var headerText: Color { Color(hex: 0xF2F4F7) }
    private var headerMuted: Color { Color(hex: FourfoldStyle.label) }   // STYLE PASS 1 §5.2 (was #AAB0BA)
    private var headerDim: Color { Color(hex: FourfoldStyle.label) }   // STYLE PASS 1 §5.2: one icon colour (was #8A909A)

    private func fourfoldHeader(_ layout: EuclideousHeaderLayout, containerW: CGFloat) -> some View {
        let rowStep = HM.rowH + HM.sp4
        return ZStack(alignment: .topLeading) {
            headerBrand(layout).frame(width: layout.brand.width, height: HM.rowH, alignment: .leading)
                .offset(x: layout.brand.x, y: CGFloat(layout.brand.row) * rowStep)
            headerNotes(fallbackStep: euclideousHeaderFallbackStep(tokenCount: headerStatusCounts.tokenCount, lampShown: headerStatusCounts.lampShown, readoutShown: headerStatusCounts.readoutShown, kind: layout.kind, containerW: containerW))
                .frame(width: layout.notes.width, height: HM.rowH, alignment: .leading)
                .offset(x: layout.notes.x, y: CGFloat(layout.notes.row) * rowStep)
            headerUtilities(layout).frame(width: layout.utilities.width, height: HM.rowH, alignment: .trailing)
                .offset(x: layout.utilities.x, y: CGFloat(layout.utilities.row) * rowStep)
        }
        .frame(width: containerW, height: layout.height, alignment: .topLeading)
    }

    // MARK: BRAND — the mark, FOURFOLD, undo, redo (TAB STRIP 2026-10-29: the dice, the padlock and PATTERN | MIX left; BRAND is the mark, the wordmark, undo and redo)
    private func headerBrand(_ layout: EuclideousHeaderLayout) -> some View {
        let compact = layout.compact
        let target = compact ? HM.compactTarget : HM.target
        return HStack(spacing: 0) {
            FourfoldMark()
            Color.clear.frame(width: HM.sp8, height: 1)
            if !compact {
                Text("FOURFOLD").font(.system(size: HM.wordmarkSize, weight: .heavy, design: .monospaced))
                    .tracking(HM.wordmarkTracking * HM.wordmarkSize).foregroundColor(headerText).lineLimit(1)
                    .frame(width: HM.wordmarkWidth, alignment: .leading)
                Color.clear.frame(width: HM.sp16, height: 1)
            }
            // §3.3: undo/redo keep their glyphs and their 40%-disabled look, 18pt #AAB0BA, on adjacent targets.
            Image(systemName: "arrow.uturn.backward").font(.system(size: 18, weight: .medium))
                .foregroundColor(canUndo ? headerMuted : Color(hex: FourfoldStyle.disabled))   // §5.2 disabled is a colour now
                .frame(width: target, height: HM.rowH).contentShape(Rectangle())
                .onTapGesture { if canUndo { onUndo() } }
                .euclideousHelp("Undo the last change")
                .accessibilityLabel("Undo").accessibilityAddTraits(.isButton)
            Image(systemName: "arrow.uturn.forward").font(.system(size: 18, weight: .medium))
                .foregroundColor(canRedo ? headerMuted : Color(hex: FourfoldStyle.disabled))
                .frame(width: target, height: HM.rowH).contentShape(Rectangle())
                .onTapGesture { if canRedo { onRedo() } }
                .euclideousHelp("Redo the last undone change")
                .accessibilityLabel("Redo").accessibilityAddTraits(.isButton)
            // TAB STRIP (2026-10-29): the dice and the padlock moved into the lane strip (`laneViewStrip`).
        }
    }

    // MARK: LANE LOCK — the padlock (§2) and the mode (§1)
    /// TAB STRIP (2026-10-29): drawn at 28 × 28 (plate radius 8, glyph 16) in the strip, with a 36 × 44 touch target — same looks, states, tap and VoiceOver as the header's tile had.
    private func euclideousLockPadlock() -> AnyView {
        typealias S = EuclideousLaneStripMetrics
        let on = euclideousLockMode
        let lockedLanes = (0..<4).filter { $0 < locks.count && locks[$0].isLocked }
        let any = !lockedLanes.isEmpty
        let glyph = on || any ? "lock.fill" : "lock.open"
        let glyphColor: Color = on ? Color(hex: 0x0D0F14) : (any ? Color(hex: 0xF2F4F7) : Color(hex: 0xAAB0BA))
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: S.tilePlateRadius)
                .fill(Color(hex: FourfoldSelect.switchFill(on)))   // STYLE PASS 1 §2.3/§5.2: the off plate is the control tone, its border is gone (was clear + 1 pt #3A3E47)
                .frame(width: S.tileSize, height: S.tileSize)
            Image(systemName: glyph).font(.system(size: S.tileGlyph, weight: .medium)).foregroundColor(glyphColor)
        }
        .frame(width: S.tileTargetWidth, height: S.targetHeight)
        .contentShape(Rectangle())
        .onTapGesture { cardFlipStart = nil; euclideousLockMode = true }   // a mode's faces replace the cards in place, so a turn in progress is dropped (finishing mid-turn used to resume it half-way)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lock mode")
        .accessibilityValue((on ? "on" : "off") + (any ? ", " + euclideousLockedLanesPhrase(lockedLanes) : ""))
        .accessibilityHint("Shows the lane locks")
        .accessibilityAddTraits(.isButton)
        .ringToggleTrait())
    }
    /// §1.6: finishing changes nothing in the document — every lock change was made when it was tapped.
    /// Lane-box buttons ferry (2026-10-22): random mode no longer uses this at all — tapping away from
    /// the lane cards used to finish it, but Paul wants the riff grid/MIX/LANES/FX still reachable while
    /// rolling, so only the dice itself (`euclideousRandomToggle`) ends random mode now.
    private func euclideousFinishActiveMode() {
        euclideousLockMode = false
    }

    // MARK: RANDOM MODE — the dice (§2)
    /// TAB STRIP (2026-10-29): 28 × 28 plate (radius 8, glyph 16) with a 36 × 44 touch target; the marching-ants ring is 32 round it (it was 40 round the header's 36 plate).
    private func euclideousRandomDice() -> AnyView {
        typealias S = EuclideousLaneStripMetrics
        let on = euclideousRandomMode
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: S.tilePlateRadius)
                .fill(Color(hex: FourfoldSelect.switchFill(on)))   // STYLE PASS 1 §2.3/§5.2: the off plate is the control tone, its border is gone (was clear + 1 pt #3A3E47)
                .frame(width: S.tileSize, height: S.tileSize)
            Image(systemName: "die.face.4")
                .font(.system(size: S.tileGlyph, weight: .medium))
                .foregroundColor(on ? Color(hex: 0x0D0F14) : headerMuted)
            // A moving dotted ("marching ants") line around the dice while random mode is on — purely
            // decorative, so a plain wall-clock TimelineView is fine (not the render/engine path
            // architecture invariants govern; this never reaches the document or the snapshot).
            if on {
                TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion))) { tl in
                    RoundedRectangle(cornerRadius: S.diceRingRadius)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [3, 3], dashPhase: euclideousMarchingAntsPhase(tl.date)))
                        .foregroundColor(Color(hex: 0xDFE3EA))
                        .frame(width: S.diceRingSize, height: S.diceRingSize)
                }
            }
        }
        .frame(width: S.tileTargetWidth, height: S.targetHeight)
        .contentShape(Rectangle())
        .onTapGesture { euclideousRandomToggle() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Random mode")
        .accessibilityValue(on ? "on" : "off")
        .accessibilityHint("Turns the lane cards into throw and tweak")
        .accessibilityAddTraits(.isButton))
    }

    private func euclideousRandomToggle() {
        if euclideousRandomMode {
            euclideousRandomFinish()
        } else {
            // TAB STRIP §6.1: every random card's selector starts on the page tab (RHYTHM when the page tab is LISTEN or MIX); the page tab itself is untouched and no card flips — the random faces replace the cards in place.
            euclideousRandomTab = Array(repeating: euclideousRandomStartTab(pageTab), count: 4)
            cardFlipStart = nil
            euclideousRandomMode = true
        }
    }

    // MARK: THE LANE STRIP — the page's one tab (TAB STRIP 2026-10-29)
    /// A tap on a strip segment: nothing when it is already selected; otherwise every card shows the new tab. Between two front tabs the cards change at once; between MIX and a front tab all four turn over (CARD BACKS §3.3: lane n
    /// starts n × 70 ms late; the frame clock runs until the last has finished). A tap that would start a turn while the cards are still turning is ignored (review 2026-10-28: restarting popped a half-turned card to full width).
    private func selectPageTab(_ tapped: EuclideousPageTab) {
        if harmonyOpen { closeHarmony() }   // HARMONY §4.2: a tab-strip tap closes the page, then does what it normally does
        guard let change = euclideousPageTabTap(current: pageTab, tapped: tapped) else { return }
        if change.flips, let start = cardFlipStart, euclideousCardFlipIsLive(since: Date().timeIntervalSince(start), reduceMotion: reduceMotion) { return }
        // the STEPS picker, the restart editor and the NOTES picker belong to a card's tab: they close when the tab changes (the tab row used to close its own lane's; every card shows the one tab now)
        stepsPickerLane = nil; restartEditorLane = nil; notesPickerOpen.removeAll(); riffSourcePickerLane = nil; resetsStripOpen = nil   // AMEND 1 §3.7: a tab change closes an open value strip
        flipFrom = pageTab
        pageTab = change.tab
        if !change.flips { cardFlipStart = nil }   // MIX ROWS: to or from MIX the view changes at once — a flip still in flight (front → front a moment ago) must not replay over it
        if change.flips {
            cardFlipStart = Date()
            let total = reduceMotion ? EuclideousCardFlipMetrics.reduceMotionDuration : EuclideousCardFlipMetrics.totalDuration
            DispatchQueue.main.asyncAfter(deadline: .now() + total + 0.05) { cardFlipTick &+= 1 }
        }
    }
    /// The strip, in the lane area: the tab control, MIX, and the page's own dice and padlock tiles. The glyph clusters read the four lanes' lines (`euclideousLaneStripGlyphs`).
    private func laneViewStrip(width: CGFloat) -> AnyView {
        AnyView(EuclideousLaneViewStrip(width: width, tab: pageTab, lines: lines, planMode: sourcePlan.midiModeR, laneColours: laneAccents.map { lane100($0) }, hocketRules: hocketRules, hocketLive: hocketLive,
                                        dice: euclideousRandomDice(), padlock: euclideousLockPadlock(), onSelect: { stripTabTapped($0) }))
    }
    /// §6: while random or lock mode is on the strip's tabs take no input — a touch finishes the mode and is consumed. (Lock mode's full-page tap catcher sits above the strip and finishes it for a finger; this is the same rule for
    /// a VoiceOver activation, and random mode's whole story — it has no catcher, only the dice ends it otherwise.)
    private func stripTabTapped(_ tab: EuclideousPageTab) {
        switch euclideousStripTapAction(randomMode: euclideousRandomMode, lockMode: euclideousLockMode) {
        case .finishRandom: euclideousRandomFinish()
        case .finishLock: euclideousFinishActiveMode()
        case .selectTab: selectPageTab(tab)
        }
    }

    // MARK: NOTES — the HARMONY button (INPUTS + HARMONY §6; it was the SOURCES button) + HOLD/LATCH
    private func headerNotes(fallbackStep: Int) -> some View {
        HStack(spacing: HM.sp8) {
            headerSourceButton(fallbackStep: fallbackStep)
            headerHoldLatch()
        }
    }
    /// HEADER STATUS ferry (2026-11-15): the button that toggles HARMONY — content-hugging, showing the KEY, a token per in-use chord grid (icon + playing column + name), the MIDI lamp and ROOT transpose. The §7 pure functions decide the parts.
    private func headerSourceButton(fallbackStep: Int) -> some View {
        let g1 = chordSets.count > 0 ? chordSets[0] : MachineParams()
        let g2 = chordSets.count > 1 ? chordSets[1] : MachineParams()
        let g1deg = g1.chordsDegreesResolved16(), g1col = g1.chordsColoursResolved16(), g1steps = g1.chordsStepsResolved
        let g2deg = g2.chordsDegreesResolved16(), g2col = g2.chordsColoursResolved16(), g2steps = g2.chordsStepsResolved
        let n = min(4, lines.count)
        func laneArrays(_ grid: Int) -> (on: [Bool], reading: [Bool]) {   // which lanes read grid `grid` (0/1), not stepped aside by REPLACE + MIDI held
            var on = [Bool](repeating: false, count: 4), reading = [Bool](repeating: false, count: 4)
            for l in 0..<n {
                let line = lines[l]
                let onG = !line.euclideousFixedLane && line.poolChordsOn && line.poolChordGrid == grid   // INPUTS MODE §5.5: a DRUM / KIT lane uses neither grid
                let mode = euclideousLaneMidiMode(line.midiMode, planMode: sourcePlan.midiModeR)
                on[l] = onG; reading[l] = onG && !(mode == .replace && line.poolSrcMaskResolved & 1 != 0 && sourceStatus.midiPlaying)
            }
            return (on, reading)
        }
        let la1 = laneArrays(0), la2 = laneArrays(1)
        let midiInUse = (0..<n).contains { !lines[$0].euclideousFixedLane && lines[$0].poolSrcMaskResolved & 1 != 0 }   // §5.5: a fixed lane isn't counted
        let rootInUse = (0..<n).contains { !lines[$0].euclideousFixedLane && lines[$0].poolSrcMaskResolved & 1 != 0 && euclideousLaneMidiMode(lines[$0].midiMode, planMode: sourcePlan.midiModeR) == .root }
        let t = sourceStatus.rootTranspose, held = sourceStatus.midiNotes.count, running = clock.playing
        let lampIdle = !running && held == 0 && (headerLampAt == nil || Date().timeIntervalSinceReferenceDate - (headerLampAt ?? 0) >= EuclideousHeaderStatusMetrics.lampHold)
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: lampIdle)) { tl in   // §3.6 the playing column moves live while running; while stopped we animate only until the lamp expires. PERF (2026-11-20): the chord/lamp change on musical steps — 30 fps (was display-max, no interval).
            let beat = walkTagBeat(at: tl.date), now = tl.date.timeIntervalSinceReferenceDate
            let gs1 = euclideousGridStatus(laneOnGrid: la1.on, laneReading: la1.reading, running: running, column: chordsPagePlayingColumn(set: 0, beat: beat), nextColumn: chordsPageNextColumn(set: 0, beat: beat))
            let gs2 = euclideousGridStatus(laneOnGrid: la2.on, laneReading: la2.reading, running: running, column: chordsPagePlayingColumn(set: 1, beat: beat), nextColumn: chordsPageNextColumn(set: 1, beat: beat))
            let midiLit = euclideousMidiLamp(held: held, lastNoteOnAt: headerLampAt, now: now, lampHold: EuclideousHeaderStatusMetrics.lampHold)
            let parts = euclideousHeaderStatus(keyRoot: keyRoot, keyType: keyType, grid1: gs1, grid1Degrees: g1deg, grid1Colours: g1col, grid1Steps: g1steps,
                                               grid2: gs2, grid2Degrees: g2deg, grid2Colours: g2col, grid2Steps: g2steps, midiInUse: midiInUse, midiLit: midiLit, rootInUse: rootInUse, t: t)
            EuclideousHarmonyHeaderButton(parts: parts, keyRoot: keyRoot, keyType: keyType, grid1Degrees: g1deg, grid1Steps: g1steps, grid2Degrees: g2deg, grid2Steps: g2steps,
                                          running: running, t: t, fallbackStep: fallbackStep,
                                          open: harmonyOpen, onTap: { if harmonyOpen { closeHarmony() } else { openHarmony() } })
        }
        .onChange(of: sourceStatus.midiNoteOnCount) { _ in headerLampAt = Date().timeIntervalSinceReferenceDate }
    }
    /// HOLD/LATCH (Paul 2026-10-20): two fixed-width chips, mutually exclusive by construction (one optional
    /// field) — tapping the active one again turns it off; tapping the other switches. Only meaningful
    /// against MIDI IN (CHORDS/KEY already generate a fixed algorithmic pool with no physical note-on/off to
    /// freeze or toggle). SOURCES STACK ferry (2026-10-26): always enabled — MIDI always listens.
    private func headerHoldLatch() -> some View {
        // HEADER v2 §5.3: HOLD/LATCH act only on MIDI IN's held notes — while no lane has MIDI IN on they can have no
        // effect, so the two tiles dim to 35 % (still tappable). Always tappable (unlike the old stale `.midi` gate).
        let dim = euclideousAnyLaneMidiIn(lines) ? 1.0 : 0.35
        return HStack(spacing: 6) {   // §5.2: gap 6
            headerHoldLatchChip(.hold, label: "HOLD", width: HM.holdLatchChipWidths[0])
            headerHoldLatchChip(.latch, label: "LATCH", width: HM.holdLatchChipWidths[1])
        }.opacity(dim).animation(.easeInOut(duration: 0.15), value: dim)
    }
    private func headerHoldLatchChip(_ mode: EuclideousHoldLatchMode, label: String, width: CGFloat) -> some View {
        let active = holdLatchMode == mode
        return ZStack {
            // §5.1: off #2A2D34 / #AAB0BA · on #DFE3EA / #0D0F14; labels 11 pt heavy, 0.1 em.
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: active ? 0xDFE3EA : 0x2A2D34)).frame(height: 24)
            Text(label).font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.1 * 11)
                .foregroundColor(Color(hex: active ? 0x0D0F14 : 0xAAB0BA)).lineLimit(1)
        }
        .frame(width: width, height: 32)
        .contentShape(Rectangle())
        .onTapGesture { onSetHoldLatchMode(holdLatchMode == mode ? nil : mode) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label.capitalized)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
    // HEADER v2 §3.3/§3.4: a global PLAY-part MASTER — a gate across every lane. Triangle · "PLAY"/part-name · a 2×2 lane-pip grid.
    // An `AnyView`-returning leaf (the 1 MB extension-stack rule). The pips show which lanes' OWN part is on (state, not activity).
    private func headerMasterButton(isNotes: Bool) -> AnyView {
        let on = isNotes ? stackMaster : riffMaster
        let name = isNotes ? "STACK" : "RIFF"
        // §3.4 amended (Paul 2026-11-20): a pip lights only when the lane will ACTUALLY play that part — its part switch is on
        // AND the lane produces output (`euclideousLaneRunsInEngine`: hits > 0 or an inverted pattern, and the lane enabled).
        // A part-on lane with no hits plays nothing, so its pip reads as off (like a part-off lane), matching the VoiceOver value.
        let parts = (0..<4).map { i -> Bool in
            guard i < lines.count else { return false }
            // DRUM LANE STRIP (ferry 2026-12-01, §4.1): on a DRUM lane the masters gate PLAY DRUM (riffOn) / PLAY SWAP (notesOn) — read the RAW flag (a drum lane has no lit-note selection, so `euclideousNotesLayerIsOn` would read the stack pip off even when PLAY SWAP is on).
            let isDrum = lines[i].laneModeResolved == .drum
            let partOn = isDrum ? (isNotes ? lines[i].notesOnResolved : lines[i].riffOnResolved)
                                : (isNotes ? euclideousNotesLayerIsOn(lines[i]) : lines[i].riffOnResolved)
            return partOn && euclideousLaneRunsInEngine(lines[i])
        }
        // PLAY STACK (Paul 2026-11-20): a lane with NO ranks selected shows an EMPTY pip (not the off-outline) — nothing for its stack to play, so it must not read as enabled.
        let pips: [EuclideousMasterPip]
        if isNotes {
            // DRUM LANE STRIP §4.1: a DRUM lane's "stack" is its SECOND drum — it has something to play iff SWAP is on (not a lit-note selection).
            let hasRanks = (0..<4).map { i in i < lines.count && (lines[i].laneModeResolved == .drum ? lines[i].swapOnResolved : euclideousNotesHaveSelection(lines[i])) }
            pips = euclideousStackMasterPips(master: on, parts: parts, hasRanks: hasRanks)
        } else {
            pips = euclideousMasterPips(master: on, parts: parts)
        }
        let nameC = on ? Color(hex: 0xF2F4F7) : Color(hex: 0x8A909A)
        return AnyView(
            HStack(spacing: 0) {
                // Paul 2026-11-20: the word "PLAY" is gone — the play glyph already says it, and its second label line was the main source of the cramping. The part name is now ONE bigger line, vertically centred, and the icon is the system play glyph (filled when on, grey when off).
                Image(systemName: "play.fill").font(.system(size: 12, weight: .semibold)).foregroundColor(on ? Color(hex: 0xF2F4F7) : Color(hex: 0x8A909A))
                Spacer().frame(width: HM.sp8)
                Text(name).font(.system(size: 13, weight: .heavy, design: .monospaced)).tracking(0.1 * 13).foregroundColor(nameC)
                Spacer(minLength: 0)
                VStack(spacing: 2) {   // §3.3: lane 1,2 over 3,4 (Paul 2026-11-20: tighter — smaller pips)
                    HStack(spacing: 2) { headerMasterPip(pips[0], lane: 0); headerMasterPip(pips[1], lane: 1) }
                    HStack(spacing: 2) { headerMasterPip(pips[2], lane: 2); headerMasterPip(pips[3], lane: 3) }
                }
            }
            .padding(.horizontal, 16)   // §11 tunable (Paul 2026-11-20: bumped 12 → 16 so the triangle and pips aren't crammed against the edges — the central flex space absorbs it, the 124 outer width is unchanged so the layout pins hold)
            .frame(width: 124, height: 24)
            .background(RoundedRectangle(cornerRadius: 9).fill(on ? Color(hex: 0x2A2D34) : Color.clear))   // §3.4 on fill / off 1 pt inner border
            .overlay(on ? nil : RoundedRectangle(cornerRadius: 9).strokeBorder(Color(hex: 0x2A2D34), lineWidth: 1))
            .frame(height: HM.rowH).contentShape(Rectangle())
            // HEADER MASTER SOLO (Paul 2026-11-21): a TAP still toggles the master; a press-and-hold (≥ 0.3 s, the house convention) momentarily
            // solos this PART across all four lanes — `onHeaderPartSoloHold(isNotes, down)` sets/clears the held part-solo bits. One gesture, no toggle on a hold.
            .overlay(EuclideousHeaderMasterTouch(
                onTapToggle: { if isNotes { onSetStackMaster(!on) } else { onSetRiffMaster(!on) } },
                onHold: { down in onHeaderPartSoloHold(isNotes, down) }))
            // HEADER MASTER SOLO (Paul 2026-11-21): while the OTHER master is held (this part solo-silenced across every lane), this button dims to 42 % — the clearest "this part is held silent" signal, right at the finger. Opacity doesn't affect hit-testing, so the tap/hold still works.
            .opacity(partGloballySilenced(part: isNotes ? 1 : 0) ? EuclideousLaneDimStyle.opacity : 1)
            .animation(.easeInOut(duration: EuclideousLaneDimStyle.easeSeconds), value: partGloballySilenced(part: isNotes ? 1 : 0))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Play \(isNotes ? "stack" : "riff"), all lanes")
            .accessibilityHint("Double tap to toggle; touch and hold to solo this part")
            .accessibilityValue(euclideousMasterVoiceOverValue(master: on, parts: parts))
            .accessibilityAddTraits(.isButton)
        )
    }
    private func headerMasterPip(_ look: EuclideousMasterPip, lane: Int) -> some View {   // §3.4: filled in the lane's colour (100 % / 30 %) or an outline (45 %); hidden from VoiceOver (§10.5)
        let c = lane100(laneAccents[lane % laneAccents.count])
        // Paul 2026-11-20: the four pips shrank 9 → 7; a no-ranks STACK lane draws EMPTY (a clear 7×7 spacer, keeping the 2×2 layout) so it reads as not enabled.
        switch look {
        case .filled(let o): return AnyView(RoundedRectangle(cornerRadius: 2).fill(c.opacity(o)).frame(width: 7, height: 7))
        case .outline: return AnyView(RoundedRectangle(cornerRadius: 2).strokeBorder(c.opacity(0.45), lineWidth: 1.2).frame(width: 7, height: 7))
        case .empty: return AnyView(Color.clear.frame(width: 7, height: 7))
        }
    }
    // MARK: UTILITIES — PLAY RIFF / PLAY STACK masters, presets, reel, settings (swing removed — HEADER v2 §6.4)
    private func headerUtilities(_ layout: EuclideousHeaderLayout) -> some View {
        let target = layout.compact ? HM.compactTarget : HM.target
        return HStack(spacing: 0) {
            // HEADER v2 §3.1: PLAY RIFF · sp6 · PLAY STACK · sp14 · sessions · settings. The masters lead the right group.
            headerMasterButton(isNotes: false)
            Spacer().frame(width: 6)
            headerMasterButton(isNotes: true)
            Spacer().frame(width: 14)
            Image(systemName: "folder").font(.system(size: 18, weight: .medium)).foregroundColor(headerDim)
                .frame(width: target, height: HM.rowH).contentShape(Rectangle())
                .onTapGesture { settingsOpen = false; harmonyOpen = false; hocketPopupOpen = false; onOpenPresets() }   // §2.1: opening it closes the other overlays first
                .accessibilityLabel("Presets").accessibilityAddTraits(.isButton)
            // SWING REMOVED (HEADER v2 §6.4, Paul 2026-11-19): the "metronome"-glyph swing button + its popover are gone;
            // the `swing` document field and its engine path are untouched (old sessions keep their swing).
            // REEL (2026-10-23): the pass browser / MIDI recorder. DEV-only (`euclideousReelVisible`): hidden in release.
            if euclideousReelVisible { reelHeaderButton(target: target) }
            // FOURFOLD SETTINGS (2026-10-15 ferry §1): the × (xmark) LEAVES the header — its old job (back to
            // the workbench) moves to the sheet footer's WORKBENCH link (§7.1). UTILITIES is now 4 icons (SWING joined
            // it 2026-10-17, REEL 2026-10-23 — `euclideousHeaderGroupWidths` carries the real count).
            Image(systemName: "gearshape").font(.system(size: 18, weight: .medium)).foregroundColor(settingsOpen ? Color(hex: 0x0D0F14) : headerDim)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(settingsOpen ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))
                .animation(.easeInOut(duration: 0.15), value: settingsOpen)
                .frame(width: target, height: HM.rowH).contentShape(Rectangle())
                .onTapGesture {
                    if !settingsOpen { closeAllOtherOverlays() }
                    settingsOpen.toggle()
                }
                .accessibilityLabel("Settings").accessibilityAddTraits(.isButton).accessibilityAddTraits(settingsOpen ? .isSelected : [])
        }
    }
    /// HOCKET (2026-10-27) §1: the header's HOCKET button — a text pill before the presets button (44 pt target, 30 pt drawn, radius 7, 12 pt side padding, 10 pt heavy at 0.08 em), its three looks from the pure
    /// `hocketButtonLook`. An `AnyView`-returning leaf like the page's other header additions (the 1 MB stack rule). Opening the pop-up closes every other overlay; a tap on it again closes it. Not an undo step.
    private var hocketHeaderButton: AnyView {
        let lit = hocketRules.filter { $0.isLit }.count
        let look = hocketButtonLook(litRules: lit, open: hocketPopupOpen)
        let label = hocketButtonLabel(litRules: lit)
        let face = Font.system(size: HocketButtonMetrics.fontSize, weight: .heavy, design: .monospaced)
        let track = HocketButtonMetrics.tracking * HocketButtonMetrics.fontSize
        let ink = Color(hex: look.text.hex)
        return AnyView(
            (Text(label.word).font(face).tracking(track).foregroundColor(ink) + Text(label.count ?? "").font(face).tracking(track).foregroundColor(ink.opacity(hocketButtonCountOpacity)))
                .lineLimit(1).fixedSize()
                .frame(width: HocketButtonMetrics.width(litRules: lit), height: HocketButtonMetrics.height)
                .background(RoundedRectangle(cornerRadius: HocketButtonMetrics.radius).fill(Color(hex: look.fill.hex).opacity(look.fill.alpha)))
                .overlay(look.borderWidth > 0 ? AnyView(RoundedRectangle(cornerRadius: HocketButtonMetrics.radius).strokeBorder(Color(hex: look.border.hex), lineWidth: look.borderWidth)) : nil)
                .frame(width: HocketButtonMetrics.width(litRules: lit), height: HM.rowH).contentShape(Rectangle())
                .onTapGesture {
                    if !hocketPopupOpen { closeAllOtherOverlays(); settingsOpen = false; hocketShowing = 0 }   // §2.1 / §2.4: opening it closes the settings sheet and the other pop-ups, and it opens on R1
                    hocketPopupOpen.toggle()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HocketAX.buttonLabel).accessibilityValue(HocketAX.buttonValue(litRules: lit)).accessibilityHint(HocketAX.buttonHint)
                .accessibilityAddTraits(.isButton).accessibilityAddTraits(hocketPopupOpen ? .isSelected : [])
        )
    }
    /// The REEL icon + its touch target. An `AnyView`-returning leaf like the page's other additions: it kept `headerUtilities`' DEBUG frame flat on the 1 MB extension stack (+0.6 KB inline, measured).
    private func reelHeaderButton(target: CGFloat) -> AnyView {
        AnyView(
            EuclideousReelIcon(recording: reelRecording)
                .frame(width: target, height: HM.rowH).contentShape(Rectangle())
                .onTapGesture { closeAllOtherOverlays(); settingsOpen = false; onOpenReel() }   // §2.1: opening it closes the other overlays first
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(reelRecording ? "Reel, recording" : "Reel")
                .accessibilityHint("Opens the pass browser to hear and save what Fourfold played")
                .accessibilityAddTraits(.isButton)
        )
    }
    /// SWING popover (2026-10-17): the SAME compact scrim-less anchored-card chrome as `resetPopupCard`
    /// (reused, not reinvented). Range 50...75 matches `SceneState.swing` exactly (§4 v2.3) — dragging to
    /// the slider's own minimum IS "straight," so the readout names it rather than showing a bare "50".
    // HEADER v2 §6.4 (2026-11-19): swingPopupCard removed with the swing header button. `swing`/`onSetSwing` stay wired to the engine (untouched).
    /// §2.1: "one overlay at a time: opening the key pill, the chord grid or presets closes the sheet first,
    /// and opening the sheet closes them" — this half of that rule (closing the OTHER three before the sheet
    /// opens); the sibling trigger points (key pill, chords segment, the folder/presets icon) each call this
    /// too before opening their own overlay. No existing "one overlay at a time" coordination to extend —
    /// every pop-up on this page toggles fully independently today, confirmed by reading each one first.
    private func closeAllOtherOverlays() {
        keyPopupOpen = false; chordsPopupOpen = false; resetPopupLane = nil; riffTabMenuLane = nil
        harmonyOpen = false; harmonyPopover = .none   // HARMONY: one overlay at a time (§4.1)
        hocketPopupOpen = false   // HOCKET (2026-10-27): the same
        playAsPopup = nil         // PLAY AS SEQUENCE (2026-11-08): the same
        notesChainPopup = nil; notesShiftPopup = nil; notesRepeatPopup = nil   // PLAY AS ROWS (2026-11-11 / amend 1): the ORDER/VOICES/SPREAD, SHIFT and REPEAT pop-ups
        commitOpenKitName(); kitEditor = nil; kitEditorIsDrumPicker = false; kitTemplatePickerOpen = false           // KIT SOURCE (§4.1): the same; KIT EDITOR V2 §2.1 commits a typed name first
        kitPickerLane = nil   // KIT CARD V2 §4.2: the standalone picker is one overlay at a time too
    }

    /// PER-LANE RESTART PRESETS popup (2026-10-15 ferry §6, replacing the 2026-10-14 ferry's plain OFF/
    /// 1/2/4/8 list): same outer card chrome as before (kept, not reinvented — §6 itself: "keep the existing
    /// popup's presentation... only the content changes," and this codebase's own standing "source wins
    /// over a screenshot measurement" rule applies here too, so the OUTER card's fill/border/radius/padding/
    /// width/shadow stay exactly what's already shipped; only the three rows inside are new). Picking a
    /// chip stamps `EuclidLine.restartMask` via the existing generic `edit`/`onEdit` funnel — the SAME path
    /// (and therefore the same undo-coalescing behaviour) a direct hand-edit during a hold already uses.
    private func resetPopupCard(_ lane: Int) -> some View {
        let mask = lane < lines.count ? lines[lane].restartMaskResolved : 0
        let len = max(1, min(8, lanesSeq.len))
        let label = euclideousRestartLabel(mask: mask, loopSteps: len)
        let accent = laneAccents[lane % laneAccents.count]
        func chip(_ title: String, width: CGFloat, selected: Bool, action: @escaping () -> Void) -> some View {
            Text(title).font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(selected)))
                .frame(width: width, height: 30)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(selected))))
                .contentShape(Rectangle())
                .onTapGesture(perform: action)
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("RESTART · LANE \(lane + 1)").font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .tracking(0.04).foregroundColor(Color(hex: 0xAAB0BA))
                Spacer()
                if label.unit == "PTS" {
                    Text("CUSTOM · \(label.value) PTS").font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundColor(Color(hex: 0xF2F4F7))
                        .padding(.horizontal, 4).frame(height: 14)
                        .background(RoundedRectangle(cornerRadius: 4).fill(lane20(accent)))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(lane100(accent), lineWidth: 1))
                }
            }
            .frame(height: 14)
            HStack(spacing: 4) {
                Text("EVERY").font(.system(size: 9, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                ForEach([1, 2, 4, 8], id: \.self) { n in
                    let selected = label.unit == "STEP" && label.value == "\(n)"
                    chip("\(n)", width: 30, selected: selected) {
                        onSetRestartMask(lane, euclideousStampMask(n))
                        resetPopupLane = nil
                    }
                }
                Text("STEP").font(.system(size: 9, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                Spacer(minLength: 8)
                chip("OFF", width: 38, selected: label.unit == "OFF") {
                    onSetRestartMask(lane, 0)
                    resetPopupLane = nil
                }
            }
            .frame(height: 30)
            Text("HOLD RESET + TAP STEPS = CUSTOM").font(.system(size: 9, design: .monospaced))
                .tracking(0.02).foregroundColor(Color(hex: 0x8A909A))
                .frame(height: 12)
        }
        .padding(8).frame(width: 256)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x22252C)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x3A3E47), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 8)
    }

    // MARK: - HARMONY (INPUTS + HARMONY ferry 2026-11-06): the page replaces the SOURCES panel, the old CHORDS pop-up and the CHORDS page
    // The page itself is `EuclideousHarmonyPage` (HarmonyPage.swift, frames from `euclideousHarmonyLayout`); this is only what it needs from here: the grid's playing column and the open / close wiring.
    private func chordsPageConfig(_ set: Int) -> ChordsAdvanceConfig { (set == 1 ? chordSets[min(1, chordSets.count - 1)] : chordSets[0]).chordsAdvanceConfig }
    /// The grid's current playing column (chordColumn — the engine's own); while stopped the beat is the frozen anchor's, which is "the column the next play would start on".
    private func chordsPagePlayingColumn(set: Int, beat: Double) -> Int {
        chordColumn(chordsPageConfig(set), beat: beat, schedule: restartScheduleSet, barBeats: clock.beatsPerBar)
    }
    /// HEADER v2 §4.4: the column the grid plays next (the dimmed token), from the same config.
    private func chordsPageNextColumn(set: Int, beat: Double) -> Int {
        euclideousChordNextColumn(chordsPageConfig(set), beat: beat, schedule: restartScheduleSet, barBeats: clock.beatsPerBar)
    }
    private func harmonyPageView(size: CGSize) -> some View {
        EuclideousHarmonyPage(size: size, keyRoot: keyRoot, keyType: keyType, plan: sourcePlan, heldNotes: sourceStatus.midiNotes, midiPlaying: sourceStatus.midiPlaying,
                              lines: lines, chordSets: chordSets, laneHex: [0xF25959, 0x59BFF2, 0xF2BF40, 0x8CD973], playing: clock.playing,
                              playingColumn: { set, beat in chordsPagePlayingColumn(set: set, beat: beat) }, beatAt: { walkTagBeat(at: $0) },
                              rows: $harmonyRows, popover: $harmonyPopover, pickOctave: $pickEditorOctave,
                              onSetKeyRoot: onSetKeyRoot, onSetKeyType: onSetKeyType, onEditChordSet: onEditChordSet, onSetPlan: onSetSourcePlan, onClose: { closeHarmony() })
    }
    /// 4.2: opening always starts on CHORDS with no popover open; the page is one overlay at a time with presets, settings and the hocket pop-up.
    private func openHarmony() { closeAllOtherOverlays(); harmonyRows = .chords; harmonyPopover = .none; harmonyOpen = true }
    private func closeHarmony() { harmonyOpen = false; harmonyPopover = .none }

    // LANE-CARD RESET-PROGRESS BACKGROUND FILL REMOVED (Paul 2026-10-12: "remove... the Euclid control
    // background effect") — the slow per-lane band that used to creep across a card as the RESET SPAN
    // window elapsed (`laneCardProgressFill`, + its own `TimelineView`) is gone entirely, ahead of the
    // incoming lane-footer redesign. `euclideousResetProgress`/`euclideousNoteViewSpanBeats` (the pure
    // Derivations functions it read) are untouched — they're still used elsewhere (the header's own
    // "IN n" RESET countdown) — only this one background-fill consumer is removed.

    /// LANE FOOTER STATES (2026-10-13, "footers inside the step cells" ferry — supersedes the separate
    /// `laneFooter` ROW this replaces; now a PURE computation, not a view) — one state per Euclid step, fed
    /// straight to `EuclidCometBar` so it can draw each step's own band INSIDE that step's own cell rect,
    /// rather than a second row underneath that needed its own hand-replicated alignment geometry. Reads
    /// the shared `euclideousLapHitSteps`/`euclideousRiffLapBaseline`/`euclideousRiffCyclePrediction`/
    /// `euclideousFooterStates` pure functions (Derivations.swift) fresh every time this view's body runs —
    /// SwiftUI only re-evaluates it when one of `line`/`riff`/`riffWalkState` actually changes, which is
    /// exactly "recompute... whenever settings... change" (Prediction rule 1) without a hand-rolled cache.
    /// THE LANE STRIP's plan (LANE STRIP ferry 2026-10-21 — replaces the footer bands, the NOTES-tab pips and the grey fill; the footers' own per-hit functions now drive the riff track and the key
    /// row). Worked out per body: the rhythm's hits and the pass the footers show (`euclideousFooterPass` — the lap that contains the UI clock at this body's evaluation, whose riff columns come from the
    /// engine's own walk), the footers' states for it (`euclideousFooterStates`), then `euclideousStripHits` turns them into chips, gaps and keys. A FOLLOW lane plays its PARTNER's pattern and step count,
    /// so everything is predicted from that — the same finished buffer the engine and the step bar use (`euclideousEffectivePattern`).
    /// RATE ferry (2026-11-12): the lane's speed-override map for the DISPLAY mirrors (comet / strip / footer), built from the lane's strip + the cfg's rate + the rhythm origin at `beat`. nil ⇒ no override ⇒ the readers are byte-identical. The same shape the Router builds per window.
    private func euclideousDisplayRateMap(_ idx: Int, cfg: EuclideousWalkLaneConfig?, beat: Double) -> EuclideousRateMap? {
        guard let cfg, idx >= 0, idx < lines.count, cfg.sub > 0 else { return nil }
        let strip = euclideousLaneRateStrip(line: lines[idx])
        guard strip.active else { return nil }
        let origin = cfg.chains.hasRhythmRestarts ? cfg.chains.rhythmOriginBeat(beat) : 0
        return EuclideousRateMap(active: true, strip: strip, originBeat: origin, sub: cfg.sub, beatsPerBar: clock.beatsPerBar)
    }
    /// The lane's display tick at `beat` — its elapsed step under an override (the synthetic tick the engine uses), else floor(beat/sub).
    private func euclideousDisplayLaneTick(_ map: EuclideousRateMap?, beat: Double, sub: Double) -> Int64 {
        if let map, map.active { return map.laneStep(hostBeat: beat) + Int64((map.originBeat / sub).rounded(.down)) }
        return Int64((beat / sub).rounded(.down))
    }
    /// `lightweight` (PERF 2026-11-18): skip the two parts of the plan that ONLY the lane card's own strip reads — the §5
    /// predicted-stack-rank prediction (`euclideousStripStackRanks` → `euclideousNotesHitPitches` per hit, read only by
    /// `LaneStripBandPainter`) and the per-rank VoiceOver phrase (`euclideousStripHitsPhrase`, read only by the strip's
    /// `accessibilityValue`). `mixStripFeed`'s consumers (the riff-panel stack dots, the MIX strips) use only `legs`/`cfg`/
    /// timing, so they pass `true` and never pay for those — cutting that cost from ~8–12 builds a body eval to the 4 cards.
    /// EUCLID FROM §8.1: the line a "what-the-lane-plays" surface (the lane strip and, via `plan.cfg`, the riff arrows) should
    /// use for `planLane` — the effective (inherited) pattern while following, else the given fallback. One substitution feeds
    /// the strip AND the arrows because both read `laneStripPlan(...).cfg`.
    private func euclideousDisplayLine(_ planLane: Int, _ fallback: EuclidLine) -> EuclidLine {
        (planLane >= 0 && planLane < lines.count && euclideousEuclidRoot(lines, planLane).root != planLane) ? euclideousEffectiveLine(lines, planLane) : fallback
    }
    private func laneStripPlan(_ idx: Int, _ line: EuclidLine, lightweight: Bool = false) -> EuclideousStripPlan {
        // LISTEN REBUILT (2026-10-23): SHADOW and ECHO both pause RIFF+NOTES whole (§7, §9.9's `borrowedTabs`) —
        // so the strip's own riff/notes track is ignored under either, not SHADOW alone.
        let shadowed = phaseLines[idx].listenPitchResolved == .shadow
        let layerOn = euclideousNotesLayerIsOn(line) && !shadowed   // a borrowing lane's own riff and lit notes are ignored entirely (LISTEN §6)
        let playsRiff = euclideousLanePlaysRiff(line)
        let grey = !shadowed && euclideousNotesGreyFooters(riffOn: line.riffOnResolved, notesLayerOn: layerOn, when: line.notesWhenResolved)
        let follow = euclideousEffectivePattern(lane: idx, lines: phaseLines).flatMap { $0.followsPartner ? $0 : nil }
        let steps = follow?.n ?? max(2, min(16, line.steps))
        let walkCfg = riffWalkConfig(idx)
        // RHYTHM POLISH: a lane with a fractional OFFSET and/or a fine TILT is predicted from the engine's TICK-SPACE layout (the walk config's), each hit in the box its start time falls in
        let timed = walkCfg.flatMap { $0.timing.isNone ? nil : $0 }
        let dispDir = euclideousLaneDisplayDirection(lane: idx, lines: phaseLines)   // a lane borrowing RHYTHM plays FWD whatever its own (paused) DIRECTION field holds
        let hitSteps = timed.map { euclideousLapHitSteps(layoutCells: $0.buf, n: steps, dir: dispDir) }
            ?? follow.map { euclideousLapHitSteps(buf: Array($0.buf.prefix($0.n)), dir: dispDir) }
            ?? euclideousLapHitSteps(pulses: line.pulses, steps: steps, rotate: line.rotate,
                                      tilt: line.tiltResolved, patternMiss: line.patternMissResolved,
                                      customHits: line.customHitsResolved(steps), dir: dispDir)
        let cfg = (playsRiff || grey || layerOn) ? walkCfg : nil   // the walk's facts: the pass, REPEAT's lookback and the keys' count k need them; a plain lane needs none
        let stripBeat = lanesMusicalBeat(real: walkTagBeat(at: Date()))
        let stripRate = euclideousDisplayRateMap(idx, cfg: cfg, beat: stripBeat)   // RATE: the comet strip / footer follow the sped-up lane during a run
        var prediction: [Int]? = nil
        var polyOrdinals: [Int64]? = nil
        var lapStartTick: Int64? = nil
        if playsRiff || grey {
            let ws = idx < riffWalkState.count ? riffWalkState[idx] : Int64(0)
            let pass = euclideousFooterPass(line: line, cfg: cfg, hitSteps: hitSteps, lapSteps: steps, liveOrd: ws, nowBeat: stripBeat, dir: dispDir, rate: stripRate)
            prediction = pass.prediction; lapStartTick = pass.lapStartTick; polyOrdinals = pass.ordinals
        } else if layerOn, let cfg {
            lapStartTick = euclideousLapStart(cfg: cfg, beat: stripBeat, rate: stripRate)?.lapStartTick   // the keys' count k needs the pass's ticks even with the riff off
        }
        // RIFF SOURCE ferry (§9): a READER's strip shows the column it BORROWS from its source — not its own (inert) walk. Replace each
        // predicted hit's column with position(source, that hit's beat) + 1 (the 1-based column the footers use), the SAME
        // `euclideousRiffSourceColumn` the Router strikes from; a nil borrow (the source has no hit yet, §7.3) becomes column 0 — a
        // rhythm hit that strikes no riff note (no chip), the notes layer still runs. MONO only (the lookup is nil under POLY); the
        // reader's own RHYTHM (`hitSteps`) is untouched. On-rest REPEAT's repeated note on a reader is still the own-walk look (§7.6, device-owed).
        if let lst = lapStartTick, let cfg, var p = prediction, let bc = riffSourceColumn0(idx) {
            for i in hitSteps.indices where i < p.count { p[i] = bc(Double(lst + Int64(hitSteps[i].tick)) * cfg.sub).map { $0 + 1 } ?? 0 }
            prediction = p
        }
        // riff off with nothing lit: every step is a `.miss` ("nothing will sound"); a hit an FX TIE cell applies to reads as a hit on a tied rest
        let ranks = effectiveGridRanks
        var pattern = [Bool](repeating: false, count: steps)
        for hs in hitSteps where hs.bufIdx >= 0 && hs.bufIdx < steps { pattern[hs.bufIdx] = true }
        let notes: EuclideousStripNotes? = layerOn
            ? EuclideousStripNotes(layerOn: true, when: line.notesWhenResolved, chance: line.notesChanceResolved, way: line.notesPlayAsResolved, list: notesPlayList(line), lane: idx) : nil
        var legs = euclideousStripLegs(pattern: pattern, hitSteps: hitSteps, prediction: prediction, lapSteps: steps, ranks: ranks, anyLit: layerOn, fxTieColumns: riffPoly ? 0 : euclideousFXTieColumns(fx, line: line, lane: idx),   // POLY: the FX rows are off
                                       pingPong: dispDir == .pingpong, riffPlays: playsRiff, grey: grey, onRest: riffPoly ? .skip : line.riffOnRestResolved, cfg: cfg, lapStartTick: lapStartTick,   // POLY: ON REST is SKIP — no hollow REPEAT chip on a silent column
                                       notes: notes, poly: polySnap, polyOrdinals: polyOrdinals,
                                       swapOn: line.laneModeResolved == .drum && line.swapOnResolved,   // DRUM SWAP §4: mark the hits the swap takes; shares the engine's euclideousSwapActive
                                       swapMask: euclideousSwapPattern(hits: line.swapHitsResolved, of: line.swapOfResolved, offset: line.swapOffsetResolved, custom: line.swapCustomResolved), swapOf: line.swapOfResolved,
                                       swapLayer: line.swapModeResolved == .layer,   // AMENDMENT 1 §4.1: LAYER → filled + white border; SWAP → hollow
                                       swapNote: Int(line.swapNoteResolved(lane: idx)),   // DRUM SWAP VISUAL §2: the chip's number
                                       name: stripNoteName)
        // VoiceOver (§6): read the sweep the lane is on at this body (PING-PONG has two); the note at a written rank is the riff grid's row name, a pitch is spoken as the NOTES tab's keys speak it
        var nowLeg = 0
        if legs.count > 1, let cfg, let lapStartTick { nowLeg = euclideousStripLegIndex(raw: Double(euclideousDisplayLaneTick(stripRate, beat: stripBeat, sub: cfg.sub) - lapStartTick), n: steps, legCount: legs.count) }
        let pool = riffLivePool
        // PERF (2026-11-18): the VoiceOver phrase (per-rank note-name strings) is only read by the lane card strip — skip it for the lightweight (stack-dots / MIX) callers.
        let phrase: String
        if lightweight { phrase = "" } else {
            let extended = euclideousGlobalPoolExtended(sortedRaw: pool.map { Int($0) })
            phrase = euclideousStripHitsPhrase(hits: legs[min(nowLeg, legs.count - 1)].hits,
                                               spokenRank: { r in
                                                   guard r >= 1, r <= extended.count, (0...127).contains(extended[r - 1]) else { return nil }
                                                   return euclideousAccessibleDisplayNoteName(UInt8(extended[r - 1]), source: noteSource, pool: pool, keyRoot: keyRoot, keyType: keyType)
                                               },
                                               spokenPitch: { p in
                                                   (0...127).contains(p) ? euclideousAccessibleDisplayNoteName(UInt8(p), source: noteSource, pool: pool, keyRoot: keyRoot, keyType: keyType) : "no note"
                                               })
        }
        // ALT §5.9: while running, a lane with an active override outlines the current pass's hit cells that play in the alt state (white). Empty otherwise ⇒ the strip is byte-identical on every other lane and tab. The per-step tick is the lap start + the buf index (a device-owed indicator; FILL's extra in-region firings aren't modelled).
        var altHitSteps: Set<Int> = []
        if line.usesAlt, let cfg, let lapStartTick, euclideousLaneIsRunning(transportPlaying: clock.playing, line: line) {
            for hs in hitSteps where hs.bufIdx >= 0 && hs.bufIdx < steps {
                let tick = lapStartTick + Int64(hs.bufIdx)
                if euclideousAltStateAtTick(line: line, cfg: cfg, tick: tick, beat: Double(tick) * cfg.sub, barBeats: clock.beatsPerBar).isAlt { altHitSteps.insert(hs.bufIdx) }
            }
        }
        // PLAY BUTTONS RAIL+NOTE §5 (Paul 2026-11-16): fill each hit's PREDICTED stack ranks — the engine's own notes-pitch
        // prediction → pool ranks — so the footer draws a real chip on every upcoming stack hit, like the riff. MONO only;
        // a POLY lane / predicted-silent hit stays empty ⇒ the #2B2D33 placeholder.
        if layerOn && !lightweight {   // PERF (2026-11-18): the predicted ranks are read only by the lane card strip — skip for the lightweight callers
            let poolInts = pool.map { Int($0) }
            for l in 0..<legs.count {
                let pr = euclideousStripStackRanks(line: line, pool: poolInts, cfg: cfg, hits: legs[l].hits, lapStartTick: lapStartTick, lane: idx, ranks: ranks, poly: riffPoly ? polySnap : nil)
                for i in 0..<legs[l].hits.count where i < pr.count { legs[l].hits[i].predictedStackRanks = pr[i] }
            }
        }
        // DRUM LANE STRIP (ferry 2026-12-01, §3.1): on a DRUM lane the top row shows the ROLE every hit plays — rank 4 + the Y-axis
        // INTENSITY shift (the DRUM GRID pad UI is not built yet, so the Y axis is its default INTENSITY; `drumPadYValue` nil ⇒ rank 4).
        // The STORED role (not the amd-2 lonely-hit demote — "display keeps the real role"). INTENSITY floors at rank 1 ⇒ never nil here.
        let isDrumLane = line.laneModeResolved == .drum
        let drumRole: EuclideousDrumRole? = isDrumLane
            ? euclideousDrumPlayedRank(intensityShift: euclideousDrumIntensityShift(step: line.drumPadYValue ?? euclideousDrumPadNeutralStep(.intensity)))
                .map { line.ladderRolesResolved[max(0, min(7, $0 - 1))] }
            : nil
        // `riffPlays` gates the riff's active indicators (the current chip + the STACK-grid arrow `riffGhost`), so it must fold in the header PLAY RIFF master —
        // "stop riff" (riffMaster off) silences the riff on every lane, so its walk is not running. The band's `riffPartOn` carries the master separately (above).
        return EuclideousStripPlan(legs: legs, sweepLength: steps, cfg: cfg, lapStartTick: lapStartTick, riffPlays: playsRiff && !(noteSource == .midi && pool.isEmpty) && riffMaster, shadowed: shadowed, hitsPhrase: phrase, hocketRules: hocketRules, hocketLive: hocketLive, lane: idx,
                                   notesGaps: line.notesGapsResolved,   // STACK WHEN §6.1: the footer places a gap stack under its own step
                                   // The band ("the line along the bottom") is an ACTIVE indicator — it shows only when the part would SOUND, so it must fold in the header
                                   // PLAY RIFF / PLAY STACK master exactly as the engine does (`laneSounds(L.riffOnResolved, p.riffMaster)` / `…(notesOnResolved, p.stackMaster)`,
                                   // Router.swift:6358/6365). Without this, "stop stack" (stackMaster off) left the stack band drawn so the lane looked like it was still running.
                                   riffPartOn: laneSounds(!euclideousMixLayerIsOff(line, notes: false), riffMaster), notesPartOn: laneSounds(!euclideousMixLayerIsOff(line, notes: true), stackMaster), altHitSteps: altHitSteps,
                                   displayScale: pageFitScale,   // LANE STRIP CLARITY §1.1: the strip's slim decision is on-screen width
                                   riffSourceColor: riffSourceColorRGB(idx),   // RIFF SOURCE §9: a reader's chips wear its source lane's colour
                                   drum: isDrumLane, drumRole: drumRole, playDrumOn: line.riffOnResolved, playSwapOn: line.notesOnResolved)   // DRUM LANE STRIP §3
    }
    /// A pitch named the way the riff grid names its rows (`riffNoteLabelColumn`): C4, A♭3 — spelled relative to what is held for MIDI IN / CHORDS, from the key for KEY.
    private func stripNoteName(_ p: Int) -> String {
        guard (0...127).contains(p) else { return "\u{2013}" }
        return euclideousDisplayNoteName(UInt8(p), source: noteSource, pool: riffLivePool, keyRoot: keyRoot, keyType: keyType)
    }
    /// The lane's play list (6.5) against the pool the riff grid's name column reads — what the NOTES tab's keys and the strip's key labels both name.
    private func notesPlayList(_ line: EuclidLine) -> EuclideousNotesList {
        let pool = riffLivePool
        return euclideousNotesPlayList(order: line.litOrderResolved, poolCount: pool.count, receivedOnly: line.notesReceivedOnlyResolved) { rank in
            riffResolve(rank: rank, oct: 0, n: pool.count, wrap: .fold, asc: { Int(pool[$0]) })
        }
    }
    /// 1.4 / 1.6: which step's chip is lane `idx`'s current one at UI beat `beat` — the chip of the hit its riff arrow shows (the same walk plan the arrow reads, per frame; TIE stays on the tied note).
    /// nil while the lane or the transport is stopped, before its first hit of the pass, with the riff off, and while MIDI IN holds nothing (the arrows are suppressed then too).
    private func stripCurrentStep(_ idx: Int, plan: EuclideousStripPlan, beat: Double) -> EuclideousStripCurrent? {
        guard plan.riffPlays, let cfg = plan.cfg, idx < lines.count, idx < riffPositions.count, clock.playing, lines[idx].enabledResolved else { return nil }
        let ord: Int64? = idx < riffWalkState.count ? riffWalkState[idx] : nil
        guard let tp = euclideousWalkTagPlan(cfg: cfg, ranks: effectiveGridRanks, beat: beat, secondsPerBeat: 60.0 / max(1.0, clock.tempo), polledStep: riffPositions[idx], running: true,
                                             polledOrdinal: ord, poly: polySnap) else { return nil }
        let arrow = euclideousLaneArrowState(lane: idx, cfg: cfg, plan: tp, polledOrdinal: ord ?? 0)
        return euclideousStripCurrentStep(cfg: cfg, landedTick: tp.landedTick, passLapStartTick: plan.lapStartTick, arrowStaysOnTiedNote: tp.seatIsRest && !arrow.hollow, legs: plan.legs)
    }
    /// STACK GRID RIFF ARROW ferry (2026-11-12) §1 — the whole CURRENT CHIP lane `idx`'s riff is reading NOW (its column, written rank, REPEAT), for the STACK grid's arrow. Built from the SAME strip plan + `euclideousStripCurrentStep`
    /// the lane strip reads (via `euclideousStripCurrentChip`), so the grid arrow and the strip's current chip are ONE state (§1.3). nil when there is no current chip (stopped, riff off, a SKIP rest, another pass). REPLACES `riffGhostRank`.
    private func riffGhost(_ idx: Int, beat: Double) -> EuclideousStripChip? {
        guard idx >= 0, idx < lines.count else { return nil }
        // PERF (2026-11-18): this runs one plan PER LANE PER FRAME on the STACK tab and reads only riffPlays/cfg/lapStartTick/legs — lightweight skips §5 + the VoiceOver phrase.
        let plan = laneStripPlan(idx, euclideousDisplayLine(idx, idx < phaseLines.count ? phaseLines[idx] : lines[idx]), lightweight: true)
        // STACK GRID RIFF ARROW §1 (Paul 2026-11-22): the arrow shows only while the riff is actually SOUNDING — the lane plays the riff
        // AND is RUNNING (transport on, PLAY RIFF on, HITS > 0 — the main riff-grid arrows' own `euclideousLaneArrowShows`/`euclideousLaneIsRunning`
        // gate, which `clock.playing && enabledResolved` alone did not cover), AND it is not MUTED (the LANES grid at this beat) or solo-silenced
        // on its RIFF part. A stopped / zero-hit / muted lane sounds no riff, so it shows no arrow (the main grid DIMS a muted arrow — here it hides,
        // matching the STACK grid's sounding cells, which vanish when muted because their feed carries no `outs`).
        guard plan.riffPlays, let cfg = plan.cfg, idx < riffPositions.count,
              euclideousLaneIsRunning(transportPlaying: clock.playing, line: lines[idx]),
              euclideousLaneAudible(beat: lanesMusicalBeat(real: beat), cells16: cfg.muteCells, unitBeats: cfg.muteUnitBeats),
              !partSoloSilenced(idx, part: 0) else { return nil }
        let ord: Int64? = idx < riffWalkState.count ? riffWalkState[idx] : nil
        guard let tp = euclideousWalkTagPlan(cfg: cfg, ranks: effectiveGridRanks, beat: beat, secondsPerBeat: 60.0 / max(1.0, clock.tempo), polledStep: riffPositions[idx], running: true, polledOrdinal: ord, poly: polySnap) else { return nil }
        let arrow = euclideousLaneArrowState(lane: idx, cfg: cfg, plan: tp, polledOrdinal: ord ?? 0)
        let chip = euclideousStripCurrentChip(cfg: cfg, landedTick: tp.landedTick, passLapStartTick: plan.lapStartTick, arrowStaysOnTiedNote: tp.seatIsRest && !arrow.hollow, legs: plan.legs)
        return scrubGhostChip(chip)   // Scrub §5.4: under a riff hold the STACK grid's riff arrow shows the held rank/column
    }
    /// Scrub §5.4 — the STACK grid's riff arrow (a strip chip) under a riff hold: the held rank/column, so it appears on the row the hit played. No hold ⇒ unchanged.
    private func scrubGhostChip(_ chip: EuclideousStripChip?) -> EuclideousStripChip? {
        guard let chip, riffColumnHold != 0 || riffRankHold != 0 else { return chip }
        let src = euclideousRiffHitSource(naturalColumn: chip.column + 1,
                                          rawRankAtColumn: { c in (c - 1) >= 0 && (c - 1) < effectiveGridRanks.count ? effectiveGridRanks[c - 1] : 0 },
                                          columnHold: riffColumnHold == 0 ? nil : riffColumnHold,
                                          rankHold: riffRankHold == 0 ? nil : riffRankHold)
        let isRest = src.rank == 0
        return EuclideousStripChip(rank: isRest ? chip.rank : src.rank, column: src.column - 1, hollow: isRest, grey: chip.grey)
    }

    /// The card's TOP ROW — the play tile, the comet strip and the SOLO tile — shared by the front (PATTERN) and the back (MIX): the same view in the same place, so a flip never moves it.
    private func laneCometRow(_ idx: Int, line: EuclidLine, accent: Color, innerWidth: CGFloat, stripPlan: EuclideousStripPlan, soloDimContent: Bool, flipping: Bool = false) -> AnyView {
        AnyView(laneCometRowBody(idx, line: line, accent: accent, innerWidth: innerWidth, stripPlan: stripPlan, soloDimContent: soloDimContent, flipping: flipping))
    }
    @ViewBuilder private func laneCometRowBody(_ idx: Int, line: EuclidLine, accent: Color, innerWidth: CGFloat, stripPlan: EuclideousStripPlan, soloDimContent: Bool, flipping: Bool = false) -> some View {
        // LISTEN TAB: a FOLLOW lane PLAYS its partner's pattern, at the partner's rate — so its bar shows THAT (lit cells in the
        // partner's colour, faded; the comet sweeping at the partner's pace) and its bar gestures edit the PARTNER, the thing it
        // is following (2026-10-16). SHADOW keeps its footer-height partner-colour band (see `EuclidLaneBox`).
        let followIdx = euclideousRhythmBorrowPartner(lane: idx, lines: phaseLines)
        let gestureLane = euclideousRhythmGestureTarget(lane: idx, lines: lines)
        let followEff = followIdx != nil ? euclideousEffectivePattern(lane: idx, lines: phaseLines) : nil
        let listenFollowTint: Color? = followIdx.map { laneAccents[$0 % laneAccents.count] }   // the partner's colour: the lit cells + the badge dot
        let listenShadowTint: Color? = phaseLines[idx].listenPitchResolved == .shadow ? laneAccents[line.listenSourceResolved(ownLane: idx) % laneAccents.count] : nil
        // LANES GRID: the lane's own grid, resolved exactly as the engine resolves it, so the card's comet / flashes follow the rhythm origin and a
        // lane the grid has muted dims. Both stay nil for a lane with no restart marks / no mute, leaving its card byte-identical.
        let gridView = euclideousLaneGridView(lines: lines, lane: idx, legacy: lanesSeq, defaultRateBeats: 0.25, beatsPerBar: clock.beatsPerBar)
        let cardMuteCells = gridView.grid.muteCells, cardMuteUnit = gridView.muteUnitBeats
        // RESTART CHAINS (ferry 2026-10-19): `.off` (both FREE) during the brief pre-first-resync window,
        // the same safe default the Router and the walk mirror fall back to — this lane's OWN chains
        // regardless of FOLLOW (mirrors the old grid's lookup, which also read `line` not the partner).
        let cardChains = euclideousLaneRestartChains(line: line, lane: idx, barBeats: clock.beatsPerBar, lapBeats: Double(gridView.cycleLen) * gridView.sub, scheduleSet: restartScheduleSet)   // RESTART UNITS: the one resolver (`.off` until the chains are pinned), with the lane's schedule
        // LANE STRIP BANDS §5: the lane's faint CC trace — the first emitter it routes to with CC on (§5.1), the one-bar curve from the CC tab's own emitterCCTrace (no second derivation). ccLaneHits×4 runs only when a source exists.
        let ccInput: EuclideousStripCCInput? = {
            // §5.7 + leak fix (2026-11-12): a lane that cannot emit shows no CC. The engine sends CC only from a lane that MAY
            // STRIKE (enabled, not solo-silenced) on a part that is ON (Router `ccLaneStaticMask` / `ccLaneRoutes`), so the strip
            // must gate the same way — an off part "routes nowhere" (§5.1), and a disabled or solo-silenced lane routes nowhere at all.
            guard stripCCOn, line.enabledResolved, !soloDimContent else { return nil }
            let mask = (euclideousMixLayerIsOff(line, notes: false) ? 0 : line.riffOutMaskResolved(lane: idx))
                     | (euclideousMixLayerIsOff(line, notes: true) ? 0 : line.notesOutMaskResolved(lane: idx))
            var ccMask: UInt8 = 0; for o in 0..<4 where emitterCCs[output: o, slot: 0].on { ccMask |= UInt8(1) << UInt8(o) }
            guard let src = laneCCSourceEmitter(routed: mask, ccOn: ccMask) else { return nil }
            let bar = max(1, clock.beatsPerBar)
            // Only a lane that MAY STRIKE contributes to the emitter's CC (the engine's `ccLaneStaticMask`): a disabled, solo-silenced
            // or fully-off lane routed to the same emitter must not leak its hits into another lane's trace. (The CC tab keeps its own path.)
            let laneHits = (0..<4).map { li -> [EmitterCCTraceHit] in
                let l = li < lines.count ? lines[li] : EuclidLine(noteSel: .all)
                let canEmit = l.enabledResolved && !soloSilenced(li) && (!euclideousMixLayerIsOff(l, notes: false) || !euclideousMixLayerIsOff(l, notes: true))
                return canEmit ? ccLaneHits(li, barBeats: bar) : []
            }
            let tr = emitterCCTrace(cfg: EmitterCCCfg(emitterCCs[output: src, slot: 0]), hits: ccTraceHits(output: src, laneHits: laneHits), barBeats: bar, span: emitterCCRiffSpan(ranks: effectiveGridRanks, count: riffPoly ? EuclideousPolyMetrics.columns : 8))
            guard !tr.points.isEmpty || !tr.dots.isEmpty else { return nil }
            return EuclideousStripCCInput(points: tr.points, dots: tr.dots, barBeats: bar)
        }()
        // PERF (2026-11-16 adversarial review A1): the PLAY tiles' note-chip feed, built ONCE per body eval from the SAME
        // `stripPlan` the strip below draws (so tile and strip cannot disagree) — the tiles' tick closures only map the
        // newest note-on onto it. nil while stopped (the chip only shows while playing, §4.6).
        let chipFeed: EuclideousMixStripFeed? = clock.playing ? mixStripFeed(idx, plan: stripPlan) : nil
        EuclidLaneBox(idx: idx, line: line, width: innerWidth, height: cometRowH, accent: accent,
                      // WHOLE-CARD OUTLINE (ferry §1.4): `selected` here used to draw EuclidLaneBox's own
                      // border/fill around just this row (the step-bar area) — always `false` now; the
                      // selection indicator moved to a single outline around the ENTIRE card below.
                      selected: false, touched: allRowsTouched || singleTouchedLanes.contains(idx),
                      clock: clock, rate: euclideousStripDivisionRate(lane: idx, lines: lines), spanN: 0,   // SPAN stays machine-wide/free-run — a deliberate V1 scope limit, not asked for per-lane
                      // RHYTHM GESTURE CONTROLS (Paul 2026-10-14, re-enabled — mirrors MASK's own
                      // identical wiring, `maskStepBar` below, just targeting this lane's REAL
                      // pulses/rotate instead of its mask's): up adds hits, down removes, left/right
                      // is offset — routed through the SAME `euclideousSliderCommit` the RHYTHM tab's
                      // own HITS/OFFSET sliders use, so an edited (hand-drawn) pattern rebuilds/round-
                      // trips identically whichever control you drag, and OFFSET can't disagree with
                      // the slider's own just-fixed drag-direction mirror.
                      // A FOLLOWing lane's gestures edit the lane it follows: ANSWER borrow via `gestureLane`, EUCLID FROM via the
                      // `euclidStrip*` helpers (HITS/STEPS → the root, OFFSET → this follower's relative `euclidFromOffset`).
                      onRotateDelta: { d in euclidStripOffsetDelta(idx, d) },
                      onHitsDelta: { d in euclideousApplyRhythmY(euclidStripRhythmTarget(idx), d) },
                      // §2.5: PINCH goes through the one STEPS setter too, so HITS/OFFSET memory survives it.
                      onStepsDelta: { d in let t = euclidStripRhythmTarget(idx); edit(t) { l in euclideousSliderCommit(.steps, &l, snapshot: l, newValue: Double(max(2, min(16, l.steps + d)))) } },
                      onAllRotateDelta: { d in euclideousApplyAllRhythmX(d) },
                      onAllHitsDelta: { d in euclideousApplyAllRhythmY(d) },
                      onDragState: { point, allRows in
                          lockCometTouch(idx, lane: euclidStripRhythmTarget(idx), down: point != nil, all: allRows)   // LANE LOCK 6.2: a finger on the comet bar writes lock fields too
                          euclidStripDragState(idx, point)
                      },
                      // TAP A STEP (2026-11-08): one tap toggles that step's hit. A lane borrowing RHYTHM (COPY / FILL) has no pattern of its own to edit by position, so its taps do nothing.
                      onTapStep: { i in if gestureLane == idx { tapStep(idx, i) } },
                      // WHOLE-CARD SELECTION HIGHLIGHT REMOVED (Paul: "remove the highlight that
                      // sometimes appears around the euclid lane boxes") — `onSelect` has no remaining
                      // effect anywhere on this page (confirmed by grep before removing the state it
                      // used to drive), so this is a genuine no-op, not a disabled one.
                      onSelect: { },
                      onToggleEnabled: { edit(idx) { $0.enabled = !($0.enabledResolved) } },
                      // THE STRIP (LANE STRIP ferry 2026-10-21): a pure plan, not a view — `EuclidCometBar` paints the riff track and the key row from it; `stripCurrent` is asked per display frame which step's
                      // chip is the current one (the arrow's hit).
                      strip: stripPlan, stripCurrent: { beat, _ in stripCurrentStep(tradedWithLane(idx), plan: stripPlan, beat: beat) },
                      // LANE STRIP BANDS ferry (2026-11-12): the plan lane's two parts' held notes — the strip's header/footer rings and cell rank outlines read them (note-on to note-off), mapping each onset to its step.
                      riffHeld: laneHeldNotes(tradedWithLane(idx), notes: false), stackHeld: laneHeldNotes(tradedWithLane(idx), notes: true), ccInput: ccInput,
                      pulseFeed: pulseFeed, pulseLane: idx, hitColourLane: euclideousEuclidRoot(lines, idx).root,   // EUCLID FROM (Paul 2026-11-23): a following lane's HIT boxes take the inherited (root) lane's colour; the running indicator / playhead keep this lane's own `accent`. Non-following ⇒ root == idx ⇒ unchanged.
                      pulseScale: euclideousPulseScale(level: pulseLevel), pulseLive: pulseLive, flipping: flipping,
                      // LANE SOLO (2026-10-21, §1): the step-count box's slot — same 44 × 44 frame, so the strip doesn't move — now holds the SOLO button. `stepCountBadge` (and its parameter) stay, unused here (§1.3): the
                      // step count is still on the RHYTHM tab's STEPS stepper and in the strip's boxes. `soloDim` is "this lane is solo-silenced": its play button and strip dim; the button never does.
                      // PLAY RIFF / PLAY STACK ferry (2026-11-07): the play tile → PLAY RIFF (lead), the SOLO tile's slot → PLAY STACK — same 44 × 44 frames, so the comet strip and lock badge don't move. Lane PLAY / lane SOLO leave the card (MIX keeps the strip play + per-part solo).
                      soloButton: partPlayButton(idx, isNotes: true, feed: chipFeed), soloButtonWidth: stepCountBadgeTotalWidth, soloDim: soloDimContent, leadTile: partPlayButton(idx, isNotes: false, feed: chipFeed),
                      // §4.1: both parts off → the comet strip greys (42 %) and keeps walking; one part on → no dim
                      partsOffDim: euclideousMixLayerIsOff(line, notes: false) && euclideousMixLayerIsOff(line, notes: true),
                      // EXACT DIMENSIONS (2026-10-13 ferry): zero self-padding, 6pt spacing, the CHIP+
                      // triangle play button, flat LANE-100/#2c2f36 cell colours, the hand-placed notch.
                      compact: true,
                      // STEP GROUPS (2026-10-14 ferry): the RHYTHM tab's own main step row groups its
                      // steps (4, or 3 under triplet feel) with a leftover rule — this is the ONE call
                      // site this ferry's own §1-4 target ("a lane's step row"); the MASK step bar
                      // (§5, `maskStepBar`) opts in separately, and the regular BUILD-page EUCLID
                      // editor (GridUI.swift) is untouched, per `grouped`'s own false default.
                      grouped: true, listenShadowTint: listenShadowTint,
                      // FOLLOW: the bar's cells must be the pattern that actually plays (the partner's), or the footer drawn
                      // inside them — and the cells themselves — disagree with the engine. They are drawn in the partner's
                      // colour, faded, and the comet sweeps at the partner's rate × the multiplier.
                      patternOverride: laneTimingBoxes(idx, line) ?? followEff.map { Array($0.buf.prefix($0.n)) },
                      dirOverride: euclideousLaneDisplayDirection(lane: idx, lines: phaseLines),
                      cellTint: listenFollowTint, cellFade: followIdx != nil ? euclideousListenCellFade : 1,
                      rateBeatsOverride: followEff?.rateBeats,
                      restartChains: cardChains.isActive ? cardChains : nil,
                      mutedAt: cardMuteCells == 0xFFFF ? nil : { b in !euclideousLaneAudible(beat: lanesMusicalBeat(real: b), cells16: cardMuteCells, unitBeats: cardMuteUnit) },
                      lockOutline: lockOn(idx, .cometStrip),
                      lockBadge: lockBadgeView(idx))   // TAB STRIP §6.2: a locked lane's badge sits before SOLO, the strip ending sp4 before it
    }

    /// LANE STRIP BANDS ferry (2026-11-12): a lane's held notes for a part (riff = even part, stack = odd), from the live roll — the strip's header/footer rings and cell rank outlines read them.
    private func laneHeldNotes(_ lane: Int, notes: Bool) -> [NoteRollNote] {
        let p = 2 * max(0, min(3, lane)) + (notes ? 1 : 0)
        return p < rollLive.model.parts.count ? rollLive.model.parts[p] : []
    }

    // MARK: - RIFF GRID STACK DOTS (ferry 2026-11-16): a grey dot per sounding stack note on the riff grid, in the cell of (the lane's riff column at the START hit, the rank it played). Display-only.

    /// One lane's dot inputs, snapshotted at body evaluation (they change on edits, not per frame): the MIX strip feed (the SAME sweep the lane strip + MIX comet use — `legs`/`n`/`dir`/`sub`/`chains`/`fill`), the lane's
    /// STACK held notes, and whether its STACK part is on (`stackOn`, §5). The per-frame bits — the live beat and the lane's muted/solo dim — are applied in `riffStackDotsCanvas`.
    private struct StackDotLaneInput { let lane: Int; let feed: EuclideousMixStripFeed; let stackHeld: [NoteRollNote]; let stackOn: Bool }
    private func stackDotInput(_ idx: Int) -> StackDotLaneInput {
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
        return StackDotLaneInput(lane: idx, feed: mixStripFeed(idx), stackHeld: laneHeldNotes(idx, notes: true), stackOn: !euclideousMixLayerIsOff(line, notes: true))
    }
    /// §2–§5 — the dots layer: for each lane whose STACK is on and which is NOT muted / solo-silenced at this beat (`frames[].dimmed`, the arrows' own signal), the sounding stack dots from `euclideousRiffStackDots`
    /// (the lane-strip onset→step mapping + the hit's riff column), each a 3 pt `StackRankPalette.colour(rank)` disc with a dark ring in the cell's TOP-RIGHT corner (clear of the centred arrow, §2.5), stepped left by lane
    /// order (§3: lane 1 rightmost), fading after note-off (§4). Paint only; the sweep is the SAME `euclideousLaneCometChainRaw`/`euclidCometRaw` the lane strip uses — no second clock.
    private func riffStackDotsCanvas(layout: EuclideousRiffPanelLayout, inputs: [StackDotLaneInput], frames: [RiffLaneFrame], beat: Double) -> some View {
        let secPerBeat = 60.0 / max(1, clock.tempo)
        return Canvas { ctx, _ in
            for input in inputs where input.stackOn {
                if frames.first(where: { $0.lane == input.lane })?.dimmed ?? false { continue }   // §5: muted or solo-silenced at this beat
                let feed = input.feed
                guard !feed.legs.isEmpty else { continue }
                let cometRawAt: (Double) -> Double = { b in
                    (feed.fill?.active ?? false)
                        ? euclideousLaneCometChainRaw(beat: b, n: feed.n, dir: feed.dir, sub: feed.sub, chains: feed.chains ?? .off, legacySpanBeats: 0, fill: feed.fill)
                        : (feed.chains.map { euclideousLaneCometChainRaw(beat: b, n: feed.n, dir: feed.dir, sub: feed.sub, chains: $0, legacySpanBeats: 0) }
                            ?? euclidCometRaw(mTickBeat: b, sub: feed.sub, spanBeats: 0, n: feed.n, dir: feed.dir))
                }
                let raw = cometRawAt(beat)
                let legIdx = min(max(0, feed.legs.count - 1), euclideousStripLegIndex(raw: raw, n: feed.n, legCount: feed.legs.count))
                let hits = feed.legs[legIdx].hits
                let hitSteps = (0..<feed.n).filter { $0 < hits.count && hits[$0].kind != .rhythmRest }
                let dots = euclideousRiffStackDots(lane: input.lane, stackHeld: input.stackHeld, hits: hits,
                                                   stepOf: { euclideousStripNoteStep(raw: cometRawAt($0), n: feed.n, dir: feed.dir) ?? -1 },
                                                   hitSteps: hitSteps, now: beat, fadeSeconds: RiffStackDotTuning.fadeSeconds, secPerBeat: secPerBeat, columns: layout.columns)
                for dot in dots {
                    let cell = layout.cellFrame(column: dot.column, rank: dot.rank)
                    let sz = RiffStackDotTuning.size
                    let cx = cell.maxX - RiffStackDotTuning.cornerInsetX - sz / 2 - CGFloat(dot.lane) * RiffStackDotTuning.laneStepX   // §3: lane 1 (index 0) rightmost, each later lane one step left
                    let cy = cell.minY + RiffStackDotTuning.cornerInsetY + sz / 2
                    let rect = CGRect(x: cx - sz / 2, y: cy - sz / 2, width: sz, height: sz)
                    ctx.fill(Path(ellipseIn: rect), with: .color(StackRankPalette.colour(rank: dot.rank).opacity(dot.opacity)))
                    ctx.stroke(Path(ellipseIn: rect.insetBy(dx: RiffStackDotTuning.ringWidth / 2, dy: RiffStackDotTuning.ringWidth / 2)),
                               with: .color(Color(hex: 0x0D0F14).opacity(RiffStackDotTuning.ringOpacity * dot.opacity)), lineWidth: RiffStackDotTuning.ringWidth)
                }
            }
        }
        .frame(width: layout.box.width, height: layout.box.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func laneCard(_ idx: Int, width: CGFloat, height: CGFloat, tabOverride: EuclideousLaneTab? = nil, flipping: Bool = false) -> some View {
        if euclideousRandomMode {
            euclideousRandomLaneCard(idx, width: width, height: height)
        } else if euclideousLockMode {
            euclideousLockLaneCard(idx, width: width, height: height)
        } else {
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)   // defensive fallback only — `lines` is always exactly 4 via euclideousLinesResolved
        let accent = laneAccents[idx % laneAccents.count]
        let tab = tabOverride ?? frontLaneTab   // TAB STRIP: the page's one tab (the flip overrides it to draw the tab being left / entered, flip-on-every-tab-change 2026-10-30)
        let planLane = tradedWithLane(idx)   // ANSWER 6.6: during a traded phase the strip shows what the lane EMITS — the WITH lane's own strikes
        let stripPlan = laneStripPlan(planLane, euclideousDisplayLine(planLane, planLane < lines.count ? phaseLines[planLane] : line))   // LANE STRIP ferry: the riff track and the key row, from the footers' own per-hit functions (EUCLID FROM §8.1: effective while following)
        // ONE INNER WIDTH FOR EVERY ROW — every row below is built from THIS one width, never the raw card
        // `width` (W = 326 at the ferry's own reference 346pt card). "Wider cards: flexible items share the
        // extra width" — `innerWidth` scales directly with `width`, so every formula below that derives from
        // it already satisfies this. "Narrower cards: if W is under 326, stop and report" — flagged in the
        // CLAUDE.md status entry for this ferry; nothing here can literally halt rendering, so a too-narrow
        // card still lays out (by the same scaling formulas), just unverified below the reference size.
        let innerWidth = EuclideousLaneCardMetrics.innerWidth(cardWidth: width)
        // TWO ROWS since the TAB STRIP ferry (2026-10-29): the top row (44) and the tab content below it (the tab row is gone) —
        // `contentAreaH` is the card's height less the 72 pt of chrome, never a "whatever's left" budget.
        let contentAreaH = EuclideousLaneCardMetrics.contentAreaH(cardHeight: height)   // card height − 72 (comet 44 + the sp8 gap + 2 × 10 inset): the card's own tab row is gone (TAB STRIP 2026-10-29)
        let steps = max(2, min(16, line.steps))
        // LANE SOLO §6.1: a solo-silenced lane's card content draws at 42 % — except the SOLO button and the card's own ground / border.
        let soloDimContent = soloSilenced(idx)
        // HEADER MASTER SOLO (Paul 2026-11-21): a part-specific tab (RIFF / NOTES) also dims when JUST its part is solo-silenced (a held PLAY RIFF / PLAY STACK),
        // while the lane itself still sounds its other part. The TOP ROW (play / strip / SOLO) stays full — the lane isn't silenced — so this only dims the tab body.
        let tabDimContent = soloDimContent || (laneTabPart(tab).map { partOnlySilenced(idx, part: $0) } ?? false)
        // EUCLID FROM (Paul 2026-11-23): a FOLLOWING lane's comet strip must render the INHERITED pattern — the root's step
        // COUNT / pulses / offset / hand edits (the follower keeps its own tilt/dir/flip). `EuclidCometBar` takes its cell
        // COUNT from `line.steps`, so the strip gets the EFFECTIVE line. The strip's ACCENT stays the lane's OWN (so the
        // running indicator / playhead keep the lane's colour, Paul's call); only the HIT BOXES adopt the source colour, via
        // `hitColourLane` inside `laneCometRowBody`. A non-following lane resolves root == idx ⇒ `line` unchanged ⇒ byte-identical.
        let cometLine = euclideousEuclidRoot(lines, idx).root != idx ? euclideousEffectiveLine(lines, idx) : line
        VStack(alignment: .leading, spacing: cardBodyGap) {
            laneCometRow(idx, line: cometLine, accent: accent, innerWidth: innerWidth, stripPlan: stripPlan, soloDimContent: soloDimContent, flipping: flipping)
            // TYPE-METADATA STACK OVERFLOW FIX (2026-10-13, device crash: "Thread stack size exceeded" /
            // EXC_BAD_ACCESS on the main thread, inside recursive swift::Demangle type-metadata decoding,
            // bottoming out through landscapeLayout's laneCard assembly — EuclideousLaneTab visible in a
            // crashing register). The MELODY tab's rewrite this session (8 note buttons + TOP/TOP2 each
            // individually ZStack'd/modified/ForEach'd, plus the walk/modes/values rows) pushed laneCard's
            // combined view-tree type past what the Swift runtime can demangle without overflowing the main
            // thread's 1MB stack when AttributeGraph first resolves it. AnyView here breaks the type up into
            // independently-resolvable chunks — the SAME technique this function already uses for
            // `stepCountBadge` below (and, at the time, the now-retired `trailingContent` slot) — rather
            // than a logic change; nothing about what's drawn or how it behaves is different.
            EuclideousStackBreak { AnyView(tabContent(idx, line, tab, accent, contentAreaH: contentAreaH, fullWidth: innerWidth)) }
                .opacity(tabDimContent ? EuclideousLaneDimStyle.opacity : 1)
                .animation(.easeInOut(duration: EuclideousLaneDimStyle.easeSeconds), value: tabDimContent)
        }
        .padding(cardInset)
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))   // STYLE PASS 1 §2.1 (was #1B1D23)
        .clipped()
        .overlay(euclideousRandomReturnHighlight(idx, width: width, height: height))
        // NO INPUT (Paul 2026-11-20): an always-visible amber flag when this lane would play but every source chip is off (so
        // it is silently producing nothing — `euclideousLaneHasNoInput`). Sits just below the 44 pt comet row, centred, so it
        // never collides with PLAY / SOLO. Non-interactive. Placement / size device-owed (I can't see it render).
        .overlay(alignment: .top) {
            if euclideousLaneHasNoInput(line) {
                Text("NO INPUT")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.8)
                    .foregroundColor(Color(hex: 0x15171C))
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .background(Capsule().fill(Color(hex: 0xFFB454)))   // the inert-caption amber
                    .padding(.top, 60)   // below the comet row (inset 10 + comet 44 + gap 8 ≈ 62)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("No input. This lane has no source on, so it is silent. Turn a source on in INPUTS.")
            }
        }
        }
    }

    // MARK: MIX ROWS (2026-11-03) — the MIX panel
    /// The panel replaces the cards only while the page tab is MIX and neither mode is showing the cards' own faces.
    private var mixPanelShows: Bool { pageTab == .mix && !euclideousRandomMode && !euclideousLockMode }
    private var mixStripMode: EuclideousMixStripMode { EuclideousMixStripMode(rawValue: mixStripModeRaw) ?? .fit }
    /// One lane's rhythm strip as the card builds it (its own plan, its own live position inputs) — so the panel's strip is the card's strip, calmer.
    /// `plan:` — a strip plan the caller ALREADY built this body eval (the lane card's own `stripPlan`, built with the same
    /// `tradedWithLane` + `phaseLines` arguments), so the feed never rebuilds it. nil (every pre-existing caller) ⇒ built here.
    private func mixStripFeed(_ idx: Int, plan prebuilt: EuclideousStripPlan? = nil) -> EuclideousMixStripFeed {
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
        let planLane = tradedWithLane(idx)
        let plan = prebuilt ?? laneStripPlan(planLane, euclideousDisplayLine(planLane, planLane < lines.count ? phaseLines[planLane] : line), lightweight: true)   // PERF (2026-11-18): the feed uses only legs/cfg/timing — skip §5 + the VoiceOver phrase (EUCLID FROM §8.1: effective while following)
        let followIdx = euclideousRhythmBorrowPartner(lane: idx, lines: phaseLines)
        let followEff = followIdx != nil ? euclideousEffectivePattern(lane: idx, lines: phaseLines) : nil
        let gridView = euclideousLaneGridView(lines: lines, lane: idx, legacy: lanesSeq, defaultRateBeats: 0.25, beatsPerBar: clock.beatsPerBar)
        let chains = euclideousLaneRestartChains(line: line, lane: idx, barBeats: clock.beatsPerBar, lapBeats: Double(gridView.cycleLen) * gridView.sub, scheduleSet: restartScheduleSet)
        let sub = max(0.03125, followEff?.rateBeats ?? euclideousStripDivisionRate(lane: idx, lines: lines).beats)
        let muteCells = gridView.grid.muteCells, muteUnit = gridView.muteUnitBeats
        // FILL ferry (2026-11-13): the MIX comet follows the fill of the lane it draws (origin 0 — a restart+fill MIX comet is approximate, documented). Not a fill lane ⇒ nil ⇒ the plain sweep.
        let fillLine = planLane < lines.count ? lines[planLane] : line
        let fillPlan: EuclideousFillPlan? = fillLine.usesFill ? EuclideousFillPlan(line: fillLine, originBeat: 0, beatsPerBar: clock.beatsPerBar, sub: sub) : nil
        return EuclideousMixStripFeed(legs: plan.legs, n: plan.sweepLength, dir: euclideousLaneDisplayDirection(lane: planLane, lines: phaseLines), sub: sub, chains: chains.isActive ? chains : nil, lanePlaying: line.enabledResolved,
                                      mutedAt: muteCells == 0xFFFF ? nil : { b in !euclideousLaneAudible(beat: lanesMusicalBeat(real: b), cells16: muteCells, unitBeats: muteUnit) }, fill: fillPlan)
    }
    /// The MIX strip's drag / pinch — the lane card strip's own handlers (`laneCometRowBody`), so a lane's strip edits the same way on every page. A FOLLOWing lane's gestures edit the lane it follows.
    private func mixStripGestures() -> EuclideousMixV2StripGestures {
        EuclideousMixV2StripGestures(
            rotate: { idx, d in euclidStripOffsetDelta(idx, d) },   // EUCLID FROM: a follower's OFFSET is its relative offset
            hits: { idx, d in euclideousApplyRhythmY(euclidStripRhythmTarget(idx), d) },
            steps: { idx, d in let t = euclidStripRhythmTarget(idx); edit(t) { l in euclideousSliderCommit(.steps, &l, snapshot: l, newValue: Double(max(2, min(16, l.steps + d)))) } },
            allRotate: { d in euclideousApplyAllRhythmX(d) },
            allHits: { d in euclideousApplyAllRhythmY(d) },
            tapStep: { idx, box in if euclideousRhythmGestureTarget(lane: idx, lines: lines) == idx { tapStep(idx, box) } },
            dragState: { idx, point, allRows in
                lockCometTouch(idx, lane: euclidStripRhythmTarget(idx), down: point != nil, all: allRows)
                euclidStripDragState(idx, point)
            })
    }
    /// A tap on step `box` of lane `idx`'s strip: toggles the hit (one undo step), the same on the lane cards and the MIX bands.
    /// EUCLID FROM amendment §1.2-1.3: on a FOLLOWER the tap WRITES THROUGH to the root — the displayed box `s` toggles the
    /// root's box `(s − total relative offset) mod STEPS`, so the hit under the finger is the one that flips on every lane in
    /// the chain. Non-following ⇒ root == idx ⇒ the plain edit.
    private func tapStep(_ idx: Int, _ box: Int) {
        let (root, added) = euclideousEuclidRoot(lines, idx)
        guard root != idx else { editStep(idx, true) { l in euclideousToggleStepHit(&l, box: box) }; return }
        let n = max(2, euclideousEffectiveEuclid(lines, idx).steps)
        // EUCLID FROM offset fix (Paul 2026-11-30): the follower's display is the root rotated by `added` (the summed
        // `euclidFromOffset`), so the follower's cell `box` reads the ROOT's displayed cell `box + added` — NOT `box - added`.
        // With the old `- added`, any non-zero FROM offset made a tap toggle the WRONG cell (off by 2·added); it only looked
        // offset-specific because a FLIPPED follower makes the mis-toggle obvious. `euclideousToggleStepHit` handles the root's
        // own rotate/flip/direction internally, so only the relative FROM offset is applied here. (RouterTests pins every combo.)
        let rootBox = ((box + added) % n + n) % n
        editStep(root, true) { l in euclideousToggleStepHit(&l, box: rootBox) }
        euclidPulseEdit(root: root, follower: idx)
    }
    /// Amendment §2.3: light the ROOT's card and the edited FOLLOWER's while a write-through edit happens. Set on each edit,
    /// cleared (0.3 s fade) 0.35 s after the LAST one — a tap flashes ~0.35 s then fades; a drag holds until it ends. Ephemeral.
    private func euclidPulseEdit(root: Int, follower: Int) {
        euclidPulse = EuclidEditPulse(root: root, follower: follower)
        euclidPulseGen += 1
        let g = euclidPulseGen
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if euclidPulseGen == g { withAnimation(.easeOut(duration: 0.3)) { euclidPulse = nil } }
        }
    }
    private var mixToggleMode: EuclideousMixToggleMode { EuclideousMixToggleMode(rawValue: mixToggleModeRaw) ?? .filled }
    /// MIX v2 (2026-11-05): the panel. The MIX rows build's `EuclideousMixPanel` (and its rolls, sliders and SOLO tile) stays compiled, unmounted.
    private func mixPanel(size: CGSize) -> AnyView {
        let input = EuclideousMixV2Input(
            size: size, lines: lines, accents: laneAccents,
            laneSoloSilenced: (0..<4).map { soloSilenced($0) },
            partSoloSilenced: (0..<8).map { partSoloSilenced($0 / 2, part: $0 % 2) },
            partSoloLatched: euclideousSoloShownParts(laneLatched: soloMask, partLatched: partSoloMask),   // ONE SOLO: a lane soloed on the cards lights both of its S buttons
            strips: (0..<4).map { mixStripFeed($0) },
            hitsText: (0..<4).map { euclideousRhythmTabCounts(lane: $0, lines: phaseLines).hits },
            stepsText: (0..<4).map { euclideousRhythmTabCounts(lane: $0, lines: phaseLines).steps },
            pools: (0..<4).map { $0 < lanePools.count ? lanePools[$0].notes.map { Int($0) } : [] },
            poolName: { n, pool in euclideousDisplayNoteName(UInt8(max(0, min(127, n))), source: noteSource, pool: pool.map { UInt8(max(0, min(127, $0))) }, keyRoot: keyRoot, keyType: keyType) },
            riffGlyphs: (0..<4).map { riffGlyph($0, $0 < lines.count ? lines[$0] : EuclidLine(noteSel: .all)) },
            rolls: rollLive, beatAt: { walkTagBeat(at: $0) }, clock: clock, live: pulseLive, stripMode: mixStripMode, toggleMode: mixToggleMode, hocketRules: hocketRules, hocketLive: hocketLive,
            outputMuted: (0..<4).map { outputMutes[$0].hasMute })   // EMITTER TOKEN (2026-11-07): is output A–D muted (the MUTE tab has gated any of it)
        let callbacks = EuclideousMixV2Callbacks(
            play: { idx, tile, target in
                let on = idx < lines.count ? lines[idx].enabledResolved : true
                return AnyView(EuclidCompactPlayButton(on: on, accent: laneAccents[idx % laneAccents.count],
                                                       onToggle: { edit(idx) { $0.enabled = !($0.enabledResolved) } }, tile: tile, target: target)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Play, lane \(idx + 1)").accessibilityValue(on ? "on" : "off").accessibilityAddTraits(.isButton))
            },
            lockBadge: { lockBadgeView($0) },
            editStep: { idx, newStep, mutate in editStep(idx, newStep, mutate) },
            editOctave: { idx, newStep, mutate in editOctave(idx, newStep, mutate) },
            toggleOn: { idx, part in cardBackToggle(idx, part) },
            toggleOut: { idx, part, o in
                editStep(idx, true) { l in
                    // a mask equal to the lane's own output is stored as NO mask, so tapping an output back leaves the document as it was (and a preset that stores no routing stays that way)
                    let own = UInt8(1) << UInt8(max(0, min(3, idx)))
                    if part == .riff { let m = euclideousJackToggle(mask: l.riffOutMaskResolved(lane: idx), output: o); l.riffOutMask = m == own ? nil : m }
                    else { let m = euclideousJackToggle(mask: l.notesOutMaskResolved(lane: idx), output: o); l.notesOutMask = m == own ? nil : m }
                }
            },
            partSoloDown: { onPartSoloDown($0) },
            partSoloUp: { onPartSoloUp($0, $1) },
            // EMITTER TOKEN §5.1: a tap full-toggles the output's mute through the MUTE tab's own funnel (one undo step); the emitter and the MUTE tab stay in agreement
            toggleOutputMute: { o in onEditOutputMute(true) { $0[o] = $0[o].toggledFull() } },
            stripGestures: mixStripGestures())
        return AnyView(EuclideousMixV2Panel(input: input, callbacks: callbacks))
    }

    // MARK: CARD BACKS (2026-10-28) — the card's content and the flip between tabs (flip-on-every-tab-change, 2026-10-30)
    /// The card as the page shows it: the tab `pageTab` names, or — for 490 ms after a tab is tapped — the turn (§3.3: each card scales horizontally about its centre, swapping its content at the midpoint, lane n starting n × 70 ms
    /// late; Reduce Motion crossfades all four in 150 ms). Since 2026-10-30 EVERY tab change turns the cards (front → front as well as front ↔ MIX), drawing the tab being LEFT (`flipFrom`) in the first half and the tab being ENTERED
    /// (`pageTab`) in the second. Lock and random mode replace the whole card, so they always show the front. A card ignores touches from the tap until it has finished turning.
    private func laneCardSided(_ idx: Int, width: CGFloat, height: CGFloat) -> AnyView {
        if euclideousRandomMode || euclideousLockMode { return AnyView(laneCard(idx, width: width, height: height)) }
        _ = cardFlipTick                                           // the tick's bump is what re-evaluates this once the last card has turned
        guard let start = cardFlipStart, euclideousCardFlipIsLive(since: Date().timeIntervalSince(start), reduceMotion: reduceMotion) else {
            return AnyView(pageTabCardView(pageTab, idx, width: width, height: height))
        }
        // PERF (2026-11-18): `flipping: true` freezes each card's strip TimelineView for the turn — both the old and the
        // new tab content render for ~490 ms, so this halves the per-frame strip cost during the flip (the stutter Paul hit).
        let fromView = pageTabCardView(flipFrom ?? pageTab, idx, width: width, height: height, flipping: true)
        let toView = pageTabCardView(pageTab, idx, width: width, height: height, flipping: true)
        let reduce = reduceMotion
        return AnyView(TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion))) { tl in
            let f = euclideousCardTurn(sinceTap: tl.date.timeIntervalSince(start), lane: idx, reduceMotion: reduce)
            ZStack {
                if let underTo = f.underShowsTo { (underTo ? toView : fromView).opacity(f.underOpacity) }
                (f.showsTo ? toView : fromView).opacity(f.opacity)
            }
            .scaleEffect(x: max(0.0001, f.scaleX), y: 1, anchor: .center)
            .allowsHitTesting(!f.ignoresTouches)
        })
    }
    /// The content of one page tab: a front tab draws the lane card on that tab (the flip overrides `frontLaneTab`), MIX draws the card back.
    private func pageTabCardView(_ tab: EuclideousPageTab, _ idx: Int, width: CGFloat, height: CGFloat, flipping: Bool = false) -> AnyView {
        guard let front = tab.front else { return AnyView(laneCardBack(idx, width: width, height: height)) }   // MIX ROWS (2026-11-03): HIDDEN — MIX is the panel now (`mixPanelShows`); nothing reaches this branch (a change to or from MIX never flips), and the back's views stay compiled for the ferry that may want them
        let laneTab = EuclideousLaneTab(rawValue: front.rawValue) ?? .rhythm
        return AnyView(laneCard(idx, width: width, height: height, tabOverride: laneTab, flipping: flipping))
    }

    /// The back (MIX): the same top row as the front, a "MIX" strip, then the riff row and the notes row — the VEL/GATE pad and the PITCH pad on the left, the part's live roll and its four output jacks on the right. Every edit goes through the
    /// page's own funnels: the VEL/GATE pad writes the fields the MIX pad wrote (`euclideousMixPadWrite`, one undo step per touch burst; live while the part is off), the PITCH pad the part's OCT field and out-transpose (`euclideousCardPitchWrite`, one step per drag), the part's on/off switch the fields the tabs set, a jack toggles one bit of the part's mask
    /// (`riffOutMask` / `notesOutMask`) as ONE undo step.
    @ViewBuilder private func laneCardBack(_ idx: Int, width: CGFloat, height: CGFloat) -> some View {
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
        let accent = laneAccents[idx % laneAccents.count]
        let innerWidth = EuclideousLaneCardMetrics.innerWidth(cardWidth: width)
        let soloDim = soloSilenced(idx)
        let gridView = euclideousLaneGridView(lines: lines, lane: idx, legacy: lanesSeq, defaultRateBeats: 0.25, beatsPerBar: clock.beatsPerBar)
        let muteCells = gridView.grid.muteCells, muteUnit = gridView.muteUnitBeats
        let runs = euclideousLaneRunsInEngine(line)
        let riffV = euclideousMixPadValues(of: line, notes: false), notesV = euclideousMixPadValues(of: line, notes: true)
        let riff = EuclideousCardBackPartInput(on: !euclideousMixLayerIsOff(line, notes: false), gate: riffV.gate, velocity: riffV.velocity,
                                               octave: euclideousMixOctave(of: line, notes: false), transpose: line.riffOutTransposeResolved, mask: line.riffOutMaskResolved(lane: idx))
        let notes = EuclideousCardBackPartInput(on: !euclideousMixLayerIsOff(line, notes: true), gate: notesV.gate, velocity: notesV.velocity,
                                                octave: euclideousMixOctave(of: line, notes: true), transpose: line.notesOutTransposeResolved, mask: line.notesOutMaskResolved(lane: idx))
        let callbacks = EuclideousCardBackCallbacks(
            xy: { _, newStep, mutate in editStep(idx, newStep, mutate) },
            pitch: { _, newStep, mutate in editStep(idx, newStep, mutate) },       // CARD BACKS v2: the PITCH pad (octave + out-transpose) — the same burst-per-drag funnel as the VEL/GATE pad
            toggleOn: { part in cardBackToggle(idx, part) },
            jack: { part, o in
                editStep(idx, true) { l in
                    // a mask equal to the lane's own output is stored as NO mask, so tapping a jack back leaves the document as it was (and a preset that stores no routing stays that way)
                    let own = UInt8(1) << UInt8(max(0, min(3, idx)))
                    if part == .riff { let m = euclideousJackToggle(mask: l.riffOutMaskResolved(lane: idx), output: o); l.riffOutMask = m == own ? nil : m }
                    else { let m = euclideousJackToggle(mask: l.notesOutMaskResolved(lane: idx), output: o); l.notesOutMask = m == own ? nil : m }
                }
            },
            invite: { part, kind in
                switch kind {
                case .turnOnRiff, .turnOnNotes: cardBackToggle(idx, part)
                case .addHits: selectPageTab(.rhythm)      // §5.6 (TAB STRIP §4.4): take the player to the rhythm — the page tab, with the flip
                }
            })
        EuclideousCardBackView(lane: idx, size: CGSize(width: width, height: height), accent: accent,
                               topRow: laneCometRow(idx, line: line, accent: accent, innerWidth: innerWidth, stripPlan: laneStripPlan(tradedWithLane(idx), euclideousDisplayLine(tradedWithLane(idx), tradedWithLane(idx) < lines.count ? phaseLines[tradedWithLane(idx)] : line)), soloDimContent: soloDim),
                               riff: riff, notes: notes, laneHasHits: line.pulses > 0 || line.patternMissResolved,     // ADD HITS is about the RHYTHM having hits — a PLAY-off lane still has them
                               laneAudibleAt: { date in
                                   runs && !soloDim && (muteCells == 0xFFFF || euclideousLaneAudible(beat: lanesMusicalBeat(real: walkTagBeat(at: date)), cells16: muteCells, unitBeats: muteUnit))
                               },
                               dimRows: soloDim, rolls: rollLive, beatAt: { walkTagBeat(at: $0) }, beatsPerBar: clock.beatsPerBar, tempo: clock.tempo, live: pulseLive,
                               hocketRules: hocketRules, hocketLive: hocketLive, callbacks: callbacks)
            .frame(width: width, height: height)
            .clipped()          // (the back paints its own fill and border — `EuclideousCardBackView`, §4.2)
    }
    /// The label pill (and the TURN ON invitations): the part's on/off, the field and the undo step the tab's own switch uses.
    /// FLIP HITS (Paul 2026-11-20): a ONE-OFF action — bake the inverted current pattern into `customHits` (a hand-edit, so the
    /// drag controls behave normally) and clear the `patternMiss` mode, as ONE undo step. Same result as tapping every step.
    private func flipHits(_ idx: Int) {
        guard idx >= 0, idx < 4 else { return }
        // EUCLID FROM (Paul 2026-11-23): on a FOLLOWING lane, FLIP toggles THIS lane's own `patternMiss` over the INHERITED
        // shape (the engine applies it AFTER the root's pattern + offset each window, Router §4.1) — so it stays the LIVE
        // inverse of the followed euclid, faithful even as either lane's hits/steps change. Baking into `customHits` (below)
        // would be inert: a follower ignores its own customHits (it reads the root's). FLIP is the lane's OWN, never written
        // through to the source (amendment §1.5). One undo step.
        if euclideousEuclidRoot(lines, idx).root != idx {
            edit(idx) { $0.patternMiss = !($0.patternMissResolved) }
            euclidFlipSpin[idx] += 1
            return
        }
        edit(idx) { l in
            let flipped = euclideousFlipHitsPattern(l)
            l.customHits = flipped
            l.patternMiss = false
            l.pulses = flipped.filter { $0 }.count   // the HITS readout tracks the hand-edit's hit count
        }
        euclidFlipSpin[idx] += 1   // spin the button to show the flip happening
    }
    private func cardBackToggle(_ idx: Int, _ part: EuclideousCardPart) {
        let isNotes = part == .notes
        // RE-ENABLE ON ENABLE (Paul 2026-11-20): turning a lane's part ON while its master (PLAY RIFF / PLAY STACK) is OFF
        // re-enables the master with ONLY this lane playing (every other lane's same part turned off) — one undo step.
        let currentlyOn = idx < lines.count && (isNotes ? euclideousNotesLayerIsOn(lines[idx]) : lines[idx].riffOnResolved)
        let masterOn = isNotes ? stackMaster : riffMaster
        if !currentlyOn && !masterOn { onEnableLanePartSolo(idx, isNotes); return }
        edit(idx) { l in
            // AUTO-ENABLE (Paul 2026-11-21): turning a part ON also starts the LANE itself (`enabled`). The visible
            // PLAY RIFF / PLAY STACK switches must make sound on EVERY tab (incl. MIX) — a part played into a
            // lane whose own PLAY/STOP is off (as every factory preset ships lane 4) was silent, with no visible way
            // to fix it since the lane PLAY moved to MIX. Turning a part OFF never touches `enabled`. One undo step.
            if part == .riff {
                let newOn = !(l.riffOnResolved)
                l.riffOn = newOn
                if newOn { l.enabled = true }
                return
            }
            if euclideousNotesLayerIsOn(l) { l.notesOn = false; return }
            // turning NOTES on with no note lit would change nothing (the layer reads on only while a note is selected — the factory document starts that way): light the lowest note in the same step
            l.notesOn = true
            l.enabled = true
            if !euclideousNotesHaveSelection(l) { var order = EuclideousLitOrder(); order.append(0); l.setLitOrder(order) }
        }
    }

    // MARK: RANDOM MODE — §7.3 the return highlight (visual only: no state, no undo, never blocks a touch)
    /// (LANE LOCK 5.1 / 5.5 rides in this one overlay: the lock ring and the badge, outside the dimming above — the badge never dims — so the card's modifier chain gains nothing.)
    @ViewBuilder private func euclideousRandomReturnHighlight(_ idx: Int, width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            euclideousRandomReturnHighlightBody(idx, width: width, height: height)
            lockCardOverlays(idx, width: width, accent: laneAccents[idx % laneAccents.count])
        }
    }
    @ViewBuilder private func euclideousRandomReturnHighlightBody(_ idx: Int, width: CGFloat, height: CGFloat) -> some View {
        if let start = euclideousRandomReturnHighlightStart[idx] {
            let accent = laneAccents[idx % laneAccents.count]
            let durationSeconds = clock.playing && clock.tempo > 0 ? (2 * clock.beatsPerBar * 60.0 / clock.tempo) : 4.0
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: false)) { tl in
                let elapsed = tl.date.timeIntervalSinceReferenceDate - start.timeIntervalSinceReferenceDate
                if elapsed < 0 || elapsed > durationSeconds {
                    Color.clear.allowsHitTesting(false)
                        .onAppear { if euclideousRandomReturnHighlightStart[idx] == start { euclideousRandomReturnHighlightStart[idx] = nil } }
                } else {
                    let fadeIn = min(1, elapsed / 0.6)
                    let fadeOut = elapsed > durationSeconds - 0.5 ? max(0, (durationSeconds - elapsed) / 0.5) : 1
                    let ringOpacity = elapsed < 0.6 ? (1 - elapsed / 0.6) : 0   // §7.3: a 600 ms ring fading 100%→0
                    ZStack {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(accent, lineWidth: 2).opacity(ringOpacity)
                        Text("KEPT · UNDO TO GO BACK").font(.system(size: 9, weight: .heavy)).tracking(0.8)
                            .foregroundColor(Color(hex: 0xF2F4F7))
                            .padding(.horizontal, 10).frame(height: 20)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.106, green: 0.114, blue: 0.137, opacity: 0.95))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(accent, lineWidth: 1)))
                            .position(x: width / 2, y: height - 30)
                            .opacity(min(fadeIn, fadeOut))
                    }
                    .allowsHitTesting(false)
                }
            }
        }
    }

    // THE COUNT BOX (2026-10-13 "lane card, exact dimensions" ferry, literal): "CHIP fill, 9pt radius,
    // number 15pt heavy TEXT, centred." Simplified from the old output-chip/NO-OUT sub-display — that per-
    // lane routing readout is now the RHYTHM tab's own dedicated Emitters row (A·B·C·D, part of this SAME
    // ferry's own RHYTHM table), making the count box's old secondary content redundant; dropped here rather
    // than kept alongside it. `accent`/`mask` params are gone — this box no longer needs either.
    private var stepCountBadgeTotalWidth: CGFloat { EuclideousLaneCardMetrics.playButtonW }
    // MARK: LANE SOLO (ferry 2026-10-21)
    /// The effective solo mask: latched | held (§4.3).
    private var soloEffective: UInt8 { euclideousSoloEffective(latched: soloMask, held: soloHeld) }
    /// Is lane `lane` solo-silenced — the effective mask isn't 0 and doesn't contain it (§6)? Every dim below asks this (or `euclideousLaneIsDimmed`, which folds in the LANES mute).
    private var partSoloEffective: UInt8 { euclideousPartSoloEffective(latched: partSoloMask, held: partSoloHeld) }
    /// PER-PART SOLO (MIX v2 §7.4): a lane is solo-silenced when NEITHER of its parts may sound (the lane mask and the part mask both asked).
    private func soloSilenced(_ lane: Int) -> Bool { euclideousLaneSilencedBySolo(lane: lane, soloMask: soloEffective, partMask: partSoloEffective) }
    /// …and one part (0 riff, 1 notes) of a lane that may still sound on its sister part: what MIX dims a row by.
    private func partSoloSilenced(_ lane: Int, part: Int) -> Bool { euclideousPartSoloSilences(lane: lane, part: part, soloMask: soloEffective, partMask: partSoloEffective) }
    // HEADER MASTER SOLO (Paul 2026-11-21): just ONE of a lane's parts solo-silenced (the other still sounds) — the part-only dim the
    // lane-level `soloSilenced` can't cover. A part momentarily soloed by a held PLAY RIFF / PLAY STACK dims its silent twin everywhere it shows.
    private func partOnlySilenced(_ lane: Int, part: Int) -> Bool { partSoloSilenced(lane, part: part) && !soloSilenced(lane) }
    /// The part (0 riff, 1 notes) a lane tab edits, or nil for a shared / non-part tab (EUCLID rhythm, INPUTS, RESETS, FILL, ALT).
    private func laneTabPart(_ tab: EuclideousLaneTab) -> Int? { switch tab { case .riff: return 0; case .notes: return 1; default: return nil } }
    /// Is EVERY lane's `part` solo-silenced (the whole part is silent) — what the header PLAY RIFF / PLAY STACK master dims to show its part is held silent.
    private func partGloballySilenced(part: Int) -> Bool { (0..<4).allSatisfy { partSoloSilenced($0, part: part) } }
    /// PLAY RIFF / PLAY STACK ferry (2026-11-07); PLAY BUTTONS RAIL+NOTE (2026-11-16) §1.4/§2: one lane-card part-switch button,
    /// an `AnyView` leaf like the SOLO tile (the page's build chain has almost no stack to spare). A tap funnels through
    /// `cardBackToggle` (one undo step; NOTES auto-lights so the layer reads on). The triangle is 100 % while the part's held
    /// set is non-empty (a routed, audible note sounding now), 55 % otherwise; an ON part squares its rail edge (riff top,
    /// stack bottom). The ON state reads the DOCUMENT line (`lines[idx]`) — the field the toggle writes.
    /// PERF (2026-11-16 adversarial review A1/A2): `feed` is the PREBUILT strip feed of this body eval (the lane card hands
    /// in `mixStripFeed(idx, plan: stripPlan)` — the SAME plan object its strip draws, so the tile cannot disagree with it) —
    /// the tick closure never rebuilds a plan (it was rebuilding the whole strip plan per tick, ×8 buttons). The tick is
    /// 30 Hz: the chip/triangle read `rollLive`, which the 30 Hz poll fills — sampling faster reads identical data. nil feed
    /// (the random card, `rail: false`, or stopped) ⇒ no chip, the word PLAY.
    private func partPlayButton(_ idx: Int, isNotes: Bool, rail: Bool = true, feed: EuclideousMixStripFeed? = nil) -> AnyView {
        let accent = laneAccents[idx % laneAccents.count]
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
        // DRUM LANE STRIP (ferry 2026-12-01, §2): on a DRUM lane the two buttons speak the drum's language — left PLAY DRUM (the riff flag),
        // right PLAY SWAP / PLAY LAYER (the stack flag, named by the swap mode). The drum's on/off reads the RAW flag (a drum lane has no lit-note
        // selection, so `euclideousMixLayerIsOff`/`euclideousNotesLayerIsOn` would read the right button off even when PLAY SWAP is on).
        let isDrum = line.laneModeResolved == .drum
        let drumName: String? = isDrum ? (isNotes ? (line.swapModeResolved == .layer ? "LAYER" : "SWAP") : "DRUM") : nil
        let drumInert = isDrum && isNotes && !line.swapOnResolved   // §2.2: the right button is inert (42 %) while there is no second drum
        let on = isDrum ? (isNotes ? line.notesOnResolved : line.riffOnResolved) : !euclideousMixLayerIsOff(line, notes: isNotes)
        let part = 2 * idx + (isNotes ? 1 : 0)
        let audible = !partSoloSilenced(idx, part: isNotes ? 1 : 0)
        let heldByHeader = on && (isNotes ? !stackMaster : !riffMaster)   // HEADER v2 §3.5: the lane's own part is on but its master is off
        let label = isDrum ? "Play \(isNotes ? (line.swapModeResolved == .layer ? "layer" : "swap") : "drum"), lane \(idx + 1)"
                           : "Play \(isNotes ? "stack" : "riff"), lane \(idx + 1)"
        return AnyView(TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
            let notes = part < rollLive.model.parts.count ? rollLive.model.parts[part] : []
            let nowBeat = walkTagBeat(at: tl.date)
            // §1.4/§8.5: the triangle follows the HELD SET (a note sounding now, routed to an emitter, audible), not the playhead.
            let sounding = on && audible && notes.contains { $0.outs != 0 && euclideousMixNoteSounds($0, at: nowBeat) }
            // §4: in place of PLAY, a chip of the part's most recent note-on hit (nil ⇒ PLAY). Computed in a helper so this ViewBuilder closure stays `let`s + one view (a bare mutating `if` here fails type inference under the harness compiler).
            // DRUM LANE STRIP (2026-12-01, §2): a drum lane shows the word (DRUM / SWAP / LAYER), not a riff/stack note chip, and carries no riff-source tab.
            let noteChip = isDrum ? nil : partNoteChip(idx: idx, notes: notes, nowBeat: nowBeat, on: on, audible: audible, rail: rail, feed: feed)
            // RIFF SOURCE ferry §5.1: a reader's PLAY RIFF carries its source lane as a tab (riff part only), so the borrow shows from every tab.
            let riffSrc = (isNotes || isDrum) ? nil : line.riffSourceLaneResolved(ownLane: idx)
            EuclideousPartPlayButton(isNotes: isNotes, accent: accent, on: on, sounding: sounding, noteChip: noteChip,
                                     railEdge: (on && rail) ? (isNotes ? .bottom : .top) : nil, axLabel: label, heldByHeader: heldByHeader,
                                     riffSourceTab: riffSrc, riffSourceTabColor: riffSrc.map { lane100(laneAccents[$0 % laneAccents.count]) } ?? .clear,
                                     nameOverride: drumName, inert: drumInert) { cardBackToggle(idx, isNotes ? .notes : .riff) }
        }
        // HEADER MASTER SOLO (Paul 2026-11-21): the button glyph dims to 42 % while JUST this part is solo-silenced (a held PLAY RIFF / PLAY STACK) and the lane still sounds its other part — so the silent part reads as silent on every tab.
        .opacity(partOnlySilenced(idx, part: isNotes ? 1 : 0) ? EuclideousLaneDimStyle.opacity : 1)
        .animation(.easeInOut(duration: EuclideousLaneDimStyle.easeSeconds), value: partOnlySilenced(idx, part: isNotes ? 1 : 0)))
    }
    /// §4: the note chip for the tile's top line — the part's most recent note-on hit, from the SAME feed/sweep the strip + stack dots use (no second clock). nil ⇒ the word PLAY (§4.6: the part off / stopped / solo-silenced / the random card / no note-on yet).
    /// PERF (A1): `feed` is prebuilt by the caller's body eval — only the cheap newest-note-on → hit-step → chip mapping runs per tick.
    private func partNoteChip(idx: Int, notes: [NoteRollNote], nowBeat: Double, on: Bool, audible: Bool, rail: Bool, feed: EuclideousMixStripFeed?) -> EuclideousPartNoteChip? {
        guard rail, on, audible, clock.playing, let feed else { return nil }
        guard !feed.legs.isEmpty else { return nil }
        let cometRawAt: (Double) -> Double = { b in
            (feed.fill?.active ?? false)
                ? euclideousLaneCometChainRaw(beat: b, n: feed.n, dir: feed.dir, sub: feed.sub, chains: feed.chains ?? .off, legacySpanBeats: 0, fill: feed.fill)
                : (feed.chains.map { euclideousLaneCometChainRaw(beat: b, n: feed.n, dir: feed.dir, sub: feed.sub, chains: $0, legacySpanBeats: 0) }
                    ?? euclidCometRaw(mTickBeat: b, sub: feed.sub, spanBeats: 0, n: feed.n, dir: feed.dir))
        }
        let legIdx = min(max(0, feed.legs.count - 1), euclideousStripLegIndex(raw: cometRawAt(nowBeat), n: feed.n, legCount: feed.legs.count))
        let hits = feed.legs[legIdx].hits
        let hitSteps = (0..<feed.n).filter { $0 < hits.count && hits[$0].kind != .rhythmRest }
        return euclideousPartNoteChip(held: notes, hits: hits,
                                      stepOf: { euclideousStripNoteStep(raw: cometRawAt($0), n: feed.n, dir: feed.dir) ?? -1 },
                                      hitSteps: hitSteps, now: nowBeat)
    }
    /// The SOLO button of lane `idx` (§2-3), built here as an `AnyView` like every other leaf of the lane card (the page's construction chain has almost no stack to spare in a debug build).
    private func soloButton(_ idx: Int, _ accent: Color) -> AnyView {
        // ONE SOLO (2026-11-05): the tile is lit from the lane's two PART bits — full when both parts are soloed, half-lit when only the riff or only the notes is (soloed on MIX), off when neither
        let state = euclideousLaneSoloState(lane: idx, parts: euclideousSoloShownParts(laneLatched: soloMask, partLatched: partSoloMask, partHeld: partSoloHeld))
        return AnyView(EuclideousSoloPressable(lane: idx, accent: accent, latched: state == .both,
                                               partial: state == .riffOnly || state == .notesOnly, axValue: euclideousSoloAccessibilityValue(state: state),
                                               onDown: { onSoloDown(idx) }, onUp: { onSoloUp(idx, $0) }))
    }

    // MARK: - COLOUR HIERARCHY (this ferry §4): "lane colour is currently used at full strength in about
    // seven places per card, so nothing stands out." Three strengths of each lane's own accent, used
    // consistently instead of ad-hoc opacity values guessed per call site:
    //   LANE-100 — the full colour: lit hit cells in the shared comet bar (untouched, a pre-existing
    //     component), the selected lane's card outline, the RIFF/MASK tab on-dots, and the 1pt borders
    //     LANE-20 fills in §4.2 get.
    //   LANE-40  — the lane colour at 40% (§4.4's riff-pad tint was stronger than this; §5.2's rhythm
    //     picture hit cells use this tier).
    //   LANE-20  — the lane colour at 20% (§4.2's "selected choice" fills; §5.1/§5.3's picture fills).
    // Plain `.opacity()` is the correct, idiomatic way to render "at N% over the card background" in
    // SwiftUI — every one of these call sites already draws directly over that background, so the
    // composited result reads exactly as a blend with it, matching every other tint already in this file.
    private func lane100(_ c: Color) -> Color { c }
    private func lane20(_ c: Color) -> Color { c.opacity(0.2) }

    // PATTERN CONTROL BLOCK's own button styling (ratified PATTERN-tab-layout ferry, 2026-10-12, §6,
    // literal hexes) — a SEPARATE palette from the LANE-20/40/100 hierarchy above: "selected" still uses
    // LANE-20+LANE-100-border, but "unselected" is a fixed, lane-independent #2a2d34/#aab0ba (not an
    // opacity of the accent), and an ACTIVE EMITTER gets its own third look (solid LANE-100, dark text)
    // specifically so it reads differently from a selected option, per the ferry's own words.
    private let patternUnselectedFill = Color(hex: FourfoldStyle.control)   // STYLE PASS 1 §1.1 (was #2A2D34)
    private let patternUnselectedText = Color(hex: FourfoldStyle.label)   // STYLE PASS 1 §1.3 (was #AAB0BA)
    private let patternSelectedText = Color(hex: FourfoldStyle.value)
    private let patternEmitterActiveText = Color(hex: 0x0D0F14)

    /// Signed value text matching the ferry's own literal examples exactly: "+2" / "−1" (a true minus
    /// sign, U+2212, not the ASCII hyphen Swift's own string interpolation of a negative Int produces) /
    /// a bare "0" with NO sign at all. Used by TILT and OCT — the two fields whose §4 examples show a
    /// sign-free zero ("TILT 0", "OCT 0") alongside signed nonzero values.
    private func euclideousSigned(_ n: Int) -> String { n > 0 ? "+\(n)" : (n < 0 ? "−\(-n)" : "0") }
    // MARK: - The six sliders (usability ferry, 2026-10-12, REARRANGED same day — Paul: "3 vertical on
    // the left (count, hits, velocity) and 3 horizontal on the right (offset, tilt and gate)") — HITS ·
    // STEPS · OFFSET · TILT · GATE · VELOCITY, replacing the "5 pictures"/pad-value/commit/double-tap/
    // 2-finger machinery that used to live here entirely (`euclideousPadValues`/`euclideousAxisNames`/
    // `pointsPerUnit`/`euclideousPadPicture` + its 5 picture functions/`padBaseline`/`commitAxis`/
    // `doubleTapReset`/`applyAllDelta`/`euclideousApplyAllDelta`). The pure per-field logic (range/
    // fraction/value-at-touch/commit/revert/double-tap-default/the value-text formatter) lives in
    // Derivations.swift, reachable by the macOS unit-test target, and is fully orientation-agnostic —
    // only the layout (this function) and the slider's own gesture-bearing View (`EuclideousSlider`,
    // declared earlier in this file) needed to change for the rearrangement.

    /// LEFT: HITS/STEPS/VELOCITY stacked side by side, each a VERTICAL slider spanning the full row
    /// height. RIGHT: OFFSET/TILT/GATE stacked top to bottom, each a HORIZONTAL slider spanning the full
    /// right column's width. The two columns split the row's width in half with an `sp4` gap between
    /// them — no divider line here (unlike `patternControlBlock`'s own ratified 8pt/1pt-divider seam
    /// below this row, which came from a DIFFERENT, separately-ratified spec); nothing in this ask named
    /// one, so a plain gap was the simpler, unassuming choice.
    // RESTORED (2026-10-13, Paul: "I previously requested that three of the six sliders... be
    // horizontal, but this has been undone") — a same-day "exact dimensions" ferry had flattened all 6
    // into one row of equal-width VERTICAL sliders (HITS·TILT·STEPS·OFFSET·VEL·GATE), explicitly
    // retiring this two-column design; that flattening is reverted here per direct instruction, back to
    // the original two-column split (left column vertical, right column horizontal) `EuclideousSlider`
    // was always built to support either way (its own `travelPos`/`frac` are fully orientation-agnostic).
    /// RESTART CHAINS ferry §1.3 — the RHYTHM tab's upper zone: two equal halves. Left half: two equal
    /// columns (the HITS fader, full height; the STEPS stepper, §2.2). Right half: two equal rows (OFFSET,
    /// TILT), each a full-width horizontal slider with its label row pinned to the top (§2.3/§2.4) — VEL and
    /// GATE are gone from this tab (MIX's riff pad already edits them, §1.2); STEPS is no longer a slider.
    private func rhythmUpperZone(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, rowHeight: CGFloat) -> AnyView {
        // STACK DEPTH (2026-10-21, device crash `MidiSparkAU-2026-10-21-164149.ips`, "Thread stack size exceeded" in this function's right-half closure): in a DEBUG build every view value this
        // eager construction chain holds is a stack temporary — an `EuclideousSlider` is ~4 KB (it carries two `EuclidLine`s) and each opaque `some View` it is wrapped in is another dynamic
        // 4 KB alloca — so a closure holding several sliders at once, on the extension's 1 MB main-thread stack that the page's SwiftUI update chain already nearly fills, overflowed it. Every
        // piece below is therefore built by its own small function that returns an `AnyView` (the technique `laneCard` already uses for `laneTabRow` / `tabContent`): each callee's temporaries die
        // when it returns, and the closures in between only ever hold an 8-byte `AnyView`. Keep it that way (Docs/claude-playbook.md).
        let halfW = max(1, (fullWidth - sp4) / 2)
        return AnyView(HStack(spacing: sp4) {
            rhythmLeftHalf(idx, line, accent, halfW: halfW, rowHeight: rowHeight)
            rhythmRightHalf(idx, line, accent, halfW: halfW, rowHeight: rowHeight)
        }
        .frame(width: fullWidth, height: rowHeight))
    }
    /// LISTEN/FOLLOW (§5 of an earlier ferry, carried over): HITS and TILT show the partner's values at 42% opacity and can't be dragged while following; OFFSET stays live. STEPS (no longer
    /// a slider) isn't part of this set either — the stepper has no FOLLOW treatment of its own today (device-owed, §16, not silently assumed).
    /// RHYTHM POLISH §2.1: the HITS caption's colour — the lane colour 75 % toward #F2F4F7 (`euclideousHitsCaptionRGB`).
    private func hitsCaptionColour(_ idx: Int) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(laneAccents[idx % laneAccents.count]).getRed(&r, green: &g, blue: &b, alpha: &a)
        let c = euclideousHitsCaptionRGB((Double(r), Double(g), Double(b)))
        return Color(red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255)
    }
    private func rhythmLeftHalf(_ idx: Int, _ line: EuclidLine, _ accent: Color, halfW: CGFloat, rowHeight: CGFloat) -> AnyView {
        let leftColW = max(1, (halfW - sp4) / 2)
        return AnyView(HStack(spacing: sp4) {
            rhythmHitsSlider(idx, line, accent, width: leftColW, height: rowHeight)
            rhythmStepsStepper(idx, line, accent, width: leftColW, height: rowHeight)
        }
        .frame(width: halfW, height: rowHeight))
    }
    /// RESTART CHAINS ferry §1.3: the right half is TWO equal rows (OFFSET, TILT), each a full-width horizontal slider with its label row pinned to the top (§2.3/§2.4).
    /// RHYTHM POLISH ferry (2026-10-22) §1.2: the right half is now THREE equal rows, sp4 apart — OFFSET, TILT and the direction row (the three directions + FLIP HITS) — each `(rowHeight − 8) / 3` tall (38.67 at the reference).
    private func rhythmRightHalf(_ idx: Int, _ line: EuclidLine, _ accent: Color, halfW: CGFloat, rowHeight: CGFloat) -> AnyView {
        let rowH = EuclideousRhythmGeometry.rightRowH(upperH: rowHeight)
        return AnyView(VStack(spacing: sp4) {
            rhythmOffsetRow(idx, line, accent, width: halfW, height: rowH)
            rhythmTiltRow(idx, line, accent, width: halfW, height: rowH)
            // FILL TAB ferry (Paul 2026-11-13): the direction row is just the three directions now — FLIP HITS moved to the lower zone's freed right half (the old `directionFlipRow` wrapper is gone).
            directionRow(idx, line, accent, rowH: rowH).frame(width: halfW, height: rowH)
        }
        .frame(width: halfW, height: rowHeight))
    }
    // LISTEN REBUILT (2026-10-23): HITS/TILT no longer show a partner's value at reduced opacity while
    // individually "following" — §7's "a tab is either fully the lane's own or fully paused" replaces that
    // old per-slider dim with the RHYTHM tab's own full-tab pause overlay (`listenPausedOverlay`), which
    // covers every control at once, including this one, whenever RHYTHM is COPY/FILL.
    private func rhythmHitsSlider(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat) -> AnyView {
        AnyView(EuclideousSlider(
            field: .hits, line: line, accent: accent, width: width, height: height, horizontal: false,
            onCommit: { mutate in edit(idx, mutate) },
            onDoubleTap: { edit(idx) { euclideousSliderDoubleTapDefault(.hits, &$0) } },
            onRevertToEuclid: { edit(idx) { $0.customHits = nil } },
            lockActive: lockLocked(idx), lockOutline: lockOn(idx, .hits) ? accent : nil, onLockTouch: lockTouch(idx),
            heroCaption: hitsCaptionColour(idx)))
    }
    private func rhythmStepsStepper(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat) -> AnyView {
        AnyView(EuclideousStepsStepper(
            line: line, accent: accent, width: width, height: height,
            onCommit: { newStep, mutate in editStep(idx, newStep, mutate) },
            onToggleValueBoxTap: {
                if stepsPickerLane == idx { stepsPickerLane = nil }
                else { stepsPickerLane = idx; restartEditorLane = nil }
            },
            lockActive: lockLocked(idx), lockMomentary: lockMomentary(idx), lockOutline: lockOn(idx, .steps) ? accent : nil, onLockTouch: lockTouch(idx)))
    }
    private func rhythmOffsetRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat) -> AnyView {
        AnyView(EuclideousSlider(
            field: .offset, line: line, accent: accent, width: width, height: height, horizontal: true,
            touchPad: 2,
            onCommit: { mutate in edit(idx, mutate) },
            onDoubleTap: { edit(idx) { euclideousSliderDoubleTapDefault(.offset, &$0) } },
            onRevertToEuclid: { edit(idx) { $0.customHits = nil } },
            topAlignLabelRow: true,
            lockActive: lockLocked(idx), lockOutline: lockOn(idx, .offset) ? accent : nil, onLockTouch: lockTouch(idx)))
    }
    private func rhythmTiltRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat) -> AnyView {
        AnyView(EuclideousSlider(
            field: .tilt, line: line, accent: accent, width: width, height: height, horizontal: true,
            touchPad: 2,
            onCommit: { mutate in edit(idx, mutate) },
            onDoubleTap: { edit(idx) { euclideousSliderDoubleTapDefault(.tilt, &$0) } },
            onRevertToEuclid: { edit(idx) { $0.customHits = nil } },
            topAlignLabelRow: true,
            // Floors ferry (2026-10-23): pure annotation, not the control — drops first as the row shrinks.
            endLabels: EuclideousRhythmGeometry.showsEndLabels(rowH: height) ? ("EARLY", "LATE") : nil,
            lockActive: lockLocked(idx), lockOutline: lockOn(idx, .tilt) ? accent : nil, onLockTouch: lockTouch(idx)))
    }

    // MARK: - EUCLID tab v2 (2026-11-15) §2 — the rebuilt tab body (Row A steppers + OFFSET/TILT · Row B rates/feel · Row C directions/FLIP/LET RING)

    /// §2: the whole EUCLID tab's controls, each its own small `AnyView` leaf placed at its frame (the 1 MB stack discipline — the closures in between hold only 8-byte `AnyView`s). Frames come from the one pure `euclideousEuclidTabLayout`.
    private func euclidTabV2Body(_ idx: Int, _ line: EuclidLine, _ accent: Color, W: CGFloat, H: CGFloat) -> AnyView {
        let L = euclideousEuclidTabLayout(W: W, H: H)
        return AnyView(ZStack(alignment: .topLeading) {
            euclidV2Place(euclidV2Hits(idx, line, accent, size: L.hitsCol.size), L.hitsCol)
            euclidV2Place(euclidV2Steps(idx, line, accent, size: L.stepsCol.size), L.stepsCol)
            euclidV2Place(euclidV2Offset(idx, line, accent, size: L.offset.size), L.offset)
            euclidV2Place(euclidV2Tilt(idx, line, accent, size: L.tilt.size), L.tilt)
            euclidV2Place(euclidV2FromRow(idx, line, accent, size: L.from.size), L.from)   // EUCLID FROM §5
            // Row B: columns 0–5 the six rate divisions, 6–8 EVEN / DOT / TRIP.
            ForEach(0..<9, id: \.self) { i in euclidV2Place(euclidV2RowBTile(idx, line, accent, i: i, size: L.colTile(i, y: L.rowBY).size), L.colTile(i, y: L.rowBY)) }
            // Row C: columns 0–2 the three directions, group 1 (cols 4–6) FLIP HITS, group 2 (cols 7–9) LET RING.
            ForEach(0..<3, id: \.self) { i in euclidV2Place(euclidV2DirTile(idx, line, accent, i: i, size: L.colTile(i, y: L.rowCY).size), L.colTile(i, y: L.rowCY)) }
            euclidV2Place(euclidV2FlipTile(idx, line, accent, size: L.groupTile(1, y: L.rowCY).size), L.groupTile(1, y: L.rowCY))
            euclidV2Place(euclidV2RingTile(idx, line, accent, size: L.groupTile(2, y: L.rowCY).size), L.groupTile(2, y: L.rowCY))
        }
        .frame(width: W, height: H, alignment: .topLeading))
    }
    /// Place a fully-built (framed + gestured) leaf at its frame — the gesture lives INSIDE the leaf, so the `.offset` here moves the hit area with it ([[feedback_swiftui-offset-before-gesture]]).
    private func euclidV2Place(_ v: AnyView, _ f: CGRect) -> some View { v.offset(x: f.minX, y: f.minY) }

    /// EUCLID FROM §5: the FROM row under OFFSET/TILT — a "FROM" key (OFFSET's label style) then one chip per OTHER lane in
    /// lane order. Tap an unlit chip to follow it (relative offset 0); tap the lit one to stop. A chip whose lane already
    /// follows THIS one is LOCKED (§5.5, `euclideousFromFollowsChain`) and ignores taps, so no loop can be made.
    private func euclidV2FromRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        let others = (0..<4).filter { $0 != idx }
        let keyW: CGFloat = 38   // "FROM" at 10 pt mono + OFFSET's 10 pt label inset (device-owed; see §12)
        let lay = euclideousEuclidFromRowLayout(size: size, keyWidth: keyW, chipCount: others.count)
        let current = line.euclidFromResolved(ownLane: idx)
        return AnyView(ZStack(alignment: .topLeading) {
            Text("FROM").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(0.8)
                .foregroundColor(Color(hex: FourfoldStyle.key)).lineLimit(1)
                .frame(width: lay.key.width, height: lay.key.height, alignment: .leading)
                .offset(x: lay.key.minX, y: lay.key.minY)
            ForEach(Array(others.enumerated()), id: \.element) { pair in
                let oL = pair.element, f = lay.chips[pair.offset]
                euclidV2FromChip(idx: idx, otherLane: oL, lit: current == oL,
                                 locked: euclideousFromFollowsChain(lines, oL, idx), size: f.size)
                    .offset(x: f.minX, y: f.minY)
            }
        }.frame(width: size.width, height: size.height, alignment: .topLeading))
    }
    /// §5.2/§5.4/§5.5: one FROM chip — an 8 pt lane-colour dot + the lane number, the pair centred. Lit = the rate buttons'
    /// selected look (#DFE3EA fill + #0D0F14 ink), the dot keeping its lane colour; locked = no fill, a 1 pt dashed #3A3E47
    /// border, number #4A4E57, the dot at 40 %, no taps.
    private func euclidV2FromChip(idx: Int, otherLane oL: Int, lit: Bool, locked: Bool, size: CGSize) -> AnyView {
        let laneC = laneAccents[oL % laneAccents.count]
        let face = HStack(spacing: 5) {
            Circle().fill(laneC.opacity(locked ? 0.4 : 1)).frame(width: 8, height: 8)
            Text("\(oL + 1)").font(.system(size: 12, weight: .heavy, design: .monospaced)).lineLimit(1)
                .foregroundColor(locked ? Color(hex: 0x4A4E57) : Color(hex: FourfoldSelect.switchInk(lit)))
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: 7).fill(locked ? Color.clear : (lit ? Color(hex: FourfoldStyle.selectedFill) : patternUnselectedFill)))
        .overlay { if locked { RoundedRectangle(cornerRadius: 7).strokeBorder(Color(hex: 0x3A3E47), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) } }
        .contentShape(Rectangle())
        let axLabel = "Lane \(oL + 1)" + (locked ? ", follows you" : "")
        let tapped = AnyView(face.onTapGesture {
            if lit { edit(idx) { $0.euclidFrom = nil; $0.euclidFromOffset = nil } }       // §5.3: stop following
            else { edit(idx) { $0.euclidFrom = oL; $0.euclidFromOffset = 0 } }             // §5.3: follow, relative offset 0
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(axLabel)
        .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton))
        // §5.5: a locked chip ignores taps and reads dimmed.
        return locked ? AnyView(face.allowsHitTesting(false).accessibilityElement(children: .ignore).accessibilityLabel(axLabel)) : tapped
    }

    /// §2.1: HITS — the new stepper in `lane100` (the one place on the tab, with OFFSET/TILT, the lane colour shows). Same commit funnel as the fader (`euclideousSliderCommit(.hits, snapshot:)` via `edit(idx,)`).
    private func euclidV2Hits(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        // EUCLID FROM §6.1: while following, HITS shows the EFFECTIVE (inherited) count in the ROOT's lane100, with a 50 % root-colour
        // border, and edits write the ROOT (amendment §1.2). Non-following ⇒ root == idx, dispLine == line ⇒ unchanged.
        let root = euclideousEuclidRoot(lines, idx).root, following = root != idx
        let dispLine = following ? euclideousEffectiveLine(lines, idx) : line
        let rootC = laneAccents[root % laneAccents.count]
        let (border, bw) = euclidFollowBorder(idx: idx, root: root, following: following, rootC: rootC)
        return AnyView(EuclideousHitsStepper(line: dispLine, width: size.width, height: size.height, heroColour: lane100(following ? rootC : accent),
            onCommit: { mutate in edit(root, mutate); if following { euclidPulseEdit(root: root, follower: idx) } },
            lockActive: lockLocked(idx), lockMomentary: lockMomentary(idx), lockOutline: lockOn(idx, .hits) ? accent : nil, onLockTouch: lockTouch(idx),
            followBorder: border, followBorderWidth: bw, followSpeak: following ? root + 1 : nil))
    }
    /// §2.2/§2.3: the value-box border for lane `idx` — nil for a plain lane; the root's colour @50% (1 pt) for a follower at rest;
    /// full strength (2 pt) on the edited FOLLOWER and on the ROOT while a write-through edit is pulsing. Other followers stay @50%.
    private func euclidFollowBorder(idx: Int, root: Int, following: Bool, rootC: Color) -> (Color?, CGFloat) {
        let pulsedRoot = !following && euclidPulse?.root == idx
        let pulsedFollower = following && euclidPulse?.follower == idx
        let colour: Color? = following ? (pulsedFollower ? rootC : rootC.opacity(0.5)) : (pulsedRoot ? rootC : nil)
        return (colour, (pulsedRoot || pulsedFollower) ? 2 : 1)
    }
    /// §2.2: STEPS — the existing stepper (its number bumped to 32 pt to match HITS, kept neutral #F2F4F7). Tap the value box to open the length picker.
    private func euclidV2Steps(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        // EUCLID FROM §6.1: while following, STEPS shows the EFFECTIVE count in the ROOT's lane100 (switched from the neutral white),
        // with a 50 % root-colour border, and the +/−/drag write the ROOT (amendment §1.2). The length-picker popup still targets idx
        // (its write-through is handled with the strip tap in slice 6). Non-following ⇒ unchanged.
        let root = euclideousEuclidRoot(lines, idx).root, following = root != idx
        let dispLine = following ? euclideousEffectiveLine(lines, idx) : line
        let rootC = laneAccents[root % laneAccents.count]
        let (border, bw) = euclidFollowBorder(idx: idx, root: root, following: following, rootC: rootC)
        return AnyView(EuclideousStepsStepper(line: dispLine, accent: accent, width: size.width, height: size.height,
            onCommit: { newStep, mutate in editStep(root, newStep, mutate); if following { euclidPulseEdit(root: root, follower: idx) } },
            onToggleValueBoxTap: { if stepsPickerLane == idx { stepsPickerLane = nil } else { stepsPickerLane = idx; restartEditorLane = nil } },
            valueColour: following ? lane100(rootC) : nil, followBorder: border, followBorderWidth: bw, followSpeak: following ? root + 1 : nil,
            lockActive: lockLocked(idx), lockMomentary: lockMomentary(idx), lockOutline: lockOn(idx, .steps) ? accent : nil, onLockTouch: lockTouch(idx)))
    }
    /// §2.3 / §4: OFFSET — the existing horizontal slider in the taller frame; drawn at 42 % (still live) when every OFFSET gives the same played pattern (`euclideousOffsetIsInert`).
    private func euclidV2Offset(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        // EUCLID FROM §6.3: while following, OFFSET becomes the RELATIVE offset (+n) — it reads/writes `euclidFromOffset`,
        // not `rotate`, over the source's STEPS. Its own slider (writing `rotate`) is unreachable while following.
        if euclideousEuclidRoot(lines, idx).root != idx { return euclidV2FromOffset(idx, line, accent, size: size) }
        return AnyView(EuclideousSlider(field: .offset, line: line, accent: accent, width: size.width, height: size.height, horizontal: true, touchPad: 2,
            onCommit: { mutate in edit(idx, mutate) },
            onDoubleTap: { edit(idx) { euclideousSliderDoubleTapDefault(.offset, &$0) } },
            onRevertToEuclid: { edit(idx) { $0.customHits = nil } },
            topAlignLabelRow: true,
            lockActive: lockLocked(idx), lockOutline: lockOn(idx, .offset) ? accent : nil, onLockTouch: lockTouch(idx))
            .opacity(euclideousOffsetIsInert(line) ? 0.42 : 1))
    }
    /// §6.3: the OFFSET slider while following — "+n" (`euclidFromOffset`, 0…STEPS−1) over the source's STEPS, filled in THIS
    /// lane's colour, a 2 pt source-colour @50% marker at the +0 leading edge; a drag writes `euclidFromOffset` (one undo step via
    /// the HITS funnel's gesture coalescing). Look modelled on `EuclideousSlider`'s horizontal track (device-owed).
    private func euclidV2FromOffset(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        let n = max(2, euclideousEffectiveEuclid(lines, idx).steps)
        let rel = max(0, min(n - 1, line.euclidFromOffsetResolved))
        let srcC = line.euclidFromResolved(ownLane: idx).map { laneAccents[$0 % laneAccents.count] } ?? accent
        let inset: CGFloat = 6
        let trackW = max(1, size.width - inset * 2)
        let frac = CGFloat(rel) / CGFloat(n - 1)
        let srcLane = (line.euclidFromResolved(ownLane: idx) ?? 0) + 1
        return AnyView(ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x22252C))
            Rectangle().fill(accent.opacity(0.2)).frame(width: max(0, trackW * frac), height: size.height).offset(x: inset)
            Rectangle().fill(accent).frame(width: 2, height: size.height).offset(x: inset + max(0, trackW * frac) - 1)   // the value edge, lane colour
            Rectangle().fill(srcC.opacity(0.5)).frame(width: 2, height: size.height).offset(x: inset)                    // §6.3: the +0 leading edge, source colour @50%
            HStack {
                Text("OFFSET").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(0.8).foregroundColor(Color(hex: FourfoldStyle.key))
                Spacer(minLength: 4)
                Text("+\(rel)").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
            }.padding(.horizontal, 10).padding(.top, 9)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            let x = min(max(0, g.location.x - inset), trackW)
            let target = max(0, min(n - 1, Int((x / trackW * CGFloat(n - 1)).rounded())))
            if target != line.euclidFromOffsetResolved { edit(idx) { $0.euclidFromOffset = target } }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Offset")
        .accessibilityValue("plus \(rel) from lane \(srcLane)")
        .accessibilityAdjustableAction { dir in
            let t = dir == .increment ? min(n - 1, rel + 1) : max(0, rel - 1)
            if t != rel { edit(idx) { $0.euclidFromOffset = t } }
        })
    }
    /// §2.4 / §4: TILT — the existing horizontal slider (EARLY/LATE labels), 42 % when inert (true on a hand-edited lane — the engine ignores TILT there). TILT always shows its value now (§3: EDITED gone).
    private func euclidV2Tilt(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        AnyView(EuclideousSlider(field: .tilt, line: line, accent: accent, width: size.width, height: size.height, horizontal: true, touchPad: 2,
            onCommit: { mutate in edit(idx, mutate) },
            onDoubleTap: { edit(idx) { euclideousSliderDoubleTapDefault(.tilt, &$0) } },
            onRevertToEuclid: { edit(idx) { $0.customHits = nil } },
            topAlignLabelRow: true,
            endLabels: EuclideousRhythmGeometry.showsEndLabels(rowH: size.height) ? ("EARLY", "LATE") : nil,
            lockActive: lockLocked(idx), lockOutline: lockOn(idx, .tilt) ? accent : nil, onLockTouch: lockTouch(idx))
            .opacity(euclideousTiltIsInert(line) ? 0.42 : 1))
    }
    /// §2.9 / §2.10: a Row-B/C tile — NEUTRAL (#DFE3EA fill + #0D0F14 ink selected, tile fill + #AAB0BA off), NO border either way; the lane colour stays off this row (it lives only on HITS + OFFSET/TILT). Lock
    /// behaviour (the lane-tap finger-counting and the dashed lock-mode outline, which is a separate indicator in the lane colour) is unchanged (§6). `lock == nil` ⇒ no lock field (LET RING).
    private func euclidV2Tile<Face: View>(_ idx: Int, lock: EuclideousLockControl?, on: Bool, size: CGSize, ax: String, axValue: String? = nil, help: String? = nil, toggleTrait: Bool = false,
                                          action: @escaping () -> Void, @ViewBuilder face: () -> Face) -> AnyView {
        let laneC = laneAccents[idx % laneAccents.count]
        let core = face()
            .frame(width: size.width, height: size.height)
            .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color(hex: FourfoldStyle.selectedFill) : patternUnselectedFill))
            .contentShape(Rectangle())
            .modifier(laneTapMod(idx) { action() })
            .modifier(EuclideousLockOutline(on: lock.map { lockOn(idx, $0) } ?? false, accent: laneC))   // LANE LOCK 5.4 — orthogonal to §2.10's selected colour
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ax)
            .accessibilityValue(axValue ?? "")
        let helped = help.map { AnyView(core.euclideousHelp($0)) } ?? AnyView(core)
        return toggleTrait ? AnyView(helped.ringToggleTrait())
                           : AnyView(helped.accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton))
    }
    /// §2.5: Row B — the six rate divisions (cols 0–5) then EVEN / DOT / TRIP (cols 6–8, the note glyphs dropped for words). Writes `line.rate` through the same `euclideousRateFromDivisionFeel` the rate grid used.
    private func euclidV2RowBTile(_ idx: Int, _ line: EuclidLine, _ accent: Color, i: Int, size: CGSize) -> AnyView {
        let (curDiv, curFeel) = euclideousRateDivisionFeel(line.rate ?? euclideousUnsetLaneRate)
        if i < 6 {
            let labels = ["1/1", "1/2", "1/4", "1/8", "1/16", "1/32"]
            let on = i == curDiv
            // EUCLID FROM §6.5: while following, the SELECTED rate button carries a 2nd line — the speed against the SOURCE
            // (source step duration ÷ this lane's). Rate stays the lane's OWN (the action still writes idx).
            let src = line.euclidFromResolved(ownLane: idx)
            let fBeats = (line.rate ?? euclideousUnsetLaneRate).beats
            let sBeats = src.map { (lines[$0].rate ?? euclideousUnsetLaneRate).beats }
            let ratio: String? = (on && sBeats != nil) ? euclideousSpeedRatioText(sourceBeats: sBeats!, followerBeats: fBeats) : nil
            return euclidV2Tile(idx, lock: .rate, on: on, size: size, ax: "Rate \(labels[i])",
                                axValue: (on && sBeats != nil) ? euclideousSpeedRatioVoiceOver(sourceBeats: sBeats!, followerBeats: fBeats) + " against lane \((src ?? 0) + 1)" : lockSpoken(idx, .rate, ""),
                                action: { edit(idx) { $0.rate = euclideousRateFromDivisionFeel(division: i, feel: curFeel) } }) {
                VStack(spacing: 0) {
                    Text(labels[i]).font(.system(size: 12, weight: .heavy, design: .monospaced)).lineLimit(1)
                        .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
                    if let r = ratio {
                        Text(r).font(.system(size: 8, weight: .heavy, design: .monospaced)).lineLimit(1)
                            .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)).opacity(0.6))
                    }
                }
            }
        }
        let f = i - 6
        let labels = ["EVEN", "DOT", "TRIP"], names = ["Straight", "Dotted", "Triplet"]
        let on = f == curFeel
        return euclidV2Tile(idx, lock: .rate, on: on, size: size, ax: names[f], axValue: lockSpoken(idx, .rate, ""),
                            action: { edit(idx) { $0.rate = euclideousRateFromDivisionFeel(division: curDiv, feel: f) } }) {
            Text(labels[f]).font(.system(size: 9.5, weight: .heavy, design: .monospaced)).tracking(0.5).lineLimit(1)
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
        }
    }
    /// §2.6: Row C — the three directions, each the new playhead icon (`EuclideousEuclidDirIcon`, not the RIFF arrows). Writes `chooseDirection`, unchanged.
    private func euclidV2DirTile(_ idx: Int, _ line: EuclidLine, _ accent: Color, i: Int, size: CGSize) -> AnyView {
        let dirs: [(EuclidDir, String)] = [(.bkw, "Backward"), (.pingpong, "Ping-pong"), (.fwd, "Forward")]
        let (dir, name) = dirs[i]
        let on = line.directionResolved == dir
        return euclidV2Tile(idx, lock: .direction, on: on, size: size, ax: name, axValue: lockSpoken(idx, .direction, ""),
                            action: { edit(idx) { $0.chooseDirection(dir) } }) {
            EuclideousEuclidDirIcon(dir: dir)
                .stroke(on ? Color(hex: FourfoldStyle.selectedInk) : patternUnselectedText, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: 22, height: 18)
        }
    }
    /// §2.7 / FLIP HITS as a ONE-OFF (Paul 2026-11-20): a momentary ACTION (no persistent on-state) — `flipHits` bakes the inverted
    /// pattern into `customHits` so the drag controls keep working. The tile spins 360° around Y on each tap to show the flip.
    private func euclidV2FlipTile(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        let tile = euclidV2Tile(idx, lock: nil, on: false, size: size, ax: EuclideousFlipHits.accessibilityLabel,
                                help: "Flip the lane: every hit becomes a rest and every rest a hit (one step)", action: { flipHits(idx) }) {
            VStack(spacing: 1) { Text(EuclideousFlipHits.lines[0]).tracking(0.64); Text(EuclideousFlipHits.lines[1]).tracking(0.64) }
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(false)))
        }
        return AnyView(tile
            .rotation3DEffect(.degrees(Double(euclidFlipSpin[idx]) * 360), axis: (x: 0, y: 1, z: 0))
            .animation(.easeInOut(duration: 0.4), value: euclidFlipSpin[idx]))
    }
    /// §2.7: LET RING (group 2) — `notesRing` (relabelled from RING), unchanged. Not a lock field.
    private func euclidV2RingTile(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        let on = line.notesRingResolved
        return euclidV2Tile(idx, lock: nil, on: on, size: size, ax: "Let ring", axValue: on ? "on" : "off",
                            help: "Stack notes ring to the end of the pass, then clear — like a sustain pedal", toggleTrait: true, action: { edit(idx) { $0.notesRing = on ? nil : true } }) {
            Text("LET RING").font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.5).lineLimit(1)
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
        }
    }

    // MARK: LANE LOCK — the normal card's side (§5, §6)
    private func lockOf(_ idx: Int) -> EuclideousLaneLock { idx < locks.count ? locks[idx] : EuclideousLaneLock() }
    private func lockLocked(_ idx: Int) -> Bool { FourfoldStackProbe.note(); return lockOf(idx).isLocked }
    /// 6.9: a lane locked on the BEAT grid — its tap-controls act on touch-down. Everything else (an unlocked lane, a bar grid) behaves exactly as before.
    private func lockMomentary(_ idx: Int) -> Bool { let l = lockOf(idx); return l.isLocked && l.gridResolved == .beat }
    /// 5.4: the controls of lane `idx` whose value differs from its locked state — empty unless the lane is locked and has moved. One list (`euclideousLockChangedControls`), asked per control.
    private func lockDiff(_ idx: Int) -> Set<EuclideousLockControl> {
        let l = lockOf(idx)
        guard l.isLocked, let st = l.state, idx < lines.count else { return [] }
        return euclideousLockChangedControls(from: st, to: lines[idx])
    }
    private func lockOn(_ idx: Int, _ c: EuclideousLockControl) -> Bool { lockLocked(idx) && lockDiff(idx).contains(c) }
    private func lockTouch(_ idx: Int) -> (Bool) -> Void { { down in onLockHeld(idx, down) } }
    /// 5.6: a control with an outline adds ", will snap back" to its spoken value.
    private func lockSpoken(_ idx: Int, _ c: EuclideousLockControl, _ value: String) -> String { euclideousLockAppendSnapWords(value, outlined: lockOn(idx, c)) }
    @State private var lockCometHeld: [[Int]] = [[], [], [], []]
    @State private var lockOverlayHeld: [Bool] = [false, false, false, false]
    /// A finger on lane `card`'s comet bar edits `lane`'s pattern (every lane for a two-finger gesture): the locked lanes among them count as held until it lifts — exactly the lanes counted at touch-down / when the gesture widened.
    private func lockCometTouch(_ card: Int, lane: Int, down: Bool, all: Bool) {
        guard card >= 0, card < lockCometHeld.count else { return }
        if down {
            for t in (all ? [0, 1, 2, 3] : [lane]) where lockLocked(t) && !lockCometHeld[card].contains(t) { lockCometHeld[card].append(t); onLockHeld(t, true) }
        } else if !lockCometHeld[card].isEmpty {
            let held = lockCometHeld[card]; lockCometHeld[card] = []
            for t in held { onLockHeld(t, false) }
        }
    }
    /// 6.2: "its STEPS picker or restart editor is open" (and the NOTES picker, which writes a lock field too) counts as a finger on the lane: opening is touch-down, closing is lift.
    private var lockOverlayMask: Int {
        (0..<4).reduce(0) { m, i in m | (((stepsPickerLane == i || restartEditorLane == i || notesPickerOpen.contains(i) || riffSourcePickerLane == i) ? 1 : 0) << i) }
    }
    private func laneTapMod(_ idx: Int, tapMaxSeconds: Double? = nil, onHold: ((Bool) -> Void)? = nil, _ action: @escaping () -> Void) -> EuclideousLaneTap {
        EuclideousLaneTap(locked: lockLocked(idx), momentary: lockMomentary(idx), onTouch: lockTouch(idx), action: action, tapMaxSeconds: tapMaxSeconds, onHold: onHold)
    }
    private func lockOutlineMod(_ idx: Int, _ c: EuclideousLockControl, _ accent: Color) -> EuclideousLockOutline {
        EuclideousLockOutline(on: lockOn(idx, c), accent: accent)
    }
    /// The ring (5.5: once per snap / capture) as ONE value in the card's modifier chain. (TAB STRIP 2026-10-29: the badge left this overlay for the card's top row — `lockBadgeView` — and the tab dots went with the tab row.)
    private func lockCardOverlays(_ idx: Int, width: CGFloat, accent: Color) -> AnyView {
        AnyView(ZStack(alignment: .topLeading) {
            EuclideousLockRing(start: idx < lockRingStart.count ? lockRingStart[idx] : nil, accent: accent, radius: 12, reduceMotion: reduceMotion)
        })
    }
    /// 5.1 / 5.2 (TAB STRIP §6.2): the badge in the card's top row, before SOLO — never dimmed; nil for an unlocked lane (its top row is unchanged). The back's top row is this same row, so the badge shows there too.
    private func lockBadgeView(_ idx: Int) -> AnyView? {
        guard lockLocked(idx), let st = lockOf(idx).state, idx < lines.count else { return nil }
        let accent = laneAccents[idx % laneAccents.count]
        return AnyView(EuclideousLockBadgeView(lane: idx, accent: accent, deviated: euclideousLockDeviated(line: lines[idx], from: st), grid: lockOf(idx).gridResolved,
                                               held: idx < lockHeld.count && lockHeld[idx], running: clock.playing, tempo: clock.tempo, barBeats: clock.beatsPerBar,
                                               beatAt: { walkTagBeat(at: $0) },
                                               onTap: { onLockCommand(idx, .unlock) }, onHold: { onLockCommand(idx, .capture) }))
    }

    // MARK: LANE LOCK — the lane card in lock mode (§4)
    private func euclideousLockLaneCard(_ idx: Int, width: CGFloat, height: CGFloat) -> AnyView {
        let accent = laneAccents[idx % laneAccents.count]
        let lock = idx < locks.count ? locks[idx] : EuclideousLaneLock()
        let autoRate = euclideousUnsetLaneRate
        return AnyView(EuclideousLockCardView(lane: idx, size: CGSize(width: width, height: height), accent: accent,
                                              line: idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all), lock: lock, autoRate: autoRate,
                                              held: idx < lockHeld.count && lockHeld[idx], running: clock.playing, tempo: clock.tempo, barBeats: clock.beatsPerBar,
                                              beatAt: { walkTagBeat(at: $0) }, ringStart: idx < lockRingStart.count ? lockRingStart[idx] : nil, reduceMotion: reduceMotion,
                                              onTap: { onLockCommand(idx, lock.isLocked ? .unlock : .lock) },
                                              onHold: { onLockCommand(idx, .capture) },
                                              onGrid: { onLockCommand(idx, .setGrid($0)) }))
    }

    // MARK: RANDOM MODE — the lane card's picture mode (§3)
    @ViewBuilder private func euclideousRandomLaneCard(_ idx: Int, width: CGFloat, height: CGFloat) -> some View {
        let accent = laneAccents[idx % laneAccents.count]
        // §3.3: a card whose normal tab is LISTEN shows RHYTHM in random mode.
        let tab = euclideousRandomTab[idx]
        let state = euclideousRandomRolls[idx][tab.rawValue]
        let line = euclideousRandomEffectiveLine(lane: idx)
        let displayLine = euclideousRandomHeldLane == idx ? (state.original ?? line) : line
        let slot = euclideousRandomPendingSlot(lane: idx, tab: tab)
        EuclideousRandomCardView(lane: idx, width: width, height: height, accent: accent, line: displayLine,
                                  riffRanks: effectiveGridRanks, riffColumns: walkColumns, tab: tab, state: state, holding: euclideousRandomHeldLane == idx,
                                  onSelectTab: { t in
                                      if euclideousRandomHeldLane == idx { euclideousRandomHoldEnded(lane: idx) }   // release the OLD tab's render-thread override before switching
                                      euclideousRandomTab[idx] = t
                                  },
                                  onThrow: { euclideousRandomThrow(lane: idx) },
                                  onTweak: { euclideousRandomTweak(lane: idx) },
                                  onBack: { euclideousRandomBack(lane: idx) },
                                  onKeep: { euclideousRandomKeep(lane: idx) },
                                  onHoldBegan: { euclideousRandomHoldBegan(lane: idx) },
                                  onHoldEnded: { euclideousRandomHoldEnded(lane: idx) },
                                  clockPlaying: clock.playing, clockAnchor: clock.anchor, clockAnchorAt: clock.anchorAt,
                                  clockTempo: clock.tempo, clockBeatsPerBar: clock.beatsPerBar,
                                  landingBeat: slot < pendingRolls.count ? pendingRolls[slot]?.landingBeat : nil,
                                  pulseFeed: pulseFeed, pulseScale: euclideousPulseScale(level: pulseLevel), pulseLive: pulseLive,
                                  laneLocked: lockLocked(idx),
                                  // PLAY RIFF / PLAY STACK ferry (2026-11-07) §1.4: the SAME PLAY buttons the normal lane card uses — not a second derivation. (rail: false — the random-mode card has no rail overlay, so the tiles keep rounded corners.)
                                  playRiffView: partPlayButton(idx, isNotes: false, rail: false),
                                  playStackView: partPlayButton(idx, isNotes: true, rail: false))
    }

    // MARK: - Per-lane tab row + content (Paul 2026-10-07, §2.6)

    // MARK: - Per-lane tab content
    // (TAB STRIP 2026-10-29: the card's own tab row — `laneTabRow` / `laneTabLabel` / `tabDecor` and the lock dots — is gone; the page's lane strip chooses the tab. The pure helpers it used —
    // `euclideousRhythmTabCount`, `euclideousPausedTabHeaderText`, `euclideousTabAccessibilityLabel`, `euclideousLockChangedTabs` — stay in Derivations.swift, untouched.)

    /// LAYOUT (PATTERN-tab-layout ferry, ratified 2026-10-12, literal §1: "the content is 84pt tall: two
    /// lines of 38pt with a 4pt gap between them"): `contentAreaH` is the WHOLE space this tab's content
    /// has to work with; PATTERN gives its one fixed 80pt block (`patternControlBlock` — RATE/DIRECTION/
    /// INV/emitters) and stretches the 6 sliders into whatever's left. MASK has no equivalent fixed-vs-
    /// stretchy split today (`maskLine2` is its one fixed row), so its step-bar (`maskCometRow`) simply
    /// grows to fill everything PATTERN's own fixed block would have otherwise sat above.
    @ViewBuilder private func tabContent(_ idx: Int, _ line: EuclidLine, _ tab: EuclideousLaneTab, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        switch tab {
        case .rhythm:
            // EUCLID tab v2 (2026-11-15): the whole tab is now ONE `euclidTabV2Body` (Row A steppers + the taller OFFSET/TILT, Row B rates/feel, Row C directions/FLIP/LET RING on the nine-column grid) — the old
            // `VStack { rhythmUpperZone; patternControlBlock }` (both kept compiled, unmounted) is replaced. The ANSWER strip, the borrowed-dim and the STEPS picker overlay are unchanged.
            // ANSWER (§8.1–§8.3): while RHYTHM is on (cycling or not) a 38 pt strip — DELAY · FEEL · SPEED · DIRECTION — sits across the top and the body gives up its height. RHYTHM on WITHOUT cycle is
            // BORROWED: the body draws at 18 %, takes no touches, and the card sits centred over it. The STEPS picker covers the whole body, strip included.
            let stripShown = line.answerRhythmOnResolved
            let stripH: CGFloat = stripShown ? 38 : 0
            let belowStripH = contentAreaH - (stripShown ? stripH + sp4 : 0)
            let pickerEditorH = contentAreaH
            let borrowed = euclideousAnswerBorrowedTabs(line, notesReadsRiff: true).rhythm
            ZStack(alignment: .topLeading) {
                VStack(spacing: sp4) {
                    if stripShown { rhythmFollowStrip(idx, line, accent, fullWidth: fullWidth, height: stripH) }
                    euclidTabV2Body(idx, line, accent, W: fullWidth, H: max(1, belowStripH))
                        .opacity(borrowed ? EuclideousListenPauseMetrics.dimOpacity : 1)
                        .allowsHitTesting(!borrowed)
                        .accessibilityHidden(borrowed)   // §10: VoiceOver skips the paused, non-interactive content entirely
                }
                // §1.5/§1.7: the STEPS picker covers the whole body from the top (its own 192pt floor). RESETS ferry (2026-11-11): the restart EDITOR moved to the RESETS tab with its tiles — it is no longer mounted here.
                if stepsPickerLane == idx, pickerEditorH >= 192 {
                    // EUCLID FROM amendment §1.2: while following, the picker previews and edits the ROOT (its cells commit via edit(idx)).
                    let r = euclideousEuclidRoot(lines, idx).root
                    stepsPicker(r, r == idx ? line : euclideousEffectiveLine(lines, idx), r == idx ? accent : laneAccents[r % laneAccents.count], width: fullWidth, height: pickerEditorH)
                }
                if borrowed {
                    listenPausedOverlay(idx, line, label: "RHYTHM", width: fullWidth, height: belowStripH) { $0.answerRhythmOn = false }
                        .frame(width: fullWidth, height: belowStripH)
                        .offset(y: stripShown ? stripH + sp4 : 0)
                }
            }
        case .riff:
            // RIFF SOURCE ferry (§6.1): the picker draws OVER the tile/walk/MOVE area (filled with the card colour) when open. Height ≈ §6.1's 130 at the reference (Row A top → MOVE band bottom), clamped to the body.
            riffTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth)
                .overlay(alignment: .top) {
                    if riffSourcePickerLane == idx {
                        riffSourcePicker(idx, width: fullWidth, height: min(contentAreaH, 130))
                            .transition(.opacity)
                    }
                }
                // DRUM LANE STRIP (ferry 2026-12-01, §4.2): on a DRUM lane the riff no longer drives the sound, so the whole RIFF tab draws at 42 % and takes no touches (its stored values are kept, just inert).
                .opacity(line.laneModeResolved == .drum ? EuclideousLaneDimStyle.opacity : 1)
                .allowsHitTesting(line.laneModeResolved != .drum)
        case .notes:
            notesTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth)
                // DRUM LANE STRIP (ferry 2026-12-01, §4.2): on a DRUM lane the stack (NOTES) tab is redundant — drawn at 42 %, inert (values kept).
                .opacity(line.laneModeResolved == .drum ? EuclideousLaneDimStyle.opacity : 1)
                .allowsHitTesting(line.laneModeResolved != .drum)
        case .pool:
            EuclideousStackBreak { AnyView(poolTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth)) }
        case .listen:
            listenTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth)
        case .resets:
            // RESETS TAB ferry (2026-11-13): the restart controls moved off the pop-up onto the card — a RHYTHM half (tile + controls) over a MELODY half, the WITH RHYTHM link row the divider. The pop-up is gone; the tiles open nothing.
            EuclideousStackBreak { AnyView(resetsTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth)) }
        case .fill:
            fillTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth)
        case .alt:
            // ALT tab (2026-11-14): UNIT row, cycle strip, then a RIFF band and a STACK band, each with four override pills (OUT/OCT/VEL/GATE). Wrapped in EuclideousStackBreak (new views on the 1 MB extension stack).
            EuclideousStackBreak { AnyView(altTabContent(idx, line, accent, contentAreaH: contentAreaH, fullWidth: fullWidth)) }
        }
    }
    /// FILL tab (Paul 2026-11-13): the FILL block — moved off the EUCLID tab's cramped lower-right half — now gets the whole lane-card content area, much more spacious. `euclideousFillBlockLayout` is box-relative, so the tiles scale up to fill it.
    private func fillTabContent(_ idx: Int, _ line: EuclidLine, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        fillBlockV2(idx, line, accent, box: CGSize(width: fullWidth, height: contentAreaH))   // FILL TAB V2 (2026-11-17); the old fillBlock stays compiled, unmounted
            .frame(width: fullWidth, height: contentAreaH, alignment: .top)
    }

    // MARK: - ALT tab (ferry 2026-11-14) §4–6

    /// ALT §4.2/§5: the tab's card body — UNIT row, cycle strip, then a RIFF band and a STACK band, each with four override pills (OUT/OCT/VEL/GATE). `euclideousAltCardLayout` gives every frame (body coordinates); the controls are editor-style
    /// views, each edit one undo step (§6). The cycle strip's live current cell + the lane-strip alt marks (§5.9) ride a later slice. VoiceOver groups the card as "Lane N alt" (§8.1).
    private func altTabContent(_ idx: Int, _ line: EuclidLine, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        let L = euclideousAltCardLayout(size: CGSize(width: fullWidth, height: contentAreaH))
        return ZStack(alignment: .topLeading) {
            altUnitRow(idx, line, accent, L: L)
            altCycleStripLive(idx, line, accent, frame: L.cycleStrip)
            altBandView(idx, line, accent, notes: false, f: L.riff)
            altBandView(idx, line, accent, notes: true, f: L.stack)
            // STYLE PASS 1 §2.4: a hairline (1 pt, the control tone) across the body's width, centred in the gap between
            // the RIFF band and the STACK band (the bands' own panels no longer draw, §2.2).
            Rectangle().fill(Color(hex: FourfoldStyle.hairline))
                .frame(width: fullWidth, height: FourfoldStyle.hairlineWidth)
                .offset(y: (L.riff.panel.maxY + L.stack.panel.minY - FourfoldStyle.hairlineWidth) / 2)
                .allowsHitTesting(false)
        }
        .frame(width: fullWidth, height: contentAreaH, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Lane \(idx + 1) alt")   // §8.1
    }

    /// §5.3 — the cycle strip with its LIVE current cell: a 30 fps `TimelineView` locates the lane's cycle position from the walk config at the UI beat (`euclideousAltStateAtTick`, the same counts the engine uses). Stopped / no walk ⇒ no current cell.
    private func altCycleStripLive(_ idx: Int, _ line: EuclidLine, _ accent: Color, frame: CGRect) -> some View {
        let running = euclideousLaneIsRunning(transportPlaying: clock.playing, line: line)
        let cfg = riffWalkConfig(idx)
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !running || cfg == nil)) { tl in
            let cur: Int = {
                guard running, let cfg else { return -1 }
                let beat = lanesMusicalBeat(real: walkTagBeat(at: tl.date))
                let tick = Int64((beat / max(1e-6, cfg.sub)).rounded(.down))
                return euclideousAltStateAtTick(line: line, cfg: cfg, tick: tick, beat: beat, barBeats: clock.beatsPerBar).pos
            }()
            EuclideousAltCycleStrip(main: line.altMainCountResolved, alt: line.altAltCountResolved, current: cur, accent: accent, frame: frame)
        }
    }

    /// §5.2 — the UNIT row: a grouped panel holding the 4-segment UNIT control (STEP · HIT · BAR · PASS) and the MAIN / ALT count steppers.
    private func altUnitRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, L: EuclideousAltCardLayout) -> some View {
        let units: [(EuclideousAltUnit, String)] = [(.step, "STEP"), (.hit, "HIT"), (.bar, "BAR"), (.pass, "PASS")]
        let sel = line.altUnitResolved
        return ZStack(alignment: .topLeading) {
            riffBandFrame(dim: false) { Color.clear }.frame(width: L.unitPanel.width, height: L.unitPanel.height).offset(x: L.unitPanel.minX, y: L.unitPanel.minY)
            ForEach(Array(units.enumerated()), id: \.offset) { i, u in
                altUnitSegment(u.1, selected: sel == u.0, accent: accent, frame: L.unitSegments[i]) { edit(idx) { $0.altUnit = u.0 } }   // §6.1
            }
            altCountStepper("MAIN", value: line.altMainCountResolved, accent: accent, frame: L.mainStepper) { v in edit(idx) { $0.altMainCount = UInt8(max(1, min(16, v))) } }   // §6.2
            altCountStepper("ALT", value: line.altAltCountResolved, accent: accent, frame: L.altStepper) { v in edit(idx) { $0.altAltCount = UInt8(max(1, min(16, v))) } }
        }
    }
    private func altUnitSegment(_ label: String, selected: Bool, accent: Color, frame: CGRect, _ tap: @escaping () -> Void) -> some View {
        // STYLE PASS 1 §3.1 + §2.3: selected = the one look; unselected = the CONTROL tone (the segment relied on the
        // §2.2-removed panel's fill — "a control that had no fill of its own and relied on the panel's takes control").
        let ink = Color(hex: FourfoldSelect.segmentInk(selected))
        let fill = Color(hex: FourfoldSelect.switchFill(selected))
        return Text(label).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.5).foregroundColor(ink)
            .frame(width: frame.width, height: frame.height)
            .background(RoundedRectangle(cornerRadius: 8).fill(fill))
            .contentShape(Rectangle()).onTapGesture { tap() }.offset(x: frame.minX, y: frame.minY)
            .accessibilityElement(children: .ignore).accessibilityLabel(label.capitalized).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)   // §8.2
    }
    /// §5.2 — a MAIN / ALT stepper (ADVANCE-style): a 7.5 pt label over a 14 pt value, ‹ / › at the edges, left half −1 / right half +1, clamped 1…16.
    private func altCountStepper(_ label: String, value: Int, accent: Color, frame: CGRect, _ onChange: @escaping (Int) -> Void) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control))
            HStack(spacing: 0) {
                Text("‹").font(.system(size: 13, weight: .heavy)).foregroundColor(Color(hex: value > 1 ? 0x8A909A : 0x4A4E57)).frame(width: 18)
                VStack(spacing: 2) {
                    Text(label).font(.system(size: 7.5, weight: .medium, design: .monospaced)).tracking(1.5).foregroundColor(Color(hex: FourfoldStyle.key))
                    Text("\(value)").font(.system(size: 14, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
                }.frame(maxWidth: .infinity)
                Text("›").font(.system(size: 13, weight: .heavy)).foregroundColor(Color(hex: value < 16 ? 0x8A909A : 0x4A4E57)).frame(width: 18)
            }
        }
        .frame(width: frame.width, height: frame.height).contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onEnded { g in if g.location.x < frame.width / 2 { onChange(value - 1) } else { onChange(value + 1) } })   // iOS 15: read the tap's half via a 0-distance drag (onTapGesture's location form is iOS 17)
        .offset(x: frame.minX, y: frame.minY)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(label.capitalized) count").accessibilityValue("\(value)")
        .accessibilityAdjustableAction { onChange(value + ($0 == .increment ? 1 : -1)) }   // §8.3
    }

    /// §5.4 — one band (RIFF or STACK). The grouped panel, the part tile, then OUT · tokens · OCT · OCT-boxes over VEL · VEL-slider · GATE · GATE-slider. Each pill is its setting's label + switch (§6.3); the controls are read-only while the pill is off (§6.4).
    private func altBandView(_ idx: Int, _ line: EuclidLine, _ accent: Color, notes: Bool, f: EuclideousAltBandFrames) -> some View {
        let part = line.altPart(notes: notes)
        let partName = notes ? "STACK" : "RIFF", spoken = notes ? "Stack" : "Riff"
        let mainOct = notes ? line.octaveResolved : line.riffOctaveResolved
        let mainVel = notes ? line.notesVelocityResolved : line.velocityAbsoluteResolved
        let mainGate = euclideousMixSliderValue(of: line, kind: .gate, notes: notes)
        let fixed = line.euclideousFixedLane   // INPUTS MODE §5.2/§5.3: ALT's OCT (pitch) and GATE dim + inert on a DRUM / KIT lane
        func dimFixed<V: View>(_ v: V) -> some View { v.opacity(fixed ? EuclideousLaneDimStyle.opacity : 1).allowsHitTesting(!fixed) }
        return ZStack(alignment: .topLeading) {
            riffBandFrame(dim: false) { Color.clear }.frame(width: f.panel.width, height: f.panel.height).offset(x: f.panel.minX, y: f.panel.minY)
            // STYLE PASS 1 §2.4: NO tile — the part name draws as bare text at its built size and place (was a control
            // tile + 1 pt #3A3E47 stroke). The §2.4 hairline between the bands is drawn by `altTabContent`.
            Text(partName).font(.system(size: 8.5, weight: .heavy, design: .monospaced)).tracking(0.5).foregroundColor(Color(hex: FourfoldStyle.value))
                .frame(width: f.partTile.width, height: f.partTile.height).offset(x: f.partTile.minX, y: f.partTile.minY)
            // row 1 — OUT pill · tokens · OCT pill · OCT boxes
            EuclideousAltPill(label: "OUT", on: part.outActive, accent: accent, frame: f.outPill, axLabel: "\(spoken) out override, \(part.outActive ? "on" : "off")") { altTogglePill(idx, notes: notes, .out) }
            altTokenRow(idx, notes: notes, altMask: part.outValue ?? 0, mainMask: notes ? line.notesOutMaskResolved(lane: idx) : line.riffOutMaskResolved(lane: idx), on: part.outActive, accent: accent, frame: f.tokens)
            dimFixed(EuclideousAltPill(label: "OCT", on: part.octActive, accent: accent, frame: f.octPill, axLabel: "\(spoken) octave override, \(fixed ? "inactive" : (part.octActive ? "on" : "off"))") { altTogglePill(idx, notes: notes, .oct) })
            dimFixed(altOctControl(idx, notes: notes, alt: part.octValue ?? mainOct, main: mainOct, on: part.octActive, accent: accent, frame: f.octBoxes))
            // row 2 — VEL pill · VEL slider · GATE pill · GATE slider
            EuclideousAltPill(label: "VEL", on: part.velActive, accent: accent, frame: f.velPill, axLabel: "\(spoken) velocity override, \(part.velActive ? "on" : "off")") { altTogglePill(idx, notes: notes, .vel) }
            EuclideousAltSliderTile(main: mainVel, value: part.velValue ?? mainVel, range: 1...127, gate: false, on: part.velActive, accent: accent, frame: f.velSlider,
                                    axLabel: part.velActive ? "\(spoken) alt velocity, \(part.velValue ?? mainVel), main \(mainVel)" : "\(spoken) velocity, main \(mainVel)",
                                    onWrite: { v, s in altPartEdit(idx, notes: notes, newStep: s) { p in altEnsureOn(&p, .vel, line: line, idx: idx, notes: notes); p.vel = v } }, onReset: { altPartEdit(idx, notes: notes) { $0.vel = mainVel } })
            EuclideousAltPill(label: "GATE", on: part.gateActive, accent: accent, frame: f.gatePill, axLabel: "\(spoken) gate override, \(part.gateActive ? "on" : "off")") { altTogglePill(idx, notes: notes, .gate) }   // KIT EDITOR V2 §1: ALT GATE stays live on every lane
            EuclideousAltSliderTile(main: mainGate, value: part.gateValue ?? mainGate, range: 1...99, gate: true, on: part.gateActive, accent: accent, frame: f.gateSlider,
                                    axLabel: part.gateActive ? "\(spoken) alt gate, \(part.gateValue ?? mainGate) percent, main \(mainGate)" : "\(spoken) gate, main \(mainGate) percent",
                                    onWrite: { v, s in altPartEdit(idx, notes: notes, newStep: s) { p in altEnsureOn(&p, .gate, line: line, idx: idx, notes: notes); p.gate = v } }, onReset: { altPartEdit(idx, notes: notes) { $0.gate = mainGate } })
        }
    }
    /// §5.7 — the four emitter tokens A–D; a token in the alt set takes the lit look; each MAIN-mask emitter carries a pip below it. All unlit at 38 % while the pill is off (§5.8); a tap toggles the bit while on (§6.5).
    private func altTokenRow(_ idx: Int, notes: Bool, altMask: UInt8, mainMask: UInt8, on: Bool, accent: Color, frame: CGRect) -> some View {
        let n = 4, gap: CGFloat = 3, d: CGFloat = 28
        let step = (frame.width - CGFloat(n - 1) * gap) / CGFloat(n)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<n, id: \.self) { i in
                let bit = UInt8(1) << UInt8(i)
                let lit = on && (altMask & bit != 0)
                let x = CGFloat(i) * (step + gap) + (step - d) / 2
                ZStack {
                    EuclideousPartOutDiscArt(letter: euclideousJackLetters[i], on: lit, accent: accent, diameter: d).opacity(on ? 1 : 0.38)
                    if mainMask & bit != 0 { EuclideousAltPip().offset(y: d / 2 + 4) }   // §5.6 the main mark, 2 below the token (centred)
                }
                .frame(width: d, height: frame.height, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture { let l = idx < lines.count ? lines[idx] : EuclidLine(); altPartEdit(idx, notes: notes) { p in altEnsureOn(&p, .out, line: l, idx: idx, notes: notes); p.out = ((p.out ?? 0) ^ bit) & 0x0F } }   // §6.5: toggle the emitter; Paul 2026-11-16: a tap while OFF enables the OUT pill first (one undo step)
                .offset(x: frame.minX + x, y: frame.minY)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(notes ? "Stack" : "Riff") alt emitter \(euclideousJackLetters[i]), \(lit ? "on" : "off")")
            }
        }
    }
    /// §5.7 — the five-box OCT selector; the alt value's box is selected (white) while the pill is on, with a pip on the main value's box. Dimmed, non-interactive and unselected while the pill is off (§5.8).
    @ViewBuilder private func altOctControl(_ idx: Int, notes: Bool, alt: Int, main: Int, on: Bool, accent: Color, frame: CGRect) -> some View {
        let boxW = frame.width / 5, mainIdx = max(-2, min(2, main)) + 2
        ZStack(alignment: .topLeading) {
            if on {
                EuclideousOctaveBoxes(value: alt, size: CGSize(width: frame.width, height: frame.height), targetHeight: frame.height, visualTop: 0, label: "\(notes ? "Stack" : "Riff") alt octave") { v, _ in altPartEdit(idx, notes: notes) { $0.oct = v } }   // §6.5
            } else {
                altOctBoxesOff(idx, notes: notes, frame: frame)   // §5.8: dim; Paul 2026-11-16: a box tap enables the OCT pill + sets that octave
            }
            // §5.6 the main mark, on its box, 3 above the bottom edge (ink darker on the white selected box)
            EuclideousAltPip(onWhite: on && alt == max(-2, min(2, main))).offset(x: CGFloat(mainIdx) * boxW + boxW / 2 - 2, y: frame.height - 3 - 4)
        }
        .frame(width: frame.width, height: frame.height, alignment: .topLeading).offset(x: frame.minX, y: frame.minY)
    }
    private func altOctBoxesOff(_ idx: Int, notes: Bool, frame: CGRect) -> some View {
        let boxW = frame.width / 5
        // STYLE PASS 1 §2.3: the off selector relied on the (now-gone) band panel's fill — it takes the control tone at
        // the §5.8 dim (its #30333A@0.6 container outline is removed with every container stroke).
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control)).opacity(0.45)
            ForEach(0..<5, id: \.self) { i in
                Text(euclideousOctLabels[i]).font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xAAB0BA).opacity(0.45))
                    .frame(width: boxW, height: frame.height)
                    .contentShape(Rectangle())
                    .onTapGesture { let l = idx < lines.count ? lines[idx] : EuclidLine(); altPartEdit(idx, notes: notes) { p in altEnsureOn(&p, .oct, line: l, idx: idx, notes: notes); p.oct = i - 2 } }   // Paul 2026-11-16: tapping a greyed box enables the OCT pill + sets that octave (box i → oct i−2), one undo step
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(notes ? "Stack" : "Riff") alt octave \(euclideousOctLabels[i])").accessibilityAddTraits(.isButton)
                    .offset(x: CGFloat(i) * boxW)
            }
        }.frame(width: frame.width, height: frame.height)
    }

    // MARK: ALT edits (§6) — each one undo step

    private enum AltField { case out, oct, vel, gate }
    /// §6.3 — toggle an override's pill. Turning it on with no stored value copies the part's CURRENT main value first, so nothing sounds different until the alt is edited; turning it off keeps the value.
    private func altTogglePill(_ idx: Int, notes: Bool, _ which: AltField) {
        guard idx >= 0, idx < lines.count else { return }
        let line = lines[idx]
        altPartEdit(idx, notes: notes) { p in
            switch which {
            case .out:  let on = !(p.outOn ?? false);  p.outOn = on;  if on && p.out == nil { p.out = notes ? line.notesOutMaskResolved(lane: idx) : line.riffOutMaskResolved(lane: idx) }
            case .oct:  let on = !(p.octOn ?? false);  p.octOn = on;  if on && p.oct == nil { p.oct = notes ? line.octaveResolved : line.riffOctaveResolved }
            case .vel:  let on = !(p.velOn ?? false);  p.velOn = on;  if on && p.vel == nil { p.vel = notes ? line.notesVelocityResolved : line.velocityAbsoluteResolved }
            case .gate: let on = !(p.gateOn ?? false); p.gateOn = on; if on && p.gate == nil { p.gate = euclideousMixSliderValue(of: line, kind: .gate, notes: notes) }
            }
        }
    }
    /// Paul 2026-11-16 — editing a GREYED (pill-off) control enables it: ensure the override's pill is ON (copying the part's current MAIN value if it has none, the same as `altTogglePill`'s turn-on), so the edit that follows in the same `altPartEdit` lands as one undo step. Idempotent — a no-op when the pill is already on.
    private func altEnsureOn(_ p: inout EuclideousAltPart, _ which: AltField, line: EuclidLine, idx: Int, notes: Bool) {
        switch which {
        case .out:  if p.outOn != true  { p.outOn = true;  if p.out == nil  { p.out = notes ? line.notesOutMaskResolved(lane: idx) : line.riffOutMaskResolved(lane: idx) } }
        case .oct:  if p.octOn != true  { p.octOn = true;  if p.oct == nil  { p.oct = notes ? line.octaveResolved : line.riffOctaveResolved } }
        case .vel:  if p.velOn != true  { p.velOn = true;  if p.vel == nil  { p.vel = notes ? line.notesVelocityResolved : line.velocityAbsoluteResolved } }
        case .gate: if p.gateOn != true { p.gateOn = true; if p.gate == nil { p.gate = euclideousMixSliderValue(of: line, kind: .gate, notes: notes) } }
        }
    }
    /// Mutate a part's alt overrides (`altRiff` / `altNotes`) as one undo step (`newStep` false coalesces a drag).
    private func altPartEdit(_ idx: Int, notes: Bool, newStep: Bool = true, _ mutate: @escaping (inout EuclideousAltPart) -> Void) {
        editStep(idx, newStep) { l in
            var p = (notes ? l.altNotes : l.altRiff) ?? EuclideousAltPart()
            mutate(&p)
            if notes { l.altNotes = p } else { l.altRiff = p }
        }
    }

    /// The 3 DIRECTION buttons, equal width (PATTERN-tab-layout ferry §4: "the three direction buttons
    /// <, ><, > at equal width"). Left-to-right: BACKWARDS · PING-PONG · FORWARDS, glyphs "<" / "><" /
    /// ">" (the SAME convention the regular BUILD-page EUCLID editor's own DIRECTION control already
    /// uses). SELECTED = LANE-20 fill, 1pt LANE-100 border, #f2f4f7 text; UNSELECTED = #2a2d34 fill,
    /// #aab0ba text (ferry §6, applied uniformly across this whole block, not just here).
    private func directionRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, rowH: CGFloat) -> some View {
        // Paul 2026-11-05: the RHYTHM tab's directions now use RIFF v2's drawn arrow icons (backward / ping-pong / forward), replacing the `<` / `><` / `>` glyphs — same icons, same selected look (its patternSelected/Unselected colours already equal the RIFF icon's).
        let order: [(EuclidDir, RiffDirectionKind, String)] = [(.bkw, .backward, "Backward"), (.pingpong, .pingpong, "Ping-pong"), (.fwd, .forward, "Forward")]
        return HStack(spacing: sp4) {   // RHYTHM POLISH §1.3: the four buttons across the row (these three + FLIP HITS) are sp4 apart (was 3 pt between the three)
            ForEach(order, id: \.0) { dir, kind, name in
                let on = line.directionResolved == dir
                RiffDirectionIcon(kind: kind)
                    // RIFF v4 §4.4 (global): an icon on the selected #DFE3EA look takes the ink #0D0F14 (was the near-white
                    // patternSelectedText #F2F4F7 — pale on pale). The RHYTHM tab is the second copy of this control.
                    .stroke(on ? Color(hex: FourfoldStyle.selectedInk) : patternUnselectedText, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                    .frame(width: 20, height: 14.67)
                    .frame(maxWidth: .infinity).frame(height: rowH)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldSelect.switchFill(on))))
                    .contentShape(Rectangle())
                    .modifier(laneTapMod(idx) { edit(idx) { $0.chooseDirection(dir) } })
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(name)   // the icon has no text — give VoiceOver the name (it had the glyph before)
                    .accessibilityValue(lockSpoken(idx, .direction, ""))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .modifier(lockOutlineMod(idx, .direction, accent))
    }

    /// RHYTHM POLISH ferry (2026-10-22) §2.3: INV is now FLIP HITS — "FLIP" over "HITS" on two lines (8 pt heavy, 0.08 em tracking, 1 pt apart, centred). The setter, undo and selected state are unchanged; VoiceOver says
    /// "Flip hits" and it carries the page's toggle trait (INV carried none). The old `invButton` below is kept, unused.
    private func flipHitsButton(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat) -> AnyView {
        // FLIP HITS is a ONE-OFF action now (Paul 2026-11-20): no persistent on-state; `flipHits` bakes the inverted pattern into customHits. Spins 360° on tap.
        return AnyView(VStack(spacing: 1) {
            Text(EuclideousFlipHits.lines[0]).tracking(0.64); Text(EuclideousFlipHits.lines[1]).tracking(0.64)   // per Text: `View.tracking` on the stack is iOS 16, `Text.tracking` is iOS 13
        }
        .font(.system(size: 8, weight: .heavy, design: .monospaced))
        .foregroundColor(Color(hex: FourfoldSelect.switchInk(false)))
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldSelect.switchFill(false))))
        .contentShape(Rectangle())
        .modifier(laneTapMod(idx) { flipHits(idx) })
        .euclideousHelp("Flip the lane: every hit becomes a rest and every rest a hit (one step)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(EuclideousFlipHits.accessibilityLabel)
        .accessibilityAddTraits(.isButton)
        .rotation3DEffect(.degrees(Double(euclidFlipSpin[idx]) * 360), axis: (x: 0, y: 1, z: 0))
        .animation(.easeInOut(duration: 0.4), value: euclidFlipSpin[idx]))
    }
    /// RING (Paul 2026-11-13): next to FLIP HITS — the stack (NOTES) layer's notes keep sounding through rests to the end of the pass (the riff walk cycle), building up like a sustain pedal, then clear. A full override of the notes GATE while on. Not a lock field.
    private func ringButton(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat) -> AnyView {
        let on = line.notesRingResolved
        return AnyView(Text("RING").font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.64)
            .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldSelect.switchFill(on))))
            .contentShape(Rectangle())
            .modifier(laneTapMod(idx) { edit(idx) { $0.notesRing = on ? nil : true } })
            .euclideousHelp("Stack notes ring to the end of the pass, then clear — like a sustain pedal")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Ring")
            .accessibilityValue(on ? "on" : "off")
            .ringToggleTrait())
    }

    // MARK: - RESTART CHAINS (ferry 2026-10-19) — §6 tiles + editor, §3 STEPS picker

    /// RESETS TAB ferry (2026-11-13): the tab's card body — the restart controls moved off the pop-up onto the card. `euclideousResetsCardLayout` splits the body into a RHYTHM half (its progress tile + FREE / units / counts) over a MELODY
    /// half, the WITH RHYTHM link row the divider (§1). The controls are editor v2's OWN views reused — `EuclideousRestartSectionView` with no timeline (§3.3, the tile is the bar) and no name (§1.4, the tile names the half) — and the tiles are
    /// the same `restartTile`, non-interactive now (§3.1). One `TimelineView` animates both tiles' sweeps + the MELODY strike bank; the controls are static. Every edit is the editor's `restartEdit` funnel, one undo step (§2.1); all four cards live at once (§2.2).
    private func resetsTabContent(_ idx: Int, _ line: EuclidLine, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        let settings = euclideousRestartSettings(line: line, lane: idx)
        // AMEND 1 §3: which of this lane's count chips (if any) has its value strip open, and which section it is under.
        let openForLane: (rhythm: Bool, slot: Int)? = { if case let .lane(l, r, s) = resetsStripOpen, l == idx { return (r, s) }; return nil }()
        let openSide: EuclideousResetsStripSide? = openForLane.map { $0.rhythm ? .rhythm : .melody }
        let V = euclideousResetsCardLayoutV3(size: CGSize(width: fullWidth, height: contentAreaH), rhythmActive: settings.rhythmActive, melodyActive: settings.melodyActive, withRhythm: settings.withRhythm, openStrip: openSide)
        let running = euclideousLaneIsRunning(transportPlaying: clock.playing, line: line)
        let cfg = riffWalkConfig(idx)
        let input = EuclideousRestartEditorInput(lane: idx, line: line, laneColors: laneAccents, size: CGSize(width: fullWidth, height: contentAreaH), scheduleSet: restartScheduleSet,
                                                 barBeats: clock.beatsPerBar, beatAt: { lanesMusicalBeat(real: walkTagBeat(at: $0)) }, running: running)
        // §3.4/§3.7: any unit/source/+ edit is "outside the strip" — close it (the strip's own value/⌫ taps close themselves).
        let edit: (EuclideousRestartEdit, Bool) -> Void = { e, first in resetsStripOpen = nil; restartEdit(idx, e, first) }
        return ZStack(alignment: .topLeading) {
            // §3.4: a tap on empty card space closes an open strip (below everything, only while one is open on this lane).
            if openForLane != nil {
                Color.clear.contentShape(Rectangle()).frame(width: fullWidth, height: contentAreaH, alignment: .topLeading).onTapGesture { resetsStripOpen = nil }
            }
            // RESETS V3 §2: ONE tile, two block rows (passes above, riff cycles below) on a shared span. (The old two tiles + link-row ruler are hidden — `restartTile`'s ruler path / `restartTilesRow` stay compiled, unmounted.)
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !running || cfg == nil)) { tl in
                let beat = lanesMusicalBeat(real: walkTagBeat(at: tl.date))
                let rRhythm = resetsRulerAndRatio(cfg, beat: beat, running: running, line: line, kind: .rhythm)
                let rMelody = resetsRulerAndRatio(cfg, beat: beat, running: running, line: line, kind: .melody)
                resetsTileV3(idx, cfg: cfg, accent: accent, tw: V.tile.width, beat: beat, running: running, line: line,
                             rhythmLabel: rRhythm.2, melodyLabel: rMelody.2, rhythmNM: rRhythm.1, melodyNM: rMelody.1)
                    .offset(x: V.tile.minX, y: V.tile.minY)
            }
            .frame(width: fullWidth, height: contentAreaH, alignment: .topLeading)
            // AMEND 2 §1: the three reset buttons under the tile (RESET LANE · RHYTHM · MELODY).
            resetsButtonsRow(idx, line: line, settings: settings, buttons: V.buttons, accent: accent)
                .frame(width: fullWidth, height: contentAreaH, alignment: .topLeading)
            // AMEND 2 §3.1: one labelled control section per LIT button, in the order the layout returns (LANE · RHYTHM · MELODY). None lit ⇒ nothing here (§3.2).
            ForEach(Array(V.parts.enumerated()), id: \.offset) { _, p in
                EuclideousRestartSectionView(input: input, focus: $restartFocus, frames: p.section, rhythm: p.rhythm, settings: settings, showsTimeline: false, showsName: false,
                                             onEdit: edit,
                                             runningBar: resetsRunningBar(cfg, settings: settings, lane: idx, running: running, kind: p.rhythm ? .rhythm : .melody, beatAt: input.beatAt, barBeats: clock.beatsPerBar, scheduleSet: restartScheduleSet),
                                             cardMode: true, cardLabel: resetsPartLabel(p.kind),
                                             openSlot: (openForLane?.rhythm == p.rhythm) ? openForLane?.slot : nil,
                                             onOpenToggle: { slot in toggleResetsStrip(lane: idx, rhythm: p.rhythm, slot: slot) })
                    .frame(width: fullWidth, height: contentAreaH, alignment: .topLeading)
            }
            // AMEND 1 §3.5: the open value strip — its own row below the open chip's counts row (the layout shifted rows below it down). A value sets the chip and closes; ⌫ deletes the link and closes.
            if let o = openForLane, V.stripRow != .zero {
                let chain = o.rhythm ? settings.rhythm : settings.melody
                let hitUnit = !o.rhythm && settings.melodyUnit == .hit
                let cur = o.slot < chain.count ? Int(chain.link(o.slot)) : 0
                EuclideousRestartValueStrip(frame: V.stripRow, values: euclideousRestartLinkLadder(hit: hitUnit).map { Int($0) }, current: cur,
                                            onPick: { v in if v != cur { restartEdit(idx, .setLink(rhythm: o.rhythm, slot: o.slot, value: v), true) }; resetsStripOpen = nil },
                                            onDelete: { restartEdit(idx, .deleteLink(rhythm: o.rhythm, slot: o.slot), true); resetsStripOpen = nil })
                    .frame(width: fullWidth, height: contentAreaH, alignment: .topLeading)
            }
        }
        .frame(width: fullWidth, height: contentAreaH, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(EuclideousRestartEditorAX.resetsCard(lane: idx))   // §4.1
    }

    /// AMEND 1 §5.1 — a rect with only its LEADING (top-left + bottom-left) corners rounded, the trailing corners square (iOS 15 has no `UnevenRoundedRectangle`, so the path is built by hand). Used for a cut block.
    private func euclideousLeadingRoundedPath(_ r: CGRect, radius rad: CGFloat) -> Path {
        let rr = max(0, min(rad, min(r.width, r.height) / 2))
        var p = Path()
        p.move(to: CGPoint(x: r.minX + rr, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))                    // top edge → square trailing-top
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))                    // right edge → square trailing-bottom
        p.addLine(to: CGPoint(x: r.minX + rr, y: r.maxY))              // bottom edge
        p.addArc(center: CGPoint(x: r.minX + rr, y: r.maxY - rr), radius: rr, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)   // bottom-left
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + rr))             // left edge
        p.addArc(center: CGPoint(x: r.minX + rr, y: r.minY + rr), radius: rr, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)   // top-left
        p.closeSubpath()
        return p
    }

    /// RESETS V3 §2: ONE tile — two block rows (RHYTHM passes above, MELODY riff cycles below) on a shared span, one playhead + "still to come" dim over both, a host-bar/beat grid, two "N OF M" values; no hatching. The Canvas paints the pure `ResetsTileV3*` data; labels + values are Text overlays. All looks device-owed (§8). When ALL is set the span follows ALL's current link (§2.4).
    @ViewBuilder
    private func resetsTileV3(_ idx: Int, cfg: EuclideousWalkLaneConfig?, accent: Color, tw: CGFloat, beat: Double, running: Bool, line: EuclidLine,
                             rhythmLabel: String?, melodyLabel: String?, rhythmNM: (n: Int, m: Int)?, melodyNM: (n: Int, m: Int)?) -> some View {
        let f = euclideousResetsTileFrames(tw: tw)
        let H = EuclideousResetsTileMetrics.height
        let span: (start: Double, len: Double) = cfg.map { euclideousResetsTileSpan(cfg: $0, allChain: euclideousAllChain, barBeats: clock.beatsPerBar, beat: beat) } ?? (beat, max(1e-6, clock.beatsPerBar))
        let rhythmBlocks = cfg.map { euclideousResetsRowBlocks(kind: .rhythm, cfg: $0, displayStart: span.start, displayLen: span.len) } ?? []
        let melodyBlocks = cfg.map { euclideousResetsRowBlocks(kind: .melody, cfg: $0, displayStart: span.start, displayLen: span.len) } ?? []
        let grid = euclideousResetsHostGridLines(spanStart: span.start, spanLen: span.len, barBeats: clock.beatsPerBar, rulerWidth: f.rulerWidth)
        let rhythmSet = cfg?.chains.hasRhythmRestarts ?? false
        let melodySet = cfg?.chains.hasMelodyRestarts ?? false
        return ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                typealias M = EuclideousResetsTileMetrics
                // §2.2 base
                let base = Path(roundedRect: CGRect(x: 0.5, y: 0.5, width: tw - 1, height: H - 1), cornerRadius: 9)
                ctx.fill(base, with: .color(Color(hex: 0x1F2229)))
                ctx.stroke(base, with: .color(Color(hex: 0x2A2D34)), lineWidth: 1)
                // §2.3 ruler track (clips its contents except the playhead/cut ticks)
                let track = Path(roundedRect: f.ruler, cornerRadius: 3)
                ctx.fill(track, with: .color(Color(hex: 0x2A2D34)))
                func x(_ b: Double) -> CGFloat { f.ruler.minX + CGFloat((b - span.start) / max(1e-9, span.len)) * f.rulerWidth }
                func drawRow(_ row: CGRect, _ blocks: [EuclideousRestartRulerBlock], set: Bool) {
                    var clip = ctx; clip.clip(to: track)
                    let fill = set ? lane100(accent) : Color(hex: 0x5C626C)
                    let nw: CGFloat = 3.5, nh: CGFloat = 5   // AMEND 1 §5.1: the notch cut from a cut block's trailing-top corner
                    var lastNotchX = -CGFloat.greatestFiniteMagnitude
                    for blk in blocks {
                        let x0 = x(blk.start), x1 = x(blk.end)
                        let w = max(0, x1 - x0 - M.blockGap)
                        guard w > 0 || x1 > x0 else { continue }
                        let r = CGRect(x: x0, y: row.minY, width: max(0.5, w), height: row.height)
                        if blk.cut {
                            // AMEND 1 §5.1: a cut block keeps radius 2 on its LEADING corners only and draws a 3.5 × 5 notch cut from the trailing-top corner in the track colour — no tick, no hatching, nothing outside the row.
                            clip.fill(euclideousLeadingRoundedPath(r, radius: M.blockRadius), with: .color(fill))
                            let keep = euclideousNotchKeep(x: r.maxX, lastKept: lastNotchX)   // §2.8/§5.1: drop a notch closer than 3 pt to the previous
                            if keep.keep { clip.fill(Path(CGRect(x: r.maxX - nw, y: r.minY, width: nw, height: nh)), with: .color(Color(hex: 0x2A2D34))) }
                            lastNotchX = keep.lastKept
                        } else {
                            clip.fill(Path(roundedRect: r, cornerRadius: M.blockRadius), with: .color(fill))
                        }
                    }
                }
                drawRow(f.rhythmRow, rhythmBlocks, set: rhythmSet)
                drawRow(f.melodyRow, melodyBlocks, set: melodySet)
                // §2.7 host grid over the blocks, the ruler's full height
                for g in grid {
                    let gx = f.ruler.minX + g.x
                    ctx.stroke(Path { $0.move(to: CGPoint(x: gx, y: f.ruler.minY)); $0.addLine(to: CGPoint(x: gx, y: f.ruler.maxY)) },
                               with: .color(Color(hex: 0xF2F4F7).opacity(g.bar ? 0.60 : 0.18)), lineWidth: 1)
                }
                // §2.9 still-to-come + playhead (hidden while stopped)
                if running {
                    let px = min(max(x(beat), f.ruler.minX), f.ruler.maxX)
                    if px < f.ruler.maxX - 0.5 { ctx.fill(Path(CGRect(x: px, y: f.ruler.minY, width: f.ruler.maxX - px, height: f.ruler.height)), with: .color(Color(hex: 0x121318).opacity(0.5))) }
                    ctx.fill(Path(roundedRect: CGRect(x: px - 1, y: f.ruler.minY - 3, width: 2, height: f.ruler.height + 6), cornerRadius: 1), with: .color(Color(hex: 0xF2F4F7)))
                }
            }
            .frame(width: tw, height: H)
            // labels (§2.3)
            resetsTileLabel("RHYTHM", at: f.rhythmLabel)
            resetsTileLabel("MELODY", at: f.melodyLabel)
            // values (§2.10)
            resetsTileValue(rhythmNM, at: f.rhythmValue, set: rhythmSet)
            resetsTileValue(melodyNM, at: f.melodyValue, set: melodySet)
        }
        .frame(width: tw, height: H, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousResetsTileVoiceOver(rhythmNM: rhythmNM, rhythmSet: rhythmSet, melodyNM: melodyNM, melodySet: melodySet, advStep: line.riffAdvanceStepResolved))
    }
    private func resetsTileLabel(_ s: String, at r: CGRect) -> some View {
        Text(s).font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(0.08 * 8).foregroundColor(Color(hex: 0xAAB0BA))
            .frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
    }
    /// §2.10 "N OF M": N/M 11 pt heavy, "OF" 7 pt 0.08 em #8A909A sp3; ink #F2F4F7 (set) / #8A909A (free). Trailing-aligned in the value column; truncates, never shrinks.
    @ViewBuilder
    private func resetsTileValue(_ nm: (n: Int, m: Int)?, at r: CGRect, set: Bool) -> some View {
        if let nm = nm {
            let ink = set ? Color(hex: 0xF2F4F7) : Color(hex: 0x8A909A)
            HStack(spacing: 0) {
                Text("\(nm.n)").font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundColor(ink)
                Text("OF").font(.system(size: 7, weight: .heavy, design: .monospaced)).tracking(0.08 * 7).foregroundColor(Color(hex: 0x8A909A)).padding(.horizontal, 3)
                Text("\(nm.m)").font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundColor(ink)
            }
            .lineLimit(1).frame(width: r.width, height: r.height, alignment: .trailing).position(x: r.midX, y: r.midY)
        }
    }
    /// §3.6: the WITH RHYTHM link button (28 × 28, r6) on the rhythm/top controls row — on: lane100 @ 25 % fill + lane100 link glyph; off: #22252C fill, 1 pt #3A3E46 inner stroke, #8A909A broken-link glyph. One undo step; a 36 × 44 touch target. (The exact "broken link" glyph is device-owed — SF has no clean unlink mark.)
    private func resetsLinkButton(on: Bool, accent: Color, button: CGRect, hit: CGRect, onToggle: @escaping () -> Void) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(on ? lane100(accent).opacity(0.25) : Color(hex: 0x22252C)).frame(width: button.width, height: button.height)
            if !on { RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x3A3E46), lineWidth: 1).frame(width: button.width, height: button.height) }
            Image(systemName: on ? "link" : "link.badge.plus").font(.system(size: 14, weight: .heavy)).foregroundColor(on ? lane100(accent) : Color(hex: 0x8A909A))
        }
        .frame(width: hit.width, height: hit.height)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
        .position(x: hit.midX, y: hit.midY)
        .accessibilityElement(children: .ignore).accessibilityLabel(EuclideousRestartEditorAX.withRhythm(on: on)).accessibilityAddTraits(.isButton).ringToggleTrait()
    }

    // MARK: AMEND 2 — the three reset buttons (RESET LANE · RHYTHM · MELODY). `resetsLinkButton` above is kept compiled but unmounted (§3.3).
    private func resetsPartLabel(_ k: EuclideousResetsButton) -> String { k == .lane ? "LANE" : (k == .rhythm ? "RHYTHM" : "MELODY") }
    /// §2: a reset-button tap — one undo step. Opens the new chip's value strip when §2.1–2.3 ask, else closes any open strip (§2.4/§2.6). The strip target reads the FROM state (before the edit).
    private func resetsButtonTap(_ idx: Int, _ button: EuclideousResetsButton, line: EuclidLine) {
        let strip = euclideousResetsButtonStripTarget(button, line: line, lane: idx)
        restartEdit(idx, .resetButton(button), true)
        resetsStripOpen = strip.map { EuclideousResetsStripTarget.lane(lane: idx, rhythm: $0.rhythm, slot: $0.slot) }
    }
    /// §1.1: the row of three equal buttons; each lit state read from the lane's resolved settings (§1.3).
    private func resetsButtonsRow(_ idx: Int, line: EuclidLine, settings: EuclideousRestartSettings, buttons: [CGRect], accent: Color) -> some View {
        let state = euclideousResetsButtonsLit(settings)
        let specs: [(EuclideousResetsButton, String, Bool)] = [(.lane, "RESET LANE", state.lane), (.rhythm, "RESET RHYTHM", state.rhythm), (.melody, "RESET MELODY", state.melody)]
        return ZStack(alignment: .topLeading) {
            ForEach(0..<min(specs.count, buttons.count), id: \.self) { i in
                resetsButton(text: specs[i].1, lit: specs[i].2, frame: buttons[i], accent: accent) { resetsButtonTap(idx, specs[i].0, line: line) }
            }
        }
    }
    /// §1.1/§1.2: one reset button — 10 pt heavy, 0.06 em, one line, truncates (never shrinks). Lit = lane100 @ 20 % fill + 1.5 pt lane100 inner stroke + #F2F4F7; unlit = #22252C + #8A909A. VoiceOver finalised in slice 4 (§4.1).
    private func resetsButton(text: String, lit: Bool, frame: CGRect, accent: Color, onTap: @escaping () -> Void) -> some View {
        Text(text).font(.system(size: 10, weight: .heavy)).tracking(0.06 * 10).lineLimit(1)
            .foregroundColor(Color(hex: lit ? 0xF2F4F7 : 0x8A909A))
            .frame(width: frame.width, height: frame.height)
            .background(RoundedRectangle(cornerRadius: 8).fill(lit ? lane100(accent).opacity(0.20) : Color(hex: 0x22252C)))
            .overlay { if lit { RoundedRectangle(cornerRadius: 8).strokeBorder(lane100(accent), lineWidth: 1.5) } }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .offset(x: frame.minX, y: frame.minY)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text == "RESET LANE" ? "Reset lane" : (text == "RESET RHYTHM" ? "Reset rhythm" : "Reset melody"))
            .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
    }

    /// RESETS V2 §3.6 — the per-frame closure feeding a half's running-link bar: the running link + the span fraction at a date (the SAME fraction as the ruler's playhead). nil (no closure) when stopped or the lane has no config, so the chips stay static. Captures only values + `beatAt` (no View `self`).
    private func resetsRunningBar(_ cfg: EuclideousWalkLaneConfig?, settings: EuclideousRestartSettings, lane: Int, running: Bool, kind: EuclideousRestartKind,
                                  beatAt: @escaping (Date) -> Double, barBeats: Double, scheduleSet: EuclideousRestartScheduleSet) -> ((Date) -> (link: Int, fraction: Double)?)? {
        guard running, let c = cfg else { return nil }
        let rhythm = kind == .rhythm
        let chain = rhythm ? settings.rhythm : settings.melody
        return { date in
            let beat = beatAt(date)
            let r = euclideousRestartRuler(kind, cfg: c, beat: beat, running: true)
            guard !r.isFree, r.spanLen > 1e-9 else { return nil }   // §3.6: none while FREE
            let cur = euclideousRestartCurrentUnit(rhythm: rhythm, settings: settings, ownLane: lane, beat: beat, barBeats: barBeats, set: scheduleSet)
            guard let link = euclideousRestartRunningLink(chain: chain, current: cur) else { return nil }
            return (link, max(0, min(1, (beat - r.spanStart) / r.spanLen)))
        }
    }

    /// RESETS V2 §1/§2 — the ruler input (span + blocks + the lane's hits in the span) and the ratio text for one RESETS tile, at the UI beat. A regular method (not a ViewBuilder) so it can hold the hit-scan loop.
    private func resetsRulerAndRatio(_ cfg: EuclideousWalkLaneConfig?, beat: Double, running: Bool, line: EuclidLine, kind: EuclideousRestartKind) -> (EuclideousRestartRulerInput?, (n: Int, m: Int)?, String?, EuclideousRestartTileState?) {
        guard let c = cfg else { return (nil, nil, nil, nil) }
        let r = euclideousRestartRuler(kind, cfg: c, beat: beat, running: running)
        var hits: [Double] = []
        if c.sub > 0, r.spanLen > 1e-9 {
            let first = Int64((r.spanStart / c.sub - 1e-9).rounded(.down)), last = Int64(((r.spanStart + r.spanLen) / c.sub + 1e-9).rounded(.up))
            if last >= first, last - first < 4096 {   // bounded (a span is a few bars); the walk mirror folds restarts in
                var t = first
                while t <= last { if euclideousWalkTick(c, tick: t).isHit { let b = Double(t) * c.sub; if b >= r.spanStart - 1e-9 && b < r.spanStart + r.spanLen - 1e-9 { hits.append(b) } }; t += 1 }
            }
        }
        let input = EuclideousRestartRulerInput(ruler: r, barBeats: clock.beatsPerBar, hits: hits, now: beat, running: running)
        // RESETS V2 draft 3 §2: the value is "N OF M" (how much of the pass / riff cycle plays before the next reset), replacing the ratio. (The VoiceOver still reads the old ratio form until §5 / slice E.)
        let nm = euclideousRestartNOfM(kind, sub: c.sub, ruler: r, hits: hits, line: line, beat: beat, steps: min(16, max(2, line.steps)))
        // §4.1: ", cut short" while the block under the playhead is cut
        let cutNow = running && r.blocks.contains { beat >= $0.start - 1e-9 && beat < $0.end - 1e-9 && $0.cut }
        let vo = euclideousRestartTileVoiceOver(kind: kind, n: nm.n, m: nm.m, isFree: r.isFree, advStep: line.riffAdvanceStepResolved, cutNow: cutNow)   // draft 3 §5.1
        let state = restartTileState(kind, cfg: c, beat: beat, running: running)   // §4.1: kept only for the a11y VALUE (RESTART UNITS 9.1's "next restart in N"); the ruler layer order doesn't draw its sweep/track
        return (input, nm, vo, state)
    }

    /// §6.1 — the two restart tiles (RHYTHM, MELODY), replacing the OUT A–D circles in the RHYTHM tab's lower-right row (§9 moves OUT to MIX). Each opens the shared restart editor (§6.2, holds both chains).
    /// RHYTHM POLISH ferry (2026-10-22) §1.4 / §6: one tile per row (the rate grid's two rows), each a sweep + progress track drawn from the pure `restartTileState` at the UI beat of ONE `TimelineView` for the pair (the
    /// restart flash's timer, reused — the comet strip's own is private to `EuclidCometBar`; same 60 fps, same `anchor + elapsed × tempo` beat). Only a RUNNING lane sweeps, lights cells or strikes; stopped, the tracks keep
    /// their structure at the transport's beat. RESTART TILES ferry (2026-10-22): the MELODY track is one cell per riff note and each hit that plays a note strikes its cell (`euclideousRestartCellStrikes`, from the pulse feed).
    /// The flash (`restartFlash`, `euclideousRestartFlashLook`, `RestartFlashPainter`) is no longer called from here — its code is kept.
    private func restartTilesRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, rowH: CGFloat, fullWidth: CGFloat) -> some View {
        let settings = euclideousRestartSettings(line: line, lane: idx)   // RESTART UNITS: the resolved chains, units, sources and switches
        let rhythmSpec = euclideousRestartTileSpec(rhythm: true, settings: settings, ownLane: idx), melodySpec = euclideousRestartTileSpec(rhythm: false, settings: settings, ownLane: idx)
        let running = euclideousLaneIsRunning(transportPlaying: clock.playing, line: line)
        let cfg = riffWalkConfig(idx)
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !running || cfg == nil)) { tl in
            let beat = lanesMusicalBeat(real: walkTagBeat(at: tl.date))   // the engine's musical beat (identity at 50 % swing): the restarts are on its bar lines
            let melodyState = cfg.map { restartTileState(.melody, cfg: $0, beat: beat, running: running) }
            let bank: EuclideousCellStrikeBank? = (running && melodyState != nil)
                ? euclideousRestartCellStrikes(pulseFeed.strikes(lane: idx), columnCells: melodyState!.columnCells, now: tl.date.timeIntervalSinceReferenceDate) : nil
            VStack(spacing: sp4) {
                restartTile(idx, rhythm: true, spec: rhythmSpec, label: euclideousRestartTileLabel(rhythm: true, settings: settings, ownLane: idx), accent: accent, width: fullWidth, height: rowH,
                            state: cfg.map { restartTileState(.rhythm, cfg: $0, beat: beat, running: running) }, strikes: nil)
                restartTile(idx, rhythm: false, spec: melodySpec, label: euclideousRestartTileLabel(rhythm: false, settings: settings, ownLane: idx), accent: accent, width: fullWidth, height: rowH,
                            state: melodyState, strikes: bank)
            }
        }
        .frame(width: fullWidth, height: rowH * 2 + sp4)
    }
    /// One restart tile (§6.1/§6.2; RESTARTS EDITOR V2 §4.1 shortened the name to "RHYTHM" / "MELODY"). A set chain: #22252C fill and a 1 pt lane100 inner border; FREE: #2A2D34, no border. ONE text line, its top 6 pt in, 10 pt either side, baseline-aligned:
    /// ↻ (8 pt) and "RHYTHM" / "MELODY" (8 pt heavy, 0.1 em, #8A909A, truncating first) on the left; the chain (13 pt heavy, #F2F4F7 — FREE #AAB0BA) and its BAR / PASS unit on the right. RESTART TILES §2: the layers are walked in
    /// `euclideousRestartTileLayerOrder` — base (fill + border), sweep, track, text — so the sweep never draws over the text.
    /// Built as an `AnyView` (the page's construction chain has almost no stack to spare in a debug build — see Docs/claude-playbook.md).
    /// RESETS TAB §3.1/§4.2: `tappable` false makes a tile a non-interactive progress bar — no tap (it opens nothing), no button trait, no hint, static text — which is how the RESETS card draws it now that the controls live on the card.
    private func restartTile(_ idx: Int, rhythm: Bool, spec: EuclideousRestartTileSpec, label: String, accent: Color, width: CGFloat, height: CGFloat,
                             state: EuclideousRestartTileState?, strikes: EuclideousCellStrikeBank?, tappable: Bool = true,
                             ruler: EuclideousRestartRulerInput? = nil, nOfM: (n: Int, m: Int)? = nil,
                             layerOrder: [EuclideousRestartTileLayer] = euclideousRestartTileLayerOrder) -> AnyView {   // RESETS V2: the RESETS card passes a ruler + "N OF M" value + the base·ruler·text order; every other surface keeps the sweep/track default
        let control: EuclideousLockControl = rhythm ? .rhythmRestart : .melodyRestart
        let name = rhythm ? "RHYTHM" : "MELODY"
        let base = ZStack(alignment: .topLeading) {
            ForEach(Array(layerOrder.enumerated()), id: \.offset) { _, layer in
                restartTileLayer(layer, spec: spec, name: name, accent: accent, width: width, height: height, state: state, strikes: strikes, ruler: ruler, nOfM: nOfM)
            }
        }
        .frame(width: width, height: height)
        .modifier(lockOutlineMod(idx, control, accent))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(lockSpoken(idx, control, state?.restartsInText ?? ""))
        guard tappable else { return AnyView(base) }   // §3.1/§4.2: a RESETS-card tile — static text only
        return AnyView(base
            .contentShape(Rectangle())
            .onTapGesture {
                restartEditorLane = idx
                restartEditorOpenedFromRhythm = rhythm
                stepsPickerLane = nil   // §1.6: only one of the picker/editor open at a time
            }
            .accessibilityHint(EuclideousRestartEditorAX.tileHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityFocused($restartFocus, equals: .tile(lane: idx, rhythm: rhythm)))
    }
    private func restartTileLayer(_ layer: EuclideousRestartTileLayer, spec: EuclideousRestartTileSpec, name: String, accent: Color, width: CGFloat, height: CGFloat,
                                  radius: CGFloat = 8, trackCentred: Bool = false, state: EuclideousRestartTileState?, strikes: EuclideousCellStrikeBank?,
                                  ruler: EuclideousRestartRulerInput? = nil, nOfM: (n: Int, m: Int)? = nil) -> AnyView {
        switch layer {
        case .base:
            return AnyView(RoundedRectangle(cornerRadius: radius).fill(spec.isSet ? Color(hex: 0x22252C) : Color(hex: FourfoldStyle.control))
                .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(spec.isSet ? lane100(accent) : Color.clear, lineWidth: 1))
                .frame(width: width, height: height))
        case .sweep:
            guard let state else { return AnyView(EmptyView()) }
            // RESTART UNITS §6.3: the outer fill takes the SOURCE lane's colour when the chain counts another lane
            return AnyView(EuclideousRestartTileCanvas(part: .sweep, state: state, accent: laneAccents[spec.fillLane % laneAccents.count], width: width, height: height, radius: radius))
        case .track:
            guard let state else { return AnyView(EmptyView()) }
            return AnyView(EuclideousRestartTileCanvas(part: .track, state: state, accent: accent, width: width, height: height, radius: radius, trackCentred: trackCentred, strikes: strikes,
                                                       pulseScale: euclideousPulseScale(level: pulseLevel), reduceMotion: reduceMotion))
        case .ruler:
            // RESETS V2 §1: the ruler replaces the sweep + strip (only mounted on the RESETS card, which includes `.ruler` in its layer order). §1.4: the lane's lane100 for a set part.
            guard let ruler else { return AnyView(EmptyView()) }
            return AnyView(EuclideousRestartRulerCanvas(input: ruler, blockColor: lane100(accent), width: width, height: height))
        case .text:
            // RESETS V2 §1.9: the name ink is #C4C9D1 on the RESETS card (a ruler present); #8A909A on the out-of-scope surfaces. §2: with a ratio, the leading name line stays and the trailing group becomes just the ratio.
            let nameInk = Color(hex: FourfoldStyle.key)   // STYLE PASS 1 §4.1 (was #C4C9D1 over the ruler / #8A909A - legibility over the ruler device-owed)
            let fit = euclideousRestartTileFit(spec: spec, name: name, tileWidth: width)
            return AnyView(HStack(alignment: .lastTextBaseline, spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 8, weight: .heavy)).foregroundColor(nameInk)
                    Text(name).font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(0.8)   // STYLE PASS 1 §4.1 key // §4.1: "RHYTHM" / "MELODY" alone (the " RESTART" is dropped)
                        .foregroundColor(nameInk).lineLimit(1).truncationMode(.tail)
                }
                Spacer(minLength: 4)
                if let nOfM {   // RESETS V2 draft 3 §2.1: "N OF M" at the value's place — N and M at 13 pt (§2.5: #F2F4F7 set / #8A909A free), "OF" 8 pt 0.08 em #8A909A, sp4 either side, same baseline; truncate, never shrink (§2.7).
                    let ink = spec.isSet ? Color(hex: 0xF2F4F7) : Color(hex: 0x8A909A)
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text("\(nOfM.n)").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(ink)
                        Text("OF").font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(0.64).foregroundColor(Color(hex: FourfoldStyle.key))
                        Text("\(nOfM.m)").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(ink)
                    }.lineLimit(1).layoutPriority(1)
                } else {
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        if spec.showsLinkGlyph {
                            Image(systemName: "link").font(.system(size: 10, weight: .heavy)).foregroundColor(lane100(accent))
                                .alignmentGuide(.lastTextBaseline) { d in d.height / 2 + 3 }
                        }
                        if let s = spec.sourceLane {
                            RoundedRectangle(cornerRadius: 1.5).fill(lane100(laneAccents[s % laneAccents.count])).frame(width: 7, height: 7)
                                .alignmentGuide(.lastTextBaseline) { d in d.height / 2 + 3 }
                        }
                        Text(spec.valueText).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(spec.isSet ? Color(hex: 0xF2F4F7) : Color(hex: 0xAAB0BA)).lineLimit(1)
                        if fit.showsUnit, let unit = spec.unitText {
                            Text(unit).font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(0.64).foregroundColor(Color(hex: 0x8A909A))
                        }
                    }
                    .layoutPriority(1)
                }
            }
            .padding(.horizontal, 10).padding(.top, 6)
            .frame(width: width, height: height, alignment: .topLeading))
        }
    }

    /// RESTART UNITS (2026-11-04) §7; RESTARTS EDITOR V2 (2026-11-06) §2: the restart editor — a FREE pill, unit chips (PASS·BAR·RIFF / HIT·PASS·BAR), source squares, count chips (+ an add box), a link row carrying WITH RHYTHM, and a 16-cell timeline in the chain's unit, laid out by `euclideousRestartEditorFramesV2`.
    /// Every tap is its own undo step (`restartEdit`); a lane whose chains were never pinned is pinned in the same step (§3.5).
    private func restartEditorV2(_ idx: Int, _ line: EuclidLine, width: CGFloat, height: CGFloat) -> AnyView {
        let running = euclideousLaneIsRunning(transportPlaying: clock.playing, line: line)
        var input = EuclideousRestartEditorInput(lane: idx, line: line, laneColors: laneAccents, size: CGSize(width: width, height: height), scheduleSet: restartScheduleSet, barBeats: clock.beatsPerBar,
                                                 beatAt: { lanesMusicalBeat(real: walkTagBeat(at: $0)) }, running: running)
        input.openedFromRhythm = restartEditorOpenedFromRhythm
        return AnyView(EuclideousRestartEditorView(input: input, focus: $restartFocus, onEdit: { restartEdit(idx, $0, $1) },
                                                   onClose: { restartEditorLane = nil; restartFocus = .tile(lane: idx, rhythm: restartEditorOpenedFromRhythm) }))
    }
    /// §3: `newStep` true opens a fresh undo checkpoint (a discrete tap, or a drag's first update); false writes into the step already open (a drag's later updates), so a whole count-chip drag is ONE undo step.
    private func restartEdit(_ idx: Int, _ e: EuclideousRestartEdit, _ newStep: Bool = true) {
        let pin = restartPin(idx)
        editStep(idx, newStep) { l in euclideousApplyRestartEdit(e, to: &l, lane: idx, pin: pin) }
    }
    /// What an unpinned lane's chains resolve to (the migration the 4 Hz poll would apply) — stored in the same step as the first restart edit.
    private func restartPin(_ idx: Int) -> (rhythm: EuclideousRestartChain, melody: EuclideousRestartChain)? {
        guard idx >= 0, idx < lines.count, !lines[idx].usesRestartChains else { return nil }
        let line = lines[idx]
        let migrated = migrateRestartChains(line: line, lane: idx, legacyOn: lanesSeq.on, legacyRate: lanesSeq.rate, legacyLen: lanesSeq.len, legacyCells: lanesSeq.cells,
                                            sub: line.rate?.beats ?? 0.5, n: max(2, min(16, line.steps)), dir: line.directionResolved, barBeats: clock.beatsPerBar)
        return (.from(migrated.rhythm), .from(migrated.melody))
    }
    /// §6.2 — the restart editor: both chains, each a FREE + 4-link row. RESTART TILES ferry (2026-10-22) §3: under each chain row, in place of the timeline, its axis label and the hint line (all gone), the TILE's own
    /// live graphic — its sweep and its track (and, for MELODY, its strikes) from the same `restartTileState` — without the tile's text. The vertical layout comes from `euclideousRestartEditorLayout`
    /// (the gaps are built from it, not left to flexible spacers), so the view and the tests read the same numbers.
    private func restartEditor(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat, lapBeats: Double) -> some View {
        typealias M = EuclideousRestartEditorMetrics
        let rhythmChain = EuclideousRestartChain.from(line.restartRhythmBars ?? [])
        let melodyChain = EuclideousRestartChain.from(line.restartMelodyPasses ?? [])
        let contentW = max(1, width - sp8 * 2)
        let layout = euclideousRestartEditorLayout(width: width, height: height)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                (Text("RESTARTS").font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(0.48).foregroundColor(Color(hex: 0xAAB0BA))
                )   // STYLE PASS 1: the explanatory hint run is removed (no explanatory text, §SUMMARY/§8)
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                Button(action: { restartEditorLane = nil }) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .heavy))
                        .foregroundColor(Color(hex: 0xAAB0BA))
                        .frame(width: 28, height: 20)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control)))
                        // RHYTHM fixes §5.3 (2026-10-21): the drawn size stays 28×20; the hit area extends 2pt
                        // up/down ONLY (28×24, not 32×24 — `.inset(by:)` would widen it too), matching the
                        // picker's own close button below.
                        .contentShape(Rectangle().path(in: CGRect(x: 0, y: -2, width: 28, height: 24)))
                }
                .accessibilityLabel("Close restarts")   // RHYTHM fixes §6.1 (2026-10-21): the spec's exact wording
            }
            .frame(height: M.headerH)
            .padding(.leading, 4)
            Color.clear.frame(height: layout.gaps[0])
            restartChainSection(idx, line, name: "RHYTHM", unitWord: "bar", chain: rhythmChain, accent: accent, isMelody: false, width: contentW)
            Color.clear.frame(height: layout.gaps[1])
            restartChainSection(idx, line, name: "MELODY", unitWord: "pass", chain: melodyChain, accent: accent, isMelody: true, width: contentW)
            Spacer(minLength: 0)
        }
        .padding(sp8)
        .frame(width: width, height: height, alignment: .top)
        .clipped()
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x22252C)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x3A3E47), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.5), radius: 8, x: 0, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Restarts for lane \(idx + 1)")
    }
    private func euclideousRestartEditorSetChain(_ idx: Int, melody: Bool, links: [UInt8]) {
        edit(idx) { l in if melody { l.restartMelodyPasses = links } else { l.restartRhythmBars = links } }
    }
    private func restartChainSection(_ idx: Int, _ line: EuclidLine, name: String, unitWord: String, chain: EuclideousRestartChain, accent: Color, isMelody: Bool, width: CGFloat) -> some View {
        typealias M = EuclideousRestartEditorMetrics
        let btnGap: CGFloat = sp4
        let btnsW = max(1, width - M.labelW - btnGap)
        let btnW = max(1, (btnsW - btnGap * 4) / 5)
        let isFree = chain.isFree
        return VStack(alignment: .leading, spacing: M.gap) {
            ForEach(Array(euclideousRestartEditorSectionParts.enumerated()), id: \.offset) { _, part in
                switch part {
                case .chainRow:
                    HStack(spacing: btnGap) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(name).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.9).foregroundColor(Color(hex: 0xF2F4F7))
                            Text("IN \(unitWord.uppercased())\(unitWord == "pass" ? "ES" : "S")").font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(0.64).foregroundColor(Color(hex: 0x8A909A))
                        }
                        .padding(.leading, 4)
                        .frame(width: M.labelW, height: M.rowH, alignment: .leading)
                        Text("FREE").font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(0.6)
                            .foregroundColor(Color(hex: FourfoldSelect.switchInk(isFree)))
                            .frame(width: btnW, height: M.rowH)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(isFree))))
                            .contentShape(Rectangle())
                            .onTapGesture { if !isFree { euclideousRestartEditorSetChain(idx, melody: isMelody, links: []) } }
                            .accessibilityLabel("\(name.capitalized) restarts free")
                        ForEach(0..<4, id: \.self) { slot in
                            restartLinkSlot(idx, isMelody: isMelody, chain: chain, slot: slot, unitWord: unitWord, accent: accent, width: btnW, height: M.rowH)
                        }
                    }
                case .strip:
                    HStack(spacing: M.gap) {
                        Color.clear.frame(width: M.labelW, height: M.stripH)   // the label column beside the strip stays empty
                        restartEditorStrip(idx, line, name: name, unitWord: unitWord, chain: chain, accent: accent, isMelody: isMelody, width: max(1, width - M.labelW - M.gap))
                    }
                }
            }
        }
    }
    /// RESTART TILES §3.2 — the section's live strip: the tile's base and border (radius 6), sweep, track (centred) and strikes, from the same pure `restartTileState` and the same strike bank as the tile, no text. It is built
    /// from the CURRENT lines on every body evaluation, so a tap on a link, + or FREE redraws both the sweep and the track for the new chain in the same update. One static VoiceOver element (§3.5).
    private func restartEditorStrip(_ idx: Int, _ line: EuclidLine, name: String, unitWord: String, chain: EuclideousRestartChain, accent: Color, isMelody: Bool, width: CGFloat) -> some View {
        typealias M = EuclideousRestartEditorMetrics
        let kind: EuclideousRestartKind = isMelody ? .melody : .rhythm
        let running = euclideousLaneIsRunning(transportPlaying: clock.playing, line: line)
        let cfg = riffWalkConfig(idx)
        let label = euclideousRestartTileAccessibleLabel(name: name, chain: chain, unitSingular: unitWord, unitPlural: unitWord == "pass" ? "passes" : "bars")
        let beatNow = lanesMusicalBeat(real: walkTagBeat(at: Date()))
        let spoken = cfg.map { restartTileState(kind, cfg: $0, beat: beatNow, running: running) }
        let value = [spoken?.restartsInText ?? "", isMelody ? (spoken?.notesThisCycleText ?? "") : ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !running || cfg == nil)) { tl in
            let beat = lanesMusicalBeat(real: walkTagBeat(at: tl.date))
            let state = cfg.map { restartTileState(kind, cfg: $0, beat: beat, running: running) }
            let bank: EuclideousCellStrikeBank? = (isMelody && running && state != nil)
                ? euclideousRestartCellStrikes(pulseFeed.strikes(lane: idx), columnCells: state!.columnCells, now: tl.date.timeIntervalSinceReferenceDate) : nil
            ZStack(alignment: .topLeading) {
                ForEach(Array(euclideousRestartTileLayerOrder.filter { $0 != .text }.enumerated()), id: \.offset) { _, layer in
                    restartTileLayer(layer, spec: EuclideousRestartTileSpec(isSet: !chain.isFree, valueText: "", unitText: nil, sourceLane: nil, showsLinkGlyph: false, fillLane: idx), name: name, accent: accent, width: width, height: M.stripH, radius: M.stripRadius, trackCentred: true, state: state, strikes: bank)
                }
            }
        }
        .frame(width: width, height: M.stripH)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
    private func restartLinkSlot(_ idx: Int, isMelody: Bool, chain: EuclideousRestartChain, slot: Int, unitWord: String, accent: Color, width: CGFloat, height: CGFloat) -> some View {
        let count = chain.count
        return Group {
            if slot < count {
                let v = Int(chain.link(slot))
                Text("\(v)").font(.system(size: 15, weight: .heavy, design: .monospaced))
                    .foregroundColor(Color(hex: 0xF2F4F7))
                    .frame(width: width, height: height)
                    .background(RoundedRectangle(cornerRadius: 6).fill(lane20(accent)))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(lane100(accent), lineWidth: 1))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        let ladder = [1, 2, 3, 4, 6, 8]
                        var links = chain.links
                        if let i = ladder.firstIndex(of: v), i + 1 < ladder.count {
                            links[slot] = UInt8(ladder[i + 1])
                        } else {
                            links.remove(at: slot)
                        }
                        euclideousRestartEditorSetChain(idx, melody: isMelody, links: links)
                    }
                    .accessibilityLabel("\(isMelody ? "Melody" : "Rhythm") link \(slot + 1), \(v) \(unitWord)\(v == 1 ? "" : (unitWord == "pass" ? "es" : "s"))")
                    .accessibilityHint("Double-tap for the next length")
            } else if slot == count {
                Text("+").font(.system(size: 15, weight: .heavy, design: .monospaced))
                    .foregroundColor(Color(hex: 0xAAB0BA))
                    .frame(width: width, height: height)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control)))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        var links = chain.links
                        links.append(1)
                        euclideousRestartEditorSetChain(idx, melody: isMelody, links: links)
                    }
                    .accessibilityLabel("Add a \(isMelody ? "melody" : "rhythm") link")
            } else {
                RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control))
                    .frame(width: width, height: height)
                    .allowsHitTesting(false)
            }
        }
    }

    /// §3 — the STEPS picker: 15 cells (lengths 2–16), each previewing this lane's rhythm.
    private func stepsPicker(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat) -> some View {
        let contentW = max(1, width - sp8 * 2)
        let contentH = max(1, height - sp8 * 2)
        let headerH: CGFloat = 20
        let gridH = max(1, contentH - headerH - sp4)
        let cellGap: CGFloat = sp4
        let cellW = max(1, (contentW - cellGap * 4) / 5)
        let cellH = max(1, (gridH - cellGap * 2) / 3)
        let lengths = Array(2...16)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                (Text("STEPS").font(.system(size: 9, weight: .medium, design: .monospaced)).tracking(0.9).foregroundColor(Color(hex: FourfoldStyle.key))
                )   // STYLE PASS 1: the explanatory hint run is removed (no explanatory text, §SUMMARY/§8)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button(action: { stepsPickerLane = nil }) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .heavy))
                        .foregroundColor(Color(hex: 0xAAB0BA))
                        .frame(width: 28, height: 20)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control)))
                        // RHYTHM fixes §5.3 (2026-10-21): drawn size stays 28×20; hit area extends 2pt up/down
                        // only (28×24).
                        .contentShape(Rectangle().path(in: CGRect(x: 0, y: -2, width: 28, height: 24)))
                }
                .accessibilityLabel("Close the steps picker")
            }
            .frame(height: headerH)
            .padding(.leading, 4)
            Spacer(minLength: sp4)
            VStack(spacing: cellGap) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: cellGap) {
                        ForEach(0..<5, id: \.self) { col in
                            let length = lengths[row * 5 + col]
                            stepsPickerCell(idx, line, accent, length: length, width: cellW, height: cellH)
                        }
                    }
                }
            }
            .frame(height: gridH)
        }
        .padding(sp8)
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x22252C)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x3A3E47), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.5), radius: 8, x: 0, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose how many steps")
    }
    private func stepsPickerCell(_ idx: Int, _ line: EuclidLine, _ accent: Color, length: Int, width: CGFloat, height: CGFloat) -> some View {
        let isCurrent = length == line.steps
        let pattern: [Bool] = isCurrent
            ? (line.customHitsResolved(length) ?? euclideousStepsPickerPreview(line, length: length))
            : euclideousStepsPickerPreview(line, length: length)
        let hits = pattern.filter { $0 }.count
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(isCurrent)))   // STYLE PASS 1 §3.1: the ring is gone — the fill carries the selection
            Text("\(length)").font(.system(size: 15, weight: .heavy, design: .monospaced))
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(isCurrent)))
                .frame(height: 18)
                .padding(.leading, 7).padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(stride(from: 0, to: pattern.count, by: 8)), id: \.self) { rowStart in
                    HStack(spacing: 1.5) {
                        ForEach(rowStart..<min(rowStart + 8, pattern.count), id: \.self) { i in
                            RoundedRectangle(cornerRadius: 1).fill(pattern[i] ? lane100(accent) : Color(hex: 0x4A4E57))
                                .frame(width: 4.6, height: 6)
                        }
                    }
                }
            }
            .padding(.leading, 7).padding(.bottom, 7)
            .frame(width: width, height: height, alignment: .bottomLeading)
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .onTapGesture {
            edit(idx) { l in euclideousSliderCommit(.steps, &l, snapshot: l, newValue: Double(length)) }
            stepsPickerLane = nil
        }
        .accessibilityLabel("\(length) steps, \(hits) hits\(isCurrent ? ", current length" : "")")
    }

    /// Draws one feel glyph — ♩ (U+2669 QUARTER NOTE) for straight, ♩+"." for dotted, ♩+a raised "3" for
    /// triplet (ferry §3, literal). Deliberately NOT `design: .monospaced` — JetBrains Mono (this page's
    /// own monospaced font elsewhere) has no glyph for U+2669; the ferry's own explicit warning is "it
    /// must never render as a missing-glyph box," so this uses the plain system font instead, whose own
    /// Unicode fallback cascade (Apple Symbols et al. on iOS) covers the character. UNVERIFIED ON DEVICE —
    /// this environment cannot render a font to confirm the glyph actually appears rather than a tofu box.
    @ViewBuilder private func feelGlyph(_ feel: Int) -> some View {
        // Exact-dimensions ferry (2026-10-13): "down from 17pt and 12pt in the earlier rate
        // instructions, so it fits the 24.67pt height" — 15pt note glyph, 11pt mark.
        switch feel {
        case 0: Text("♩").font(.system(size: 15))
        case 1: HStack(spacing: 0) { Text("♩").font(.system(size: 15)); Text(".").font(.system(size: 15, weight: .bold)) }
        default:
            HStack(alignment: .top, spacing: 0) {
                Text("♩").font(.system(size: 15))
                Text("3").font(.system(size: 11, weight: .bold)).baselineOffset(7)
            }
        }
    }

    /// THE PATTERN CONTROL BLOCK (ratified PATTERN-tab-layout ferry, 2026-10-12; numbers corrected to
    /// the 2026-10-13 exact-dimensions ferry) — a fixed 80pt-tall, two-line layout: LEFT HALF = RATE
    /// (a 3×2 division grid + a 36pt feel column, both reading/writing
    /// the ONE existing `EuclidLine.rate: ArpRate?` field via `euclideousRateDivisionFeel`/
    /// `euclideousRateFromDivisionFeel`, Derivations.swift); RIGHT HALF top line = DIRECTION + INV,
    /// bottom line = the 4 emitter toggles. Replaces the old HIT/GAPS+RATE-popup row and the DIRECTION+
    /// OUTPUT row entirely — "change nothing else: not the sliders, the step row or the tab row."
    ///
    /// AUTO/UNSET RATE, a judgment call flagged rather than silently resolved: the ferry's own grid has
    /// no 19th "follow the machine rate" cell the way the old RATE pop-up's separate "— (MACHINE RATE)"
    /// row did — every cell here is a concrete division×feel. Read literally, tapping any cell always
    /// commits an EXPLICIT rate (exactly as every one of the old popup's own grid-cell taps already did —
    /// only that popup's one separate nil-setting row offered a way back to "auto," and nothing in this
    /// ferry describes an equivalent control existing in the new layout). So a lane whose `rate` is still
    /// nil keeps reading as nil (and therefore still audibly follows the instrument's own step rate,
    /// unchanged) until the user actually taps a cell — the grid just HIGHLIGHTS the nearest division/
    /// feel to what's currently in effect (the same `autoRate`-nearest-match heuristic the old row-based
    /// display already used) rather than writing anything on render. This is the most literal reading
    /// consistent with the ferry's own acceptance line "a preset saved before this change loads with the
    /// same rate" — an AUTO lane's stored nil survives untouched unless the user deliberately picks a cell.
    private func patternControlBlock(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat) -> AnyView {
        // STACK DEPTH (LANE LOCK ferry, 2026-10-22): the rate half (a 3×2 grid + a feel column + the FOLLOW chips, every cell now with a lock tap modifier) and the right half are built by their OWN functions returning
        // `AnyView`, so each one's temporaries die when it returns and this frame only ever holds two 8-byte values (the extension's 1 MB debug stack — Docs/claude-playbook.md).
        // Exact-dimensions ferry (2026-10-13): rowH 40→38 (two 38pt rows + 4pt gap = 80pt block,
        // matching the 118(sliders)+4(gap)+80(this block)=202 tab-content height exactly); halfW's
        // divider footprint corrected from 8 (a bare 1pt rule + 3.5pt either side) to 17 (1pt rule +
        // 8pt padding either side) — both halves land at the spec's own 154.5pt.
        let gap: CGFloat = 4, blockH = 38 * 2 + gap
        let halfW = max(1, (fullWidth - 17) / 2)
        // FILL TAB ferry (Paul 2026-11-13): the FILL block moved to its own tab, so the LEFT half keeps the division grid + note-value column and the RIGHT half (the RATE tile's old frame) now holds the FLIP HITS button, moved off the direction row.
        return AnyView(HStack(spacing: 0) {
            patternRateHalf(idx, line, accent, halfW: halfW, blockH: blockH, gap: gap)
                .modifier(lockOutlineMod(idx, .rate, accent))
            Rectangle().fill(Color(hex: FourfoldStyle.control)).frame(width: 1).padding(.horizontal, 8)
            // FILL TAB + RING (Paul 2026-11-13): the freed right half holds FLIP HITS and, beside it, RING.
            HStack(spacing: sp4) {
                flipHitsButton(idx, line, accent, width: max(1, (halfW - sp4) / 2), height: blockH)
                ringButton(idx, line, accent, width: max(1, (halfW - sp4) / 2), height: blockH)
            }
            .frame(width: halfW, height: blockH)
        }
        .frame(width: fullWidth, height: blockH))
    }
    // MARK: - FILL block (ferry 2026-11-13) — eight loose tiles (no box/ring) in the RATE tile's old frame; §3/§4/§5/§6
    private func fillBlock(_ idx: Int, _ line: EuclidLine, _ accent: Color, box: CGSize) -> AnyView {
        let loop = line.fillLoopResolved
        let L = euclideousFillBlockLayout(box: box, loop: loop)
        // The TimelineView closure is ONE expression (a call returning AnyView), so its Content infers cleanly.
        return AnyView(TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
            self.fillBlockContent(idx: idx, line: line, accent: accent, box: box, L: L, loop: loop, date: tl.date)
        })
    }
    private func fillBlockContent(idx: Int, line: EuclidLine, accent: Color, box: CGSize, L: EuclideousFillBlockLayout, loop: Int, date: Date) -> AnyView {
        let beat: Double? = clock.playing ? lanesMusicalBeat(real: walkTagBeat(at: date)) : nil   // §4.6: nothing current/sounding when stopped
        let curRaw = euclideousRateCurrentBox(hostBeat: beat, beatsPerBar: clock.beatsPerBar)
        let cur: Int                                                                               // §5.1 the current bar, wrapped onto the loop (−1 when stopped)
        if let c = curRaw, c >= 0 { cur = ((c % loop) + loop) % loop } else { cur = -1 }
        let prog = beat.map { euclideousRateBarProgress(hostBeat: $0, beatsPerBar: clock.beatsPerBar) } ?? 0
        let sounding = fillBlockSounding(line, beat: beat)
        let layers = fillBlockLayers(idx: idx, line: line, accent: accent, L: L, loop: loop, beat: beat, cur: cur, prog: prog, sounding: sounding)
        return AnyView(ZStack(alignment: .topLeading) {
            ForEach(0..<layers.count, id: \.self) { layers[$0] }
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading))
    }
    /// The FILL tab's absolutely-positioned layers as AnyView (built outside the ViewBuilder closure so the closure stays a clean let-and-trailing-expression). §3.4 grouping is Paul's (2026-11-14).
    private func fillBlockLayers(idx: Int, line: EuclidLine, accent: Color, L: EuclideousFillBlockLayout, loop: Int, beat: Double?, cur: Int, prog: Double, sounding: Bool) -> [AnyView] {
        let fillOn = line.fillOnResolved
        let barsLit = line.fillBarsResolved
        let chipCorner = CGSize(width: 16, height: 16)   // §4.4 the curve/shape chip's corner, notched out of the value tile's hit area
        func pos(_ r: CGRect, _ v: AnyView) -> AnyView { AnyView(v.frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)) }
        func value(_ f: EuclideousFillField, _ r: CGRect, exclude: Bool = false) -> AnyView {
            pos(r, AnyView(EuclideousFillFieldTile(field: f, line: line, accent: accent, size: r.size, radius: L.radius, excludeCorner: exclude ? chipCorner : nil,
                                                   onStep: { s, m in self.editStep(idx, s, m) }, onTap: { m in self.edit(idx, m) })))
        }
        func selector(_ s: EuclideousFillSelector, _ r: CGRect, enabled: Bool = true) -> AnyView {
            pos(r, AnyView(EuclideousFillSelectorTile(selector: s, line: line, accent: accent, size: r.size, radius: L.radius, enabled: enabled, onTap: { m in self.edit(idx, m) })))
        }
        var layers: [AnyView] = []
        for n in 0..<L.barCount {
            layers.append(pos(L.barTiles[n], fillBarTile(n: n, lit: barsLit[n], fillOn: fillOn, current: beat != nil && cur == n, sounding: sounding && cur == n, progress: prog, accent: accent, size: L.barTiles[n].size, idx: idx)))
        }
        layers.append(pos(L.loopChip, AnyView(EuclideousFillLoopChip(loop: loop, accent: accent, size: L.loopChip.size) { self.edit(idx) { $0.fillLoop = UInt8(loop == 4 ? 8 : (loop == 8 ? 16 : 4)) } })))
        if L.preview.height > 0 { layers.append(pos(L.preview, fillPreviewStrip(idx, line, accent: accent, size: L.preview.size, loop: loop, beat: beat))) }
        // §3.4 row 1: FILL · SPEED (+curve chip) · LENGTH · ORDER
        layers.append(pos(L.fill, fillToggleTile(on: fillOn, accent: accent, size: L.fill.size, radius: L.radius, idx: idx)))
        layers.append(value(.speed, L.speed, exclude: true))
        layers.append(pos(L.curveChip, AnyView(EuclideousFillChip(text: euclideousFillCurveChipText(line), lit: euclideousFillCurveIsRush(line), accent: accent, size: L.curveChip.size, axLabel: "Fill curve, \(euclideousFillCurveIsRush(line) ? "rush" : "steady")") { self.edit(idx) { euclideousFillCycleCurve(&$0) } })))
        layers.append(value(.length, L.length))
        layers.append(selector(.order, L.order))
        // §3.4 row 2: RANKS (+shape chip) · SWELL · HITS · ROLL
        layers.append(value(.ranks, L.ranks, exclude: true))
        layers.append(pos(L.shapeChip, AnyView(EuclideousFillChip(text: euclideousFillShapeChipText(line), lit: line.fillRanksResolved != 0, accent: accent, size: L.shapeChip.size, axLabel: euclideousFillShapeChipText(line)) { self.edit(idx) { euclideousFillCycleShape(&$0) } })))
        layers.append(value(.swell, L.swell))
        layers.append(selector(.hits, L.hits))   // §2.3 KEEP / ALL / FLIP — wired via the fill walk's per-step advance
        layers.append(value(.roll, L.roll))
        // §3.4 row 3: CHANCE · BREAK · LAND · (spare)
        layers.append(value(.chance, L.chance))
        layers.append(pos(L.brk, fillBoolTile(label: "BREAK", which: "break", on: line.fillBreakResolved, accent: accent, size: L.brk.size, radius: L.radius, idx: idx) { $0.fillBreak = !line.fillBreakResolved }))
        layers.append(pos(L.land, fillBoolTile(label: "LAND", which: "land", on: line.fillLandResolved, accent: accent, size: L.land.size, radius: L.radius, idx: idx) { $0.fillLand = !line.fillLandResolved }))
        return layers
    }
    /// §4.1 — is a fill sounding right now (FILL on, the current bar lit, the host beat inside its region [F, E))?
    private func fillBlockSounding(_ line: EuclidLine, beat: Double?) -> Bool {
        guard let b = beat else { return false }
        let bn = Int((b / max(1e-6, clock.beatsPerBar)).rounded(.down))
        guard let rg = euclideousFillRegion(line: line, bar: bn, beatsPerBar: clock.beatsPerBar) else { return false }
        return b >= rg.F - 1e-9 && b < rg.E
    }
    /// §5: the rich note-level preview — the loop's bars with each armed bar's fill region washed in the lane colour, the
    /// predicted fill NOTES drawn as rectangles (x = onset across the loop, y = pitch, opacity = velocity; BREAK-dropped
    /// hatched, the LAND accent brighter), and a playhead. The notes come from `euclideousFillPreviewNotes` — the pure
    /// mirror of the Router's fill loop (pinned by FillRouterTests), so the picture equals what the AU emits. Device-owed look.
    private func fillPreviewStrip(_ idx: Int, _ line: EuclidLine, accent: Color, size: CGSize, loop: Int, beat: Double?) -> AnyView {
        let lenFrac = [1.0, 0.5, 0.25][min(2, line.fillLengthResolved)]   // BAR / ½ / ¼ of a bar
        let barsLit = line.fillBarsResolved
        let fillOn = line.fillOnResolved
        let bpb = max(1e-6, clock.beatsPerBar)
        let n = max(1, loop)
        // the predicted notes across the whole loop (origin 0 — the preview is the lane's own loop, independent of the live transport phase)
        var notes: [EuclideousFillPreviewNote] = []
        if fillOn, idx < lines.count, let cfg = riffWalkConfig(idx) {
            let pool = idx < lanePools.count ? lanePools[idx].notes.sorted().map { Int($0) } : []
            notes = euclideousFillPreviewNotes(cfg: cfg, line: line, lane: idx, pool: pool, riffOct: line.riffOctaveResolved,
                                               baseVel: line.velocityAbsoluteResolved, ranks: effectiveGridRanks,
                                               fromBar: 0, toBar: n, beatsPerBar: bpb, originBeat: 0)
        }
        let loBeat = 0.0, hiBeat = Double(n) * bpb
        let pitches = notes.map { $0.pitch }
        let lo = (pitches.min() ?? 60) - 1, hi = (pitches.max() ?? 72) + 1
        let span = max(1, hi - lo)
        return AnyView(Canvas { ctx, sz in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: sz), cornerRadius: 6), with: .color(Color(hex: FourfoldStyle.card)))
            let barW = sz.width / CGFloat(n)
            let inset: CGFloat = 4
            func xOf(_ b: Double) -> CGFloat { CGFloat((b - loBeat) / max(1e-6, hiBeat - loBeat)) * sz.width }
            func yOf(_ p: Int) -> CGFloat { inset + (1 - CGFloat(p - lo) / CGFloat(span)) * (sz.height - 2 * inset) }
            for i in 0..<n {   // bar dividers + the fill-region wash
                let x = CGFloat(i) * barW
                if i > 0 { ctx.fill(Path(CGRect(x: x, y: 2, width: 0.5, height: sz.height - 4)), with: .color(Color(hex: FourfoldStyle.control))) }
                if fillOn && i < barsLit.count && barsLit[i] {
                    let rw = barW * CGFloat(lenFrac)
                    ctx.fill(Path(roundedRect: CGRect(x: x + barW - rw + 1, y: 3, width: max(1, rw - 2), height: sz.height - 6), cornerRadius: 2), with: .color(accent.opacity(0.14)))
                }
            }
            for note in notes {   // §5 the predicted notes — riff = lane colour, stack (NOTES layer) = neutral grey, LAND accent = white
                let x0 = xOf(note.onset), x1 = xOf(note.onset + note.length)
                let rect = CGRect(x: x0, y: yOf(note.pitch) - 1.5, width: max(1.5, x1 - x0 - 0.5), height: 3)
                let base: Color = note.land ? Color(hex: 0xF2F4F7) : (note.stack ? Color(hex: 0x9AA0AA) : accent)
                if note.broken {
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: 1), with: .color(base.opacity(0.45)), style: StrokeStyle(lineWidth: 0.75, dash: [1.5, 1.5]))
                } else {
                    let op = 0.4 + 0.6 * Double(note.vel) / 127.0
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(note.land ? base : base.opacity(op)))
                }
            }
            if let b = beat, loop > 0 {   // the playhead across the loop
                let within = (b / bpb).truncatingRemainder(dividingBy: Double(n))
                ctx.fill(Path(CGRect(x: CGFloat(within) * barW, y: 0, width: 1.5, height: sz.height)), with: .color(Color(hex: 0xF2F4F7).opacity(0.8)))
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore).accessibilityLabel("Fill preview, \(notes.count) notes"))
    }
    /// §4.1 one bar tile — the rate grid's selected/unselected look + the current number & progress line + the sounding fill.
    private func fillBarTile(n: Int, lit: Bool, fillOn: Bool, current: Bool, sounding: Bool, progress: Double, accent: Color, size: CGSize, idx: Int) -> AnyView {
        let fillColour: Color = sounding ? lane100(accent).opacity(0.62)
            : (lit && fillOn ? lane20(accent) : (current && !lit ? Color(hex: 0x363A42) : patternUnselectedFill))   // lit+FILL off = border only; unlit current lifts to #363A42
        let border: Color = (lit || sounding) ? lane100(accent) : .clear
        let number: Color = current ? Color(hex: 0xF2F4F7) : (lit ? Color(hex: 0xF2F4F7).opacity(0.8) : Color(hex: 0x8A909A))
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: 6).fill(fillColour)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(border, lineWidth: 1))
            Text("\(n + 1)").font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundColor(number)
            if current {   // §4.1 the progress line: 1.5 tall, from 2.5 inside the leading edge, width (tileW − 5) × progress
                Capsule().fill(Color(hex: 0xF2F4F7)).frame(width: max(0, (size.width - 5) * progress), height: 1.5)
                    .position(x: 2.5 + max(0, (size.width - 5) * progress) / 2, y: size.height - 3)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle()).onTapGesture { edit(idx) { $0.fillBars = fillBarsToggled($0, n) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(euclideousFillBarAX(n, on: lit, current: current)).accessibilityAddTraits(.isButton))
    }
    /// §6.1 toggle bar n (materializing the 8-array the first time).
    private func fillBarsToggled(_ l: EuclidLine, _ n: Int) -> [Bool] { var b = l.fillBarsResolved; b[n].toggle(); return b }
    /// §4.2 FILL — drawn as PLAY RIFF (the lamp + one "FILL" line), now on SPEED's ground (§4.1, FILL TAB ferry).
    private func fillToggleTile(on: Bool, accent: Color, size: CGSize, radius: CGFloat, idx: Int) -> AnyView {
        let look = euclideousPartPlayLook(on: on)
        return AnyView(HStack(spacing: 3) {
            EuclideousPartPlayLampShape().fill(on ? lane100(accent) : Color.clear)
                .overlay(on ? nil : EuclideousPartPlayLampShape().stroke(Color(hex: look.lampStrokeHex), lineWidth: 1.2))
                .frame(width: 11, height: 11)
            Text("FILL").font(.system(size: 7, weight: .heavy, design: .monospaced)).tracking(7 * 0.1).foregroundColor(Color(hex: look.nameHex))
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: radius).fill(Color(hex: EuclideousMixV2FieldLook.groundHex)))   // §4.1: FILL no longer floats
        .contentShape(Rectangle()).onTapGesture { edit(idx) { $0.fillOn = !on } }
        .accessibilityElement(children: .ignore).accessibilityLabel(euclideousFillToggleAX(on)).accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton]))
    }
    /// §4.5 REVERSE / BREAK — drawn as FLIP HITS (selected/unselected), one centred label.
    private func fillBoolTile(label: String, which: String, on: Bool, accent: Color, size: CGSize, radius: CGFloat, idx: Int, _ mutate: @escaping (inout EuclidLine) -> Void) -> AnyView {
        AnyView(Text(label).font(.system(size: 7, weight: .heavy, design: .monospaced)).tracking(7 * 0.1).lineLimit(1)
            .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
            .frame(width: size.width, height: size.height)
            .background(RoundedRectangle(cornerRadius: radius).fill(Color(hex: FourfoldSelect.switchFill(on))))
            .contentShape(Rectangle()).onTapGesture { edit(idx, mutate) }
            .accessibilityElement(children: .ignore).accessibilityLabel(euclideousFillBoolAX(which, on: on)).accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton]))
    }
    // MARK: - FILL TAB V2 (2026-11-17) — the roll row (FILL · one cell per bar · LOOP) + four one-tap control rows.
    // Frames/texts/looks are the pure FillTabV2.swift; the per-bar notes are euclideousFillRollBar (Router-equal, FillRouterTests).
    private func fillBlockV2(_ idx: Int, _ line: EuclidLine, _ accent: Color, box: CGSize) -> AnyView {
        let loop = line.fillLoopResolved
        let L = euclideousFillTabV2Layout(box: box, loop: loop)
        return AnyView(TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
            self.fillV2Content(idx: idx, line: line, accent: accent, box: box, L: L, loop: loop, date: tl.date)
        })
    }
    private func fillV2Content(idx: Int, line: EuclidLine, accent: Color, box: CGSize, L: EuclideousFillTabV2Layout, loop: Int, date: Date) -> AnyView {
        let bpb = max(1e-6, clock.beatsPerBar)
        let beat: Double? = clock.playing ? lanesMusicalBeat(real: walkTagBeat(at: date)) : nil   // nothing current/sounding when stopped
        let barNow = beat.map { max(0, Int(($0 / bpb).rounded(.down))) }
        let cycleStart = (barNow ?? 0) / loop * loop                                              // §3.2: the loop cycle holding the polled host beat
        let prog = beat.map { euclideousRateBarProgress(hostBeat: $0, beatsPerBar: bpb) } ?? 0
        let entry = fillV2Entry(idx: idx, line: line, loop: loop, cycleStart: cycleStart, bpb: bpb)
        let layers = fillV2Layers(idx: idx, line: line, accent: accent, L: L, loop: loop, cycleStart: cycleStart,
                                  barNow: barNow, beat: beat, prog: prog, entry: entry, bpb: bpb)
        return AnyView(ZStack(alignment: .topLeading) {
            ForEach(0..<layers.count, id: \.self) { layers[$0] }
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading))
    }
    /// §3.7 — the cached per-bar prediction for this lane's current cycle. The key folds every input the notes depend on,
    /// so the recompute happens exactly when a setting changes, a bar line passes (via cycleStart only — a bar WITHIN the
    /// cycle does not move the content), or the cycle moves; the 30 fps TimelineView only ever re-reads the cache.
    private func fillV2Entry(idx: Int, line: EuclidLine, loop: Int, cycleStart: Int, bpb: Double) -> EuclideousFillV2RollMemo.Entry {
        let pool: [Int] = idx < lanePools.count ? lanePools[idx].notes.sorted().map { Int($0) } : []
        var h: UInt64 = 0xcbf29ce484222325
        func mix(_ v: Int) { h = (h ^ UInt64(bitPattern: Int64(v))) &* 0x100000001b3 }
        mix(cycleStart); mix(loop); mix(Int(bpb * 1000)); mix(line.fillOnResolved ? 1 : 0)
        let bars = line.fillBarsResolved; for (i, b) in bars.enumerated() where b { mix(i + 100) }
        mix(line.fillSpeedResolved); mix(line.fillLengthResolved); mix(line.fillRanksResolved); mix(line.fillSwellResolved)
        mix(line.fillRollResolved); mix(line.fillChanceResolved); mix(line.fillBreakResolved ? 1 : 0); mix(line.fillLandResolved ? 1 : 0)
        mix(euclideousFillV2SegIndex(.order, line)); mix(euclideousFillV2SegIndex(.hits, line)); mix(euclideousFillV2SegIndex(.notes, line))
        mix(line.fillCurveResolved == .rush ? 1 : 0); mix(line.fillShapeResolved == .arch ? 1 : 0)
        for r in effectiveGridRanks { mix(r &+ 7) }
        for p in pool { mix(p &+ 1000) }
        mix(line.riffOctaveResolved); mix(line.velocityAbsoluteResolved); mix(euclideousNotesLayerIsOn(line) ? 1 : 0); mix(line.octaveResolved)
        if let e = fillV2Memo.entries[idx], e.key == h { return e }
        var entry = EuclideousFillV2RollMemo.Entry(); entry.key = h; entry.cycleStart = cycleStart
        if let cfg = riffWalkConfig(idx), !pool.isEmpty {
            for b in 0..<loop {
                entry.bars.append(euclideousFillRollBar(cfg: cfg, line: line, lane: idx, pool: pool, riffOct: line.riffOctaveResolved,
                                                        baseVel: line.velocityAbsoluteResolved, ranks: effectiveGridRanks,
                                                        bar: cycleStart + b, beatsPerBar: bpb, originBeat: 0))
            }
        } else {
            entry.bars = (0..<loop).map { _ in EuclideousFillRollBar() }
        }
        let pitches = entry.bars.flatMap { $0.notes.map { $0.pitch } }
        entry.lo = (pitches.min() ?? 55) - 1; entry.hi = max(entry.lo + 12, (pitches.max() ?? 67) + 1)
        fillV2Memo.entries[idx] = entry   // a plain (non-published) field: safe to fill during a draw, never re-renders
        return entry
    }
    private func fillV2Layers(idx: Int, line: EuclidLine, accent: Color, L: EuclideousFillTabV2Layout, loop: Int, cycleStart: Int,
                              barNow: Int?, beat: Double?, prog: Double, entry: EuclideousFillV2RollMemo.Entry, bpb: Double) -> [AnyView] {
        func pos(_ r: CGRect, _ v: AnyView) -> AnyView { AnyView(v.frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)) }
        let fillOn = line.fillOnResolved
        let barsLit = line.fillBarsResolved
        var layers: [AnyView] = []
        // §3.8 FILL (PLAY RIFF's lamp + "FILL")
        layers.append(pos(L.fillTile, fillV2FillTile(on: fillOn, accent: accent, size: L.fillTile.size, idx: idx)))
        // §3.2–§3.6 the cells
        for i in 0..<min(loop, L.cells.count) {
            let bar = cycleStart + i
            let rb = i < entry.bars.count ? entry.bars[i] : EuclideousFillRollBar()
            let lit = i < barsLit.count && barsLit[i]
            let current = barNow == bar
            let sounding = current && lit && fillOn && !rb.skipped && (beat.map { $0 >= rb.regionLo - 1e-9 && $0 < rb.regionHi && rb.regionHi > rb.regionLo } ?? false)
            layers.append(pos(L.cells[i], fillV2Cell(idx: idx, i: i, rb: rb, lit: lit, fillOn: fillOn, current: current, sounding: sounding,
                                                     prog: prog, accent: accent, size: L.cells[i].size, lo: entry.lo, hi: entry.hi, barLo: Double(bar) * bpb, bpb: bpb)))
        }
        // §3.9 LOOP
        layers.append(pos(L.loopTile, AnyView(EuclideousFillV2LoopTile(loop: loop, size: L.loopTile.size, radius: 6) {
            self.edit(idx) { $0.fillLoop = UInt8(loop == 4 ? 8 : (loop == 8 ? 16 : 4)) }
        })))
        // rows 1–3: the segmented controls
        func seg(_ s: EuclideousFillV2Seg, _ r: CGRect) -> AnyView {
            pos(r, AnyView(EuclideousFillV2SegmentedTile(seg: s, line: line, accent: accent, size: r.size, radius: 6) { i in
                self.edit(idx) { euclideousFillV2SegSet(s, i, &$0) }
            }))
        }
        layers.append(seg(.speed, L.speed)); layers.append(seg(.length, L.length))
        layers.append(pos(L.rush, AnyView(EuclideousFillV2ToggleTile(label: "RUSH", on: line.fillCurveResolved == .rush, accent: accent, size: L.rush.size, radius: 6,
                                                                     axLabel: euclideousFillV2ToggleAX("rush", on: line.fillCurveResolved == .rush)) {
            self.edit(idx) { $0.fillCurve = $0.fillCurveResolved == .rush ? .steady : .rush }
        })))
        layers.append(seg(.order, L.order)); layers.append(seg(.hits, L.hits)); layers.append(seg(.notes, L.notes))
        layers.append(pos(L.ranks, fillV2RanksTile(idx: idx, line: line, accent: accent, size: L.ranks.size)))
        // row 4: the steppers + BREAK | LAND
        layers.append(pos(L.swell, fillV2StepperTile(.swell, idx: idx, line: line, accent: accent, size: L.swell.size)))
        layers.append(pos(L.roll, fillV2StepperTile(.roll, idx: idx, line: line, accent: accent, size: L.roll.size)))
        layers.append(pos(L.chance, fillV2StepperTile(.chance, idx: idx, line: line, accent: accent, size: L.chance.size)))
        layers.append(pos(L.brk, AnyView(EuclideousFillV2ToggleTile(label: "BREAK", on: line.fillBreakResolved, accent: accent, size: L.brk.size, radius: 6,
                                                                    axLabel: euclideousFillV2ToggleAX("break", on: line.fillBreakResolved)) {
            self.edit(idx) { $0.fillBreak = !line.fillBreakResolved }
        })))
        layers.append(pos(L.land, AnyView(EuclideousFillV2ToggleTile(label: "LAND", on: line.fillLandResolved, accent: accent, size: L.land.size, radius: 6,
                                                                     axLabel: euclideousFillV2ToggleAX("land", on: line.fillLandResolved)) {
            self.edit(idx) { $0.fillLand = !line.fillLandResolved }
        })))
        return layers
    }
    /// §3.8 FILL — the value tiles' tile holding PLAY RIFF's lamp, sp3.5, "FILL" 7.5 pt heavy 0.08 em, centred as a group.
    private func fillV2FillTile(on: Bool, accent: Color, size: CGSize, idx: Int) -> AnyView {
        let look = euclideousPartPlayLook(on: on)
        return AnyView(HStack(spacing: 3.5) {
            EuclideousPartPlayLampShape().fill(on ? lane100(accent) : Color.clear)
                .overlay(on ? nil : EuclideousPartPlayLampShape().stroke(Color(hex: look.lampStrokeHex), lineWidth: 1.2))
                .frame(width: 11, height: 11)
            Text("FILL").font(.system(size: 7.5, weight: .heavy, design: .monospaced)).tracking(7.5 * 0.08).foregroundColor(Color(hex: look.nameHex))
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: EuclideousMixV2FieldLook.groundHex)))
        .contentShape(Rectangle()).onTapGesture { edit(idx) { $0.fillOn = !on } }
        .accessibilityElement(children: .ignore).accessibilityLabel(euclideousFillToggleAX(on)).accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton]))
    }
    /// §3.3–§3.6 one bar cell: the looks, the number chip, the progress line and the predicted notes (grey outside a fill, lane colour inside).
    private func fillV2Cell(idx: Int, i: Int, rb: EuclideousFillRollBar, lit: Bool, fillOn: Bool, current: Bool, sounding: Bool,
                            prog: Double, accent: Color, size: CGSize, lo: Int, hi: Int, barLo: Double, bpb: Double) -> AnyView {
        let fillColour: Color = sounding ? lane100(accent).opacity(0.24)
            : (lit && fillOn ? Color(hex: 0x2C2427) : (current ? Color(hex: 0x30333A) : Color(hex: 0x26282D)))
        let border: Color = lit ? lane100(accent) : .clear                            // §3.5: lit (FILL on or off) wears the border
        let chipColour: Color = (lit && fillOn) ? lane100(accent).opacity(0.3) : (current ? Color(hex: 0x4A4D57) : Color(hex: 0x33363D))
        let number: Color = (current || (lit && fillOn)) ? Color(hex: 0xF2F4F7) : Color(hex: 0x8A909A)
        let chip = euclideousFillV2CellChip(cellSize: size)
        let area = euclideousFillV2CellNotesArea(cellSize: size)
        return AnyView(ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4).fill(fillColour)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(border, lineWidth: 1))
            Canvas { ctx, _ in   // §3.6 the notes area
                func xOf(_ b: Double) -> CGFloat { area.minX + CGFloat((b - barLo) / bpb) * area.width }
                let span = max(1, hi - lo)
                let rowH = min(4, area.height / CGFloat(span))
                func yOf(_ p: Int) -> CGFloat { area.minY + (1 - CGFloat(p - lo) / CGFloat(span)) * (area.height - rowH) }
                if fillOn, rb.regionHi > rb.regionLo {
                    let r = CGRect(x: xOf(rb.regionLo), y: area.minY, width: max(1, xOf(rb.regionHi) - xOf(rb.regionLo)), height: area.height)
                    if rb.skipped {   // a lit bar CHANCE skips: the region outlined dashed, its notes as no fill
                        ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 2),
                                   with: .color(lane100(accent).opacity(0.6)), style: StrokeStyle(lineWidth: 0.75, dash: [2, 2]))
                    } else {
                        ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(lane100(accent).opacity(0.14)))
                        if rb.breakHi > rb.breakLo {   // BREAK's quarter: diagonal hatching
                            let b = CGRect(x: xOf(rb.breakLo), y: area.minY, width: max(1, xOf(rb.breakHi) - xOf(rb.breakLo)), height: area.height)
                            var hatch = Path(); var x = b.minX - b.height
                            while x < b.maxX { hatch.move(to: CGPoint(x: x, y: b.maxY)); hatch.addLine(to: CGPoint(x: x + b.height, y: b.minY)); x += 4 }
                            var c = ctx; c.clip(to: Path(b))
                            c.stroke(hatch, with: .color(Color(hex: 0xF2F4F7).opacity(0.1)), lineWidth: 1)
                        }
                    }
                }
                for n in rb.notes where !n.broken {
                    let x0 = xOf(n.onset), x1 = xOf(n.onset + n.length)
                    let rect = CGRect(x: x0, y: yOf(n.pitch), width: max(1, x1 - x0), height: max(0.5, rowH - 0.75))
                    let colour: Color = n.land ? lane100(accent)
                        : ((n.fill && !rb.skipped) ? lane100(accent).opacity(0.35 + 0.65 * Double(n.vel) / 127) : Color(hex: 0x8A909A).opacity(0.38))
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 0.75), with: .color(colour))
                }
                if current {   // the playhead across the notes area
                    ctx.fill(Path(CGRect(x: area.minX + CGFloat(prog) * area.width, y: area.minY, width: 1, height: area.height)),
                             with: .color(Color(hex: 0xF2F4F7).opacity(0.9)))
                }
            }
            RoundedRectangle(cornerRadius: 3).fill(chipColour)
                .frame(width: chip.width, height: chip.height).position(x: chip.midX, y: chip.midY)
            Text("\(i + 1)").font(.system(size: 6.5, weight: .heavy, design: .monospaced)).foregroundColor(number)
                .frame(width: chip.width, height: chip.height).position(x: chip.midX, y: chip.midY)
            if current {   // §3.4 the progress line
                let p = euclideousFillV2CellProgress(cellSize: size, fraction: prog)
                RoundedRectangle(cornerRadius: 0.75).fill(Color(hex: 0xF2F4F7))
                    .frame(width: max(0, p.width), height: p.height).position(x: p.minX + max(0, p.width) / 2, y: p.midY)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle()).onTapGesture { edit(idx) { $0.fillBars = fillBarsToggled($0, i) } }   // §3.3 one tap, one undo step
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousFillV2CellAX(bar: i, on: lit, current: current, plays: lit ? !rb.skipped : nil))
        .accessibilityAddTraits(.isButton))
    }
    /// §4.3/§4.4 RANKS — the two shape glyphs, sp3, then the − value + stepper.
    private func fillV2RanksTile(idx: Int, line: EuclidLine, accent: Color, size: CGSize) -> AnyView {
        let row = euclideousFillV2SegRow(tileSize: size)
        let f = euclideousFillV2RanksFrames(row: row)
        let shapeNeutral = euclideousFillV2ShapeIsNeutral(line)
        let isClimb = line.fillShapeResolved == .climb
        func shapeSeg(_ r: CGRect, glyph: EuclideousFillV2Glyph, selected: Bool, ax: String, set: EuclideousFillShape) -> AnyView {
            AnyView(ZStack {
                EuclideousFillV2SegBack(selected: selected, neutral: shapeNeutral, accent: accent)
                EuclideousFillV2GlyphShape(glyph: glyph)
                    .stroke(Color(hex: selected ? EuclideousFillV2Look.segSelectedText : EuclideousFillV2Look.segIdleText),
                            style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
                    .frame(width: 11, height: 11)
            }
            // HIT REGION FIX (2026-11-20): gesture-before-position — `.position` last, else the segment fills the whole RANKS tile and swallows the other segment's / the stepper's taps.
            .frame(width: r.width, height: r.height)
            .contentShape(Rectangle())
            .onTapGesture { if !selected { self.edit(idx) { $0.fillShape = set } } }
            .accessibilityElement(children: .ignore).accessibilityLabel(ax)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .position(x: r.midX, y: r.midY))
        }
        return AnyView(EuclideousFillV2Tile(label: "RANKS", size: size, radius: 6) {
            shapeSeg(f.climb, glyph: .climb, selected: isClimb, ax: euclideousFillV2ShapeAX(climb: true), set: .climb)
            shapeSeg(f.arch, glyph: .arch, selected: !isClimb, ax: euclideousFillV2ShapeAX(climb: false), set: .arch)
            fillV2StepperCore(.ranks, idx: idx, line: line, accent: accent, minus: f.minus, value: f.value, plus: f.plus)
        })
    }
    /// §4.4 a one-column stepper tile (SWELL / ROLL / CHANCE).
    private func fillV2StepperTile(_ f: EuclideousFillV2Step, idx: Int, line: EuclidLine, accent: Color, size: CGSize) -> AnyView {
        let row = euclideousFillV2SegRow(tileSize: size)
        let s = euclideousFillV2StepperFrames(row: row)
        return AnyView(EuclideousFillV2Tile(label: f.label, size: size, radius: 6) {
            fillV2StepperCore(f, idx: idx, line: line, accent: accent, minus: s.minus, value: s.value, plus: s.plus)
        })
    }
    /// The stepper's three pieces: − / value box / + (tap steps, hold repeats — ONE undo step per hold; double-tap resets; §8.3 adjustable).
    private func fillV2StepperCore(_ f: EuclideousFillV2Step, idx: Int, line: EuclidLine, accent: Color, minus: CGRect, value: CGRect, plus: CGRect) -> AnyView {
        let neutral = euclideousFillV2StepIsNeutral(f, line)
        func step(_ delta: Int, first: Bool) {
            editStep(idx, first) { euclideousFillV2StepSet(f, euclideousFillV2StepValue(f, $0) + delta, &$0) }
        }
        return AnyView(ZStack {
            EuclideousFillV2StepButton(text: "\u{2212}", frame: minus, axLabel: "minus") { first in step(-1, first: first) }
            Text(euclideousFillV2StepText(f, line)).font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                .foregroundColor(Color(hex: neutral ? EuclideousFillV2Look.stepButtonText : EuclideousFillV2Look.segSelectedText))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: value.width, height: value.height)
                .background(RoundedRectangle(cornerRadius: EuclideousFillV2Metrics.segRadius)
                    .fill(neutral ? Color(hex: EuclideousFillV2Look.segIdle) : lane100(accent).opacity(0.3)))
                // HIT REGION FIX (2026-11-20): `.contentShape` + the double-tap MUST precede `.position` — after it, `.position`
                // expands the value box to FILL the whole tile and its hit area swallows the − button's taps (the "range buttons
                // don't work" bug). Gesture-before-position, the same rule the segmented tile and the step buttons already follow.
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { self.edit(idx) { euclideousFillV2StepSet(f, f.defaultValue, &$0) } }   // §4.4 double-tap resets
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(euclideousFillV2StepAX(f, line))
                .accessibilityAdjustableAction { dir in
                    self.edit(idx) { euclideousFillV2StepSet(f, euclideousFillV2StepValue(f, $0) + (dir == .increment ? 1 : -1), &$0) }
                }
                .position(x: value.midX, y: value.midY)
            EuclideousFillV2StepButton(text: "+", frame: plus, axLabel: "plus") { first in step(1, first: first) }
        })
    }

    // MARK: - RATE tile (ferry 2026-11-12, RETIRED by FILL 2026-11-13 — kept compiled, no longer mounted) — the 8-bar speed-override strip
    private func rateTile(_ idx: Int, _ line: EuclidLine, _ accent: Color, halfW: CGFloat, blockH: CGFloat) -> AnyView {
        let L = euclideousRateTileLayout(box: CGSize(width: halfW, height: blockH))
        let active = line.usesRateOverride, freeOn = line.rateFreeResolved, brush = line.rateBrushResolved, bars = line.rateBarsResolved
        let dim: Double = freeOn ? 0.42 : 1.0
        func pos(_ r: CGRect, _ v: AnyView) -> AnyView { AnyView(v.frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)) }
        return AnyView(TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
            let beat: Double? = clock.playing ? lanesMusicalBeat(real: walkTagBeat(at: tl.date)) : nil
            let cur = euclideousRateCurrentBox(hostBeat: beat, beatsPerBar: clock.beatsPerBar)
            let prog = beat.map { euclideousRateBarProgress(hostBeat: $0, beatsPerBar: clock.beatsPerBar) } ?? 0
            let readLabel = euclideousRateReadoutLabel(line: line, currentBox: active ? cur : nil)
            let readColour: Color = (active && cur != nil && bars[cur!] != 0) ? lane100(accent) : Color(hex: 0x8A909A)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Color(hex: active ? 0x22252C : 0x2A2D34))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(active ? lane100(accent) : Color.clear, lineWidth: 1))   // §4.1
                    .frame(width: halfW, height: blockH)
                if L.showHeader {
                    pos(L.chevron, AnyView(Image(systemName: "chevron.forward.2").font(.system(size: 6.5, weight: .bold)).foregroundColor(readColour)))
                    pos(L.label, AnyView(Text("RATE").font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(8 * 0.12).foregroundColor(Color(hex: 0x8A909A)).frame(maxWidth: .infinity, alignment: .leading)))
                    pos(L.readout, AnyView(Text(readLabel).font(.system(size: 8, weight: .heavy, design: .monospaced)).lineLimit(1).foregroundColor(readColour).frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityLabel(euclideousRateReadoutAXLabel(line: line, currentBox: active ? cur : nil))))
                }
                // FREE pill (§4.3) — never dims (§4.7)
                pos(L.freePill, AnyView(ZStack {
                    RoundedRectangle(cornerRadius: 9).fill(freeOn ? Color(hex: 0xF2F4F7) : Color.clear)
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(freeOn ? Color.clear : Color(hex: 0x3A3E47), lineWidth: 1))
                    Text("FREE").font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(8 * 0.12).foregroundColor(freeOn ? Color(hex: 0x121318) : Color(hex: 0x8A909A))
                }.contentShape(Rectangle()).onTapGesture { rateFreeTap(idx) }
                    .accessibilityElement(children: .ignore).accessibilityLabel("Rate free, \(freeOn ? "on" : "off")").accessibilityAddTraits(.isButton)))
                // brush chips (§4.4) — dim under FREE (§4.7)
                ForEach(0..<4, id: \.self) { i in
                    let code = UInt8(i + 1), sel = brush == code
                    pos(L.chips[i], AnyView(ZStack {
                        RoundedRectangle(cornerRadius: 3).fill(sel ? lane100(accent).opacity(0.3) : Color(hex: 0x343841))
                        Text(euclideousRateMultiplierLabel(code: code)).font(.system(size: 8, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.6).foregroundColor(Color(hex: FourfoldSelect.switchInk(sel)))
                    }.opacity(dim).contentShape(Rectangle()).onTapGesture { rateChipTap(idx, code: code) }
                        .accessibilityElement(children: .ignore).accessibilityLabel(euclideousRateChipAXLabel(code: code)).accessibilityAddTraits(sel ? [.isButton, .isSelected] : [.isButton])))
                }
                // the 8 boxes (§4.5/§4.6)
                ForEach(0..<8, id: \.self) { i in
                    let isCur = beat != nil && cur == i
                    pos(L.boxes[i], AnyView(rateBoxView(code: bars[i], n: i, accent: accent, isCurrent: isCur, active: active, progress: prog, dim: dim, size: L.boxes[i].size)
                        .contentShape(Rectangle()).onTapGesture { rateBoxTap(idx, box: i) }
                        .accessibilityElement(children: .ignore).accessibilityLabel(euclideousRateBoxAXLabel(n: i, code: bars[i], current: isCur)).accessibilityAddTraits(.isButton)))
                }
            }
            .frame(width: halfW, height: blockH, alignment: .topLeading)
        })
    }
    /// One box (§4.5): off / set looks, the current-box ring + number + progress line, and the active+set+current glow. FREE dims the box but not the current ring/number/progress (§4.7).
    private func rateBoxView(code: UInt8, n: Int, accent: Color, isCurrent: Bool, active: Bool, progress: Double, dim: Double, size: CGSize) -> AnyView {
        let set = code != 0
        let currentSet = isCurrent && set && active
        let fill: Color = currentSet ? lane100(accent) : (set ? lane100(accent).opacity(0.42) : Color(hex: 0x343841))
        let numColour: Color = isCurrent ? Color(hex: 0xF2F4F7) : (set ? Color(hex: 0xF2F4F7).opacity(0.7) : Color(hex: 0x8A909A))
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: 3).fill(fill)
                .shadow(color: currentSet ? lane100(accent).opacity(0.65) : Color.clear, radius: currentSet ? 7 : 0)   // §4.5 glow
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(isCurrent ? Color(hex: 0xF2F4F7) : Color.clear, lineWidth: 1))   // §4.5 current ring
                .opacity(set ? dim : dim)   // §4.7 FREE dim (the box fill dims)
            VStack(spacing: 0) {
                if set { Text(euclideousRateMultiplierLabel(code: code)).font(.system(size: 7.5, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.5).foregroundColor(Color(hex: 0xF2F4F7)).opacity(isCurrent ? 1 : dim).padding(.top, 4.5 - size.height / 2 + 7) }
                Spacer(minLength: 0)
                Text("\(n + 1)").font(.system(size: 6, weight: .heavy)).foregroundColor(numColour).padding(.bottom, 5)   // §3.3 bar number — stays full under FREE
            }.frame(width: size.width, height: size.height)
            if isCurrent {   // §4.6 progress line — full strength under FREE
                let w = max(0, (size.width - 4) * CGFloat(progress))
                HStack { RoundedRectangle(cornerRadius: 0.75).fill(Color(hex: 0xF2F4F7).opacity(0.85)).frame(width: w, height: 1.5); Spacer(minLength: 0) }
                    .frame(width: size.width - 4, height: size.height).offset(y: size.height / 2 - 2 - 0.75)
            }
        })
    }
    /// §6.1 — a box tap sets it to the brush, or clears it if it already holds the brush; FREE turns off in the same step. One undo step.
    private func rateBoxTap(_ idx: Int, box: Int) {
        edit(idx) { l in
            var bars = l.rateBarsResolved; let brush = l.rateBrushResolved
            bars[box] = bars[box] == brush ? 0 : brush
            l.rateBars = bars; l.rateFree = false
        }
    }
    /// §6.2 — a chip sets the brush (and turns FREE off); it never changes a box.
    private func rateChipTap(_ idx: Int, code: UInt8) {
        edit(idx) { l in l.rateBrush = code; l.rateFree = false }
    }
    /// §6.3 — FREE toggles; turning it off with no box set also sets box 8 to the brush. One undo step.
    private func rateFreeTap(_ idx: Int) {
        edit(idx) { l in
            let newFree = !l.rateFreeResolved
            l.rateFree = newFree
            if !newFree, !(l.rateBars?.contains { $0 != 0 } ?? false) { var bars = l.rateBarsResolved; bars[7] = l.rateBrushResolved; l.rateBars = bars }
        }
    }
    private func patternRateHalf(_ idx: Int, _ line: EuclidLine, _ accent: Color, halfW: CGFloat, blockH: CGFloat, gap: CGFloat) -> AnyView {
        let feelColW: CGFloat = 36
        let gridGap: CGFloat = 3   // horizontal gap: across the 3 rate columns, and grid↔feel column
        let gridW = max(1, halfW - gridGap - feelColW)
        let cellW = max(1, (gridW - gridGap * 2) / 3)
        let cellH = max(1, (blockH - gap) / 2)   // vertical gap between the grid's 2 rows is 4pt (`gap`), not gridGap(3)
        let feelBtnH = max(1, (blockH - gridGap * 2) / 3)   // feel buttons stack 3pt apart (gridGap), not `gap`

        let autoRate = euclideousUnsetLaneRate
        let resolved = line.rate ?? autoRate
        let (curDiv, curFeel) = euclideousRateDivisionFeel(resolved)
        let divisionLabels = ["1/1", "1/2", "1/4", "1/8", "1/16", "1/32"]
        let feelLabels = ["Straight", "Dotted", "Triplet"]
        func setRate(division: Int? = nil, feel: Int? = nil) {
            edit(idx) { $0.rate = euclideousRateFromDivisionFeel(division: division ?? curDiv, feel: feel ?? curFeel) }
        }
        // LISTEN REBUILT (2026-10-23): the old FOLLOW-mult rate grid (÷8…×4, reading the partner's rate) is
        // retired along with FOLLOW itself — RHYTHM's own RATE always shows the lane's plain division/feel
        // grid now, borrowing or not (SPEED/DIRECTION for a borrowing lane live on the LISTEN tab, §2.3).
        let rateHalf = HStack(spacing: gridGap) {
            VStack(spacing: gap) {   // 4pt between the 2 rate-grid rows (ferry rule 2), not the 3pt column gap
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: gridGap) {
                        ForEach(0..<3, id: \.self) { col in
                            let d = row * 3 + col
                            let on = d == curDiv
                            Text(divisionLabels[d]).font(.system(size: 12, weight: .heavy, design: .monospaced))
                                .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
                                .frame(width: cellW, height: cellH)
                                .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldSelect.switchFill(on))))
                                .contentShape(Rectangle())
                                .modifier(laneTapMod(idx) { setRate(division: d) })
                                .accessibilityValue(lockSpoken(idx, .rate, ""))
                        }
                    }
                }
            }
            VStack(spacing: gridGap) {
                ForEach(0..<3, id: \.self) { f in
                    let on = f == curFeel
                    feelGlyph(f)
                        .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
                        .frame(width: feelColW, height: feelBtnH)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(on))))
                        .contentShape(Rectangle())
                        .modifier(laneTapMod(idx) { setRate(feel: f) })
                        .accessibilityLabel(feelLabels[f])
                        .accessibilityValue(lockSpoken(idx, .rate, ""))
                }
            }
        }
        .frame(width: halfW, height: blockH)

        return AnyView(rateHalf)
    }
    private func patternOutHalf(_ idx: Int, _ line: EuclidLine, _ accent: Color, halfW: CGFloat, rowH: CGFloat, gap: CGFloat, blockH: CGFloat) -> AnyView {
        return AnyView(VStack(spacing: gap) {
            // RHYTHM POLISH ferry (2026-10-22) §1.4: the direction row (and INV → FLIP HITS) moved up beside OFFSET and TILT; this group is now the two restart tiles, one full-width row each, matching the rate grid's rows.
            restartTilesRow(idx, line, accent, rowH: rowH, fullWidth: halfW)
        }
        .frame(width: halfW, height: blockH))
    }

    // RIFF TAB RETIRED (ferry 2026-10-10 §1.2) — `riffDirGrid`/`riffTabButton`/`euclideousNextOnRest`/
    // `riffDirPopupCard` deleted entire; confirmed by grep to have no remaining callers once `tabContent`'s
    // `.riff` case was removed. Direction/FREE-LOCK/INVERT/ON-REST selection now lives inline in the melody
    // pop-up's own WALK section below. `riffDirShortLabel` (PEND/PING/RAND short labels) was kept for the
    // riff direction row's own word-label buttons; DELETED 2026-10-22 once that row switched to chevron
    // glyphs ("<"/"><"/">") and dropped PENDULUM — confirmed by grep to have no remaining callers.
    /// §3.3's own help-text style (plain English, no jargon, under 60 characters) applied to each WALK
    /// direction — completes "Walk the riff <phrase>."
    private func riffDirHelpPhrase(_ d: RiffDir) -> String {
        switch d {
        case .forward: return "forward each time"
        case .reverse: return "backward each time"
        case .pendulum: return "forward, then back, each end once"
        case .pingpong: return "forward, then back, each end twice"
        case .random: return "to a random step each time"
        case .drunk: return "one step at a time, randomly"
        }
    }

    // MARK: - MELODY TAB (Paul 2026-10-13 ferry, "MELODY tab on the lane cards") — every setting the old
    // anchored pop-up held (note choice, octave, all riff settings) now lives in-card, on its own tab,
    // built from the same `melodyButton`/`melodyStepper` visual language that pop-up already established
    // (both kept — reused by the new tab content below, not superseded). `euclideousMelodyAnchor`/
    // `melodyPointer` (the pop-up's own anchoring geometry + its triangular notch) are retired along with
    // it — a lane card tab needs neither.
    /// §4.1/§4.2 colour hierarchy, followed literally even though it diverges slightly from this page's
    /// own pre-existing `Color.white.opacity(0.06)` unselected-button fill elsewhere (`directionRow`/
    /// `ioSourceRow`) — this section explicitly cites "the colour-hierarchy ferry" as its authority, so
    /// its own exact hex is used as given: selected = LANE-20 fill + 1pt LANE-100 border + white text;
    /// unselected = literal #2A2D34 fill + grey text. 40pt tall (§4.4).
    /// `fontSize`/`cornerRadius` (2026-10-14 ferry): the RIFF tab's own 3 button rows each use a different
    /// size/radius (modes row 11pt/r7, direction row 12pt/r7) — both default to this button's original 10pt/
    /// r6, so every OTHER call site across this page (TOP/TOP2/INV/LOCK/HIT/STEP/SKIP/FILL/TIE elsewhere) is
    /// byte-identical. Text colours moved to the ferry's own exact hex ("ON: text #f2f4f7... OFF: text
    /// #aab0ba") — visually near-identical to the prior `.white`/`.white.opacity(0.55)`, but now the same
    /// literal constant this page already uses everywhere else (e.g. the NOTES VEL bar), not a separate guess.
    /// Returns `AnyView` (LANE LOCK ferry 2026-10-22): its caller's frame then holds 8 bytes per button instead of the whole modifier chain (the page's debug stack — Docs/claude-playbook.md).
    private func melodyButton(_ label: String, on: Bool, accent: Color, height: CGFloat = 40, fontSize: CGFloat = 10, cornerRadius: CGFloat = 6, help: String? = nil, lane: Int? = nil, outline: Bool = false, action: @escaping () -> Void) -> AnyView {
        let base = Text(label).font(.system(size: fontSize, weight: .heavy, design: .monospaced))
            .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
            .lineLimit(1)   // §4.6: nothing under 10pt — truncate, never shrink (no .minimumScaleFactor call at all, SwiftUI's own default already never scales below 1.0)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(RoundedRectangle(cornerRadius: cornerRadius).fill(Color(hex: FourfoldSelect.switchFill(on))))
            .contentShape(Rectangle())
            .modifier(EuclideousLockOutline(on: outline, accent: accent))   // LANE LOCK 5.4
            .accessibilityValue(euclideousLockAppendSnapWords("", outlined: outline))   // 5.6
            .modifier(EuclideousLaneTap(locked: lane.map { lockLocked($0) } ?? false, momentary: lane.map { lockMomentary($0) } ?? false,   // LANE LOCK 6.2 / 6.9: a plain tap unless the lane is locked
                                        onTouch: { if let lane { onLockHeld(lane, $0) } }, action: action))
        if let help { return AnyView(base.euclideousHelp(help)) } else { return AnyView(base) }
    }
    /// One chip (default 69.5×34, `width` overridable — 2026-10-14 ferry widens the RIFF tab's own 4 steppers
    /// to 79.25 each so the row runs full width, which also widens the decorative end-zones 14→18pt per the
    /// ferry's own exact "‹ zone 18 | centre 43.25 | › zone 18" breakdown at that width): ‹/› glyphs in the end
    /// zones (decorative), name(10pt) over value(14pt) centred, 2pt apart. Tapping the LEFT HALF of the whole
    /// chip decreases; the RIGHT HALF increases — not just the glyph zones.
    /// `showLabel: false` (RIFF WALK ferry §8.1, the EVERY stepper): drops the key line, showing only the
    /// value, centred — every other call site keeps its label unchanged (the default is `true`).
    private func melodyStepper(_ label: String, value: Int, range: ClosedRange<Int>, unit: String? = nil, width: CGFloat = 69.5, showLabel: Bool = true, help: String? = nil,
                                             height: CGFloat = 34, valueText shown: String? = nil, lowDisabled: Bool = false, highDisabled: Bool = false, wraps: Bool = false, lane: Int? = nil, outline: Bool = false, keyOverValue: Bool = false, onChange: @escaping (Int) -> Void) -> AnyView {   // AnyView: see melodyButton
        // NOTES TAB ferry (CHANCE): `height`, a text-valued stepper (25% / 50% / 75% / 100%) and a disabled look at either end — every default leaves the other callers exactly as they were.
        let w: CGFloat = width, h: CGFloat = height, arrowZone: CGFloat = 18
        let valueText = Text(shown ?? (unit != nil ? "\(euclideousSigned(value)) \(unit!)" : "\(value)"))
            .font(.system(size: 14, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)   // §4.6: truncate, never shrink — no .minimumScaleFactor
        let lChev = Text("‹").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: lowDisabled ? 0x4A4E57 : 0x8A909A))
        let rChev = Text("›").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: highDisabled ? 0x4A4E57 : 0x8A909A))
        let keyLabel = Text(label).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))   // STYLE PASS 1 §4.1
        let base = ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control))
            if keyOverValue && showLabel {
                // RIFF v3 §4.1 / RIFF v4 §5.1: the key on its OWN full-width line on top (so it never truncates); below it the
                // value is CENTRED and the two chevrons sit at the value's centre ± `arrowZone` (18) — the SAME offset in every
                // stepper, whatever the value's width (a ZStack, so the chevrons don't move with the value's text width).
                VStack(spacing: 2) {
                    keyLabel.lineLimit(1).frame(maxWidth: .infinity)
                    ZStack {
                        valueText
                        lChev.offset(x: -arrowZone)
                        rChev.offset(x: arrowZone)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 2)
            } else {
                HStack(spacing: 0) {
                    lChev.frame(width: arrowZone, height: h)
                    Group {
                        if showLabel { VStack(spacing: 2) { keyLabel; valueText } } else { valueText }
                    }
                    .frame(maxWidth: .infinity)
                    rChev.frame(width: arrowZone, height: h)
                }
            }
        }
        .frame(width: w, height: h)
        .modifier(EuclideousLockOutline(on: outline, accent: lane.map { laneAccents[$0 % laneAccents.count] } ?? Color.clear))   // LANE LOCK 5.4
        .overlay(
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle())
                    .modifier(EuclideousLaneTap(locked: lane.map { lockLocked($0) } ?? false, momentary: lane.map { lockMomentary($0) } ?? false,
                                                onTouch: { if let lane { onLockHeld(lane, $0) } }, action: { onChange(wraps && value <= range.lowerBound ? range.upperBound : max(range.lowerBound, value - 1)) }))
                Color.clear.contentShape(Rectangle())
                    .modifier(EuclideousLaneTap(locked: lane.map { lockLocked($0) } ?? false, momentary: lane.map { lockMomentary($0) } ?? false,
                                                onTouch: { if let lane { onLockHeld(lane, $0) } }, action: { onChange(wraps && value >= range.upperBound ? range.lowerBound : min(range.upperBound, value + 1)) }))
            }
        )
        if let help { return AnyView(base.euclideousHelp(help)) } else { return AnyView(base) }
    }
    // melodyModeSection/melodyNoteSection/melodyWalkSection/melodyPlacementSection/melodyPopupCard
    // REMOVED (Paul 2026-10-13 ferry, "MELODY tab on the lane cards") — superseded by the new
    // MELODY tab content below (`melodyNotesRow`/`melodyOctaveRow`/`melodyRiffBlock` and its own
    // sub-rows), which reuses `melodyButton`/`melodyStepper` above verbatim rather than re-deriving the
    // same visual language a second time. CORRECTION (2026-10-13 adversarial review): `melodySectionTitle`/
    // `melodyNoteSelLabel` are NOT actually reused below — that was a false claim left over from an
    // earlier draft. The new Notes row shows bare rank numbers (N1...N8) plus TOP/TOP2 on the Octave row;
    // the old pop-up's full ALL/LOW/BOTTOM2/CYCLE pick set (and their descriptive names) has no reachable
    // UI slot in the new tab at all — a real scope narrowing versus the old pop-up, disclosed here rather
    // than silently absorbed, and flagged for Paul's own call once the literal MELODY-tab spec (promised,
    // not yet received) confirms whether that's intentional. `melodySectionTitle`/`melodyNoteSelLabel`
    // are left in place, unused, rather than deleted — likely needed again if that spec restores them.

    // MARK: - MELODY TAB CONTENT (Paul 2026-10-13, TWO ferries same day) — Notes row (8 equal buttons) ·
    /// VALUES row: four stepper chips, LEN · NUDGE (the old SHIFT, relabelled per an earlier ferry — same
    /// `riffRotate` field, same 0...(LEN-1) range) · STRIDE · TRANS, 3pt gaps (2026-10-13 ferry §5). Per ferry
    /// §6, none of these turn the riff on or off. FIX 3 (2026-10-14 ferry): was a narrower, centred row (4×
    /// 69.5pt chips inside a wider tab) — now spans the tab's own full width, each chip sized from it
    /// (`(fullWidth − 3 inter-chip 3pt gaps) / 4` — at the 326pt reference this is exactly 79.25, matching
    /// the ferry's own literal table).
    private func melodyValuesRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, stepperWidth: CGFloat? = nil) -> some View {
        let cols = riffPoly ? EuclideousPolyMetrics.columns : 8          // POLY RIFF: the grid's width — LEN runs 1…16 and SHIFT wraps at 16 in POLY
        let n = riffPoly ? line.riffLengthResolved(columns: cols) : line.riffLengthResolved
        let shift = riffPoly ? line.riffRotateResolved(columns: cols) : line.riffRotateResolved
        let w = stepperWidth ?? max(1, (fullWidth - 3 * sp4) / 4)
        return HStack(spacing: sp4) {
            melodyStepper("LEN", value: n, range: 1...cols, width: w, help: "How many riff columns, from SHIFT, the walk loops over", lane: idx, outline: lockOn(idx, .length)) { v in
                edit(idx) { euclideousSetRiffLength(&$0, v) }   // RIFF WINDOW ferry: the ONE LEN setter — independent of SHIFT now, nothing to pin
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Length").accessibilityValue(lockSpoken(idx, .length, "\(n)"))
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: edit(idx) { euclideousSetRiffLength(&$0, min(cols, n + 1)) }
                case .decrement: edit(idx) { euclideousSetRiffLength(&$0, max(1, n - 1)) }
                @unknown default: break
                }
            }
            // RIFF WINDOW ferry (2026-10-21): SHIFT picks which riff column (1...8) the window starts at,
            // wrapping past column 8 back to column 1 — independent of LENGTH (LEN 4 SHIFT 4 reads columns
            // 5,6,7,8). `wraps: true` makes the ‹/› taps cycle 7→0 and 0→7 to match.
            melodyStepper("SHIFT", value: shift, range: 0...(cols - 1), width: w, help: "Which riff column the walk starts reading from, wrapping at \(cols)", wraps: true, lane: idx, outline: lockOn(idx, .shift)) { v in
                edit(idx) { euclideousSetRiffShift(&$0, v, columns: cols) }   // RIFF WINDOW ferry: the ONE SHIFT setter — wraps at the grid's width, nothing to do with LEN
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Shift").accessibilityHint("Which riff column the walk starts reading from, wrapping at \(cols)")
            .accessibilityValue(lockSpoken(idx, .shift, "\(shift)"))
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: edit(idx) { euclideousSetRiffShift(&$0, (shift + 1) % cols, columns: cols) }
                case .decrement: edit(idx) { euclideousSetRiffShift(&$0, (shift + cols - 1) % cols, columns: cols) }
                @unknown default: break
                }
            }
            melodyStepper("STRIDE", value: line.riffStrideResolved, range: 1...7, width: w, help: "How many riff steps to move per note", lane: idx, outline: lockOn(idx, .stride)) { v in
                edit(idx) { $0.riffStride = v }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Stride").accessibilityValue(lockSpoken(idx, .stride, "\(line.riffStrideResolved)"))
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: edit(idx) { $0.riffStride = min(7, line.riffStrideResolved + 1) }
                case .decrement: edit(idx) { $0.riffStride = max(1, line.riffStrideResolved - 1) }
                @unknown default: break
                }
            }
            melodyStepper("TRANS", value: line.melodyTransposeResolved, range: -7...7, width: w, help: "Shift every riff note up or down the pool", lane: idx, outline: lockOn(idx, .transpose)) { v in
                edit(idx) { $0.melodyTranspose = v }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Transpose").accessibilityValue(lockSpoken(idx, .transpose, euclideousSigned(line.melodyTransposeResolved)))
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: edit(idx) { $0.melodyTranspose = min(7, line.melodyTransposeResolved + 1) }
                case .decrement: edit(idx) { $0.melodyTranspose = max(-7, line.melodyTransposeResolved - 1) }
                @unknown default: break
                }
            }
        }
    }
    /// RIFF OUTPUT + OCTAVE row (2026-10-29): replaces the RIFF tab's ON REST row at the bottom of the lane box,
    /// below the LEN/SHIFT/STRIDE/TRANS values. The four output toggles (left, 55 % of the width) edit the RIFF
    /// part's own `riffOutMask`, the octave control (right) its own `riffOctave` — the exact `part*` cores the
    /// NOTES tab uses, so the two tabs' output/octave controls are identical but for the field they touch.
    private func riffOutputOctaveRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat) -> some View {
        let gap = sp4
        let outW = max(1, (fullWidth - gap) * 0.55)
        return HStack(spacing: gap) {
            partOutputToggles(idx, accent: accent, mask: line.riffOutMaskResolved(lane: idx), label: "Riff output") { l, o in
                let own = UInt8(1) << UInt8(max(0, min(3, idx)))
                let m = euclideousJackToggle(mask: l.riffOutMaskResolved(lane: idx), output: o)
                l.riffOutMask = m == own ? nil : m
            }
            .frame(width: outW)
            partOctaveBoxes(idx, oct: line.riffOctaveResolved, label: "Riff octave", keySize: 10, keyTracking: 0, keyLabelW: 20, keyGap: 4) { l, n in   // §5.4 the OCT key matches LEN's (10 pt, no tracking)
                l.riffOctave = n == 0 ? nil : n
            }
            .frame(width: max(1, fullWidth - outW - gap))
        }
    }
    // MARK: - RIFF TAB (Paul's third same-day ferry, "split MELODY into RIFF and NOTES tabs"; corrected by a
    // same-week follow-up ferry, "FERRY — RIFF tab fixes", 2026-10-14) — every riff setting + a mini-grid
    // thumbnail that doubles as the riff's own on/off switch + the riff's own octave (independent of the
    // notes layer's — the ferry's explicit reversal: "each layer now has its own octave"). Total content
    // height: 90 (card + OCT trough + direction) + 8 + 48 (modes, 3 groups) + 8 + 48 (values, full width) =
    // 202, matching this page's own established fixed-326×202-tab-content convention exactly.
    //
    // SUPERSEDED LAYOUT, corrected by the follow-up ferry: the first build folded DIRECTION into the modes
    // row as a 4th group (a reasoned default at the time, since no literal ferry text had survived into that
    // implementation pass) — the follow-up ferry's own exact coordinate table puts DIRECTION on `riffTopRow`'s
    // own right-hand column instead, stacked below the OCT trough, with the modes row narrowed back to 3
    // groups at FULL label width. Every width below is now the follow-up ferry's own literal number, verified
    // algebraically (not transcribed blind) before being trusted — see each function's own doc comment.

    /// The riff card's own mini-grid — a STATIC thumbnail of the shared riff pattern (8 steps × 8 ranks),
    /// reusing the main riff grid's own 7×7-cell/1pt-gap idiom at a much smaller scale, but answering a
    /// genuinely different per-cell question: "what rank does THIS step show" (`euclideousRiffStepRanks`,
    /// mask-oblivious — a static per-step property, not a live mask roll), not "which lane's marker sits
    /// here." No per-cell drag/accessibility of its own — the card around it carries one combined label.
    /// A step past this lane's own LEN window is dimmed (it's still part of the SHARED pattern, just not
    /// currently walked by THIS lane); the live step (`riffPositions[idx]`, the SAME raw value the big riff
    /// grid's own walk-arrow reads via `updateRiffMarkers`'s `col = riffPositions[i]` — verified identical,
    /// no transform in either path) gets a highlight, shown regardless of hit/rest, so the thumbnail always
    /// shows "where we are," not just "what the pattern looks like."
    ///
    /// FIX 1 (2026-10-14 ferry, "FERRY — RIFF tab fixes"): rebuilt entire. Was see-through note cells (an
    /// "outside LEN window" treatment that read as near-identical to empty), empty cells lighter than the
    /// card, and the current step drawn as a 1pt white STROKE ring over the whole column of ranks (not just
    /// the lit cell) — all three are what the ferry's own bug report describes. Now: every cell is a plain
    /// filled square, no strokes/outlines/cut-outs/masks/column-highlight anywhere; "current step" is shown
    /// purely by giving JUST that one lit cell its own distinct fill colour, never a column-wide mark. Also
    /// drops the prior session's own "fold an out-of-range transposed rank back into 1...8" judgment call —
    /// the ferry states literally "if r is outside 1–8, that column shows no lit cell," which this rewrite
    /// now follows instead (a rest is already 0 by construction, so "no lit cell" already covers both cases
    /// uniformly with the same `1...8` bounds check, no separate rest-vs-out-of-range branching needed).
    /// The riff's dot grid as data — the ONE function the RIFF tab's thumbnail (`riffMiniGrid`) and MIX v2's part toggle both read.
    private func riffGlyph(_ idx: Int, _ line: EuclidLine) -> EuclideousRiffGlyph {
        let poly = riffPoly                                                    // POLY RIFF: sixteen narrow columns, a note drawn across the columns it covers
        let n = poly ? EuclideousPolyMetrics.columns : 8
        let stepRanks = euclideousRiffStepRanks(ranks: effectiveGridRanks, invert: line.riffInvertResolved, transpose: line.melodyTransposeResolved)
        let len = poly ? line.riffLengthResolved(columns: n) : line.riffLengthResolved
        let curStep = (idx < riffPositions.count && euclideousLaneIsRunning(transportPlaying: clock.playing, line: line)) ? riffPositions[idx] : -1   // the live step only while the lane runs (as the WALK strip does)
        let neverPlay = riffReadout(idx)?.neverPlay ?? []   // RIFF WALK ferry §2.1/§7.6
        let window = euclideousRiffWindowColumns(length: len, shift: poly ? line.riffRotateResolved(columns: n) : line.riffRotateResolved, columns: n)   // RIFF WINDOW ferry (2026-10-21): the window wraps at the grid's width
        let pr = polyRiff
        return euclideousRiffGlyph(columns: n, poly: poly, stepRanks: stepRanks, polyCovers: { col, rank in pr.note(covering: col, rank: rank) != nil },
                                   invert: line.riffInvertResolved, transpose: line.melodyTransposeResolved, window: Set(window), neverPlay: Set(neverPlay), current: curStep)
    }
    /// RIFF v2 §2.2/§2.3: the toggle's 8×8 mini-grid — `gap` apart, MONO cells `monoRadius` rounded. `size` (the square side) comes from the layout (53 at the reference, shrunk when Row A is short); the cells fill it. Reads the shared `riffGlyph` (MIX v2's part toggle reads it too).
    private func riffMiniGrid(_ idx: Int, _ line: EuclidLine, _ accent: Color, size: CGFloat, gap: CGFloat = 1.4, monoRadius: CGFloat = 1) -> some View {
        let glyph = riffGlyph(idx, line)
        let poly = riffPoly
        let n = glyph.columns
        let isRiff = line.riffOnResolved
        let cellW = max(1, (size - CGFloat(n - 1) * gap) / CGFloat(n)), cellH = max(1, (size - 7 * gap) / 8)   // n cells + (n − 1) gaps across, 8 rows + 7 gaps down
        return VStack(spacing: gap) {
            ForEach((1...8).reversed(), id: \.self) { rank in
                HStack(spacing: gap) {
                    ForEach(0..<n, id: \.self) { col in
                        RoundedRectangle(cornerRadius: poly ? 0.75 : monoRadius)
                            .fill(riffMiniGridFill(isRiff: isRiff, isHit: glyph.isHit(col: col, rank: rank), isCur: col == glyph.current, accent: accent))
                            .frame(width: cellW, height: cellH)
                            .opacity(glyph.opacity(col: col))
                    }
                }
            }
        }
        .frame(width: size, height: size)
    }
    /// RIFF v4 §2.2–§2.4: the tile's cell colours come from the pure `euclideousRiffTileCellColour` (ON: note #B4BAC4,
    /// empty #30343C; OFF: note #3E424A, empty #2A2D33), and the PLAYING cell (the column now sounding) draws in lane100.
    /// The tile no longer uses the selected look (§2.7). A past-LEN / never-played column's own 32% dim is ONE uniform
    /// opacity layer the caller applies on top (lit or empty alike), so this function never bakes its own reduction in.
    private func riffMiniGridFill(isRiff: Bool, isHit: Bool, isCur: Bool, accent: Color) -> Color {
        if let hex = euclideousRiffTileCellColour(isRiff: isRiff, isHit: isHit, isCur: isCur) { return Color(hex: hex) }
        return accent   // §2.4 the playing cell
    }
    /// The riff card itself — a 90×82 thumbnail (RIFF WALK ferry §2.1, 8pt shorter than before: OCT's row
    /// is gone) that ALSO serves as this lane's on/off switch for the whole riff layer (ferry §2: "the whole
    /// card toggles the riff on and off; turning it on restores the remembered direction" — `riffDir` is
    /// already persisted independent of `riffOn`, so nothing extra is needed to "remember" it). The card
    /// itself never dims regardless of riff state — its own colour already shows on/off. Geometry per §2.1:
    /// an 11pt label line 8pt below the card's top, the 55.3×55.3 grid (8 cells of 5.6pt, 1.5pt apart)
    /// starting 23pt below the card's top — the grid's OWN size is fixed (cell/gap are literal), not scaled
    /// to fill whatever's left; any remaining height at the bottom is empty.
    private func riffCard(_ idx: Int, _ line: EuclidLine, _ accent: Color, layout: EuclideousRiffTabLayout) -> some View {
        let isRiff = line.riffOnResolved
        // RIFF v3 §2.2: a small SQUARE tile — the mini-grid on top (its grid top 4 below Row A's top, so its 8 rows line up with the WALK's, §1.4), "RIFF" in the label line below, centred horizontally. No border (§2.1). The tile never dims on riff-off (§2.5).
        return VStack(spacing: 0) {
            riffMiniGrid(idx, line, accent, size: layout.gridSize).frame(width: layout.gridSize, height: layout.gridSize)
                .padding(.top, layout.gridTop)
            // RIFF SOURCE ferry (§2.2): the label line is "RIFF" · sp3 · a lane tab (the source lane, or this lane when own) · sp3 · a down chevron.
            // The tile TAP now OPENS THE PICKER (§2.5) — riff on/off moved to PLAY RIFF + the header master. Device-owed: the tab's legibility in all four lane colours.
            riffTileLabelLine(idx, line, on: isRiff).frame(height: layout.labelHeight).padding(.top, 2)
            Spacer(minLength: 0)
        }
        .frame(width: layout.tileWidth, height: layout.rowAHeight)
        // RIFF v4 §2.2/§2.3/§2.7: the tile is NOT the selected look any more — its fill is the control tone (#23262D) on AND
        // off; the notes and the label carry the on/off state (§2), so the tile stops being the brightest shape on the card.
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: FourfoldStyle.control)))
        .contentShape(Rectangle())
        .modifier(laneTapMod(idx) { riffSourcePickerLane = (riffSourcePickerLane == idx) ? nil : idx; closeOtherRiffPickerOverlays(except: idx) })   // §2.5/§6.1: open the picker (not a riff toggle)
        .modifier(lockOutlineMod(idx, .riffOn, accent))
        .euclideousHelp("Riff source: which lane's riff position this lane plays. Tap to choose.")
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Riff source")   // §10.1
        .accessibilityValue(euclideousRiffSourceVoiceOver(line.riffSourceLaneResolved(ownLane: idx)))
    }
    /// §2.2: "RIFF" · sp3 · a lane tab (source lane100, or this lane when own; 42 % when riff off) · sp3 · a down chevron. Device-owed look.
    @ViewBuilder private func riffTileLabelLine(_ idx: Int, _ line: EuclidLine, on: Bool) -> some View {
        let src = line.riffSourceLaneResolved(ownLane: idx)
        let tabLane = src ?? idx
        HStack(spacing: EuclideousRiffSourceUI.labelGap) {
            Text("RIFF").font(.system(size: 9, weight: .heavy, design: .monospaced)).kerning(9 * 0.16)
                .foregroundColor(Color(hex: on ? 0xF2F4F7 : 0x959BA6)).lineLimit(1).fixedSize()
            Text("\(tabLane + 1)").font(.system(size: EuclideousRiffSourceUI.tileTabFont, weight: .heavy, design: .monospaced))
                .foregroundColor(Color(hex: 0x0D0F14))
                .frame(width: EuclideousRiffSourceUI.tileTabW, height: EuclideousRiffSourceUI.tileTabH)
                .background(RoundedRectangle(cornerRadius: EuclideousRiffSourceUI.tileTabRadius).fill(lane100(laneAccents[tabLane % laneAccents.count])))
                .opacity(on ? 1 : 0.42)
            riffSourceChevron
        }.fixedSize()
    }
    /// §6: the four-row lane picker. Row = lane tab + a contour of that lane's walk; the current choice lit; a row that would loop
    /// (`canRead` false) is dashed + "FOLLOWS YOU" and unpickable; a pickable tap sets the source (one undo step) and closes; a tap on
    /// the lit row, or outside, closes with no change. Device-owed: every look, the contour's legibility, the row hit size.
    private func riffSourcePicker(_ idx: Int, width: CGFloat, height: CGFloat) -> AnyView {
        let sources: [Int?] = (0..<4).map { li in li < lines.count ? lines[li].riffSourceLaneResolved(ownLane: li) : nil }
        let current = idx < lines.count ? lines[idx].riffSourceLaneResolved(ownLane: idx) : nil   // nil = own
        return AnyView(
            GeometryReader { geo in
                let lay = euclideousRiffPickerRows(size: geo.size)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10).fill(Color(hex: FourfoldStyle.card))   // §6.1: the card's own colour so nothing shows through
                    ForEach(0..<4, id: \.self) { lane in
                        riffSourcePickerRow(idx: idx, lane: lane, rect: lay.rows[lane],
                                            isCurrent: (current ?? idx) == lane,
                                            canPick: euclideousCanRiffRead(lane: idx, candidate: lane, sources: sources) || lane == idx)
                    }
                }
            }
            .frame(width: width - 2 * EuclideousRiffSourceUI.pickerInsetX, height: height)
            .padding(.horizontal, EuclideousRiffSourceUI.pickerInsetX)
        )
    }
    private func riffSourcePickerRow(idx: Int, lane: Int, rect: CGRect, isCurrent: Bool, canPick: Bool) -> some View {
        let dc = lane100(laneAccents[lane % laneAccents.count])
        let line = lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all)
        // §6.6: a lane's own row shows its OWN kept walk even while it is a reader; a reader row shows its root's walk — both via the lane's own riff values (own) or its root's.
        let rootLane = (lane == idx) ? lane : euclideousRiffRootChain(lane: lane, sources: (0..<4).map { li in li < lines.count ? lines[li].riffSourceLaneResolved(ownLane: li) : nil }).last ?? lane
        let walkLine = rootLane < lines.count ? lines[rootLane] : line
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: EuclideousRiffSourceUI.rowRadius)
                .fill(isCurrent ? dc.opacity(EuclideousRiffSourceUI.litFill) : Color(hex: EuclideousRiffSourceUI.rowFill))
            if isCurrent { RoundedRectangle(cornerRadius: EuclideousRiffSourceUI.rowRadius).strokeBorder(dc, lineWidth: 1.5) }   // §6.5
            if !canPick { RoundedRectangle(cornerRadius: EuclideousRiffSourceUI.rowRadius).strokeBorder(Color(hex: 0x3A3E47), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }   // §6.7
            HStack(spacing: EuclideousRiffSourceUI.rowSidePad) {
                Text("\(lane + 1)").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: canPick ? 0x0D0F14 : 0xB4BAC4))
                    .frame(width: 16, height: 14).background(RoundedRectangle(cornerRadius: 3).fill(canPick ? dc : Color(hex: 0x3A3E47)))   // §6.3 / §6.7 tab
                riffPickerContour(walkLine, accent: dc).opacity(canPick ? 1 : EuclideousRiffSourceUI.unpickableContour)
                Spacer(minLength: 0)
                if !canPick { Text("FOLLOWS YOU").font(.system(size: 8, weight: .heavy, design: .monospaced)).kerning(8 * 0.08).foregroundColor(Color(hex: 0x8A909A)) }   // §6.7
            }.padding(.horizontal, EuclideousRiffSourceUI.rowSidePad)
        }
        .frame(width: rect.width, height: rect.height)
        .contentShape(Rectangle())   // the tap MUST precede .position/.offset (the house gesture rule) — here it is applied directly on the frame
        .onTapGesture {
            guard canPick else { return }                                   // §6.7: an unpickable row does nothing
            if !isCurrent { onSetRiffSource(idx, lane == idx ? nil : lane) }  // §6.8: the lane's own row sets own (nil); one undo step. A tap on the lit row is a no-op.
            withAnimation(.easeInOut(duration: 0.12)) { riffSourcePickerLane = nil }
        }
        .position(x: rect.midX, y: rect.midY)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lane \(lane + 1)")                             // §10.2
        .accessibilityValue(canPick ? "" : "follows you")
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
    }
    /// §6.4: a compact contour of the lane's walk — a cell per walk entry at its drawn rank (8 rank rows, rank 8 top). Device-owed; a
    /// simplified read of the lane's own riff values (refined with the grid-label walk in the display step). A rest draws nothing.
    private func riffPickerContour(_ line: EuclidLine, accent: Color) -> some View {
        let len = line.riffLengthResolved
        let P = min(16, max(1, euclideousFXWalkPeriod(dir: line.euclideousRiffDirResolved, length: len, stride: line.riffStrideResolved)))
        let ranks = euclideousRiffStepRanks(ranks: effectiveGridRanks, invert: line.riffInvertResolved, transpose: line.melodyTransposeResolved)
        return Canvas { ctx, size in
            let cw = euclideousRiffPickerContourColumnWidth(contourWidth: size.width, entries: P)
            let g = EuclideousRiffSourceUI.contourGap, ch = EuclideousRiffSourceUI.contourCellH
            for e in 0..<P {
                let col = euclideousRiffColumn(ordinal: Int64(e), every: line.riffAdvanceEveryResolved, direction: line.euclideousRiffDirResolved, length: len, stride: line.riffStrideResolved, shift: line.riffRotateResolved)
                let rank = (col >= 0 && col < ranks.count) ? ranks[col] : 0
                guard rank >= 1 else { continue }   // a rest draws nothing (§6.4)
                let x = CGFloat(e) * (cw + g)
                let y = size.height - CGFloat(rank) * (ch + 0.3)
                ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: cw, height: ch), cornerRadius: 0.75), with: .color(accent))
            }
        }.frame(height: EuclideousRiffSourceUI.contourH)
    }
    private var riffSourceChevron: some View {   // §2.2: a down chevron 6×4, stroke 1, round caps/joins, #959BA6
        Path { p in p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: EuclideousRiffSourceUI.chevronW / 2, y: EuclideousRiffSourceUI.chevronH)); p.addLine(to: CGPoint(x: EuclideousRiffSourceUI.chevronW, y: 0)) }
            .stroke(Color(hex: 0x959BA6), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
            .frame(width: EuclideousRiffSourceUI.chevronW, height: EuclideousRiffSourceUI.chevronH)
    }
    /// RIFF WALK ferry §3 — the WALK strip: display only, not interactive. A header line ("WALK" + the
    /// readout, §7.5) over a row of up to 16 cells, one per walk step 0..<P, each showing the column it
    /// reads (or a rest dash), the current step ringed, EVERY pips under the number when EVERY >= 2, and a
    /// column/step this lane never plays dimmed to 42% (§7.6).
    /// RIFF v3 §3: the WALK as a rank grid parallel to the tile — n columns (n = the walk length, ≤ 16), each 8 cells (rank 8 top)
    /// at the tile's own row-y (§1.4), the lit cell at the entry's drawn rank, its column number below. While playing it shows the
    /// played (lane) / current (white) / upcoming (dim) / skipped (hollow) trail and flashes a tick in the left pad on an early reset (§3.8).
    private func riffWalkStrip(_ idx: Int, _ line: EuclidLine, _ accent: Color, layout: EuclideousRiffTabLayout) -> some View {
        // RIFF SOURCE (Paul 2026-11-22): a reader's walk shows WHAT IT PLAYS — the borrowed column at each of its own hits, the held
        // repeats visualised by colour (first inherited in the source's colour, the sample-and-hold repeats in the native colour). So
        // it draws the reader's OWN hit schedule with the played-column override, NOT the root's walk. An own lane is unchanged.
        let reader = line.riffSourceLaneResolved(ownLane: idx) != nil
        let readerCols = reader ? riffReaderWalkColumns(idx) : []
        let cfg = riffWalkConfig(idx)
        let stepRanks = euclideousRiffStepRanks(ranks: effectiveGridRanks, invert: line.riffInvertResolved, transpose: line.melodyTransposeResolved)
        let len = riffPoly ? line.riffLengthResolved(columns: EuclideousPolyMetrics.columns) : line.riffLengthResolved
        let every = line.riffAdvanceEveryResolved
        let P = reader ? max(1, readerCols.count) : min(16, max(1, euclideousFXWalkPeriod(dir: line.euclideousRiffDirResolved, length: len, stride: line.riffStrideResolved)))   // reader: one entry per played hit (≤16); MONO own: ≤ 16
        let isRiff = line.riffOnResolved
        let ringEligible = clock.playing && line.enabledResolved && isRiff
        let trail = idx < walkTrails.count ? walkTrails[idx] : EuclideousRiffWalkTrail()
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 15, reduceMotion: reduceMotion), paused: !ringEligible)) { tl in
            let liveCur = (ringEligible ? cfg : nil).flatMap { riffWalkCurrentStep($0, beat: walkTagBeat(at: tl.date), P: P) } ?? -1
            let tick = ringEligible && riffWalkTickActive(idx, cfg: cfg, now: tl.date)
            Canvas { ctx, size in
                riffDrawWalk(&ctx, size: size, layout: layout, n: P, cfg: cfg, len: len, stepRanks: stepRanks, accent: accent,
                             isRiff: isRiff, playing: ringEligible, trail: trail, liveCurrent: liveCur,
                             sourceColor: line.riffSourceLaneResolved(ownLane: idx).map { lane100(laneAccents[$0 % laneAccents.count]) },   // the DIRECT source's colour (nil = own)
                             readerColumns: reader ? readerCols : nil)   // a reader: the played sequence (inherited/repeat colouring)
            }
            // RIFF v4 §3.4: the reset tick — a 2 pt lane bar in the 8 pt tile↔walk gap (body x 4+T+3 = the walk's leading edge − 5),
            // the grid's height and y. Drawn as an un-clipped overlay LEFT of the Canvas so no column has to move for it.
            .overlay(alignment: .topLeading) {
                if tick {
                    RoundedRectangle(cornerRadius: 1).fill(lane100(accent))
                        .frame(width: 2, height: layout.gridSize)
                        .offset(x: -5, y: layout.gridTop)
                }
            }
        }
        .frame(width: layout.walkWidth, height: layout.rowAHeight)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.clear))   // STYLE PASS 1 §2.2 (was #131519)
        .opacity(isRiff ? 1.0 : 0.42)   // §1.10: the whole walk dims to 42 % while the riff is off
        .euclideousHelp("The columns this lane's walk reads, in order.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Walk")
        .accessibilityValue(euclideousRiffWalkVoiceOver(n: P, playing: ringEligible, current: trail.current))
        .onChange(of: riffWalkState) { _ in updateWalkTrails() }
    }
    /// §3.8: is the reset tick still showing for lane `idx`? (max(one hit at the lane's rate, 150 ms) since the reset.)
    private func riffWalkTickActive(_ idx: Int, cfg: EuclideousWalkLaneConfig?, now: Date) -> Bool {
        guard idx < walkTickAt.count, let at = walkTickAt[idx] else { return false }
        let hit = (cfg?.sub ?? 0.5) * 60.0 / max(1, clock.tempo)
        return now.timeIntervalSince(at) < max(0.15, hit)
    }
    /// §3: draw the walk rank grid into the strip. Columns from `euclideousRiffWalkGrid`, rows from the shared §1.4 geometry.
    private func riffDrawWalk(_ ctx: inout GraphicsContext, size: CGSize, layout: EuclideousRiffTabLayout, n: Int, cfg: EuclideousWalkLaneConfig?, len: Int,
                              stepRanks: [Int], accent: Color, isRiff: Bool, playing: Bool, trail: EuclideousRiffWalkTrail, liveCurrent: Int, sourceColor: Color? = nil,
                              readerColumns: [(col: Int, isRepeat: Bool)]? = nil) {
        let grid = euclideousRiffWalkGrid(n: n, innerWidth: size.width)
        let cell = layout.gridCell, gap = layout.gridGap, w = grid.columnWidth
        let unlit = Color(hex: euclideousRiffWalkUnlitHex)   // RIFF v4 §3.2: unlit cells nearly the card colour (was #22232A)
        let lane = lane100(accent)
        for i in 0..<n {
            let x = grid.xs[i]
            // RIFF SOURCE (Paul 2026-11-22): on a READER, `readerColumns` is the lane's PLAYED sequence — the borrowed column at each of its
            // own hits, with `isRepeat` for a held repeat. The first of each inherited group draws in the SOURCE's colour, the held repeats
            // in the reader's NATIVE colour — so the strip visualises the sample-and-hold the ear hears. Static (no live trail). An own lane
            // (readerColumns nil) keeps the exact v4 trail path below.
            let col: Int, litColour: Color, numColour: Color, skipped: Bool
            var currentBorder: Color? = nil
            if let rc = readerColumns, i < rc.count {
                col = rc[i].col
                // Paul 2026-11-22: the cells still MOVE with the music — the current played entry (`liveCurrent`) is WHITE with a border
                // (the playhead), the rest keep the inherited(source) / repeat(native) colour rule so the sample-and-hold stays visible.
                let isCurrent = playing && i == liveCurrent
                litColour = isCurrent ? Color(hex: 0xFFFFFF) : (rc[i].isRepeat ? lane : (sourceColor ?? lane))
                numColour = Color(hex: isCurrent ? 0xFFFFFF : 0xF1F2F4); skipped = false
                currentBorder = isCurrent ? (sourceColor ?? lane) : nil
            } else {
                col = euclideousRiffColumn(ordinal: Int64(i), every: 1, direction: cfg?.riffDir ?? .forward, length: len,
                                           stride: cfg?.stride ?? 1, shift: cfg?.rotate ?? 0, seed: cfg?.seed ?? 0, columns: cfg?.columns ?? 8)
                let st: EuclideousRiffWalkEntryState = playing ? trail.state(of: i, liveCurrent: liveCurrent) : .upcoming
                // §3.11: the FIRST entry's lit cell takes the SOURCE's colour, except the sounding (white) look.
                let cellLane = (i == 0 && sourceColor != nil && !(playing && st == .current)) ? sourceColor! : lane
                litColour = riffWalkLitColour(st, isRiff: isRiff, playing: playing, lane: cellLane)
                numColour = riffWalkNumberColour(st, isRiff: isRiff, playing: playing)
                skipped = playing && st == .skipped
                currentBorder = (playing && st == .current) ? (sourceColor ?? lane) : nil   // §3.6 source marker (reader) / lane100 (own)
            }
            let rank = (col >= 0 && col < stepRanks.count) ? stepRanks[col] : 0
            let isRest = col < 0 || rank < 1
            let litRow = isRest ? -1 : min(8, max(1, rank))   // §3.3: the lit cell's rank, clamped 1…8 for placement like the lane-strip chip
            for r in 1...8 {
                let rect = CGRect(x: x, y: layout.gridTop + CGFloat(8 - r) * (cell + gap), width: w, height: cell)
                let p = RoundedRectangle(cornerRadius: 1).path(in: rect)
                if r == litRow {
                    if skipped { ctx.stroke(RoundedRectangle(cornerRadius: 1).path(in: rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(litColour.opacity(0.32)), lineWidth: 1) }   // RIFF v4 §3.3 skipped: a faint 1 pt hollow outline
                    else { ctx.fill(p, with: .color(litColour)) }
                } else {
                    ctx.fill(p, with: .color(unlit))
                }
            }
            // §3.2/§3.5: the column number in the label line (a lane100 / source-colour border box on the current entry)
            let labelRect = CGRect(x: x, y: layout.labelTop, width: w, height: layout.labelHeight)
            if let bc = currentBorder { ctx.stroke(RoundedRectangle(cornerRadius: 3).path(in: labelRect), with: .color(bc), lineWidth: 1) }
            if col >= 0 {   // a reader's rest placeholder (col −1, no source hit yet) draws no number
                let txt = ctx.resolve(Text("\(col + 1)").font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(numColour))
                ctx.draw(txt, at: CGPoint(x: labelRect.midX, y: labelRect.midY))
            }
        }
        // RIFF v4 §3.4: the reset tick no longer lives inside the walk (the pad is gone) — it is drawn as an un-clipped
        // overlay in the tile↔walk gap by `riffWalkStrip` (a Canvas clips to its frame, so it cannot escape left on its own).
    }
    /// §3.4/§3.5: a lit cell's fill by state.
    private func riffWalkLitColour(_ st: EuclideousRiffWalkEntryState, isRiff: Bool, playing: Bool, lane: Color) -> Color {
        guard playing else { return isRiff ? lane : Color(hex: 0xC9CBD1) }   // §3.4 on-stopped all lane100; off (§3.4) #C9CBD1
        switch st {
        case .current:  return Color(hex: 0xFFFFFF)
        case .played:   return lane
        case .upcoming: return lane.opacity(0.38)
        case .skipped:  return .clear   // drawn as a hollow stroke by the caller
        }
    }
    /// §3.4/§3.5 / RIFF v4 §3.3: a column number's colour by state — the pure `euclideousRiffWalkNumberColour`, mapped to Color.
    private func riffWalkNumberColour(_ st: EuclideousRiffWalkEntryState, isRiff: Bool, playing: Bool) -> Color {
        Color(hex: euclideousRiffWalkNumberColour(st, playing: playing))
    }
    /// §3.6/§3.7: fold the 30 Hz walk poll into each lane's trail. A backward jump TO entry 0 from a non-last step is an early reset
    /// (flashes the tick); from the last step, or on a host loop/seek, it is a natural wrap (no tick); a backward move to a mid step
    /// (a fill running the index backward, §3.9) just follows the index. Display-only; no engine change (reads the published walk words).
    private func updateWalkTrails() {
        let beat = walkTagBeat(at: Date())
        let looped = walkPrevBeat >= 0 && beat < walkPrevBeat - 0.5
        walkPrevBeat = beat
        for idx in 0..<min(4, lines.count) {
            let line = lines[idx]
            // RIFF SOURCE (Paul 2026-11-22): a reader's walk strip is a STATIC played-sequence picture (no live trail), so the trail is only driven for own lanes — the reader branch of the strip ignores it.
            guard clock.playing, line.enabledResolved, line.riffOnResolved, line.riffSourceLaneResolved(ownLane: idx) == nil, let cfg = riffWalkConfig(idx) else { walkPrevStep[idx] = -1; continue }
            let len = riffPoly ? line.riffLengthResolved(columns: EuclideousPolyMetrics.columns) : line.riffLengthResolved
            let P = min(16, max(1, euclideousFXWalkPeriod(dir: line.euclideousRiffDirResolved, length: len, stride: line.riffStrideResolved)))
            guard let cur = riffWalkCurrentStep(cfg, beat: beat, P: P) else { continue }
            let prev = walkPrevStep[idx]
            // RIFF v4 §6: the decision is the pure `euclideousRiffWalkStepTrail` (extracted so it is unit-testable — §3.6/§3.7/§3.9).
            let (newTrail, tick) = euclideousRiffWalkStepTrail(walkTrails[idx], prev: prev, cur: cur, P: P, looped: looped)
            walkTrails[idx] = newTrail
            if tick { walkTickAt[idx] = Date() }
            walkPrevStep[idx] = cur
        }
    }
    /// §3.4: the current walk step = floor(o ÷ EVERY) mod P — ADV HIT reads the latest hit at or before
    /// `beat` (nil until the lane's first hit since the melody origin); ADV STEP reads the step playing now.
    private func riffWalkCurrentStep(_ cfg: EuclideousWalkLaneConfig, beat: Double, P: Int) -> Int? {
        guard cfg.sub > 0, P > 0 else { return nil }
        let advOrd: Int64
        if cfg.advanceStep {
            let tick = Int64((beat / cfg.sub).rounded(.down))
            advOrd = euclideousWalkTick(cfg, tick: tick).advOrd
        } else {
            let scan = euclideousWalkScanHits(cfg, beat: beat, back: 2, ahead: 0)
            guard let t = scan.prev.first else { return nil }
            advOrd = euclideousWalkTick(cfg, tick: t).advOrd
        }
        let w = euclideousRiffWalkStep(ordinal: advOrd, every: cfg.every)
        return Int(((w % Int64(P)) + Int64(P)) % Int64(P))
    }
    /// §3.2's readout text, the amber "N NEVER PLAY" part split out into its own colour.
    private func euclideousWalkReadoutText(_ text: String) -> some View {
        let parts = text.components(separatedBy: " · ")
        return HStack(spacing: 0) {
            Text(parts[0]).foregroundColor(Color(hex: 0x8A909A)).kerning(0.32)   // per Text: `View.kerning` on the stack is iOS 16, `Text.kerning` is iOS 13
            if parts.count > 1 { Text(" · " + parts[1]).foregroundColor(Color(hex: 0xFFB454)).kerning(0.32) }
        }
        .font(.system(size: 8, weight: .heavy, design: .monospaced)).lineLimit(1)
    }
    /// §9.2's VoiceOver value text for the WALK strip.
    private func euclideousWalkVoiceOverValue(cfg: EuclideousWalkLaneConfig?, len: Int, every: Int, P: Int, stepRanks: [Int], readoutText: String) -> String {
        guard let cfg else { return "No hits to play." }
        if readoutText == "CYCLE TOO LONG TO COUNT" { return "The cycle is too long to count." }
        if readoutText == "NO HITS TO PLAY" { return "No hits to play." }
        var cols: [String] = []
        for i in 0..<P {
            let col = euclideousRiffColumn(ordinal: Int64(i), every: 1, direction: cfg.riffDir, length: len, stride: cfg.stride, shift: cfg.rotate, seed: cfg.seed, columns: cfg.columns)
            let rank = col < stepRanks.count ? stepRanks[col] : 0
            cols.append(rank < 1 ? "rest" : "\(col + 1)")
        }
        // readoutText (post-2026-10-22: no more "LINES UP EVERY n PASSES") is now either empty or
        // " · n NEVER PLAY" — strip the separator rather than reusing the old capitalize-and-replace,
        // which left an awkward bare "." where "LINES UP EVERY..." used to be.
        let never = readoutText.replacingOccurrences(of: "·", with: "").trimmingCharacters(in: .whitespaces)
        var s = cols.joined(separator: ", ") + ", then round again."
        if !never.isEmpty { s += " " + never.capitalized + "." }
        if every >= 2 { s += ", each for \(every) \(every == 1 ? "hit" : "hits")" }
        return s
    }
    /// RIFF v2 §1.4 Row A — the riff toggle (left, L = 124) + the WALK strip (right, from x136, the full row height). The toggle never dims; the WALK strip folds the riff-off dim into its own per-cell opacity (§3.3: "the dims don't multiply").
    private func riffRowA(_ idx: Int, _ line: EuclidLine, _ accent: Color, layout: EuclideousRiffTabLayout) -> some View {
        HStack(spacing: 0) {
            riffCard(idx, line, accent, layout: layout)
            Spacer().frame(width: 8)
            riffWalkStrip(idx, line, accent, layout: layout)
        }
        .padding(.horizontal, layout.contentInset)
        .frame(height: layout.rowAHeight)
    }
    /// RIFF v2 §4.1: a band's frame — the WALK strip's fill + 1 pt border, radius 10, 4 pt inner padding; not interactive. §1.10: the whole band (frame + contents) dims to 42 % while the riff is off.
    private func riffBandFrame<Content: View>(dim: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        // STYLE PASS 1 §2.2: the grouped-panel look draws NO fill and NO border (was #131519 + 1 pt #262930, r10) — the
        // frame, inset and radius stay as layout only, so nothing inside moves; the §2.7 dim is unchanged.
        content()
            .padding(4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(dim ? 0.42 : 1.0)
    }
    /// RIFF v2 §3: which of the three direction arrows this button draws (the icon follows the GLYPH it replaced, not the `RiffDir` name — the middle `><` button is PING/`.pingpong`).
    enum RiffDirectionKind { case backward, pingpong, forward }
    func riffDirectionName(_ k: RiffDirectionKind) -> String { switch k { case .backward: return "Backward"; case .pingpong: return "Ping-pong"; case .forward: return "Forward" } }
    /// §3.2: a stroked arrow, authored in a 30 × 22 box, scaled to fit its frame (20 × 14.67), 1.75 wide, round caps/joins, no fill.
    struct RiffDirectionIcon: Shape {
        let kind: RiffDirectionKind
        func path(in rect: CGRect) -> Path {
            var p = Path()
            switch kind {
            case .backward:   // M26 11 H5 ; M11 4 L4 11 L11 18
                p.move(to: CGPoint(x: 26, y: 11)); p.addLine(to: CGPoint(x: 5, y: 11))
                p.move(to: CGPoint(x: 11, y: 4)); p.addLine(to: CGPoint(x: 4, y: 11)); p.addLine(to: CGPoint(x: 11, y: 18))
            case .pingpong:   // M4 6 H25 ; M20 1.5 L25 6 L20 10.5 ; M26 16 H5 ; M10 11.5 L5 16 L10 20.5
                p.move(to: CGPoint(x: 4, y: 6)); p.addLine(to: CGPoint(x: 25, y: 6))
                p.move(to: CGPoint(x: 20, y: 1.5)); p.addLine(to: CGPoint(x: 25, y: 6)); p.addLine(to: CGPoint(x: 20, y: 10.5))
                p.move(to: CGPoint(x: 26, y: 16)); p.addLine(to: CGPoint(x: 5, y: 16))
                p.move(to: CGPoint(x: 10, y: 11.5)); p.addLine(to: CGPoint(x: 5, y: 16)); p.addLine(to: CGPoint(x: 10, y: 20.5))
            case .forward:    // M4 11 H25 ; M19 4 L26 11 L19 18
                p.move(to: CGPoint(x: 4, y: 11)); p.addLine(to: CGPoint(x: 25, y: 11))
                p.move(to: CGPoint(x: 19, y: 4)); p.addLine(to: CGPoint(x: 26, y: 11)); p.addLine(to: CGPoint(x: 19, y: 18))
            }
            return p.applying(CGAffineTransform(scaleX: rect.width / 30, y: rect.height / 22)).applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        }
    }
    /// RIFF v4 §4: the three directions as ONE segmented control — a control-tone container (r10, 3 pt inset), three equal
    /// segments (≈32.67 wide) 2 apart, order backward · ping-pong · forward (like HIT | STEP). Selected = the #DFE3EA pill + ink icon.
    private func riffDirectionControl(_ idx: Int, _ line: EuclidLine, _ accent: Color) -> some View {
        HStack(spacing: 2) {   // §4.1 segments 2 apart
            riffDirectionSegment(idx, line, accent, kind: .backward, dir: .reverse)
            riffDirectionSegment(idx, line, accent, kind: .pingpong, dir: .pingpong)
            riffDirectionSegment(idx, line, accent, kind: .forward, dir: .forward)
        }
        .padding(3)   // §4.1 the 3 pt inset
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: FourfoldStyle.control)))
    }
    /// §4.2: one direction segment — the arrow icon on the selected look (ink on #DFE3EA, else #B4BAC4 on clear), with the lane-lock
    /// tap behaviour unchanged (tapping the lit one turns the riff off; another sets `riffDir`). Same actions/undo/accessibility as before.
    private func riffDirectionSegment(_ idx: Int, _ line: EuclidLine, _ accent: Color, kind: RiffDirectionKind, dir: RiffDir) -> some View {
        let lit = line.euclideousRiffDirResolved == dir
        return RiffDirectionIcon(kind: kind)
            // §4.2 / §4.4: route the icon ink through the selected-look funnel — switchInk(true) = ink #0D0F14 on the #DFE3EA pill, switchInk(false) = #B4BAC4.
            .stroke(Color(hex: FourfoldSelect.switchInk(lit)), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            .frame(width: 20, height: 14.67)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(lit ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))   // §4.2 selected pill r8, else no fill
            .contentShape(Rectangle())
            .modifier(EuclideousLockOutline(on: lit && lockOn(idx, .riffDirection), accent: accent))
            .modifier(EuclideousLaneTap(locked: lockLocked(idx), momentary: lockMomentary(idx), onTouch: { onLockHeld(idx, $0) },
                                        action: { edit(idx) { l in if l.riffOnResolved && l.euclideousRiffDirResolved == dir { l.riffOn = false } else { l.riffOn = true; l.riffDir = dir } } }))
            .euclideousHelp("How the riff walks. Tap the lit one to turn the riff off.")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(riffDirectionName(kind) + (lit && line.riffOnResolved ? ". Tap again to turn the riff off." : ""))
            .accessibilityValue(euclideousLockAppendSnapWords("", outlined: lit && lockOn(idx, .riffDirection)))
            .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
    }
    /// RIFF v2 §1.5 MOVE band: the three direction icon buttons (over the toggle's width), then ADVANCE EVERY (its own key line now — the old "ADVANCE"/"EVERY" label column is gone), HIT | STEP (one segmented control) and STRIDE. Framed (§4.1); the whole band dims while the riff is off (§1.10).
    private func riffMoveBand(_ idx: Int, _ line: EuclidLine, _ accent: Color, layout: EuclideousRiffTabLayout, borrowedRoot: EuclidLine? = nil) -> some View {
        let isRiff = line.riffOnResolved
        // RIFF SOURCE §4: on a reader, direction / ADVANCE EVERY / STRIDE show the ROOT's values, dimmed 42 %, no touch. ALL of this band is borrowed, so the whole band dims + disables. The reader's own values are untouched in the model (§4.2).
        let reading = borrowedRoot != nil
        let L = borrowedRoot ?? line
        let every = L.riffAdvanceEveryResolved
        return riffBandFrame(dim: !isRiff) {
            HStack(spacing: 0) {
                riffDirectionControl(idx, L, accent)   // §4.1 ONE segmented control in the x4..112 cluster (108 wide)
                    .frame(width: 3 * layout.directionButtonWidth + 2 * 3)
                Spacer().frame(width: 4)   // §1.5 MOVE band gaps 4 (matching NOTES)
                riffAdvanceEveryTile(idx, L, accent, every: every).frame(width: layout.advanceEveryWidth)   // §4.2 EVERY + HIT|STEP under one key
                Spacer().frame(width: 4)
                // §1.5 STRIDE fills the band's full content height (41) — no longer the bare 34 pt floater beside ADVANCE EVERY.
                melodyStepper("STRIDE", value: L.riffStrideResolved, range: 1...7, width: layout.strideWidth, help: "How many riff steps to move per note", height: layout.bandHeight - 8, lane: idx, outline: lockOn(idx, .stride), keyOverValue: true) { v in edit(idx) { $0.riffStride = v } }
                    .frame(width: layout.strideWidth)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Stride").accessibilityValue(lockSpoken(idx, .stride, "\(L.riffStrideResolved)"))
                    .accessibilityAdjustableAction { dir in switch dir { case .increment: edit(idx) { $0.riffStride = min(7, line.riffStrideResolved + 1) }; case .decrement: edit(idx) { $0.riffStride = max(1, line.riffStrideResolved - 1) }; @unknown default: break } }
            }
        }
        .opacity(reading ? EuclideousRiffSourceUI.borrowedDim : 1)   // §4.1 dim
        .allowsHitTesting(!reading)                                   // §4.1 no touch (§10.3: not enabled; the per-control labels already read the root's values via L)
    }
    /// RIFF v3 §4.2: ADVANCE EVERY as one tile (steppers' fill, radius 10, 4 pt pad) — the key line "ADVANCE EVERY" full width on top, then the EVERY chevron-value-chevron group (54 wide, no key) + HIT|STEP (its own darker container) filling the rest.
    private func riffAdvanceEveryTile(_ idx: Int, _ line: EuclidLine, _ accent: Color, every: Int) -> some View {
        return VStack(spacing: 2) {
            Text("ADVANCE EVERY").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).lineLimit(1)
                .frame(maxWidth: .infinity).accessibilityHidden(true)
            HStack(spacing: 4) {
                melodyStepper("ADVANCE EVERY", value: every, range: 1...8, width: 54, showLabel: false, lane: idx, outline: lockOn(idx, .advanceEvery)) { v in edit(idx) { $0.riffAdvanceEvery = v } }
                    .frame(width: 54)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Advance every")
                    .accessibilityValue(lockSpoken(idx, .advanceEvery, "\(every) \(line.riffAdvanceStepResolved ? (every == 1 ? "step" : "steps") : (every == 1 ? "hit" : "hits"))"))
                    .accessibilityAdjustableAction { dir in switch dir { case .increment: edit(idx) { $0.riffAdvanceEvery = min(8, every + 1) }; case .decrement: edit(idx) { $0.riffAdvanceEvery = max(1, every - 1) }; @unknown default: break } }
                riffHitStepControl(idx, line, accent, every: every)
            }
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: FourfoldStyle.control)))
        .euclideousHelp("The riff moves once every this many hits (or steps)")
    }
    /// RIFF v2 §4.3: HIT | STEP as one segmented control — a #2A2D34 container (radius 10, 3 pt inset), two segments 3 apart (radius 8). Selected = lane20/lane100; writes `riffAdvanceStep`; labels HIT/STEP at EVERY 1, HITS/STEPS at 2–8.
    private func riffHitStepControl(_ idx: Int, _ line: EuclidLine, _ accent: Color, every: Int) -> some View {
        let step = line.riffAdvanceStepResolved     // false = HIT selected, true = STEP
        let plural = every >= 2
        return HStack(spacing: 3) {
            riffHitStepSegment(idx, label: plural ? "HITS" : "HIT", selected: !step, accent: accent, a11y: "Advance by hits", outline: lockOn(idx, .advanceMode) && !step) { edit(idx) { $0.riffAdvanceStep = false } }
            riffHitStepSegment(idx, label: plural ? "STEPS" : "STEP", selected: step, accent: accent, a11y: "Advance by steps", outline: lockOn(idx, .advanceMode) && step) { edit(idx) { $0.riffAdvanceStep = true } }
        }
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: FourfoldStyle.control)))   // STYLE PASS 1 §2.3: the segment group container takes the control tone (was #1B1C21)
    }
    private func riffHitStepSegment(_ idx: Int, label: String, selected: Bool, accent: Color, a11y: String, outline: Bool, action: @escaping () -> Void) -> some View {
        Text(label).font(.system(size: 11, weight: .heavy, design: .monospaced))
            .foregroundColor(Color(hex: FourfoldSelect.switchInk(selected))).lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))
            .modifier(EuclideousLockOutline(on: outline, accent: accent))
            .contentShape(Rectangle())
            .modifier(EuclideousLaneTap(locked: lockLocked(idx), momentary: lockMomentary(idx), onTouch: { onLockHeld(idx, $0) }, action: action))
            .accessibilityElement(children: .ignore).accessibilityLabel(a11y)
            .accessibilityValue(euclideousLockAppendSnapWords("", outlined: outline))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
    /// RIFF v2 §1.6 NOTES band: LEN · SHIFT · TRANS · FLIP NOTES (STRIDE has moved to the MOVE band). Framed (§4.1); the whole band dims while the riff is off (§1.10).
    private func riffNotesBand(_ idx: Int, _ line: EuclidLine, _ accent: Color, layout: EuclideousRiffTabLayout, borrowedRoot: EuclidLine? = nil) -> some View {
        let isRiff = line.riffOnResolved
        // RIFF SOURCE §4: LEN and SHIFT are borrowed (root's values, dimmed, no touch); TRANS and FLIP NOTES stay the reader's OWN (§4.3) — so this band dims only its first two steppers, not the whole band.
        let reading = borrowedRoot != nil
        let lenL = borrowedRoot ?? line
        let cols = riffPoly ? EuclideousPolyMetrics.columns : 8
        let n = riffPoly ? lenL.riffLengthResolved(columns: cols) : lenL.riffLengthResolved
        let shift = riffPoly ? lenL.riffRotateResolved(columns: cols) : lenL.riffRotateResolved
        let w = layout.notesCellWidth
        return riffBandFrame(dim: !isRiff) {
            HStack(spacing: 4) {
                melodyStepper("LEN", value: n, range: 1...cols, width: w, help: "How many riff columns, from SHIFT, the walk loops over", lane: idx, outline: lockOn(idx, .length), keyOverValue: true) { v in edit(idx) { euclideousSetRiffLength(&$0, v) } }
                    .frame(width: w)
                    .opacity(reading ? EuclideousRiffSourceUI.borrowedDim : 1).allowsHitTesting(!reading)   // §4: LEN borrowed on a reader
                    .accessibilityElement(children: .ignore).accessibilityLabel("Length").accessibilityValue(lockSpoken(idx, .length, "\(n)"))
                    .accessibilityAdjustableAction { dir in switch dir { case .increment: edit(idx) { euclideousSetRiffLength(&$0, min(cols, n + 1)) }; case .decrement: edit(idx) { euclideousSetRiffLength(&$0, max(1, n - 1)) }; @unknown default: break } }
                melodyStepper("SHIFT", value: shift, range: 0...(cols - 1), width: w, help: "Which riff column the walk starts reading from, wrapping at \(cols)", wraps: true, lane: idx, outline: lockOn(idx, .shift), keyOverValue: true) { v in edit(idx) { euclideousSetRiffShift(&$0, v, columns: cols) } }
                    .frame(width: w)
                    .opacity(reading ? EuclideousRiffSourceUI.borrowedDim : 1).allowsHitTesting(!reading)   // §4: SHIFT borrowed on a reader
                    .accessibilityElement(children: .ignore).accessibilityLabel("Shift").accessibilityHint("Which riff column the walk starts reading from, wrapping at \(cols)").accessibilityValue(lockSpoken(idx, .shift, "\(shift)"))
                    .accessibilityAdjustableAction { dir in switch dir { case .increment: edit(idx) { euclideousSetRiffShift(&$0, (shift + 1) % cols, columns: cols) }; case .decrement: edit(idx) { euclideousSetRiffShift(&$0, (shift + cols - 1) % cols, columns: cols) }; @unknown default: break } }
                melodyStepper("TRANS", value: line.melodyTransposeResolved, range: -7...7, width: w, help: "Shift every riff note up or down the pool", lane: idx, outline: lockOn(idx, .transpose), keyOverValue: true) { v in edit(idx) { $0.melodyTranspose = v } }
                    .frame(width: w)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Transpose").accessibilityValue(lockSpoken(idx, .transpose, euclideousSigned(line.melodyTransposeResolved)))
                    .accessibilityAdjustableAction { dir in switch dir { case .increment: edit(idx) { $0.melodyTranspose = min(7, line.melodyTransposeResolved + 1) }; case .decrement: edit(idx) { $0.melodyTranspose = max(-7, line.melodyTransposeResolved - 1) }; @unknown default: break } }
                riffFlipNotesButton(idx, line, accent).frame(width: w)
            }
        }
    }
    /// RIFF v2 §5: FLIP NOTES — today's INV toggle (`riffInvert`) in the NOTES band's fourth cell: a centred group of the mirror icon and the two-line "FLIP"/"NOTES" label (§5.2: 11 pt, 0.1 em, leading-aligned — the findings note this differs from FLIP HITS's actual 8 pt). Selected = `melodyButton`'s on-look; lane-lock tap behaviour unchanged from INV.
    private func riffFlipNotesButton(_ idx: Int, _ line: EuclidLine, _ accent: Color) -> some View {
        let on = line.riffInvertResolved
        let ink = on ? Color(hex: FourfoldStyle.selectedInk) : Color(hex: 0xAAB0BA)   // RIFF v4 §4.4 (global): the icon + label on the selected #DFE3EA look take the ink #0D0F14 (was pale #F2F4F7)
        return HStack(spacing: 8) {
            ZStack {
                RiffFlipNotesContours().stroke(ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                RiffFlipNotesAxis().stroke(ink, style: StrokeStyle(lineWidth: 1.4, dash: [2, 2.5]))
            }
            .frame(width: 20, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text("FLIP").tracking(1.1); Text("NOTES").tracking(1.1)   // §5.2: 0.1 em of 11 pt — per-Text (Text.tracking is iOS 15; View.tracking on a container is iOS 16)
            }
            .font(.system(size: 11, weight: .heavy, design: .monospaced))
            .foregroundColor(ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldSelect.switchFill(on))))
        .modifier(EuclideousLockOutline(on: lockOn(idx, .riffInvert), accent: accent))
        .contentShape(Rectangle())
        .modifier(EuclideousLaneTap(locked: lockLocked(idx), momentary: lockMomentary(idx), onTouch: { onLockHeld(idx, $0) }, action: { edit(idx) { $0.riffInvert = !($0.riffInvertResolved) } }))
        .euclideousHelp("Flip the riff upside down in pitch")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Flip notes")
        .accessibilityHint("Mirrors the riff upside down")   // §6.3
        .accessibilityValue(lockSpoken(idx, .riffInvert, on ? "on" : "off"))
        .accessibilityAddTraits(.isButton)
        .ringToggleTrait()   // §6.3 toggle trait (echoing FLIP HITS)
    }
    /// §5.2: the two mirrored contours of the FLIP NOTES icon, authored in a 20 × 22 box.
    struct RiffFlipNotesContours: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: 2, y: 8)); p.addLine(to: CGPoint(x: 7, y: 3)); p.addLine(to: CGPoint(x: 11, y: 6)); p.addLine(to: CGPoint(x: 18, y: 2))
            p.move(to: CGPoint(x: 2, y: 14)); p.addLine(to: CGPoint(x: 7, y: 19)); p.addLine(to: CGPoint(x: 11, y: 16)); p.addLine(to: CGPoint(x: 18, y: 20))
            return p.applying(CGAffineTransform(scaleX: rect.width / 20, y: rect.height / 22)).applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        }
    }
    /// §5.2: the dashed mirror axis (stroke 1.4, dash 2 on / 2.5 off).
    struct RiffFlipNotesAxis: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path(); p.move(to: CGPoint(x: 1, y: 11)); p.addLine(to: CGPoint(x: 19, y: 11))
            return p.applying(CGAffineTransform(scaleX: rect.width / 20, y: rect.height / 22)).applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        }
    }
    /// §2.6's label column: a name over a second line, 3pt below, centred vertically as a pair — replaces
    /// the retired rotated `melodyVerticalLabel("ADV"/"REST", ...)` single-word labels.
    private func riffRowLabel(_ top: String, _ bottom: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(top).font(.system(size: 9, weight: .medium, design: .monospaced)).kerning(0.9).foregroundColor(Color(hex: FourfoldStyle.key))   // STYLE PASS 1 §4.1 (was heavy #F2F4F7)
            Text(bottom).font(.system(size: 8, weight: .medium, design: .monospaced)).kerning(0.64).foregroundColor(Color(hex: FourfoldStyle.key))
        }
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// The whole RIFF tab, RIFF v2 ferry (2026-11-05) §1: four rows 6 apart — Row A (the riff toggle + WALK), the MOVE band (directions + ADVANCE EVERY + HIT|STEP + STRIDE), the NOTES band (LEN + SHIFT + TRANS + FLIP NOTES) and the
    /// output row (A–D + OCT). `euclideousRiffTabLayout` gives every frame; the output row and the output/octave controls are unchanged (§1.7). The whole body except the toggle dims to 42 % while the riff is off (§1.10).
    private func riffTabContent(_ idx: Int, _ line: EuclidLine, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        let layout = euclideousRiffTabLayout(contentAreaH: contentAreaH, fullWidth: fullWidth, sp4: sp4)
        // LISTEN REBUILT (2026-10-23): RIFF pauses whole under SHADOW or ECHO now (§9.9's `borrowedTabs`), not SHADOW alone.
        let paused = euclideousAnswerBorrowedTabs(line, notesReadsRiff: true).riff   // ANSWER §8.4: PITCH on, SHADOW chosen, CYCLE off — AVOID or a cycling PITCH leaves the tab live
        // RIFF SOURCE §4: a reader's five walk controls (direction / ADVANCE EVERY / STRIDE / LEN / SHIFT) show the ROOT's values. The root is the first own lane up the chain.
        let readingRoot: EuclidLine? = {
            guard line.riffSourceLaneResolved(ownLane: idx) != nil else { return nil }
            let srcs: [Int?] = (0..<4).map { li in li < lines.count ? lines[li].riffSourceLaneResolved(ownLane: li) : nil }
            let root = euclideousRiffRootChain(lane: idx, sources: srcs).last ?? idx
            return root < lines.count ? lines[root] : nil
        }()
        return ZStack {
            VStack(spacing: layout.rowGap) {   // §1.1: the four rows, 6 apart
                riffRowA(idx, line, accent, layout: layout)
                riffMoveBand(idx, line, accent, layout: layout, borrowedRoot: readingRoot).frame(height: layout.bandHeight)
                riffNotesBand(idx, line, accent, layout: layout, borrowedRoot: readingRoot).frame(height: layout.bandHeight)
                riffOutputOctaveRow(idx, line, accent, fullWidth: fullWidth - 2 * layout.contentInset)   // §1.7: A–D + OCT as today, inset 4 like Row A
                    .padding(.horizontal, layout.contentInset)
                    .frame(height: layout.outputRowHeight)
                    .opacity(line.riffOnResolved ? 1.0 : 0.42)
            }
            .opacity(paused ? EuclideousListenPauseMetrics.dimOpacity : 1)
            .allowsHitTesting(!paused)
            .accessibilityHidden(paused)
            if paused { listenPausedOverlay(idx, line, label: "RIFF", width: fullWidth, height: contentAreaH) { $0.answerPitchOn = false } }
        }
    }
    /// §7 (LISTEN REBUILT, 2026-10-23): the opacity a borrowed tab's own content dims to underneath its
    /// paused-card overlay (replaces the old SHADOW-only 0.42).
    private enum EuclideousListenPauseMetrics { static let dimOpacity: Double = 0.18 }

    /// §7.2 / ANSWER §8.2: the paused-card overlay — a link glyph (the source's lane100), "<LABEL> FOLLOWS LANE n" (heavy, #F2F4F7 — NOT lane-coloured) and two buttons at least 44pt tall (GO TO ANSWER / USE MY OWN) — drawn over a borrowed
    /// tab's own content, which sits underneath at `EuclideousListenPauseMetrics.dimOpacity` and takes no touches (§7: "a tab is either fully the lane's own or fully paused"). ANSWER removed the card's explanatory sentence (no explanatory text).
    /// Card: radius as the lane card's inner panels (12), #24262C fill, 1pt border in the source's lane100 at 50%, padding sp16. `useOwn` switches off whichever row this tab's borrowing comes from (RHYTHM → RHYTHM, RIFF/NOTES → PITCH).
    private func listenPausedOverlay(_ idx: Int, _ line: EuclidLine, label: String, width: CGFloat, height: CGFloat, useOwn: @escaping (inout EuclidLine) -> Void) -> some View {
        let source = line.listenSourceResolved(ownLane: idx)
        let sourceAccent = laneAccents[source % laneAccents.count]
        return VStack(spacing: 6) {
            VStack(spacing: 6) {
                Image(systemName: "link").font(.system(size: 16, weight: .bold)).foregroundColor(lane100(sourceAccent))
                Text("\(label) FOLLOWS LANE \(source + 1)")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
                    .multilineTextAlignment(.center).lineLimit(1)
            }
            // Grouped into one spoken element (the icon alone has nothing to say); the two buttons below stay
            // their own separately-focusable elements, not swallowed into this group.
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(label) follows lane \(source + 1)")
            HStack(spacing: 8) {
                // ANSWER dev-only (2026-11-16): the ANSWER tab is hidden in release, so "GO TO ANSWER" (its only other entry point) is dropped there too — a borrowed lane can still "USE MY OWN" to un-follow. In DEBUG it stays.
                if euclideousAnswerTabVisible {
                    Text("GO TO ANSWER").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(patternSelectedText)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 7).fill(lane20(sourceAccent)))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(lane100(sourceAccent), lineWidth: 1))
                        .contentShape(Rectangle())
                        .onTapGesture { selectPageTab(.listen) }   // TAB STRIP: ANSWER (the code name stays `.listen`) is the page's tab now — all four cards go there
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Go to Answer")
                        .accessibilityAddTraits(.isButton)
                }
                Text("USE MY OWN").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(patternUnselectedText)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 7).fill(patternUnselectedFill))
                    .contentShape(Rectangle())
                    .onTapGesture { edit(idx, useOwn) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Use my own \(label.lowercased())")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .padding(sp16)
        // §7.2: "one card CENTRED over them" — the card hugs its own content and centres in the tab body
        // (the ZStack caller's default alignment), not a card that fills the whole body. `width`/`height`
        // (the body's own size) only cap how wide it may grow.
        .frame(maxWidth: min(width - sp16 * 2, 280), maxHeight: height)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x24262C)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(lane100(sourceAccent).opacity(0.5), lineWidth: 1))
    }

    // MARK: - NOTES TAB (Paul's third same-day ferry, "split MELODY into RIFF and NOTES tabs") — lit notes/
    // TOP/TOP2 + 4 new things: an on/off strip for the notes layer, per-note octave shifts, the notes
    // layer's own octave (independent of RIFF's — the ferry's explicit reversal), and a velocity offset for
    // the notes layer alone. Total content height: 120 (keys+chips) + 8 + 40 (octave+TOP/TOP2) + 8 + 34
    // (NOTES VEL) = 210 — slightly over this page's usual 202 budget, a disclosed judgment call (see this
    // section's own layout note) rather than squeezing any one row below a comfortable touch size; the
    // excess clips per this file's own established "fit always wins, nothing shrinks a font" precedent if a
    // narrower/shorter real card ever offers less.

    /// The NOTES strip — the whole layer's own on/off master switch (same visual language as the RIFF
    /// card's own on/off styling, just vertical), carrying a new 8-bar lit-notes graphic (rank 1 at the
    /// bottom, matching the keys row's own left-to-right rank order read top-down) so the strip itself
    /// shows WHICH notes are lit without needing to glance across the whole row.
    private func notesStrip(_ idx: Int, _ line: EuclidLine, _ accent: Color, height: CGFloat) -> some View {
        let isOn = euclideousNotesLayerIsOn(line)   // off whenever no note is selected, even if the switch itself is on (Paul 2026-10-18)
        let litMask = line.litNotesResolved
        let litCount = (0..<8).filter { (litMask & (1 << $0)) != 0 }.count + (line.topLitResolved ? 1 : 0) + (line.top2LitResolved ? 2 : 0)
        return VStack(spacing: 8) {
            Text("NOTES").font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(isOn ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA))
                .fixedSize().rotationEffect(.degrees(-90)).frame(width: EuclideousNotesTabLayout.stripW)
            VStack(spacing: 1) {
                ForEach((1...8).reversed(), id: \.self) { rk in
                    let lit = (litMask & (1 << (rk - 1))) != 0
                    RoundedRectangle(cornerRadius: 1)
                        .fill((isOn ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA)).opacity(lit ? 1.0 : 0.25))
                        .frame(width: 10, height: 3)
                }
            }
        }
        .frame(width: EuclideousNotesTabLayout.stripW, height: height)   // NOTES TAB ferry §1.3: 35 wide, across both zones and the gap between them
        .background(RoundedRectangle(cornerRadius: 6).fill(isOn ? lane100(accent) : Color(hex: FourfoldStyle.control)))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(isOn ? Color(hex: 0x0D0F14) : Color(hex: 0x5C626C), lineWidth: 1))
        .contentShape(Rectangle())
        .modifier(laneTapMod(idx) { cardBackToggle(idx, .notes) })   // RE-ENABLE ON ENABLE: shared toggle (re-enables PLAY STACK with just this lane when its master is off); also lights a rank so the layer reads on
        .modifier(lockOutlineMod(idx, .notesStrip, accent))
        .euclideousHelp("Turn the notes layer on or off. Lit notes are remembered.")
        .accessibilityElement(children: .ignore)
        .accessibilityValue(lockSpoken(idx, .notesStrip, ""))
        .accessibilityLabel("Notes layer, \(isOn ? "on" : "off"), \(litCount) notes lit")
    }
    /// What the NOTES tab shows for one lane, from the SAME pool the riff grid's note-label column reads: the ten keys (names via the grid's own naming function, received vs octave copy
    /// via the same `rank <= pool.count` test), the play list (6.5) and the spoken names. Nothing held: every key takes the copy look and an en dash, as the grid does.
    private struct NotesTabData {
        var specs: [EuclideousRankChipSpec]
        var list: EuclideousNotesList
        var spoken: [[String]]      // per position: the spoken note names (rank key: one or none; TOP: one; TOP 2: up to two)
    }
    private func notesTabData(_ line: EuclidLine, lane: Int, riffDotRank: Int? = nil, sounding: [Double] = []) -> NotesTabData {
        // POOL ferry 6.1: the keys name THIS lane's own pool (after CANON) — not the one global pool every lane showed before.
        let lp = lane >= 0 && lane < lanePools.count ? lanePools[lane] : EuclideousLanePoolNotes()
        let pool = lp.notes
        let n = lp.count
        let extended = euclideousGlobalPoolExtended(sortedRaw: pool.map { Int($0) })
        func name(_ m: Int) -> String {
            guard m >= 0, m <= 127 else { return "\u{2013}" }
            return euclideousDisplayNoteName(UInt8(m), source: noteSource, pool: pool, keyRoot: keyRoot, keyType: keyType)
        }
        func spoken(_ m: Int) -> String {
            euclideousAccessibleDisplayNoteName(UInt8(max(0, min(127, m))), source: noteSource, pool: pool, keyRoot: keyRoot, keyType: keyType)
        }
        let order = line.litOrderResolved
        let receivedOnly = line.notesReceivedOnlyResolved
        let list = notesPlayList(line)
        let places = euclideousNotesPlaceNumbers(list: list, way: line.notesPlayAsResolved)
        var specs: [EuclideousRankChipSpec] = []
        var spokenNames: [[String]] = []
        for p in 0..<10 {
            let lit = order.contains(p)
            let sound = p < sounding.count ? sounding[p] : 0
            if p < 8 {
                let rank = p + 1
                let has = rank <= extended.count
                let kitNum: String? = line.euclideousFixedLane ? String(Int(line.laneModeResolved == .drum ? euclideousDrumNote(line, lane: lane) : line.kitNotesResolved[rank - 1])) : nil   // KIT/DRUM: show the NOTE NUMBER (a DRUM lane's is its one drum note)
                // §5.4: an empty pool — every key takes the copy look and shows its rank number in the centre (no corner number); otherwise the note name and the corner rank number.
                specs.append(EuclideousRankChipSpec(rank: rank, topKind: 0, received: n > 0 && rank <= n, lit: lit, empty: n == 0, name: kitNum ?? (n == 0 ? String(rank) : (has ? name(extended[rank - 1]) : "\u{2013}")),
                                                    cornerNumber: n > 0, heldBack: lit && receivedOnly && rank > n, place: places[p], riffDot: riffDotRank == rank, sounding: sound))
                spokenNames.append(kitNum.map { ["note \($0)"] } ?? (has && extended[rank - 1] <= 127 ? [spoken(extended[rank - 1])] : []))
            } else if p == EuclideousLitOrder.topTwoPosition {
                let second: String = n >= 2 ? name(Int(lp.top2)) + "+" : (n == 1 ? name(Int(pool.first ?? 0)) : "\u{2013}")
                specs.append(EuclideousRankChipSpec(rank: 0, topKind: 1, received: n > 0, lit: lit, empty: n == 0, name: second, cornerNumber: false, place: places[p], sounding: sound))
                spokenNames.append(n >= 2 ? [spoken(Int(lp.top2)), spoken(Int(lp.top))] : (n == 1 ? [spoken(Int(pool.first ?? 0))] : []))
            } else {
                specs.append(EuclideousRankChipSpec(rank: 0, topKind: 2, received: n > 0, lit: lit, empty: n == 0, name: n >= 1 ? name(Int(lp.top)) : "\u{2013}", cornerNumber: false, place: places[p], sounding: sound))
                spokenNames.append(n >= 1 ? [spoken(Int(lp.top))] : [])
            }
        }
        return NotesTabData(specs: specs, list: list, spoken: spokenNames)
    }
    /// 10.1 / 10.2: which keys are sounding and where the riff dot sits, for lane `idx` at `beat` — from the lane's latest strike event (the engine's own NOTE VIEW event, the same feed the
    /// comet bar flashes from) and `euclideousNotesKeyFlash`; nothing is kept per frame. ROLL's spacing needs the gap to the lane's next hit, so that is worked out
    /// from the lane's own walk config exactly as the engine does (`euclideousNextChainHitGapBeats`).
    private func notesKeyFlash(_ idx: Int, _ line: EuclidLine, list: EuclideousNotesList, now: Double) -> EuclideousNotesKeyFlash {
        // the strike's pitches come from the latest NOTE VIEW event; its velocities and display-clock onset from the feed's matching strike (PULSE §8.1: the glow takes §1's f for the notes layer's played velocity)
        guard idx < strikeEvents.count, let ev = strikeEvents[idx], let cfg = riffWalkConfig(idx),
              let s = pulseFeed.strikes(lane: idx).last(where: { $0.onsetBeat == ev.onsetBeat && $0.onsetAt <= now }) else { return EuclideousNotesKeyFlash() }
        let way = line.notesPlayAsResolved
        let step = max(1e-6, cfg.sub)
        let tempo = max(1.0, clock.tempo)
        var gap = step
        if way == .roll {
            let tick = Int64((lanesMusicalBeat(real: ev.onsetBeat) / step).rounded())
            gap = euclideousNextChainHitGapBeats(buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: euclidCycleLen(cfg.dir, n: cfg.n), sub: step, tick: tick,
                                                 cap: euclidCycleLen(cfg.dir, n: cfg.n) * 4, chains: cfg.chains, legacySpanBeats: cfg.spanBeats)
        }
        let g = line.notesGateResolved
        let len = euclideousPitchGateBeats(gate: g, nextHitGapBeats: gap, tieExt: 0, minGateBeats: 0.005 * tempo / 60.0)
        return euclideousNotesKeyFlash(eventPitches: ev.notes, hasRiffNote: ev.hasRiffNote, riffNotes: ev.riffNotes, riffRank: Int(ev.rank), seconds: now - s.onsetAt, riffVel: Int(s.riffVel), notesVel: Int(s.notesVel), list: list,
                                       pitchShift: 12 * max(-2, min(2, line.octaveResolved)), way: way, stepBeats: step, gapBeats: gap, lenBeats: len, legato: g >= 1.0,
                                       tempo: tempo, scale: euclideousPulseScale(level: pulseLevel))
    }
    @ViewBuilder private func notesToggle(_ label: String, on: Bool, accent: Color, accessibility: String, hint: String, help: String, lane: Int? = nil, outline: Bool = false, action: @escaping () -> Void) -> some View {
        melodyButton(label, on: on, accent: accent, height: EuclideousNotesTabLayout.rowH, fontSize: 12, cornerRadius: 8, help: help, lane: lane, outline: outline, action: action)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibility)
            .accessibilityValue(euclideousLockAppendSnapWords(on ? "on" : "off", outlined: outline))
            .accessibilityHint(hint)
            .accessibilityAddTraits(.isButton)
            .ringToggleTrait()
    }
    /// The whole NOTES tab (NOTES TAB ferry 2026-10-19 §1-§4): the strip across both zones, then four rows — the ten keys, WHEN (PLAYS · RESTS · CHANCE), PLAY AS and SOUND ONLY — and, over both
    /// zones and the gap, the PLAY AS picker while it is open. Every frame comes from `euclideousNotesTabLayout`. While the notes layer is off everything right of the strip draws at 42% and stays live;
    /// the strip keeps its own look and the picker is not dimmed.
    // PART OUTPUT TOGGLES + OCTAVE (2026-10-29): four A/B/C/D discs editing a PART's own output mask (`notesOutMask`
    // for NOTES, `riffOutMask` for RIFF — the old MIX OUT-circle look) and a horizontal octave slide control over its
    // own octave field (`octave` / `riffOctave`), BOTH shared by the NOTES tab and the RIFF tab. A disc tap toggles
    // one output as ONE undo step through the card-back jack funnel (`euclideousJackToggle`; a mask equal to the lane's
    // own output stores as nil). The octave shifts the part AFTER its pool is read (at 0, as played; at −1, an octave
    // down, however it arrived) — the SAME field the card-back PITCH pad writes; a drag is ONE undo burst, 0 stored nil.
    private func partOutputToggles(_ idx: Int, accent: Color, mask: UInt8, label: String, write: @escaping (inout EuclidLine, Int) -> Void) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<4, id: \.self) { o in
                partOutputDisc(["A", "B", "C", "D"][o], on: (mask >> UInt8(o)) & 1 != 0, accent: accent, label: label, outputMuted: outputMutes[o].hasMute) {
                    editStep(idx, true) { write(&$0, o) }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }
    private func partOutputDisc(_ letter: String, on: Bool, accent: Color, label: String, outputMuted: Bool = false, tap: @escaping () -> Void) -> some View {
        EuclideousPartOutDiscArt(letter: letter, on: on, accent: accent, diameter: 28, outputMuted: outputMuted)   // EMITTER TOKEN: the token's routing look; a routed-to-muted output shows the dashed lane ring (§2.3)
            .contentShape(Circle()).onTapGesture(perform: tap)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(label) \(letter)")
            .accessibilityValue(on ? (outputMuted ? "on, output muted" : "on") : "off").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)   // §8.2: routed to a muted output
    }
    /// MIX v2 §5: the RIFF / NOTES tab's OCT — five linked boxes (`EuclideousOctaveBoxes`) right-aligned in the frame the old track and pill filled, "OCT" to their left. One undo step per tap or drag; the write is the old control's.
    // RIFF v4 §5.4: `keySize`/`keyTracking`/`keyLabelW`/`keyGap` default to the NOTES tab's OCT key (7 pt, 0.2 em, 17/6); the RIFF
    // tab passes LEN's key style (10 pt, no tracking, 20/4) so its OCT key matches the other steppers' keys. NOTES is unchanged.
    private func partOctaveBoxes(_ idx: Int, oct: Int, label: String, keySize: CGFloat = 7, keyTracking: CGFloat = 0.2 * 7, keyLabelW: CGFloat = 17, keyGap: CGFloat = 6, write: @escaping (inout EuclidLine, Int) -> Void) -> some View {
        GeometryReader { g in
            let lay = euclideousOctRowLayout(frame: g.size, labelW: keyLabelW, gap: keyGap)
            ZStack(alignment: .topLeading) {
                Text("OCT").font(.system(size: keySize, weight: .medium, design: .monospaced)).tracking(keyTracking).foregroundColor(Color(hex: FourfoldStyle.key)).lineLimit(1).fixedSize()
                    .frame(width: lay.label.width, height: lay.label.height, alignment: .trailing).offset(x: lay.label.minX).accessibilityHidden(true)
                EuclideousOctaveBoxes(value: oct, size: lay.boxes.size, targetHeight: lay.boxes.height, visualTop: (max(44, lay.boxes.height) - lay.boxes.height) / 2,
                                      label: "\(label) \(euclideousOctValueText(oct))", onSelect: { v, newStep in editOctave(idx, newStep) { write(&$0, v) } })   // EUCLID FROM: a follower's octave edit also sets the followed lane's
                    .offset(x: lay.boxes.minX, y: -(max(44, lay.boxes.height) - lay.boxes.height) / 2)
            }
        }
    }
    private func partOctaveControl(_ idx: Int, accent: Color, oct: Int, dragLanes: Binding<Set<Int>>, label: String, write: @escaping (inout EuclidLine, Int) -> Void) -> some View {
        let octStr = oct == 0 ? "0" : (oct > 0 ? "+\(oct)" : "\(oct)")
        return GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let thumbW = max(40, min(w, h))
            let thumbX = CGFloat(oct + 2) / 4 * max(0, w - thumbW)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).fill(Color(hex: FourfoldStyle.control)).frame(height: 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(lane20(accent)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(lane100(accent), lineWidth: 1))
                    Text("OCT \(octStr)").font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).minimumScaleFactor(0.7)
                }.frame(width: thumbW, height: h).offset(x: thumbX)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let f = max(0, min(1, v.location.x / max(1, w)))
                let newOct = Int((f * 4).rounded()) - 2
                let first = !dragLanes.wrappedValue.contains(idx); dragLanes.wrappedValue.insert(idx)
                if newOct != oct || first { editStep(idx, first) { write(&$0, newOct) } }
            }.onEnded { _ in dragLanes.wrappedValue.remove(idx) })
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(octStr)
            .accessibilityAdjustableAction { dir in
                let n = max(-2, min(2, oct + (dir == .increment ? 1 : -1)))
                if n != oct { editStep(idx, true) { write(&$0, n) } }
            }
        }
    }
    // PLAY AS ROWS ferry (2026-11-11, §5): seven rows — RANKS · WHEN RIFF · ORDER · VOICES · SPREAD · BASS · EMIT+OCT — 28 tall, sp6 apart (they fit the 233 content area). The RANKS row's × mode grows it and hides the rows below (§6.5).
    private func notesTabContent(_ idx: Int, _ line: EuclidLine, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        let isOn = line.notesOnResolved
        let shadowing = euclideousAnswerBorrowedTabs(line, notesReadsRiff: true).notes
        let lay = euclideousPlayAsRowsLayout(contentAreaH: contentAreaH, fullWidth: fullWidth)   // §A10: no × mode; seven fixed rows
        // §A9: ONE dim on the tab body — PLAY STACK off ⇒ 42 % (never stacked); only ANSWER-pause keeps its own 18 % (with its overlay). Eased 0.15 s. Notes-off still takes taps; ANSWER-pause blocks them.
        let bodyOpacity = euclideousNotesTabBodyOpacity(notesOn: isOn, shadowing: shadowing, shadowDim: EuclideousListenPauseMetrics.dimOpacity)
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ranksTilesRow(idx, line, accent, lay: lay)                                   // §A2: the eight tiles + the REPEAT button
                notesRowAt(lay.whenRow, fullWidth) { whenRiffRow(idx, line, accent, width: fullWidth) }
                notesRowAt(lay.orderRow, fullWidth) { notesChainRow(idx, line, kind: .order, accent: accent, width: fullWidth) }
                // INPUTS MODE §5.4: on a DRUM lane VOICES / SPREAD / BASS dim + inert (every rank is the one drum note — voicing / spread / bass can't apply). KIT lanes keep them.
                let drumDim = line.laneModeResolved == .drum
                notesRowAt(lay.voicesRow, fullWidth) { notesChainRow(idx, line, kind: .voices, accent: accent, width: fullWidth).opacity(drumDim ? EuclideousLaneDimStyle.opacity : 1).allowsHitTesting(!drumDim) }
                notesRowAt(lay.spreadRow, fullWidth) { notesChainRow(idx, line, kind: .spread, accent: accent, width: fullWidth).opacity(drumDim ? EuclideousLaneDimStyle.opacity : 1).allowsHitTesting(!drumDim) }
                notesRowAt(lay.bassRow, fullWidth) { bassRow(idx, line, accent, width: fullWidth).opacity(drumDim ? EuclideousLaneDimStyle.opacity : 1).allowsHitTesting(!drumDim) }
                notesRowAt(lay.emitRow, fullWidth) { emitOctRow(idx, line, accent, width: fullWidth) }
            }
            .opacity(bodyOpacity)
            .animation(.easeInOut(duration: 0.15), value: bodyOpacity)   // §A9.1 eased both ways
            .allowsHitTesting(!shadowing)                                // §A9.1 notes-off still takes taps; ANSWER-pause blocks them
            .accessibilityHidden(shadowing)
            if shadowing { listenPausedOverlay(idx, line, label: "NOTES", width: fullWidth, height: contentAreaH) { $0.answerPitchOn = false } }
        }
        .frame(width: fullWidth, height: contentAreaH, alignment: .topLeading)
        .clipped()
    }
    /// A row placed at its frame; a nil frame (a row hidden in × mode) draws nothing.
    @ViewBuilder private func notesRowAt<V: View>(_ frame: CGRect?, _ width: CGFloat, @ViewBuilder _ v: () -> V) -> some View {
        if let f = frame { v().frame(width: width, height: f.height, alignment: .topLeading).offset(x: f.minX, y: f.minY) }
    }

    // MARK: - PLAY AS ROWS §A2 — the RANKS row (Amendment 1, 2026-11-13)

    /// §A1: the lane-aware fill colour from the one selection look.
    private func selFill(_ look: EuclideousNotesSelLook, _ accent: Color) -> Color {
        switch look.fill { case .lane: return lane100(accent); case .hex(let h): return Color(hex: h) }
    }

    /// §A2: a RANKS label, the eight 26 pt 1…8 tiles, and a right-aligned REPEAT button. A tap on a tile always toggles the rank (the × mode is gone — §A2.4); counts and AGAIN/LATER move into the REPEAT pop-up (§A3).
    private func ranksTilesRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, lay: EuclideousPlayAsRowsLayout) -> some View {
        let order = line.litOrderResolved
        let part = 2 * idx + 1
        // §A2.6: a 60 fps layer so a tile rings + glows while its rank sounds (the STACK-grid-live feed and rule); paused when the page isn't live.
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
          let beat = walkTagBeat(at: tl.date)
          let notesPart = part < rollLive.model.parts.count ? rollLive.model.parts[part] : []
          // RIFF SHARES THE RANK fires only while the STACK actually plays this lane (the §2.5 dedup) — not when the stack is STOPPED
          // (PLAY STACK off, the header master off, the lane disabled or solo-silenced); then the riff plays alone (Paul 2026-11-23, see stackCell).
          let stackPlays = laneSounds(euclideousNotesLayerIsOn(line), stackMaster) && line.enabledResolved && !partSoloSilenced(idx, part: 1)
          let riffPart = (stackPlays && 2 * idx < rollLive.model.parts.count) ? rollLive.model.parts[2 * idx] : []
          ZStack(alignment: .topLeading) {
            notesRanksButton(idx, frame: lay.rankLabel)   // amend 3 §C1.1: the RANKS label is a button that opens the pop-up
            ForEach(0..<8, id: \.self) { r in
                let frame = lay.rankTiles[r]
                let lit = order.contains(r)
                let s = euclideousStackSounding(notesPart: notesPart, riffPart: lit ? riffPart : [], rank: r + 1, nowBeat: beat)
                let sounding = clock.playing && s.sounding   // §4.2: the held set / lamp gate — note-on to the last note-off
                notesRankTile(idx, rank: r + 1, lit: lit, role: line.notesRankRole(r + 1), accent: accent, sounding: sounding, tileWidth: frame.width)
                    .frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
            }
        }
          .frame(width: lay.content.width, height: lay.ranks.height, alignment: .topLeading)
          .accessibilityElement(children: .contain).accessibilityLabel("Ranks")
        }
    }
    /// §A2.2-§A2.6 / STACK GREY §4 / ROLES amend 2 §B4: one 1…8 tile — the grid rank style (bold) in the one-selection colour,
    /// a GREY rank bar under the number (STACK GREY §4.1, `stackRankColour`), then the REPEAT ROLE MARK (§B4.1: ONCE nothing ·
    /// DOUBLE two dots 1 apart · RETURN two dots 5 apart · PEDAL a 10×1.5 bar, all #1B1D22, lit tiles only), and — while its rank
    /// sounds — the WHITE inside sounding mark (STACK GREY §4.3: tiles 3 pt apart < 7, so inside: 1.5 pt #F2F4F7 + 1 pt #0D0F14;
    /// no glow). A tap toggles the rank (§A2.4). (The grey bar + role mark both under the number make a lit non-ONCE tile tight — device-owed, §B8.)
    private func notesRankTile(_ idx: Int, rank: Int, lit: Bool, role: EuclideousRankRole, accent: Color, sounding: Bool, tileWidth: CGFloat) -> some View {
        let look = euclideousNotesSelLook(selected: lit, switchedOn: true, playing: false)   // §A1/§A2.2 (the sounding mark is §4's own, kept explicit)
        return ZStack {
            RoundedRectangle(cornerRadius: 4).fill(selFill(look, accent))   // §A2.2 r4
            VStack(spacing: 3) {   // §4.1: 3 pt between the number's baseline and the grey bar; the pair stays centred
                Text("\(rank)").font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: look.labelHex))   // §A2.2 the grid rank style, scaled
                notesRankBar(role: role, lit: lit, rank: rank, width: tileWidth)   // amend 3 §C3: ONE grey bar whose SHAPE shows the role (replaces §B4's separate role mark)
            }
        }
        .overlay {   // §4.2/§4.3: the white sounding mark, inside the button (no glow, no ease) — the 2 pt lane ring + glow are retired
            if sounding {
                ZStack {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(Color(hex: 0xF2F4F7), lineWidth: 1.5)
                    RoundedRectangle(cornerRadius: 2.5).strokeBorder(Color(hex: 0x0D0F14), lineWidth: 1).padding(1.5)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { closeAllOtherOverlays(); notesRepeatPopup = idx }   // amend 3 follow-up (Paul 2026-11-16): a tile TAP opens the RANKS pop-up (lighting + roles live there); the toggle moved into the pop-up (§C2.3/§C2.5). The STACK grid cells still toggle directly.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rank \(rank)")
        .accessibilityValue(lit ? "on, \(role.spoken)" : "off")   // §B5.1
        .accessibilityHint("Opens the ranks controls")
        .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
    }
    /// amend 3 §C3.1: the grey rank bar, 3 tall, filled `stackRankColour(rank)`, whose SHAPE shows the role (ONCE one 40 % bar · DOUBLE two 18 % bars 1.5 apart · RETURN two 14 % bars 12 %-of-width apart · PEDAL one 70 % bar); an unlit tile draws ONCE (§C3.2). Segments from the pure `euclideousRankBarSegments`. (Amend 2 §B4's #1B1D22 dots/bar are removed, §C3.3.)
    private func notesRankBar(role: EuclideousRankRole, lit: Bool, rank: Int, width: CGFloat) -> some View {
        let segs = euclideousRankBarSegments(role: role, lit: lit, width: Double(width))
        let c = StackRankPalette.colour(rank: rank)
        return Canvas { ctx, _ in
            for s in segs { ctx.fill(Path(roundedRect: CGRect(x: s.x, y: 0, width: s.w, height: 3), cornerRadius: 1.5), with: .color(c)) }
        }
        .frame(width: width, height: 3)
    }
    /// amend 3 §C1.1 + follow-up (Paul 2026-11-16): the RANKS row label — a STATIC "RANKS" label (#8A909A, no tap). The pop-up now opens from a TILE tap, not the pill, so this no longer carries the button.
    private func notesRanksButton(_ idx: Int, frame: CGRect) -> some View {
        Text("RANKS").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
            .frame(width: frame.width, height: frame.height, alignment: .leading)
            .offset(x: frame.minX, y: frame.minY)
            .accessibilityHidden(true)
    }
    // (PLAY AS ROWS amend 2 §B3: `notesCopyCell` — the 2ND / 3RD AGAIN/LATER cell — is retired with the count model.)

    /// §B3.2: the PEDAL rank in play for a lane (0 = none) — the PASS row's neutral-chip test. (A free function, not in the ViewBuilder body, which can't hold a loop.)
    private func notesPassPedalRank(_ line: EuclidLine) -> Int {
        let rip = euclideousRowsRanksInPlay(litOrder: line.litOrderResolved, bassOn: line.notesBassOnResolved)
        for r in 1...8 where line.notesRankRole(r) == .pedal && rip.asc.contains(r) { return r }
        return 0
    }

    // MARK: - PLAY AS ROWS §B3 — the REPEAT pop-up (roles, card-body scoped)

    /// §B3: a pop-up covering the tapped lane's tab body (below the 44 pt top row), inset 6; nothing under it moves. A label column + eight rank columns, five rows (rank numbers, ONCE, DOUBLE, RETURN, PEDAL) and a PASS band. The only place
    /// the roles are edited.
    @ViewBuilder private func notesRepeatPopupCard(_ lane: Int, page: EuclideousPageLayout) -> some View {
        let card = page.lanes[lane], lb = page.laneBox
        let accent = laneAccents[lane % max(1, laneAccents.count)]
        let line = lines[lane]
        let bodyX = card.minX + EuclideousLaneCardMetrics.inset
        let bodyY = card.minY + EuclideousLaneCardMetrics.bodyTop
        let bodyW = EuclideousLaneCardMetrics.innerWidth(cardWidth: lb.width)
        let bodyH = EuclideousLaneCardMetrics.contentAreaH(cardHeight: lb.height)
        let pad: CGFloat = 6                                   // §B3.1: inset 6
        let cw = max(1, bodyW - pad * 2), ch = max(1, bodyH - pad * 2)
        let lay = euclideousRepeatPopupLayout(bodyW: cw, bodyH: ch)
        let order = line.litOrderResolved
        ZStack(alignment: .topLeading) {
            // title + close
            HStack(spacing: 0) {
                Text("RANKS").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))   // amend 3 §C2.1
                Spacer()
                Text("\u{2715}").font(.system(size: 14, weight: .heavy)).foregroundColor(Color(hex: 0x8A909A)).frame(width: 44, height: 30).contentShape(Rectangle())
                    .onTapGesture { notesRepeatPopup = nil }.accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            }
            .frame(width: cw, height: EuclideousRepeatPopupLayout.titleH, alignment: .leading)
            // §B3.1: the header (rank numbers) + four role rows ONCE / DOUBLE / RETURN / PEDAL
            ForEach(0..<5, id: \.self) { row in
                if row > 0, let role = EuclideousRankRole(rawValue: row - 1) {   // the role row's label
                    Text(role.label).font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xAAB0BA))
                        .frame(width: lay.gridLabel[row].width, height: lay.gridLabel[row].height, alignment: .leading).offset(x: lay.gridLabel[row].minX, y: lay.gridLabel[row].minY).accessibilityHidden(true)
                }
                ForEach(0..<8, id: \.self) { c in
                    let rank = c + 1, lit = order.contains(c), cell = lay.cells[row][c]
                    repeatGridCell(lane, rank: rank, row: row, lit: lit, role: line.notesRankRole(rank), accent: accent)
                        .frame(width: cell.width, height: cell.height).offset(x: cell.minX, y: cell.minY)
                }
            }
            // divider + PASS (§B3.2)
            Rectangle().fill(Color(hex: 0x24262C)).frame(width: lay.divider.width, height: 1).offset(x: lay.divider.minX, y: lay.divider.minY)
            Text("PASS").font(.system(size: 9, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                .frame(width: lay.passLabel.width, height: lay.passLabel.height, alignment: .leading).offset(x: lay.passLabel.minX, y: lay.passLabel.minY).accessibilityHidden(true)
            notesRepeatPassRow(lane, line, accent: accent).frame(width: lay.passArea.width, height: lay.passArea.height, alignment: .leading).offset(x: lay.passArea.minX, y: lay.passArea.minY)
        }
        .padding(pad)
        .frame(width: bodyW, height: bodyH, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0x33363D), lineWidth: 1))
        .offset(x: bodyX, y: bodyY)
        .accessibilityElement(children: .contain).accessibilityLabel("Ranks, lane \(lane + 1)").accessibilityAddTraits(.isModal)   // amend 3 §C2.1
    }

    /// §B3.1: one REPEAT-grid cell. Row 0 = the rank number (lane100 lit / #5A5E66 unlit, no tap). Rows 1…4 = a role cell for ONCE / DOUBLE / RETURN / PEDAL: a lit rank's cell is SELECTED (A1.1) when it holds that role, else A1.2; a tap sets
    /// the role (§B1.2 PEDAL exclusivity, one undo step). An unlit column's four cells are dead #131518 and take no tap.
    @ViewBuilder private func repeatGridCell(_ lane: Int, rank: Int, row: Int, lit: Bool, role: EuclideousRankRole, accent: Color) -> some View {
        if row == 0 {
            Text("\(rank)").font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundColor(lit ? lane100(accent) : Color(hex: 0x5A5E66))
                .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityHidden(true)
        } else if let cellRole = EuclideousRankRole(rawValue: row - 1) {
            let selected = lit && role == cellRole
            let look = euclideousNotesSelLook(selected: selected, switchedOn: true, playing: false)   // §B3.1: A1.1 when selected, A1.2 otherwise
            RoundedRectangle(cornerRadius: 4).fill(!lit ? Color(hex: 0x1E2025) : selFill(look, accent))   // amend 3 §C2.2: an UNLIT column is live now (#1E2025, no label)
                .contentShape(Rectangle())
                .onTapGesture { edit(lane) { euclideousRanksPopupCellTap(&$0, rank: rank, role: cellRole) } }   // amend 3 §C2.3–§C2.6: unlit ⇒ light + role; lit selected ⇒ off (keep role); lit other ⇒ set role — one undo step
                .accessibilityElement(children: .ignore)   // §C2.8: unlit cells are no longer hidden
                .accessibilityLabel("Rank \(rank), \(cellRole.spoken)").accessibilityValue(selected ? "" : (lit ? "" : "off"))
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        }
    }

    /// §B3.2: the PASS band — one chip per entry of the current ORDER chip's pass BEFORE SHIFT, NO round separators; the pedal's entries draw #24262C / #AAB0BA (the others the lane colour). SHUFFLE shows nothing (its live per-pass permutation
    /// has no feed yet — a deferred nicety). Scrolls when it overruns.
    @ViewBuilder private func notesRepeatPassRow(_ lane: Int, _ line: EuclidLine, accent: Color) -> some View {
        // the current ORDER chip: the one playing now (via the polled walk ordinal — the riff ordinal, an accepted approximation like the UI-clock offset) while running, else the first.
        let ord = (clock.playing && lane < riffWalkState.count) ? riffWalkState[lane] : Int64(0)
        let oIdx = clock.playing ? euclideousRowsActiveChip(line.notesOrderChainResolved, hits: { $0.hits }, hitOrdinal: ord) : 0
        let order = euclideousRowsOrderValue(line.notesOrderChain, oIdx)
        if order == .shuffle {
            Color.clear.accessibilityLabel("Pass").accessibilityValue("shuffles each pass")
        } else {
            let pass = euclideousRowsDisplayPass(litOrder: line.litOrderResolved, bassOn: line.notesBassOnResolved, order: order,
                                                 roles: line.notesRankRolesResolved, lane: lane, passIndex: 0)
            let pedal = notesPassPedalRank(line)   // §B3.2: the pedal rank (if in play) — its chips are neutral
            let ranks = pass.array
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(Array(ranks.enumerated()), id: \.offset) { _, r in
                        let isPedal = r == pedal
                        Text("\(r)").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(isPedal ? Color(hex: 0xAAB0BA) : lane100(accent).opacity(0.85))
                            .frame(width: 20, height: 20).background(RoundedRectangle(cornerRadius: 3).fill(isPedal ? Color(hex: 0x24262C) : lane100(accent).opacity(0.2)))
                    }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Pass").accessibilityValue(ranks.isEmpty ? "empty" : ranks.map { "\($0)" }.joined(separator: ", "))
        }
    }

    // MARK: - PLAY AS ROWS — WHEN RIFF (reused controls), BASS, EMIT+OCT

    /// §A7 / amend 3 §C4.2: WHEN RIFF — PLAYS and RESTS are TWO INDEPENDENT toggles (not a segmented control: they are two flags, `notesWhen` bits 0/1, and both-on is the default, so a segmented control read as a broken either/or). Each a 23-tall tile, 4 apart, lit from its own flag; a tap toggles its own bit (keeping ≥1 on — the model forces 0 ⇒ both). Then CHANCE right-aligned. The lane-lock dashed indicator is kept.
    private func whenRiffRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat) -> some View {
        // STACK WHEN ferry (2026-11-22, §1): the row is WHEN · NOTE · REST · GAP, then FIRST set apart (10 pt). Four equal tiles fill from the 55 pt label to the card's right inset; CHANCE is gone (§1.6/§4).
        let plays = line.notesPlaysResolved, rests = line.notesRestsResolved
        let gaps = line.notesGapsResolved, first = line.notesFirstResolved
        let tileW = euclideousWhenRowLayout(rowWidth: width, labelW: EuclideousPlayAsRowsLayout.labelW).tileW   // §1.2: shared with the layout test
        return HStack(spacing: 0) {
            riffRowLabel("WHEN", "RIFF").frame(width: EuclideousPlayAsRowsLayout.labelW).accessibilityHidden(true)
            Spacer().frame(width: 4)
            whenToggle("NOTE", on: plays, accent: accent, width: tileW, spoken: "Note", lockOutline: lockOn(idx, .notesWhen)) { guard !(plays && !rests) else { return }; edit(idx) { $0.notesWhen = $0.notesWhenResolved ^ 0b01 } }
            Spacer().frame(width: 4)
            whenToggle("REST", on: rests, accent: accent, width: tileW, spoken: "Rest", lockOutline: lockOn(idx, .notesWhen)) { guard !(rests && !plays) else { return }; edit(idx) { $0.notesWhen = $0.notesWhenResolved ^ 0b10 } }
            Spacer().frame(width: 4)
            whenToggle("GAP", on: gaps, accent: accent, width: tileW, spoken: "Gap", lockOutline: false) { edit(idx) { $0.notesGaps = $0.notesGapsResolved ? nil : true } }
            Spacer().frame(width: 10)   // §1.2: FIRST is set apart, 10 to the right of GAP
            whenToggle("FIRST", on: first, accent: accent, width: tileW, spoken: "First", lockOutline: false) { edit(idx) { $0.notesFirst = $0.notesFirstResolved ? nil : true } }
        }
        .frame(width: width, height: 28, alignment: .leading)
        .accessibilityElement(children: .contain).accessibilityLabel("When")
    }
    /// §1.3: one WHEN toggle — on = A1.1 (lane100 fill, #1B1D22 label), off = A1.2 (#24262C fill, #8D939D label); radius 4, `width` × 23.
    private func whenToggle(_ label: String, on: Bool, accent: Color, width: CGFloat, spoken: String, lockOutline: Bool, action: @escaping () -> Void) -> some View {
        Text(label).font(.system(size: 11, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundColor(Color(hex: on ? 0x1B1D22 : 0x8D939D))
            .frame(width: width, height: 23)
            .background(RoundedRectangle(cornerRadius: 4).fill(on ? lane100(accent) : Color(hex: 0x24262C)))
            .modifier(EuclideousLockOutline(on: lockOutline, accent: accent))
            .contentShape(Rectangle()).onTapGesture(perform: action)
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityValue(on ? "on" : "off").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
    /// §A8: BASS — the row switch, then HOLD | FIRST as a segmented control. Switch on ⇒ the chosen choice is A1.1; switch off ⇒ A1.4 (no 42 % dim), the other unfilled; taps on the choices set the mode whether on or off.
    private func bassRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat) -> some View {
        let on = line.notesBassOnResolved, mode = line.notesBassModeResolved
        return HStack(spacing: 6) {
            Text("BASS").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: EuclideousPlayAsRowsLayout.labelW, alignment: .leading).accessibilityHidden(true)
            EuclideousRowSwitchPill(on: on, accent: lane100(accent))
                .contentShape(Rectangle()).frame(width: 44, height: 28).onTapGesture { edit(idx) { $0.notesBassOn = on ? nil : true } }
                .accessibilityLabel("Bass").accessibilityValue(on ? "on" : "off").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            HStack(spacing: 1.5) {
                notesSegment("HOLD", selected: mode == .hold, switchedOn: on, accent: accent, spoken: "Hold") { edit(idx) { $0.notesBassMode = .hold } }
                notesSegment("FIRST", selected: mode == .first, switchedOn: on, accent: accent, spoken: "First") { edit(idx) { $0.notesBassMode = .first } }
            }
            .padding(1.5).frame(width: 130, height: 26)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x24262C)))
            Spacer(minLength: 0)
        }
        .frame(width: width, height: 28, alignment: .leading)
        .accessibilityElement(children: .contain).accessibilityLabel("Bass")
    }
    /// §A7/§A8: one segment of a PLAYS|RESTS or HOLD|FIRST control — coloured by the one rule (A1.1 selected+on, A1.4 selected+off, no fill + #8D939D unselected).
    private func notesSegment(_ label: String, selected: Bool, switchedOn: Bool, accent: Color, spoken: String, action: @escaping () -> Void) -> some View {
        let look = euclideousNotesSelLook(selected: selected, switchedOn: switchedOn, playing: false)
        return Text(label).font(.system(size: 11, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundColor(selected ? Color(hex: look.labelHex) : Color(hex: 0x8D939D))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 3).fill(selected ? selFill(look, accent) : Color.clear))
            .contentShape(Rectangle()).onTapGesture(perform: action)
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
    /// EMIT + OCT: the four NOTES output toggles (left) and the octave boxes (right) — the pre-ferry controls, unchanged.
    private func emitOctRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat) -> some View {
        HStack(spacing: 4) {
            partOutputToggles(idx, accent: accent, mask: line.notesOutMaskResolved(lane: idx), label: "Notes output") { l, o in
                let own = UInt8(1) << UInt8(max(0, min(3, idx))); let m = euclideousJackToggle(mask: l.notesOutMaskResolved(lane: idx), output: o); l.notesOutMask = m == own ? nil : m
            }
            Spacer(minLength: 0)
            partOctaveBoxes(idx, oct: max(-2, min(2, line.octaveResolved)), label: "Notes octave") { l, n in l.octave = n == 0 ? nil : n }
        }
        .frame(width: width, height: 28, alignment: .leading)
        .accessibilityElement(children: .contain).accessibilityLabel("Notes output and octave")
    }

    // MARK: - PLAY AS ROWS §A4 / §A6 — the ORDER / VOICES / SPREAD chip rows (Amendment 1)

    /// §A4.1-§A4.4: the active chip of a chain NOW (for the playing-chip outline) — via the polled walk ordinal (the riff ordinal; an accepted approximation, exact for the common WHEN=BOTH default). −1 when stopped.
    private func activeChainChip(_ idx: Int, _ line: EuclidLine, _ kind: EuclideousChainKind) -> Int {
        guard clock.playing, idx < riffWalkState.count else { return -1 }
        let h = riffWalkState[idx]
        switch kind {
        case .order:  return euclideousRowsActiveChip(line.notesOrderChainResolved, hits: { $0.hits }, hitOrdinal: h)
        case .voices: return euclideousRowsActiveChip(line.notesVoicesChainResolved, hits: { $0.hits }, hitOrdinal: h)
        case .spread: return euclideousRowsActiveChip(line.notesSpreadChainResolved, hits: { $0.hits }, hitOrdinal: h)
        }
    }

    /// §A4: the label, the chips (value + hits, "›" between) with the + button, then (ORDER only) the SHIFT badge at the right. Chips share the free width with tail-truncation so they never overspill (§A4.2); the + and badge are fixed,
    /// always inside the card (§A4.4). Only the chip playing now wears a lane outline (§A4.1).
    private func notesChainRow(_ idx: Int, _ line: EuclidLine, kind: EuclideousChainKind, accent: Color, width: CGFloat) -> some View {
        let label = kind == .order ? "ORDER" : kind == .voices ? "VOICES" : "SPREAD"
        let chips = notesChainChips(line, kind)
        let n = chips.count, multi = n >= 2
        let showPlus = n < 4                                   // §A4.4 / §A4.5: the add limit is 4
        let active = activeChainChip(idx, line, kind)
        let shiftShown = kind == .order && euclideousShiftBadgeShown(start: line.notesShiftStartResolved, driftOn: line.notesDriftOnResolved)
        let shiftW: CGFloat = 70
        // the width the chips + separators share, after the label, the + and the badge (§A4.2 never overspill).
        let fixedRight = (showPlus ? 27 : 0) + (shiftShown ? shiftW + 4 : 0)
        let chipAreaW = max(40, width - EuclideousPlayAsRowsLayout.labelW - 4 - fixedRight - 4)
        let perChip = max(44, (chipAreaW - CGFloat(max(0, n - 1)) * 12) / CGFloat(max(1, n)))
        return HStack(spacing: 4) {
            Text(label).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: EuclideousPlayAsRowsLayout.labelW, alignment: .leading).accessibilityHidden(true)
            ForEach(Array(chips.enumerated()), id: \.offset) { i, chip in
                if i > 0 { Text("\u{203A}").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x4A4E57)).accessibilityHidden(true) }   // §A4.2 "›" (THEN dropped)
                notesChainChipView(idx, kind: kind, chip: i, count: n, name: chip.name, hits: chip.hits, multi: multi, playing: euclideousNotesChipOutlined(chipIndex: i, activeChip: active, playing: clock.playing), maxWidth: perChip, accent: accent)
            }
            if showPlus { notesChainAddButton(idx, kind: kind, accent: accent) }
            Spacer(minLength: 4)
            if shiftShown { notesShiftBadge(idx, line, active: active, accent: accent).frame(width: shiftW) }
        }
        .frame(width: width, height: 28, alignment: .leading)
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
    /// §A4.1: a chip — value + (with 2+ chips) hits, no stepper, A1.2 fill, #E6E8EC value; a lane outline only while playing. A tap opens its pop-up.
    private func notesChainChipView(_ idx: Int, kind: EuclideousChainKind, chip i: Int, count: Int, name: String, hits: Int, multi: Bool, playing: Bool, maxWidth: CGFloat, accent: Color) -> some View {
        HStack(spacing: 4) {
            Text(name).font(.system(size: 11, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7).truncationMode(.tail).foregroundColor(Color(hex: 0xE6E8EC))
            if multi { Text("\(hits)").font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x7D828B)) }   // §A4.1 hits only with 2+ chips
        }
        .padding(.horizontal, 7).frame(height: 23).frame(maxWidth: maxWidth)
        .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x24262C)))                                   // §A4.1 A1.2 fill
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(lane100(accent), lineWidth: playing ? 1 : 0))             // §A1.3/§A4.1 outline only while playing
        .contentShape(Rectangle()).onTapGesture { closeAllOtherOverlays(); notesChainPopup = NotesChainPopupTarget(lane: idx, kind: kind, chip: i) }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(chainSpoken(kind)), \(i + 1) of \(count), \(name)" + (multi ? ", \(hits) hits" : "")).accessibilityAddTraits(.isButton)   // §A11.2
    }
    private func notesChainAddButton(_ idx: Int, kind: EuclideousChainKind, accent: Color) -> some View {
        Text("+").font(.system(size: 15, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8D939D))
            .frame(width: 23, height: 23)
            .background(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(hex: 0x3A3D44), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))   // §A4.4 dashed
            .contentShape(Rectangle()).onTapGesture { let n = notesChainAdd(idx, kind); closeAllOtherOverlays(); notesChainPopup = NotesChainPopupTarget(lane: idx, kind: kind, chip: n) }
            .accessibilityElement(children: .ignore).accessibilityLabel("Add to \(chainSpoken(kind))").accessibilityAddTraits(.isButton)
    }
    /// §A6: the SHIFT badge at the ORDER row's right — shown only while start ≠ 0 or drift is on; "SHIFT n" (+ "· +d"). A tap opens the ORDER pop-up for the playing chip (the first while stopped). 42 % while the current ORDER chip is SHUFFLE.
    private func notesShiftBadge(_ idx: Int, _ line: EuclidLine, active: Int, accent: Color) -> some View {
        let curChip = active >= 0 ? active : 0
        let shuffle = euclideousRowsOrderValue(line.notesOrderChain, curChip) == .shuffle
        let text = euclideousShiftValueText(start: line.notesShiftStartResolved, driftOn: line.notesDriftOnResolved, step: line.notesDriftStepResolved)
        return Text("SHIFT \(text)").font(.system(size: 9, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7).truncationMode(.tail).foregroundColor(Color(hex: 0xAAB0BA))
            .frame(maxWidth: .infinity).frame(height: 23)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x24262C)))   // §A6.1 A1.2 fill
            .opacity(shuffle ? 0.42 : 1)
            .contentShape(Rectangle()).onTapGesture { closeAllOtherOverlays(); notesChainPopup = NotesChainPopupTarget(lane: idx, kind: .order, chip: curChip) }   // §A6.3 opens the ORDER pop-up
            .accessibilityElement(children: .ignore).accessibilityLabel("Shift").accessibilityValue(text).accessibilityAddTraits(.isButton)
    }
    // the chain accessors + edit funnels (one undo step each via `edit`)
    private func chainSpoken(_ kind: EuclideousChainKind) -> String { kind == .order ? "Order" : kind == .voices ? "Voices" : "Spread" }
    private func notesChainChips(_ line: EuclidLine, _ kind: EuclideousChainKind) -> [(name: String, hits: Int)] {
        switch kind {
        case .order:  return line.notesOrderChainResolved.map { (euclideousOrderModeName($0.value), $0.hits) }
        case .voices: return line.notesVoicesChainResolved.map { (euclideousVoicesModeName($0.value), $0.hits) }
        case .spread: return line.notesSpreadChainResolved.map { (euclideousSpreadModeName($0.value), $0.hits) }
        }
    }
    private func clampChipHits(_ x: Int) -> Int { max(1, min(32, x)) }
    private func notesChainStepHits(_ idx: Int, _ kind: EuclideousChainKind, chip i: Int, delta: Int) {
        edit(idx) { l in
            switch kind {
            case .order:  var c = l.notesOrderChainResolved;  guard i < c.count else { return }; c[i].hits = clampChipHits(c[i].hits + delta); l.notesOrderChain = c
            case .voices: var c = l.notesVoicesChainResolved; guard i < c.count else { return }; c[i].hits = clampChipHits(c[i].hits + delta); l.notesVoicesChain = c
            case .spread: var c = l.notesSpreadChainResolved; guard i < c.count else { return }; c[i].hits = clampChipHits(c[i].hits + delta); l.notesSpreadChain = c
            }
        }
    }
    @discardableResult private func notesChainAdd(_ idx: Int, _ kind: EuclideousChainKind) -> Int {
        var n = 0
        edit(idx) { l in
            switch kind {
            case .order:  var c = l.notesOrderChainResolved;  if c.count < 4 { c.append(EuclideousOrderChip(value: c.last?.value ?? .up, hits: 4)) }; n = c.count - 1; l.notesOrderChain = c
            case .voices: var c = l.notesVoicesChainResolved; if c.count < 4 { c.append(EuclideousVoicesChip(value: c.last?.value ?? .one, hits: 4)) }; n = c.count - 1; l.notesVoicesChain = c
            case .spread: var c = l.notesSpreadChainResolved; if c.count < 4 { c.append(EuclideousSpreadChip(value: c.last?.value ?? .together, hits: 4)) }; n = c.count - 1; l.notesSpreadChain = c
            }
        }
        return n
    }
    private func notesChainRemove(_ idx: Int, _ kind: EuclideousChainKind, chip i: Int) {
        edit(idx) { l in
            switch kind {
            case .order:  var c = l.notesOrderChainResolved;  guard c.count > 1, i < c.count else { return }; c.remove(at: i); l.notesOrderChain = c
            case .voices: var c = l.notesVoicesChainResolved; guard c.count > 1, i < c.count else { return }; c.remove(at: i); l.notesVoicesChain = c
            case .spread: var c = l.notesSpreadChainResolved; guard c.count > 1, i < c.count else { return }; c.remove(at: i); l.notesSpreadChain = c
            }
        }
    }
    private func notesChainMove(_ idx: Int, _ kind: EuclideousChainKind, chip i: Int, by d: Int) {
        let j = i + d
        edit(idx) { l in
            switch kind {
            case .order:  var c = l.notesOrderChainResolved;  guard i < c.count, j >= 0, j < c.count else { return }; c.swapAt(i, j); l.notesOrderChain = c
            case .voices: var c = l.notesVoicesChainResolved; guard i < c.count, j >= 0, j < c.count else { return }; c.swapAt(i, j); l.notesVoicesChain = c
            case .spread: var c = l.notesSpreadChainResolved; guard i < c.count, j >= 0, j < c.count else { return }; c.swapAt(i, j); l.notesSpreadChain = c
            }
        }
    }
    private func notesChainSetValue(_ idx: Int, _ kind: EuclideousChainKind, chip i: Int, order: EuclideousOrderMode? = nil, voices: EuclideousVoicesMode? = nil, spread: EuclideousSpreadMode? = nil) {
        edit(idx) { l in
            switch kind {
            case .order:  guard let v = order else { return }; var c = l.notesOrderChainResolved;  guard i < c.count else { return }; c[i].value = v; l.notesOrderChain = c
            case .voices: guard let v = voices else { return }; var c = l.notesVoicesChainResolved; guard i < c.count else { return }; c[i].value = v; l.notesVoicesChain = c
            case .spread: guard let v = spread else { return }; var c = l.notesSpreadChainResolved; guard i < c.count else { return }; c[i].value = v; l.notesSpreadChain = c
            }
        }
    }

    // MARK: - PLAY AS ROWS §7, §8 — the row pop-ups (the PLAY AS pop-up's container: title, close ✕, the selected tile outlined in the lane colour; a tile sets the chip's value, keeps its hits and closes)

    @ViewBuilder private func notesChainPopupCard(_ target: NotesChainPopupTarget, page: EuclideousPageLayout) -> some View {
        let idx = target.lane, kind = target.kind
        let accent = lane100(laneAccents[idx % max(1, laneAccents.count)])
        let line = lines[idx]
        let chips = notesChainChips(line, kind), count = chips.count
        let title = kind == .order ? "ORDER" : kind == .voices ? "VOICES" : "SPREAD"
        let card = page.lanes[idx], lb = page.laneBox
        let bodyX = card.minX + EuclideousLaneCardMetrics.inset
        let bodyY = card.minY + EuclideousLaneCardMetrics.bodyTop
        let bodyW = EuclideousLaneCardMetrics.innerWidth(cardWidth: lb.width)
        let bodyH = EuclideousLaneCardMetrics.contentAreaH(cardHeight: lb.height)
        let hits = target.chip < chips.count ? chips[target.chip].hits : 4
        let shuffleOpen = kind == .order && euclideousRowsOrderValue(line.notesOrderChain, target.chip) == .shuffle
        VStack(spacing: 0) {
            HStack(spacing: 4) {   // §A5.1: row name + dimmer position + close
                Text(title).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
                Text("\(target.chip + 1) / \(count)").font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x6E737C))
                Spacer()
                Text("\u{2715}").font(.system(size: 14, weight: .heavy)).foregroundColor(Color(hex: 0x8A909A)).frame(width: 44, height: 30).contentShape(Rectangle())
                    .onTapGesture { notesChainPopup = nil }.accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            }
            .frame(height: 30)
            ScrollView(.vertical, showsIndicators: false) {   // §A5.5: ORDER's tiles + footer + SHIFT/DRIFT overflow the small card body, so the content scrolls rather than the tiles shrinking
                VStack(spacing: 10) {
                    notesChainTileGrid(idx, kind: kind, chip: target.chip, line: line, accent: accent)
                    if count >= 2 { notesChainPopupFooter(idx, kind: kind, chip: target.chip, hits: hits, count: count, accent: accent) }   // §A5.3
                    if kind == .order { notesChainShiftDrift(idx, line, shuffle: shuffleOpen) }   // §A5.4
                }
                .padding(.top, 4)
            }
        }
        .padding(6)
        .frame(width: bodyW, height: bodyH, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0x33363D), lineWidth: 1))
        .offset(x: bodyX, y: bodyY)
        .accessibilityElement(children: .contain).accessibilityLabel("\(title), chip \(target.chip + 1) of \(count)").accessibilityAddTraits(.isModal)
    }
    /// §A5.3: the footer — HITS ‹ n › (off the chip, only with 2+ chips), ‹ › move, REMOVE (never the last).
    private func notesChainPopupFooter(_ idx: Int, kind: EuclideousChainKind, chip: Int, hits: Int, count: Int, accent: Color) -> some View {
        HStack(spacing: 8) {
            Text("HITS").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
            playAsCountStepper(value: hits) { d in notesChainStepHits(idx, kind, chip: chip, delta: d) }
            Spacer(minLength: 6)
            Text("\u{2039}").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(chip == 0 ? Color(hex: 0x4A4E57) : Color(hex: 0x8A909A)).frame(width: 34, height: 32).contentShape(Rectangle())
                .onTapGesture { guard chip > 0 else { return }; notesChainMove(idx, kind, chip: chip, by: -1); notesChainPopup = NotesChainPopupTarget(lane: idx, kind: kind, chip: chip - 1) }.accessibilityLabel("Move earlier").accessibilityAddTraits(.isButton)
            Text("\u{203A}").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(chip == count - 1 ? Color(hex: 0x4A4E57) : Color(hex: 0x8A909A)).frame(width: 34, height: 32).contentShape(Rectangle())
                .onTapGesture { guard chip < count - 1 else { return }; notesChainMove(idx, kind, chip: chip, by: 1); notesChainPopup = NotesChainPopupTarget(lane: idx, kind: kind, chip: chip + 1) }.accessibilityLabel("Move later").accessibilityAddTraits(.isButton)
            Text("REMOVE").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(accent).padding(.horizontal, 10).frame(height: 30)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(accent.opacity(0.5), lineWidth: 1)).contentShape(Rectangle())
                .onTapGesture { notesChainRemove(idx, kind, chip: chip); notesChainPopup = nil }.accessibilityLabel("Remove").accessibilityAddTraits(.isButton)
        }
    }
    /// §A5.4: the ORDER pop-up's SHIFT + DRIFT rows (folded in from the old SHIFT pop-up) under a divider; 42 % and inert while the open chip is SHUFFLE.
    private func notesChainShiftDrift(_ idx: Int, _ line: EuclidLine, shuffle: Bool) -> some View {
        let start = line.notesShiftStartResolved, driftOn = line.notesDriftOnResolved, step = line.notesDriftStepResolved
        let accent = lane100(laneAccents[idx % max(1, laneAccents.count)])
        return VStack(spacing: 10) {
            Rectangle().fill(Color(hex: 0x24262C)).frame(height: 1)
            HStack {
                Text("SHIFT").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                Spacer()
                shiftStepper(value: start, low: start == 0, high: start == 15, text: "\(start)", spoken: "Start") { d in edit(idx) { let v = max(0, min(15, start + d)); $0.notesShiftStart = v == 0 ? nil : v } }
            }
            HStack(spacing: 8) {
                Text("DRIFT").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                EuclideousRowSwitchPill(on: driftOn, accent: accent).contentShape(Rectangle()).frame(width: 44, height: 28).onTapGesture { edit(idx) { $0.notesDriftOn = driftOn ? nil : true } }
                    .accessibilityLabel("Drift").accessibilityValue(driftOn ? "on" : "off")
                Spacer()
                shiftStepper(value: step, low: step <= -8, high: step >= 8, text: "\(step >= 0 ? "+" : "")\(step)", spoken: "Drift step") { d in edit(idx) { var s = step + d; if s == 0 { s = d > 0 ? 1 : -1 }; $0.notesDriftStep = max(-8, min(8, s)) } }
                Text("EVERY PASS").font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x6E737C)).opacity(driftOn ? 1 : 0.5)
            }
        }
        .opacity(shuffle ? 0.42 : 1).allowsHitTesting(!shuffle)
    }
    @ViewBuilder private func notesChainTileGrid(_ idx: Int, kind: EuclideousChainKind, chip i: Int, line: EuclidLine, accent: Color) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: kind == .spread ? 3 : 4)
        LazyVGrid(columns: cols, spacing: 8) {
            if kind == .order {
                let cur = (i < line.notesOrderChainResolved.count) ? line.notesOrderChainResolved[i].value : .up
                ForEach(euclideousOrderTileOrder, id: \.self) { m in
                    notesChainTile(name: euclideousOrderModeName(m), selected: m == cur, accent: accent, picture: { ink in AnyView(orderTilePicture(m, ink: ink)) }) { notesChainSetValue(idx, .order, chip: i, order: m); notesChainPopup = nil }
                }
            } else if kind == .voices {
                let cur = (i < line.notesVoicesChainResolved.count) ? line.notesVoicesChainResolved[i].value : .one
                ForEach(euclideousVoicesTileOrder, id: \.self) { m in
                    notesChainTile(name: euclideousVoicesModeName(m), selected: m == cur, accent: accent, picture: { ink in AnyView(voicesTilePicture(m, ink: ink)) }) { notesChainSetValue(idx, .voices, chip: i, voices: m); notesChainPopup = nil }
                }
            } else {
                let cur = (i < line.notesSpreadChainResolved.count) ? line.notesSpreadChainResolved[i].value : .together
                ForEach(euclideousSpreadTileOrder, id: \.self) { m in
                    notesChainTile(name: euclideousSpreadModeName(m), selected: m == cur, accent: accent, picture: { ink in AnyView(spreadTilePicture(m, ink: ink)) }) { notesChainSetValue(idx, .spread, chip: i, spread: m); notesChainPopup = nil }
                }
            }
        }
    }
    /// §A5.2 · STYLE PASS consistency (2026-11-18, Paul): the ORDER/VOICES/SPREAD picker tiles take the ONE neutral selected
    /// look (STYLE PASS 1 §3.1) — selected = #DFE3EA fill with the name + picture in #0D0F14 ink, unselected = the control tone
    /// + the label grey; no outline. (It does NOT go through the shared `euclideousNotesSelLook` — the RANKS tiles keep that
    /// helper's dark lane fill, which their white sounding mark needs.) 42 tall.
    private func notesChainTile(name: String, selected: Bool, accent: Color, picture: (Color) -> AnyView, tap: @escaping () -> Void) -> some View {
        let ink = Color(hex: FourfoldSelect.switchInk(selected))   // selected #0D0F14 / unselected #B4BAC4
        return VStack(spacing: 3) {
            picture(ink).frame(height: 18)
            Text(name).font(.system(size: 10, weight: .heavy, design: .monospaced)).minimumScaleFactor(0.6).lineLimit(1).foregroundColor(ink)
        }
        .frame(maxWidth: .infinity).frame(height: 42).padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(selected))))
        .contentShape(Rectangle()).onTapGesture(perform: tap)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
    // §7.1-§7.3 the tile pictures (dots on faint lines / columns / a time spread), drawn in `ink` (§A5.2 — #1B1D22 on a selected lane tile, #8D939D otherwise). No numbers.
    private func orderTilePicture(_ m: EuclideousOrderMode, ink: Color) -> some View {
        let levels = euclideousOrderTileLevels(m)
        return Canvas { ctx, size in
            for l in 1...4 { let y = size.height * (1 - (CGFloat(l) - 0.5) / 4); var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)); ctx.stroke(p, with: .color(ink.opacity(0.3)), lineWidth: 0.5) }
            for (i, lv) in levels.enumerated() {
                let x = size.width * (CGFloat(i) + 0.5) / CGFloat(max(1, levels.count)), y = size.height * (1 - (CGFloat(lv) - 0.5) / 4)
                ctx.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)), with: .color(ink))
            }
        }
    }
    private func voicesTilePicture(_ m: EuclideousVoicesMode, ink: Color) -> some View {
        let cols = euclideousVoicesTileColumns(m)
        return Canvas { ctx, size in
            for (ci, lit) in cols.enumerated() {
                let x = size.width * (CGFloat(ci) + 0.5) / CGFloat(max(1, cols.count))
                for r in 0..<4 { let y = size.height * (1 - (CGFloat(r) + 0.5) / 4)
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)), with: .color(r < lit ? ink : ink.opacity(0.3))) }
            }
        }
    }
    private func spreadTilePicture(_ m: EuclideousSpreadMode, ink: Color) -> some View {
        let dots = euclideousSpreadTileDots(m)
        return Canvas { ctx, size in
            for d in dots { ctx.fill(Path(ellipseIn: CGRect(x: size.width * d.x - 2, y: size.height * d.y - 2, width: 4, height: 4)), with: .color(ink)) }
        }
    }
    /// §8: the SHIFT pop-up — START (0…15) and DRIFT (a row switch, a signed step −8…+8 skipping 0, EVERY PASS).
    @ViewBuilder private func notesShiftPopupCard(_ lane: Int, box: CGSize) -> some View {
        let accent = lane100(laneAccents[lane % max(1, laneAccents.count)])
        let line = lines[lane]
        let start = line.notesShiftStartResolved, driftOn = line.notesDriftOnResolved, step = line.notesDriftStepResolved
        let cardW = min(box.width - 2 * sp16, 460)
        VStack(spacing: 14) {
            HStack {
                Text("SHIFT").font(.system(size: 15, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
                Spacer()
                Text("\u{2715}").font(.system(size: 15, weight: .heavy)).foregroundColor(Color(hex: 0x8A909A)).frame(width: 30, height: 30).contentShape(Rectangle()).onTapGesture { notesShiftPopup = nil }.accessibilityLabel("Close")
            }
            HStack {
                Text("START").font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                Spacer()
                shiftStepper(value: start, low: start == 0, high: start == 15, text: "\(start)", spoken: "Start") { d in edit(lane) { $0.notesShiftStart = max(0, min(15, start + d)) == 0 ? nil : max(0, min(15, start + d)) } }
            }
            HStack(spacing: 8) {
                Text("DRIFT").font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                EuclideousRowSwitchPill(on: driftOn, accent: accent).contentShape(Rectangle()).frame(width: 44, height: 28).onTapGesture { edit(lane) { $0.notesDriftOn = driftOn ? nil : true } }
                    .accessibilityLabel("Drift").accessibilityValue(driftOn ? "on" : "off")
                Spacer()
                shiftStepper(value: step, low: step <= -8, high: step >= 8, text: "\(step >= 0 ? "+" : "")\(step)", spoken: "Drift step") { d in
                    edit(lane) { var s = step + d; if s == 0 { s = d > 0 ? 1 : -1 }; $0.notesDriftStep = max(-8, min(8, s)) }
                }
                Text("EVERY PASS").font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x6E737C)).opacity(driftOn ? 1 : 0.5)
            }
        }
        .padding(16).frame(width: cardW)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: FourfoldStyle.card)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0x33363D), lineWidth: 1))
        .frame(width: box.width, height: box.height).accessibilityAddTraits(.isModal)
    }
    private func shiftStepper(value: Int, low: Bool, high: Bool, text: String, spoken: String, onStep: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 4) {
            Text("\u{2039}").font(.system(size: 14, weight: .heavy, design: .monospaced)).foregroundColor(low ? Color(hex: 0x4A4E57) : Color(hex: 0x8A909A)).frame(width: 30, height: 34).contentShape(Rectangle()).onTapGesture { onStep(-1) }
            Text(text).font(.system(size: 14, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).frame(minWidth: 30)
            Text("\u{203A}").font(.system(size: 14, weight: .heavy, design: .monospaced)).foregroundColor(high ? Color(hex: 0x4A4E57) : Color(hex: 0x8A909A)).frame(width: 30, height: 34).contentShape(Rectangle()).onTapGesture { onStep(1) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityValue(text).accessibilityAdjustableAction { d in onStep(d == .increment ? 1 : -1) }
    }

    // MARK: - PLAY AS SEQUENCE (ferry 2026-11-08) — a row of (mode, hit-count) chips opening the page-level mode pop-up
    /// §2: the chip sequence — a horizontally-scrolling row of mode chips with "THEN" between them and a [+] at the end; a chip's mode opens the pop-up, its ‹ › arrows step the count. An empty sequence shows "+ ADD MODE".
    private func playAsSequenceRow(_ idx: Int, _ line: EuclidLine, accent: Color, size: CGSize) -> some View {
        let empty = line.notesPlaySeq?.isEmpty == true
        let seq = line.notesPlaySeqResolved
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if empty {
                    playAsAddButton(idx, accent: accent, wide: true)
                } else {
                    ForEach(Array(seq.enumerated()), id: \.offset) { i, step in
                        if i > 0 { Text("THEN").font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x6E737C)).accessibilityHidden(true) }
                        playAsChip(idx, chip: i, step: step, accent: accent)
                    }
                    playAsAddButton(idx, accent: accent, wide: false)
                }
            }
            .frame(height: size.height, alignment: .center)
            .padding(.horizontal, 2)
        }
        .frame(width: size.width, height: size.height, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
    /// One chip: [MODE] (a tap opens the pop-up) [‹ N ›] (the count in HITS, the CHANCE / CANON DELAY arrows).
    private func playAsChip(_ idx: Int, chip i: Int, step: EuclideousPlayStep, accent: Color) -> some View {
        HStack(spacing: 4) {
            Text(step.mode.rawValue).font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.5).lineLimit(1)
                .foregroundColor(patternSelectedText)
                .contentShape(Rectangle())
                .onTapGesture { closeAllOtherOverlays(); playAsPopup = PlayAsPopupTarget(lane: idx, chip: i) }   // one overlay at a time (§ like every other open path)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Play as \(step.mode.rawValue.lowercased()), chip \(i + 1), lane \(idx + 1)")
                .accessibilityValue(euclideousNotesWayDescriptions[step.mode] ?? "")
                .accessibilityHint("Opens the modes")
                .accessibilityAddTraits(.isButton)
            playAsCountStepper(value: step.hits) { delta in
                edit(idx) { var s = $0.notesPlaySeqResolved; guard i < s.count else { return }
                    s[i].hits = max(EuclideousPlayStep.minHits, min(EuclideousPlayStep.maxHits, s[i].hits + delta)); $0.notesPlaySeq = s }
            }
        }
        .padding(.horizontal, 8).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 7).fill(lane20(accent)))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(lane100(accent), lineWidth: 1))
    }
    /// ‹ value › HITS — the CHANCE / CANON DELAY glyphs (U+2039 / U+203A, 13 pt heavy mono, #8A909A), each in an 18 pt tap zone.
    private func playAsCountStepper(value: Int, onStep: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 3) {
            Text("\u{2039}").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                .frame(width: 18, height: 30).contentShape(Rectangle()).onTapGesture { onStep(-1) }
            Text("\(value)").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(patternSelectedText).frame(minWidth: 14)
            Text("\u{203A}").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                .frame(width: 18, height: 30).contentShape(Rectangle()).onTapGesture { onStep(1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hits").accessibilityValue("\(value)")
        .accessibilityAdjustableAction { d in onStep(d == .increment ? 1 : -1) }
    }
    /// §2: [+] appends a mode (default CHORD) to the end and opens the pop-up on it; with no modes it is a single "+ ADD MODE".
    private func playAsAddButton(_ idx: Int, accent: Color, wide: Bool) -> some View {
        Text(wide ? "+ ADD MODE" : "+").font(.system(size: wide ? 11 : 15, weight: .heavy, design: .monospaced)).tracking(0.5).lineLimit(1)
            .foregroundColor(patternUnselectedText)
            .padding(.horizontal, wide ? 12 : 0).frame(width: wide ? nil : 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 7).fill(patternUnselectedFill))
            .contentShape(Rectangle())
            .onTapGesture {
                var newIndex = 0
                edit(idx) { var s = ($0.notesPlaySeq?.isEmpty == true) ? [] : $0.notesPlaySeqResolved
                    s.append(EuclideousPlayStep()); newIndex = s.count - 1; $0.notesPlaySeq = s }
                closeAllOtherOverlays(); playAsPopup = PlayAsPopupTarget(lane: idx, chip: newIndex)   // one overlay at a time
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Add a mode, lane \(idx + 1)").accessibilityAddTraits(.isButton)
    }
    /// §3: the mode pop-up — title PLAY AS, subtitle, close ✕, and the 13 modes in four columns (`euclideousNotesWayOrder`), each with its name and capital subtitle. The chip's current mode is outlined in the lane colour;
    /// a tap sets that chip's mode (one undo step, keeping the count) and closes. Centred over the lane block; the scrim behind it closes without changing anything.
    @ViewBuilder private func playAsPopupCard(_ target: PlayAsPopupTarget, box: CGSize) -> some View {
        let accent = lane100(laneAccents[target.lane % max(1, laneAccents.count)])
        let current: EuclidNotesPlayAs = {
            guard target.lane < lines.count else { return .chord }
            let s = lines[target.lane].notesPlaySeqResolved
            return target.chip < s.count ? s[target.chip].mode : .chord
        }()
        let cardW = min(box.width - 2 * sp16, 460)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PLAY AS").font(.system(size: 15, weight: .heavy, design: .monospaced)).tracking(1).foregroundColor(Color(hex: 0xF2F4F7))
                    Text("YOUR LIT NOTES, HIT BY HIT").font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.5).foregroundColor(Color(hex: 0x8A909A))
                }
                Spacer()
                Text("\u{2715}").font(.system(size: 14, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .frame(width: 30, height: 30).contentShape(Rectangle()).onTapGesture { playAsPopup = nil }
                    .accessibilityElement(children: .ignore).accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            }
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(euclideousNotesWayOrder, id: \.self) { way in
                    let sel = way == current
                    VStack(spacing: 3) {
                        Text(way.rawValue).font(.system(size: 12, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.65).foregroundColor(Color(hex: 0xF2F4F7))
                        Text(euclideousNotesWayDescriptions[way] ?? "").font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(0.3).lineLimit(1).minimumScaleFactor(0.55).foregroundColor(Color(hex: 0x8A909A))
                    }
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x24262C)))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(sel ? accent : Color(hex: 0x33363D), lineWidth: sel ? 2 : 1))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if way != current {   // re-selecting the current mode is not an edit (a migrated nil lane would otherwise materialise an identical-sounding array and record a dead undo step — the retired picker guarded the same way)
                            edit(target.lane) { var s = $0.notesPlaySeqResolved; guard target.chip < s.count else { return }; s[target.chip].mode = way; $0.notesPlaySeq = s }
                        }
                        playAsPopup = nil
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(euclideousNotesWayAccessibilityLabel(way))
                    .accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .padding(16).frame(width: cardW)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: FourfoldStyle.card)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0x33363D), lineWidth: 1))
        .frame(width: box.width, height: box.height)   // centre the card over the lane block
        .accessibilityElement(children: .contain).accessibilityLabel("Play as").accessibilityAddTraits(.isModal)
    }

    // MARK: - Per-lane EUCLID MASK (Paul 2026-10-07, §2.7 — pattern/transport; real effect added 2026-10-10
    // "modes and settings" ferry; step-bar fixed 2026-10-11, see `maskStepBar`'s own doc comment)




    // RHYTHM GESTURE CONTROLS (Paul 2026-10-14) — the main step-box row's own drag, re-wired onto this
    // lane's REAL pulses/rotate (not its mask's). Unlike MASK's direct `pulses+d`/`(rotate-d)%n` mutation,
    // the SINGLE-lane path routes through `euclideousSliderCommit` — the SAME function the RHYTHM tab's own
    // HITS/OFFSET sliders call — so a hand-edited (`customHits`) pattern rebuilds/round-trips identically
    // regardless of which control you drag, and OFFSET can't disagree with the slider's own just-fixed
    // drag-direction mirror (`euclideousSliderRange`/`Commit`'s `.offset` cases display/commit `(n-rotate)
    // %n`, not raw rotate — see those functions' own doc comments). `rhythmGestureSnapshot[idx]` is the line
    // as it stood at gesture-START (captured once by `euclideousRhythmDragState` below), so dragging back to
    // the start reproduces the exact original pattern, exactly like the slider's own touch-down snapshot.
    private func euclideousApplyRhythmX(_ idx: Int, _ d: Int) {
        let snap = rhythmGestureSnapshot[idx] ?? (idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all))
        rhythmOffsetAccum[idx] += d   // d > 0 = rightward drag (EuclidGesturePad's own established convention)
        let base = euclideousSliderRange(.offset, snap).value   // the snapshot's own DISPLAYED (mirrored) offset, not raw rotate
        edit(idx) { l in euclideousSliderCommit(.offset, &l, snapshot: snap, newValue: base + Double(rhythmOffsetAccum[idx])) }
    }
    private func euclideousApplyRhythmY(_ idx: Int, _ d: Int) {
        let snap = rhythmGestureSnapshot[idx] ?? (idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all))
        rhythmHitsAccum[idx] += d   // d > 0 = upward drag (matches MASK's own onHitsDelta convention exactly)
        edit(idx) { l in euclideousSliderCommit(.hits, &l, snapshot: snap, newValue: Double(snap.pulses + rhythmHitsAccum[idx])) }
    }
    // EUCLID FROM (Paul 2026-11-23): a FOLLOWER's own strip gestures (comet row + MIX strip) must edit what it FOLLOWS, exactly as the
    // EUCLID tab's steppers already do — HITS (density, drag up/down) and STEPS (pinch) write the ROOT (`euclideousEuclidRoot`), OFFSET
    // (drag left/right) writes this follower's RELATIVE offset `euclidFromOffset` (kept as the per-follower phase control, Paul's choice).
    // Before this, the strip routed every gesture through `euclideousRhythmGestureTarget`, which only knows the ANSWER borrow, so a
    // FROM-follower edited its OWN (hidden) fields and nothing moved. Non-follower / ANSWER-borrow ⇒ the old target ⇒ unchanged.
    /// The lane a strip's HITS / STEPS gesture edits: the EUCLID FROM root if following, else the ANSWER borrow target, else self.
    private func euclidStripRhythmTarget(_ idx: Int) -> Int {
        let root = euclideousEuclidRoot(lines, idx).root
        return root != idx ? root : euclideousRhythmGestureTarget(lane: idx, lines: lines)
    }
    /// A strip's OFFSET (horizontal drag). A FROM-follower writes its RELATIVE offset (the field the EUCLID tab's OFFSET slider writes
    /// while following, §6.3); everyone else writes `rotate` through the usual path. Snapshot/accum live in THIS lane's own slot (its
    /// HITS/STEPS target is a DIFFERENT lane while following, so the slots never collide).
    private func euclidStripOffsetDelta(_ idx: Int, _ d: Int) {
        guard euclideousEuclidRoot(lines, idx).root != idx else { euclideousApplyRhythmX(euclideousRhythmGestureTarget(lane: idx, lines: lines), d); return }
        let n = max(2, euclideousEffectiveEuclid(lines, idx).steps)
        let base = rhythmGestureSnapshot[idx]?.euclidFromOffsetResolved ?? (idx < lines.count ? lines[idx].euclidFromOffsetResolved : 0)
        rhythmOffsetAccum[idx] += d
        let target = max(0, min(n - 1, base + rhythmOffsetAccum[idx]))
        if idx < lines.count, target != lines[idx].euclidFromOffsetResolved { edit(idx) { $0.euclidFromOffset = target } }
    }
    /// Capture / clear a strip gesture's drag-start state. A FROM-follower needs BOTH the ROOT's snapshot (HITS/STEPS) and its OWN
    /// (the relative-offset base); a non-follower just the one target's.
    private func euclidStripDragState(_ idx: Int, _ point: CGPoint?) {
        euclideousRhythmDragState(euclidStripRhythmTarget(idx), point)   // HITS/STEPS target (root / ANSWER partner / self)
        guard euclideousEuclidRoot(lines, idx).root != idx else { return }
        if point == nil { rhythmGestureSnapshot[idx] = nil; rhythmOffsetAccum[idx] = 0; rhythmHitsAccum[idx] = 0 }
        else if rhythmGestureSnapshot[idx] == nil { rhythmGestureSnapshot[idx] = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all); rhythmOffsetAccum[idx] = 0; rhythmHitsAccum[idx] = 0 }
    }
    // ALL-LANES 2-finger variants — mirror MASK's own SIMPLER, direct-mutation model (no edited-pattern
    // rebuild awareness here), a disclosed scope trade-off: a hand-edited lane caught by an all-lanes bump
    // keeps its OLD customHits shape, padded/truncated against the new pulse count by the existing render-
    // side `customHitsResolved` bounds-check rather than cleanly rebuilt — matching how every OTHER bulk/
    // all-lanes gesture on this page already treats `customHits` (none of them are rebuild-aware either).
    // A FOLLOWing lane's own OFFSET applies ON TOP of its partner's pattern, and the partner is in this "all lanes" set too — so
    // shifting both would shift the follower TWICE. A follower inherits the move through its partner instead.
    private func euclideousApplyAllRhythmX(_ d: Int) {
        // §2.5: the all-lanes drag is also an OFFSET writer — stores the displayed (mirrored) offset too.
        onEdit { lines in for i in lines.indices where euclideousRhythmBorrowPartner(lane: i, lines: lines) == nil {
            let n = max(2, min(16, lines[i].steps)); lines[i].rotate = ((lines[i].rotate - d) % n + n) % n
            let r = ((lines[i].rotate % n) + n) % n; lines[i].offsetRequested = (n - r) % n
        } }
    }
    private func euclideousApplyAllRhythmY(_ d: Int) {
        // §2.5: the all-lanes drag is also a HITS writer — stores what was actually asked for too.
        onEdit { lines in for i in lines.indices {
            let n = max(2, min(16, lines[i].steps)); let target = max(0, min(n, lines[i].pulses + d))
            // a hand-edited pattern (tap a step) keeps its shape: hits are added in the widest gap / taken from the most crowded spot, like the HITS slider's rebuild
            if let custom = lines[i].customHitsResolved(n) { lines[i].customHits = euclidRebuildPattern(custom, targetCount: target) }
            lines[i].pulses = target
            lines[i].hitsRequested = lines[i].pulses
        } }
    }
    /// Captures the gesture-start snapshot ONCE (the first non-nil point of a NEW gesture — `onDragState`
    /// reports a non-nil point on every `.changed` tick, so a naive "always capture" would silently re-
    /// freeze the snapshot every tick, breaking the round-trip-to-start guarantee `euclideousSliderCommit`'s
    /// own HITS rebuild depends on) and clears all gesture state at gesture-end (nil point).
    private func euclideousRhythmDragState(_ idx: Int, _ point: CGPoint?) {
        guard point != nil else {
            rhythmGestureSnapshot[idx] = nil
            rhythmHitsAccum[idx] = 0; rhythmOffsetAccum[idx] = 0
            return
        }
        if rhythmGestureSnapshot[idx] == nil {
            rhythmGestureSnapshot[idx] = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
            rhythmHitsAccum[idx] = 0; rhythmOffsetAccum[idx] = 0
        }
    }

    /// The real backing view for `maskNumericChip` — a dedicated struct so the drag gesture can hold its own
    /// `@State lastSteps`, tracking how many whole steps this ONE in-flight drag has already applied. Without
    /// this, `onChanged`'s cumulative translation would re-report the full step count on every tick and the
    /// value would run away (e.g. a drag sitting past the 2nd step boundary would re-apply +2 dozens of times
    /// a second, not once) — `lastSteps` makes each call report only the NEW increment since last reported,
    /// then resets to 0 at `.onEnded` so the next drag starts counting from zero again.
    private struct MaskDragChip: View {
        let label: String
        let value: String
        let width: CGFloat
        let height: CGFloat
        let ptPerStep: CGFloat
        let onDrag: (Int) -> Void
        let onDoubleTap: () -> Void
        @State private var lastSteps: Int = 0
        var body: some View {
            VStack(spacing: 1) {
                Text(label).font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(.white.opacity(0.5)).lineLimit(1)
                Text(value).font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(.white.opacity(0.85)).lineLimit(1)
            }
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { g in
                        let steps = Int((-g.translation.height / ptPerStep).rounded())
                        let delta = steps - lastSteps
                        if delta != 0 { lastSteps = steps; onDrag(delta) }
                    }
                    .onEnded { _ in lastSteps = 0 }
            )
            .onTapGesture(count: 2, perform: onDoubleTap)
        }
    }
    /// The MODE picker (§4: "a picker of the 11 modes, grouped: Thinning... Thickening... Pitch... Dynamics").
    /// Same scrim+centred-card shape as `ratePopupCard` above.
    private func maskModePopupCard(_ idx: Int) -> some View {
        let accent = laneAccents[idx % laneAccents.count]
        let groups: [(String, [MaskMode])] = [
            ("THINNING", [.mute, .pause]),
            ("THICKENING", [.ratchet, .repeatNote, .chord]),
            ("PITCH", [.oct, .mirror, .leap, .climb]),
            ("DYNAMICS", [.accent, .swell]),
        ]
        let current = idx < lines.count ? lines[idx].maskResolved.modeResolved : .mute
        return VStack(alignment: .leading, spacing: 10) {
            Text("LANE \(idx + 1) MASK MODE").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(.white.opacity(0.6))
            ForEach(groups, id: \.0) { title, modes in
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                    HStack(spacing: 4) {
                        ForEach(modes, id: \.self) { mo in
                            let on = current == mo
                            Text(mo.rawValue).font(.system(size: 11, weight: .heavy, design: .monospaced))
                                .foregroundColor(on ? Color(hex: FourfoldStyle.selectedInk) : .white.opacity(0.6)).lineLimit(1)
                                .frame(maxWidth: .infinity).frame(height: 32)
                                .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color(hex: FourfoldStyle.selectedFill) : Color.white.opacity(0.08)))   // STYLE PASS 1 §3.1 (the off row-fill is the menu's own, left — findings §13)
                                .contentShape(Rectangle())
                                .onTapGesture { editMask(idx) { $0.mode = mo }; maskModePopupLane = nil }
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 300)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.1, green: 0.11, blue: 0.13)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.18), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 8)
    }

    // MARK: - LISTEN TAB (ferry 2026-10-14, "the LISTEN tab (lane relationships)", RATIFIED) — §1-§4.
    // Three independent rows (RHYTHM/PITCH/LEVEL), each a row label + mode buttons + a partner button,
    // plus a 4-stepper details row. §3's own literal pixel layout is reproduced at the page's own 326pt
    // reference width (`fullWidth`) the same way every OTHER tab on this page already does (e.g.
    // `patternControlBlock`'s own literal `80`/`38` constants) — proportional only where the spec's own
    // numbers already express a width split (the mode-button group), fixed where the spec gives a fixed
    // width (the 13pt label, the 44pt partner button).

    private func listenModeButton(name: String, hint: String, lit: Bool, width: CGFloat, height: CGFloat, accent: Color, action: @escaping () -> Void) -> some View {
        // `.minimumScaleFactor` removed on both lines (adversarial-review fix) — this page's own standing
        // rule is "truncate, never shrink"; every name/hint pair here fits the 84.67pt/128.5pt button
        // widths at 11pt/10pt comfortably (the longest hint, "QUIETER WITH IT", is well under 128.5pt).
        VStack(spacing: 3) {
            Text(name).font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.5)
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(lit))).lineLimit(1)
            Text(hint).font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(lit ? Color(hex: FourfoldStyle.selectedInk) : Color(hex: 0x8A909A)).lineLimit(1)   // STYLE PASS 1 §3.1: the hint reads as ink on the selected fill (was #DFE3EA on lane20)
        }
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldSelect.switchFill(lit))))
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        // §10: one of a row of exclusive choices — label + hint read together, SELECTED when lit (matches
        // `notesToggle`'s own accessibility shape elsewhere on this page).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name.capitalized), \(hint.lowercased())")
        .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
    }
    /// §3's own ANY glyph: "a circle split into four quarters (red, blue, yellow, green, clockwise from
    /// the top)." Four quarter-pie wedges via `Path`, each a plain 90° arc from the lane's own accent.
    // LISTEN REBUILT (2026-10-23): `listenAnyDot`/`listenPartnerButton`/`listenPartnerPopupCard` deleted —
    // no ANY option and no partner popup in the new single-source model (§2.1 picks the one shared source
    // inline, via chips, on the FOLLOW row below).
    /// §3's own details-row stepper — fill `#2a2d34`, radius 7, 16pt ‹/› zones, label(10pt)/value(13pt
    /// heavy) centred 2pt apart. §3: "A stepper whose mode isn't lit is drawn at 42% opacity and doesn't
    /// respond."
    private func listenStepper(_ label: String, value: String, enabled: Bool, width: CGFloat, height: CGFloat, onDec: @escaping () -> Void, onInc: @escaping () -> Void) -> some View {
        // §2.3: "− and + are at least 44 × 44 hit areas" — the drawn glyph stays its visual 16pt width (the
        // panel is too narrow to draw it at 44pt without crowding the value out), but the TAP target
        // extends invisibly to 44×44, centred on the glyph — the same overflow-hit-area technique the
        // RHYTHM tab's own restart buttons already use (adversarial-review fix: this was 16×height before).
        let padH: CGFloat = max(0, 44 - 16) / 2, padV: CGFloat = max(0, 44 - height) / 2
        let tapRect = CGRect(x: -padH, y: -padV, width: 16 + padH * 2, height: height + padV * 2)
        return HStack(spacing: 0) {
            Text("‹").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                .frame(width: 16, height: height)
                .contentShape(Rectangle().path(in: tapRect)).onTapGesture { if enabled { onDec() } }
            VStack(spacing: 2) {
                Text(label).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                // `.minimumScaleFactor` removed (adversarial-review fix) — every value this stepper shows
                // (UNISON/−7TH.../100%/MUTE/MOVE) fits its 79.25pt width at 13pt comfortably.
                Text(value).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            Text("›").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                .frame(width: 16, height: height)
                .contentShape(Rectangle().path(in: tapRect)).onTapGesture { if enabled { onInc() } }
        }
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldStyle.control)))
        .opacity(enabled ? 1 : 0.42)
    }
    /// §6's own INTERVAL naming table — KEY source names it diatonically; CHORD/MIDI IN show the bare
    /// signed pool-step count.
    // LISTEN REBUILT (ferry 2026-10-23, "Fourfold Listen Tab") — §2/§6. REPLACES the whole old
    // listenTabContent/listenIntervalText/toggleListen* block above: one shared source lane for the tab
    // (§2.1's FOLLOW row), RHYTHM (OWN/COPY/FILL, §2.2-§2.3), PITCH (OWN/SHADOW/ECHO/AVOID, §2.4-§2.5),
    // footer (§2.6). `listenModeButton`/`listenStepper` (above) are reused as-is.

    /// §6.1: INTERVAL's value text — "UNISON", "3RD UP", "5TH DOWN". Unconditional now (not keyed off the
    /// lane's own SOURCE mode, unlike the old pool-step wording) — INTERVAL always names a scale degree in
    /// the header's own key, per §6.1-§6.2's general chromatic-note mover.
    private func listenIntervalText(_ v: Int) -> String {
        let names = ["UNISON", "2ND", "3RD", "4TH", "5TH", "6TH", "7TH"]
        if v == 0 { return "UNISON" }
        return "\(names[min(6, abs(v))]) \(v > 0 ? "UP" : "DOWN")"
    }
    /// §3.7: FEEL's value text — "ON TIME" at 0, otherwise the existing TILT readout's own percent wording.
    private func listenFeelText(_ feel: Double) -> String {
        let pct = Int((feel * 100).rounded())
        return pct == 0 ? "ON TIME" : (pct > 0 ? "+\(pct)%" : "−\(-pct)%")
    }
    /// §3.6: DELAY's value text — "0 STEPS" at default, "1 STEP" singular.
    private func listenDelayText(_ n: Int) -> String { n == 1 ? "1 STEP" : "\(n) STEPS" }
    /// §2.1: one FOLLOW-row chip — a 9pt dot in the target lane's own colour, then its number. Selected
    /// (this lane's own source): "LANE n", the selected look in the SOURCE's colour. Disabled (the target
    /// already follows THIS lane, directly or through a chain): no fill, 1pt dashed border, muted text,
    /// "FOLLOWS YOU" — tapping it does nothing.
    private func listenFollowChip(_ idx: Int, target: Int, selected: Bool, disabled: Bool, width: CGFloat, height: CGFloat) -> some View {
        let targetAccent = laneAccents[target % laneAccents.count]
        return HStack(spacing: 4) {
            Circle().fill(disabled ? Color.clear : lane100(targetAccent)).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 0) {
                Text(selected ? "LANE \(target + 1)" : "\(target + 1)").font(.system(size: 10, weight: .heavy, design: .monospaced)).lineLimit(1)
                if disabled { Text("ANSWERS YOU").font(.system(size: 10, weight: .bold, design: .monospaced)).lineLimit(1) }   // AMENDMENT 1 §1.2
            }
        }
        .foregroundColor(disabled ? Color(hex: 0x7C828D) : (selected ? patternSelectedText : patternUnselectedText))
        .frame(maxWidth: .infinity).frame(height: height)
        // §2.1: a disabled chip is "no fill" — not the same opaque fill a normal unselected chip gets
        // (adversarial-review fix: this used `patternUnselectedFill` for both).
        .background(RoundedRectangle(cornerRadius: 7).fill(selected ? lane20(targetAccent) : (disabled ? Color.clear : patternUnselectedFill)))
        .overlay(RoundedRectangle(cornerRadius: 7)
            .strokeBorder(selected ? lane100(targetAccent) : (disabled ? Color(hex: 0x3A3E47) : Color.clear),
                          style: StrokeStyle(lineWidth: 1, dash: disabled ? [3, 2] : [])))
        .contentShape(Rectangle())
        .onTapGesture {
            guard !disabled else { return }
            onEdit { lines in
                guard idx < lines.count else { return }
                lines[idx].listenSource = target
                // ANSWER v2 §3.1/§3.4: FOLLOW drives TRADE — a trading lane retargets to its new source (SWAP: old answerer off, new source paired; BORROW: borrow from the new source). `.with` is the retarget primitive.
                if lines[idx].answerTradeOnResolved { lines = euclideousApplyTradeEdit(lines, lane: idx, edit: .with(target)) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(disabled ? "Lane \(target + 1) answers you" : "With lane \(target + 1)")   // AMENDMENT 1 §5.1
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    /// §2.1: the whole FOLLOW row — label, then one chip per other lane.
    private func listenFollowRow(_ idx: Int, _ line: EuclidLine, fullWidth: CGFloat, height: CGFloat) -> some View {
        let labelW: CGFloat = 50, gap: CGFloat = 4
        let chipW = max(1, (fullWidth - labelW - gap * 3) / 3)
        let source = line.listenSourceResolved(ownLane: idx)
        let sources: [Int?] = (0..<4).map { i in
            let L = i < lines.count ? lines[i] : EuclidLine()
            return euclideousListenIsFollowing(rhythm: L.listenRhythmResolved, pitch: L.listenPitchResolved) ? L.listenSourceResolved(ownLane: i) : nil
        }
        let disabled = euclideousListenDisabledSources(lane: idx, sources: sources)
        return HStack(spacing: gap) {
            Text("WITH").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)   // AMENDMENT 1 §1.1: FOLLOW → WITH (trading isn't following)
            ForEach((0..<4).filter { $0 != idx }, id: \.self) { target in
                listenFollowChip(idx, target: target, selected: source == target, disabled: disabled.contains(target), width: chipW, height: height)
            }
        }
        .frame(width: fullWidth, height: height)
    }
    // MARK: - ANSWER TAB (ferry 2026-11-02; LISTEN renamed — the code keeps its `listen*` names) — FOLLOW · RHYTHM · PITCH [panel] · TRADE · [CYCLE]

    private var answerOffFill: Color { Color(hex: 0x24262C) }
    private var answerOffText: Color { Color(hex: 0x7C828D) }
    /// §3.1: the row's label cell IS its switch — the label over a 26 × 14 pill, leading-aligned, 3 apart. On: track lane100 at 35 % with a 1 pt lane100 border and the knob lane100 at the trailing end. Off: track #2A2D34, border #3A3E47,
    /// knob #7C828D at the leading end. The knob moves at once. The touch target is the whole cell, at least 44 tall (it reaches past a 30 pt row into the gaps). The label keeps the page's label colour (#8A909A; the ferry says #AAB0BA — source wins on an existing value).
    private func answerSwitchCell(name: String, spoken: String, on: Bool, accent: Color, width: CGFloat, height: CGFloat, toggle: @escaping () -> Void) -> AnyView {
        let tapH = max(44, height), padV = (tapH - height) / 2
        return AnyView(VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
            EuclideousRowSwitchPill(on: on, accent: lane100(accent), width: 26, height: 14)   // RESTART UNITS: the pill is shared with the restart editor's switches (34 × 20); drawn here exactly as before
        }
        .frame(width: width, height: height, alignment: .leading)
        .contentShape(Rectangle().path(in: CGRect(x: 0, y: -padV, width: width, height: tapH)))
        .onTapGesture(perform: toggle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)   // "Rhythm, lane 2" — the lane is part of the name (§12.1 says "Rhythm"; four cards each carry the switch, and the strip's own RHYTHM segment is a button of that exact name)
        .accessibilityValue(on ? "on" : "off")
        .accessibilityAddTraits(.isButton)
        .ringToggleTrait())
    }
    /// §2.8 / §3.2–§3.3: a mode button. Row on: the selected look (lane-20 fill, 1 pt lane100 border, full-strength text) or the unselected look (#2A2D34, muted text). Row OFF: every button draws #24262C with no border and #7C828D text — except
    /// the REMEMBERED mode, which keeps a 1 pt border in lane100 at 35 %. The off look stays touchable: a tap selects the mode and switches the row on.
    private func answerModeButton(name: String, hint: String, selected: Bool, rowOn: Bool, spoken: String, width: CGFloat, height: CGFloat, accent: Color, paused: Bool = false, action: @escaping () -> Void) -> AnyView {
        let lit = rowOn && selected
        // STYLE PASS 1 §3.1: lit = #DFE3EA/#0D0F14, no border (was lane20 + lane100 border). The row-OFF remembered-mode
        // outline (lane100 @ 35 %) is a STATE stroke (selected-while-inactive) and stays (§2.6, findings §13).
        let border: Color = !rowOn && selected ? lane100(accent).opacity(0.35) : .clear
        return AnyView(VStack(spacing: 3) {
            Text(name).font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.5)
                .foregroundColor(!rowOn ? answerOffText : Color(hex: FourfoldSelect.switchInk(lit))).lineLimit(1)
            Text(hint).font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(!rowOn ? answerOffText : (lit ? Color(hex: FourfoldStyle.selectedInk) : Color(hex: 0x8A909A))).lineLimit(1)
        }
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 7).fill(!rowOn ? answerOffFill : Color(hex: FourfoldSelect.switchFill(lit))))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(border, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityValue(paused ? "paused by trade" : "")   // §9.4
        .accessibilityHint(paused ? "Turns trade off" : "")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton))
    }
    /// ANSWER v2 §2.2: the CYCLE button — a 20 × 14 tile (radius 4) with the "repeat" loop glyph at 9 pt, centred, that sits BESIDE the switch in the label cell (it left the mode columns, §2.5). Flag set + row on: fill lane100 @ 35 %, 1 pt lane100 border,
    /// glyph lane100. Flag clear: fill #2A2D34, no border, glyph #7C828D. Flag set + row off: the flag-clear look plus a 1 pt lane100 @ 35 % border. A tap toggles the flag whether the row is on or off; it never toggles the row (§2.3). Visual only — the hit area is the label cell's right zone (§2.4).
    private func answerCycleTile(cycleOn: Bool, rowOn: Bool, accent: Color) -> AnyView {
        let lit = rowOn && cycleOn
        // STYLE PASS 1 §3.2: lit = the selected pair, no border (was lane100@35 fill + lane100 border); the set-while-row-off
        // outline stays as the remembered-state stroke (§2.6).
        let fill = Color(hex: FourfoldSelect.switchFill(lit))
        let glyph: Color = lit ? Color(hex: FourfoldStyle.selectedInk) : Color(hex: 0x7C828D)
        let border: Color = !rowOn && cycleOn ? lane100(accent).opacity(0.35) : .clear
        return AnyView(Image(systemName: "repeat").font(.system(size: 9, weight: .heavy)).foregroundColor(glyph)
            .frame(width: 20, height: 14)
            .background(RoundedRectangle(cornerRadius: 4).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(border, lineWidth: 1)))
    }
    /// ANSWER v2 §2.1 / §2.4: a RHYTHM / PITCH label cell — the label, then 3 below a row of [switch pill, sp4, CYCLE tile], leading-aligned. TWO non-overlapping hit areas, each ≥ 44 tall (reaching into the row's gaps), split at the sp4 gap:
    /// the switch's zone (the left ~28 pt, carrying the label above it) and the CYCLE tile's (the right). REPORTED FLOOR (§13.3): the 50 pt label column cannot give both zones 44 pt of WIDTH — they are 44 pt TALL, 28 / 22 pt wide.
    private func answerLabelCellWithCycle(name: String, spoken: String, on: Bool, cycleOn: Bool, cycleSpoken: String, accent: Color, width: CGFloat, height: CGFloat, paused: Bool = false,
                                          toggleRow: @escaping () -> Void, toggleCycle: @escaping () -> Void) -> AnyView {
        let tapH = max(44, height), padV = (tapH - height) / 2, split: CGFloat = 28
        func val(_ s: Bool) -> String { (s ? "on" : "off") + (paused ? ", paused by trade" : "") }   // §9.4
        return AnyView(VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
            HStack(spacing: 4) {
                EuclideousRowSwitchPill(on: on, accent: lane100(accent), width: 26, height: 14)
                answerCycleTile(cycleOn: cycleOn, rowOn: on, accent: accent)
            }
        }
        .frame(width: width, height: height, alignment: .leading)
        .overlay(alignment: .topLeading) {
            HStack(spacing: 0) {
                Color.clear.frame(width: split, height: tapH).contentShape(Rectangle()).onTapGesture(perform: toggleRow)
                    .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityValue(val(on)).accessibilityHint(paused ? "Turns trade off" : "").accessibilityAddTraits(.isButton).ringToggleTrait()
                Color.clear.frame(width: max(0, width - split), height: tapH).contentShape(Rectangle()).onTapGesture(perform: toggleCycle)
                    .accessibilityElement(children: .ignore).accessibilityLabel(cycleSpoken).accessibilityValue(val(cycleOn)).accessibilityHint(paused ? "Turns trade off" : "").accessibilityAddTraits(.isButton).ringToggleTrait()
            }
            .offset(y: -padV)
        })
    }
    /// ANSWER v2 §1.2 + AMENDMENT 1 §3: RHYTHM — the label cell (switch + CYCLE button), then four equal columns COPY / "TAKE ITS HITS", FILL / "TAKE ITS GAPS", MEET / "KEEP SHARED", AVOID / "KEEP APART" (the amendment's subtitles supersede the base).
    private func listenRhythmRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, tradeOn: Bool, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousAnswerTabMetrics.labelColumn, gap: CGFloat = 4
        let btnW = max(1, (fullWidth - labelW - gap * 4) / 4)
        let on = line.answerRhythmOnResolved, mode = line.answerRhythmModeResolved, source = line.listenSourceResolved(ownLane: idx) + 1
        // §4.2: while TRADE is on the row is dimmed but touchable — a tap turns TRADE off (both lanes) THEN acts, as one undo step.
        func act(_ m: @escaping (inout EuclidLine) -> Void) {
            onEdit { lines in
                if tradeOn { lines = euclideousApplyTradeEdit(lines, lane: idx, edit: .on(false)) }
                guard idx < lines.count else { return }; m(&lines[idx])
            }
        }
        func pick(_ m: EuclideousAnswerRhythmMode) { act { $0.answerRhythmMode = m; $0.answerRhythmOn = true } }   // §3.3: selecting a mode of an off row switches it on
        func modeBtn(_ name: String, _ hint: String, _ m: EuclideousAnswerRhythmMode) -> AnyView {
            answerModeButton(name: name, hint: hint, selected: mode == m, rowOn: on, spoken: euclideousAnswerModeSpoken(row: .rhythm, mode: name, lane: source, rowOn: on), width: btnW, height: height, accent: accent, paused: tradeOn) { pick(m) }
        }
        return AnyView(HStack(spacing: gap) {
            answerLabelCellWithCycle(name: "RHYTHM", spoken: "Rhythm, lane \(idx + 1)", on: on, cycleOn: line.answerRhythmCycleResolved, cycleSpoken: euclideousAnswerCycleToggleLabel(row: .rhythm, lane: idx),
                                     accent: accent, width: labelW, height: height, paused: tradeOn,
                                     toggleRow: { act { $0.answerRhythmOn = !$0.answerRhythmOnResolved } },
                                     toggleCycle: { act { $0.answerRhythmCycle = !$0.answerRhythmCycleResolved } })
            modeBtn("COPY", "TAKE ITS HITS", .copy)
            modeBtn("FILL", "TAKE ITS GAPS", .fill)
            modeBtn("MEET", "KEEP SHARED", .meet)
            modeBtn("AVOID", "KEEP APART", .avoid)
        }
        .frame(width: fullWidth, height: height))
    }
    /// ANSWER §8.1: the rhythm strip — the old rhythm panel's four controls (DELAY, FEEL, SPEED, DIRECTION; the same fields, looks and behaviour) in ONE 38 pt row across the top of the RHYTHM tab while RHYTHM is on: the panel's #24262C ground,
    /// radius 12, padding 4. Captions are dropped to fit the row (Paul chose this over a taller strip): DELAY reads its steps, FEEL its percent; SPEED and DIRECTION are their segmented controls. Live and editable; with RHYTHM off the strip is not drawn
    /// and the values are kept, not applied.
    private func rhythmFollowStrip(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let pad: CGFloat = 4, gap: CGFloat = 4
        let inner = max(1, fullWidth - pad * 2 - gap * 3)
        let wDelay = inner * 0.25, wFeel = inner * 0.25, wSpeed = inner * 0.30, wDir = inner - wDelay - wFeel - wSpeed
        let h = max(1, height - pad * 2)
        let feel = Int((line.listenFeelResolved * 100).rounded())
        return AnyView(HStack(spacing: gap) {
            answerStripStepper("DELAY", value: "\(line.listenDelayResolved)", spoken: listenDelayText(line.listenDelayResolved), name: "Delay, lane \(idx + 1)", width: wDelay, height: h,
                               onDec: { edit(idx) { $0.listenDelay = max(0, $0.listenDelayResolved - 1) } }, onInc: { edit(idx) { $0.listenDelay = $0.listenDelayResolved + 1 } })
            answerStripStepper("FEEL", value: feel == 0 ? "0%" : (feel > 0 ? "+\(feel)%" : "−\(-feel)%"), spoken: listenFeelText(line.listenFeelResolved), name: "Feel, lane \(idx + 1)", width: wFeel, height: h,
                               onDec: { edit(idx) { $0.listenFeel = max(-1, $0.listenFeelResolved - 0.05) } }, onInc: { edit(idx) { $0.listenFeel = min(1, $0.listenFeelResolved + 0.05) } })
            listenSpeedControl(idx, line, width: wSpeed, height: h, caption: false)
            listenDirectionControl(idx, line, accent, width: wDir, height: h, caption: false)
        }
        .padding(pad)
        .frame(width: fullWidth, height: height)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x24262C))))
    }
    /// A strip stepper: the CANON row's look (label over value, zones inside its own bounds) with 20 pt zones — the strip's four controls share ≈ 330 pt.
    private func answerStripStepper(_ label: String, value: String, spoken: String, name: String, width: CGFloat, height: CGFloat, onDec: @escaping () -> Void, onInc: @escaping () -> Void) -> AnyView {
        let zone: CGFloat = 20
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldStyle.control))
            VStack(spacing: 1) {
                Text(label).font(.system(size: 9, weight: .regular, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                Text(value).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)
            }
            HStack(spacing: 0) {
                Text("‹").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .frame(width: zone, height: height).contentShape(Rectangle()).onTapGesture(perform: onDec)
                Spacer(minLength: 0)
                Text("›").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .frame(width: zone, height: height).contentShape(Rectangle()).onTapGesture(perform: onInc)
            }
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name).accessibilityValue(spoken)
        .accessibilityAdjustableAction { dir in if dir == .increment { onInc() } else { onDec() } })
    }
    /// §2.3 line 2: SPEED, a five-way ×¼ ×½ ×1 ×2 ×4 segmented control over the exponent −2…+2.
    private func listenSpeedControl(_ idx: Int, _ line: EuclidLine, width: CGFloat, height: CGFloat, caption: Bool = true) -> some View {
        let order: [(Int, String, String)] = [(-2, "¼", "Quarter speed"), (-1, "½", "Half speed"), (0, "1", "Normal speed"), (1, "2", "Double speed"), (2, "4", "Quadruple speed")]
        let segW = max(1, (width - 4 * 3) / 5)
        return VStack(alignment: .leading, spacing: 2) {
            if caption {
                Text("SPEED · VS LANE \(line.listenSourceResolved(ownLane: idx) + 1)").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A)).lineLimit(1)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 3) {
                ForEach(order, id: \.0) { exp, glyph, spoken in
                    let on = line.listenSpeedResolved == exp
                    Text("×\(glyph)").font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
                        .frame(width: segW, height: max(1, height - (caption ? 14 : 0)))
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.white.opacity(0.14) : patternUnselectedFill))
                        .contentShape(Rectangle())
                        .onTapGesture { edit(idx) { $0.listenSpeed = exp } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(spoken)
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .frame(width: width, height: height, alignment: .top)
    }
    /// §2.3 line 2: DIRECTION — the SAME three chevrons the RHYTHM tab's own `directionRow` draws
    /// (< >< >), writing `listenDirection` instead of the lane's own `direction`.
    private func listenDirectionControl(_ idx: Int, _ line: EuclidLine, _ accent: Color, width: CGFloat, height: CGFloat, caption: Bool = true) -> some View {
        let order: [(EuclidDir, String, String)] = [(.bkw, "<", "Backward"), (.pingpong, "><", "Ping-pong"), (.fwd, ">", "Forward")]
        let segW = max(1, (width - 4 * 2) / 3)
        return VStack(alignment: .leading, spacing: 2) {
            if caption {
                Text("DIRECTION").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .accessibilityHidden(true)
            }
            HStack(spacing: 4) {
                ForEach(order, id: \.0) { dir, glyph, spoken in
                    let on = line.listenDirectionResolved == dir
                    Text(glyph).font(.system(size: 13, weight: .heavy, design: .monospaced))
                        .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))
                        .frame(width: segW, height: max(1, height - (caption ? 14 : 0)))
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldSelect.switchFill(on))))
                        .contentShape(Rectangle())
                        .onTapGesture { edit(idx) { $0.listenDirection = dir } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(spoken)
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .frame(width: width, height: height, alignment: .top)
    }
    /// §2.3: PITCH — the switch, then SHADOW / "ITS NOTE NOW", AVOID / "MUTE ON ITS HITS" (2026-11-06: the lane is silent while the source's current STEP holds a hit — it said "MUTE ON SAME HIT" when AVOID needed the exact same instant; the ferry text said "MUTE ON ITS NOTE"), CYCLE.
    private func listenPitchRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, tradeOn: Bool, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousAnswerTabMetrics.labelColumn, gap: CGFloat = 4
        let btnW = max(1, (fullWidth - labelW - gap * 3) / 3)
        let on = line.answerPitchOnResolved, mode = line.answerPitchModeResolved, source = line.listenSourceResolved(ownLane: idx) + 1
        func act(_ m: @escaping (inout EuclidLine) -> Void) {   // §4.2 as RHYTHM
            onEdit { lines in
                if tradeOn { lines = euclideousApplyTradeEdit(lines, lane: idx, edit: .on(false)) }
                guard idx < lines.count else { return }; m(&lines[idx])
            }
        }
        func pick(_ m: EuclideousAnswerPitchMode) { act { $0.answerPitchMode = m; $0.answerPitchOn = true } }
        func modeBtn(_ name: String, _ hint: String, _ m: EuclideousAnswerPitchMode) -> AnyView {
            answerModeButton(name: name, hint: hint, selected: mode == m, rowOn: on, spoken: euclideousAnswerModeSpoken(row: .pitch, mode: name, lane: source, rowOn: on), width: btnW, height: height, accent: accent, paused: tradeOn) { pick(m) }
        }
        return AnyView(HStack(spacing: gap) {
            answerLabelCellWithCycle(name: "PITCH", spoken: "Pitch, lane \(idx + 1)", on: on, cycleOn: line.answerPitchCycleResolved, cycleSpoken: euclideousAnswerCycleToggleLabel(row: .pitch, lane: idx),
                                     accent: accent, width: labelW, height: height, paused: tradeOn,
                                     toggleRow: { act { $0.answerPitchOn = !$0.answerPitchOnResolved } },
                                     toggleCycle: { act { $0.answerPitchCycle = !$0.answerPitchCycleResolved } })
            modeBtn("SHADOW", "ITS NOTE NOW", .shadow)   // §1.3 (base ferry subtitles; the amendment leaves PITCH's)
            modeBtn("MIRROR", "FLIP ITS RANK", .mirror)
            modeBtn("DODGE", "NEVER ITS NOTE", .dodge)
        }
        .frame(width: fullWidth, height: height))
    }
    /// §2.5 / §3.5: TRADE — the switch, then SWAP / "TRADE PLACES", BORROW / "TAKE ITS SETUP", and the WITH stepper. Every edit goes through `euclideousApplyTradeEdit` (6.4): ONE `onEdit` closure however many lanes it changes, so the pairing and its
    /// undo are one step. Selecting a mode of an off row switches it on (the same call: mode, then on).
    private func answerTradeRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousAnswerTabMetrics.labelColumn, gap: CGFloat = 4
        // ANSWER v2 §1.5: TRADE is TWO equal columns (SWAP · BORROW) across the width the three columns spanned; the WITH stepper is removed (the partner is the FOLLOW source, §3.1).
        let btnW = max(1, (fullWidth - labelW - gap * 2) / 2)
        let on = line.answerTradeOnResolved, mode = line.answerTradeModeResolved, with = line.answerTradeWithResolved(ownLane: idx) + 1
        let src = line.listenSourceResolved(ownLane: idx)   // §3.1: the partner is the FOLLOW source; every on/mode edit (re)asserts it with a leading `.with(src)`
        func trade(_ edits: [EuclideousTradeEdit]) { onEdit { lines in for e in edits { lines = euclideousApplyTradeEdit(lines, lane: idx, edit: e) } } }
        // §3.2–§3.3: is this lane the ANSWERER of a SWAP pair (in a pair, and NOT the asker)? Then its two mode columns become one dashed locked cell naming the asker.
        let partner = euclideousAnswerPairPartner(lane: idx, lines: lines)
        let askerLane = partner.map { euclideousAnswerTradeAsker(lines, pair: (idx, $0)) }
        return AnyView(HStack(spacing: gap) {
            answerSwitchCell(name: "TRADE", spoken: "Trade, lane \(idx + 1)", on: on, accent: accent, width: labelW, height: height) { on ? trade([.on(false)]) : trade([.with(src), .on(true)]) }
            if let a = askerLane, a != idx {
                answererLockedCell(askerLane: a, width: btnW * 2 + gap, height: height)
            } else {
                answerModeButton(name: "SWAP", hint: "TRADE PLACES", selected: mode == .swap, rowOn: on, spoken: euclideousAnswerModeSpoken(row: .trade, mode: "SWAP", lane: with, rowOn: on),
                                 width: btnW, height: height, accent: accent) { trade(on ? [.with(src), .mode(.swap)] : [.with(src), .mode(.swap), .on(true)]) }
                answerModeButton(name: "BORROW", hint: "TAKE ITS SETUP", selected: mode == .borrow, rowOn: on, spoken: euclideousAnswerModeSpoken(row: .trade, mode: "BORROW", lane: with, rowOn: on),
                                 width: btnW, height: height, accent: accent) { trade(on ? [.with(src), .mode(.borrow)] : [.with(src), .mode(.borrow), .on(true)]) }
            }
        }
        .frame(width: fullWidth, height: height))
    }
    /// ANSWER v2 §3.3 / §9.3: the answerer's TRADE cell — one static, untouchable cell spanning both mode columns: "LANE asker" over "SWAPS WITH YOU", a 1.5 pt dashed border and both texts in the asker's lane100 (texts at 70 %), no fill.
    private func answererLockedCell(askerLane: Int, width: CGFloat, height: CGFloat) -> AnyView {
        let c = lane100(laneAccents[askerLane % laneAccents.count])
        return AnyView(VStack(spacing: 2) {
            Text("LANE \(askerLane + 1)").font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.5).lineLimit(1)
            Text("SWAPS WITH YOU").font(.system(size: 10, weight: .bold, design: .monospaced)).lineLimit(1)
        }
        .foregroundColor(c.opacity(0.7))
        .frame(width: width, height: height)
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(c, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])))
        .accessibilityElement(children: .ignore).accessibilityLabel("Lane \(askerLane + 1) swaps with you"))
    }
    // ANSWER v2 §1.5 / §9.5: the WITH stepper (`answerWithStepper`) is removed — TRADE's partner is the FOLLOW source. `euclideousAnswerWithSpoken` stays (pure, now unused by the UI).
    /// §4: the CYCLE row — the plain label "CYCLE" (not a switch), then three equal columns: EACH (1 … 16), UNIT (BARS · PASSES) — the CANON row's steppers, whose tap zones stay inside their own bounds — and the phase bar. EACH and UNIT go through
    /// `euclideousApplyTradeEdit`, so on either lane of a SWAP pair they write both (4.4, 6.4d).
    private func answerCycleRow(_ idx: Int, _ line: EuclidLine, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousAnswerTabMetrics.labelColumn, gap: CGFloat = 4
        let colW = max(1, (fullWidth - labelW - gap * 3) / 3)
        let each = line.answerCycleEachResolved, unit = line.answerCycleUnitResolved
        func edit1(_ e: EuclideousTradeEdit) { onEdit { lines in lines = euclideousApplyTradeEdit(lines, lane: idx, edit: e) } }
        return AnyView(HStack(spacing: gap) {
            // AMENDMENT 1 §2.1–§2.2: the row label is EVERY; its two steppers drop their EACH / UNIT labels (value only, vertically centred), VoiceOver "Every" / "Unit".
            Text("EVERY").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            canonStepper("", value: "\(each)", spoken: "\(each)", name: "Every, lane \(idx + 1)", width: colW, height: height,
                         onDec: { edit1(.each(max(euclideousAnswerCycleEachMin, each - 1))) }, onInc: { edit1(.each(min(euclideousAnswerCycleEachMax, each + 1))) })
            canonStepper("", value: unit.rawValue, spoken: unit == .bars ? "bars" : "passes", name: "Unit, lane \(idx + 1)", width: colW, height: height,
                         onDec: { edit1(.unit(unit == .bars ? .passes : .bars)) }, onInc: { edit1(.unit(unit == .bars ? .passes : .bars)) })
            answerPhaseBar(idx, line, width: colW, height: height)
        }
        .frame(width: fullWidth, height: height))
    }
    private func answerPhaseBar(_ idx: Int, _ line: EuclidLine, width: CGFloat, height: CGFloat) -> AnyView {
        AnyView(AnswerPhaseBarView(lane: idx, line: line, colours: laneAccents.map { lane100($0) }, width: width, height: height, playing: clock.playing, reduceMotion: reduceMotion, live: answerLive))
    }
    /// §2.5: the PITCH panel — INTERVAL/OCTAVE, same panel look as §2.3.
    private func listenPitchPanel(_ idx: Int, _ line: EuclidLine, fullWidth: CGFloat, height: CGFloat) -> some View {
        let labelW: CGFloat = 50, pad: CGFloat = EuclideousAnswerTabMetrics.panelPad   // ANSWER: 4 pt (was 8) so the worst case — every row, the panel and the CYCLE row — fits the 229 pt body at 38 pt

        let w = max(1, fullWidth - labelW)
        let stepperW = max(1, (w - pad * 2 - 4) / 2)
        let stepperH = max(1, height - pad * 2)
        return HStack(spacing: 0) {
            Color.clear.frame(width: labelW)
            HStack(spacing: 4) {
                listenStepper("INTERVAL · \(euclideousKeyLabel(root: keyRoot, type: keyType))", value: listenIntervalText(line.listenIntervalResolved), enabled: true, width: stepperW, height: stepperH,
                              onDec: { edit(idx) { $0.listenInterval = max(-6, $0.listenIntervalResolved - 1) } },
                              onInc: { edit(idx) { $0.listenInterval = min(6, $0.listenIntervalResolved + 1) } })
                listenStepper("OCTAVE", value: euclideousSigned(line.listenOctaveResolved), enabled: true, width: stepperW, height: stepperH,
                              onDec: { edit(idx) { $0.listenOctave = max(-3, $0.listenOctaveResolved - 1) } },
                              onInc: { edit(idx) { $0.listenOctave = min(3, $0.listenOctaveResolved + 1) } })
            }
            .padding(pad)
            .frame(width: w, height: height, alignment: .top)
        }
        .background(
            HStack(spacing: 0) { Color.clear.frame(width: labelW); RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x24262C)).frame(width: w) }
        )
        .frame(width: fullWidth, height: height)
    }
    /// CHORD CANON (2026-10-31): the CANON row — DELAY · SLIP · UNIT on the PITCH panel's look. The lane reads the CHORDS layer DELAY units (of the page's UNIT, each worth this lane's own length) behind the host beat — a time-shift,
    /// so a progression plays through the lane in order, late — and SLIP is the chance it misses a chord change and holds the old chord one chord step longer. UNIT is shared: a tap on any lane's row changes all four. The row stays
    /// editable when it has no effect right now (CHORDS off, or the lane follows another lane's notes) but draws at half strength, and VoiceOver says why.
    /// One CANON stepper: the PITCH panel's stepper look, but its two 30 pt tap zones sit INSIDE its own bounds (`listenStepper` extends its zones 14 pt past the stepper to reach 44, which in a row of three steppers 4 pt apart
    /// lands one stepper's zone on its neighbour's — a tap on DELAY's › was measured reaching nothing at all).
    private func canonStepper(_ label: String, value: String, spoken: String, name: String, width: CGFloat, height: CGFloat, onDec: @escaping () -> Void, onInc: @escaping () -> Void) -> AnyView {
        let zone: CGFloat = 30
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: 7).fill(Color(hex: FourfoldStyle.control))
            VStack(spacing: 2) {
                if !label.isEmpty { Text(label).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)) }   // AMENDMENT 1 §2.2: an empty label ⇒ the value alone, centred (the ANSWER EVERY steppers)
                Text(value).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)
            }
            HStack(spacing: 0) {
                Text("‹").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .frame(width: zone, height: height).contentShape(Rectangle()).onTapGesture(perform: onDec)
                Spacer(minLength: 0)
                Text("›").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .frame(width: zone, height: height).contentShape(Rectangle()).onTapGesture(perform: onInc)
            }
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name).accessibilityValue(spoken)
        .accessibilityAdjustableAction { dir in if dir == .increment { onInc() } else { onDec() } })
    }
    /// §2.6b: a DELAY CHORD stepper — 38 tall, #202227, r5; the label on top (5.5 pt heavy 0.14 em #8D939D), then a ‹ value › row (arrows #6B7079 with 44-wide hit zones, value 10.5 pt heavy #F2F4F7). Its own view so the shared `canonStepper` (ANSWER's EVERY steppers) keeps its look.
    private func delayChordStepper(_ label: String, value: String, spoken: String, name: String, width: CGFloat, height: CGFloat, onDec: @escaping () -> Void, onInc: @escaping () -> Void) -> AnyView {
        return AnyView(ZStack {
            RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x202227))
            VStack(spacing: 2) {
                // LEGIBILITY (Paul 2026-11-26): the BY / UNIT micro-labels were 5.5 pt — too small to read; bumped to 7.5 pt.
                Text(label).font(.system(size: 7.5, weight: .medium, design: .monospaced)).tracking(7.5 * 0.12).foregroundColor(Color(hex: FourfoldStyle.key))
                Text(value).font(.system(size: 10.5, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)
            }
            HStack(spacing: 0) {   // the < > steppers, a shade brighter so they read as live controls (was #6B7079)
                Text("\u{2039}").font(.system(size: 15, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x9298A2)).frame(width: 44, height: height).contentShape(Rectangle()).onTapGesture(perform: onDec)
                Spacer(minLength: 0)
                Text("\u{203A}").font(.system(size: 15, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x9298A2)).frame(width: 44, height: height).contentShape(Rectangle()).onTapGesture(perform: onInc)
            }
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(spoken)
        .accessibilityAdjustableAction { dir in if dir == .increment { onInc() } else { onDec() } })
    }
    /// §2.6: DELAY CHORD (was CANON) — "DELAY" over "CHORD" in the label column, then BY · UNIT steppers. BY is the existing chord-delay value; UNIT is the page's canon unit. UNIT dims at 40 % while BY is 0 (§2.6d); the whole row still dims when the lane can have no canon effect (the inert dim, kept).
    private func listenCanonRow(_ idx: Int, _ line: EuclidLine, fullWidth: CGFloat, height: CGFloat) -> AnyView {   // AnyView leaves, like every other tab leaf: the extension's 1 MB main-thread stack
        let labelW: CGFloat = 50, pad: CGFloat = 4, gap: CGFloat = 5
        let w = max(1, fullWidth - labelW)
        let stepperW = max(1, (w - pad * 2 - gap) / 2)
        let stepperH = max(1, height - pad * 2)
        let inert = euclideousCanonInertReason(sourceOn: euclideousPoolSrcNormalized(line.poolSrcMaskResolved) & euclideousPoolSrcAll5 != 0, pitch: phaseLines[idx].listenPitchResolved)
        let delay = line.chordDelayResolved
        return AnyView(HStack(spacing: 0) {
            VStack(spacing: 2) {   // §2.6a: "DELAY CHORD" on two lines, centred on the row
                Text("DELAY").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                Text("CHORD").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
            }
            .lineLimit(1).frame(width: labelW, height: height).accessibilityHidden(true)
            HStack(spacing: gap) {
                delayChordStepper("BY", value: euclideousCanonDelayText(delay), spoken: euclideousCanonDelaySpoken(delay: delay, unit: canonUnit, inert: inert), name: "Delay chord by, lane \(idx + 1)", width: stepperW, height: stepperH,
                                  onDec: { edit(idx) { let v = euclideousCanonDelayMoved($0.chordDelayResolved, by: -1); $0.chordDelay = v == 0 ? nil : v } },
                                  onInc: { edit(idx) { let v = euclideousCanonDelayMoved($0.chordDelayResolved, by: 1); $0.chordDelay = v == 0 ? nil : v } })
                delayChordStepper("UNIT", value: canonUnit.rawValue, spoken: euclideousCanonUnitSpoken(canonUnit), name: "Delay chord unit, all lanes", width: stepperW, height: stepperH,
                                  onDec: { onSetCanonUnit(euclideousCanonUnitMoved(canonUnit, by: -1)) },
                                  onInc: { onSetCanonUnit(euclideousCanonUnitMoved(canonUnit, by: 1)) })
                    .opacity(delay == 0 ? 0.4 : 1)   // §2.6d: UNIT dims while BY is 0 (on top of the row's inert dim)
            }
            .padding(pad)
            .frame(width: w, height: height)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x24262C)))
            .opacity(inert == nil ? 1 : 0.5)
        }
        .frame(width: fullWidth, height: height))
    }
    /// INPUTS (v2, 2026-11-15): POOL · SOURCES · MIDI · APPLY TO ALL · DELAY CHORD — which harmony a lane hears and when, never which notes are removed from it. The 50 pt label column; heights from `euclideousInputsTabLayout` (POOL/SOURCES/
    /// MIDI/DELAY-CHORD 44 / 30 / 30 / 44, sp14 → 8 → a 30 pt floor) with the 30 pt APPLY TO ALL button + one gap reserved out of the area. When even the floors do not fit (a very short window) the body scrolls: no row is squeezed under 30 pt.
    private func poolTabContent(_ idx: Int, _ line: EuclidLine, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        // INPUTS MODE §3.2: the MODE row (first, under the Euclid strip) + the per-mode body. The MODE row (30) + the APPLY button (30) + their two gaps are reserved out of the area; the remaining four row heights come from the existing layout — MELODIC uses all four (POOL/SOURCES/MIDI/DELAY), DRUM three (POOL/DRUM/VEL), KIT two (POOL/KIT).
        let buttonH: CGFloat = 30
        let mode = line.laneModeResolved
        // DRUM CARD V2 §3.1 (Paul 2026-11-26): DRUM has its OWN fixed rows — MODE 36, DRUM 54, VEL 96, APPLY built; NO POOL
        // (every rank is the same note, §3.3/§5). Slack sits above APPLY (the Spacer). Scroll fallback if a very short card.
        if mode == .drum {
            // DRUM LADDER AMENDMENT 1 (ferry 2026-11-30, §1): MODE · DRUM · SWAP · swap pattern · LADDER, NO inter-row gap (§1.2) and NEVER a scroll view (§1.1).
            // The rows fit the tab body — natural when it's tall enough (the Spacer takes the spare below LADDER, §1.4), else scaled proportionally to exactly the body height (§1.3, never clips).
            let h = euclideousDrumRowHeights(contentAreaH: contentAreaH)   // [MODE, DRUM, SWAP, swap-pattern, LADDER]
            let fits = h.heights == [34, 48, 50, 42, 48]
            let drumRows = VStack(spacing: 0) {
                modeRow(idx, line, accent, fullWidth: fullWidth, height: h.heights[0])
                drumRowFilling(idx, line, accent, fullWidth: fullWidth, height: h.heights[1])
                swapRow(idx, line, accent, fullWidth: fullWidth, height: h.heights[2])
                swapPatternRow(idx, line, accent, fullWidth: fullWidth, height: h.heights[3])
                ladderRow(idx, line, accent, fullWidth: fullWidth, height: h.heights[4])
                if fits { Spacer(minLength: 0) }
            }
            return AnyView(drumRows.frame(width: fullWidth, height: contentAreaH, alignment: .top))
        }
        // KIT CARD V2 §3.1 (Paul 2026-11-26): KIT's OWN fixed rows — MODE 34, KIT 32, RANKS 44, NOTE 50, VEL 30, APPLY; NO POOL,
        // no editor overlay. Slack sits above APPLY. Scroll fallback on a very short card.
        if mode == .kit {
            let modeH: CGFloat = 34, kitH: CGFloat = 32, ranksH: CGFloat = 44, noteH: CGFloat = 50, velH: CGFloat = 30, gap: CGFloat = 8
            let kitRows = VStack(spacing: gap) {
                modeRow(idx, line, accent, fullWidth: fullWidth, height: modeH)
                kitRow(idx, line, accent, fullWidth: fullWidth, height: kitH)
                kitRanksRow(idx, line, accent, fullWidth: fullWidth, height: ranksH)
                kitNoteRow(idx, line, accent, fullWidth: fullWidth, height: noteH)
                kitVelRow(idx, line, accent, fullWidth: fullWidth, height: velH)
                Spacer(minLength: 0)   // APPLY TO ALL removed from KIT (Paul 2026-11-27)
            }
            let needed = modeH + kitH + ranksH + noteH + velH + gap * 5
            if contentAreaH >= needed { return AnyView(kitRows.frame(width: fullWidth, height: contentAreaH, alignment: .top)) }
            return AnyView(ScrollView(.vertical, showsIndicators: false) { kitRows.frame(width: fullWidth, alignment: .top) }
                .frame(width: fullWidth, height: contentAreaH, alignment: .top))
        }
        let modeH: CGFloat = 30
        let layout = euclideousInputsTabLayout(contentAreaH: max(0, contentAreaH - buttonH - modeH - 28))
        let rows = VStack(spacing: layout.gap) {
            modeRow(idx, line, accent, fullWidth: fullWidth, height: modeH)
            poolNowRow(idx, accent, fullWidth: fullWidth, height: layout.nowH)
            switch mode {
            case .melodic:
                poolSourcesRow(idx, line, accent, fullWidth: fullWidth, height: layout.sourcesH)
                inputsMidiRow(idx, line, accent, fullWidth: fullWidth, height: layout.midiH)
                listenCanonRow(idx, line, fullWidth: fullWidth, height: layout.canonH)
            case .kit: EmptyView()   // KIT CARD V2: handled above (its own fixed rows)
            case .drum: EmptyView()   // handled above
            }
            Spacer(minLength: 0)   // absorbs the slack between the mode's rows and the button
            inputsApplyAllButton(idx, accent, fullWidth: fullWidth, height: buttonH)   // PINNED to the foot (Paul 2026-11-25): the spacer above it keeps it at the same y in every mode (MELODIC/DRUM/KIT), evenly aligned at the bottom of the box
        }
        if layout.fits { return AnyView(rows.frame(width: fullWidth, height: contentAreaH, alignment: .top)) }
        return AnyView(ScrollView(.vertical, showsIndicators: false) { rows.frame(width: fullWidth, alignment: .top) }
            .frame(width: fullWidth, height: contentAreaH, alignment: .top))
    }
    /// APPLY TO ALL (Paul 2026-11-11): copies THIS lane's INPUTS — SOURCES (`poolSrcMask`, incl. the CHORD 1/2 grid) and MIDI mode (`midiMode`) — onto the other three lanes, as ONE undo step. CANON is deliberately NOT copied (Paul 2026-11-11); NOW is display-only.
    private func inputsApplyToAll(_ idx: Int) {
        onEdit { lines in euclideousApplyInputsToAll(&lines, from: idx) }   // §2.5a: one undo step; copies SOURCES + MIDI mode, never DELAY CHORD
    }
    /// §2.5b: the APPLY TO ALL button — full card width, 30 tall, r6, #262930, a 1 pt lane-colour inner border (the ONE lane-coloured outline on the card), "APPLY TO ALL" 9 pt heavy 0.18 em #F2F4F7 centred; pressed #30333B. Sits at the FOOT of the tab (below DELAY CHORD/CANON in MELODIC; last row in DRUM/KIT).
    private struct InputsApplyButtonStyle: ButtonStyle {
        let accent: Color
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: configuration.isPressed ? 0x30333B : 0x262930)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(accent, lineWidth: 1))
                .contentShape(Rectangle())
        }
    }
    private func inputsApplyAllButton(_ idx: Int, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> some View {
        Button(action: { inputsApplyToAll(idx) }) {
            Text("APPLY TO ALL").font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(9 * 0.18).lineLimit(1).minimumScaleFactor(0.7).foregroundColor(Color(hex: 0xF2F4F7))
        }
        .buttonStyle(InputsApplyButtonStyle(accent: lane100(accent)))
        .frame(width: fullWidth, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Apply lane \(idx + 1) inputs to all lanes")
        .accessibilityAddTraits(.isButton)
    }
    /// §2.2: POOL (was NOW) — the label, eight rank chips of the lane's pool (each received note a source-colour pip), then TEST at the end (§2.2d). Chip names come from the shared `rankNoteName` (§5.1), so a rank reads the same note as the STACK grid.
    private func poolNowRow(_ idx: Int, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn
        let testW: CGFloat = 28, sp6: CGFloat = 6                      // §2.2d: TEST moves to the end of POOL; the chips share what's left
        let line = idx < lines.count ? lines[idx] : EuclidLine(noteSel: .all)
        let chipsW = max(1, fullWidth - labelW - sp6 - testW)
        return AnyView(HStack(spacing: 0) {
            Text("POOL").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            if line.laneModeResolved == .kit {
                kitPoolChips(idx, line, accent, size: CGSize(width: chipsW, height: height))   // KIT SOURCE §5.4: the lane's kit, each cell tapping open the editor
            } else {   // DRUM CARD V2 §5: POOL is not drawn in DRUM (poolNowRow isn't called for a DRUM lane); the old drumPoolChips branch is removed
                PoolNowChipsView(lane: idx, tint: lane100(accent), size: CGSize(width: chipsW, height: height),
                                 octave: line.octaveResolved,   // §5.1: the lane's NOTES octave, the same the STACK grid applies
                                 source: noteSource, keyRoot: keyRoot, keyType: keyType,
                                 live: answerLive)
            }
            Spacer().frame(width: sp6)
            poolTestButton(idx, line, w: testW, height: height, accent: accent)
        }
        .frame(width: fullWidth, height: height))
    }

    /// KIT SOURCE §5.4: eight chips of the lane's kit — rank · name · note number, a velocity fill behind (lane colour 16 %); a tap opens the editor on that rank.
    private func kitPoolChips(_ lane: Int, _ line: EuclidLine, _ accent: Color, size: CGSize) -> AnyView {
        let notes = line.kitNotesResolved, names = line.kitNamesResolved, vels = line.kitVelResolved
        let gap: CGFloat = 3
        let w = max(1, (size.width - gap * 7) / 8)
        return AnyView(HStack(spacing: gap) {
            ForEach(0..<8, id: \.self) { r in
                kitPoolCell(lane: lane, rank: r, note: notes[r], name: names[r], vel: Int(vels[r]), accent: accent, size: CGSize(width: w, height: size.height))
            }
        }.frame(width: size.width, height: size.height))
    }
    // DRUM CARD V2 §5: `drumPoolChips` (the POOL-in-DRUM cells that opened the picker) is REMOVED — POOL isn't drawn in DRUM.
    private func kitPoolCell(lane: Int, rank: Int, note: UInt8, name: String, vel: Int, accent: Color, size: CGSize) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.card))
            RoundedRectangle(cornerRadius: 6).fill(lane100(accent).opacity(0.16))             // §4.3/§5.4 velocity fill
                .frame(height: max(0, size.height * CGFloat(vel) / 100))
            VStack(spacing: 1) {
                Text("\(rank + 1)").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                Text("\(note)").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).minimumScaleFactor(0.5)   // KIT SOURCE (Paul 2026-11-23): the NOTE NUMBER (drums), not the name
            }.padding(.horizontal, 2)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x202329), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { openKitEditor(lane: lane, rank: rank) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rank \(rank + 1), \(name), note \(note), velocity \(vel) percent")   // §6.2
        .accessibilityAddTraits(.isButton)
    }
    /// KIT SOURCE §4.1: open the kit editor on (lane, rank), closing every other overlay first.
    private func openKitEditor(lane: Int, rank: Int) {
        closeAllOtherOverlays()
        let l = lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all)
        let notes = l.kitNotesResolved
        kitEditorRangeLow = euclideousKitEditorRangeLowC(note: notes[rank])
        kitEditorPrevNote = notes[rank]
        kitEditorNameDraft = l.kitNamesResolved[rank]   // §3/§4.4: seed the NAME field with the rank's current label
        lastSelectedKitRank[lane] = rank   // INPUTS MODE §3.4: remember it for the KIT-row EDIT button
        kitEditor = KitEditorTarget(lane: lane, rank: rank)
    }
    /// KIT EDITOR V2 §2.1: commit the open kit editor's NAME draft to its rank (only a real rename; never the picker). Called on every close path so a typed name is never lost — and never written to the wrong rank.
    private func commitOpenKitName() {
        guard !kitEditorIsDrumPicker, let kit = kitEditor, kit.lane < lines.count else { return }
        let cur = lines[kit.lane].kitNamesResolved
        guard kit.rank >= 0, kit.rank < cur.count, kitEditorNameDraft != cur[kit.rank] else { return }
        edit(kit.lane) { var nm = $0.kitNamesResolved; nm[kit.rank] = euclideousKitNameClean(kitEditorNameDraft, note: $0.kitNotesResolved[kit.rank]); $0.kitNames = nm }
    }
    /// INPUTS MODE §3.4 / kit ferry §4.10: RESET GM from the KIT row (one undo step) — restores the default kit.
    private func resetKitGM(lane: Int) {
        edit(lane) { $0.kitNotes = euclideousKitDefaultNotes; $0.kitNames = euclideousKitNamesResolved(nil, notes: euclideousKitDefaultNotes); $0.kitVel = euclideousKitDefaultVel }
    }
    /// KIT SOURCE §4: assemble the editor for `kit`, wiring every action through the page's `edit`/`editStep` undo funnel.
    private func kitEditorView(_ kit: KitEditorTarget, block: CGSize) -> some View {
        let lane = kit.lane, rank = kit.rank
        let line = lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all)
        let notes = line.kitNotesResolved, names = line.kitNamesResolved, vels = line.kitVelResolved
        let accent = laneAccents[lane % laneAccents.count]
        let picker = kitEditorIsDrumPicker
        let drumNote = euclideousDrumNote(line, lane: lane), drumHigh = line.drumHighResolved
        let tmpl = euclideousKitTemplate(id: line.kitTemplateResolved)   // KIT TEMPLATES: the lane's current template (gm when nil)
        #if DEBUG
        let pickerTmpls = euclideousKitTemplatesForPicker(includeCommunity: true)
        #else
        let pickerTmpls = euclideousKitTemplatesForPicker(includeCommunity: false)
        #endif
        func keyNameFor(_ note: UInt8) -> String { tmpl.keyName(note) ?? euclideousGMDrumName(note) }   // §4.2: the template's name for the note, else GM
        return EuclideousKitEditorView(
            lane: lane, selectedRank: rank, notes: notes, names: names, vels: vels,
            lowC: kitEditorRangeLow, prevNote: kitEditorPrevNote, laneColor: lane100(accent), box: block,
            onSelectRank: { r in
                if !picker, kitEditorNameDraft != names[rank] { edit(lane) { var nm = $0.kitNamesResolved; nm[rank] = euclideousKitNameClean(kitEditorNameDraft, note: $0.kitNotesResolved[rank]); $0.kitNames = nm } }   // §2.1: commit the OLD rank's typed name before switching (only if it actually changed — never a spurious write that would shift names)
                let ll = lane < lines.count ? lines[lane] : line
                let n = ll.kitNotesResolved
                kitEditorRangeLow = euclideousKitEditorRangeLowC(note: n[r]); kitEditorPrevNote = n[r]
                kitEditorNameDraft = ll.kitNamesResolved[r]   // §3: the selected rank's current label
                lastSelectedKitRank[lane] = r   // INPUTS MODE §3.4
                kitEditor = KitEditorTarget(lane: lane, rank: r)
            },
            onAssignNote: { note in
                if picker {   // DRUM MODE §4.3: set the lane's drum note (one undo step), audition at drumHigh; tapping the current note changes nothing (edit's no-op guard drops it)
                    let old = drumNote
                    edit(lane) { $0.drumNote = note }
                    kitEditorPrevNote = old
                    if let v = euclideousKitScaledVelocity(base: 100, kitVel: drumHigh) { onKitAudition(lane, Int(note), Int(v)) }
                } else {
                    let old = notes[rank]
                    let nm = keyNameFor(note)   // KIT TEMPLATES §4.2 (reverses KIT SOURCE §4.6's pitch-only): a key tap names the rank by the template's key name for that note, else the GM name
                    edit(lane) { var nn = $0.kitNotesResolved; var names2 = $0.kitNamesResolved; nn[rank] = note; names2[rank] = nm; $0.kitNotes = nn; $0.kitNames = names2 }
                    kitEditorPrevNote = old; kitEditorNameDraft = nm
                    if let v = euclideousKitScaledVelocity(base: 100, kitVel: Int(vels[rank])) { onKitAudition(lane, Int(note), Int(v)) }
                }
            },
            onSetName: { name in edit(lane) { var nm = $0.kitNamesResolved; nm[rank] = euclideousKitNameClean(name, note: notes[rank]); $0.kitNames = nm } },   // §4.4
            onSetVel: { v, first in editStep(lane, first) { var vv = $0.kitVelResolved; vv[rank] = UInt8(max(0, min(100, v))); $0.kitVel = vv } },   // §4.4 one step per drag
            onOctave: { up in kitEditorRangeLow = euclideousKitEditorOctaveStep(lowC: kitEditorRangeLow, up: up) },   // §4.9 UI only
            onResetGM: { edit(lane) { $0.kitNotes = euclideousKitDefaultNotes; $0.kitNames = euclideousKitNamesResolved(nil, notes: euclideousKitDefaultNotes); $0.kitVel = euclideousKitDefaultVel }   // §4.10
                let n = euclideousKitDefaultNotes[rank]; kitEditorRangeLow = euclideousKitEditorRangeLowC(note: n); kitEditorPrevNote = n
                kitEditorNameDraft = euclideousKitNamesResolved(nil, notes: euclideousKitDefaultNotes)[rank] },
            onClose: { if !picker, kitEditorNameDraft != names[rank] { edit(lane) { var nm = $0.kitNamesResolved; nm[rank] = euclideousKitNameClean(kitEditorNameDraft, note: $0.kitNotesResolved[rank]); $0.kitNames = nm } }   // §2.1: commit a typed name on close
                kitEditor = nil; kitEditorIsDrumPicker = false; kitTemplatePickerOpen = false },
            isDrumPicker: picker,
            selectedNote: picker ? drumNote : nil,
            onMakeDrum: picker ? nil : {   // §4.1/§4.5: send the selected rank's note to DRUM, set laneMode DRUM, close — one undo step; low/high/ramp kept
                let n = notes[rank]
                edit(lane) { $0.drumNote = n; $0.laneMode = .drum; $0.riffOn = true; $0.notesOn = true }   // DRUM LANE STRIP (2026-12-01, §1.1): CONVERT TO DRUM turns both play flags on in the same undo step
                kitEditor = nil; kitEditorIsDrumPicker = false
            },
            onShift: { delta in   // §3.2/§3.3: move every note; keep names (materialise them so a nil-named kit doesn't re-derive GM names) + velocities; §3.5 the range follows the selected rank, the prev-note shifts with the kit
                guard let shifted = euclideousKitShift(notes, by: delta) else { return }
                edit(lane) { $0.kitNotes = shifted; $0.kitNames = names }
                kitEditorRangeLow = euclideousKitEditorRangeLowC(note: shifted[rank])
                if let pv = kitEditorPrevNote { kitEditorPrevNote = UInt8(max(0, min(127, Int(pv) + delta))) }
            },
            onCopy: { dir in   // §3.7: copy the selected rank's note + name below / above; velocities untouched
                let res = euclideousKitCopy(notes: notes, names: names, from: rank, dir: dir)
                edit(lane) { $0.kitNotes = res.notes; $0.kitNames = res.names }
            },
            templateName: tmpl.name, currentTemplateId: tmpl.id, templatePickerOpen: kitTemplatePickerOpen && !picker, pickerTemplates: pickerTmpls,
            onTemplateButton: { kitTemplatePickerOpen.toggle() },   // §3.2 open / close
            onPickTemplate: { id in   // §2: apply the template (notes + names + velocities 100 + kitTemplate) in one undo step, close, select rank 1
                let t = euclideousKitTemplate(id: id)
                edit(lane) { $0.kitNotes = t.notes; $0.kitNames = t.names; $0.kitVel = Array(repeating: 100, count: 8); $0.kitTemplate = id }
                kitTemplatePickerOpen = false
                let n = t.notes[0]; kitEditorRangeLow = euclideousKitEditorRangeLowC(note: n); kitEditorPrevNote = n; kitEditorNameDraft = t.names[0]
                lastSelectedKitRank[lane] = 0; kitEditor = KitEditorTarget(lane: lane, rank: 0)   // §3.4 return with rank 1 selected
            },
            template: tmpl,   // §4: the keyboard names keys by the template (GM fallback)
            nameDraft: $kitEditorNameDraft)
    }
    /// 3.3 (SOURCES row ferry, 2026-11-08): MIDI IN · CHORDS (+ a 1|2 grid chooser) · PICK · KEY, then a separated TEST button. The two chord bits (CHORD 1 / CHORD 2, mutually exclusive) are consolidated into ONE CHORDS toggle plus a small
    /// 1|2 segmented chooser that picks the grid (dimmed while CHORDS is off, still tappable — picking a grid turns chords on). The model is unchanged (`poolSrcMask` bits 1 / 4). One `edit`, one undo step, per tap (`onEdit`'s UNDO-6 guard drops a no-op re-tap).
    private func poolSourcesRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, gap: CGFloat = 5
        // INPUTS MODE §3.3: three full-label chips — MIDI IN, CHORDS (+ 1|2), KEY. MIDI IN = KEY; CHORDS = 1.5× their width. No KIT / DRUM / PICK chip (MODE carries that now). At the 1190 reference: w ≈ (fullWidth − 50 − 15)/3.5.
        let w = max(1, (fullWidth - labelW - gap * 3) / 3.5)
        func srcTap(_ bit: Int) { edit(idx) { $0.setPoolSrc(bit, !$0.poolSrcOn(bit)) } }   // SOURCES is MELODIC-only now — never dimmed, no KIT toggle
        return AnyView(HStack(spacing: gap) {
            Text("SOURCES").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).lineLimit(1).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            poolSourceChip("MIDI IN", on: line.poolSrcOn(0), w: w, height: height, accent: accent, ax: "\(euclideousPoolSourceNames[0]), lane \(idx + 1)", axValue: euclideousPoolSourceValue(on: line.poolSrcOn(0))) { srcTap(0) }
            poolChordGroup(idx, line, w: w * 1.5, height: height, accent: accent, kitOn: false)
            poolSourceChip("KEY", on: line.poolSrcOn(3), w: w, height: height, accent: accent, ax: "\(euclideousPoolSourceNames[3]), lane \(idx + 1)", axValue: euclideousPoolSourceValue(on: line.poolSrcOn(3))) { srcTap(3) }
        }
        .frame(width: fullWidth, height: height))
    }
    /// INPUTS MODE §3.1: the MODE row — three segments MELODIC · DRUM · KIT in a #17191E well; the lit one #EDEFF3 / ink #0D0F14 with the lane dot. A tap selects (one undo step); tapping the lit one does nothing.
    private func modeRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn
        let mode = line.laneModeResolved
        let h = min(EuclideousPoolTabMetrics.toggleH, height)
        func seg(_ title: String, _ m: EuclideousLaneMode) -> some View {
            let lit = mode == m
            return HStack(spacing: 9) {
                if lit { Circle().fill(lane100(accent)).frame(width: 8, height: 8) }
                Text(title).font(.system(size: 13, weight: .heavy, design: .monospaced)).tracking(1.3).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundColor(Color(hex: lit ? 0x0D0F14 : 0xA6ACB6))   // LEGIBILITY (Paul 2026-11-26): unselected MODE segment one shade lighter (was #8A909A)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(lit ? Color(hex: 0xEDEFF3) : .clear))
            .contentShape(Rectangle())
            .onTapGesture { if mode != m { edit(idx) { $0.laneMode = m; if m == .drum { $0.riffOn = true; $0.notesOn = true } } } }   // §1.5 one undo step; tapping the lit segment does nothing. DRUM LANE STRIP (2026-12-01, §1.1): switching TO DRUM turns both play flags (PLAY DRUM / PLAY SWAP) on in the SAME step; DRUM→MELODIC leaves them.
            .accessibilityElement(children: .ignore).accessibilityLabel(m == .melodic ? "Melodic" : (m == .drum ? "Drum" : "Kit"))
            .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
        }
        return AnyView(HStack(spacing: 0) {
            Text("MODE").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            HStack(spacing: 4) { seg("MELODIC", .melodic); seg("DRUM", .drum) }   // DRUM SWAP (ferry 2026-11-29, §3.2): MODE is MELODIC · DRUM — KIT removed
                .padding(4)
                .frame(maxWidth: .infinity, maxHeight: h)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color(hex: FourfoldStyle.card)))
        }
        .frame(width: fullWidth, height: height)
        .accessibilityElement(children: .contain).accessibilityLabel("Mode"))
    }
    /// INPUTS MODE §3.4 / KIT TEMPLATES (Paul 2026-11-26): the KIT row — label, the TEMPLATE selector (2/3, prominent: the lane's
    /// current template name + a chevron, a tap opens the picker straight away) and EDIT (1/3). RESET GM is gone from the row — GM
    /// is the first row of the picker, so choosing it there is the reset.
    /// KIT CARD V2 §3.2 — the KIT row: label, the template button (name / CUSTOM + chevron, opens the picker) and SAVE.
    private func kitRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, gap: CGFloat = 8, saveW: CGFloat = 64
        let h: CGFloat = min(28, height)
        let lab = kitTemplateLabel(line)
        return AnyView(HStack(spacing: 0) {
            Text("KIT").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            HStack(spacing: 6) {
                Text(lab.text).font(.system(size: 13, weight: .heavy, design: .monospaced)).tracking(0.08 * 13).lineLimit(1).truncationMode(.tail)
                    .foregroundColor(Color(hex: lab.isCustom ? 0xC9CDD4 : 0xF2F4F7))
                Spacer(minLength: 2)
                EuclideousChevronDown().stroke(Color(hex: 0x8A909A), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(width: 10, height: 6)
            }
            .padding(.horizontal, 12).frame(maxWidth: .infinity, maxHeight: h)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1E2026)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(lab.isCustom ? Color(hex: 0x3A3E47) : lane100(accent), lineWidth: 1))
            .contentShape(Rectangle()).onTapGesture { closeAllOtherOverlays(); kitPickerLane = idx }
            .accessibilityElement(children: .ignore).accessibilityLabel("Template, \(lab.text)").accessibilityHint("Choose a kit").accessibilityAddTraits(.isButton)
            Spacer(minLength: gap)
            Text("SAVE").font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(0.12 * 10).foregroundColor(Color(hex: 0xF2F4F7))
                .frame(width: saveW, height: h)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x2A2D34)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0x3A3E47), lineWidth: 1))
                .contentShape(Rectangle()).onTapGesture { presentSaveKitAlert(lane: idx) }
                .accessibilityElement(children: .ignore).accessibilityLabel("Save kit").accessibilityAddTraits(.isButton)
        }
        .frame(width: fullWidth, height: height))
    }
    /// §4.1 the template button's label: a following lane shows GM / CUSTOM (the default's); else the template's name, a user name, or CUSTOM.
    private func kitTemplateLabel(_ line: EuclidLine) -> (text: String, isCustom: Bool) {
        let t = line.kitTemplateResolved
        if t == "custom" { return ("CUSTOM", true) }
        if t.hasPrefix("user:") { return (userKitName(String(t.dropFirst(5))) ?? "CUSTOM", false) }
        return (euclideousKitTemplate(id: t).name, false)   // "gm" / a built-in id ⇒ its name
    }
    /// A user template's name by id (from the app-level store), or nil if it was deleted (§4.4 ⇒ the lane shows CUSTOM).
    private func userKitName(_ id: String) -> String? { KitTemplateStore.load().first { $0.id == id }?.name }

    // MARK: - KIT CARD V2 — RANKS / NOTE / VEL rows + edit helpers

    /// §3.3 RANKS row — 8 cells (rank# / note# / note name / velocity bar) + the headphone. Tap selects (+ stopped audition);
    /// drag onto another cell copies note+velocity. The lane's EFFECTIVE kit is already baked into `kitNotesResolved` (§2.1).
    private func kitRanksRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, hpW: CGFloat = 30, gap: CGFloat = 6, cellGap: CGFloat = 3
        let notes = line.kitNotesResolved, vels = line.kitVelResolved
        let sel = lastSelectedKitRank[idx] ?? 0
        let laneCol = lane100(accent)
        let cellsW = max(1, fullWidth - labelW - hpW - gap)
        let cw = max(1, (cellsW - cellGap * 7) / 8)
        let frames = (0..<8).map { CGRect(x: CGFloat($0) * (cw + cellGap), y: 0, width: cw, height: 40) }
        let draggingHere = kitDragLane == idx && kitDragMoved
        return AnyView(HStack(spacing: 0) {
            Text("RANKS").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            ZStack(alignment: .leading) {
                ForEach(0..<8, id: \.self) { r in
                    kitRankCell(rank: r, note: Int(notes[r]), vel: Int(vels[r]), selected: r == sel, laneCol: laneCol,
                                dimmed: draggingHere && kitDragRank == r, target: draggingHere && kitDragTarget == r && kitDragRank != r, w: cw)
                        .frame(width: cw, height: 40).offset(x: frames[r].minX)
                }
            }
            .frame(width: cellsW, height: 40, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if kitDragLane != idx {
                        guard let sr = euclideousKitRankAtX(v.startLocation.x, cells: frames) else { return }
                        kitDragLane = idx; kitDragRank = sr; kitDragStart = v.startLocation; kitDragMoved = false; kitDragTarget = nil
                    }
                    guard kitDragLane == idx else { return }
                    if hypot(v.location.x - kitDragStart.x, v.location.y - kitDragStart.y) >= 8 { kitDragMoved = true }
                    kitDragTarget = kitDragMoved ? euclideousKitRankAtX(v.location.x, cells: frames) : nil
                }
                .onEnded { v in
                    defer { kitDragLane = nil; kitDragTarget = nil; kitDragMoved = false }
                    guard kitDragLane == idx else { return }
                    if !kitDragMoved { kitSelectRank(idx, kitDragRank) }
                    else if let tgt = euclideousKitRankAtX(v.location.x, cells: frames), tgt != kitDragRank { kitDragCopy(idx, from: kitDragRank, to: tgt) }
                })
            Spacer(minLength: gap)
            kitHeadphoneButton(idx).frame(width: hpW, height: 40)
        }
        .frame(width: fullWidth, height: height, alignment: .top))
    }
    /// §3.3 one rank cell.
    private func kitRankCell(rank: Int, note: Int, vel: Int, selected: Bool, laneCol: Color, dimmed: Bool, target: Bool, w: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 5).fill(laneCol.opacity(selected ? 0.30 : 0.13))
            RoundedRectangle(cornerRadius: 1.5).fill(laneCol).frame(width: max(2, (w - 6) * CGFloat(vel) / 100), height: 3).padding(.bottom, 2)   // the velocity bar
            VStack(spacing: 0) {
                Text("\(rank + 1)").font(.system(size: 7, weight: .regular, design: .monospaced)).foregroundColor(Color(hex: 0xAEB3BB))
                Text("\(note)").font(.system(size: 11.5, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).minimumScaleFactor(0.6)
                Text(euclideousNoteViewName(UInt8(note), flatKey: false)).font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: 0xAEB3BB)).lineLimit(1).minimumScaleFactor(0.6)
            }.padding(.top, 2)
        }
        .frame(height: 40).clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(target ? Color(hex: 0xF2F4F7) : (selected ? laneCol : .clear), lineWidth: 1.5))
        .opacity(dimmed ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rank \(rank + 1), note \(note), \(euclideousAccessibleNoteName(UInt8(note), flatKey: false)), velocity \(vel) percent")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
    /// §5 the headphone (rank preview). INTERIM: a momentary pool audition until the DRUM-card preview engine lands.
    private func kitHeadphoneButton(_ idx: Int) -> some View {
        Image(systemName: "headphones").font(.system(size: 14, weight: .semibold)).foregroundColor(Color(hex: 0xC9CDD4))
            .frame(width: 30, height: 40)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: 0x202228)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(hex: 0x33363E), lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if testLane != idx { onTestDown(idx) } }.onEnded { _ in onTestUp(idx) })
            .accessibilityElement(children: .ignore).accessibilityLabel("Preview ranks").accessibilityAddTraits(.isButton)
    }
    private func kitSelectRank(_ lane: Int, _ rank: Int) {
        lastSelectedKitRank[lane] = rank
        guard !clock.playing, lane < lines.count else { return }
        let note = Int(lines[lane].kitNotesResolved[rank])
        if let v = euclideousKitScaledVelocity(base: 100, kitVel: Int(lines[lane].kitVelResolved[rank])) { onKitAudition(lane, note, Int(v)) }
    }
    /// §3.3 drag-copy: source rank's note+velocity → target, mark custom (lane-level), select the target, sound nothing. One undo step.
    private func kitDragCopy(_ lane: Int, from: Int, to: Int) {
        guard lane < lines.count else { return }
        let n = lines[lane].kitNotesResolved[from], v = lines[lane].kitVelResolved[from]
        edit(lane) { l in var nn = l.kitNotesResolved, vv = l.kitVelResolved; nn[to] = n; vv[to] = v; l.kitNotes = nn; l.kitVel = vv; l.kitFollowsDefault = false; l.kitTemplate = "custom" }
        lastSelectedKitRank[lane] = to
    }
    /// §3.4 edit the selected rank's note (scrub / step); materialises the kit, marks custom; stopped ⇒ audition at the rank's velocity.
    private func kitEditNote(_ lane: Int, _ rank: Int, _ note: Int, first: Bool) {
        guard lane < lines.count else { return }
        editStep(lane, first) { l in var nn = l.kitNotesResolved; nn[rank] = UInt8(max(0, min(127, note))); l.kitNotes = nn; l.kitVel = l.kitVelResolved; l.kitFollowsDefault = false; l.kitTemplate = "custom" }
        if !clock.playing, let v = euclideousKitScaledVelocity(base: 100, kitVel: Int(lines[lane].kitVelResolved[rank])) { onKitAudition(lane, note, Int(v)) }
    }
    private func kitStepNote(_ lane: Int, _ rank: Int, by delta: Int, first: Bool) {
        guard lane < lines.count else { return }
        let cur = Int(lines[lane].kitNotesResolved[rank]); let nn = max(0, min(127, cur + delta)); guard nn != cur else { return }
        kitEditNote(lane, rank, nn, first: first)
    }
    /// §3.6 edit the selected rank's velocity.
    private func kitEditVel(_ lane: Int, _ rank: Int, _ vel: Int, first: Bool) {
        guard lane < lines.count else { return }
        editStep(lane, first) { l in var vv = l.kitVelResolved; vv[rank] = UInt8(max(0, min(100, vel))); l.kitVel = vv; l.kitNotes = l.kitNotesResolved; l.kitFollowsDefault = false; l.kitTemplate = "custom" }
    }
    /// §3.5 CONVERT TO DRUM — the selected rank's note becomes drumNote, mode DRUM; drum fields + the kit kept. One undo step.
    private func kitConvertToDrum(_ lane: Int) {
        guard lane < lines.count else { return }
        let n = lines[lane].kitNotesResolved[lastSelectedKitRank[lane] ?? 0]
        edit(lane) { $0.drumNote = n; $0.laneMode = .drum; $0.riffOn = true; $0.notesOn = true }   // DRUM LANE STRIP (2026-12-01, §1.1): CONVERT TO DRUM turns both play flags on in the same undo step
    }
    /// §3.4 NOTE row — the DRUM selector editing the SELECTED rank's note + CONVERT TO DRUM.
    private func kitNoteRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let rank = lastSelectedKitRank[idx] ?? 0
        let note = Int(line.kitNotesResolved[rank])
        let f = euclideousDrumRowFrames(rowWidth: fullWidth, rowHeight: height, labelW: EuclideousPoolTabMetrics.labelColumn)
        let laneCol = lane100(accent)
        let scrubbing = drumScrubLane == idx
        let shown = scrubbing ? drumScrubNote : note
        func posTL<V: View>(_ r: CGRect, _ content: () -> V) -> some View { content().frame(width: r.width, height: r.height, alignment: .center).offset(x: r.minX, y: r.minY) }
        return AnyView(ZStack(alignment: .topLeading) {
            posTL(f.label) { Text("NOTE").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: f.label.width, alignment: .leading).accessibilityHidden(true) }
            posTL(f.selector) { RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1E2026)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(laneCol, lineWidth: 1.5)) }
            posTL(f.leftDivider) { Rectangle().fill(Color(hex: 0x33363E)) }
            posTL(f.rightDivider) { Rectangle().fill(Color(hex: 0x33363E)) }
            posTL(f.field) { kitNoteField(idx: idx, rank: rank, shown: shown, note: note, laneCol: laneCol, scrubbing: scrubbing) }
            posTL(f.decButton) { kitNoteChevron(idx: idx, rank: rank, left: true, laneCol: laneCol) }
            posTL(f.incButton) { kitNoteChevron(idx: idx, rank: rank, left: false, laneCol: laneCol) }
            posTL(f.convert) { kitConvertButton(idx: idx) }
        }
        .frame(width: fullWidth, height: height, alignment: .topLeading))
    }
    private func kitNoteField(idx: Int, rank: Int, shown: Int, note: Int, laneCol: Color, scrubbing: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("\(shown)").font(.system(size: 24, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
                Text(euclideousNoteViewName(UInt8(shown), flatKey: false)).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("\(rank + 1)").font(.system(size: 7, weight: .regular, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A)).padding(.leading, 6).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 6).fill(scrubbing ? laneCol.opacity(0.18) : Color.clear))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let starting = drumScrubLane != idx
                if starting { drumScrubLane = idx; drumScrubStartNote = note; drumScrubNote = note; drumScrubWrote = false }
                let nn = euclideousDrumScrubNote(startNote: drumScrubStartNote, startY: v.startLocation.y, y: v.location.y)
                guard nn != drumScrubNote else { return }
                drumScrubNote = nn
                let cur = idx < lines.count ? Int(lines[idx].kitNotesResolved[rank]) : note
                if nn != cur { kitEditNote(idx, rank, nn, first: !drumScrubWrote); drumScrubWrote = true }
            }
            .onEnded { _ in drumScrubLane = nil })
        .accessibilityElement(children: .ignore).accessibilityLabel("Rank \(rank + 1) note").accessibilityValue("\(shown), \(euclideousAccessibleNoteName(UInt8(shown), flatKey: false))")
        .accessibilityAdjustableAction { d in kitStepNote(idx, rank, by: d == .increment ? 1 : -1, first: true) }
    }
    private func kitNoteChevron(idx: Int, rank: Int, left: Bool, laneCol: Color) -> some View {
        DrumSelectorChevron(left: left).stroke(laneCol, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: 10, height: 16).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard drumStepTask == nil else { return }
                    kitStepNote(idx, rank, by: left ? -1 : 1, first: true)
                    drumStepTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        while !Task.isCancelled { kitStepNote(idx, rank, by: left ? -1 : 1, first: false); try? await Task.sleep(nanoseconds: 80_000_000) }
                    }
                }
                .onEnded { _ in drumStepTask?.cancel(); drumStepTask = nil })
            .accessibilityElement(children: .ignore).accessibilityLabel(left ? "Note down" : "Note up").accessibilityAddTraits(.isButton)
    }
    private func kitConvertButton(idx: Int) -> some View {
        VStack(spacing: 1) { Text("CONVERT").tracking(0.1 * 9.5); Text("TO DRUM").tracking(0.1 * 9.5) }
            .font(.system(size: 9.5, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xB4B9C1)).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: 0x22242A)))
            .contentShape(Rectangle()).onTapGesture { kitConvertToDrum(idx) }
            .accessibilityElement(children: .ignore).accessibilityLabel("Convert to drum").accessibilityAddTraits(.isButton)
    }
    /// §3.6 VEL row — a single-thumb slider for the selected rank's velocity.
    private func kitVelRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let rank = lastSelectedKitRank[idx] ?? 0
        let vel = Int(line.kitVelResolved[rank])
        let labelW = EuclideousPoolTabMetrics.labelColumn, valW: CGFloat = 46, gap: CGFloat = 8
        let sliderW = max(1, fullWidth - labelW - valW - gap * 2)
        return AnyView(HStack(spacing: 0) {
            Text("VEL").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            Spacer(minLength: gap)
            EuclideousKitVelSlider(value: vel, laneColor: lane100(accent), width: sliderW, height: height, onChange: { v, first in kitEditVel(idx, rank, v, first: first) })
                .accessibilityElement(children: .ignore).accessibilityLabel("Rank \(rank + 1) velocity").accessibilityValue("\(vel) percent")
                .accessibilityAdjustableAction { d in kitEditVel(idx, rank, max(0, min(100, vel + (d == .increment ? 5 : -5))), first: true) }
            Spacer(minLength: gap)
            Text("\(vel)%").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).frame(width: valW, alignment: .trailing)
        }
        .frame(width: fullWidth, height: height))
    }
    /// §4.3 SAVE — the system text alert, store the lane's kit as a user template, set `kitTemplate = user:<id>`.
    private func presentSaveKitAlert(lane: Int) {
        guard lane < lines.count else { return }
        let prefill = KitTemplateStore.prefillName(KitTemplateStore.load().map { $0.name })
        presentKitNameAlert(title: "SAVE KIT", prefill: prefill) { name in
            guard lane < self.lines.count else { return }
            let id = KitTemplateStore.save(name: name, notes: self.lines[lane].kitNotesResolved, vel: self.lines[lane].kitVelResolved)
            self.edit(lane) { $0.kitTemplate = "user:\(id)"; $0.kitFollowsDefault = false }
        }
    }
    /// §4.5 rename a user template (the same alert, title RENAME KIT).
    private func presentRenameKitAlert(id: String) {
        presentKitNameAlert(title: "RENAME KIT", prefill: userKitName(id) ?? "") { name in KitTemplateStore.rename(id: id, to: name) }
    }
    /// A text prompt (iOS-15 safe — SwiftUI's TextField-in-.alert is iOS 16; UIApplication.shared is extension-banned). Routed
    /// through `KitNameAlertPresenter` (mounted in `pageBody`), which presents a UIAlertController from its OWN window.
    private func presentKitNameAlert(title: String, prefill: String, onSave: @escaping (String) -> Void) {
        kitNameAlert = KitNameAlertRequest(title: title, prefill: prefill, onSave: onSave)
    }
    /// §4.2 the standalone kit picker (over the four lane cards' block): a KIT header + close, a USER section first, then GM / APPS / HARDWARE.
    private func kitPickerOverlay(lane: Int, block: CGSize) -> some View {
        let current = lane < lines.count ? lines[lane].kitTemplateResolved : "gm"
        #if DEBUG
        let builtins = euclideousKitTemplatesForPicker(includeCommunity: true)
        #else
        let builtins = euclideousKitTemplatesForPicker(includeCommunity: false)
        #endif
        let users = KitTemplateStore.load()
        func pickerRow(_ name: String, lit: Bool, _ tap: @escaping () -> Void) -> some View {
            HStack(spacing: 8) {
                if lit { Circle().fill(Color(hex: 0xF2F4F7)).frame(width: 8, height: 8) }
                Text(name).font(.system(size: 13, weight: .heavy, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.6).foregroundColor(Color(hex: lit ? 0x0D0F14 : 0xF2F4F7))
                Spacer(minLength: 0)
            }
            .padding(.leading, 12).frame(maxWidth: .infinity, minHeight: 40).frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 8).fill(lit ? Color(hex: 0xEDEFF3) : Color(hex: 0x2A2D34)))
            .contentShape(Rectangle()).onTapGesture(perform: tap)
            .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
        }
        return VStack(spacing: 10) {
            HStack {
                Text("KIT").font(.system(size: 15, weight: .heavy, design: .monospaced)).tracking(1).foregroundColor(Color(hex: 0xF2F4F7)).accessibilityAddTraits(.isHeader)
                Spacer()
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundColor(Color(hex: 0xAAB0BA)).frame(width: 40, height: 40).contentShape(Rectangle()).onTapGesture { kitPickerLane = nil }.accessibilityLabel("Close")
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    if !users.isEmpty {
                        Text("USER").font(.system(size: 10, weight: .heavy, design: .monospaced)).tracking(0.1 * 10).foregroundColor(Color(hex: 0x8A909A))
                        ForEach(users) { u in
                            pickerRow(u.name, lit: current == "user:\(u.id)") { applyUserKit(lane, u); kitPickerLane = nil }
                                .contextMenu {
                                    Button("Rename") { presentRenameKitAlert(id: u.id) }
                                    Button("Delete", role: .destructive) { KitTemplateStore.delete(id: u.id) }
                                }
                                .accessibilityAction(named: "Rename") { presentRenameKitAlert(id: u.id) }
                                .accessibilityAction(named: "Delete") { KitTemplateStore.delete(id: u.id) }
                        }
                    }
                    ForEach(builtins, id: \.id) { t in pickerRow(t.name, lit: current == t.id) { applyBuiltinKit(lane, t); kitPickerLane = nil } }
                }
            }
        }
        .padding(16)
        .frame(width: block.width, height: block.height, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x1A1C21)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: 0x2E3138), lineWidth: 1)))
    }
    /// §2.3 apply a built-in template: its notes + 100 velocities + the id; stop following; no default-kit change. One undo step.
    private func applyBuiltinKit(_ lane: Int, _ t: EuclideousKitTemplate) {
        edit(lane) { $0.kitNotes = t.notes; $0.kitVel = Array(repeating: 100, count: 8); $0.kitTemplate = t.id; $0.kitFollowsDefault = false }
        lastSelectedKitRank[lane] = 0
    }
    /// §4.2 apply a user template: its stored notes + velocities. One undo step.
    private func applyUserKit(_ lane: Int, _ u: EuclideousUserKit) {
        edit(lane) { $0.kitNotes = u.notes; $0.kitVel = u.vel; $0.kitTemplate = "user:\(u.id)"; $0.kitFollowsDefault = false }
        lastSelectedKitRank[lane] = 0
    }
    /// DRUM MODE §3.1: the KIT | DRUM switch — two equal segments in a #17191E well. The lit segment (while kitOn) is #EDEFF3 / ink #0D0F14 with the lane dot; unlit is #8A909A, no fill; with kitOn off neither is lit. A tap on an unlit
    /// segment sets kitOn + that fixedMode; a tap on the lit segment turns kitOn off (returns the stored sources). One undo step.
    private func kitDrumSwitch(_ idx: Int, _ line: EuclidLine, accent: Color, w: CGFloat, height: CGFloat) -> some View {
        let kitOn = line.kitOnResolved, mode = line.fixedModeResolved
        let h = min(EuclideousPoolTabMetrics.toggleH, height)
        func seg(_ title: String, _ m: EuclideousFixedMode) -> some View {
            let lit = kitOn && mode == m
            return HStack(spacing: 4) {
                if lit { Circle().fill(lane100(accent)).frame(width: 8, height: 8) }
                Text(title).font(.system(size: 13, weight: .heavy, design: .monospaced)).tracking(1.04).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundColor(Color(hex: lit ? 0x0D0F14 : 0x8A909A))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 7).fill(lit ? Color(hex: 0xEDEFF3) : .clear))
            .contentShape(Rectangle())
            .onTapGesture { edit(idx) { if $0.kitOnResolved && $0.fixedModeResolved == m { $0.kitOn = false } else { $0.kitOn = true; $0.fixedMode = m } } }
            .accessibilityElement(children: .ignore).accessibilityLabel(m == .kit ? "Kit" : "Drum")
            .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
        }
        return HStack(spacing: 3) { seg("KIT", .kit); seg("DRUM", .drum) }
            .padding(3)
            .frame(width: w, height: h)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: FourfoldStyle.card)))
            .frame(width: w, height: height)
    }
    /// DRUM MODE §3.4: the DRUM row — label, the drum button (name + note + chevron, opens the picker), and the ramp UP/DOWN switch.
    /// DRUM CARD V2 §3.3 — the DRUM row: label, the 190×46 scrub selector `‹ | NUMBER NAME | ›` (no drum name, no chevron
    /// affordance, no pop-up), then CONVERT DRUM TO KIT. Drag the number to scrub (12 pt/note), tap/hold ‹ › to step one note;
    /// it sounds as you go (live hits while playing, an audition while stopped, §2.2/§2.4).
    private func drumRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let note = Int(euclideousDrumNote(line, lane: idx))
        let f = euclideousDrumRowFrames(rowWidth: fullWidth, rowHeight: height, labelW: EuclideousPoolTabMetrics.labelColumn)
        let laneCol = lane100(accent)
        let scrubbing = drumScrubLane == idx
        let shown = scrubbing ? drumScrubNote : note
        func posTL<V: View>(_ r: CGRect, _ content: () -> V) -> some View {
            content().frame(width: r.width, height: r.height, alignment: .center).offset(x: r.minX, y: r.minY)
        }
        return AnyView(ZStack(alignment: .topLeading) {
            posTL(f.label) { Text("DRUM").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: f.label.width, alignment: .leading).accessibilityHidden(true) }
            posTL(f.selector) { RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1E2026)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(laneCol, lineWidth: 1.5)) }
            posTL(f.leftDivider) { Rectangle().fill(Color(hex: 0x33363E)) }
            posTL(f.rightDivider) { Rectangle().fill(Color(hex: 0x33363E)) }
            posTL(f.field) { drumField(idx: idx, shown: shown, docNote: note, laneCol: laneCol, scrubbing: scrubbing) }
            posTL(f.decButton) { drumChevron(idx: idx, left: true, laneCol: laneCol) }
            posTL(f.incButton) { drumChevron(idx: idx, left: false, laneCol: laneCol) }
            posTL(f.convert) { drumConvertButton(idx: idx) }
        }
        .frame(width: fullWidth, height: height, alignment: .topLeading))
    }
    /// §3.3 the field: `NUMBER NAME`, baseline-aligned, with the vertical scrub (12 pt/note) + the scrubbing fill.
    private func drumField(idx: Int, shown: Int, docNote: Int, laneCol: Color, scrubbing: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text("\(shown)").font(.system(size: 24, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
            Text(euclideousNoteViewName(UInt8(shown), flatKey: false)).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 6).fill(scrubbing ? laneCol.opacity(0.18) : Color.clear))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let starting = drumScrubLane != idx
                if starting { drumScrubLane = idx; drumScrubStartNote = docNote; drumScrubNote = docNote; drumScrubWrote = false }
                let nn = euclideousDrumScrubNote(startNote: drumScrubStartNote, startY: v.startLocation.y, y: v.location.y)
                guard nn != drumScrubNote else { return }
                drumScrubNote = nn
                let cur = idx < lines.count ? Int(euclideousDrumNote(lines[idx], lane: idx)) : docNote
                if nn != cur {
                    editStep(idx, !drumScrubWrote) { $0.drumNote = UInt8(nn) }   // §2.2 live; §1.3 one undo step per drag
                    drumScrubWrote = true
                    if !clock.playing { drumAudition(idx, nn) }                   // §2.4 stopped ⇒ audition; playing ⇒ the live hits are what you hear
                }
            }
            .onEnded { _ in drumScrubLane = nil })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Drum note")
        .accessibilityValue("\(shown), \(euclideousAccessibleNoteName(UInt8(shown), flatKey: false))")
        .accessibilityAdjustableAction { d in drumStepNote(idx, by: d == .increment ? 1 : -1, newStep: true) }
    }
    /// §3.3 a ‹ / › stepper: tap = ±1 (one undo step); hold repeats after 400 ms every 80 ms (one undo step from touch-down).
    private func drumChevron(idx: Int, left: Bool, laneCol: Color) -> some View {
        DrumSelectorChevron(left: left).stroke(laneCol, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: 10, height: 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard drumStepTask == nil else { return }
                    drumStepNote(idx, by: left ? -1 : 1, newStep: true)
                    drumStepTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        while !Task.isCancelled { drumStepNote(idx, by: left ? -1 : 1, newStep: false); try? await Task.sleep(nanoseconds: 80_000_000) }
                    }
                }
                .onEnded { _ in drumStepTask?.cancel(); drumStepTask = nil })
            .accessibilityElement(children: .ignore).accessibilityLabel(left ? "Note down" : "Note up").accessibilityAddTraits(.isButton)
    }
    /// §3.3 CONVERT DRUM TO KIT — two lines, filling the row; does what TO KIT did (one undo step).
    private func drumConvertButton(idx: Int) -> some View {
        VStack(spacing: 1) {
            Text("CONVERT DRUM").tracking(0.1 * 9.5); Text("TO KIT").tracking(0.1 * 9.5)
        }
        .font(.system(size: 9.5, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xB4B9C1)).multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: 0x22242A)))
        .contentShape(Rectangle()).onTapGesture { toKitFromDrum(lane: idx) }
        .accessibilityElement(children: .ignore).accessibilityLabel("Convert drum to kit").accessibilityAddTraits(.isButton)
    }
    /// §3.3 one-note step from the ‹ › steppers / VoiceOver — clamps 0–127; a stopped step auditions (§2.4).
    private func drumStepNote(_ idx: Int, by delta: Int, newStep: Bool) {
        guard idx < lines.count else { return }
        let cur = Int(euclideousDrumNote(lines[idx], lane: idx))
        let nn = max(0, min(127, cur + delta))
        guard nn != cur else { return }
        editStep(idx, newStep) { $0.drumNote = UInt8(nn) }
        if !clock.playing { drumAudition(idx, nn) }
    }
    /// §2.4 the stopped audition — the new note once, at full velocity, through the lane's outputs (reusing the kit one-shot). DRUM LADDER: drumHigh is decode-only now, so the preview plays at 100.
    private func drumAudition(_ idx: Int, _ note: Int) {
        guard idx < lines.count else { return }
        onKitAudition(idx, note, 100)
    }

    // MARK: - DRUM SWAP (ferry 2026-11-29) — the DRUM selector (filling), SWAP toggle + selector + HITS/OF/OFFSET, the pattern row, GRID

    /// §3.3 the DRUM note selector filling the row (no CONVERT) — reuses the DRUM CARD V2 field + ‹ › steppers.
    private func drumRowFilling(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn
        let note = Int(euclideousDrumNote(line, lane: idx)), laneCol = lane100(accent)
        let scrubbing = drumScrubLane == idx, shown = scrubbing ? drumScrubNote : note
        let selH = min(42, height)   // DRUM LADDER §3.1: the DRUM selector is 42 tall (was 46)
        return AnyView(HStack(spacing: 0) {
            Text("DRUM").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            HStack(spacing: 0) {
                drumChevron(idx: idx, left: true, laneCol: laneCol).frame(width: 44)
                Rectangle().fill(Color(hex: 0x33363E)).frame(width: 1, height: 22)
                drumField(idx: idx, shown: shown, docNote: note, laneCol: laneCol, scrubbing: scrubbing).frame(maxWidth: .infinity)
                Rectangle().fill(Color(hex: 0x33363E)).frame(width: 1, height: 22)
                drumChevron(idx: idx, left: false, laneCol: laneCol).frame(width: 44)
            }
            .frame(maxWidth: .infinity, maxHeight: selH)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1E2026)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(laneCol, lineWidth: 1.5))
        }.frame(width: fullWidth, height: height))
    }

    /// §3.4 the SWAP row: toggle (label column) · the swap-note selector (140) · HITS · OF · OFFSET (filling).
    private func swapRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, on = line.swapOnResolved, laneCol = lane100(accent)
        let selH = min(42, height)
        return AnyView(HStack(spacing: 0) {
            swapPills(idx, line, laneCol: laneCol).frame(width: labelW, alignment: .leading)
            swapSelector(idx, line, on: on, laneCol: laneCol).frame(width: 140, height: selH)
            Spacer(minLength: 6)
            HStack(spacing: 4) {
                swapBox(idx, line, field: 0, on: on).frame(maxWidth: .infinity)
                swapBox(idx, line, field: 1, on: on).frame(maxWidth: .infinity)
                swapBox(idx, line, field: 2, on: on).frame(maxWidth: .infinity)
            }.frame(maxWidth: .infinity, maxHeight: selH)
        }.frame(width: fullWidth, height: height))
    }

    /// AMENDMENT 1 §3.1/§3.2 — the two mode pills, SWAP above LAYER. Tap an unlit pill ⇒ second drum on in that mode; tap the lit pill ⇒ off (mode kept). At most one lit; neither while swapOn is false. One undo step.
    private func swapPills(_ idx: Int, _ line: EuclidLine, laneCol: Color) -> some View {
        let on = line.swapOnResolved, mode = line.swapModeResolved
        func pill(_ title: String, _ m: EuclideousSwapMode) -> some View {
            let lit = on && mode == m
            return HStack(spacing: 3) {
                if lit { Circle().fill(laneCol).frame(width: 5, height: 5) }
                Text(title).font(.system(size: 7.5, weight: .heavy, design: .monospaced)).tracking(0.05 * 7.5)
                    .foregroundColor(Color(hex: lit ? 0x0D0F14 : 0x8A909A))
            }
            .frame(width: 44, height: 19)
            .background(RoundedRectangle(cornerRadius: 5).fill(lit ? Color(hex: 0xEDEFF3) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(lit ? .clear : Color(hex: 0x33363E), lineWidth: 1))
            .contentShape(Rectangle())
            .onTapGesture { edit(idx) { if lit { $0.swapOn = false } else { $0.swapOn = true; $0.swapMode = m } } }   // §3.2 tap lit = off (keep mode); tap unlit = on in that mode
            .accessibilityElement(children: .ignore).accessibilityLabel(m == .swap ? "Swap" : "Layer").accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
        }
        return VStack(spacing: 3) { pill("SWAP", .swap); pill("LAYER", .layer) }
    }

    /// §3.4 the swap-note selector — ‹ field › like the DRUM selector; OFF shows "OFF"; a tap while off turns SWAP on without changing the note.
    private func swapSelector(_ idx: Int, _ line: EuclidLine, on: Bool, laneCol: Color) -> some View {
        let note = Int(line.swapNoteResolved(lane: idx))
        let scrubbing = swapScrubLane == idx, shown = scrubbing ? swapScrubNote : note
        return HStack(spacing: 0) {
            swapChevron(idx, left: true, on: on, laneCol: laneCol).frame(width: 28)
            Rectangle().fill(Color(hex: 0x33363E)).frame(width: 1, height: 22)
            swapField(idx, shown: shown, docNote: note, on: on, laneCol: laneCol, scrubbing: scrubbing).frame(maxWidth: .infinity)
            Rectangle().fill(Color(hex: 0x33363E)).frame(width: 1, height: 22)
            swapChevron(idx, left: false, on: on, laneCol: laneCol).frame(width: 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1E2026)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? laneCol : Color(hex: 0x33363E), style: StrokeStyle(lineWidth: on ? 1.5 : 1, dash: on ? [4, 3] : [])))
        .opacity(euclideousSwapOffDim(on: on))   // DRUM LADDER AMEND 1 §2.1: SWAP off ⇒ the selector dims to 42 % like the boxes + pattern, so the whole SWAP area reads as off
    }
    private func swapField(_ idx: Int, shown: Int, docNote: Int, on: Bool, laneCol: Color, scrubbing: Bool) -> some View {
        Group {
            if on {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(shown)").font(.system(size: 18, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
                    Text(euclideousNoteViewName(UInt8(shown), flatKey: false)).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                }
            } else {
                Text("OFF").font(.system(size: 13, weight: .heavy, design: .monospaced)).tracking(0.1 * 13).foregroundColor(Color(hex: 0x6E7480))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 6).fill(scrubbing ? laneCol.opacity(0.18) : .clear))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard on else { return }   // off: a tap (onEnded, no drag) turns it on; a drag does nothing until on
                let starting = swapScrubLane != idx
                if starting { swapScrubLane = idx; swapScrubStartNote = docNote; swapScrubNote = docNote; swapScrubWrote = false }
                let nn = euclideousDrumScrubNote(startNote: swapScrubStartNote, startY: v.startLocation.y, y: v.location.y)
                guard nn != swapScrubNote else { return }
                swapScrubNote = nn
                let cur = idx < lines.count ? Int(lines[idx].swapNoteResolved(lane: idx)) : docNote
                if nn != cur {
                    editStep(idx, !swapScrubWrote) { $0.swapNote = UInt8(nn) }
                    swapScrubWrote = true
                    if !clock.playing { swapAudition(idx, nn) }
                }
            }
            .onEnded { _ in
                if !on { edit(idx) { $0.swapOn = true } }   // §3.4 off: a tap turns SWAP on without changing the note
                swapScrubLane = nil
            })
        .accessibilityElement(children: .ignore).accessibilityLabel("Second drum note")
        .accessibilityValue(on ? "\(shown), \(euclideousAccessibleNoteName(UInt8(shown), flatKey: false))" : "off")
        .accessibilityAdjustableAction { d in guard on else { return }; swapStepNote(idx, by: d == .increment ? 1 : -1, newStep: true) }
    }
    private func swapChevron(_ idx: Int, left: Bool, on: Bool, laneCol: Color) -> some View {
        DrumSelectorChevron(left: left).stroke(on ? laneCol : Color(hex: 0x4A4E57), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: 8, height: 13).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard swapStepTask == nil else { return }
                    if !on { edit(idx) { $0.swapOn = true }; return }
                    swapStepNote(idx, by: left ? -1 : 1, newStep: true)
                    swapStepTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        while !Task.isCancelled { swapStepNote(idx, by: left ? -1 : 1, newStep: false); try? await Task.sleep(nanoseconds: 80_000_000) }
                    }
                }
                .onEnded { _ in swapStepTask?.cancel(); swapStepTask = nil })
            .accessibilityElement(children: .ignore).accessibilityLabel(left ? "Second drum note down" : "Second drum note up").accessibilityAddTraits(.isButton)
    }
    private func swapStepNote(_ idx: Int, by delta: Int, newStep: Bool) {
        guard idx < lines.count else { return }
        let cur = Int(lines[idx].swapNoteResolved(lane: idx)), nn = max(0, min(127, cur + delta))
        guard nn != cur else { return }
        editStep(idx, newStep) { $0.swapNote = UInt8(nn) }
        if !clock.playing { swapAudition(idx, nn) }
    }
    /// §2.5 the stopped swap audition — the new swap note once at drumHigh through the lane's outputs.
    private func swapAudition(_ idx: Int, _ note: Int) {
        guard idx < lines.count else { return }
        onKitAudition(idx, note, 100)   // DRUM LADDER: drumHigh decode-only — the swap-note preview plays at 100
    }

    /// §3.4 one of HITS · OF · OFFSET — label over value; a vertical drag changes it 1 per 16 pt (up raises), within §1.3.
    private func swapBox(_ idx: Int, _ line: EuclidLine, field: Int, on: Bool) -> some View {
        let of = line.swapOfResolved
        let litCount = line.swapCustomResolved?.filter { $0 }.count ?? line.swapHitsResolved
        let (label, value): (String, Int) = field == 0 ? ("HITS", litCount) : (field == 1 ? ("OF", of) : ("OFFSET", line.swapOffsetResolved))
        return VStack(spacing: 2) {
            Text(label).font(.system(size: 7, weight: .semibold, design: .monospaced)).tracking(0.08 * 7).foregroundColor(Color(hex: 0x8A909A))
            Text("\(value)").font(.system(size: 16, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1E2026)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0x33363E), lineWidth: 1))
        .opacity(euclideousSwapOffDim(on: on)).allowsHitTesting(on)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let starting = swapBoxDragLane != idx || swapBoxDragField != field
                if starting { swapBoxDragLane = idx; swapBoxDragField = field; swapBoxDragStart = value; swapBoxDragWrote = false }
                let delta = Int((v.startLocation.y - v.location.y) / 16)   // up raises
                swapApplyBox(idx, field: field, to: swapBoxDragStart + delta, newStep: !swapBoxDragWrote)
                if swapBoxDragStart + delta != value { swapBoxDragWrote = true }
            }
            .onEnded { _ in swapBoxDragLane = nil })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(field == 0 ? "Second drum hits" : (field == 1 ? "Second drum of" : "Second drum offset"))
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { d in swapApplyBox(idx, field: field, to: value + (d == .increment ? 1 : -1), newStep: true) }
    }
    /// §1.3 write one of the three values, clamped; HITS/OF clear the custom pattern.
    private func swapApplyBox(_ idx: Int, field: Int, to raw: Int, newStep: Bool) {
        guard idx < lines.count else { return }
        editStep(idx, newStep) { l in
            switch field {
            case 0:  l.swapHits = UInt8(max(1, min(l.swapOfResolved, raw))); l.swapCustom = nil   // §3.4 dragging HITS clears custom
            case 1:  l.swapOf = UInt8(max(1, min(32, raw))); EuclidLine.swapClamp(&l, ofChanged: true)
            default: l.swapOffset = UInt8(max(0, min(l.swapOfResolved - 1, raw)))
            }
        }
    }

    /// §3.5 the swap pattern as a Euclid lane — cells + a gesture (vertical hits, horizontal offset, tap toggles a cell).
    private func swapPatternRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, on = line.swapOnResolved, laneCol = lane100(accent)
        let of = line.swapOfResolved
        let isLayer = line.swapModeResolved == .layer   // AMENDMENT 1 §3.3: a lit cell is drawn by mode
        let cells = euclideousSwapPatternCells(width: fullWidth, height: height, labelW: labelW, of: of)
        let mask = euclideousSwapPattern(hits: line.swapHitsResolved, of: of, offset: line.swapOffsetResolved, custom: line.swapCustomResolved)
        return AnyView(ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                for (j, r) in cells.enumerated() {
                    let lit = (mask >> UInt32(j)) & 1 == 1
                    let path = Path(roundedRect: r, cornerRadius: 3)
                    if lit && isLayer {   // LAYER: lane colour at 85% with a 2 pt white border
                        ctx.fill(path, with: .color(laneCol.opacity(0.85)))
                        ctx.stroke(path, with: .color(Color(hex: 0xF2F4F7)), lineWidth: 2)
                    } else {
                        ctx.fill(path, with: .color(Color(hex: lit ? 0x17191E : 0x24262B)))
                        if lit {   // SWAP: hollow — #17191E + a 2 pt lane border + an inner ring
                            ctx.stroke(path, with: .color(laneCol), lineWidth: 2)
                            ctx.stroke(Path(roundedRect: r.insetBy(dx: 3, dy: 3), cornerRadius: 2), with: .color(laneCol.opacity(0.22)), lineWidth: 3)
                        }
                    }
                }
            }
            .frame(width: fullWidth, height: height)
            .opacity(euclideousSwapOffDim(on: on)).allowsHitTesting(on)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let starting = swapPatLane != idx
                    if starting { swapPatLane = idx; swapPatAxis = 0; swapPatStartHits = line.swapHitsResolved; swapPatStartOffset = line.swapOffsetResolved; swapPatWrote = false }
                    let dx = v.location.x - v.startLocation.x, dy = v.location.y - v.startLocation.y
                    if swapPatAxis == 0 { if abs(dx) > 8 || abs(dy) > 8 { swapPatAxis = abs(dx) > abs(dy) ? 2 : 1 } else { return } }
                    if swapPatAxis == 1 {   // vertical → hits (up raises), clear custom
                        let nn = max(1, min(of, swapPatStartHits + Int((-dy / 16).rounded())))
                        editStep(idx, !swapPatWrote) { $0.swapHits = UInt8(nn); $0.swapCustom = nil }; swapPatWrote = true
                    } else {                 // horizontal → offset wrap, rotating a custom with it
                        let cw = cells.first.map { $0.width + 2 } ?? 1
                        let steps = Int((dx / max(1, cw)).rounded())
                        let noff = ((swapPatStartOffset + steps) % of + of) % of
                        editStep(idx, !swapPatWrote) { l in
                            if let c = l.swapCustomResolved { l.swapCustom = euclideousSwapRotateCustom(c, by: noff - l.swapOffsetResolved) }
                            l.swapOffset = UInt8(noff)
                        }; swapPatWrote = true
                    }
                }
                .onEnded { v in
                    defer { swapPatLane = nil }
                    guard swapPatAxis == 0 else { return }   // a drag: no tap
                    if let j = cells.firstIndex(where: { $0.contains(v.startLocation) }),
                       let cells2 = euclideousSwapToggleCell(hits: line.swapHitsResolved, of: of, offset: line.swapOffsetResolved, custom: line.swapCustomResolved, cell: j) {
                        edit(idx) { $0.swapCustom = cells2 }   // §3.5 one undo step; a tap that would clear the last lit cell returns nil ⇒ no edit
                    }
                })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Second drum pattern")
            .accessibilityValue(line.swapCustomResolved != nil ? "custom, \(line.swapCustomResolved!.filter { $0 }.count) of \(of)" : "\(line.swapHitsResolved) of \(of), offset \(line.swapOffsetResolved)")
        }.frame(width: fullWidth, height: height, alignment: .topLeading))
    }

    /// §3.6 the bottom row — GRID (placeholder, does nothing) + APPLY TO ALL filling the rest.
    // DRUM LADDER (ferry 2026-11-29, §3.2-§3.5): the LADDER row — 8 role cells (tap to cycle, stopped ⇒ audition) + the DYN box.
    private func ladderRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, laneCol = lane100(accent)
        let roles = line.ladderRolesResolved
        let f = euclideousLadderRowFrames(rowWidth: fullWidth, rowHeight: height, labelW: labelW)
        func posTL<V: View>(_ r: CGRect, _ content: () -> V) -> some View { content().frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
        func fillPct(_ role: EuclideousDrumRole) -> Double { switch role { case .ghost: return 0.10; case .normal: return 0.15; case .accent: return 0.20; case .flam: return 0.25; case .roll: return 0.30 } }
        return AnyView(ZStack(alignment: .topLeading) {
            Text("LADDER").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key))
                .frame(width: labelW, alignment: .leading).offset(y: (height - 12) / 2).accessibilityHidden(true)
            ForEach(0..<8, id: \.self) { r in
                let role = roles[r]
                posTL(f.cells[r]) {
                    VStack(spacing: 0) {
                        Text("\(r + 1)").font(.system(size: 7, weight: .regular, design: .monospaced)).foregroundColor(Color(hex: 0xAEB3BB))
                        Spacer(minLength: 0)
                        ladderGlyph(role).frame(height: 16)
                    }
                    .padding(.init(top: 4, leading: 0, bottom: 5, trailing: 0))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 5).fill(laneCol.opacity(fillPct(role))))
                    .contentShape(Rectangle())
                    .onTapGesture { ladderCycle(idx, rank: r) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Rank \(r + 1), \(role.rawValue.lowercased())")
                    .accessibilityHint("next: \(euclideousDrumNextRole(role).rawValue.lowercased())")
                    .accessibilityAddTraits(.isButton)
                }
            }
            posTL(f.dyn) { dynBox(idx, line) }
        }.frame(width: fullWidth, height: height, alignment: .topLeading))
    }
    /// §3.3 — the role glyph (#F2F4F7, bottom-centred): GHOST dot, NORMAL short bar, ACCENT tall bar, FLAM small+tall, ROLL three bars.
    private func ladderGlyph(_ role: EuclideousDrumRole) -> some View {
        let ink = Color(hex: 0xF2F4F7)
        func bar(_ w: CGFloat, _ h: CGFloat, _ op: Double = 1) -> some View { RoundedRectangle(cornerRadius: 1).fill(ink.opacity(op)).frame(width: w, height: h) }
        return Group {
            switch role {
            case .ghost:  Circle().fill(ink).frame(width: 5, height: 5).padding(.bottom, 1)
            case .normal: bar(4, 8)
            case .accent: bar(4, 15)
            case .flam:   HStack(alignment: .bottom, spacing: 2) { bar(3, 6, 0.7); bar(4, 15) }
            case .roll:   HStack(alignment: .bottom, spacing: 2) { bar(2, 9); bar(2, 9); bar(2, 9) }
            }
        }.frame(maxHeight: .infinity, alignment: .bottom)
    }
    /// §3.5 — the DYN box: a vertical drag changes it 5 per 12 pt (up raises), 0…100; nothing sounds.
    private func dynBox(_ idx: Int, _ line: EuclidLine) -> some View {
        let v = line.dynResolved
        return VStack(spacing: 2) {
            Text("DYN").font(.system(size: 7, weight: .semibold, design: .monospaced)).tracking(0.08 * 7).foregroundColor(Color(hex: 0x8A909A))
            Text("\(v)%").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1E2026)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0x33363E), lineWidth: 1))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { g in
                let starting = dynDragLane != idx
                if starting { dynDragLane = idx; dynDragStart = v; dynDragWrote = false }
                let nv = max(0, min(100, dynDragStart + Int(((g.startLocation.y - g.location.y) / 12).rounded()) * 5))   // §3.5 up raises, 5 per 12 pt
                if nv != line.dynResolved { editStep(idx, !dynDragWrote) { $0.dyn = UInt8(nv) }; dynDragWrote = true }
            }
            .onEnded { _ in dynDragLane = nil })
        .accessibilityElement(children: .ignore).accessibilityLabel("Dynamics").accessibilityValue("\(v) percent")
        .accessibilityAdjustableAction { d in edit(idx) { $0.dyn = UInt8(max(0, min(100, line.dynResolved + (d == .increment ? 5 : -5)))) } }
    }
    /// §3.4 — cycle a rank's role (one undo step); stopped ⇒ audition that role once on drumNote.
    private func ladderCycle(_ idx: Int, rank r: Int) {
        guard idx < lines.count else { return }
        let next = euclideousDrumNextRole(lines[idx].ladderRolesResolved[r])
        edit(idx) { var roles = $0.ladderRolesResolved; roles[r] = next; $0.ladderRoles = roles }
        if !clock.playing {
            let vel = euclideousDrumRoleVelocity(next, dyn: lines[idx].dynResolved)
            if let v = euclideousKitScaledVelocity(base: 100, kitVel: vel) { onKitAudition(idx, Int(euclideousDrumNote(lines[idx], lane: idx)), Int(v)) }   // §3.4 (flam/roll doubling in the audition is a simplified single note — device-owed)
        }
    }

    // AMENDMENT 1 §3.4: the DRUM bottom row (GRID placeholder + APPLY TO ALL) is removed — `swapBottomRow` deleted. MELODIC keeps `inputsApplyAllButton` (its own call in the MELODIC body).
    /// §4.2 TO KIT: turn the drum + its ramp into a kit (notes = drum note, names = drum GM name, velocities = the ramp), and switch the lane to KIT — one undo step. The drum's own fields are unchanged, so switching back to DRUM restores it; undo brings back the old kit + mode.
    private func toKitFromDrum(lane: Int) {
        let l = lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all)
        let k = euclideousKitFromDrum(l, lane: lane)
        edit(lane) { $0.kitNotes = k.notes; $0.kitNames = k.names; $0.kitVel = k.vel; $0.laneMode = .kit; $0.kitTemplate = nil }   // KIT TEMPLATES §2.3: TO KIT resets the template to gm
    }
    /// §3.4 the ramp UP | DOWN switch — two segments, each a four-bar icon; the selected one filled.
    private func drumRampSwitch(_ idx: Int, _ line: EuclidLine, w: CGFloat, height: CGFloat) -> some View {
        let ramp = line.drumRampResolved
        // CLEARER RAMP (Paul 2026-11-26): an up / down ARROW beside the bars so the ramp direction reads at a glance (the bars alone were ambiguous).
        func seg(_ r: EuclideousDrumRamp) -> some View {
            let sel = ramp == r
            let ink = Color(hex: sel ? 0xF2F4F7 : 0x8A909A)
            return HStack(spacing: 4) {
                Image(systemName: r == .up ? "arrow.up" : "arrow.down").font(.system(size: 11, weight: .heavy)).foregroundColor(ink)
                EuclideousRampBars(up: r == .up).frame(width: 20, height: 16).foregroundColor(ink)
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 7).fill(sel ? Color(hex: 0x2A2D34) : .clear))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(sel ? Color(hex: 0x3A3E47) : .clear, lineWidth: 1))
                .contentShape(Rectangle()).onTapGesture { if !sel { edit(idx) { $0.drumRamp = r } } }
                .accessibilityElement(children: .ignore).accessibilityLabel(r == .up ? "Ramp up" : "Ramp down").accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
        }
        return HStack(spacing: 3) { seg(.up); seg(.down) }.padding(3).frame(width: w, height: height)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: FourfoldStyle.card)))
    }
    /// DRUM MODE §3.5: the VEL row — low %, a two-thumb slider, high %. A drag sounds nothing; one undo step per thumb drag; the thumbs meet but never cross.
    /// DRUM CARD V2 §3.4 — the VEL section (96 tall): the 8 rank-velocity BARS + the two-thumb slider on the left, a 40-wide
    /// right column with the headphone (the rank preview, §4) + the vertical UP/DOWN ramp switch.
    private func drumVelRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, rightW: CGFloat = 40, gap: CGFloat = 8
        let low = line.drumLowResolved, high = line.drumHighResolved, ramp = line.drumRampResolved
        let laneCol = lane100(accent)
        let leftW = max(1, fullWidth - labelW - rightW - gap)
        let (colW, xs) = euclideousDrumVelColumns(width: leftW)
        let lowW: CGFloat = 34, highW: CGFloat = 38, sgap: CGFloat = 8
        let sliderW = max(1, leftW - lowW - highW - sgap * 2)
        let velOf: (Int) -> Int = { euclideousDrumRampVel(rank: $0, low: low, high: high, ramp: ramp) }
        return AnyView(HStack(alignment: .top, spacing: 0) {
            Text("VEL").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            VStack(spacing: 0) {   // left: bars + slider
                ZStack(alignment: .topLeading) {
                    ForEach(0..<8, id: \.self) { r in drumVelBar(vel: velOf(r + 1), rank: r + 1, laneCol: laneCol, w: colW).offset(x: xs[r]) }
                }
                .frame(width: leftW, height: 66, alignment: .topLeading)
                .accessibilityElement(children: .ignore).accessibilityLabel("Velocity ramp").accessibilityValue("rank 1, \(velOf(1)) percent, to rank 8, \(velOf(8)) percent")
                HStack(spacing: sgap) {   // the slider row, 30 tall
                    Text("\(low)%").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).frame(width: lowW, alignment: .trailing)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Lowest velocity").accessibilityValue("\(low) percent")
                        .accessibilityAdjustableAction { d in let v = max(0, min(high, low + (d == .increment ? 5 : -5))); edit(idx) { $0.drumLow = UInt8(v) } }
                    EuclideousDrumVelSlider(low: low, high: high, laneColor: laneCol, width: sliderW, height: 30,
                                            onChange: { nl, nh, first in editStep(idx, first) { $0.drumLow = UInt8(max(0, min(100, nl))); $0.drumHigh = UInt8(max(0, min(100, nh))) } },
                                            dragging: $drumVelDragging)
                    Text("\(high)%").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).frame(width: highW, alignment: .leading)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Highest velocity").accessibilityValue("\(high) percent")
                        .accessibilityAdjustableAction { d in let v = max(low, min(100, high + (d == .increment ? 5 : -5))); edit(idx) { $0.drumHigh = UInt8(v) } }
                }.frame(width: leftW, height: 30)
            }.frame(width: leftW, height: height)
            Spacer(minLength: gap)
            VStack(spacing: 6) {   // right 40: headphone + vertical ramp
                drumHeadphoneButton(idx)
                drumRampSwitchVertical(idx, line, laneCol: laneCol)
            }.frame(width: rightW, height: height)
        }
        .frame(width: fullWidth, height: height, alignment: .top))
    }
    /// §3.4 one velocity bar: the velocity number, a bar `42 × vel/100` tall (≥ 2), the rank number; bottom-aligned.
    private func drumVelBar(vel: Int, rank: Int, laneCol: Color, w: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text("\(vel)").font(.system(size: 8.5, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7))
            Spacer(minLength: 2)
            RoundedRectangle(cornerRadius: 3).fill(laneCol.opacity(0.2 + 0.6 * Double(vel) / 100)).frame(height: max(2, 42 * CGFloat(vel) / 100))
            Text("\(rank)").font(.system(size: 7, weight: .regular, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A)).padding(.top, 2)
        }.frame(width: w, height: 66, alignment: .bottom)
    }
    /// §3.4 / §4 the headphone — the rank preview button. INTERIM (slice 4): a momentary pool audition; the §4 8-step preview lands in the next slice.
    private func drumHeadphoneButton(_ idx: Int) -> some View {
        Image(systemName: "headphones").font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0xC9CDD4))
            .frame(width: 40, height: 34)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x202228)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0x33363E), lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if testLane != idx { onTestDown(idx) } }.onEnded { _ in onTestUp(idx) })
            .accessibilityElement(children: .ignore).accessibilityLabel("Preview ranks").accessibilityAddTraits(.isButton)
    }
    /// §3.4 the vertical UP/DOWN ramp switch (UP above DOWN).
    private func drumRampSwitchVertical(_ idx: Int, _ line: EuclidLine, laneCol: Color) -> some View {
        let ramp = line.drumRampResolved
        func seg(_ r: EuclideousDrumRamp) -> some View {
            let sel = ramp == r
            let ink = Color(hex: sel ? 0xF2F4F7 : 0x8A909A)
            return VStack(spacing: 2) {
                Image(systemName: r == .up ? "arrow.up" : "arrow.down").font(.system(size: 10, weight: .heavy)).foregroundColor(ink)
                EuclideousRampBars(up: r == .up).frame(width: 18, height: 12).foregroundColor(ink)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 7).fill(sel ? Color(hex: 0x2A2D34) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(sel ? Color(hex: 0x3A3E47) : .clear, lineWidth: 1))
            .contentShape(Rectangle()).onTapGesture { if !sel { edit(idx) { $0.drumRamp = r } } }
            .accessibilityElement(children: .ignore).accessibilityLabel(r == .up ? "Ramp up" : "Ramp down").accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
        }
        return VStack(spacing: 3) { seg(.up); seg(.down) }.padding(3).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: FourfoldStyle.card)))
    }
    // DRUM CARD V2 §5: `openDrumPicker` is REMOVED — DRUM opens no overlay; the drum is chosen on the card (§3.3). The kit
    // editor's own DRUM button (kit ferry §4.5) is a different path and stays; `kitEditorIsDrumPicker` is now always false.
    /// §2.3a: one SOURCES toggle chip (MIDI IN / PICK / KEY) — NEUTRAL fills with a small lane-colour LAMP (the only lane colour in the row). On: #30333B / 1 pt #454952 / label #F2F4F7 / filled lane lamp. Off: #202227 / 1 pt #2B2D33 / label #8A909A / a 0.75 pt #4A4E57 ring lamp, no fill. Padding 0 8, a 4.5 pt lamp, sp5, then the label.
    private func poolSourceChip(_ name: String, on: Bool, w: CGFloat, height: CGFloat, accent: Color, ax: String, axValue: String, tap: @escaping () -> Void) -> some View {
        HStack(spacing: 5) {
            poolSourceLamp(on: on, accent: accent)
            Text(name).font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.5).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))   // STYLE PASS 1 §3.2 (was #F2F4F7/#8A909A)
        }
        .padding(.horizontal, 8)
        .frame(width: w, height: min(EuclideousPoolTabMetrics.toggleH, height), alignment: .leading)
        // STYLE PASS 1 §3.2: on = the selected pair, off = the control tone, no border (was #30333B/#202227 + #454952/#2B2D33 borders); the lane LAMP is unchanged (the row's one lane signal).
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: FourfoldSelect.switchFill(on))))
        .frame(width: w, height: height)
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ax)
        .accessibilityValue(axValue)
        .accessibilityAddTraits(.isButton)
        .ringToggleTrait()
    }
    /// §2.3a: the SOURCES lamp — a 4.5 pt circle, filled lane100 when on, a 0.75 pt #4A4E57 ring (no fill) when off.
    private func poolSourceLamp(on: Bool, accent: Color) -> some View {
        Circle().fill(on ? lane100(accent) : Color.clear).frame(width: 4.5, height: 4.5)
            .overlay(on ? nil : Circle().strokeBorder(Color(hex: 0x4A4E57), lineWidth: 0.75))
    }
    /// §2.3b: the CHORDS group — ONE container (a source toggle + its 1|2 grid chooser read as one control). The container takes CHORDS's on/off fill + border; the CHORDS toggle (lamp + label, no border of its own) fills the left, the two
    /// 23 × 21 segments sit at the trailing edge (inset 2, sp2). A segment tap picks that grid AND turns CHORDS on; a tap on the left toggles CHORDS. Selected grid while CHORDS on: #DFE3EA / ink #0D0F14; while off: no fill, a 0.75 pt #5C626C
    /// border, #AAB0BA (the chosen grid is kept as an outline); unselected: no fill, #8A909A. One undo step per tap.
    private func poolChordGroup(_ idx: Int, _ line: EuclidLine, w: CGFloat, height: CGFloat, accent: Color, kitOn: Bool = false) -> some View {
        func kitOff(_ l: inout EuclidLine) { if l.kitOnResolved { l.kitOn = false } }   // KIT SOURCE §5.3: a tap on the dimmed CHORDS group turns KIT off too, in the same undo step
        let chordsOn = line.poolSrcOn(1) || line.poolSrcOn(4)
        let grid = line.poolSrcOn(4) ? 1 : 0
        let h = min(EuclideousPoolTabMetrics.toggleH, height)
        let seg: CGFloat = 23, segH: CGFloat = 21, segGap: CGFloat = 2, segInset: CGFloat = 2
        let segsW = seg * 2 + segGap
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 5).fill(Color(hex: chordsOn ? 0x30333B : 0x202227))
            RoundedRectangle(cornerRadius: 5).strokeBorder(Color(hex: chordsOn ? 0x454952 : 0x2B2D33), lineWidth: 1)
            HStack(spacing: 5) {   // the CHORDS toggle, left, no border of its own
                poolSourceLamp(on: chordsOn, accent: accent)
                Text("CHORDS").font(.system(size: 11, weight: .heavy, design: .monospaced)).tracking(0.5).lineLimit(1).minimumScaleFactor(0.7).foregroundColor(Color(hex: chordsOn ? 0xF2F4F7 : 0x8A909A))
            }
            .padding(.leading, 8)
            .frame(width: max(1, w - segsW - segInset), height: h, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { edit(idx) { l in kitOff(&l); if l.poolSrcOn(1) || l.poolSrcOn(4) { l.setPoolSrc(1, false); l.setPoolSrc(4, false) } else { l.setPoolSrc(1, true) } } }
            .accessibilityElement(children: .ignore).accessibilityLabel("Chords, lane \(idx + 1)").accessibilityValue(euclideousPoolSourceValue(on: chordsOn)).accessibilityAddTraits(.isButton)
            HStack(spacing: segGap) {   // the 1 | 2 segments, trailing
                ForEach(0..<2, id: \.self) { g in
                    let sel = chordsOn && grid == g
                    let outline = !chordsOn && grid == g                                    // the kept grid while CHORDS is off
                    Text(g == 0 ? "1" : "2").font(.system(size: 7.5, weight: .heavy, design: .monospaced)).lineLimit(1)
                        .foregroundColor(Color(hex: sel ? 0x0D0F14 : (outline ? 0xAAB0BA : 0x8A909A)))
                        .frame(width: seg, height: segH)
                        .background(RoundedRectangle(cornerRadius: 3.5).fill(sel ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: 3.5).strokeBorder(outline ? Color(hex: 0x5C626C) : Color.clear, lineWidth: 0.75))
                        .contentShape(Rectangle())
                        .onTapGesture { edit(idx) { kitOff(&$0); $0.setPoolSrc(g == 0 ? 1 : 4, true) } }   // picks the grid + turns CHORDS on (and turns KIT off if on, §5.3)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Grid \(g + 1), lane \(idx + 1)").accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
                }
            }
            .frame(width: max(1, w - segInset), alignment: .trailing)
        }
        .frame(width: w, height: height)
        .accessibilityElement(children: .contain)
    }
    /// 3.5 (SOURCES row ferry, 2026-11-08): the TEST button — taps toggle the lane's pool audition (plays every pool note in turn across the lane's emitters, overriding their output, looping stopped or playing; tap again stops). Running = the lane-colour
    /// look; disabled (40 %, no tap) when the lane routes to no emitter. Ephemeral — a live word to the kernel, never saved, never undone.
    private func poolTestButton(_ idx: Int, _ line: EuclidLine, w: CGFloat, height: CGFloat, accent: Color) -> some View {
        let enabled = (line.riffOutMaskResolved(lane: idx) | line.notesOutMaskResolved(lane: idx)) & 0x0F != 0
        let running = testLane == idx   // MOMENTARY (2026-11-11): running only while the headphones button is held
        return Image(systemName: "headphones").font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundColor(running ? patternSelectedText : Color(hex: 0xAAB0BA))                                   // §2.2d: headphones #AAB0BA at rest
            .frame(width: w, height: min(EuclideousPoolTabMetrics.toggleH, height))
            .background(RoundedRectangle(cornerRadius: 4.5).fill(running ? lane20(accent) : Color(hex: 0x202226)))    // §2.2d: #202226, radius 4.5
            .overlay(RoundedRectangle(cornerRadius: 4.5).strokeBorder(running ? lane100(accent) : Color(hex: 0x33363D), lineWidth: 1))   // §2.2d: 1 pt #33363D inner border
            .frame(width: w, height: height)
            .opacity(enabled ? 1 : 0.35)
            .contentShape(Rectangle())
            // hold to audition, release to stop (the pool only plays while you touch it); `onDisappear` inside the modifier stops it if the tab goes away mid-press
            .modifier(EuclideousLaneTap(locked: false, momentary: true, onTouch: { down in if down { if enabled { onTestDown(idx) } } else { onTestUp(idx) } }, action: {}))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Audition pool, lane \(idx + 1)")
            .accessibilityValue(running ? "playing" : (enabled ? "hold to audition" : "no output"))
            .accessibilityAddTraits(.isButton)
    }
    /// §2.4: MIDI — the label, then ONE full-width segmented control ADD · REPLACE · ROOT (`InputsMidiControlView`, a leaf observing the status feed for ROOT's inline t). The separate readout cell is gone; while this lane's MIDI IN chip is off the
    /// control is at 40 % with the selection drawn outline-only. A tap writes the lane's own `midiMode` (one undo step); choosing the mode already in force is not an edit.
    private func inputsMidiRow(_ idx: Int, _ line: EuclidLine, _ accent: Color, fullWidth: CGFloat, height: CGFloat) -> AnyView {
        let labelW = EuclideousPoolTabMetrics.labelColumn, gap: CGFloat = 4
        let segH = min(EuclideousInputsMidiRow.segmentH, height)
        let mode = euclideousLaneMidiMode(line.midiMode, planMode: sourcePlan.midiModeR)
        let midiOn = line.poolSrcOn(0)
        let controlW = max(1, fullWidth - labelW - gap)
        return AnyView(HStack(spacing: gap) {
            Text("MIDI").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.key)).lineLimit(1).frame(width: labelW, alignment: .leading).accessibilityHidden(true)
            InputsMidiControlView(lane: idx, mode: mode, midiOn: midiOn, size: CGSize(width: controlW, height: segH), accent: lane100(accent),
                                  onPick: { m in edit(idx) { $0.midiMode = m } }, live: answerLive)
                .frame(width: controlW, height: height)
        }
        .frame(width: fullWidth, height: height))
    }

    /// ANSWER (2026-11-02): FOLLOW, RHYTHM, PITCH, [the PITCH panel while PITCH is on with SHADOW], TRADE, [the CYCLE row while something cycles]. CANON / FREEZE live on POOL, the rhythm panel on RHYTHM, the footer is gone. Heights come from
    /// `euclideousAnswerTabLayout` (rows 44 when they fit, down to a 30 pt floor).
    private func listenTabContent(_ idx: Int, _ line: EuclidLine, _ accent: Color, contentAreaH: CGFloat, fullWidth: CGFloat) -> some View {
        let pitchPanelShown = line.answerPitchOnResolved && line.answerPitchModeResolved == .shadow
        let cycleShown = euclideousAnswerHasCycle(line)
        let tradeOn = line.answerTradeOnResolved   // §4.1/§4.2: RHYTHM, PITCH and the pitch panel draw at 32 % and act as off while TRADE is on (they stay touchable — a tap turns TRADE off then acts)
        let dim: Double = tradeOn ? 0.32 : 1
        let layout = euclideousAnswerTabLayout(contentAreaH: contentAreaH, pitchPanelShown: pitchPanelShown, cycleRowShown: cycleShown)
        let rows = VStack(spacing: layout.gap) {
            listenFollowRow(idx, line, fullWidth: fullWidth, height: layout.followRowH)
            listenRhythmRow(idx, line, accent, tradeOn: tradeOn, fullWidth: fullWidth, height: layout.rhythmRowH).opacity(dim)
            listenPitchRow(idx, line, accent, tradeOn: tradeOn, fullWidth: fullWidth, height: layout.pitchRowH).opacity(dim)
            if pitchPanelShown { listenPitchPanel(idx, line, fullWidth: fullWidth, height: layout.pitchPanelH).opacity(dim) }
            answerTradeRow(idx, line, accent, fullWidth: fullWidth, height: layout.tradeRowH)
            if cycleShown { answerCycleRow(idx, line, fullWidth: fullWidth, height: layout.cycleRowH) }
            Spacer(minLength: 0)
        }
        .animation(.easeInOut(duration: 0.15), value: tradeOn)
        // Rows never shrink below their floor (ferry §3). When even the floors do not fit (a short window: the standalone app's transport bar on an iPad mini) the body scrolls, so the last row stays reachable.
        if layout.fits { return AnyView(rows.frame(width: fullWidth, height: contentAreaH, alignment: .top)) }
        return AnyView(ScrollView(.vertical, showsIndicators: false) { rows.frame(width: fullWidth, alignment: .top) }
            .frame(width: fullWidth, height: contentAreaH, alignment: .top))
    }

    // The I/O tab is MOOT (confirmed by reading, not assumed) — it was already retired entirely on
    // 2026-10-11 ("I want the io tab removed and for the output to be set in the pattern tab on the
    // bottom right"), well before this ferry arrived; `EuclideousLaneTab` has had only PATTERN/MASK ever
    // since. This ferry's own "I/O tab" section ("remove the emitter toggles from I/O... if I/O ends up
    // empty, keep the tab and report it") describes a prior state that no longer exists in this codebase
    // — there is no I/O tab left to empty or report on. The emitter toggles it asks to relocate were
    // ALREADY living in the PATTERN tab (exactly where this ferry wants them); `laneOutRow` (above,
    // beside `directionRow`/`invButton`/`patternControlBlock`) is simply its restyled replacement.
    // The OLD `laneOutRow` (circular dots + an "OUT" caption + a `compact:` flag + the dashed/hollow
    // "routed but muted" ring + a trailing "NO OUTPUT" warning, `laneOutSize`'s own sole user) is
    // REMOVED entire, superseded by the new equal-width version declared earlier in this file.

    // The RATE pop-up (`ratePopupCard`/`rateGroups`) is REMOVED entire (ratified PATTERN-tab-layout ferry,
    // 2026-10-12) — RATE is now the division×feel grid living directly in the tab (`patternControlBlock`,
    // below `tabContent`), no pop-up needed; "remove the RATE pop-up... leave no dead code," literal.

    // MARK: - The riff grid (Paul 2026-10-08, ferry §1: RESTORED to the original 8-column × 8-rank matrix —
    // supersedes the 2026-10-07 single-row/level-bar design entirely, not layered alongside it)

    /// The original riff editor: 8 step columns × 8 rank rows (rank 8 at the top, rank 1 at the bottom — "higher
    /// pitch reads higher on screen"). Tapping a cell sets that STEP's rank to THIS row; tapping the cell that's
    /// already selected for that step clears it to a rest (0) — the exact toggle `rr[col] = (rr[col] == rank ?
    /// 0 : rank)` the original popup used. Cells are a NEUTRAL colour (ferry §1 — not a lane colour, since the
    /// pattern is shared by every lane that has riff on, not owned by any one of them).
    ///
    /// SIZED FROM THE CALLER'S OWN `maxWidth`/`rowH` (this ferry §1.4 — landscape passes the 36%-of-container
    /// riff column's own width + a row height solved to fill the full column height; portrait passes the full
    /// container width + a row height solved from the panel's own, possibly-flexed, target height — see
    /// `pageBody`/`euclideousRiffRowH`).
    ///
    /// Per-lane position dots sit above the columns (ferry §2.3 originally, re-specified by this ferry's own
    /// §7.2 as a DOTS-ONLY row with no background cell drawn — see the row itself, below) — reads
    /// `riffPositions[i]` (Router→Kernel→AU→VC, polled on the fast ~30fps timer) against this column index for
    /// every useRiff-on lane. Still unverified on-device whether the dots are actually visible in practice.
    // ONE GLOBAL RIFF/NOTE SOURCE ferry (Paul 2026-10-12, second same-day ferry) — "Riff block layout"
    // rules 1-7: a 30pt note-name label column (REPLACES the old 18pt generic HIGH/LOW gutter entirely —
    // that gutter's own doc comment had already flagged its width as un-subtracted "genuinely extra" slack
    // of uncertain real-device margin; this ferry resolves that ambiguity explicitly, rule 6: "shrink the
    // riff cells to fit, keeping them square"), the grid, and 3 vertical source tabs. `sideOverhead` (30pt
    // label + 6pt gap + 6pt gap + 22pt tabs = 64pt) is SUBTRACTED from `maxWidth` before dividing by 8
    // columns, so the matrix's real rendered width can never exceed its stated budget the way the old
    // gutter's did.
    private let riffLabelColW: CGFloat = 30
    /// FOUR RIFFS (2026-10-18 ferry, restoring the 2026-10-14 tab row): tapping a tab makes it the
    /// active riff — both EDITED (the grid below) and SOUNDING (every lane reads `riffs[activeRiff]`
    /// directly, "ONE GLOBAL RIFF" ferry) — there is no separate "editing vs. playing" distinction left
    /// to track, since nothing switches riffs live underneath the page anymore. Long-press opens
    /// COPY/PASTE/CLEAR. The glyph is `riffMiniIcon`, unchanged since the 2026-10-14 icon-redesign ferry.
    /// RIFF PANEL ferry (2026-10-19) §2: four tabs, sp4 apart, each (inner width − 12) ÷ 4 wide and 20 TALL (`EuclideousRiffPanelMetrics.tabRowH`; was ≈29), radius 6.
    /// Fills, colours, tap, long-press and the labels are as before. Contents, centred as a GROUP: the playing triangle when this riff plays (5 × 6), 3pt, the
    /// number, 6pt, then the mini icon at its TAB size (21.7 × 12.8). SOURCE DIFFERENCES (reported): there was no triangle in the restored four-riff row (it went
    /// with the looper tabs, 8a4337e) — in today's one-riff model the ACTIVE riff is the only one that plays, so it is drawn there, in the pre-looper row's colour
    /// for the active tab (ink); and the number stays 9pt heavy (the ferry text says 10) because source wins on an existing type size.
    private func riffTabRow(height: CGFloat = EuclideousRiffPanelMetrics.tabRowH) -> some View {
        HStack(spacing: EuclideousRiffPanelMetrics.tabGap) {
            ForEach(0..<4, id: \.self) { i in
                let sel = i == max(0, min(3, activeRiff))
                let ink = Color(hex: 0x0D0F14)
                HStack(spacing: 0) {
                    if sel {
                        RiffPlayTriangle().fill(ink).frame(width: 5, height: 6)
                        Color.clear.frame(width: 3, height: 1)
                    }
                    Text("\(i + 1)").font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundColor(sel ? ink : Color(hex: 0xAAB0BA))
                    Color.clear.frame(width: 6, height: 1)
                    riffMiniIcon(ranks: i < riffs.count ? riffs[i].ranksResolved : [],
                                 noteColor: sel ? ink : Color(hex: 0xDFE3EA),
                                 dotColor: sel ? ink.opacity(0.3) : Color(hex: 0x4A4E57),
                                 style: .tab)
                }
                .frame(maxWidth: .infinity).frame(height: height)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(sel))))
                .contentShape(Rectangle())
                .onTapGesture { onSetActiveRiff(i) }
                .onLongPressGesture(minimumDuration: 0.5) { riffTabMenuLane = i }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Riff \(i + 1)\(sel ? ", editing" : "")")
            }
        }
    }
    /// The playing triangle: 5 wide, 6 tall, pointing right.
    private struct RiffPlayTriangle: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath(); return p
        }
    }
    /// POLY RIFF (2026-10-29): the long-press menu the four riff boxes opened (COPY / PASTE / CLEAR) is now the MONO | POLY control's: with one riff per mode there is nothing to copy between, so only CLEAR is offered, for the
    /// mode showing. (COPY / PASTE and `riffClipboard` are kept, unreachable — hide, don't delete.)
    private func riffTabMenuCard(_ idx: Int) -> some View {
        func row(_ label: String, action: @escaping () -> Void) -> some View {
            Text(label).font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundColor(.white.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.08)))
                .contentShape(Rectangle())
                .onTapGesture { action() }
                .accessibilityAddTraits(.isButton)
        }
        return VStack(spacing: 8) {
            Text(riffPoly ? "POLY RIFF" : "RIFF").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(.white.opacity(0.6))
            row("CLEAR") {
                if riffPoly { onEditPolyRiff { $0 = EuclideousPolyRiff() } }
                else { let active = max(0, min(3, activeRiff)); onEditRiffs { r in guard active < r.count else { return }; r[active] = .empty } }
                riffTabMenuLane = nil
            }
        }
        .padding(16).frame(width: 180)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.1, green: 0.11, blue: 0.13)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.18), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 8)
    }
    /// STACK GRID ferry (2026-11-08): the riff panel's header switch — RIFF · STACK (it was MONO · POLY, POLY debug-only). The segmented-control look of the lane strip at the row's 20 pt (14 compact): a #1F2127 container (r6, 2 inset), equal segments (r4),
    /// the selected one #DFE3EA with ink. A tap selects the view (UI state: never saved, no undo step). A long press on RIFF offers CLEAR for the riff showing. VoiceOver "Riff" / "Stack" — never starting "Riff, " or "Riff 1" (the UI tests match those prefixes).
    /// POLY is no longer offered: the segment is gone, `onSetRiffPoly` and the model stay, and a stored POLY document keeps its POLY grid under RIFF (nothing in the UI switches a lane in or out of POLY). A DEBUG build launched with `--poly-control`
    /// (the UI tests' hook for the POLY grid) draws the old POLY segment between RIFF and STACK, and RIFF then switches the lane back to MONO as the MONO segment did.
    private enum RiffHeaderSegment: Hashable { case riff, poly, stack }
    private var riffPolyControl: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--poly-control")
        #else
        return false
        #endif
    }
    private func riffModeRow(height: CGFloat) -> some View {
        let ink = Color(hex: 0x0D0F14)
        let polyControl = riffPolyControl
        let segments: [RiffHeaderSegment] = polyControl ? [.riff, .poly, .stack] : [.riff, .stack]
        return HStack(spacing: 2) {
            ForEach(segments, id: \.self) { seg in
                let sel: Bool = ribbonSettingsOpen ? false : {   // RIBBON SETTINGS §5.1: neither shows as selected while the settings tab is open
                    switch seg {
                    case .riff:  return riffPanelTab == .riff && (!polyControl || !riffPoly)
                    case .poly:  return riffPanelTab == .riff && riffPoly
                    case .stack: return riffPanelTab == .stack
                    }
                }()
                Text(seg == .riff ? "RIFF" : (seg == .poly ? "POLY" : "STACK")).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(1.1)
                    .foregroundColor(sel ? ink : Color(hex: FourfoldStyle.label))   // CONSISTENCY PASS 1: #B4BAC4 unselected (was #AAB0BA), matching the shared strip
                    .frame(maxWidth: .infinity).frame(height: max(1, height - 4))
                    .background(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.segmentRadius).fill(sel ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))   // CONSISTENCY PASS 1: the shared strip's segment radius 6 (was 4)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        ribbonSettingsOpen = false   // RIBBON SETTINGS §5.1: tapping RIFF or STACK closes the settings tab and shows that view
                        closeGridChanceAll()          // GRID CHANCE §6.3: switching RIFF ↔ STACK closes the chance editor
                        switch seg {
                        case .riff:  riffPanelTab = .riff; if polyControl { onSetRiffPoly(false) }
                        case .poly:  riffPanelTab = .riff; onSetRiffPoly(true)
                        case .stack: riffPanelTab = .stack; riffDragLastCell = nil
                        }
                    }
                    .onLongPressGesture(minimumDuration: 0.5) { if seg != .stack { riffTabMenuLane = 0 } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(seg == .riff ? "Riff" : (seg == .poly ? "Poly" : "Stack"))
                    .accessibilityAddTraits(sel ? [.isButton, .isSelected] : [.isButton])
            }
        }
        .padding(2)
        .frame(height: height)
        // CONSISTENCY PASS 1 (2026-11-18): the container takes the control tone at the shared strip's radius 8 (was #1F2127 r6).
        // It sits INSIDE the riff panel card, so it fills CONTROL, not the shared strip's CARD (§2.5 — same segment look, context-right ground).
        .background(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.containerRadius).fill(Color(hex: FourfoldStyle.control)))
    }
    /// The riff panel: the RIFF grid exactly as it was (MONO, or — for a stored POLY document — the sixteen-column grid) or the
    /// STACK grid. RIBBON SETTINGS REMOVED (Paul 2026-11-17): the settings tab and its button are UNMOUNTED (the views below
    /// stay compiled; `ribbonSettingsOpen` is never set); the x/y ribbons keep the Scrub ferry's behaviour, and a held ribbon
    /// now HIGHLIGHTS what it plays on the grid (the ex-tutti fade plumbing, fed from the holds).
    private func riffGridView(box: CGSize, showTabRow: Bool = true) -> AnyView {
        // GRID CHANCE (Paul 2026-11-23): the % toggle + pickers/sliders are mounted at the PAGE level (pageBody), not here, so a tap anywhere OUTSIDE the riff panel closes the editor (req 1).
        // COMPACT LAYOUT §3.2 (2026-11-26): the Compact right column drives selection from ONE 6-tab row, so it renders the grid with `showTabRow: false` (its own RIFF│STACK row is omitted).
        return riffPanelTab == .stack ? AnyView(stackGridView(box: box, showTabRow: showTabRow)) : (riffPoly ? AnyView(polyRiffGridView(box: box, showTabRow: showTabRow)) : AnyView(monoRiffGridView(box: box, showTabRow: showTabRow)))
    }
    // RIBBON SETTINGS §4 — the sliders button in the bottom-left free space (its frame from `euclideousRibbonSettingsLayout`).
    private func ribbonSettingsButton(box: CGSize) -> some View {
        let L = euclideousRibbonSettingsLayout(box: box)
        return EuclideousRibbonSettingsButton(open: ribbonSettingsOpen, frame: L.button) { ribbonSettingsOpen.toggle() }
    }
    // RIBBON SETTINGS §5 — the settings tab, inside the panel: the header stays (§5.1), the settings rows replace the grid/rails.
    // The rows are drawn as an overlay in the panel's own coordinate space (positions already below the header's `gridTop`).
    // §5.4: choosing a TOUCH mode also clears any live scrub hold.
    private func ribbonSettingsTabView(box: CGSize) -> some View {
        let panel = euclideousRiffPanelLayout(box: box)
        let L = euclideousRibbonSettingsLayout(box: box)
        return EuclideousStackBreak {
            AnyView(
                VStack(alignment: .leading, spacing: 0) {
                    riffTopRow(panel)   // §5.1: the header stays
                    Spacer(minLength: 0)
                }
                .padding(sp8)
                .frame(width: box.width, height: box.height, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))   // STYLE PASS 1 §2.1 (was white@3.5%)
                .overlay(alignment: .topLeading) {
                    EuclideousRibbonSettingsTab(box: box, panel: panel, layout: L, settings: ribbonSettings, laneAccents: laneAccents) { ns in
                        if ns.touchMode != ribbonSettings.touchMode { clearRibbonLive() }   // §5.4: a TOUCH-mode change clears any live hold or loop
                        if ribbonSettings.latch && !ns.latch { clearRibbonLive() }           // §8.3: turning LATCH OFF clears any latched value
                        onSetRibbonSettings(ns)
                    }
                }
            )
        }
    }
    // §5.4/§8.3: clear every live ribbon value — the three holds AND the loop.
    private func clearRibbonLive() {
        if riffColumnHold != 0 || riffRankHold != 0 || stackRankHold != 0 { riffColumnHold = 0; riffRankHold = 0; stackRankHold = 0; pushScrubHolds() }
        loopAnchor = nil; if loopLo != 0 { setLoopSpan(0, 0) }
    }

    // MARK: - GRID CHANCE (ferry 2026-11-22) — the % toggle, the ladders-as-pickers and the sliders (§3-§8). Labels and values only (§12), all device-owed.
    private typealias GCUI = EuclideousGridChanceUI
    private var chanceEditingThisGrid: Bool { riffPanelTab == .stack ? stackChanceOpen : riffChanceOpen }   // §7.1: cell edits / scrub are off while the showing grid's chance editor is open
    private var chanceCellsDimmed: Bool { riffPanelTab == .stack ? (stackChanceOpen && stackChanceAxis != .none) : (riffChanceOpen && riffChanceAxis != .none) }   // §5.3

    private func openGridChance(stack: Bool) {
        ribbonSettingsOpen = false   // §7.4: chance and the (unmounted) ribbon-settings tab never co-open
        clearRibbonLive()            // §7.2: a live ribbon hold / loop is cleared when editing opens (ribbon is inert in production; nothing is latched)
        chanceDragActive = false     // a stale drag flag (a cancelled gesture) must not coalesce the next slider edit into a prior undo step
        if stack {
            riffChanceOpen = false; riffChanceAxis = .none
            stackChanceAxis = euclideousGridChanceAxisSet(gridChance, grid: .stack)   // §4.3/§4.5: open on the set axis's sliders, or the picker
            stackChanceOpen = true
        } else {
            stackChanceOpen = false; stackChanceAxis = .none
            riffChanceAxis = euclideousGridChanceAxisSet(gridChance, grid: .riff)
            riffChanceOpen = true
        }
    }
    /// §6: close the chance editor on both grids (used by the outside-tap catcher, the toggle, and a RIFF↔STACK switch §6.3).
    func closeGridChanceAll() { riffChanceOpen = false; stackChanceOpen = false; riffChanceAxis = .none; stackChanceAxis = .none; chanceDragActive = false }

    /// The overlay mounted on the riff / stack grid: the % toggle, and (while open) the pickers or sliders over a close-catcher.
    @ViewBuilder
    private func gridChanceOverlay(box: CGSize) -> some View {
        let stack = (riffPanelTab == .stack)
        let open = stack ? stackChanceOpen : riffChanceOpen
        let set = stack ? gridChance.stackSet : gridChance.riffSet
        let toggleRect = stack ? euclideousStackChanceToggleRect(box: box) : euclideousRiffChanceToggleRect(box: box)
        ZStack(alignment: .topLeading) {
            if open {
                // §6.1: a touch not on the GRID / a ladder button / a slider / the toggle closes. The close-catcher is the bottom layer; the grid-cell consume-region (next) and the editor's own controls sit above it and swallow their touches.
                Color.clear.frame(width: box.width, height: box.height).contentShape(Rectangle()).onTapGesture { closeGridChanceAll() }
                // §6.1: the GRID itself is excluded from "tap to close" — a tap on a cell does nothing (cell edits are off, §7.1), it must not dismiss the editor.
                chanceGridConsumeRegion(box: box, stack: stack)
                // EuclideousStackBreak keeps the editor off the page body's Debug stack frame (the 1 MB main-thread rule)
                if stack { EuclideousStackBreak { AnyView(stackChanceEditor(box: box)) } } else { EuclideousStackBreak { AnyView(riffChanceEditor(box: box)) } }
            }
            chanceToggle(rect: toggleRect, grid: stack ? .stack : .riff, set: set, open: open, axLabel: stack ? "Stack chance" : "Riff chance") {
                if open { closeGridChanceAll() } else { openGridChance(stack: stack) }
            }
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
    }

    /// GRID CHANCE §5.3 (amendment 1, A5): while the RIFF chance SLIDERS cover the grid, the live arrows + stack dots must stay ABOVE them. The grid's own `riffPanelOverlay` sits under the chance overlay (zIndex 8), so this paints a second, hit-test-free copy at the page's top (zIndex 9). Only while an axis is chosen on the RIFF grid — the stack grid's live look lives in its cells, which dim by design (§5.3).
    @ViewBuilder
    private func chanceLiveIndicatorsAbove(box: CGSize) -> some View {
        if riffPanelTab != .stack && riffChanceOpen && riffChanceAxis != .none {
            let layout = euclideousRiffPanelLayout(box: box)
            let ranks = effectiveGridRanks
            let midiEmpty = noteSource == .midi && riffLivePool.isEmpty
            let played: [Set<Int>] = (0..<4).map { i in
                i < lines.count ? euclideousRailPlayedColumns(length: lines[i].riffLengthResolved, shift: lines[i].riffRotateResolved, neverPlay: riffReadout(i)?.neverPlay ?? []) : []
            }
            riffPanelOverlay(layout: layout, ranks: ranks, suppressArrows: midiEmpty, played: played)
                .allowsHitTesting(false)
        }
    }

    // MARK: leaf views
    // GRID CHANCE amendment 2 (2026-11-24) §2: while a grid has chance set, the toggle shows a strip of live cells in place of the % glyph (the lit #DFE3EA fill + the open outline stay, §2.1 / amd 1 A6); with nothing set, the plain % as before.
    private func chanceToggle(rect: CGRect, grid: EuclideousGridChanceGrid, set: Bool, open: Bool, axLabel: String, onTap: @escaping () -> Void) -> some View {
        Group {
            if set {
                chanceCellStrip(rect: rect, grid: grid)
            } else {
                Text("%").font(.system(size: GCUI.glyph, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xAAB0BA))
            }
        }
        .frame(width: rect.width, height: rect.height)
        .background(RoundedRectangle(cornerRadius: GCUI.toggleRadius).fill(set ? Color(hex: 0xDFE3EA) : Color(hex: 0x2A2D34)))
        .overlay { if open { RoundedRectangle(cornerRadius: GCUI.toggleRadius + 2).stroke(Color(hex: 0xDFE3EA), lineWidth: 1).padding(-2) } }   // §3.3 open: a 1 pt outline 2 pt out
        .contentShape(Rectangle()).onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore).accessibilityLabel(axLabel).accessibilityValue(set ? "set" : "not set").accessibilityAddTraits(.isButton)   // §4: the cells post nothing — the toggle keeps the ferry's label/value
        .position(x: rect.midX, y: rect.midY)
    }
    /// §2/§3: the % toggle's live cells — one per slider on the chosen axis, faint by idle look (§2.4), flashing solid (fired) / a 1 pt hollow outline (dropped) for 120 ms (§3). Toggle-LOCAL coordinates; the toggle's own `.background`/`.frame`/`.position` place it. Its 60 fps frame clock reads `gridChanceFlash` (filled by the 30 Hz poll) — §3.5 runs open or closed; §3.7 Reduce Motion unchanged (the flashes are instant anyway, §3.6).
    private func chanceCellStrip(rect: CGRect, grid: EuclideousGridChanceGrid) -> some View {
        let axis = euclideousGridChanceAxisSet(gridChance, grid: grid)
        let count = euclideousGridChanceCellCount(grid: grid, axis: axis)
        let frames = euclideousGridChanceCellFrames(toggle: CGRect(x: 0, y: 0, width: rect.width, height: rect.height), grid: grid, count: count)
        let values: [Int] = (0..<count).map { chanceAxisValue(grid: grid, axis: axis, index: $0) }
        let gi = grid == .riff ? 0 : 1, ai = axis == .rank ? 0 : 1
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: false), paused: !pulseLive)) { tl in
            let now = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, _ in
                for i in 0..<count {
                    let vis = euclideousGridChanceCellVisualIndex(grid: grid, axis: axis, axisIndex: i, count: count)
                    guard vis >= 0, vis < frames.count else { continue }
                    let f = frames[vis]
                    ctx.fill(Path(roundedRect: f, cornerRadius: 1), with: .color(Color(hex: 0x0D0F14).opacity(euclideousGridChanceCellIdleOpacity(value: values[i]))))   // §2.4 idle
                    switch euclideousGridChanceCellFlash(latest: gridChanceFlash.model.latest(grid: gi, axis: ai, cell: i), now: now) {
                    case .idle:   break
                    case .fired:  ctx.fill(Path(roundedRect: f, cornerRadius: 1), with: .color(Color(hex: 0x0D0F14)))                                                        // §3.1 solid
                    case .dropped: ctx.stroke(Path(roundedRect: f.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 1), with: .color(Color(hex: 0x0D0F14)), lineWidth: 1)             // §3.2 a 1 pt inner outline, no fill
                    }
                }
            }
        }
    }
    /// The slider value behind a chance cell (its idle opacity reads it), by grid + chosen axis + zero-based axis index.
    private func chanceAxisValue(grid: EuclideousGridChanceGrid, axis: EuclideousGridChanceAxis, index: Int) -> Int {
        switch (grid, axis) {
        case (.riff, .rank):  return index < gridChance.riffRank.count ? gridChance.riffRank[index] : 100
        case (.riff, _):      return index < gridChance.riffColumn.count ? gridChance.riffColumn[index] : 100
        case (.stack, .rank): return index < gridChance.stackRank.count ? gridChance.stackRank[index] : 100
        case (.stack, _):     return index < gridChance.stackLane.count ? gridChance.stackLane[index] : 100
        }
    }
    /// §5: one slider. `apply(newStep, value)` — newStep true starts a new undo burst.
    private func chanceSlider(rect: CGRect, vertical: Bool, value: Int, axName: String, apply: @escaping (Bool, Int) -> Void) -> some View {
        let frac = CGFloat(max(0, min(100, value))) / 100
        let fillLen = (vertical ? rect.height : rect.width) * frac
        // A4 (amendment 1, Paul 2026-11-24): the number rides the FILL's END, not the track's far end. It sits INSIDE the fill (4 pt in, dark ink) when the fill is long enough to hold it; otherwise just PAST the fill's end (4 pt out, light), clamped so it never leaves the track.
        let valStr = "\(value)"
        let textW = CGFloat(valStr.count) * GCUI.value * 0.62 + 2   // monospaced digit width
        let textH = GCUI.value * 1.25
        let inside = fillLen >= (vertical ? textH : textW) + 7
        return ZStack(alignment: vertical ? .bottom : .leading) {
            RoundedRectangle(cornerRadius: GCUI.sliderRadius).fill(Color(hex: 0x1C1E24).opacity(0.88))   // §5.2 track
            RoundedRectangle(cornerRadius: GCUI.sliderRadius).fill(value >= 100 ? Color(hex: 0x6E7480) : Color(hex: 0xDFE3EA))   // §5.2 fill: 100 neutral, under 100 bright
                .frame(width: vertical ? nil : max(0, fillLen), height: vertical ? max(0, fillLen) : nil)
        }
        .frame(width: rect.width, height: rect.height)
        .overlay {
            // the fill grows from the leading edge (left when horizontal, bottom when vertical); its END is at `fillLen` from there.
            Text(valStr).font(.system(size: GCUI.value, weight: .heavy, design: .monospaced))
                .foregroundColor(inside ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA))
                .fixedSize()
                .position(
                    x: vertical ? rect.width / 2
                                : min(max(textW / 2 + 2, inside ? fillLen - 4 - textW / 2 : fillLen + 4 + textW / 2), rect.width - textW / 2 - 2),
                    y: vertical ? min(max(textH / 2 + 2, inside ? (rect.height - fillLen) + 4 + textH / 2 : (rect.height - fillLen) - 4 - textH / 2), rect.height - textH / 2 - 2)
                                : rect.height / 2
                )
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { g in
                let v = euclideousGridChanceSliderValue(at: g.location, in: CGRect(origin: .zero, size: rect.size), vertical: vertical)
                let newStep = !chanceDragActive; chanceDragActive = true
                apply(newStep, v)
            }
            .onEnded { _ in chanceDragActive = false })
        .accessibilityElement(children: .ignore).accessibilityLabel(axName).accessibilityValue("\(value) percent")
        .accessibilityAdjustableAction { dir in apply(true, max(0, min(100, value + (dir == .increment ? GCUI.snap : -GCUI.snap)))) }
        .position(x: rect.midX, y: rect.midY)
    }
    /// §4.2: a picker ring over a ladder box (inner on rank boxes / stack headers, outer over the riff rail columns).
    private func chancePickerRing(rect: CGRect, inner: Bool) -> some View {
        RoundedRectangle(cornerRadius: inner ? 4 : GCUI.pickerRingRadius)
            .stroke(Color(hex: 0xDFE3EA).opacity(GCUI.pickerRing), lineWidth: 1)
            .frame(width: max(1, rect.width - (inner ? 2 : 0)), height: max(1, rect.height - (inner ? 2 : 0)))
            .allowsHitTesting(false)
            .position(x: rect.midX, y: rect.midY)
    }
    /// LANE picker button (Paul 2026-11-25): the horizontal LANE option as a TALL, visible band spanning the RIFF/STACK tab row through the four lane-colour headers. An OPAQUE base hides the tab + header text beneath (no bleed-through); over the lane columns it draws four FAINT lane-coloured segments — "like the four coloured headers but faint" — each wearing the same picker ring the RANK axis uses, so the two axes read consistently. The whole band is one tap that picks the LANE axis.
    private func chanceLaneBand(box: CGSize, L: EuclideousStackGridLayout, onTap: @escaping () -> Void) -> some View {
        let pad = EuclideousRiffPanelMetrics.padding
        let top = pad                               // the tab row's top edge
        let bottom = L.headerTop + L.headerH        // through the bottom of the lane-header band
        let band = CGRect(x: pad, y: top, width: max(1, box.width - 2 * pad), height: max(1, bottom - top))
        let segH = max(1, band.height - 4)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x1B1D23))   // opaque — the tab / header text must not bleed through
                .frame(width: band.width, height: band.height).position(x: band.midX, y: band.midY)
            ForEach(0..<4, id: \.self) { lane in
                let h = L.header(lane)
                RoundedRectangle(cornerRadius: 4).fill(lane100(laneAccents[lane % laneAccents.count]).opacity(0.18))   // the coloured header, faint
                    .frame(width: h.width, height: segH)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: 0xDFE3EA).opacity(GCUI.pickerRing), lineWidth: 1))   // the same ring as the RANK axis — consistent
                    .position(x: h.midX, y: band.midY)
            }
        }
        .frame(width: band.width, height: band.height)
        .contentShape(Rectangle()).onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore).accessibilityLabel("Chance by lane").accessibilityAddTraits(.isButton)
        .position(x: band.midX, y: band.midY)
    }
    /// §4.4: a whole-ladder tap region that picks an axis.
    private func chanceTapRegion(rect: CGRect, axLabel: String, onTap: @escaping () -> Void) -> some View {
        Color.clear.frame(width: rect.width, height: rect.height).contentShape(Rectangle()).onTapGesture(perform: onTap)
            .accessibilityElement(children: .ignore).accessibilityLabel(axLabel).accessibilityAddTraits(.isButton)
            .position(x: rect.midX, y: rect.midY)
    }
    /// §4.6 (amendment 1, Paul 2026-11-24 — "1 button per row/column, not the whole ribbon"): a CLR block over a SET ladder box (its own value < 100). A tap clears the WHOLE axis. 10 pt #0D0F14 on #DFE3EA.
    private func chanceClrBox(rect: CGRect, axName: String, onTap: @escaping () -> Void) -> some View {
        Text("CLR").font(.system(size: GCUI.clr, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x0D0F14))
            .frame(width: rect.width, height: rect.height)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xDFE3EA)))
            .contentShape(Rectangle()).onTapGesture(perform: onTap)
            .accessibilityElement(children: .ignore).accessibilityLabel("Clear \(axName) chance").accessibilityAddTraits(.isButton)
            .position(x: rect.midX, y: rect.midY)
    }
    /// §6.1: a transparent region over the grid cells that CONSUMES a tap (does nothing) so the close-catcher beneath it never dismisses on a grid tap. The sliders (axis chosen) already cover the cells; this covers the gaps + the picker state.
    private func chanceGridConsumeRegion(box: CGSize, stack: Bool) -> some View {
        let rect: CGRect = {
            if stack {
                let L = euclideousStackGridLayout(box: box)
                let rowsH = CGFloat(L.rowCount) * L.rowH + CGFloat(max(0, L.rowCount - 1)) * L.rowGap
                return CGRect(x: L.colsLeft, y: L.rowsTop, width: L.colW * 4 + L.colGap * 3, height: rowsH)
            } else {
                let L = euclideousRiffPanelLayout(box: box)
                return CGRect(x: L.firstColumnX, y: L.gridTop, width: L.gridSize.width, height: L.gridSize.height)
            }
        }()
        return Color.clear.frame(width: rect.width, height: rect.height).contentShape(Rectangle()).onTapGesture { }
            .position(x: rect.midX, y: rect.midY)
    }
    /// §4.4/§4.5 (amendment 1, A3): the OTHER ladder — the one not chosen — dimmed to ~30 % and ignoring touches while an axis is chosen. For the riff grid's RANK axis this is the rails (lane numbers); for POSITION / LANE it is the rank column.
    private func chanceInertLadder(rect: CGRect) -> some View {
        Color(hex: FourfoldStyle.card).opacity(1 - GCUI.inertDim)   // a card-tinted scrim fades the ladder toward 30 % (device-owed approximation)
            .frame(width: rect.width, height: rect.height)
            .contentShape(Rectangle()).onTapGesture { }   // consumes touches (§4.4 "ignores touches") so they don't reach the close-catcher
            .position(x: rect.midX, y: rect.midY)
    }
    // MARK: riff editor
    @ViewBuilder
    private func riffChanceEditor(box: CGSize) -> some View {
        let L = euclideousRiffPanelLayout(box: box)
        let pad = EuclideousRiffPanelMetrics.padding
        let railsH = EuclideousRiffPanelMetrics.railsH
        let rankLadder = CGRect(x: pad, y: L.gridTop, width: L.labelW, height: L.gridSize.height)
        // POSITION picker / inert dim over the RAILS (lane numbers) — one box per rail column (amendment 1, A1/A3: no title, the rails are the position ladder).
        let colLadder = CGRect(x: L.firstColumnX, y: L.railsTop - 4, width: L.gridSize.width, height: railsH + 4)
        let gc = gridChance
        ZStack(alignment: .topLeading) {
            switch riffChanceAxis {
            case .none:
                ForEach(0..<8, id: \.self) { r in chancePickerRing(rect: CGRect(x: pad, y: L.rowTop(r), width: L.labelW, height: L.cellH), inner: true) }
                chanceTapRegion(rect: rankLadder, axLabel: "Chance by rank") { riffChanceAxis = .rank }
                ForEach(0..<8, id: \.self) { c in chancePickerRing(rect: CGRect(x: L.columnLeft(c), y: L.railsTop - 4, width: L.cellW, height: railsH + 4), inner: false) }
                chanceTapRegion(rect: colLadder, axLabel: "Chance by position") { riffChanceAxis = .other }
            case .rank:
                ForEach(0..<8, id: \.self) { r in
                    let idx = 7 - r
                    chanceSlider(rect: CGRect(x: L.firstColumnX, y: L.rowTop(r) + GCUI.sliderInset, width: L.gridSize.width, height: max(1, L.cellH - 2 * GCUI.sliderInset)),
                                 vertical: false, value: gc.riffRank[idx], axName: "Rank \(idx + 1) chance") { ns, v in onEditGridChance(ns) { $0.riffRank[idx] = v } }
                }
                riffAxisLadderBoxes(L, values: gc.riffRank, vertical: false) { r in CGRect(x: pad, y: L.rowTop(r), width: L.labelW, height: L.cellH) }
                chanceInertLadder(rect: colLadder)
            case .other:
                ForEach(0..<8, id: \.self) { c in
                    chanceSlider(rect: CGRect(x: L.columnLeft(c) + GCUI.sliderInset, y: L.gridTop, width: max(1, L.cellW - 2 * GCUI.sliderInset), height: L.gridSize.height),
                                 vertical: true, value: gc.riffColumn[c], axName: "Position \(c + 1) chance") { ns, v in onEditGridChance(ns) { $0.riffColumn[c] = v } }
                }
                riffAxisLadderBoxes(L, values: gc.riffColumn, vertical: true) { c in CGRect(x: L.columnLeft(c), y: L.railsTop - 4, width: L.cellW, height: railsH + 4) }
                chanceInertLadder(rect: rankLadder)
            }
        }
    }
    /// §4.6/§4.7/§4.8 (amendment 1, A2): the chosen riff axis's ladder boxes — a per-box CLR on a SET box (value < 100), a return-to-picker tap when all 100. Boxes at 100 draw nothing, so the rank numbers / rails show through.
    @ViewBuilder
    private func riffAxisLadderBoxes(_ L: EuclideousRiffPanelLayout, values: [Int], vertical: Bool, rect: @escaping (Int) -> CGRect) -> some View {
        let anySet = values.contains { $0 < 100 }
        let axName = vertical ? "position" : "rank"
        ForEach(0..<8, id: \.self) { i in
            let v = vertical ? values[i] : values[7 - i]   // rank rows are drawn top (rank 8) down
            switch euclideousGridChanceBoxRole(boxValue: v, anyAxisSet: anySet) {
            case .clear:
                chanceClrBox(rect: rect(i), axName: axName) { onEditGridChance(true) { vertical ? ($0.riffColumn = Array(repeating: 100, count: 8)) : ($0.riffRank = Array(repeating: 100, count: 8)) }; riffChanceAxis = .none }
            case .pick:
                chanceTapRegion(rect: rect(i), axLabel: "Chance by \(axName)") { riffChanceAxis = .none }   // §4.8: all 100 ⇒ a tap returns to the picker
            case .plain:
                EmptyView()   // a box at 100 draws nothing; its rank number / rail shows through (A2)
            }
        }
    }

    // MARK: stack editor
    @ViewBuilder
    private func stackChanceEditor(box: CGSize) -> some View {
        let L = euclideousStackGridLayout(box: box)
        let pad = EuclideousRiffPanelMetrics.padding
        let rowsH = CGFloat(L.rowCount) * L.rowH + CGFloat(max(0, L.rowCount - 1)) * L.rowGap
        let lanesW = L.colW * 4 + L.colGap * 3
        let rankLadder = CGRect(x: pad, y: L.rowsTop, width: L.labelW, height: rowsH)
        // LANE picker / inert dim over the lane HEADER band — one box per lane header (amendment 1, A1/A3: no title).
        let laneLadder = CGRect(x: L.colsLeft, y: L.headerTop, width: lanesW, height: L.headerH)
        let gc = gridChance
        ZStack(alignment: .topLeading) {
            switch stackChanceAxis {
            case .none:
                ForEach(0..<L.rowCount, id: \.self) { r in chancePickerRing(rect: L.axis(r), inner: true) }
                chanceTapRegion(rect: rankLadder, axLabel: "Chance by rank") { stackChanceAxis = .rank }
                chanceLaneBand(box: box, L: L) { stackChanceAxis = .other }   // Paul 2026-11-25: the LANE button, a TALL faint-coloured band over the tab row + the four lane headers (visible; text hidden)
            case .rank:
                ForEach(0..<min(8, L.rowCount), id: \.self) { r in
                    let idx = 7 - r
                    let a = L.axis(r)
                    chanceSlider(rect: CGRect(x: L.colsLeft, y: a.minY + GCUI.sliderInset, width: lanesW, height: max(1, a.height - 2 * GCUI.sliderInset)),
                                 vertical: false, value: gc.stackRank[idx], axName: "Rank \(idx + 1) chance") { ns, v in onEditGridChance(ns) { $0.stackRank[idx] = v } }
                }
                stackAxisLadderBoxes(L, values: gc.stackRank, lane: false)
                chanceInertLadder(rect: laneLadder)
            case .other:
                ForEach(0..<4, id: \.self) { lane in
                    let h = L.header(lane)
                    chanceSlider(rect: CGRect(x: h.minX + GCUI.sliderInsetStackLane, y: L.rowsTop, width: max(1, L.colW - 2 * GCUI.sliderInsetStackLane), height: rowsH),
                                 vertical: true, value: gc.stackLane[lane], axName: "Lane \(lane + 1) chance") { ns, v in onEditGridChance(ns) { $0.stackLane[lane] = v } }
                }
                stackAxisLadderBoxes(L, values: gc.stackLane, lane: true)
                chanceInertLadder(rect: rankLadder)
            }
        }
    }
    @ViewBuilder
    private func stackAxisLadderBoxes(_ L: EuclideousStackGridLayout, values: [Int], lane: Bool) -> some View {
        let anySet = values.contains { $0 < 100 }
        let axName = lane ? "lane" : "rank"
        let count = lane ? 4 : min(8, L.rowCount)
        ForEach(0..<count, id: \.self) { i in
            let v = lane ? values[i] : values[7 - i]
            let r = lane ? L.header(i) : L.axis(i)
            switch euclideousGridChanceBoxRole(boxValue: v, anyAxisSet: anySet) {
            case .clear:
                chanceClrBox(rect: r, axName: axName) { onEditGridChance(true) { lane ? ($0.stackLane = Array(repeating: 100, count: 4)) : ($0.stackRank = Array(repeating: 100, count: 8)) }; stackChanceAxis = .none }
            case .pick:
                chanceTapRegion(rect: r, axLabel: "Chance by \(axName)") { stackChanceAxis = .none }
            case .plain:
                EmptyView()
            }
        }
    }
    private func monoRiffGridView(box: CGSize, showTabRow: Bool = true) -> some View {
        let n = 8
        let ranks = effectiveGridRanks
        // RIFF PANEL ferry (2026-10-19) §1/§8.1: the panel's inside comes from ONE pure function of the box the page gives it — the tab row, the grid's cell
        // width and height (the cell is still the smaller of its width- and height-derived candidate, "keeping them square"), the rails block below.
        let layout = euclideousRiffPanelLayout(box: box)
        let cellW = layout.cellW
        let cellH = layout.cellH
        let source = noteSource
        let pool = riffLivePool
        // LIVE STATE (rule, "Live states" §1): MIDI IN with nothing held — no arrows anywhere on the grid. An empty pool means NO rank can resolve a note at all,
        // so the ARROWS are suppressed outright below; the RAILS keep drawing (RIFF PANEL ferry §6.4).
        let midiEmpty = source == .midi && pool.isEmpty
        // RIFF PANEL ferry: the arrows and rails re-derive from the lanes' walk plans EVERY FRAME in `riffPanelOverlay`; this snapshot (taken at body evaluation) feeds only
        // the static VoiceOver text — the cells' arrow phrases and each rail's label. The played sets come from the riff ferry's readout (what the mini-grid dims), once per body.
        let beatNow = walkTagBeat(at: Date())
        let frameNow = riffLaneFrames(ranks: ranks, beat: beatNow)
        let arrowsNow: [EuclideousArrowCell] = midiEmpty ? [] : riffArrowCells(frameNow, ranks: ranks)
        let playedNow: [Set<Int>] = (0..<4).map { i in
            i < lines.count ? euclideousRailPlayedColumns(length: lines[i].riffLengthResolved, shift: lines[i].riffRotateResolved, neverPlay: riffReadout(i)?.neverPlay ?? []) : []
        }
        let railLabels: [String] = (0..<4).map { i in
            guard let f = frameNow.first(where: { $0.lane == i }) else { return "Lane \(i + 1): riff off" }
            let w = riffRailInputs(f)
            return euclideousAppendSilencedBySolo(euclideousRailAccessibilityLabel(lane: i, riffOn: f.riffOn, running: f.running, played: playedNow[i], current: w.current, heading: w.heading, muted: f.muted), silenced: f.soloSilenced)
        }
        return VStack(alignment: .leading, spacing: 0) {
            if showTabRow { riffTopRow(layout) }   // includes the tab-to-grid gap · COMPACT §3.2: omitted (the one 6-tab row drives selection)
            HStack(spacing: sp4) {
                riffNoteLabelColumn(cellH: cellH, labelW: layout.labelW)
                // DRAGGABLE (see `riffDragLastCell`'s own doc comment above): the matrix VStack carries no
                // gesture of its own anymore — a single clear overlay, sized to its EXACT pixel footprint,
                // sits on top and owns the one gesture for the whole grid, matching `sliderLane`'s own
                // established "one gesture over the whole lane" shape.
                let gridW = cellW * CGFloat(n) + sp4 * CGFloat(max(0, n - 1))
                let gridH = cellH * 8 + sp4 * 7
                ZStack(alignment: .topLeading) {
                    VStack(spacing: sp4) {
                        ForEach((1...8).reversed(), id: \.self) { rank in
                            HStack(spacing: sp4) {
                                ForEach(0..<n, id: \.self) { col in
                                    riffGridCell(col: col, rank: rank, ranks: ranks, cellW: cellW, cellH: cellH, n: n, arrows: arrowsNow)
                                        // GRID CHANCE §5.3: cells draw at 35 % under the sliders (arrows/dots in the overlay stay full). Otherwise the held-ribbon fade (2026-11-17).
                                        .opacity(chanceCellsDimmed ? GCUI.cellDim : (euclideousHeldRibbonCellDims(column: col + 1, rank: rank, columnHold: riffColumnHold, rankHold: riffRankHold) ? EuclideousRibbonSettingsMetrics.unmarkedFade : 1))
                                }
                            }
                        }
                    }
                    // (The walk tags and their threads were drawn here as an overlay; the RIFF PANEL ferry replaced them with `riffPanelOverlay`'s arrows — see below.)
                    Color.clear
                        .frame(width: gridW, height: gridH)
                        .contentShape(Rectangle())
                        .allowsHitTesting(!riffChanceOpen)   // GRID CHANCE §7.1: cell edits off while the chance editor is open
                        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                            let col = max(0, min(n - 1, Int(g.location.x / max(1, cellW + sp4))))
                            let rankRow = max(0, min(7, Int(g.location.y / max(1, cellH + sp4))))
                            let rank = 8 - rankRow
                            guard (col, rank) != (riffDragLastCell?.col ?? -1, riffDragLastCell?.row ?? -1) else { return }
                            riffSetRank(col: col, rank: rank, n: n, toggle: riffDragLastCell == nil)
                            riffDragLastCell = (col, rank)
                        }.onEnded { _ in
                            riffDragLastCell = nil
                        })
                    // §11.3: HOLD NOTES TO PLAY no longer takes its own row — it floats over the grid,
                    // non-hit-testable (the cells beneath still edit).
                    if midiEmpty {
                        Text("HOLD NOTES TO PLAY").font(.system(size: 10, weight: .heavy, design: .monospaced))
                            .foregroundColor(Color(hex: 0xAAB0BA))
                            .padding(.horizontal, sp8).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x15161A).opacity(0.9)))
                            .frame(width: gridW, height: gridH)
                            .allowsHitTesting(false)
                    }
                }
            }
            Color.clear.frame(height: EuclideousRiffPanelMetrics.gridToRails)
            // The four lane rails draw in `riffPanelOverlay`; here, in the rails' own place after the grid (VoiceOver §7.3: the tabs, the grid, then rails 1 to 4), each is ONE static
            // element carrying its label.
            VStack(spacing: EuclideousRiffPanelMetrics.railGap) {
                ForEach(0..<4, id: \.self) { i in
                    Color.clear.frame(height: EuclideousRiffPanelMetrics.railH)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(railLabels[i])
                }
            }
            .frame(height: EuclideousRiffPanelMetrics.railsH)
        }
        .padding(sp8)
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))   // STYLE PASS 1 §2.1 (was white@3.5%)
        .overlay(alignment: .topLeading) { riffPanelOverlay(layout: layout, ranks: ranks, suppressArrows: midiEmpty, played: playedNow) }
        .overlay(alignment: .topLeading) { if !riffChanceOpen { scrubRiffRibbons(layout: layout) } }   // Scrub §2.1/§2.2 — off while the chance editor is open (§4.9/§7.2)
    }

    // MARK: - POLY RIFF (2026-10-29): the sixteen-column grid
    //
    // The same panel as MONO — the MONO | POLY row, the note-name column, the grid, the four rails — with sixteen narrower columns (`euclideousPolyPanelLayout`) and cells as tall as their rows. A note is a bar across the columns
    // it covers (`EuclideousPolyGridView`, one Canvas). ONE drag overlay owns every touch (`EuclideousPolyDrag`, pure and tested): touching an empty cell makes a length-1 note there, dragging sideways stretches it either way,
    // touching a note and lifting takes it away, dragging from a note moves its nearer end. The arrows and rails are MONO's (`riffPanelOverlay`), reading the walk at 16 columns; an arrow's rank is the highest note
    // STARTING on its column (`topRanks`), hollow on a column where none starts.
    private func polyRiffGridView(box: CGSize, showTabRow: Bool = true) -> some View {
        let layout = euclideousPolyPanelLayout(box: box)
        let cellH = layout.cellH
        let source = noteSource
        let pool = riffLivePool
        let midiEmpty = source == .midi && pool.isEmpty
        let ranks = polyRiff.topRanks
        let beatNow = walkTagBeat(at: Date())
        let frameNow = riffLaneFrames(ranks: ranks, beat: beatNow)
        let arrowsNow: [EuclideousArrowCell] = midiEmpty ? [] : riffArrowCells(frameNow, ranks: ranks)
        let cols = EuclideousPolyMetrics.columns
        let playedNow: [Set<Int>] = (0..<4).map { i in
            i < lines.count ? euclideousRailPlayedColumns(length: lines[i].riffLengthResolved(columns: cols), shift: lines[i].riffRotateResolved(columns: cols), neverPlay: [], columns: cols) : []
        }
        let railLabels: [String] = (0..<4).map { i in
            guard let f = frameNow.first(where: { $0.lane == i }) else { return "Lane \(i + 1): riff off" }
            let w = riffRailInputs(f)
            return euclideousAppendSilencedBySolo(euclideousRailAccessibilityLabel(lane: i, riffOn: f.riffOn, running: f.running, played: playedNow[i], current: w.current, heading: w.heading, muted: f.muted), silenced: f.soloSilenced)
        }
        let gridSize = layout.gridSize
        return VStack(alignment: .leading, spacing: 0) {
            if showTabRow { riffTopRow(layout) }   // includes the tab-to-grid gap · COMPACT §3.2: omitted (the one 6-tab row drives selection)
            HStack(spacing: sp4) {
                riffNoteLabelColumn(cellH: cellH, labelW: layout.labelW)
                ZStack(alignment: .topLeading) {
                    EuclideousPolyGridView(riff: polyRiff, layout: layout)
                    polyCellAccessibility(layout: layout, arrows: arrowsNow, pool: pool)
                    Color.clear
                        .frame(width: gridSize.width, height: gridSize.height)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .updating($polyTouching) { _, touching, _ in touching = true }
                            .onChanged { g in polyDragChanged(at: g.location, layout: layout) }
                            .onEnded { _ in polyDragEnded() })
                    if midiEmpty {
                        Text("HOLD NOTES TO PLAY").font(.system(size: 10, weight: .heavy, design: .monospaced))
                            .foregroundColor(Color(hex: 0xAAB0BA))
                            .padding(.horizontal, sp8).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x15161A).opacity(0.9)))
                            .frame(width: gridSize.width, height: gridSize.height)
                            .allowsHitTesting(false)
                    }
                }
            }
            Color.clear.frame(height: EuclideousRiffPanelMetrics.gridToRails)
            VStack(spacing: EuclideousRiffPanelMetrics.railGap) {
                ForEach(0..<4, id: \.self) { i in
                    Color.clear.frame(height: EuclideousRiffPanelMetrics.railH)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(railLabels[i])
                }
            }
            .frame(height: EuclideousRiffPanelMetrics.railsH)
        }
        .padding(sp8)
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))   // STYLE PASS 1 §2.1 (was white@3.5%)
        .overlay(alignment: .topLeading) { riffPanelOverlay(layout: layout, ranks: ranks, suppressArrows: midiEmpty, played: playedNow) }
        .overlay(alignment: .topLeading) { scrubRiffRibbons(layout: layout) }   // Scrub §2.1/§2.2
        // A touch that is CANCELLED (another app comes forward, Control Center, an interruption) never calls `onEnded`: the gesture state resets, and a drag left armed would take the NEXT touch for its continuation. The hop lets a normal
        // `onEnded` (which clears the drag itself, and may remove a tapped note) run first. Leaving the POLY grid (a mode switch) drops it too.
        .onChange(of: polyTouching) { touching in
            guard !touching else { return }
            DispatchQueue.main.async { if polyDrag != nil { polyDrag = nil; polyDragLastCol = -1 } }
        }
        .onDisappear { polyDrag = nil; polyDragLastCol = -1 }
    }
    /// The touch: the first call of a gesture begins it (the cell it lands on), every later call that has moved to another column reshapes the note; the rank is the one it began on.
    private func polyDragChanged(at point: CGPoint, layout: EuclideousRiffPanelLayout) {
        let cell = euclideousPolyCellAt(point, layout: layout)
        if let d = polyDrag {
            guard cell.col != polyDragLastCol else { return }
            polyDragLastCol = cell.col
            var next: EuclideousPolyDrag? = nil
            onEditPolyRiff { r in let u = d.update(r, fingerCol: cell.col); r = u.riff; next = u.drag }
            polyDrag = next ?? d
        } else {
            var started: EuclideousPolyDrag? = nil
            onEditPolyRiff { r in let b = EuclideousPolyDrag.begin(r, col: cell.col, rank: cell.rank); r = b.riff; started = b.drag }
            polyDrag = started
            polyDragLastCol = cell.col
        }
    }
    private func polyDragEnded() {
        if let d = polyDrag { onEditPolyRiff { r in r = d.end(r) } }
        polyDrag = nil; polyDragLastCol = -1
    }
    /// One VoiceOver element per cell (the picture is a Canvas): "Step 3, E♭" (or "Step 3, rank 2" where the pool does not reach), plus the arrow phrase of any lane sitting there; the value says whether a note STARTS there
    /// ("note, length 3"), is HELD through it ("held from step 2") or the cell is "off"; activating it does what a plain tap does.
    private func polyCellAccessibility(layout l: EuclideousRiffPanelLayout, arrows: [EuclideousArrowCell], pool: [UInt8]) -> some View {
        let x0 = l.columnLeft(0), y0 = l.rowTop(0)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<(l.columns * 8), id: \.self) { k in
                let col = k % l.columns, rank = 8 - k / l.columns
                let f = l.cellFrame(column: col, rank: rank)
                let covering = polyRiff.note(covering: col, rank: rank)
                let here = arrows.first { $0.column == col && $0.rank == rank }
                Color.clear.frame(width: f.width, height: f.height).offset(x: f.minX - x0, y: f.minY - y0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(polyCellLabel(col: col, rank: rank, here: here))
                    .accessibilityValue(covering.map { $0.col == col ? "note, length \($0.len)" : "held from step \($0.col + 1)" } ?? "off")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(covering.map { $0.col == col ? "Removes the note" : "Removes the whole note" } ?? "Adds a note")
                    .accessibilityAction { onEditPolyRiff { r in r = r.toggled(col: col, rank: rank) } }
                    .modifier(EuclideousOptionalNamedAction(name: covering?.col == col ? "Make note longer" : nil, action: { onEditPolyRiff { r in r = r.resized(noteAt: col, rank: rank, by: 1) } }))
                    .modifier(EuclideousOptionalNamedAction(name: (covering?.col == col && (covering?.len ?? 1) > 1) ? "Make note shorter" : nil, action: { onEditPolyRiff { r in r = r.resized(noteAt: col, rank: rank, by: -1) } }))
            }
        }
        .frame(width: l.gridSize.width, height: l.gridSize.height, alignment: .topLeading)
    }
    private func polyCellLabel(col: Int, rank: Int, here: EuclideousArrowCell?) -> String {
        let noteName = (rank >= 1 && rank <= riffLivePool.count) ? euclideousDisplayNoteName(riffLivePool[rank - 1], source: noteSource, pool: riffLivePool, keyRoot: keyRoot, keyType: keyType) : nil
        guard let here else { return noteName.map { "Step \(col + 1), \($0)" } ?? "Step \(col + 1), rank \(rank)" }
        let stepPart = noteName.map { "Step \(col + 1), \($0)" } ?? "Step \(col + 1)"
        return stepPart + euclideousArrowCellPhrase(members: here.members.map { EuclideousArrowMember(lane: $0.lane, heading: $0.heading) }, onRest: here.hollow)
    }

    // MARK: - RIFF PANEL ferry (2026-10-19): the blended ARROWS and the lane RAILS
    //
    // Each lane's walk TAG (a corner glyph plus a next-step thread) is replaced by ONE big arrow centred on the note it is playing; lanes on the same note share one arrow.
    // Everything is derived EVERY FRAME from the lanes' walk plans — the same plans, polls and rules the tags used (`euclideousWalkTagPlan`, `riffPositions`,
    // `riffWalkState`, the LANES-grid mute) — plus the per-lane strike feed (`strikeEvents`) for the flare, the comet bar's own afterglow timing. No new poll, no
    // state kept: a pure function of the beat. The tag code (`riffWalkTagOverlay`, `drawWalkTag`, `drawWalkThread`, the painter and `euclideousTagDrawing`) stays,
    // unused ("hide, don't delete").

    /// One lane's inputs for one frame.
    private struct RiffLaneFrame {
        let lane: Int
        let cfg: EuclideousWalkLaneConfig
        let riffOn: Bool            // the riff is on and the lane isn't SHADOWing (a SHADOW lane's own riff is overridden entirely)
        let running: Bool           // the transport runs and the lane isn't stopped
        let muted: Bool             // the LANES grid has this lane muted at this beat
        let soloSilenced: Bool      // LANE SOLO: the solo mask silences this lane (the marker dims like a muted lane's; the words differ)
        var dimmed: Bool { muted || soloSilenced }   // ONE 42 %, never both multiplied
        let flare: Double           // 0…1, the comet bar's burst + afterglow since the lane's latest real strike
        let plan: EuclideousWalkTagPlan?
    }
    /// PULSE §4: lane `lane`'s riff strike as the riff panel shows it — the flash f of its latest riff strike that has happened by `now` (a reference-date time), scaled by the played velocity and P, and the
    /// grid row the engine reported for it. nil when nothing is flaring. A gap hit makes no strike, so it never appears here (2.4).
    private func riffPulse(_ lane: Int, now: Double) -> (f: Double, rank: Int, lane: Int)? {
        let p = euclideousPulseScale(level: pulseLevel)
        guard p > 0, let s = pulseFeed.latestHappened(lane: lane, now: now, riff: true) else { return nil }
        let env = euclideousPulseEnvelopes(velocity: Int(s.riffVel), seconds: now - s.onsetAt, scale: p)
        guard env.f >= 0.01 else { return nil }
        if soloSilenced(lane) { return nil }   // LANE SOLO: a silenced lane makes no strikes, and one it made just before the solo stops flaring at once
        // 4.6 / 1.6: a lane the LANES grid has muted at this moment shows no flare (a strike it made just before the mute stops fading in its arrow, its note cell and its name). Looked up only while something flares.
        if let cfg = riffWalkConfig(lane), !euclideousLaneAudible(beat: lanesMusicalBeat(real: walkTagBeat(at: Date(timeIntervalSinceReferenceDate: now))), cells16: cfg.muteCells, unitBeats: cfg.muteUnitBeats) { return nil }
        return (env.f, Int(s.rank), lane)
    }
    private func riffLaneFrames(ranks: [Int], beat: Double, now: Double = Date().timeIntervalSinceReferenceDate) -> [RiffLaneFrame] {
        let spb = 60.0 / max(1.0, clock.tempo)
        let snap = polySnap
        return (0..<4).compactMap { i -> RiffLaneFrame? in
            guard i < lines.count else { return nil }
            // §11.2: while this lane's picture is held, the riff panel follows the ORIGINAL it's playing,
            // not the live (possibly still-undecided-roll) document — a one-off recompute bypassing
            // `riffWalkConfig`'s memoised cache (only paid while a hold gesture is actually active).
            let heldOriginal: EuclidLine? = (euclideousRandomMode && euclideousRandomHeldLane == i)
                ? euclideousRandomRolls[i][euclideousRandomTab[i].rawValue].original : nil
            let cfg: EuclideousWalkLaneConfig?
            if let o = heldOriginal {
                var subs = lines; subs[i] = o
                let cyc = clock.stepBeats * Double(max(1, clock.cols))
                cfg = polyAdjusted(euclideousWalkLaneConfig(lane: i, lines: subs, cyc: cyc, resetSpanBars: resetSpanBars,
                                                lanesSeqRate: lanesSeq.rate, lanesSeqLen: lanesSeq.len, lanesSeqOn: lanesSeq.on, lanesSeqCells: lanesSeq.cells, fx: walkFX,
                                                swingPercent: clock.swing, stepBeats: clock.stepBeats, beatsPerBar: clock.beatsPerBar, tempo: clock.tempo, riffColumns: walkColumns))
            } else {
                cfg = riffWalkConfig(i)
            }
            guard let cfg else { return nil }
            // EUCLID FROM (Paul 2026-11-23): a FOLLOWING lane walks the riff over the INHERITED hits, so its riff-grid arrow +
            // rails must show whenever it is running — but `euclideousLaneIsRunning` reads the line's HITS, and a follower's
            // OWN pulses may be 0 (its source has the hits). Feed the EFFECTIVE line here so the running/arrow gate sees the
            // inherited hit count; `cfg` (riffWalkConfig) is already effective. `riffOn` stays the follower's own (preserved by
            // the effective line). heldOriginal (random mode) still wins. Non-following ⇒ lines[i] unchanged ⇒ byte-identical.
            let line = heldOriginal ?? (euclideousEuclidRoot(lines, i).root != i ? euclideousEffectiveLine(lines, i) : lines[i])
            // `walkTagShows(i)`'s own test, inlined against the override-aware `line` above (that function
            // reads `lines[i]` directly, which would bypass the held-original substitution).
            let riffOn = euclideousLanePlaysRiff(line) && riffMaster   // "stop riff" (header PLAY RIFF master off) silences every lane's riff, so its grid arrow must not show as running
            let running = euclideousLaneIsRunning(transportPlaying: clock.playing, line: line)
            let muted = !euclideousLaneAudible(beat: lanesMusicalBeat(real: beat), cells16: cfg.muteCells, unitBeats: cfg.muteUnitBeats)
            let flare = riffPulse(i, now: now)?.f ?? 0   // PULSE §4.1: velocity-scaled flash of the lane's latest riff strike (was the comet bar's step-based flare)
            // `running` is NOT gated on the mute: a muted hit still advances the walk, and the arrow / rail stay on it (dimmed to 42%).
            // a lane that is not RUNNING (its PLAY / STOP off, 0 HITS, or the transport stopped) has no arrow: the engine keeps its last step, and an arrow resting on it read as a lane still walking
            let plan = (euclideousLaneArrowShows(riffOn: riffOn, running: running) && i < riffPositions.count)
                ? euclideousWalkTagPlan(cfg: cfg, ranks: ranks, beat: beat, secondsPerBeat: spb, polledStep: riffPositions[i], running: running,
                                        polledOrdinal: i < riffWalkState.count ? riffWalkState[i] : nil, poly: snap)
                : nil
            return RiffLaneFrame(lane: i, cfg: cfg, riffOn: riffOn, running: running, muted: muted, soloSilenced: soloSilenced(i), flare: flare, plan: plan)
        }
    }
    /// The arrows' cells: each lane's seat (`euclideousLaneArrowState`), grouped by the cell they share.
    private func riffArrowCells(_ frames: [RiffLaneFrame], ranks: [Int]) -> [EuclideousArrowCell] {
        let snap = polySnap
        let held = riffColumnHold != 0 || riffRankHold != 0   // Scrub §5.2: a riff hold moves every arrow to the cell its hit PLAYED
        return euclideousArrowCells(frames.flatMap { f -> [EuclideousLaneArrowState] in
            guard let plan = f.plan else { return [] }
            let seat = scrubArrowSeat(euclideousLaneArrowState(lane: f.lane, cfg: f.cfg, plan: plan, polledOrdinal: f.lane < riffWalkState.count ? riffWalkState[f.lane] : 0), ranks: ranks)
            if held { return [seat] }   // §5.2: a hold forces one cell per lane (the one held note — no POLY chord expansion)
            // POLY: a chord strikes several notes on one hit — one arrow on each of them (the Router's own trigger rule: `euclideousPolyTrigger`)
            guard let snap else { return [seat] }
            return euclideousPolyArrowSeats(seat, poly: snap, cfg: f.cfg)
        })
    }
    /// Scrub §5.2 — the cell a lane's arrow draws in under a riff hold: the held column (its written rank, hollow if a rest) or the held rank in the column the hit read. No hold ⇒ the seat unchanged. The RAILS keep each lane's own natural position (riffRailInputs, untouched).
    private func scrubArrowSeat(_ seat: EuclideousLaneArrowState, ranks: [Int]) -> EuclideousLaneArrowState {
        guard riffColumnHold != 0 || riffRankHold != 0 else { return seat }
        let src = euclideousRiffHitSource(naturalColumn: seat.column + 1,   // the arrow column is 0-based; the pure fn is 1-based
                                          rawRankAtColumn: { c in (c - 1) >= 0 && (c - 1) < ranks.count ? ranks[c - 1] : 0 },
                                          columnHold: riffColumnHold == 0 ? nil : riffColumnHold,
                                          rankHold: riffRankHold == 0 ? nil : riffRankHold)
        let isRest = src.rank == 0
        return EuclideousLaneArrowState(lane: seat.lane, column: src.column - 1, rank: isRest ? seat.rank : src.rank, hollow: isRest, heading: seat.heading, ordinal: seat.ordinal)
    }
    /// A rail's current column, its trail and its heading — only while the lane runs and its latest hit is known (a stopped lane or transport, or a lane before its first hit,
    /// has none).
    private func riffRailInputs(_ f: RiffLaneFrame) -> (current: Int?, trail: [Int], heading: EuclideousArrowHeading) {
        guard f.riffOn, f.running, let tick = f.plan?.landedTick else { return (nil, [], .still) }
        let w = euclideousRailWalk(cfg: f.cfg, hitTick: tick)
        return (w.current, w.trail, euclideousArrowHeading(riffDir: f.cfg.riffDir, length: f.cfg.length, stride: f.cfg.stride, every: f.cfg.every, ordinal: w.ordinal))
    }
    // MARK: - Scrub ferry (2026-11-16) §2 — the three ribbon gestures (set the live holds; cleared on lift or when the grid disappears)

    private static let scrubRiffSpace = "euclidScrubRiff", scrubStackSpace = "euclidScrubStack"
    private func pushScrubHolds() { onScrubHolds(riffColumnHold, riffRankHold, stackRankHold) }
    private func setRiffColumnHold(_ c: Int) { if c != riffColumnHold { riffColumnHold = c; pushScrubHolds() } }
    private func setRiffRankHold(_ r: Int) { if r != riffRankHold { riffRankHold = r; pushScrubHolds() } }
    private func setStackRankHold(_ r: Int) { if r != stackRankHold { stackRankHold = r; pushScrubHolds() } }
    // RIBBON SETTINGS §6.1: toggle a TUTTI step (column 1-based) / rank (1-based) mark — one undo step, saved on the document.
    private func toggleTuttiStep(_ col: Int) { guard (1...8).contains(col) else { return }; var ns = ribbonSettings; ns.tuttiSteps ^= UInt8(1) << UInt8(col - 1); onSetRibbonSettings(ns) }
    private func toggleTuttiRank(_ rank: Int) { guard (1...8).contains(rank) else { return }; var ns = ribbonSettings; ns.tuttiRanks ^= UInt8(1) << UInt8(rank - 1); onSetRibbonSettings(ns) }
    // RIBBON SETTINGS §9: the live loop span → the kernel. (0,0) = none.
    private func setLoopSpan(_ lo: Int, _ hi: Int) { if lo != loopLo || hi != loopHi { loopLo = lo; loopHi = hi; onSetLoopSpan(lo, hi) } }
    // RIBBON SETTINGS §8 (LATCH): begin a ribbon touch (the first onChanged) — the pre-touch latched value + the first value touched.
    private static let ribbonLatchTapSeconds: Double = 0.25
    private func ribbonTouchBegin(preVal: Int, firstVal: Int) { if ribbonDownAt == nil { ribbonDownAt = Date(); ribbonPreVal = preVal; ribbonFirstVal = firstVal } }
    /// §8: on lift, true = CLEAR the hold/loop (LATCH off ⇒ ends on lift, §8.1; or a quick TAP on the already-latched value, §8.3), false = KEEP it latched at `curVal`.
    private func ribbonReleaseClears(curVal: Int) -> Bool {
        defer { ribbonDownAt = nil }
        if !ribbonSettings.latch { return true }                                   // §8.1
        let quick = ribbonDownAt.map { Date().timeIntervalSince($0) < Self.ribbonLatchTapSeconds } ?? false
        return quick && curVal == ribbonFirstVal && ribbonPreVal == curVal && curVal != 0   // §8.3: a tap (no drag), on a value that was already latched
    }

    /// §2.1/§2.2 — the two riff ribbons (column over the rail block, rank over the note-label column), in the riff panel's coordinate space. Mounted over the grid; neither overlaps the editable cells, so cell editing is unchanged (§12). Clears on lift and when the panel disappears (§1.3).
    private func scrubRiffRibbons(layout: EuclideousRiffPanelLayout) -> some View {
        let colX = layout.columnLeft(0), colW = layout.columnLeft(7) + layout.cellW - colX
        let colY = layout.railTop(0) - EuclideousScrubMetrics.columnReachAboveRails   // §2.1: 4 above rail 1
        let rankY = layout.rowTop(0), rankH = layout.rowTop(7) + layout.cellH - rankY
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: max(1, colW), height: max(1, layout.box.height - colY)).contentShape(Rectangle())   // §2.1 column ribbon
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.scrubRiffSpace))
                    .onChanged { v in
                        let col = euclideousScrubColumn(x: v.location.x, layout: layout)
                        switch ribbonSettings.touchMode {
                        case .tutti: if !tuttiDragHandled { tuttiDragHandled = true; toggleTuttiStep(col) }   // §6.1: one mark per touch-down
                        case .loop:                                                                           // §9.1: anchor at touch-down, drag extends min…max
                            if loopAnchor == nil { ribbonTouchBegin(preVal: loopLo, firstVal: col); loopAnchor = col }
                            setLoopSpan(min(loopAnchor ?? col, col), max(loopAnchor ?? col, col))
                        case .scrub: ribbonTouchBegin(preVal: riffColumnHold, firstVal: col); setRiffColumnHold(col)   // §8.2: a new touch takes over the latch
                        }
                    }
                    .onEnded { v in
                        let col = euclideousScrubColumn(x: v.location.x, layout: layout)
                        switch ribbonSettings.touchMode {
                        case .tutti: tuttiDragHandled = false
                        case .loop:   // §8.1/§8.3: lift clears unless LATCH holds it; a quick tap while a loop was latched clears it
                            let quick = ribbonDownAt.map { Date().timeIntervalSince($0) < Self.ribbonLatchTapSeconds } ?? false
                            loopAnchor = nil; ribbonDownAt = nil
                            if !ribbonSettings.latch || (quick && col == ribbonFirstVal && ribbonPreVal != 0) { setLoopSpan(0, 0) }
                        case .scrub: if ribbonReleaseClears(curVal: riffColumnHold) { setRiffColumnHold(0) }
                        }
                    })
                .offset(x: colX, y: colY)
            Color.clear.frame(width: layout.labelW, height: max(1, rankH)).contentShape(Rectangle())                      // §2.2 rank ribbon
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.scrubRiffSpace))
                    .onChanged { v in
                        let rank = euclideousScrubRiffRank(y: v.location.y, layout: layout)
                        if ribbonSettings.touchMode == .tutti {
                            if !tuttiDragHandled { tuttiDragHandled = true; toggleTuttiRank(rank) }
                        } else { ribbonTouchBegin(preVal: riffRankHold, firstVal: rank); setRiffRankHold(rank) }
                    }
                    .onEnded { _ in if ribbonSettings.touchMode == .tutti { tuttiDragHandled = false } else if ribbonReleaseClears(curVal: riffRankHold) { setRiffRankHold(0) } })
                .offset(x: EuclideousRiffPanelMetrics.padding, y: rankY)
        }
        .frame(width: layout.box.width, height: layout.box.height, alignment: .topLeading)
        .coordinateSpace(name: Self.scrubRiffSpace)
        .onDisappear {
            ribbonDownAt = nil
            if !ribbonSettings.latch {   // §1.3: a tab change away clears the riff holds + loop — but a LATCHED value survives (§2.3)
                if riffColumnHold != 0 || riffRankHold != 0 { riffColumnHold = 0; riffRankHold = 0; pushScrubHolds() }
                loopAnchor = nil; if loopLo != 0 { setLoopSpan(0, 0) }
            }
        }
    }
    /// §2.3 — the stack rank ribbon over the STACK grid's axis column. Clears on lift and when the grid disappears.
    private func scrubStackRibbon(layout: EuclideousStackGridLayout) -> some View {
        let a0 = layout.axis(0), a7 = layout.axis(7)
        return Color.clear.frame(width: a0.width, height: max(1, a7.maxY - a0.minY)).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.scrubStackSpace))
                .onChanged { v in
                    let rank = euclideousScrubStackRank(y: v.location.y, layout: layout)
                    if ribbonSettings.touchMode == .tutti {   // §6.1: the stack axis toggles a rank mark on touch-down
                        if !tuttiDragHandled { tuttiDragHandled = true; toggleTuttiRank(rank) }
                    } else { ribbonTouchBegin(preVal: stackRankHold, firstVal: rank); setStackRankHold(rank) }   // §8.2
                }
                .onEnded { _ in if ribbonSettings.touchMode == .tutti { tuttiDragHandled = false } else if ribbonReleaseClears(curVal: stackRankHold) { setStackRankHold(0) } })
            .offset(x: a0.minX, y: a0.minY)
            .frame(width: layout.box.width, height: layout.box.height, alignment: .topLeading)
            .coordinateSpace(name: Self.scrubStackSpace)
            .onDisappear { if !ribbonSettings.latch, stackRankHold != 0 { stackRankHold = 0; pushScrubHolds() } }   // §2.3: a latched stack rank survives a tab change
    }
    private func riffPanelOverlay(layout: EuclideousRiffPanelLayout, ranks: [Int], suppressArrows: Bool, played: [Set<Int>]) -> some View {
        // RIFF GRID STACK DOTS: the per-lane inputs are built once per body eval (they change on edits, not per frame); the Canvas re-evaluates the fade + sweep at the live beat inside the TimelineView.
        let stackDotInputs: [StackDotLaneInput] = suppressArrows ? [] : (0..<4).map { stackDotInput($0) }
        return TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
            let beat = walkTagBeat(at: tl.date)
            let frames = riffLaneFrames(ranks: ranks, beat: beat, now: tl.date.timeIntervalSinceReferenceDate)
            let cells = suppressArrows ? [] : riffArrowCells(frames, ranks: ranks)
            ZStack(alignment: .topLeading) {
                ForEach(cells.indices, id: \.self) { k in
                    let cell = cells[k]
                    let members = cell.members.map { m -> EuclideousArrowLane in
                        let f = frames.first(where: { $0.lane == m.lane })
                        return EuclideousArrowLane(lane: m.lane, heading: m.heading, muted: f?.dimmed ?? false, flare: f?.flare ?? 0)
                    }
                    if let spec = euclideousArrowSpec(cellW: layout.cellW, cellH: layout.cellH, members: members, hollow: cell.hollow) {
                        let cf = layout.cellFrame(column: cell.column, rank: cell.rank)
                        // PULSE §4.2: the light note cell under a flaring arrow takes a lane100 overlay at 80% × f (the strongest flaring lane in it), drawn under the arrow; the cell's own colour
                        // returns as f falls. A hollow (rest-cell) arrow has no light cell to tint.
                        if !cell.hollow, let top = members.max(by: { $0.flare < $1.flare }), top.flare > 0 {
                            RoundedRectangle(cornerRadius: 3).fill(laneAccents[top.lane % laneAccents.count].opacity(0.8 * top.flare))
                                .frame(width: cf.width, height: cf.height).offset(x: cf.minX, y: cf.minY)
                        }
                        EuclideousArrowView(spec: spec)
                            .offset(x: cf.midX - spec.size.width / 2, y: cf.midY - spec.size.height / 2)
                    }
                }
                EuclideousRailsView(layout: layout, rails: (0..<4).map { i in
                    let f = frames.first(where: { $0.lane == i })
                    let w = f.map(riffRailInputs) ?? (nil, [], EuclideousArrowHeading.still)
                    return euclideousRailSpec(lane: i, riffOn: f?.riffOn ?? false, running: f?.running ?? false, muted: f?.dimmed ?? false,
                                              played: i < played.count ? played[i] : [], current: w.0, trail: w.1, heading: w.2, flare: f?.flare ?? 0, columns: layout.columns)
                }, tuttiSteps: euclideousHeldRibbonMask(riffColumnHold))   // HELD RIBBON HIGHLIGHT (2026-11-17): while the column ribbon is held, every other column's rail fades — the ex-tutti plumbing fed from the hold
                riffStackDotsCanvas(layout: layout, inputs: stackDotInputs, frames: frames, beat: beat)   // RIFF GRID STACK DOTS: on top of the arrows, in each cell's top-right corner
                scrubRiffMarks(layout: layout)   // Scrub §5.1/§5.3: the held-column rect (over the rails) + the held-rank axis mark
            }
        }
        .frame(width: layout.box.width, height: layout.box.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)   // paint only: the arrows are spoken in their cells' labels and each rail by its own static element (§7)
    }
    /// Scrub §5.1/§5.3 — the held-column rect over the rails + the held-rank ring+fill on the note-label axis. Read from the page @State holds; gone at release. Paint only.
    @ViewBuilder private func scrubRiffMarks(layout: EuclideousRiffPanelLayout) -> some View {
        let ink = Color(hex: 0xF2F4F7)
        if riffColumnHold != 0 {   // §5.1: a rounded-rect stroke round the held column's four rail segments
            let c0 = riffColumnHold - 1
            let x = layout.columnLeft(c0) - EuclideousScrubMetrics.columnRectOutset
            let w = layout.cellW + EuclideousScrubMetrics.columnRectOutset * 2
            let yTop = layout.railTop(0) - EuclideousScrubMetrics.columnRectOutset
            let yBot = layout.railTop(3) + EuclideousRiffPanelMetrics.railH + EuclideousScrubMetrics.columnRectOutset
            RoundedRectangle(cornerRadius: EuclideousScrubMetrics.columnRectRadius)
                .strokeBorder(ink.opacity(EuclideousScrubMetrics.markOpacity), lineWidth: EuclideousScrubMetrics.markStroke)
                .frame(width: max(0, w), height: max(0, yBot - yTop)).offset(x: x, y: yTop)
        }
        if loopLo != 0 {   // §9.6: one rounded rect round the loop span's columns over all four rails (a columnHold can't coexist with a loop, §9.5)
            let a0 = max(0, loopLo - 1), b0 = max(a0, loopHi - 1)
            let x = layout.columnLeft(a0) - EuclideousScrubMetrics.columnRectOutset
            let xr = layout.columnLeft(b0) + layout.cellW + EuclideousScrubMetrics.columnRectOutset
            let yTop = layout.railTop(0) - EuclideousScrubMetrics.columnRectOutset
            let yBot = layout.railTop(3) + EuclideousRiffPanelMetrics.railH + EuclideousScrubMetrics.columnRectOutset
            RoundedRectangle(cornerRadius: EuclideousScrubMetrics.columnRectRadius)
                .strokeBorder(ink.opacity(EuclideousScrubMetrics.markOpacity), lineWidth: EuclideousScrubMetrics.markStroke)
                .frame(width: max(0, xr - x), height: max(0, yBot - yTop)).offset(x: x, y: yTop)
        }
        if riffRankHold != 0 {   // §5.3: a 12% fill + a 70% inside ring on the held rank's axis cell
            let cf = CGRect(x: EuclideousRiffPanelMetrics.padding, y: layout.rowTop(8 - riffRankHold), width: layout.labelW, height: layout.cellH)
            RoundedRectangle(cornerRadius: 4).fill(ink.opacity(EuclideousScrubMetrics.axisFillOpacity)).frame(width: cf.width, height: cf.height).offset(x: cf.minX, y: cf.minY)
            RoundedRectangle(cornerRadius: 4).strokeBorder(ink.opacity(EuclideousScrubMetrics.markOpacity), lineWidth: EuclideousScrubMetrics.markStroke).frame(width: cf.width, height: cf.height).offset(x: cf.minX, y: cf.minY)
        }
    }
    /// Scrub §5.3 — the held-rank ring+fill on the STACK grid's axis cell (separate from stack-ranks-grey's sounding ring). Gone at release.
    @ViewBuilder private func scrubStackMark(layout: EuclideousStackGridLayout) -> some View {
        if stackRankHold != 0 {
            let ink = Color(hex: 0xF2F4F7)
            let cf = layout.axis(8 - stackRankHold)
            RoundedRectangle(cornerRadius: 4).fill(ink.opacity(EuclideousScrubMetrics.axisFillOpacity)).frame(width: cf.width, height: cf.height).offset(x: cf.minX, y: cf.minY)
            RoundedRectangle(cornerRadius: 4).strokeBorder(ink.opacity(EuclideousScrubMetrics.markOpacity), lineWidth: EuclideousScrubMetrics.markStroke).frame(width: cf.width, height: cf.height).offset(x: cf.minX, y: cf.minY)
        }
    }
    /// Rule 2, literal: one label per rank row, right-aligned, 11pt bold `#dfe3ea`, rank 8 at top (matching
    /// the grid's own `(1...8).reversed()` order so a label never lands beside the wrong rank). An empty
    /// pool (MIDI IN, nothing held) shows "–" in `#4A4E57` on every row (Live states §1) instead of a note
    /// name. "For MIDI IN and CHORD, spell flats by default" (rule 2) — only KEY keeps the existing
    /// root-driven sharp/flat choice (`euclideousKeyIsFlat`).
    /// PULSE §4.3: the row of a flaring arrow draws its name in lane100 while f > 0.12, with a text glow of blur 10 × f (radius 5 × f) at f; the strongest lane wins a row. Its own small TimelineView (eight Texts)
    /// reading the same feed the arrows read — nothing is re-derived.
    private func riffNameLights(now: Double) -> [Int: (colour: Color, f: Double)] {
        var out: [Int: (colour: Color, f: Double)] = [:]
        for lane in 0..<4 {
            guard let s = riffPulse(lane, now: now), (1...8).contains(s.rank), euclideousPulseNameLit(f: s.f) else { continue }
            if (out[s.rank]?.f ?? 0) < s.f { out[s.rank] = (laneAccents[lane % laneAccents.count], s.f) }
        }
        return out
    }
    /// POOL ferry 6.2: the note-label column is a column of eight rank chips (rank 1 at the bottom, each in its row's frame) naming the PICKED lane's pool, with the lit bar on the ranks that lane struck on its last hit. A leaf: it observes the status
    /// feed itself, so the page is not re-run for it. (The label's old per-strike glow from any lane is gone — the lit bar is the picked lane's.)
    private func riffNoteLabelColumn(cellH: CGFloat, labelW: CGFloat) -> some View {
        RiffGridRankAxisView(cellH: cellH, labelW: labelW, gap: sp4, tuttiRanks: euclideousHeldRibbonMask(riffRankHold))   // 2026-11-09 (Paul): rank numbers only; HELD RIBBON HIGHLIGHT (2026-11-17): a held rank fades the other rank boxes
    }
    /// POOL ferry 6.3: the riff panel's top row — the lane picker in a leading blank as wide as the label column (the MONO | POLY control starts at the grid's left edge), then the control. A tap anywhere in the blank steps to the next
    /// lane (1 → 2 → 3 → 4 → 1); the blank reaches down over the gap under the row, where the 2 × 2 dots sit.
    private func riffTopRow(_ layout: EuclideousRiffPanelLayout) -> some View {
        HStack(alignment: .top, spacing: sp4) {
            Color.clear.frame(width: layout.labelW, height: layout.tabRowH + EuclideousRiffPanelMetrics.tabToGrid)   // 2026-11-09 (Paul): the lane picker is gone — a blank as wide as the axis keeps the MONO | POLY control aligned over the grid
            riffModeRow(height: layout.tabRowH)
        }
        .frame(height: layout.tabRowH + EuclideousRiffPanelMetrics.tabToGrid, alignment: .top)
    }
    // MARK: - STACK GRID (2026-11-08): the riff panel's second view
    //
    // Four columns (the four lanes, in lane-card order, headed in their colours) by eleven rows — TOP, TOP−1, TOP−2, then ranks 8 … 1 — of toggle cells, beside the app's own rank chips as the axis. A cell reads and writes the lane's NOTES selection
    // (`euclideousStackCellIsOn` / `euclideousStackCellToggle`, which call the NOTES tab's `euclideousToggleLitPosition` on the position the cell stands for): nothing is kept here, so a change on either side shows on the other at once.
    /// One cell, as an `AnyView` leaf (the page's build chain has little stack to spare). The tap goes through `laneTapMod` — the lock-aware tap the NOTES keys use — with a HOLD gate (`tapMaxSeconds`): a press held past the page's hold threshold does NOT toggle the cell, only a quick tap (Paul 2026-11-11). The cell wears the keys' "will snap back" outline on a locked lane.
    // PERF (2026-11-20): the cell's note NAME + spoken name are a pure function of the lane's edits (rank / pool / NOTES
    // octave / source / key — no time input), so they're resolved ONCE per body eval (`stackCellNames` → passed into
    // `stackCell`) instead of 44×2 times every frame inside the 60 fps STACK-grid TimelineView.
    private func stackCellNames(_ row: EuclideousStackRow, lane: Int) -> (name: String, spoken: String) {
        let line = lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all)
        let lp = lane < lanePools.count ? lanePools[lane] : EuclideousLanePoolNotes()
        if line.euclideousFixedLane, case .rank(let r) = row, r >= 1, r <= 8 {   // KIT/DRUM: the rank chips show the NOTE NUMBER (a DRUM lane's one drum note); better than a pitch name for drums
            let n = Int(line.laneModeResolved == .drum ? euclideousDrumNote(line, lane: lane) : line.kitNotesResolved[r - 1])
            return ("\(n)", "rank \(r), note \(n)")
        }
        if case .rank(let r) = row {   // §5.1: the SAME namer POOL uses, so a rank reads the same note on the grid and on POOL
            return (rankNoteName(rank: r, pool: lp, octave: line.octaveResolved, source: noteSource, keyRoot: keyRoot, keyType: keyType),
                    rankNoteNameSpoken(rank: r, pool: lp, octave: line.octaveResolved, source: noteSource, keyRoot: keyRoot, keyType: keyType))
        }
        let note = euclideousStackCellNote(row: row, pool: lp, notesOct: line.octaveResolved)   // TOP / TOP−1 / TOP−2 keep the engine-proven cell note directly
        return (note.map { euclideousDisplayNoteName(UInt8($0), source: noteSource, pool: lp.notes, keyRoot: keyRoot, keyType: keyType) } ?? "\u{2013}",
                note.map { euclideousAccessibleDisplayNoteName(UInt8($0), source: noteSource, pool: lp.notes, keyRoot: keyRoot, keyType: keyType) } ?? "no note")
    }
    private func stackCell(_ row: EuclideousStackRow, lane: Int, size: CGSize, fontSize: CGFloat, beat: Double, playing: Bool, ghost: EuclideousStripChip?, names: (name: String, spoken: String)) -> AnyView {
        let line = lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all)
        let lp = lane < lanePools.count ? lanePools[lane] : EuclideousLanePoolNotes()
        let accent = laneAccents[lane % laneAccents.count]
        let on = euclideousStackCellIsOn(line, row: row, poolCount: lp.count)
        let position = row.position(poolCount: lp.count)
        let (name, spoken) = names   // PERF: hoisted (see stackCellNames)
        let poolCount = lp.count
        // STACK GRID LIVE §2: the NOTES part lights the cell while its rank sounds; a note-on glows it. Only while playing (stopped = rest + names, §6.2).
        // RIFF SHARES THE RANK (Paul 2026-11-22): a lit (ON) cell ALSO flashes when the RIFF part plays the same rank — incl. the §2.5 dedup that merges a lit notes pitch into the riff strike (the NOTES feed then has nothing). Only for ON cells, so an unlit rank the riff reads never lights a stack cell.
        var sounding = false, glowAge: Double? = nil
        if playing, case .rank(let r) = row {
            let notesPart = (2 * lane + 1) < rollLive.model.parts.count ? rollLive.model.parts[2 * lane + 1] : []
            // RIFF SHARES THE RANK (Paul 2026-11-22) fires ONLY while the STACK actually plays this lane — the dedup that merges a lit
            // stack note into the riff strike (§2.5) exists only then. With the stack STOPPED (PLAY STACK off per-lane, the header PLAY
            // STACK master off, the lane disabled or its stack solo-silenced) the riff plays alone: its ARROW shows the rank (below), and
            // a lit stack cell must NOT flash as if the stack were running (Paul 2026-11-23).
            let stackPlays = laneSounds(euclideousNotesLayerIsOn(line), stackMaster) && line.enabledResolved && !partSoloSilenced(lane, part: 1)
            let riffPart = (on && stackPlays && 2 * lane < rollLive.model.parts.count) ? rollLive.model.parts[2 * lane] : []
            let s = euclideousStackSounding(notesPart: notesPart, riffPart: riffPart, rank: r, nowBeat: beat)
            sounding = s.sounding
            glowAge = s.glowOnset.map { (beat - $0) * 60 / max(1, clock.tempo) }
        }
        // NOTES AUDITION (2026-11-11): while a cell of this lane is held, the HELD cell lights (even if it was off) and this lane's OTHER lit cells grey — mirroring the engine override that plays only the held rank.
        let auditioning = stackAuditionLane == lane
        let heldCell = auditioning && position != nil && position == stackAuditionPos
        let greyed = auditioning && !heldCell && on
        let look = euclideousStackCellLook(selected: on, sounding: sounding || heldCell, glowAgeSeconds: glowAge, reduceMotion: reduceMotion)
        // STACK GRID RIFF ARROW §2: lane `lane`'s riff reads this rank now → the arrow (its column + the REPEAT flag). Only a rank row whose rank is the ghost chip's gets one.
        var arrowChip: (column: Int, rank: Int, isRepeat: Bool)? = nil
        if case .rank(let r) = row, let g = ghost, g.rank == r { arrowChip = (g.column, r, g.hollow) }
        // §4.2: a lane whose NOTES part is silenced (per-part / lane solo) draws its rest cells, names and arrow at 42 %, once; nothing sounds then (the feed carries no outs for it).
        let dimmed = partSoloSilenced(lane, part: 1)
        // HELD RIBBON HIGHLIGHT (2026-11-17): while the STACK ribbon is held, the held rank's row keeps full strength and every other row fades (all four lanes — the hold overrides every lane).
        let heldRowFades: Bool = { guard stackRankHold != 0 else { return false }; if case .rank(let r) = row { return r != stackRankHold }; return true }()
        let cellOpacity: Double = greyed ? 0.28 : (dimmed ? EuclideousLaneDimStyle.opacity : (heldRowFades ? EuclideousRibbonSettingsMetrics.unmarkedFade : 1))
        return AnyView(
            EuclideousStackCellView(name: name, look: look, arrowChip: arrowChip, live: position != nil, accent: lane100(accent), size: size, fontSize: fontSize)
                .opacity(cellOpacity)
                .animation(.easeInOut(duration: EuclideousLaneDimStyle.easeSeconds), value: cellOpacity)
                .contentShape(Rectangle())
                .modifier(laneTapMod(lane, tapMaxSeconds: EuclideousRingPress.holdSeconds,
                                     onHold: position.map { pos in { (down: Bool) in   // Touch-down: audition this rank alone — light it, grey the lane's others, and tell the engine, immediately (no hold-threshold wait). Release restores; a quick tap also toggles (decided on release by elapsed time).
                                         if down { stackAuditionLane = lane; stackAuditionPos = pos; onStackAudition(lane, pos) }
                                         else if stackAuditionLane == lane && stackAuditionPos == pos { stackAuditionLane = -1; stackAuditionPos = -1; onStackAudition(lane, nil) }
                                     } }) { if position != nil { edit(lane) { _ = euclideousStackCellToggle(&$0, row: row, poolCount: poolCount) } } })
                .modifier(lockOutlineMod(lane, .noteKey(position ?? 0), accent))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Lane \(lane + 1), \(row.spoken), \(spoken)")
                .accessibilityValue(on ? "on" : "off")
                .accessibilityAddTraits(.isButton)
                .ringToggleTrait())
    }
    private func stackAxisChip(_ row: EuclideousStackRow, size: CGSize) -> AnyView {
        AnyView(EuclideousRankChipView(spec: euclideousStackAxisSpec(row), accent: .clear, size: size).accessibilityHidden(true))
    }
    private func stackGridView(box: CGSize, showTabRow: Bool = true) -> some View {
        let L = euclideousStackGridLayout(box: box)
        let rows = euclideousStackGridRows
        let stackNames = rows.map { row in (0..<4).map { stackCellNames(row, lane: $0) } }   // PERF (2026-11-20): note names resolved once per body eval, not per frame (see stackCellNames)
        return VStack(alignment: .leading, spacing: 0) {
            // the switch keeps the place it has over the riff grid: a blank as wide as the label column (where the lane picker sits), then the control
            if showTabRow {   // COMPACT §3.2: omitted (the one 6-tab row drives selection)
            HStack(alignment: .top, spacing: sp4) {
                Color.clear.frame(width: L.labelW, height: L.tabRowH + EuclideousRiffPanelMetrics.tabToGrid)
                riffModeRow(height: L.tabRowH)
            }
            .frame(height: L.tabRowH + EuclideousRiffPanelMetrics.tabToGrid, alignment: .top)
            }
            HStack(spacing: sp4) {
                Color.clear.frame(width: L.labelW, height: L.headerH)
                ForEach(0..<4, id: \.self) { lane in
                    EuclideousStackHeaderView(lane: lane, accent: lane100(laneAccents[lane % laneAccents.count]), size: CGSize(width: L.colW, height: L.headerH), fontSize: L.headerFontSize)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Lane \(lane + 1)").accessibilityAddTraits(.isHeader)
                }
            }
            Color.clear.frame(height: L.headerGap)
            // STACK GRID LIVE §2/§3: a 60 fps layer so the cells light + glow while notes sound and the riff ghost ring tracks; paused when the page isn't live (stopped = the frozen rest looks, §6.2).
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !pulseLive)) { tl in
                let beat = walkTagBeat(at: tl.date)
                let ghost = (0..<4).map { riffGhost($0, beat: beat) }   // STACK GRID RIFF ARROW §1: the current chip each lane's riff reads now (the arrow), one plan per lane per frame
                VStack(spacing: L.rowGap) {
                    ForEach(0..<rows.count, id: \.self) { r in
                        HStack(spacing: sp4) {
                            // §6.3: the stack axis is the second rank axis — fade unmarked ranks (row r is rank 8−r, bit 7−r) while any rank is marked.
                            let heldMask = euclideousHeldRibbonMask(stackRankHold)   // HELD RIBBON HIGHLIGHT (2026-11-17): the stack ribbon's held rank keeps its row, the rest fade
                            let axisFade: Double = (heldMask != 0 && (heldMask >> UInt8(7 - r)) & 1 == 0) ? EuclideousRibbonSettingsMetrics.unmarkedFade : 1
                            stackAxisChip(rows[r], size: CGSize(width: L.labelW, height: L.rowH)).opacity(axisFade)
                            ForEach(0..<4, id: \.self) { lane in
                                stackCell(rows[r], lane: lane, size: CGSize(width: L.colW, height: L.rowH), fontSize: L.cellFontSize, beat: beat, playing: clock.playing, ghost: ghost[lane], names: stackNames[r][lane])
                                    .opacity(stackChanceOpen && stackChanceAxis != .none ? GCUI.cellDim : 1)   // GRID CHANCE §5.3: cells at 35 % under the sliders
                                    .allowsHitTesting(!stackChanceOpen)   // GRID CHANCE §7.1: stack cell edits / audition off while the chance editor is open (the riff grid guards its drag the same way)
                            }
                        }
                    }
                }
            }
        }
        .padding(sp8)
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))   // STYLE PASS 1 §2.1 (was white@3.5%)
        .overlay(alignment: .topLeading) { if !stackChanceOpen { scrubStackRibbon(layout: euclideousStackGridLayout(box: box)) } }   // Scrub §2.3 — off while the chance editor is open
        .overlay(alignment: .topLeading) { if !stackChanceOpen { scrubStackMark(layout: euclideousStackGridLayout(box: box)) } }     // Scrub §5.3: the held-rank mark on the stack axis
    }

    // riffSourceTabs REMOVED ENTIRE (Paul 2026-10-14: "move the midi in/chords/key control to the top
    // header bar and restyle") — superseded by `headerSourceGroup()` above; confirmed zero remaining call
    // sites before deleting. The shared `EuclideousRiffTabFramePreferenceKey` anchor mechanism survives,
    // now published by the header's own KEY chip instead.

    /// The one write path for the riff grid, shared by every cell the drag gesture crosses (see
    /// `riffDragLastCell`'s doc comment). `toggle: true` (the first cell of a gesture) reproduces the
    /// original tap behaviour exactly — set it, unless it's already this rank, in which case clear it to
    /// rest; `toggle: false` (every later cell in the same drag) always sets, so painting across the grid
    /// never accidentally clears a column it merely passes back over.
    private func riffSetRank(col: Int, rank: Int, n: Int, toggle: Bool) {
        // FOUR RIFFS (2026-10-14 ferry §7): the grid always edits WHICHEVER tab is active — mutate
        // exactly that one slot of the 4-element array, leaving the other 3 riffs untouched.
        let idx = max(0, min(3, activeRiff))
        onEditRiffs { riffs in
            guard idx < riffs.count else { return }
            var r = riffs[idx]
            var rr = (0..<n).map { k -> Int in let rv = r.ranksResolved; return k < rv.count ? rv[k] : 0 }
            if col < rr.count { rr[col] = (toggle && rr[col] == rank) ? 0 : rank }
            r.ranks = rr; r.steps = n
            riffs[idx] = r
        }
    }

    // MARK: - WALK TAGS WITH THREADS (ferry 2026-10-15)
    //
    // Each riff-on lane draws an arrow-shaped TAG on the shared grid, in the lane's colour, pointing the way its walk
    // is about to move, with a THREAD to the seat it takes at its next advance; at each advance the tag travels the
    // thread and ARRIVES at the advance's scheduled time. This SUPERSEDES the 2026-10-13 per-cell corner chip +
    // triangle (the dark chip and its 7.5pt triangle are removed) — only the lane → corner mapping survives, as the
    // tag's seat inside each block (`euclideousTagRect`). All the maths lives in Derivations.swift
    // (`euclideousWalkTagPlan` / `euclideousTagDrawing`), pure and unit-tested; this section only decides WHICH lanes
    // show a tag and paints what those functions return.

    /// One lane's resting position, for the per-cell VoiceOver label only (the picture is the Canvas overlay below).
    private struct WalkTagSeat { let lane: Int; let col: Int; let rank: Int; let facingRight: Bool }

    /// RHYTHM POLISH §3.1: for a lane with hit timing (a fractional OFFSET and/or a fine TILT), the step boxes with each hit in the box its START TIME falls in — nil for every other lane (the bar draws from the line as ever).
    private func laneTimingBoxes(_ idx: Int, _ line: EuclidLine) -> [Bool]? {
        guard let cfg = riffWalkConfig(idx), !cfg.timing.isNone else { return nil }
        let n = euclideousEffectiveHitPattern(lane: idx, lines: lines)?.n ?? max(2, min(16, line.steps))
        return euclideousHitBoxes(layoutCells: cfg.buf, n: n, dir: euclideousLaneDisplayDirection(lane: idx, lines: phaseLines))
    }
    /// RIFF SOURCE walk refinement: a reader's walk strip shows what it WILL PLAY — the borrowed column at each of its OWN hits (from
    /// beat 0, capped at `cap` = the strip's max), with `isRepeat` true when this hit holds the SAME borrowed column as the previous
    /// (the sample-and-hold the ear hears). `col == -1` = a rest (no source hit yet). Display-only; the colour rule (source vs native)
    /// is applied by the painter. Starting from beat 0 gives a stable picture (FREE lanes loop; it is representative of what repeats).
    /// RIFF SOURCE §9 (2026-11-22): the borrowed column is the ENGINE's own `euclideousRiffSourceColumn` over the display clocks — the
    /// SAME call the lane-card strip + the MUTE roll use, so all three display surfaces AND the Router agree (incl. the Router's
    /// ADV-STEP-blind borrow — the captured clock carries no ADV STEP). ONE display mirror (replaces the earlier `riffDisplaySourceColumn`).
    private func riffReaderWalkColumns(_ idx: Int, cap: Int = 16) -> [(col: Int, isRepeat: Bool)] {
        guard idx >= 0, idx < lines.count, let src = lines[idx].riffSourceLaneResolved(ownLane: idx), let cfg = riffWalkConfig(idx) else { return [] }
        let clocks = euclideousDisplayRiffClocks()
        var out: [(Int, Bool)] = []; out.reserveCapacity(cap)
        var prevCol = -999; var tick: Int64 = 0; var scanned = 0
        while out.count < cap, scanned < 4096 {
            if euclideousWalkTick(cfg, tick: tick).isHit {
                if let col = euclideousRiffSourceColumn(clocks: clocks, lane: src, beat: Double(tick) * cfg.sub) { out.append((col, col == prevCol)); prevCol = col }
                else { out.append((-1, false)); prevCol = -999 }   // §7.3: a rest (no source hit yet) — never a repeat
            }
            tick += 1; scanned += 1
        }
        return out
    }
    /// RIFF SOURCE ferry (§9): the four lanes' walk CLOCKS as the render thread's `euclideousRiffClocks` capture them — built on the
    /// main thread from each lane's display walk config (no `delay` array: `euclideousRiffSourceColumn` reads only the hit test + the
    /// walk, never the delay). Reused by the lane strip's chip re-derivation and the MUTE roll's ghost prediction so both show the
    /// column a READER actually borrows. Only built when a reader exists (the callers guard first).
    private func euclideousDisplayRiffClocks() -> [HocketLaneClock] {
        (0..<4).map { li in
            var clk = HocketLaneClock()
            guard li < lines.count, let c = riffWalkConfig(li) else { return clk }   // invalid clock (valid == false) ⇒ `euclideousRiffSourceColumn` yields nil (a rest)
            clk.capture(cells: c.buf, delays: [], timing: false, n: c.n, dir: c.dir, cycleLen: euclidCycleLen(c.dir, n: c.n), sub: c.sub, chains: c.chains, legacySpanBeats: c.spanBeats)
            let src = lines[li].riffSourceLaneResolved(ownLane: li) ?? -1
            clk.captureRiff(dir: c.riffDir, length: c.length, stride: c.stride, rotate: c.rotate, every: c.every, columns: c.columns, seed: c.seed, source: src)
            return clk
        }
    }
    /// RIFF SOURCE ferry (§9): for a READER lane, a closure giving the 0-based riff COLUMN it borrows from its source at a hit's musical
    /// beat (the Router's own `euclideousRiffSourceColumn`, over the display clocks); nil ⇒ the source has no hit yet (§7.3, the riff
    /// rests). nil for an OWN lane or while POLY is on (the reader strip/roll re-derivation is MONO — a POLY reader stays the old,
    /// own-walk look, device-owed). The caller adds 1 for the 1-based column the footers/prediction use.
    private func riffSourceColumn0(_ idx: Int) -> ((Double) -> Int?)? {
        guard !riffPoly, idx >= 0, idx < lines.count, let src = lines[idx].riffSourceLaneResolved(ownLane: idx) else { return nil }
        let clocks = euclideousDisplayRiffClocks()
        return { beat in euclideousRiffSourceColumn(clocks: clocks, lane: src, beat: beat) }
    }
    /// RIFF SOURCE ferry (§3.11/§9): the DIRECT source lane's colour for a reader's strip chips (nil ⇒ own). The same four lane hexes the
    /// walk strip's §3.11 marker uses (`laneAccents` == `HocketPalette.lane`), as the `EuclideousRGB` the band painter fills chips with.
    private func riffSourceColorRGB(_ idx: Int) -> EuclideousRGB? {
        guard !riffPoly, idx >= 0, idx < lines.count, let src = lines[idx].riffSourceLaneResolved(ownLane: idx) else { return nil }
        let h = HocketPalette.lane100(src).hex
        return EuclideousRGB(r: Int((h >> 16) & 0xFF), g: Int((h >> 8) & 0xFF), b: Int(h & 0xFF))
    }
    /// RIFF WALK ferry §3/§7: one lane's walk config, unconditionally (the WALK strip and the mini-grid's
    /// dim rule need it regardless of `walkTagShows` — they're drawn even while the riff is off, at 42%).
    private func riffWalkConfig(_ idx: Int) -> EuclideousWalkLaneConfig? {
        guard idx >= 0, idx < lines.count else { return nil }
        let cyc = clock.stepBeats * Double(max(1, clock.cols))
        // EUCLID FROM §8.1: a following lane's riff-panel arrow must walk on its INHERITED hit schedule, so substitute its
        // effective euclid shape in the array (its own riff/direction stay — only steps/hits/offset/customHits change).
        var srcLines = phaseLines
        if idx < srcLines.count, euclideousEuclidRoot(lines, idx).root != idx { srcLines[idx] = euclideousEffectiveLine(lines, idx) }
        return polyAdjusted(euclideousWalkLaneConfig(lane: idx, lines: srcLines, cyc: cyc, resetSpanBars: resetSpanBars,
                                        lanesSeqRate: lanesSeq.rate, lanesSeqLen: lanesSeq.len, lanesSeqOn: lanesSeq.on, lanesSeqCells: lanesSeq.cells, fx: walkFX,
                                        swingPercent: clock.swing, stepBeats: clock.stepBeats, beatsPerBar: clock.beatsPerBar, tempo: clock.tempo,
                                        riffColumns: walkColumns, scheduleSet: restartScheduleSet))
    }
    /// RESTART UNITS (2026-11-04): the lanes' simulated restart schedule, from the document's lines and the host's bar — the SAME set the snapshot builder simulates (both go through the memoised `euclideousRestartScheduleSet`).
    private var restartScheduleSet: EuclideousRestartScheduleSet {
        scheduleHolder.set(lines: lines, barBeats: clock.beatsPerBar, defaultRateBeats: 0.25, riffColumns: walkColumns)
    }
    /// POLY RIFF: what a lane's walk config differs in while POLY is on — the grid is 16 wide, the FX rows are off (an empty table, so the mirrors' FX paths stay idle) and ON REST is SKIP.
    private var walkColumns: Int { riffPoly ? EuclideousPolyMetrics.columns : 8 }
    /// POLY RIFF: random mode rolls over the grid the lane really walks — LEN to 16 and SHIFT from the lane's own (16-wrapping) offset.
    private func riffRandomLength(_ l: EuclidLine) -> Int { riffPoly ? l.riffLengthResolved(columns: EuclideousPolyMetrics.columns) : l.riffLengthResolved }
    private func riffRandomShift(_ l: EuclidLine) -> Int { riffPoly ? l.riffRotateResolved(columns: EuclideousPolyMetrics.columns) : l.riffShiftRequestedResolved }
    private var walkFX: EuclideousFX { riffPoly ? EuclideousFX() : fx }
    private func polyAdjusted(_ cfg: EuclideousWalkLaneConfig?) -> EuclideousWalkLaneConfig? {
        guard riffPoly, var c = cfg else { return cfg }
        c.onRest = .skip
        return c
    }
    /// The readout for lane `idx`'s current riff settings (§7), nil when over budget. MEMOISED on its inputs (§7.2's own ask; `EuclideousRiffReadoutCache`): the lane card's mini-grid,
    /// its WALK strip and the riff panel's rails all read it on every body evaluation, but it is only recomputed when a lane's pattern, rate, chains or riff settings change.
    private func riffReadout(_ idx: Int) -> EuclideousRiffReadout? {
        guard let c = riffWalkConfig(idx) else { return nil }   // POLY RIFF: `c.columns` is 16 for a POLY lane, so the readout (never-play columns, hits per cycle) walks the real grid
        return riffReadoutCache.readout(lane: idx, cfg: c)
    }
    /// The UI clock's beat at `date` — the same `anchor + elapsed × tempo` extrapolation every other live view on
    /// this page uses (frozen at the anchor while the transport is stopped).
    /// PULSE §9.1: the strike effects keep their TimelineViews running while the page plays AND for the 1.5 s after it stops (the decays and the marks' fade), then idle. `pulseSettleTick` is bumped once
    /// when that window ends so the body re-evaluates and the views pause.
    private var pulseLive: Bool { _ = pulseSettleTick; return viewAppeared && (clock.playing || pulseFeed.isSettling(now: Date())) }   // reading the tick is what makes its bump re-evaluate the body; `viewAppeared` false (plugin UI off screen) freezes every animation
    private func walkTagBeat(at date: Date) -> Double {
        clock.playing ? clock.anchor + date.timeIntervalSince(clock.anchorAt) * clock.tempo / 60.0 : clock.anchor
    }
    /// A REAL (swung) beat as the engine's MUSICAL beat — mute cells, restart cells and the roll are all in the engine's musical (un-swung) beats, so
    /// the playheads, the window and the mute dimming read this instead of the raw UI clock (identity at 50% swing).
    private func lanesMusicalBeat(real: Double) -> Double {
        let a = min(75, max(50, clock.swing)) / 50.0
        return a == 1 ? real : musicalOf(real, stepBeats: max(0.03125, clock.stepBeats), a: a)
    }


    #if DEBUG
    /// Device log for the timing check (ferry §6): "ARRIVE lane step t" when a tag lands and "HIT lane step t" at the
    /// note-on (lane and step 1-based; t in seconds on the CACurrentMediaTime timeline). ARRIVE's t is the tag's
    /// PREDICTED landing moment on the UI clock (now + the plan's landed offset). HIT's t is the note-on's moment as
    /// the ENGINE stamped it on the host clock (Kernel → Router → the NOTE VIEW event's `hostSeconds`), so
    /// ARRIVE − HIT is the UI-clock-vs-engine error the ferry's 17ms bar is about. Caveats: only hits that PLAY have a
    /// HIT (a rest raises no engine event); only the newest event per lane per poll is seen; a host that supplies no
    /// valid host time falls back to a UI-clock estimate, marked with "~" (and then the pair says nothing about the
    /// engine).
    final class EuclideousWalkTagLog {
        var lastLanded: [Int64?] = [nil, nil, nil, nil]
        var lastEvents: [Router.EuclideousNoteViewEventSnapshot?] = [nil, nil, nil, nil]
    }
    private func logWalkTagHits(_ evs: [Router.EuclideousNoteViewEventSnapshot?]) {
        let spb = 60.0 / max(1.0, clock.tempo)
        let beatNow = walkTagBeat(at: Date())
        for i in 0..<min(4, evs.count) {
            guard let ev = evs[i], ev.column >= 0, ev != walkTagLog.lastEvents[i] else { continue }
            walkTagLog.lastEvents[i] = ev
            if ev.hostSeconds > 0 {
                print(String(format: "HIT %d %d %.4f", i + 1, Int(ev.column) + 1, ev.hostSeconds))
            } else {
                print(String(format: "HIT~ %d %d %.4f", i + 1, Int(ev.column) + 1, CACurrentMediaTime() - (beatNow - ev.onsetBeat) * spb))
            }
        }
    }
    #endif

    /// One riff-grid matrix cell: the plain on/off fill and ambient border, plus the VoiceOver label for any lane
    /// whose tag currently sits here. The tags themselves are NOT drawn per cell any more — they travel between
    /// cells, so they live in `riffWalkTagOverlay`.
    private func riffGridCell(col: Int, rank: Int, ranks: [Int], cellW: CGFloat, cellH: CGFloat, n: Int, arrows: [EuclideousArrowCell] = []) -> some View {
        let on = riffMapGridCellIsNote(column: col + 1, rank: rank, ranks: ranks)
        let here = arrows.first { $0.column == col && $0.rank == rank }
        return ZStack {
            RoundedRectangle(cornerRadius: 3)
                // RIFF MAP (2026-11-10): a written note wears the map colour of its column and rank; every other cell the same colour at 20 % over the empty cell (`riffMapGridCell`). Opaque fills now — they were white 85 % / 8 % over the panel, the same flat values by another route.
                .fill(on ? RiffMapPalette.colour(column: col + 1, rank: rank) : RiffMapPalette.faintColour(column: col + 1, rank: rank))
                // rule 5: "keeps its light selection border" — an ambient 1pt light border on every cell,
                // unconditionally.
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .frame(width: cellW, height: cellH)
        // The per-cell gesture is GONE — `riffGridView`'s own drag overlay owns tap AND drag for the whole matrix.
        // ACCESSIBILITY (ferry's own literal text: "Step 3, E♭, lane 1 here, next up"). The note name resolves
        // `riffLivePool` at this cell's own rank — omitted (bare "Step N") only when the pool doesn't currently reach
        // it. Routed through the shared `euclideousDisplayNoteName` dispatcher (2026-10-14 ferry §1: one name per note
        // everywhere, honouring the actual note source).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel({
            let noteName = (rank >= 1 && rank <= riffLivePool.count) ? euclideousDisplayNoteName(riffLivePool[rank - 1], source: noteSource, pool: riffLivePool, keyRoot: keyRoot, keyType: keyType) : nil
            guard let here else { return noteName.map { "Step \(col + 1), \($0)" } ?? "Step \(col + 1), rank \(rank)" }   // a cell no lane sits on used to be blank (an unlabelled element); now it says which cell it is
            let stepPart = noteName.map { "Step \(col + 1), \($0)" } ?? "Step \(col + 1)"
            // RIFF PANEL ferry §7.1: after its label, the arrow's lanes and headings — ", lane 1 heading right" / ", lanes 2 and 3: 2 heading left, 3 heading right" /
            // ", lane 1 heading right, on a rest". (This replaces the tag's "lane 1 here, next up".)
            return stepPart + euclideousArrowCellPhrase(members: here.members.map { EuclideousArrowMember(lane: $0.lane, heading: $0.heading) }, onRest: here.hollow)
        }())
        // The grid is edited by ONE drag overlay (touch only), so a VoiceOver user had no way to set a note at all. Activating a cell does what a tap on it does: set this column to this rank, or clear it if it is already there.
        .accessibilityValue(on ? "on" : "off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { riffSetRank(col: col, rank: rank, n: n, toggle: true) }
    }


    // MARK: - SEQUENCER PANEL (2026-10-14 ferry) — REPLACES the NOTE VIEW panel above (same size/position at
    // both call sites, the page body just swaps which function it calls). Two tabs:
    // LANES (which of the 4 lanes sounds each step) and RIFFS (which of the 4 riffs plays each step) — both
    // a small step-clock grid over its own ON/RATE/LEN controls. "The step clock always runs" (§4): the grid
    // and its live playhead highlight both read unconditionally from `lanesSeqStep`/`riffsSeqStep`,
    // independent of either sequencer's own ON state (ON only gates whether the engine actually MUTES/
    // SWITCHES — see Router.swift's own `lanesSeqMuted`/`playingRiffIdx`).
    //
    // PIXEL NOTE, flagged honestly (per this page's own standing disclosure convention): the ratified
    // ferry's own literal frame math did not survive verbatim into this implementation session — only a
    // distilled summary did, via the approved plan (an `x = 41.5+43c, y = 56+47r, w:40, h:44`-style absolute
    // formula, evidently anchored to one specific reference card width this session has no way to confirm).
    // Built instead with PROPORTIONAL cell sizing derived from the panel's own real available width/height —
    // the same "share the extra width across stretching items" convention this page's own other ferries
    // already fall back to when an exact pixel table isn't in hand — rather than reproducing an absolute
    // formula that could silently clip or float wrong at any width but the one it was written against.
    // DEVICE-OWED, as always for this page's pixel-level claims.
    // STUB (§10, open): "where do silence messages go" was explicitly left OPEN by the 2026-10-14 ferry —
    // raised back to the design channel 2026-10-14, do NOT implement without confirmation. The note-flow
    // panel this feature retired was the only surface that ever called `euclideousSilenceReason`
    // (Derivations.swift) — that pure function and its own tests are UNTOUCHED, just orphaned (zero UI call
    // sites now), ready to be wired into wherever §10 lands once it's answered. Not reused here as a guess.
    private func sequencerPanel(maxWidth: CGFloat, maxHeight: CGFloat, fxAvailable: Bool = false, portrait: Bool = false, showTabRow: Bool = true) -> some View {
        // FX TAB: offered in both orientations since the PAGE LAYOUT ferry (2026-10-19) — in portrait this panel sits BESIDE the riff panel at the same width, so each FX
        // column takes the riff grid's column width and the same offset from its own panel's leading edge (§10.3, by construction); `fxAvailable` stays a parameter.
        let tab: EuclideousSeqTab = ((sequencerTab == .ratch || sequencerTab == .velocity || sequencerTab == .cc) && !fxAvailable) || sequencerTab == .mix || sequencerTab == .fx ? .lanes : sequencerTab   // CARD BACKS §8: MIX is retired — a stray .mix shows LANES (RATCH / VELOCITY / CC, like FX, need the wide panel)
        let innerW = max(1, maxWidth - sp8 * 2)
        let innerH = max(1, maxHeight - sp8 * 2)
        let tabBody = euclideousSeqTabBodySize(panelWidth: maxWidth, panelHeight: maxHeight)   // LANES' and FX's area: one function, shared with the page's floor list
        let tabRowH = EuclideousMixMetrics.tabRowH
        // LANES' own bottom bar (OFF/RATE/LEN) was PANEL CHROME drawn under every tab; it now belongs to the LANES tab alone (MIX ferry §2.2),
        // so MIX gets the whole grid area. LANES keeps its exact geometry: tab row, sp4, grid, sp4, controls row.
        // Controls row was ~33pt against the ferry's own 44 (2026-10-14 fixes-after-build ferry §1) — the
        // ratio to the reference panel (307 total) is roughly 44/307 ≈ 0.143; applied proportionally here
        // rather than a literal 44, same convention as every other size on this page.
        let controlsRowH: CGFloat = max(1, innerH * 44 / 307)
        let gridH = max(1, innerH - tabRowH - controlsRowH - sp4 * 2)
        let mixH = max(1, innerH - tabRowH - sp8)
        return VStack(spacing: tab == .mix ? sp8 : sp4) {
            if showTabRow { sequencerTabRow(width: innerW, height: tabRowH, fxAvailable: fxAvailable, selected: tab) }   // COMPACT §3.2: omitted (the one 6-tab row drives selection)
            switch tab {
            case .mix:
                mixGrid(width: innerW, height: mixH)
            case .lanes:
                lanesTab(width: tabBody.width, height: tabBody.height)   // LANES GRID (2026-10-18): replaces the old step grid + ON/RATE/LEN row
            case .fx:
                // POLY RIFF: the FX rows act on the MONO riff's eight columns; in POLY they do nothing (the cells are kept for MONO), so the tab is dimmed, inert and hidden from VoiceOver
                fxTab(width: tabBody.width, height: tabBody.height)
                    .opacity(riffPoly ? 0.3 : 1).allowsHitTesting(!riffPoly).accessibilityHidden(riffPoly)
            case .ratch:   // RATCH tab ferry (2026-10-28): a per-output Euclid ratchet — four cards A–D
                ratchTab(width: tabBody.width, height: tabBody.height, portrait: portrait)
            case .velocity:   // VELOCITY tab (2026-11-03): a per-output velocity accent — four cards A–D
                velocityTab(width: tabBody.width, height: tabBody.height, portrait: portrait)
            case .cc:   // CC tab (Nov 2026): a per-output CC emitter — four collapsed rows, tap to expand
                ccTab(width: tabBody.width, height: tabBody.height, portrait: portrait)
            case .riffs:   // hidden (unreachable from the tab row) — kept so its code stays compiled
                VStack(spacing: sp4) {
                    sequencerRiffsGrid(width: innerW, height: gridH).frame(width: innerW, height: gridH)
                    sequencerControlsRow(width: innerW, height: controlsRowH)
                }
            }
        }
        .padding(sp8)
        .frame(width: maxWidth, height: maxHeight)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card)))   // STYLE PASS 1 §2.1 (was white@3.5%)
        .onChange(of: tab) { t in if t != .cc { ccExpanded = nil } }   // leaving the CC tab closes an emitter's page: coming back shows the four rows
    }
    /// Tab row — TABS ONLY (MIX ferry 2026-10-18 §1): MIX, then LANES (RIFFS stays hidden), equal widths across the content width sp4 apart
    /// (198.5 each at the reference panel). Each tab is 20 tall: a 12pt heavy label centred in the top 16, a 2pt bar along the bottom edge
    /// (#FFFFFF selected, #2A2D34 not), label #F2F4F7 selected / #AAB0BA not. LANES keeps its on/off dot (filled when its sequencer is ON,
    /// hollow when OFF); MIX has none. The old trailing readout is GONE — "STEP n OF LEN" (the LANES grid's lit column and bold step number
    /// already show the step) and, sharing its slot, the RESET-hold hint "TAP = RESTART" (RESET's gesture and restart marks are unchanged).
    private func sequencerTabRow(width: CGFloat, height: CGFloat, fxAvailable: Bool, selected: EuclideousSeqTab) -> some View {
        let tabs = EuclideousSeqTab.visible(fxAvailable: fxAvailable)
        let tabWidths = euclideousSeqTabWidths(tabs: tabs, contentWidth: width)   // RATCH tab ferry (2026-10-28): RATCH is a fixed 80 wide; LANES and FX share the rest
        // PER-LAYER ROUTING ferry §6.2: routing moved off MIX onto the RIFF/NOTES tabs, so a pulse/trace no longer
        // rings the sequencer-panel MIX tab chip (the ring now goes to a lane's own RIFF/NOTES circle or tab cell).
        return HStack(spacing: sp4) {
            ForEach(Array(tabs.enumerated()), id: \.element.rawValue) { idx, tab in
                let sel = selected == tab
                let tabW = idx < tabWidths.count ? tabWidths[idx] : 0
                // CONSISTENCY PASS 1 (2026-11-18, reconstructed — no spec; metrics flagged): "one tab look on all three strips".
                // The bottom-right panel's tabs become the shared tab strip's PILL (a selected #DFE3EA fill, radius 6, the label
                // in #0D0F14 / unselected #B4BAC4) instead of the old 2 pt underline — which also fixes the STYLE PASS 1
                // regression where the selected label went dark (#0D0F14) with no light fill under it. GUESSED (device-owed):
                // the pill height (the shared strip's 22-in-28 proportion → row height − 6, radius `EuclideousLaneStripMetrics.segmentRadius`),
                // and that there is no surrounding control-tone CONTAINER as the shared strip has (the panel card is the ground).
                ZStack {
                    if sel { RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.segmentRadius).fill(Color(hex: FourfoldStyle.selectedFill)).frame(width: tabW, height: max(1, height - 6)) }
                    Text(tab.label).font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundColor(Color(hex: FourfoldSelect.switchInk(sel))).lineLimit(1)
                }
                .frame(width: tabW, height: height)
                .contentShape(Rectangle())
                .onTapGesture {
                    sequencerTab = tab
                    resetPopupLane = nil   // §6: "switching tabs closes it"
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tab == .ratch ? emitterRatchetTabAccessibilityLabel() : (tab == .velocity ? emitterVelocityTabAccessibilityLabel() : (tab == .cc ? "C C emitters" : tab.label.capitalized)))   // §8.1 (RATCH): "Ratchet"; VELOCITY: "Velocity"; CC: spoken "C C"
                .accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)   // SwiftUI has no tab trait; button + selected, like the lane tabs
            }
        }
        .frame(width: width, height: height)
    }
    // MARK: - THE LANES TAB (LANES GRID ferry, 2026-10-18)
    /// MUTE | RESTART, four lane blocks of 16 cells, a roll behind them and a playhead per lane — all painted by `EuclideousLanesPanel`
    /// (LanesPanelPainter.swift) from the pure layer in Derivations.swift. This page supplies the data (each lane's grid resolved exactly as the
    /// engine resolves it, the cached roll feed) and the edits (one undo step per stroke or rate-box tap). A `TimelineView` at 4 Hz only
    /// re-evaluates the window the roll covers; the playheads animate in their own layer.
    private func lanesTab(width: CGFloat, height: CGFloat) -> some View {
        let layout = euclideousMuteRowsLayout(width: width, height: height)
        return TimelineView(.periodic(from: .now, by: 0.25)) { tl in
            let beat = lanesMusicalBeat(real: walkTagBeat(at: tl.date))
            EuclideousStackBreak { AnyView(
                EuclideousMutePanel(layout: layout, rows: muteRows(beat: beat), accents: laneAccents,   // notes wear the SENDING lane's colour; the rows/tokens are neutral
                                    playing: clock.playing, beatAt: { lanesMusicalBeat(real: walkTagBeat(at: $0)) },
                                    onCycleUnit: { o in onEditOutputMute(true) { $0[o] = $0[o].cyclingUnit() } },
                                    cellValue: { o, cell in outputMutes[o].sounds(cell) },
                                    onApply: { o, cell, value, first in onEditOutputMute(first) { $0[o] = $0[o].settingCell(cell, sounds: value) } },
                                    onToggle: { o, cell in let now = outputMutes[o].sounds(cell); onEditOutputMute(true) { $0[o] = $0[o].settingCell(cell, sounds: !now) } })
            ) }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }
    /// MUTE TAB ferry (2026-11-02; Paul: the 16 cells DIVIDE a 1…8-PASS window): each block is an OUTPUT A–D. Its 16 cells (`outputMutes[o]`) span `passes` of the OUTPUT's HOME lane's pass (output o ↔ lane o), so each cell lasts
    /// `passes × homePass / 16`; its roll is the REAL MIDI that left on the output in that window — the union, across the 8 parts, of the emitted notes (`rollLive`) whose `outs` includes this output — so it reflects the mute, routing, ratchets and hocket, never a prediction.
    private func lanesPanelLanes(beat: Double) -> [EuclideousLanesPanelLane] {
        let mutes = outputMutes
        let model = rollLive.model
        return (0..<4).map { output in
            let v = euclideousLaneGridView(lines: lines, lane: output, legacy: lanesSeq, defaultRateBeats: 0.25, beatsPerBar: clock.beatsPerBar)
            let homePass = Double(v.cycleLen) * v.sub          // output o's HOME lane's pass (output o ↔ lane o)
            let passes = Int(mutes[output].passes)
            let unit = Double(max(1, passes)) * homePass / 16  // the 16 cells divide a `passes`-long window
            let win = euclideousLanesWindow(beat: beat, unitBeats: unit)
            let windowEnd = win.start + win.length
            let prevStart = win.start - win.length   // MUTE ZOOM (2026-11-03): the previous equal-size window, ghosted dim behind (onion-skin); at 8 passes this looks back the previous 8 passes
            var roll: [NoteRollNote] = []
            var rollPrev: [NoteRollNote] = []
            let bit = UInt8(1) << UInt8(output)
            for part in 0..<8 {
                for n in model.notes(part: part, from: win.start, to: windowEnd, now: beat) where n.outs & bit != 0 { roll.append(n) }
                for n in model.notes(part: part, from: prevStart, to: win.start, now: beat) where n.outs & bit != 0 { rollPrev.append(n) }
            }
            return EuclideousLanesPanelLane(cells16: mutes[output].cells16, passes: passes, unitBeats: unit, windowStart: win.start, roll: roll, rollPrev: rollPrev)
        }
    }
    /// A MUTE cell's current value ("lane" index = output index). The stroke paints the OPPOSITE of this.
    private func lanesCellValue(_ hit: EuclideousLanesHit) -> Bool { outputMutes[hit.lane].sounds(hit.cell) }
    /// One cell edit on output `hit.lane`. `first` opens the stroke's single undo step; the rest of the stroke writes into it.
    private func lanesApply(_ hit: EuclideousLanesHit, _ value: Bool, first: Bool) {
        onEditOutputMute(first) { $0[hit.lane] = $0[hit.lane].settingCell(hit.cell, sounds: value) }
    }
    /// The ◀ / ▶ rail: one bounded step (1…8) of an output's cell size in PASSES — one undo step. RETIRED (the ◀/▶ rail is gone, EMITTER ROLL ferry 2026-11-09); kept for the unmounted old panel.
    private func lanesStepPass(_ output: Int, up: Bool) {
        onEditOutputMute(true) { $0[output] = $0[output].steppingPasses(up: up) }
    }

    // ── MUTE TAB EMITTER ROLL ferry (2026-11-09): per-emitter rows + a clean roll ──────────────────────────────────
    /// §3 — one `EuclideousMuteRow` per output: PLAYED notes from the real send-log split per output (at their REAL pitch, in the
    /// sending lane's colour) + UPCOMING timing ghosts, the row's pitch axis, and the token flare (the lane sounding through it now).
    private func muteRows(beat: Double) -> [EuclideousMuteRow] {
        let mutes = outputMutes
        let model = rollLive.model
        let ranks = effectiveGridRanks
        // §3.2 — the per-lane upcoming prediction depends only on the window, which depends only on the cell UNIT; outputs that share a unit share the
        // prediction, so resolve it ONCE per distinct unit (≤ 4, usually 1) rather than once per output. `euclideousGhostsForOutput` then splits it + dedups.
        var plansByUnit: [UInt8: [EuclideousLaneGhostPlan]] = [:]
        for u in Set((0..<4).map { mutes[$0].muteUnit }) {
            let ub = euclideousMuteUnitBeats(u, beatsPerBar: clock.beatsPerBar)
            let win = euclideousLanesWindow(beat: beat, unitBeats: ub)
            plansByUnit[u] = laneGhostPlans(windowStart: win.start, windowEnd: win.start + win.length, playhead: beat, ranks: ranks)
        }
        return (0..<4).map { o in
            let unit = euclideousMuteUnitBeats(mutes[o].muteUnit, beatsPerBar: clock.beatsPerBar)
            let win = euclideousLanesWindow(beat: beat, unitBeats: unit)
            let windowEnd = win.start + win.length
            var ghosts: [EmitterGhostHit] = []
            for p in plansByUnit[mutes[o].muteUnit] ?? [] { ghosts.append(contentsOf: euclideousGhostsForOutput(p, output: o)) }
            let notes = euclideousEmitterRoll(output: o, windowStart: win.start, windowEnd: windowEnd, playhead: beat,
                                              model: model, cells16: mutes[o].cells16, unitBeats: unit, ghosts: ghosts)
            let range = euclideousEmitterRollRange(notes)
            var anyRouted = false
            for lane in 0..<min(4, lines.count) where (lines[lane].riffOutMaskResolved(lane: lane) | lines[lane].notesOutMaskResolved(lane: lane)) & (1 << UInt8(o)) != 0 { anyRouted = true }
            // §4.8 — the token flares in the colour of the lane whose note is sounding through the output right NOW (the latest-onset one).
            var flareLane = -1, flareAt = -Double.infinity
            for n in notes where !n.ghost && n.onset <= beat && n.onset + n.length > beat && n.onset > flareAt { flareAt = n.onset; flareLane = n.lane }
            return EuclideousMuteRow(cells16: mutes[o].cells16, muteUnit: mutes[o].muteUnit, unitBeats: unit,
                                     windowStart: win.start, window: win.length, notes: notes, lo: range.lo, hi: range.hi,
                                     anyRouted: anyRouted, flareLane: flareLane, flareActivity: flareLane >= 0 ? 1 : 0)
        }
    }
    /// §3.2 — every lane's OUTPUT-INDEPENDENT upcoming prediction for one window: the riff's struck pitches (one for MONO, several for POLY), the notes layer's
    /// picked pitches, each length, and the riff pitch held across a tied rest. Resolved ONCE per window here; `muteRows` reuses it for every output that shares the
    /// window and `euclideousGhostsForOutput` splits it + applies the engine's riff/notes dedup. The RIFF pitch uses `h.rank` DIRECTLY — the walk mirror already
    /// applied INVERT/TRANS, so re-applying them double-counts — through `riffResolve` at the riff OCT over the lane's live pool. The NOTES pitches are
    /// `euclideousNotesHitPitches` (the engine's own closed form, fuzz-proven); their length scales from the riff gate to `notesGateResolved`. SHADOW / ECHO lanes
    /// (layer paused) and AVOID time-holes are not predicted (device-owed); an empty pool keeps the §3.3 middle line.
    private func laneGhostPlans(windowStart: Double, windowEnd: Double, playhead: Double, ranks: [Int]) -> [EuclideousLaneGhostPlan] {
        guard windowEnd > playhead else { return [] }
        let from = max(windowStart, playhead)
        let poly = polySnap
        var plans: [EuclideousLaneGhostPlan] = []
        for lane in 0..<min(4, lines.count) {
            let l = lines[lane]
            // MUTE ROLL TRUTHFULNESS (Paul 2026-11-21): the roll must only predict what will actually EMIT. A STOPPED lane
            // (`enabled` off — as every factory preset ships lane 4) emits nothing, so it predicts nothing; likewise a riff /
            // notes part is predicted only when ITS switch AND the header master are on — exactly the engine's own gates.
            guard l.enabledResolved else { continue }
            let riffOuts = l.riffOutMaskResolved(lane: lane) & 0x0F
            let notesOuts = l.notesOutMaskResolved(lane: lane) & 0x0F
            guard (riffOuts | notesOuts) != 0, let cfg = riffWalkConfig(lane) else { continue }
            let pool = lane < lanePools.count ? lanePools[lane].notes.sorted().map { Int($0) } : []   // the lane's live pool (root / key / canon already folded in)
            let riffOct = l.riffOctaveResolved
            let riffLive = l.riffOnResolved && riffMaster   // the riff part emits only when its switch AND the header PLAY RIFF master are on
            let notesOct = max(-2, min(2, l.octaveResolved))
            let notesLive = euclideousNotesLayerIsOn(l) && stackMaster && l.listenPitchResolved != .shadow && l.listenPitchResolved != .echo   // the notes layer emits only when lit + the PLAY STACK master; a SHADOW / ECHO lane's notes layer is paused
            let tie = poly == nil && l.riffOnRestResolved == .tie   // only MONO TIE carries the riff pitch across a rest (POLY uses length, ON REST is SKIP)
            let gateRatio = cfg.gate > 0.001 ? l.notesGateResolved / cfg.gate : 1   // the notes length scales from the riff gate the roll mirror used to the notes gate
            let hits = euclideousLaneRollHits(cfg: cfg, windowStart: from, windowBeats: windowEnd - from, minGateBeats: 0.01, poly: poly,
                                              borrowedColumn: riffSourceColumn0(lane),   // RIFF SOURCE §9: a reader's roll predicts the column it BORROWS, so the pitch it will EMIT is right
                                              rankAt: { col, _ in col >= 0 && col < ranks.count ? ranks[col] : 0 })
            var ghostHits: [EuclideousGhostHit] = []
            var held: UInt8? = nil   // the riff pitch currently held across tied rests, tracked forward (nil at the window edge — the one boundary we cannot see)
            var i = 0
            while i < hits.count {   // POLY yields one roll hit per struck note at a beat; group them so the notes layer is predicted ONCE per onset
                let onset = hits[i].beat
                var j = i, riffPitches: [UInt8] = [], riffLens: [Double] = []
                var blind = false, blindLen = 0.0, hasRank = false, repLen = 0.0
                while j < hits.count && abs(hits[j].beat - onset) < 1e-9 {
                    let h = hits[j]
                    if repLen == 0 { repLen = h.gateBeats }
                    if h.rank >= 1 {
                        hasRank = true   // rest-detection follows the WRITTEN riff column (riff on or off), so the notes layer's WHEN is unaffected
                        if riffLive {    // …but a riff PITCH is predicted only when the riff part will emit
                            if pool.isEmpty { blind = true; blindLen = h.gateBeats }   // the riff strikes but there is no pool ⇒ a middle-line ghost
                            else if let n = riffResolve(rank: h.rank, oct: riffOct, n: pool.count, wrap: .fold, asc: { pool[$0] }), (0...127).contains(n) {
                                riffPitches.append(UInt8(n)); riffLens.append(h.gateBeats)
                            }
                        }
                    }
                    j += 1
                }
                let isRest = !hasRank
                let groupHeld: UInt8? = (tie && isRest) ? held : nil   // the engine dedups the notes against the held riff pitch only on a TIED rest (`heldByRiff`)
                var notesPitches: [UInt8] = []
                if notesLive, !pool.isEmpty {
                    let tick = Int64((onset / cfg.sub + 1e-6).rounded(.down))
                    for p in euclideousNotesHitPitches(line: l, pool: pool, cfg: cfg, tick: tick, lane: lane, oct: notesOct, isRestHit: isRest, ranks: ranks, poly: poly) {
                        notesPitches.append(UInt8(p))
                    }
                }
                ghostHits.append(EuclideousGhostHit(onset: onset, riffPitches: riffPitches, riffLens: riffLens, riffBlind: blind, riffBlindLen: blindLen,
                                                    heldRiffPitch: groupHeld, notesPitches: notesPitches, notesLen: repLen * gateRatio))
                if tie && !isRest { held = riffPitches.first } else if !tie { held = nil }   // a struck note is the new held pitch; a tied rest keeps it; SKIP/REPEAT/POLY hold nothing
                i = j
            }
            plans.append(EuclideousLaneGhostPlan(lane: lane, riffOuts: riffOuts, notesOuts: notesOuts, hits: ghostHits))
        }
        return plans
    }

    // MARK: - THE FX TAB (FX ferry, 2026-10-18)
    /// Six fixed rows (RATCH, GATE, TIE, VEL, NOTE, CC) × the riff's eight columns, painted by `EuclideousFXPanel` (FXPanelPainter.swift) from the pure layer in
    /// Derivations.swift. The columns are the riff grid's own (`euclideousRiffCellW`). This page supplies the data (the document's FX, the written ranks named exactly
    /// as the riff grid's label column names them, the NOTE preview, the flash from the engine's hit events) and the edits — each tap / double-tap pair / stroke /
    /// value drag / lane toggle / stepper tap or drag is ONE undo step (`fxEdit`).
    /// THE RATCH TAB (ferry 2026-10-28; redesign 2026-11-03 — brighter step-count strip, stacked six cells with RESTART): four cards A–D, each an on/off toggle, a 16-slot strip of that output's Euclid pattern and six drag cells. All numbers come from `emitterRatchetLayout` (EmitterRatchetUI.swift); the painter
    /// (RatchPanelPainter.swift) only paints them. Every edit is one document write + one republish through `onEditEmitterRatchet`.
    private func ratchTab(width: CGFloat, height: CGFloat, portrait: Bool) -> some View {
        let feed = pulseFeed
        #if DEBUG
        let counts: String? = fxCounts == .steps ? "steps" : "hits"   // §8.3: a dev build says what the count is; a release build always counts hits and says nothing
        #else
        let counts: String? = nil
        #endif
        let strikesFeed: () -> [[EuclideousPulseStrike]] = { (0..<4).map { feed.strikes(lane: $0) } }
        return EuclideousStackBreak {
            AnyView(
                ZStack {
                    if let x = ratchExpanded {
                        // RATCH EXPAND §5: one emitter fills the panel — the A–D column switches which, the config button (and the strip's own) collapses back
                        EmitterRatchetExpandedView(output: x, bodySize: CGSize(width: width, height: height), portrait: portrait,
                                                   ratchets: emitterRatchets, accents: laneAccents, outputMuted: (0..<4).map { outputMutes[$0].hasMute }, counts: counts, playing: pulseLive, pulseScale: euclideousPulseScale(level: pulseLevel),
                                                   strikes: strikesFeed, live: emitterLive, onEdit: onEditEmitterRatchet, onDragEnd: onEmitterRatchetDragEnd,
                                                   onSwitch: { ratchExpanded = $0 }, onCollapse: { withAnimation(.easeInOut(duration: 0.15)) { ratchExpanded = nil } })
                            .transition(.opacity)
                    } else {
                        let layout = emitterRatchetLayout(bodySize: CGSize(width: width, height: height), portrait: portrait, cellCount: emitterRatchetCollapsedFields.count, config: true, stripHeight: 26, chipGroupW: 126)   // RATCH v2 §5.3/§5.4
                        EuclideousRatchetPanel(layout: layout, ratchets: emitterRatchets, accents: laneAccents, outputMuted: (0..<4).map { outputMutes[$0].hasMute }, counts: counts, playing: pulseLive, pulseScale: euclideousPulseScale(level: pulseLevel),
                                               strikes: strikesFeed, live: emitterLive, onEdit: onEditEmitterRatchet, onDragEnd: onEmitterRatchetDragEnd,
                                               expandedOutput: nil, onConfig: { out in withAnimation(.easeInOut(duration: 0.15)) { ratchExpanded = out } })
                            .transition(.opacity)
                    }
                }
                .frame(width: width, height: height, alignment: .topLeading))
        }
    }
    /// THE VELOCITY TAB (2026-11-03): four cards A–D, each a toggle, a 16-slot strip of that output's Euclid pattern and five stacked cells (STEPS · HITS · OFFSET · HIT VEL · MISS VEL). Shares the RATCH layout (cellCount 5);
    /// the painter (VelocityPanelPainter.swift) paints the pure functions. Every edit is one document write + one republish through `onEditEmitterVelocity`.
    private func velocityTab(width: CGFloat, height: CGFloat, portrait: Bool) -> some View {
        let layout = emitterRatchetLayout(bodySize: CGSize(width: width, height: height), portrait: portrait, cellCount: EmitterVelocityField.allCases.count)
        return EuclideousStackBreak {
            AnyView(EuclideousVelocityPanel(layout: layout, velocities: emitterVelocities, accents: laneAccents, live: emitterVelLive, onEdit: onEditEmitterVelocity, onDragEnd: onEmitterVelocityDragEnd)
                .frame(width: width, height: height, alignment: .topLeading))
        }
    }
    /// THE CC TAB (Nov 2026): four collapsed emitter rows A–D; touching a row opens that emitter's full page (header · trace · VALUE/TRAVEL · five bar sliders). One document write + one republish per edit through `onEditEmitterCC`. Each
    /// row's TRACE is one bar of what the emitter sends — the curve the engine's STEP / GLIDE / FALL segments make from the merged hits of every lane routed to it — with a playhead while the transport runs.
    /// The hits lane `idx` makes in one bar (`barBeats`), each with the riff grid's WRITTEN rank at the riff playhead (0 = a column with no note): the lap's hits in time order (`euclideousLapHitSteps`, the same list the strip draws), the riff
    /// columns they read this pass (`euclideousFooterPass` — computed whatever PLAY RIFF is, because the CC reads the rank either way), repeated lap after lap across the bar. A projection from the current pass: a later lap repeats it.
    private func ccLaneHits(_ idx: Int, barBeats: Double) -> [EmitterCCTraceHit] {
        guard idx < lines.count, idx < phaseLines.count else { return [] }
        let line = lines[idx]
        let follow = euclideousEffectivePattern(lane: idx, lines: phaseLines).flatMap { $0.followsPartner ? $0 : nil }
        let steps = follow?.n ?? max(2, min(16, line.steps))
        let walkCfg = riffWalkConfig(idx)
        let timed = walkCfg.flatMap { $0.timing.isNone ? nil : $0 }
        let dispDir = euclideousLaneDisplayDirection(lane: idx, lines: phaseLines)
        let hitSteps = timed.map { euclideousLapHitSteps(layoutCells: $0.buf, n: steps, dir: dispDir) }
            ?? follow.map { euclideousLapHitSteps(buf: Array($0.buf.prefix($0.n)), dir: dispDir) }
            ?? euclideousLapHitSteps(pulses: line.pulses, steps: steps, rotate: line.rotate, tilt: line.tiltResolved, patternMiss: line.patternMissResolved, customHits: line.customHitsResolved(steps), dir: dispDir)
        guard !hitSteps.isEmpty else { return [] }
        let ws = idx < riffWalkState.count ? riffWalkState[idx] : Int64(0)
        let ccBeat = lanesMusicalBeat(real: walkTagBeat(at: Date()))
        let pass = euclideousFooterPass(line: line, cfg: walkCfg, hitSteps: hitSteps, lapSteps: steps, liveOrd: ws, nowBeat: ccBeat, dir: dispDir, rate: euclideousDisplayRateMap(idx, cfg: walkCfg, beat: ccBeat))
        let ranks = effectiveGridRanks
        let sub = max(0.03125, follow?.rateBeats ?? euclideousStripDivisionRate(lane: idx, lines: lines).beats)
        let lapBeats = Double(euclidCycleLen(dispDir, n: steps)) * sub
        guard lapBeats > 0 else { return [] }
        var out: [EmitterCCTraceHit] = []
        var lap = 0.0, lapIndex: Int64 = 0
        while lap < barBeats - 1e-9 {
            for (k, hs) in hitSteps.enumerated() {
                let b = lap + Double(hs.tick) * sub
                guard b < barBeats - 1e-9 else { continue }
                let col = k < pass.prediction.count ? pass.prediction[k] : -1
                let ord = (k < pass.ordinals.count ? pass.ordinals[k] : Int64(k)) &+ lapIndex &* Int64(hitSteps.count)   // PING-PONG's parity: the riff ordinal, advancing by the lap's hit count each lap
                out.append(EmitterCCTraceHit(beat: b, rank: col >= 0 && col < ranks.count ? max(0, min(8, ranks[col])) : 0, lane: idx, ordinal: ord, passHits: hitSteps.count))
            }
            lap += lapBeats; lapIndex += 1
        }
        return out
    }
    /// Every lane routed to output `output` (either of its parts' masks holds the bit — the engine's own routing predicate) merged into one time-ordered list of the emitter's hits in a bar.
    private func ccTraceHits(output: Int, laneHits: [[EmitterCCTraceHit]]) -> [EmitterCCTraceHit] {
        var all: [EmitterCCTraceHit] = []
        var routed = 0
        for i in 0..<min(4, lines.count, laneHits.count) {
            let mask = lines[i].riffOutMaskResolved(lane: i) | lines[i].notesOutMaskResolved(lane: i)
            guard mask & (UInt8(1) << UInt8(output)) != 0 else { continue }
            if lines[i].enabledResolved { routed += 1 }   // "routed" = routed here and not stopped (the lane's LANES-mute cells are not looked at, as everywhere in this picture)
            all += laneHits[i].map { var h = $0; h.barHits = laneHits[i].count; return h }
        }
        return emitterCCMergeHits(all, routed: routed)   // the lanes routed here hit as ONE stream: a step several of them hit is one event
    }
    /// CC SLOTS: each lane's output routing (its riff|notes parts' outputs) — the one fact the driver (§2.1) reads.
    private var ccLaneRoutesUI: SIMD4<UInt8> {
        var r = SIMD4<UInt8>(repeating: 0)
        for i in 0..<min(4, lines.count) { r[i] = (lines[i].riffOutMaskResolved(lane: i) | lines[i].notesOutMaskResolved(lane: i)) & 0x0F }
        return r
    }
    private func ccTab(width: CGFloat, height: CGFloat, portrait: Bool) -> some View {
        let barBeats = max(1, clock.beatsPerBar)
        let laneHits: [[EmitterCCTraceHit]] = (0..<4).map { ccLaneHits($0, barBeats: barBeats) }
        let routes = ccLaneRoutesUI
        // CC SLOTS §2.1: each of the 16 slots (output×4 + slot) resolves its DRIVER lane (0-based); its trace is the driver lane's hits.
        let sp = EmitterCCSet.slotsPerEmitter
        let drivers: [Int] = (0..<EmitterCCSet.count).map { k in euclideousCCDriver(emitter: k / sp, slot: k % sp, driverLane: emitterCCs[k].driverLane, laneRoutes: routes) - 1 }
        let span = emitterCCRiffSpan(ranks: effectiveGridRanks, count: riffPoly ? EuclideousPolyMetrics.columns : 8)
        // CC SLOTS: the trace is a STATIC preview of the slot's shape over one bar (the driver lane's hits are a closed form, not live) — so it shows whether the slot is on or off and whether or not the transport is playing. The row/page draw an off slot's preview dimmed.
        let traces: [EmitterCCTrace] = (0..<EmitterCCSet.count).map { k in
            let d = max(0, min(3, drivers[k]))
            return emitterCCTrace(cfg: EmitterCCCfg(emitterCCs[k]), hits: laneHits[d], barBeats: barBeats, span: span)
        }
        let laneCols = laneAccents.map { lane100($0) }
        // the bar position (0…1) of the playhead at `date`, nil while the transport is stopped (a live indicator only while running)
        let playhead: (Date) -> Double? = { date in
            guard clock.playing else { return nil }
            let r = lanesMusicalBeat(real: walkTagBeat(at: date)).truncatingRemainder(dividingBy: barBeats)
            return (r < 0 ? r + barBeats : r) / barBeats
        }
        return EuclideousStackBreak {
            AnyView(
                ZStack {
                    if let k = ccExpanded {
                        EuclideousCCExpandedView(slot: k, bodySize: CGSize(width: width, height: height), ccs: emitterCCs, trace: traces[k], driverLane: drivers[k], laneColours: laneCols,
                                                 laneLines: (0..<4).map { $0 < lines.count ? lines[$0] : EuclidLine() }, laneBeat: { lanesMusicalBeat(real: walkTagBeat(at: $0)) }, playhead: playhead, playing: pulseLive,
                                                 outputMuted: outputMutes[(k / EmitterCCSet.slotsPerEmitter) % 4].cells16 == 0,
                                                 onEdit: onEditEmitterCC, onCollapse: { withAnimation(.easeInOut(duration: 0.15)) { ccExpanded = nil } })
                            .transition(.opacity)
                    } else {
                        EuclideousCCRowsPanel(bodySize: CGSize(width: width, height: height), ccs: emitterCCs, traces: traces, drivers: drivers, laneColours: laneCols, outputFullyMuted: (0..<4).map { outputMutes[$0].cells16 == 0 }, playhead: playhead, playing: pulseLive,
                                              onExpand: { k in withAnimation(.easeInOut(duration: 0.15)) { ccExpanded = k } },
                                              onToggle: { k in onEditEmitterCC(true) { $0[k].on.toggle() } })   // CC tab (Paul 2026-11-15): tap toggles on/off, long press opens the edit
                            .transition(.opacity)
                    }
                }
                .frame(width: width, height: height, alignment: .topLeading))
        }
    }
    private func fxTab(width: CGFloat, height: CGFloat) -> some View {
        let layout = euclideousFXLayout(width: width, height: height)
        let ranks = effectiveGridRanks
        let pool = riffLivePool.map { Int($0) }
        func name(_ n: Int) -> String {
            euclideousDisplayNoteName(UInt8(max(0, min(127, n))), source: noteSource, pool: riffLivePool, keyRoot: keyRoot, keyType: keyType)
        }
        let headers = (0..<8).map { c -> EuclideousFXHeaderLabel in
            let h = euclideousFXHeaderLabel(rank: c < ranks.count ? ranks[c] : 0, pool: pool, name: name)
            return EuclideousFXHeaderLabel(text: h.text, rest: h.rest)
        }
        let ext = euclideousGlobalPoolExtended(sortedRaw: pool)
        let noteNames: [String?] = (0..<8).map { c in
            let r = c < ranks.count ? ranks[c] : 0
            guard r >= 1 else { return nil }
            guard !ext.isEmpty, r <= ext.count else { return "rank \(r)" }
            return euclideousAccessibleDisplayNoteName(UInt8(max(0, min(127, ext[r - 1]))), source: noteSource, pool: riffLivePool, keyRoot: keyRoot, keyType: keyType)
        }
        let previewCol = euclideousFXPreviewColumn(touched: fxNotePreviewCol, fx: fx, ranks: ranks)
        return EuclideousFXPanel(layout: layout, fx: fx, selectedRow: fxSelectedRow, headers: headers, noteNames: noteNames, accents: laneAccents,
                                 silenced: (0..<4).map { soloSilenced($0) },   // LANE SOLO §6.5: the lane dots on each rail and the strip's lane buttons
                                 idleReasons: (0..<4).map { $0 < lines.count ? euclideousFXLaneIdleReason(lines[$0]) : nil },   // REVIEW FIX 2026-10-23: lanes no FX row can act on (riff off / SHADOW) dim too
                                 previewText: euclideousFXNotePreviewText(fx: fx, touched: fxNotePreviewCol, ranks: ranks, pool: pool, name: name),
                                 previewColumn: previewCol, brushes: fxBrushes, playing: pulseLive,   // PULSE §8.1: the flash keeps animating for the 1.5 s after a stop
                                 flashAt: { date in
                                     let now = date.timeIntervalSinceReferenceDate
                                     return euclideousFXFlashCells(fx: fx, lines: lines, strikes: (0..<4).map { pulseFeed.latestHappened(lane: $0, now: now, riff: true) }, ranks: ranks,
                                                                   now: now, scale: euclideousPulseScale(level: pulseLevel))
                                 },
                                 onSelectRow: { fxSelectedRow = $0 },
                                 onTouchBegan: { row, col in
                                     fxSelectedRow = row; fxStepOpen = false; fxTouchDownTime = Date().timeIntervalSinceReferenceDate
                                     if row == 4 { fxNotePreviewCol = col }
                                 },
                                 onEvent: { fxHandle($0) },
                                 onTouchEnded: { fxStepOpen = false },
                                 onToggleLane: { lane in
                                     let row = fxSelectedRow
                                     fxEdit(newStep: true) { euclideousFXToggleLane(&$0, row: row, lane: lane) }
                                 },
                                 onStepper: { kind, value, newStep in fxEdit(newStep: newStep) { euclideousFXSetStepper(&$0, kind, value: value) } },
                                 onAdjust: { row, col, up in
                                     if let v = euclideousFXAdjust(row: row, current: fx.cell(row: row, column: col), brush: fxBrushes[row], up: up) {
                                         fxEdit(newStep: true) { euclideousFXSetCell(&$0, row: row, col: col, value: v) }
                                         if row == 4 { fxNotePreviewCol = col }
                                     }
                                 },
                                 onToggleCell: { row, col in
                                     fxEdit(newStep: true) { euclideousFXTapCell(&$0, row: row, col: col, brush: fxBrushes[row]) }
                                     if row == 4 { fxNotePreviewCol = col }
                                 })
            .frame(width: width, height: height, alignment: .topLeading)
    }
    /// Apply an FX edit — only when it changes something (so a stroke across already-set cells records no empty undo step). `newStep` asks for a fresh undo
    /// checkpoint; the page still decides, so a touch never opens a second one.
    @discardableResult private func fxEdit(newStep: Bool, _ mutate: @escaping (inout EuclideousFX) -> Void) -> Bool {
        var probe = fx
        mutate(&probe)
        guard probe != fx else { return false }
        onEditFX(newStep, mutate)
        return true
    }
    /// One touch event. Taps apply at once (§12.2); the second tap of a double-tap (§12.3) writes the row's default into the FIRST tap's undo step; paint and
    /// value drags share one step per touch (`fxStepOpen`).
    private func fxHandle(_ e: EuclideousFXTouchEvent) {
        let now = Date().timeIntervalSinceReferenceDate
        switch e {
        case .tap(let row, let col):
            if euclideousFXIsDoubleTap(previous: fxLastTap, row: row, col: col, time: fxTouchDownTime) {
                let def = EuclideousFXRow(rawValue: row)?.defaultValue ?? 1
                fxLastTap = nil
                fxEdit(newStep: false) { euclideousFXSetCell(&$0, row: row, col: col, value: def) }
            } else {
                let brush = fxBrushes[row]
                fxLastTap = (row, col, now)
                fxEdit(newStep: true) { euclideousFXTapCell(&$0, row: row, col: col, brush: brush) }
            }
        case .paint(let row, let col, let on):
            fxLastTap = nil
            let brush = fxBrushes[row]
            let had = fx.cell(row: row, column: col) != nil
            guard on != had else { return }                                    // a cell already in the stroke's state is left as it is (a lit cell keeps its own value)
            if fxEdit(newStep: !fxStepOpen, { euclideousFXSetCell(&$0, row: row, col: col, value: on ? brush : nil) }) { fxStepOpen = true }
        case .value(let row, let col, let v):
            fxLastTap = nil
            fxBrushes[row] = v                                                 // the row's brush becomes the dragged value (§12.4)
            if fxEdit(newStep: !fxStepOpen, { euclideousFXSetCell(&$0, row: row, col: col, value: v) }) { fxStepOpen = true }
        }
    }

    /// THE MIX TAB (ferry 2026-10-18 §2, outputs moved here by the restart-chains ferry §9, regrouped by the CLARITY PASS 2026-10-23 §3): four lane PANELS in a 2×2 grid where the lane cards sit (lanes 1,2 on the top row,
    /// 3,4 below), sp16 apart, each a lightly tinted box holding that lane's RIFF pad (leading) and NOTES pad, their OCT steppers and its A–D row. ONE formula (`euclideousMixGrid`): panelW = (W−16)/2,
    /// panelH = (H−16)/2, cellW = (panelW−12)/2, padH = panelH−60. If a panel is too small for the legibility floors nothing is shrunk: it is built to the formula and reported
    /// (PAGE LAYOUT ferry: MIX is never skipped for a small box).
    private func mixGrid(width: CGFloat, height: CGFloat) -> some View {
        let grid = euclideousMixGrid(width: width, height: height)
        return ZStack(alignment: .topLeading) {
            // PAGE LAYOUT ferry (2026-10-19) retired §9.3's STOP (below padH 60 MIX was not built at all — portrait's 248pt panel drew only its tab strip):
            // MIX is always drawn at the formula's values and the page's floor list reports a small box. The one guard left is geometric — a pad needs room for
            // its 14pt GATE strip, or its plot would have a negative size. (CLARITY PASS: the 24pt VEL strip is gone.)
            if grid.cellW > EuclideousMixMetrics.velStripW, grid.padH > EuclideousMixMetrics.gateStripH {
                // CLARITY PASS §3: four lane PANELS in a 2×2 grid where the lane cards sit, sp16 apart; each one leaf (`mixLanePanel`, an AnyView — the 1 MB stack rule).
                ForEach(0..<4, id: \.self) { lane in
                    mixLanePanel(lane: lane, grid: grid)
                        .accessibilitySortPriority(Double(100 - lane))
                }
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .overlay(alignment: .topLeading) { mixPulseOverlay(grid: grid, width: width, height: height) }   // PULSE §5: ripple, fill flash, puck swell, OUT-button glow
    }
    /// CLARITY PASS §3.2/§3.8: one lane's panel — lane100 at 6 % with a 1 pt inner border at 35 % (the lane card's radius, 12) and its RIFF and NOTES cells (pad + OCT stepper).
    /// PER-LAYER EMITTER ROUTING ferry §5.1: the lane's A–D OUT row is gone from MIX — routing lives on the RIFF/NOTES tabs now, and the pads take its room (§5.2). `mixOutRow` is kept (hidden), unused.
    /// A solo-silenced lane's whole panel (tint, border, pads, steppers) dims once to the page's 42 %.
    private func mixLanePanel(lane: Int, grid: EuclideousMixGrid) -> AnyView {
        let accent = laneAccents[lane % laneAccents.count]
        let panel = grid.panelFrame(lane: lane)
        let silenced = soloSilenced(lane)
        let radius = EuclideousMixMetrics.panelRadius
        return AnyView(
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: radius).fill(lane100(accent).opacity(0.06))
                RoundedRectangle(cornerRadius: radius).strokeBorder(lane100(accent).opacity(0.35), lineWidth: 1)
                // cell by cell, riff before notes, each pad before its stepper (handled by `mixCell`'s own internal VStack order)
                ForEach(0..<2, id: \.self) { n in
                    let notes = n == 1
                    let o = grid.origin(lane: lane, notes: notes)
                    mixCell(lane: lane, notes: notes, grid: grid)
                        .offset(x: o.x - panel.minX, y: o.y - panel.minY)
                        .accessibilitySortPriority(Double(3 - n))
                }
            }
            .frame(width: panel.width, height: panel.height, alignment: .topLeading)
            .opacity(silenced ? EuclideousLaneDimStyle.opacity : 1)   // LANE SOLO §6.3 / CLARITY PASS §3.8: the whole panel, once
            .animation(.easeInOut(duration: EuclideousLaneDimStyle.easeSeconds), value: silenced)
            .offset(x: panel.minX, y: panel.minY)
            .accessibilityElement(children: .contain)
        )
    }
    /// PULSE §5: ONE overlay over the whole grid (one TimelineView, never one per pad): for each pad the lane's latest strike of ITS layer — the riff pad shows riff strikes, the notes pad notes-layer strikes (5.1) — and
    /// for each routed, main-out-on OUT button the lane's latest strike of either layer. Only strikes that have happened and are younger than 1.5 s are passed; the painter turns velocity and age into pixels.
    private func mixPulseOverlay(grid: EuclideousMixGrid, width: CGFloat, height: CGFloat) -> some View {
        TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 60.0, reduceMotion: reduceMotion), paused: !pulseLive || euclideousPulseScale(level: pulseLevel) == 0)) { tl in   // PERF (2026-11-20): this overlay is PULSE-only — with PULSE OFF it draws nothing, so pause it (was running 60 fps building an empty overlay)
            let now = tl.date.timeIntervalSinceReferenceDate
            let p = euclideousPulseScale(level: pulseLevel)
            var pads: [EuclideousMixPulsePad] = []
            let buttons: [EuclideousMixPulseButton] = []   // §5.1: the OUT row left MIX, so no OUT-button glows here any more
            if p > 0, grid.cellW > EuclideousMixMetrics.velStripW, grid.padH > EuclideousMixMetrics.gateStripH {
                let geo = EuclideousMixPadGeometry(cellW: grid.cellW, padH: grid.padH)
                for lane in 0..<min(4, lines.count) {
                    let line = lines[lane]
                    let accent = laneAccents[lane % laneAccents.count]
                    for notes in [false, true] {
                        guard euclideousMixPadTakesStrike(line, notes: notes), let s = pulseFeed.latestHappened(lane: lane, now: now, riff: !notes) else { continue }   // CLARITY PASS §3.7: an OFF pad has no knob to swell
                        let age = now - s.onsetAt
                        guard age <= euclideousPulseMaxAge else { continue }
                        let v = euclideousMixPadValues(of: line, notes: notes)
                        let puck = geo.puck(gate: v.gate, velocity: v.velocity)
                        pads.append(EuclideousMixPulsePad(rect: CGRect(origin: grid.origin(lane: lane, notes: notes), size: CGSize(width: grid.cellW, height: grid.padH)), puck: puck,
                                                          fill: CGRect(x: geo.plot.minX, y: puck.y, width: max(0, puck.x - geo.plot.minX), height: max(0, geo.plotH - puck.y)),
                                                          colour: accent, velocity: Int(notes ? s.notesVel : s.riffVel), seconds: age))
                    }
                    // PER-LAYER EMITTER ROUTING ferry §5.1: the OUT row (and so its PULSE glow) left MIX — the output flare now lives on the RIFF/NOTES tabs' OUT circles (§2.4) and the header rings (§6.1).
                }
            }
            return EuclideousMixPulseOverlay(pads: pads, buttons: buttons, scale: p, size: CGSize(width: width, height: height))
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }
    /// One cell: the pad (cellW × padH), sp4, the OCT stepper (cellW × 24). RIFF writes the lane's GATE/VEL through the RHYTHM sliders'
    /// own setters and `riffOctave` through the RIFF tab's OCT setter; NOTES writes `notesGate`/`notesVelocity` and `octave` through the
    /// NOTES tab's octave setter. CLARITY PASS §3.7: a layer that's off is an inert OFF pad (no touch writes it) whose stepper dims to 50 % and still edits.
    @ViewBuilder private func mixCell(lane: Int, notes: Bool, grid: EuclideousMixGrid) -> some View {
        let line = lane < lines.count ? lines[lane] : EuclidLine(noteSel: .all)
        let accent = laneAccents[lane % laneAccents.count]
        let off = euclideousMixLayerIsOff(line, notes: notes)
        let v = euclideousMixPadValues(of: line, notes: notes)
        VStack(spacing: sp4) {
            EuclideousMixPad(cellW: grid.cellW, padH: grid.padH, gate: v.gate, velocity: v.velocity, accent: accent, off: off, notes: notes,
                             accessibilityLabelText: euclideousMixPadAccessibilityLabel(lane: lane, notes: notes, off: off),
                             onEditStep: { newStep, mutate in editStep(lane, newStep, mutate) },
                             hocketLane: lane, hocketRules: hocketRules, hocketLive: hocketLive)
            EuclideousMixOctaveStepper(cellW: grid.cellW, height: grid.stepperH, octave: euclideousMixOctave(of: line, notes: notes), accent: accent,
                                       opacity: euclideousMixOffStepperOpacity(off: off, soloSilenced: soloSilenced(lane)),
                                       accessibilityLabelText: euclideousMixOctaveAccessibilityLabel(lane: lane, notes: notes),
                                       onSet: { o in editOctave(lane) { l in if notes { euclideousSetNotesOctave(&l, o) } else { euclideousSetRiffOctave(&l, o) } } })   // EUCLID FROM: a follower's octave edit also sets the followed lane's
        }
        .frame(width: grid.cellW, height: grid.padH + sp4 + grid.stepperH, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityValue(euclideousAppendSilencedBySolo("", silenced: soloSilenced(lane)))
    }
    /// RIFFS grid (2026-10-14 ferry §1/§3 — REBUILT after the same self-audit): ALWAYS 8 fixed columns,
    /// aligned with the riff grid above via the identical formula `sequencerLanesGrid` uses. RADIO per
    /// column (exactly one lit cell per step), same one-of-N-per-column shape `stateMatrixRadio` uses
    /// elsewhere, hand-built since the per-cell bar-chart preview doesn't fit that shared widget. Each row
    /// now carries a PERSISTENT leading label (riff number + mini-outline, §3) — entirely missing from the
    /// first build, which only showed the outline as a fading overlay on whichever cell happened to be lit.
    private func sequencerRiffsGrid(width: CGFloat, height: CGFloat) -> some View {
        let n = 8
        let len = max(1, min(8, riffsSeq.len))
        let headerH: CGFloat = 14
        let rowGap = sp4   // see sequencerLanesGrid's own doc comment on this choice
        let rowsH = max(1, height - headerH - sp4)
        let cellH = max(1, (rowsH - rowGap * 3) / 4)
        let gridW = max(1, width - riffLabelColW - sp4)
        let cellW = max(1, (gridW - sp4 * CGFloat(n - 1)) / CGFloat(n))
        let cells = riffsSeq.cells
        let curStep = max(0, min(n - 1, riffsSeqStep))
        let seqOn = riffsSeq.on

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.06))
                .frame(width: cellW + sp4, height: height)
                .offset(x: riffLabelColW + sp4 + CGFloat(curStep) * (cellW + sp4) - sp4 / 2)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: sp4) {
                HStack(spacing: sp4) {   // §3: "no reset boxes or marks on this tab" — leading slot stays blank
                    Color.clear.frame(width: riffLabelColW, height: headerH)
                    ForEach(0..<n, id: \.self) { col in
                        let isCur = col == curStep
                        let within = col < len
                        Text("\(col + 1)").font(.system(size: 10, weight: isCur ? .heavy : .regular, design: .monospaced))
                            .foregroundColor(isCur ? Color(hex: 0xF2F4F7) : (within ? Color(hex: 0x8A909A) : Color(hex: 0x4A4E57)))
                            .frame(width: cellW, height: headerH)
                    }
                }
                VStack(spacing: rowGap) {
                    ForEach(0..<4, id: \.self) { riffIdx in
                        HStack(spacing: sp4) {
                            // RIFFS tab row label (2026-10-14 "riff icon redesign" ferry, literal): "the riff
                            // number above the icon, 3pt apart, centred" — the bar-chart outline is gone,
                            // replaced by the same fixed mini-grid the tabs use, with this panel's own
                            // #15161A-background colours (notes #DFE3EA, dots #3A3E47).
                            VStack(spacing: 3) {
                                Text("\(riffIdx + 1)").font(.system(size: 12, weight: .heavy, design: .monospaced))
                                    .foregroundColor(Color(hex: 0xDFE3EA))
                                // §8.2: the RIFFS tab is HIDDEN (unreachable from the tab strip below),
                                // not deleted — there is only ONE riff now, so every row's icon is the
                                // same effective grid (dead code kept compiling, never actually shown).
                                riffMiniIcon(ranks: effectiveGridRanks, noteColor: Color(hex: 0xDFE3EA), dotColor: Color(hex: 0x3A3E47))
                            }
                            .frame(width: riffLabelColW, height: cellH)
                            ForEach(0..<n, id: \.self) { step in
                                let sel = step < cells.count && cells[step] == riffIdx
                                let within = step < len
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(sel ? Color(hex: FourfoldStyle.selectedFill) : Color(hex: 0x22252C))
                                    .frame(width: cellW, height: cellH)
                                    .opacity(within ? 1 : 0.3)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        onEditRiffsSeq { cfg in
                                            guard step < cfg.cells.count else { return }
                                            cfg.cells[step] = riffIdx
                                        }
                                    }
                            }
                        }
                    }
                }
                .opacity(seqOn ? 1 : 0.42)   // §5: grid cells + row labels dim when RIFFS is off
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }
    /// ON toggle + RATE + LEN, for whichever tab is currently selected — the controls apply to that
    /// sequencer only, matching the tab's own content directly below. RATE gets noticeably MORE width than
    /// LEN (182:142 in the ferry's own literal table — a 1.28:1 ratio, scaled here to whatever real width
    /// is actually available, same "share the extra width proportionally" convention this page already uses
    /// elsewhere) — found missing by a self-audit: the first build gave both the SAME fixed 69.5pt, which
    /// risks truncating RATE's own longer values ("¼ BAR", "4 BARS") against LEN's bare single digit.
    private func sequencerControlsRow(width: CGFloat, height: CGFloat) -> some View {
        let isLanes = sequencerTab != .riffs
        let on = isLanes ? lanesSeq.on : riffsSeq.on
        let rate = isLanes ? lanesSeq.rate : riffsSeq.rate
        let len = isLanes ? lanesSeq.len : riffsSeq.len
        let onW: CGFloat = 56
        let remaining = max(1, width - onW - sp8 * 2)
        let rateW = remaining * 182 / (182 + 142)
        let lenW = remaining - rateW
        return HStack(spacing: sp8) {
            // ON/OFF (§1: "ON: fill #dfe3ea, text INK. OFF: fill #2a2d34, text #aab0ba") — found missing by
            // the same self-audit: the first build never flipped the BACKGROUND, only the text colour, so
            // the on/off state read far less clearly than the ferry's own strong fill-flip intends.
            Text(on ? "ON" : "OFF")
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                .foregroundColor(on ? Color(hex: 0x0D0F14) : Color(hex: 0xAAB0BA))
                .frame(width: onW, height: height)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: FourfoldSelect.switchFill(on))))
                .contentShape(Rectangle())
                .onTapGesture {
                    if isLanes { onEditLanesSeq { $0.on.toggle() } } else { onEditRiffsSeq { $0.on.toggle() } }
                }
            sequencerRateStepper(rate, width: rateW, height: height) { v in
                if isLanes { onEditLanesSeq { $0.rate = v } } else { onEditRiffsSeq { $0.rate = v } }
            }
            melodyStepper("LEN", value: len, range: 1...8, width: lenW) { v in
                if isLanes { onEditLanesSeq { $0.len = v } } else { onEditRiffsSeq { $0.len = v } }
            }
        }
        .frame(width: width, height: height)
    }
    /// A RATE stepper matching `melodyStepper`'s own visual shell exactly, but stepping through
    /// `EuclideousSeqRate.allCases` (an enum, not a plain Int range) by index. Takes an explicit `width` now
    /// (was a hardcoded 69.5, same as LEN) so it can be proportionally wider per `sequencerControlsRow`.
    private func sequencerRateStepper(_ rate: EuclideousSeqRate, width: CGFloat, height: CGFloat, onChange: @escaping (EuclideousSeqRate) -> Void) -> some View {
        let all = EuclideousSeqRate.allCases
        let idx = all.firstIndex(of: rate) ?? 2
        let arrowZone: CGFloat = 18
        return ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldStyle.control))
            HStack(spacing: 0) {
                Text("‹").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .frame(width: arrowZone, height: height)
                VStack(spacing: 2) {
                    Text("RATE").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    Text(rate.rawValue)
                        .font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                Text("›").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0x8A909A))
                    .frame(width: arrowZone, height: height)
            }
        }
        .frame(width: width, height: height)
        .overlay(
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { onChange(all[max(0, idx - 1)]) }
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { onChange(all[min(all.count - 1, idx + 1)]) }
            }
        )
    }
    /// THE MINI RIFF GRID (2026-10-14 ferry "riff icon redesign" — REPLACES the bar-chart outline entire, in
    /// both places it appeared: the riff-tab title row and the RIFFS-tab row labels). A literal fixed 31×23pt
    /// grid — NOT scaled to its container, unlike the bar-chart it replaces, since the ferry names this as a
    /// literal pixel asset (8 columns of steps, 4pt pitch; 8 rows of ranks 8-top/1-bottom, 3pt pitch) rather
    /// than a proportionally-resized abstraction. A step with a note at rank r draws a 3×2pt mark (radius
    /// 0.5) at that row; every OTHER row for that step gets a 1×1pt dot — so a rest (rank 0, or past the
    /// end of a short `ranks` array) is a full column of dots, and an empty riff is dots throughout. Shows
    /// the riff exactly as stored — no lane's INV/TRANS/octave applies, satisfied for free since `ranks` is
    /// already each riff's own `.ranksResolved` (a riff-level resolve, never a lane-level transform).
    private func riffMiniIcon(ranks: [Int], noteColor: Color, dotColor: Color, style: EuclideousMiniIconStyle = .standard) -> some View {
        // RIFF PANEL ferry (2026-10-19) §2.3: a `style` parameter. `.standard` (the default) is the 31 × 23 every call site but the riff TAB ROW keeps; `.tab` is
        // 21.7 × 12.8 (column pitch 2.8, row pitch 1.65, marks 2.1 × 1.25, dots 0.7 × 0.7). The marks and dots come from the pure `euclideousMiniIconGeometry`.
        let g = euclideousMiniIconGeometry(ranks: ranks, style: style)
        return Canvas { ctx, _ in
            for m in g.marks { ctx.fill(Path(roundedRect: m, cornerRadius: style.markRadius), with: .color(noteColor)) }
            for d in g.dots { ctx.fill(Path(d), with: .color(dotColor)) }
        }
        .frame(width: g.size.width, height: g.size.height)
    }
}

/// The roll feed's per-lane cache (LANES GRID §3.2): "recompute when any mute cell, mark, unit, lane step length, STEPS, hits, offset, rate or riff
/// changes, and when the window wraps; cache between those; never per frame." The key is everything the feed reads, so a hit is exactly a repeat
/// of the same question. A plain reference type: the page keeps one in `@State`, and filling it never invalidates the view.
final class EuclideousLanesRollCache {
    struct Key: Equatable {
        var lines: [EuclidLine]
        var lanesSeq: EuclideousLanesSeq
        var ranks: [Int]
        var windowStart: Double
        var unit: Double
        var restartTab: Bool
        var beatsPerBar: Double
        var tempo: Double
        var swing: Double
        var fx: EuclideousFX   // every FX edit (cells, lane bits, PASSES, …) recomputes the roll (FX ferry §13.4)
        var poly: EuclideousPolyRiff? = nil   // POLY RIFF: the whole POLY riff (the top ranks alone cannot see a length or a second note) — nil in MONO
    }
    private var store: [Int: (key: Key, roll: [EuclideousRollHit])] = [:]
    func roll(lane: Int, key: Key, make: () -> [EuclideousRollHit]) -> [EuclideousRollHit] {
        if let hit = store[lane], hit.key == key { return hit.roll }
        let r = make()
        store[lane] = (key, r)
        return r
    }
}
