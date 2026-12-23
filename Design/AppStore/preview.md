# App preview: recording and editing

For Paul to record and edit. It can follow 1.1.0 later; it doesn't hold the release up.

## Recording set-up
- **Build:** 1.1.0 (18) from TestFlight, as it is. TOUCH MARKS is in it, SEQ isn't, and no other development control shows. SCENES is part of the app and can be on screen.
- **Touch marks:** settings (the cog), CLOCK, TOUCH MARKS, ON. Turn it off again afterwards.
- **App:** the standalone Fourfold, so nothing but Fourfold is on screen. Turn on Do Not Disturb.
- **Shape:** the preview frame is 4:3. A 13-inch iPad fills it. An 11-inch iPad records a wider picture, so the converter adds thin bars top and bottom, or trims the sides with `--crop`. Keep anything important away from the left and right edges if you plan to crop.
- **Sound:** previews start muted, so every shot has to work without it.

## Shots (27 seconds)
| Time | On screen | Caption |
|---|---|---|
| 0–6 s | Four lanes already running. One stroke draws a riff on the grid, and all four play it | Draw one riff, play it four ways |
| 6–12 s | Empty lanes. One drag fills lane 1, then lanes 2 to 4 in turn | Drag up for more notes, slide to move them |
| 12–17 s | Taps on the STACK grid | Add chords on the same rhythm |
| 17–24 s | A drum session, kit drums tapped in and out | Four drum lanes, a kit behind each |
| 24–27 s | The full melodic screen, all lanes moving | (none) |

**Poster frame:** the last shot, at about 25 seconds.

Before the first shot, give lanes 3 and 4 some hits: a new session starts with none on them, and all four lanes should be running. Before the second, set all four lanes to 0 hits.

## Apple's limits
15 to 30 seconds · 1600 × 1200 · 30 frames a second at most · H.264 at 10 to 12 Mbps · stereo AAC at 256 kbps · 500 MB at most. Footage from inside the app only, with no hands filmed. Touch marks and captions are allowed.

## Convert and check
From the repo's folder:
```
Scripts/appstore/preview.swift convert ~/Desktop/edited.mov ~/Desktop/fourfold-preview.mp4
```
It prints each limit with what it found. Add `--crop` to fill the frame. To check a file made another way:
```
Scripts/appstore/preview.swift check ~/Desktop/fourfold-preview.mp4
```
The recording is never cut or stretched. Trim it to between 15 and 30 seconds before converting.
