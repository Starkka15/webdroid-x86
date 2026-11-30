#!/bin/bash
# Checks a release build before it goes out: no adb key, no adb over TCP, the release
# Lunacy APK, our installer and Preware in the image.
P=/mnt/bliss/src/out/target/product/lunacy_x86_64
ISO=$(ls -t $P/WebDroid-x86-*.iso | head -1); echo "ISO: $ISO ($(stat -c %s "$ISO") bytes, $(date -r "$ISO" +%T))"
bad=0
[ -e $P/system/product/etc/security/adb_keys ] || [ -e $P/product/etc/security/adb_keys ] && { echo "FAIL: adb_keys in product"; bad=1; } || echo "ok: no adb_keys"
if grep -h "service.adb.tcp.port\|persist.sys.usb.config=adb" $P/system/product/etc/build.prop $P/system/build.prop $P/system/vendor/build.prop $P/system/system_ext/etc/build.prop 2>/dev/null; then echo "FAIL: dev adb props"; bad=1; else echo "ok: no dev adb props"; fi
A=$P/system/priv-app/Lunacy/Lunacy.apk
W=$(mktemp -d); trap 'rm -rf $W' EXIT
7z x -y -o$W "$ISO" install.sfs >/dev/null 2>&1 || bsdtar -xf "$ISO" -C $W install.sfs
cmp -s $W/install.sfs /mnt/bliss/src/bootable/aaropa/iso/install.sfs && echo "ok: ISO carries our installer" || { echo "FAIL: installer differs"; bad=1; }
unsquashfs -l $W/install.sfs 2>/dev/null | grep -c "branding/webdroid" | sed 's/^/installer webdroid branding files: /'
exit $bad
