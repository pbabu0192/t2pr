---
topic: Vavr
---

# Vavr

Functional result types, used instead of unchecked exceptions for expected failure paths.

## When to use

`Either`/`Try` at integration boundaries — external HTTP, Kafka, Service Bus, ERP — where failure is
an expected outcome the caller must branch on.

Keep throwing for programming errors and genuinely unexpected conditions. Mixing the two is the main
way this gets misused: do not throw from a method whose return type is already `Either`/`Try`,
because callers pattern-matching on the result will not see it.

## Preferred patterns

Model a **failure type per operation** rather than a generic error string or exception. Typed causes
keep recovery, metrics and tests precise.

Chain with `.peek()`, `.peekLeft()`, `.map()`, `.fold()`. Avoid `.get()`/`.getLeft()` without first
checking `.isRight()`/`.isSuccess()`.

Assert on `Either`/`Try` directly with AssertJ-Vavr instead of unwrapping in the test.

Keep failure records free of transport types. Decode HTTP at the boundary and pass plain records
inward, or you get package cycles and a domain coupled to the HTTP library.

## Gotchas

**`Either` left types are invariant in Java.** Widening a specific failure to a common supertype
needs an explicit witness, e.g. `.<CallFailure>mapLeft(...)`. This bites at every boundary where
several failure types converge.

**`Option.map` does not collapse `null` to `None`,** unlike `java.util.Optional`. A mapper returning
`null` gives you `Some(null)`; a later dereference can throw. Wrap the nullable result explicitly:
`.flatMap(value -> Option.of(nullableLookup(value)))`. The mapper must return an `Option`, not null.
See the source-backed [contrast](dependency-examples.md#optionmap-keeps-a-null-result-as-somenull).

## Boundary rule

Never put a Vavr collection on a `@Serdeable` model. See `technologies/micronaut.md`.

```java
@Serdeable
record Good(java.util.List<String> refs) {}

@Serdeable
record Bad(io.vavr.collection.List<String> refs) {}
```
