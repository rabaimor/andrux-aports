#!/usr/bin/env python3
"""other-root.py ROOT FOLDER [LAYOUT]: every file under FOLDER, which holds a
folder for each package, that names ROOT, the root the build's tools were made
for, printed with the string; and every file in a folder the default layout
has and LAYOUT names otherwise, as usr/bin where its programs lie elsewhere,
where a build put it that was told the prefix alone, or under the prefix a
folder that lies beside it, as sys/programs; and every file that names
such a folder under LAYOUT's own root, where its program would look in vain. A
static library is read for ROOT alone: words for a debugger in it name the
compiler's own headers. Ends with 1 if there is one: a package built for
another system must have none.
"""
import gzip
import os
import re
import stat
import sys

root, folder = os.fsencode(sys.argv[1]), os.fsencode(sys.argv[2])
# the whole path or one under it, never a longer name that begins the same
named = re.compile(re.escape(root) + rb"(?![A-Za-z0-9_.-])[^\0-\x20\x7f-\xff\"';:]*")

# a folder's usual name, the layout's key for it, and what the default one says
USUAL = (("bin", "BINDIR", "{}/bin"), ("sbin", "SBINDIR", "{}/bin"), ("lib", "LIBDIR", "{}/lib"),
         ("libexec", "LIBEXECDIR", "{}/lib"), ("share", "DATADIR", "{}/share"), ("etc", "SYSCONFDIR", "etc"),
         ("var", "LOCALSTATEDIR", "var"), ("run", "RUNSTATEDIR", "run"), ("tmp", "TEMPDIR", "tmp"))


def strays(layout):
    """The folders nothing of this layout lies in, and the ones it has."""
    prefix = layout["PREFIX"]
    gone = {f for name, key, usual in USUAL if layout[key] != usual.format(prefix)
            for f in (name, "usr/" + name, prefix + "/" + name, prefix + "/" + layout[key])}
    if prefix != "usr":
        gone.add("usr")
    own = {v for k, v in layout.items() if k not in ("ROOT", "OWNER", "PREFIX")} | {prefix + "/include"}
    return gone, own


def holds(folders, path):
    """The length of the longest of these folders that path lies in, or 0."""
    return max((len(f) for f in folders if path.startswith(f + "/")), default=0)


gone, own, here = set(), set(), None
if len(sys.argv) > 3:
    with open(sys.argv[3]) as h:
        layout = dict(re.findall(r"^([A-Z]+)=(.*)$", h.read(), re.M))
    gone, own = strays(layout)
    here = re.compile(re.escape(os.fsencode(layout["ROOT"])) + rb"/([A-Za-z0-9_./+-]+)")
left = 0
for path, folders, files in os.walk(folder):
    for name in folders + files:
        f = os.path.join(path, name)
        mode = os.lstat(f).st_mode
        if stat.S_ISLNK(mode):
            data = os.readlink(f)
        elif stat.S_ISREG(mode):
            # the package as abuild packed it: its files are read as they are,
            # and in one stream a static library can't be told apart
            if name == b"data.tar.gz" and os.path.basename(path).startswith(b".control."):
                continue
            with open(f, "rb") as h:
                data = h.read()
            if name.endswith(b".gz") and data[:2] == b"\x1f\x8b":
                data = gzip.decompress(data)
        else:
            continue
        inside = os.fsdecode(os.path.relpath(f, folder)).partition("/")[2]
        if holds(gone, inside) > holds(own, inside):
            left = 1
            print(f"{os.fsdecode(f)}\n\tin no folder of the layout", file=sys.stderr)
        found = sorted(set(named.findall(data)))
        if gone and not name.endswith((b".a", b".o")):
            found += sorted({m.group() for m in here.finditer(data)
                             if holds(gone, os.fsdecode(m[1]) + "/") > holds(own, os.fsdecode(m[1]) + "/")})
        if found:
            left = 1
            print(os.fsdecode(f), *(os.fsdecode(s) for s in found[:5]), sep="\n\t", file=sys.stderr)
sys.exit(left)
