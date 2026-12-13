#!/usr/bin/env python3
# LIGHT MODE PASS 1 test 1: compare two sets of appearance-captures.sh pictures.
#   python3 Scripts/fourfold-harness/appearance-compare.py <before-dir> <after-dir> [tolerance=2]
# The simulator's renderer is not bit-stable run to run: two captures of the SAME build differ by one level in one channel
# on a few hundred antialiased edge pixels per picture (measured 2026-12-13, main against main). So a pixel counts as
# DIFFERENT only when some channel moves by more than `tolerance` levels. Exit 0 = no picture has such a pixel.
import sys, os, subprocess, tempfile
a, b = sys.argv[1], sys.argv[2]; tol = int(sys.argv[3]) if len(sys.argv) > 3 else 2
t = tempfile.mkdtemp()
def load(p, n):
    o = os.path.join(t, n); subprocess.run(['sips', '-s', 'format', 'bmp', p, '--out', o], capture_output=True)
    d = open(o, 'rb').read(); off = int.from_bytes(d[10:14], 'little')
    w = int.from_bytes(d[18:22], 'little', signed=True); h = int.from_bytes(d[22:26], 'little', signed=True); bp = int.from_bytes(d[28:30], 'little') // 8
    return d[off:], w, h, bp
bad = n = 0
for name in sorted(f for f in os.listdir(a) if f.endswith('.png')):
    n += 1
    if not os.path.exists(os.path.join(b, name)): print('MISSING ', name); bad += 1; continue
    A, w, h, bp = load(os.path.join(a, name), 'a.bmp'); B, w2, h2, _ = load(os.path.join(b, name), 'b.bmp')
    if (w, h) != (w2, h2): print('SIZE    ', name); bad += 1; continue
    if A == B: continue
    row = (w * bp + 3) // 4 * 4; H = abs(h); cnt = 0; noise = 0; box = [w, 0, H, 0]; ex = None
    for y in range(H):
        ra = A[y * row:(y + 1) * row]; rb = B[y * row:(y + 1) * row]
        if ra == rb: continue
        for x in range(w):
            i = x * bp
            if ra[i:i + 3] != rb[i:i + 3]:
                if max(abs(ra[i] - rb[i]), abs(ra[i + 1] - rb[i + 1]), abs(ra[i + 2] - rb[i + 2])) > tol:
                    cnt += 1; yy = y if h < 0 else H - 1 - y
                    box = [min(box[0], x), max(box[1], x), min(box[2], yy), max(box[3], yy)]
                    if ex is None: ex = (x, yy, ra[i:i + 3][::-1].hex(), rb[i:i + 3][::-1].hex())
                else: noise += 1
    if cnt: print(f'DIFFERS  {name}  {cnt} px beyond ±{tol} (x {box[0]}–{box[1]}, y {box[2]}–{box[3]}; first {ex}); {noise} px of render noise'); bad += 1
print(f'{n} pictures compared, {bad} differ beyond ±{tol}')
sys.exit(1 if bad else 0)
