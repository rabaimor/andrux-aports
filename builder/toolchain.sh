#!/bin/sh
# toolchain.sh API OUT: the NDK's toolchain made the one every recipe
# compiles against, into OUT: the NDK's own copied (never linked, since the
# steps below change it), the NDK header patches applied with the layout's
# paths, and the headers that packages provide taken out, as the seed's
# termux_setup_toolchain_30 makes it; one toolchain for every architecture
# at one API level. A recipe compiled against the plain NDK misses what the
# patches declare (su's getusershell, the compat library's walks).
#
# From the environment: NDK, the NDK r30; LAYOUT, the layout file;
# NDK_PATCHES, the seed's ndk-patches: libintl.h and langinfo.h, and a
# folder of patches for each NDK version, the NDK's own major version used;
# ELF_CLEANER, termux-elf-cleaner, which drops from the NDK's libraries what
# API's loader does not read.
# Needs patch on PATH. Holds no path of its own.
set -eu
[ $# = 2 ] || { echo "usage: NDK= LAYOUT= NDK_PATCHES= ELF_CLEANER= toolchain.sh API OUT" >&2; exit 2; }
api=$1
here=$(cd "$(dirname "$0")" && pwd)
: "${NDK:?the NDK}" "${LAYOUT:?the layout file}" "${NDK_PATCHES:?the NDK patches' folder}" "${ELF_CLEANER:?termux-elf-cleaner}"
[ ! -e "$2" ] || { echo "$2 exists: a toolchain is made once, into a new folder" >&2; exit 1; }
while IFS='=' read -r k v; do
	case $k in ROOT|PREFIX|SYSCONFDIR|LOCALSTATEDIR|TEMPDIR) eval "L_$k=\$v" ;; esac
done < "$LAYOUT"
ver=$(sed -n 's/^Pkg.Revision *= *\([0-9]*\).*/\1/p' "$NDK/source.properties")
[ -d "$NDK_PATCHES/$ver" ] || { echo "no NDK patches for NDK $ver in $NDK_PATCHES" >&2; exit 1; }
prefix=$L_ROOT/$L_PREFIX etc=$L_ROOT/$L_SYSCONFDIR var=$L_ROOT/$L_LOCALSTATEDIR tmp=$L_ROOT/$L_TEMPDIR

mkdir -p "$2.part"
OUT=$(cd "$2.part" && pwd)
cp -a "$NDK/toolchains/llvm/prebuilt/linux-x86_64/." "$OUT/"
cp "$NDK/source.properties" "$OUT/"
rm -rf "$OUT/sysroot/usr/local"

# each target's plain names, the API's clang under them, as the seed's
for t in aarch64-linux-android armv7a-linux-androideabi i686-linux-android x86_64-linux-android; do
	cp "$OUT/bin/$t$api-clang" "$OUT/bin/$t-clang"
	cp "$OUT/bin/$t$api-clang++" "$OUT/bin/$t-clang++"
	cp "$OUT/bin/$t$api-clang" "$OUT/bin/$t-cpp"
	sed -i 's|"$bin_dir/clang"|& -E|' "$OUT/bin/$t-cpp"
	cp "$OUT/bin/$t-clang" "$OUT/bin/$t-gcc"
	cp "$OUT/bin/$t-clang++" "$OUT/bin/$t-g++"
	# abuild's cross build names every tool by the target, as binutils
	ln -s ld.lld "$OUT/bin/$t-ld"
	for b in ar nm objcopy objdump ranlib readelf strip; do ln -s llvm-$b "$OUT/bin/$t-$b"; done
done
cp "$OUT/bin/armv7a-linux-androideabi$api-clang" "$OUT/bin/arm-linux-androideabi-clang"
# the NDK's own folder shape inside it, so a recipe or Rust that takes an NDK
# finds this toolchain as one, as the seed's
mkdir -p "$OUT/toolchains/llvm/prebuilt"
ln -s ../../.. "$OUT/toolchains/llvm/prebuilt/linux-x86_64"

cd "$OUT/sysroot"
n=0
# the seed's patches, but for what libbionic-compat now gives natively:
# semaphore.h.patch renames sem_open and kin to libandroid-posix-semaphore's
# calls; then andrux's own header lines, ndk-patches/ beside this script
for f in "$NDK_PATCHES/$ver"/*.patch "$here/ndk-patches"/*.patch; do
	case $f in "$NDK_PATCHES/$ver/semaphore.h.patch") continue ;; esac
	sed -e "s%@TERMUX_PREFIX@/etc\\b%$etc%g" -e "s%@TERMUX_PREFIX@/var\\b%$var%g" \
		-e "s%@TERMUX_PREFIX@/tmp\\b%$tmp%g" -e "s%@TERMUX_PREFIX@%$prefix%g" "$f" |
		patch --silent -p1 || { echo "${f##*/} does not apply" >&2; exit 1; }
	n=$((n + 1))
done
echo "applied $n NDK $ver patches"
cp "$NDK_PATCHES/libintl.h" "$NDK_PATCHES/langinfo.h" usr/include/

# headers a package provides, out of the NDK's: libcap, libandroid-shmem,
# libiconv, zlib, libicu, mesa, vulkan
rm usr/include/sys/capability.h usr/include/sys/shm.h usr/include/sys/sem.h \
	usr/include/iconv.h usr/include/zlib.h \
	usr/include/zconf.h usr/include/KHR/khrplatform.h
# headers whose calls libbionic-compat gives below the level bionic has
# them, its levels.c done as the seed's stdlib.h patch does: the NDK's own,
# the level guard lifted from every call the library exports, so a recipe
# finds them at any API; a guarded __RENAME, a header alias of another name
# with no symbol of its own (spawn.h's addchdir of API 34), keeps its guard,
# since a configure test links the name itself
for h in glob.h spawn.h execinfo.h complex.h sys/random.h bits/getentropy.h; do
	awk '/^#if __BIONIC_AVAILABILITY_GUARD\([0-9]+\)$/ { open = 1; block = $0 "\n"; plain = ""; next }
		open && /^#endif/ {
			open = 0
			if (block ~ /__RENAME\(/) printf "%s%s\n", block, $0
			else printf "%s", plain
			next
		}
		open { block = block $0 "\n"; line = $0; gsub(/ __INTRODUCED_IN\([0-9]+\)/, "", line); plain = plain line "\n"; next }
		{ print }' "usr/include/$h" > "usr/include/$h.new"
	! grep -v '__RENAME(' "usr/include/$h.new" | grep -q '__INTRODUCED_IN' ||
		{ echo "$h: a level guard left after lifting them" >&2; exit 1; }
	mv "usr/include/$h.new" "usr/include/$h"
done
for u in char16ptr platform ptypes putil stringoptions ubidi ubrk uchar uconfig ucpmap \
	udisplaycontext uenum uldnames ulocdata uloc umachine unorm2 urename uscript ustring \
	utext utf16 utf8 utf utf_old utypes uvernum uversion; do
	rm usr/include/unicode/$u.h
done
rm -rf usr/include/vulkan usr/include/EGL usr/include/GLES usr/include/GLES2 usr/include/GLES3

# Android's own zlib with its headers: a recipe names the tree's, and one
# that forgets to finds none, never Android's without a word
rm usr/lib/*/*/libz.so usr/lib/*/libz.a

"$ELF_CLEANER" --api-level="$api" usr/lib/*/*/*.so > /dev/null
for d in usr/lib/*; do
	echo 'INPUT(-lunwind)' > "$d/libgcc.a"
	# the names Linux programs ask the linker for, whose calls bionic's libc
	# holds itself: empty archives, as musl ships them, so a stock -lpthread
	# links and records nothing
	for l in pthread rt util resolv xnet; do printf '!<arch>\n' > "$d/lib$l.a"; done
done
grep -lrw usr/include/c++/v1 -e 'include <version>' | xargs -r -n 1 sed -i 's/include <version>/include "version"/g'
cd - > /dev/null
mv "$OUT" "$2"
echo "done: $2, API $api, the layout's prefix $prefix"
