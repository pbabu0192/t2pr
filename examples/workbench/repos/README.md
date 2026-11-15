# Repo notes

Per-repo pages, only where a registered repo lacks its own agent docs. Each `repos/<name>/` has two
life stages:

1. **Draft:** the repo has no `AGENTS.md`. Hold a draft pair here, `AGENTS.md` (source of truth,
   tech stack, project shape, commands, working rules, testing, commit/PR conventions, permission
   boundaries, secrets, when stuck) and `CONTEXT.md` (`## Language` glossary of easily misread
   terms), written to be copied into that repo and raised as a pull request.
2. **Graduated:** once that PR lands, delete the draft `AGENTS.md` and cut `CONTEXT.md` down to a
   pointer: read the repo's own files, the workbench `knowledge/` pages that apply, and drift the repo
   carries on purpose. [example-service](example-service/CONTEXT.md) shows this shape.

Never keep a full copy in sync with the repo's real docs; a stale copy of a rule the repo enforces
is worse than no copy. The owning repo always wins.
