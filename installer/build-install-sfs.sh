#!/bin/bash
# Makes WebDroid x86's installer system (the ISO's install.sfs) from BlissOS's: unpacks it, lays
# installer/overlay over it, renames what BlissOS's own files call BlissOS, and packs it again.
# lunacy-rom-build.sh runs it after lunch, on the install.sfs bootable/aaropa/download.sh fetched.
# Running it again on its own output gives the same result. Needs sudo (the image's files belong
# to root and other system users) and squashfs-tools.
#   installer/build-install-sfs.sh <install.sfs in> <install.sfs out>
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
IN=$(realpath "$1"); OUT=$(realpath -m "$2")
[ -f "$IN" ] || { echo "build-install-sfs: no $IN" >&2; exit 1; }
W=$(mktemp -d /tmp/webdroid-sfs.XXXXXX)
trap 'sudo rm -rf "$W"' EXIT
R=$W/root

sudo unsquashfs -q -no-progress -d "$R" "$IN"

# Ours, owned by root like the rest; scripts made runnable (git on Windows drops the bit).
sudo cp -r --no-preserve=ownership,mode "$HERE/overlay/." "$R/"
sudo chown -R root:root "$R/root" "$R/usr/share/calamares/branding/webdroid" "$R/usr/share/fonts/truetype/prelude"
sudo chmod 0755 "$R/usr/bin/aaropa-calamares" "$R/usr/bin/webdroid-probe"
sudo chmod 0644 "$R/root/Desktop/"*.desktop

# BlissOS's files that name it, edited where they are (so a newer BlissOS download still takes).
C=$R/usr/share/calamares
sudo sed -i 's/^branding: .*/branding: webdroid/' "$C/settings.conf"
# the installed system's boot menu entries, as the ISO's (lunacy-rom-build.sh, bootable/aaropa)
sudo sed -i 's/^TITLE="BlissOS .*/TITLE="WebDroid x86"/' "$C/scripts/10_blissos" "$C/scripts/refind-conf"
sudo sed -i 's/^efiBootloaderId: .*/efiBootloaderId: "WebDroid"/' "$C/modules/bootloader.conf"
sudo sed -i 's/GRUB_DISTRIBUTOR=BlissLabs/GRUB_DISTRIBUTOR=WebDroid/' "$R/usr/lib/x86_64-linux-gnu/calamares/modules/bootcfg/main.py"
# the Welcome page: no release-notes or known-issues links of BlissOS's
sudo sed -i -e 's/^showKnownIssuesUrl: .*/showKnownIssuesUrl:     false/' "$C/modules/welcome.conf"
# the desktop shows ours
sudo rm -f "$R/usr/share/backgrounds/blissified_09.png"

# Prelude known to fontconfig before the first start.
sudo chroot "$R" /usr/bin/fc-cache -f >/dev/null 2>&1 || true

sudo mksquashfs "$R" "$W/install.sfs" -comp zstd -b 131072 -noappend -quiet -no-progress -xattrs
sudo chown "$(id -u):$(id -g)" "$W/install.sfs"
cp -f --remove-destination "$W/install.sfs" "$OUT"
echo "build-install-sfs: $OUT ($(du -h "$OUT" | cut -f1))"
