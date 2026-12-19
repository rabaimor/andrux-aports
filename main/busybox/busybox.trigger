#!/data/sysroot/usr/bin/busybox sh
# Alpine's busybox.trigger: a package removed from the bin folder, busybox's
# applet takes its name back. Kernel modules, the rest of Alpine's, andrux
# has none of.
/data/sysroot/usr/bin/busybox --install -s /data/sysroot/usr/bin || exit 1
# The applets sud starts, through busybox-suid's lib/sud: their names in the
# bin are bionicbox's stand-ins, so a link to busybox there goes
b=/data/sysroot/usr/bin/busybox
for n in su passwd login; do
	n=/data/sysroot/usr/bin/$n
	[ -L "$n" ] && [ "$($b readlink "$n")" = "$b" ] && $b rm -f "$n"
done
exit 0
