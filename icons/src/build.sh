#!/bin/bash
# Render the menu art: NAME.svg to ../NAME-mask.png (white line art, brightness
# as alpha, tinted by DeviceIcon.qml) and, where the device has red, a
# matching ../NAME-accent.png. Needs rsvg-convert and ImageMagick.
set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
echo '.accent{visibility:hidden!important}' >"$work/mask.css"
echo '*{visibility:hidden!important}.accent{visibility:visible!important}' >"$work/accent.css"
for svg in *.svg; do
  name=${svg%.svg}
  rsvg-convert --keep-aspect-ratio -w 512 -h 512 -b black -s "$work/mask.css" "$svg" -o "$work/mask.png"
  magick "$work/mask.png" -alpha off -colorspace gray -write mpr:a +delete \
    mpr:a -fill white -colorize 100 mpr:a -compose CopyOpacity -composite -strip "PNG32:../$name-mask.png"
  if grep -q 'class="accent"' "$svg"; then
    rsvg-convert --keep-aspect-ratio -w 512 -h 512 -s "$work/accent.css" "$svg" -o "../$name-accent.png"
  fi
done
