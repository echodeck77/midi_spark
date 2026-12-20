# SEQ MODE, amendment 1: Paul's answers to D18–D23, the real frames, and two design changes

_Pasted by Paul 2026-12-20, with Claude desktop's covering note. Saved verbatim. Amends `ferry-seq-mode.md`, in answer to `ferry-seq-mode-reply.md`. Paul, same day: build FROM last._

~~~~text
Amendment 1 is below and saved to the project as `claude/ferry-seq-mode-amend-1.md`. It needs no reply from Claude Code before building.

How I read "agree to all" on the two flags, so correct me if either is wrong:

- **The now tile counts up** ("BAR 3 / 12"), as in the ratified design.
- **REC stays on the SEQ tab only**, so ending a take from the SCENES tab is two taps or a transport stop.

Two points I had to settle in writing it:

- **"Also starts the lane" (A2):** I've read this as the inspector tap on the playing row only. A row start never touches the MIX panel's lane PLAY. I've asked Claude Code to say if it meant otherwise.
- **Capture into a different slot (A3):** the same rule applies whichever slot you capture into.

I also brought the "SEQ mode" artboard into line (LOOP, the picking ring, 56 pt rows, BAR | END at 96). Its logic ran without errors, but I haven't looked at it since that change.

```
SEQ MODE, amendment 1: Paul's answers to D18–D23, the real frames, and two design changes (v2 feature, dev builds only)

Amends claude/ferry-seq-mode.md (Docs/ferry-seq-mode.md), in answer to Docs/ferry-seq-mode-reply.md at b9d8e1a5. Paul agreed in chat on 2026-12-20 (Claude desktop) to all six of your recommendations, D18 to D23, as section 7 of your reply words them, and ratified §B1 and §C below. Where this text and your reply's wording of a decision differ, your reply's wording wins; report the difference.

No reply is needed before building. If anything here contradicts the code, stop and report it. Build order: the ferry's, with FROM (§A6) after §5's model and engine.

§A THE DECISIONS
A1 D18: a row whose next is itself reads "LOOP": in the list (3.4), on the NEXT pill (3.6), and as "loops" and "loop" in VoiceOver (8.1, 8.2). The ribbon keeps "∞". HOLD is the latch button only.
A2 D19: what a row's PLAY does. This replaces the last sentence of 5.6 and limits 5.2 and 5.3.
 - A row stores and writes the part's own flag only, as section 5 of your reply lists the flags.
 - A tap in the inspector that turns a part on, on the playing row, also starts the lane, as the card's button does. A row start never writes the MIX panel's lane PLAY. (Claude desktop's reading of "also starts the lane"; say if D19 meant a row start too.)
 - Nothing a row does lights a stack note, creates a second drum, touches the header masters or solos.
 - A STACK with no note lit, or a KIT with no second drum, in the row as it will play: its PLAY button draws with no lamp and an empty bar at the app's inert dim, and takes no tap. Its tokens are unchanged.
 - With the header master off the part stays silent and the button shows the card's "held by the header" look.
A3 D20 (a): a capture while a row with overrides plays. For each switch the row's start wrote and nobody has changed since, the captured scene takes the value the row's scene holds, not the row's value. Every other edit is captured as it sounds. This holds whichever slot is captured into.
A4 D21: setting a row's scene clears that row's overrides, in the same undo step. Its FROM stays, unless the new scene is the FROM's source, which clears it (6.1).
A5 D22: BAR | END is 96 wide; HOLD takes the spare width.
A6 D23 (a): build the smaller FROM now. §6 stands with these changes.
 - 6.3 is replaced: the lane brings every scene field that belongs to the lane, as 4(f) of your reply lists them, and nothing else. It plays the row's riff, key and chords. The source slot's lane is laid over the row's scene before the load is prepared, and §5's overrides are laid over that (6.5).
 - 6.4 and 6.8 are dropped: there is no second playhead, and the FROM button is drawn.
 - Lane fields that name other lanes name the row's lanes.
 - A preview while choosing FROM is the row's scene with that lane laid over, by the rules built for a scene preview.
 - A capture during such a row saves what sounds, the borrowed lane included, with A3 still applying to the row's switches.
 - The full version (the lane's own riff, key and chords) is undecided. Build nothing toward it. Paul will judge the smaller one by ear first.
 - Report the fields you add for FROM.

§B FRAMES
B1 Source wins on every frame, as section 3 of your reply has them. One change follows: a list row is 56 tall, not 59. In the 532-tall list that shows nine and a half rows, so the next row shows under the fade and the list reads as scrolling. Report how many rows show at the portrait reference; if a whole number fits exactly, say so.
B2 Your values stand: 12 padding in the SCENES grid's panel; a row's items 10 apart; the inspector, LENGTH, PLAY button and tile sizes as you computed them.
B3 Your readings stand: the token's three routing looks, at 36, with the output mutes of the row's own scene; thumbnails at a third size; a ribbon mark left out of a segment too narrow for it; NEXT naming the row the walk really plays; the riff panel's other layers unmounted and restored with it; a preview ending when the editor closes; the lane quarters still dimming on the MIX panel's lane PLAY; tests that need the audio unit in the no-page test host, pure functions in the SEQ engine files.
B4 D6 and D10's ways of closing the editor stand beside 1.3's, and so does one overlay at a time.

§C THE PICKING STATE
C1 While a row is selected, and while choosing a FROM, the SCENES grid's panel carries a 1.5 pt inner ring in text colour at the panel's own radius. It goes when the row is deselected, on the cross, or when the editor closes. It never shows with nothing selected or during a take.

§D CONFIRMED AS WRITTEN
D1 The now tile counts up: the key BAR, then the bar the row is on, then "/ 12", read as one item.
D2 REC is on the SEQ tab only. Ending a take played from the SCENES tab is two taps, or a stop of the transport.
D3 Section 5 of your reply: the baseline held in the audio unit and cleared by a hand load; the one small saved field; the names `play` and `outs`.
D4 The undo step that holds a row edit and a live edit: after its row has ended, undoing it puts back the row's value and leaves the lanes alone.
D5 The smaller readings in section 8 of your reply.

§E TESTS (replacing or adding to the ferry's)
6. List: sixteen rows of 56 in the 532-tall view (content 896); the rest as written.
19. LOOP: a row whose next is itself reads "LOOP" in the list and on the NEXT pill; "HOLD" appears only on the latch button.
20. PLAY limits: on a row whose scene has no stack note lit on lane 2, lane 2's PLAY STACK takes no tap and stores nothing. Turning a part on from the inspector never lights a note, creates a second drum or changes a header master. A row start never changes the MIX panel's lane PLAY.
21. Capture: during a row that switched lane 1's RIFF off, with lane 3's rate edited by hand, a capture into the row's own slot and into an empty slot both save lane 1's RIFF as the row's scene has it and lane 3's rate as edited.
22. New scene: setting a scene on a row with overrides clears them; one undo restores the scene and the overrides together.
23. Transport: BAR | END is 96 wide and HOLD is at least 44 at both references.
24. FROM, row start: a row on scene 5 with lane 2 from scene 7 starts. Lane 2's lane fields equal scene 7's lane 2; lanes 1, 3 and 4 equal scene 5's; the riff, key and chord grids are scene 5's; all in the one load (Router). The "edited" dot is off and REVERT returns to this state.
25. FROM, rules: setting lane 3 from scene 2 on that row replaces lane 2's FROM; choosing the row's own scene clears it; an empty source slot at the row's start plays the row's own lane.
26. FROM with overrides: on that row, PLAY off for lane 2's first part leaves it off at the row's start.
27. FROM unused: with no row using FROM, the golden output is identical to before.
28. Picking ring: present exactly while a row is selected or a FROM is being chosen.

§F ACCEPTANCE (added)
- A looping row reads LOOP.
- A row's PLAY never lights a note, creates a second drum or touches a header master.
- The smaller FROM is built: one lane per row, bringing its own lane fields over the row's riff, key and chords.
- The list shows a part row at its foot.
```
~~~~
