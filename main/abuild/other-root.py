#!/usr/bin/env python3
"""other-root.py ROOT FOLDER: every file under FOLDER that names ROOT, the
root the build's tools were made for, printed with the string; ends with 1 if
there is one. A package built for a system with another root must name none.
"""
import gzip
import os
import re
import stat
import sys

root, folder = os.fsencode(sys.argv[1]), os.fsencode(sys.argv[2])
# the whole path or one under it, never a longer name that begins the same
named = re.compile(re.escape(root) + rb"(?![A-Za-z0-9_.-])[^\0-\x20\x7f-\xff\"';:]*")
left = 0
for path, folders, files in os.walk(folder):
    for name in folders + files:
        f = os.path.join(path, name)
        mode = os.lstat(f).st_mode
        if stat.S_ISLNK(mode):
            data = os.readlink(f)
        elif stat.S_ISREG(mode):
            with open(f, "rb") as h:
                data = h.read()
            if name.endswith(b".gz") and data[:2] == b"\x1f\x8b":
                data = gzip.decompress(data)
        else:
            continue
        found = sorted(set(named.findall(data)))
        if found:
            left = 1
            print(os.fsdecode(f), *(os.fsdecode(s) for s in found[:5]), sep="\n\t", file=sys.stderr)
sys.exit(left)
