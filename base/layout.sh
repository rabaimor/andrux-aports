# layout.sh: sourced at the top of each recipe: the layout file named by
# LAYOUT, each of its keys as _KEY, so none meets a name of makepkg's own;
# _R is the root without its leading slash, as package paths are written.
[ -r "${LAYOUT:-}" ] || { echo "LAYOUT: no layout file" >&2; return 1 2>/dev/null || exit 1; }
while IFS='=' read -r _k _v; do
	case $_k in [A-Z]*) printf -v "_$_k" '%s' "$_v" ;; esac
done < "$LAYOUT"
_R=${_ROOT#/}
unset _k _v
# _parents: the folders above the root in $pkgdir, as Android has them, so
# pacman finds no difference there: /data is system's, 1000:1000 0771;
# any other parent root's 755. Called first in each package().
_parents() {
	local d=$_ROOT
	while d=${d%/*}; [ -n "$d" ]; do
		case $d in /data) install -d -m 0771 -o 1000 -g 1000 "$pkgdir$d" ;; *) install -d -m 0755 -o 0 -g 0 "$pkgdir$d" ;; esac
	done
}
