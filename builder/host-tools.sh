#!/bin/sh
# host-tools.sh PREFIX: the build machine's own abuild, apk and scanelf,
# built from Alpine's sources into PREFIX (bin/, share/, etc/), never into
# the system, for building andrux's packages with abuild on any Linux.
#
# The versions are Alpine's of 2026-12-16: abuild 3.19.0_rc1 with Alpine's
# one patch, apk-tools 3.0.12 stock (Alpine's repo-hash-sha1.patch only keeps
# Alpine's old cache names across its own upgrade, which nothing here has),
# pax-utils 1.3.11 for scanelf. Each archive is fetched once into SRCDEST
# (default PREFIX/src) and checked against host-tools.sha512 beside this
# script; a mismatch stops it.
#
# abuild names #!/bin/ash; where the build machine has none, its scripts name
# ABUILD_SHELL instead (default: the bash on PATH), and it says so.
# abuild's bc, for its size sums, comes from the system, or from a stand-in
# when the system has none.
#
# Needs on the build machine: cc, make, meson, ninja, pkg-config, curl,
# openssl and zlib with their headers. Holds no path of its own.
set -eu
[ $# = 1 ] || { echo "usage: host-tools.sh PREFIX" >&2; exit 2; }
mkdir -p "$1"
PREFIX=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
SRCDEST=${SRCDEST:-$PREFIX/src}
W=$PREFIX/work
mkdir -p "$SRCDEST" "$W"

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

fetch https://distfiles.gentoo.org/pub/proj/toolchain/pax-utils/pax-utils-1.3.11.tar.xz
fetch https://gitlab.alpinelinux.org/alpine/apk-tools/-/archive/v3.0.12/apk-tools-v3.0.12.tar.gz
fetch https://gitlab.alpinelinux.org/alpine/abuild/-/archive/3.19.0_rc1/abuild-3.19.0_rc1.tar.gz

# pax-utils: scanelf alone is what abuild calls; Alpine's own options less
# seccomp and libcap, which a build tool on a build machine has no use for
rm -rf "$W/pax-utils-1.3.11" && tar -xJf "$SRCDEST/pax-utils-1.3.11.tar.xz" -C "$W"
meson setup "$W/pax-build" "$W/pax-utils-1.3.11" --wipe -Dprefix="$PREFIX" \
	-Dlddtree_implementation=sh -Duse_seccomp=false -Duse_libcap=disabled \
	-Dbuild_manpages=disabled -Dtests=false > "$W/pax-setup.log" 2>&1 ||
	{ tail "$W/pax-setup.log" >&2; exit 1; }
meson install -C "$W/pax-build" > "$W/pax-install.log" 2>&1 || { tail "$W/pax-install.log" >&2; exit 1; }
echo "built scanelf"

# apk-tools v3: the build machine's apk, for abuild's index and installs
rm -rf "$W/apk-tools-v3.0.12" && tar -xzf "$SRCDEST/apk-tools-v3.0.12.tar.gz" -C "$W"
meson setup "$W/apk-build" "$W/apk-tools-v3.0.12" --wipe -Dprefix="$PREFIX" \
	-Ddocs=disabled -Dhelp=disabled -Dzstd=disabled -Dlua=disabled \
	-Dpython=disabled -Dtests=disabled -Ddefault_library=static > "$W/apk-setup.log" 2>&1 ||
	{ tail "$W/apk-setup.log" >&2; exit 1; }
meson install -C "$W/apk-build" > "$W/apk-install.log" 2>&1 || { tail "$W/apk-install.log" >&2; exit 1; }
echo "built apk"

# abuild, with Alpine's patch and three of the builder's own; its config and
# share under PREFIX; no manual pages, which need scdoc
rm -rf "$W/abuild-3.19.0_rc1" && tar -xzf "$SRCDEST/abuild-3.19.0_rc1.tar.gz" -C "$W"
(cd "$W/abuild-3.19.0_rc1" && git apply "$here/0001-abuild-preserve-APKBUILD-perms-in-checksum.patch" "$here/0002-abuild-no-sysroot-in-flags.patch" "$here/0003-abuild-elf-step.patch" "$here/0004-abuild-owner-below-root.patch" &&
	make prefix="$PREFIX" sysconfdir="$PREFIX/etc" MAN_1_PAGES= MAN_5_PAGES= > "$W/abuild-make.log" 2>&1 &&
	make install prefix="$PREFIX" sysconfdir="$PREFIX/etc" MAN_1_PAGES= MAN_5_PAGES= > "$W/abuild-install.log" 2>&1) ||
	{ tail "$W/abuild-make.log" "$W/abuild-install.log" >&2; exit 1; }
echo "built abuild"

if [ ! -x /bin/ash ]; then
	sh_=${ABUILD_SHELL:-$(command -v bash)}
	[ -x "$sh_" ] || { echo "no /bin/ash and no ABUILD_SHELL" >&2; exit 1; }
	for f in "$PREFIX"/bin/*; do
		[ -f "$f" ] && [ ! -L "$f" ] && head -c 11 "$f" | grep -q '^#!/bin/ash' || continue
		sed -i "1s|^#!/bin/ash|#!$sh_|" "$f"
		echo "$(basename "$f"): #!/bin/ash is $sh_ here, the build machine having no ash"
	done
fi
if ! command -v bc > /dev/null; then
	printf '%s\n' '#!/bin/sh' '# bc stand-in for abuild, which only sums a line of a+b+c' \
		"awk -F+ '{s=0; for (i = 1; i <= NF; i++) s += \$i; printf \"%d\\n\", s}'" > "$PREFIX/bin/bc"
	chmod 755 "$PREFIX/bin/bc"
	echo "bc: the system has none, a stand-in for abuild's sums"
fi
rm -rf "$W"
echo "done: $PREFIX/bin first on PATH runs them"
