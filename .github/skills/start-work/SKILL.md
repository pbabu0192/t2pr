---
name: start-work
description: Start work in a fresh git worktree, never the main checkout. Use at Implement, or when the user says start work, new branch, worktree, or pick up a ticket.
---

# Start work in a worktree

Never edit code in the main checkout. Every task gets its own worktree.

In a t2pr ticket session this is the Implement step: `approvals.implementation` must be set in
`status.yaml` first. The script asks the t2pr guard and stops without it.

## Workflow

1. **Detect context**: run `git rev-parse --show-toplevel` in cwd. That repo is the default.
2. **Read the registry** when the workbench has one (`repositories.local.yaml` in the workbench
   checkout): the repo's `default_branch` and `branch_pattern`, and `worktrees_root`.
3. **Ask the user** with a single `ask_user` form (skip only if the user or the ticket already gave
   everything):
   - `repo`: default the current repo path. Free text so another local repo can be given.
   - `base_branch`: default the registry's `default_branch`, else `main`.
   - `task`: what they are trying to do, e.g. "fix return error handling, PROJ-226". Free text.
   - `branch`: new branch name. Optional: leave blank to derive it from `task`. Pre-fill from the
     naming rules below when a ticket key is already known.
   - `fetch`: boolean, default true (fetch origin before branching).
4. **Derive the branch** if `branch` is blank, from `task` with the naming rules below. Pull the
   ticket key out of `task` if one is present (e.g. `PROJ-226`, `#226`); if none, drop the ticket
   segment. Show the derived name in the confirmation line so it can be corrected.
5. **Create**: run the helper from this skill's folder:
   ```bash
   <skill dir>/scripts/new-worktree.sh <repo> <base_branch> <branch> [--no-fetch]
   ```
   It asks the t2pr guard, prunes stale worktrees, fetches, creates the branch off
   `origin/<base>`, adds the worktree at `<worktrees_root>/<repo-name>/<slug>`, and copies
   untracked local env files. `worktrees_root` comes from the registry, else `~/worktrees`.
6. **Confirm**: print the worktree path and branch, e.g.
   `Worktree: ~/worktrees/orders-service/proj-226-error-handling on feat/proj-226-error-handling (off origin/main)`.
   In a ticket session, write `branch` and `worktree_path` to `status.yaml` now.
7. **Tell the user to switch cwd**: the statusline and session cwd stay on the old checkout until the
   user runs `/cwd` themselves; slash commands can't be issued by the agent. End the confirmation
   with a copy-pasteable line:
   ```
   /cwd <worktrees_root>/<repo-name>/<slug>
   ```
8. **Work there**: from now on every path, `view`, `edit`, and `bash` call targets the worktree path.
   Pass `-C <worktree>` to git and `cd <worktree> && ...` in bash (cwd does not persist between
   calls). Never write into the original checkout.

## Branch naming

Use the repo's `branch_pattern` from the registry, e.g. `feat/<ticket>-<short-slug>`: `<ticket>` is
the lowercase ticket key, `<short-slug>` the slug below. With no pattern, use `feat/<short-slug>`.

Slug: lowercase, hyphenated, ≤4 words. When deriving from `task`, keep the meaningful nouns and verbs
and drop filler ("fix the", "issue with", "please"). The worktree directory name is the branch with
`/` → `-` and a leading `feat`, `fix` or `chore` prefix dropped.

## Rules

- At least one of `task` or `branch` must be given. If both are blank, ask again.
- If the branch already exists, ask: reuse it (`--existing`) or pick a new name. Do not force-create.
- If a worktree for that branch already exists, just switch to it; do not create a duplicate.
- Base off `origin/<base_branch>`, not the local branch, unless the user says otherwise or there is
  no remote.
- Never run `git merge`, and never force-push. Commit and push only after the user's yes at
  Copilot's permission prompt; otherwise report "Changes ready to commit" with the worktree path,
  branch, and file list.
- Cleanup is the `finish-work` skill, after the work has landed.

See [REFERENCE.md](REFERENCE.md) for env-file copying, edge cases, and manual commands.
