"""names.py: Termux's names in a recipe's code made the layout's and abuild's.

A path variable becomes one of layout.sh's full paths (_prefix, _libdir...,
each ROOT and the layout's folder joined), so an operation on it, as
${TERMUX_PREFIX#/}, keeps working; a package variable becomes abuild's
(pkgver, pkgname, builddir, startdir, pkgdir); a value Termux's builder
holds becomes the variable the APKBUILD sets for it (_configure_args...).
Termux's architecture name and bits, whether the build runs on the device
and whether it is a debug build become _tarch, _bits, _ondevice and _debug,
which convert.py defines in the APKBUILD only where a recipe uses them.

rename(text, install) does it; install=True also points each path that
starts a word at the package: $_prefix/bin becomes $pkgdir$_prefix/bin, as
Termux's own install wrote into the live prefix, and DESTDIR is $pkgdir.
left(text) names what is still Termux's afterwards.
"""
import re

import header

PATHS = {   # Termux name -> layout.sh's full path
    "TERMUX_PREFIX_CLASSICAL": "_prefix", "TERMUX__PREFIX": "_prefix", "TERMUX_PREFIX": "_prefix",
    "TERMUX__ROOTFS": "_ROOT", "ANDRUX_ROOTFS": "_ROOT",
    "TERMUX__PREFIX__ETC_DIR": "_sysconfdir", "TERMUX__PREFIX__VAR_DIR": "_localstatedir",
    "TERMUX__PREFIX__TMP_DIR": "_tmpdir", "TERMUX__PREFIX__LIB_DIR": "_libdir",
    "TERMUX__PREFIX__LIBEXEC_DIR": "_libexecdir", "TERMUX__PREFIX__INCLUDE_DIR": "_includedir",
    "TERMUX__PREFIX__BIN_DIR": "_bindir", "TERMUX__PREFIX__SBIN_DIR": "_sbindir",
    "TERMUX__PREFIX__DATA_DIR": "_datadir", "ANDRUX__RUN_DIR": "_rundir",
}
SUBDIRS = {"TERMUX__PREFIX__LIB_SUBDIR": "_libsubdir", "TERMUX__PREFIX__INCLUDE_SUBDIR": "_includesubdir"}
# the seed's own layout keys, relative as in the layout file
for _k in ("SYSCONFDIR", "LOCALSTATEDIR", "TEMPDIR", "LIBDIR", "LIBEXECDIR", "BINDIR",
           "SBINDIR", "DATADIR", "PREFIX", "RUNSTATEDIR"):
    SUBDIRS["ANDRUX_" + _k] = "_" + _k

OTHER = {   # Termux name -> abuild's, or the APKBUILD's own
    "TERMUX_PKG_FULLVERSION": "\x02FULLVERSION\x02", "TERMUX_PKG_VERSION": "\x02VERSION\x02",
    "TERMUX_PKG_REVISION": "pkgrel", "TERMUX_PKG_NAME": "pkgname",
    "TERMUX_PKG_SRCDIR": "builddir", "TERMUX_PKG_BUILDDIR": "_build",
    "TERMUX_PKG_BUILDER_DIR": "startdir", "TERMUX_PKG_MASSAGEDIR": "pkgdir",
    "TERMUX_PKG_TMPDIR": "_tmp", "TERMUX_PKG_CACHEDIR": "srcdir",
    "TERMUX_PKG_HOSTBUILD_DIR": "_hostbuild",
    "TERMUX_PKG_EXTRA_CONFIGURE_ARGS": "_configure_args", "TERMUX_PKG_EXTRA_MAKE_ARGS": "_make_args",
    "TERMUX_PKG_EXTRA_HOSTBUILD_CONFIGURE_ARGS": "_hostbuild_args",
    "TERMUX_PKG_MAKE_PROCESSES": "JOBS", "TERMUX_HOST_PLATFORM": "CHOST",
    "TERMUX_PKG_API_LEVEL": "API",
    "TERMUX_ARCH_BITS": "_bits", "TERMUX_ARCH": "_tarch",
    "TERMUX_ON_DEVICE_BUILD": "_ondevice", "TERMUX_DEBUG_BUILD": "_debug",
}
# defined in the APKBUILD only when used: name -> its line
DEFINED = {
    "_tarch": '_tarch=$CARCH; [ "$CARCH" != armv7 ] || _tarch=arm  # Termux\'s name for the architecture',
    "_bits": '_bits=64; [ "$CARCH" != armv7 ] || _bits=32',
    "_ondevice": '_ondevice=false; [ "$CBUILD" != "$CHOST" ] || _ondevice=true  # built on the phone itself',
    "_debug": "_debug=false",
    "_tmp": '_tmp="$srcdir/tmp"',
    "_hostbuild": '_hostbuild="$srcdir/host-build"',
}
COMMANDS = {"termux_error_exit": "die"}

_ALL = sorted({**PATHS, **SUBDIRS, **OTHER}.items(), key=lambda kv: -len(kv[0]))


def _sub_name(text, a, b):
    """$A, ${A}, ${A<op>, A= and A+= become b's."""
    text = re.sub(r"\$\{" + a + r"(?=[}:#%/^,@\[])", "${" + b, text)
    text = re.sub(r"\$" + a + r"(?![A-Za-z0-9_])", "$" + b, text)
    text = re.sub(r"(?<![A-Za-z0-9_$])" + a + r"(?=\+?=)", b, text)
    return text


def _dest(text):
    """Each full path starting a word points into the package; in an ln line,
    only the last one, since the others are the link's target."""
    full = "|".join(sorted(set(PATHS.values()), key=len, reverse=True))
    rx = re.compile(r'(?:(?<=^)|(?<=[\s"\'=]))(\$\{?(?:' + full + r')\b)', re.M)
    out = []
    end = None   # the word closing the here-document being read, if any
    for line in text.split("\n"):
        # a here-document's body is a file's content, never a destination:
        # dinit's boot file names the tree's etc, as Termux's live prefix did
        if end is not None:
            if line.lstrip("\t") == end:
                end = None
            out.append(line)
            continue
        m = re.search(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z_0-9]*)\1", line)
        if m:
            end = m.group(2)
        hits = list(rx.finditer(line))
        # a path right after an escaped quote is inside a string the program
        # keeps, as -DTERMINFO=\"$_prefix/share/terminfo/\"
        hits = [h for h in hits if not line[:h.start()].endswith(('\\"', "\\'"))]
        # cargo cbuild builds and never installs: its --prefix is the path
        # written into the .pc file it makes (librav1e's)
        if re.search(r"\bcargo\s+cbuild\b", line):
            hits = [h for h in hits if not re.search(r"--prefix[= ]\"?$", line[:h.start()])]
        if re.match(r"\s*ln\s", line):
            hits = hits[-1:]
        for h in reversed(hits):
            # an assignment: a variable set on its own line (local x=$_prefix/y)
            # names a destination; one before a command or as an argument
            # (PREFIX=$_prefix make install) a path the program keeps
            pre = line[:h.start()]
            if re.search(r"(?:^|\s)[A-Za-z_][A-Za-z_0-9]*=\"?$", pre) and not re.search(r"DESTDIR=\"?$", pre):
                alone = re.match(r"\s*(?:(?:local|export)\s+)?[A-Za-z_][A-Za-z_0-9]*=\"?$", pre)
                if pre.endswith('"'):
                    j = line.find('"', h.start())
                    rest = line[j + 1:] if j >= 0 else ""
                else:
                    rest = line[h.start() + re.match(r"[^\s;]*", line[h.start():]).end():]
                rest = rest.strip()
                if not (alone and (rest == "" or rest.startswith(";"))):
                    continue
            line = line[:h.start()] + "$pkgdir" + line[h.start():]
        out.append(line)
    return "\n".join(out)


def _grammars(text):
    """Termux's helper for tree-sitter grammars, an adaptation of Alpine's
    abuild-tree-sitter (tree-sitter-dev's), made Alpine's own again; its
    generate, which Alpine's leaves to tree-sitter itself, that call."""
    text = re.sub(r"\btermux-tree-sitter build\b", "abuild-tree-sitter build", text)
    text = re.sub(r"\btermux-tree-sitter install\b", 'DESTDIR="$pkgdir" PREFIX="$_prefix" abuild-tree-sitter install', text)
    return re.sub(r"\btermux-tree-sitter generate\b", "tree-sitter generate --abi=15 $([ ! -e src/grammar.json ] || echo src/grammar.json)", text)


def _source(text):
    """Termux's source folder by its place beside the build folder, ../src/
    (freetype's), as the recipe's own; not after a cd of the step's own, from
    where it is another."""
    if re.search(r"(?m)(?:^|[;&|({]|\bdo\b|\bthen\b)[ \t]*(?:cd|pushd)[ \t]", text):
        return text
    return re.sub(r"(?<![\w./$}\"'])\.\./src/", "$TERMUX_PKG_SRCDIR/", text)


def rename(text, install=False):
    text = _source(text)
    # a folded library's part is the one library's, which every package
    # links already (header.FOLDED): its own link flag goes
    for lib in [*header.FOLDED, *(l for l in header.LEFT_OUT if l.startswith("lib"))]:
        text = re.sub(r"[ \t]*-l" + re.escape(lib[3:]) + r"\b", "", text)
    # every library is versioned as on Linux, the builder's meson for each
    # build (host-meson.sh), so Termux's switch for one recipe goes
    text = re.sub(r"(?m)^[ \t]*export TERMUX_MESON_ENABLE_SOVERSION=1[ \t]*;?[ \t]*\n?", "", text)
    for a, b in _ALL:
        text = _sub_name(text, a, b)
    for a, b in COMMANDS.items():
        text = re.sub(r"\b" + a + r"\b", b, text)
    # a path into the prefix a build step reads stands as it is: a room has
    # the sysroot at the root's own path (room.sh)
    if install:
        # Lua's Makefile has no DESTDIR: the folders it installs into are named
        text = re.sub(r'\b(INSTALL_[A-Z]+=")(\$_prefix)', r"\1$pkgdir\2", _dest(text))
    return _grammars(text)


def used_defined(text):
    """Which of DEFINED a text uses."""
    return [k for k in DEFINED if re.search(r"\$\{?" + k + r"\b", text)]


def left(text):
    """Termux's names and commands still in a text's code, comments aside."""
    text = re.sub(r"(?m)^\s*#.*$|^\s*: # termux_setup_\w+:.*$", "", text)
    # a placeholder token a recipe fills in a file, or a C macro's name
    text = re.sub(r"@TERMUX_\w+@|-DTERMUX_\w+", "", text)
    return sorted(set(re.findall(r"\bTERMUX_\w+", text)) | set(re.findall(r"\btermux_\w+", text)))


def unplace(value):
    """A value read with placeholders: @@NAME@@ becomes the layout's ${...}."""
    def one(m):
        n = m.group(1)
        b = {**PATHS, **SUBDIRS, **OTHER}.get(n)
        if b and b.startswith("\x02"):
            return m.group(0)
        return "${" + b + "}" if b else m.group(0)
    return re.sub(r"@@(\w+)@@", one, value)
