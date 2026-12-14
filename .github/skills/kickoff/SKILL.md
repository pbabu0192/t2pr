---
name: kickoff
description: Start t2pr work in this chat, as the kickoff command does. Use for /kickoff [args] or "kick off <ticket>".
---

# Kickoff in this chat

The terminal command `kickoff` starts a new Copilot with the t2pr folders, model, agent and safety
guard. This skill does the same in the chat that is open now. The arguments are the same as
`kickoff -h` shows; `-m` and `-e` do not apply here.

## Run

1. Find the command: `kickoff` on `PATH`, else `~/.t2pr/engine/scripts/t2pr kickoff`.
2. By the first argument:
   - none: run `kickoff`. Show its table, then stop.
   - `-w` or `-l`: load the `pr-explain` skill and follow it (`-l` is level 2).
   - `-f`: run `kickoff -f <text>` (or `kickoff -f` alone) and relay its output.
   - anything else (a ticket, `-s`, `-x`, `-a`, `-v`): run `kickoff --here <the same arguments>`.
3. If it fails, show its error and stop. Do not start the work without the guard.

## After `--here`

It prints `Repo folder:`, `Folder: /add-dir …` lines, `Name: /rename …`, `Model for t2pr:` and `Task:`.

1. Show the user, in one short list, what only they can do (an agent cannot run slash commands):
   each `/add-dir` line; the `/rename` line; `/model <model>` if the chat uses another model. If the repo folder is
   not this chat's folder, say so: work there with absolute paths, or restart in it.
2. Read the `ticket-captain` agent (`<engine>/.github/agents/ticket-captain.agent.md`) and follow
   it as if the chat had started with it.
3. Do the `Task:` line as the first instruction of the session.

The guard now covers this chat: commit, push, PR and tracker writes ask the user first; force
push and branch delete are refused. Without `--allow-all`, Copilot also asks before other tools.
