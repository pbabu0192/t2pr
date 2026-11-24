# Safety model

Sessions run Copilot CLI with `--allow-all`. These layers keep it safe:

| Layer | What it does |
|---|---|
| Deny list | One file, `scripts/deny.txt`. The launchers print a warning and turn every deny line into a `--deny-tool` rule. Ticket sessions deny `git merge`, `git reset --hard`, `git clean -f`, `git branch -D`, `git checkout .`/`restore .`, PR close/edit, issue create/close/edit, Jira work item delete, repo delete, workflow run, secret set/delete. PR walkthrough sessions and their page builder are read-only: they also deny commit, push, checkout, switch, fetch, pull, PR create/review/merge/comment and Jira writes. Lines marked `ask` are not denied; the guard hook asks you first (below) |
| Guard hook | `scripts/guard.py`, installed by `install.sh` as a user-level Copilot `preToolUse` hook (`~/.copilot/hooks/t2pr-guard.json`). In t2pr sessions only (the launchers write a session marker) it enforces the same list against wrapped forms (`sh -c`, `$(…)`, `git -C`, `env …`, absolute paths), blocks force pushes and branch deletes, blocks `gh api` writes except PR comments, thread replies and thread resolves (ticket sessions only, and they ask), and blocks `git worktree add` without `approvals.implementation` and `git worktree remove` without `approvals.teardown` in `status.yaml`. Other Copilot sessions are untouched. It checks that an approval is recorded, not who recorded it |
| Ask first | In ticket sessions, `git commit`/`push`, `gh pr create/review/merge/comment`, PR thread replies/resolves and Jira work item create/edit/transition run only after your yes at Copilot's permission prompt (the guard answers `ask`). Exception: commit and push in the data repo run without a prompt, because you approved the knowledge lines in the capture form; the command must name the data repo (`git -C <data repo>` or `cd <data repo> &&`), with no `-c` options, variables or nested repo. Without the guard hook installed, the launchers deny these commands instead. Skill scripts cannot show the prompt, so `guard-check.sh` refuses `ask` commands |
| Filesystem | `--add-dir` gives full read/write to `repos_root`, `worktrees_root` and scratch dirs (no read-only mode exists). Main clones are never edited, only worktrees; that is a behavioural rule, not a permission boundary |
| Human gates | Stop before: freezing scope and plan; creating or updating tracker issues; starting implementation; changing the owning repo; deleting a worktree. After your approval of the draft, Jira create/edit/transition ask you again at Copilot's prompt; GitHub issue writes are denied, so the agent gives you the exact command |
| Ownership | Implements only in the owning repo; other repos get a `cross-repo-handoff.md` for a fresh session there |
| Git | Never force-pushes or deletes a remote branch (also through `git -c remote.*.push`) |
| Subagents | One bounded question each; return evidence, never broaden scope, mutate the tracker or make product decisions |
| Notifications | On `waiting_human`/`blocked`: macOS notification (`osascript`; skipped elsewhere), plus an in-pane `herdr` cue when `$HERDR_ENV` is set |
| Data | `tasks/`, `proposals/`, `prs/`, `verify-change/`, `repositories.local.yaml` stay local. Keep credentials out. Store ticket text, code excerpts and internal links only where your organisation allows; never send them to third-party services without approval |

Use `/remote` when a session must stay reachable from GitHub web or mobile.
