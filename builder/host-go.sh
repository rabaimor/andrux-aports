#!/bin/sh
# host-go.sh GOROOT PREFIX: the go that builds programs for the phone: the
# build machine's own, GOROOT, copied into PREFIX/lib/go, the link
# PREFIX/bin/go. A Go program carries Go's library in itself, with no C
# library below it to read the system's files, so that library names the
# layout's folders where it is built for Android: go-android-paths.patch,
# which also writes a crash to the terminal alone, as on Linux. A program go
# builds for the build machine keeps the machine's folders. A program that
# has to be built as one for Linux, static, for what it leaves out on
# Android (tailscale's router), has them by the tag layout.
# LAYOUT names the layout file. Holds no path of its own.
set -eu
[ $# = 2 ] || { echo "usage: LAYOUT= host-go.sh GOROOT PREFIX" >&2; exit 2; }
mkdir -p "$2/bin" "$2/lib"
from=$(cd "$1" && pwd) PREFIX=$(cd "$2" && pwd)
startdir=$(cd "$(dirname "$0")" && pwd)
. "$startdir/../main/layout.sh"
rm -rf "$PREFIX/lib/go.new" && cp -a "$from" "$PREFIX/lib/go.new"
chmod -R u+w "$PREFIX/lib/go.new"
(cd "$PREFIX/lib/go.new" && _patch go-android-paths.patch)
rm -rf "$PREFIX/lib/go" && mv "$PREFIX/lib/go.new" "$PREFIX/lib/go"
ln -sfn ../lib/go/bin/go "$PREFIX/bin/go"
echo "$("$PREFIX/bin/go" version) in $("$PREFIX/bin/go" env GOROOT)"
