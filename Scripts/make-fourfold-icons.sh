#!/bin/sh
# make-fourfold-icons.sh — put the brand's app-icon master everywhere the build reads it (Tilt swap, 2026-12-12).
# ONE source: Design/Brand/fourfold-icon-1024.png (1024 square, RGB, no alpha). It is copied to
#   • the app's single-size set      Fourfold/App/Assets.xcassets/AppIcon.appiconset/fourfold-icon-1024.png
#   • the extension's classic ladder  Fourfold/AU/AUAssets.xcassets/AppIcon.appiconset/icon-<px>.png
# (the extension needs every size — a host shows no icon for the component from a single-1024 set; AU ICON PROBE 2026-11-19).
# Run from the repo root after replacing the master; `AppIconTests` then checks sizes, alpha and that the copies match.
set -e
MASTER=Design/Brand/fourfold-icon-1024.png
APP=Fourfold/App/Assets.xcassets/AppIcon.appiconset
AU=Fourfold/AU/AUAssets.xcassets/AppIcon.appiconset
[ -f "$MASTER" ] || { echo "run from the repo root: $MASTER not found" >&2; exit 1; }
cp "$MASTER" "$APP/fourfold-icon-1024.png"
cp "$MASTER" "$AU/icon-1024.png"
for px in 20 29 40 58 60 76 80 87 120 152 167 180; do
  sips -s format png -Z "$px" "$MASTER" --out "$AU/icon-$px.png" >/dev/null
done
echo "icons written from $MASTER:"; ls "$AU" | grep -c '\.png$'
