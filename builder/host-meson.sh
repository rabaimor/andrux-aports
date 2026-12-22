#!/bin/sh
# host-meson.sh PREFIX: the build machine's own meson into PREFIX, beside
# host-tools.sh's abuild and apk and first on the builder's PATH, never into
# the system: Alpine's version and sum, with one patch beside this script,
# meson-linux-sonames.patch, so a library built for Android is named as on
# Linux. Run from its release archive, as meson can be, by the build
# machine's python3. Fetched once into SRCDEST (default PREFIX/src).
# Needs python3, curl, git. Holds no path of its own.
set -eu
[ $# = 1 ] || { echo "usage: host-meson.sh PREFIX" >&2; exit 2; }
mkdir -p "$1/bin" "$1/lib"
PREFIX=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
SRCDEST=${SRCDEST:-$PREFIX/src}
v=1.12.1
f=$SRCDEST/meson-$v.tar.gz
mkdir -p "$SRCDEST"
[ -f "$f" ] || { curl -fsSL --retry 3 -o "$f.part" "https://github.com/mesonbuild/meson/releases/download/$v/meson-$v.tar.gz" && mv "$f.part" "$f"; }
want=$(grep "  meson-$v.tar.gz\$" "$here/host-tools.sha512" | cut -d' ' -f1)
[ -n "$want" ] && [ "$(sha512sum "$f" | cut -d' ' -f1)" = "$want" ] || { echo "meson-$v.tar.gz: its sum is not the pinned one" >&2; exit 1; }
rm -rf "$PREFIX/lib/meson.new" && mkdir "$PREFIX/lib/meson.new"
tar -xzf "$f" -C "$PREFIX/lib/meson.new" --strip-components=1 --exclude='*/test cases' --exclude='*/manual tests'
(cd "$PREFIX/lib/meson.new" && git apply "$here/meson-linux-sonames.patch")
grep -q "Android doesn't support shared_library versioning" "$PREFIX/lib/meson.new/mesonbuild/build.py" && { echo "the patch did not apply" >&2; exit 1; }
rm -rf "$PREFIX/lib/meson" && mv "$PREFIX/lib/meson.new" "$PREFIX/lib/meson"
printf '%s\n' '#!/bin/sh' '# host-meson.sh'"'"'s meson, run from its release archive' \
	'exec python3 "$(dirname "$(readlink -f "$0")")/../lib/meson/meson.py" "$@"' > "$PREFIX/bin/meson"
chmod 755 "$PREFIX/bin/meson"
echo "meson $("$PREFIX/bin/meson" --version) in $PREFIX, libraries for Android named as on Linux"
