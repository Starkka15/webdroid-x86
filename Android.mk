#
# Lunacy's APKs, built from the lunacy-rom branch of the Lunacy fork (x86_64 flavor) and
# copied into prebuilt/ by tools/update-prebuilts.sh.
#

LOCAL_PATH := $(call my-dir)

# ---- Lunacy: privileged, signed with the platform key, replacing the stock launchers ----
# Its native libraries are laid out as files beside it (as Android-x86's device/generic/common/app
# does), because Lunacy execs some of them; config.fs makes them executable.
include $(CLEAR_VARS)
LOCAL_MODULE := Lunacy
LOCAL_MODULE_TAGS := optional
LOCAL_MODULE_CLASS := APPS
LOCAL_MODULE_SUFFIX := $(COMMON_ANDROID_PACKAGE_SUFFIX)
LOCAL_SRC_FILES := prebuilt/AndroidLuna-x86_64.apk
LOCAL_CERTIFICATE := platform
LOCAL_PRIVILEGED_MODULE := true
LOCAL_DEX_PREOPT := false
LOCAL_MODULE_TARGET_ARCH := x86_64
# Plain paths, not "@lib/..." (which AOSP keeps inside the APK): tools/update-prebuilts.sh splits
# the libs out of the APK into prebuilt/lib/x86_64, and these install as files in lib/x86_64.
LUNACY_LIBS := $(subst $(LOCAL_PATH)/,,$(wildcard $(LOCAL_PATH)/prebuilt/lib/x86_64/*.so))
$(if $(LUNACY_LIBS),,$(error vendor/lunacy: no prebuilt/lib/x86_64/*.so, run tools/update-prebuilts.sh))
LOCAL_PREBUILT_JNI_LIBS := $(LUNACY_LIBS)
LOCAL_OVERRIDES_PACKAGES := \
    Launcher3 \
    Launcher3QuickStep \
    Launcher3Go \
    Launcher3QuickStepGo \
    Launcher3GoIconRecents \
    Trebuchet \
    TrebuchetQuickStep \
    TrebuchetQuickstepGo \
    BlissUpdater \
    AboutBliss
# BlissUpdater offered BlissOS's own updates, and AboutBliss is BlissOS's about page: neither
# belongs in WebDroid x86.
include $(BUILD_PREBUILT)

# ---- LunaKeyboard: the optional companion keyboard, a plain system app ----
include $(CLEAR_VARS)
LOCAL_MODULE := LunaKeyboard
LOCAL_MODULE_TAGS := optional
LOCAL_MODULE_CLASS := APPS
LOCAL_MODULE_SUFFIX := $(COMMON_ANDROID_PACKAGE_SUFFIX)
LOCAL_SRC_FILES := prebuilt/LunaKeyboard.apk
LOCAL_CERTIFICATE := platform
LOCAL_DEX_PREOPT := false
include $(BUILD_PREBUILT)
