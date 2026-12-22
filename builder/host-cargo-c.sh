#!/bin/sh
# host-cargo-c.sh PREFIX: cargo-c, cargo's cbuild and cinstall for Rust
# libraries with a C interface (librav1e), the build machine's own, into
# PREFIX/bin beside host-tools.sh's: built from its release's source, as
# Alpine builds it and by Alpine's sums, with one patch: a library for
# Android is versioned as on Linux (cargo-c-linux-sonames.patch), which the
# release's own program does for every system but Android. Its sources are
# fetched once into SRCDEST (default PREFIX/src), its crates by its lock file
# into CARGO_HOME. Needs cargo, cc, patch, pkg-config, and curl's, openssl's
# and libssh2's headers. Holds no path of its own.
set -eu
[ $# = 1 ] || { echo "usage: host-cargo-c.sh PREFIX" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1/bin"
PREFIX=$(cd "$1" && pwd)
SRCDEST=${SRCDEST:-$PREFIX/src}
v=0.10.28
url=https://github.com/lu-zero/cargo-c
mkdir -p "$SRCDEST"
# get FILE URL SHA512
get() {
	[ -f "$SRCDEST/$1" ] || { curl -fsSL -o "$SRCDEST/$1.part" "$2" && mv "$SRCDEST/$1.part" "$SRCDEST/$1"; }
	echo "$3  $SRCDEST/$1" | sha512sum -c - > /dev/null || { echo "$1: its sha512 is not Alpine's" >&2; exit 1; }
}
get cargo-c-$v.tar.gz $url/archive/v$v.tar.gz \
	aa584e1cae3bf375747c594574b9504e863499fa04a510658b15aa8340308a6cc7d430796f940fa2dd784ad1d485f8313e689cd26593fe332febbeae38c60119
get cargo-c-$v-Cargo.lock $url/releases/download/v$v/Cargo.lock \
	7a9155ea936edff2f6b1d88910704ac476413d04baf220dc8e5f864d3eb2ddc34e7564f21919c61f8b7c4d574792e55bf8ed94effea38da45cc70421765b6d46
w=$(mktemp -d)
trap 'rm -rf "$w"' EXIT
tar -xzf "$SRCDEST/cargo-c-$v.tar.gz" -C "$w" --strip-components=1
cp "$SRCDEST/cargo-c-$v-Cargo.lock" "$w/Cargo.lock"
patch -s -p1 -d "$w" < "$here/cargo-c-linux-sonames.patch"
(cd "$w" && LIBSSH2_SYS_USE_PKG_CONFIG=1 CARGO_TARGET_DIR="$w/target" cargo build --release --locked)
for t in capi cbuild cinstall ctest; do
	# in place of the one there, which a build may be running
	cp "$w/target/release/cargo-$t" "$PREFIX/bin/cargo-$t.new"
	mv "$PREFIX/bin/cargo-$t.new" "$PREFIX/bin/cargo-$t"
done
echo "cargo-c $v in $PREFIX/bin"
