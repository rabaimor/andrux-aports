#!/usr/bin/env python3
"""convert.py RECIPE OUT: one Termux recipe to one APKBUILD, in OUT.

The recipe is read by bash as Termux's builder reads it (read.py), for
each of andrux's three architectures; its values become the APKBUILD's
(header.py), its steps abuild's functions (steps.py), Termux's names the
layout's (names.py), its sources abuild's checked by Termux's sums
(source.py); every x+=y becomes x="${x}"y (ashfix.py); then the loud check
(check.py) runs on the result. Its files beside build.sh are copied. OUT
gets the APKBUILD; the report, returned and printed as JSON, gives the
class, clean, rewritten or refused, and every reason. A refused recipe is written all the same, for the hand.

From the environment: SEED_FILES, the seed's pacman files database (what
each seed package held); SPLITS, converter/splits.tsv, the splits our own
builds found empty; CACHE, the seed's per-recipe source cache; and
BUSYBOX for the check. Holds no path of its own.
"""
import json, os, re, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import read, header, names, steps, source, ashfix, check, moved

_SEED = None
# pkgrel.tsv: what a change on our side raised, by name and version
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "pkgrel.tsv")) as f:
    PKGREL = {tuple(l.split("\t")[:2]): l.split("\t")[2].strip() for l in f if l[0] != "#"}


def seed():
    global _SEED
    if _SEED is None:
        _SEED = read.seed_files(os.environ["SEED_FILES"])
    return _SEED


def arch_values(path):
    """The values per architecture; those that differ, by name."""
    per = {a: read.recipe(path, a) for a in read.ARCHES}
    V, F, cnf = per["aarch64"]
    differ = sorted(k for k in V if k.startswith("TERMUX_PKG_") and k != "TERMUX_PKG_SHA256"
                    and any(per[a][0].get(k) != V[k] for a in per))
    excluded = set((V.get("TERMUX_PKG_EXCLUDED_ARCHES") or "").replace(",", " ").split())
    arches = [a for a, (t, _) in read.ARCHES.items() if t not in excluded]
    return V, F, cnf, differ, arches, per


def main(recipe, out, owner=None):
    recipe = os.path.abspath(recipe)
    name = os.path.basename(recipe)
    hand, notes = [], []
    V, F, cnf, differ, arches, per = arch_values(recipe)
    if cnf:
        hand.append("unknown commands at the top level: " + ", ".join(cnf))
    for k in differ:
        if k in ("TERMUX_PKG_EXCLUDED_ARCHES",):
            continue
        hand.append(f"{k} differs per architecture")

    ver = V.get("TERMUX_PKG_VERSION", "")
    if isinstance(ver, list):
        hand.append("several versions, one per source: an array")
        ver = ver[0]
    pkgver, upstream, vnote = header.version(ver)
    if vnote:
        notes.append(vnote)
    if pkgver is None:
        hand.append(f"version {ver!r} has no apk form")
        pkgver = "0"
    varname = "_ver" if upstream else "pkgver"
    rel = V.get("TERMUX_PKG_REVISION", "0")
    pkgrel = PKGREL.get((name, pkgver)) or (rel if rel.isdigit() else "0")

    us = source.urls(V)
    if any(u.startswith("git+") for u in us):
        hand.append("a git source: abuild fetches archives only")
    if any(per[a][0].get("TERMUX_PKG_SRCURL") != V.get("TERMUX_PKG_SRCURL") for a in per):
        hand.append("sources differ per architecture")
    if len(us) > 1:
        notes.append("several sources: abuild unpacks each into srcdir; Termux's places checked by hand")
    cache = os.environ.get("CACHE", "")
    first = source.cached(cache, name, us[0]) if us else None
    names_ = None
    if first:
        try:
            names_ = source.listing(first)
        except Exception:
            notes.append("the first source is no archive read here")
    top = source.srctop(names_)
    bsys = source.detect(names_, top)
    # a step can move the source folder (liblz4's build/cmake): its build
    # system is the one found there
    at = moved.folder(F, V.get("TERMUX_PKG_BUILD_IN_SRC") == "true")
    if at and names_ is not None:
        bsys = source.detect(names_, (top + "/" if top else "") + at)
    if not us:
        bsys = {k: False for k in ("configure", "configure.ac", "cmake", "meson", "cargo", "cabal", "python")}

    # the recipe's files
    if os.path.isdir(out):
        shutil.rmtree(out)
    os.makedirs(out)
    files = sorted(f for f in os.listdir(recipe) if os.path.isfile(os.path.join(recipe, f))
                   and f != "build.sh" and not f.endswith(".subpackage.sh")
                   and f not in header.PATCHES_OUT.get(name, ()))
    for f in os.listdir(recipe):
        p = os.path.join(recipe, f)
        if os.path.isdir(p):
            shutil.copytree(p, os.path.join(out, f), symlinks=True)
            notes.append(f"folder {f}/ copied beside the APKBUILD, outside source=")
    for f in files:
        shutil.copy2(os.path.join(recipe, f), os.path.join(out, f))
        # what a patch does on Termux alone, it does here: no header of ours
        # says __TERMUX__
        if re.search(r"\.(patch\w*|diff)$", f):
            t = open(os.path.join(out, f), errors="surrogateescape").read()
            new = re.sub(r"^\+(\s*#\s*)ifdef\s+__TERMUX__", r"+\1if 1", t, flags=re.M)
            new = re.sub(r"^\+(\s*#\s*)ifndef\s+__TERMUX__", r"+\1if 0", new, flags=re.M)
            new = re.sub(r"defined(\s+__TERMUX__\b|\s*\(\s*__TERMUX__\s*\))", "1", new)
            # nor is there a library of Termux's for what the compat library gives
            folded = "|".join(x.removeprefix("lib") for x in header.FOLDED)
            new = re.sub(r"^(\+.*?)((?: -l(?:" + folded + r"))+)", r"\1", new, flags=re.M)
            if new != t:
                open(os.path.join(out, f), "w", errors="surrogateescape").write(new)
    patches = sorted(f for f in files if re.search(r"\.patch(32|64|\.ondevice)?$", f))
    for p in patches:
        left = set(re.findall(r"@TERMUX_\w+@", open(os.path.join(recipe, p), errors="replace").read()))
        left -= {"@TERMUX_PREFIX@", "@TERMUX_PREFIX_CLASSICAL@"}
        if left:
            hand.append(f"{p}: placeholders _patch does not fill: {', '.join(sorted(left))}")
    for f in ("postinst", "preinst", "prerm", "postrm", "triggers"):
        if f in files:
            hand.append(f"Debian script {f}: to be .{f} for apk by hand")
    if V.get("TERMUX_PKG_SERVICE_SCRIPT"):
        hand.append("a runit service: a dinit service by hand")

    # subpackages
    subs, tsubs = [], {}
    for s in sorted(f for f in os.listdir(recipe) if f.endswith(".subpackage.sh")):
        sn = s[:-len(".subpackage.sh")]
        tsubs[sn] = read.subpackage(os.path.join(recipe, s), name)
    sublist, snotes = header.subpackages(name, list(tsubs), seed(),
                                         header.measured(os.environ.get("SPLITS")))
    notes += snotes

    dep = header.deps(V.get("TERMUX_PKG_DEPENDS"))
    bdep = header.deps(V.get("TERMUX_PKG_BUILD_DEPENDS"))
    # never itself nor a package split off itself (util-linux's libsmartcols)
    own = {name, *tsubs}
    bdep = [d for d in bdep if header.bare(d) not in own]
    funcs, tools, h2, kind, nbr = steps.bodies(name, V, F, bsys, patches, files, [header.bare(d) for d in dep],
                                              static=name + "-static" in sublist)
    hand += h2
    # a tree-sitter grammar as Alpine's: the library's link, which a -dev
    # split would take, stays in its package, and Alpine's own meta package
    # brings every grammar at once
    grammar = "abuild-tree-sitter" in funcs
    if grammar:
        sublist = [s for s in sublist if s != name + "-dev"]
        if name in header.QUERIES:
            funcs = re.sub(r"(abuild-tree-sitter install\b[^\n]*)", r"\1 -q " + header.QUERIES[name], funcs)
    # and what its split packages need, as Termux's build order has it: they
    # are built with it (libelf's elfutils wants argp)
    sdep = [d for sv in tsubs.values() for d in header.deps(sv.get("TERMUX_SUBPKG_DEPENDS"))]
    mkhost = header.build_deps([d for d in dep + sdep if header.bare(d) not in own] + bdep, seed(), owner or {})

    L = [f"# {name}: converted from the seed's recipe (packages/{name}/build.sh) by converter/convert.py",
         '. "$startdir/../layout.sh"', f"pkgname={name}"]
    if upstream:
        L.append(f"_ver={header.q(upstream)}  # the upstream version; apk's form below")
    L += [f"pkgver={pkgver}", f"pkgrel={pkgrel}",
          "pkgdesc=" + header.q(V.get("TERMUX_PKG_DESCRIPTION", "").strip()),
          "url=" + header.q(V.get("TERMUX_PKG_HOMEPAGE", "")),
          'arch="noarch"' if V.get("TERMUX_PKG_PLATFORM_INDEPENDENT") == "true" else f'arch="{" ".join(arches)}"',
          "license=" + header.q(" AND ".join(x.strip() for x in V.get("TERMUX_PKG_LICENSE", "").split(",") if x.strip()))]
    # but with its own -dev or -static of old, which are its splits here
    conflicts = ["!" + c for c in map(header.bare, header.deps(V.get("TERMUX_PKG_CONFLICTS"))) if not c.startswith(name + "-")]
    for line in (header.wrap("depends", dep + conflicts), header.wrap("makedepends_build", tools),
                 header.wrap("makedepends_host", mkhost),
                 header.wrap("provides", header.deps(V.get("TERMUX_PKG_PROVIDES"))),
                 header.wrap("replaces", list(dict.fromkeys(header.bare(r) for r in header.deps(V.get("TERMUX_PKG_REPLACES"))
                                          if header.bare(r) not in (name + "-dev", name + "-static")))),
                 'install_if="tree-sitter-grammars"' if grammar else None,
                 header.wrap("subpackages", [f"{s}:{split_name(s)}" if s in tsubs else s.replace(name, "$pkgname", 1) for s in sublist])):
        if line:
            L.append(line)
    opts = ["!check"] + (["!strip"] if V.get("TERMUX_PKG_NO_STRIP") == "true" else [])
    L.append(f'options="{" ".join(opts)}"')
    rec = header.deps(V.get("TERMUX_PKG_RECOMMENDS")) + header.deps(V.get("TERMUX_PKG_SUGGESTS"))
    if rec:
        L.append("# Termux recommends or suggests: " + " ".join(rec))
    ents, real = source.entries(name, upstream or pkgver, us, varname, cache)
    lic = (V.get("TERMUX_PKG_LICENSE_FILE") or "").replace(",", " ").split()
    L.append(header.wrap("source", ents + [f for f in files]) or 'source=""')
    if us and V.get("TERMUX_PKG_SKIP_SRC_EXTRACT") == "true":
        L.append('builddir="$srcdir/src"')
    elif us:
        L.append(f'builddir="$srcdir/{top.replace(upstream or pkgver, "$" + varname) if top else "$pkgname-$" + varname}"')
        if not top:
            notes.append("the source folder's name not read: builddir a guess")
    else:
        L.append('builddir="$srcdir/src"')
    in_src = V.get("TERMUX_PKG_BUILD_IN_SRC") == "true"
    L.append('_build="$builddir"' if in_src else '_build="$srcdir/build"')
    for k, var in (("TERMUX_PKG_EXTRA_CONFIGURE_ARGS", "_configure_args"), ("TERMUX_PKG_EXTRA_MAKE_ARGS", "_make_args"),
                   ("TERMUX_PKG_EXTRA_HOSTBUILD_CONFIGURE_ARGS", "_hostbuild_args")):
        # the room's own cpp, by its name, where Termux's machine has gcc's
        val = " ".join(header.answers(name, names.unplace(V.get(k) or "")).split()).replace("/usr/bin/cpp", "cpp")
        if val:
            L.append(f"{var}={header.q(val)}")
    text_funcs = funcs
    if "license" in V.get("TERMUX_PKG_LICENSE", "").lower() or "custom" in V.get("TERMUX_PKG_LICENSE", "").lower():
        for f in lic:
            text_funcs = text_funcs.replace("\t_reroot\n", f'\t_reroot\n\tinstall -Dm644 "$builddir/{f}" -t "$pkgdir/$_DATADIR/licenses/$pkgname"\n', 1)
    # Termux's subpackages, after package(): their files from the package's root
    for sn, sv in tsubs.items():
        S = ["\tpkgdesc=" + header.q(sv.get("TERMUX_SUBPKG_DESCRIPTION", "").strip())]
        sd = header.deps(sv.get("TERMUX_SUBPKG_DEPENDS"))
        dop = sv.get("TERMUX_SUBPKG_DEPEND_ON_PARENT", "true")
        if dop == "unversioned":
            sd.insert(0, "$pkgname")
        elif dop == "deps":
            sd += dep
        elif dop != "false":
            sd.insert(0, "$pkgname=$pkgver-r$pkgrel")
        S.append(f'\tdepends="{" ".join(dict.fromkeys(sd))}"')
        if sv.get("TERMUX_SUBPKG_PLATFORM_INDEPENDENT") == "true":
            S.append('\tarch="noarch"')
        inc = sv.get("TERMUX_SUBPKG_INCLUDE", "").split()
        S.append('\tcd "$pkgdir"')
        S.append("\tamove " + " ".join(sub_path(i) for i in inc))
        text_funcs += steps.func(split_name(sn), "\n".join(S))
    body = "\n".join(L) + "\n"
    used = names.used_defined(text_funcs + body)
    if used:
        body += "\n".join(names.DEFINED[k] for k in used) + "\n"
    text = body + "\n" + text_funcs
    text = re.sub(r"\$\{\x02FULLVERSION\x02\}|\$\x02FULLVERSION\x02", "${pkgver}-r${pkgrel}", text)
    text = text.replace("\x02VERSION\x02", varname)
    # Termux has one user, so it installs a file for them alone: here everyone's,
    # as Alpine's are. A folder's mode (-d) is left as it is
    text = re.sub(r"\b(install -[A-Za-ce-z]*m ?0?)([67])00\b", lambda m: m[1] + {"7": "755", "6": "644"}[m[2]], text)
    text, nfix = ashfix.rewrite(text)
    text, crossing = moved.across(text)
    left = names.left(text)
    if left:
        hand.append("Termux names left: " + ", ".join(left))

    # the sums: remote sources from the seed's cache, the recipe's files
    sl, sn_notes, sbad = source.sums(name, us, source.sha256s(V), [r.replace("$" + varname, upstream or pkgver) for r in real], cache)
    notes += sn_notes
    hand += sbad
    lines = [f"{h}  {f}" for x in sl if x for h, f, _ in [x]]
    lines += [f"{source.digest(os.path.join(out, f), 'sha512')}  {f}" for f in files]
    text += '\nsha512sums="\n' + "\n".join(lines) + '\n"\n'
    open(os.path.join(out, "APKBUILD"), "w").write(text)

    found = [f.replace(os.path.join(out, ""), "") for f in check.check(os.path.join(out, "APKBUILD"))]
    cls = "refused" if (hand or found) else ("rewritten" if nfix + nbr else "clean")
    report = {"name": name, "class": cls, "kind": kind, "rewritten": nfix + nbr, "hand": list(dict.fromkeys(hand)),
              "check": found, "notes": list(dict.fromkeys(notes)), "tools": tools, "subpackages": sublist, "kept": crossing,
              "sources": [[f, c] for x in sl if x for _, f, c in [x]]}
    return report


def split_name(sn):
    """A Termux subpackage's split function: its own name, so abuild never
    takes the last part after a dash for one of its default splits."""
    return "_split_" + re.sub(r"[^A-Za-z0-9_]", "_", sn)


def sub_path(p):
    """A Termux subpackage path, under its prefix, as the package holds it."""
    for t, k in (("etc/", "$_SYSCONFDIR/"), ("var/", "$_LOCALSTATEDIR/"), ("tmp/", "$_TEMPDIR/"),
                 ("bin/", "$_BINDIR/"), ("sbin/", "$_SBINDIR/"), ("lib/", "$_LIBDIR/"),
                 ("libexec/", "$_LIBEXECDIR/"), ("share/", "$_DATADIR/")):
        if p.startswith(t):
            return k + p[len(t):]
    return "$_PREFIX/" + p


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: SEED_FILES= CACHE= BUSYBOX= convert.py RECIPE OUT")
    print(json.dumps(main(sys.argv[1], sys.argv[2]), indent=1))
