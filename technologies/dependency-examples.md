---
topic: Dependency decision rules - async, results, mapping, logging and Azure boundaries
reviewed: 2026-10-27
---

# Dependency decision rules

Small, verified contrasts for libraries outside the Micronaut capability reference. Each pair cites
primary source at a specific tag. Snippets omit imports and application-specific types/helpers;
they are not compiled or integration-proven code. HTTP status handling, OTel
`Context.wrap`/`taskWrapping`, MDC propagation across executors, and AOP self-call interception are
already covered in `technologies/micronaut-reference.md`; this file does not repeat them.

Versions cited below are source baselines, not confirmed resolved versions for any application.
Reactor Core is checked at **3.8.7**, Jackson databind/core at **2.21.2**, Jackson XML at **2.21.5**,
SLF4J API at **2.0.17**, Logback at **1.5.37**. Vavr examples cite **1.0.1**, declared in the
researched application snapshots, with the same Option/Try/Either behaviour checked at
[0.10.4][vavr-old-option]. A declaration still does not establish the selected runtime version.
Messaging/storage examples name their own source baselines below.

## Reactor

### Mono.just captures eagerly; retry only re-executes deferred work

**When:** a publisher sits upstream of `.retryWhen(...)` and the value or side effect must happen
again on each retry attempt, not just once at assembly time.

`Mono.just(data)` documents the value as "captured at instantiation time". It is computed once, when
the chain is built, regardless of how many times the `Mono` is subscribed to. `Mono.fromCallable`/
`Mono.defer` instead run the supplier per subscription. `retryWhen`'s companion resubscribes to the
exact same upstream (`source.subscribe(this)` in `FluxRetryWhen`). A call evaluated before
`Mono.just` cannot run again on retry; if it throws, assembly fails before retry can observe it.

```java
// Avoid: a thrown exception escapes before the retry operator exists
Mono<Response> call = Mono.just(callSideEffect())
        .retryWhen(Retry.backoff(3, Duration.ofMillis(200)));

// Prefer: supplier/factory runs again for each resubscription triggered by retry
Mono<Response> call = Mono.fromCallable(() -> callSideEffect())
        .retryWhen(Retry.backoff(3, Duration.ofMillis(200)));
```

Only retry when repeating the operation is safe. A timeout can follow a committed remote write;
deferred execution fixes retry mechanics, not idempotency. `fromCallable` returning null completes
empty, so classify null explicitly if the contract requires a failure instead.

Do not add `.subscribeOn(Schedulers.boundedElastic())` out of habit on every chain. `subscribeOn`'s
own doc says placing it anywhere "will also impact the execution context ... from the beginning of
the chain" up to the next `publishOn`. It schedules subscription and adds scheduling overhead;
it does not make an already non-blocking client more non-blocking. Use a suitable scheduler when
adapting blocking work, or when another explicit execution requirement calls for it.

What the boundary test should check: that the wrapped call is actually re-invoked on a forced retry
(e.g. a mock that counts invocations), not just that the final value is correct.

Source: [`Mono.just`][mono-just], [`Mono.fromCallable`][mono-fromcallable],
[`FluxRetryWhen` resubscribe][flux-retrywhen], [`Mono.subscribeOn`][mono-subscribeon].

### An ignored `.subscribe()` detaches completion from the caller

**When:** a reactive call sits inside code that is not itself reactive, or a result is produced but
nobody appears to consume it.

Many SDK publishers are cold; subscription starts their work. Reactor also supports hot publishers,
and eager calls can run before a publisher exists. No-argument `Mono.subscribe()` installs no result
or error consumer. `LambdaMonoSubscriber` routes errors through `Operators.onErrorDropped` as
`errorCallbackNotImplemented`; hooks/default logging decide their handling. That is not failure
propagation to the enclosing caller. Work may still be in-flight when the surrounding method returns.

```java
// Avoid: caller does not own completion or receive failure
service.updateRecord(id).subscribe();
return "accepted";

// Prefer: return/compose the publisher so the real synchronous or reactive boundary controls it
return service.updateRecord(id).thenReturn("accepted");
```

If the call site genuinely must stay synchronous (a blocking host method), block explicitly at that
one boundary and handle the exception. Do not call `.subscribe()` and move on. What the boundary
test should check: an error from the publisher is observable to the caller (propagated, logged with
intent, or both) rather than silently disappearing.

Source: [`Mono#subscribe()`][mono-subscribe-noarg], [`LambdaMonoSubscriber`][lambda-error].

### `onErrorReturn` with no predicate swallows every error alike

**When:** a Reactor chain needs a fallback value, but only for a specific, identifiable failure.

The no-predicate `onErrorReturn(fallbackValue)` overload matches any `Throwable` from upstream. A
second overload accepts a `Predicate<? super Throwable>` to scope the fallback. Using the blanket form
means an unrelated bug, such as a `NullPointerException` from a mapping error,
gets the same silent default as the one failure you meant to handle.

```java
// Avoid: any error, of any cause, becomes the same default
return upstream.onErrorReturn(FALLBACK);

// Prefer: scope to the one error you intend to treat as a fallback case
return upstream.onErrorReturn(ex -> ex instanceof TimeoutException, FALLBACK);
```

For anything that must be distinguishable downstream (metrics, typed failure reporting), prefer
`onErrorResume` returning a typed failure result or propagating, over a single swallow-all default.
Match the owning repo's existing explicit-failure-reporting pattern rather than inventing a new one. What
the boundary test should check: an error type outside the intended scope still propagates (or is
reported), it does not silently become the same fallback.

Source: [`Mono#onErrorReturn(T)`][mono-oer-plain], [`Mono#onErrorReturn(Predicate, T)`][mono-oer-pred].

## JDK async (`CompletionStage`/`CompletableFuture`)

### Non-async callbacks can run on the completing thread, not the caller's thread

**When:** a `.thenApply`/`.thenAccept`/`.whenComplete` callback (no `Async` suffix) does anything that
assumes a particular thread: logging context, a non-thread-safe field, a blocking call that would be
fine on a request thread but not on an I/O thread.

`CompletableFuture`'s policy is explicit: actions for non-async
methods "may be performed by the thread that completes the current CompletableFuture, or by any other
caller of a completion method." If the future is already complete when you attach the callback, it
can run on your thread; if it completes later from another thread (an I/O callback thread, for example),
the callback may run there instead. Other `CompletionStage` implementations define their own
execution policy; do not extend this concrete implementation's behaviour to all futures.

```java
// Avoid: assumes callback runs on the submitting thread; may run on an I/O/event thread instead
future.thenAccept(r -> MDC.put("outcome", r.status()));

// Prefer: carry the identifier explicitly and return the dependent stage
String operationId = request.operationId();
return future.thenAccept(r -> logger.info("Operation {} outcome {}", operationId, r.status()));
```

A known executor via `thenAcceptAsync` controls scheduling, not automatic context propagation.
Use the installed context integration if many downstream logs need inherited context; this
per-event alternative costs repeated fields but avoids thread-local ownership for one event.

A callback that throws is not silently dropped: the exception becomes the dependent stage's own
completion exception (visible via `.exceptionally`/`.handle` further down the chain), so an unguarded
callback failure is recoverable, but only if something downstream actually inspects it. What the
boundary test should check: a callback exception is observed (via `.handle`/`.exceptionally` or a test
future assertion), and nothing assumes a specific thread identity inside the callback.

Source: [`CompletionStage` javadoc][completionstage], [`CompletableFuture` javadoc][completablefuture].

## Vavr

### `Option.map` keeps a null result as `Some(null)`

**When:** a mapper passed to `Option.map` can itself produce `null`, such as a nullable field read.

`Option.map`'s implementation is `isEmpty() ? none() : some(mapper.apply(get()))`. It wraps whatever
the mapper returns in `Some`, including `null`. `Option.of(value)` is the one that collapses `null` to
`None`. `Option.flatMap` passes through the mapper's own `Option` unchanged, so the mapper must itself
return `Option.of(...)`, not a bare nullable value.

```java
// Avoid: null remains inside Some, so a later dereference can throw
Option<Ref> ref = Option.of(id).map(this::nullableLookup);

// Prefer: mapper returns an Option explicitly; a null lookup collapses to None
Option<Ref> ref = Option.of(id).flatMap(v -> Option.of(nullableLookup(v)));
```

`flatMap` requires an Option-returning mapper. Returning a bare `Ref` does not type-check; returning
a null `Option` can leave the entire result null. `Some(null).get()` itself returns null, so the
failure is usually a later dereference, not Option construction.

Boundary check: a nullable lookup produces `None`, while a found value remains `Some(value)`.

Source: [`Option.map`][option-map], [`Option.flatMap`][option-flatmap], [`Option.of`][option-of],
[`Some.get`][option-get]. Older baseline: [0.10.4 Option][vavr-old-option].

### `Try.of` on a nullable result is `Success(null)`, not a failure

**When:** wrapping a call that can either throw or return `null` for "not found"/"no data", such as a client
response, an optional downstream lookup.

`Try.of` only distinguishes success from failure by whether the supplier threw: `new
Success<>(supplier.apply())` on normal return, `new Failure<>(t)` only on a caught `Throwable`. A
`null` return value is still a `Success`. Wrapping the call in `Try` does not itself classify a null
result as a failure, and this is not a "catches reactive errors" boundary either: `Try.of` only ever
sees exceptions thrown synchronously inside the supplier, never a signal from an already-subscribed
reactive pipeline.

```java
// Avoid: assumes Try.of alone turns a null body into a Failure
Try<Response> result = Try.of(() -> client.call(request));
// result is Success(null) when the client legitimately returns null

// Prefer: classify explicitly, with a failure type the repo already uses for this case
Try<Response> result = Try.of(() -> client.call(request))
        .flatMap(r -> r == null
                ? Try.failure(new ClientNoDataException(request))
                : Try.success(r));
```

Do not invent a new ad hoc exception type here if the repo already has a standard "no data" failure
shape for this boundary. Check existing failure records first. What the boundary test should check:
a client call that returns `null` is classified as the specific failure the repo expects, not left as
an unexamined `Success(null)`.

Source: [`Try.of`][try-of], [0.10.4 Try][vavr-old-try].

### `Either.map` nests; `Either.flatMap` flattens

**When:** chaining a call whose own result type is already `Either<F, R>` inside another `Either`'s
transformation.

`Either.map`'s implementation is `isRight() ? Either.right(mapper.apply(get())) : this`. If the
mapper itself returns an `Either`, you get `Either<L, Either<L2, R2>>`, not a flattened result.
`Either.flatMap` instead returns the mapper's `Either` directly (`(Either<L, U>)
mapper.apply(get())`).

```java
// Avoid: nested Either<Failure, Either<Failure, Parsed>> needs two unwraps
Either<Failure, Either<Failure, Parsed>> result = validated.map(this::parseFurther);

// Prefer: flatMap flattens a step that itself returns Either
Either<Failure, Parsed> result = validated.flatMap(this::parseFurther);
```

What the boundary test should check: a failure from the second step surfaces as the same `Left` type
as a failure from the first step, not wrapped one level deeper.

Source: [`Either.map`][either-map], [`Either.flatMap`][either-flatmap],
[0.10.4 Either][vavr-old-either].

## Jackson / XML serialization boundary

### Configure a shared `ObjectMapper` before first use

**When:** one call site needs different serialization options (date format, a feature flag, a custom
view) than the shared application `ObjectMapper`.

The class javadoc states instances are "fully thread-safe provided that ALL configuration of the
instance occurs before ANY read or write calls," and calling a configuring method like `setDateFormat`
after first use is "only thread-safe if done before calling any deserialization/serialization
methods." The same javadoc recommends `ObjectReader`/`ObjectWriter` instead: both are immutable,
thread-safe, and cheap enough to build per call.

```java
// Avoid: mutates the shared, already-in-use mapper for one call's needs
objectMapper.setDateFormat(isoFormat);
String json = objectMapper.writeValueAsString(dto);

// Prefer: derive an immutable, pre-configured reader/writer for this call's options
ObjectWriter writer = objectMapper.writer().with(isoFormat);
String json = writer.writeValueAsString(dto);
```

This only applies when `ObjectMapper`/`ObjectReader` natively support the exact option needed (date
format, a `DeserializationFeature`, an `InjectableValues`, a `FormatSchema`). Check the specific
`reader(...)`/`writer(...)` overload exists before assuming it covers a given option. What the
boundary test should check: concurrent calls with different per-call options do not interfere with
each other (a parallel test exercising both configurations is stronger evidence than a single-threaded
one).

Source: [`ObjectMapper` javadoc, thread-safety and reader/writer][objectmapper].

### An unwrapped repeated XML element needs `useWrapping = false`, not a default list mapping

**When:** mapping a Java `List`/array field to XML where the actual wire schema repeats a bare element
with no surrounding container, rather than wrapping the repeats in their own element.

`@JacksonXmlElementWrapper`'s javadoc: "If defined, a separate container (wrapper) element is used; if
not, entries are written without wrapping". But the module's own default is to wrap unless told
otherwise ("Lists and arrays are 'wrapped' by default ... can be set to 'false' to disable wrapping").
With that default configuration, a `List` field with no annotation expects a wrapper that an
unwrapped schema does not contain. Module configuration, mix-ins or another annotation
introspector can change that default; inspect the actual `XmlMapper`.

```java
// Avoid: implicit wrapping assumed when the contract has only repeated item elements
public List<String> items;

// Prefer: match the actual schema explicitly
@JacksonXmlElementWrapper(useWrapping = false)
@JacksonXmlProperty(localName = "item")
public List<String> items;
```

Do not copy an existing DTO's wrapper annotation from a different schema. Verify against the actual
target/source contract's XSD or a real sample payload, one field at a time. What the boundary test
should check: round-tripping (or reading) a real sample payload for this specific field produces the
exact element shape the contract defines, not just that the Java list has the right number of entries.

Source: [`JacksonXmlElementWrapper`][xml-wrapper], [module README, wrapping defaults][xml-readme],
[`JacksonXmlModule` configuration][xml-module].

## SLF4J / log context

### `MDC.putCloseable(...).close()` removes the key; it does not restore what was there before

**When:** setting an MDC key inside a nested scope (a retry attempt, a per-item loop iteration) where
the same key may already carry a value from an outer scope.

`MDC.putCloseable` javadoc shows the intended `try`-with-resources pattern, but `MDCCloseable.close()`
is implemented as `MDC.remove(this.key)`, with no captured prior value. If an
outer scope had already set the same key, the inner scope's `close()` deletes it rather than restoring
it, and logging after the inner scope exits is missing a field it had before the inner scope started.

```java
// Avoid: if "orderId" was already set by an outer scope, this deletes it on exit instead of restoring it
try (MDC.MDCCloseable c = MDC.putCloseable("orderId", innerId)) {
    process();
}

// Prefer: capture and restore the prior value explicitly when the key may already be set
String previous = MDC.get("orderId");
MDC.put("orderId", innerId);
try {
    process();
} finally {
    if (previous != null) MDC.put("orderId", previous); else MDC.remove("orderId");
}
```

A related gotcha at the same boundary: per-event fields added with the fluent
`atInfo().addKeyValue(...)` builder are only visible in output if the configured encoder/pattern
actually renders key-value pairs, such as Logback's `%kvp` conversion word or a structured encoder.
The `%msg` conversion alone does not render these pairs, so a key added this way can pass a test that
reads the builder but never reach the log file in a default pattern-layout configuration. Verify
against the actual configured encoder, not the builder call alone.

What the boundary test should check: after the inner scope exits, the outer scope's own MDC value for
the same key is restored (not merely absent), using a real nested-scope scenario rather than a single
flat `put`/`remove`.

Source: [`MDC.putCloseable`/`MDCCloseable`][mdc-closeable], [`LoggingEventBuilder.addKeyValue`][slf4j-kvp],
[Logback `KeyValuePairConverter`][logback-kvp].

## Kafka completion

**When:** a synchronous host handler must not report success until its publish has completed under
the configured acknowledgement policy. Source baseline: Kafka 4.2.0.

```java
// Avoid: only submits the record; later failure does not reach this caller
producer.send(record);
reportSuccess();

// Prefer at a blocking boundary: observe completion with a bounded wait
RecordMetadata metadata = producer.send(record).get(timeoutMillis, TimeUnit.MILLISECONDS);
reportSuccess(metadata);
```

Propagate/classify `ExecutionException` and timeout through the existing failure path. Preserve
interruption if caught. A wait timeout does not cancel a record already sent; retry may duplicate
it. This costs a waiting thread and throughput. In an asynchronous boundary compose a completion
stage or use the installed framework producer contract instead; a callback that only logs is not
equivalent to awaiting completion.

`acks=0` metadata does not prove broker acknowledgement. Completion does not prove consumption.
Boundary check: an asynchronous delivery failure prevents a success result, and a delayed send
cannot outlive a supposedly completed synchronous invocation unnoticed.

Source: [`KafkaProducer.send` contract][kafka-send].

## Blob create-only writes

**When:** the contract permits creating a blob but must not replace an existing blob at the same
name. Source baseline: azure-storage-blob 12.25.0.

```java
// Avoid: replacement is allowed, and a prior exists() check would race another writer
blobClient.upload(data, true);

// Prefer: the SDK supplies the absent-only condition
blobClient.upload(data, false);
```

This trades overwrite for an explicit failure when the blob already exists. Classify that
outcome; do not turn every storage exception into "already exists". For an update of a known
version, use `BlobRequestConditions.setIfMatch(etag)` instead. Keep overwrite when replacement is
actually required.

Boundary check: a second create-only write cannot change the first payload; unrelated failures
remain visible. Use the existing storage integration harness, not a mock of the boolean argument.

Source: [`BlobClient` overwrite and conditional upload][blob-upload].

## Durable replay logging

**When:** an orchestration progress log should appear only for new execution, not history replay.
Source baseline: Durable Task Java 1.6.2.

```java
// Avoid: repeats this diagnostic when the orchestrator replays history
logger.info("Starting activity {}", activityName);

// Prefer: suppress replay-only duplicates
if (!ctx.getIsReplaying()) {
    logger.info("Starting activity {}", activityName);
}
```

This intentionally removes replay diagnostics. It is not exactly-once logging across retries,
restarts or all failure modes. Never put orchestration decisions or activity scheduling inside
this guard merely to avoid duplicate side effects; use the framework's activity boundary.

Boundary check: replay reconstructs the same activity decisions without repeating this progress
log. Use the existing orchestration harness rather than testing only a mocked replay boolean.

Source: [`TaskOrchestrationContext.getIsReplaying`][durable-context].

[mono-just]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/Mono.java#L736-L750
[mono-fromcallable]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/Mono.java#L511-L525
[flux-retrywhen]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/FluxRetryWhen.java#L208-L222
[mono-subscribeon]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/Mono.java#L4588-L4605
[mono-subscribe-noarg]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/Mono.java#L4383-L4397
[lambda-error]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/LambdaMonoSubscriber.java#L147-L164
[mono-oer-plain]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/Mono.java#L3945-L3948
[mono-oer-pred]: https://github.com/reactor/reactor-core/blob/v3.8.7/reactor-core/src/main/java/reactor/core/publisher/Mono.java#L3981-L3985
[completionstage]: https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/concurrent/CompletionStage.html
[completablefuture]: https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/concurrent/CompletableFuture.html
[option-map]: https://github.com/vavr-io/vavr/blob/v1.0.1/vavr/src/main/java/io/vavr/control/Option.java#L399-L403
[option-flatmap]: https://github.com/vavr-io/vavr/blob/v1.0.1/vavr/src/main/java/io/vavr/control/Option.java#L385-L388
[option-of]: https://github.com/vavr-io/vavr/blob/v1.0.1/vavr/src/main/java/io/vavr/control/Option.java#L58-L65
[option-get]: https://github.com/vavr-io/vavr/blob/v1.0.1/vavr/src/main/java/io/vavr/control/Option.java
[vavr-old-option]: https://github.com/vavr-io/vavr/blob/v0.10.4/vavr/src/main/java/io/vavr/control/Option.java
[vavr-old-try]: https://github.com/vavr-io/vavr/blob/v0.10.4/vavr/src/main/java/io/vavr/control/Try.java#L72-L79
[vavr-old-either]: https://github.com/vavr-io/vavr/blob/v0.10.4/vavr/src/main/java/io/vavr/control/Either.java#L370-L406
[try-of]: https://github.com/vavr-io/vavr/blob/v1.0.1/vavr/src/main/java/io/vavr/control/Try.java#L78-L85
[either-map]: https://github.com/vavr-io/vavr/blob/v1.0.1/vavr/src/main/java/io/vavr/control/Either.java#L473-L480
[either-flatmap]: https://github.com/vavr-io/vavr/blob/v1.0.1/vavr/src/main/java/io/vavr/control/Either.java#L442-L449
[objectmapper]: https://github.com/FasterXML/jackson-databind/blob/jackson-databind-2.21.2/src/main/java/com/fasterxml/jackson/databind/ObjectMapper.java#L83-L95
[xml-wrapper]: https://github.com/FasterXML/jackson-dataformat-xml/blob/jackson-dataformat-xml-2.21.5/src/main/java/com/fasterxml/jackson/dataformat/xml/annotation/JacksonXmlElementWrapper.java
[xml-readme]: https://github.com/FasterXML/jackson-dataformat-xml/blob/jackson-dataformat-xml-2.21.5/README.md#L263-L268
[xml-module]: https://github.com/FasterXML/jackson-dataformat-xml/blob/jackson-dataformat-xml-2.21.5/src/main/java/com/fasterxml/jackson/dataformat/xml/JacksonXmlModule.java
[mdc-closeable]: https://github.com/qos-ch/slf4j/blob/v_2.0.17/slf4j-api/src/main/java/org/slf4j/MDC.java#L73-L83
[slf4j-kvp]: https://github.com/qos-ch/slf4j/blob/v_2.0.17/slf4j-api/src/main/java/org/slf4j/spi/LoggingEventBuilder.java#L80-L96
[logback-kvp]: https://github.com/qos-ch/logback/blob/v_1.5.37/logback-classic/src/main/java/ch/qos/logback/classic/pattern/KeyValuePairConverter.java#L17-L31
[kafka-send]: https://github.com/apache/kafka/blob/4.2.0/clients/src/main/java/org/apache/kafka/clients/producer/KafkaProducer.java#L833-L881
[blob-upload]: https://github.com/Azure/azure-sdk-for-java/blob/azure-storage-blob_12.25.0/sdk/storage/azure-storage-blob/src/main/java/com/azure/storage/blob/BlobClient.java#L211-L270
[durable-context]: https://github.com/microsoft/durabletask-java/blob/v1.6.2/client/src/main/java/com/microsoft/durabletask/TaskOrchestrationContext.java#L38-L60
