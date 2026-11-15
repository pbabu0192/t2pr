#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/roots.sh"
root=$data_root
tasks_dir="$root/tasks"
keyword=${1:-}

set -- "$tasks_dir"/*/learning.md
if [ ! -e "$1" ]; then
  echo "no learning.md files under tasks/"
  exit 0
fi

found=0
for file in "$tasks_dir"/*/learning.md; do
  [ -f "$file" ] || continue
  body=$(grep -v '^#' "$file" | grep -v '^[[:space:]]*$' || true)
  [ -n "$body" ] || continue
  if [ -n "$keyword" ] && ! printf '%s' "$body" | grep -qi -- "$keyword"; then
    continue
  fi
  found=1
  ticket=$(basename "$(dirname "$file")")
  printf '### %s\n\n' "$ticket"
  cat "$file"
  printf '\n---\n\n'
done

if [ "$found" -eq 0 ]; then
  if [ -n "$keyword" ]; then
    echo "no learning.md mentions '$keyword'"
  else
    echo "no ticket has written learning.md content yet"
  fi
fi
