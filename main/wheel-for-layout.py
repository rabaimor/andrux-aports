#!/usr/bin/env python3
"""wheel-for-layout.py PKGDIR ARGUMENT...: python3 -m installer ARGUMENT...,
with the programs and modules of a wheel put into the folders of the layout
file LAYOUT, where it names them otherwise than under its prefix; what the
wheel has for share is moved there after. Run by layout.sh's python3.
"""
import os
import re
import runpy
import shutil
import sys
import sysconfig

# never a module out of the folder of the recipes
del sys.path[0]
with open(os.environ["LAYOUT"]) as h:
    layout = dict(re.findall(r"^([A-Z]+)=(.*)$", h.read(), re.M))
pkgdir = sys.argv.pop(1)
FOLDERS = {"bin": "BINDIR", "lib": "LIBDIR", "{platlibdir}": "LIBDIR"}
scheme = sysconfig._INSTALL_SCHEMES["posix_prefix"]
for key, path in scheme.items():
    m = re.match(r"(\{\w+\})/(bin|lib|\{platlibdir\})(?=/|$)", path)
    if m:
        there = os.path.relpath("/" + layout[FOLDERS[m[2]]], "/" + layout["PREFIX"])
        scheme[key] = f"{m[1]}/{there}{path[m.end():]}"
sys.argv[0] = "installer"
try:
    runpy.run_module("installer", run_name="__main__", alter_sys=True)
except SystemExit as end:
    if end.code:
        raise
old = f"{pkgdir}{layout['ROOT']}/{layout['PREFIX']}/share"
new = f"{pkgdir}{layout['ROOT']}/{layout['DATADIR']}"
if old != new and os.path.isdir(old):
    shutil.copytree(old, new, symlinks=True, dirs_exist_ok=True)
    shutil.rmtree(old)
