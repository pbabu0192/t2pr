# Reference

## worktree-status.sh output

Read-only. Fetches `origin` (silently ignores failure when offline), then prints:

| Key | Meaning |
|---|---|
| `WORKTREE=` | resolved absolute path |
| `MAIN_CHECKOUT=` | the primary clone this worktree belongs to |
| `BRANCH=` | checked-out branch, or `HEAD` when detached |
| `UPSTREAM=` | tracking ref, or `none` |
| `BASE=` | `origin/main` or `origin/master` |
| `UNMERGED_COMMITS=` | commits on the branch not reachable from base |
| `PR=` | `#123 OPEN\|MERGED\|CLOSED [draft] <url>`, `none`, or `unknown (gh unavailable)` |
| `BLOCK=` | must be resolved before removal |
| `WARN=` | worth telling the user, does not stop removal |
| `ERROR=` | bad path, exit 1 |

## Block conditions

1. Path is the main checkout, not a linked worktree.
2. `git status --porcelain` is non-empty (modified, staged, or untracked files).
3. Commits ahead of upstream.
4. Commits ahead of base with no upstream at all — the work exists nowhere else.
5. A PR for the branch is `OPEN`.

`PR=unknown` is not a block. Say the PR state could not be checked and let the user decide.

## remove-worktree.sh

```
remove-worktree.sh <worktree> [--delete-branch] [--force]
```

Reruns the status script itself, so the report is never stale. Exit codes: `1` git failure, `2` bad flag,
`3` refused because of blocks, `4` denied by the t2pr guard (teardown not approved in `status.yaml`).

`--force` copies the whole worktree to `<worktrees_root>/.trash/<name>-<timestamp>` before
`git worktree remove --force`. Tell the user the backup path and that nothing prunes it automatically.

## Common situations

**PR merged, branch stale** — clean removal, pass `--delete-branch`. If the PR was squash-merged, the
commits are not reachable from `origin/main`, so `git branch -d` refuses and the branch is kept. That is
expected; mention it and let the user run `-D` if they want.

**Work abandoned** — there are unpushed commits. Do not remove. Suggest pushing the branch first so the
work survives, or confirm explicitly that it is throwaway before `--force`.

**Worktree directory deleted by hand** — `git worktree list` shows it as `prunable`. No safety check is
possible or needed; just run `git -C <repo> worktree prune`.

**Repo moved or `gh` not authenticated** — `PR=unknown`. Check manually:
```bash
gh pr list --head <branch> --state all
```

## Manual equivalent

```bash
git -C <repo> worktree remove <worktrees_root>/<repo>/<slug>
git -C <repo> worktree prune
git -C <repo> branch -d feat/proj-226-slug
```
