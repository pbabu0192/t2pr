# t2pr

<p align="center"><img src="assets/banner.svg" alt="t2pr: idea or ticket, agent, you approve, verified, merged PR" width="720"></p>

**t2pr**: agent-driven delivery from idea or ticket to a verified, merged PR, with human gates and team knowledge built in.

An AI harness for GitHub Copilot CLI that takes a ticket from rough idea to a verified,
ready-to-commit change. Every claim is backed by evidence, you approve every step that matters, and
each ticket adds to a shared team knowledge layer, so the next session starts smarter.

Works with **Jira** or **GitHub Issues**, across any number of your repositories. This repo holds
only the workflow and the team's judgement. Application code stays in the repository that owns it.

| You want to... | Read |
|---|---|
| Install and run it | [Quick start](#quick-start), then [`PREREQUISITES.md`](PREREQUISITES.md) |
| Know what each step does and why | [`WORKFLOW.md`](WORKFLOW.md) |
| Look up a term or a file | [`GLOSSARY.md`](GLOSSARY.md) |
| See the rules the agent follows | [`AGENTS.md`](AGENTS.md), [`ticket-workflow` skill](.github/skills/ticket-workflow/SKILL.md) |

## Why it exists

A ticket often touches two or three repos. Each one starts the same way: read the ticket and its
comments, find the owning repo, recall how that repo does things and what the team decided months
ago, then plan and build. An AI assistant speeds this up, but it starts every session knowing
nothing and forgets everything at the end.

Copilot CLI already has agents, skills, subagents and worktrees. This repo adds the two missing
pieces: a **durable ticket state machine** (`tasks/<TICKET>/<REPO>/status.yaml`, one per repo a ticket touches) and a **place to keep
judgement** (`knowledge/`, `technologies/`, `external/`, `epics/`).

**The repo always wins.** Nothing here describes how code works: no file paths, class names or
package layouts, because that rots in weeks. Each repo documents its own code in its `AGENTS.md` and
`CONTEXT.md`, reviewed in PRs. This workbench keeps the other kind: why one approach beat another,
what went wrong last time, the traps that are easy to fall into.

> "The mapper lives in `src/.../OrderMapper.java`" belongs in the repo. "A Micronaut HTTP client
> returns null on a 404 instead of throwing, and that once turned a failure into a recorded
> success" belongs here.

## How the pieces fit

```mermaid
flowchart LR
    you(["You"]) -->|"kickoff PROJ-123"| launcher["scripts/start-ticket.sh\nallow-all + deny list"]
    launcher --> captain["ticket-captain agent\n(coordinator)"]
    captain --> skill["ticket-workflow skill\n12-step lifecycle + gates"]

    skill <-->|"read; write only on approval"| tracker[("tracker skill\nJira (acli) or GitHub Issues (gh)")]
    skill -->|"INDEX.md picks what to load"| kb[("Knowledge layer\nknowledge/ technologies/\nexternal/ epics/")]
    skill <-->|"status.yaml + records"| tasks[("tasks/&lt;TICKET&gt;/\nlocal, gitignored")]
    skill -->|"start-work"| wt["Owning repo worktree\napproved slices only"]
    skill -->|"slice owned elsewhere"| xr["cross-repo-handoff.md\nfresh session in that repo"]
    wt --> verify["verify-change\nfresh-context verifier"]
    verify --> you
    skill -.->|"approved lessons at Close"| kb
```

## Lifecycle

Twelve phases. The first eight are **planning** (no code changes). The last four are **delivery**.
🛑 = human gate: the agent stops, notifies you, and waits.

```mermaid
flowchart TD
    start(["kickoff &lt;something&gt;"]) --> keytype{"What did you hand it?"}
    keytype -- "idea, -s" --> shape["Shaping\nturn the idea into a ticket\n📄 proposal.md\n🛑 approve tracker create"]
    keytype -- "idea, -x" --> explore["Exploring an idea\nresearch, no ticket\n📄 research.md"]
    keytype -- "an Epic key" --> epic["Onboarding an epic\nbuild the shared context pack\n📄 epics/&lt;EPIC&gt;/context.md"]
    keytype -- "a ticket key" --> resume

    shape -.->|"ticket created"| resume
    epic -.->|"pack ready"| resume

    subgraph planning ["PLANNING: nothing built yet"]
        resume["1 · Resume\n📄 status.yaml"]
        intake["2 · Intake\nticket, comments, links, parent\n📄 intake.md"]
        recon["3 · Recon\nread owning repo, cite evidence\n📄 evidence.md"]
        discover["4 · Discover 🛑\n7 places, parallel helpers,\nyou choose from the options card\n📄 discover/card.md"]
        grill["5 · Grill\nchosen option, one question at a time\n📄 decisions.md"]
        design["6 · Design\nslices, risks, validation\n📄 plan.md"]
        pbreak["7 · Break\nsub-agents try to break the plan\n📄 plan.md (Plan break)"]
        approve["8 · Approve 🛑\nscope + plan\n📄 status.yaml (approvals)"]

        resume --> intake --> recon --> discover --> grill
        grill -- "answer names something to check" --> recon
        grill -- "chosen option rejected" --> discover
        grill -- "no open question left" --> design --> pbreak --> approve
    end

    approve == "🛑 approvals.implementation: true" ==> implement

    subgraph delivery ["DELIVERY: code changes now"]
        implement["9 · Implement\nfresh worktree, approved slices only\n📄 status.yaml (branch)"]
        verify["10 · Verify\nsmallest checks + verify-change\n📄 handoff.md (started)"]
        handoff["11 · Handoff\ncommit, push, PR\nafter your yes\n📄 handoff.md (final)"]
        close["12 · Close 🛑\nafter it lands: retro, learning,\nteardown only on approval\n📄 learning.md"]

        implement -- "plan doesn't hold" --> design
        implement --> verify --> handoff --> close
    end
```

Grill looping back to Recon is normal whenever an answer names something new to check. Shaping and
epic onboarding are the two ways in before a ticket key exists; exploring an idea never enters the
lifecycle and stops at a research doc and a verdict. Step-by-step detail: [`WORKFLOW.md`](WORKFLOW.md).

## Quick start

Install the tools in [`PREREQUISITES.md`](PREREQUISITES.md) first. Then one command (one clone; it
asks before it changes anything, and you can run it again any time):

```bash
gh api -H 'Accept: application/vnd.github.raw' repos/pbabu0192/t2pr/contents/install.sh | sh
```

It installs the newest release to `~/.t2pr/engine` (the **engine**), links `t2pr`, `kickoff` and
`prsum` on your PATH to it (so `t2pr update` also updates the commands), and offers to comment out
old `kickoff`/`prsum` aliases. Then run `t2pr` at
any time: it shows where you are and the next command to paste.

**You have a workbench already.** Keep using it (old mode), and move your client content into a
separate **data repo** (new mode):

```bash
t2pr mode old <current workbench>                   # old mode: your workbench, unchanged
t2pr copy-data <current workbench> <new data repo>  # one time, see below
t2pr mode new                                       # engine + data repo (or: t2pr mode, a menu)
t2pr doctor                                         # 6 guided steps: repos, tickets, login, branch names, guard
```

**No workbench yet.** `t2pr init` (an empty data repo) is planned in #13. Until then, use a
standalone workbench: see [Standalone workbench](#standalone-workbench-until-t2pr-init).

**Later:** `t2pr update` installs the newest release (`t2pr update v1.6.0` installs that version,
also to go back). It prints the versions, a two-sentence summary and a link to the release notes. `t2pr help` lists all
commands.

### How the two modes work

The **old mode** runs your current workbench, unchanged, and stays the default. The **new mode**
runs an approved t2pr release (the engine) with a separate data repo that holds only client content.

- `copy-data` stops if a session uses the old workbench, and pauses old-mode `kickoff` while it
  runs. The old workbench can be a clone or a worktree. It copies every file (tracked, untracked,
  ignored), checks the file list and checksums, and makes an independent repo with the full history
  and no remote (`git clone --bare --no-local`). Then it removes the t2pr files and t2pr skills from
  the copy. A skill t2pr does not have is a client custom skill: it stays in the data repo,
  unchanged, so its own relative paths still work. You pick the client lines of the old
  `AGENTS.md`; the copy keeps only those. The old workbench is not changed.
- `t2pr engine` and `t2pr update` refuse while a new-mode session runs, and stop if t2pr adds a
  skill with the name of a custom skill. They never change the data repo. Exception: when no
  session is at work (`status.yaml` not `in_progress`), `t2pr update` asks whether each one waits
  for your answer at a question; on yes it updates (not for a major release), then type
  `/restart` in each session: the conversation stays and the new version loads.
- A mode change affects new sessions only. Each session keeps its engine and data root
  (`T2PR_ENGINE_ROOT`, `T2PR_DATA_ROOT`, also in its session marker), so `init-task.sh`,
  `status.sh`, `learnings.sh`, the tracker scripts and the guard use the right folder.
- The two workbenches can drift. Changes are ported only on request.

### Standalone workbench (until `t2pr init`)

A clone of t2pr that holds its own content: the engine and the data are the same folder.

```bash
gh repo clone pbabu0192/t2pr ~/t2pr-workbench && cd ~/t2pr-workbench
cp -Rn examples/workbench/. .                           # starting knowledge layer: INDEX.md, knowledge/, …
./scripts/install.sh [repos_root] [worktrees_root]      # writes repositories.local.yaml if missing
$EDITOR repositories.local.yaml                         # repos, branch_pattern, tracker:
scripts/t2pr install && t2pr mode old ~/t2pr-workbench  # kickoff and prsum commands
```

In `repositories.local.yaml` (gitignored, paths differ per person):

| Key | What to set |
|---|---|
| `tracker:` | `kind: jira` or `kind: github` plus adapter settings; see `repositories.example.yaml` |
| `repos_root` | Where your clones live (default `~/repos`) |
| `worktrees_root` | Where ticket worktrees go (default `~/worktrees`); the captain gets read/write here |
| `repositories.<name>` | `path`, `default_branch`, `branch_pattern`, `instructions` (checked during Recon) |

### Tracker access and global rules

Jira users authenticate `acli` with their own API token (steps in `.github/skills/tracker/JIRA.md`);
GitHub Issues users need `gh auth login`. Run `/skills reload` in any Copilot session that was
already open. Optional: copy
[`templates/copilot-instructions.example.md`](templates/copilot-instructions.example.md) to
`~/.copilot/copilot-instructions.md` for global rules that apply in every repo.

**Releases.** Each merge to `main` with a `feat` or `fix` commit makes a release: a tag `vX.Y.Z` and
GitHub release notes (semantic-release, `.github/workflows/release.yml`). `fix` = patch, `feat` =
minor, `feat!` or `BREAKING CHANGE` = major. `chore`, `docs` and the like make no release. PR titles
must follow Conventional Commits; CI (`.github/workflows/ci.yml`) checks the title and runs
`scripts/check.sh` on every PR.

## Daily use

| Command | What it does |
|---|---|
| `kickoff` | Every open ticket in one table, `waiting_human` and `blocked` first (runs `scripts/status.sh`, no model call) |
| `kickoff PROJ-123 example-service` | Start or resume a ticket. Drop the repo name inside its clone (read from `origin`); use `unknown` if ownership is open, Recon records it |
| `kickoff <ticket URL>` / `kickoff '#123'` | A Jira link or GitHub issue number/URL works as well as a key |
| `kickoff -m <model> -e high PROJ-123` | Override model/effort; defaults for every launcher in `scripts/models.sh`, or set `KICKOFF_MODEL`, `KICKOFF_EFFORT` |
| `kickoff -s "<idea>"` | Shape an idea into a ticket in `proposals/<slug>/` |
| `kickoff -x "<idea>"` | Explore an idea, research doc and verdict, no ticket; runs Discover |
| `kickoff -a "<task>" [repo]` | Ad-hoc work with no ticket: task folder `tasks/ADHOC-<n>/`, the same gates (plan approval, worktree, PR on your yes); resume with `kickoff ADHOC-<n>` |
| `kickoff -w <PR> [level] ["focus"]` | Walkthrough: explain a PR read-only, then a review page you ask questions on; see below (old name `prsum`) |
| `kickoff -w --resume <PR>` | Restart the answer-only builder on an existing review page |
| `kickoff -l <PR> ["focus"]` | Learn: the walkthrough plus a Learn tab (concepts, design, core lines, check-yourself questions) |
| `kickoff -v <PR\|branch> [repo]` | Verify a change with `verify-change` in its own session; prints the card |
| `kickoff -f "<text>"` / `kickoff -f` | Feedback about t2pr / your notes and their status (same as `t2pr feedback`) |
| `kickoff -h` | Every flag, with examples |
| `/discover <problem>` (in any session) | Every viable option from 7 fixed places, as an options card you choose from |
| `kickoff PROJ-10` (an epic) | Build the epic's shared context pack instead of implementing |
| `./scripts/learnings.sh [keyword]` | Grep past tickets' `learning.md` for a lesson you may have already hit |
| `/t2pr-feedback <text>` (in a session) or `kickoff -f "<text>"` | Tell t2pr what went wrong or what is missing; the session continues. See below |
| `t2pr feedback` / `t2pr feedback retry <FB-id>` | List the notes and their status / check a held note again |

`kickoff` opens Copilot CLI in the owning repo, adds this workbench with `--add-dir` so every
worktree reads the same pack without copying, loads the captain and project skills from this
checkout, and starts intake. It writes a plan and stops; nothing is built until you approve.

**Shaping** (`-s`): states the problem without a solution; checks it is real (searches the tracker
for duplicates, reads the epic and sibling tickets, reads the repo), marking every claim fact with a
source or assumption; decides type, parent, repo and split; grills only on what could change type,
scope or acceptance criteria; drafts from the team template with tester-runnable criteria; shows
the draft and stops. Nothing reaches the tracker without approval of that exact action. Existing
tickets are read for vocabulary, not structure.

**Understanding a PR** (`kickoff -w`, old name `prsum`, or `/pr-explain` in any session): explains in ASD-STE100
Simplified Technical English. Level 1 (default) is a walkthrough: gist, logic in run order, what
each test proves, what to watch. Level 2 (`kickoff -l`) also adds a Learn tab to the page and writes a
learning note to `tasks/<TICKET>/learning.md` or `prs/<repo>-<n>/`. A bare number uses the current clone's `origin`; outside a clone you pick from
registered repos. Right after the chat summary, a background builder (`scripts/pr-page.sh`) builds
a review page (`prs/<repo>-<n>/explain.html`): each step in run order with before → after, the
diff, why (tagged stated or inferred) and why not, the tests, and the review threads. It opens the
page with lavish and notifies you; you ask questions on the page and the builder answers there,
so the chat stays free. It stops when you close the page or after 60 minutes with no question;
`kickoff -w --resume <PR>` starts it again on the same page and warns if the PR changed. A VS Code
CodeTour (needs `vsls-contrib.codetour`) only on request. Read-only: no code leaves the machine.

**Feedback** (`t2pr feedback`): saves a note in your data repo's `feedback/` folder (never
committed; it can hold client context) and returns at once. A separate agent (`copilot -p`, model
`T2PR_FEEDBACK_MODEL`, default the review model in `scripts/models.sh`) then checks the note against the t2pr code: engine or
data, real or not, a duplicate of an open issue or new. It can only write its decision file. The
script then acts:

| Decision | Result |
|---|---|
| engine, real | a GitHub issue on the t2pr repo (label `feedback`), or a comment on the duplicate |
| engine, not supported | `rejected`, with the reason in the note |
| data, real | `data fix proposed`; say "apply FB-…" in a session to apply it after your yes |
| unclear, invalid, or a client word in the text | `held`: nothing is posted |

Before anything is posted, a script blocks your registered repo names, the tracker site, project
key and ticket keys, the data folder name, and each line of `feedback/blocklist.txt` (add your
client's name there). `t2pr` shows one line when notes are held or a data fix waits.

## Layout

**The engine (this repo, `~/.t2pr/engine`)**: the tool only. Edit it here, release it, `t2pr update`.

| Path | Purpose |
|---|---|
| `AGENTS.md` | t2pr rules; read first in every session |
| `GLOSSARY.md`, `WORKFLOW.md` | Terms and files; plain-language step guide |
| `.github/agents/ticket-captain.agent.md` | Coordinator profile `kickoff` loads |
| `.github/skills/ticket-workflow/` | Lifecycle and phase gates (the authority) |
| `.github/skills/tracker/` | Jira or GitHub Issues adapter, ticket body templates |
| `.github/skills/pr-explain/` | PR explainer and the review-page builder (`BUILDER.md`) |
| `.github/skills/discover/` | Discover: 7 places, helper briefs, options card |
| `.github/skills/start-work/`, `verify-change/`, `session-retro/`, `finish-work/` | Delivery skills: worktree start, independent verifier, lessons, guarded teardown. Their scripts ask the guard before `git worktree add/remove`; `verify-change` keeps its config and runs in the data repo's `verify-change/` |
| `templates/` | Per-ticket record templates |
| `scripts/` | `t2pr` (install, modes, engine, update, copy-data), `start-ticket.sh`, `pr-explain.sh`, `pr-page.sh`, `install.sh` (guard hook, checks), `check.sh`, `status.sh`, `learnings.sh`, `init-task.sh`, `discover-*.sh`, `roots.sh`, `guard.py`; tests `test-*.sh` |
| `install.sh` | The one-line installer |
| `examples/workbench/` | One example page of each kind, for a new data repo (`t2pr init`, #13) |
| `.github/ISSUE_TEMPLATE/`, `.github/workflows/`, `.releaserc.json` | Issue formats; CI on every PR; release on merge to `main` |

**The data repo (yours)**: client content and records. The engine never holds it.

| Path | Purpose | Shared? |
|---|---|---|
| `AGENTS.md` | Client rules; they add to the engine's rules | versioned |
| `INDEX.md` | Knowledge entry point and load order: load only what the ticket needs | versioned |
| `knowledge/` | Cross-cutting lessons: what cost time and why | versioned |
| `technologies/` | How the team uses each technology: conventions and traps | versioned |
| `external/<name>.md` | Dated contract for an outside system several repos call | versioned |
| `epics/<EPIC>/` | Shared context a run of tickets reads | versioned |
| `repos/<name>/` | Notes for a repo without its own `AGENTS.md` | versioned |
| `.github/skills/<custom>/` | Client custom skills | versioned |
| `tasks/<TICKET>/` | Shared intake, decisions, learning; one `<REPO>/` folder each with the `status.yaml` resume point + records | local, gitignored |
| `proposals/<slug>/`, `prs/<repo>-<n>/` | Shaping runs; PR notes with no ticket | local, gitignored |
| `verify-change/`, `repositories.local.yaml` | Verifier config and output; your registry | local, gitignored |

`repos/<name>/` has two life stages. Before the repo has its own `AGENTS.md`, it holds a draft
`AGENTS.md` + `CONTEXT.md` to copy into that repo as a PR. Once that lands, delete the draft
`AGENTS.md` and cut `CONTEXT.md` down to a pointer: "read the repo's own files", the `knowledge/`
pages that apply, and any drift the repo keeps on purpose. Never keep a full copy in sync.

### Where a document goes

| Kind | Home | Why |
|---|---|---|
| Epic background, wiki pages, BA documents | `epics/<EPIC>/` | A run of tickets shares it |
| An outside system's contract or API map | `external/<name>.md` | Several repos call it, none owns it |
| Plan, evidence, decisions, handoff, learning | `tasks/<TICKET>/` | One ticket |
| PR learning note, no ticket folder | `prs/<repo>-<n>/` | One PR, local-only |
| Architecture decision record | The repo it constrains | Needs review by the people it binds |
| A lesson that outlives the epic | `knowledge/` | Applies on the next ticket too |

`knowledge/` records the invariant and the check, never current values. A contract map is all
current values, so it lives in `external/` with a date; a durable lesson from it goes to
`knowledge/`. Scope by who owns the thing, not the ticket that made you write it. Record source,
owner, date pulled and how to regenerate for everything gathered, so staleness is checkable.

## Safety model

| Layer | What it does |
|---|---|
| Deny list | One file, `scripts/deny.txt`. `kickoff` and `prsum` start Copilot with `--allow-all` and print a warning; the launchers turn every deny line into a `--deny-tool` rule. Ticket sessions deny `git merge`, `git reset --hard`, `git clean -f`, `git branch -D`, `git checkout .`/`restore .`, PR close/edit, issue create/close/edit, Jira work item delete, repo delete, workflow run, secret set/delete. `prsum` and its page builder are read-only: they also deny commit, push, checkout, switch, fetch, pull, PR create/review/merge/comment and Jira writes. Lines marked `ask` are not denied; the guard hook asks you first (below) |
| Guard hook | `scripts/guard.py`, installed by `install.sh` as a user-level Copilot `preToolUse` hook (`~/.copilot/hooks/t2pr-guard.json`). In t2pr sessions only (the launchers write a session marker) it enforces the same list against wrapped forms (`sh -c`, `$(…)`, `git -C`, `env …`, absolute paths), blocks force pushes and branch deletes, blocks `gh api` writes except PR comments, thread replies and thread resolves (ticket sessions only, and they ask), and blocks `git worktree add` without `approvals.implementation` and `git worktree remove` without `approvals.teardown` in `status.yaml`. Other Copilot sessions are untouched. It checks that an approval is recorded, not who recorded it |
| Ask first | In ticket sessions, `git commit`/`push`, `gh pr create/review/merge/comment`, PR thread replies/resolves and Jira work item create/edit/transition run only after your yes at Copilot's permission prompt (the guard answers `ask`). Exception: commit and push in the data repo run without a prompt, because you approved the knowledge lines in the capture form; the command must name the data repo (`git -C <data repo>` or `cd <data repo> &&`), with no `-c` options, variables or nested repo. Force pushes and branch deletes (also through `git -c remote.*.push`) are always denied. Without the guard hook installed, the launchers deny these commands instead. Skill scripts cannot show the prompt, so `guard-check.sh` refuses `ask` commands |
| Filesystem | `--add-dir` gives full read/write to `repos_root`, `worktrees_root` and scratch dirs (no read-only mode exists). Main clones are never edited, only worktrees; that is a behavioural rule, not a permission boundary |
| Human gates | Stop before: freezing scope and plan; creating or updating tracker issues; starting implementation; changing the owning repo; deleting a worktree. After your approval of the draft, Jira create/edit/transition ask you again at Copilot's prompt; GitHub issue writes are denied, so the agent gives you the exact command. PR create, approve and merge ask you first |
| Ownership | Implements only in the owning repo; other repos get a `cross-repo-handoff.md` for a fresh session there |
| Git | Commits, pushes and PR actions ask you first (see Ask first); never force-pushes or deletes a remote branch. Knowledge lines you approve are committed and pushed to the data repo |
| Subagents | One bounded question each; return evidence, never broaden scope, mutate the tracker or make product decisions |
| Notifications | On `waiting_human`/`blocked`: macOS notification (`osascript`; skipped elsewhere), plus an in-pane `herdr` cue when `$HERDR_ENV` is set |
| Data | `tasks/`, `proposals/`, `prs/`, `verify-change/`, `repositories.local.yaml` stay local. Keep credentials out. Store ticket text, code excerpts and internal links only where your organisation allows; never send them to third-party services without approval |

Use `/remote` when a session must stay reachable from GitHub web or mobile.

## Growing the knowledge layer

Every session should leave the workbench knowing more about your systems. Before its final
message, the agent proposes reusable findings (a command that worked, where a config or owner
lives, a dead end) as exact lines for a named page; it writes only what you approve, then commits
and pushes the data repo. A lesson about t2pr itself becomes a `priority: high` issue through
`t2pr feedback --priority high`, with the same client-data check. Rules:
[`AGENTS.md`](AGENTS.md) "Knowledge capture"; page bar and load order: your data repo's `INDEX.md`
(example: [`examples/workbench/INDEX.md`](examples/workbench/INDEX.md)).

- **Bar:** a lesson earns a page only if it cost real time, will apply again on a different ticket,
  and is not already in a repo. Otherwise a line in an existing page, or nowhere.
- **Find stale lines:** `t2pr drift` (read-only) checks every `path:line` source in your knowledge
  pages against the repos. A line with a `` `snippet` `` is compared: still within 3 lines (✓), moved
  (~, new line shown) or changed (✗, current line shown). A line without a snippet is only checked
  for file and line ("exists, not compared"), so put the key value in backticks, as the full dotted
  name (`orders.created`, not `orders`: a snippet must match a whole token). Commands and URLs
  are never run. Name the repo on the line when the same file exists in several repos.
- **Cache the question, not the answer:** give the `git grep` that finds today's function name,
  not the name itself; names change.
- **Promote:** if `./scripts/learnings.sh` shows a lesson recurring across tickets, promote it into
  `knowledge/` or `technologies/` by hand. The script only surfaces candidates.
- **Budgets:** `scripts/check.sh` enforces context budgets (e.g. `AGENTS.md` ≤ 6000 bytes). Prune
  rather than raise a limit.

Where a new rule belongs depends on what breaks without it:

| Where | Applies | Put it here when a missing rule causes |
|---|---|---|
| `~/.copilot/copilot-instructions.md` | Every session, every repo | Irreversible damage anywhere |
| This workbench | When `ticket-workflow` runs | A wrong answer during ticket work |
| A repo's own `AGENTS.md` | In that repo, shared via review | Wrong code in that repo |
