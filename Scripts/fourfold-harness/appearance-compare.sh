#!/bin/bash
# LIGHT MODE PASS 1 test 1: are two sets of appearance-captures.sh pictures identical, pixel for pixel?
#   sh Scripts/fourfold-harness/appearance-compare.sh <before-dir> <after-dir>      exit 0 = identical
A=$1; B=$2; T=$(mktemp -d); bad=0; n=0
for f in "$A"/*.png; do
  name=$(basename "$f"); n=$((n+1))
  [ -f "$B/$name" ] || { echo "MISSING  $name"; bad=$((bad+1)); continue; }
  cmp -s "$f" "$B/$name" && continue
  sips -s format bmp "$f" --out "$T/a.bmp" > /dev/null 2>&1; sips -s format bmp "$B/$name" --out "$T/b.bmp" > /dev/null 2>&1
  d=$(cmp -l "$T/a.bmp" "$T/b.bmp" 2>/dev/null | wc -l | tr -d ' ')
  [ "$d" = 0 ] || { echo "DIFFERS  $name  ($d bytes)"; bad=$((bad+1)); }
done
rm -rf "$T"
echo "$n pictures compared, $bad differ"
[ "$bad" = 0 ]
