#!/usr/bin/env python3
"""android-elf.py [API] FOLDER...: every program and library under FOLDER
made one the loaders from API on (default 24) read without a word.

The linker writes three things Android learnt of later, and its loader prints
a warning for each at every start: DF_1_PIE among the flags, a program's own
mark, which no Android reads; the marks of arm64's branch protection and
vector calls, read from API 31; and RPATH, which none reads, RUNPATH being
its successor. They are taken out in place, the file's size and everything
else as they were. After termux-elf-cleaner 3.0.1, which does the same. And a
colon before the first folder of RUNPATH, as cmake leaves one, an empty name.

It stops at a program whose own thread-local block is aligned to less than
Android's C library asks, 64 bytes on 64-bit and 32 on 32-bit: that one would
not start, and no mark changed after the link mends it. And at a program the
loader starts that names no libc.so: the linker took the archive libc.a, whose
copy of the C library no loader has set up; a library like that is named.
"""
import os, struct, sys

NULL, RPATH, FLAGS_1 = 0, 15, 0x6FFFFFFB
# DF_1_NOW, DF_1_GLOBAL, DF_1_NODELETE: what Android 7 knows
KNOWN = 0x1 | 0x2 | 0x8
LATER = {0x70000001, 0x70000003, 0x70000005}  # arm64's BTI_PLT, PAC_PLT, VARIANT_PCS
LOAD, DYNAMIC, INTERP, TLS = 1, 2, 3, 7
NEEDED, STRTAB, RUNPATH = 1, 5, 29
ARM64 = 183


def fix(path, api):
    """The file's own marks changed in place; what was changed, or None for a
    file that is no dynamic ELF."""
    with open(path, "r+b") as f:
        head = f.read(64)
        if head[:4] != b"\x7fELF" or len(head) < 52 or head[5] != 1:
            return None
        wide = head[4] == 2
        machine = struct.unpack_from("<H", head, 18)[0]
        if wide:
            phoff, (phsize, phnum) = struct.unpack_from("<Q", head, 32)[0], struct.unpack_from("<HH", head, 54)
        else:
            phoff, (phsize, phnum) = struct.unpack_from("<I", head, 28)[0], struct.unpack_from("<HH", head, 42)
        f.seek(phoff)
        table = f.read(phsize * phnum)
        parts, loads = [], []
        for i in range(phnum):
            if wide:
                kind, _, at, addr, _, size, _, align = struct.unpack_from("<IIQQQQQQ", table, i * phsize)
            else:
                kind, at, addr, _, size, _, _, align = struct.unpack_from("<IIIIIIII", table, i * phsize)
            parts.append((kind, at, size, align))
            if kind == LOAD:
                loads.append((addr, at, size))
        kinds = {p[0] for p in parts}
        least = 64 if wide else 32
        for kind, _, _, align in parts:
            if kind == TLS and INTERP in kinds and align < least:
                sys.exit(f"{path}: its thread-local block is aligned to {align}, Android asks {least}")
        done = []
        for kind, at, size, _ in parts:
            if kind != DYNAMIC:
                continue
            entry = "<qQ" if wide else "<iI"
            n = struct.calcsize(entry)
            f.seek(at)
            rows = list(struct.iter_unpack(entry, f.read(size - size % n)))
            named = [v for t, v in rows if t == NEEDED]
            text = next((v for t, v in rows if t == STRTAB), 0)
            text = next((a + text - v for v, a, s in loads if v <= text < v + s), 0)
            libc = False
            for v in named:
                f.seek(text + v)
                libc |= f.read(8) == b"libc.so\0"
            if not libc:
                f.seek(0)
                if b"\xff Go buildinf:" in f.read():
                    pass  # Go's own, no C in it: it asks the kernel itself
                elif INTERP in kinds:
                    sys.exit(f"{path}: names no libc.so: the archive libc.a went into it")
                else:
                    print(f"android-elf: {path} names no libc.so")
            kept = []
            for tag, value in rows:
                if tag == RPATH or (machine == ARM64 and tag in LATER and api < 31):
                    done.append(hex(tag))
                    continue
                if tag == RUNPATH:
                    f.seek(text + value)
                    way = f.read(4096).split(b"\0")[0]
                    if way[:1] == b":":
                        done.append("no folder before a colon in RUNPATH")
                        value += len(way) - len(way.lstrip(b":"))
                if tag == FLAGS_1 and value & ~KNOWN:
                    done.append(f"flags {hex(value)}")
                    value &= KNOWN
                kept.append((tag, value))
            if done:
                kept += [(NULL, 0)] * (len(rows) - len(kept))
                f.seek(at)
                f.write(b"".join(struct.pack(entry, *r) for r in kept))
        return done


def main(argv):
    api = 24
    if argv and argv[0].isdigit():
        api = int(argv.pop(0))
    if not argv:
        sys.exit(__doc__)
    n = 0
    for folder in argv:
        for root, _, files in os.walk(folder):
            for name in files:
                path = os.path.join(root, name)
                if os.path.islink(path) or not os.path.isfile(path):
                    continue
                mode = os.stat(path).st_mode
                if mode & 0o600 != 0o600:
                    os.chmod(path, mode | 0o600)
                try:
                    n += bool(fix(path, api))
                finally:
                    if mode & 0o600 != 0o600:
                        os.chmod(path, mode)
    if n:
        print(f"android-elf: {n} programs and libraries made ones Android {api} reads")


if __name__ == "__main__":
    main(sys.argv[1:])
