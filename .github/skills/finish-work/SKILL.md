---
name: finish-work
description: "Finish work: guarded worktree teardown after the change landed. Use when the user says finish work, PR merged, remove or tidy worktrees. Run session-retro first."
---

# Finish work

Removing a worktree deletes an entire working copy. Never do it without a clean safety report and an
explicit confirmation from the user.

In a t2pr ticket session, set `approvals.teardown` in `status.yaml` after the user says yes; the
removal script asks the t2pr guard and stops without it.

Removal is the **last shell-dependent action of the session**. If the worktree is the session's own
working directory, every `bash` call after it fails with `No such file or directory`, because the
shell starts in a path that no longer exists. Everything that needs verifying must be verified first.

## Before you start

1. Run `session-retro` if it has not run. Teardown destroys the git history, diffs and test output it
   needs to cite.
2. Verify anything the user intends to keep **while the shell still works** — stashes (`git stash
   show --include-untracked --name-only <sha>`), backup branches, and any copy under
   `<worktrees_root>/.trash/`. Record stash SHAs, not `stash@{n}` indices, which shift.

## Workflow

1. **Pick the target** — default is the worktree the session is working in. If the user says "clean up
   stale ones", list candidates first:
   ```bash
   git -C <repo> worktree list
   ```
2. **Report** — always run this before proposing anything:
   ```bash
   <skill dir>/scripts/worktree-status.sh <worktree>
   ```
   It fetches origin and prints `KEY=value` lines. See [REFERENCE.md](REFERENCE.md) for the full set.
3. **Show the user** the branch, PR state, and every `BLOCK=` / `WARN=` line verbatim. Do not summarise a
   block away.
4. **If any `BLOCK=`** — stop. Explain what needs to happen first (push, open a PR, wait for merge,
   commit or discard changes). Offer `--force` only if the user, after seeing the blocks, still says
   remove it. `--force` takes a copy to `~/worktrees/.trash/` first.
5. **Confirm, then remove**:
   ```bash
   <skill dir>/scripts/remove-worktree.sh <worktree> [--delete-branch] [--force]
   ```
6. **Report** what was removed, whether the branch was deleted or kept, and any backup path.

## Guardrails

- Blocks on: main checkout passed by mistake, uncommitted or untracked changes, commits not pushed to
  upstream, local commits with no upstream at all, an open PR for the branch.
- Warns on: detached HEAD, repo stashes, gitignored env files that exist only in this worktree.
- Branch deletion uses `git branch -d` only. If git refuses, keep the branch and say so — never `-D`
  automatically.
- No merged PR and no merged commits does not automatically block, but say so plainly: "branch has N
  commits not on origin/main and no PR" before asking to confirm.
- Never run `git commit`, `git add`, `git push`, or `git merge` to clear a block. Report it and let the
  user act.
- Verify stashes, backup branches and trash copies before removal, never after — the shell is gone by
  then. If something could not be verified in time, say so explicitly and hand over the commands.
- After removal always `git worktree prune` (the script does it).

## Batch cleanup

When tidying several worktrees, run the status script on each and act only on the ones with zero
`BLOCK=` lines. Present the blocked ones as a list of "left alone, because …" — do not prompt per item.
