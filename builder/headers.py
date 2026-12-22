#!/usr/bin/env python3
"""headers.py INCLUDE CALLS ADDED LAYOUT API: the NDK's headers in INCLUDE made
to declare, at the API level API, every call the compat library gives.

CALLS is the library's table, calls.tsv: for each call bionic has only from a
later level, the guard around its declaration is lifted and its level taken
off. ADDED holds, by the header's own path, what andrux adds to it, for the
calls bionic has at no level and the folders the layout names: put in ahead of
the header's last __END_DECLS, @bindir@ and its kin the folders of the file
LAYOUT. Stops at a call left undeclared, and at a guard whose block holds both
a call of the library's and one that isn't. A guarded alias of another name
(spawn.h's addchdir) keeps its guard, since a configure test links the name.
"""
import os, re, sys

inc, calls, added, layout, api = sys.argv[1:6]
api = int(api)
L = dict(l.strip().split("=", 1) for l in open(layout) if re.match(r"[A-Z]+=", l))
root = L["ROOT"]
fill = {k.lower(): f"{root}/{v}" for k, v in L.items() if k not in ("ROOT", "OWNER")}
fill["tmpdir"] = fill.pop("tempdir")
fill["stdpath"] = ":".join(dict.fromkeys((fill["bindir"], fill["sbindir"])))

table = {}
for l in open(calls):
    if l.strip() and l[0] != "#":
        name, header, level, _ = l.rstrip("\n").split("\t")
        table.setdefault(header, {})[name] = level

OPENS = re.compile(r"#if.*__BIONIC_AVAILABILITY_GUARD\(|#if __ANDROID_API__ >= \d+$")
GUARD = re.compile(r"\s*&&\s*__BIONIC_AVAILABILITY_GUARD\(\d+\)|__BIONIC_AVAILABILITY_GUARD\(\d+\)\s*&&\s*")
LEVEL = re.compile(r"\s*__INTRODUCED_IN\(\d+\)")


def bare(text):
    """The text with its comments gone."""
    return re.sub(r"//[^\n]*", "", re.sub(r"/\*.*?\*/", "", text, flags=re.S))


def declared(text):
    """Each call a block of a header declares with a level -> its level's text."""
    out = []
    for d in bare(text).split(";"):
        if "__INTRODUCED_IN(" not in d:
            continue
        d = re.sub(r"^\s*#.*$", "", d, flags=re.M)
        alias = re.search(r"__RENAME\(", d)
        plain = re.sub(r"__attribute__\s*\(\(.*?\)\)|\b__(?!\w*\s*;)[a-zA-Z_]+\([^()]*\)", "", d, flags=re.S)
        m = re.search(r"\b([A-Za-z_]\w*)\s*\(", plain)
        out.append((m[1] if m else "?", bool(alias)))
    return out


def lift(path, names):
    lines = open(path).read().split("\n")
    out, i, done = [], 0, set()
    while i < len(lines):
        l = lines[i]
        if not OPENS.match(l):
            out.append(l)
            i += 1
            continue
        # to the guard's #endif; what stands behind an #else is for the levels
        # without the call
        depth, j, end = 1, i + 1, 0
        while depth:
            if re.match(r"\s*#\s*if", lines[j]):
                depth += 1
            elif re.match(r"\s*#\s*endif", lines[j]):
                depth -= 1
            elif depth == 1 and re.match(r"\s*#\s*el", lines[j]):
                end = end or j
            j += 1
        block = "\n".join(lines[i + 1:end or j - 1])
        found = declared(block)
        ours = [n for n, alias in found if n in names and not alias]
        if not ours:
            out += lines[i:j]
        elif len(ours) != len(found):
            sys.exit(f"{path}: one guard holds {' '.join(n for n, _ in found)}, not all the library's")
        else:
            rest = GUARD.sub("", l)
            block = LEVEL.sub("", block)
            out += [block] if OPENS.match(rest) else [rest, block, lines[j - 1]]
            done |= set(ours)
        i = j
    open(path, "w").write("\n".join(out))
    return done


for header, names in sorted(table.items()):
    path = os.path.join(inc, header)
    later = {n for n, level in names.items() if level.isdigit() and int(level) > api}
    if header == "-" or not later:
        continue
    left = later - lift(path, later)
    if left:
        sys.exit(f"{header}: no guard found for {' '.join(sorted(left))}")

n = 0
for folder, _, files in os.walk(added):
    for f in sorted(files):
        src = os.path.join(folder, f)
        header = os.path.relpath(src, added)
        path = os.path.join(inc, header)
        text = re.sub(r"@(\w+)@", lambda m: fill[m[1]], open(src).read())
        whole = open(path).read()
        at = whole.rfind("__END_DECLS")
        if at < 0:
            sys.exit(f"{header}: no __END_DECLS to stand ahead of")
        open(path, "w").write(whole[:at] + text + "\n" + whole[at:])
        n += 1

# every call that a header of the NDK's is to declare, now declared there
for header, names in sorted(table.items()):
    path = os.path.join(inc, header)
    if header == "-" or not os.path.exists(path):
        continue
    text = bare(open(path).read())
    for name in names:
        if not re.search(r"\b" + name + r"\b", text):
            sys.exit(f"{header}: {name} not declared")
print(f"headers: {sum(len(v) for v in table.values())} calls, {n} headers added to")
