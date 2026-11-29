#!/bin/bash
# Builds preinstall/org.webosinternals.preware_<version>_all.ipk from Preware's own source
# (https://github.com/webos-internals/preware), unchanged. WebDroid x86 ships it in
# /system/etc/webdroid/preinstall, and Lunacy x86 installs it once as an ordinary package.
#
#   tools/build-preware.sh [path to a preware clone]   (default /mnt/h/_reference/preware)
#
# Only line endings change: a clone made on Windows has CRLF, and Preware's scripts need LF,
# as in the packages webOS Internals published. Run it in WSL.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-/mnt/h/_reference/preware}/source
[ -f "$SRC/appinfo.json" ] || { echo "no Preware source at $SRC" >&2; exit 1; }
VERSION=$(sed -n 's/.*"version"[^"]*"\([^"]*\)".*/\1/p' "$SRC/appinfo.json" | head -1)
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
APP=$W/data/usr/palm/applications/org.webosinternals.preware
mkdir -p "$APP" "$W/ctl"
(cd "$SRC" && tar --exclude=./src --exclude=./control --exclude='*.arm' --exclude='*.i686' -cf - .) | tar -xf - -C "$APP"
cp "$SRC/control/postinst" "$SRC/control/prerm" "$W/ctl/"
find "$W/ctl" "$W/data" -type f \( -name postinst -o -name prerm -o -name '*.js' -o -name '*.json' \
    -o -name '*.html' -o -name '*.css' -o -name '*.sh' -o -name '*.script' \) -exec sed -i 's/\r$//' {} +
cat > "$W/ctl/control" <<C
Package: org.webosinternals.preware
Version: $VERSION
Section: System Utilities
Architecture: all
Maintainer: WebOS Internals
Description: Preware
C
tarball() { tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 "$@"; }
(cd "$W/ctl" && tarball -czf ../control.tar.gz ./control ./postinst ./prerm)
(cd "$W/data" && tarball -czf ../data.tar.gz ./usr)
echo 2.0 > "$W/debian-binary"
rm -f "$HERE"/preinstall/org.webosinternals.preware_*.ipk
OUT="$HERE/preinstall/org.webosinternals.preware_${VERSION}_all.ipk"
(cd "$W" && ar rc "$OUT" debian-binary control.tar.gz data.tar.gz)
echo "built $(basename "$OUT")"
