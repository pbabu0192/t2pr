#!/bin/sh
set -eu

# Prints Copilot --deny-tool arguments from scripts/deny.txt for one scope, one per line, so a
# launcher can append them to "$@" without word-splitting the patterns.
#
# usage: deny-args.sh kickoff|prsum

[ "$#" -eq 1 ] || { echo 'usage: deny-args.sh kickoff|prsum' >&2; exit 2; }
case $1 in kickoff|prsum) ;; *) echo "unknown scope: $1" >&2; exit 2 ;; esac
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

awk -v scope="$1" '
  /^[[:space:]]*(#|$)/ { next }
  {
    s = $1
    p = $0; sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/, "", p); sub(/[[:space:]]+$/, "", p)
    if (s == "all" || s == scope) { print "--deny-tool"; print "shell(" p ")" }
  }
' "$script_dir/deny.txt"
