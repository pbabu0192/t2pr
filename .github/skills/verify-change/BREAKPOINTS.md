# Breaking-point sweep

Every change is checked against **every** surface below. For each one, decide **touched** or **not touched**, and give the evidence (the hunk, the grep, the caller you found). "Not touched" without evidence is not allowed. For each touched surface, try the listed attacks with real runs (proof methods in `PROOFS.md`). An attack you can't demonstrate is dropped.

A surface can fail in two ways:
- **Breakage:** something that worked before now doesn't. This is a defect.
- **Missing companion change:** the change needs a matching update elsewhere (another env's config, a consumer, docs, a dashboard, a runbook, a client) that isn't there. This is a gap.

| # | Surface | Touched when the diff… | Attacks |
|---|---|---|---|
| 1 | **Callers & callees** | changes a function's signature, return shape, nullability, exceptions, side effects, or timing | Find every call site (in this repo and related repos). Run each caller's tests. Look for callers that relied on the old semantics: an exception they caught, a null they checked, ordering, a default argument. For a shared unit (helper, client, publisher, base class, config, log format), list callers outside the intent's scope whose observable output changes: a scope note unless something breaks |
| 2 | **Public contracts** | changes an HTTP/gRPC/GraphQL API, an event or message schema, a CLI's flags or output, a library's exported API, file formats, or exit codes | Schema diff base vs head. Old client/consumer fixture against new producer, and new client against old producer when they deploy separately. Enum additions, field removal or renames, type, unit, and default changes, required vs optional |
| 3 | **Persisted data** | touches a schema, migration, ORM model, serialisation of stored data, cache keys/values, or search indexes | Migrate an ephemeral DB seeded with realistic **existing** data, not empty tables. Read old rows with new code. Rollback/down. Lock time on large tables. Stale cache entries in the old shape. Re-running is idempotent |
| 4 | **Config & environments** | adds, renames, or changes the default of a config key, env var, secret, or feature flag | Is it set in every environment's config (dev, test, staging, prod, Helm values, IaC, `.env.example`)? Missing → fails fast or silently uses a bad default? Flag on and off both work. Old config still accepted during rollout |
| 5 | **Deploy, rollout & rollback** | changes something where the order of deployment matters, or runs two versions side by side | Mixed versions during a rolling deploy (old reader with new writer, and the reverse). Deploy order between services/repos. Can it be rolled back after data is written in the new shape? Startup and readiness still pass |
| 6 | **Build, packaging & CI** | touches build files, Dockerfiles, CI workflows, dependency manifests, or generated code | Clean build from scratch in the worktree. Container builds and starts. CI steps still reference existing paths. Generated code regenerated and in sync |
| 7 | **Dependencies** | adds or upgrades a library, runtime, base image, or external service | Changelog breaking changes vs the APIs used here. Transitive version shifts in the lockfile. Licence. Is it already available in the repo (reinvention)? Runtime version compatibility |
| 8 | **Security & access** | handles input, auth, permissions, tenancy, secrets, file paths, queries, or what gets exposed | Malicious input repro (injection, traversal, oversized payloads). Unauthorised or other-tenant access attempt. Secrets in code, logs, or errors. New endpoint or file reachable without auth |
| 9 | **Concurrency, state & time** | touches shared state, async code, retries, locks, ordering, scheduling, clocks, or time zones | Stress or parallel runs. Duplicate and out-of-order delivery. Retry after a partial write. DST, midnight, month-end, and time zone boundaries |
| 10 | **Performance & resources** | touches a hot path, loops, queries, payload sizes, memory, connections, or limits | Benchmark base vs head on realistic sizes. N+1 query count. Unbounded growth (collections, caches, queues). Pool or file-handle leaks. Timeouts present on outbound calls |
| 11 | **Failure handling & resilience** | adds or changes an outbound call, error path, retry, fallback, or transaction | Force each dependency to fail, hang, or be slow. Nothing swallowed. Partial failure leaves consistent state. Retries bounded and idempotent |
| 12 | **Operability** | changes behaviour someone may have to support in production | See "Operability detail" below |
| 13 | **User-facing surface** | changes UI, copy, accessibility, i18n, emails, or notifications | Drive the real UI. Screenshots at mobile and desktop widths. Keyboard and screen-reader basics. Long strings and other locales. Existing user flows unaffected |
| 14 | **Tests** | adds, removes, skips, or edits tests or fixtures | Removed, skipped, or loosened assertions (compare with base). New tests fail on base. No over-mocking of the thing under test. Flaky (run 3–5×) |
| 15 | **Docs & runbooks** | changes behaviour that README, API docs, ADRs, runbooks, or onboarding docs describe | Grep docs for the changed names and behaviour. Run the commands the docs show. An ADR contradicted without a new decision record |

## Operability detail (surface 12)

Imagine you're on call months from now, the feature misbehaves, and you have only production telemetry. For each failure mode found while tracing, force it in a probe, capture what's emitted, and judge from the captured output:

- **Detect:** something is emitted at a level matching repo practice. A failure that emits nothing is a gap.
- **Locate:** a distinct message or event name ties it to this code, not a generic shared error.
- **Diagnose:** it carries the fields sibling log lines in this repo always carry (trace/correlation ID, tenant…), the identifiers of the thing being processed, the cause (exception with stack, or a reason code), and the inputs that decided the branch. List each missing field and its precedent `file:line`.
- **Safe:** no secrets or personal data, no logging per item in hot loops, no log-and-rethrow.
- **Watched:** dashboards and alerts in related repos still match the names and fields, and comparable features' panels and alerts have an equivalent for this one.

## Beyond the table

If the change touches something none of these rows cover (hardware, ML models, licensing, legal text, billing amounts…), add a row with the same discipline: what it touches, how it could break, the run that proves it.
