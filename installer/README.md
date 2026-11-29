# WebDroid x86's installer

The ISO boots into a small live Linux system with an installer: BlissOS's `install.sfs`
([aaropa_rootfs](https://github.com/BlissOS/aaropa_rootfs): Devuan, the JWM window manager and the
[Calamares](https://calamares.io) installer, with BlissLabs' own steps). `bootable/aaropa/download.sh`
fetches it prebuilt. WebDroid x86 keeps it and lays this folder over it (`build-install-sfs.sh`,
run by `lunacy-rom-build.sh` after `lunch`), so it looks and acts like webOS rather than BlissOS.

## What changes

- **The look.** It's webOS 3's own First Use: its blue, Prelude, white text with `#b8ccf7` for the
  quieter lines, and its buttons (green to go on, light to go back, dark to cancel), full screen.
  `overlay/usr/share/calamares/branding/webdroid` (`stylesheet.qss`, the step bar
  `calamares-sidebar.qml`, the slides shown while it installs `show.qml`). The live desktop
  behind it is the same blue with the moon and the name (`root/.jwmrc`, `root/.config`, the
  "Install WebDroid x86" icon in `root/Desktop`).
- **The boot options pick themselves.** BlissOS's installer has a long page of boot options
  (codecs, graphics, sensors, power), which you set by hand. `usr/bin/webdroid-probe` looks at
  the computer before the installer opens and ticks what applies, in
  `usr/share/calamares/modules/options.yaml` (the options tagged `# probe:`):
  - a display driver that can't do 3D (the kernel says so when it starts it; VirtualBox's VMSVGA
    is the usual case): the driver isn't loaded (`nomodeset`), so Android draws in software on the
    firmware's screen. Otherwise init picks hardware rendering and SurfaceFlinger crashes in a
    loop: a black screen.
  - no Intel or AMD graphics (no hardware video decoding): videos through FFmpeg in software
  - a virtual machine: a virtual Wi-Fi adapter over its wired network, so Wi-Fi setup works, and
    no suspending (`SLEEP_STATE=none`; init already does this for VMware and QEMU, not VirtualBox)
  - tablet sensors on the iio bus: a few seconds' wait before Android looks for them
  - an Intel Atom: its deep sleep states limited

  Everything else stays at BlissOS's defaults: Android-x86's init detects the graphics driver itself
  and falls back to software rendering on its own. The page is still there, named Advanced, opened
  where the probe ticked something.
- **No bootloader question.** BlissOS asked GRUB, rEFInd or none before the installer opened;
  WebDroid x86 installs GRUB (`usr/bin/aaropa-calamares`, which still takes `refind` or `none`).
- **Names.** The installed system's boot menu says WebDroid x86, its UEFI entry is WebDroid, and
  the host name is `webdroid`. These are edits to BlissOS's own files, made by `build-install-sfs.sh`
  with `sed`, so a newer BlissOS download still takes them.

## Files

- `overlay/` goes over the live system's root as it is.
- Its images, Prelude and the button pictures come from `tools/make-installer-art.sh` (webOS First
  Use's images and fonts from a Lunacy x86 checkout; the moon as in the boot animation). The Prelude
  fonts and First Use's images are HP's, distributed as Lunacy distributes them
  (`usr/share/fonts/truetype/prelude/NOTICE`).
- `options.yaml` is BlissOS's list with `# probe:` and `# open-if:` tags; see `webdroid-probe`.

## Trying it without an ISO

Calamares runs from the unpacked system in WSL, on WSLg's display, in its demo mode:
`sudo unsquashfs -d /tmp/wd/root install.sfs`, bind `/proc /sys /dev /tmp/.X11-unix` into it, then
`DISPLAY=:0 chroot /tmp/wd/root calamares -d`. Without a disk to offer it stops at Welcome; drop
`partition` and `bootloader` from that copy's `settings.conf` to see the other pages. Don't press
Install there: demo mode still runs the install steps.
