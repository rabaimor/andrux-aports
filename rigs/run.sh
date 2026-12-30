# run.sh: busybox's login tools as the APKBUILD of 12-16 builds them, with a
# scratch layout (ROOT=/data/local/tmp/bbu), on a phone as root (KernelSU).
# su as sud would start it: ptstart, full root, then the caller's ids.
# Everything under /data/local/tmp; all of it removed at the end.
PATH=/system/bin
R=/data/local/tmp/bbu; E=$R/etc; X=/data/local/tmp/bbu-x
B=$R/usr/bin/busybox
mkdir -p $E $R/usr/bin $R/home $R/root || exit 1
cp $X/busybox $B && chmod 755 $B $X/ptstart $X/ptyrun || exit 1
ln -s busybox $R/usr/bin/sh
printf '%s\n' "root:x:0:0:root:$R/root:$R/usr/bin/sh" "bin:x:1:1:bin:$R/home/bin:" > $E/passwd
printf '%s\n' 'root:x:0:' 'bin:x:1:' > $E/group
printf '%s\n' 'root:*:20000:0:99999:7:::' 'bin:!:20000:0:99999:7:::' > $E/shadow
chmod 644 $E/passwd $E/group; chmod 600 $E/shadow
sh_() { sed 's/\$y\$[^:]*/<$y$ hash>/; s/\$1\$[^:]*/<$1$ hash>/' $E/shadow | grep -E "^($1):"; }
asu() { c=$1; shift; env -i PATH=/system/bin $X/ptstart $c $c "$@"; }
echo "== A. applets"; for a in su passwd login adduser addgroup deluser delgroup chpasswd cryptpw mkpasswd; do printf '%s:%s ' $a $($B --list | grep -qx $a && echo y || echo n); done; echo
echo "== B. cryptpw, the default"; echo Pw-one-11 | $B cryptpw | cut -c1-7
echo "== C. passwd bin as root, the default"; printf 'Pw-two-22\nPw-two-22\n' | $B passwd bin 2>&1; echo "rc=$?"; sh_ bin
echo "== D. su bin as caller 2000, the right password; bin's shell field empty"
echo Pw-two-22 | asu 2000 $B su bin -c 'echo "shell: $0"; /system/bin/id' 2>&1; echo "rc=$?"
echo "== E. the same, a wrong password"; echo Wrong-33 | asu 2000 $B su bin -c '/system/bin/id' 2>&1; echo "rc=$?"
echo "== F. su -l bin as 2000: PATH and HOME"; echo Pw-two-22 | asu 2000 $B su -l bin -c 'echo "PATH=$PATH"; echo "HOME=$HOME SHELL=$SHELL USER=$USER"' 2>&1; echo "rc=$?"
echo "== G. su -s /system/bin/sh bin as 2000: no etc/shells, then one listing the tree's sh"
echo Pw-two-22 | asu 2000 $B su -s /system/bin/sh bin -c 'echo "ran: $0"' 2>&1; echo "rc=$?"
echo "$R/usr/bin/sh" > $E/shells
echo Pw-two-22 | asu 2000 $B su -s /system/bin/sh bin -c 'echo "ran: $0"' 2>&1; echo "rc=$?"
echo "== H. chpasswd bin, the default"; echo 'bin:Pw-thr-33' | $B chpasswd 2>&1; echo "rc=$?"; sh_ bin
echo "== I. a bare !, then passwd -u: an empty field; su bin as 2000, no tty, no securetty file"
sed -i 's/^bin:[^:]*:/bin:!:/' $E/shadow; $B passwd -u bin 2>&1; echo "rc=$?"; sh_ bin
echo | asu 2000 $B su bin -c 'echo "in as: $(/system/bin/id -un)"' 2>&1; echo "rc=$?"
echo "   with a securetty file holding only console:"; echo console > $E/securetty
echo | asu 2000 $B su bin -c 'echo "in as: $(/system/bin/id -un)"' 2>&1; echo "rc=$?"; rm $E/securetty
echo "== J. su root as 2000, root's *"; echo '*' | asu 2000 $B su root -c '/system/bin/id' 2>&1; echo "rc=$?"
echo "== K. addgroup -S, adduser -S -G: ids, home, shell"
$B addgroup -S tgrp 2>&1; echo "rc=$?"; $B adduser -S -D -H -G tgrp tsys 2>&1; echo "rc=$?"
grep -E '^(tsys|tgrp):' $E/passwd $E/group; sh_ tsys
echo "   adduser -S without -G:"; $B adduser -S -D -H tsys2 2>&1; echo "rc=$?"
echo "== L. a plain adduser, no -S, no -u: the id it takes"; $B adduser -D -H bob 2>&1; echo "rc=$?"; grep -E '^bob:' $E/passwd $E/group
echo "== M. deluser and delgroup"; $B deluser tsys 2>&1; echo "rc=$?"; $B delgroup tgrp 2>&1; echo "rc=$?"; $B deluser bob 2>&1; echo "rc=$?"
grep -cE '^(tsys|tgrp|bob):' $E/passwd $E/group $E/shadow
echo "== N. an untaken user, by the library"; $B id u0_a274 2>&1
echo "== O. login bin on a terminal of its own, as root: a wrong password, then the right one (10 s, then cut)"
echo 'bin:Pw-two-22' | $B chpasswd 2>&1
PTY_LINES='Wrong-44' $X/ptyrun $B login bin 2>&1 | head -5
PTY_LINES='Pw-two-22' $X/ptyrun $B login bin 2>&1 | head -8
echo "== shadow at the end"; sed 's/\$y\$[^:]*/<$y$ hash>/' $E/shadow
cd / && rm -r $R $X && echo "removed: $([ -e $R ] || [ -e $X ] && echo NOT || echo all)"
