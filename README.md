# Lunacy ROM

BlissOS (Android-x86, Android 15) with Lunacy x86, a fork of [Lunacy](https://github.com/webOSArchive/Lunacy), as
the home screen, so the whole device looks and behaves like HP webOS.

This repository is a layer, `vendor/lunacy`, added to an unmodified BlissOS checkout. It
inherits Bliss's `bliss_x86_64` product as it is: Bliss's hardware support is not changed
here. Driver fixes for particular devices go in a separate package repository,
[webdroid-x86-drivers](https://github.com/Starkka15/webdroid-x86-drivers), which Preware reads;
this layer only has the generic helper that installs them (`hwd/`).

## Screenshots

Taken on a Samsung Series 7 Slate (700T).

| | |
|---|---|
| ![Card view with Android Files, the webOS Calendar and the Android browser](docs/screenshots/cardview.png) | ![Card view with webOS Memos, Android Files and the webOS Calendar](docs/screenshots/cardview-2.png) |
| Card view: Android and webOS apps side by side | Card view, another mix |
| ![The webOS Calendar open](docs/screenshots/webos-app.png) | ![The Android browser open](docs/screenshots/android-app.png) |
| A webOS app: Calendar | An Android app: the browser |
| ![Lock screen](docs/screenshots/lockscreen.png) | ![webOS home](docs/screenshots/home.png) |
| Lock screen | Home |
| ![Launcher, webOS apps](docs/screenshots/launcher.png) | ![Launcher, Android apps](docs/screenshots/launcher-android.png) |
| Launcher: webOS apps | Launcher: Android apps |

## What it adds

- **Lunacy x86** as a privileged system app, signed with the platform key, replacing
  Launcher3QuickStep and the other stock launchers (`Android.mk`). Its native libraries are
  laid out as executable files beside it (`config.fs`), since Lunacy runs Node, busybox and
  qemu from there.
- **LunaKeyboard**, Lunacy's companion keyboard.
- webOS's boot screen, the moon from the webOS CE doctor pulsing as LunaSysMgr showed it
  (`bootanimation/`, built by `tools/make-bootanimation.sh`).
- The installer on the ISO, BlissOS's, made webOS's: First Use's look, the boot options picked
  for the computer by themselves, no bootloader question (`installer/`, see its README).
- **webdroid-hwd** (`hwd/`), a small root helper that init runs on request from Lunacy:
  - Drivers: it installs a driver bundle only if it is signed with the WebDroid drivers key
    (the public half is `hwd/drivers.pub`, installed as `/system/etc/webdroid/drivers.pub`), and
    runs each installed driver's `boot.sh` at every boot, before Android starts. Bundles come in
    Preware packages from the drivers feed; Lunacy hands them over after each install or
    removal and sets `sys.webdroid.hwd=apply`.
  - Buttons: for Lunacy x86's Buttons app it catches one press of any hardware button
    (`capture`), and writes the person's assignments into generated key layouts in
    `/data/system/devices/keylayout` (`keys`), so Android sends the chosen key for that button.
    webOS actions such as rotation lock go to Lunacy as MACRO keys.
  - Nothing device-specific is in the helper; it does what signed packages and the person ask.
- **Preware**, unchanged (GPL-2.0, https://github.com/webos-internals/preware), in
  `/system/etc/webdroid/preinstall` (`preinstall/`, rebuilt from its source by
  `tools/build-preware.sh`). Lunacy x86 installs it once at first start as an ordinary package,
  which the owner can update or remove.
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
vendor/lunacy/installer/build-install-sfs.sh bootable/aaropa/iso/install.sfs bootable/aaropa/iso/install.sfs
make iso_img
```

A public release takes the release APKs and leaves out the development adb settings (adbd
on TCP 5555 and the build host's adb key):

```sh
# in Lunacy x86:
./gradlew :AndroidLuna:assembleX86_64Release :LunaKeyboard:assembleRelease
# here:
tools/update-prebuilts.sh --release ../lunacy-x86
# in the Bliss tree, with the steps above:
export WEBDROID_RELEASE=true
```

The BlissOS source is `BlissOS/platform_manifest`, branch `voyager-x86` (Android 15).

## Credits

Lunacy is codepoet's project for the webOS Archive (Apache 2.0); this ROM uses Lunacy x86, a fork of it.
BlissOS is the work of the BlissLabs team and the Android-x86 project.
