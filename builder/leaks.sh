#!/bin/sh
# leaks.sh RECIPE: the loud check after a build, on each package the recipe
# made: a file naming the package folder ($pkgdir), the recipe's own folder
# or the builder's (its sysroot, toolchain and host tools) fails it,
# since a program or a build file there would look on the phone for a
# folder that exists only on the build machine: an RPATH a libtool relink
# took from the package folder, a path compiled in from a DESTDIR install,
# a cmake or pkg-config file naming the sysroot. abuild's own check sees
# only /home/ in an RPATH, Alpine's builders' home. The name of the build
# machine's user (ROOM_NAME, room.sh's) fails it too. The recipe's source
# folder, which compilers write into assert messages by __FILE__, as
# Alpine's and Termux's packages carry it, is counted and allowed. A file
# under usr that root alone can read fails it as well.
# Run by room.sh with env-ARCH.sh sourced, the room's srcdir and pkgbasedir
# in the environment.
# Its answer: 0 clean, 1 a leak, 2 it could not run.
set -u
r=$(cd "$1" && pwd) || exit 2
[ -n "${ABUILD_USERDIR:-}" ] && [ -n "${REPODEST:-}" ] && [ -n "${CARCH:-}" ] ||
	{ echo "leaks.sh: ABUILD_USERDIR, REPODEST and CARCH from the build's environment" >&2; exit 2; }
bad="${pkgbasedir:?}/" builder="${ABUILD_USERDIR%/*}/" src="${srcdir:?}/"
dir="$REPODEST/$(basename "$(dirname "$r")")/$CARCH"
rc=0
for f in $(cd "$r" && abuild listpkg); do
	[ -f "$dir/$f" ] || { echo "leaks: $f: not in $dir" >&2; exit 2; }
	t=$(mktemp -d)
	tar xzf "$dir/$f" -C "$t" --exclude='.PKGINFO' --exclude='.SIGN.*' --exclude='.*-install' --exclude='.trigger' 2> /dev/null || true
	# a file its mode keeps unreadable, a setuid one as busybox.suid, is checked too
	chmod -R u+r "$t"
	hits=$(cd "$t" && grep -rlaF -e "$bad" -e "$builder" -e "$r/" . || true)
	if [ -n "$hits" ]; then
		echo "leaks: $f: a build machine's folder in" >&2
		for h in $hits; do
			echo "  ${h#./}: $(grep -aoF -e "$bad" -e "$builder" -e "$r/" "$t/$h" | sort -u | tr '\n' ' ')" >&2
		done
		rc=1
	fi
	# the build machine's own user, by name, but in an address of a repository
	case ${ROOM_NAME:-root} in root | build | builder | user) who= ;; *)
		who=$(cd "$t" && grep -rlaF "$ROOM_NAME" . | while read -r h; do
			! grep -aoE ".{0,11}$ROOM_NAME" "$h" | grep -avqF "github.com/$ROOM_NAME" || echo "${h#./}"
		done) ;;
	esac
	[ -z "$who" ] || { echo "leaks: $f: the build machine's user named in" $who >&2; rc=1; }
	# a file under usr only root can read, from a recipe written for one user;
	# a setuid program is narrow on purpose
	shut=$(tar tvzf "$dir/$f" 2> /dev/null | awk '$1 ~ /^-/ && $1 !~ /s/ && substr($1, 8, 1) != "r" && $NF ~ /^usr\// { print $NF }')
	[ -z "$shut" ] || { echo "leaks: $f: no one but root can read" $shut >&2; rc=1; }
	n=$(cd "$t" && grep -rlaF "$src" . | wc -l)
	[ "$n" = 0 ] || echo "leaks: $f: the source folder named in $n file(s), by __FILE__ as a rule; allowed"
	rm -rf "$t"
done
exit $rc
