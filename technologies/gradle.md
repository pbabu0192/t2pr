---
topic: Gradle
---

# Gradle

Groovy DSL, wrapper-pinned.

## Use `make`, not raw Gradle

The repo's own instructions say to prefer `make build` / `make test` / `make format`. The Makefile
wraps Gradle plus the local emulator stack (Azurite, Kafka) that the slower suites need. Reach for
`./gradlew` only when no target covers what you want.

## Three test tiers, split by class name

| Task | Scope | Runs in `check`/`build` |
|---|---|---|
| `test` | everything not named `*IT` | yes |
| `integrationTest` | `*IT` only, Testcontainers-backed | no, opt-in |
| `acceptanceTest` | separate source set, real Functions host + emulators | no, opt-in |

The split exists so `build` stays fast. `acceptanceTest` depends on the packaged Functions artifact
and always reruns.

**The filters key off the class name, not an annotation.** Name unit tests `*Test` and integration
tests `*IT`. A test that follows neither convention runs in the wrong task, or silently never runs —
and a passing build will not tell you.

If you add a new naming convention, update the task filters and source-set wiring in the same
change.

Putting an expensive or environment-dependent test in `test` slows every build for everyone. Put it
in the tier that matches what it needs.
