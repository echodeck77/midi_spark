# FERRY: PAGE HEIGHT (raw text, from Paul 2026-12-24)

The page always fills the view it is in; it never stays squashed after a session loads. What was found and built: `Docs/euclideous-status-log.md`, 2026-12-24 "PAGE HEIGHT". Where this text and the code disagreed is listed there.

---

FERRY: PAGE HEIGHT: the page always fills the view it is in; it never stays squashed after a session loads

Bug report from Paul, 2026-12-24, in chat, with a screenshot from AUM. This is a find-and-fix ferry: reproduce first, then fix. Names come from earlier ferries and may be old; search for them, don't trust them. Where source disagrees with this text, source wins; report each difference. Do not guess; report.

Branch: fix/page-height. The build in the screenshot has the OUT tab, so branch from main if main has OUT GRID, otherwise from the branch that build came from; say which. Push it; merge nothing and ship nothing until Paul says. Don't touch the 1.1.0 build in submission, but find out whether it has this bug and put that first in your reply.
Can run beside LOADED LANES PLAY (claude/ferry-load-silent-lane.md). No engine files here.

WHAT PAUL SAW
Sometimes the page loads looking wrong. He suspects the shape of the window when AUM loads.

WHAT THE SCREENSHOT SHOWS (iPad, landscape, 1210 × 834 pt; measured from the image, in pt)
- Fourfold's background fills a view of 1190 × 726, the landscape reference size. The view itself has the right size.
- The page inside it has the right width (its panels end 16 from the right edge) and the wrong height: the last panel ends 314 below the view's top, and the 412 below that is empty.
- With the 16 margin, the page was laid out for a height of about 330. About 396 is missing.
- Lane cards are 103 tall and the right-hand panels 121. The riff grid's rows are lines, its rank numbers 1 to 8 sit on top of each other, and OUT's emitter tokens overlap.
- It is the FULL layout at 1×. A page really given 330 of height should have gone to COMPACT or been scaled to fit.

§1 FIND IT (report with file:line)
1.1 Every place a size is read on the way from the host's view to the panels: the view controller, the hosting controller, GeometryReaders, the page function, the size class, the scale. For each: when it is read, whether it is kept, and what makes it read again.
1.2 Leads, most likely first. Confirm or rule out each:
 (a) The on-screen keyboard. SwiftUI shrinks a hosted page by the keyboard's height. Right width with only height missing is what that looks like, and 396 (412 from the screen's bottom edge) is in the region of an iPad's landscape keyboard; check the real figure. AUM shows a keyboard when a session is named or searched for. Developers report the space staying reserved after the keyboard has gone: developer.apple.com/forums/thread/804413 (iOS 26, with certain motion settings) and /847540 (iOS 27, when a hosting controller reappears).
 (b) A height read while AUM first shows the plug-in in a smaller window, and kept when the window grows.
 (c) A resize that arrives while the view is off screen or before it is in a window, and is dropped.
1.3 Why the page stayed FULL at 1×: either COMPACT and scale-to-fit aren't in this build, or the size class and the frames use different sizes. If they differ, that is a fault too.
1.4 Reproduce it in the render harness or the simulator before changing anything. If you can't, build §2 anyway, since the page should obey it whatever the cause, and say plainly that the cause isn't proven.

§2 THE RULE
2.1 One size. The page, its size class and its scale all come from one value: the view's current bounds, less any real safe-area inset (screen edges and corners). Nothing keeps its own copy.
2.2 The keyboard never changes that size, whether Fourfold, AUM or another app raised it. The page may be covered by the keyboard; it is never squashed by it.
2.3 Text entry: list every text field in Fourfold and what keeps it above the keyboard today. One that 2.2 would leave covered moves only its own sheet or overlay, never the page.
2.4 Every change of bounds lays the page out again, including one that arrives while the view is hidden. When the view appears, it lays out from its bounds at that moment.
2.5 With a zero or not-yet-known size, draw the background only.
2.6 A size that really is small behaves as built: COMPACT, then scale to fit.
2.7 Resizing never changes the document, the undo stack, the selected tab or lane, or an open overlay.
2.8 At both references, 1190 × 726 and 814 × 1102, the page looks exactly as it does today. No control, colour, label or size changes anywhere.
2.9 Diagnostics: the existing view-size log line and info.json gain the size the page was laid out for. If it differs from the view for more than a second, log one line with both sizes and the safe-area insets.

§3 TESTS
1. Created at 1190 × 330, then given 1190 × 726: the image equals one rendered fresh at 1190 × 726.
2. The same starting from 0 × 0, from 600 × 400 and from portrait.
3. The same with the resize arriving while the view is off screen, then shown.
4. Keyboard shown and hidden while the page is on screen, shown while it is off screen, and hidden while it is off screen: the page keeps its full size throughout and afterwards. Run it with iOS's Reduce Motion and Prefer Cross-Fade Transitions both on, and both off.
5. At least 500 random sequences of resize, rotate, hide, show, keyboard up and keyboard down: the last frame equals a fresh render at the last size. Failures print a seed.
6. The size class, the scale and the frames are given the same size on every pass.
7. Every text field stays visible while typing, in landscape and portrait.
8. Images at both references, and in COMPACT at 900 × 600, are identical before and after.
9. The standalone app passes 4 and 5. Existing tests pass; list any you change, with why.

§4 ACCEPTANCE (check each against this text before calling it done)
- However AUM opens, resizes or restores the plug-in, the page fills its view.
- The keyboard never squashes the page, and no text field is hidden behind it.
- A view that really is small still gets COMPACT or scaling.
- Nothing looks different at a size that worked before.
- The branch is pushed, not merged and not shipped.

§5 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md)
- In AUM: rename or search for a session with the on-screen keyboard, load it, open Fourfold. The page fills the view. Repeat ten times.
- Open Fourfold in a small AUM window, go full screen and back, and rotate with the plug-in closed and open.

§6 REPORT BACK (in your reply)
1. Whether 1.1.0 has the bug.
2. The cause, proven or not, with the size each reader had when it failed.
3. Each lead in 1.2 confirmed or ruled out, and the answer to 1.3.
4. The text fields in 2.3 and how each stays visible.
5. Anything in this spec that contradicted the code, and the branch's last commit.

Out of scope: redesigning any layout; COMPACT's contents; iPhone; the engine; anything not named here. When done, update the status log and pending tasks on the branch.
