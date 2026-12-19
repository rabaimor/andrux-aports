#!/bin/sh
# build-deps.sh LAYOUT ARCH: every library pacman links, static against
# bionic with the NDK, for one ARCH (aarch64, armv7 or x86_64), into stage/<layout's
# name>-<ARCH>. The order and options are the AUR's pacman-static, less
# brotli; the paths compiled in, OpenSSL's folder and curl's certificate
# bundle, come from the layout file, as Arch's /etc/ssl. Holds no path of its
# own but its own folder; NDK from the environment; BASE, SRC and TOOLS move
# its stage and work, its sources and the build machine's tools, as the
# recipe's build gives them.
set -u
[ $# = 2 ] && [ -r "$1" ] && [ -n "${NDK:-}" ] || { echo "usage: NDK=<ndk> build-deps.sh <layout> <aarch64|armv7|x86_64>" >&2; exit 1; }
lay=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); . "$lay"
here=$(cd "$(dirname "$0")" && pwd)
case $2 in
aarch64) cc=aarch64-linux-android37; host=aarch64-linux-android; ossl=android-arm64 ;;
armv7) cc=armv7a-linux-androideabi37; host=armv7a-linux-androideabi; ossl=android-arm ;;
x86_64) cc=x86_64-linux-android37; host=x86_64-linux-android; ossl=android-x86_64 ;;
*) echo "arch: aarch64, armv7 or x86_64" >&2; exit 1 ;;
esac
L=$(basename "$1" .layout)
B=${BASE:-$here}
ST=$B/stage/$L-$2
W=$B/work/$L-$2
S=${SRC:-$here/src}
TL=${TOOLS:-$here/tools}
T=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
export PATH=$TL/usr/bin:$T:$NDK/prebuilt/linux-x86_64/bin:$PATH
export LD_LIBRARY_PATH=$TL/usr/lib PYTHONPATH=$TL/usr/lib/python3.14/site-packages
export CC=$T/$cc-clang AR=$T/llvm-ar RANLIB=$T/llvm-ranlib STRIP=$T/llvm-strip NM=$T/llvm-nm
export CFLAGS="-O2 -fPIC" CPPFLAGS="-I$ST/include" LDFLAGS="-L$ST/lib"
export CC_FOR_BUILD=$TL/cc-build NDK
export PKG_CONFIG_LIBDIR=$ST/lib/pkgconfig PKG_CONFIG_PATH=
J="nice -n 19 make -j4"
mkdir -p "$ST" "$W" || exit 1
# FROM=<step> starts at that step, the earlier ones kept from the last run
go=0; want() { [ "$1" = "${FROM:-zlib}" ] && go=1; [ $go = 1 ]; }
log() { echo "$(date +%H:%M:%S) $*"; }
unpack() { rm -rf "$W/$1" && mkdir -p "$W/$1" && cd "$W/$1" && tar xf "$S/$2" --strip-components=1; }
fail() { echo "FAILED: $1" >&2; tail -25 "$2" >&2; exit 1; }
# installed into the stage; what a library reads at run time from etc or var
# is the layout's, as libgpg-error's gpgrt.conf
conf() { ./configure --host=$host --prefix="$ST" --sysconfdir="$ROOT/$SYSCONFDIR" --localstatedir="$ROOT/$LOCALSTATEDIR" --disable-shared --enable-static "$@" > conf.log 2>&1; }

if want zlib; then
log zlib
unpack zlib zlib-1.4.tar.gz || exit 1
CHOST=$host ./configure --prefix="$ST" --static > conf.log 2>&1 || fail zlib conf.log
$J libz.a > make.log 2>&1 && make install > inst.log 2>&1 || fail zlib make.log
fi

if want xz; then
log xz
unpack xz xz-5.8.5.tar.xz || exit 1
conf --disable-xz --disable-xzdec --disable-lzmadec --disable-lzmainfo --disable-scripts --disable-doc --disable-nls || fail xz conf.log
$J -C src/liblzma > make.log 2>&1 && make -C src/liblzma install > inst.log 2>&1 || fail xz make.log
fi

if want bzip2; then
log bzip2
unpack bzip2 bzip2-1.0.8.tar.gz || exit 1
$J libbz2.a CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="$CFLAGS -D_FILE_OFFSET_BITS=64" > make.log 2>&1 || fail bzip2 make.log
install -Dm644 bzlib.h "$ST/include/bzlib.h" && install -Dm644 libbz2.a "$ST/lib/libbz2.a" || exit 1
fi

if want zstd; then
log zstd
unpack zstd zstd-1.6.0.tar.zst || exit 1
$J -C lib libzstd.a > make.log 2>&1 || fail zstd make.log
make -C lib PREFIX="$ST" install-pc install-static install-includes > inst.log 2>&1 || fail zstd inst.log
fi

if want openssl; then
log openssl
# none of the stage's flags: OpenSSL needs no other library, and keeps its
# flags in its version text, a build path in every program
CPPFLAGS= CFLAGS= LDFLAGS= NDK=$NDK SRC=$S WORK=$W sh "$here/build-openssl.sh" "$lay" $ossl "$ST" || exit 1
fi

if want libarchive; then
log libarchive
unpack libarchive libarchive-3.8.11.tar.xz || exit 1
# upstream's own Android answer, the large-file header its Android build adds
CPPFLAGS="$CPPFLAGS -I$W/libarchive/contrib/android/include" conf --without-xml2 --without-nettle --without-expat --without-lz4 --disable-bsdtar --disable-bsdcat --disable-bsdcpio --disable-bsdunzip || fail libarchive conf.log
$J > make.log 2>&1 || fail libarchive make.log
make install-includeHEADERS install-libLTLIBRARIES install-pkgconfigDATA > inst.log 2>&1 || fail libarchive inst.log
fi

if want nghttp2; then
log nghttp2
unpack nghttp2 nghttp2-1.71.0.tar.xz || exit 1
conf --enable-lib-only --disable-examples --disable-python-bindings || fail nghttp2 conf.log
$J -C lib > make.log 2>&1 && make -C lib install > inst.log 2>&1 || fail nghttp2 make.log
fi

if want curl; then
log curl
unpack curl curl-8.24.0.tar.gz || exit 1
conf --with-ca-bundle="$ROOT/$SYSCONFDIR/ssl/certs/ca-certificates.crt" --enable-ipv6 --enable-threaded-resolver \
	--disable-dict --disable-gopher --disable-imap --disable-ldap --disable-ldaps --disable-manual --disable-pop3 \
	--disable-rtsp --disable-smb --disable-smtp --disable-telnet --disable-tftp --disable-libcurl-option --disable-docs \
	--without-brotli --without-libidn2 --without-librtmp --without-libssh2 --without-libpsl --without-gssapi \
	--without-nghttp3 --without-ngtcp2 --with-openssl="$ST" --with-nghttp2="$ST" --with-zstd="$ST" --with-zlib="$ST" \
	|| fail curl conf.log
$J -C lib > make.log 2>&1 || fail curl make.log
make -C lib install > inst.log 2>&1 && make -C include install >> inst.log 2>&1 && make install-pkgconfigDATA >> inst.log 2>&1 || fail curl inst.log
fi

if want libgpg-error; then
log libgpg-error
unpack libgpg-error libgpg-error-1.62.tar.bz2 || exit 1
# Termux's two answers: bionic's pthread is no weak symbol, and its own lock
# object for 64-bit Android, which upstream names only as androideabi
for c in aarch64 x86_64; do cp src/syscfg/lock-obj-pub.$c-unknown-linux-androideabi.h src/syscfg/lock-obj-pub.$c-unknown-linux-android.h; done
sed -i 's/USE_POSIX_THREADS_WEAK/DONT_USE_POSIX_THREADS_WEAK/g' configure
conf --disable-doc --disable-tests --disable-nls --disable-languages || fail libgpg-error conf.log
$J -C src > make.log 2>&1 || fail libgpg-error make.log
make -C src install-binSCRIPTS install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA > inst.log 2>&1 || fail libgpg-error inst.log
fi

if want libassuan; then
log libassuan
unpack libassuan libassuan-3.0.0.tar.bz2 || exit 1
conf --disable-doc --with-libgpg-error-prefix="$ST" || fail libassuan conf.log
$J -C src > make.log 2>&1 || fail libassuan make.log
make -C src install-binSCRIPTS install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA > inst.log 2>&1 || fail libassuan inst.log
fi

if want gpgme; then
log gpgme
unpack gpgme gpgme-2.3.1.tar.bz2 || exit 1
conf --disable-fd-passing --disable-languages --disable-gpgsm-test --disable-gpg-test --disable-g13-test --disable-gpgconf-test \
	--with-libgpg-error-prefix="$ST" --with-libassuan-prefix="$ST" || fail gpgme conf.log
$J -C src > make.log 2>&1 || fail gpgme make.log
make -C src install-binSCRIPTS install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA > inst.log 2>&1 || fail gpgme inst.log
fi

if want libseccomp; then
log libseccomp
unpack libseccomp libseccomp-2.6.2.tar.gz || exit 1
# its tarball holds syscalls.perf.c made already; a gperf run would fail here, loudly
GPERF=false conf --disable-python || fail libseccomp conf.log
$J > make.log 2>&1 && make install > inst.log 2>&1 || fail libseccomp make.log
fi

rm -f "$ST"/lib/lib*.la
log "done: $(ls "$ST/lib" | grep '\.a$' | tr '\n' ' ')"
