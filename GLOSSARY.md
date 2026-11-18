# Glossary

Terms and files of t2pr: what it calls things, and what each file is for. For business and vendor
vocabulary of your domain, use a `knowledge/glossary.md` page in your data repo; this file is about
the tooling, not the domain. Folders such as `knowledge/` and `technologies/` below live in the data
repo; examples are in `examples/workbench/`.

## Concepts

**`kickoff`**: the command for `scripts/start-ticket.sh` of the current mode (installed by `t2pr install`). Takes a ticket key, a tracker link
(Jira or GitHub issue), or a short idea with no key at all, and opens a Copilot CLI session wired up with this workbench.

**`prsum`**: the command for `scripts/pr-explain.sh` of the current mode (installed by `t2pr install`). Takes a PR link or number, an optional
level (1 walkthrough, 2 learn) and instructions, and runs the `pr-explain` skill read-only.

**Old mode / new mode**: old mode runs the old workbench, unchanged; it is the default. New mode
runs the engine with a separate data repo. `t2pr mode` switches; only new sessions see the change.

**Engine**: the t2pr code (scripts, skills, agent, templates) at one approved commit, in new mode.

**Data repo**: the client content in new mode: knowledge, `INDEX.md`, `repositories.local.yaml`,
client rules in `AGENTS.md`, client custom skills, and the local `tasks/`, `proposals/`, `prs/`.
No t2pr files. The
prompt calls it the workbench checkout.

**Captain**: the coordinator profile (`.github/agents/ticket-captain.agent.md`) that a `kickoff`
session loads. It runs the lifecycle end to end and decides when to delegate.

**Subagent**: a bounded helper the captain calls out to for one question. Returns evidence or a
narrow judgement; never broadens scope, mutates the tracker, or makes a product decision itself. See
"Skills the captain calls" below for the step each one fires at.

**Wayfinder**: proposed by Grill's fog test when a question can't be phrased sharply, waits on
something outside the session, the cross-repo contract is open, or decisions won't fit one session.
You start it with `/wayfinder`; the map lives in `tasks/<TICKET>/map/`, never the tracker.

**Fog test**: Grill's check, right after its sweep, for a problem too foggy for one session. Any of
four signs trips it, and the agent proposes Wayfinder. The signs are in `ticket-workflow/SKILL.md`, Grill.

**Fast-track**: a small ticket skips Recon and Grill and runs Discover in light mode. Only when every
Intake Triage row is Yes with a checkable citation, and you confirm.

**Phase**: where a ticket sits in the twelve-step lifecycle: `shaping`, `intake`, `recon`, `discover`, `grill`,
`design`, `plan_break`, `approval`, `implementation`, `verification`, `handoff`, `closure`. Stored in
`status.yaml`. See [`WORKFLOW.md`](WORKFLOW.md) for what each one does.

**State**: orthogonal to phase: `in_progress`, `waiting_human`, `blocked`, `handed_off`, `landed`,
`closed`. Whenever state becomes `waiting_human` or `blocked`, the workbench fires a system
notification so a ticket can be left running unattended between stops.

**Comprehension lane (lane D)**: a Break sub-agent that reads only `plan.md` (no notes, no repo,
no ticket) and writes what it understood. Approve shows this paraphrase first. Borrowed from Google's
Elephant-Goldfish Model ("goldfish": a reviewer with no history).

**Readiness check**: the last Break step. A fresh sub-agent answers GO or NO-GO per slice: can it be
built without guessing a file, function, type or value? A NO-GO returns to Design.

**Drift**: a knowledge-page line whose cited source (`path:line`) no longer says what the line
claims. `t2pr drift` lists them; it never edits a page. Borrowed from Google's Elephant-Goldfish
Model drift report.

**Feedback note**: one line about t2pr itself (a bug, a miss, an idea), saved with `t2pr feedback`.
A separate agent with no history checks it; an engine note becomes a GitHub issue, a data note a
proposed fix. Not the same as knowledge capture, which is about the team's systems.

**Client-data gate**: the script check that blocks a feedback issue when its text holds a client
word (repo name, tracker key, site, blocklist word). It runs after the agent and before `gh`.

**Planning vs. delivery**: planning is Resume through Approve, nothing built yet. Delivery is
Implement through Close, code changes now. `approvals.implementation` in `status.yaml` is the one
gate between them.

**Worktree**: a separate git working directory for the ticket's branch, created by `start-work` at
Implement, so day-to-day work never touches your main checkout directly. Removed by `finish-work`
at Close, only after you confirm the work landed and approve the teardown.

**Ticket vs. Epic**: a ticket (e.g. `PROJ-123`, or `#123` on GitHub Issues as `GH-123`) runs the full lifecycle and gets its own
`tasks/<TICKET>/`. An Epic key (on GitHub Issues: a parent issue with
sub-issues or an epic label) never runs the lifecycle directly; it gets onboarded once into
`epics/<EPIC>/`, a shared pack every ticket under it reads instead of re-deriving the same context.

## Skills the captain calls

The workbench supplies `ticket-workflow`, `tracker` and `pr-explain`; the lifecycle also invokes
external skills. Where each comes from: [`PREREQUISITES.md`](PREREQUISITES.md).

| Skill | Called at | What it does |
|---|---|---|
| `ticket-workflow` | Every step | This lifecycle itself: the skill this whole workbench exists to run |
| `discover` | Discover; Exploring an idea; `/discover` in any session | Parallel fresh helpers search 7 fixed places; `discover-check.sh` checks the record; you choose from the options card |
| `tracker` | Intake, Shaping, Onboarding an epic | Tracker access through the adapter set in `repositories.local.yaml` `tracker:` (Jira via `acli`, or GitHub Issues via `gh`): reads tickets/comments/pages, writes ticket bodies from the shared template |
| `grilling` | Grill (ticket lifecycle and Shaping) | Runs after Grill's defaults table, one highest-impact question at a time on the decisions you didn't accept |
| `wayfinder` | Grill, when the fog test trips (user-invoked) | Maps a foggy problem into research branches under `tasks/<TICKET>/map/` |
| `research` | Exploring an idea | Primary-source investigation captured as a research doc |
| `start-work` | Implement | Opens the fresh git worktree the implementation happens in |
| `verify-change` | Verify | Fresh-context verifier: proves each claim with runs on head vs base, sweeps breaking points, checks against this workbench's knowledge via `INDEX.md` |
| `session-retro` | Close, before `finish-work` | Harvests durable lessons from the session as long as the evidence still exists |
| `finish-work` | Close, after `session-retro` | Guarded worktree teardown; refuses if anything's uncommitted, unpushed, or has an open PR |
| `herdr` | Any `waiting_human`/`blocked` stop | Optional in-pane notification cue, only when `$HERDR_ENV` is set; `osascript` fires either way |

## Directories

**`tasks/<TICKET>/`**: one ticket's working files. `intake.md`, `decisions.md`, `learning.md` and
`map/` sit at the top, shared by every repo the ticket touches; `status.yaml`, `evidence.md`,
`plan.md`, `handoff.md` and reports sit in one `<REPO>/` folder per repo. Older tasks are flat.
Gitignored; never committed.

**`epics/<EPIC>/`**: one epic's shared context pack, gathered once and reused by every ticket
under it. Committed to this workbench (shared across whoever picks up its tickets).

**`proposals/<slug>/`**: a Shaping run's working files, for an idea that doesn't have a ticket key
yet. Gitignored, same as `tasks/`.

**`prs/<repo>-<n>/`**: a level 2 `pr-explain` learning note for a PR with no ticket folder.
Gitignored, same as `tasks/`.

**`repos/<name>/`**: this workbench's own notes on a repo that has no `AGENTS.md`/`CONTEXT.md` of
its own yet: either a full draft meant to be lifted into that repo, or, once the repo has graduated
to its own docs, a pointer plus known-drift notes.

**`knowledge/`**: cross-cutting lessons that apply across repos and tickets: glossary, cross-repo
contracts, messaging, observability, and so on. Committed; a page here earns its place only if it
cost real time and will apply again (see "Adding a page" in `INDEX.md`).

**`technologies/`**: how your team actually uses a given technology (for example Java, Gradle,
Terraform): conventions and traps, not a tutorial.

**`external/`**: the contract of a system outside our repos (e.g. a vendor's REST API), with a date
on it. Versioned like `knowledge/`, because several repos share the same outside contract.

## Files, by when they're written

| File | Written at | What it holds |
|---|---|---|
| `status.yaml` | Resume, updated throughout | Current phase, state, next action, blockers, approvals: the resume point |
| `intake.md` | Intake | Acceptance criteria, exclusions, stakeholders, dependencies, ambiguities |
| `evidence.md` | Recon | Every claim the plan will rest on, each with a file/line, command output or doc citation |
| `decisions.md` | Grill | One row per question answered, citing `evidence.md`; `open_decisions` tracks what's still unresolved |
| `discover/` | Discover | `brief.md`, `facts.md`, `place-1.md`..`place-7.md` and `card.md`: the options card you choose from |
| `plan.md` | Design | Slices, failure modes, validation, logging decisions: this repo's part of the work |
| `cross-repo-handoff.md` | Design, only if a slice belongs elsewhere | Standalone spec for a fresh session in another repo: goal, context, exact files, guardrails, completion criteria, commit plan |
| `handoff.md` | Verify (started), Handoff (finished) | Commands run and their outcomes, then changed files, known limitations, suggested commit message |
| `learning.md` | Close, never earlier | What to do differently next time, distilled from `evidence.md`/`decisions.md`; a prediction before landing isn't a finding |
| `proposal.md` | Shaping | Problem statement, evidence, shape (type/parent/split), open questions, for an idea with no ticket key yet |
| `context.md` | Onboarding an epic | The epic's shared pack: summary, sources with dates, decisions carried forward, open questions with owners |

`repositories.local.yaml` is a different kind of file: your personal, gitignored registry of local
repo paths and their branch conventions, not a ticket artifact. See the "Setting up" section of
`README.md`.
