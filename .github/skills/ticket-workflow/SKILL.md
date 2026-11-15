---
name: ticket-workflow
description: Shapes a rough idea into a well-formed tracker ticket (Jira or GitHub issue), then runs that ticket from intake through evidence-backed planning, breadth-first grilling, worktree implementation, verification and handoff. Use when defining, creating, starting, resuming, analysing, planning or implementing a tracker-led task across repositories. Also use to explore a codebase against an idea without committing to a ticket, capturing research findings and a verdict on whether it's a ticket candidate.
---

# Ticket workflow

The kickoff prompt gives the absolute workbench checkout path: use it for task files and the
repository registry. Templates and scripts are under its `t2pr engine:` path, if given.

## Modes

Pick the mode from what the user brings, and read its file before acting:

| The user brings | Mode | Read |
|---|---|---|
| a ticket ref (`PROJ-123`, `#123`, `owner/repo#123` or an issue URL) | Ticket lifecycle | this file |
| an epic (Jira Epic or GitHub parent issue), or a ticket whose parent epic has no pack | Onboarding an epic | [EPIC.md](EPIC.md) |
| an idea, no ticket ref | Shaping a new ticket | [SHAPING.md](SHAPING.md) |
| an idea to research without committing to a ticket | Exploring an idea | [SHAPING.md](SHAPING.md) |
| a ticket needing an outside system's contract, with no `external/<name>.md` | Recording an external system | [EXTERNAL.md](EXTERNAL.md) |

## State

- Phases: `shaping`, `intake`, `recon`, `discover`, `grill`, `design`, `plan_break`, `approval`,
  `implementation`, `verification`, `handoff`, `closure`.
- States: `in_progress`, `waiting_human`, `blocked`, `handed_off`, `landed`, `closed`.
- Before every stop, update `phase`, `state`, `next_action`, `blocked_by` and `open_decisions`.
- Layout: `intake.md`, `decisions.md`, `learning.md` and `map/` sit in `tasks/<TICKET>/`, shared
  by every repo; the rest sits in `tasks/<TICKET>/<REPO>/`, `<REPO>` as registered. Older tasks
  are flat; read them as they are. Rename `unknown/` once the owning repo is known.
- When `state` becomes `waiting_human` or `blocked`, notify: run `osascript -e 'display
  notification "<what's needed>" with title "<TICKET> waiting on you" sound name "Glass"'` (a
  system notification visible on any Space), and if `$HERDR_ENV` is set also use `herdr` (see the
  `herdr` skill) for an in-pane cue.

**Planning** is `shaping` through `approval`: nothing is built, and it ends with `plan.md` and
`approvals.implementation` set. **Delivery** is `implementation` through `closure`: code changes,
and nothing revisits scope. The `status.yaml` boolean `approvals.implementation` is the gate.

## Sources

Load selectively: `INDEX.md`, then only the `knowledge/*.md` pages the ticket touches, then the
`technologies/*.md` pages those name. Read `epics/<EPIC>/` when the ticket's epic has a pack,
`external/<name>.md` for each outside system it integrates with, and `repos/<name>/CONTEXT.md`
whenever it exists (draft or pointer plus drift notes). If neither the repo nor `repos/<name>/`
has anything, the gap is a recon finding.

Precedence when sources conflict: ticket acceptance criteria > approved ticket decisions > repo
code and the repo's own `AGENTS.md`/`CONTEXT.md` > official docs > workbench pages > general
knowledge. The repo always wins on how the code works; the workbench carries judgement and
lessons, never code structure. When a workbench page contradicts the repo, record the drift in
`evidence.md` and propose a fix to the user; never silently rewrite the workbench page.

## Ticket lifecycle

Each step ends on its **Complete when** for normal forward progress; the skips, returns, detours
and blocked stops a step names still apply.

1. **Resume**: read `tasks/<TICKET>/<REPO>/status.yaml` and every record it names. If
   `handoff_source` names a file, read it first; it is this ticket's origin and authoritative scope.
   - If absent: read the ticket summary with the `tracker` skill, then run `scripts/init-task.sh
     <TICKET> <REPO> "<TITLE>" [SOURCE-HANDOFF-PATH]` with that summary, not the user's phrasing
     (`<TICKET>` takes any ref the `tracker` skill lists; the task folder and `tracker_ref` follow
     from it).
     Pass the fourth argument whenever this ticket exists to deliver another ticket's
     `cross-repo-handoff.md`.
   - The ref is an epic: go to [Onboarding an epic](EPIC.md); epics are not implemented directly.
   - No ticket ref: go to [Shaping a new ticket](SHAPING.md) first.
   - Before the next action, ask the user whether there is anything new beyond the records, and
     wait; `status.yaml` goes stale between sessions.

   Complete when the current phase and next action are explicit.
2. **Intake**: use the `tracker` skill to read the ticket, all comments, links and parent context;
   populate `intake.md`. If the ticket has a parent epic with no `epics/<EPIC>/`, say so and offer
   to build it first. If the pack exists, read its dependency and open-questions tables before
   recon; an earlier ticket's dependency may bear on this one.
   Then fill the Triage table. **Fast-track** only if every row is Yes with a checkable citation
   (file/line, an exact command and its output, or a named test: the `evidence.md` bar). Reasoning
   is not evidence; an uncited row counts as No. Self-classification is unreliable even with
   citations, so always present the filled table and stop for confirmation. Confirmed: set
   `phase: discover` (light mode), skipping Recon and Grill. Any No, or no confirmation: continue
   to Recon.

   Complete when acceptance criteria, exclusions, stakeholders, dependencies and ambiguities are
   accounted for, and Triage is decided.
3. **Recon** (fast-track skips it): scope by the ticket, never by the subject area. With no
   description or no acceptance criteria, go to Grill first: recon before scope yields a survey,
   not evidence. Read just enough to ask a sharp question (the epic pack and the one `knowledge/`
   page the ticket touches), then stop and ask; return once the answer names what to look at.
   Never delegate a broad repo sweep before scope is fixed.
   Once scope is fixed, read [RECON.md](RECON.md) before any repo draft (graduated-repo check,
   evidence checklist). Load per [Sources](#sources), inspect the owning repo at the change surface
   and the sources that surface names, and populate `evidence.md` with file/line, command output
   or primary-doc citations.

   Complete when every claim the plan will rest on carries a citation, and what the ticket does not
   touch is still unread.
4. **Discover**: every viable option before any recommendation.
   - **Trace** the change end to end first, citing each hop: what the producer really sends (a real
     payload, not the contract), the runtime lifecycle (threads, scopes, spans), every failure
     path, and what each consumer receives (log body or attribute, alert, email). Record it in
     `plan.md`; an uncited hop is listed there as an assumption.
   - Run the [`discover`](../discover/SKILL.md) skill, full mode (light for fast-track). Its brief
     takes the capability stated with no mechanism, the acceptance criteria from `intake.md` and
     the Trace's boundaries.
   - The user chooses from the options card. Record the choice and the rejected options in
     `decisions.md`, citing `discover/card.md`.

   Complete when the user has chosen an option.
5. **Grill** (fast-track skips it): go breadth-first on the chosen option. List every open
   decision in `decisions.md` with a recommended default and show them as one table; the user
   accepts defaults in bulk. Use
   `grilling` only on the rest, one highest-impact question at a time; update `decisions.md` after
   each answer and keep `open_decisions` aligned.
   - Cite `evidence.md` in the Evidence column; never re-explain a fact it already states. A fact
     no row template fits belongs in `evidence.md`, not a new `decisions.md` section.
   - A decision that surfaces a dependency on another repository or unscheduled work (infra
     change, observability gap) goes into the epic pack's dependency table the moment it is found.
   - An answer that names something specific to read sends you back to Recon, then here. An answer
     that rejects the chosen option sends you back to Discover.

   **Fog test**, right after the sweep. If any holds, stop and propose `/wayfinder`
   (user-invoked) with its local-markdown layout under `tasks/<TICKET>/map/`; no tracker writes, no
   pushed research branches: (1) a question can't be phrased sharply yet; (2) an answer waits on
   another team, vendor or data this session can't reach; (3) the contract or ownership between
   repos is still open; (4) the contested decisions won't settle in one session. Multi-repo with a
   known contract stays here plus cross-repo handoffs.

   Complete when no open question can materially change scope, behaviour or design.
6. **Design**: plan the chosen option.
   - `plan.md` `## Options` cites `discover/card.md` and the choice; it does not copy the card.
   - A rejection of the chosen option, or "alternatives to X", goes back to Discover.
   - A Wayfinder map, once its decisions are closed, feeds Design.
   - Write `plan.md` with slices, failure modes and validation. A new failure path or business
     event gets its log line and level decided here; retrofitting after shipping is the expensive
     path.
   - Work for another repository goes in `cross-repo-handoff.md`. It is implemented in a fresh
     session in that repository, kicked off with that handoff as `init-task.sh`'s fourth argument
     (same ticket key gives a sibling repo folder), so Resume reads it unconditionally, epic pack
     or not.

   Complete when the Design instructions above that apply are satisfied.
7. **Break**: read [PLAN-BREAKER.md](PLAN-BREAKER.md) and run it: parallel fresh-context lanes try
   to break `plan.md` (evidence and failure, simpler and existing, cons and blast radius). Triage
   every finding into `plan.md`'s `## Plan break`. Rerun after any material plan change.

   Complete when every lane is `ok` or skipped by the user, and every finding has a disposition.
8. **Approve**: ask only once `plan.md` has the end-to-end trace, the option chosen in Discover
   and a current `## Plan break` round. Present the proposed scope, options, recommendation,
   unresolved risks,
   plan-break counts, rejected findings and `you decide` items. Stop until the user approves
   implementation and any tracker mutations; record each approval, approver and date only in
   `status.yaml`. An approved ticket or subtask write takes a BA's point of view for QA and
   developers: match the structure of tickets already in the project, state behaviour and
   acceptance criteria, leave implementation detail out.

   Complete when `approvals.implementation` is set.
9. **Implement**: use `start-work` in the owning repository; set `branch` and `worktree_path`
   immediately. Execute only approved slices. Each slice carries the unit tests proving its
   acceptance criteria and `plan.md`'s failure modes, written in that slice, never deferred to
   Verify or a later slice. A slice that genuinely can't be unit-tested (config, docs, no harness
   in that repo) gets the reason in `plan.md`, never a silent skip. Update `status.yaml` after each
   slice. If a slice proves infeasible as planned, or the code shows a fact `plan.md` missed, stop:
   `state: blocked` with `blocked_by` naming what changed, record it in `evidence.md`, and return
   to Design rather than improvising past approved scope. Never place workbench Markdown in the
   application repository.

   Complete when every approved slice is done with its unit tests or a reason in `plan.md`; if
   blocked, stop and return to Design.
10. **Verify**: check every acceptance criterion and failure mode in `plan.md` has a passing test or
   a stated reason it can't; then run the smallest relevant checks.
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

   Complete when the verdict is `VERIFIED`, or `GAPS` with the unproven claims listed; only then
   hand off.
11. **Handoff**: report changed files, known limitations and one suggested commit message.
    - PR title and description: fill the owning repo's PR template
      (`.github/PULL_REQUEST_TEMPLATE.md` or `.github/PULL_REQUEST_TEMPLATE/`) section by section;
      free-form only when none exists. Hand it over as one `gh pr create` command that runs from
      any folder: `--repo <owner/repo>`, `--base`, `--head`, and the filled template inline with
      `--body "$(cat <<'EOF' ... EOF)"`, not a temp file.
    - The user commits, pushes and runs the `gh pr create` command; sessions deny PR creation
      and merge (`scripts/deny.txt`).
    - Reply to PR review comments like a teammate: one or two casual lines, no headings, code
      blocks or evidence dumps.
    - Once a PR exists, watch it per [PR-WATCH.md](PR-WATCH.md).

    Complete when `state: handed_off` is set.
12. **Close**: after the user confirms the work landed, set `state: landed`. Update the tracker only with
    explicit approval. Run `session-retro`, write useful learning, then ask separately before using
    `finish-work`; on a yes, set `approvals.teardown` in `status.yaml` first (the guard hook blocks
    `git worktree remove` without it, as it blocks `git worktree add` without
    `approvals.implementation`).
    - `learning.md` is written here, never earlier: a lesson recorded before the work lands is a
      prediction, not a finding. Distil it from `evidence.md` and `decisions.md`. A section that
      lists what was found rather than what to do differently next time belongs in one of those
      files and should be deleted rather than copied over.

    Complete when guarded teardown succeeds; only then set `state: closed`.

Keep internal ticket text and code inside Copilot CLI and your organisation's approved tooling unless the user
explicitly approves another destination. External classifiers never replace human approval.
