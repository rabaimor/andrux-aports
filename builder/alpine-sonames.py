#!/usr/bin/env python3
"""alpine-sonames.py REPO INDEX...: each shared library in the packages of
REPO, a folder of apk files, against the names Alpine ships: INDEX is one of
Alpine's APKINDEX.tar.gz (its main and community), whose packages list the
libraries they provide. Prints each of ours that Alpine has under another
version, then how many agree; one Alpine ships not at all is counted alone.
His word of 2026-12-20: every library versioned as on Linux."""
import os, re, sys, tarfile


def provides(text):
    return re.findall(r"so:(\S+?)=(\S+)", text)


def stem(so):
    return re.sub(r"\.so[.0-9]*$", "", so)


def main(repo, indexes):
    alpine = {}
    for i in indexes:
        with tarfile.open(i, "r:gz", ignore_zeros=True) as t:
            for line in t.extractfile("APKINDEX").read().decode().splitlines():
                if line.startswith("p:"):
                    for so, _ in provides(line):
                        alpine.setdefault(stem(so), set()).add(so)
    newest = {}
    for f in os.listdir(repo):
        m = re.fullmatch(r"(.+)-[0-9][^-]*-r[0-9]+\.apk", f)
        if m:
            t = os.stat(os.path.join(repo, f)).st_mtime
            if t > newest.get(m[1], ("", 0))[1]:
                newest[m[1]] = (f, t)
    same = other = 0
    for name, (f, _) in sorted(newest.items()):
        with tarfile.open(os.path.join(repo, f), "r:gz", ignore_zeros=True) as t:
            for m in t:
                if m.name == ".PKGINFO":
                    for so, _ in re.findall(r"(?m)^provides = so:(\S+?)=(\S+)", t.extractfile(m).read().decode()):
                        have = alpine.get(stem(so))
                        if not have:
                            other += 1
                        elif so in have:
                            same += 1
                        else:
                            print(f"{name}: {so}, Alpine's {' '.join(sorted(have))}")
                    break
    print(f"{same} named as Alpine's, {other} Alpine does not ship")


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
