#
# The Lunacy ROM product: everything bliss_x86_64 is, with Lunacy added on top. Bliss's own
# hardware support is inherited unchanged; what Lunacy changes in Bliss is in FORK.md.
#

$(call inherit-product, device/generic/x86_64/bliss_x86_64.mk)
$(call inherit-product, vendor/lunacy/lunacy.mk)

# Lunacy's resource overlays come first, so they outrank device/generic/common's.
DEVICE_PACKAGE_OVERLAYS := vendor/lunacy/overlay $(DEVICE_PACKAGE_OVERLAYS)

PRODUCT_NAME := bliss_lunacy_x86_64
# Its own device name only so that its board config (lunacy_x86_64/BoardConfig.mk) can add
# file modes; that board config is Bliss's x86_64 one plus config.fs.
PRODUCT_DEVICE := lunacy_x86_64
PRODUCT_BRAND := WebDroid
PRODUCT_MODEL := WebDroid x86
