#!/bin/sh
# linux-sonames.sh DIR...: every libtool script under DIR names a shared
# library as on Linux, libfoo.so.1 with libfoo.so its -dev link. libtool
# has a case of its own for Android that drops the version, copied into each
# release's configure, though Android's loader takes any name (openssh
# against libcrypto.so.3 ran on a phone); here that case names them as the
# Linux case below it does, and keeps the rest it says of Android.
# Every library is versioned as on Linux (2026-12-20); meson's and cmake's
# half is the builder's (host-meson.sh, cross-files.sh).
#
# layout.sh runs it over every source it unpacks, host-autotools.sh over the
# builder's own libtool, for the recipes that run autoreconf, and the
# libtool package over itself. A file keeps its time, so make regenerates
# nothing. Prints each file it changed.
set -eu
[ $# -ge 1 ] || { echo "usage: linux-sonames.sh DIR..." >&2; exit 2; }
v='\$libname\$release\$shared_ext'
find "$@" -type f \( -name configure -o -name aclocal.m4 -o -name libtool.m4 -o -name libtool \) | while IFS= read -r f; do
	grep -q '^[[:space:]]*linux\*android\*)' "$f" || continue
	# how many of those cases are libtool's, one for each language: a configure
	# may ask of Android on its own account too (fontconfig's)
	n=$(sed -n '/^[[:space:]]*linux\*android\*)/,/^[[:space:]]*;;/p' "$f" | grep -c 'version_type=' || :)
	[ "$n" != 0 ] || continue
	# a release may hold it read-only (libidn2's)
	[ -w "$f" ] || chmod u+w "$f"
	cp -p "$f" "$f.sonames"
	sed "/^[[:space:]]*linux\*android\*)/,/^[[:space:]]*;;/{
		s/version_type=none.*/version_type=linux/
		s/library_names_spec='.*'/library_names_spec='$v\$versuffix $v\$major \$libname\$shared_ext'/
		s/soname_spec='.*'/soname_spec='$v\$major'/
	}" "$f.sonames" > "$f"
	# each of the three in every language's block, or the file is not the
	# one this knows
	for w in 'version_type=linux$' "library_names_spec='.*versuffix .*major .*'" "soname_spec='.*major'"; do
		[ "$(sed -n '/^[[:space:]]*linux\*android\*)/,/^[[:space:]]*;;/p' "$f" | grep -c "$w")" = \
			"$n" ] || { echo "linux-sonames.sh: $f: its Android case is none this knows ($w)" >&2; exit 1; }
	done
	touch -r "$f.sonames" "$f" && rm "$f.sonames"
	echo "linux-sonames: ${f#./}"
done
