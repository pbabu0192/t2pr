---
name: t2pr-feedback
description: Save feedback about t2pr in one line, then continue. Use for /t2pr-feedback <text> or "apply FB-…".
---

# t2pr feedback

## Save: `/t2pr-feedback <text>`

1. Fill the fields from the session; do not ask for them:
   - `--type`: bug (t2pr did something wrong), miss (t2pr did not find what it should have),
     feature (something new), other.
   - `--where`: ticket, repo, lifecycle step, skill.
   - `--expected`: what should have happened, one line.
   - `--evidence`: the file paths (with `:line`) that show it.
2. Show the note in three lines (type and text · where · expected) and ask "Correct?" once.
3. Run `scripts/feedback.sh` in the t2pr engine (the engine path is in the session prompt):

   ```sh
   <engine>/scripts/feedback.sh --type miss --where "PROJ-123 · example-service · Design" \
     --expected "…" --evidence "tasks/…/plan.md:40" "<the owner's text>"
   ```

4. Relay its one line, then **continue the interrupted work** at the step where it stopped.

A separate agent checks the note in the background: an engine item becomes a GitHub issue (or a
comment on a duplicate) after a client-data check; a data item gets a proposed fix. `t2pr feedback`
in a terminal lists the notes and their status.

## Apply a data fix: "apply FB-…"

1. Read `<data root>/feedback/FB-….md`, section `## Check`, line `Proposed fix`.
2. Show the change and ask before you write it.
3. After the edit: `<engine>/scripts/feedback.sh set-status FB-… "data fix applied"`.
   On a no: `set-status FB-… dropped`.
