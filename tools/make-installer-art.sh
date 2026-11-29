#!/bin/bash
# Builds the artwork of WebDroid x86's installer (installer/overlay; see installer/README.md):
#   branding/webdroid/background.png  1920x1080: webOS First Use's blue (its bg_body_p.png)
#   branding/webdroid/welcome.png     the moon over "WebDroid x86", for the Welcome page
#   branding/webdroid/logo.png, icon.png   the moon (the step bar's and the window's icon)
#   branding/webdroid/button-*.png    First Use's buttons (green, light, dark), one file per state
#   branding/webdroid/field.png, box.png   First Use's text field and box
#   /usr/share/backgrounds/webdroid.png    the live desktop: First Use's blue, the moon, the name
#   /etc/bliss/webdroid.png           the moon, for the desktop icon and the menu
#   /usr/share/fonts/truetype/prelude webOS's Prelude, as Lunacy ships it
# The moon is drawn as in make-bootanimation.sh and make-grub-art.sh. Needs ImageMagick 7 (WSL).
#   tools/make-installer-art.sh [lunacy-x86 checkout]   # default ../lunacy-x86
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
LX=$(cd "${1:-$HERE/../lunacy-x86}" && pwd)
FU=$LX/CoreApps/com.palm.app.firstuse/images
FONTS=$LX/AndroidLuna/src/main/assets/luna/fonts
[ -d "$FU" ] && [ -d "$FONTS" ] || { echo "make-installer-art: no Lunacy x86 checkout at $LX" >&2; exit 1; }
O=$HERE/installer/overlay
B=$O/usr/share/calamares/branding/webdroid
mkdir -p "$B" "$O/usr/share/backgrounds" "$O/etc/bliss" "$O/usr/share/fonts/truetype/prelude"
LIGHT=$FONTS/PreludeWGL-Light.ttf

moon() {   # moon <w> <h> <cx> <cy> <r> <phase> <glow sigma> <out.png>   (on black)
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
# A moon on black made transparent: its brightness becomes its opacity, over silver.
cutout() {   # cutout <in.png> <out.png>
    magick "$1" \( +clone -fill '#e4e4e4' -colorize 100 \) +swap -alpha off -compose copy_opacity -composite "$2"
}

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

# First Use's background, stretched to landscape (it is a soft glow, nothing to distort).
magick "$FU/bg_body_p.png" -resize '1920x1080!' "$B/background.png"

# The moon, full, with its glow; and the icons.
moon 400 400 200 200 120 0.5 22 "$T/big.png"; cutout "$T/big.png" "$T/big-a.png"
moon 128 128 64 64 52 0.5 4 "$T/m128.png"; cutout "$T/m128.png" "$B/logo.png"
magick "$B/logo.png" -resize 48x48 "$B/icon.png"
magick "$B/logo.png" -resize 64x64 "$O/etc/bliss/webdroid.png"

# Welcome page: the moon over the name, on nothing (the page shows the blue).
magick -size 720x420 xc:none \( "$T/big-a.png" -resize 300x300 \) -gravity north -geometry +0+0 -composite \
    -font "$LIGHT" -pointsize 64 -fill white -gravity south -annotate +0+20 "WebDroid x86" "$B/welcome.png"

# The live desktop.
magick "$B/background.png" \( "$T/big-a.png" -resize 360x360 \) -gravity center -geometry +0-110 -composite \
    -font "$LIGHT" -pointsize 72 -fill white -gravity center -annotate +0+130 "WebDroid x86" \
    "$O/usr/share/backgrounds/webdroid.png"

# First Use's buttons: each image holds three 48x48 states, top to bottom: normal, pressed, disabled.
for b in affirmative:next light:back dark:cancel; do
    src=$FU/bg_button_${b%%:*}.png; dst=$B/button-${b##*:}
    magick "$src" -crop 48x48+0+0 +repage "$dst.png"
    magick "$src" -crop 48x48+0+48 +repage "$dst-pressed.png"
    magick "$src" -crop 48x48+0+96 +repage "$dst-disabled.png"
done
cp "$FU/bg_field.png" "$B/field.png"
cp "$FU/bg_box.png" "$B/box.png"

for f in Prelude-Medium Prelude-Bold PreludeWGL-Light PreludeWGL-Medium; do
    cp "$FONTS/$f.ttf" "$O/usr/share/fonts/truetype/prelude/"
done
cp "$FONTS/NOTICE" "$O/usr/share/fonts/truetype/prelude/NOTICE"
echo "installer art: $(cd "$B" && ls | tr '\n' ' ')"
