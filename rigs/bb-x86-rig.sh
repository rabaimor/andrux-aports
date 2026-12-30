. /tmp/rs-static/apkb/env.sh
export ABUILD_USERDIR=/tmp/rs-static/apkb/abhome-x86_64
export LAYOUT=${PROJECT:?}/test/kernel-rig.layout GNUPGHOME=${ANDRUX_BASE:?}/gpg COMPAT_SRC=${PROJECT:?}/libbionic-compat TOOLS=${ANDRUX_BASE:?}/tools NDK=/tmp/rs-static/ndkp
cd /tmp/rs-static/x86/main/busybox
abuild -d clean unpack prepare build rootpkg
echo "exit: $?"
