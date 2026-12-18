#!/bin/sh
# Regenerates ios/Runner/Assets.xcassets/AppIcon.appiconset from the happy mascot
# face (marketing/app_store/icon/app_icon_happy_1024.png, made by
# tool/store_art/make_store_art.py).
# Usage: make icon   (or: sh tool/app_icon/make_icons.sh)
set -eu
cd "$(dirname "$0")/../.."

WORK=build/app_icon
SET=ios/Runner/Assets.xcassets/AppIcon.appiconset
mkdir -p "$WORK"

# App Store icons must not have an alpha channel: the source is already RGB.
cp marketing/app_store/icon/app_icon_happy_1024.png "$WORK/icon_1024.png"

# Every PNG in the icon set is named Icon-App-<points>x<points>@<scale>x.png.
for f in "$SET"/Icon-App-*.png; do
  name=$(basename "$f")
  pts=$(echo "$name" | sed -E 's/Icon-App-([0-9.]+)x.*/\1/')
  scale=$(echo "$name" | sed -E 's/.*@([0-9])x\.png/\1/')
  px=$(echo "$pts * $scale" | bc | sed -E 's/\.0+$//')
  sips -z "$px" "$px" "$WORK/icon_1024.png" --out "$f" >/dev/null
  echo "$name -> ${px}px"
done
