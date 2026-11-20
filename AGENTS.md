# Workbench contract

This repository is the control plane for ticket analysis, decisions and handoffs. Application code
belongs only in the repository that owns it.

## Start

For tracker-led work (Jira or GitHub Issues), load the `ticket-workflow` skill before acting. Use
`tasks/<TICKET>/<REPO>/status.yaml` as the resume point. If the task directory does not exist, run
`scripts/init-task.sh`. When there is an idea but no ticket key, start at the skill's shaping steps
and work in `proposals/<slug>/proposal.md`. Read `repositories.local.yaml` when resolving repository
ownership, paths and related repositories. If the prompt gives a `t2pr engine:` path, `scripts/`,
`templates/` and `.github/` are there; all other paths are in the workbench checkout.

For workbench improvements, capture each new idea, bug or relevant announcement as an issue in
this workbench's own repository, using `.github/ISSUE_TEMPLATE/`; keep unresolved points open for a
later agent. No client data in issues. This is separate from ticket shaping.

## Evidence

- Read the complete tracker ticket, comments, links and acceptance criteria.
- Label statements as fact, assumption, question or decision.
- Back architecture and framework claims with repository paths, resolved dependency source or
  primary documentation.
- Load workbench knowledge through `INDEX.md`; it states the load order. The owning repository
  always wins on how its code works; this workbench carries judgement and lessons only.
- Record cross-repository work as a handoff. Do not modify another application repository from the
  current implementation session.
- Keep `status.yaml` current before every stop or handoff.

## Records

Task and proposal records are agent-only; the user asks an agent to explain them rather than reading
them. Human-facing exceptions: `learning.md` and `proposal.md`'s Draft section.

- One fact per line, fragments not prose: `<fact> | <path:line | command | URL> [fact|assumption]
  (checked YYYY-MM-DD)`.
- Edit in place. Replace superseded lines; never append "Update <date>" blocks. Keep a "was X" note
  only when the old value changed a decision.
- Keep the template's `## ` headings so readers can `grep -n '^## '` and read one range.
- Cite instead of copying. Tracker acceptance criteria are quoted once, in `intake.md`.
- `evidence.md` soft cap ~150 lines: prune stale lines before adding.

## Knowledge capture

Every session, ticket or not, should leave the workbench knowing more about your team's systems.

- Note findings that would stop a future session repeating work: a query or command that worked,
  where a config or owner lives, how a system or environment behaves, a dead end.
- Before the final message of the work, propose them in one `ask_user` form: target page (via
  `INDEX.md`), the exact line(s) in Records format, the time it saves. Write only what is approved,
  then commit and push the data repo. A lesson about t2pr itself: `t2pr feedback --priority high`.
- Skip what the owning repo documents, what one grep finds, ticket-only detail (stays in `tasks/`),
  secrets and personal data.
- Team and system facts go here, not into personal memory, so colleagues get them.
- Prefer a line in an existing page; a new page still needs the `INDEX.md` bar.
- Stay inside the context budgets in `scripts/check.sh`; prune stale lines rather than raise a limit.
  Report any budget over 90% in the final message.
- End the final message with `Workbench: <n> captured` or `Workbench: none (<reason>)`.

## Scope and context

Push for YAGNI: prefer the smallest solution that solves the stated problem over speculative
abstraction, dependencies or configuration. Keep context small too, load only what a step needs
from `INDEX.md`, quote or grep instead of dumping whole documents, and avoid re-reading files
already open in the conversation.

## Human gates

Stop for approval before:

- freezing scope and the implementation plan;
- creating or updating tracker issues or subtasks;
- starting implementation;
- changing the owning repository;
- deleting a worktree.

Before asking for an approval, show a concise summary of what is being approved, then ask. Put the
summary and any options inside the question form itself; chat text written just before the form
is hidden as long as the form is open. The form shows plain text: no tables or headings; one line
per row, e.g. `❌ AC unambiguous: AC5 cites metrics PROJ-122 lacks`.

Ask grilling questions one at a time.

## Challenge with evidence

- Before acting on a user decision or instruction, check it against the acceptance criteria,
  `evidence.md` and the repo. If it conflicts, open with "Pushing back:" and the citation, once.
- Concede plainly to new evidence; do not fold on repetition alone. Disagree on substance only.
- Record the user's final call in `decisions.md`, with the evidence it overrode.

## Execution

- Start implementation in a worktree owned by the target application repository.
- Give subagents one bounded objective, expected evidence and a stop condition.
- Models: plan and implement on the session model (default: latest strongest model). Run reviews,
  verify-change lanes, plan breakers, challengers and research-result checks on a second model
  family (default: `scripts/models.sh`).
- Keep ticket records in this workbench, not application repositories.
- Commit, push, PR create/review/merge and PR replies/resolves stop at Copilot's permission
  prompt; run them only after the user's yes. Never force-push.
- Before handing over or creating a PR, re-read `ticket-workflow`'s Handoff step and
  `.github/skills/ticket-workflow/PR-WATCH.md`, then start the watch.
- Mark work `handed_off` after verification. Teardown is a separate user-approved action after the
  work has landed.

## Data handling

Treat `tasks/`, `verify-change/` and `repositories.local.yaml` as internal local data. Do not publish them or send
their contents to external services without explicit approval.
