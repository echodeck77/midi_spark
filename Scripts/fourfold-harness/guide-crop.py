#!/usr/bin/env python3
"""Cuts the user guide's pictures (Docs/manual/fourfold-guide/img/*.jpg) out of the screenshots that
`sh Scripts/fourfold-harness/guide-screens.sh` leaves in build/guide/shots/ (iPad Air 11-inch, landscape,
Release configuration). Frames are in upright pixels (2360 x 1640, 2 px a point) and belong to that one
layout: after a page-layout change, look at the shots and re-measure.

    python3 Scripts/fourfold-harness/guide-crop.py            # every picture
    python3 Scripts/fourfold-harness/guide-crop.py card-kit   # the named ones
"""
import os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHOTS = os.path.join(ROOT, "build/guide/shots")
OUT = os.path.join(ROOT, "Docs/manual/fourfold-guide/img")
TOOL = os.path.join(ROOT, "build/guide/guide-crop")
DEV = "/Applications/Xcode.app/Contents/Developer"

# the page's boxes on this iPad, upright pixels (x, y, w, h)
CARD = {1: (32, 382, 756, 592), 2: (802, 382, 756, 592), 3: (32, 992, 756, 592), 4: (802, 992, 756, 592)}
STRIP = {1: (48, 398, 724, 96), 2: (818, 398, 724, 96), 3: (48, 1008, 724, 96), 4: (818, 1008, 724, 96)}
GRID = (1572, 312, 758, 630)
OUTP = (1572, 956, 758, 630)
HEADER = (20, 208, 2320, 78)
TABS = (30, 312, 1530, 58)
PAGE = (0, 196, 2360, 1400)          # header down to the foot of the cards (no transport bar)
RESETS = (30, 382, 1530, 660)        # the ALL row and the two upper cards

# picture -> (shot, frame, widest it is saved, in pixels)
PICS = {
    "overview":            ("m-overview", PAGE, 1500),
    "overview-drum":       ("d-overview", PAGE, 1500),
    "header":              ("m-overview", HEADER, 1500),
    "header-drum":         ("d-overview", HEADER, 1500),
    "tabs":                ("m-tab-pool", TABS, 1200),
    "tabs-drum":           ("d-tab-pool", TABS, 1200),
    "lanestrip":           ("m-tab-riff", STRIP[1], 760),
    "lanestrip-drum":      ("d-tab-kit-layer", STRIP[1], 760),   # any drum shot holds lane 1's strip: use one with a hit sounding and a kit drum's chip in it (2026-12-27: this one)
    "harmony":             ("m-harmony", PAGE, 1300),
    "reel":                ("m-reel", PAGE, 1300),
    # MELODIC lane tabs (EUCLID is the same card in both modes)
    "card-pool-melodic":   ("m-tab-pool", CARD[1], 760),
    "card-euclid":         ("m-tab-euclid", CARD[1], 760),
    "card-riff":           ("m-tab-riff", CARD[1], 760),
    "card-stack":          ("m-tab-stack", CARD[2], 760),
    "card-velocity":       ("m-velocity-off", CARD[1], 760),
    "card-gate":           ("m-gate-rel-abs", CARD[1], 760),
    "card-fill":           ("m-fill-two", CARD[1], 760),
    "card-alt":            ("m-tab-alt", CARD[1], 760),
    "card-resets":         ("m-tab-resets", RESETS, 1200),
    # DRUM lane tabs
    "card-pool-drum":      ("d-tab-pool", CARD[2], 760),
    "card-kit":            ("d-tab-kit-layer", CARD[1], 760),
    "card-kit-layer":      ("d-tab-kit-layer", CARD[2], 760),
    "card-ratch":          ("d-tab-ratch", CARD[1], 760),       # DRUM RATCH ON THE LANES: lane 1 closed (the drum's ratchet on, the kit's off), lane 2 with the drum's settings open
    "card-ratch-open":     ("d-tab-ratch", CARD[2], 760),
    "card-fill-drum":      ("d-tab-fill-set", CARD[1], 760),
    "card-fill-pool":      ("d-fill-pool", CARD[1], 760),
    # the grid panel and the output panel
    "grid-riff":           ("m-overview", GRID, 760),
    "grid-stack":          ("m-grid-stack", GRID, 760),
    "grid-kit":            ("d-tab-fill", GRID, 760),       # the KIT grid is open in every drum shot: use one with a cell flashing
    "grid-velgate":        ("m-grid-velgate", GRID, 760),
    "out-grid":            ("m-out-grid", OUTP, 760),           # OUT GRID (2026-12-24): OUT took MUTE's place
    "out-ratch":           ("m-out-ratch", OUTP, 760),
    "out-cc":              ("m-out-cc", OUTP, 760),
    "out-cc-edit":         ("m-out-cc-edit", OUTP, 760),
    "out-scenes":          ("m-out-scenes-3", OUTP, 760),     # four are taken, 1.2 s apart: use the one whose REVERT bar reads best (the third, 2026-12-26)
}

def upright(shot):
    src = os.path.join(SHOTS, shot + ".png")
    return src if os.path.exists(src) else None

def main():
    tool_src = os.path.join(ROOT, "Scripts/fourfold-harness/guide-crop.swift")
    if not os.path.exists(TOOL) or os.path.getmtime(TOOL) < os.path.getmtime(tool_src):
        env = dict(os.environ, DEVELOPER_DIR=DEV)
        subprocess.run(["xcrun", "swiftc", "-O", tool_src, "-o", TOOL], check=True, env=env)
    wanted = sys.argv[1:] or list(PICS)
    dest = os.environ.get("GUIDE_OUT", OUT)
    os.makedirs(dest, exist_ok=True)
    for name in wanted:
        shot, (x, y, w, h), widest = PICS[name]
        src = upright(shot)
        if src is None: print("MISSING shot", shot, "for", name); continue
        subprocess.run([TOOL, src, os.path.join(dest, name + ".jpg"), str(x), str(y), str(w), str(h), str(widest)], check=True, capture_output=True)
        print(name)

if __name__ == "__main__":
    main()
