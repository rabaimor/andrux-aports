#!/bin/sh
# build-openssh.sh LAYOUT CLANG HOST STAGE OUT: OpenSSH 10.6p2, static against
# bionic with andrux's compat library, for one target: CLANG the NDK's clang
# prefix (aarch64-linux-android37, armv7a-linux-androideabi37), HOST the
# configure host, STAGE OpenSSL's, OUT where the stripped programs and the
# configs go. Every path it compiles in comes from the layout file.
# From the environment: NDK, SRC (the checked tarballs), WORK (scratch),
# COMPAT_LIB (libbionic-compat's out folder and its wrap.flags beside it), PATCHES.
#
# Configure options are Arch's, less what Android lacks (PAM, Kerberos,
# libedit, lastlog and utmp). The host is given as Linux, so OpenSSH's Linux
# setup applies, its seccomp sandbox among it; its Android case skips that.
# Answers for bionic, no source changed: its unistd.h uses __sentinel__(1),
# which OpenSSH's defines.h would empty on any system but OpenBSD; its static
# libc.a holds recallocarray as an internal symbol no header declares; the
# rest are Termux's own answers, from its openssh recipe's build.sh; on
# 32-bit, bionic's pwd.h makes pw_gecos another name for pw_passwd, which
# pwcopy and pwfree would free twice; explicit_bzero by bionic's
# memset_explicit, C23's, under NetBSD's name explicit_memset, the same
# signature; res.h, the one part of glibc's resolver state the
# getrrsetbyname fallback reads. One patch, offered upstream: the seccomp
# filter allows prctl(PR_SET_VMA), which bionic's allocator calls.
set -u
[ $# = 5 ] && [ -r "$1" ] && [ -n "${NDK:-}" ] && [ -n "${SRC:-}" ] && [ -n "${WORK:-}" ] && [ -n "${COMPAT_LIB:-}" ] && [ -n "${PATCHES:-}" ] || { echo "usage: NDK= SRC= WORK= COMPAT_LIB= PATCHES= build-openssh.sh <layout> <clang> <host> <stage> <out>" >&2; exit 1; }
. "$1"
here=$(cd "$(dirname "$0")" && pwd)
T=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
PATH=$T:$NDK/prebuilt/linux-x86_64/bin:$PATH
case $2 in
aarch64*) pa=aarch64-linux-android29; gecos= ;;
x86_64*) pa=x86_64-linux-android29; gecos= ;;
*) pa=armv7a-linux-androideabi29; gecos=ac_cv_member_struct_passwd_pw_gecos=no ;;
esac
E=$ROOT/$SYSCONFDIR
w=$WORK/openssh-$2
rm -rf "$w" && mkdir -p "$w" && cd "$w" || exit 1
tar xzf "$SRC/openssh-10.6p2.tar.gz" --strip-components=1 || exit 1
for p in "$PATCHES"/*.patch; do git apply -p1 "$p" || exit 1; done
# The configs: upstream's, with two of Alpine's patches among the patches
# above (internal-sftp, the drop-in folders included first); Alpine's third,
# forwarding off, left out: tunnels on, his call 9 of 12-16;
# the install step rewrites /etc/ssh to the compiled-in folder
./configure --host="$3" CC="$T/$2-clang" AR="$T/llvm-ar" RANLIB="$T/llvm-ranlib" STRIP="$T/llvm-strip" \
	$gecos CPPFLAGS="-DHAVE_ATTRIBUTE__SENTINEL__=1 -DHAVE_EXPLICIT_MEMSET=1 -Dexplicit_memset=memset_explicit -include $here/compat/res.h" \
	ac_cv_func_recallocarray=no ac_cv_member_struct___res_state_retrans=yes \
	ac_cv_func_bzero=yes ac_cv_func_endgrent=yes ac_cv_func_fmt_scaled=no ac_cv_func_readpassphrase=no \
	ac_cv_func_strnvis=no ac_cv_lib_crypt_crypt=no ac_cv_header_sys_un_h=yes \
	LDFLAGS="-static $(cat "$COMPAT_LIB/../wrap.flags")" LIBS="$COMPAT_LIB/$pa/libbionic-compat.a" \
	--prefix="$ROOT/$PREFIX" --bindir="$ROOT/$BINDIR" --sbindir="$ROOT/$SBINDIR" --libexecdir="$ROOT/$LIBEXECDIR/ssh" \
	--datadir="$ROOT/$DATADIR" --sysconfdir="$E/ssh" --with-pid-dir="$ROOT/$RUNSTATEDIR" \
	--with-privsep-path="$ROOT/$DATADIR/empty.sshd" --with-privsep-user=sshd \
	--with-default-path="$ROOT/$LOCALDIR/bin:$ROOT/$BINDIR:/system/bin" \
	--with-superuser-path="$ROOT/$LOCALDIR/sbin:$ROOT/$LOCALDIR/bin:$ROOT/$SBINDIR:$ROOT/$BINDIR:/system/bin" \
	--with-maildir="$ROOT/$LOCALSTATEDIR/spool/mail" --with-ssl-dir="$4" --without-zlib-version-check \
	--disable-strip --disable-lastlog --disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx \
	--disable-pututline --disable-pututxline --disable-etc-default-login \
	> configure.out 2>&1 || { tail -30 config.log; exit 1; }
grep -q 'sandbox style: seccomp_filter' configure.out || { echo "no seccomp sandbox" >&2; exit 1; }
nice -n 19 make -j4 > make.log 2>&1 || { grep -E 'error:|undefined (reference|symbol)' make.log | head -30; exit 1; }
rm -rf "$5" && mkdir -p "$5" || exit 1
for b in sshd ssh ssh-keygen ssh-keyscan ssh-agent ssh-add scp sftp sshd-session sshd-auth sftp-server; do
	"$T/llvm-strip" -o "$5/$b" "$b" || exit 1
done
cp sshd_config.out "$5/sshd_config" && cp ssh_config.out "$5/ssh_config" && cp moduli "$5/moduli" || exit 1
echo "openssh $2: $(ls "$5" | wc -l) files in $5"
