#!/bin/sh
# starts.sh LEVEL TREE: every program of the system tree TREE started once,
# with --version and nothing on its input, on plain Android at the API level
# LEVEL (room.sh), and named with its line when Android's loader refuses it or
# warns of it, or when it ends by a signal: a library or a symbol that isn't
# there is found here, for all packages at once, before a phone finds it.
# What a program answers to --version is its own affair, and one that waits
# is ended after SECONDS (20) and counted as started. 129 is no signal here:
# git's programs end so when they only print their usage.
#
# TREE holds busybox, whose sh, xargs and timeout run it. From the
# environment what room.sh needs, and JOBS, how many at once (3). Exit 1 when
# any is named.
set -eu
[ $# = 2 ] || { echo "usage: IMAGES= QEMU= LAYOUT= starts.sh LEVEL TREE" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
root=$(sed -n 's/^ROOT=//p' "${LAYOUT:?}") bin=$(sed -n 's/^BINDIR=//p' "$LAYOUT")
w=$(mktemp -d)
trap 'rm -rf "$w"' EXIT
mkdir "$w/out" "$w/end"
# each program, a file that names a loader, by its path on the system
python3 -I - "$2" "$root" > "$w/names" <<'EOF'
import os, struct, sys
tree, root = sys.argv[1:]
for d, _, names in os.walk(tree):
    for n in names:
        p = os.path.join(d, n)
        if os.path.islink(p) or not os.path.isfile(p) or not os.access(p, os.R_OK):
            continue
        with open(p, "rb") as f:
            b = f.read(4096)
        if b[:4] != b"\x7fELF" or len(b) < 64:
            continue
        wide = b[4] == 2
        at, = struct.unpack_from("<Q", b, 32) if wide else struct.unpack_from("<I", b, 28)
        size, count = struct.unpack_from("<HH", b, 54 if wide else 42)
        if any(struct.unpack_from("<I", b, at + i * size)[0] == 3 for i in range(count) if at + i * size + 4 <= len(b)):
            print(root + p[len(tree):])
EOF
sort "$w/names" > "$w/sorted"
# its tools by busybox's own name: a tree made without its trigger has no links
b=$root/$bin/busybox
cat > "$w/one" <<EOF
o=/starts/out/\$(echo "\$1" | $b tr / _)
$b timeout -k 2 ${SECONDS_EACH:-20} "\$1" --version < /dev/null > "\$o" 2>&1
r=\$?
l=\$($b grep -m1 -aE 'CANNOT LINK|cannot locate|WARNING: linker|text relocations|unexpected e_machine' "\$o")
case \$r in 13[0-689] | 14[0-2] | 159) l="ended by signal \$((r - 128)) \$l" ;; esac
[ -z "\$l" ] || echo "\$1: \$l" | $b cut -c1-300
echo "\$1" > "/starts/end/\${o##*/}"
EOF
# xargs stops at the first child a signal ends, so its child is one more shell
echo "$b sh /starts/one \"\$1\" || :" > "$w/each"
BINDS="${BINDS:-} $w:/starts" sh "$here/room.sh" "$1" "$2" "$b" sh -c \
	"$b xargs -P ${JOBS:-3} -n 1 $b sh /starts/each < /starts/names" > "$w/found" || true
# one whose look at a program ended half way is named too
cat "$w/end"/* 2> /dev/null | sort | comm -23 "$w/sorted" - | sed 's/$/: started, and the look at it ended half way/' >> "$w/found"
sort "$w/found"
ran=$(ls "$w/out" | wc -l)
echo "$ran of $(wc -l < "$w/names") programs started on Android at API $1, $(wc -l < "$w/found") named"
[ "$ran" -gt 0 ] && [ "$ran" = "$(wc -l < "$w/names")" ] && [ ! -s "$w/found" ]
