#!/bin/sh
# host-cargo-c.sh PREFIX: cargo-c, cargo's cbuild and cinstall for Rust
# libraries with a C interface (librav1e), the build machine's own, into
# PREFIX/bin beside host-tools.sh's: the release Termux's toolchain setup
# pins (termux_setup_cargo_c), its musl binary, checked against Termux's
# sha256 before it is unpacked. Fetched once into SRCDEST (default
# PREFIX/src). Holds no path of its own.
set -eu
[ $# = 1 ] || { echo "usage: host-cargo-c.sh PREFIX" >&2; exit 2; }
mkdir -p "$1/bin"
PREFIX=$(cd "$1" && pwd)
SRCDEST=${SRCDEST:-$PREFIX/src}
v=0.10.15
sum=066ff231fffa7c5f22ede897dd968110eddee6f16eff6eaf9415231efce57dbb
f=$SRCDEST/cargo-c-$v-x86_64-unknown-linux-musl.tar.gz
mkdir -p "$SRCDEST"
[ -f "$f" ] || curl -fsSL -o "$f.part" "https://github.com/lu-zero/cargo-c/releases/download/v$v/cargo-c-x86_64-unknown-linux-musl.tar.gz"
[ -f "$f" ] || mv "$f.part" "$f"
echo "$sum  $f" | sha256sum -c - > /dev/null || { echo "cargo-c $v: sha256 is not Termux's pinned one" >&2; exit 1; }
tar -xzf "$f" -C "$PREFIX/bin" cargo-capi cargo-cbuild cargo-cinstall cargo-ctest
echo "cargo-c $v in $PREFIX/bin"
