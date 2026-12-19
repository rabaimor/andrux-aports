"""read.py: a Termux recipe read as Termux's builder reads it, and the seed's
own packages read for what each holds.

recipe(dir, arch) sources build.sh in bash with the builder's variables
set, each of the layout's paths as a placeholder @@NAME@@, so every value
comes back as the builder would see it, and every function the recipe
defines comes back by `declare -f`. Bash only reads here; nothing it reads
is run in the output. subpackage(file, name) reads a *.subpackage.sh the
same way. seed_files(db) reads the seed's pacman files database, each
package's paths under the root, for what the seed built: which recipes have
development files, documentation, static archives.
"""
import os, re, subprocess, tarfile
from lex import mask, FILL

# Termux's architectures by Alpine's name, and their bits
ARCHES = {"aarch64": ("aarch64", 64), "armv7": ("arm", 32), "x86_64": ("x86_64", 64)}

# Path variables given placeholders, so a value names them, not a path
PLACEHOLDERS = [
    "TERMUX_PREFIX", "TERMUX__PREFIX", "TERMUX_PREFIX_CLASSICAL", "TERMUX__ROOTFS",
    "TERMUX__PREFIX__ETC_DIR", "TERMUX__PREFIX__VAR_DIR", "TERMUX__PREFIX__TMP_DIR",
    "TERMUX__PREFIX__LIB_DIR", "TERMUX__PREFIX__LIBEXEC_DIR", "TERMUX__PREFIX__INCLUDE_DIR",
    "TERMUX__PREFIX__BIN_DIR", "TERMUX__PREFIX__SBIN_DIR", "TERMUX__PREFIX__DATA_DIR",
    "TERMUX__PREFIX__LIB_SUBDIR", "TERMUX__PREFIX__INCLUDE_SUBDIR", "ANDRUX__RUN_DIR",
    "TERMUX_PKG_SRCDIR", "TERMUX_PKG_BUILDDIR", "TERMUX_PKG_TMPDIR", "TERMUX_PKG_CACHEDIR",
    "TERMUX_PKG_HOSTBUILD_DIR", "TERMUX_PKG_MASSAGEDIR", "TERMUX_ANDROID_HOME",
    "TERMUX_STANDALONE_TOOLCHAIN", "TERMUX_PKG_API_LEVEL",
]

_SCRIPT = r'''
set +eu
TERMUX_ARCH="$1"; TERMUX_ARCH_BITS="$2"; TERMUX_PKG_BUILDER_DIR="$3"
@PRELUDE@
TERMUX_ON_DEVICE_BUILD=false; TERMUX_DEBUG_BUILD=false; TERMUX_PACKAGE_LIBRARY=bionic
TERMUX_HOST_PLATFORM=@@TERMUX_HOST_PLATFORM@@
TERMUX_PKG_NAME=$(basename "$3"); TERMUX_PKG_FORCE_CMAKE=false; TERMUX_PKG_BUILD_IN_SRC=false
TERMUX_PKG_HOSTBUILD=false; TERMUX_PKG_METAPACKAGE=false; TERMUX_PKG_PLATFORM_INDEPENDENT=false
TERMUX_PKG_CMAKE_BUILD=Ninja; TERMUX_PKG_MAKE_PROCESSES=@@TERMUX_PKG_MAKE_PROCESSES@@
command_not_found_handle() { echo "CNF $1" >&2; return 0; }
before=$(declare -F | awk '{print $3}')
source "$3/build.sh" >/dev/null 2>"$4"
for v in ${!TERMUX_PKG_@} ${!TERMUX_SUBPKG_@}; do
  if [[ "$(declare -p "$v")" == "declare -a"* ]]; then eval 'n=${#'"$v"'[@]}'; printf 'A\0%s\0%s\0' "$v" "$n"; eval 'printf "%s\0" "${'"$v"'[@]}"'
  else printf 'S\0%s\0%s\0' "$v" "${!v}"; fi
done
echo "@@FUNCS@@"
for f in $(declare -F | awk '{print $3}'); do
  grep -qxF "$f" <<<"$before" || { echo "@@F $f"; declare -f "$f"; }
done
'''


def _vars(raw):
    out = {}
    parts = raw.split("\0")
    i = 0
    while i + 2 < len(parts):
        if parts[i] == "S":
            out[parts[i + 1]] = parts[i + 2]
            i += 3
        elif parts[i] == "A":
            n = int(parts[i + 2])
            out[parts[i + 1]] = parts[i + 3:i + 3 + n]
            i += 3 + n
        else:
            i += 1
    return out


def recipe(path, arch):
    """(variables, functions, unknown commands at the top level) for one
    architecture, Alpine's name."""
    tarch, bits = ARCHES[arch]
    script = _SCRIPT.replace("@PRELUDE@", "\n".join(f"{p}=@@{p}@@" for p in PLACEHOLDERS))
    err = "/tmp/convert-err-%d" % os.getpid()
    raw = subprocess.run(["bash", "-c", script, "x", tarch, str(bits), path, err],
                         capture_output=True).stdout.decode("utf-8", "replace")
    head, _, tail = raw.partition("@@FUNCS@@\n")
    funcs, cur = {}, None
    for line in tail.splitlines(keepends=True):
        if line.startswith("@@F "):
            cur = line[4:].strip()
            funcs[cur] = ""
        elif cur:
            funcs[cur] += line
    cnf = []
    if os.path.exists(err):
        cnf = sorted({l.split()[1] for l in open(err, errors="replace") if l.startswith("CNF ")})
        os.unlink(err)
    return _vars(head), funcs, cnf


def subpackage(path, name):
    """A *.subpackage.sh's TERMUX_SUBPKG_ variables, read by bash."""
    raw = subprocess.run(
        ["bash", "-c", 'set +eu; TERMUX_PKG_NAME="$2"; TERMUX_ARCH=aarch64; '
         + "\n".join(f"{p}=@@{p}@@" for p in PLACEHOLDERS)
         + '\nsource "$1" >/dev/null 2>&1; for v in ${!TERMUX_SUBPKG_@}; do printf "S\\0%s\\0%s\\0" "$v" "${!v}"; done',
         "x", path, name], capture_output=True).stdout.decode("utf-8", "replace")
    return _vars(raw)


def body(fdef):
    """declare -f's text to the body's lines, indented one tab."""
    lines = fdef.rstrip("\n").split("\n")
    assert lines[1].strip() == "{" and lines[-1].strip() == "}", fdef[:80]
    masked = mask(fdef.rstrip("\n")).split("\n")
    out = []
    for l, m in zip(lines[2:-1], masked[2:-1]):
        if m[:1] == FILL:          # inside a heredoc or a quote: data, kept as it is
            out.append(l)
            continue
        stripped = l.lstrip(" ")
        lead = len(l) - len(stripped)
        out.append("\t" * (lead // 4) + " " * (lead % 4) + stripped)
    return "\n".join(out)


def seed_files(db):
    """{package name: [paths under the root]} from a pacman files database."""
    out = {}
    with tarfile.open(db, "r:*") as t:
        for m in t:
            if not m.name.endswith("/files"):
                continue
            name = re.sub(r"-[^-]+-[^-]+$", "", m.name.split("/")[0])
            lines = t.extractfile(m).read().decode("utf-8", "replace").splitlines()
            out[name] = [re.sub(r"^data/[^/]+/", "", l) for l in lines[1:] if l and not l.endswith("/")]
    return out
