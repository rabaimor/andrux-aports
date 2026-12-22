#!/bin/sh
# host-autotools.sh PREFIX: the build machine's own m4, bison, flex,
# autoconf, automake, libtool and pkgconf, built from upstream's sources into PREFIX (beside
# host-tools.sh's abuild and apk), never into the system: the recipes that
# run autoreconf regenerate their configure scripts with them, and aclocal
# finds every macro in PREFIX/share/aclocal, pkgconf's pkg.m4 and
# libtool's among them, as on an Alpine build machine; bison and flex read
# their data and m4 from PREFIX, where a copy built for another machine
# looks in that machine's /usr.
#
# The versions and sums are Alpine's of 2026-12-19, its patches left out:
# m4's format-security.patch, libtool's no-xz.patch and bison's
# gcc15-glibcxx-assertions.patch only serve Alpine's own build and tests. Each archive is fetched once into SRCDEST (default PREFIX/src)
# and checked against host-tools.sha512 beside this script.
#
# Needs on the build machine: cc, make, perl, curl, xz. Holds no path of its own.
set -eu
[ $# = 1 ] || { echo "usage: host-autotools.sh PREFIX" >&2; exit 2; }
mkdir -p "$1"
PREFIX=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
SRCDEST=${SRCDEST:-$PREFIX/src}
W=$PREFIX/work
mkdir -p "$SRCDEST" "$W"
# each tool built finds the ones before it
export PATH="$PREFIX/bin:$PATH"

fetch() { # fetch URL: into SRCDEST once, then checked by its pinned sum
	f=$SRCDEST/${1##*/}
	if [ ! -f "$f" ]; then
		curl -fsSL --retry 3 -o "$f.part" "$1"
		mv "$f.part" "$f"
	fi
	want=$(grep "  ${1##*/}\$" "$here/host-tools.sha512" | cut -d' ' -f1)
	[ -n "$want" ] || { echo "no pinned sum for ${1##*/}" >&2; exit 1; }
	[ "$(sha512sum "$f" | cut -d' ' -f1)" = "$want" ] || { echo "${1##*/}: its sum is not the pinned one" >&2; exit 1; }
	echo "checked ${1##*/}"
}

# gnu NAME-VERSION.tar.EXT [CONFIGURE ARGS]: unpacked, configured into
# PREFIX, built and installed, its logs in W
gnu() {
	a=$1 n=${1%.tar.*}
	shift
	rm -rf "$W/$n" && tar -xf "$SRCDEST/$a" -C "$W"
	(cd "$W/$n" && ./configure --prefix="$PREFIX" "$@" > "$W/$n.configure.log" 2>&1 &&
		make > "$W/$n.make.log" 2>&1 && make install > "$W/$n.install.log" 2>&1) ||
		{ echo "$n failed; its logs: $W/$n.*.log" >&2; exit 1; }
	echo "built $n"
}

fetch https://ftp.gnu.org/gnu/m4/m4-1.4.21.tar.gz
fetch https://ftp.gnu.org/gnu/bison/bison-3.8.2.tar.xz
fetch https://github.com/westes/flex/releases/download/v2.6.4/flex-2.6.4.tar.gz
fetch https://ftp.gnu.org/gnu/autoconf/autoconf-2.73.tar.gz
fetch https://ftp.gnu.org/gnu/automake/automake-1.18.1.tar.xz
fetch https://ftp.gnu.org/gnu/libtool/libtool-2.6.2.tar.gz
fetch https://distfiles.ariadne.space/pkgconf/pkgconf-3.0.11.tar.xz

gnu m4-1.4.21.tar.gz
gnu bison-3.8.2.tar.xz
gnu flex-2.6.4.tar.gz
gnu autoconf-2.73.tar.gz
gnu automake-1.18.1.tar.xz
gnu libtool-2.6.2.tar.gz
# its Android case names libraries as on Linux, for every recipe that runs
# autoreconf, as the shipped configure scripts by main/layout.sh
sh "$here/../main/linux-sonames.sh" "$PREFIX/share/aclocal"
# pkgconf for its pkg.m4, and as the build machine's pkg-config, Alpine's way
gnu pkgconf-3.0.11.tar.xz --disable-static
ln -sf pkgconf "$PREFIX/bin/pkg-config"
for t in m4 bison flex autoconf automake libtoolize pkgconf; do "$PREFIX/bin/$t" --version | head -n 1; done
