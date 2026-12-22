#!/usr/bin/env python3
"""paths.py REPO ROOT [NAME...]: what the packages in REPO, a folder of apk
files, still name of another system's folders: a path under /usr, /etc, /var,
/run, /lib, /bin, /sbin, /opt, /home, /root or /srv, or /tmp itself, in a
program, a library, a script or a config file. Android has its own /etc and /bin, and no other of
them; the system's own are under ROOT and compiled in, so each line is
something its program won't find, or, as "#!/bin/sh", finds in Android's.

By package, each file with its paths, the most common first; NAME limits it.
A package's documentation, headers and translations are left out, and what is
a name and no place: a path inside another, as in ROOT/usr/bin, or in a URL.
Exit 1 when it found any.
"""
import collections, os, re, sys, tarfile
from concurrent.futures import ProcessPoolExecutor

HIT = re.compile(rb"(?<![\w.$}{)@%~/:*+>\]\\-])(?:/(?:usr|etc|var|run|lib|lib64|bin|sbin|opt|home|root|srv)(?:/[\w.+@%{}$*-]+)+|/tmp(?![\w.-])(?:/[\w.+@%{}$*-]+)*)")
OUT = re.compile(r"(^|/)(include|man|doc|info|licenses|locale|gtk-doc|aclocal)/")


def package(path, root):
    found = {}
    with tarfile.open(path, "r:gz", ignore_zeros=True) as t:
        for m in t:
            if not m.isfile() or m.name.startswith(".") or OUT.search(m.name):
                continue
            hits = collections.Counter(h.decode() for h in HIT.findall(t.extractfile(m).read()))
            if hits:
                found[m.name] = hits
    return found


def main(repo, root, only):
    names = sorted(n for n in os.listdir(repo) if n.endswith(".apk") and not re.search(r"-(doc|dbg|pyc|tests)-\d", n))
    if only:
        names = [n for n in names if re.sub(r"-[^-]+-r\d+\.apk$", "", n) in only]
    bad = 0
    with ProcessPoolExecutor() as pool:
        for n, found in zip(names, pool.map(package, [os.path.join(repo, n) for n in names], [root] * len(names))):
            if not found:
                continue
            bad += 1
            print(re.sub(r"\.apk$", "", n))
            for f, hits in sorted(found.items()):
                all_ = [p for p, _ in hits.most_common()]
                print(f"  {f}: " + " ".join(all_[:12]) + (f" and {len(all_) - 12} more" if len(all_) > 12 else ""))
    print(f"{bad} of {len(names)} packages name another system's folders", file=sys.stderr)
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2], set(sys.argv[3:])))
