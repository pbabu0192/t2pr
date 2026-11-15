# Reliability, performance, data and contract standards

Language-neutral — translate each item into the idiom of the detected stack before judging it.

**Two binding rules:** (1) a documented repo standard beats anything here — suppress what the repo deliberately endorses; (2) never report what tooling already enforces.

## Data

- **Transaction boundaries** explicit and no wider than needed; no network call or long computation inside a transaction.
- **N+1 queries** — a query inside a loop, or lazy loading triggered per row.
- **Query shape** — indexes exist for the predicates and sort keys used; no unbounded `SELECT *` over a growing table; no full scan on a hot path.
- **Pagination** on every collection endpoint and internal fan-out; keyset over offset for large sets.
- **Migrations** — backwards-compatible with the currently deployed code (expand/contract), reversible or explicitly one-way with a stated reason, safe on a large table (no blocking lock, no rewrite), tested against realistic volume.
- **Isolation and consistency** — the chosen isolation level matches the invariant being protected; lost-update and phantom-read scenarios considered; constraints enforced in the database, not only in code.
- **Idempotency** — retried writes don't duplicate; natural or supplied idempotency key.
- **Caching correctness** — key includes everything that varies (including tenant and identity), invalidation on write, TTL chosen deliberately, stampede considered.
- **Data validation at the persistence edge** — nullability, lengths, and enums consistent between schema and code.

## Reliability

- Every outbound call has a **timeout**; no infinite wait.
- **Retries** only on retryable failures, bounded, with exponential backoff and jitter, and only on idempotent operations.
- **Circuit breaking or bulkheading** where a dependency's failure would otherwise cascade.
- **Graceful degradation** — a non-critical dependency's failure doesn't take the request down.
- **Backpressure** — queues and buffers bounded; overflow behaviour chosen, not accidental.
- **Startup and shutdown** — readiness gated on real dependency checks; in-flight work drained on shutdown; no work lost on SIGTERM.
- **Poison messages** and dead-letter handling for consumers; no infinite redelivery loop.
- **Feature flags** for risky changes; a stated rollback path for anything that isn't trivially revertible.

## Performance

- Algorithmic complexity appropriate to realistic input size; no accidental quadratic over a collection that grows.
- No unbounded memory growth — collections that only ever accumulate, caches without eviction, streams read fully into memory.
- Repeated work hoisted out of loops; expensive objects (clients, compiled patterns, parsers) not constructed per call.
- Streaming instead of full materialisation for large payloads and file handling.
- Chatty I/O batched; parallelism used where calls are independent.
- Payload size — no over-fetching fields or rows the caller doesn't use.
- Any performance claim in the change is measurable; if it's a hot path, ask whether it was measured.

## API contracts

- **Backwards compatibility** — no removed or renamed field, no narrowed type, no new required request field, no changed default, no removed enum value, no altered error code or status semantics, without a versioning story.
- New enum values and optional fields handled tolerantly by consumers.
- Idempotency and safety semantics of each HTTP method respected; correct status codes.
- Error responses consistent in shape and documented.
- Public contract documentation (OpenAPI, schema, proto) updated in the same change as the code.
- Event and message schemas evolve compatibly; consumers can be deployed independently of producers.

