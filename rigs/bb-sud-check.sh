. /tmp/rs-static/apkb/env.sh
export LAYOUT=${PROJECT:?}/default.layout GNUPGHOME=${ANDRUX_BASE:?}/gpg COMPAT_SRC=${PROJECT:?}/libbionic-compat TOOLS=${ANDRUX_BASE:?}/tools NDK=/tmp/rs-static/ndkp
cd /tmp/rs-static/aports/main/busybox
abuild -d clean unpack prepare build rootpkg
echo "exit: $?"
