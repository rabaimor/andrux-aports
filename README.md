# andrux-aports: the recipes

How every package of [andrux](https://github.com/rabaimor/andrux) is built, one folder a package, in the shape of Alpine's aports: about 450 recipes for programs that run on Android against its own C library, bionic.

**Not released yet.** They are here so that nothing is built from what is not public. Today they are built on a PC, for 64-bit ARM; building them on the phone itself, which will be the default, is being made. Two packages can't be built from here yet, since their sources aren't public: `batteryinfo` and `lggr`.

- `main/`: the recipes, each an `APKBUILD` with its patches; `layout.sh` at its top holds the layout's paths for all of them.
- `builder/`: what builds them: the toolchain, a clean room for each package, and the checks on what comes out.
- `converter/`: makes a first recipe out of Alpine's or Termux's.
- `hand/`: recipes still to be done by hand.
- `rigs/`: how a package is tried on plain Android without a phone, `rigs/bionic/`, and older scratch scripts.
- `base/`: the older recipes of the base, for pacman, retiring.
- `trials/`: packages made only to measure something, never shipped.

The layout and the toolchain come from the environment; no recipe holds a path of its own.
