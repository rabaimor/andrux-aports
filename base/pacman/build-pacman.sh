#!/bin/sh
# build-pacman.sh LAYOUT ARCH: pacman 7.1.0 as Arch builds it, its tag, its
# patch-level commit and Arch's four patches, static against bionic with the
# NDK and the compat library, for one ARCH (aarch64 or armv7), with every
# folder it compiles in read from the layout file. Needs build-deps.sh's
# stage for the same layout and ARCH; builds the compat library from its
# source beside, in the compat library's folder (COMPAT_SRC), for the layout. Installs into out/<layout>-<ARCH>/root
# with Arch's pacman.conf and makepkg.conf, their /etc read from the layout.
# Options are Arch's, less what Android lacks: no gettext (i18n), no docs;
# the install scripts' shell Android's own sh, until a bash package is in
# the base. BASE, SRC, TOOLS, ARCHFILES, COMMIT and COMPAT_SRC from the
# environment, as the recipe's build gives them.
# Holds no path of its own but its own folder; NDK from the environment.
set -u
[ $# = 2 ] && [ -r "$1" ] && [ -n "${NDK:-}" ] || { echo "usage: NDK=<ndk> build-pacman.sh <layout> <aarch64|armv7|x86_64>" >&2; exit 1; }
lay=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); . "$lay"
here=$(cd "$(dirname "$0")" && pwd)
case $2 in
aarch64) cc=aarch64-linux-android37; pa=aarch64-linux-android29; fam=aarch64; cpu=aarch64 ;;
armv7) cc=armv7a-linux-androideabi37; pa=armv7a-linux-androideabi29; fam=arm; cpu=armv7a ;;
x86_64) cc=x86_64-linux-android37; pa=x86_64-linux-android29; fam=x86_64; cpu=x86_64 ;;
*) echo "arch: aarch64, armv7 or x86_64" >&2; exit 1 ;;
esac
[ -n "${TEMPDIR:-}" ] || { echo "the layout names no TEMPDIR" >&2; exit 1; }
L=$(basename "$1" .layout)
B=${BASE:-$here}
TL=${TOOLS:-$here/tools}
AF=${ARCHFILES:-$here/arch}
PS=${SRC:-$here/src}/pacman
CM=${COMMIT:?the pacman commit}
ST=$B/stage/$L-$2
W=$B/work/$L-$2/pacman
O=$B/out/$L-$2
T=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
[ -f "$ST/lib/libseccomp.a" ] || { echo "no stage for $L-$2: run build-deps.sh first" >&2; exit 1; }
export PATH=$TL/usr/bin:$T:$PATH
export LD_LIBRARY_PATH=$TL/usr/lib PYTHONPATH=$TL/usr/lib/python3.14/site-packages

rm -rf "$W" && mkdir -p "$W" || exit 1
git -C "$PS" archive "$CM" | tar x -C "$W" || exit 1
cd "$W" || exit 1
# Arch's prepare, by git apply since the build machine has no patch: the revertme
# patch reversed, the rest applied
git apply -R "$AF/revertme-makepkg-remove-libdepends-and-libprovides.patch" || exit 1
for p in patch-reproducible-builds 0001-libalpm-invalidate-curl-data-in-child 0002-libalpm-use-curl-s-effective-url-without-authenticat; do
	git apply "$AF/$p.patch" || exit 1
done
for p in "$here"/*.patch; do [ -f "$p" ] && { git apply "$p" || exit 1; }; done

# the compat library, from its own source, its etc the layout's, static
PW=$W/libbionic-compat.a
for c in pwd grp lines; do
	"$T/$pa-clang" -O2 -Wall -Wextra -DBIONIC_COMPAT_SYSCONFDIR="\"$ROOT/$SYSCONFDIR\"" -DBIONIC_COMPAT_HOMEDIR="\"$ROOT/home\"" -DBIONIC_COMPAT_NOLOGIN="\"$ROOT/$SBINDIR/nologin\"" -DBIONIC_COMPAT_STATIC -c "${COMPAT_SRC:?the compat library}/$c.c" -o compat-$c.o || exit 1
done
"$T/llvm-ar" rcs "$PW" compat-pwd.o compat-grp.o compat-lines.o || exit 1
# Linux's behaviour where bionic differs, wrapped as the compat library is
"$T/$cc-clang" -O2 -Wall -Wextra -c "$here/compat/bionic.c" -o bionic.o || exit 1
# the --wrap flags of what this archive defines, its __wrap_ names: the
# library's wrap.flags names the whole library, more than these three
wrap=$("$T/llvm-nm" --defined-only "$PW" | sed -n 's/.* T __wrap_\(.*\)$/--wrap=\1/p' | sort -u |
	sed "s/^/'-Wl,/; s/\$/'/" | paste -sd'|' | sed "s/|/, /g")
[ -n "$wrap" ] || { echo "the compat archive defines no __wrap_ name"; exit 1; }
cat > cross.ini <<EOF
[binaries]
c = '$T/$cc-clang'
ar = '$T/llvm-ar'
strip = '$T/llvm-strip'
pkg-config = '$TL/usr/bin/pkg-config'

[built-in options]
c_args = ['-I$ST/include']
c_link_args = ['-static', '-L$ST/lib', $wrap, '$PW', '-Wl,--wrap=faccessat', '$W/bionic.o']

[properties]
pkg_config_libdir = '$ST/lib/pkgconfig'

[host_machine]
system = 'android'
cpu_family = '$fam'
cpu = '$cpu'
endian = 'little'
EOF

meson setup build --cross-file cross.ini \
	--prefix="$ROOT/$PREFIX" --bindir="$ROOT/$BINDIR" --sbindir="$ROOT/$SBINDIR" --libdir="$ROOT/$LIBDIR" \
	--sysconfdir="$ROOT/$SYSCONFDIR" --localstatedir="$ROOT/$LOCALSTATEDIR" -Ddatarootdir="${DATADIR#$PREFIX/}" \
	--buildtype=plain -Dbuildstatic=true -Ddefault_library=static -Ddoc=disabled -Ddoxygen=disabled -Di18n=false \
	-Dcurl=enabled -Dgpgme=enabled -Dcrypto=openssl \
	-Dscriptlet-shell=/system/bin/sh -Dscriptlet-tmpdir="${ROOT#/}/$TEMPDIR/" -Dldconfig="$ROOT/$SBINDIR/ldconfig" \
	-Dmakepkg-template-dir="$ROOT/$DATADIR/makepkg-template" > setup.log 2>&1 || { tail -40 setup.log; exit 1; }
nice -n 19 meson compile -C build -j4 > compile.log 2>&1 || { grep -E 'error|undefined' compile.log | head -30; exit 1; }
rm -rf "$O" && mkdir -p "$O" || exit 1
DESTDIR="$O/root" meson install -C build > install.log 2>&1 || { tail -20 install.log; exit 1; }
for b in pacman pacman-conf testpkg vercmp; do
	f=$O/root$ROOT/$BINDIR/$b
	"$T/llvm-strip" "$f" || exit 1
done
E=$O/root$ROOT/$SYSCONFDIR
sed "s|/etc/|$ROOT/$SYSCONFDIR/|g" "$AF/pacman.conf" > "$E/pacman.conf" || exit 1
# Arch's own repositories commented out, as Arch ships its testing ones: no
# Arch mirror serves Android, and pacman refuses to start on a missing
# mirror list; an andrux repository takes their place once one exists
sed -i '/^\[core\]$/,$ { /^[^#]/ s/^/#/ }' "$E/pacman.conf" && [ "$(grep -c '^\[' "$E/pacman.conf")" = 1 ] || exit 1
# 32-bit pacman on a 64-bit kernel reads its machine as armv8l, so auto
# matches no armv7 package: Arch Linux ARM's own value
[ $2 = armv7 ] && { sed -i 's/^Architecture = auto$/Architecture = armv7h/' "$E/pacman.conf" && grep -q '^Architecture = armv7h$' "$E/pacman.conf" || exit 1; }
# The download sandbox first limits writes by Landlock, which a phone's
# kernel lacks (measured 2026-12-14: "Landlock is not supported"), and then
# refuses the whole download; pacman's own option for such a kernel. Its
# download user, alpm, and its system-call filter stay
sed -i 's/^#DisableSandboxFilesystem$/DisableSandboxFilesystem/' "$E/pacman.conf" && grep -q '^DisableSandboxFilesystem$' "$E/pacman.conf" || exit 1
sed "s|/etc/|$ROOT/$SYSCONFDIR/|g" "$AF/makepkg.conf" > "$E/makepkg.conf" || exit 1
sed -n '/Build information/,$p' setup.log | head -40
ls -l "$O/root$ROOT/$BINDIR"
