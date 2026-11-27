#!/bin/bash
# Builds bootanimation/bootanimation.zip: WebDroid x86's boot screen. A silver moon goes through
# its phases (full, waning, new, waxing, full) above the name "WebDroid x86" in webOS's Prelude
# Light, on black, until Android has booted. Part 0 fades the full moon and the name in; part 1
# is one lunar cycle and loops. The moon is drawn here (ImageMagick -fx), nothing copied.
# Needs ImageMagick 7 and zip (WSL).
#   tools/make-bootanimation.sh [lunacy-x86 checkout]   # for the font; default ../lunacy-x86
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
FONT=${1:-$HERE/../lunacy-x86}/AndroidLuna/src/main/assets/luna/fonts/PreludeWGL-Light.ttf
[ -f "$FONT" ] || { echo "make-bootanimation: no font at $FONT" >&2; exit 1; }
cd "$HERE/bootanimation"
W=360; H=300; R=78; CX=180; CY=112   # canvas, moon radius and centre
FPS=24; IN=12; CYCLE=72              # 0.5 s fade-in, a 3 s lunar cycle
NAME="WebDroid x86"
T=$(mktemp -d); trap 'rm -rf $T' EXIT
mkdir $T/part0 $T/part1

# The name, once: Prelude Light, light grey, centred under the moon.
magick -size ${W}x${H} xc:none -font "$FONT" -pointsize 34 -fill '#d6d6d6' \
    -gravity north -annotate +0+$((CY + R + 28)) "$NAME" $T/name.png

# One phase: p 0 = new, 0.5 = full. Lit where the point is past the terminator, an ellipse of
# half-width cos(2*pi*p) of the disc's at that height; the dark side keeps a faint earthshine
# so the disc never vanishes; the lit side darkens a little toward the limb. Then a soft glow.
moon() {   # moon <p> <out.png>
    c=$(awk -v p=$1 'BEGIN{printf "%.6f", cos(2*3.14159265358979*p)}')
    wax=$(awk -v p=$1 'BEGIN{print (p < 0.5) ? 1 : 0}')
    magick -size ${W}x${H} xc:black -fx "
        qx = (i - $CX) / $R; qy = (j - $CY) / $R; qd = hypot(qx, qy);
        qdisk = min(1, max(0, (1 - qd) * $R + 0.5));
        qw = sqrt(max(0, 1 - qy*qy));
        qs = $wax ? (qx - $c*qw) : (-$c*qw - qx);
        qlit = min(1, max(0, qs * $R + 0.5));
        qsh = 0.96 - 0.22*qd*qd;
        qdisk * (0.10 + qlit * (qsh - 0.10))" \
        \( +clone -blur 0x14 -evaluate multiply 0.55 \) -compose screen -composite \
        $T/name.png -compose over -composite "$2"
}

moon 0.5 $T/full.png
for i in $(seq 0 $((IN-1))); do   # black to the full moon and the name, eased
    a=$(awk -v i=$i -v n=$IN 'BEGIN{printf "%d", 100*(1-cos(3.14159265*(i+1)/n))/2}')
    magick $T/full.png -fill black -colorize $((100-a))% $T/part0/$(printf %03d $i).png
done
for i in $(seq 0 $((CYCLE-1))); do   # full, waning, new, waxing, back to full
    p=$(awk -v i=$i -v n=$CYCLE 'BEGIN{p = 0.5 + i/n; if (p >= 1) p -= 1; printf "%.6f", p}')
    moon $p $T/part1/$(printf %03d $i).png
done
printf '%d %d %d\np 1 0 part0\np 0 0 part1\n' $W $H $FPS > $T/desc.txt
rm -f bootanimation.zip
(cd $T && zip -0 -q -r -X "$HERE/bootanimation/bootanimation.zip" desc.txt part0 part1)
echo "bootanimation.zip: $(unzip -l bootanimation.zip | tail -1)"
