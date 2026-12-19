#!/bin/sh
# repo.sh LAYOUT ARCH SEED: a pacman repository, repo/<ARCH>/, of every
# package built for one layout and one ARCH: the base's four from
# pkgs/<layout's name>-<ARCH>/, and the seed's, from SEED's
# out/<layout's name>-<ARCH>/ and termux-packages/output/, where
# build-package puts what it builds as a dependency. Of one name the newest
# file wins; a seed package named as a base one, or listed in
# repo-skip.txt beside this script, stays out. The database, core.db (the repository is core, as Arch's own),
# by the build machine's own repo-add; pkgs/fallback/ beside, base
# packages out of the release kept in the repository (runit, 2026-12-14); unsigned. Then every dependency of
# every package in it is looked up by name or provides, and what has no
# provider is listed. Holds no path of its own but its own folder.
set -u
[ $# = 3 ] && [ -r "$1" ] && [ -d "$3/termux-packages/output" ] || { echo "usage: repo.sh <layout> <aarch64|armv7h|x86_64> <seed folder>" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
L=$(basename "$1" .layout); A=$2; S=$(cd "$3" && pwd)
O=$here/repo/$A; B=$here/pkgs/$L-$A
rm -rf "$O" && mkdir -p "$O" || exit 1
t=$(mktemp) || exit 1
# name, mtime, file: base first, so a base name is taken before the seed's
for f in "$B"/*.pkg.tar.zst "$here/pkgs/fallback/$L-$A"/*.pkg.tar.zst "$S/out/$L-$A"/*.pkg.tar.* "$S/termux-packages/output"/*.pkg.tar.*; do
	[ -f "$f" ] || continue
	n=$(bsdtar -xOf "$f" .PKGINFO | awk '/^pkgname = /{print $3; exit}')
	a=$(bsdtar -xOf "$f" .PKGINFO | awk '/^arch = /{print $3; exit}')
	case $a in "$A"|any) ;; *) continue ;; esac
	case $f in "$B"/*|"$here/pkgs/fallback/"*) k=base ;; *) k=seed ;; esac
	printf '%s %s %s %s\n' "$n" "$k" "$(stat -c %Y "$f")" "$f"
done > "$t"
skip=$(grep -v '^#' "$here/repo-skip.txt" 2>/dev/null | awk '{print $1}')
base=$(awk '$2 == "base" {print $1}' "$t")
for n in $(awk '{print $1}' "$t" | sort -u); do
	if printf '%s\n' $base | grep -qx "$n"; then
		f=$(awk -v n="$n" '$1 == n && $2 == "base"' "$t" | sort -k3,3n | tail -1 | cut -d' ' -f4-)
		awk -v n="$n" '$1 == n && $2 == "seed" {print "left out, the base has it: " $4}' "$t"
	elif printf '%s\n' $skip | grep -qx "$n"; then
		echo "left out, repo-skip.txt: $n"; continue
	else
		f=$(awk -v n="$n" '$1 == n' "$t" | sort -k3,3n | tail -1 | cut -d' ' -f4-)
	fi
	cp "$f" "$O/" || exit 1
done
rm -f "$t"
(cd "$O" && repo-add -q core.db.tar.gz ./*.pkg.tar.*) || exit 1
echo "$(ls "$O" | grep -c '\.pkg\.tar\.') packages in $O"
# every dependency against the names and provides in the repository
python3 -I - "$O" <<'EOF'
import os, re, subprocess, sys
o = sys.argv[1]
have, deps = set(), {}
for f in sorted(os.listdir(o)):
    if '.pkg.tar.' not in f or f.endswith('.sig'):
        continue
    info = subprocess.run(['bsdtar', '-xOf', os.path.join(o, f), '.PKGINFO'], capture_output=True, text=True).stdout
    name = None
    for l in info.splitlines():
        k, _, v = l.partition(' = ')
        if k == 'pkgname':
            name = v; have.add(v)
        elif k == 'provides':
            have.add(re.split('[<>=]', v)[0])
        elif k == 'depend':
            deps.setdefault(re.split('[<>=]', v)[0], []).append(name)
miss = {d: u for d, u in deps.items() if d not in have}
for d in sorted(miss):
    print('no provider: %s, wanted by %s' % (d, ', '.join(sorted(set(miss[d])))))
print('%d dependencies without a provider' % len(miss))
EOF
