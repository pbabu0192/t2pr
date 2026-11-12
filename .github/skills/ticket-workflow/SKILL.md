---
name: ticket-workflow
description: Shapes a rough idea into a well-formed tracker ticket (Jira or GitHub issue), then runs that ticket from intake through evidence-backed planning, breadth-first grilling, worktree implementation, verification and handoff. Use when defining, creating, starting, resuming, analysing, planning or implementing a tracker-led task across repositories. Also use to explore a codebase against an idea without committing to a ticket, capturing research findings and a verdict on whether it's a ticket candidate.
---

# Ticket workflow

The kickoff prompt provides the absolute workbench checkout path. Use that root for its task files,
templates, scripts and local repository registry.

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

Legal phases: `shaping`, `intake`, `recon`, `grill`, `design`, `plan_break`, `approval`,
`implementation`, `verification`, `handoff`, `closure`. Legal states: `in_progress`, `waiting_human`, `blocked`,
`handed_off`, `landed`, `closed`. Before every stop, update `phase`, `state`, `next_action`,
`blocked_by` and `open_decisions`.
Task layout: `intake.md`, `decisions.md`, `learning.md` and `map/` sit in `tasks/<TICKET>/`, shared
by every repo; the rest sits in `tasks/<TICKET>/<REPO>/`, `<REPO>` as registered. Older tasks are
flat; read them as they are. Rename `unknown/` once the owning repo is known. When `state` becomes `waiting_human` or `blocked`, notify: run
`osascript -e 'display notification "<what's needed>" with title "<TICKET> waiting on you" sound
name "Glass"'` for a system notification visible on any Space, and if `$HERDR_ENV` is set also use
`herdr` (see the `herdr` skill) for an in-pane cue.

**Planning** is `shaping` through `approval`: nothing is built yet, and it
ends with `plan.md` and `approvals.implementation` set. **Delivery** is `implementation` through
`closure`: code changes, and nothing here revisits scope. `status.yaml`'s `approvals.implementation`
boolean is the gate between them.

## Sources

Load selectively: `INDEX.md`, then only the `knowledge/*.md` pages the ticket touches, then the
`technologies/*.md` pages those name. Read `epics/<EPIC>/` when the ticket sits under an epic
that has a pack, and `external/<name>.md` for each outside system it integrates with. Read
`repos/<name>/CONTEXT.md` whenever it exists (draft or pointer plus drift notes). If
neither the repo nor `repos/<name>/` has anything, treat the gap as a recon finding.

Precedence when sources conflict: ticket acceptance criteria > approved ticket decisions > repo
code and the repo's own `AGENTS.md`/`CONTEXT.md` > official docs > workbench pages > general
knowledge. The repo always wins on how the code works; the workbench carries judgement and
lessons, never code structure. If a workbench page contradicts the repo, record the drift in
`evidence.md` and propose a fix to the user; never silently rewrite the workbench page.

## Ticket lifecycle

1. **Resume**: read `tasks/<TICKET>/<REPO>/status.yaml` and every record named there. If `handoff_source`
   names a file, read it before anything else; it is this ticket's origin and authoritative scope. If absent,
   read the ticket summary with the `tracker` skill and run `scripts/init-task.sh <TICKET> <REPO>
   "<TITLE>" [SOURCE-HANDOFF-PATH]` using that summary, not the user's phrasing (`<TICKET>` takes any ref the
   `tracker` skill lists; the task folder and `tracker_ref` follow from it); pass the fourth
   argument whenever this ticket exists to deliver another ticket's `cross-repo-handoff.md`. If the
   ref turns out to be an epic, go to [Onboarding an epic](EPIC.md) instead; epics are
   not implemented directly. If there is no ticket ref at all, go to [Shaping a new
   ticket](SHAPING.md) first. Before continuing to the next action, ask the user if
   there is anything new to add beyond what is recorded, and wait for an answer; status.yaml can go
   stale between sessions and the user may know something it does not. Complete when the current
   phase and next action are explicit.
2. **Intake**: use the `tracker` skill to read the ticket, all comments, links and parent context.
   Populate `intake.md`. If the ticket has a parent epic and `epics/<EPIC>/` does not exist, say so
   and offer to build it before going further. If the pack exists, read its dependency and open
   questions tables before recon; a dependency raised on an earlier ticket may already bear on this
   one. Complete when acceptance criteria, exclusions, stakeholders, dependencies and ambiguities
   are accounted for.
   Before moving on, fill the Triage table: fast-track only if every row is Yes, each backed by a
   checkable citation: file/line, an exact command and its output, or a named test, the same bar
   as `evidence.md`. A sentence of reasoning is not evidence; an uncited row counts as No and rules
   out the fast track. Self-classification is unreliable even with citations, so never skip
   silently; present the filled Triage table and stop for confirmation. On approval, set
   `phase: design` directly and skip Recon and Grill. On any No, or without confirmation, continue
   to Recon as normal.
3. **Recon**: skipped when Intake's Triage was confirmed fast-track. Otherwise, scope by the ticket,
   never by the subject area. If the ticket has no description or no acceptance criteria, go to
   Grill first. Recon before scope produces a survey, not evidence. Do enough reading to ask a
   sharp question, the epic pack and the one `knowledge/` page the ticket touches, then stop and
   ask. Return here once the answer names what to look at. Never delegate a broad repo sweep before
   the scope is fixed.
   Once scope is fixed, read [RECON.md](RECON.md) before any repo draft; it holds the
   graduated-repo check and the evidence checklist. Load per [Sources](#sources). Then inspect the
   owning repo at the change surface and the supporting sources that surface names. Populate
   `evidence.md` using file/line, command output or primary-doc citations.
   Complete when every claim the plan will rest on carries a citation, and what the ticket does not
   touch is still unread.
4. **Grill**: skipped when Intake's Triage was confirmed fast-track. Otherwise, go breadth-first:
   list every open decision in `decisions.md` with a recommended default, and show them as one
   table. The user accepts defaults in bulk. Then use `grilling` only on the rest, one
   highest-impact question at a time; update `decisions.md` after each answer and keep
   `open_decisions` aligned. Cite `evidence.md` in the Evidence column; never
   re-explain a fact `evidence.md` already states. If nothing in the row template fits, that means
   the fact belongs in `evidence.md`, not in a new section of `decisions.md`. If a decision surfaces
   a dependency on another repository or on work not yet scheduled, such as an infra change or an
   observability gap, add it to the epic pack's dependency table the moment it is found, not when
   implementation reaches it. Return to Recon whenever an answer names something specific to read,
   then come back. Complete when no open question can materially change scope, behaviour or design.

   Fog test, right after the sweep. If any holds, stop and propose `/wayfinder` (user-invoked) with
   its local-markdown layout under `tasks/<TICKET>/map/`; no tracker writes, no pushed research branches: (1) a question can't be
   phrased sharply yet; (2) an answer waits on another team, vendor or data this session can't
   reach; (3) the contract or ownership between repos is still open; (4) the contested decisions
   won't settle in one session. Multi-repo with a known contract stays here plus cross-repo handoffs.
5. **Design**: options come before a recommendation.
   - Trace the change end to end first, citing each hop: what the producer really sends (a real
     payload, not the contract), the runtime lifecycle (threads, scopes, spans), every failure
     path, and what each consumer receives (log body or attribute, alert, email). Record it in
     `plan.md`; a hop with no citation is listed there as an assumption.
   - State the capability in neutral terms that name no mechanism: "carry a per-record value from
     trigger to final log", not "widen the MDC scope".
   - Give that statement and the resolved dependency tree to a fresh-context subagent with no design
     history. It fills the `plan.md` options table with one row per source: JDK, each resolved
     module that could plausibly provide the capability, repo patterns, config-only, custom. Each
     row cites resolved source or docs, or says "searched <where>, nothing".
   - A rejection or "alternatives to X" reruns the survey without X's family; for a vague no, ask
     one question about what felt wrong first. Never answer with variants of X.

   A Wayfinder map, if one exists, feeds Design once its decisions are closed. Write `plan.md` with
   slices, failure modes and validation. Where the change adds a new failure path or business
   event, decide what it logs and at what level as part of the design, not as a follow-up;
   retrofitting a log line after the ticket has shipped is the expensive path. For
   another repository, fill `cross-repo-handoff.md`; implementation happens in a fresh session in
   that repository, kicked off with that handoff as `init-task.sh`'s fourth argument (same ticket key
   gives a sibling repo folder) so Resume reads it unconditionally, epic pack or not.
6. **Break**: read [PLAN-BREAKER.md](PLAN-BREAKER.md) and run it: parallel fresh-context lanes try to
   break `plan.md` (evidence and failure, simpler and existing, cons and blast radius). Triage every
   finding into `plan.md`'s `## Plan break`. Complete when every lane is `ok` or skipped by the user,
   and every finding has a disposition. Rerun it after any material plan change.
7. **Approve**: do not ask for approval while `plan.md` has no end-to-end trace, options table or
   current `## Plan break` round. Present the proposed scope, options, recommendation, unresolved
   risks, and the plan-break counts, rejected findings and `you decide` items. Stop until
   the user approves implementation and any tracker mutations. Record each approval, approver and date
   only in `status.yaml`. When an approved mutation means writing a ticket or subtask, write it from
   a BA's point of view for QA and developers: match the structure of tickets already in the project,
   state behaviour and acceptance criteria, and leave implementation detail out.
8. **Implement**: use `start-work` in the owning repository. Execute only approved slices. Each
   slice includes the unit tests that prove its acceptance criteria and `plan.md`'s failure modes,
   written in the same slice, never deferred to Verify or a later slice. If a slice genuinely
   can't be unit-tested (config, docs, no test harness in that repo), say why in `plan.md` instead
   of skipping silently. Update `branch` and `worktree_path` immediately, then update `status.yaml`
   after each slice. If a slice turns out infeasible as planned, or the code reveals a fact
   `plan.md` didn't account for, stop: set `state: blocked` with `blocked_by` naming what changed,
   record it in `evidence.md`, and return to Design rather than improvising past the approved
   scope. Never place workbench Markdown in the application repository.
9. **Verify**: confirm every acceptance criterion and failure mode in `plan.md` either has a
   passing test or a stated reason it can't; then run the smallest relevant checks. Then use
   `ask_user` to offer an independent `verify-change` run, with the target and a one-line diff stat
   in the form. On yes, follow that skill, and in its brief set `Ticket/spec` to the tracker acceptance
   criteria from `intake.md` and `Knowledge index` to this workbench's `INDEX.md`. Never pass
   `plan.md`, `decisions.md`, `evidence.md` or your own summary. Fix proven defects only inside the
   approved scope; anything else means `blocked` and back to Design. Copy the final report to
   `tasks/<TICKET>/<REPO>/verify-report.md` (full mode: the merged report, plus the lane reports beside it). On skip, write "verify-change skipped by user" in
   `handoff.md`. Never run acceptance tests. State the
   command to run them and ask the user to run it; run it only if the user explicitly asks. Record
   commands, outcomes and the verify-change verdict in `handoff.md`; hand off only on `VERIFIED`, or
   on `GAPS` with the unproven claims listed.
10. **Handoff**: report changed files, known limitations and one suggested commit message. For a
   PR title and description, check the owning repo for a PR template (`.github/PULL_REQUEST_TEMPLATE.md`
   or `.github/PULL_REQUEST_TEMPLATE/`) and fill it section by section; free-form only when none
   exists. Hand the PR over as one `gh pr create` command that runs from any folder: set
   `--repo <owner/repo>`, `--base` and `--head`, and pass the filled template inline with
   `--body "$(cat <<'EOF' ... EOF)"` instead of a temp file. Set `state: handed_off`. The user
   commits and pushes; create or merge the PR only when the user asks for that PR. Reply to PR review
   comments like a teammate: one or two casual lines, no headings, code blocks or evidence dumps.
   Once a PR exists, watch it per [PR-WATCH.md](PR-WATCH.md).
11. **Close**: after the user confirms the work landed, set `state: landed`. Update the tracker only with
    explicit approval. Run `session-retro`, write useful learning, then ask separately before using
    `finish-work`. Set `state: closed` only after guarded teardown succeeds.
    `learning.md` is written here, never earlier. A lesson recorded before the work lands is a
    prediction, not a finding. Distil from `evidence.md` and `decisions.md`; a section that lists
    what was found rather than what to do differently next time belongs in one of those files, not
    here, and should be deleted rather than copied over.

Keep internal ticket text and code inside Copilot CLI and your organisation's approved tooling unless the user
explicitly approves another destination. External classifiers never replace human approval.
