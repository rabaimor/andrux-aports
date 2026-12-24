# python-wheel.sh: sourced by the recipes of Python packages with compiled
# parts. Such a build asks the python that runs it for the platform, the
# headers and the modules' names, so it is run by the tree's own python, as
# on an Alpine that builds; the room starts it through qemu (room.sh). What it
# calls, the compiler, ninja and cython, is the build machine's.

# _wheel MODULE... [-- ARGUMENT...]: the wheel of the source in this folder, in
# .dist, by gpep517; MODULE each python module of the build machine's that the
# build imports, all of them plain python
_wheel() {
	local t="$srcdir/.wheel" m
	mkdir -p "$t/py" "$t/bin"
	ln -sfn "$(dirname "$(readlink -f "$(command -v gpep517)")")/../lib/gpep517/gpep517" "$t/py/gpep517"
	while [ $# -gt 0 ] && [ "$1" != -- ]; do
		python3 - "$1" "$t/py" <<-'E' || return 1
		import glob, importlib.util, os, sys
		name, to = sys.argv[1:]
		s = importlib.util.find_spec(name)
		if not s: sys.exit("python-wheel.sh: the build machine has no " + name)
		p = s.submodule_search_locations[0] if s.submodule_search_locations else s.origin
		for f in [p] + glob.glob(os.path.join(os.path.dirname(p), name + "-*.dist-info")):
		    f = os.path.realpath(f); d = os.path.join(to, os.path.basename(f))
		    if not os.path.lexists(d): os.symlink(f, d)
		E
		shift
	done
	[ $# = 0 ] || shift
	printf '#!/bin/sh\nPYTHONPATH="%s" exec python3 -m cython "$@"\n' "${PYTHONPATH:-}" > "$t/bin/cython"
	chmod 755 "$t/bin/cython"
	PYTHONPATH=$t/py PATH=$t/bin:$PATH "$(ls "$_bindir"/python3.[0-9]* | grep -E '/python3\.[0-9]+$' | head -n 1)" \
		-m gpep517 build-wheel --wheel-dir .dist --output-fd 3 "$@" 3>&1 >&2
}
