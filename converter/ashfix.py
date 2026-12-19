"""ashfix.py: the bash constructs rewritten mechanically for ash.

braces(text) expands every brace expansion in code, {a,b} and {1..3},
nested too, word by word as bash does (x{a,b}y is xay xby, a{,.orig} is a
a.orig), so ash, which keeps them literal, runs the same words. A word
holding $( ) or a backtick is left as it is, for the check to refuse.

rewrite(text) turns every append-assignment NAME+=VALUE in code (lex.py's
mask: never inside quotes' literal text, comments, heredocs or $(( ))) into
NAME="${NAME}"VALUE (NAME="${NAME} ..." when VALUE is one
double-quoted string): the same string in any POSIX shell, since adjacent
words join. An array append, NAME+=(...), is left as it is: check.py
refuses it, and it is hand work. Returns the text and how many it changed.
"""
import re
from lex import mask, arith_spans, inside

_APPEND = re.compile(r"(?:^|(?<=[\s;&|(]))([A-Za-z_][A-Za-z_0-9]*)\+=(?!\()", re.M)


def _word_end(m, i):
    """End of the shell word starting at i in a mask: unquoted blank or
    operator, with $( ), ${ } and backticks walked as one piece."""
    n = len(m)
    depth = 0
    while i < n:
        c = m[i]
        if c == "\\":
            i += 2
            continue
        if c == "`":
            j = m.find("`", i + 1)
            i = n if j < 0 else j + 1
            continue
        if c == "$" and i + 1 < n and m[i + 1] in "({":
            depth += 1
            i += 2
            continue
        if depth and c in "({":
            depth += 1
        elif depth and c in ")}":
            depth -= 1
        elif not depth and (c in " \t\n;&|<>" or c == ")"):
            return i
        i += 1
    return n


def rewrite(text):
    m = mask(text)
    arith = arith_spans(m)
    edits = []
    for hit in _APPEND.finditer(m):
        if inside(hit.start(), arith):
            continue
        name = hit.group(1)
        vstart = hit.end()
        vend = _word_end(m, vstart)
        val = text[vstart:vend]
        if len(val) >= 2 and val[0] == '"' and val[-1] == '"' and m[vend - 1] == '"' and '"' not in m[vstart + 1:vend - 1]:
            new = f'{name}="${{{name}}}{val[1:]}'          # one double-quoted string: joined inside it
        else:
            new = f'{name}="${{{name}}}"{val}'
        edits.append((hit.start(), vend, new))
    for a, b, new in reversed(edits):
        text = text[:a] + new + text[b:]
    return text, len(edits)


_SEP = " \t\n;|&<>"


def _expand(w, m):
    """One word, with its mask, to the words bash's brace expansion makes."""
    depth, start, skip = 0, None, 0
    for i, c in enumerate(m):
        if skip:                                   # inside ${...}: never expanded
            skip += {"{": 1, "}": -1}.get(c, 0)
            continue
        if c == "{" and i and m[i - 1] == "$":
            skip = 1
            continue
        if c == "{":
            if depth == 0:
                start = i
            depth += 1
        elif c == "}" and depth:
            depth -= 1
            if depth == 0:
                inner, im = w[start + 1:i], m[start + 1:i]
                parts, d, last = [], 0, 0
                for j, ch in enumerate(im):
                    if ch == "{":
                        d += 1
                    elif ch == "}":
                        d -= 1
                    elif ch == "," and d == 0:
                        parts.append((inner[last:j], im[last:j]))
                        last = j + 1
                if parts:
                    parts.append((inner[last:], im[last:]))
                else:
                    s = re.fullmatch(r"(-?\d+)\.\.(-?\d+)|([A-Za-z])\.\.([A-Za-z])", im)
                    if not s:
                        continue
                    if s.group(1):
                        a, b = int(s.group(1)), int(s.group(2))
                        r = range(a, b + 1) if a <= b else range(a, b - 1, -1)
                        parts = [(str(x), str(x)) for x in r]
                    else:
                        a, b = ord(s.group(3)), ord(s.group(4))
                        r = range(a, b + 1) if a <= b else range(a, b - 1, -1)
                        parts = [(chr(x), chr(x)) for x in r]
                pre, pm, post, qm = w[:start], m[:start], w[i + 1:], m[i + 1:]
                out = []
                for pw, pmk in parts:
                    out += _expand(pre + pw + post, pm + pmk + qm)
                return out
    return [w]


def braces(text):
    m = mask(text)
    edits = []
    for hit in re.finditer(r"(?<![$\\])\{[^\s{}]*(?:,|\.\.)[^\s{}]*\}", m):
        a = hit.start()
        while a > 0 and m[a - 1] not in _SEP:
            a -= 1
        b = _word_end(m, a)
        if edits and a < edits[-1][1]:
            continue
        w, wm = text[a:b], m[a:b]
        if "$(" in wm or "`" in wm:
            continue
        words = _expand(w, wm)
        if len(words) > 1:
            edits.append((a, b, " ".join(words)))
    for a, b, new in reversed(edits):
        text = text[:a] + new + text[b:]
    return text, len(edits)
