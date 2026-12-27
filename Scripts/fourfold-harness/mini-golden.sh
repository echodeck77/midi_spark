#!/bin/bash
# FOURFOLD MINIS (ferry 2026-12-27) §12 test 2: THE MINIS PLAY FOURFOLD'S DOCUMENTS. Every golden document of a Mini's mode, in that Mini against Fourfold playing the document as the Mini takes it in (8.3, 9.3); and the ones the Mini
# takes in unchanged against golden.txt itself.
#   bash Scripts/fourfold-harness/mini-golden.sh [melodic] [drums]          (both, without a word; about 8 minutes a run, two runs a mode)
set -e
cd "$(dirname "$0")/../.."
KEEP=build/mini-golden; mkdir -p $KEEP; BAD=0
for M in ${@:-melodic drums}; do
  if [ -z "$COMPARE_ONLY" ]; then                                        # COMPARE_ONLY=1 reads the four outputs kept in build/mini-golden again
  bash Scripts/fourfold-harness/run.sh --golden --as=$M > $KEEP/fourfold-$M.log 2>&1; cp build/fourfold-harness/golden.txt $KEEP/fourfold-$M.txt
  MINI=$M bash Scripts/fourfold-harness/run.sh --golden > $KEEP/mini-$M.log 2>&1; cp build/fourfold-harness-mini-$M/golden.txt $KEEP/mini-$M.txt
  fi
  python3 - $M $KEEP/fourfold-$M.txt $KEEP/mini-$M.txt Scripts/fourfold-harness/golden.txt <<'PY' || BAD=1
import re, sys
mode, f, m, g = sys.argv[1:]
def read(p): return [l.rstrip() for l in open(p, errors='replace') if l.startswith('GOLDEN ') and not re.match(r'GOLDEN( [A-Z]+)? ALL:', l)]
tag = re.compile(r' \[(as saved|taken in|other mode)\]$')
ours, mini, pin = read(f), read(m), set(read(g))
# The product's own load must have taken a preset in before the harness looks: "taken in" there would mean the load left it to the harness.
late = [l for l in open(m, errors='replace').read().split('GOLDEN ALL:')[0].splitlines() if l.startswith('GOLDEN ') and l.rstrip().endswith('[taken in]') and not l.startswith('GOLDEN (default)')]
def key(l): return tag.sub('', l)
kinds = {}
for l in ours: kinds.setdefault((tag.search(l) or [None, 'untagged'])[1], []).append(key(l))
mine = [key(l) for l in ours if not l.endswith('[other mode]')]; theirs = [key(l) for l in mini if not l.endswith('[other mode]')]
off = [l for l in kinds.get('as saved', []) if l not in pin]
diff = [(a, b) for a, b in zip(mine, theirs) if a != b]
print(f"MINI GOLDEN {mode}: {len(mine)} documents of its mode, {len(kinds.get('as saved', []))} taken in as saved, {len(kinds.get('taken in', []))} changed as they are taken in, {len(kinds.get('other mode', []))} of the other mode")
for a, b in diff[:20]: print('  DIFFERS\n   Fourfold', a, '\n   the Mini', b)
for l in late[:20]: print('  NOT TAKEN IN BY THE LOAD', l)
for l in off[:20]: print('  NOT AS IN golden.txt', l)
ok = mine and len(mine) == len(theirs) and not diff and not off and not late and 'untagged' not in kinds
print(f"MINI GOLDEN {mode}: {'PASS' if ok else 'FAIL'}"); sys.exit(0 if ok else 1)
PY
done
exit $BAD
