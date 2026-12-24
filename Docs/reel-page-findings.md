# REEL PAGE — findings before any code (2026-12-24)

Ferry text: `Docs/ferry-reel-page.md`. Read on `main` at `3755a3c7`; every line number is that commit's. Paul approved
the plan made from this page the same day. Spec of record for the reel: `Docs/reel-loops.md` (amendment 2 is this ferry).

Short names, all under `Fourfold/`: RL `Engine/ReelLoop.swift` · LP `Engine/ReelLooper.swift` · RC
`Engine/ReelLoopContent.swift` · ST `Engine/SessionTape.swift` · AU `Engine/FourfoldAudioUnit.swift` · KE
`Engine/Kernel.swift` · RV `Shared/FourfoldReel.swift`.

## (a) The tape

| Question | Answer | Where |
|---|---|---|
| What an event stores | Time (1/960 beat), cable (0 = ALL, 1–4 = A–D), **source lane** (0–3 and "known"), channel, note or controller number, velocity or value, and a mark for a note-on that FEEL or NUDGE sent ahead of the bar line it is meant for. 8 bytes | ST:15–24, 42–50, 63–80; filed at ST:641–662; the lane is the Router's tag, `Router.swift:2036` |
| What it does not store | The part (riff or stack). The gate as a number: it is where the note-off falls | ST:15–18 |
| Its cap | None on length. 8 MB of finished chunks stay in memory; older ones are read back from a file | ST:200–203, 301–310 |
| At the cap | AUM: older chunks go to a temporary file, nothing is lost. The app: a file over 96 MB (about 11 dense hours) is set aside as `….previous` at the next launch and a new tape starts. A full disk: the file stops growing and the rest stays in memory. If the main thread stalls for over a minute and a half, events are dropped and counted | AU:112–120; AU:98–109; `TapeStore.swift:76–77`; ST:157–170 |
| Saved with the session | No. AUM: the temporary file goes with the plug-in. The app: its own file, `Fourfold/Session/session.tape`, beside `session.state` | AU:119; `App/FourfoldEngine.swift:111–113` |
| Records while the page is open | Only while the live engine is heard: during the count, and while the page waits for enough music | ST:592–598 |
| Records while replaying | Never | LP:180, KE:540–544 |

So the tape a page is open on never gets shorter, and never loses its oldest bars.

## (b) Playback

| Question | Answer | Where |
|---|---|---|
| Starts | Opening the page asks for the session's first loop. From live it is counted in, to the first bar line a whole bar away (an eighth of a bar short of one still counts); stopped, PLAY starts it | RV:38–46, 242; RL:62–67, 341–364; LP:195–210, 238–239 |
| Stops | Closing the page | RV:45, 243; LP:231–236 |
| The countdown | On the page's own clock between two reports of the engine, drawn over the veiled rolls. Not tied to a control | RL:68–75; RV:196–200 |
| Position | Host beat − `anchor`; nothing is accumulated. `playedTo` only remembers where the last window ended | LP:163–164, 268–285 |
| Host stop | What rings is let go once, then silence | LP:181–183 |
| PLAY where it stopped | Carries on | LP:188 |
| PLAY from elsewhere | From the loop's first bar, on the host's bar | LP:189 |
| A host loop of whole bars | Played straight through | LP:190–193 |
| Any other jump | The nearest place in the loop that is on the host's bars | LP:190–193 |
| ‹ ›, the strip, a kept section | At once, at the same place in the new loop; what rang is let go | LP:241–243 |
| −1, +1, /2, ×2 | The edges move, playback carries on from the same place on the tape | LP:244–246 |
| After the page closes | Live is back in the next audio buffer. A page whose window AUM only hides is still open: the loop plays on, nothing is drawn | LP:231–236; RV:226, 320 |

## (c) What replay sends

- Every note and controller of the loop, exactly as recorded, on all five cables: A–D **and** ALL (RC:15–21, 89–108;
  LP:268–285; the last stop before the host is `ReelWire.loop`, LP:54–63).
- Live output reaches none of them meanwhile: `ReelHearing.before = .min` (LP:180) and `ReelWire.emit` keeps it from the
  host (LP:46–53). It goes on running underneath.
- Two things still pass: controllers that come in from outside go straight to A–D, never to ALL (KE:747–771), and a PANIC
  (KE:545–547).

## (d) KEEP

It stores a **section**: start beat, end beat and an automatic name (`Engine/ReelKeep.swift:7–12`), in the document
(`PluginState.reelKeeps`, `Engine/Models.swift:5065–5068`). So it is saved with the session, and in presets too, since a
preset is the whole document (AU:1418, 1482); a preset load replaces the list (AU:1363, 1453). It stays until removed. The
page shows each one as a chip under the rolls (RV:328–349). One within half a bar of another is not added
(`ReelKeep.swift:30–35`). §6.6 applies.

## (e) Export

`SessionTape.loopFiles` (RC:134–142), written by `MidiFile.encode` (`Engine/MidiFile.swift:23–50`), 960 ticks a beat.

- **MASTER** is the ALL cable's own recording, not the four outputs merged: every output on its own channel.
- **An output's file** is that output's cable alone, on its channel (the Router stamps both cables alike,
  `Router.swift:2445, 2482–2488`).
- **Tempo:** one, the one in force an eighth of a beat into the loop. **Time signature** unless 4/4. **Length:** exactly the
  loop's.
- **Duplicates:** none removed on purpose. Two strikes of one key on the same cable and channel at the same tick are one note
  (RC:68–71, 99), in the file and in playback alike. The old REMOVE DUPLICATES hash (`Engine/ReelTapeAdapter.swift:27–41`) is
  not used by the page.

## (f) Where the window and the toggles are held

Only in the open page: `ReelPageState.page` (the loop, RL:314) and `.choice`, in a `@StateObject` (RV:24, 30, 224). Closing the
page throws them away.

## (g) How notes are coloured

By **output**: the strip (RV:150), the rolls (RV:172, 182–183), the lit notes (RV:207), the letters and toggles (RV:295–296).

## Where the ferry, the code and Paul's own words differ

1. **Dragging the strip.** Paul, 2026-12-23: scrubbing "will always be relative to the start and end of the first loop". That word
   wins: a drag moves by whole window lengths, as built. §6.5's tap centres the window on whole bars, and the grid moves with it, as
   it does for −1 and +1.
2. **"The reel glyph's replaying look"** (§5.2, §5.4) does not exist: `UI/ReelHeaderIcon.swift:12–31` has a plain look and a
   recording one. Used instead: the app's selected look (light fill, dark glyph) with the tape glyph and REEL.
3. **§5.4 does not arise:** replay never outlives the page. Nothing built.
4. **§1.4 cannot happen today** (a). Built and tested as a safety net.
5. **The countdown** is not tied to a control, so §5.2 moves it into the tile. The number over the rolls and "LOOP STARTS IN" go; the
   rolls stay dimmed until the reel starts.
6. **"No explanatory text"** also covers the empty page's two sentences (RL:270): `TAPE EMPTY`, and `3 / 8 BARS` while it waits.
7. **§4.3 and MASTER in a silent window.** It says MASTER counts as one; today a loop with nothing in it writes no file at all (RL:247).
   Kept, so the number is 0 there and always equals the files written.
8. **Kept sections in AUM** come back with the session, their tape does not (REEL-13). New ones carry their tape's id, and only this
   tape's are marked on the strip. The chips are as they were.
9. **§6.1:** the lane has been on the tape for every note since 2026-10-25; nothing to add. One the Router did not name draws in
   #AAB0BA.

## Readings (Paul was shown them in the plan)

- "The tape" is the session shown, as it is today (`Docs/reel-loops.md` §2.7). In AUM they are the same. In the app FOLLOW goes round
  within that session, and a session begun since the window was remembered opens at its own start.
- While the host is stopped the tile says REEL: the page holds the outputs, and PLAY starts the reel.
- In FOLLOW a note may ring across a page turn. An exported page still cuts it at the edge, and strikes a held one at the start.
- A–D show the live look when they have notes in the window, the unused look when they do not.
- A tape too short for the remembered length opens on a shorter window, and the length chosen stays the one remembered.

## Changed by the review (2026-12-24, `Docs/reel-loops.md` §9)

- The first time, the page opens on the first bar with a note in it. Where the music starts in the tape's first bar that is the start of the tape, as the ferry says; a host that ran in silence before that is not the music.
- While the host is stopped the tile says REEL if PLAY will start the reel, which it now does after an engine reset too; if the player has nothing to start, LIVE.
- (b): PLAY after another loop was picked while stopped starts that loop from its first bar, on the host's bar, wherever PLAY is pressed. An engine reset leaves the reel playing. After a new time signature the window stays where it is on the tape.
- §6.7: the letters A–D are the 28 pt token (11 pt letter) in every row. The 22 pt one, used in low rows until then, has an 8 pt letter.

## The bottom row (§6.7)

One row needed 804 pt; with LOOP | FOLLOW, the start bar and the wider gap it needs 968, plus the page's 32 of margins. It does not fit
in portrait on any iPad but the 13-inch (it did not before either). Nothing shrinks: the row wraps, every control keeps its size, and the
cramped version for narrow windows is gone. Every button is found by a finger at 44 pt tall or more: a kept section's chip (36) and a LOOP |
FOLLOW segment (38) are drawn as they were and reach into the gap around them.

| Window width | Which iPads | Rows |
|---|---|---|
| 1000 and up | 1376, 1366, 1210, 1194, 1180, 1133, 1080 and 1024 landscape; 1032 and 1024 portrait | 1 (968) |
| 610 to 999 | 834, 820, 810, 768 and 744 portrait; 760, the size the plug-in asks a host for | 2 (578 / 378) |
| 548 to 609 | small windows | 2 (440 / 516) |
| 410 to 547 | small windows | 3 (264 / 302 / 378) |
| under 410 | very small windows | 4, wrapped one group at a time |
