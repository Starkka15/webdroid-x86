# Lunacy ROM

BlissOS (Android-x86, Android 15) with Lunacy x86, a fork of [Lunacy](https://github.com/webOSArchive/Lunacy), as
the home screen, so the whole device looks and behaves like HP webOS.

This repository is a layer, `vendor/lunacy`, added to an unmodified BlissOS checkout. It
inherits Bliss's `bliss_x86_64` product as it is: Bliss's hardware support is not changed
here. Driver fixes for particular devices, if they are ever needed, belong in a separate
package repository, not in this layer.

## What it adds

- **Lunacy x86** as a privileged system app, signed with the platform key, replacing
  Launcher3QuickStep and the other stock launchers (`Android.mk`). Its native libraries are
  laid out as executable files beside it (`config.fs`), since Lunacy runs Node, busybox and
  qemu from there.
- **LunaKeyboard**, Lunacy's companion keyboard.
- webOS's boot screen, the moon from the webOS CE doctor pulsing as LunaSysMgr showed it
  (`bootanimation/`, built by `tools/make-bootanimation.sh`).
- On VirtualBox, the mouse works as a touchscreen (`idc/`, `excluded-input-devices.xml`).
- A `bliss_lunacy_x86_64` product with its own `lunacy_x86_64` device (`bliss_lunacy_x86_64.mk`, `lunacy_x86_64/BoardConfig.mk`):
  Bliss's x86_64 product and board, with the file modes above added.

## Building

The APKs come from Lunacy x86 (`H:\lunacy-x86`, branch `main`, the x86_64 flavor):

```sh
# in Lunacy x86, once (needs the NDK r28c and the Palm PDK headers):
AndroidLuna/tools/assets-from-release.sh
./gradlew :AndroidLuna:assembleX86_64Debug :LunaKeyboard:assembleDebug   # or build.sh
# here:
tools/update-prebuilts.sh ../lunacy-x86
tools/sync-to-tree.sh /path/to/bliss          # copies this layer to vendor/lunacy
# in the Bliss tree:
. build/envsetup.sh
lunch bliss_lunacy_x86_64-ap4a-userdebug
make iso_img
```

The BlissOS source is `BlissOS/platform_manifest`, branch `voyager-x86` (Android 15).

## Credits

Lunacy is codepoet's project for the webOS Archive (Apache 2.0); this ROM uses Lunacy x86, a fork of it.
BlissOS is the work of the BlissLabs team and the Android-x86 project.
