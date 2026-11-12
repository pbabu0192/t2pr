---
topic: Micronaut capability reference
reviewed: 2026-10-26
---

# Micronaut capability reference

Read [the discovery guide](micronaut.md) first. Load one section here for the task, not the whole
document. This reference supplies candidates and evidence. It does not prescribe one design or
claim every module is installed.

## Evidence and version limits

Facts below use core **4.10.26** and tracing **7.2.0** tagged source, plus versioned Serialization
**2.16.2**, Validation **4.12.0**, Micrometer **5.13.2**, Kafka **5.10.0** and Azure **5.12.0**
guides. The OTel Logback source is release **2.20.1**, corresponding to the recorded
**2.20.1-alpha** instrumentation artifacts. OTel context helpers were inspected at **1.54.1**.
These are research baselines, not the current runtime versions of any particular repo.

The research inspected several application checkouts read-only; some had older packaged jars, some
had no packaged evidence, and no current dependency tree was generated. A packaged jar proves
presence in that artifact, not selection by the current checkout or successful runtime behaviour.

The [tracing 7.2.0 catalog][tracing-catalog] declares core BOM 4.10.3 and OTel 1.54.1. One inspected
application package contained core 4.10.26 and OTel 1.62.0. A library's build baseline and an application's
selected dependencies can differ legitimately. This difference alone proves no incompatibility.
Check the target's plugin, platform, selected modules, constraints and runtime behaviour separately.

**Evidence labels:** tagged source and versioned guides support facts for the stated baseline.
Sections marked **discovery only** name optional capabilities whose current application versions
were not established. They are research routes, not implementation recommendations. Decisions belong
in the task record; missing runtime evidence remains an open question.

## Capability routing

| Need | Start here | Boundary to prove |
|---|---|---|
| Configure or select a component | DI and configuration | actual active environment and bean selection |
| Add headers, inspect requests or reject traffic | HTTP filters | matching, order, error path and transport |
| Diagnose HTTP traffic without new code | HTTP logging | client scope, sensitive data and retry count |
| Preserve context across threads | Context and correlation | capture, resume, concurrency and restoration |
| Wrap a logical operation | AOP and resilience | completion, retries, cancellation and idempotency |
| Convert or reject a payload | Serialization and validation | actual mapper, annotation processor and input contract |
| Trace or measure work | Instrumentation and operations | instrumentation, enrichment, export and backend query |
| Consume or publish messages | Messaging and Functions | host versus framework ownership, acknowledgement and headers |
| Authenticate, persist, cache or test | Ecosystem discovery | installed module and version before adoption |

## DI, configuration and lifecycle

Micronaut generates bean definitions and introspection metadata at compile time. That does not
make application state or environment checks compile-time constants. The tagged [configuration
guide][configuration] describes property sources, environment/system-property overrides and typed
binding. YAML itself needs a parser dependency; file naming alone does not enable a format.

| Candidate | When it fits | What still needs checking |
|---|---|---|
| Constructor injection, qualifiers, `@Primary` | explicit dependencies and selection among implementations | workbench policy requires constructor injection outside host-created entrypoints |
| `@Factory` and factory methods | third-party objects needing construction/configuration | scope, shutdown and whether a native factory already exists |
| Singleton, `@Prototype`, eager `@Context`, request scope | component lifetime | a singleton is not per invocation; an HTTP request scope is not a generic broker-record scope |
| `@Requires` | bean selection by property, environment or available beans/classes | metadata is compiled; runtime conditions inspect the real context |
| `@ConfigurationProperties`, immutable config | grouped typed settings rather than scattered lookups | binding, conversion, validation, missing values and precedence |
| `@EachProperty` / `@EachBean` | one bean per configured entry or existing bean | qualifiers and lifecycle; not needed for one fixed instance |
| `@Refreshable` and refresh events | replaceable refresh-scoped beans | not a promise that every dependent client, pool or host binding refreshes |
| Bean lifecycle listeners | decorate/initialise third-party beans | initialization listener runs before `@PostConstruct`; created listener after |
| Application events | in-process notification | do not assume durable delivery or transactional messaging |
| `@Introspected` | reflection-free bean metadata | introspection does not itself register a DI bean |

Sources: [DI annotations][di-annotations], [runtime conditions][requires-conditions],
[configuration binding][config-binding], [per-property beans][each-property],
[per-bean creation][each-bean], [refresh scope][refresh-scope],
[bean lifecycle events][bean-events], [application events][application-events],
[introspection][introspection].

Decision checks: prefer existing property binding and conditions to a custom toggle registry.
Establish whether a setting is read at build, application startup, bean construction, request time
or by the Azure host. Refreshing one layer does not prove the others change.

## HTTP filters

### Available forms

| Form | What it gives | Cost or limitation |
|---|---|---|
| `HttpClientFilter` / `HttpServerFilter` with `@Filter` | existing Publisher-chain interception | application code manages reactive chaining; keep working inherited implementations unless a change needs more |
| `@ClientFilter` / `@ServerFilter` with `@RequestFilter` | method-based request processing, mutation or short-circuit response | match and return semantics matter; methods default to the event loop |
| `@ResponseFilter` | response mutation or appropriate downstream error handling | not all failures arrive as exceptions, especially on the server |
| Request filter with continuation | run downstream processing, then inspect the outcome | blocking continuation needs `@ExecuteOn`; reactive continuation needs correct subscription/lifetime |
| `@PreMatching` server request filter | processing before route matching | route-specific metadata is not yet available |
| `MutablePropagatedContext` parameter | extend context for downstream work | only the actual instrumented boundary carries it |

The [method-filter guide][filter-methods], [request annotation][request-filter] and
[response annotation][response-filter] define supported arguments and returns. `void` continues;
an appropriate response can short-circuit. Reactive return values defer continuation. These
method-based filter annotations are available since core 4.0.0, not a safe assumption for a 3.x
runtime.

Body binding with `@Body` forces full buffering, even when the controller otherwise streams.
The guide explicitly limits this support to compatible backends. Do not assume Netty body/filter
capabilities also exist in every Functions HTTP adapter. For low-level body inspection, first read
the [ByteBody ownership/splitting contract][byte-body]; consuming a stream for logging can change
application behaviour.

### Matching and order

`@ClientFilter.value` / `patterns` match request paths; they are not a list of client IDs.
`serviceId` selects client service identifiers and `excludeServiceId` excludes them.
`methods` narrows HTTP methods. Ant-style is the default, regex is an option.
The [annotation][client-filter] and [resolver][client-resolver] distinguish path matching from
identifier matching. A host name, path and named client are not interchangeable selectors.

`@FilterMatcher` supports a custom marker shared by a filter and selected clients. It is useful
when several clients share a policy without a global `/**` filter. Verify the actual client
metadata; never assume a business-client marker also safely includes a token client.
Source: [matcher annotation][filter-matcher].

Request filters execute from the smallest order to the largest; response filters reverse that
order. Method `@Order`, class `Ordered` and class `@Order` provide ordering.
Source: [filter ordering][filter-order]. `InterceptPhase` orders AOP, not this pipeline.
For authentication/tracing-dependent work, inspect the installed integration's order rather than
guessing where a principal or span becomes available.

### Errors and asynchronous completion

Response-filter exception parameters control eligibility. A matching `Throwable` handles errors;
a nullable error parameter permits both paths. On the server, exceptions become error responses
between filters, so inspect status and the exception attribute where required. A client response
filter and a server response filter therefore do not have identical error semantics.
Sources: [response annotation][response-filter], [filter error states][filter-errors].

Do not confuse one HTTP exchange with one retried business call. Test matching and cleanup on
success, HTTP error, connection failure and cancellation. A transport failure may have no response.

Illustrative baseline usage, not a project implementation:

```java
@ClientFilter(patterns = "/**", serviceId = "partner")
final class PartnerHeaderFilter {
    @RequestFilter
    void addHeader(MutableHttpRequest<?> request) {
        request.header("X-Caller", "example-adapter");
    }
}
```

This needs the named client `partner`. It does not select arbitrary clients by URL host.

When selecting one client, this similar-looking alternative is wrong:

```java
@ClientFilter("partner")
final class PartnerHeaderFilter { /* filter methods */ }
```

The value is a path pattern, not a service ID. Use the `serviceId` form above and verify both a
matching business client and a non-matching token client. Do not copy the class name as evidence
that a filter is narrowly scoped. Source: [annotation][client-filter], [resolver][client-resolver].

## HTTP clients and logging

### Return types and errors

In core 4.10.26, the declarative client's blocking and CompletionStage handlers translate an
`HttpClientResponseException` with 404 as follows:

| Value type | Result |
|---|---|
| `Optional<T>` | empty |
| `HttpResponse<T>` | original response |
| Other reference type | `null` |

Other error statuses are not covered by that special case. The reactive Publisher path does not
perform that translation; errors remain error signals. Returning `Mono<HttpResponse<T>>` alone
does not suppress HTTP exceptions. Turning off `exception-on-error-status` changes the contract
again. Body decoding and transport failures can still fail independently.
Sources: [client advice][client-advice], [tagged error guide][client-errors],
[client configuration][client-config]. Test the exact return type and configuration.

The client advice also distinguishes client versus server-style interface definitions. For the
default client definition, `@Produces` supplies request Content-Type when needed and `@Consumes`
supplies Accept; server-style definitions reverse the mapping. Existing explicit request headers
also matter. See `bindRequest` in [client advice][client-advice]. Do not generalise annotation
names across client and controller use.

The Netty registry caches clients and resolves a load balancer during client construction.
Its refresh listener refreshes connection managers. This is evidence against assuming a changed
property retargets a live client, not proof that every client URL is frozen at application startup.
Source: [client registry][client-registry]. Compare separate named clients, configured service
URLs and discovery/load balancing before inventing runtime endpoint mutation.

### Native logging before custom hooks

| Candidate | Gives | Does not give |
|---|---|---|
| Per-client `logger-name` plus DEBUG | scoped application-level request diagnostics | complete business outcome, automatic redaction of URI/query values |
| Same logger at TRACE | application-level header/body diagnostics | safe body masking, payload allow-list, final retry summary |
| Per-client `log-level` | Netty pipeline wire logging | application-level header masking or a separate wire logger per client |
| Management `/loggers` | runtime logger-level changes where exposed and configured | an HTTP transport, authorization policy or safe payload logging |
| Server access logging | request/status/timing diagnostics at supported server | message-trigger coverage or business identifiers |
| Custom filter | selected headers/fields, explicit policy | automatic once-per-logical-call behaviour |
| AOP or ordinary reporter | business outcome or logical-call lifecycle | automatic correctness for deferred completion and cancellation |

Application logging and wire logging are different. `DefaultHttpClient` selects its application
logger from `logger-name`; its TRACE path renders bodies. It calls `HttpHeadersUtil.trace` for
headers. That helper masks names matching
`.*(password|cred|cert|key|secret|token|auth|signat).*`, case-insensitively.
**This is header-name masking, not body masking.** Cookie names do not match that expression.
URI/query values also need separate review.
Sources: [client implementation][netty-client], [header masking][header-masking],
[per-client logger test][client-logger-test], [body logging test][client-trace-test].

Netty wire logging installs `LoggingHandler(DefaultHttpClient.class, ...)`, independently of
`logger-name`. It provides no Micronaut header/body redaction at that hook.
Do not enable it on credential-bearing traffic. Scoping `log-level` to one client limits which
connections get a handler, but changing the shared logger level is not per-client isolation.
Source: [connection manager][connection-manager].

Illustrative local diagnostics for non-sensitive fixture traffic:

```yaml
micronaut:
  http:
    services:
      partner:
        url: http://localhost:8089
        logger-name: diagnostics.partner
logger:
  levels:
    diagnostics.partner: DEBUG
```

This requires `@Client("partner")` and an active logging backend. Raising this to TRACE can expose
payloads; the YAML does not sanitise them. Do not copy a global logger setting to all clients.
Server access logs have their own [Netty configuration][access-logging] and transport limits.

When the requirement is one named client's diagnostics, avoid this broader substitute:

```yaml
logger:
  levels:
    io.micronaut.http.client.netty.DefaultHttpClient: TRACE
```

It raises the shared default logger, not just `partner`. The named configuration above narrows
application logging, but still needs payload/URI review if raised to TRACE. That is the trade-off:
native scoping removes custom logging code; it does not supply the masking or business-outcome
policy a custom hook might need. Verify another client stays quiet and secrets remain absent.
Sources: [implementation][netty-client], [logger-scoping test][client-logger-test].

## AOP, resilience, scheduling and caching

Default Micronaut `@Around` uses a generated subclass. Overridable intercepted methods can be
intercepted on self-invocation. Do not import Spring's general self-invocation warning unchanged.
`proxyTarget=true` uses a different target arrangement; verify that mode and factory/scoped proxies
for the task. Private/final/static methods are not ordinary overridable interception points.
Sources: [`@Around` contract][around], [compiler checks][aop-compiler].

The standard phase constants are `VALIDATE -120`, `CACHE -100`, `TRACE -80`, `RETRY -60`,
`ASYNC -40`, `TRANSACTION -20`. Lower order enters first and wraps higher order. Thus TRANSACTION
is not outside CACHE/RETRY merely because it appears last in the enum. Inspect each interceptor's
actual order and return-type handling; a phase name alone is not proof of the installed behaviour.
Sources: [phase constants][intercept-phase], [retry interceptor][retry-interceptor].

For declarative calls retried by that interceptor, each repeated exchange runs the client filter
chain again. An interceptor before retry can surround the logical call. But a try/finally around
returning a Publisher only surrounds Publisher creation unless the interceptor also handles
subscription/completion. Prove terminal outcome and cancellation, not just method entry count.

| Capability | Native candidate | Decision checks |
|---|---|---|
| Retry transient failures | `@Retryable`, `RetryPredicate`, configured attempts/delay | returned 404/null may never enter retry; timeouts and duplicate side effects matter |
| Stop repeated failing calls | `@CircuitBreaker` | circuit state/reset behaviour is not a queue or guaranteed recovery |
| Observe retry events | retry events/listeners | distinguish retry notification, attempt start and final failure |
| Fallback | `@Recoverable` / `@Fallback` | never convert a real failure into a success-shaped default without a domain decision |
| Periodic work | `@Scheduled`, scheduler configuration | application-instance scheduling is not automatically cluster-singleton or Azure-host scheduling |
| Offload work | `@Async`, executor configuration | fire-and-forget errors and caller completion are separate |
| Cache work | cache annotations/providers | key, TTL, invalidation, concurrency, consistency, null/error and reactive-result behaviour |

Sources: [retry annotations][retry-annotations], [scheduling annotation][scheduled],
[async annotation][async]. Cache is a separately versioned integration; see ecosystem discovery.
For Functions, establish whether the host or Micronaut owns the schedule/retry. Do not stack them
without calculating the total attempts and recovery behaviour.

## Threading, context and correlation

### Executors and boundaries

Under the default core 4.10.26 factory, `io` is a cached thread-pool configuration; `virtual` is a
separate virtual-thread executor when supported; `blocking` prefers `virtual`, else `io`.
User configuration can replace these defaults. Virtual threads do not make blocking operations
appropriate on an event loop, or make thread-local state propagate.
Sources: [executor factory][executor-factory], [executor names][task-executors].

Map host entry, each batch item, parse point, retry, reactive subscription, `publishOn`/`subscribeOn`,
CompletionStage callback, executor submission, outbound transport and final log. `@ExecuteOn`
acts at supported framework execution points, not every arbitrary method call.
Source: [`@ExecuteOn` contract][execute-on]. An unmanaged
executor, a common pool and a host-created worker are not automatically covered by Micronaut.

### Native candidates and trade-offs

| Candidate | Fits | Does not provide |
|---|---|---|
| Explicit arguments/results | a few known consumers, domain data | ambient enrichment of untouched libraries |
| SLF4J 2 `addKeyValue` | one event's business fields | automatic field availability at other call sites or exporter capture |
| Scoped MDC | thread-confined log enrichment | arbitrary async propagation or network headers |
| `MdcPropagationContext` | restore an MDC snapshot across covered thread boundaries | updates made after the snapshot or distributed propagation |
| `PropagatedContext` elements | in-process state carried through supported instrumentation | automatic arbitrary-executor interception |
| Reactor context/bridge | subscription-scoped state | universal ThreadLocal visibility without the integration |
| OTel Context and span attributes | tracing parentage and span enrichment | automatic copying of attributes to business logs |
| OTel baggage | context data that may need downstream propagation | default business-field privacy policy, automatic log enrichment |
| OTel `Context.wrap` / `taskWrapping` | explicit OTel propagation at an executor boundary | non-OTel elements such as MDC unless separately bridged |

`PropagatedContext` is immutable. `plus` returns a new context that must be propagated. `wrap`
captures the receiver; `wrapCurrent` captures the current Micronaut context. Scope closure restores
the previous context. Public APIs are still marked `@Experimental` in this baseline.
Sources: [propagated context][propagated-context], [thread-context element][thread-element].

`MdcPropagationContext` is in the `context-propagation` module, not a guarantee from `micronaut-core`
alone. Its no-arg constructor snapshots the current MDC map; enter/exit installs/restores maps.
It does not observe future MDC changes. The executor instrumenter wraps appropriate
`ExecutorService` beans and checks their declared bean type; do not generalise that to every
custom executor instance. Sources: [MDC element][mdc-context], [executor instrumentation][executor-instrumenter].

Illustrative public API use for an explicit boundary, not a complete correlation design:

```java
Map<String, String> fields = new HashMap<>();
Map<String, String> current = MDC.getCopyOfContextMap();
if (current != null) {
    fields.putAll(current);
}
fields.put("orderNo", orderNo);
PropagatedContext context = PropagatedContext.getOrEmpty()
    .plus(new MdcPropagationContext(Map.copyOf(fields)));
executor.execute(context.wrap(() -> processRecord()));
```

The submission explicitly carries the snapshot and restores the worker's prior map even if work
throws. It does not enrich caller-side final logs or work forked later without coverage. If an
MDC element already exists, decide whether to replace it rather than accumulate competing
snapshots. Keep scope ownership at the record boundary and restore prior values, not indiscriminate
`MDC.clear()`. Framework documentation explicitly requires modified context to be repropagated:
[context propagation guide][context-guide].

### Reactor and OTel are related, not interchangeable

`ReactorPropagation` bridges Micronaut elements into Reactor context. The tracing integration's
public, experimental `OpenTelemetryReactorPropagation.currentContext` finds the OTel element there
and falls back to the current OTel context. Its element type,
`OpenTelemetryPropagationContext`, is `@Internal`.
Sources: [Reactor bridge][reactor-propagation], [OTel Reactor lookup][otel-reactor],
[internal OTel element][otel-element].

Opening a new OTel scope does not automatically replace an already-captured Micronaut element.
Compare existing instrumentation, public Micronaut wrapping, [OTel task helpers][otel-context],
and only then a small public context element if a real gap remains. Direct reliance on the
internal element needs an explicit upgrade-risk decision. Do not rank these without knowing
which context owns the actual boundary.

Baggage crosses a network boundary only when the configured propagators and carrier
instrumentation inject/extract it. Calling `Baggage.current()` alone sends nothing.
Sources: [Baggage API contract][baggage-spec], [tracing integration guide][tracing-guide].
If enabled, check allowed destinations, trust of incoming baggage, size and sanitisation.
Business keys must not automatically leave the service or become metric tags.

### Logging bridges and exporters

SLF4J 2 fluent key-values are API features; Logstash `StructuredArguments` is a different optional
library. API support does not prove console rendering or exported structured fields.
Source: [SLF4J manual][slf4j].

OTel's MDC bridge reads OTel Context at log time and adds valid trace/span IDs plus optional
`baggage.<key>` fields to the event's MDC copy. In this release it uses reflection and skips some
events, including an event already carrying the trace-ID MDC key. It is not a general MDC store or
a thread-propagation mechanism. Source: [OTel MDC appender][otel-mdc].

The separate OTel log appender maps event fields into log-record attributes. MDC capture can be an
explicit list or `*`; fluent key-value capture has a separate flag. An omitted allow-list entry
can make a correct local field disappear in exported logs. Read the appender chain, install
path, capture settings and asynchronous position. Source: [log-event mapper][otel-log-mapper].

Prove these separately: context reaches the code; the event contains the field; the exporter
keeps it; the backend query reads the expected field. A span attribute is not automatically a log
attribute, and trace correlation is not a guarantee that every log remains searchable by a
business key after span retention expires.

## Instrumentation and operations

The versioned [tracing guide][tracing-guide] covers tracing annotations and integration choices.
Check the installed OTel module rather than copying older OpenTracing sections of the same guide.
Compare automatic HTTP/broker instrumentation, `@NewSpan`/`@ContinueSpan`, and the public OTel
API before custom instrumentation. Avoid duplicate spans from a Java agent plus library/manual
instrumentation. For async work, measure terminal completion, not Publisher construction.

The [Micrometer 5.13.2 guide][micrometer] documents registry configuration, `MeterRegistryConfigurer`,
`MeterFilter`, JVM/web binders and metrics endpoints. These can replace a custom metrics registry
or HTTP counting filter. Existing infrastructure measurements do not supply domain outcomes.
Check binder exclusions, URI cardinality, histogram/percentile settings, registry/export interval
and the backend contract before adding or renaming meters.

Management defaults differ: Health declares `defaultSensitive=false`; Loggers inherits sensitive;
Stop is disabled by default. Sensitivity is not the whole authorization policy. Exposure also
depends on the module, enabled routes, HTTP adapter, authentication and network configuration.
Sources: [health endpoint][health], [loggers endpoint][loggers], [endpoint defaults][endpoint],
[stop endpoint][stop].

Azure Functions does not automatically expose Micronaut management URLs. The
[Azure 5.12.0 guide][azure] documents an HTTP-trigger routing integration; a Kafka/timer trigger
does not by itself use that route chain. Check the whole app for a separate HTTP entrypoint before
claiming a route is absent. Verify health/readiness meaning against actual dependencies and
shutdown/drain behaviour, not just a green response.

## Serialization, validation and HTTP contracts

[Serialization 2.16.2][serialization] uses build-time introspections and supports Jackson
annotations over Jackson Core without requiring Jackson Databind. Shared annotation names do not
mean both mapper implementations have identical capabilities.

Survey `@Serdeable`, `@SerdeImport`, custom `Serializer`/`Deserializer` beans, annotation
processing and the actual mapper before inventing DTO wrappers or changing libraries. A Databind
module does not automatically extend Micronaut Serialization. Verify nullable/optional fields,
unknown fields, numeric precision, dates, polymorphism, collection support and XML/CSV paths
against the owning contract. Java collections at boundaries are a project decision, not
a theorem that custom Vavr serializers can never exist.

[Validation 4.12.0][validation] requires its processor/runtime integration. It documents method
constraints, reactive validation and custom constraints. It also states it is not fully Bean
Validation-spec compliant; Hibernate Validator is an alternative when that compliance is needed.
Do not assume a bare `new` instance invokes method validation advice. Check direct validator
calls, nested `@Valid`, groups, constructor validation and the caller's error contract.

For HTTP, compare built-in binding/conversion, `@Error`, `ExceptionHandler` and error-response
processing before a global catch. The [tagged HTTP server guide][http-server-guide] is the
navigation point. A framework exception-to-HTTP mapping does not define what a message trigger
must acknowledge or retry.

## Messaging and Azure Functions

| Entry or transport | Native support to inspect | Boundary not solved by an HTTP filter |
|---|---|---|
| Micronaut Kafka | `@KafkaClient`, `@KafkaListener`, headers, offsets, concurrency and error strategy | record acknowledgement, partition ordering and trace extraction |
| Azure `@KafkaTrigger` | Functions binding, batch shape and host retry configuration | not the Micronaut listener lifecycle merely because both use Kafka |
| JMS/IBM MQ | `@JMSProducer`, listener, serializer and broker-specific configuration | message properties, sessions/acknowledgement, send completion and retries |
| Azure Service Bus SDK | actual SDK client and diagnostic/context support | not the same hook as a Functions Service Bus trigger binding |
| Azure HTTP Function | Micronaut HTTP routing adapter where used | not all host triggers pass through server filters |
| Timers/Durable Functions | host lifecycle and replay/scheduling rules | a singleton bean or `@Scheduled` is not a host orchestration substitute |

Sources: [Kafka 5.10.0][kafka], [Azure 5.12.0][azure]. [JMS guide][jms] is **discovery only** until
the target's selected JMS version is established. The research snapshot distinguished raw Kafka
clients, Micronaut clients, SDK dependencies and host bindings; do not transfer one adapter's
capability to another.

For broker tracing, inspect consumer extraction and producer injection at the actual carrier.
Do not replace a business correlation/message ID with a trace ID without checking downstream
deduplication and recovery contracts. Verify sender completion and retry multiplicity. A trigger
that swallows an exception may tell the host it succeeded.

Host annotation settings are not arbitrary Micronaut property lookups. Consult the
[Functions binding-expression contract][functions-bindings] for `%SETTING%`, trigger data and
the binding's exceptions. For host-created classes, inspect the installed Micronaut Azure base
class/injection integration rather than assuming the DI container constructed the entrypoint.

## Ecosystem discovery beyond the current adapters

These are official **discovery-only** routes. They were not verified against current resolved
application versions. Inspect the target build and matching release before selecting any of them.
The local inventory found no direct Security/Data/SQL module declarations in the five adapters;
that is not a transitive dependency report.

| Family | Candidate worth surveying | Decision and failure questions | Official route |
|---|---|---|---|
| Security/OAuth | authentication providers, JWT validation, rules, client credentials/token propagation | inbound auth versus outbound token acquisition; expiry/concurrency; restrict propagation destinations | [Security guide][security] |
| Data/transactions | generated repositories, JDBC, R2DBC, JPA, programmatic/declarative transactions | blocking versus reactive access; transaction boundary versus retry; connection pools and migrations | [Data guide][data] |
| Cache | `@Cacheable`, `@CachePut`, `@CacheInvalidate`, provider APIs | local versus distributed; keys, TTL, stampedes, invalidation and error caching | [Cache guide][cache] |
| Test context | `@MicronautTest`, `@MockBean`, properties/replacements | actual container versus a mock; context restart; transaction defaults and host coverage | [Test guide][test] |
| Test resources | build-integrated service provisioning | existing Testcontainers harness may already solve it; do not introduce a second one casually | [Test Resources guide][test-resources] |
| AOT/native | build-time optimizations versus GraalVM native-image | deployment-specific configuration, reflection/resources and supported runtime | [AOT guide][aot] |
| Other integrations | discovery/config clients, SQL migration tools, email, object storage, Redis, messaging, OpenAPI | capability may live in an installed integration, not core | [project catalogue][catalogue] |

AOT can target JVM or native output; it is not synonymous with native-image compilation.
Precomputed configuration can restrict runtime flexibility. Treat it as a deployment decision,
not a default response to slow local tests. Follow the target plugin's resolved version docs.

## Worked investigation and verification

Capability: find all processing and final outcome logs for one business record once its reference is known.

1. Determine one-record versus batch invocation. Mark where the reference first exists and every
   retry/thread/host boundary. Do not select storage yet.
2. Inspect existing logging, tracing, propagation and exporter config. Resolve the candidate
   modules, including transitive integrations. A proposed PR is not the deployed baseline.
3. Compare explicit/per-event fields, scoped MDC, native MDC propagation, existing tracing and
   baggage against that lifetime and permitted destinations. Record source and rejection reason
   for each. "Thread-local" is a constraint to investigate, not proof baggage is the answer.
4. Select the smallest candidate that covers the real boundary. Keep shared clients independent
   of the feature and keep domain validation in its owning layer.
5. Prove the following before claiming end-to-end correlation.

| Case | Required evidence |
|---|---|
| Valid record | reference on the required processing and final outcome events |
| Malformed record | unknown reference stays explicit; no invented business identifier |
| Known reference, validation failure | failure retains the reference without running the outbound call |
| Rejection and transient retry | correct business outcome and deliberate per-attempt versus final event count |
| Thread/subscription hop | value visible after the actual configured hop, not a simulated holder lookup |
| Concurrent records and reused worker | no cross-record value leak; prior context restored |
| Nested scope and exception | outer value restored, not just removed |
| Standalone mapper/helper caller | no ambient state left behind when used without an invocation |
| Exported logs and optional headers | exact backend field and carrier verified separately, no forbidden field exposure |

Use existing unit/integration styles. `@MicronautTest` with an embedded server does not prove Azure
host propagation. Do not run acceptance tests without explicit approval.

## Learning and maintenance

A past correlation task chose where to widen MDC before surveying native propagation.
The correction is capability-first discovery, not a permanent instruction to use OTel baggage.

For each future task, record target revision, selected component versions, relevant source links,
alternatives and boundary proof in its evidence/plan. Update this reference only for a reusable
decision or corrected claim; keep changing repository topology and version values in dated local
evidence. Sources are navigational evidence, not a promise that all combinations were tested.

Open: current resolved classpaths, the internal shared telemetry library's exact wiring, full
host-context propagation and deployed telemetry export remain unverified here. This research ran
no application build, runtime experiment or acceptance test.

## Primary sources

[tracing-catalog]: https://github.com/micronaut-projects/micronaut-tracing/blob/v7.2.0/gradle/libs.versions.toml
[configuration]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/config.adoc
[di-annotations]: https://github.com/micronaut-projects/micronaut-core/tree/v4.10.26/inject/src/main/java/io/micronaut/context/annotation
[requires-conditions]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/inject/src/main/java/io/micronaut/context/condition/Condition.java
[config-binding]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/config/configurationProperties.adoc
[each-property]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/config/eachProperty.adoc
[each-bean]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/config/eachBean.adoc
[refresh-scope]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context/src/main/java/io/micronaut/runtime/context/scope/Refreshable.java
[bean-events]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/ioc/events.adoc
[application-events]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/ioc/contextEvents.adoc
[introspection]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/core/src/main/java/io/micronaut/core/annotation/Introspected.java
[filter-methods]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/httpServer/filters/filtermethods.adoc
[request-filter]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http/src/main/java/io/micronaut/http/annotation/RequestFilter.java
[response-filter]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http/src/main/java/io/micronaut/http/annotation/ResponseFilter.java
[byte-body]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/httpServer/byteBody.adoc
[client-filter]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http/src/main/java/io/micronaut/http/annotation/ClientFilter.java
[client-resolver]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client-core/src/main/java/io/micronaut/http/client/filter/DefaultHttpClientFilterResolver.java
[filter-matcher]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http/src/main/java/io/micronaut/http/annotation/FilterMatcher.java
[filter-order]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/httpServer/filters/filtermethods/order.adoc
[filter-errors]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/httpServer/filters/filtermethods/errorStates.adoc
[client-advice]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client-core/src/main/java/io/micronaut/http/client/interceptor/HttpClientIntroductionAdvice.java
[client-errors]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/httpClient/clientAnnotation/clientError.adoc
[client-config]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client-core/src/main/java/io/micronaut/http/client/HttpClientConfiguration.java
[client-registry]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client/src/main/java/io/micronaut/http/client/netty/DefaultNettyHttpClientRegistry.java
[netty-client]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client/src/main/java/io/micronaut/http/client/netty/DefaultHttpClient.java
[header-masking]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http/src/main/java/io/micronaut/http/util/HttpHeadersUtil.java
[client-logger-test]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client/src/test/groovy/io/micronaut/http/client/ClientSpecificLoggerSpec.groovy
[client-trace-test]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client/src/test/groovy/io/micronaut/http/client/HttpClientTraceLoggingSpec.groovy
[connection-manager]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/http-client/src/main/java/io/micronaut/http/client/netty/ConnectionManager.java
[access-logging]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/httpServer/serverConfiguration/accessLogger.adoc
[around]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/aop/src/main/java/io/micronaut/aop/Around.java
[aop-compiler]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/core-processor/src/main/java/io/micronaut/inject/processing/DeclaredBeanElementCreator.java
[intercept-phase]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/aop/src/main/java/io/micronaut/aop/InterceptPhase.java
[retry-interceptor]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/retry/src/main/java/io/micronaut/retry/intercept/DefaultRetryInterceptor.java
[retry-annotations]: https://github.com/micronaut-projects/micronaut-core/tree/v4.10.26/retry/src/main/java/io/micronaut/retry/annotation
[scheduled]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context/src/main/java/io/micronaut/scheduling/annotation/Scheduled.java
[async]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context/src/main/java/io/micronaut/scheduling/annotation/Async.java
[executor-factory]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context/src/main/java/io/micronaut/scheduling/executor/IOExecutorServiceConfig.java
[task-executors]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context/src/main/java/io/micronaut/scheduling/TaskExecutors.java
[execute-on]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context/src/main/java/io/micronaut/scheduling/annotation/ExecuteOn.java
[propagated-context]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/core/src/main/java/io/micronaut/core/propagation/PropagatedContext.java
[thread-element]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/core/src/main/java/io/micronaut/core/propagation/ThreadPropagatedContextElement.java
[mdc-context]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context-propagation/src/main/java/io/micronaut/context/propagation/slf4j/MdcPropagationContext.java
[executor-instrumenter]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/context-propagation/src/main/java/io/micronaut/context/propagation/instrument/execution/ExecutorServiceInstrumenter.java
[context-guide]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/contextPropagation.adoc
[reactor-propagation]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/core-reactive/src/main/java/io/micronaut/core/async/propagation/ReactorPropagation.java
[otel-reactor]: https://github.com/micronaut-projects/micronaut-tracing/blob/v7.2.0/tracing-opentelemetry/src/main/java/io/micronaut/tracing/opentelemetry/utils/OpenTelemetryReactorPropagation.java
[otel-element]: https://github.com/micronaut-projects/micronaut-tracing/blob/v7.2.0/tracing-opentelemetry/src/main/java/io/micronaut/tracing/opentelemetry/OpenTelemetryPropagationContext.java
[otel-context]: https://github.com/open-telemetry/opentelemetry-java/blob/v1.54.1/context/src/main/java/io/opentelemetry/context/Context.java
[baggage-spec]: https://opentelemetry.io/docs/specs/otel/baggage/api/
[tracing-guide]: https://micronaut-projects.github.io/micronaut-tracing/7.2.0/guide/
[slf4j]: https://www.slf4j.org/manual.html#fluent
[otel-mdc]: https://github.com/open-telemetry/opentelemetry-java-instrumentation/blob/v2.20.1/instrumentation/logback/logback-mdc-1.0/library/src/main/java/io/opentelemetry/instrumentation/logback/mdc/v1_0/OpenTelemetryAppender.java
[otel-log-mapper]: https://github.com/open-telemetry/opentelemetry-java-instrumentation/blob/v2.20.1/instrumentation/logback/logback-appender-1.0/library/src/main/java/io/opentelemetry/instrumentation/logback/appender/v1_0/internal/LoggingEventMapper.java
[micrometer]: https://micronaut-projects.github.io/micronaut-micrometer/5.13.2/guide/
[health]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/management/src/main/java/io/micronaut/management/endpoint/health/HealthEndpoint.java
[loggers]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/management/src/main/java/io/micronaut/management/endpoint/loggers/LoggersEndpoint.java
[endpoint]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/management/src/main/java/io/micronaut/management/endpoint/annotation/Endpoint.java
[stop]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/management/src/main/java/io/micronaut/management/endpoint/stop/ServerStopEndpoint.java
[serialization]: https://micronaut-projects.github.io/micronaut-serialization/2.16.2/guide/
[validation]: https://micronaut-projects.github.io/micronaut-validation/4.12.0/guide/
[http-server-guide]: https://github.com/micronaut-projects/micronaut-core/blob/v4.10.26/src/main/docs/guide/httpServer.adoc
[kafka]: https://micronaut-projects.github.io/micronaut-kafka/5.10.0/guide/
[azure]: https://micronaut-projects.github.io/micronaut-azure/5.12.0/guide/
[jms]: https://micronaut-projects.github.io/micronaut-jms/latest/guide/
[functions-bindings]: https://learn.microsoft.com/en-us/azure/azure-functions/functions-bindings-expressions-patterns
[security]: https://micronaut-projects.github.io/micronaut-security/latest/guide/
[data]: https://micronaut-projects.github.io/micronaut-data/latest/guide/
[cache]: https://micronaut-projects.github.io/micronaut-cache/latest/guide/
[test]: https://micronaut-projects.github.io/micronaut-test/latest/guide/
[test-resources]: https://micronaut-projects.github.io/micronaut-test-resources/latest/guide/
[aot]: https://micronaut-projects.github.io/micronaut-aot/latest/guide/
[catalogue]: https://github.com/micronaut-projects
