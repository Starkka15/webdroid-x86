#!/bin/bash
# Builds grub/: WebDroid x86's artwork for the ISO's GRUB menu, in place of BlissOS's.
#   background.png  1920x1080: the silver moon and "WebDroid x86" above the menu, on black
#   blissos.png     32x32: the moon, the menu entries' icon (GRUB's --class blissos looks the
#                   icon up by that name, so the file keeps it)
# lunacy-rom-build.sh copies them over the downloaded theme (vimix-white-1080p) after lunch.
# The moon is drawn as in make-bootanimation.sh. Needs ImageMagick 7 (WSL). GRUB reads only
# 8-bit RGB/RGBA PNGs ("png: color type not supported" otherwise), hence PNG24:/PNG32:.
#   tools/make-grub-art.sh [lunacy-x86 checkout]   # for the font; default ../lunacy-x86
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
FONT=${1:-$HERE/../lunacy-x86}/AndroidLuna/src/main/assets/luna/fonts/PreludeWGL-Light.ttf
[ -f "$FONT" ] || { echo "make-grub-art: no font at $FONT" >&2; exit 1; }
mkdir -p "$HERE/grub" && cd "$HERE/grub"

moon() {   # moon <w> <h> <cx> <cy> <r> <phase> <glow sigma> <out.png>
    c=$(awk -v p=$6 'BEGIN{printf "%.6f", cos(2*3.14159265358979*p)}')
    wax=$(awk -v p=$6 'BEGIN{print (p < 0.5) ? 1 : 0}')
    magick -size ${1}x${2} xc:black -fx "
        qx = (i - $3) / $5; qy = (j - $4) / $5; qd = hypot(qx, qy);
        qdisk = min(1, max(0, (1 - qd) * $5 + 0.5));
        qw = sqrt(max(0, 1 - qy*qy));
        qs = $wax ? (qx - $c*qw) : (-$c*qw - qx);
        qlit = min(1, max(0, qs * $5 + 0.5));
        qsh = 0.96 - 0.22*qd*qd;
        qdisk * (0.10 + qlit * (qsh - 0.10))" \
        \( +clone -blur 0x$7 -evaluate multiply 0.55 \) -compose screen -composite "$8"
}

# The menu box starts at 30% (324 px): the moon and the name sit above it.
moon 1920 1080 960 120 72 0.5 18 background.png
magick background.png -font "$FONT" -pointsize 44 -fill '#d6d6d6' -gravity north \
    -annotate +0+222 "WebDroid x86" -depth 8 PNG24:background.png

# The icon: a waxing gibbous moon, transparent around it.
moon 32 32 16 16 13.5 0.38 0.01 icon.png
magick icon.png \( +clone -fx "hypot(i-16,j-16) < 14.5 ? 1 : 0" \) -alpha off -compose copy_opacity -composite -depth 8 PNG32:blissos.png
rm -f icon.png
echo "grub/: $(ls)"
