"""source.py: a recipe's sources in abuild's form, checked by Termux's sums.

The seed's builder already fetched every source of the recipes it built,
each checked by Termux's sha256, into its cache (CACHE, a folder holding
<recipe>/cache/<file>). Here each cached file is checked again against
Termux's sha256 and its sha512 taken for abuild's sha512sums, so nothing
is fetched and nothing is trusted unchecked; the archive's own listing
gives the source folder's name (builddir) and which build system it holds.
A source not in the cache keeps an empty sum: abuild checksum makes it
after a fetch, the sha256 checked by hand first.
"""
import hashlib, os, re, subprocess, tarfile, zipfile


def urls(V):
    u = V.get("TERMUX_PKG_SRCURL", [])
    return u if isinstance(u, list) else ([u] if u else [])


def sha256s(V):
    s = V.get("TERMUX_PKG_SHA256", [])
    return s if isinstance(s, list) else ([s] if s else [])


def cached(cache, name, url):
    if not cache:
        return None
    f = os.path.join(cache, name, "cache", url.rsplit("/", 1)[-1])
    return f if os.path.isfile(f) else None


def digest(path, algo):
    h = hashlib.new(algo)
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def listing(f):
    """Every name in an archive: a list cut short hides a build system
    without a word (libdb's configure is its 5671st name)."""
    if zipfile.is_zipfile(f):
        return zipfile.ZipFile(f).namelist()
    try:
        with tarfile.open(f, "r|*") as t:
            out = [m.name for m in t]
    except tarfile.TarError:      # .tar.lz and kin Python cannot read: bsdtar can
        r = subprocess.run(["bsdtar", "-tf", f], capture_output=True, text=True)
        out = r.stdout.splitlines() if r.returncode == 0 else []
        if not out:
            raise
    return out


def srctop(names):
    if not names:
        return None
    tops = {re.sub(r"^(\./)+", "", x).split("/")[0] for x in names if x.strip("./")}
    # a Mac's archive holds a ._ twin of each file (djvulibre's)
    tops = {t for t in tops if not t.startswith("._")}
    return tops.pop() if len(tops) == 1 else None


def detect(names, top):
    if names is None:
        return None
    names = {x[2:] if x.startswith("./") else x for x in names}
    p = (top + "/") if top else ""
    has = lambda x: (p + x) in names
    return {"configure": has("configure"), "configure.ac": has("configure.ac") or has("configure.in") or has("configure.ac.in"),
            "cmake": has("CMakeLists.txt"), "meson": has("meson.build"), "cargo": has("Cargo.toml"),
            "cabal": any(n.startswith(p) and n.endswith(".cabal") and n.count("/") == p.count("/") for n in names),
            "python": has("setup.py") or has("pyproject.toml"),
            "makefile": has("Makefile") or has("makefile") or has("GNUmakefile")}


ARCHIVE = (".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tar.lz", ".tar.lzma", ".tar.xz", ".tar.zst", ".zip")
MAGIC = [(b"\x1f\x8b", ".tar.gz"), (b"BZh", ".tar.bz2"), (b"\xfd7zXZ", ".tar.xz"), (b"(\xb5/\xfd", ".tar.zst"),
         (b"LZIP", ".tar.lz"), (b"PK\x03\x04", ".zip")]


def kind(path):
    """An archive's extension by its first bytes, for a file whose name has
    none (sourceforge's .../download): abuild unpacks by the name alone."""
    with open(path, "rb") as f:
        head = f.read(512)
    for magic, ext in MAGIC:
        if head.startswith(magic):
            return ext
    return ".tar" if head[257:262] == b"ustar" else None


def entries(name, ver, us, varname, cache=None):
    """(the source= entries, the files' real names): each URL with the
    version made $pkgver (or $_ver), named <name>-... when its own name
    does not say which package it is, since abuild's download folder is
    shared by every recipe."""
    out, real = [], []
    for u in us:
        base = u.rsplit("/", 1)[-1]
        fname = base if name.lower() in base.lower() else f"{name}-{base}"
        c = cached(cache, name, u)
        if not base.endswith(ARCHIVE) and c and kind(c):
            fname = f"{name}-{ver}{kind(c)}"
        tmpl_u, tmpl_f = u, fname
        if ver and (len(ver) >= 3 or "." in ver):
            tmpl_u = u.replace(ver, "$" + varname)
            tmpl_f = fname.replace(ver, "$" + varname)
        out.append(tmpl_u if fname == base else f"{tmpl_f}::{tmpl_u}")
        real.append(fname)
    return out, real


def sums(name, us, s256, real, cache):
    """sha512 per source file, Termux's sha256 checked first; (sums, notes,
    refusals)."""
    out, notes, bad = [], [], []
    for u, want, fname in zip(us, s256 + [None] * len(us), real):
        f = cached(cache, name, u)
        if not f:
            notes.append(f"{fname}: not in the seed's cache, sum by abuild checksum after a fetch")
            out.append(None)
            continue
        if want and want != "SKIP_CHECKSUM" and digest(f, "sha256") != want:
            bad.append(f"{fname}: the cached file fails Termux's sha256")
            out.append(None)
            continue
        out.append((digest(f, "sha512"), fname, f))
    return out, notes, bad
