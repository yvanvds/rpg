#!/usr/bin/env bash
# Runs a build-time Blender script headless (docs/DESIGN.md, "Tech choices").
#
#     tools/blender/run.sh <script.py> [args...]
#
# Finds Blender ($BLENDER if set, else `blender` on PATH), checks that it is at
# least MIN_VERSION, and runs the script with `--background --python`. The
# arguments after the script are passed to it after Blender's `--`, so a script
# reads them from sys.argv after the "--" entry.
#
# Blender starts with the user's preferences, not --factory-startup, so the
# MPFB extension is enabled. A Python error in the script makes Blender, and so
# this wrapper, exit non-zero.
set -euo pipefail

MIN_VERSION="4.2"
BLENDER="${BLENDER:-blender}"

fail() {
	echo "tools/blender/run.sh: $*" >&2
	exit 2
}

if [ "$#" -lt 1 ]; then
	fail "usage: tools/blender/run.sh <script.py> [args...]"
fi

script="$1"
shift
[ -f "$script" ] || fail "no such script: $script"

if ! command -v "$BLENDER" >/dev/null 2>&1; then
	fail "Blender not found ('$BLENDER'). Install Blender $MIN_VERSION LTS or newer and put \`blender\` on PATH, or set BLENDER to its path."
fi

# The first line of `blender --version` is e.g. "Blender 5.2.4 LTS".
version="$("$BLENDER" --version 2>/dev/null | sed -n 's/^Blender \([0-9][0-9]*\.[0-9][0-9]*\(\.[0-9][0-9]*\)\{0,1\}\).*/\1/p' | head -n 1 || true)"
[ -n "$version" ] || fail "could not read the Blender version from '$BLENDER --version'."

lowest="$(printf '%s\n%s\n' "$MIN_VERSION" "$version" | sort -V | head -n 1)"
if [ "$lowest" != "$MIN_VERSION" ]; then
	fail "Blender $version is too old; $MIN_VERSION LTS or newer is needed ('$BLENDER')."
fi

exec "$BLENDER" --background --python-exit-code 1 --python "$script" -- "$@"
