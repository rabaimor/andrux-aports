# layout.sh: sourced at the top of each APKBUILD: the layout file named by
# LAYOUT, each of its keys as _KEY; POSIX sh, as abuild's ash runs it
[ -r "${LAYOUT:-}" ] || { echo "LAYOUT: no layout file" >&2; return 1; }
while IFS='=' read -r _k _v; do
	case $_k in [A-Z]*) eval "_$_k=\$_v" ;; esac
done < "$LAYOUT"
unset _k _v
# Packages hold paths relative to the root, as apk installs them with its
# root set to ROOT; what they build has ROOT's full paths compiled in.
# The system's library folder, where abuild looks for sonames to provide
ldpath="/$_LIBDIR"
# and the folder of translations, for its -lang split
langdir=$_DATADIR/locale
# The folders as full paths, ROOT joined: what a package compiles in, and,
# behind $pkgdir, where a DESTDIR install puts it
_prefix=$_ROOT/$_PREFIX _sysconfdir=$_ROOT/$_SYSCONFDIR _localstatedir=$_ROOT/$_LOCALSTATEDIR
_tmpdir=$_ROOT/$_TEMPDIR _libdir=$_ROOT/$_LIBDIR _libexecdir=$_ROOT/$_LIBEXECDIR
_bindir=$_ROOT/$_BINDIR _sbindir=$_ROOT/$_SBINDIR _datadir=$_ROOT/$_DATADIR _rundir=$_ROOT/$_RUNSTATEDIR
_includedir=$_ROOT/$_PREFIX/include _includesubdir=include
# the library folder as meson and openssl want it: under the prefix where it
# lies there, a full path where a layout puts it beside
_libsubdir=${_LIBDIR#"$_PREFIX"/}
[ "$_libsubdir" != "$_LIBDIR" ] || _libsubdir=$_libdir
# Every shared library is named as on Linux, libfoo.so.1: libtool's case for
# Android, which drops the version, taken out of each source as it is
# unpacked, once here for every recipe (linux-sonames.sh).
unpack() {
	default_unpack && sh "$startdir/../linux-sonames.sh" "$srcdir"
}
# _patch PATCH...: each patch beside the APKBUILD applied in the current
# folder by patch -p1, as Termux's builder applies a recipe's patches: its
# @TERMUX_PREFIX@ placeholder made the layout's prefix first, followed by
# /etc, /var or /tmp the layout's own folder for them, as the seed's builder
# fills them, and bin, lib, share and local the layout's too;
# @TERMUX_PREFIX_CLASSICAL@ the prefix, @ANDRUX_RUN_DIR@ run.
_patch() {
	local p d s=
	for d in etc:"$_sysconfdir" var:"$_localstatedir" tmp:"$_tmpdir" bin:"$_bindir" lib:"$_libdir" \
		share:"$_datadir" local:"$_ROOT/$_LOCALDIR"; do
		s="$s;s%@TERMUX_PREFIX@/${d%%:*}\$%${d#*:}%;s%@TERMUX_PREFIX@/${d%%:*}\([^A-Za-z0-9_]\)%${d#*:}\1%g"
	done
	for p; do
		echo "Applying $p, the layout's paths filled in"
		sed -e "${s#;}" -e "s%@TERMUX_PREFIX@%$_prefix%g" -e "s%@TERMUX_PREFIX_CLASSICAL@%$_prefix%g" \
			-e "s%@ANDRUX_RUN_DIR@%$_rundir%g" "$startdir/$p" | patch -p1 || return 1
	done
}
# _keep NAME...: at the end of build(), the variables its steps set that
# package()'s read: abuild runs package() in a process of its own, under
# fakeroot, which reads the APKBUILD again; _kept, at the start of
# package(), gives them back.
_keep() {
	local n v
	for n; do
		eval "v=\$$n"
		printf "%s='%s'\n" "$n" "$(printf %s "$v" | sed "s/'/'\\\\''/g")"
	done > "$srcdir/.kept"
}
_kept() {
	. "$srcdir/.kept"
}
# _manpages [DIR]: every man page gzipped and every link to one pointed at
# the .gz, as Termux's builder does for every package: abuild refuses an
# uncompressed man page in any package but -doc, whose split compresses its
# own, and a Termux subpackage can take some first. DIR is $pkgdir unless
# named; called before _reroot.
_manpages() {
	local m="${1:-$pkgdir}$_datadir/man"
	[ -d "$m" ] || return 0
	find "$m" -type f ! -name '*.gz' -exec gzip -9 -n -f {} +
	# in one program: openssl has 5,000 links, each three programs to start in sh
	python3 -I -c 'import os, sys
for d, _, names in os.walk(sys.argv[1]):
    for f in (os.path.join(d, n) for n in names if not n.endswith(".gz")):
        if os.path.islink(f):
            os.symlink(os.readlink(f) + ".gz", f + ".gz")
            os.unlink(f)' "$m"
}
# _shebangs [DIR]: every script's first line naming a program in some bin
# folder made to name it in the tree's bin, as Termux's builder does for
# every package: Android has no /usr/bin or /bin/sh. A line already naming
# the root or Android's /system is kept. DIR is $pkgdir unless named.
_shebangs() {
	local f l
	find "${1:-$pkgdir}" -type f | while read -r f; do
		[ "$(head -c 2 "$f")" = "#!" ] || continue
		l=$(head -n 1 "$f")
		case $l in "#!$_ROOT/"* | "#!/system/"*) continue ;; esac
		case $l in *"/bin/"*) sed -i "1s|^#! *[^ ]*/bin/|#!$_bindir/|" "$f" ;; esac
	done
}
# _paths FILE|DIR...: every string of these sources that begins with a folder
# of a Linux's, as "/etc/hosts", "/usr/bin:/bin" or TMPDIR=/tmp, told the
# layout's; each
# line changed is printed, a file's time kept, so that no rule makes its build
# system again. Called after the patches, which still want the old words; by
# recipe and never on every source, since a list a program only compares
# with, or the tail of a string begun by a macro, would change too.
_paths() {
	local f p s="$srcdir/.paths.sed" o="$srcdir/.paths.old"
	for f; do
		[ -e "$f" ] || { echo "_paths: no $f in this source" >&2; return 1; }
	done
	{
		echo ":a"
		while read -r f p; do
			printf '%s\n' "s%\\([\"':=,]\\)$f\\([^A-Za-z0-9_.-]\\)%\\1$p\\2%g"
		done <<-EOF
			/usr/local $_ROOT/$_LOCALDIR
			/usr/sbin $_sbindir
			/usr/bin $_bindir
			/usr/libexec $_libexecdir
			/usr/lib $_libdir
			/usr/share $_datadir
			/usr/tmp $_tmpdir
			/usr/include $_includedir
			/usr $_prefix
			/etc $_sysconfdir
			/var/run $_rundir
			/var $_localstatedir
			/run $_rundir
			/sbin $_sbindir
			/bin $_bindir
			/lib $_libdir
			/tmp $_tmpdir
		EOF
		echo ta
	} > "$s"
	find "$@" -type f | while read -r f; do
		! sed -f "$s" "$f" | cmp -s - "$f" || continue
		cp -p "$f" "$o" && sed -i -f "$s" "$f" && touch -r "$o" "$f" || return 1
		diff "$o" "$f" | sed -n "s|^> |_paths: ${f##*/}: |p" | cut -c1-200
	done
}
# _own_paths FILE...: a script a package keeps of its own build, libtool's
# above all, told the phone's folders in place of the builder's: the sysroot
# is the root, the toolchain the prefix, and the tools go by their plain
# names, as in the same script built on the system itself
_own_paths() {
	sed -i -e "s|$CBUILDROOT|$_ROOT|g; s|${ABUILD_USERDIR%/*}/toolchain/bin/||g; s|${ABUILD_USERDIR%/*}/toolchain|$_prefix|g" \
		-e "s|${ABUILD_USERDIR%/*}/host/bin/||g; s|$CHOST-clang++|c++|g; s|$CHOST-clang|cc|g; s%\bllvm-\(ar\|ranlib\|nm\|strip\|objdump\|objcopy\|readelf\)\b%\1%g" "$@"
}
# _static_cc LEVEL: the C compiler for a static program that reads calls
# bionic's headers show from API LEVEL on. Its C library is the same archive at
# every level, so the level picks declarations alone, and the start files and
# archives stay those of the one level the system has, API. The sysroot is
# named, since clang's own config is for that level alone; -static is in it for
# the questions a build asks by linking, answered by the archive too.
# BUILD_SYSROOT, abuild's, is where the C library lies when the compiler was
# made for another root than the layout's; the system's own folders come first.
_static_cc() {
	local t=$CARCH-linux-android l r=$_ROOT d=$_libdir own=
	[ -z "${BUILD_SYSROOT:-}" ] || { r=$BUILD_SYSROOT; d=$r/usr/lib; own=" -isystem $_includedir -L$_libdir"; }
	[ "$CARCH" != armv7 ] || { t=armv7a-linux-androideabi; l=$d/arm-linux-androideabi/$API; }
	: "${l:=$d/$t/$API}"
	echo "clang -static --target=$t$1 --sysroot=$r$own -B$l -L$l -Qunused-arguments"
}
# _renamed KEY: whether the layout names this folder otherwise than the default
# one does, beside its prefix. A build system told the prefix alone puts things
# where the default layout has them, so only then is it told more; autoconf's
# is told by config.site (abuild).
_renamed() {
	case $1 in
	BINDIR) [ "$_BINDIR" != "$_PREFIX/bin" ] ;;
	SBINDIR) [ "$_SBINDIR" != "$_PREFIX/bin" ] ;;
	LIBDIR) [ "$_LIBDIR" != "$_PREFIX/lib" ] ;;
	LIBEXECDIR) [ "$_LIBEXECDIR" != "$_PREFIX/lib" ] ;;
	DATADIR) [ "$_DATADIR" != "$_PREFIX/share" ] ;;
	SYSCONFDIR) [ "$_SYSCONFDIR" != etc ] ;;
	LOCALSTATEDIR) [ "$_LOCALSTATEDIR" != var ] ;;
	RUNSTATEDIR) [ "$_RUNSTATEDIR" != run ] ;;
	*) echo "_renamed: no folder $1" >&2; return 1 ;;
	esac
}
# cmake as every recipe calls it: a renamed folder told ahead of the recipe's
# own arguments, of which the last counts, when it is asked to configure
cmake() {
	case ${1:-} in --build | --install | --version | -E | -P) command cmake "$@"; return ;; esac
	_renamed BINDIR && set -- -DCMAKE_INSTALL_BINDIR="$_bindir" "$@"
	_renamed SBINDIR && set -- -DCMAKE_INSTALL_SBINDIR="$_sbindir" "$@"
	_renamed LIBDIR && set -- -DCMAKE_INSTALL_LIBDIR="$_libdir" "$@"
	_renamed LIBEXECDIR && set -- -DCMAKE_INSTALL_LIBEXECDIR="$_libexecdir" "$@"
	_renamed DATADIR && set -- -DCMAKE_INSTALL_DATAROOTDIR="$_datadir" "$@"
	_renamed SYSCONFDIR && set -- -DCMAKE_INSTALL_SYSCONFDIR="$_sysconfdir" "$@"
	_renamed LOCALSTATEDIR && set -- -DCMAKE_INSTALL_LOCALSTATEDIR="$_localstatedir" "$@"
	_renamed RUNSTATEDIR && set -- -DCMAKE_INSTALL_RUNSTATEDIR="$_rundir" "$@"
	# the words of projects older than cmake's own
	_renamed BINDIR && set -- -DBIN_INSTALL_DIR="$_bindir" "$@"
	_renamed LIBDIR && set -- -DLIB_INSTALL_DIR="$_libdir" "$@"
	command cmake "$@"
}
# make as every recipe calls it: a plain Makefile told the layout's prefix, or
# that behind $pkgdir, by an argument or by PREFIX in the environment, is told
# each renamed folder too, by the names Makefiles have for them, ahead of the
# recipe's own words, of which the last counts. One a configure script wrote
# has them already.
make() {
	local a p=${PREFIX:-/}
	[ ! -e config.status ] || p=/
	for a; do case $a in PREFIX=* | prefix=*) p=${a#*=} ;; esac; done
	case $p in *"$_prefix") p=${p%"$_prefix"} ;; *) command make "$@"; return ;; esac
	_renamed BINDIR && set -- BINDIR="$p$_bindir" bindir="$p$_bindir" "$@"
	_renamed SBINDIR && set -- SBINDIR="$p$_sbindir" sbindir="$p$_sbindir" "$@"
	_renamed LIBDIR && set -- LIBDIR="$p$_libdir" libdir="$p$_libdir" "$@"
	_renamed LIBEXECDIR && set -- LIBEXECDIR="$p$_libexecdir" libexecdir="$p$_libexecdir" "$@"
	_renamed DATADIR && set -- DATADIR="$p$_datadir" datadir="$p$_datadir" datarootdir="$p$_datadir" \
		MANDIR="$p$_datadir/man" mandir="$p$_datadir/man" "$@"
	command make "$@"
}
# cargo as every recipe calls it: cargo-c, which installs a library in Rust as
# one in C, told each renamed folder the same way; and what cargo's own install
# puts in the prefix's bin, the one place it knows, moved to the layout's
cargo() {
	local c=${1:-} f
	case $c in
	cbuild | cinstall) shift ;;
	install)
		command cargo "$@" || return 1
		! _renamed BINDIR || [ ! -d "$pkgdir$_prefix/bin" ] || {
			mkdir -p "$pkgdir$_bindir" && mv "$pkgdir$_prefix"/bin/* "$pkgdir$_bindir"/ && rmdir "$pkgdir$_prefix"/bin
		}
		return ;;
	*) command cargo "$@"; return ;;
	esac
	_renamed BINDIR && set -- --bindir "$_bindir" "$@"
	_renamed LIBDIR && set -- --libdir "$_libdir" "$@"
	_renamed DATADIR && set -- --datarootdir "$_datadir" "$@"
	command cargo $c "$@"
}
# _go_folders: at the start of build(), for a program in Go. Go's own library,
# which each carries in itself, names the folders of the system go was made
# for; where that isn't the layout's, as with a phone's tools, the files that
# do are told the layout's for this build alone, by go's -overlay
_go_folders() {
	local src old f o="$srcdir"/.go n=0
	src=$(command go env GOROOT)/src || return 1
	old=$(sed -n 's/^const etcDir = "\(.*\)\/etc"$/\1/p' "$src"/net/etc_layout.go "$src"/net/etc_android.go 2> /dev/null | head -n 1)
	[ -n "$old" ] || { echo "_go_folders: $src names no root" >&2; return 1; }
	[ "$old/etc $old/usr/share" != "$_sysconfdir $_datadir" ] || return 0
	mkdir -p "$o"
	printf '{"Replace":{' > "$o"/overlay.json
	for f in $(cd "$src" && grep -rlF "$old/" crypto/x509 mime net os time); do
		n=$((n + 1))
		sed "s|$old/usr/local\([/\"]\)|$_ROOT/$_LOCALDIR\1|g; s|$old/usr/share\([/\"]\)|$_datadir\1|g
			s|$old/etc\([/\"]\)|$_sysconfdir\1|g; s|$old/tmp\([/\"]\)|$_tmpdir\1|g" "$src/$f" > "$o/$n.go"
		[ $n = 1 ] || printf ',' >> "$o"/overlay.json
		printf '"%s":"%s"' "$src/$f" "$o/$n.go" >> "$o"/overlay.json
	done
	printf '}}\n' >> "$o"/overlay.json
	export GOFLAGS="${GOFLAGS:-} -overlay=$o/overlay.json"
}
# python3 as every recipe calls it: a wheel's installer puts everything where
# the python that runs it has it, under the prefix, so for a renamed folder it
# is told the layout's (wheel-for-layout.py)
python3() {
	case "${1:-} ${2:-}" in "-m installer") ;; *) command python3 "$@"; return ;; esac
	if _renamed BINDIR || _renamed LIBDIR || _renamed DATADIR; then
		shift 2
		set -- "$startdir/../wheel-for-layout.py" "$pkgdir" "$@"
	fi
	command python3 "$@"
}
# _meson ARGUMENT...: meson setup. The system's library folder is named to the
# linker beside what clang's config gives it: as meson installs, it takes out
# any library path it knows only as the folder of a library it linked. In a
# cross build the flags are the builder's cross file's, and the environment's
# compiler the build machine's, for a tool a source builds for itself. A folder
# the layout names otherwise than the default one does is told to meson, ahead
# of the recipe's own arguments, of which the last counts.
_meson() {
	_renamed DATADIR && set -- --datadir "$_datadir" --mandir "$_datadir/man" --infodir "$_datadir/info" --localedir "$_datadir/locale" "$@"
	_renamed BINDIR && set -- --bindir "$_bindir" "$@"
	_renamed SBINDIR && set -- --sbindir "$_sbindir" "$@"
	_renamed LIBDIR && set -- --libdir "$_libdir" "$@"
	! _renamed LIBDIR || ! command -v python3 > /dev/null || set -- -Dpython.purelibdir="$(_site)" -Dpython.platlibdir="$(_site)" "$@"
	_renamed LIBEXECDIR && set -- --libexecdir "$_libexecdir" "$@"
	_renamed SYSCONFDIR && set -- --sysconfdir "$_sysconfdir" "$@"
	_renamed LOCALSTATEDIR && set -- --localstatedir "$_localstatedir" "$@"
	if [ -n "${MESON_CROSS:-}" ]; then
		CC=gcc CXX=g++ CFLAGS= CXXFLAGS= CPPFLAGS= LDFLAGS= meson setup --cross-file "$MESON_CROSS" "$@"
	else
		LDFLAGS="$LDFLAGS -Wl,-rpath=$_libdir" meson setup "$@"
	fi
}
# _system_names: from here on cc, c++ and their kind are the compiler for the
# phone, by the names they have there, for a recipe that reads them in another
# package's own words (apr's libtool); not for one that also builds programs
# of its own for the build machine by cc, as cargo does
_system_names() {
	local n
	mkdir -p "$srcdir"/.names
	for n in cc:clang gcc:clang c++:clang++ g++:clang++; do
		printf '#!/bin/sh\nexec %s-%s "$@"\n' "$CHOST" "${n#*:}" > "$srcdir/.names/${n%%:*}"
		chmod +x "$srcdir/.names/${n%%:*}"
	done
	export PATH="$srcdir/.names:$PATH"
}
# _pythondir: for a configure script of automake's, where Python's modules go:
# it puts them under the prefix, wherever Python looks; nothing for a layout
# whose libraries lie there
_pythondir() {
	! _renamed LIBDIR || printf 'am_cv_python_%s ' "pythondir=$(_site)" "pyexecdir=$(_site)"
}
# _waf_python: the same for a source built by waf, ahead of its configure
_waf_python() {
	! _renamed LIBDIR || export PYTHONDIR="$(_site)" PYTHONARCHDIR="$(_site)"
}
# _site: the layout's folder of Python's modules, by the version building
_site() {
	command python3 -c 'import sys
print("%s/python%d.%d/site-packages" % (sys.argv[1], *sys.version_info[:2]))' "$_libdir"
}
# _amove_bin NAME...: a program split off from wherever the source put it: the
# tools of root's alone have a folder of theirs in some layouts
_amove_bin() {
	local n
	for n; do
		if [ -e "$pkgdir/$_BINDIR/$n" ]; then amove $_BINDIR/$n; else amove $_SBINDIR/$n; fi
	done
}
# _pc FILE...: a .pc file written for the prefix alone told each renamed folder,
# where it has ${prefix}/lib and its kind
_pc() {
	local k d s=
	for k in bin:BINDIR sbin:SBINDIR lib:LIBDIR share:DATADIR; do
		_renamed ${k#*:} || continue
		eval "d=\$_ROOT/\$_${k#*:}"
		s="$s;s%\${\(exec_\)\{0,1\}prefix}/${k%:*}\$%$d%;s%\${\(exec_\)\{0,1\}prefix}/${k%:*}\([^A-Za-z0-9_.-]\)%$d\2%g"
	done
	[ -z "$s" ] || sed -i "${s#;}" "$@"
}
# _render [KEY=VALUE...] NAME...: each install script NAME made from NAME.in
# beside the APKBUILD, every @KEY@ the layout's value (ROOT a full path, the
# folders under it), or a recipe's own, given as KEY=VALUE, so a value the
# recipe holds once reaches its scripts. apk runs scripts outside any chroot, so they name the tree's
# real paths; abuild reads them from $startdir before any function runs, so
# an APKBUILD calls this at its top, when abuild sources it. A script is
# rewritten only when its content changes.
_render() {
	local n s= k v
	while IFS='=' read -r k v; do
		case $k in [A-Z]*) s="$s;s|@$k@|$v|g" ;; esac
	done < "$LAYOUT"
	for n; do
		case $n in [A-Z]*=*) s="$s;s|@${n%%=*}@|${n#*=}|g" ;; esac
	done
	for n; do
		case $n in [A-Z]*=*) continue ;; esac
		sed -e "${s#;}" "$startdir/$n.in" > "$startdir/$n.new" || return 1
		! grep -q '@[A-Z]*@' "$startdir/$n.new" || { echo "$n: a placeholder the layout has no key for" >&2; return 1; }
		if cmp -s "$startdir/$n.new" "$startdir/$n"; then rm "$startdir/$n.new"; else mv "$startdir/$n.new" "$startdir/$n"; fi
	done
}
# _syslibs DIR: Android's own libraries by name, m or -lm, where a cmake or a
# pkg-config file of the package names the file its build found in the
# NDK's folder for the API level, which no phone has; _reroot calls it.
_syslibs() {
	local f ndk="$_ROOT/[A-Za-z0-9_./-]*/[a-z0-9_]*-linux-android[a-z]*/[0-9]*/lib\([A-Za-z0-9_+]*\)\.\(so\|a\)"
	# a library found by the link lib in the root is the layout's own folder's
	! _renamed LIBDIR || find "$1" -type f -name '*.cmake' -exec sed -i "s%$_ROOT/lib/\(lib[A-Za-z0-9_+.-]*\)%$_libdir/\1%g" {} +
	find "$1" -type f \( -name '*.cmake' -o -name '*.pc' -o -name '*.la' -o -name '*-config' \) -exec grep -l "$ndk" {} + |
	while read -r f; do
		case $f in
		*.cmake) sed -i "s%$ndk%\1%g" "$f" ;;
		*) sed -i "s%$ndk%-l\1%g" "$f" ;;
		esac
	done
}
# _reroot [DIR]: what a DESTDIR install put under the full root, DIR's
# $ROOT (as $pkgdir/data/andrux/usr), moved up to DIR itself, relative to
# the root, and the emptied folders above it removed; DIR is $pkgdir unless
# named. Called at the end of package(), before any split moves a file.
_reroot() {
	local p=${1:-$pkgdir} f d=$_ROOT
	[ -d "$p$_ROOT" ] || return 0
	_syslibs "$p$_ROOT"
	# a .pc file that puts the prefix before every folder, a full path too
	! _renamed LIBDIR || find "$p$_ROOT" -type f -name '*.pc' -exec sed -i -E "s%(\\$\{[a-z_]*prefix\}|$_prefix)/*$_ROOT/%$_ROOT/%g" {} +
	for f in "$p$_ROOT"/* "$p$_ROOT"/.[!.]* "$p$_ROOT"/..?*; do
		[ -e "$f" ] || [ -L "$f" ] || continue
		[ ! -e "$p/${f##*/}" ] || { echo "_reroot: ${f##*/} is in the root and above it" >&2; return 1; }
		mv "$f" "$p/" || return 1
	done
	while [ -n "$d" ]; do rmdir "$p$d" || return 1; d=${d%/*}; done
}
