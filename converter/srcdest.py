#!/usr/bin/env python3
"""srcdest.py SRCDEST REPORTS NAME...: each converted recipe's sources linked
into abuild's download folder from the seed's cache, by the names its
APKBUILD gives them, as its report in REPORTS lists them, so abuild fetches nothing
the seed already fetched; abuild's own sha512 check still runs on each.
A hard link where the cache shares the folder's filesystem, else a copy.
"""
import json, os, shutil, sys

dest = sys.argv[1]
for n in sys.argv[3:]:
    rep = json.load(open(os.path.join(sys.argv[2], os.path.basename(n) + ".json")))
    for fname, cache in rep.get("sources", []):
        to = os.path.join(dest, fname)
        if os.path.exists(to):
            continue
        try:
            os.link(cache, to)
        except OSError:
            shutil.copy2(cache, to)
        print(f"{rep['name']}: {fname}")
