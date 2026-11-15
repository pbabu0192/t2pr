# Architecture decision — drift

Additions to the standards files, not replacements.

## Architecture decision (drift)

The question is **not** whether the decision was good — it's whether the codebase still honours it.

**Inputs.** You are given the decision record(s) and a list of concrete, checkable constraints extracted from them (allowed dependency directions, module boundaries, chosen technology, forbidden patterns, required cross-cutting mechanisms).

**Method.** For each constraint, go and look. Don't reason from the decision text alone — grep the code, read the imports, list the actual dependencies, and cite what you find.

- **Dependency direction** — search imports/includes/requires across the boundary the decision drew. Any edge pointing the wrong way is drift; cite the file and the import line.
- **Boundary integrity** — is the module reached only through its stated entry point, or do callers reach past it into internals?
- **Chosen technology** — is the decided library/pattern/transport actually used everywhere the decision applies, or does a second mechanism exist alongside it? Two ways to do one thing is the most common drift.
- **Superseded patterns** — does code the decision replaced still exist and still run? Distinguish *not yet migrated* (with evidence of a migration in progress) from *silently abandoned*.
- **Forbidden patterns** — grep explicitly for what the decision ruled out.
- **Required mechanisms** — if the decision mandated something cross-cutting (all writes via the repository layer, all outbound calls through the resilience wrapper, all events on the shared schema), find the paths that bypass it.
- **Fitness criteria** — did the decision state a measurable target (latency budget, deployability, module count, coupling limit)? Is anything actually measuring it, and does the current state meet it? "No mechanism enforces this" is itself a finding.
- **Enforceability** — for each constraint, is it enforced by tooling (architecture test, lint rule, dependency-check, module system, CI gate) or only by convention? Convention-only constraints are the ones that drift; recommend the enforcement point.
- **Undocumented divergence** — a place where the code has settled on something different and arguably better. Report it as a finding of the *record* being stale, and recommend either reverting the code or superseding the ADR. Don't silently endorse either.

**Severity mapping for this mode.** A violated constraint that breaks a stated invariant or lets a forbidden dependency into production is a Blocker. A convention-only constraint with scattered violations is a Major. A stale record where the code is consistent and sound is a Minor with a recommendation to supersede the ADR.

**Report shape.** One row per constraint: constraint → verdict (honoured / drifted / unenforceable / superseded-in-practice) → evidence (`file:line`) → recommendation.
