"""lex.py: a shell text's code alone, for the rewrite and the check.

mask(text) returns a string of the same length and the same line breaks in
which everything that is data, not code, is blanked to FILL: the inside of
single quotes, of $'...', the literal text inside double quotes, comments
and heredoc bodies. What runs stays: words, operators, and every ${...},
$(...) and backtick inside double quotes. So a pattern found in the mask is
code, an awk program's += or a sed script's {a,b} never are, and a position
in the mask is the same position in the text.

arith_spans(masked) gives the spans of $(( ... )), whose += is POSIX.
"""
import re

FILL = "\x01"
_HEREDOC = re.compile(r"<<(-?)[ \t]*(['\"]?)([A-Za-z_][A-Za-z_0-9]*)\2")


def _blank(out, i, j):
    for k in range(i, j):
        if out[k] != "\n":
            out[k] = FILL


def _skip_dq(t, i, out):
    """t[i] is the opening double quote; blank its literal text, return the
    index after the closing quote."""
    i += 1
    n = len(t)
    while i < n:
        c = t[i]
        if c == "\\" and i + 1 < n:
            _blank(out, i, i + 2)
            i += 2
        elif c == '"':
            return i + 1
        elif c == "$" and i + 1 < n and t[i + 1] in "({":
            i = _skip_nested(t, i + 1, out)
        elif c == "`":
            j = t.find("`", i + 1)
            i = n if j < 0 else j + 1
        else:
            _blank(out, i, i + 1)
            i += 1
    return n


def _skip_nested(t, i, out):
    """t[i] is ( or {; walk to its match, code kept, quotes inside handled."""
    close = {"(": ")", "{": "}"}[t[i]]
    opener = t[i]
    depth = 1
    i += 1
    n = len(t)
    while i < n and depth:
        c = t[i]
        if c == "\\":
            i += 2
            continue
        if c == "'":
            j = t.find("'", i + 1)
            j = n - 1 if j < 0 else j
            _blank(out, i + 1, j)
            i = j + 1
            continue
        if c == '"':
            i = _skip_dq(t, i, out)
            continue
        if c == opener:
            depth += 1
        elif c == close:
            depth -= 1
        i += 1
    return i


def mask(t):
    out = list(t)
    n = len(t)
    i = 0
    pending = []          # heredoc delimiters whose bodies start at the next line
    word_start = True
    while i < n:
        c = t[i]
        if c == "\n":
            i += 1
            word_start = True
            for strip, delim in pending:
                # the body: every line up to the delimiter's own line
                while i < n:
                    e = t.find("\n", i)
                    e = n if e < 0 else e
                    line = t[i:e]
                    if (line.lstrip("\t") if strip else line) == delim:
                        i = e
                        break
                    _blank(out, i, e)
                    i = e + 1
            pending = []
            continue
        if c == "\\" and i + 1 < n:
            if t[i + 1] != "\n":
                _blank(out, i + 1, i + 2)
            i += 2
            word_start = False
            continue
        if c == "#" and word_start:
            e = t.find("\n", i)
            e = n if e < 0 else e
            _blank(out, i, e)
            i = e
            continue
        if c == "$" and i + 1 < n and t[i + 1] == "'":
            j = i + 2
            while j < n and t[j] != "'":
                j += 2 if t[j] == "\\" else 1
            _blank(out, i + 2, min(j, n))
            i = j + 1
            word_start = False
            continue
        if c == "'":
            j = t.find("'", i + 1)
            j = n if j < 0 else j
            _blank(out, i + 1, j)
            i = j + 1
            word_start = False
            continue
        if c == '"':
            i = _skip_dq(t, i, out)
            word_start = False
            continue
        if c == "<" and t.startswith("<<", i) and not t.startswith("<<<", i):
            m = _HEREDOC.match(t, i)
            if m:
                pending.append((m.group(1) == "-", m.group(3)))
                i = m.end()
                word_start = False
                continue
        word_start = c in " \t;&|()"
        i += 1
    return "".join(out)


def arith_spans(m):
    """Spans of $(( ... )) in a mask."""
    spans = []
    for s in re.finditer(r"\$\(\(", m):
        depth = 2
        i = s.end()
        while i < len(m) and depth:
            if m[i] == "(":
                depth += 1
            elif m[i] == ")":
                depth -= 1
            i += 1
        spans.append((s.start(), i))
    return spans


def inside(pos, spans):
    return any(a <= pos < b for a, b in spans)
