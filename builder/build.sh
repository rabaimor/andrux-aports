#!/bin/sh
# build.sh RECIPE...: each recipe folder built by abuild for one
# architecture, after env-ARCH.sh (config.sh's) is sourced: in a room of its
# own (room.sh), then, only when the build and its check for the build
# machine's folders both passed, its packages put into the builder's
# repository and the index signed again, one recipe at a time, so several
# build.sh may run side by side (build-all.py). A package sysroot-base
# names, the recipe's own or one of its subpackages, is then installed in
# the sysroot itself, which every room is made from; build-all.py builds
# those first and alone. Holds no path of its own.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 1 ] || { echo "usage: . env-ARCH.sh; build.sh RECIPE..." >&2; exit 2; }
: "${ABUILD_USERDIR:?source env-ARCH.sh first}"
. "$ABUILD_USERDIR/abuild.conf"
B=${ABUILD_USERDIR%/*}
for r in "$@"; do
	r=$(cd "$r" && pwd) name=$(basename "$r") repo=$(basename "$(dirname "$r")")
	out=$B/out/$CARCH/$name disk=
	rm -rf "$out"; mkdir -p "$out"
	# a large source is built on disk, not in memory: what it unpacks to and
	# compiles is some twenty times the archive
	(cd "$r" && abuild fetch)
	kb=$(cd "$r" && startdir=$r CARCH=$CARCH sh -c '
		. ./APKBUILD > /dev/null
		for s in $source; do case $s in *::*) s=${s%%::*} ;; esac; [ ! -f "$0/${s##*/}" ] || du -kL "$0/${s##*/}"; done' "$SRCDEST" | awk '{n += $1} END {print n + 0}')
	if [ "$kb" -gt "${ROOM_ARCHIVE_KB:-40000}" ]; then
		disk=$B/room/$CARCH/$name
		# steps go on in a kept build, its packages made anew
		if [ -n "${ROOM_STEPS:-}" ]; then gone=$disk/$name/pkg; else gone=$disk; fi
		[ ! -e "$gone" ] || { chmod -R u+w "$gone"; rm -rf "$gone"; }
		mkdir -p "$disk"
		echo "$name: its source is $((kb / 1024)) MB packed: built on disk"
	fi
	rc=0
	REPODEST=$out ROOM_DISK=$disk sh "$here/room.sh" "$r" || rc=$?
	[ -n "${ROOM_KEEP:-}" ] && [ $rc != 0 ] || [ -z "$disk" ] || { chmod -R u+w "$disk" 2> /dev/null || true; rm -rf "$disk"; }
	[ $rc = 0 ] || { echo "$name: not built, $rc" >&2; exit 1; }
	mkdir -p "$REPO/$repo/$CARCH"
	flock "$REPO/.lock" sh -c 'mv "$1/$2/$3"/*.apk "$4/$2/$3/" && cd "$5" && REPODEST=$4 abuild index' \
		- "$out" "$repo" "$CARCH" "$REPO" "$r"
	rm -rf "$out"
	echo "$name: built"
	keep=$(grep -x -e "$name" -e "$name-[a-z0-9-]*" "$here/sysroot-base" | tr '\n' ' ')
	if [ -n "$keep" ]; then
		$APK --root "$CBUILDROOT" --usermode --no-interactive --repository "$REPO/$repo" add --upgrade $keep > /dev/null
		# the same version built again is taken too
		$APK --root "$CBUILDROOT" --no-interactive --repository "$REPO/$repo" upgrade --available > /dev/null
		echo "$name: kept in the sysroot, sysroot-base, its new build in place: $keep"
	fi
done
