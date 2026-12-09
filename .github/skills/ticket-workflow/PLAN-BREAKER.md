# Plan breaker

Hardens `plan.md` before Approve. Fresh-context sub-agents try to break the plan, a plan-only reader
says what it understood, and a readiness check asks whether each slice can be built without
guessing. The main agent records every result and what was done with it. Nothing here edits code.

## When

- After Design, every ticket. Fast-track: one combined lane for A–C; D and Readiness still run
  (a fast-track plan has one slice, so Readiness is one GO/NO-GO line).
- Again after any material plan change: chosen option, contract, slice added or removed, failure
  handling, validation. This includes every return to Design from Implement or Verify.
- Tasks already past `approval` when this step was introduced don't rewind; they run it on their
  next return to Design.
- Each return to Design starts a new Break run; the round cap below applies per run.

## Lanes

Dispatch A–D in one message, in parallel, as fresh sub-agents on the model AGENTS.md routes plan
breakers to. A–C use the breaker brief; D uses the reader brief (the plan path only).

| Lane | Lens |
|---|---|
| A Evidence and failure | uncited claims, conflicts with current code, untraced failure paths (incl. timeouts, partial failure, retries), what each consumer sees, acceptance criteria with no slice or test |
| B Simpler and existing | a simpler design that still meets the acceptance criteria, YAGNI cuts, stdlib/framework/repo/config mechanism missed, slices to drop or merge, duplication of something that exists |
| C Cons and blast radius | downsides of the chosen option, other flows and shared code touched, cross-repo contracts, rollout and rollback, security, operability and cost |
| D Comprehension | a reader who was not there: reads `plan.md` only and says what it understood; a plan that needs the notes or the repo to be understood is not ready |

## Briefs

Pass only paths, never your reasoning, a plan summary or earlier breaker output. `plan.md` holds
earlier rounds under `## Plan break`, so every lane and Readiness gets a copy without that section.
Make it fresh before each dispatch, in a temp folder (never the task folder), and delete it after:

```sh
copy=$(mktemp -d)/plan.md; awk '/^## Plan break/{s=1;next} s&&/^## /{s=0} !s' plan.md > "$copy"
```

`<plan.md path>` in the briefs below means that copy. `<start>` is the output of `date +%s` just
before you dispatch.

Breaker brief (A–C):

```
You are a plan breaker. You did not write this plan and have no stake in it. Read-only.
Lens <A|B|C>: <lens text from the table>.
Acceptance criteria: <intake.md path>   Plan: <plan.md path>
Author notes, pointers not proof (check decisive claims at the source): <evidence.md>, <decisions.md>
Settled decisions in decisions.md: challenge only with new evidence.
Handoffs in scope: <handoff_source and cross-repo-handoff.md paths, or "none">
Repo (read-only): <repo path>   Knowledge index: <workbench INDEX.md>
Return at most 6 findings, most severe first. Each: severity (blocker|major|minor), claim,
evidence (path:line, command output or doc URL; else "unproven", which cannot be a blocker),
proposed change. No preamble. Time limit: 10 minutes from <start>; check `date +%s` at each
step, and at the limit return what you have.
```

Reader brief (D):

```
You are a reader who was not there. Read-only. Read ONLY <plan.md path>: no repo, no notes, no ticket.
In at most 6 lines: Problem · Change · Not changing · Slice order · Unclear (each term or step you
could not resolve from the plan alone, or "none"). No findings, no advice. Time limit: 5 minutes from <start>; check `date +%s`
at each step, and at the limit return what you have.
```

## Readiness

After the last breaker round, one fresh sub-agent (same model) checks every slice:

```
You implement slices exactly as written. Read-only; you may read the repos to confirm names exist.
Plan: <plan.md path>   Repos: <one path per repo the plan changes>
For each slice: GO or NO-GO. A NO-GO lists each file, function, type or value you would have to
guess, with the candidates you found (path:line). At most 10 lines. Time limit: 10 minutes from <start>;
check `date +%s` at each step, and at the limit return what you have.
```

- A NO-GO returns to Design. A fix that is a material change reruns the affected lanes, D and
  Readiness (it counts toward the round cap). A small fix reruns Readiness only: small means it
  adds or corrects a name, type or path and changes no behaviour, slice, contract or failure
  handling.
- A fix that Readiness triggered always gets one rerun of Readiness, and of D if the fix was
  material, even at the round cap; that rerun is not a round. The cap only stops further
  fix-and-rerun cycles, so Approve never shows a paraphrase or a readiness result older than the plan.
- A NO-GO left after that goes to Approve, which asks the user per slice whether to accept it.

## Triage

Add `## Plan break` to `plan.md`: `Round <n>, <date>, lanes <A ok, B ok, C failed, D ok>, Readiness
<ok|failed|skipped>` (each lane `ok`, `failed` or `skipped`; `ok` means it ran, whatever it found),
then:

- `Lane D paraphrase`: lane D's answer, verbatim, in a fenced block (use a longer fence, e.g. ````,
  if the answer contains ```), or `D skipped: no paraphrase`.
- One row per finding, duplicates across lanes merged:

| Lane | Sev | Finding | Evidence | Disposition |
|---|---|---|---|---|

- `Readiness: GO` or each NO-GO slice with its gaps.

Disposition is one of: `fixed` (what changed in `plan.md`), `accepted risk` (why), `rejected`
(counter-evidence, `path:line`), `you decide`. Keep rejected rows; Approve shows them.

- Each `Unclear` item in the paraphrase is a lane D finding (major). Clarify the plan, then rerun D,
  once per run, not counted as a round (also Readiness if the clarification touched a slice). The
  item is `fixed` when that rerun no longer lists it; otherwise `you decide`.
- A free rerun (D or Readiness) replaces its block in place and keeps the round number. The main agent compares the
  paraphrase with the plan: a paraphrase that contradicts the plan is a blocker (the plan misleads).
- A lane (A–D) or Readiness that fails, times out or returns nothing is not zero findings. Retry it
  once; then mark it failed. Approve needs each one `ok` or a user-approved skip, recorded in the
  round line. Without lane D there is no paraphrase to show, so a failed D needs that skip.
- Fixes that are themselves a material change get one more round: fresh agents, affected lanes
  only, no prior findings passed. At most 2 rounds.
- After the last round, any blocker or major not `fixed`, any lanes that contradict each other, and
  any NO-GO go to Approve as `you decide`. The round limit stops retries; it never clears a finding.
