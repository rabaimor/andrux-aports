# apk-run.sh: the scratch busybox packages (layout root /data/local/tmp/bbu)
# installed by static apk v3 with --root and --force-no-chroot, as root on
# the a53; then the links, the scripts' and the trigger's work; removed after
PATH=/system/bin
X=/data/local/tmp/bbu-apk; R=/data/local/tmp/bbu
chmod 755 $X/apk; mkdir -p $R || exit 1
A="$X/apk --root $R --force-no-chroot --allow-untrusted --no-cache --repository $X/repo/andrux"
echo "== initdb"; $A add --initdb 2>&1 | tail -2
echo "== add busybox"; $A add busybox 2>&1; echo "rc=$?"
echo "   links in usr/bin: $(ls $R/usr/bin | wc -l), sh: $(ls -l $R/usr/bin/sh 2>&1 | sed 's/.* -> /-> /')"
ls -l $R/usr/bin/su $R/usr/bin/passwd $R/usr/bin/login $R/usr/bin/adduser 2>&1 | sed 's/^.* \([^ ]* -> \)/\1/'
echo "   securetty: $(wc -l < $R/etc/securetty) lines"
echo "== rm su, then add busybox-binsh (a change in usr/bin: the trigger)"; rm $R/usr/bin/su
$A add busybox-binsh 2>&1; echo "rc=$?"
echo "   su back: $(ls -l $R/usr/bin/su 2>&1 | sed 's/.* -> /-> /')"; echo "   sh now: $(ls -l $R/usr/bin/sh | sed 's/.* -> /-> /')"
echo "   who owns usr/bin/sh: $($A info --who-owns $R/usr/bin/sh 2>&1 | tail -1)"
echo "== the installed world"; $A info 2>&1 | sort | tr '\n' ' '; echo
echo "== an applet by its link"; $R/usr/bin/sh -c 'echo "sh runs: $0"; '$R'/usr/bin/id -u'
echo "== del busybox-binsh, then busybox"; $A del busybox-binsh 2>&1 | tail -2; echo "   sh: $(ls -l $R/usr/bin/sh 2>&1 | sed 's/.* -> /-> /')"
$A del busybox 2>&1 | tail -2; echo "   left in usr/bin: $(ls $R/usr/bin 2>/dev/null | wc -l)"
cd / && rm -rf $R $X && echo "removed: $([ -e $R ] || [ -e $X ] && echo NOT || echo all)"
