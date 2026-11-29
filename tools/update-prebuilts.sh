#!/bin/bash
# Copies the x86_64 Lunacy APK and the keyboard from Lunacy x86 into prebuilt/.
#   tools/update-prebuilts.sh [--release] [lunacy repo]   # default ../lunacy-x86 (H:\lunacy-x86)
# Development builds take the debug APKs in out/. --release takes the release APKs from the
# Gradle outputs: no dev intents (install, sh, rawsh), which a public ISO must not have.
# The ROM build re-signs both with the platform key, so debug or unsigned builds are fine.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
RELEASE=no; [ "${1:-}" = --release ] && { RELEASE=yes; shift; }
LUNACY=${1:-$HERE/../lunacy-x86}
pick() { for f in "$@"; do [ -f "$f" ] && { echo "$f"; return; }; done; return 1; }
if [ $RELEASE = yes ]; then
    SHELL_APK=$(pick "$LUNACY"/AndroidLuna/build/outputs/apk/x86_64/release/AndroidLuna-x86_64-release-unsigned.apk) ||
        { echo "update-prebuilts: no release AndroidLuna APK (gradlew :AndroidLuna:assembleX86_64Release)" >&2; exit 1; }
    KBD_APK=$(pick "$LUNACY"/LunaKeyboard/build/outputs/apk/release/LunaKeyboard-release-unsigned.apk) ||
        { echo "update-prebuilts: no release LunaKeyboard APK (gradlew :LunaKeyboard:assembleRelease)" >&2; exit 1; }
else
    SHELL_APK=$(pick "$LUNACY"/out/AndroidLuna-x86_64-debug.apk) ||
    { echo "update-prebuilts: no AndroidLuna-x86_64 APK in $LUNACY/out" >&2; exit 1; }
    KBD_APK=$(pick "$LUNACY"/out/LunaKeyboard-debug.apk) ||
    { echo "update-prebuilts: no LunaKeyboard APK in $LUNACY/out" >&2; exit 1; }
fi
cp "$SHELL_APK" "$HERE/prebuilt/AndroidLuna-x86_64.apk"
cp "$KBD_APK" "$HERE/prebuilt/LunaKeyboard.apk"
# Lunacy execs some of its native libraries (Node, busybox, qemu), so they must be real files
# in /system/priv-app/Lunacy/lib/x86_64: PackageManager never extracts a bundled system app's
# libs, and AOSP keeps "@lib/..." JNI entries inside the APK. Split them out for Android.mk and
# drop them from the APK (the ROM build re-signs it with the platform key).
rm -rf "$HERE/prebuilt/lib"
unzip -q -o "$HERE/prebuilt/AndroidLuna-x86_64.apk" 'lib/x86_64/*' -d "$HERE/prebuilt"
zip -q -d "$HERE/prebuilt/AndroidLuna-x86_64.apk" 'lib/*'
echo "prebuilt/lib/x86_64: $(ls "$HERE/prebuilt/lib/x86_64" | tr '\n' ' ')"
( cd "$LUNACY" && git -c safe.directory="$LUNACY" log -1 --format='Lunacy %h (%s)' ) > "$HERE/prebuilt/VERSION"
echo "prebuilt/: $(basename "$SHELL_APK"), $(basename "$KBD_APK"); $(cat "$HERE/prebuilt/VERSION")"
