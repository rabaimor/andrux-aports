#!/usr/bin/env python3
"""alpine.py NAME... : a recipe of Alpine's as a recipe of the tree, a draft to
be read and finished by hand; from Alpine's main, else its community, else its
testing, or from the one named, as in community/NAME.

Fetches the APKBUILD and every file it names from Alpine's aports into
main/NAME, or from CACHE/NAME where it lies already, then rewrites the
APKBUILD: layout.sh sourced, the layout's folders in place of /usr, /etc, /var
and /run (full paths up to the end of package(), where _reroot moves the files,
paths under the root in the split functions after it), Alpine's three
architectures, no check, no -dbg and -openrc, makedepends told apart into what
runs on the build machine and what is built against.

Prints what is left to a reader: names of makedepends no package or recipe
here gives, files of OpenRC's, lines that still name a folder of Alpine's.
From the environment: REPO, the folder of built packages, for the first; OUT,
a folder for the drafts in place of main/, as one beside a running build.
"""
import os, re, sys, urllib.error, urllib.request

URL = "https://gitlab.alpinelinux.org/alpine/aports/-/raw/master"
CACHE = os.environ.get("CACHE", "/tmp/alp")
REPO = os.environ.get("REPO", "")
here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
tree = os.environ.get("OUT") or os.path.join(here, "main")

# what a recipe names to run it as it builds
TOOLS = set("""abuild asciidoc asciidoctor autoconf autoconf-archive automake bash bc bison byacc cargo cargo-auditable
cbindgen cargo-c cmake coreutils diffutils docbook-xml docbook-xsl docbook-xsl-nons docbook2x doxygen file findutils flex
gawk gettext gettext-tiny gi-docgen git go gperf graphviz grep groff gtk-doc help2man intltool itstool libtool libxslt lua5.4 m4
meson mandoc nasm ninja ninja-build pandoc patch patchelf perl pkgconf po4a python3 rust samurai scdoc sed sphinx swig tar texinfo unzip
vala wayland-protocols xmlto xz yasm zip""".split())
# headers and libraries bionic, the NDK and the compat library have in themselves
OURS = set("linux-headers musl-dev libc-dev musl-fts-dev musl-obstack-dev libexecinfo-dev bsd-compat-headers".split())
# and what no package here is built against: gettext's libintl, the compat
# library reading the translations; login records, which Android keeps none of;
# NUMA, which no phone has
ABSENT = set("libintl musl-libintl utmps-dev numactl-dev".split())
SPLITS_OUT = re.compile(r"(?<!\S)\S*-(?:dbg|openrc)(?::\S*)?(?!\S)")

# Alpine's folder -> the layout's key; longest first
FOLDERS = [("/usr/local", "LOCALDIR"), ("/usr/bin", "BINDIR"), ("/usr/sbin", "SBINDIR"), ("/usr/libexec", "LIBEXECDIR"),
           ("/usr/lib", "LIBDIR"), ("/usr/share", "DATADIR"), ("/usr/include", "INCLUDE"), ("/usr", "PREFIX"),
           ("/sbin", "SBINDIR"), ("/bin", "BINDIR"), ("/lib", "LIBDIR"), ("/etc", "SYSCONFDIR"), ("/var", "LOCALSTATEDIR"),
           ("/run", "RUNSTATEDIR"), ("/tmp", "TEMPDIR")]
FULL = {"LOCALDIR": "$_ROOT/$_LOCALDIR", "BINDIR": "$_bindir", "SBINDIR": "$_sbindir", "LIBEXECDIR": "$_libexecdir",
        "LIBDIR": "$_libdir", "DATADIR": "$_datadir", "INCLUDE": "$_includedir", "PREFIX": "$_prefix",
        "SYSCONFDIR": "$_sysconfdir", "LOCALSTATEDIR": "$_localstatedir", "RUNSTATEDIR": "$_rundir", "TEMPDIR": "$_tmpdir"}


def get(area, name, f):
    p = os.path.join(CACHE, name, f)
    if not os.path.exists(p):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with urllib.request.urlopen(f"{URL}/{area}/{name}/{f}") as r, open(p, "wb") as o:
            o.write(r.read())
    return open(p, "rb").read()


def under(key):
    return "$_PREFIX/include" if key == "INCLUDE" else "$_" + key


def folders(line, full):
    """Alpine's folders in a line made the layout's: full paths, or under the root."""
    for alp, key in FOLDERS:
        new = FULL[key] if full else under(key)
        # behind a folder of the package's: "$pkgdir"/usr/bin, $subpkgdir/etc
        line = re.sub(r'"(\$(?:sub)?pkgdir)"' + re.escape(alp) + r"(?![\w.-])",
                      lambda m: f'"{m[1]}{"" if full else "/"}{new}"', line)
        line = re.sub(r"(\$(?:sub)?pkgdir)" + re.escape(alp) + r"(?![\w.-])",
                      lambda m: f'{m[1]}{"" if full else "/"}{new}', line)
        if full:
            # an option's or a word's own path
            line = re.sub(r"(?<![\w}\"/.-])" + re.escape(alp) + r"(?![\w.-])", lambda m: new, line)
            line = re.sub(r'(?<=[=\s(]")' + re.escape(alp) + r"(?![\w.-])", lambda m: new, line)
        else:
            # amove usr/bin: no leading slash
            line = re.sub(r"(?<![\w}\"/$.-])" + re.escape(alp[1:]) + r"(?=[/\s\"]|$)", lambda m: new, line)
    return line


def given():
    """The names the recipes of main/ give, built or not."""
    out = set()
    for n in os.listdir(os.path.join(here, "main")):
        p = os.path.join(here, "main", n, "APKBUILD")
        if os.path.exists(p):
            t = open(p, errors="replace").read()
            name = (re.search(r'(?m)^pkgname="?([^"\s]+)', t) or ["", n])[1]
            subs = [w.split(":")[0] for m in re.findall(r'(?ms)^\s*subpackages="([^"]*)"', t) for w in m.split()]
            out |= {name} | {re.sub(r"\$\{?pkgname\}?", name, s) for s in subs}
    return out


def values(text, var):
    m = re.search(rf'(?m)^{var}="([^"]*)"', text)
    return m[1].split() if m else []


def translate(area, name):
    t = get(area, name, "APKBUILD").decode()
    out = os.path.join(tree, name)
    os.makedirs(out, exist_ok=True)
    ver = re.search(r"(?m)^pkgver=(\S+)", t)[1]
    note = []
    t = re.sub(r"(?m)^(# (Contributor|Maintainer):|maintainer=).*\n", "", t)
    t = re.sub(r"(?m)^# secfixes:\n(#.*\n)*", "", t)
    t = re.sub(r"(?ms)^check\(\) \{\n.*?^\}\n\n?", "", t)
    t = re.sub(r'(?m)^checkdepends="[^"]*"\n', "", t)
    t = re.sub(r"(?m)^pkgrel=.*", "pkgrel=0", t)
    t = re.sub(r'(?m)^arch="(?!noarch)[^"]*".*', 'arch="aarch64 armv7 x86_64"', t)
    if re.search(r'(?m)^options="', t):
        t = re.sub(r'(?m)^options="([^"]*)".*', lambda m: 'options="' + " ".join(dict.fromkeys(["!check"] + [o for o in m[1].split() if o != "$options"])) + '"', t, count=1)
    else:
        t = re.sub(r'(?m)^(arch="[^"]*")\n', r'\1\noptions="!check"\n', t, count=1)
    t = re.sub(r'(?ms)^(\s*subpackages=")([^"]*)(")', lambda m: m[1] + SPLITS_OUT.sub("", m[2]) + m[3], t)
    t = re.sub(r"(?ms)^\w*openrc\(\) \{\n.*?^\}\n\n?", "", t)
    t = re.sub(r'(?m)^\t+\n', "", t)
    # makedepends: what runs here, and what is built against
    deps = [x for d in values(t, "makedepends") for x in (("meson", "ninja") if d == "muon" else ("gettext",) if d == "gettext-dev" else (d,))]
    split = re.search(r'(?m)^makedepends_(build|host)=', t)
    if deps and not split:
        run = [d for d in deps if d in TOOLS or (d.startswith("py3-") and not d.endswith("-dev"))]
        host = [d for d in deps if d not in run and d not in OURS | ABSENT]
        t = re.sub(r'(?m)^makedepends="[^"]*"', lambda m: f'makedepends_build="{" ".join(run)}"\nmakedepends_host="{" ".join(host)}"', t, count=1)
        t = t.replace('makedepends="$makedepends ', 'makedepends_host="$makedepends_host ')
        have = given() | {re.sub(r"-[0-9][^-]*-r\d+\.apk$", "", f) for f in os.listdir(REPO)} if REPO else given()
        for d in host:
            d = re.split("[=<>~]", d)[0]
            if d[0] not in "$!" and d not in have:
                note.append(f"makedepends: {d} is no package here yet")
    # the code: full paths up to the end of package(), under the root after it
    lines, fn, before, var = [], None, True, False
    for l in t.split("\n"):
        m = re.match(r"([A-Za-z_]\w*)\(\) *\{", l)
        if m:
            fn = m[1]
        if fn and not l.startswith("#"):
            l = folders(l, before)
        elif l.startswith("triggers="):
            l = re.sub(r"(?<=[=:])/(?=[a-z])", "/", folders(re.sub(r"(?<=[=:])/(?=[a-z])", "", l), False)).replace("=$_", "=/$_").replace(":$_", ":/$_")
        elif l.startswith("ldpath="):
            l = l.replace('"/usr/lib', '"/$_LIBDIR')
        elif var or re.match(r'_\w+=', l):
            # a value may run over several lines
            var = '"' not in l if var else l.count('"') == 1
            l = folders(l, True)
        lines.append(l)
        if l == "}":
            if fn == "package":
                before = False
                lines[-1:] = ["\t_shebangs", "\t_manpages", "\t_reroot", "}"]
            fn = None
    t = "\n".join(lines)
    t = re.sub(r'(?m)^\tif \[ "\$CBUILD" != "\$CHOST" \]; then\n\t\tCMAKE_CROSSOPTS=.*\n\tfi\n', "", t)
    t = re.sub(r" *\$\{?CMAKE_CROSSOPTS\}?", "", t)
    t = re.sub(r"(-DCMAKE_INSTALL_LIBDIR=)lib\b", r'\1"$_libsubdir"', t)
    t = re.sub(r"(--[a-z]+dir=|--prefix=|-D\w+=)(\$_\w+(?:/[\w./-]*)?)(?=[\s\\]|$)", r'\1"\2"', t)
    t = re.sub(r'(?m)^(\t+)--prefix="\$_prefix"( \\)$', r'\1--prefix="$_prefix"\2\n\1--sbindir="$_sbindir"\2\n\1--libdir="$_libdir"\2\n\1--libexecdir="$_libexecdir"\2', t, count=1) if "./configure" in t or "configure \\" in t else t
    for k in ("sbindir", "libdir", "libexecdir"):   # Alpine's own line for it, now the second
        ls = [m for m in re.finditer(rf"(?m)^\t+--{k}=\S+ \\\n", t)]
        for m in reversed(ls[1:]):
            t = t[:m.start()] + t[m.end():]
    # no link-time optimisation here, and cmake3.5 is a helper of Alpine's
    t = re.sub(r"(?m)^\t+-Db_lto=true \\\n", "", t)
    t = re.sub(r" ?-flto(=auto)?( -ffat-lto-objects)?| -ffat-lto-objects| -Db_lto=\S+", "", t)
    # cargo builds for the phone, into a folder by the target's name
    t = re.sub(r"\bcargo auditable ", "cargo ", t)
    t = re.sub(r'--target="?\$CTARGET"?', '--target "$CARGO_TARGET_NAME"', t)
    t = re.sub(r"(?m)^(\t.*\bcargo (?:build|cbuild|cinstall|install|rustc))\b(?!.*--target)", r'\1 --target "$CARGO_TARGET_NAME"', t)
    t = re.sub(r"\btarget/release\b", "target/$CARGO_TARGET_NAME/release", t)
    t = re.sub(r'(?m)^\t+(export )?(CFLAGS="\$CFLAGS"|CXXFLAGS="\$CXXFLAGS"|CPPFLAGS="\$CPPFLAGS")( \\)?\n', "", t)
    # Alpine's flag for a small program is -Os, the builder's -Oz
    t = t.replace("FLAGS/-Os/", "FLAGS/-Oz/").replace("FLAGS//-Os/", "FLAGS//-Oz/")
    t = re.sub(r"\bcmake3\.5\b", "cmake -DCMAKE_POLICY_VERSION_MINIMUM=3.5", t)
    t = t.replace('python3 -m installer -d "$pkgdir" ', 'python3 -m installer -d "$pkgdir" --prefix "$_prefix" ')
    # muon, a small meson, is meson here
    t = re.sub(r"(?ms)^\tabuild-muon( \\\n.*?)\n\t\t(\S+) \.$", r"\tabuild-meson\1\n\t\t. \2", t)
    t = re.sub(r"\bmuon -C (\S+) install\b", r"meson install --no-rebuild -C \1", t)
    t = re.sub(r'"?\$\(want_check && echo ([\w-]+) \|\| echo ([\w-]+)\)"?', r"\2", t)
    t = re.sub(r"\n\n\n+", "\n\n", t)
    head = (f"# {name}: by hand, Alpine's recipe ({area}/{name}), the layout's folders in\n"
            '# place of /usr and /etc.\n. "$startdir/../layout.sh"\n')
    t = head + t.lstrip("\n")
    # the files it names
    files = [s for s in re.findall(r"(?m)^\s*(\S+)$", (re.search(r'(?ms)^source="(.*?)"', t) or [0, ""])[1]) if "://" not in s and "$" not in s]
    files += [f.replace("$pkgname", name) for v in ("install",) for f in values(t, v)]
    files += [x.split("=")[0].replace("$pkgname", name) for x in values(t, "triggers")]
    for f in files:
        f = f.replace("$pkgver", ver)
        if re.search(r"\.(initd|confd)$", f):
            note.append(f"OpenRC's {f}: a dinit service in its place, or none")
            t = re.sub(rf"(?m)^\s*{re.escape(f)}\n", "", t)
            t = re.sub(rf"(?m)^[0-9a-f]{{128}}  {re.escape(f)}\n", "", t)
            continue
        try:
            open(os.path.join(out, f), "wb").write(get(area, name, f))
        except OSError as e:
            note.append(f"{f}: {e}")
        if re.search(r"\.(pre|post)-|\.trigger$", f):
            note.append(f"{f}: a script for {f}.in and _render")
    for i, l in enumerate(t.split("\n"), 1):
        if re.search(r"(?<![\w$}\"/.])/(usr|etc|var|run|bin|sbin|lib|tmp)\b", l) and not l.startswith("#") and "://" not in l:
            note.append(f"line {i} still names a folder: {l.strip()[:110]}")
        if re.search(r'\brm\b.*(_libexecdir"?/?|_LIBEXECDIR/?|_sbindir"?/?|_SBINDIR/?)$', l):
            note.append(f"line {i}: the layout may have that folder and another one in one: {l.strip()[:110]}")
        if re.search(r"'[^']*\$_[^']*'", l):
            note.append(f"line {i}: a folder in single quotes: {l.strip()[:110]}")
        if re.search(r"(\.initd|\.confd|-flto|\blto\b|subpackages_has|want_check|--build-type)", l) and not l.startswith("#"):
            note.append(f"line {i} to look at: {l.strip()[:110]}")
    open(os.path.join(out, "APKBUILD"), "w").write(t)
    print(f"== {name} {ver}: {out}")
    for n in note:
        print("  ", n)


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"):
        sys.exit(__doc__)
    for a in sys.argv[1:]:
        for area in [a.split("/")[0]] if "/" in a else ["main", "community", "testing"]:
            try:
                get(area, a.split("/")[-1], "APKBUILD")
            except urllib.error.HTTPError:
                continue
            translate(area, a.split("/")[-1])
            break
        else:
            print(f"== {a}: Alpine has none")
