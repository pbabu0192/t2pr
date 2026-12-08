# Prerequisites

Install these before running `./scripts/install.sh`. It checks the tools; it does not install
skills.

## Tools

| Tool | Needed for | Notes |
|---|---|---|
| [GitHub Copilot CLI](https://github.com/github/copilot-cli) (`copilot`) | Everything | Logged in, on a plan with CLI access |
| `git` | Worktrees, history lookups, repo auto-detection from `origin` | |
| [`gh`](https://cli.github.com) | `prsum`, PR checks and watch; GitHub Issues tracker | `gh auth login` |
| `python3` | `scripts/pr-visual.py` (`prsum` views) | Standard library only |
| [Atlassian MCP server](https://github.com/atlassian/atlassian-mcp-server) | Jira tracker, preferred | In Copilot: `/mcp add`, URL `https://mcp.atlassian.com/v2/mcp`, browser login |
| [`acli`](https://developer.atlassian.com/cloud/acli/) | Jira tracker: fallback when the MCP is not there, and `t2pr doctor` | `brew tap atlassian/homebrew-acli && brew install acli`, then your own API token from [id.atlassian.com](https://id.atlassian.com/manage-profile/security/api-tokens); setup in `.github/skills/tracker/JIRA.md` |
| [Herdr](https://herdr.dev) | Optional in-pane cue on `waiting_human`/`blocked` stops | Any OS; macOS also gets an `osascript` notification without it |

Also: your own local clones of the repos you work in, with access already granted. The workbench
never clones anything; it only points at existing clones.

## Skills

The workbench ships `ticket-workflow`, `tracker`, `pr-explain`, `discover` and the delivery skills
`start-work`, `verify-change`, `session-retro`, `finish-work` in `.github/skills/`; `kickoff` loads
them from the engine. Edit them only in the t2pr repo; changes reach you with `t2pr update`. The lifecycle also calls the external skills below. Copilot CLI
loads user skills from `~/.agents/skills/` and `~/.copilot/skills/`; install each there, then run
`/skills reload` in any open session.

| Skill | Used at | What for | Source |
|---|---|---|---|
| `grilling` | Grill; Shaping | One highest-impact question at a time, after the defaults table | [`mattpocock/skills`](https://github.com/mattpocock/skills) |
| `wayfinder` | Grill, when the fog test trips (user runs `/wayfinder`) | Maps a foggy problem into research branches under `tasks/<TICKET>/map/` | [`mattpocock/skills`](https://github.com/mattpocock/skills) |
| `research` | Exploring an idea (`kickoff -x`) | Primary-source investigation written up as a research doc | [`mattpocock/skills`](https://github.com/mattpocock/skills) |
| `domain-modeling` | Recon and Close, when a term or ADR needs recording | Sharpens `GLOSSARY.md`/`CONTEXT.md` terms and ADRs in the owning repo | [`mattpocock/skills`](https://github.com/mattpocock/skills) |
| `prototype` | Design, when a state model or UI question needs a quick check | Throwaway prototype to answer one design question | [`mattpocock/skills`](https://github.com/mattpocock/skills) |
| `start-work` | Implement | Creates the fresh worktree in the owning repo under `worktrees_root` | Shipped in `.github/skills/` |
| `verify-change` | Verify | Fresh-context verifier: proves claims with runs, sweeps breaking points, reads `INDEX.md`; returns VERIFIED / GAPS / NOT VERIFIED | Shipped in `.github/skills/` |
| `session-retro` | Close, before teardown | Harvests durable lessons before the evidence is gone | Shipped in `.github/skills/` |
| `finish-work` | Close, after `session-retro` | Guarded worktree teardown; refuses on uncommitted, unpushed or open-PR work | Shipped in `.github/skills/` |
| `unslop` | All writing the user sees (via global rules) | Strips AI tells from chat, comments, commits, PR and ticket text | [`cursor/plugins`](https://github.com/cursor/plugins) |
| `wait-what` | Any "explain this" request (via global rules); `pr-explain` style | Explains in ASD-STE100 Simplified Technical English with the repo's terms | [`mattpocock/skills`](https://github.com/mattpocock/skills) |
| `herdr` | Any `waiting_human`/`blocked` stop, when `$HERDR_ENV` is set | Sends the in-pane notification | [`herdrdev/herdr`](https://github.com/herdrdev/herdr) |

GitHub-sourced skills install with the `skills` CLI, for example:

```bash
npx skills add mattpocock/skills@grilling -g -y
npx skills add herdrdev/herdr@herdr -g -y
```

A missing optional skill (`herdr`, `prototype`, `domain-modeling`) only loses that step's helper.

## Platform

macOS gets the built-in `waiting_human`/`blocked` system notification (`osascript`, visible on any
Space). Elsewhere it is skipped silently; `status.yaml` still records the state and `herdr` still
works.
