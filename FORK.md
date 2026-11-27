# The Lunacy fork of BlissOS

Lunacy x86 replaces Android's whole user interface, so it changes BlissOS itself, not only
adds to it. Each Bliss project we change has a local branch `lunacy` in the tree
(`/mnt/bliss/src`), checked out by hand; `lunacy-rom-build.sh` refuses to build if one of the
projects below is on anything else (a `repo sync` detaches them: check `lunacy` out again,
rebasing it if the sync moved the project).

Not hosted yet. Once it is, a `.repo/local_manifests/lunacy.xml` points these projects at the
fork's repositories and `revision="lunacy"`.

| Project | Upstream | Changes |
|---|---|---|
| `glodroid/aospext` | android-generic/glodroid_aospext | bindgen target triple for 32-bit Mesa NVK |
| `external/alsa-utils` | android-generic/external_alsa-utils | inverted alsa-lib 1.2.15 log-handler checks |
| `device/generic/firmware` | android-generic/device_generic_firmware | `ln -sfn` on incremental firmware copies |
| `frameworks/base` | BlissOS/platform_frameworks_base | SystemUI: `config_lunacyOwnsStatusBar` leaves the status bar window to Lunacy |
| `frameworks/native` | BlissOS/platform_frameworks_native | (branch only so far) |
| `device/generic/common` | BlissOS/device_generic_common | (branch only so far) |
| `bootable/aaropa` | BlissOS/bootable_aaropa | WebDroid x86: OS title, disk label, ISO name, initrd banner |

`vendor/lunacy` is this repository (H:\lunacy-rom), copied in by the build script.

GRUB's files come from BlissOS/aaropa_rootfs releases (downloaded by bootable/aaropa's
download.sh during `lunch`), not git; the build script edits them after `lunch`.
