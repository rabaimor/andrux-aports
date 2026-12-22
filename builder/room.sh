#!/bin/sh
# room.sh RECIPE: one recipe built in a room of its own, as Alpine's builders
# build each in a fresh container; build.sh runs it. No root is needed: it
# enters a user and mount namespace, with a root folder of its own that
# holds every folder of the build machine's, where
#   - the sysroot is an overlay, so what the recipe builds against is
#     installed for it alone, is gone with the room, and never meets what
#     another recipe left or a second build running now needs;
#   - the sysroot also lies at the system's own path, the layout's ROOT, as
#     a builder that is an Alpine itself has its /usr: a configure script
#     that looks into the prefix finds it, and a path a package records is
#     the phone's, never the build machine's;
#   - the source is unpacked and built in /mnt/<recipe>, in memory unless
#     ROOM_DISK names a folder, so a package's assert messages, which name
#     their source files, name no folder of the build machine;
#   - cmake's and meson's cross files are copies in /mnt/.cross, for the same
#     reason: a library may keep the path of its toolchain file (libaom);
#   - the interpreters a script of the sysroot's may name in its first line
#     (gpgrt-config's sh, glib-mkenums' env) are the build machine's, at the
#     tree's path, as an Alpine that builds has its own there;
# and then goes back to its caller's own id, since abuild refuses root.
# From the environment, env-ARCH.sh sourced: ABUILD_USERDIR; LAYOUT;
# REPODEST, where the packages go; ROOM_SIZE, the memory a room may take (3g).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
case ${ROOM:-} in
'')
	ROOM=make ROOM_UID=$(id -u) ROOM_GID=$(id -g) exec unshare -rm sh "$here/room.sh" "$1" ;;
make)
	. "$ABUILD_USERDIR/abuild.conf"
	root=$(sed -n 's/^ROOT=//p' "$LAYOUT")
	# the room's root, filled on /mnt, which is the room's own later
	mount -t tmpfs -o size=4m,mode=755 root /mnt
	for d in /*; do
		if [ -L "$d" ]; then
			cp -P "$d" "/mnt$d"
		elif [ -d "$d" ] && [ "$d" != /mnt ]; then
			mkdir "/mnt$d" && mount --rbind "$d" "/mnt$d"
		fi
	done
	mkdir /mnt/mnt /mnt/.machine
	if [ -n "${ROOM_DISK:-}" ]; then
		mount --bind "$ROOM_DISK" /mnt/mnt
	else
		mount -t tmpfs -o "size=${ROOM_SIZE:-3g},mode=755" room /mnt/mnt
	fi
	mkdir -p "/mnt/mnt/$(basename "$1")" /mnt/mnt/.sysroot /mnt/mnt/.cross
	for v in CMAKE_TOOLCHAIN_FILE MESON_CROSS; do
		eval "f=\${$v:-}"
		[ -z "$f" ] || { cp "$f" /mnt/mnt/.cross/ && export "$v=/mnt/.cross/${f##*/}"; }
	done
	mount -t tmpfs -o "size=${ROOM_SIZE:-3g},mode=755" sysroot /mnt/mnt/.sysroot
	mkdir /mnt/mnt/.sysroot/upper /mnt/mnt/.sysroot/work
	mount -t overlay sysroot -o "lowerdir=$CBUILDROOT,upperdir=/mnt/mnt/.sysroot/upper,workdir=/mnt/mnt/.sysroot/work" "/mnt$CBUILDROOT"
	mkdir -p "/mnt$root"
	mount --bind "/mnt$CBUILDROOT" "/mnt$root"
	cd /mnt
	pivot_root . .machine
	umount -l /.machine
	cd "$here"
	ROOM=build exec unshare --user --map-user="$ROOM_UID" --map-group="$ROOM_GID" sh "$here/room.sh" "$1" ;;
esac

# inside, as the caller
. "$ABUILD_USERDIR/abuild.conf"
r=$1 name=$(basename "$1")
export srcdir=/mnt/$name/src pkgbasedir=/mnt/$name/pkg tmpdir=/mnt/$name/tmp REPODEST CARCH
# the room knows one id, the caller's, so the kernel refuses a chown to any
# other with EINVAL, which fakeroot takes for a failure: fakeroot only
# records them, as abuild's own rootbld has it
export FAKEROOTDONTTRYCHOWN=1
cd "$r"
# what it builds against, read as abuild reads it, from the builder's own
# repository; the build machine's tools, makedepends_build, are the machine's
deps=$(startdir=$r CARCH=$CARCH CTARGET_ARCH=$CARCH sh -c '
	. ./APKBUILD > /dev/null
	echo ${makedepends_host-$makedepends}' | tr ' ' '\n' | grep -v '^!' | sort -u | tr '\n' ' ')
if [ -n "${deps% }" ]; then
	echo "$name: into the sysroot: $deps"
	$APK --root "$CBUILDROOT" --usermode --no-interactive \
		--repository "$REPO/$(basename "$(dirname "$r")")" \
		add --virtual ".makedepends-$name" $deps
fi
bin=$(sed -n 's/^ROOT=//p' "$LAYOUT")/$(sed -n 's/^BINDIR=//p' "$LAYOUT")
mkdir -p "$bin"
for t in sh env bash perl python3 awk; do
	m=$(command -v "$t") && ln -sfn "$m" "$bin/$t"
done
abuild -d
# the loud check: a package that names a folder of the build machine fails
sh "$here/leaks.sh" "$r"
