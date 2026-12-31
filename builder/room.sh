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
#   - with ROOM_ANDROID, what the recipe builds also runs, as on an Alpine that
#     builds: that folder's Android (rigs/bionic/images.sh's, one level) lies
#     at its own paths, and the kernel starts an arm64 program through
#     ROOM_QEMU, a static qemu-aarch64, in this room alone;
# and then goes back to its caller's own id, since abuild refuses root.
# From the environment, env-ARCH.sh sourced: ABUILD_USERDIR; LAYOUT;
# REPODEST, where the packages go; ROOM_SIZE, the memory a room may take (3g).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
case ${ROOM:-} in
'')
	ROOM=make ROOM_UID=$(id -u) ROOM_GID=$(id -g) ROOM_NAME=$(id -un) exec unshare -rmu sh "$here/room.sh" "$1" ;;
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
	# what meson and cmake build runs here as it is, so they may run it
	# (ROOM_ANDROID); cmake asks for a program to start it by, env
	[ -z "${ROOM_ANDROID:-}" ] || [ -z "${MESON_CROSS:-}" ] ||
		sed -i '/^\[properties\]/a needs_exe_wrapper = false' "/mnt/mnt/.cross/${MESON_CROSS##*/}"
	[ -z "${ROOM_ANDROID:-}" ] || [ -z "${CMAKE_TOOLCHAIN_FILE:-}" ] ||
		echo 'set(CMAKE_CROSSCOMPILING_EMULATOR /usr/bin/env)' >> "/mnt/mnt/.cross/${CMAKE_TOOLCHAIN_FILE##*/}"
	mount -t tmpfs -o "size=${ROOM_SIZE:-3g},mode=755" sysroot /mnt/mnt/.sysroot
	mkdir /mnt/mnt/.sysroot/upper /mnt/mnt/.sysroot/work
	mount -t overlay sysroot -o "lowerdir=$CBUILDROOT,upperdir=/mnt/mnt/.sysroot/upper,workdir=/mnt/mnt/.sysroot/work" "/mnt$CBUILDROOT"
	mkdir -p "/mnt$root"
	mount --bind "/mnt$CBUILDROOT" "/mnt$root"
	# the accounts the recipe's files belong to (pkgusers, pkggroups) stand in
	# the room's own passwd and group, where abuild would make them on an
	# Alpine; a package holds their names, the numbers here end with the room
	# the one who builds is "builder", on a machine of that name, its home the
	# system's /root: a program that keeps who built it, or where, keeps these
	# all of it in a copy of etc: a file of the machine's replaced while a room
	# runs, as ldconfig replaces its cache at every install, takes a mount on it
	# away in every room; and the kernel refuses an overlay over a folder with
	# a mount inside it. What only root reads there is left out
	hostname builder
	mkdir -p /mnt/.accounts
	mount -t tmpfs -o size=64m,mode=755 etc /mnt/etc
	cp -rPx --preserve=mode,timestamps /etc/. /mnt/etc/ 2> /dev/null || :
	cp /etc/group /mnt/.accounts/
	sed "s%^[^:]*:\([^:]*\):$ROOM_UID:.*%builder:\1:$ROOM_UID:$ROOM_GID::$root/root:/bin/sh%" /etc/passwd > /mnt/.accounts/passwd
	(cd "$1" && startdir=$1 CTARGET_ARCH=$CARCH sh -c '. ./APKBUILD > /dev/null
		printf "%s\n" ${pkggroups:-} ${pkgusers:-} | sort -u; echo "users" ${pkgusers:-}') | {
		n=60000
		while read -r a users; do
			[ "$a" != users ] || { for u in $users; do
				grep -q "^$u:" /mnt/.accounts/passwd ||
					echo "$u:x:$((n += 1)):$(sed -n "s/^$u:[^:]*:\([0-9]*\):.*/\1/p" /mnt/.accounts/group)::/dev/null:/sbin/nologin" >> /mnt/.accounts/passwd
			done; continue; }
			[ -z "$a" ] || grep -q "^$a:" /mnt/.accounts/group || echo "$a:x:$((n += 1)):" >> /mnt/.accounts/group
		done
	}
	for f in passwd group; do rm -f "/mnt/etc/$f"; cp "/mnt/.accounts/$f" "/mnt/etc/$f"; done
	# the build machine's libraries in folders of their own, told to its loader
	# by the cache it reads anyway: LD_LIBRARY_PATH would send the phone's
	# programs, which run here too, to those of the same name
	if [ -n "${LD_LIBRARY_PATH:-}" ]; then
		{ echo "$LD_LIBRARY_PATH" | tr : '\n'; echo "include /etc/ld.so.conf"; } > /mnt/.accounts/ld.so.conf
		ldconfig -X -f /mnt/.accounts/ld.so.conf -C /mnt/.accounts/ld.so.cache
		rm -f /mnt/etc/ld.so.cache
		cp /mnt/.accounts/ld.so.cache /mnt/etc/ld.so.cache
	fi
	if [ -n "${ROOM_ANDROID:-}" ]; then
		mkdir -p /mnt/system /mnt/apex /mnt/linkerconfig
		mount --rbind "$ROOM_ANDROID/system" /mnt/system
		for a in "$ROOM_ANDROID"/apex/*; do
			[ ! -d "$a" ] || { mkdir "/mnt/apex/${a##*/}" && mount --bind "$a" "/mnt/apex/${a##*/}"; }
		done
		# this namespace's own table of foreign programs, mounted where the
		# room keeps it: it ends with its last mount
		mount -t binfmt_misc binfmt_misc /mnt/proc/sys/fs/binfmt_misc
		printf '%s' ':arm64:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:'"${ROOM_QEMU:?}"':F' \
			> /mnt/proc/sys/fs/binfmt_misc/register
	fi
	cd /mnt
	pivot_root . .machine
	umount -l /.machine
	cd "$here"
	ROOM=build exec unshare --user --map-user="$ROOM_UID" --map-group="$ROOM_GID" sh "$here/room.sh" "$1" ;;
esac

# inside, as the caller
unset LD_LIBRARY_PATH
. "$ABUILD_USERDIR/abuild.conf"
r=$1 name=$(basename "$1")
export srcdir=/mnt/$name/src pkgbasedir=/mnt/$name/pkg tmpdir=/mnt/$name/tmp REPODEST CARCH
# go's own folders: what it builds ends with the room, what it fetches, each
# by the sum its go.sum gives, is kept with the sources
export GOPATH=/mnt/$name/go GOCACHE=/mnt/$name/go-cache GOMODCACHE=$SRCDEST/go-mod
# the room knows one id, the caller's, so the kernel refuses a chown to any
# other with EINVAL, which fakeroot takes for a failure: fakeroot only
# records them, as abuild's own rootbld has it
export FAKEROOTDONTTRYCHOWN=1
# and its library is the build machine's: a program of the phone's that
# package() starts (tzdata's zic) is started without it
export QEMU_UNSET_ENV=LD_PRELOAD
HOME=$(sed -n 's/^ROOT=//p' "$LAYOUT")/root
export HOME USER=builder LOGNAME=builder
mkdir -p "$HOME"
cd "$r"
# what it builds against, read as abuild reads it, from the builder's own
# repository; the build machine's tools, makedepends_build, are the machine's
# and never its own, which Alpine's name where a -dev needs them
deps=$(startdir=$r CARCH=$CARCH CTARGET_ARCH=$CARCH sh -c '
	. ./APKBUILD > /dev/null
	own=" $pkgname "
	for s in $subpackages; do own="$own${s%%:*} "; done
	for d in ${makedepends_host-$makedepends}; do
		case $own in *" ${d%%[<>=~]*} "*) ;; *) echo "$d" ;; esac
	done' | grep -v '^!' | sort -u | tr '\n' ' ')
if [ -n "${deps% }" ]; then
	echo "$name: into the sysroot: $deps"
	# files to build against, no system: what a package's scripts would set up
	# (an account, a shell's line) has no place here, nor the tools they run
	$APK --root "$CBUILDROOT" --usermode --no-interactive --no-scripts \
		--repository "$REPO/$(basename "$(dirname "$r")")" \
		add --virtual ".makedepends-$name" $deps
fi
bin=$(sed -n 's/^ROOT=//p' "$LAYOUT")/$(sed -n 's/^BINDIR=//p' "$LAYOUT")
mkdir -p "$bin"
for t in sh env bash perl python3 awk m4; do
	# but a recipe with perl-dev builds for the system's own perl, which runs
	# here and answers for itself: its compiler, its headers, its folders
	case "$t $deps" in "perl "*perl-dev*)
		# by its plain name too, as a module's Makefile.PL is started
		phone=/mnt/$name.phone
		mkdir -p "$phone" && ln -sfn "$bin/perl" "$phone/perl"
		continue ;;
	esac
	m=$(command -v "$t") && ln -sfn "$m" "$bin/$t"
done
# where a recipe builds against the system's python, the build machine's,
# the one that runs, answers for it: a module's file name, its headers and
# its compiler are the phone's, by CPython's own variables for a cross build
lib=$(sed -n 's/^ROOT=//p' "$LAYOUT")/$(sed -n 's/^LIBDIR=//p' "$LAYOUT")
for f in "$lib"/python3.*/_sysconfigdata_*.py; do
	[ ! -r "$f" ] || export _PYTHON_SYSCONFIGDATA_PATH="${f%/*}" _PYTHON_SYSCONFIGDATA_NAME="$(basename "$f" .py)" _PYTHON_HOST_PLATFORM="linux-${CARCH%v7}" PYTHON_CONFIG="$bin/python3-config"
done
# the system's own g-ir-scanner, a python script, reads the headers here: its
# one part in C is the build machine's, laid beside the phone's, which has
# another file name; it asks ldd for the libraries of a program of the phone's
# (room-bin/ldd). GISCANNER_C is for a recipe that builds a scanner first
GISCANNER_C=$(command -v g-ir-scanner) &&
	GISCANNER_C=$(ls "${GISCANNER_C%/bin/*}"/lib/gobject-introspection/giscanner/_giscanner.*.so 2> /dev/null) &&
	export GISCANNER_C GI_SCANNER_DISABLE_CACHE=1 || :
[ -z "$GISCANNER_C" ] || [ ! -d "$lib/gobject-introspection/giscanner" ] ||
	ln -sfn "$GISCANNER_C" "$lib/gobject-introspection/giscanner/"
export PATH="${phone:+$phone:}$here/room-bin:$PATH"
# ROOM_KEEP leaves a failed build on disk (build.sh); ROOM_STEPS, abuild's own
# steps as "build rootpkg", goes on in it after the recipe is mended
abuild ${ROOM_KEEP:+-K} -d ${ROOM_STEPS:-}
# the loud check: a package that names a folder of the build machine fails
sh "$here/leaks.sh" "$r"
