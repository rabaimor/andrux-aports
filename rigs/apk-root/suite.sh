#!/bin/sh
# suite.sh APK SRC OUT: apk's own shell and solver tests, two at a time, one
# line a test in OUT/all, its exit code first: 0 passed, 77 skipped; the
# counts printed. Meson's own run of them wants cmocka, which this needs not.
set -eu
export APK=$1 TESTDIR=$2/test APK_CONFIG=/dev/null
out=$3; rm -rf "$out"; mkdir -p "$out"
{ (cd "$TESTDIR" && ls user/*.sh | sed 's/^/S /'); (cd "$TESTDIR" && ls solver/*.test | sed 's/^/V /'); } |
	xargs -P 2 -n 2 sh -c 'n=$(echo "$2" | tr / _); case $1 in
		S) sh "$TESTDIR/$2" > "$0/$n.log" 2>&1 ;;
		V) sh "$TESTDIR/solver.sh" "$TESTDIR/$2" > "$0/$n.log" 2>&1 ;;
		esac; echo "$? $2" > "$0/$n.rc"' "$out"
cat "$out"/*.rc | sort -k2 > "$out/all"
awk '{c[$1]++} END {for (k in c) printf "exit %s: %d tests\n", k, c[k]}' "$out/all"
