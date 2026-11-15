# Spring Boot

## Spring Boot

**Injection and lifecycle**
- Constructor injection only; field `@Autowired` is a finding. No circular dependencies resolved via `@Lazy` as a workaround.
- No blocking or failure-prone work in `@PostConstruct`; startup failure should fail startup loudly, not degrade silently.
- Graceful shutdown enabled (`server.shutdown=graceful` + `spring.lifecycle.timeout-per-shutdown-phase`).

**Transactions**
- `@Transactional` on a public method only — **self-invocation bypasses the proxy entirely** and is a classic silent bug.
- `readOnly = true` on query paths; `rollbackFor` set when a checked exception must roll back (default only rolls back on unchecked).
- No HTTP call, message publish, or long computation inside a transaction. No transaction spanning a user interaction.
- `spring.jpa.open-in-view=false` — otherwise lazy loading silently happens in the view layer and hides N+1.

**JPA / persistence**
- `FetchType.LAZY` on every association (`@ManyToOne` defaults to EAGER — a finding).
- N+1 addressed with `@EntityGraph` or `join fetch`, not by making things eager.
- DTO projections returned from queries; entities never serialized straight out of a controller.
- Bidirectional relationship helpers keep both sides in sync; `cascade`/`orphanRemoval` chosen deliberately.
- Batch writes configured (`hibernate.jdbc.batch_size`, `order_inserts`) when the path inserts many rows.
- `ddl-auto` never `update`/`create` outside local dev; Flyway/Liquibase migration checked in, versioned, and backwards-compatible with the currently deployed version.
- `@Version` for optimistic locking where concurrent updates are possible; pessimistic lock scope minimal.

**Web layer**
- `@Valid` on every request body and `@Validated` for parameter constraints, with size limits on collections and strings.
- One `@RestControllerAdvice` producing `ProblemDetail`; no stack trace, exception class name, or SQL in a response.
- `Pageable` with a capped maximum page size (`spring.data.web.pageable.max-page-size`); no unbounded list endpoint.
- `@RequestParam` bounds validated; no user-controlled sort field mapped straight into a query.

**Security**
- `SecurityFilterChain` deny-by-default: `.anyRequest().authenticated()` present, every `permitAll` justified.
- Method security (`@PreAuthorize`) on the service layer for object-level checks, not only URL patterns.
- CSRF disabled only for genuinely stateless token APIs; CORS with explicit origins, never `*` alongside credentials.
- JWT decoder validates issuer **and** audience and expiry; no `nimbus` decoder built without validators.
- **Actuator**: `management.endpoints.web.exposure.include` not `*`, separate management port, `health.show-details` restricted, `heapdump`/`env`/`threaddump` never public. This is the single most common Spring exposure finding.

**Config**
- `@ConfigurationProperties` with `@Validated` over scattered `@Value`; no secret in `application*.yml`.
- `show-sql`/debug logging off in production profile; profile-specific overrides not duplicating the base.

**Resilience and async**
- `RestTemplate`/`RestClient`/`WebClient` built with connect **and** read timeouts — the defaults are effectively infinite. Connection pool sized.
- Resilience4j: retry only on retryable exceptions, with backoff and jitter; a bulkhead or a bounded thread pool alongside the circuit breaker; fallback that degrades rather than masking.
- `@Async` with an explicitly configured `TaskExecutor` — the default `SimpleAsyncTaskExecutor` creates an unbounded thread per call. `@Async` on a self-invoked method does nothing.
- `@Scheduled` on a multi-instance deployment needs ShedLock or equivalent, plus overlap handling (`fixedDelay` vs `fixedRate`).

**Observability**
- Micrometer timers/counters on the paths you'd page on; Actuator `livenessState`/`readinessState` mapped to the platform probes and readiness gated on real dependencies.
- Correlation id in MDC and propagated to downstream calls and message headers.

---

