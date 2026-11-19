#!/bin/sh
# Asks scripts/guard.py whether a shell command is allowed in the current t2pr session.
# Skill scripts call this before a gated git command they run themselves (the Copilot hook only
# sees the outer script call). Outside a t2pr session everything is allowed. A command that needs
# the owner's permission ("ask") counts as denied here: a script cannot show Copilot's prompt, so
# the agent must run that command itself.
# usage: guard-check.sh '<command>'   exit 0 allowed; exit 2 denied, reason on stderr
set -eu
[ "$#" -eq 1 ] || { echo "usage: guard-check.sh '<command>'" >&2; exit 2; }
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
out=$(python3 -I -c 'import json, os, sys; print(json.dumps({"toolName": "bash", "cwd": os.getcwd(), "toolArgs": {"command": sys.argv[1]}}))' "$1" |
  python3 -I "$here/guard.py") || exit $?
case $out in
  *'"ask"'*)
    echo "t2pr guard: needs the owner's permission; run the command yourself so Copilot asks: $1" >&2
    exit 2
    ;;
esac
