#!/usr/bin/env bash
# Create a git worktree for a new branch off a base branch.
# Usage: new-worktree.sh <repo-path> <base-branch> <new-branch> [--no-fetch] [--existing]
# Exit codes: 1 base branch missing, 2 bad flag, 3 branch exists, 4 denied by the t2pr guard.
set -euo pipefail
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

REPO=${1:?repo path required}
BASE=${2:?base branch required}
BRANCH=${3:?new branch required}
shift 3

FETCH=1
EXISTING=0
for arg in "$@"; do
  case "$arg" in
    --no-fetch) FETCH=0 ;;
    --existing) EXISTING=1 ;;
    *) echo "unknown flag: $arg" >&2; exit 2 ;;
  esac
done

REPO=$(cd "$REPO" && git rev-parse --show-toplevel)
NAME=$(basename "$REPO")
SLUG=$(printf '%s' "$BRANCH" | sed -E 's#^(feat|fix|chore)[/-]##; s#/#-#g')
WT_ROOT=$(t2pr_registry_get worktrees_root)
WT_ROOT=${WT_ROOT:-$HOME/worktrees}
WT_ROOT=${WT_ROOT/#\~/$HOME}
DEST="${WT_ROOT%/}/$NAME/$SLUG"

git -C "$REPO" worktree prune

# Already checked out somewhere? Just report it.
if EXIST=$(git -C "$REPO" worktree list --porcelain | awk -v b="refs/heads/$BRANCH" '
    /^worktree /{wt=$2} /^branch /{if($2==b){print wt; exit}}'); then
  if [ -n "$EXIST" ]; then
    echo "EXISTING_WORKTREE=$EXIST"
    echo "BRANCH=$BRANCH"
    exit 0
  fi
fi

if [ "$FETCH" = 1 ] && git -C "$REPO" remote get-url origin >/dev/null 2>&1; then
  git -C "$REPO" fetch --quiet origin "$BASE" || git -C "$REPO" fetch --quiet origin
fi

if git -C "$REPO" show-ref --verify --quiet "refs/remotes/origin/$BASE"; then
  START="origin/$BASE"
elif git -C "$REPO" show-ref --verify --quiet "refs/heads/$BASE"; then
  START="$BASE"
else
  echo "base branch '$BASE' not found locally or on origin" >&2
  exit 1
fi

t2pr_guard "git worktree add $DEST" || exit 4

mkdir -p "$(dirname "$DEST")"

if git -C "$REPO" show-ref --verify --quiet "refs/heads/$BRANCH"; then
  if [ "$EXISTING" = 0 ]; then
    echo "branch '$BRANCH' already exists; rerun with --existing to reuse it" >&2
    exit 3
  fi
  git -C "$REPO" worktree add "$DEST" "$BRANCH"
else
  git -C "$REPO" worktree add --no-track -b "$BRANCH" "$DEST" "$START"
fi

# Copy untracked local config that git ignores but the build needs.
while IFS= read -r f; do
  case "$(basename "$f")" in
    .env|.env.*|local.properties|*.local.yml|*.local.yaml|*.local.json)
      mkdir -p "$DEST/$(dirname "$f")"
      cp "$REPO/$f" "$DEST/$f"
      echo "COPIED=$f"
      ;;
  esac
done < <(git -C "$REPO" ls-files --others --ignored --exclude-standard 2>/dev/null || true)

echo "WORKTREE=$DEST"
echo "BRANCH=$BRANCH"
echo "BASE=$START"
