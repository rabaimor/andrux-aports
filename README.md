# The recipes

Every package's recipe, one folder a package, as Alpine's aports.

- `main/`: the APKBUILDs, `layout.sh` at its top, the layout's paths for
  every recipe.
- `trials/`: packages made only to measure something, never shipped.
- `base/`: the base's PKGBUILDs and pacman's build scripts, retiring as
  each becomes an APKBUILD in `main/`.
- `rigs/`: scratch scripts that build one recipe by hand.

Nothing here holds a path of its own; the layout and the toolchain come
from the environment.
