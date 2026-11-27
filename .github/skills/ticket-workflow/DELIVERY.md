# Delivery: Implement, Verify, Handoff, Close

Steps 9–12 of the Ticket lifecycle in [SKILL.md](SKILL.md). Read this file once
`approvals.implementation` is set, before the first slice. Each step's **Complete when** is in
SKILL.md.

## Implement

Use `start-work` in the owning repository; set `branch` and `worktree_path` immediately. Execute
only approved slices. Each slice carries the unit tests proving its acceptance criteria and
`plan.md`'s failure modes, written in that slice, never deferred to Verify or a later slice. A
slice that genuinely can't be unit-tested (config, docs, no harness in that repo) gets the reason
in `plan.md`, never a silent skip. Update `status.yaml` after each slice. If a slice proves
infeasible as planned, or the code shows a fact `plan.md` missed, stop: `state: blocked` with
`blocked_by` naming what changed, record it in `evidence.md`, and return to Design rather than
improvising past approved scope. Never place workbench Markdown in the application repository.

## Verify

Check every acceptance criterion and failure mode in `plan.md` has a passing test or a stated
reason it can't; then run the smallest relevant checks.

- Then use `ask_user` to offer an independent `verify-change` run, with the target and a one-line
  diff stat in the form. On yes, follow that skill; in its brief set `Ticket/spec` to the tracker
  acceptance criteria from `intake.md` and `Knowledge index` to this workbench's `INDEX.md`.
  Never pass `plan.md`, `decisions.md`, `evidence.md` or your own summary.
- Fix proven defects only inside approved scope; anything else means `blocked` and back to
  Design. Copy the final report to `tasks/<TICKET>/<REPO>/verify-report.md` (full mode: the
  merged report, lane reports beside it). On skip, write "verify-change skipped by user" in
  `handoff.md`.
- Never run acceptance tests. Give the user the command and ask them to run it; run it only if
  they explicitly ask.
- Record commands, outcomes and the verify-change verdict in `handoff.md`.

## Handoff

Report changed files, known limitations and one suggested commit message.

- PR title and description: fill the owning repo's PR template
  (`.github/PULL_REQUEST_TEMPLATE.md` or `.github/PULL_REQUEST_TEMPLATE/`) section by section;
  free-form only when none exists. On the user's yes: commit, push, then `gh pr create
  --repo <owner/repo> --base --head --body-file <file>` (write the file in its own step); each
  stops at Copilot's prompt.
- Reply to PR review comments like a teammate: one or two casual lines, no headings, code
  blocks or evidence dumps.
- Once a PR exists, watch it per [PR-WATCH.md](PR-WATCH.md).

## Close

After the user confirms the work landed, set `state: landed`. Update the tracker only with
explicit approval. Run `session-retro`, write useful learning, then ask separately before using
`finish-work`; on a yes, set `approvals.teardown` in `status.yaml` first (the guard hook blocks
`git worktree remove` without it, as it blocks `git worktree add` without
`approvals.implementation`).

- `learning.md` is written here, never earlier: a lesson recorded before the work lands is a
  prediction, not a finding. Distil it from `evidence.md` and `decisions.md`. A section that
  lists what was found rather than what to do differently next time belongs in one of those
  files and should be deleted rather than copied over.
