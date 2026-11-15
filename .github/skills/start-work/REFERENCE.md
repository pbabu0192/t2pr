# Reference

## Layout

```
<worktrees_root>/               # from repositories.local.yaml, else ~/worktrees
  orders-service/
    proj-226-error-handling/    # branch feat/proj-226-error-handling
    proj-134-mapping-fix/
  platform-infrastructure/
    proj-301-vnet/              # branch feat-proj-301/vnet
```

Directory name = branch with a leading `feat`, `fix` or `chore` prefix stripped and `/` replaced by `-`.

## Env file copying

Worktrees start clean, so gitignored local config does not come across. The script copies untracked +
ignored files matching:

- `.env`, `.env.*`
- `local.properties`
- `*.local.yml`, `*.local.yaml`, `*.local.json`

Anything else (credentials directories, IDE settings, build caches) is left alone. If a build fails in a
fresh worktree because of a missing local file, copy it explicitly and tell the user which file it was.

## Script output

Parse these `KEY=value` lines from stdout:

- `WORKTREE=` — created path
- `EXISTING_WORKTREE=` — branch was already checked out; use this path, nothing was created
- `BRANCH=`, `BASE=` — branch created and its start point
- `COPIED=` — one line per env file copied

Exit codes: `1` base branch missing, `2` bad flag, `3` branch exists (rerun with `--existing`),
`4` denied by the t2pr guard (implementation not approved in `status.yaml`; ask the user).

## Edge cases

**Detached HEAD or dirty main checkout** — irrelevant. Worktrees do not touch the working tree of the
original checkout, so no stash is needed.

**No remote / offline** — pass `--no-fetch`. The script falls back to the local base branch.

**Submodules** — not handled. After creating, run `git -C <worktree> submodule update --init` if the repo
uses them.

**Disk** — each worktree is a full working copy. If the user has many, offer to list and clean:

```bash
git -C <repo> worktree list
git -C <repo> worktree remove <worktrees_root>/<repo>/<slug>
git -C <repo> worktree prune
```

`worktree remove` refuses when there are uncommitted changes; report that rather than using `--force`.

## Manual equivalent

```bash
git -C <repo> fetch origin main
git -C <repo> worktree add -b feat/proj-226-slug <worktrees_root>/orders-service/proj-226-slug origin/main
```
