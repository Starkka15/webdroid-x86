#
# What the Lunacy ROM adds to a BlissOS product.
#

# Lunacy, the home screen (replaces Launcher3QuickStep; see Android.mk), and its keyboard.
PRODUCT_PACKAGES += \
    Lunacy \
    LunaKeyboard

# Framebuffer gralloc for the software display path (nomodeset), with red and blue in the
# right order on EFI framebuffers. See gralloc/Android.bp.
PRODUCT_PACKAGES += gralloc.bliss_lunacy_x86_64

# The hardware helper: signed driver packages and the button remapper (hwd/).
PRODUCT_PACKAGES += webdroid-hwd

# Packages Lunacy x86 installs once at first start (preinstall/): Preware, for the drivers feed.
PRODUCT_PACKAGES += webdroid-preware.ipk

# Development builds: adbd on at boot, over TCP 5555 (no USB gadget in a VM or on most x86
# tablets). Bliss's init reports userdebug builds as user (ro.adb.secure=1) for SafetyNet, so
# adb needs a key: lunacy-rom-build.sh passes the build host's adbkey.pub as LUNACY_ADB_KEYS,
# installed as /product/etc/security/adb_keys. The key file is never part of this repository.
# Release builds (WEBDROID_RELEASE=true, lunacy-rom-build.sh ... release) leave all of this out.
ifneq ($(TARGET_BUILD_VARIANT),user)
ifneq ($(WEBDROID_RELEASE),true)
PRODUCT_PRODUCT_PROPERTIES +=     persist.sys.usb.config=adb     service.adb.tcp.port=5555
ifneq ($(LUNACY_ADB_KEYS),)
PRODUCT_ADB_KEYS := $(LUNACY_ADB_KEYS)
PRODUCT_PACKAGES += adb_keys
endif
endif
endif

# VM testing: the screen locked in landscape in VirtualBox only (init/lunacy-vm.rc).
PRODUCT_COPY_FILES += \
    vendor/lunacy/init/lunacy-vm.rc:$(TARGET_COPY_OUT_SYSTEM)/etc/init/lunacy-vm.rc

# The privileged permissions Lunacy may hold (see the file). Without it system_server won't boot.
PRODUCT_COPY_FILES += \
    vendor/lunacy/privapp-permissions-lunacy.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/permissions/privapp-permissions-lunacy.xml

# WebDroid x86 is webOS: Lunacy's permissions, battery exemption and Notification access come
# with the OS (default-permissions-lunacy.xml, sysconfig-lunacy.xml and the framework overlay's
# config_defaultListenerAccessPackages), so First Use asks for none of them.
PRODUCT_COPY_FILES += \
    vendor/lunacy/default-permissions-lunacy.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/default-permissions/default-permissions-lunacy.xml \
    vendor/lunacy/sysconfig-lunacy.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/sysconfig/sysconfig-lunacy.xml

# Input device configs (idc/), installed where inputflinger looks first.
PRODUCT_COPY_FILES += \
    $(foreach f,$(wildcard vendor/lunacy/idc/*.idc),$(f):$(TARGET_COPY_OUT_PRODUCT)/usr/idc/$(notdir $(f)))

# Input devices to leave closed (see the file); Android merges /vendor's list with /system's.
PRODUCT_COPY_FILES += \
    vendor/lunacy/excluded-input-devices.xml:$(TARGET_COPY_OUT_VENDOR)/etc/excluded-input-devices.xml

# WebDroid x86's boot screen: the moon going through its phases over the name (bootanimation/, built by
# tools/make-bootanimation.sh). /product/media is looked up before Bliss's /system/media.
PRODUCT_COPY_FILES += \
    vendor/lunacy/bootanimation/bootanimation.zip:$(TARGET_COPY_OUT_PRODUCT)/media/bootanimation.zip
