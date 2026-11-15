# Micronaut

## Micronaut

**Compile-time DI and AOT**
- Constructor injection; anything reflective needs `@ReflectiveAccess`, and beans that get serialized need `@Introspected` — missing these compile fine and fail at runtime (especially in native image).
- Scope correctness: `@Singleton` (no mutable state), `@Prototype`, `@Refreshable`, `@RequestScope`. A singleton holding request state is a Blocker.
- `@Requires` conditions on beans, and `@Factory` for third-party objects rather than reflection tricks.

**Spring habits that break here**
- Transactions come from `jakarta.transaction`/`io.micronaut.transaction`, not `org.springframework`. Mixed annotations mean no transaction at all.
- No component scanning at runtime; a bean not annotated simply doesn't exist.
- Validation is `jakarta.validation` with `@Valid` on the controller method, and the class needs `@Introspected` for constraint metadata.

**Event loop — the big one**
- **Never block the Netty event loop.** Any JDBC, file, or blocking client call from a controller must be on `@ExecuteOn(TaskExecutors.BLOCKING)`, or return a reactive type end to end. A blocking call on the event loop degrades the whole instance, not just that request — treat it as a Blocker.
- Don't mix: a method returning `Mono`/`Publisher` that internally calls a blocking repository is the same bug wearing a reactive costume.

**Clients and resilience**
- Declarative `@Client` with `read-timeout`/`connect-timeout` configured, `@Retryable` with a multiplier, `@CircuitBreaker` where a dependency can fail.
- Streaming responses use `@Client` streaming APIs rather than materialising a large body.

**Data**
- Micronaut Data queries are generated at compile time — a method name typo is a build failure, but an unbounded `findAll()` is still a finding.
- `@Join` to avoid N+1; DTO projections; explicit `@Transactional` boundaries; `@Query` reviewed for injection when using string concatenation.

**Native image**
- Reflection, dynamic proxies, resource loading, and service loaders declared in config; build-time vs run-time initialisation deliberate.
- Any startup-time or memory claim about native image is verified by running it, not asserted.

**Tests**
- `@MicronautTest`; `transactional = false` when the test needs committed state visible to another connection; `@MockBean` scoped so it doesn't leak across tests; Testcontainers via `@TestResourcesProperties` or explicit lifecycle.

---

