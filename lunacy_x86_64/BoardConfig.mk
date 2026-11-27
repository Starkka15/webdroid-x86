#
# Bliss's x86_64 board, unchanged, plus Lunacy's file modes (config.fs).
#

include device/generic/x86_64/BoardConfig.mk

# Lunacy runs its native helpers (Node's launcher, busybox, qemu) as programs from its
# native library folder; files on /system are 0644 unless config.fs says otherwise.
TARGET_FS_CONFIG_GEN += vendor/lunacy/config.fs

# VirtualBox's guest driver (vboxguest) makes VirtualBox hide the host pointer and send it
# through its "mouse integration" device, so the USB tablet (a touchscreen to Android) never
# gets it. Lunacy uses none of the Guest Additions; without the module the host pointer shows
# and clicks reach the tablet as touches. Installed systems take this from cmdline.txt; the
# live ISO's grub.cfg has no CMDLINE slot, so lunacy-rom-build.sh adds it there.
BOARD_KERNEL_CMDLINE += module_blacklist=vboxguest
