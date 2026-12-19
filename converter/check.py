#!/usr/bin/env python3
"""check.py APKBUILD...: fails loudly on any bash-only construct left.

Each file is parsed by busybox's own ash (`ash -n`, the busybox named by
BUSYBOX, built from the base's busybox.config), then its code alone (lex.py:
quotes' literal text, comments and heredoc bodies left out) is searched for
every construct that ash refuses at run time or, worse, runs differently
without a word. Measured on busybox 1.38.0, the base's config, 2026-12-19:

  refused: x+=y, arrays, (( )), ${x^^} ${x,,}, |&, read -a, BASH_REMATCH,
  PIPESTATUS, local with options, export -f, ;& and ;;&, &>>, declare,
  typeset, shopt, mapfile, readarray, ${!x}, coproc
  silently different: brace expansion {a,b} {1..3} stays literal;
  [[ x == glob ]] expands the glob against the folder's files; $(<file) is
  empty; ${x/#a/b} and ${x/%a/b} change nothing; printf -v prints -v

Prints one line per finding, FILE:LINE: what, and exits 1 if any; a file
with none prints nothing. A finding is never waived here: the recipe is
fixed by hand instead.
"""
import os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lex import mask, arith_spans, inside

NAME = r"[A-Za-z_][A-Za-z_0-9]*"
CMDPOS = r"(?:^|(?<=[\s;&|(]))"   # a word's start: what precedes is a separator

# (what, pattern on the mask, refused or silent)
PATTERNS = [
    ("x+=y: append-assignment", CMDPOS + NAME + r"\+=", "refused"),
    ("an array assignment", CMDPOS + NAME + r"\+?=\(", "refused"),
    ("an array element", r"\$\{#?" + NAME + r"\[", "refused"),
    ("(( )): an arithmetic command", r"(?:^|(?<=[\s;&|]))\(\(", "refused"),
    ("${x^^} or ${x,,}: case conversion", r"\$\{" + NAME + r"(?:\^\^?|,,?)", "refused"),
    ("|&: a pipe of stderr", r"\|&", "refused"),
    ("read -a", r"\bread\s+(?:-\w+\s+)*-\w*a\b", "refused"),
    ("BASH_REMATCH", r"\bBASH_REMATCH\b", "refused"),
    ("PIPESTATUS", r"\bPIPESTATUS\b", "refused"),
    ("BASH_SOURCE or FUNCNAME", r"\b(?:BASH_SOURCE|FUNCNAME)\b", "refused"),
    ("local with an option", r"\blocal\s+-[a-zA-Z]", "refused"),
    ("export -f", r"\bexport\s+-f\b", "refused"),
    (";& or ;;&: case fall-through", r"(?<!;);&|;;&", "refused"),
    ("&>>", r"&>>", "refused"),
    ("declare", CMDPOS + r"declare\b", "refused"),
    ("typeset", CMDPOS + r"typeset\b", "refused"),
    ("shopt", CMDPOS + r"shopt\b", "refused"),
    ("mapfile or readarray", CMDPOS + r"(?:mapfile|readarray)\b", "refused"),
    ("${!x}: indirection", r"\$\{!", "refused"),
    ("coproc", CMDPOS + r"coproc\b", "refused"),
    ("brace expansion {a,b}", r"(?<![$\\])\{[^\s{}" + "\x01" + r"]*,[^\s{}]*\}", "silent"),
    ("brace expansion {1..3}", r"(?<![$\\])\{\w*\.\.\w*\}", "silent"),
    ("[[ == glob ]]: ash expands the glob against the folder",
     r"\[\[[^\]\n]*\s(?:==|!=|=)\s+[^\s\]]*[*?[][^\]\n]*\]\]", "silent"),
    ("$(<file): empty in ash", r"\$\(\s*<", "silent"),
    ("${x/#..} or ${x/%..}: no change in ash", r"\$\{" + NAME + r"//?[#%]", "silent"),
    ("printf -v", r"\bprintf\s+-v\b", "silent"),
]
COMPILED = [(w, re.compile(p, re.M), k) for w, p, k in PATTERNS]


def findings(text):
    """(line, what, kind) for every construct in a shell text."""
    m = mask(text)
    arith = arith_spans(m)
    out = []
    for what, rx, kind in COMPILED:
        for hit in rx.finditer(m):
            if what.startswith("x+=") and inside(hit.start(), arith):
                continue
            # a [[ ]] glob only counts when the pattern holds unquoted glob characters
            if what.startswith("[[") and not re.search(r"(?:==|!=|=)\s+\S*[*?[]", hit.group(0).replace("\x01", "")):
                continue
            out.append((m.count("\n", 0, hit.start()) + 1, what, kind))
    return sorted(set(out))


def ash_parse(path):
    """busybox ash -n's complaint, or None."""
    bb = os.environ.get("BUSYBOX")
    if not bb:
        sys.exit("check.py: BUSYBOX names the busybox built from the base's config")
    r = subprocess.run([bb, "ash", "-n", path], capture_output=True, text=True)
    return None if r.returncode == 0 else (r.stderr.strip() or "ash -n failed")


def check(path):
    """Every finding for one file, as printable lines."""
    text = open(path, encoding="utf-8", errors="replace").read()
    lines = []
    err = ash_parse(path)
    if err:
        lines.append(f"{path}: ash -n: {err}")
    for line, what, kind in findings(text):
        lines.append(f"{path}:{line}: {kind}: {what}")
    return lines


def main(paths):
    bad = 0
    for p in paths:
        out = check(p)
        if out:
            bad += 1
            print("\n".join(out))
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("usage: BUSYBOX=... check.py APKBUILD...")
    sys.exit(main(sys.argv[1:]))
