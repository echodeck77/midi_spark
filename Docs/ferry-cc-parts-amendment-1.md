# FERRY: CC PARTS, AMENDMENT 1 (as pasted, 2026-12-29)

Pasted by Paul on 2026-12-29 with its cover note. The cover note is kept first, word for word, because it gives the reasons; the ferry itself is the block after it. Audit against this raw text, not a paraphrase.

## The cover note (to Paul, from the session that wrote the amendment)

Claude Code's report leaves four decisions with you. I'm checking them against the earlier ferries, along with a couple of things in it that caught my eye.

Two more checks. One is where the "neither reads as both" rule came from. The other is a test you could run on your own Volca FM, because it takes velocity as a CC and would show up a late one.

**The build did what the ferry asked, and every saved session it tested sends the same MIDI as before.** I wouldn't merge it yet: it hasn't been tried on an iPad, and a few small things need fixing. This is how I'd answer its four questions:

1. **Should every slot send before its note, or only new ones?** Only new ones. Today's slots already go out before their own lane's notes. They're only behind another lane's note that starts at the same moment on the same output. You're unlikely to hear that, and changing it would break your rule about saved sessions.
2. **Should every trace show the bar that's playing?** Yes. It's only drawing, and any other bar shows values the slot isn't sending.
3. **Should picking RIFF or DRUM move a slot to the new order?** Yes. You changed that slot, so your rule allows it.
4. **What about the three narrowest windows?** Put the header on two lines. The report only mentions the header, but by my sums the six VALUE words and the sliders don't fit at 190 wide either, so the text below covers those too.

I've added two corrections:

- **Fills:** a KIT slot now fires on a fill's hits. I read that as all of them, but it should only be the fill drums set to KIT.
- **Light mode:** the eight faint lines behind RIFF and STACK came out lighter than the tile. They should be darker, like the other lines.

**Try these before you merge:**

- **Volca FM:** set CC 41 from 1 RIFF, VALUE on VEL and HOLD at 100, with one tall VEL column. An accent reaches that synth as CC 41, and one sent too late shows up a note later, so you'll hear at once if the order is wrong.
- **A reverb send in AUM, from a KIT:** learn it by dragging HIGH while stopped, then play a fill.
- **The header:** every gap is down to 5 pt at the released size. I haven't seen the pictures it sent you.

It couldn't check the website, so I did: the one line there about CCs still holds.

**Separately, GAP can't play on its own.** You ratified that in November, but with NOTE and REST both off, the app plays both. Your guide describes GAP as an extra on top of them. For now, turn NOTE off and leave REST and GAP on, which gives you gaps only if the riff has no rests. The text asks Claude Code to report on this, not change it.

If you agree, paste this in. Tell me when it's sent, or what you'd change, and I'll save it to the project as amendment 1.

## The ferry

```text
FERRY: CC PARTS, AMENDMENT 1: Paul's answers to your four questions, two corrections, and what is left before the merge

From Paul, 2026-12-29, after your report on feature/cc-parts at c2a056d2. Build it on the same branch. Everything in CC PARTS and in your report that isn't named here stands. Read it literally. Where source disagrees, source wins; report it.

THE RULE ABOVE ALL OTHERS stands: every session, preset and scene saved before CC PARTS sends exactly the MIDI it sends now. Merge nothing and ship nothing until Paul says.

§1 PAUL'S ANSWERS (record them in the status log)
1.1 Order: only a slot that stores a part or a walk value sends ahead of its note. Every other slot keeps today's order.
1.2 Trace: every slot's trace shows the bar that is playing, on the page and on the rows, old slots included; when stopped, the first bar. It is drawing only. Redraw a trace when its bar or its settings change, not on every frame.
1.3 Picking a RIFF or DRUM tile stores the part, as built, so that slot takes the new order.
1.4 Narrow windows: where the header doesn't fit on one line, it takes two, 5 apart, both from the leading edge. First back, power and the stepper; then ON, the output's tile and FROM's tile. The trace, or the picker, starts under the second line.
1.5 Check VALUE and the sliders at those widths too. By my sums, at 190 wide a VALUE segment gets about 29 and CLIMB needs about 36, and a slider's bar gets about 7.
 - Where a VALUE word doesn't fit its segment, VALUE takes two rows of three; on DRUM, three and then two.
 - Where a slider's bar would be under 40, its name and value go on a line above it, so that the bar gets the whole column.
 - Take the height from the trace, never under 52. If the page still doesn't fit, report the window and leave it.
 No text gets smaller. Wider windows don't change.

§2 CORRECTIONS
2.1 Fills: a KIT slot fires only on the fill's notes that go out as the kit. Each of the fill pool's four drums, and LAND, has a source, DRUM or KIT. If this is already what it does, say so. A DRUM slot follows the lane's hits as today, fills included.
2.2 Light mode: the eight rank lines must be darker than the trace's tile and fainter than the four level lines, as in dark mode, where they sit about 40% of the way from the tile to the level lines. With a tile of #D5D8DF that is about #CACED6.

§3 BEFORE THE MERGE
3.1 Tests for §1 and §2: old slots' traces equal what they send over 32 bars; frames at all 20 layouts, with nothing past an edge; a fill with two drums from DRUM and two from KIT.
3.2 A test for each fix your review led to that has none, or the reason it can't have one.
3.3 Rewrite FourfoldScreenshotTests.testTheCCTrace for 1.2.
3.4 The full UI test round you couldn't run. Then test 1, golden at the four sizes and the allocation audit again, on the last commit.
3.5 Pictures in dark and light: the page, the picker and the rows, at the released panel and in the three narrow windows.

§4 REPORT ONLY: GAP ON ITS OWN
You found that a stack with neither NOTE nor REST reads as both, so GAP can't play alone. Paul ratified GAP alone on 22 November (STACK WHEN): "With only GAP on, the stack plays on every step the lane doesn't hit, and never on a hit." Change nothing. Tell me with file:line: where this is decided and whether it was on purpose; what the WHEN row shows when NOTE and REST are both turned off; and how GAP alone could be stored without changing how any saved session plays.

§5 REPORT BACK (in your reply)
1. Test 1's result first.
2. What 2.1 did before.
3. The three narrow windows: their sizes, and what fits now.
4. §4's answers.
5. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: the order for slots that store neither field; the guide, the website and the App Store, which change when this ships; GAP itself; anything not named here. Update the status log and pending tasks on the branch.
```
