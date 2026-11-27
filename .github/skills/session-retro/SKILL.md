---
name: session-retro
description: "Session retro: harvest the lessons (corrections, decisions, dead ends, friction) and propose them. Use when the user says retro, wrap up, what did we learn, or before finish-work."
---

# Session retro

Most of a session deserves to be forgotten. This skill finds the small part that does not, and
proposes it. It never writes a rule or a memory on its own.

## Run this before teardown

Run the retro **before** `finish-work`, before removing a worktree, and before deleting any branch.

Removing a worktree that is the session's working directory kills the shell for the rest of the
session: every later `bash` call fails with `No such file or directory`, because it starts in a path
that no longer exists. At that point `git log`, `git diff`, branch state and test output are all
unreachable, and the retro has nothing to cite.

First step, always: confirm the worktree still exists and the shell still works.

## Workflow

1. **Scope** — everything since the session opened, or since the last retro. Ask if ambiguous.
2. **Harvest** into four buckets. Every entry cites evidence from this session: a file path, a
   command, an error, or a quote. No evidence, no entry.
   - **Corrections** — where the user overrode you, contradicted you, or caught an error. Richest
     bucket. Mine the user's own reversals too, but frame every entry as a sequence rather than a
     fault: "diagnosis retracted on one green run, then reinstated" carries the lesson; "you were
     wrong" does not.
   - **Decisions** — a choice that had a rejected alternative, plus the reason it lost.
   - **Dead ends** — what was tried, why it failed, what it cost.
   - **Friction** — tooling or process that wasted time.
3. **Check recurrence** — query past sessions for each candidate. See [REFERENCE.md](REFERENCE.md).
   Confirm the store is populated first; if it is not, say so and fall back to severity alone.
4. **Dedupe** — read the recent memories in context and `~/.copilot/copilot-instructions.md`. Never
   propose what is already recorded. If an existing rule is now wrong, propose editing it instead.
   In a t2pr workbench, also check the workbench pages through its `INDEX.md`: a team or system
   fact is proposed as a line on a workbench page (its `AGENTS.md` Knowledge capture rules), not as
   a personal memory, so colleagues get it.
5. **Triage** against the promotion bar. Rank by value, cap at 5 proposals.
6. **Propose, apply only what is approved** — one `ask_user` form, one row per proposal.

## Promotion bar

| Signal | Becomes |
| --- | --- |
| Recurred across 2+ sessions | memory, or a rule in `copilot-instructions.md` |
| Agent behaviour the user had to correct | memory, scoped user or repository |
| Failed silently — produced a plausible but wrong result | memory, **even on first occurrence** |
| Repeated multi-step procedure with a stable shape | new skill proposal |
| Non-obvious technical depth worth teaching | learning doc |
| One-off, no recurrence, failed loudly | **let it go** — name it, drop it |

Severity overrides recurrence in one direction only: a mistake that looks like success on the first
pass gets promoted immediately. A mistake that blew up on contact does not.

"Nothing cleared the bar" is a valid and frequent result. Say so and stop.

## Guardrails

- Never auto-store a memory or edit `copilot-instructions.md`. Propose, wait, then apply.
- No "what went well". Report failures, including your own, without softening them.
- Do not restate what the code does — the diff already says that.
- One session is a hypothesis, not a rule. Label unrecurring lessons as provisional.
- Never report an empty recurrence query as "never happened before" without first proving the store
  holds data. Absent evidence is not evidence of absence.
- Prefer sharpening an existing rule over adding a near-duplicate beside it.
- Skip the learning doc unless the session had genuine technical depth.
- A proposal the user rejects is dead. Do not re-raise it in a later retro.
