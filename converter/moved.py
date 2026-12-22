"""moved.py: what a recipe's steps change that a later step reads.

Termux runs every step in one shell. abuild runs prepare() and build() in
one process and package() in another, under fakeroot, which reads the
APKBUILD again, so what a build step put in a variable is gone there.
across(text) finds, in a whole APKBUILD, each variable a step of prepare()
or build() sets and one of package()'s reads, and has build() write them
down as it ends (_keep) and package() read them back as it starts (_kept),
both layout.sh's.

folder(F, in_src) is the folder a recipe's steps make the source folder, as
a path under the archive's own, or "": Termux's configure step looks for a
build system only once they ran.
"""
import re
from ashfix import _word_end
from lex import mask

BUILD_STEPS = ("_post_get_source", "_pre_configure", "_configure", "_post_configure", "_make")
PACKAGE_STEPS = ("package", "_make_install", "_post_make_install", "_install_license", "_pre_massage", "_post_massage")
_FUNC = re.compile(r"^([A-Za-z_][A-Za-z_0-9]*)\(\) \{\n(.*?)^\}\n", re.M | re.S)
_SET = re.compile(r"[ \t]*(?:export[ \t]+)?([A-Za-z_][A-Za-z_0-9]*)\+?=")


def assigned(text):
    """The variables a function's text sets at its own level: a statement of
    assignments alone, exported or not; never a value given to one command,
    never a name the function declares local."""
    m = mask(text)
    local = set()
    for hit in re.finditer(r"(?:^|(?<=[\s;]))local\s+([^\n;]*)", m):
        local |= set(re.findall(r"(?:^|\s)([A-Za-z_][A-Za-z_0-9]*)", hit.group(1)))
    out = set()
    for start in re.finditer(r"(?:^|(?<=[;{]))", m, re.M):
        i, found = start.start(), []
        while (hit := _SET.match(m, i)):
            found.append(hit.group(1))
            i = _word_end(m, hit.end())
        if found and re.match(r"[ \t]*(?:$|[;\n]|&&|\|\|)", m[i:i + 200] + "\n", re.M):
            out |= set(found)
    return out - local


def across(text):
    """The APKBUILD with _keep and _kept where a variable crosses over."""
    funcs = {m.group(1): m.group(2) for m in _FUNC.finditer(text)}
    if "build" not in funcs or "package" not in funcs:
        return text, []
    helpers = [f for f in funcs if f not in BUILD_STEPS + PACKAGE_STEPS + ("prepare", "build", "unpack")
               and not f.startswith("_split_")]
    before = set().union(*(assigned(funcs[f]) for f in (*BUILD_STEPS, *helpers) if f in funcs))
    # the text itself: lex.py's mask blanks a plain $name inside double quotes
    after = "\n".join(funcs[f] for f in funcs if f in PACKAGE_STEPS or f in helpers or f.startswith("_split_"))
    names = sorted(n for n in before if re.search(r"\$\{?" + n + r"(?![A-Za-z_0-9])", after))
    if not names:
        return text, []
    build, package = funcs["build"], funcs["package"]
    text = text.replace("build() {\n" + build + "}\n", "build() {\n" + build
                        + "\t# package() runs in a process of its own: what the steps above set, kept for it\n"
                        + "\t_keep " + " ".join(names) + "\n}\n", 1)
    text = text.replace("package() {\n" + package + "}\n", "package() {\n\t_kept\n" + package + "}\n", 1)
    return text, names


def folder(F, in_src):
    """See above. Read in the recipe's own names, before they are renamed."""
    at = ""
    for step in ("post_get_source", "pre_configure"):
        t = F.get("termux_step_" + step, "")
        for var in ("SRCDIR",) + (("BUILDDIR",) if in_src and re.search(r'TERMUX_PKG_SRCDIR="?\$\{?TERMUX_PKG_BUILDDIR', t) else ()):
            m = re.search(r'TERMUX_PKG_' + var + r'(?:\+=["\']?/?|="?\$\{?TERMUX_PKG_' + var + r'\}?"?/)([\w./-]+)', t)
            if m:
                at = (at + "/" + m.group(1).strip("/")).strip("/")
    return at
