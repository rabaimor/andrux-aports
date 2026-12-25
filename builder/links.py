#!/usr/bin/env python3
"""links.py REPO ANDROID LIBDIR: what Android's loader would miss in the
programs and libraries of the packages in REPO, a folder of apk files, before
a phone does.

ANDROID is the toolchain's folder of Android's own libraries at the lowest
level a package runs on (sysroot/usr/lib/<target>/24), LIBDIR the system's
library folder by its full path. Prints, by package:
  - a library named and nowhere: neither here nor Android's; or one here under
    another file name alone, the loader going by the file's;
  - a symbol asked for that none of a file's libraries has, all of them
    together. On Linux whatever the program was started with gives it; on
    Android the program itself does and a library marked global
    (-Wl,-z,global), so one that a module leans on without naming it needs
    that mark. A library in LIBDIR itself that leans on another of ours is
    let be: what links with it names both, there as here;
  - a file that needs a library of ours and has no RUNPATH of LIBDIR.
Reads each processor's files, 32 and 64 bits. Exit 1 when it found any.
"""
import collections, os, re, struct, sys, tarfile
from concurrent.futures import ProcessPoolExecutor

NULL, NEEDED, HASH, STRTAB, SYMTAB, SONAME, RPATH, RUNPATH, GNU_HASH, FLAGS_1 = 0, 1, 4, 5, 6, 14, 15, 29, 0x6FFFFEF5, 0x6FFFFFFB
GLOBAL = 2
# what a program that uses the library writes itself: flex's scanner
THEIRS = {"yylex", "main"}


def elf(b):
    """What a loader reads of a file: its name, the libraries it needs, its
    paths, the symbols it asks for and those it gives; None for anything
    but a dynamic file, and for one of a processor no Android runs on, as
    the firmware an emulator carries."""
    if b[:4] != b"\x7fELF" or b[5] != 1 or struct.unpack_from("<H", b, 18)[0] not in (3, 40, 62, 183):
        return None
    wide = b[4] == 2
    if wide:
        phoff, (phsize, phnum) = struct.unpack_from("<Q", b, 32)[0], struct.unpack_from("<HH", b, 54)
        ph, pair, sym, size = "<IIQQQQQQ", "<qQ", "<IBBHQQ", 24
    else:
        phoff, (phsize, phnum) = struct.unpack_from("<I", b, 28)[0], struct.unpack_from("<HH", b, 42)
        ph, pair, sym, size = "<IIIIIIII", "<iI", "<IIIBBH", 16
    loads, dyn, program = [], None, False
    for i in range(phnum):
        h = struct.unpack_from(ph, b, phoff + i * phsize)
        kind, off, va, fs = (h[0], h[2], h[3], h[5]) if wide else (h[0], h[1], h[2], h[4])
        if kind == 1:
            loads.append((va, off, fs))
        elif kind == 2:
            dyn = off, fs
        elif kind == 3:
            program = True
    if not dyn:
        return None

    def at(v):
        return next((o + v - a for a, o, s in loads if a <= v < a + s), None)

    d = collections.defaultdict(list)
    step = struct.calcsize(pair)
    for tag, value in struct.iter_unpack(pair, b[dyn[0]:dyn[0] + dyn[1] // step * step]):
        if tag == NULL:
            break
        d[tag].append(value)
    if STRTAB not in d or SYMTAB not in d:
        return None
    strings, symbols = at(d[STRTAB][0]), at(d[SYMTAB][0])

    def name(o):
        return b[strings + o:b.index(b"\0", strings + o)].decode(errors="replace")

    ask, give = set(), set()
    for i in range(1, count(b, d, at, wide)):
        s = struct.unpack_from(sym, b, symbols + i * size)
        n, info, where = (s[0], s[1], s[3]) if wide else (s[0], s[3], s[5])
        if not n:
            continue
        if where == 0:
            if info >> 4 != 2:  # a weak one may stay unanswered
                ask.add(name(n))
        elif info >> 4 in (1, 2, 10):
            give.add(name(n))
    paths = [p for v in d[RPATH] + d[RUNPATH] for p in name(v).split(":")]
    return dict(so=name(d[SONAME][0]) if d[SONAME] else None, need=[name(v) for v in d[NEEDED]],
                paths=paths, ask=ask - THEIRS, give=give,
                shown=program or bool(d[FLAGS_1] and d[FLAGS_1][0] & GLOBAL))


def count(b, d, at, wide):
    """How many symbols a file has: by the old hash, or the GNU one's last chain."""
    if HASH in d:
        return struct.unpack_from("<II", b, at(d[HASH][0]))[1]
    if GNU_HASH not in d:
        return 0
    h = at(d[GNU_HASH][0])
    buckets, first, bloom, _ = struct.unpack_from("<IIII", b, h)
    table = h + 16 + bloom * (8 if wide else 4)
    last = max(struct.unpack_from(f"<{buckets}I", b, table), default=0)
    if last < first:
        return first
    chains = table + buckets * 4
    while not struct.unpack_from("<I", b, chains + (last - first) * 4)[0] & 1:
        last += 1
    return last + 1


def read(path):
    out, names = [], set()
    with tarfile.open(path, "r:gz", ignore_zeros=True) as t:
        for m in t:
            names.add(os.path.basename(m.name))
            if m.isfile() and m.size > 64:
                f = t.extractfile(m)
                if f.read(4) == b"\x7fELF":
                    e = elf(b"\x7fELF" + f.read())
                    if e:
                        out.append((m.name, e))
    return path, out, names


def main(repo, android, libdir):
    apks = [os.path.join(repo, f) for f in sorted(os.listdir(repo))
            if f.endswith(".apk") and not re.search(r"-(doc|dev|static)-[0-9]", f)]
    files, libs, there = [], {}, set()
    with ProcessPoolExecutor(3) as pool:
        for path, out, names in pool.map(read, apks, chunksize=8):
            there |= names
            package = re.sub(r"-[0-9][^-]*-r[0-9]+\.apk$", "", os.path.basename(path))
            for n, e in out:
                files.append((package, n, e))
                libs.setdefault(os.path.basename(n), e)
                if e["so"]:
                    libs.setdefault(e["so"], e)
    own = set(libs)
    for f in os.listdir(android):
        if f.endswith(".so"):
            with open(os.path.join(android, f), "rb") as h:
                e = elf(h.read())
            if e:
                libs[f] = e
    givers, shown = collections.defaultdict(set), set()
    for lib, e in libs.items():
        for s in e["give"]:
            givers[s].add(lib)
        if e["shown"]:
            shown |= e["give"]
    beside = set().union(*(libs[x]["give"] for x in own))
    # the same folder as a package names it, below the system's root
    libdir_here = next((os.path.dirname(n) for _, n, e in files if e["so"] and libdir.endswith("/" + os.path.dirname(n))), "")
    found = collections.defaultdict(list)
    for package, n, e in files:
        seen, todo = set(), list(e["need"])
        while todo:
            x = todo.pop()
            if x not in seen:
                seen.add(x)
                todo += libs[x]["need"] if x in libs else []
        for x in sorted(seen - set(libs)):
            found[package].append(f"{n}: {x} is nowhere")
        for x in sorted(seen & own - there):
            found[package].append(f"{n}: {x} is a library's own name, and no file or link has it")
        lost = e["ask"].difference(e["give"], shown, *(libs[x]["give"] for x in seen if x in libs))
        lost = sorted(lost - beside if os.path.dirname(n) == libdir_here else lost)
        if lost:
            who = sorted({g for s in lost for g in givers.get(s, ())})[:3]
            found[package].append(f"{n}: asks for {' '.join(lost[:4])}{f' and {len(lost) - 4} more' if len(lost) > 4 else ''}, "
                                  + (f"given by {' '.join(who)}, which it does not name" if who else "given by none"))
        if own & set(e["need"]) and libdir not in e["paths"]:
            found[package].append(f"{n}: RUNPATH {':'.join(e['paths']) or 'none'}")
    for package, lines in sorted(found.items()):
        print(f"{package}: {lines[0]}{f'; {len(lines) - 1} more' if len(lines) > 1 else ''}")
    print(f"{len(files)} programs and libraries in {len(apks)} packages, {len(found)} packages with a finding")
    return 1 if found else 0


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    sys.exit(main(*sys.argv[1:]))
