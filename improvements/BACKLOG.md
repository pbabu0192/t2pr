# Workbench improvement backlog

Personal backlog for improvements to this workbench. Add each idea or relevant announcement during the discussion, even when it needs more thought. Record why it matters, a provisional priority and any open question so an agent can pick it up later. Tracker ticket records stay under `tasks/`.

After it is committed, this backlog will be included if the repo is shared as a bundle; it does not assign work to anyone receiving it.

Priority: **High** blocks current use or fixes a repeatable failure; **Medium** removes recurring friction; **Low** is optional convenience. Revisit the priority when the impact becomes clearer.

Entry format: `### <title>`, then `**Priority: <level>** - <reason>`, a short body (what, evidence, open points), then `**Status: <Open|Delivered|Done|Superseded>, <date>.** <what changed>`.

## To do

### One ticket, several repositories

**Priority: Medium** - a ticket spanning repos needed a second task record; `init-task.sh` refused
an existing `tasks/<TICKET>/` and `status.sh` could not see nested folders.

**Status: Done, 12 Nov 2026.** Every new task is `tasks/<TICKET>/<REPO>/`; `intake.md`,
`decisions.md`, `learning.md`, `map/` stay at ticket level. `init-task.sh` adds a repo folder to an
existing ticket and refuses a repo already there (nested or flat). `status.sh` and `ticket-ref.sh`
read flat and nested; alerts name the repo.

### Plan breaker step before Approve

**Priority: High** - Approve's single "break it" sub-agent had no lenses, record, triage or
failure handling, so a weak plan could reach approval looking reviewed.

**Status: Done, 6 Nov 2026.** New `ticket-workflow` step 6 Break and phase `plan_break`; procedure
in `PLAN-BREAKER.md`: three parallel lanes (evidence and failure, simpler and existing, cons and
blast radius), triage in `plan.md` `## Plan break`, failed lane never counts as clean, rerun on
material change, max 2 rounds. Steps 6-10 became 7-11. Open: watch per-ticket time and noise; drop
to two lanes if C rarely finds anything A misses.

<!-- ### <title> / **Priority: Medium** - <reason> / <body> / **Status: Open.** -->

## Done

Kept as examples because each explains why a harness rule exists.

### PR watch skipped after context compaction

**Priority: High** - a repeatable failure: any long ticket session can open a PR without the
watch, so review comments and failed checks go unnoticed.

**What happened:** a PR opened with no watch; the user had to ask. The `gh pr create` hand-over
also missed the skill's format (`--repo`/`--head`, inline body).

**Root cause:** the PR-watch rule lived only in `ticket-workflow` step 9 and `PR-WATCH.md`.
Nothing always loaded (`AGENTS.md`, global instructions) mentioned it.

- Context compaction dropped the `ticket-workflow` skill body. The summary said to reactivate the
  skill before relying on it, and the agent did not.
- The last active skill was `verify-change`; it ends at cleanup. "create PR" was handled as a
  standalone request from memory of global PR rules; they stop at the PR description.
- No check runs when a PR appears, so the miss was silent.

**Status: Done.** `AGENTS.md` Execution says to re-read step 9 and `PR-WATCH.md` before any PR
hand-over or creation; that covers the `gh pr create` format too. `PR-WATCH.md` has the agent
create a 5-minute interval schedule (agents can't start a self-paced `/every`), stop it on merge or
close, and record the watch in `next_action` so Resume restarts it.

### Independent verification after every implementation

**Priority: High** - self-review by the implementing agent checks the change against its own
reasoning; code-review/rubber-duck never ran probes or used workbench knowledge.

**Status: Done.** Ticket-workflow Verify offers `verify-change`, passing the ticket's acceptance
criteria and this `INDEX.md` as a knowledge index; the verifier reads up to 3 matching pages and
runs `scripts/learnings.sh`. A global rule asks after every implementation in any repo except this
workbench. Open: the skill lives outside git, so anyone cloning this workbench doesn't get it.

### Launch workbench sessions with Allow All and a visible warning

**Priority: High** - scripted sessions started with narrow allow/deny rules, so users had to
approve individual safe operations.

**Status: Delivered.** Both session launchers pass `--allow-all`, print a warning that tools, paths
and URLs are unrestricted without approval, and retain their explicit deny rules. Superseded a
broad-allow-reads plus filesystem-sandbox design.
