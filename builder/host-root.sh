#!/bin/sh
# host-root.sh ROOT DIR: for a build machine whose tools are Arch's packages
# unpacked into the folder ROOT instead of installed: what they must be told,
# since they look for their own files at the paths of an installed Arch. It
# writes DIR/env.sh, for the builder's own env file to source, and beside it
# the XML catalogs with ROOT's paths, by which xsltproc and xmlto find
# DocBook's stylesheets with no network. A tool that needs a line of its own
# gets it here. Holds no path of its own.
set -eu
[ $# = 2 ] || { echo "usage: host-root.sh ROOT DIR" >&2; exit 2; }
root=$(cd "$1" && pwd)
mkdir -p "$2/xml"
dir=$(cd "$2" && pwd)
for f in "$root"/etc/xml/*; do
	[ ! -f "$f" ] || sed -e "s%\"/usr/share/%\"$root/usr/share/%g; s%file:///usr/share/%file://$root/usr/share/%g" \
		-e "s%file:///etc/xml/%file://$dir/xml/%g" "$f" > "$dir/xml/${f##*/}"
done
# a folder on PYTHONPATH is no site folder, so python reads none of its .pth
# files, by one of which setuptools gives the distutils g-ir-scanner loads
mkdir -p "$dir/python"
echo "import site; site.addsitedir('$(ls -d "$root"/usr/lib/python3.*/site-packages)')" > "$dir/python/sitecustomize.py"
# gtk-doc asks for the module gtkdoc_uninstalled first, its own way to run
# where it isn't installed: a folder with its settings, the tools it calls by
# name alone, its stylesheets, and the style folder beside them
gtk=$root/usr/share/gtk-doc
mkdir -p "$dir/gtk-doc/gtkdoc"
sed "s%'/usr/bin/%'%" "$gtk/python/gtkdoc/config_data.py" > "$dir/gtk-doc/gtkdoc/config_data.py"
ln -sf "$gtk"/data/* "$dir/gtk-doc/"
ln -sfn "$gtk/data" "$dir/gtk-doc/style"
cat > "$dir/python/gtkdoc_uninstalled.py" <<E
import sys
builddir = sourcedir = '$dir/gtk-doc'
sys.path.append('$gtk/python')
E
cat > "$dir/env.sh" <<E
# made by host-root.sh; sourced by the builder's env file
# perl's programs (po4a, help2man) and their modules
export PATH=\$PATH:$root/usr/bin/vendor_perl
export PERL5LIB=$root/usr/share/perl5/vendor_perl$(ls -d "$root"/usr/lib/perl5/*/vendor_perl 2> /dev/null | sed "s/^/:/" | tr -d "\n")
export PYTHONPATH=$dir/python:\$PYTHONPATH
# pandoc's templates
export pandoc_datadir=$root/usr/share/haskell-pandoc
# DocBook's catalogs
export XML_CATALOG_FILES=$dir/xml/catalog
# xmlto's formats
export FORMAT_DIR=$root/usr/share/xmlto/format
# swig's library
export SWIG_LIB=$(ls -d "$root"/usr/share/swig/* 2> /dev/null | head -n 1)
# bmake's own rules
export MAKESYSPATH=$root/usr/share/mk
E
echo "$dir/env.sh"
