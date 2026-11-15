# Java / JVM

## Java / JVM

**Types and API design**
- Immutability by default: `record` for data carriers, `final` fields, unmodifiable collections returned from getters. A mutable collection handed out is a leak.
- `Optional` as a return type only — never a field, parameter, or collection element. No `Optional.get()` without `isPresent()`; prefer `map`/`orElseThrow(supplier)`.
- Sealed interfaces + exhaustive `switch` for closed domain sets, instead of an `if`-cascade on `instanceof`.
- Money and precision: `BigDecimal` with an explicit scale and `RoundingMode` — never `double`. No `BigDecimal(double)` constructor.
- Time: `Instant` for timestamps, `ZonedDateTime`/`LocalDate` where a zone matters. No `java.util.Date`, `Calendar`, or `SimpleDateFormat` (not thread-safe).
- Nullability intent stated (`Objects.requireNonNull` at boundaries, or the project's null annotations) rather than implied.

**Correctness traps**
- `equals`/`hashCode` consistent and never on a mutable field used as a map key; on JPA entities, use the business key, not the generated id.
- Streams: no side effects in `map`/`filter`, no `peek` for logic, no `parallelStream()` without a measured reason (it uses the common pool), collectors that can't handle duplicate keys will throw.
- Autoboxing and string concatenation in hot loops; `Map<Long, …>` lookups boxing per call.
- `try-with-resources` for anything closeable; a `finally` that can itself throw and swallow the original.
- Exception handling: chain the cause, never `catch (Exception e)` at a boundary that can't act on it, never catch `Throwable`, no checked-to-unchecked wrapping that loses the type distinction.
- `ThreadLocal` cleared on the way out (thread-pool reuse leaks state and memory).
- Static mutable state — the usual source of test-order dependence and cross-request leakage.

**Concurrency**
- Virtual threads: no pooling them, no `synchronized` around blocking I/O (pinning) — use `ReentrantLock`; check that thread-confined state and `ThreadLocal`-heavy libraries still behave.
- `CompletableFuture`: always an explicit executor (not the common pool), `exceptionally`/`handle` present, `join()` not called on the calling thread of a request path.
- Executors bounded with a chosen queue and rejection policy; `Executors.newCachedThreadPool()` is unbounded.
- `ConcurrentHashMap.computeIfAbsent` with a mapping function that recursively touches the same map deadlocks.

**Runtime**
- Container heap: `-XX:MaxRAMPercentage` set (the JVM default leaves memory unused or gets OOM-killed); GC chosen deliberately; heap dump on OOM configured.
- No `System.exit` in library or request code; no finalizers.
- Classpath scanning and reflection cost at startup acknowledged where startup time matters.

**Tests**
- JUnit 5 + AssertJ; `@ParameterizedTest` for boundary tables rather than copy-pasted cases.
- **Testcontainers over H2** whenever the code depends on real database behaviour (JSON types, upserts, locking, sequences, dialect-specific SQL). H2 passing proves little.
- No `Thread.sleep` — use Awaitility with a timeout.
- No `@Disabled` without a linked issue.
- **ArchUnit** (or Micronaut/Spring modularity equivalent) for layering rules — this is the enforcement point for architecture constraints that otherwise drift.

---

