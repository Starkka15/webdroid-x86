# Lunacy's native libraries, laid out as files by LOCAL_PREBUILT_JNI_LIBS (Android.mk), are
# exec'd as programs: liblunacynode.so (Node), libbusybox.so, libqemu-arm.so, libexecpdk.so's
# shell. Executable for everyone, owned by root, no capabilities.

[system/priv-app/Lunacy/lib/x86_64/*]
mode: 0755
user: AID_ROOT
group: AID_ROOT
caps: 0
