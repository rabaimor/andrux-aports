. /tmp/rs-static/apkb/env.sh
export ABUILD_USERDIR=/tmp/rs-static/apkb/abhome-x86_64
export LAYOUT=$HOME/projects/public/andrux/test/kernel-rig.layout GNUPGHOME=/w16/solo/build/andrux-base/gpg COMPAT_SRC=/w16/solo/build/andrux-seed/termux-packages/packages/libbionic-compat TOOLS=/w16/solo/build/andrux-base/tools NDK=/tmp/rs-static/ndkp
cd /tmp/rs-static/x86/main/busybox
abuild -d clean unpack prepare build rootpkg
echo "exit: $?"
