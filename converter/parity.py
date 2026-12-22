#!/usr/bin/env python3
"""parity.py OLD NEW MAIN: the packages of the repository folder OLD that NEW has
not, by Alpine's names (alpine-names.tsv), before NEW takes OLD's place.

MAIN is the recipes' folder: a missing package that one of them makes is
counted as still to build, by its recipe; one that none makes is named. Exit
1 when any is missing. Not counted: -doc, -static and -pyc.
"""
import collections, os, re, sys


def names(folder):
    return {m[1] for f in os.listdir(folder) if (m := re.match(r"(.+)-[0-9][^-]*-r[0-9]+\.apk$", f))}


def made(main):
    """Each package a recipe names, by the recipe."""
    out = {}
    for n in os.listdir(main):
        path = os.path.join(main, n, "APKBUILD")
        if os.path.exists(path):
            with open(path, errors="replace") as f:
                text = f.read()
            own = (re.search(r'(?m)^pkgname="?([^"\s]+)', text) or ["", n])[1]
            out[own] = n
            for block in re.findall(r'(?ms)^\s*subpackages="([^"]*)"', text):
                for s in block.split():
                    out[re.sub(r"\$\{?pkgname\}?", own, s.split(":")[0])] = n
    return out


def main(old, new, recipes):
    alpine = {}
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "alpine-names.tsv")) as f:
        for line in f:
            if line.strip() and line[0] != "#":
                termux, name, dev = line.rstrip("\n").split("\t")
                alpine[termux] = name
                alpine.setdefault(termux + "-dev", None if dev == "-" else dev)
    had, has, makes = names(old), names(new), made(recipes)
    wait, lost = collections.defaultdict(set), []
    for o in sorted(had):
        a = alpine.get(o, o)
        if a is None or a in has or re.search(r"-(doc|static|pyc)$", o):
            continue
        if a in makes:
            wait[makes[a]].add(a)
        else:
            lost.append(o if a == o else f"{o}, now {a}")
    print(f"{len(had)} packages in the old one, {len(has)} in the new")
    if wait:
        print(f"{len(wait)} recipes still to build:", *sorted(wait))
    if lost:
        print(f"{len(lost)} made by no recipe:", *lost, sep="\n  ")
    return 1 if wait or lost else 0


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    sys.exit(main(*sys.argv[1:]))
