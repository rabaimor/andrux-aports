#!/bin/sh
# check.sh APK ROOT WAY WORK: what an apk does whose system root is not /,
# as root in a user namespace of the build machine (unshare -r), with small
# packages whose scripts write down what they are given. Run once for each
# apk to compare; it prints one line a finding.
#
#   APK    the program, built for this machine
#   ROOT   the scratch root: made here, and removed by the caller
#   WAY    built, when ROOT is compiled into APK (main/apk-tools' patch,
#          with LIBDIR usr/lib); or config, when a config file names it, as
#          apk-tools r2 shipped it
#   WORK   a folder for the packages, their repository and the logs
set -eu
APK=$1 ROOT=$2 WAY=$3 W=$4
GIVEN=$APK
mkdir -p "$ROOT" "$W/log" "$W/r1" "$W/r2"
LOG=$W/log; export LOG
say() { printf '%-34s %s\n' "$1" "$2"; }
yes_no() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }

# sync(2) written down in place of a flush of every disk of this machine
printf '%s\n' '#include <fcntl.h>' '#include <stdlib.h>' '#include <unistd.h>' \
	'void sync(void) { char *f = getenv("SYNC_LOG"); int fd = f ? open(f, O_WRONLY|O_CREAT|O_APPEND, 0644) : -1; if (fd >= 0) { if (write(fd, "sync\n", 5)) {} close(fd); } }' > "$W/sync.c"
cc -shared -fPIC -o "$W/sync.so" "$W/sync.c"
SYNC_LOG=$LOG/sync; export SYNC_LOG
if [ "$WAY" = config ]; then
	printf 'root %s\nforce-no-chroot\n' "$ROOT" > "$W/config"
	APK_CONFIG=$W/config; export APK_CONFIG
fi
a() { LD_PRELOAD=$W/sync.so "$APK" --allow-untrusted --no-interactive "$@"; }
mk() { # mk VERSION REPO NAME [mkpkg's options]: one package from $W/f
	v=$1 r=$2 n=$3; shift 3
	env -u APK_CONFIG "$APK" mkpkg -I "name:$n" -I "version:$v" -I arch:noarch -F "$W/f" -o "$r/$n-$v.apk" "$@"
	rm -rf "$W/f"; mkdir -p "$W/f"
}
script() { # script NAME: writes down how it was started
	printf '%s\n' '#!/bin/sh' "{ echo \"PATH \$PATH\"; echo \"PWD \$(pwd)\"; for d; do [ -d \"\$d\" ] && echo \"dir \$d\" || echo \"MISSING \$d\"; done; } > $LOG/$1" > "$W/$1"
}
rm -rf "$W/f"; mkdir -p "$W/f"
for v in 1.0 2.0; do
	r=$W/r${v%.0}
	mkdir -p "$W/f/etc" "$W/f/usr/bin" "$W/f/usr/lib" "$W/f/var/log"; ln -s usr/lib "$W/f/lib"
	mk $v "$r" layout
	mkdir -p "$W/f/usr/bin" "$W/f/usr/lib/apk/db" "$W/f/etc/apk"; cp "$APK" "$W/f/usr/bin/apk"
	mk $v "$r" apk-tools -I depends:layout
	script post; script trig
	mkdir -p "$W/f/usr/bin" "$W/f/etc"; echo "box $v" > "$W/f/usr/bin/box"; echo "conf $v" > "$W/f/etc/box.conf"
	mk $v "$r" box -I depends:layout -s "post-install:$W/post" -s "trigger:$W/trig" -t '/usr/share/man/*'
	mkdir -p "$W/f/usr/share/man/man1"; echo "page $v" > "$W/f/usr/share/man/man1/box.1"
	mk $v "$r" box-doc -I depends:box
	(cd "$r" && env -u APK_CONFIG "$APK" mkndx --allow-untrusted -o "$r/index.adb" ./*.apk > /dev/null)
done

a --initdb -X "$W/r1/index.adb" add layout apk-tools box box-doc > "$LOG/add" 2>&1 || { say "1 the base put in" "FAILED"; cat "$LOG/add"; exit 1; }
say "1 the base put in" "$(tail -1 "$LOG/add")"
# from here on the installed one, as a system runs it
APK=$ROOT/usr/bin/apk
say "2 its database" "$(cd "$ROOT" && find . -name installed -not -path './proc/*') ; lib is $(readlink "$ROOT/lib" || echo 'a folder')"
say "3 a script's PATH" "$(sed -n 's/^PATH //p' "$LOG/post")"
say "4 a trigger's folders" "$(sed -n '/^dir\|^MISSING/p' "$LOG/trig" | tr '\n' ';')"
ln -s "$ROOT/usr/bin/box" "$ROOT/usr/bin/ls"
say "5 who owns, by the full path" "$(a info -W "$ROOT/usr/bin/box" 2>&1 | tail -1)"
say "  under the root" "$(a info -W /usr/bin/box 2>&1 | tail -1)"
say "  through a link" "$(a info -W "$ROOT/usr/bin/ls" 2>&1 | tail -1)"
echo changed >> "$ROOT/etc/box.conf"
say "6 audit" "$(a audit 2>&1 | tr '\n' ';')"
say "  of a full path" "$(a audit "$ROOT/etc" 2>&1 | tr '\n' ';')"
say "  --full, apk's own files listed" "$(a audit --full 2>&1 | grep -c 'usr/lib/apk' || true)"
if [ "$WAY" = config ]; then own="APK_CONFIG=$W/own"; else own=; fi
echo no-progress > "$W/own"; cp "$W/own" "$ROOT/etc/apk/config"
say "7 with the owner's own config" "$(env $own "$APK" info 2>&1 | sort | tr '\n' ' ' | cut -c1-90)"
rm "$ROOT/etc/apk/config"; touch "$ROOT/etc/apk/interactive"
python3 -I - "$APK" "$W/r1/index.adb" > "$LOG/pty" 2>&1 <<'EOS' || true
import os, pty, sys
def read(fd):
    d = os.read(fd, 1024)
    if b'[Y/n]' in d: os.write(fd, b'n\n')
    return d
pty.spawn([sys.argv[1], '--allow-untrusted', '-X', sys.argv[2], '--no-scripts', 'del', 'box-doc'], read)
EOS
say "8 etc/apk/interactive asks first" "$(yes_no grep -q 'Y/n' "$LOG/pty")"
rm "$ROOT/etc/apk/interactive"
a -X "$W/r1/index.adb" add box-doc > /dev/null 2>&1; : > "$SYNC_LOG"
a -X "$W/r2/index.adb" upgrade > "$LOG/upgrade" 2>&1 || { say "9 upgrade" FAILED; cat "$LOG/upgrade"; }
say "9 apk upgrades itself first" "$(yes_no grep -q '^Preupgrading' "$LOG/upgrade"); then $(a info -v 2>/dev/null | sort | tr '\n' ' ')"
say "  the disks synced" "$(wc -l < "$SYNC_LOG") times"
a del $(cat "$ROOT/etc/apk/world") > "$LOG/del" 2>&1 && rc=0 || rc=$?
say "10 everything taken out" "exit $rc; $(grep -iE 'error|inconsistent' "$LOG/del" | head -2 | tr '\n' ';')"
APK=$GIVEN
say "  still installed, by its database" "$(a info 2>&1 | tr '\n' ' ')"
say "  left in the root" "$(cd "$ROOT" && find . -mindepth 1 -not -type d | sort | tr '\n' ' ')"
