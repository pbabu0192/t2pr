# Correctness standards

Language-neutral — translate each item into the idiom of the detected stack before judging it.

**Two binding rules:** (1) a documented repo standard beats anything here — suppress what the repo deliberately endorses; (2) never report what tooling already enforces.

## Correctness

- Off-by-one, boundary, and empty-collection handling; first/last element; single-element input.
- Null / absent / undefined handled at every boundary the value crosses, not just at the entry point.
- Numeric: integer division and truncation, overflow, floating-point money, rounding mode chosen deliberately.
- Time: timezone-aware where it matters, DST transitions, clock skew, monotonic vs wall clock, ambiguity around midnight.
- String and collection mutation while iterating; aliasing of shared mutable state; defensive copies where ownership transfers.
- Equality and hashing consistent for any type used as a map key or set member; comparator contracts (transitive, symmetric).
- Regexes: anchored where intended, no catastrophic backtracking, correct handling of multi-line and Unicode input.
- Every branch reachable and every early return leaves the system in a valid state.
- New behaviour actually wired up — a flag read, a handler registered, a migration applied. Dead-on-arrival code is a real finding.

## Errors

- No swallowed failures: empty catch blocks, bare `except`, ignored error returns, discarded promises/futures.
- Exceptions not used for ordinary control flow; expected outcomes modelled in the return type.
- Errors carry actionable context (what operation, which identifier) without leaking secrets or PII.
- Fail fast on programmer error; degrade gracefully on environmental error. Don't confuse the two.
- Partial failure leaves no half-written state: either a transaction, a compensating action, or an explicitly documented at-least-once contract.
- Resource cleanup on every path including the error path — connections, file handles, locks, subscriptions, timers.
- Error translation across layers doesn't lose the cause or flatten distinguishable failures into one type.

## Concurrency

- Shared mutable state is either confined to one thread/task, immutable, or guarded — pick one and be explicit.
- Lock ordering consistent (deadlock), lock scope minimal, no I/O or blocking calls while holding a lock.
- No blocking call on an async/event-loop thread; no fire-and-forget task whose failure vanishes.
- Check-then-act sequences made atomic; compare-and-set or unique constraints instead of read-modify-write races.
- Cancellation and timeout propagate through the whole call chain; no orphaned work after the caller gives up.
- Thread pools and connection pools bounded and sized deliberately; no unbounded task spawning per request.

