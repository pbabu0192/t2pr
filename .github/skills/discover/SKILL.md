---
name: discover
description: Finds every viable option for a problem before any recommendation. Parallel fresh helpers search 7 fixed places, a script checks the record, and the user picks from an options card (Quick, Native, Long-term). Use in the ticket Discover step, in Explore mode, or on /discover.
---

# Discover

Lays out every viable option, from sources, before anyone recommends one. Nothing here edits code.
The workbench root is the `Workbench checkout:` path in the prompt, else three directories above
this skill's resolved real path. Scripts and templates are under the prompt's `t2pr engine:` path, if given.

## Why it is shaped this way

One model in one pass finds the options it thinks are typical, and anchoring survives
reflection. So the search is wide first, split across fresh helpers, grounded in real sources,
and one helper runs on a second model family that sees only the brief. A script checks that each
place was searched; it cannot check judgement, so the user chooses.

## Folder

| Context | Discover folder |
|---|---|
| Ticket | `tasks/<TICKET>/<REPO>/discover/` |
| Explore mode | `proposals/<slug>/discover/` |
| Any other session | `proposals/discover-<slug>/` |

## Mode

- **full**: 4 helpers. Default.
- **light**: 1 helper covers all 7 places with short answers. Use for a fast-track ticket, a
  one-line change, or when the user asks.

## Steps

Record the start time.

1. **Brief.** Write `brief.md`:
   - `Mode: full` or `Mode: light`.
   - `## Problem`: the capability, stated neutrally with no mechanism ("carry a per-record value
     from trigger to final log", not "widen the MDC scope").
   - `## Acceptance criteria`: AC1, AC2, ... from `intake.md` or the user; plus constraints.
   - `## Boundaries`: from the Trace (threads, hops, scopes, consumers, contracts crossed). Doc
     searches use these words; business words miss framework features.
   - `## Rejected families`: only on a rerun (see Rejection).
2. **Facts.** Run `<workbench>/scripts/discover-facts.sh <repo> --resolve > facts.md`. Drop
   `--resolve` if the build cannot run here; it is then listed under "Could not check". Read the
   file; never guess a version.
3. **Helpers.** Read [HELPERS.md](HELPERS.md). Dispatch every helper in **one** message, in
   parallel, as fresh subagents. Full: A, B, C on the session model; D on the second model family
   `AGENTS.md` routes reviewers to, with only `brief.md`. Light: one helper with all 7 places.
   Each writes `place-<n>.md` from `<workbench>/templates/discover-place.md`.
4. **Check the search.** Run `<workbench>/scripts/discover-check.sh <folder>`. On FAIL, re-dispatch
   only the helper that owns each failing place, once, with the FAIL lines. A place still failing
   becomes `could-not-check` with the reason, and the card names it.
5. **Card.** Copy `<workbench>/templates/options-card.md` to `card.md` and merge:
   - Read every `place-<n>.md`. Group options by mechanism; one mechanism is one option, however
     many places found it.
   - **Quick**: the smallest change that meets the criteria now. **Native**: what the product,
     platform or our repos already provide; `Mechanism: none` with `Source: searched <where>:
     nothing found` when no place found one. **Native after upgrade**: only when place 2 found a
     better native option in a newer version; keep the upgrade cost. **Long-term**: heavier work
     that pays off later.
   - Each slot uses a different mechanism. Every other option goes in **Others**; nothing is
     dropped.
   - Per option: `Meets` against each criterion, `Confidence` (`verified` with a source,
     `inferred` without), `Found by` (places and helpers). Mark ⚑ when one helper alone found it.
   - Fill **Places searched** with each place's result and **Time** with the elapsed time.
6. **Check the card.** Run `discover-check.sh <folder> --card` until PASS.
7. **Choose.** Show the card (a lavish page when it is long), with the recommendation and why it
   beats the others, then ask the user to choose. Never choose for them. In a ticket, record the
   choice and the rejected options in `decisions.md`, citing `card.md`.

## Rejection

When the user rejects an option or asks for alternatives to X, ask one question if the reason is
vague, then rerun from step 1 with X's mechanism family under `## Rejected families`. Never answer
with variants of X.

## Stop

Done when the user has chosen. If helper D found a mechanism no other helper found, keep it on
the card with ⚑; do not run more rounds.
