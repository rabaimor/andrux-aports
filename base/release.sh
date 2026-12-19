#!/bin/sh
# release.sh LAYOUT ARCH: the installer's folder for one ARCH, release/<ARCH>,
# from pkgs/<layout's name>-<ARCH>: the four base packages, pacman's static
# binary taken from its own package, and bootstrap.conf, that package's
# pacman.conf less DownloadUser, since alpm exists only after the base is
# in, and HoldPkg, which makes the undo's -R of pacman ask. Holds no path of
# its own but its own folder.
set -u
[ $# = 2 ] && [ -r "$1" ] || { echo "usage: release.sh <layout> <aarch64|armv7h|x86_64>" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
LAYOUT=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); . "$here/layout.sh" || exit 1
L=$(basename "$1" .layout); P=$here/pkgs/$L-$2; O=$here/release/$2
for n in baselayout andrux openssh pacman busybox; do
	[ "$(ls "$P"/$n-[0-9]*-$2.pkg.tar.zst 2>/dev/null | wc -l)" = 1 ] || { echo "$P: not one $n package" >&2; exit 1; }
done
rm -rf "$O" && mkdir -p "$O" && cp "$P"/*.pkg.tar.zst "$O/" || exit 1
t=$(mktemp -d) && bsdtar -xf "$P"/pacman-[0-9]*-$2.pkg.tar.zst -C "$t" "$_R/$_BINDIR/pacman" "$_R/$_SYSCONFDIR/pacman.conf" || exit 1
install -m 755 "$t/$_R/$_BINDIR/pacman" "$O/pacman" &&
grep -vE '^(DownloadUser|HoldPkg)\b' "$t/$_R/$_SYSCONFDIR/pacman.conf" > "$O/bootstrap.conf" || exit 1
rm -rf "$t"
(cd "$O" && sha256sum * > SHA256SUMS) && ls -l "$O"
