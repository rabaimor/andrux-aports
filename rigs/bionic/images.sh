#!/bin/sh
# images.sh WORK [LEVEL...]: the /system of plain Android at each API level,
# unpacked into WORK/<level>/ for room.sh, from Google's own emulator images
# for aarch64: its loader, its C library and its programs, against which our
# packages are run with no phone. Fetched once, each checked by the sum of
# Google's own list (sys-img2-3.xml). 24 is the oldest Android andrux runs
# on; from 29 on the loader and the libc lie in an apex, taken out too.
# From PATH: curl, bsdtar, debugfs, sfdisk, python3. No root.
set -eu
[ $# -ge 1 ] || { echo "usage: images.sh WORK [LEVEL...]" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"; W=$(cd "$1" && pwd); shift
sums="24 arm64-v8a-24_r09.zip e88ebdf4533e
26 arm64-v8a-26_r02.zip 12353141d08d
28 arm64-v8a-28_r02.zip e209114dd0df
34 arm64-v8a-34_r04.zip d9f201113191"

# out IMAGE FOLDER DEST: a folder of an ext4 image, read with no mount
out() { mkdir -p "$3" && debugfs -R "rdump $2 $3" "$1" > /dev/null 2>&1; }

for level in ${*:-24 26 28 34}; do
	set -- $(echo "$sums" | sed -n "s/^$level //p")
	[ $# = 2 ] || { echo "$level: no image known" >&2; exit 2; }
	D=$W/$level
	[ ! -e "$D/done" ] || { echo "$level: there"; continue; }
	[ -f "$W/$1" ] || { curl -fsSL -o "$W/$1.part" "https://dl.google.com/android/repository/sys-img/android/$1" && mv "$W/$1.part" "$W/$1"; }
	[ "$(sha1sum "$W/$1" | cut -c1-12)" = "$2" ] || { echo "$1: not Google's sum" >&2; exit 1; }
	rm -rf "$D"; mkdir -p "$D/t"
	bsdtar -xf "$W/$1" -C "$D/t" --strip-components=1 '*/system.img'
	img=$D/t/system.img
	# one file system up to 24; a partition table around it from 26; and
	# from 29 a logical partition inside super
	if sfdisk -J "$img" 2> /dev/null | grep -q '"super"'; then
		python3 -I "$here/lp.py" "$img" system "$D/t/logical.img"
		img=$D/t/logical.img
	elif sfdisk -J "$img" 2> /dev/null | grep -q '"start"'; then
		first=$(sfdisk -J "$img" | python3 -I -c 'import json, sys; print(max(json.load(sys.stdin)["partitiontable"]["partitions"], key=lambda p: p["size"])["start"])')
		img="$img?offset=$((first * 512))"
	fi
	# from 28 on the image is the whole root, /system a folder in it
	top=; ! debugfs -R 'stat /system/bin' "$img" 2> /dev/null | grep -q 'Type: directory' || top=/system
	for d in bin lib64 etc usr; do out "$img" "$top/$d" "$D/system"; done
	for a in com.android.runtime com.android.i18n; do
		out "$img" "$top/apex/$a.apex" "$D/t" || true
		debugfs -R "dump $top/apex/$a.apex $D/t/$a.apex" "$img" > /dev/null 2>&1 || true
		[ -s "$D/t/$a.apex" ] || { rm -f "$D/t/$a.apex"; continue; }
		mkdir -p "$D/apex/$a"
		bsdtar -xf "$D/t/$a.apex" -C "$D/t" apex_payload.img
		out "$D/t/apex_payload.img" / "$D/apex/$a"
		rm "$D/t/apex_payload.img"
	done
	chmod -R u+rwX "$D/system"; [ ! -d "$D/apex" ] || chmod -R u+rwX "$D/apex"
	rm -rf "$D/t"
	[ -e "$D/system/bin/linker64" ] || [ -L "$D/system/bin/linker64" ] || { echo "$level: no loader found" >&2; exit 1; }
	: > "$D/done"
	echo "$level: $(du -sh "$D" | cut -f1)"
done
