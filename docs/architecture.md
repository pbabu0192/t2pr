# Architecture and layout

## How the pieces fit

```mermaid
flowchart LR
    you(["You"]) -->|"kickoff PROJ-123"| launcher["scripts/start-ticket.sh\nallow-all + deny list"]
    launcher --> captain["ticket-captain agent\n(coordinator)"]
    captain --> skill["ticket-workflow skill\n12-step lifecycle + gates"]

    skill <-->|"read; write only on approval"| tracker[("tracker skill\nJira (Atlassian MCP, else acli) or GitHub Issues (gh)")]
    skill -->|"INDEX.md picks what to load"| kb[("Knowledge layer\nknowledge/ technologies/\nexternal/ epics/")]
    skill <-->|"status.yaml + records"| tasks[("tasks/&lt;TICKET&gt;/\nlocal, gitignored")]
    skill -->|"start-work"| wt["Owning repo worktree\napproved slices only"]
    skill -->|"slice owned elsewhere"| xr["cross-repo-handoff.md\nfresh session in that repo"]
    wt --> verify["verify-change\nfresh-context verifier"]
    verify --> you
    skill -.->|"approved lessons at Close"| kb
```

## The engine (this repo, `~/.t2pr/engine`)

The tool only. Edit it here, release it, `t2pr update`.

| Path | Purpose |
|---|---|
| `AGENTS.md` | t2pr rules; read first in every session |
| `GLOSSARY.md`, `WORKFLOW.md` | Terms and files; plain-language step guide |
| `docs/` | Setup, commands, safety, knowledge layer, this page |
| `.github/agents/ticket-captain.agent.md` | Coordinator profile `kickoff` loads |
| `.github/skills/ticket-workflow/` | Lifecycle and phase gates (the authority) |
| `.github/skills/tracker/` | Jira or GitHub Issues adapter, ticket body templates |
| `.github/skills/pr-explain/` | PR explainer and the review-page builder (`BUILDER.md`) |
| `.github/skills/discover/` | Discover: 7 places, helper briefs, options card |
| `.github/skills/start-work/`, `verify-change/`, `session-retro/`, `finish-work/` | Delivery skills: worktree start, independent verifier, lessons, guarded teardown. Their scripts ask the guard before `git worktree add/remove`; `verify-change` keeps its config and runs in the data repo's `verify-change/` |
| `templates/` | Per-ticket record templates |
| `scripts/` | `t2pr` (install, modes, engine, update, copy-data), `start-ticket.sh` (`kickoff`), `pr-explain.sh`, `pr-page.sh` (with `pr-visual.py` and its `pr-page.css`, `pr-page.js`), `feedback.sh`, `install.sh` (guard hook, status line, checks), `check.sh`, `status.sh`, `learnings.sh`, `init-task.sh`, `discover-*.sh`, `roots.sh`, `guard.py`, `statusline.py` (with `recap.py`); tests `test-*.sh` |
| `install.sh` | The one-line installer |
| `examples/workbench/` | One example page of each kind, for a new data repo (`t2pr init`, #13) |
| `.github/ISSUE_TEMPLATE/`, `.github/workflows/`, `.releaserc.json` | Issue formats; CI on every PR; release on merge to `main` |

## The data repo (yours)

Client content and records. The engine never holds it.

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
| `tasks/<TICKET>/` | Shared intake, decisions, learning; one `<REPO>/` folder each with the `status.yaml` resume point + records. Ad-hoc work uses `tasks/ADHOC-<n>/` | local, gitignored |
| `proposals/<slug>/`, `prs/<repo>-<n>/` | Shaping runs; PR pages and notes with no ticket | local, gitignored |
| `feedback/` | Feedback notes (can hold client context) | local, never committed |
| `verify-change/`, `repositories.local.yaml` | Verifier config and output; your registry | local, gitignored |

`repos/<name>/` has two life stages. Before the repo has its own `AGENTS.md`, it holds a draft
`AGENTS.md` + `CONTEXT.md` to copy into that repo as a PR. Once that lands, delete the draft
`AGENTS.md` and cut `CONTEXT.md` down to a pointer: "read the repo's own files", the `knowledge/`
pages that apply, and any drift the repo keeps on purpose. Never keep a full copy in sync.
