"""header.py: a recipe's values as an APKBUILD's variables.

version(v): Termux's version string to apk's (pkgver, and _ver when the
upstream string differs and source URLs need it), or None when no apk form
exists. deps(s): a Termux dependency list as apk names, an alternative's
first choice kept, as Termux's own pacman output does. subpackages(...):
which of abuild's splits a package gets, from what the seed's own package
of the same name held: -dev for headers, pkg-config, .so links and the
rest abuild's default_dev moves; -doc for documentation; -static only where
the seed shipped one, since static archives are dropped unless a recipe
opts in (12-15). abuild stops on an empty split, so nothing is guessed.
"""
import os, re

APK_VER = re.compile(r"^[0-9]+(\.[0-9]+)*[a-z]?(_(alpha|beta|pre|rc|cvs|svn|git|hg|p)[0-9]*)*$")


def version(v):
    """(pkgver, upstream string or None, note or None); pkgver None: no form."""
    note = None
    up = v
    if re.match(r"^\d+:", v):
        v = v.split(":", 1)[1]
        note = "Termux's epoch dropped: apk has none"
    if "+really" in v:      # Termux's downgrade trick: the real version follows
        v = v.split("+really", 1)[1]
        note = (note + "; " if note else "") + "Termux's +really dropped: the real version kept"
    if APK_VER.match(v):
        return v, (up if up != v and ":" not in up and "+really" not in up else None), note
    tries = [
        v.replace("~", "_"),
        re.sub(r"(\d)p(\d+)$", r"\1_p\2", v),              # 10.6p2: OpenBSD's patch level
        re.sub(r"[.-](alpha|beta|pre|rc)\.?(\d*)$", r"_\1\2", v),
        re.sub(r"-(\d+)$", r"_p\1", v),
        re.sub(r"[-+~]", ".", v),
        re.sub(r"^[A-Za-z]+", "", v),
        re.sub(r"[-+~]", ".", re.sub(r"^[A-Za-z]+", "", v)),
    ]
    for t in tries:
        if APK_VER.match(t):
            return t, v, note
    return None, v, note


# Termux's package name -> Alpine's, where andrux ships Alpine's package in
# its place (his decision of 12-16 07:34, Alpine's names); all.py skips the
# Termux recipe of each, its Alpine-made recipe living in main/ by hand
ALPINE = {"pkg-config": "pkgconf",
          # ncurses by hand as Alpine's (main/ncurses): Termux's two splits
          # are Alpine's libraries' meta package and the main package
          "ncurses-ui-libs": "ncurses-libs", "ncurses-utils": "ncurses",
          # bzip2 by hand as Alpine's, whose library package is libbz2 too
          "libbz2": "libbz2",
          # x264 by hand as Alpine's, the library its -libs
          "libx264": "x264-libs",
          # sqlite by hand as Alpine's, the library its -libs
          "libsqlite": "sqlite-libs",
          # python3 by hand as Alpine's
          "python": "python3", "python-pip": "py3-pip",
          # by hand as Alpine's: mpfr4, nettle, file with its libmagic, cairo, icu
          "libmpfr": "mpfr4", "libnettle": "nettle", "libcairo": "cairo", "libicu": "icu-libs",
          # openssl by hand as Alpine's, whose program is the package itself
          "openssl-tool": "openssl"}
# the -dev of such a package where it is not its own name with -dev; none
# where Alpine's has none (xcb-proto, read by programs as they build)
ALPINE_DEV = {"libbz2": "bzip2-dev", "ncurses-libs": "ncurses-dev", "x264-libs": "x264-dev", "sqlite-libs": "sqlite-dev", "xcb-proto": None,
              "mpfr4": "mpfr-dev", "nettle": "nettle-dev", "libmagic": "file-dev", "cairo": "cairo-dev", "icu-libs": "icu-dev",
              # util-linux by hand as Alpine's: its five libraries' headers in one
              **{lib: "util-linux-dev" for lib in ("libblkid", "libfdisk", "libmount", "libsmartcols", "libuuid")}}
# where a grammar's queries lie, when not in its queries folder, as Alpine's
# recipe of each names it to abuild-tree-sitter (-q)
QUERIES = {"tree-sitter-query": "queries/query", "tree-sitter-vim": "queries/vim", "tree-sitter-vimdoc": "queries/vimdoc",
           "tree-sitter-xml": "xml/queries"}
# Termux's patches that give one recipe's library its version, or take it
# away, which linux-sonames.sh now gives every library (2026-12-20)
PATCHES_OUT = {"liblzma": {"configure.patch"}, "libx11": {"src-CrGlCur.c.patch"},
               # setlocale, mblen, nl_langinfo and AT_EACCESS, which the compat
               # library gives as Linux has them
               "gawk": {"fix-locale.patch"}, "grep": {"fix-locale.patch"}, "sed": {"fix-locale.patch"},
               "imlib2": {"0000-fix-mblen.patch"}, "libv4l": {"lib-libv4l2-meson.build.patch"}, "procps": {"langinfo.patch"},
               # strace for another user, which Termux has none of
               "strace": {"strace.c.patch", "xlat-faccessat_flags.h.patch"}}
# Termux's packages whose part Android forces lives in the one library,
# libbionic-compat, which every package links (his word of 12-19 17:47, "one
# library and one coretools"; the head's call (b), 21:4x): dropped from every
# dependency list, abuild tracing so:libbionic-compat.so where a package uses
# it; all.py skips their recipes as folded
FOLDED = {lib: "libbionic-compat" for lib in ("libandroid-support", "libandroid-glob", "libandroid-spawn", "libandroid-utimes", "libandroid-execinfo", "libandroid-complex-math", "libandroid-wordexp", "libandroid-posix-semaphore")}
# Termux's own plumbing, no upstream software: what andrux has in its place
# (the head's yes of 12-19 23:4x); all.py leaves their recipes out, and a
# dependency on one is dropped
LEFT_OUT = {
    "root-repo": "Termux's apt source: apk's repositories in its place",
    "tur-repo": "Termux's apt source: apk's repositories in its place",
    "x11-repo": "Termux's apt source: apk's repositories in its place",
    "termux-keyring": "Termux's apt keys: apk's keys package in its place",
    "termux-auth": "Termux's app login: andrux's real users and stock login in its place",
    "command-not-found": "Termux's package-name database: Alpine ships none",
    # the emulations of System V IPC, which Android's kernels are built
    # without (CONFIG_SYSVIPC, measured on the a53 12-19 23:0x): a program
    # takes its POSIX way, /dev/shm, or has none
    "libandroid-shmem": "System V shared memory: no Android kernel has it",
    "libandroid-sysv-semaphore": "System V semaphores: no Android kernel has them",
}


# Termux's answers to a configure script that hold on Termux alone: no to
# what libbionic-compat gives at every level (GIVEN), and by recipe no to
# what a system with users of its own and root has, or to a call bionic has
# had since before API 24
def given():
    """Every call the compat library gives and every header that declares one,
    by its table, as a configure script's answers name them."""
    names, heads = set(), set()
    with open(os.path.join(os.environ["COMPAT_SRC"], "calls.tsv")) as f:
        for line in f:
            if line.strip() and line[0] != "#":
                call, header = line.split("\t")[:2]
                names.add(call)
                heads.add(re.sub(r"\W", "_", header))
    return sorted(names | heads - {"_"})


GIVEN = given()
ANSWERS_OUT = {"libunbound": ("chown", "chroot", "getpwnam"), "libunistring": ("uselocale",), "nano": ("pwd_h",)}


def answers(name, text):
    """A recipe's configure arguments without those answers, and without a
    build machine's program by its path, or by nothing where the machine
    that read the recipe had none: cmake finds it by its name."""
    out = "|".join((*GIVEN, *ANSWERS_OUT.get(name, ())))
    text = re.sub(r"[ \t]*\bac_cv_(?:func|have_decl|header)_(?:" + out + r")=no\b", "", text)
    return re.sub(r"[ \t]*-D\w+_EXECUTABLE(?::\w+)?=(?:/usr/bin/[\w.]+)?(?=[ \"']|$)", "", text)


def folded(name):
    """A folded library or one of its splits, as a dependency names them."""
    return re.sub(r"-(dev|static)$", "", name) in FOLDED


def deps(s):
    out = []
    for item in (s or "").split(","):
        item = item.strip()
        if not item:
            continue
        item = item.split("|")[0].strip()
        m = re.match(r"([^\s(]+)\s*(?:\(\s*([<>=]+)\s*([^)]+)\))?", item)
        name, op, ver = m.groups()
        if folded(name) or name in LEFT_OUT:
            continue
        name = ALPINE.get(name, name)
        # Debian's (= 1.2) names an upstream version, which apk's = never
        # matches, each package's own ending in its -r; ~ is that version, any -r
        op = {"<<": "<", ">>": ">", "=": "~"}.get(op, op)
        if op and ver:
            pv, _, _ = version(ver.strip())
            out.append(name + (op + pv if pv else ""))
        else:
            out.append(name)
    return list(dict.fromkeys(out))


def bare(dep):
    return re.split(r"[<>=~]", dep)[0]


DEV_DIRS = ("usr/include/", "usr/lib/pkgconfig/", "usr/share/pkgconfig/", "usr/share/aclocal/",
            "usr/share/gettext/", "usr/share/vala/vapi/", "usr/lib/cmake/", "usr/share/cmake/")
DOC_DIRS = ("usr/share/doc/", "usr/share/man/", "usr/share/info/", "usr/share/html/",
            "usr/share/sgml/", "usr/share/licenses/", "usr/share/gtk-doc/", "usr/share/devhelp/")


def has_dev(files):
    s = set(files)
    # a .so beside its versioned file is the link default_dev moves
    versioned = {g[:g.index(".so.") + 3] for g in s if ".so." in g}
    links = any(re.match(r"usr/lib/[^/]*\.so$", f) and f in versioned for f in s)
    return links or any(f.startswith(DEV_DIRS) or "/include/" in f or re.match(r"usr/bin/[^/]*-config$", f)
                        or re.search(r"\.(a|prl)$", f) for f in files)


def has_doc(files):
    # licenses stay in the package: abuild's default_doc leaves them, and
    # share/doc/<name>/copyright alone is Termux's own copy of the licence
    return any(f.startswith(DOC_DIRS) and not f.startswith("usr/share/licenses/")
               and not _licence(f) for f in files)


def _licence(f):
    """Termux's copy of a licence, share/doc/<name>/LICENSE and kin."""
    return f.startswith("usr/share/doc/") and re.match(
        r"(copyright|licen[cs]e|copying|patents|notice|authors)", f.rsplit("/", 1)[-1], re.I) is not None


def measured(path):
    """{(package, split): False} from our own builds: a split abuild found
    empty, recorded by the trial runner, wins over the seed's file lists,
    which can hold other packages' files (libaom's held libllvm's)."""
    out = {}
    if path and os.path.exists(path):
        for line in open(path):
            p = line.split()
            if len(p) >= 2 and not line.startswith("#"):
                out[(p[0], p[1])] = False
    return out


def subpackages(name, termux_subs, seed, empty=None):
    """The split list: Termux's own first, so they take their files before
    abuild's default splits look; then -static, -dev, -doc as the seed's
    package of this name shows them."""
    out = [s for s in termux_subs]
    files = seed.get(name)
    notes = []
    if files is None:
        notes.append("no seed package of this name: no -dev or -doc split")
        return out, notes
    empty = empty or {}
    want = [("-static", name + "-static" in seed), ("-dev", has_dev(files)), ("-doc", has_doc(files))]
    for suffix, yes in want:
        s = name + suffix
        if yes and s not in out:
            if (name, s) in empty:
                notes.append(f"{s}: empty in our own build, left out")
            else:
                out.append(s)
    return out, notes


def build_deps(names, seed, owner):
    """Packages to build against: each dependency, and its -dev where the
    seed's package held development files that our -dev split takes.
    owner maps a subpackage name to its recipe; a Termux subpackage keeps
    its own headers, so it never gets a -dev, but one of a recipe made by
    hand as Alpine's does, by ALPINE_DEV."""
    out = []
    for d in names:
        b = bare(d)
        out.append(d)
        # a grammar has none, as Alpine's, nor has a split of archives
        if b.startswith("tree-sitter-") or b.endswith("-static"):
            continue
        if b in ALPINE_DEV or owner.get(b, b) == b and has_dev(seed.get(b, [])):
            out.append(ALPINE_DEV.get(b, b + "-dev"))
    return list(dict.fromkeys(d for d in out if d))


def q(s):
    """A value in double quotes, its own $ kept, quotes and backticks escaped."""
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("`", "\\`") + '"'


def wrap(name, items):
    """name="a b c", one item a line when long, as Alpine's APKBUILDs."""
    items = [i for i in items if i]
    if not items:
        return None
    one = f'{name}="' + " ".join(items) + '"'
    if len(one) <= 78:
        return one
    return f'{name}="\n\t' + "\n\t".join(items) + '\n\t"'
