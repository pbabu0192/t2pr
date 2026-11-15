#!/usr/bin/env bash
# Remove a worktree, refusing when worktree-status.sh reports a BLOCK.
# Usage: remove-worktree.sh <worktree-path> [--delete-branch] [--force]
set -uo pipefail

# Exit codes: 1 git failure, 2 bad flag, 3 refused because of blocks, 4 denied by the t2pr guard.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# In a t2pr engine this skill sits at <engine>/.github/skills/<skill>/scripts/.
T2PR_ENGINE=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
t2pr_registry_get() { # <key>: a top-level key of the workbench registry, if any
  [ -f "$T2PR_ENGINE/scripts/roots.sh" ] || return 0
  local data
  data=$(script_dir="$T2PR_ENGINE/scripts" sh -c '. "$script_dir/roots.sh" && printf %s "$data_root"' 2>/dev/null) || return 0
  sed -n "s/^$1:[[:space:]]*//p" "$data/repositories.local.yaml" 2>/dev/null | sed 's/[[:space:]]*#.*$//' | head -n 1
}
t2pr_guard() { # <command>: ask the t2pr guard (the Copilot hook only sees this script's call)
  [ -x "$T2PR_ENGINE/scripts/guard-check.sh" ] || return 0
  "$T2PR_ENGINE/scripts/guard-check.sh" "$1"
}
WT=${1:?worktree path required}
shift

DEL_BRANCH=0
FORCE=0
for arg in "$@"; do
  case "$arg" in
    --delete-branch) DEL_BRANCH=1 ;;
    --force) FORCE=1 ;;
    *) echo "unknown flag: $arg" >&2; exit 2 ;;
  esac
done

REPORT=$("$HERE/worktree-status.sh" "$WT") || { printf '%s\n' "$REPORT"; exit 1; }
printf '%s\n' "$REPORT"

BLOCKS=$(printf '%s\n' "$REPORT" | grep -c '^BLOCK=' || true)
if [ "$BLOCKS" -gt 0 ] && [ "$FORCE" = 0 ]; then
  echo "REFUSED=$BLOCKS blocking condition(s); resolve them or rerun with --force"
  exit 3
fi

WT_ABS=$(printf '%s\n' "$REPORT" | sed -n 's/^WORKTREE=//p')
MAIN=$(printf '%s\n' "$REPORT" | sed -n 's/^MAIN_CHECKOUT=//p')
BRANCH=$(printf '%s\n' "$REPORT" | sed -n 's/^BRANCH=//p')

t2pr_guard "git worktree remove $WT_ABS" || exit 4

if [ "$FORCE" = 1 ] && [ "$BLOCKS" -gt 0 ]; then
  TRASH=$(t2pr_registry_get worktrees_root)
  TRASH=${TRASH:-$HOME/worktrees}
  TRASH=${TRASH/#\~/$HOME}
  BAK="${TRASH%/}/.trash/$(basename "$WT_ABS")-$(date +%Y%m%d%H%M%S)"
  mkdir -p "$(dirname "$BAK")"
  cp -R "$WT_ABS" "$BAK" && echo "BACKUP=$BAK"
  git -C "$MAIN" worktree remove --force "$WT_ABS" || exit 1
else
  git -C "$MAIN" worktree remove "$WT_ABS" || exit 1
fi
echo "REMOVED=$WT_ABS"

git -C "$MAIN" worktree prune
echo "PRUNED=ok"

if [ "$DEL_BRANCH" = 1 ] && [ "$BRANCH" != "HEAD" ]; then
  # -d only: refuses to drop a branch that is not merged into its upstream/HEAD.
  if git -C "$MAIN" branch -d "$BRANCH" 2>/dev/null; then
    echo "BRANCH_DELETED=$BRANCH"
  else
    echo "BRANCH_KEPT=$BRANCH (not merged; delete manually with 'git -C $MAIN branch -D $BRANCH')"
  fi
fi
