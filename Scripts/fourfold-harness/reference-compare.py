#!/usr/bin/env python3
# FOURFOLD MINI ferry (2026-12-25) §9 test 2: are Fourfold's reference pictures the same before and after a change?
#   python3 Scripts/fourfold-harness/reference-compare.py <after-dir> <before-dir> [<another run of the same before build> …]
# Two runs of ONE build are not the same to the pixel: a few antialiased tiles (the VELOCITY and GATE grid buttons) land a few levels apart, and the system's home indicator fades as it likes (measured 2026-12-25:
# 12 of 86 pictures). So a pixel is a DIFFERENCE only when it is more than 2 levels (in any channel) from what EVERY before run shows there, and the strip under the page that holds the home indicator is left out.
# An edge that shows its other look only now and then needs more runs of the before build: reference-captures.sh with ONLY=<those pictures> TIMES=8, then give this script each of the numbered folders too.
# Settings' CLOCK tab shows the app's process number in debug builds (`varies`, in pixels): that is left out.
# Exit 0 = every picture is there and none has such a pixel.
import sys, os, subprocess, tempfile, atexit, shutil
after, befores, tol = sys.argv[1], sys.argv[2:], 2
varies = {'port-settings-clock.png': (1220, 1310, 1905, 1940)}
t = tempfile.mkdtemp()
atexit.register(shutil.rmtree, t, True)   # 12 MB a picture and run: left behind, ninety comparisons in a row filled the iMac's disk (2026-12-26)
def load(p, n):
    o = os.path.join(t, n); subprocess.run(['sips', '-s', 'format', 'bmp', p, '--out', o], capture_output=True)
    d = open(o, 'rb').read(); off = int.from_bytes(d[10:14], 'little')
    return d[off:], int.from_bytes(d[18:22], 'little', signed=True), int.from_bytes(d[22:26], 'little', signed=True), int.from_bytes(d[28:30], 'little') // 8
names = sorted({f for d in befores for f in os.listdir(d) if f.endswith('.png')})
bad = 0
for extra in sorted(f for f in os.listdir(after) if f.endswith('.png') and f not in names): print('NEW      ', extra, '(no picture before)')
for name in names:
    if not os.path.exists(os.path.join(after, name)): print('MISSING  ', name); bad += 1; continue
    A, w, h, bp = load(os.path.join(after, name), 'after.bmp')
    Bs = [load(os.path.join(d, name), f'b{i}.bmp') for i, d in enumerate(befores) if os.path.exists(os.path.join(d, name))]
    if any((b[1], b[2]) != (w, h) for b in Bs): print('SIZE     ', name); bad += 1; continue
    if any(b[0] == A for b in Bs): continue
    row, H, cnt, box, ex = (w * bp + 3) // 4 * 4, abs(h), 0, [w, 0, abs(h), 0], None
    for y in range(H):
        up = y if h < 0 else H - 1 - y                                     # the row counted from the top
        ra = A[y * row:(y + 1) * row]; rbs = [b[0][y * row:(y + 1) * row] for b in Bs]
        if ra in rbs: continue
        for x in range(w):
            if up >= H - 30 and 0.3 * w < x < 0.7 * w: continue            # the home indicator with its ends (15 pt, below the page)
            v = varies.get(name)
            if v and v[0] <= x < v[1] and v[2] <= up < v[3]: continue
            i = x * bp; p = ra[i:i + 3]
            if not any(all(abs(p[c] - rb[i + c]) <= tol for c in range(3)) for rb in rbs):
                cnt += 1; box = [min(box[0], x), max(box[1], x), min(box[2], up), max(box[3], up)]
                if ex is None: ex = (x, up, p[::-1].hex(), [rb[i:i + 3][::-1].hex() for rb in rbs])
    if cnt: print(f'DIFFERS   {name}  {cnt} px (x {box[0]}–{box[1]}, y {box[2]}–{box[3]}; first {ex})'); bad += 1
print(f'{len(names)} pictures compared with {len(befores)} run(s) of the build before: {bad} differ')
sys.exit(1 if bad else 0)
