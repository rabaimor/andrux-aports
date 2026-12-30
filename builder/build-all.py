#!/usr/bin/env python3
"""build-all.py MAIN [-j N] [--dry] [RECIPE...]: recipes of the folder MAIN,
all of them when none is named, built in the order they need each other, N
at once (default 3), each by build.sh in a room of its own.

After env-ARCH.sh is sourced. The packages sysroot-base names come first and
alone, since every room is made from the sysroot they go into. A recipe
waits for each recipe whose package it builds against and for what those
packages need to be installed; one that needs a package no recipe here
makes, or one that failed, is left out and named with its reason; one refused
for a package that is not there yet, which a built package may need without
the recipes telling, is tried again once something new is built. Prints a
line as each ends, then the counts; LOGS/<name>.log holds each build's
output and LOGS/last-run.tsv the results, LOGS from the environment
(default: logs beside ABUILD_USERDIR), and a split abuild found empty goes
into converter/splits.tsv, or the file SPLITS names, as for another layout,
which says nothing about the default one. --dry prints the order alone.
"""
import os, re, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
SPLITS = os.environ.get("SPLITS") or os.path.join(HERE, "..", "converter", "splits.tsv")
READ = r'''
for r in "$1"/*/APKBUILD; do
	r=${r%/APKBUILD}
	(startdir=$r; cd "$r" && . ./APKBUILD > /dev/null 2>&1 && printf '%s\t' "${r##*/}" "$pkgname" \
		"$(echo $subpackages)" "$(echo $provides)" "$(echo ${makedepends_host-$makedepends})" "$(echo $depends)" "$(echo $install $triggers)" && echo) ||
		printf '%s\tERROR\t\t\t\t\t\t\n' "${r##*/}"
done
'''


def bare(d):
    return re.split(r"[<>=~]", d)[0]


# why a build failed, the most telling line of its log: what leaks.sh found,
# with the file it names on the next line; a compiler's, linker's or
# configure's own error; then abuild's
WHY = (r"^leaks: .*folder in", r": (fatal )?error: |^(ld\.lld: )?error(:|\[)|undefined (symbol|reference)",
       r"^configure: error|^CMake Error|: ERROR: |^ERROR:|^make.*No rule", r": (command )?not found$|No such file",
       r"^>>> ERROR: .*: [A-Z]", r"^>>> ERROR")


EARLY = "unable to select packages"


def reason(text):
    for want in WHY:
        # a file not found is often no fault: the last one named is the stop's
        for i, line in sorted(enumerate(text), reverse=want == WHY[3]):
            if re.search(want, line):
                more = text[i + 1].strip() if (want == WHY[0] or EARLY in line) and i + 1 < len(text) else ""
                return (line.strip() + " " + more).strip()[:200]
    return (text or ["no output"])[-1].strip()[:200]


def empty_splits(text, tsv, recipe):
    """A split abuild found empty, measured: recorded for the converter."""
    known = {tuple(l.split()[:2]) for l in open(tsv)} if os.path.exists(tsv) else set()
    for line in text:
        m = re.match(r">>> ERROR: ([^*]*)\*: Missing subpkgdir for ", line)
        if m and (recipe, m[1]) not in known:
            known.add((recipe, m[1]))
            with open(tsv, "a") as f:
                f.write(f"{recipe} {m[1]}\n")


def read(main):
    """Each recipe -> its packages, what it builds against, what it needs."""
    env = dict(os.environ, CTARGET_ARCH=os.environ.get("CARCH", ""))
    out = subprocess.run(["sh", "-c", READ, "-", main], env=env, capture_output=True, text=True).stdout
    recipes = {}
    for line in out.splitlines():
        r, name, subs, prov, build, need, script = (line.split("\t") + [""] * 7)[:7]
        if name == "ERROR":
            print(f"{r}: its APKBUILD could not be read")
            continue
        made = [name] + [s.split(":")[0] for s in subs.split()] + [bare(p) for p in prov.split()]
        recipes[r] = dict(made=set(made), build=[bare(d) for d in build.split() if d[0] != "!"],
                          need=[bare(d) for d in need.split() if d[0] != "!"], script=bool(script.strip()))
    return recipes


def order(recipes, wanted):
    """Each wanted recipe -> the recipes to be built before it; and each that
    can't be built -> the package no recipe makes."""
    by = {}
    for r, v in recipes.items():
        for p in v["made"]:
            by.setdefault(p, r)
    before, blocked = {}, {}
    for r in wanted:
        seen, todo = set(), list(recipes[r]["build"])
        while todo:
            d = todo.pop()
            o = by.get(d)
            if o is None:
                blocked.setdefault(r, d)
            elif o != r and o not in seen:
                seen.add(o)
                todo += recipes[o]["need"]
        # what abuild makes a package need by itself: pkgconf each -dev with a
        # .pc file, sh each with a script
        if any(d.endswith("-dev") for d in recipes[r]["build"]):
            seen.add(by.get("pkgconf", r))
        if any(recipes[o]["script"] for o in seen):
            seen.add(by.get("busybox-binsh", r))
        seen.discard(r)
        before[r] = seen & set(wanted)
    # what a package needs to run may need it back: such a pair waits for
    # neither, only what a recipe builds against is an order
    for r in wanted:
        direct = {by.get(d) for d in recipes[r]["build"]}
        before[r] = {o for o in before[r] if o in direct or r not in before.get(o, ())}
    return before, blocked


def main(argv):
    n, dry, names = 3, False, []
    it = iter(argv[1:])
    for a in it:
        if a == "-j":
            n = int(next(it))
        elif a == "--dry":
            dry = True
        else:
            names.append(a)
    folder = os.path.abspath(argv[0])
    logs = os.environ.get("LOGS") or os.path.join(os.path.dirname(os.environ["ABUILD_USERDIR"]), "logs")
    os.makedirs(logs, exist_ok=True)
    recipes = read(folder)
    unknown = [x for x in names if x not in recipes]
    if unknown:
        sys.exit("no such recipe: " + " ".join(unknown))
    wanted = names or sorted(recipes)
    before, blocked = order(recipes, wanted)
    base = [l.strip() for l in open(os.path.join(HERE, "sysroot-base")) if l.strip() and l[0] != "#"]
    # each with its place there: one of them may need those before it
    first = {r: min(map(base.index, m)) for r in wanted if (m := recipes[r]["made"] & set(base))}
    # the ones most others wait for go first
    weight = {r: 0 for r in wanted}
    for r in wanted:
        for o in before[r]:
            weight[o] += 1
    state, lock = {r: "" for r in wanted}, threading.Condition()
    early = {}  # refused for a package not there yet: how many were built then, and why
    for r, d in blocked.items():
        state[r] = f"waits on {d}, which no recipe here makes"

    def ready():
        """The next recipe to build; None when none can start now."""
        for r in sorted((x for x in wanted if not state[x]), key=lambda x: (first.get(x, 0), -weight[x], x)):
            if first and any(state[f] in ("", "building") for f in first) and r not in first:
                continue
            if r in first and any(s == "building" for s in state.values()):
                continue
            if r in early and early[r][0] == sum(s == "built" for s in state.values()):
                continue
            bad = [o for o in before[r] if state[o] not in ("", "building", "built")]
            if bad:
                state[r] = f"waits on {sorted(bad)[0]}"
                return ready()
            if all(state[o] == "built" for o in before[r]):
                return r
        return None

    seconds = {}
    # the machine shared between the rooms: half as many jobs again as it has
    # processors, all of them at low priority
    env = dict(os.environ, JOBS=os.environ.get("JOBS") or str(max(1, (os.cpu_count() or 1) * 3 // 2 // n)))

    def work():
        while True:
            with lock:
                while (r := ready()) is None:
                    if not any(s == "building" for s in state.values()):
                        for x, (_, why) in early.items():
                            state[x] = state[x] or "FAILED: " + why
                        ready()     # what waits on one of them, told so
                        lock.notify_all()
                        return
                    lock.wait()
                state[r] = "building"
            t, rc, why = time.time(), 0, ""
            if dry:
                print(r, "after", " ".join(sorted(before[r])) or "nothing")
            else:
                log = os.path.join(logs, r + ".log")
                with open(log, "w") as f:
                    rc = subprocess.run(["nice", "-n", "10", "sh", os.path.join(HERE, "build.sh"), os.path.join(folder, r)],
                                        env=env, stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL).returncode
                if rc:
                    text = open(log, errors="replace").read().splitlines()
                    why = reason(text)
            with lock:
                if rc:
                    empty_splits(text, SPLITS, r)
                seconds[r] = time.time() - t
                state[r] = "built" if rc == 0 else "FAILED: " + why
                if rc and EARLY in why:
                    early[r] = sum(s == "built" for s in state.values()), why
                    state[r] = ""
                if not dry:
                    print(f"{r}: {state[r] or 'too early: ' + why} ({seconds[r]:.0f} s)", flush=True)
                lock.notify_all()

    threads = [threading.Thread(target=work) for _ in range(1 if dry else n)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    kinds = {}
    with open(os.path.join(logs, "last-run.tsv"), "w") as f:
        for r in wanted:
            s = state[r] or "waits on a recipe that waits on it"
            kinds.setdefault(s.split(":")[0].split(" ")[0], []).append(r)
            f.write(f"{r}\t{s}\t{seconds.get(r, 0):.0f}\n")
    print(", ".join(f"{len(v)} {k}" for k, v in sorted(kinds.items())))
    return 1 if "FAILED" in kinds else 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1:]))
