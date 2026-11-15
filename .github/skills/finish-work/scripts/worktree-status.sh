#!/usr/bin/env bash
# Safety report for a worktree before removal. Read-only: never deletes anything.
# Usage: worktree-status.sh <worktree-path>
set -uo pipefail

WT=${1:?worktree path required}
[ -d "$WT" ] || { echo "ERROR=path does not exist"; exit 1; }
WT=$(cd "$WT" && pwd -P)

git -C "$WT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "ERROR=not a git working tree"; exit 1; }

COMMON=$(git -C "$WT" rev-parse --path-format=absolute --git-common-dir)
MAIN=$(dirname "${COMMON%/}")
BRANCH=$(git -C "$WT" rev-parse --abbrev-ref HEAD)

echo "WORKTREE=$WT"
echo "MAIN_CHECKOUT=$MAIN"
echo "BRANCH=$BRANCH"

if [ "$WT" = "$MAIN" ]; then
  echo "BLOCK=this is the main checkout, not a linked worktree"
  exit 0
fi
[ "$BRANCH" = "HEAD" ] && echo "WARN=detached HEAD, commits here are unreachable by branch"

DIRTY=$(git -C "$WT" status --porcelain --untracked-files=normal)
if [ -n "$DIRTY" ]; then
  echo "BLOCK=uncommitted or untracked changes ($(printf '%s\n' "$DIRTY" | wc -l | tr -d ' ') paths)"
  printf '%s\n' "$DIRTY" | sed 's/^/  DIRTY: /'
fi

git -C "$WT" fetch --quiet origin 2>/dev/null

UPSTREAM=$(git -C "$WT" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null)
UP_FULL=$(git -C "$WT" rev-parse --symbolic-full-name '@{upstream}' 2>/dev/null)
# `worktree add -b` can leave the base branch as upstream; that is not a publish target.
case "$UP_FULL" in */"$BRANCH") ;; *) UPSTREAM="" ;; esac
if [ -n "$UPSTREAM" ]; then
  AHEAD=$(git -C "$WT" rev-list --count "$UPSTREAM..HEAD" 2>/dev/null || echo 0)
  echo "UPSTREAM=$UPSTREAM"
  [ "$AHEAD" -gt 0 ] && echo "BLOCK=$AHEAD commit(s) not pushed to $UPSTREAM"
else
  echo "UPSTREAM=none"
fi

# Base comparison: is every commit on this branch already on the base?
BASE=origin/main
git -C "$WT" show-ref --verify --quiet refs/remotes/origin/main || BASE=origin/master
if git -C "$WT" show-ref --verify --quiet "refs/remotes/$BASE"; then
  UNMERGED=$(git -C "$WT" rev-list --count "$BASE..HEAD" 2>/dev/null || echo 0)
  echo "BASE=$BASE"
  echo "UNMERGED_COMMITS=$UNMERGED"
  if [ "$UNMERGED" -gt 0 ] && [ -z "$UPSTREAM" ]; then
    echo "BLOCK=$UNMERGED local commit(s) exist nowhere but this worktree"
  fi
fi

STASH=$(git -C "$WT" stash list 2>/dev/null | wc -l | tr -d ' ')
[ "$STASH" != "0" ] && echo "WARN=$STASH stash entr(ies) in this repo, shared across worktrees"

# Gitignored local config lives only here and vanishes with the worktree.
while IFS= read -r f; do
  case "$(basename "$f")" in
    .env|.env.*|local.properties|*.local.yml|*.local.yaml|*.local.json)
      if [ ! -f "$MAIN/$f" ] || ! cmp -s "$WT/$f" "$MAIN/$f"; then
        echo "WARN=ignored file '$f' is unique to this worktree and will be lost"
      fi
      ;;
  esac
done < <(git -C "$WT" ls-files --others --ignored --exclude-standard 2>/dev/null || true)

if command -v gh >/dev/null 2>&1 && [ "$BRANCH" != "HEAD" ]; then
  PR=$(cd "$WT" && gh pr list --head "$BRANCH" --state all --limit 5 \
        --json number,state,isDraft,url 2>/dev/null)
  GH_RC=$?
  if [ "$GH_RC" != 0 ]; then
    echo "PR=unknown (gh could not query this repo)"
  elif [ -n "$PR" ] && [ "$PR" != "[]" ]; then
    printf '%s' "$PR" | python3 -c '
import json,sys
for p in json.load(sys.stdin):
    draft = " draft" if p["isDraft"] else ""
    print("PR=#%s %s%s %s" % (p["number"], p["state"], draft, p["url"]))
    if p["state"] == "OPEN":
        print("BLOCK=PR #%s is still open" % p["number"])
'
  else
    echo "PR=none"
  fi
else
  echo "PR=unknown (gh unavailable)"
fi
