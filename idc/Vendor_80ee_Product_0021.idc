# VirtualBox USB Tablet (80ee:0021) as a touchscreen, so a mouse in a VirtualBox VM taps and
# swipes like a finger instead of driving a pointer: Lunacy is a touch UI, as webOS was.
# Bliss's VirtualBox_USB_Tablet.idc (a cursor) is matched by name; this vendor/product file is
# looked up before it. BTN_LEFT counts as BTN_TOUCH in inputflinger's TouchButtonAccumulator.
touch.deviceType = touchScreen
touch.orientationAware = 1
device.internal = 1
