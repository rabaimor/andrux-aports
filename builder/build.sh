#!/bin/sh
# build.sh RECIPE...: each recipe folder built by abuild for one
# architecture, after env-ARCH.sh (config.sh's) is sourced: the packages it
# builds against (makedepends_host, or makedepends when it names no host
# ones) installed into the sysroot from the builder's own
# repository by apk, as a virtual package; then abuild with -d, which
# installs nothing itself, since abuild's own install wants root's apk on
# an Alpine build machine; then the virtual package removed again. The
# build machine's own tools (makedepends_build) come from the build
# machine, never from apk. A package sysroot-base names, the recipe's own
# or one of its subpackages, stays installed in the sysroot once built. Holds no path of its own.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 1 ] || { echo "usage: . env-ARCH.sh; build.sh RECIPE..." >&2; exit 2; }
: "${ABUILD_USERDIR:?source env-ARCH.sh first}"
. "$ABUILD_USERDIR/abuild.conf"
for r in "$@"; do
	r=$(cd "$r" && pwd)
	# the recipe's own lists, read as abuild reads them: sourced in a
	# subshell with startdir set
	deps=$(cd "$r" && startdir=$r CARCH=$CARCH CTARGET_ARCH=$CARCH sh -c '
		. ./APKBUILD > /dev/null
		echo ${makedepends_host-$makedepends}' | tr ' ' '\n' | grep -v '^!' | sort -u | tr '\n' ' ')
	name=$(basename "$r")
	if [ -n "${deps% }" ]; then
		echo "$name: into the sysroot: $deps"
		$APK --root "$CBUILDROOT" --usermode --no-interactive \
			--repository "$REPODEST/$(basename "$(dirname "$r")")" \
			add --virtual ".makedepends-$name" $deps
	fi
	rc=0
	(cd "$r" && abuild -d) || rc=$?
	[ -z "${deps% }" ] || $APK --root "$CBUILDROOT" --no-interactive del ".makedepends-$name" > /dev/null
	[ $rc = 0 ] || { echo "$name: abuild failed, $rc" >&2; exit $rc; }
	# the loud check: a package naming the build machine's folders is
	# taken out of the repository again, abuild's cleanpkg, and fails
	lc=0
	REPODEST=$REPODEST CARCH=$CARCH sh "$here/leaks.sh" "$r" || lc=$?
	[ $lc != 2 ] || { echo "$name: leaks.sh could not run" >&2; exit 2; }
	if [ $lc != 0 ]; then
		(cd "$r" && abuild cleanpkg) > /dev/null
		echo "$name: a package names the build machine's folders, leaks.sh above; removed from the repository" >&2
		exit 1
	fi
	echo "$name: built"
	# the recipe's packages sysroot-base names, its -dev too
	keep=$(grep -x -e "$name" -e "$name-[a-z0-9-]*" "$here/sysroot-base" | tr '\n' ' ')
	if [ -n "$keep" ]; then
		$APK --root "$CBUILDROOT" --usermode --no-interactive \
			--repository "$REPODEST/$(basename "$(dirname "$r")")" add --upgrade $keep > /dev/null
		echo "$name: kept in the sysroot, sysroot-base, its new build in place: $keep"
	fi
done
