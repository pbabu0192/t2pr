# Plan breaker

Hardens `plan.md` before Approve. Fresh-context sub-agents try to break the plan; the main agent
records every finding and what was done with it. Nothing here edits code.

## When

- After Design, every ticket. Fast-track: one combined lane.
- Again after any material plan change: chosen option, contract, slice added or removed, failure
  handling, validation. This includes every return to Design from Implement or Verify.
- Tasks already past `approval` when this step was introduced don't rewind; they run it on their
  next return to Design.

## Lanes

Dispatch all lanes in one message, in parallel, as fresh sub-agents on the model AGENTS.md routes
plan breakers to.

| Lane | Lens |
|---|---|
| A Evidence and failure | uncited claims, conflicts with current code, untraced failure paths (incl. timeouts, partial failure, retries), what each consumer sees, acceptance criteria with no slice or test |
| B Simpler and existing | a simpler design that still meets the acceptance criteria, YAGNI cuts, stdlib/framework/repo/config mechanism missed, slices to drop or merge, duplication of something that exists |
| C Cons and blast radius | downsides of the chosen option, other flows and shared code touched, cross-repo contracts, rollout and rollback, security, operability and cost |

## Brief

Pass only paths, never your reasoning, a plan summary or earlier breaker output:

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
proposed change. No preamble. Stop after 10 minutes.
```

## Triage

Add `## Plan break` to `plan.md`: `Round <n>, <date>, lanes <A ok, B ok, C failed>`, then one row per
finding, duplicates across lanes merged:

| Lane | Sev | Finding | Evidence | Disposition |
|---|---|---|---|---|

Disposition is one of: `fixed` (what changed in `plan.md`), `accepted risk` (why), `rejected`
(counter-evidence, `path:line`), `you decide`. Keep rejected rows; Approve shows them.

- A lane that fails, times out or returns nothing is not zero findings. Retry it once; then mark it
  failed. Approve needs every lane `ok` or a user-approved skip, recorded in the round line.
- Fixes that are themselves a material change get one more round: fresh agents, affected lanes
  only, no prior findings passed. At most 2 rounds.
- After the last round, any blocker or major not `fixed`, and any lanes that contradict each other,
  go to Approve as `you decide`. The round limit stops retries; it never clears a finding.
