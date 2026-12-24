#!/bin/sh
# toolchain.sh API OUT: the NDK's toolchain made the one every recipe
# compiles against, into OUT: the NDK's own copied (never linked, since the
# steps below change it), its headers declaring at API every call the compat
# library gives (headers.py), three of them patched (ndk-patches/), and the
# headers that packages provide taken out; one toolchain for every
# architecture at one API level. A recipe compiled against the plain NDK
# finds none of those calls.
#
# From the environment: NDK, the NDK r30; LAYOUT, the layout file;
# COMPAT_SRC, the compat library's sources, for its table, calls.tsv.
# Needs patch and python3 on PATH. Holds no path of its own.
set -eu
[ $# = 2 ] || { echo "usage: NDK= LAYOUT= COMPAT_SRC= toolchain.sh API OUT" >&2; exit 2; }
api=$1
here=$(cd "$(dirname "$0")" && pwd)
: "${NDK:?the NDK}" "${LAYOUT:?the layout file}" "${COMPAT_SRC:?the compat library's sources}"
[ ! -e "$2" ] || { echo "$2 exists: a toolchain is made once, into a new folder" >&2; exit 1; }
ver=$(sed -n 's/^Pkg.Revision *= *\([0-9]*\).*/\1/p' "$NDK/source.properties")
[ "$ver" = 30 ] || { echo "NDK $ver: the headers' patches are for 30" >&2; exit 1; }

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
	for b in ar nm objcopy objdump ranlib readelf; do ln -s llvm-$b "$OUT/bin/$t-$b"; done
	# strip keeps .rustc, as GNU's does: rustc reads a shared crate by it
	printf '#!/bin/sh\nexec "${0%%/*}/llvm-strip" --keep-section=.rustc "$@"\n' > "$OUT/bin/$t-strip"
	chmod +x "$OUT/bin/$t-strip"
done
cp "$OUT/bin/armv7a-linux-androideabi$api-clang" "$OUT/bin/arm-linux-androideabi-clang"
# the NDK's own folder shape inside it, so a recipe or Rust that takes an NDK
# finds this toolchain as one, as the seed's
mkdir -p "$OUT/toolchains/llvm/prebuilt"
ln -s ../../.. "$OUT/toolchains/llvm/prebuilt/linux-x86_64"

cd "$OUT/sysroot"
# FILE's struct shown, which gnulib and others read; timezone_t hidden until
# the level that has its calls; no tcsetattr inline, the compat library's;
# BSD's names by default and no UID_MAX in limits.h, as on Linux; no locale
# categories but the six the compat library's locales, musl's, have; netdb.h
# with netinet/in.h, and keyctl.h's "private", as Linux's have them
for f in "$here/ndk-patches"/*.patch; do
	patch --silent --no-backup-if-mismatch -p1 < "$f" || { echo "${f##*/} does not apply" >&2; exit 1; }
done
python3 -I "$here/headers.py" usr/include "$COMPAT_SRC/calls.tsv" "$here/headers" "$LAYOUT" "$api"

# headers a package provides, out of the NDK's: libcap, libandroid-shmem,
# libiconv, zlib, libicu, mesa, vulkan
rm usr/include/sys/capability.h usr/include/sys/shm.h usr/include/sys/sem.h \
	usr/include/iconv.h usr/include/zlib.h \
	usr/include/zconf.h usr/include/KHR/khrplatform.h
for u in char16ptr platform ptypes putil stringoptions ubidi ubrk uchar uconfig ucpmap \
	udisplaycontext uenum uldnames ulocdata uloc umachine unorm2 urename uscript ustring \
	utext utf16 utf8 utf utf_old utypes uvernum uversion parseerr ucol urep utrans; do
	rm usr/include/unicode/$u.h
done
rmdir usr/include/unicode usr/include/KHR
rm -rf usr/include/vulkan usr/include/vk_video usr/include/EGL usr/include/GLES usr/include/GLES2 usr/include/GLES3

# Android's own zlib with its headers: a recipe names the tree's, and one
# that forgets to finds none, never Android's without a word
rm usr/lib/*/*/libz.so usr/lib/*/libz.a

for d in usr/lib/*; do
	echo 'INPUT(-lunwind)' > "$d/libgcc.a"
	# the names Linux programs ask the linker for, whose calls bionic's libc
	# holds itself: empty archives, as musl ships them, so a stock -lpthread
	# links and records nothing
	for l in pthread rt util resolv xnet; do printf '!<arch>\n' > "$d/lib$l.a"; done
done
# an archive with a library of its name lies beside it, in each level's
# folder, never in the one above: clang looks into lib/<target> before the
# level's folder, and where lib is a link to usr/lib, as baselayout has it,
# that is the folder above, whose libc.a then went into every program
for t in usr/lib/*; do
	for a in "$t"/lib*.a; do
		l=${a##*/} moved=
		for d in "$t"/[0-9]*; do
			[ ! -e "$d/${l%.a}.so" ] || { ln -f "$a" "$d/$l" && moved=1; }
		done
		[ -z "$moved" ] || rm "$a"
	done
done
grep -lrw usr/include/c++/v1 -e 'include <version>' | xargs -r -n 1 sed -i 's/include <version>/include "version"/g'
cd - > /dev/null
mv "$OUT" "$2"
echo "done: $2, API $api"
