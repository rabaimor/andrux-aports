#!/bin/sh
# host-gpep517.sh PREFIX: gpep517, by which Alpine's recipes build a python
# package through the backend it names, into PREFIX beside host-tools.sh's
# abuild: Alpine's version and sum, run by the build machine's python3, which
# also holds the backends (flit-core, setuptools) and python's installer.
# Fetched once into SRCDEST (default PREFIX/src). Holds no path of its own.
set -eu
[ $# = 1 ] || { echo "usage: host-gpep517.sh PREFIX" >&2; exit 2; }
mkdir -p "$1/bin" "$1/lib"
PREFIX=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
SRCDEST=${SRCDEST:-$PREFIX/src}
v=20
f=$SRCDEST/gpep517-v$v.tar.gz
mkdir -p "$SRCDEST"
[ -f "$f" ] || { curl -fsSL --retry 3 -o "$f.part" "https://github.com/gentoo/gpep517/archive/v$v/gpep517-v$v.tar.gz" && mv "$f.part" "$f"; }
want=$(grep "  gpep517-v$v.tar.gz\$" "$here/host-tools.sha512" | cut -d' ' -f1)
[ -n "$want" ] && [ "$(sha512sum "$f" | cut -d' ' -f1)" = "$want" ] || { echo "gpep517-v$v.tar.gz: its sum is not the pinned one" >&2; exit 1; }
rm -rf "$PREFIX/lib/gpep517" && mkdir "$PREFIX/lib/gpep517"
tar -xzf "$f" -C "$PREFIX/lib/gpep517" --strip-components=1 --wildcards '*/gpep517/*'
printf '%s\n' '#!/bin/sh' '# host-gpep517.sh'"'"'s gpep517, run from its release archive' \
	'here=$(dirname "$(readlink -f "$0")")' \
	'PYTHONPATH=$here/../lib/gpep517${PYTHONPATH:+:$PYTHONPATH} exec python3 -m gpep517 "$@"' > "$PREFIX/bin/gpep517"
chmod 755 "$PREFIX/bin/gpep517"
echo "gpep517 $v in $PREFIX"
