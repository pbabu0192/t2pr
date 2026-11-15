#!/bin/sh
# Asks scripts/guard.py whether a shell command is allowed in the current t2pr session.
# Skill scripts call this before a gated git command they run themselves (the Copilot hook only
# sees the outer script call). Outside a t2pr session everything is allowed.
# usage: guard-check.sh '<command>'   exit 0 allowed; exit 2 denied, reason on stderr
set -eu
[ "$#" -eq 1 ] || { echo "usage: guard-check.sh '<command>'" >&2; exit 2; }
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
python3 -I -c 'import json, sys; print(json.dumps({"toolName": "bash", "toolArgs": {"command": sys.argv[1]}}))' "$1" |
  python3 -I "$here/guard.py" >/dev/null
