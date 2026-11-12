# Reconnaissance checklist

Scoped by the ticket, never by the subject area. The headings below are prompts, not a form to
complete. Read a line only when the ticket touches it. Leaving three of the four untouched is the
normal outcome, not a gap.

Before reading anything, name the change surface: the files, endpoints or messages the ticket will
alter. If you cannot name it from the ticket, the scope is not fixed yet. Go to Grill and ask.

**Before reading the draft, check whether the repo has grown its own `AGENTS.md` or `CONTEXT.md`
since the draft was last touched.** If it has and the workbench draft doesn't say so, stop and
tell the user the repo has graduated, then offer to cut the draft down to a pointer (a pointer-style
`repos/<name>/CONTEXT.md`) before continuing recon on stale content.

## Repository

- ownership, local path, remote and default branch;
- active instructions and branch/worktree rules — check this repo's `instructions:` and
  `branch_pattern:` in `repositories.local.yaml` first;
- the change surface, and what sits immediately either side of it;
- build, test, lint and local-run commands verified from repository files.

## Technology

- language and runtime versions;
- build tool and resolved dependency tree, the input to the Design survey;
- test frameworks, fixtures, integration harness and local dependencies.

## Boundaries

- domain responsibilities and excluded responsibilities;
- the inbound and outbound contracts the change crosses;
- schemas, compatibility requirements and error contracts;
- data classification, secrets, PII and logging constraints.

## Operations

- deployment unit, configuration and feature flags;
- observability, retries, idempotency and failure recovery;
- upstream and downstream services the change reaches;
- rollout, rollback and release-order constraints.

## Completion

Every material claim has a citation. Unknowns are in `decisions.md`, not disguised as facts. What
the ticket does not touch is still unread.

A section with nothing recorded under it is evidence the ticket does not reach that far. Say so in
one line rather than filling it in.
