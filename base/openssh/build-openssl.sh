#!/bin/sh
# build-openssl.sh LAYOUT TARGET STAGE: copied from andrux-ssh, its modules
# folder from the layout.
# OpenSSL 4.1.1, static, for one Android
# target, OpenSSL's name for it (android-arm64, android-arm), installed into
# STAGE, its folder compiled in from the layout file as Arch's /etc/ssl.
# From the environment: NDK, SRC (the checked tarballs), WORK (scratch).
set -u
[ $# = 3 ] && [ -r "$1" ] && [ -n "${NDK:-}" ] && [ -n "${SRC:-}" ] && [ -n "${WORK:-}" ] || { echo "usage: NDK= SRC= WORK= build-openssl.sh <layout> <target> <stage>" >&2; exit 1; }
. "$1"
export ANDROID_NDK_ROOT=$NDK
PATH=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin:$NDK/prebuilt/linux-x86_64/bin:$PATH
w=$WORK/openssl-$2
rm -rf "$w" && mkdir -p "$w" && cd "$w" || exit 1
tar xzf "$SRC/openssl-4.1.1.tar.gz" --strip-components=1 || exit 1
./Configure "$2" -D__ANDROID_API__=29 --prefix="$3" --openssldir="$ROOT/$SYSCONFDIR/ssl" --libdir=lib \
	no-shared no-tests no-docs no-apps no-module no-dso > configure.log 2>&1 || { tail -20 configure.log; exit 1; }
# its modules folder the layout's, as Arch's /usr/lib/ossl-modules, not the stage's
nice -n 19 make -j4 build_libs MODULESDIR="$ROOT/$LIBDIR/ossl-modules" > make.log 2>&1 || { tail -30 make.log; exit 1; }
make install_dev > install.log 2>&1 || { tail -30 install.log; exit 1; }
echo "openssl $2: $(ls "$3/lib/libcrypto.a")"
