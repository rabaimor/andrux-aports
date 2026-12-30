#!/bin/sh
# config.sh ARCH BUILDER: one architecture's part of a builder, made once in
# BUILDER beside host/ (host-tools.sh's) and toolchain/ (toolchain.sh's):
#
#   sysroot-ARCH/  the sysroot abuild cross-builds against: the toolchain's
#                  own, hard-linked, and every package a recipe builds
#                  against installed into it by apk, so the NDK's libc and
#                  the packages' headers and libraries sit in one usr/, as
#                  in an Alpine sysroot; data/sysroot (the layout's root)
#                  links back to it, so the layout's absolute paths in .pc
#                  and .la files resolve inside it
#   abuild-ARCH/   abuild's config for ARCH
#   toolchain/bin/<target>.cfg  the target's own flags, the seed's, which
#                  clang reads for ARCH alone
#   env-ARCH.sh    what to source before builder/build.sh
#
# ARCH is aarch64, armv7 or x86_64. From the environment: LAYOUT, the layout
# file; API, the toolchain's API level; PACKAGER and PACKAGER_PRIVKEY, the
# signing key's (without them, a trial key made here, never one to ship);
# RUST, a folder holding rustup-home/ with one Rust toolchain for the build
# machine and the targets' standard libraries, and cargo-home/ (the seed's
# tools/, its rust-setup.sh checked against rust-lang's signed manifest),
# for cargo builds; without it, none.
# Holds no path of its own.
set -eu
[ $# = 2 ] || { echo "usage: LAYOUT= API= [PACKAGER= PACKAGER_PRIVKEY=] config.sh ARCH BUILDER" >&2; exit 2; }
: "${LAYOUT:?the layout file}" "${API:?the API level}"
arch=$1
B=$(cd "$2" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
case $arch in
aarch64) chost=aarch64-linux-android march= rtarget=aarch64-linux-android goarch=arm64 ;;
armv7) chost=armv7a-linux-androideabi march="-march=armv7-a -mfpu=neon -mfloat-abi=softfp -mthumb" rtarget=armv7-linux-androideabi goarch="arm GOARM=7" ;;
x86_64) chost=x86_64-linux-android march= rtarget=x86_64-linux-android goarch=amd64 ;;
*) echo "$arch: aarch64, armv7 or x86_64" >&2; exit 2 ;;
esac
[ -x "$B/host/bin/abuild" ] || { echo "$B/host: run host-tools.sh first" >&2; exit 1; }
[ -x "$B/toolchain/bin/$chost-clang" ] || { echo "$B/toolchain: run toolchain.sh first, and name it toolchain" >&2; exit 1; }
while IFS='=' read -r k v; do
	case $k in ROOT|PREFIX|BINDIR|SBINDIR|LIBDIR|DATADIR) eval "L_$k=\$v" ;; esac
done < "$LAYOUT"
S=$B/sysroot-$arch U=$B/abuild-$arch
[ ! -e "$S" ] || { echo "$S exists: an architecture is set up once" >&2; exit 1; }
mkdir -p "$U" "$B/repo" "$B/sources" "$B/keys"

# the signing key: the one given, or a trial one
if [ -z "${PACKAGER_PRIVKEY:-}" ]; then
	PACKAGER="andrux trial <trial@localhost>"
	PACKAGER_PRIVKEY=$B/trial-key/trial.rsa
	if [ ! -f "$PACKAGER_PRIVKEY" ]; then
		mkdir -p "$B/trial-key"
		openssl genrsa -out "$PACKAGER_PRIVKEY" 4096 2> /dev/null
		openssl rsa -in "$PACKAGER_PRIVKEY" -pubout -out "$PACKAGER_PRIVKEY.pub" 2> /dev/null
		echo "a trial key, never one to ship: $PACKAGER_PRIVKEY"
	fi
fi
cp "$PACKAGER_PRIVKEY.pub" "$B/keys/"

# the sysroot: the toolchain's, hard-linked, its root a link back to it
cp -al "$B/toolchain/sysroot" "$S"
mkdir -p "$S/${L_ROOT%/*}"
# the link's target counts from the folder that holds it, so one .. for each
# folder above the root's own name
up=$(echo "${L_ROOT%/*}" | sed -e 's|^/||' -e 's|[^/][^/]*|..|g')
ln -s "${up:-.}" "$S$L_ROOT"
[ "$(cd "$S$L_ROOT" && pwd -P)" = "$(cd "$S" && pwd -P)" ] || { echo "$S$L_ROOT does not lead back to the sysroot" >&2; exit 1; }
# the links baselayout has in the root, there from the start, so that a recipe
# whose needs bring baselayout along finds a tree of the same shape: each of
# Linux's usual names, where the layout has no folder of that name itself
mkdir -p "$S/$L_BINDIR" "$S/$L_SBINDIR" "$S/$L_LIBDIR" "$S/$L_PREFIX/include"
for l in "lib $L_LIBDIR" "bin $L_BINDIR" "sbin $L_SBINDIR" "usr/bin $L_BINDIR" "usr/sbin $L_SBINDIR"; do
	[ -e "$S/${l% *}" ] || ln -s "$(realpath -m -s --relative-to="$(dirname "$S/${l% *}")" "$S/${l#* }")" "$S/${l% *}"
done
"$B/host/bin/apk" --root "$S" --usermode --initdb --arch "$arch" --keys-dir "$B/keys" add > /dev/null
echo "sysroot: $S, its $L_ROOT a link back to it"

lib=$L_ROOT/$L_LIBDIR
cat > "$U/abuild.conf" <<EOF
# abuild's config for $arch, made by config.sh; abuild takes CC, CXX and LD
# from the environment alone (env-$arch.sh), its cross build prefixing them
PACKAGER="$PACKAGER"
PACKAGER_PRIVKEY="$PACKAGER_PRIVKEY"
CBUILD=$(cc -dumpmachine)
CHOST=$chost
CTARGET=$chost
CARCH=$arch
CLIBC=bionic
CTARGET_ARCH=$arch
CTARGET_LIBC=bionic
CBUILDROOT=$S
SRCDEST=$B/sources
# the builder's repository; a room's packages go to a folder of their own
# first (build.sh)
REPO=$B/repo
REPODEST=\${REPODEST:-\$REPO}
APK="$B/host/bin/apk --keys-dir $B/keys"
# flags that fit the build machine's own tools too, since abuild hands
# them to those as HOSTCFLAGS and BUILDLDFLAGS, as Alpine's do; the target's
# own are clang's config, below
CFLAGS="-fstack-protector-strong -Oz"
CXXFLAGS="\$CFLAGS"
CPPFLAGS=""
LDFLAGS="-Wl,--as-needed,-z,relro,-z,now"
EOF
cat > "$B/env-$arch.sh" <<EOF
# sourced before builder/build.sh for $arch; made by config.sh
export ABUILD_USERDIR=$U LAYOUT=$LAYOUT CC=clang CXX=clang++ LD=ld
# the rest of the binary tools as the seed exports them, llvm's
export AR=llvm-ar RANLIB=llvm-ranlib NM=llvm-nm STRIP=llvm-strip OBJCOPY=llvm-objcopy OBJDUMP=llvm-objdump READELF=llvm-readelf
export PATH=$B/host/bin:$B/toolchain/bin:\$PATH
# lists sorted by their bytes and dates in one form, as on the phone, which has
# no other locale
export LC_ALL=C.UTF-8
# abuild's step after strip: each program and library made one Android's
# loader reads without a warning (0003-abuild-elf-step.patch)
export ELF_STEP=$here/android-elf.py
# the API level, for a recipe that names it; Termux's answers for configure
export API=$API CONFIG_SITE=$here/config.site
# cmake's and meson's cross setup, cross-files.sh's
export CMAKE_TOOLCHAIN_FILE=$B/cross-$arch.cmake MESON_CROSS=$B/cross-$arch.meson
# the build machine's m4, host-autotools.sh's, for flex and bison, which
# otherwise run the path compiled into them
export M4=$B/host/bin/m4
# pkg-config and libtool as on the system itself, a room having the sysroot
# at the root's own path (room.sh): a .pc file's paths stand as they are,
# and the system's two folders, which the compiler and the loader search
# anyway, are never named, as pkgconf leaves out /usr/include and /usr/lib;
# LIBDIR in place of pkg-config's own folders, the build machine's, or a
# configure script finds that machine's systemd
export PKG_CONFIG_LIBDIR=$lib/pkgconfig:$L_ROOT/$L_DATADIR/pkgconfig PKG_CONFIG_SYSROOT_DIR=/
export PKG_CONFIG_PATH=\$PKG_CONFIG_LIBDIR
export PKG_CONFIG_SYSTEM_INCLUDE_PATH=$L_ROOT/$L_PREFIX/include PKG_CONFIG_SYSTEM_LIBRARY_PATH=$lib
export lt_cv_sys_lib_dlsearch_path_spec=$lib
# go (host-go.sh's): the target, as Termux's toolchain setup names it, and cgo
# on, since Android's loader and its name lookups are the C library's; its
# flags are abuild's own (default.conf)
export GOOS=android GOARCH=$goarch CGO_ENABLED=1
EOF
# the C library stays where the toolchain has it, in usr, under any layout: a
# recipe that names its folder (layout.sh, _static_cc) is told where
[ "$L_PREFIX $L_LIBDIR" = "usr usr/lib" ] || echo "export BUILD_SYSROOT=$L_ROOT" >> "$B/env-$arch.sh"
if [ -n "${RUST:-}" ]; then
	R=$(cd "$RUST" && pwd)
	tc=$(ls "$R/rustup-home/toolchains")
	[ "$(echo "$tc" | wc -l)" = 1 ] && [ -d "$R/rustup-home/toolchains/$tc/lib/rustlib/$rtarget" ] ||
		{ echo "RUST: one toolchain with $rtarget wanted in $R/rustup-home" >&2; exit 1; }
	rt=$(echo "$rtarget" | tr - _)
	RT=$(echo "$rt" | tr a-z A-Z)
	cat >> "$B/env-$arch.sh" <<EOF
# cargo: the one Rust toolchain in RUST, never downloading; the target in
# CARGO_TARGET_NAME, Termux's name, which recipes pass themselves, so cargo
# run still builds for the build machine; the target's
# linker and C compiler the toolchain's clang for $arch at the API, as
# Termux's toolchain setup exports them, clang's config adding the sysroot,
# RUNPATH and the compat library
export RUSTUP_HOME=$R/rustup-home CARGO_HOME=$R/cargo-home RUSTUP_TOOLCHAIN=$tc RUSTUP_AUTO_INSTALL=0
# the folder of the two, by the name the base's own Rust programs' build.sh
# reads (bionicbox)
export RUST_TOOLS=$R
export PATH=$R/rustup-home/toolchains/$tc/bin:\$PATH
export CARGO_TARGET_NAME=$rtarget CARGO_TARGET_${RT}_LINKER=$chost-clang
# rustc names the C library itself, ahead of what clang's config adds, and at
# API 24 the loader then takes bionic's own function where the compat library
# has a better one: named by the program's own crate it comes first
export CARGO_TARGET_${RT}_RUSTFLAGS="-l bionic-compat"
export CC_$rt=$chost-clang CXX_$rt=$chost-clang++ AR_$rt=llvm-ar
# bindgen, which some Rust programs run as they build: the toolchain's
# libclang, and the target's headers for it to read
export LIBCLANG_PATH=$B/toolchain/lib BINDGEN_EXTRA_CLANG_ARGS_$rt="--target=$chost$API --sysroot=$S"
EOF
fi
# the target's own flags, the seed's (termux_setup_toolchain_30): clang
# reads them from a file named by the target it builds for, beside it,
# whenever it compiles for ARCH at the API, never for the build machine; a
# line starting with $ only when it links. Android 7's loader reads RUNPATH;
# the compat library ahead of bionic in every program and library, named by
# each whether it calls it itself or not, as each on Linux names its libc:
# Android's loader takes a library's call from what its program names first
# (openssl, naming libc.so alone, gave libcrypto bionic's getaddrinfo:
# measured 2026-12-22). The sysroot's lib by -Wl,-L, the
# linker's own: clang 21 drops a $-L line (measured 12-19, the -rpath and
# -l lines kept), so a link with no --sysroot, as dinit's configure tests
# its compiler, found no compat library
cfg=$B/toolchain/bin/$("$B/toolchain/bin/clang" --target="$chost$API" -print-target-triple).cfg
{
	echo "# $arch's own flags for every package, made by config.sh"
	for f in $march; do echo "$f"; done
	# the sysroot for every compile and link for the target, as abuild's
	# own --sysroot in the flags names it: a recipe that keeps its flags
	# in what it builds, as openssl's version -f, then names no sysroot
	echo "--sysroot=$S"
	# the packages' own headers, where the layout has them outside usr
	# after the seed's, whose C++ headers want the C library's behind them,
	# also in a room that has bionic-dev's there
	[ "$L_PREFIX" = usr ] || printf '%s\n' -idirafter "$S/$L_PREFIX/include"
	# what a compile writes of its headers' paths, in assert messages and
	# in debug info, as a build on the system itself writes them: the
	# sysroot is the root, the toolchain's own headers lie in its lib
	echo "-ffile-prefix-map=$S=$L_ROOT"
	# the same by the way cmake reaches it, a link (cross-files.sh)
	echo "-ffile-prefix-map=$B/standalone-$arch/sysroot=$L_ROOT"
	echo "-ffile-prefix-map=$(cd "$B/toolchain" && pwd -P)/=$L_ROOT/$L_PREFIX/"
	echo "\$-Wl,-L$S/$L_LIBDIR"
	echo "\$-Wl,-rpath=$lib"
	echo "\$-Wl,--enable-new-dtags"
	echo "\$-Wl,--no-as-needed"
	echo "\$-lbionic-compat"
	echo "\$-Wl,--as-needed"
	# Alpine's C library holds the mathematics too, so a recipe of its may
	# call pow and name no libm (freetype, lua): named by what uses it alone
	echo "\$-lm"
	# the compiler's own helpers, atomics on arm64 among them: libtool links a
	# C++ library without them, as it reads only -l words and objects from what
	# the compiler says it links, and never an archive by its path (libraw)
	echo "\$-Wl,$("$B/toolchain/bin/clang" --target="$chost$API" -print-libgcc-file-name)"
	# a version script may name a symbol this build has not, as for binutils'
	# linker (lame, popt)
	echo "\$-Wl,--undefined-version"
} > "$cfg"
echo "clang's config for $arch: $cfg"
LAYOUT=$LAYOUT API=$API sh "$here/cross-files.sh" "$arch" "$B"
echo "done: . $B/env-$arch.sh, then builder/build.sh"
