# python-wheel.sh: sourced by the recipes of Python packages with compiled
# parts. Such a build asks the python that runs it for the platform, the
# headers and the modules' names, so it is run by the tree's own python, as
# on an Alpine that builds; the room starts it through qemu (room.sh). What it
# calls, the compiler, ninja and cython, is the build machine's.

# The tree's python, for a build that wants its path
_python=$_bindir/python3.14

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
	# meson too, by meson-python's own variable: it asks its python as well
	# (_own_meson: the one a source brings and can't do without)
	MESON=${_own_meson:-$(readlink -f "$(dirname "$(readlink -f "$(command -v meson)")")/../lib/meson/meson.py")} \
		PYTHONPATH=$t/py PATH=$t/bin:$PATH "$_python" -m gpep517 build-wheel --wheel-dir .dist --output-fd 3 "$@" 3>&1 >&2
}

# _rust_wheel MODULE...: _wheel of a package whose compiled part is Rust's, by
# maturin: told the target, which it takes for the machine it runs on, and
# where the tree's python lies. Android's loader looks for a module's names
# only in the libraries the module itself names, so python's is linked, as
# python's own build links its modules in C.
_rust_wheel() {
	local v=CARGO_TARGET_$(printf %s "$CARGO_TARGET_NAME" | tr a-z- A-Z_)_RUSTFLAGS
	eval "export $v=\"\${$v:-} -C link-arg=-l${_python##*/}\""
	export CARGO_BUILD_TARGET=$CARGO_TARGET_NAME PYO3_CROSS_LIB_DIR=$_libdir PYO3_PYTHON=$_python
	_wheel maturin "$@"
}
