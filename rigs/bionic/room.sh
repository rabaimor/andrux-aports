#!/bin/sh
# room.sh LEVEL TREE COMMAND...: COMMAND run in a room that is plain Android
# at the API level LEVEL (images.sh's folder of it), with the folder TREE at
# the system's root, the layout's ROOT: arm64 programs on any Linux machine,
# started by its kernel through qemu, so a script, a program it starts and a
# program that starts another run as on a phone, on that Android's own
# loader and C library. No root and no phone: a user namespace of its own,
# with every id of /etc/subuid's range, so files get their real owners.
#
# What it is not: a phone's kernel, SELinux, or a running Android, so no
# property is set, no service answers and netd is absent, as with Android
# stopped. The caller's network is there.
#
# From the environment: IMAGES, images.sh's folder; QEMU, a static
# qemu-aarch64; LAYOUT, the layout file; BINDS, more folders to show, each
# HERE:THERE; ROOM_ENV, more NAME=VALUE for COMMAND, which starts with PATH
# and Android's own two variables alone.
set -eu
case ${ROOM:-} in
'')
	[ $# -ge 3 ] || { echo "usage: IMAGES= QEMU= LAYOUT= room.sh LEVEL TREE COMMAND..." >&2; exit 2; }
	[ -e "${IMAGES:?}/$1/done" ] || { echo "$IMAGES/$1: run images.sh first" >&2; exit 2; }
	[ -d "$2" ] && [ -x "${QEMU:?}" ] && [ -r "${LAYOUT:?}" ]
	exec env ROOM=in unshare --user --map-root-user --map-auto --mount --pid --fork --ipc --kill-child sh "$0" "$@" ;;
esac
level=$1 tree=$2; shift 2
root=$(sed -n 's/^ROOT=//p' "$LAYOUT") bin=$(sed -n 's/^BINDIR=//p' "$LAYOUT")
I=$IMAGES/$level R=/mnt
mount -t tmpfs -o mode=755 android $R
mkdir -p $R/system $R/apex $R/linkerconfig $R/dev $R/proc $R/sys $R/data/local/tmp "$R$root"
mount --rbind "$I/system" $R/system
[ ! -d "$I/apex" ] || for a in "$I"/apex/*; do
	mkdir "$R/apex/${a##*/}" && mount --bind "$a" "$R/apex/${a##*/}"
done
# Android's root: etc a link into system, bin one since 9; since 10 the
# loader reads its configuration from linkerconfig, which names Android's own
# folders and none of ours
ln -s /system/etc $R/etc
[ "$level" -lt 28 ] || ln -s /system/bin $R/bin
[ "$level" -lt 29 ] || printf 'dir.system = /system/bin/\n[system]\nadditional.namespaces =\nnamespace.default.search.paths = /system/${LIB}\n' > $R/linkerconfig/ld.config.txt
mount --bind "$tree" "$R$root"
for b in ${BINDS:-}; do mkdir -p "$R${b#*:}" && mount --bind "${b%%:*}" "$R${b#*:}"; done
mount -t proc proc $R/proc
mount -t tmpfs -o mode=755 dev $R/dev
for d in null zero full random urandom tty; do : > $R/dev/$d && mount --bind /dev/$d $R/dev/$d; done
mkdir $R/dev/pts $R/dev/shm
mount -t devpts -o newinstance,ptmxmode=666 devpts $R/dev/pts
ln -s pts/ptmx $R/dev/ptmx
ln -s /proc/self/fd $R/dev/fd
mount -t tmpfs -o mode=1777 shm $R/dev/shm
# this namespace's own table of foreign programs; F: qemu is opened now, so
# the room need not hold it
mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
printf '%s' ':arm64:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:'"$QEMU"':F' \
	> /proc/sys/fs/binfmt_misc/register
cd /
exec env -i PATH="$root/$bin:/system/bin" ANDROID_ROOT=/system ANDROID_DATA=/data ${ROOM_ENV:-} "$(command -v chroot)" $R "$@"
