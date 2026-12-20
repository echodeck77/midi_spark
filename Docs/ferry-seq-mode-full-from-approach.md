# SEQ MODE: the full FROM ("borrow") — how we will approach it

Written by Claude Code, 20 Dec 2026, for Paul and for whichever session picks this up. Read against main at `ea3ded38`.

**TL;DR.** The full FROM is paused by Paul's decision. Nothing toward it is built. This note records what it is, what Paul has already decided, the design I recommend, the order to build it in, how to prove it, and the questions Paul must answer before work starts. The design is a proposal: none of it has been tried in code.

## 1. Where things stand

- **Built and on main (the smaller FROM):** a row can take one lane from another scene. The lane brings its own settings: rhythm, STACK notes, inputs choice, octaves, outputs and PLAY switches. It plays the row's riff, key and chords. See `Docs/ferry-seq-mode-findings.md`, "What was built for FROM".
- **Not built (the full FROM):** the borrowed lane also brings its own riff, key and chords, as the ferry's §6 first wrote it (`Docs/ferry-seq-mode.md`).
- **Why it is paused:** Paul, 20 Dec 2026: "We won't continue work on borrow yet." The standing decision D23 (a) is to hear the smaller version first, then decide.
- **A row saved today** holds only `fromLane` and `fromSlot`. The full FROM needs no new saved key on the row.

## 2. What Paul has already said

| Paul's words | How I read them |
|---|---|
| "Poly isn't something I want to keep." | The full FROM ignores POLY. I did not read it as removing POLY from the app. Question B1 asks. |
| "Riff and chord editing will be discussed later." | The first build has no way to see or edit the borrowed riff and chords. Displays are kept honest, no more (section 6). |
| "Make the borrowed functionality the last thing to start." | Done for the smaller version. The full one stays last. |

## 3. Why it is hard

- **The riff, the key and the two chord grids are single for the whole plug-in.** Every lane reads the same ones. STACK notes are the lane's own, which is why the smaller version was cheap.
- **A missed read gives wrong notes, not a crash.** One lane would play a row in the wrong key or riff. No stuck-note test catches that.
- **Every later change inherits a rule:** anything that reads the riff, key or chords must ask "for which lane?".

## 4. The engine places, counted

Counted on 20 Dec 2026 by searching for each stored value and reading each Router site. MONO only; displays and editing left out. I did not trace into every helper, so 31 is a floor that may rise by a few. Line numbers are main at `ea3ded38` and will drift.

| What | Places | Where |
|---|---|---|
| Riff | 7 | Router reads of `p.euclideousRiff` (`Router.swift:2382`, `:6260`, `:6641`, `:6871`) and `p.euclideousLiveGrid` (`:4771`); the field in `Snapshot.swift:435`; the build in `SnapshotBuilder.swift:670–691` |
| Key | 7 | Router reads of `p.euclideousChordKeyRoot` / `KeyTones` (`Router.swift:3601`, `:3692`, `:3784–3787`, `:3815`, `:5054`); the fields in `Snapshot.swift:491`; the build in `SnapshotBuilder.swift:233` |
| Chord grids and playheads | 14 | Router: the schedule choice (`:220`), grid 2's rate (`:3575`), the advance config (`:3592`, `:3720`), the chords' counting place (`:2873`, `:3595`); `chordSeqNotesInto` and `chordColumn` in `Derivations.swift`; the grid and schedule fields in `Snapshot.swift:513`, `:607`; the block in `SnapshotBuilder.swift:218–234`; two places in scene landing |
| Plumbing | 3 | The three snapshot builds in `FourfoldAudioUnit.swift`: `stageScene` (`:488`), `publishNow` (`:1109`), and the stopped-load path |
| **Total** | **31** | 16 of them in the Router |

**The chords are easier than their count looks.** Every chord read already takes a grid number, and a lane's grid is chosen by one function, `euclideousLaneChordGrid` (`Derivations.swift:13002`), called in two places. Going from two grids to four mostly widens switches that are already there.

## 5. The design I recommend

**5.1 The borrowed set lives in the document.**
- At the row start, the same commit that writes `fourfoldSeqBaseFrom` also writes one new optional document field: the source scene's riff, key and two chord grids. Call it `fourfoldSeqBorrow`.
- It is a row-start value like `fourfoldSeqBase`. It is never a scene field and never in a slot. It rides in `FourfoldSceneFields` and `FourfoldSceneStep` the same way, so REVERT, "edited", undo and previews carry it.
- **Why:** the snapshot builder then reads it from the document like everything else. The three plumbing places go away, and an edit mid-row cannot drop the lane back to the row's riff. Architecture invariant 1 (document → builder → snapshot) holds unchanged.
- **Why a copy and not "look it up in the slot":** capturing the source slot again mid-row would otherwise change the borrowed harmony at the next edit but leave the borrowed lane as it was. A copy also means a session saved mid-row reopens sounding the same.
- **Cost:** the saved session grows by one riff set, one key and two chord grids while such a row plays.

**5.2 One composition, still.** `FourfoldSceneFields.baseline(play, from:, bank:)` stays the only place that decides what a row loads. It gains the borrowed set. Nothing else composes a row.

**5.3 The compiler finds the reads, not a search.**
- In the snapshot, the single riff, key and chord fields are renamed and reached only through per-lane functions: "the riff for lane n", "the key for lane n", "the grid for lane n".
- Every old read then fails to compile until it is routed through the function. That turns "did I miss one of 31?" into a build error.
- Check first that no frozen 8x8 State test reads the renamed snapshot fields.

**5.4 The render thread.**
- The second riff, the second key and grids 3 and 4 are fixed-size values in the snapshot. No allocation.
- The borrowed lane's chord grid is its own choice (CHORDS 1 or CHORDS 2) plus two.
- With no FROM in force, every per-lane function returns the single value, so the output must be identical to today's.

**5.5 Where the borrowed chords count from.** They need their own counting place, like the two grids have now (`FourfoldChordOrigins`). I recommend they start at the row start. Question B4.

## 6. Displays (first build: honest, not complete)

Riff and chord editing is a later discussion, so the first build does only this:
- **Riff panel and HARMONY page:** show and edit the row's own riff, key and chords. The borrowed set is read-only and not shown.
- **The borrowed lane's riff arrow** is hidden, because it would be walking a grid that is not on screen.
- **INPUTS tab notes for the borrowed lane** read the lane's own set through the same per-lane functions as the engine (invariant 7: one function for the engine and every display).
- **Lane cards' sounding-note chips and strips** already read what really plays. No change.

## 7. Build order

Each slice lands on main by itself, goes on the iPad, and is heard before the next starts.

| Slice | What | Hearable? |
|---|---|---|
| 0 | Adversarial review of the smaller FROM and the one composition, and its fixes. This is Paul's standing rule for code a later ferry builds on. | No |
| 1 | The borrowed set in the document, the composition, and the scene carries (REVERT, "edited", capture, undo, preview). No engine read changes yet. | No; golden must be identical |
| 2 | Riff: 7 places. The borrowed lane walks its own riff. | Yes |
| 3 | Key: 7 places. The borrowed lane's notes come from its own key. | Yes |
| 4 | Chords: 14 places, grids 3 and 4, their schedules and counting places. | Yes |
| 5 | The honest displays of section 6. | By eye |

**Size:** my guess is 10 to 15 hours of my time, most of it tests and listening rounds. It is a guess; slice 4 is the least certain.

## 8. How it will be proven

- **A test that hears a missed read.** Build two scenes whose notes cannot overlap: the row's scene in C major pentatonic, the source in F♯ major pentatonic. These share no note. Then every note from the borrowed lane must be in the source's set, and every note from the other lanes must be outside it. Run this across each inputs choice (KEY, CHORDS 1, CHORDS 2, both), with RIFF and with STACK, in the no-page test host.
- **Golden comparison:** identical with no FROM in use.
- **Release allocation check:** zero.
- **Scene tests:** REVERT returns the borrowed set; "edited" stays dark after a row start; undo across a row start restores it; a session saved mid-row reopens with it.
- **Existing FROM checks** (harness §6, `testFromTakesALaneFromAnotherScene`) are updated, since those rows will sound different.
- **By ear, by Paul:** each of slices 2, 3 and 4.

## 9. Questions for Paul before work starts

- **B1. POLY.** When the row's scene or the source scene is in POLY, I recommend the lane keeps the row's riff, as it does today. If you meant POLY is leaving the app altogether, say so: it removes this case.
- **B2. Replace, or a choice per row?** Every row that has a FROM today would start bringing its harmony. I recommend replacing, as the ferry wrote it, unless you want both after hearing slice 2. Keeping both costs one switch on the row and one saved key.
- **B3. Chords that follow a lane's rhythm.** A borrowed grid set to advance or restart on "lane 2" would follow the row's lane 2, not the source scene's. The progression may move differently from the source. I recommend accepting that.
- **B4. Where the borrowed chords start.** Recommended: from the row start, every time.
- **B5. Capture during such a row.** A slot holds one riff, one key and one pair of grids, so it cannot hold the hybrid. Recommended: it saves the borrowed lane over the row's harmony, as the smaller version does now, and the captured scene will sound different from what you heard.
- **B6. A lane in another key.** The ferry has the lane bring its own key, so two keys can sound at once. I will build that as written unless you say otherwise.

## 10. Risks to check while building

- **Lanes that follow the borrowed lane** (ANSWER modes, riff readers). They should follow what it really plays. A reader that walks the borrowed lane's riff position needs a rule for which riff it walks; settle it in slice 2.
- **The RIFFS sequencer and the live grid.** The Router reads the riff in two forms. Both need the per-lane choice.
- **A DRUM lane borrowed into a MELODIC scene** is still unheard for the smaller version; hear that first.
- **Pool building for the borrowed lane** must use its own key and grids everywhere, including look-ahead and the delayed column read.
