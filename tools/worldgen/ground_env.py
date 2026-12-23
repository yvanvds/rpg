"""The virtual environment with Landlab that the detailed ground needs
(build_ground.py, check_ground.py). The coarse map does without."""

import importlib.util
import os
import sys

CACHE = os.path.join(os.path.expanduser("~"), ".cache", "rpg-worldgen")
VENV_VARIABLE = "RPG_WORLDGEN_VENV"


def enter(prog):
    """Goes on in the environment's Python, unless this is it already; exits
    with 2 when there is none."""
    venv = os.environ.get(VENV_VARIABLE) or os.path.join(CACHE, "ground")
    python = os.path.join(venv, "bin", "python")
    os.environ.setdefault("NUMBA_CACHE_DIR", os.path.join(CACHE, "numba"))
    if os.path.realpath(sys.prefix) != os.path.realpath(venv) and os.path.exists(python):
        if sys.dont_write_bytecode:
            os.environ["PYTHONDONTWRITEBYTECODE"] = "1"
        sys.stdout.flush()
        os.execv(python, [python, *sys.argv])
    if importlib.util.find_spec("landlab") is None:
        print(f"{prog}: it needs a virtual environment with Landlab in {venv} (or ${VENV_VARIABLE}); the commands to set it up "
              "are in docs/design/world-building.md, \"The detailed ground\"", file=sys.stderr)
        sys.exit(2)
