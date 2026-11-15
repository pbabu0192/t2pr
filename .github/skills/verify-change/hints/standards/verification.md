# Testing, observability and config standards

Language-neutral — translate each item into the idiom of the detected stack before judging it.

**Two binding rules:** (1) a documented repo standard beats anything here — suppress what the repo deliberately endorses; (2) never report what tooling already enforces.

## Testing

- New behaviour has tests; fixed bugs have a regression test that fails without the fix.
- Tests assert **behaviour, not implementation** — no assertions on internal call sequences that any refactor would break.
- Boundaries covered: empty, single, many, maximum, invalid, unauthorised, and the failure path of each dependency.
- **Not over-mocked** — mocking the thing under test, or asserting only on mocks, means the test proves nothing.
- Deterministic — no reliance on wall-clock time, real sleeps, network access, random values, ordering of hash iteration, or test-execution order.
- Isolated — each test sets up and tears down its own state; no shared fixture mutation.
- Test names state the scenario and expected outcome.
- No disabled, skipped, or assertion-free tests introduced without an explanatory reference.
- Coverage of the *risk*, not a percentage target; critical paths tested at the integration level, not only in units.

## Observability

- Logs structured, with correlation/trace identifiers propagated across boundaries.
- Log levels used meaningfully; no logging in a tight loop or per-row; no duplicate log-and-rethrow.
- **No secrets, credentials, tokens, or PII in logs** — including inside serialised request/response objects.
- Metrics for the things you'd page on: error rate, latency percentiles, saturation, queue depth, business-critical counters.
- New failure modes are detectable — if this breaks in production, would anyone know, and from what signal?
- Trace spans around external calls; errors recorded on the span.
- Log and error messages give the on-call reader enough to act.

## Config

- Configuration from the environment, not compiled in; no environment name branching (`if env == "prod"`) inside business logic.
- Sensible, safe defaults; fail loudly at startup on missing required config rather than at first use.
- No secret in a config file, image layer, build arg, or client bundle.
- Config changes documented alongside the code, and the deployment implication stated (does this need a variable set before rollout?).
- Same artifact across environments; behaviour differs by config only.
