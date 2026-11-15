# Implementation plan

## Goal

## Approved scope

## Current behaviour

## Proposed behaviour

## End-to-end trace

| Hop (producer, runtime, failure path, consumer) | What actually happens | Citation |
|---|---|---|

Assumptions (hops with no citation):

## Options

Chosen in Discover: <option and mechanism>, see `discover/card.md`. Rejected options and the
reasons are in `decisions.md`.

## Implementation slices

| Slice | Owning-repo change | Dependency | Verification |
|---|---|---|---|

## Failure modes

## Plan break

Filled by the Break step; see `PLAN-BREAKER.md`. Shape:

Round <n>, <date>, lanes <A ok, B ok, C ok, D ok>, Readiness <ok|failed|skipped>

Lane D paraphrase:

```
<lane D's answer, verbatim>
```

| Lane | Sev | Finding | Evidence | Disposition |
|---|---|---|---|---|

Readiness: GO | NO-GO per slice with the gaps

## Rollout and rollback

## Cross-repository handoffs

Use `cross-repo-handoff.md` for each non-owning repository. Approval state lives only in
`status.yaml`.

