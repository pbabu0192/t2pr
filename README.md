# t2pr

<p align="center"><img src="assets/banner.svg" alt="t2pr: idea or ticket, agent, you approve, verified, merged PR" width="720"></p>

<p align="center"><b>From ticket to verified PR, with you at every gate.</b><br>
An agent harness for GitHub Copilot CLI. Works with Jira or GitHub Issues, across all your repos.</p>

---

## Highlights

- 🎫 **One command for everything.** `kickoff` starts tickets, ideas, ad-hoc work, PR walkthroughs and verification.
- 🛑 **You approve what matters.** The agent plans first and stops. Nothing is built, pushed or posted without your yes.
- 🔎 **Evidence, not guesses.** Every claim cites a file, a command or a link. A fresh-context verifier proves the change with runs.
- 🧠 **It learns.** Each session proposes lessons for a shared knowledge layer, so the next one starts smarter.
- 📖 **Understand any PR fast.** A review page you ask questions on, and a Learn tab that teaches the concepts.
- 🔒 **Guarded.** A deny list and a guard hook block destructive and outward actions, even when wrapped.

## Quick start

Install the tools in [`PREREQUISITES.md`](PREREQUISITES.md), then:

```bash
gh api -H 'Accept: application/vnd.github.raw' repos/pbabu0192/t2pr/contents/install.sh | sh
t2pr doctor          # guided checks: repos, tracker login, branch names, guard
kickoff PROJ-123     # start a ticket
```

The installer asks before it changes anything and is safe to run again. `t2pr` with no arguments
always shows where you are and the next command to run. A new repo later: `t2pr repo add
<path|url>`. Modes, the registry and tracker login: [`docs/setup.md`](docs/setup.md).

## Usage

```text
kickoff                               status of every open ticket
kickoff PROJ-123 [repo]               start or resume a ticket
kickoff -s "<idea>"                   shape an idea into a ticket draft
kickoff -x "<idea>"                   explore an idea; research and verdict, no ticket
kickoff -a "<task>" [repo]            ad-hoc work with no ticket, same gates
kickoff -w <PR>                       walkthrough of a PR, then a review page you ask on
kickoff -l <PR>                       the walkthrough plus a Learn tab
kickoff -v <PR|branch>                verify a change in its own session
kickoff -f "<text>"                   feedback about t2pr; filed as an issue
kickoff -h                            every flag
```

Each mode in detail: [`docs/commands.md`](docs/commands.md).

## How it works

A ticket runs through **12 phases**: eight for planning (nothing is built) and four for delivery.
🛑 = human gate: the agent stops, notifies you and waits.

```mermaid
flowchart LR
    subgraph planning ["PLANNING: nothing built"]
        direction TB
        p1["1 Resume"] --> p2["2 Intake"] --> p3["3 Recon"] --> p4["4 Discover 🛑"]
        p4 --> p5["5 Grill"] --> p6["6 Design"] --> p7["7 Break"] --> p8["8 Approve 🛑"]
    end
    subgraph delivery ["DELIVERY: code changes"]
        direction TB
        d9["9 Implement"] --> d10["10 Verify"] --> d11["11 Handoff 🛑"] --> d12["12 Close 🛑"]
    end
    planning ==> delivery
```

- **State lives in files.** `tasks/<TICKET>/<REPO>/status.yaml` is the resume point; records sit beside it.
- **The repo always wins.** The workbench keeps judgement and lessons, never how code works.
- **One repo per session.** Work for another repo becomes a handoff for a fresh session there.

Each phase, its gate and its files: [`WORKFLOW.md`](WORKFLOW.md). The parts and the folders:
[`docs/architecture.md`](docs/architecture.md).

## Documentation

| Page | What it covers |
|---|---|
| [`docs/setup.md`](docs/setup.md) | Install, old and new mode, data repo, registry, tracker login, updates |
| [`docs/commands.md`](docs/commands.md) | Every `kickoff` mode: tickets, shaping, PR walkthrough and Learn tab, feedback |
| [`WORKFLOW.md`](WORKFLOW.md) | The 12 phases, step by step |
| [`docs/safety.md`](docs/safety.md) | Deny list, guard hook, ask-first actions, human gates |
| [`docs/knowledge.md`](docs/knowledge.md) | The knowledge layer: what to capture, where it goes, stale-line checks |
| [`docs/architecture.md`](docs/architecture.md) | How the pieces fit; engine and data repo layout |
| [`GLOSSARY.md`](GLOSSARY.md) | Terms and files |
| [`AGENTS.md`](AGENTS.md) | The rules every agent follows |

## Contributing

- Found a problem or a gap? `kickoff -f "<text>"`, or `/t2pr-feedback <text>` in a session.
- PR titles follow Conventional Commits. CI runs `scripts/check.sh` on every PR.
- A merge with `feat` or `fix` makes a release; `t2pr update` installs it.
