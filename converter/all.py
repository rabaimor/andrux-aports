#!/usr/bin/env python3
"""all.py SEED LIST APORTS [NAME...]: every recipe of LIST, or those named,
converted into APORTS.

SEED is the seed's termux-packages tree, LIST a file of its recipe folders
(packages/zlib, one a line), APORTS the recipes' tree. A recipe the check
passes goes to APORTS/main/<name>, a refused one to APORTS/hand/<name>,
converter/reports/<name>.json saying why; a folder already in main/ that this converter
did not write (its first line says so) is never touched: the hand-made
recipes stay. At the end, APORTS/converter/last-run.tsv lists each recipe's
class and reasons, and the counts are printed; with names, that table is left
as it is and each one's class and reasons printed.

From the environment, as convert.py: SEED_FILES, CACHE, BUSYBOX; JOBS, how
many recipes at once (default 4). Holds no path of its own.
"""
import json, os, shutil, sys
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import convert, header

MARK = "by converter/convert.py"


def ours(path):
    """Whether a recipe folder holds an APKBUILD this converter wrote."""
    f = os.path.join(path, "APKBUILD")
    if not os.path.exists(f):
        return True
    with open(f, errors="replace") as h:
        return MARK in h.readline()


def owners(seed, recipes):
    """Each Termux subpackage's name -> its recipe's."""
    out = {}
    for r in recipes:
        d = os.path.join(seed, r)
        for f in os.listdir(d):
            if f.endswith(".subpackage.sh"):
                out[f[:-len(".subpackage.sh")]] = os.path.basename(r)
    return out


def one(args):
    seed, r, aports, own = args
    name = os.path.basename(r)
    main_dir, hand_dir = os.path.join(aports, "main", name), os.path.join(aports, "hand", name)
    if name in header.ALPINE:
        for d in (main_dir, hand_dir):   # a folder this converter wrote goes
            if os.path.isdir(d) and ours(d):
                shutil.rmtree(d)
        return {"name": name, "class": "replaced", "hand": [f"Alpine's {header.ALPINE[name]} in its place"], "check": []}
    if name in header.FOLDED or name in header.LEFT_OUT:
        for d in (main_dir, hand_dir):   # a folder this converter wrote goes
            if os.path.isdir(d) and ours(d):
                shutil.rmtree(d)
        if name in header.FOLDED:
            return {"name": name, "class": "replaced", "hand": [f"folded into {header.FOLDED[name]}"], "check": []}
        return {"name": name, "class": "left out", "hand": [header.LEFT_OUT[name]], "check": []}
    if os.path.isdir(main_dir) and not ours(main_dir):
        return {"name": name, "class": "kept", "hand": ["made by hand: never overwritten"], "check": []}
    tmp = os.path.join(aports, "hand", "." + name + ".new")
    try:
        rep = convert.main(os.path.join(seed, r), tmp, own)
    except Exception as e:     # a converter fault is a refusal, named, never a stop
        shutil.rmtree(tmp, ignore_errors=True)
        return {"name": name, "class": "refused", "hand": [f"converter error: {type(e).__name__}: {e}"], "check": []}
    with open(os.path.join(aports, "converter", "reports", name + ".json"), "w") as f:
        json.dump(rep, f, indent=1)
    dest = hand_dir if rep["class"] == "refused" else main_dir
    for d in (main_dir, hand_dir):   # never a folder made by hand
        if os.path.isdir(d) and ours(d):
            shutil.rmtree(d)
    shutil.move(tmp, dest)
    return rep


def main(seed, listfile, aports, *names):
    recipes = [l.strip() for l in open(listfile) if l.strip()]
    os.makedirs(os.path.join(aports, "hand"), exist_ok=True)
    os.makedirs(os.path.join(aports, "converter", "reports"), exist_ok=True)
    own = owners(seed, recipes)
    convert.seed()    # read once, before the workers fork
    with Pool(int(os.environ.get("JOBS", "4"))) as p:
        reps = p.map(one, [(seed, r, aports, own) for r in recipes if not names or os.path.basename(r) in names], chunksize=1)
    if names:
        for rep in reps:
            print(rep["name"], rep["class"], "; ".join(rep.get("hand", []) + rep.get("check", [])))
        return
    counts = {}
    with open(os.path.join(aports, "converter", "last-run.tsv"), "w") as t:
        t.write("recipe\tclass\tkind\trewritten\treasons\n")
        for rep in sorted(reps, key=lambda x: x["name"]):
            counts[rep["class"]] = counts.get(rep["class"], 0) + 1
            why = "; ".join(rep.get("hand", []) + [c.split(": ", 1)[-1] for c in rep.get("check", [])])
            t.write(f'{rep["name"]}\t{rep["class"]}\t{rep.get("kind")}\t{rep.get("rewritten", 0)}\t{why}\n')
    print(json.dumps(counts))


if __name__ == "__main__":
    if len(sys.argv) < 4:
        sys.exit("usage: SEED_FILES= CACHE= BUSYBOX= all.py SEED LIST APORTS [NAME...]")
    main(*sys.argv[1:])
