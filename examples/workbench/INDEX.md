# Workbench index

Flat lookup so an agent loads only what a ticket needs.

**Precedence: the repo wins.** A repo's own `AGENTS.md`, `CONTEXT.md` and `README.md` are the source
of truth for how its code works. Nothing here describes code structure, because that goes stale
within weeks. This workbench holds judgement, rationale and lessons that do not decay.

**Load order:** this index → the `knowledge/` pages the ticket touches → the `technologies/` pages
those name → `external/` for each outside system involved → the repo page only if the repo has no
`AGENTS.md`. For parent-epic context, use [the epic index](epics/README.md).

**Lessons not yet promoted to a page:** `scripts/learnings.sh <keyword>` (in the t2pr engine) greps
every closed ticket's `learning.md`.

## Knowledge: cross-cutting lessons

| Page | Read it when |
|---|---|
| `knowledge/feature-flags.md` | adding, routing or removing a feature flag |

## Technologies: how we use them

| Page | Covers |
|---|---|
| `technologies/gradle.md` | build and test commands, test tiers |

## External systems

| Page | Covers |
|---|---|
| `external/example-partner-api.md` | a dated contract for an outside system several repos call |

## Repos without their own AGENTS.md

See [`repos/README.md`](repos/README.md).
