"""steps.py: a recipe's steps as abuild's prepare(), build() and package().

Each Termux step a recipe defines becomes a function of its own, named
without termux_step_ (_pre_configure, _make_install...), so an early
return in it ends that step alone, as in Termux; abuild's functions call
them in Termux's order and folders:

  prepare()  post_get_source, then the patches (_patch, layout.sh's), then
             the folders of a Linux's told the layout's (_paths)
  build()    pre_configure in the source, then in the build folder
             configure (Termux's default for the build system, written
             out as Alpine writes it), post_configure, make
  package()  make_install and post_make_install in the build folder, with
             DESTDIR the package; the massage steps and the recipe's
             removals in the package's prefix; _shebangs; _reroot

Termux's default configure, make and install are written in full where a
recipe keeps them. What has no mechanical form is named in hand (a list of
reasons), and convert.py refuses the recipe.
"""
import os, re
from names import rename
from ashfix import braces
from header import q, answers

STEP_ORDER = ["post_get_source", "pre_configure", "configure", "post_configure", "make",
              "make_install", "post_make_install", "install_license", "pre_massage", "post_massage"]
INSTALL_STEPS = {"make_install", "post_make_install", "install_license", "pre_massage", "post_massage"}
HAND_STEPS = {"get_source": "its own get_source", "host_build": "a host build",
              "create_debscripts": "Debian install scripts, to be .post-install by hand"}
# paths.tsv: a recipe, and its files whose strings still name a Linux's folders
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "paths.tsv")) as f:
    PATHS = dict(l.rstrip("\n").split("\t") for l in f if l[0] != "#")
# Termux's setup functions: the build machine's tool, by Alpine's name
SETUP_TOOLS = {"termux_setup_cmake": "cmake", "termux_setup_ninja": "ninja", "termux_setup_meson": "meson",
               "termux_setup_rust": "cargo", "termux_setup_golang": "go", "termux_setup_nodejs": "nodejs",
               "termux_setup_protobuf": "protobuf", "termux_setup_python_pip": "py3-pip",
               "termux_setup_build_python": "python3", "termux_setup_treesitter": "tree-sitter-cli",
               "termux_setup_zig": "zig", "termux_setup_cargo_c": "cargo-c"}
SETUP_CROSS_ONLY = {"termux_setup_pkg_config_wrapper", "termux_setup_no_integrated_as"}


def func(name, text):
    return f"{name}() {{\n{text}\n}}\n" if text.strip() else f"{name}() {{\n\t:\n}}\n"


def one_job(text):
    """Each plain make of an install step as one job, as under Termux: abuild's
    MAKEFLAGS would run it in parallel, which its Makefile may not stand."""
    return re.sub(r"^(\s*(?:\w+=\S* )*make) (?![^;\n]*-j)", r"\1 -j1 ", text, flags=re.M)


def setups(text):
    """Every termux_setup_ call made a no-op naming its tool; (text, tools, hand)."""
    tools, hand = [], []
    for s in sorted(set(re.findall(r"\btermux_setup_\w+", text))):
        if s in SETUP_TOOLS:
            tools.append(SETUP_TOOLS[s])
        elif s not in SETUP_CROSS_ONLY:
            hand.append(s)
            continue
        text = re.sub(r"^(\s*)" + s + r"\b.*$", r"\1: # " + s + ": the build machine's (makedepends_build)", text, flags=re.M)
    return text, tools, hand


def autotools(args, static):
    a = args
    flags = ['--build="$CBUILD"']
    if "--host=" not in a:
        flags.append('--host="$CHOST"')
    flags += ['--prefix="$_prefix"', '--libdir="$_libdir"', '--includedir="$_includedir"',
              '--sbindir="$_sbindir"', '--sysconfdir="$_sysconfdir"', '--localstatedir="$_localstatedir"',
              "$_runstatedir", "--disable-rpath", "--disable-rpath-hack",
              "--disable-dependency-tracking"]
    if "--libexecdir=" not in a:
        flags.append('--libexecdir="$_libexecdir"')
    if "--enable-nls" not in a:
        flags.append("--disable-nls")
    if "--disable-shared" not in a:
        flags.append("--enable-shared")
    if "--enable-static" not in a and "--disable-static" not in a:
        # static archives dropped unless a recipe opts in (12-15): a -static
        # split, as the seed shipped one, is the opt-in
        flags.append("--enable-static" if static else "--disable-static")
    return ('\t# --runstatedir only where configure knows it, as Termux passes it\n'
            '\t_runstatedir=; ! grep -q -- --runstatedir "$builddir"/configure || _runstatedir="--runstatedir=$_rundir"\n'
            '\t"$builddir"/configure \\\n\t\t' + " \\\n\t\t".join(flags + ["$_configure_args"]))


def cmake(gen):
    flags = [f'-G {q(gen)}', '-S "$builddir"', '-B "$_build"', "-DCMAKE_BUILD_TYPE=Release",
             '-DCMAKE_INSTALL_PREFIX="$_prefix"', '-DCMAKE_INSTALL_LIBDIR="$_libdir"',
             '-DCMAKE_INSTALL_INCLUDEDIR="$_includedir"', '-DCMAKE_INSTALL_SBINDIR="$_sbindir"',
             '-DCMAKE_INSTALL_LIBEXECDIR="$_libexecdir"', '-DCMAKE_INSTALL_SYSCONFDIR="$_sysconfdir"',
             '-DCMAKE_INSTALL_LOCALSTATEDIR="$_localstatedir"', '-DCMAKE_INSTALL_RUNSTATEDIR="$_rundir"',
             "-DCMAKE_SKIP_INSTALL_RPATH=ON", "-DCMAKE_USE_SYSTEM_LIBRARIES=True", "-DDOXYGEN_EXECUTABLE=",
             "-DBUILD_TESTING=OFF", "$_configure_args"]
    return ("\t# the cross setup is the builder's, CMAKE_TOOLCHAIN_FILE\n"
            "\tcmake \\\n\t\t" + " \\\n\t\t".join(flags))


def meson():
    flags = ['${MESON_CROSS:+--cross-file "$MESON_CROSS"}', '--prefix "$_prefix"', '--libdir "$_libsubdir"',
             '--includedir "$_includesubdir"', '--sbindir "${_sbindir#"$_prefix"/}"',
             '--libexecdir "${_libexecdir#"$_prefix"/}"', '--sysconfdir "$_sysconfdir"',
             '--localstatedir "$_localstatedir"', "--buildtype release", "$_configure_args",
             '"$builddir"', '"$_build"']
    return ("\t# the target's compiler and flags are the cross file's, MESON_CROSS, the builder's\n"
            "\tCC=gcc CXX=g++ CFLAGS= CXXFLAGS= CPPFLAGS= LDFLAGS= meson setup \\\n\t\t" + " \\\n\t\t".join(flags))


def system(bsys, V, pre):
    """Which build system Termux's default configure would run, by what the
    source archive holds, or what pre_configure makes (autoreconf)."""
    if bsys is None:
        return None
    bsys = dict(bsys)
    # a step that deletes a build file before configure runs: Termux never sees it
    for key, f in (("cmake", "CMakeLists.txt"), ("configure", "configure"), ("meson", "meson.build")):
        if re.search(r"\brm\b[^\n]*(?:^|[\s/])" + re.escape(f) + r"(?:\s|;|$)", pre, re.M):
            bsys[key] = False
    if bsys["cabal"]:
        return "cabal"
    if V.get("TERMUX_PKG_FORCE_CMAKE") != "true" and (bsys["configure"] or (
            bsys["configure.ac"] and re.search(r"\bautoreconf\b|autogen\.sh|\bautoconf\b", pre))):
        return "autotools"
    if V.get("TERMUX_PKG_FORCE_CMAKE") == "true" or bsys["cmake"]:
        return "cmake"
    if bsys["meson"]:
        return "meson"
    if bsys["cargo"]:
        return "cargo"
    if bsys["python"]:
        return "python"
    return "make"


def make(kind, V, bsys):
    if kind in ("cmake", "meson") and V.get("TERMUX_PKG_CMAKE_BUILD", "Ninja") == "Ninja":
        return "\tninja", '\tDESTDIR="$pkgdir" ninja install'
    # Termux's default make and install run only where the build folder
    # holds a Makefile, or make arguments are given
    if kind == "make" and not V.get("TERMUX_PKG_EXTRA_MAKE_ARGS") and not (
            V.get("TERMUX_PKG_BUILD_IN_SRC") == "true" and (bsys or {}).get("makefile")):
        return None, None
    # Termux's default cargo install, run where the build folder holds
    # Cargo.toml, the source's own folder; its target and linker the
    # builder's (config.sh's RUST)
    if kind == "cargo":
        if V.get("TERMUX_PKG_BUILD_IN_SRC") != "true":
            return None, None
        return None, ('\tcargo install --jobs "${JOBS:-1}" --path . --force --locked --no-track \\\n'
                      '\t\t--target "$CARGO_TARGET_NAME" --root "$pkgdir$_prefix" $_configure_args')
    target = V.get("TERMUX_PKG_MAKE_INSTALL_TARGET") or "install"
    return "\tmake $_make_args", f'\tmake -j1 DESTDIR="$pkgdir" $_make_args {target}'


def bodies(name, V, F, bsys, patches, files, deps, static=False):
    """(the APKBUILD's function text, makedepends_build, hand reasons, kind)."""
    hand, tools = [], []
    steps = {k[len("termux_step_"):]: v for k, v in F.items() if k.startswith("termux_step_")}
    helpers = {k: v for k, v in F.items() if not k.startswith("termux_") and not k.startswith("_termux")}
    others = sorted(k for k in F if k.startswith("termux_") and not k.startswith("termux_step_")
                    and k != "termux_pkg_auto_update")
    if others:
        hand.append("Termux functions overridden: " + ", ".join(others))
    for k in steps:
        if k in HAND_STEPS:
            hand.append(HAND_STEPS[k])
        elif k not in STEP_ORDER:
            hand.append("a step with no place: termux_step_" + k)
    if V.get("TERMUX_PKG_HOSTBUILD") == "true" and "a host build" not in hand:
        hand.append("a host build")
    from read import body
    out = []
    nbr = 0

    def prep(text, install=False):
        nonlocal nbr
        text, n = braces(text)      # before renaming: the ln rule sees the real words
        nbr += n
        return answers(name, rename(text, install=install))
    for k in STEP_ORDER:
        if k in steps:
            t, tl, hd = setups(prep(body(steps[k]), k in INSTALL_STEPS))
            t = one_job(t) if k in INSTALL_STEPS else t
            tools += tl
            hand += [f"{h}: no mapping" for h in hd]
            out.append(func("_" + k, t))
    for k, v in sorted(helpers.items()):
        t, tl, hd = setups(prep(body(v)))
        tools += tl
        hand += [f"{h}: no mapping" for h in hd]
        out.append(func(k, t))

    pre = steps.get("pre_configure", "") + steps.get("post_get_source", "")
    kind = "own" if "configure" in steps else system(bsys, V, pre)
    if kind is None:
        hand.append("the source archive is not in the seed's cache: its build system unknown")
    elif kind in ("cabal", "python") and "configure" not in steps:
        hand.append(f"Termux's default {kind} build")
    if kind in ("cmake",):
        tools += ["cmake", "ninja"] if V.get("TERMUX_PKG_CMAKE_BUILD", "Ninja") == "Ninja" else ["cmake"]
    if kind == "meson":
        tools += ["meson", "ninja"]

    P = []
    if re.search(r"\$\{?_tmp\b", "".join(out)):
        P.append('\tmkdir -p "$_tmp"')
    if "post_get_source" in steps:
        P.append("\t_post_get_source")
    for p in patches:
        cond = ""
        if p.endswith(".patch32"):
            cond = '[ "$_bits" != 32 ] || '
        elif p.endswith(".patch64"):
            cond = '[ "$_bits" != 64 ] || '
        elif p.endswith(".patch.ondevice"):
            cond = '[ "$_ondevice" != true ] || '
        P.append(f"\t{cond}_patch {p}")
    if name in PATHS:
        P.append("\t_paths " + PATHS[name])
    prep = func("prepare", "\n".join(P)) if P else ""

    B = ['\texport PREFIX="$_prefix" prefix="$_prefix"  # Termux exports both for every build; plain Makefiles install by them']
    if "pre_configure" in steps:
        B += ['\tcd "$builddir"', "\t_pre_configure"]
    B += ['\tmkdir -p "$_build"', '\tcd "$_build"']
    mk, inst = make(kind, V, bsys)
    if kind == "own":
        B.append("\t_configure")
    elif kind == "autotools":
        B.append(autotools(V.get("TERMUX_PKG_EXTRA_CONFIGURE_ARGS") or "", static))
    elif kind == "cmake":
        B.append(cmake(V.get("TERMUX_PKG_CMAKE_BUILD", "Ninja")))
    elif kind == "meson":
        B.append(meson())
    if "post_configure" in steps:
        B.append("\t_post_configure")
    if "make" in steps or mk:
        B.append("\t_make" if "make" in steps else mk)
    if V.get("TERMUX_PKG_METAPACKAGE") == "true":
        B = []

    K = ['\texport DESTDIR="$pkgdir" PREFIX="$_prefix" prefix="$_prefix"',
         "\t# the prefix's folders, as Termux's live prefix always has them; those left empty go below",
         '\tmkdir -p "$pkgdir$_bindir" "$pkgdir$_libdir" "$pkgdir$_includedir" "$pkgdir$_datadir" \\\n\t\t"$pkgdir$_sysconfdir" "$pkgdir$_localstatedir"',
         '\tcd "$_build"']
    if V.get("TERMUX_PKG_METAPACKAGE") == "true":
        K = ['\tmkdir -p "$pkgdir"']
    else:
        if not inst and not {"make_install", "post_make_install", "post_massage"} & set(steps):
            hand.append("nothing installs it: no build system where Termux's own steps look")
        if "make_install" in steps or inst:
            K.append("\t_make_install" if "make_install" in steps else inst)
        if "post_make_install" in steps:
            K += ['\tcd "$_build"', "\t_post_make_install"]
        if "install_license" in steps:
            K.append("\t_install_license")
        rm = (V.get("TERMUX_PKG_RM_AFTER_INSTALL") or "").split()
        if rm or "pre_massage" in steps or "post_massage" in steps:
            K.append('\tcd "$pkgdir$_prefix"')
            if "pre_massage" in steps:
                K.append("\t_pre_massage")
            for r in rm:
                K.append("\trm -rf " + massage_path(r))
            if "post_massage" in steps:
                K.append("\t_post_massage")
        if V.get("TERMUX_PKG_NO_SHEBANG_FIX") != "true":
            K.append("\t_shebangs")
        K.append("\t_manpages")
        K.append('\tfind "$pkgdir" -mindepth 1 -type d -empty -delete  # as Termux\'s massage')
        K.append("\t_reroot")
    text = prep + (func("build", "\n".join(B)) if B else "") + func("package", "\n".join(K))
    text += "".join(out)
    if V.get("TERMUX_PKG_SKIP_SRC_EXTRACT") == "true":
        # Termux leaves the sources packed: abuild's fetch links them into
        # srcdir, Termux's cache, and the source folder starts empty
        text = func("unpack", '\tfetch\n\tmkdir -p "$builddir"') + text
    return text, sorted(set(tools)), hand, kind, nbr


def massage_path(p):
    """A path Termux names under its prefix, in the layout: its etc, var and
    tmp are the layout's own folders beside usr."""
    for t, v in (("etc", "_sysconfdir"), ("var", "_localstatedir"), ("tmp", "_tmpdir")):
        if p == t or p.startswith(t + "/"):
            return f'"$pkgdir${v}"' + p[len(t):]
    return p
