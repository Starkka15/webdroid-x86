#
# Lunacy ROM: BlissOS (Android-x86, Android 15) with Lunacy as the home screen.
# This tree is vendor/lunacy in a BlissOS checkout. Build:
#   . build/envsetup.sh && lunch bliss_lunacy_x86_64-ap4a-userdebug && make iso_img
#
# The product name has to start with bliss_: Bliss's lunch sets BLISS_BUILD only for those,
# and without it Bliss's board config (kernel, soong variables) isn't loaded.
#

PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/bliss_lunacy_x86_64.mk

COMMON_LUNCH_CHOICES := \
    bliss_lunacy_x86_64-userdebug \
    bliss_lunacy_x86_64-user
