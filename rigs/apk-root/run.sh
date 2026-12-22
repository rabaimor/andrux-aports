#!/bin/sh
# run.sh SOURCE PATCH WORK: main/apk-tools' one patch proven on the build
# machine, no root and no phone: apk built three times from SOURCE, its
# release archive: as released; patched, every value left at its default;
# and patched for a scratch root, its libraries' folder usr/lib. The first
# two must do the same in apk's own tests, so the patch changes nothing for
# a system at /; then check.sh shows the same steps with the root named by
# a config file, as r2 had it, and compiled in, as the recipe does. About a
# minute; run it at each new release of apk, before the recipe takes it.
# From PATH: meson, ninja, pkg-config, cc, python3, unshare.
set -eu
[ $# = 3 ] || { echo "usage: run.sh SOURCE PATCH WORK" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
src=$(realpath "$1") patch=$(realpath "$2")
mkdir -p "$3"; W=$(realpath "$3")
[ -z "$(ls -A "$W")" ] || { echo "$W is not empty" >&2; exit 2; }
R=$W/built/root

mkdir "$W/stock" "$W/patched" "$W/config" "$W/built"
tar -xf "$src" -C "$W/stock" --strip-components=1
tar -xf "$src" -C "$W/patched" --strip-components=1
patch -d "$W/patched" -p1 < "$patch"
build() { # build SRC OUT C_ARGS
	VERSION=rig meson setup "$W/$2" "$W/$1" -Ddocs=disabled -Dhelp=disabled -Dzstd=disabled -Dlua=disabled \
		-Dpython=disabled -Dtests=disabled -Ddefault_library=static -Dc_args="$3" > "$W/$2.log" 2>&1 &&
		ninja -j2 -C "$W/$2" src/apk >> "$W/$2.log" 2>&1 || { tail -30 "$W/$2.log"; echo "$2: not built" >&2; return 1; }
}
# the three side by side, then the tests and the steps, all of them light
build stock b-stock "" & a=$!
build patched b-patched "" & b=$!
build patched b-root "'-DAPK_SYSTEM_ROOT=\"$R\"' '-DAPK_LIB_DIR=\"usr/lib\"' '-DAPK_SCRIPT_PATH=\"$R/usr/bin\"'" & c=$!
wait $a; wait $b; wait $c

sh "$here/suite.sh" "$W/b-stock/src/apk" "$W/stock" "$W/t-stock" > "$W/t-stock.out" & a=$!
sh "$here/suite.sh" "$W/b-patched/src/apk" "$W/patched" "$W/t-patched" > "$W/t-patched.out" & b=$!
unshare -r sh "$here/check.sh" "$W/b-stock/src/apk" "$W/config/root" config "$W/config/w" > "$W/config.out" 2>&1 & c=$!
unshare -r sh "$here/check.sh" "$W/b-root/src/apk" "$R" built "$W/built/w" > "$W/built.out" 2>&1 & d=$!
wait $a; wait $b; wait $c || true; wait $d || true
echo "== apk's own tests, as released"; cat "$W/t-stock.out"
echo "== the same, patched"; cat "$W/t-patched.out"
if diff "$W/t-stock/all" "$W/t-patched/all"; then echo "every test ends the same"; else echo "A TEST ENDS DIFFERENTLY"; fi

echo "== a root a config file names"; cat "$W/config.out"
echo "== a root compiled in"; cat "$W/built.out"
