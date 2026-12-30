#!/bin/sh
# pack.sh LAYOUT ARCH PKG...: each base package's recipe built and packed by
# Arch's own makepkg for one layout and one ARCH (aarch64, armv7h, x86_64),
# into pkgs/<layout's name>-<ARCH>/. Each recipe is copied first into
# work/<layout's name>-<ARCH>/, its install files' @KEY@ filled from the
# layout, as Termux's builder fills @TERMUX_PREFIX@. Sources download once
# into sources/, each checked by its recipe's sums and signatures against
# the keyring gpg/; dependencies are the phone's, never checked against the 
# (-C: each build from a clean source folder, as Arch builds)
# build machine's own packages (-d). Holds no path of its own but its own folder.
# From the environment: NDK; PROJECT, andrux's project; COMPAT_SRC, the
# compat library's source folder; RUST_TOOLS, the pinned Rust (bionicbox's,
# in the andrux recipe). tools/ beside it: the build machine's
# meson, ninja and pkgconf, Arch's own unpacked, and cc-build.
set -u
[ -z "${ANDRUX:-}${ANDRUX_PWD:-}${PWDLIB_SRC:-}" ] || { echo "ANDRUX, ANDRUX_PWD and PWDLIB_SRC are now PROJECT and COMPAT_SRC" >&2; exit 1; }
[ $# -ge 3 ] && [ -r "$1" ] || { echo "usage: NDK= PROJECT= COMPAT_SRC= RUST_TOOLS= pack.sh <layout> <aarch64|armv7h|x86_64> <pkg>..." >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
lay=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
arch=$2; shift 2
L=$(basename "$lay" .layout)
W=$here/work/$L-$arch
D=$here/pkgs/$L-$arch
mkdir -p "$W" "$D" "$here/sources" || exit 1
export TOOLS=$here/tools NDK PROJECT COMPAT_SRC RUST_TOOLS
command -v fakeroot > /dev/null || { echo "makepkg needs fakeroot, not installed here" >&2; exit 1; }
{ cat "$here/makepkg/arch-makepkg.conf"; echo; echo "CARCH=$arch"; echo "CHOST=$arch-linux-android"; cat "$here/makepkg/overrides.conf"; } > "$W/makepkg.conf" || exit 1
cp "$here/layout.sh" "$W/" || exit 1
for p; do
	[ -f "$here/$p/PKGBUILD" ] || { echo "no recipe: $p" >&2; exit 1; }
	# -L: the recipe folders are links into andrux-aports/base
	rm -rf "$W/$p" && cp -rL "$here/$p" "$W/$p" || exit 1
	for f in "$W/$p"/*.install; do
		[ -f "$f" ] || continue
		while IFS='=' read -r k v; do
			case $k in [A-Z]*) sed -i "s|@$k@|$v|g" "$f" ;; esac
		done < "$lay"
		! grep -n '@[A-Z]*@' "$f" || { echo "$f: a key the layout lacks" >&2; exit 1; }
	done
	echo "== $p"
	(cd "$W/$p" && GNUPGHOME=$here/gpg LAYOUT=$lay PKGDEST=$D SRCDEST=$here/sources BUILDDIR=$W/build \
		makepkg --config "$W/makepkg.conf" -f -C -d --noconfirm > "$W/$p.log" 2>&1) || { tail -30 "$W/$p.log"; exit 1; }
	tail -3 "$W/$p.log"
done
ls -l "$D"
