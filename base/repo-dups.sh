#!/bin/sh
# repo-dups.sh FILESDB: two checks of a pacman repository's files, from its
# .files database (core.files), each fault one line; ends 0 when there is
# none, 1 when there is any, 2 on a bad argument. Read only.
#
# 1. A file two packages both own: the path, then its owners.
#    Why: Termux's builder packs whatever in the prefix is newer than the
#    build's start (termux_step_copy_into_massagedir.sh), so anything another
#    job writes into the same prefix meanwhile lands in that package: on
#    2026-12-14 libaom, aom-tools and libaom-static took about 6,500 of LLVM's
#    files, fftw 182 of nodejs-lts's. pacman refuses to install two packages
#    owning one file.
# 2. A path under one of baselayout's links: "under-link", the package, the
#    path, the link. The links are read from the database itself, baselayout's
#    entries without a trailing slash (pacman lists a folder with one, a link
#    without), so nothing here names a path. Why: since the sbin merge
#    (630b53e) usr/sbin is a link to bin, as on Arch; pacman follows the link,
#    but a package listing usr/sbin, or anything under it, as its own folder
#    conflicts with it. The same holds for every link of baselayout's.
set -u
db=${1:-}
[ -f "$db" ] || { echo "usage: repo-dups.sh <repo>.files" >&2; exit 2; }
d=$(mktemp -d) || exit 2
trap 'rm -rf "$d"' EXIT
tar -xf "$db" -C "$d" || exit 2
for x in "$d"/*/files; do
	p=$(sed -n '/^%NAME%$/{n;p;q}' "$(dirname "$x")/desc")
	sed '1d' "$x" | sed "s|^|$p	|"
done > "$d/all.tsv"
bad=0
grep -v '/$' "$d/all.tsv" | awk -F'\t' '{o[$2] = o[$2] " " $1; n[$2]++}
	END {bad = 0; for (f in n) if (n[f] > 1) {print f "\t" o[f]; bad = 1}; exit bad}' || bad=1
awk -F'\t' '$1 == "baselayout" && $2 !~ /\/$/ {print $2}' "$d/all.tsv" > "$d/links"
if [ -s "$d/links" ]; then
	awk -F'\t' 'NR == FNR {link[$1] = 1; next}
		$1 != "baselayout" {for (l in link) if ($2 == l "/" || index($2, l "/") == 1) {print "under-link\t" $1 "\t" $2 "\t" l; bad = 1}}
		END {exit bad}' "$d/links" "$d/all.tsv" || bad=1
else
	echo "note: baselayout holds no link in this database; the second check had nothing to read" >&2
fi
exit $bad
