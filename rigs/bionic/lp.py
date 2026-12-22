#!/usr/bin/env python3
"""lp.py IMAGE NAME OUT: one logical partition taken out of Android's super
partition, which lies in IMAGE, a disk image with a partition table. Android
10 and newer keep system in one; the format is AOSP's liblp's
(metadata_format.h): a geometry block, then a header with four tables, of
which the partitions and their extents are read here. OUT is written sparse.
"""
import json, struct, subprocess, sys

image, name, out = sys.argv[1:]
table = json.loads(subprocess.run(["sfdisk", "-J", image], capture_output=True, text=True, check=True).stdout)["partitiontable"]
sector = table.get("sectorsize", 512)
start = next(p["start"] for p in table["partitions"] if p.get("name") == "super") * sector
with open(image, "rb") as f:
    f.seek(start + 4096)
    magic, _, _, _, slots, _ = struct.unpack("<II32sIII", f.read(52))
    assert magic == 0x616C4467, "no geometry block"
    at = start + 3 * 4096
    f.seek(at)
    head = f.read(4096)
    magic, _, _, size = struct.unpack_from("<IHHI", head)
    assert magic == 0x414C5030, "no metadata header"
    tables = [struct.unpack_from("<III", head, 80 + 12 * i) for i in range(4)]

    def entries(i):
        off, n, width = tables[i]
        f.seek(at + size + off)
        data = f.read(n * width)
        return [data[k * width:(k + 1) * width] for k in range(n)]

    extents = [struct.unpack_from("<QIQI", e) for e in entries(1)]
    found = {}
    for e in entries(0):
        label, _, first, n, _ = struct.unpack_from("<36sIIII", e)
        found[label.rstrip(b"\0").decode()] = extents[first:first + n]
    if not found.get(name):
        sys.exit(f"no {name} in it, but " + " ".join(k for k, v in found.items() if v))
    with open(out, "wb") as o:
        for sectors, kind, data, _ in found[name]:
            left = sectors * 512
            if kind == 0:       # linear: data is its first sector in super
                f.seek(start + data * 512)
            while left:
                part = f.read(min(left, 1 << 22)) if kind == 0 else bytes(min(left, 1 << 22))
                o.write(part) if part.strip(b"\0") else o.seek(len(part), 1)
                left -= len(part)
        o.truncate()
