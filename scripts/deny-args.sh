#!/bin/sh
set -eu

# Prints Copilot --deny-tool arguments from scripts/deny.txt for one scope, one per line, so a
# launcher can append them to "$@" without word-splitting the patterns.
#
# usage: deny-args.sh kickoff|prsum

[ "$#" -eq 1 ] || { echo 'usage: deny-args.sh kickoff|prsum' >&2; exit 2; }
case $1 in kickoff|prsum) ;; *) echo "unknown scope: $1" >&2; exit 2 ;; esac
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

# `ask` lines need the guard hook to show Copilot's permission prompt. Without the hook they are
# denied, so a machine that never ran `t2pr doctor` stays as strict as before.
hook=${COPILOT_HOME:-$HOME/.copilot}/hooks/t2pr-guard.json
ask=deny
python3 -I - "$hook" <<'PY' 2>/dev/null && ask=prompt
import json, sys
hooks = json.load(open(sys.argv[1])).get("hooks", {}).get("preToolUse", [])
sys.exit(0 if any("scripts/guard.py" in str(h.get("bash", "")) for h in hooks) else 1)
PY

# prsum runs with --allow-all, and only the hook can block `gh api <path> -X POST` (deny rules
# match a prefix). Without the hook, prsum must not start.
if [ "$1" = prsum ] && [ "$ask" = deny ]; then
  echo 'prsum needs the t2pr safety guard, which keeps it read-only on GitHub. Run: t2pr doctor' >&2
  exit 1
fi

awk -v scope="$1" -v ask="$ask" '
  /^[[:space:]]*(#|$)/ { next }
  {
    s = $1
    p = $0; sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/, "", p); sub(/[[:space:]]+$/, "", p)
    if (s == "all" || s == scope || (s == "ask" && ask == "deny")) { print "--deny-tool"; print "shell(" p ")" }
  }
' "$script_dir/deny.txt"
