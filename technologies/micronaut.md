---
topic: Micronaut
---

# Micronaut

Start here for a Micronaut task. This is a discovery guide, not a substitute for the owning
repository or its resolved dependencies. Azure Functions owns its triggers and invocation lifecycle;
Micronaut supplies application services and integrations.

For capabilities owned by another library, use the [dependency guide](dependencies.md). Do not
limit a survey to Micronaut because Micronaut constructs the calling bean.

Read only the relevant section of the [capability reference](micronaut-reference.md). It covers
native mechanisms, alternatives, versioned sources and verification cases. The dated local
inventory, if any, lives in a `proposals/<slug>/` evidence file; it is not runtime authority.

## Before proposing a solution

1. State the capability without naming a mechanism. For example, "carry a known business reference
   through processing and the final outcome log", not "widen MDC".
2. Read the repo instructions, build and relevant config. Distinguish the Gradle plugin, platform
   BOM and resolved runtime modules. A version in a cache, another repo or an open PR proves none
   of those for this task.
3. Map the boundaries that matter: trigger, batch item, method, retry attempt, subscription,
   thread hop, outgoing call and exported telemetry. Mark where a value first becomes known.
4. Survey JDK support, every plausible resolved dependency, existing repo patterns and config-only
   options before custom code. Use a fresh-context investigator for a substantial design survey.
   Read the resolved source or matching reference docs when behaviour decides the design.
5. Present each candidate with its source, what it gives, what it cannot give and why it was
   rejected. Label facts, assumptions, questions and decisions. Missing evidence stays open.
6. Prove the chosen behaviour at the actual boundaries, including failure, retry, concurrency and
   cleanup where relevant. A unit test of a context holder does not prove host or executor
   propagation, and console output does not prove backend export.

Resolve components in the owning repo using its existing wrapper and build conventions:

```sh
./gradlew dependencyInsight --configuration runtimeClasspath --dependency micronaut-core
./gradlew dependencies --configuration runtimeClasspath
```

These resolve dependencies; they do not run tests. Check repo-specific Gradle configuration before
executing them. If resolution is blocked, record the limitation rather than calling a declaration
a resolved version.

## Route the task

| Capability | Inspect before custom code |
|---|---|
| Select or configure an implementation | scopes, qualifiers, factories, `@Requires`, configuration binding, environments, replacement beans |
| Diagnose HTTP traffic | per-client logger settings, transport logging, redaction/body limits, management logger endpoint |
| Add headers or inspect requests/responses | method-based and legacy client/server filters, matching, ordering, continuation and body/error semantics |
| Wrap one logical operation | existing reporter, AOP interception, retry ordering, synchronous versus deferred completion |
| Carry context across work | `PropagatedContext`, thread context elements, MDC integration, Reactor, OTel and each executor/host boundary |
| Correlate logs or traces | per-event key-values, MDC, span attributes, baggage, logging bridges and exporter capture settings |
| Control retries or load | retry predicates, circuit breakers, timeouts, pools, idempotency, scheduling and caching |
| Handle payloads | Micronaut Serialization versus Jackson, introspection, validation, binding and exception handlers |
| Consume or publish messages | the installed Kafka/JMS/Azure adapter, broker metadata, acknowledgement and host retry ownership |
| Secure endpoints or clients | installed security/OAuth support, token handling and filter ordering |
| Persist or coordinate writes | installed Data/SQL/R2DBC/transaction modules, transaction boundaries and migrations |
| Operate or test the application | health/management/metrics, configuration exposure, Micronaut Test, replacements, existing test harness, AOT/native constraints |

These are candidates, not claims that every module is installed. Use the reference's version and
availability notes, then verify the target build.

## Logging and correlation

First decide whether the requirement concerns one log event, one record, one invocation, one
HTTP attempt or a cross-service trace. They have different lifetimes.

Do not jump from "MDC is thread-local" to "use baggage". Compare explicit values, per-event
SLF4J fields, scoped MDC, Micronaut context propagation, tracing and baggage. Determine whether
the identifier may leave the service. Business identifiers are not automatically safe baggage,
and span attributes do not automatically become log attributes.

Compare native logging config, filters and logical-call interception separately. A transport log,
a filter invocation and a business outcome are not interchangeable counts. Inspect the actual
retry/advice composition before claiming something logs once per attempt or once per operation.

Any use of an `@Internal` bridge needs an explicit upgrade-risk decision and a survey of public
alternatives. Do not copy an open PR as framework guidance.

For a business-reference correlation task, cover the reference becoming known after parsing, invalid input with no reference,
final trigger logs, concurrent records, reused threads, nested context restoration and standalone
mapper calls. Prove header propagation and telemetry export separately if they are in scope.

See [observability](../knowledge/observability.md) for payload safety and metric contracts.

## Workbench decisions to preserve

These are workbench decisions, not universal Micronaut limitations:

- Use constructor injection. Field injection is allowed only where the Functions host constructs
  the class; suppress the specific analysis rule, explain why and flag it for review.
- Keep `io.vavr.collection.*` out of boundary models; use Java collections there.
- Keep token clients outside payload logging. An OAuth form body can contain secrets even when
  headers are masked.
- Use typed status handling and test error responses. Do not generalise 404 behaviour across
  return types, blocking/reactive clients or `exception-on-error-status` settings.
- If non-standard HTTP codes matter, check the numeric code rather than forcing an enum.
- Keep retry classification explicit and configuration externalised. Diagnostics must not change
  the business outcome.
- Prefer ordinary typed reporters unless AOP or a filter adds a real lifecycle benefit.

For Functions bindings, distinguish the compile-time annotation, the host's binding expressions
and settings, and Micronaut configuration. Check the binding's own contract rather than treating
Micronaut HTTP filters or config as hooks into the Functions host.
