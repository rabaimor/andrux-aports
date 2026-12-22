#!/bin/sh
# cross-files.sh ARCH BUILDER: the cross files cmake and meson read for one
# architecture, made beside env-ARCH.sh in BUILDER, which names them
# (CMAKE_TOOLCHAIN_FILE, which cmake reads from the environment, and
# MESON_CROSS, which a recipe hands meson as --cross-file), so a recipe's
# cmake or meson line is the plain one Alpine writes. As Termux's builder
# sets them: Android at the API level, the target's compilers, finding
# headers, libraries and packages only in the sysroot, programs only on
# the build machine. The sysroot by the system's own path, the layout's
# ROOT, where a room has it (room.sh), so what a package records of it is
# the phone's path; the compilers know the sysroot from clang's config
# (config.sh). Run again at any time; config.sh calls it.
#
# From the environment: LAYOUT, the layout file; API, the API level.
# Holds no path of its own.
set -eu
[ $# = 2 ] || { echo "usage: LAYOUT= API= cross-files.sh ARCH BUILDER" >&2; exit 2; }
: "${LAYOUT:?the layout file}" "${API:?the API level}"
arch=$1
B=$(cd "$2" && pwd)
# libs: the NDK's folder of Android's own libraries, in the sysroot's usr/lib
case $arch in
aarch64) chost=aarch64-linux-android proc=aarch64 family=aarch64 libs=$chost ;;
armv7) chost=armv7a-linux-androideabi proc=armv7-a family=arm libs=arm-linux-androideabi ;;
x86_64) chost=x86_64-linux-android proc=x86_64 family=x86_64 libs=$chost ;;
*) echo "$arch: aarch64, armv7 or x86_64" >&2; exit 2 ;;
esac
# a file made whole, then put in place: a room may be reading the old one
out() { cat > "$1.new" && mv "$1.new" "$1"; }
S=$B/sysroot-$arch T=$B/toolchain/bin
[ -d "$S" ] || { echo "$S: run config.sh first" >&2; exit 1; }
# the flags every package is built with, abuild's config's, as a meson list:
# in a cross build meson takes them from its cross file alone, never from the
# environment, where cmake and configure find them
list() { (. "$B/abuild-$arch/abuild.conf" && eval "printf \"'%s', \" \$$1") | sed 's/, $//'; }
while IFS='=' read -r k v; do
	case $k in ROOT|PREFIX|LIBDIR|DATADIR) eval "L_$k=\$v" ;; esac
done < "$LAYOUT"

# cmake's Android module takes its sysroot only from a standalone
# toolchain's own sysroot/: one of two links, the toolchain's bin beside
# the sysroot the packages are installed into
mkdir -p "$B/standalone-$arch"
ln -sfn ../toolchain/bin "$B/standalone-$arch/bin"
ln -sfn "../sysroot-$arch" "$B/standalone-$arch/sysroot"
out "$B/cross-$arch.cmake" <<EOF
# cmake's cross setup for $arch, made by cross-files.sh; a recipe may name
# another system itself
if(NOT DEFINED CMAKE_SYSTEM_NAME)
  set(CMAKE_SYSTEM_NAME Android)
endif()
set(CMAKE_SYSTEM_VERSION $API)
set(CMAKE_SYSTEM_PROCESSOR $proc)
set(CMAKE_ANDROID_STANDALONE_TOOLCHAIN $B/standalone-$arch)
set(CMAKE_C_COMPILER $T/$chost-clang)
set(CMAKE_CXX_COMPILER $T/$chost-clang++)
# the target with its API level, as clang's own triple names it: the crt
# files' folder and the target's config file are found by it
set(CMAKE_C_COMPILER_TARGET $chost$API)
set(CMAKE_CXX_COMPILER_TARGET $chost$API)
set(CMAKE_ASM_COMPILER_TARGET $chost$API)
# shared libraries named as on Linux, libfoo.so.1: cmake's own switch, off
# for Android by convention alone
set(CMAKE_PLATFORM_NO_VERSIONED_SONAME 0)
# the NDK the toolchain is (toolchain.sh): without a number cmake takes it for
# one before 22 and links link-time optimisation by gold, which it has not
set(CMAKE_ANDROID_NDK_VERSION 30)
# read at the end of each project(): the system's own folder of headers,
# which the compiler searches by itself, is never named, as /usr/include
# isn't: named, it would stand ahead of C++'s own headers
set(CMAKE_PROJECT_INCLUDE $B/implicit-$arch.cmake)
# Android's own libraries where the linker finds them too: find_library(m)
# has an answer, as on Linux
set(CMAKE_SYSTEM_LIBRARY_PATH $L_ROOT/usr/lib/$libs/$API)
set(CMAKE_FIND_ROOT_PATH $L_ROOT)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF

out "$B/implicit-$arch.cmake" <<EOF
list(APPEND CMAKE_C_IMPLICIT_INCLUDE_DIRECTORIES $L_ROOT/$L_PREFIX/include)
list(APPEND CMAKE_CXX_IMPLICIT_INCLUDE_DIRECTORIES $L_ROOT/$L_PREFIX/include)
EOF

# The system's library folder, which clang's config already gives every link:
# named to meson too, since as it installs it takes out any library path that
# it knows only as the folder of a library it linked.
rpath="'-Wl,-rpath=$L_ROOT/$L_LIBDIR'"
out "$B/cross-$arch.meson" <<EOF
# meson's cross file for $arch, made by cross-files.sh
[binaries]
c = '$T/$chost-clang'
cpp = '$T/$chost-clang++'
ar = '$T/llvm-ar'
strip = '$T/llvm-strip'
pkg-config = 'pkg-config'

[built-in options]
c_args = [$(list CFLAGS)]
cpp_args = [$(list CXXFLAGS)]
c_link_args = [$(list LDFLAGS), $rpath]
cpp_link_args = [$(list LDFLAGS), $rpath]

[properties]
pkg_config_libdir = '$L_ROOT/$L_LIBDIR/pkgconfig:$L_ROOT/$L_DATADIR/pkgconfig'

[host_machine]
system = 'android'
cpu_family = '$family'
cpu = '$proc'
endian = 'little'
EOF
echo "cmake: $B/cross-$arch.cmake, meson: $B/cross-$arch.meson"
