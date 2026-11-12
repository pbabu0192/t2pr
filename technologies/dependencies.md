---
topic: Dependency discovery
reviewed: 2026-10-27
---

# Dependency discovery

Start with the capability, not a library name. Micronaut is one part of the stack; JDK APIs,
Reactor, Azure SDKs, mapper implementations, broker clients and test tools may already supply the
missing behaviour. This guide routes investigation, not dependency installation.

Read only the relevant [code contrast](dependency-examples.md) and knowledge page. Any dated local
dependency inventory (e.g. under `proposals/<slug>/`) does not prove a future checkout's resolved
runtime.

## Establish what is actually available

Inspect the owning repo's instructions, build, active configuration and callers. Separate direct
production, transitive, annotation-processor, test-only and host-supplied dependencies. An SDK in
acceptance tests does not establish that production publishes through that SDK.

Distinguish declared constraints, selected classpath, packaged artifacts and deployed behaviour.
The Micronaut guide gives [dependency-resolution commands](micronaut.md#before-proposing-a-solution).
Read selected-version source when it decides the design; do not infer availability from a cache
entry, a matching annotation name or another repo.

- A dependency's explicit version request need not win against `enforcedPlatform`; distinguish ordinary platform constraints, enforced constraints and plugin-added imports before claiming an override worked; a build can declare both an enforced Micronaut platform and a requested App Configuration version — https://docs.gradle.org/9.8.0/userguide/platforms.html#sec:enforced-platform [fact] (checked 2026-11-05)

For each plausible provider record what it gives, what it cannot give, its source and why it was
rejected. Start with JDK, installed framework/integrations and existing config. Write custom code
only for the remaining gap. A module being present is not a reason to use it.

## Route by capability

| Capability | Candidate providers to inspect | Relevant knowledge |
|---|---|---|
| Async work and completion | JDK futures/executors, Reactor, SDK publishers, Micronaut executor integration | [Micronaut context and threading](micronaut-reference.md#threading-context-and-correlation) |
| Expected failure and optional values | JDK `Optional`, Vavr `Either`/`Try`/`Option`, existing operation failure models | [Vavr](vavr.md), [external integrations](../knowledge/external-integrations.md) |
| JSON/XML/CSV contracts | actual Jackson Databind/XML/CSV mapper, Micronaut Serialization, OpenCSV, Jakarta Validation | [validation and mapping](../knowledge/validation-and-mapping.md) |
| Logging, tracing and metrics | SLF4J/Logback, OTel API/SDK/instrumentation, Micrometer, shared telemetry integration | [observability](../knowledge/observability.md) |
| Publish or consume a message | raw Kafka client, Micronaut Kafka/JMS adapter, IBM MQ, Azure Service Bus SDK, Functions binding | [messaging](../knowledge/messaging.md) |
| Read configuration or a flag | property binding, Azure App Configuration SDK, installed feature-management library and repo adapter | [feature flags](../knowledge/feature-flags.md) |
| Authenticate an Azure SDK client | Azure Identity credential types, the existing client factory, configured managed identity | [Azure platform](../knowledge/azure-platform.md) |
| Transfer or store files | actual SSH/SFTP client, Azure Blob/Data Lake SDK, Functions bindings | [SFTP/file transfer](../knowledge/sftp-file-transfer.md) |
| Cache or coordinate access | installed Redis/Lettuce client, Micronaut cache integration, existing cache policy | [external integrations](../knowledge/external-integrations.md) |
| Prove a contract | AssertJ/Vavr assertions, Mockito, WireMock, Testcontainers, existing fixtures and host harness | [testing](../knowledge/testing-and-local-dev.md) |
| Enforce architecture or verify mutations | existing ArchUnit/Taikai, PIT, build rules | [Java](java.md), [Gradle](gradle.md) |
| Deploy or operate infrastructure | resolved Terraform providers/modules, Dynatrace config, Gradle/CI tooling | [Terraform](terraform.md), [Dynatrace](dynatrace.md) |

This is a candidate map. It does not claim each provider is installed everywhere or interchangeable.
Inspect native serialization, retry, instrumentation and lifecycle support in the provider that
actually owns the boundary.

## Native capabilities to inspect

These are discovery entry points, not proof of the current application classpath. Tagged sources
give the research baseline; live documentation must be matched to the selected version before
design. Record version gaps in the task's evidence, not here.

### Execution and failure

JDK `CompletionStage` supplies composition and explicit executor variants. Reactor supplies
deferred publishers, composition, scoped error recovery, retry and scheduler boundaries.
Vavr supplies synchronous result/absence types, not subscription or host lifecycle.
Do not replace an SDK publisher with a new executor or wrap it in `Try` expecting later failures
to become `Failure`. Compare the [conditional examples](dependency-examples.md#reactor).

### Messaging and Functions

For Kafka, [`send` returns a future and accepts a callback][kafka-send]. Method return alone is
not completion; even completed metadata is not broker acknowledgement when `acks=0`.
Compare the configured acknowledgement, delivery timeout, idempotence and transaction policy
before adding retries. A callback that only logs an error still does not fail a host invocation.

Service Bus supplies synchronous/asynchronous senders and [size-aware batches][servicebus-batch].
Handle both `tryAddMessage` returning false and size-related exceptions. Do not silently drop a
message that did not enter the batch. Batching transport frames need not change one-message-per-SKU
business granularity; confirm receiver, partition/session and failure constraints separately.
[`AmqpRetryOptions`][amqp-retry] configures SDK retry. Application retry and host redelivery are
separate layers which can repeat an already accepted message.

Functions bindings own invocation/settlement independently of an SDK used inside the handler.
Check the installed extension, host settings and [Service Bus settlement contract][function-sb],
not just Java exceptions. Normal return under auto-completion can complete a failed business
operation if application code has swallowed its failure. Do not infer Kafka offset behaviour
from Service Bus semantics.

Durable Task supplies history-aware activity calls, deterministic time and
[`getIsReplaying`][durable-context]. Keep external side effects in activities; use replay checks
only for diagnostics that should not repeat, not to skip orchestration decisions.

### Azure configuration, identity and storage

App Configuration's [`FeatureFlagConfigurationSetting`][appconfig-flag] exposes an enabled bit
and client filters as data. Reading `isEnabled()` does not evaluate targeting, time windows or
percentage conditions. Check whether a compatible evaluator is actually installed before
promising those features; do not add a Spring-specific integration to a Micronaut app by analogy.
Keep unavailable versus disabled observable even if both stop dispatch.

[`DefaultAzureCredentialBuilder`][azure-identity] supplies a chain, not proof of the identity used.
The chain, continuation policy and available configuration depend on the selected version.
Compare existing factories, environment and managed-identity settings before introducing a
credential factory or copying a newer chain-selection setting. Do not invoke credentialed tools
merely to discover a library feature.

Blob's [`upload(data, false)`][blob-upload] already uses an absent-only condition in the checked
source; it is smaller than building custom existence-check logic. `upload(data, true)` allows
replacement. Use request conditions for known-ETag updates or leases when the requirement needs
them. A prior `exists()` check is not atomic with the upload, and an unconditional overwrite is
not automatically wrong when replacement is the contract.

### Data contracts

Check which implementation reads the payload. Jackson Databind's immutable readers/writers,
Jackson XML wrapper/item annotations and Micronaut Serialization are different capabilities.
An annotation understood by one mapper is not proof another mapper honours it.

Schema-aware CSV providers may already be on the classpath. Jackson offers
[`CsvSchema` and typed readers][csv-jackson]; OpenCSV offers bean mapping, separator configuration,
converters, validators and captured-exception handling in its [official guide][opencsv].
Do not build a parallel splitter or assume TSV only changes the file extension. Check charset,
quoting, multiline records, header names, null/empty handling and the existing failure policy.
`String.split` remains sufficient for a deliberately restricted internal delimiter contract;
it is not a general CSV parser.

### Redis and file transfer

Lettuce's [`sync`, `async` and `reactive` APIs][lettuce] use the same underlying connection;
switching facade does not create connection isolation. Compare blocking requirements, completion
ownership, timeouts and reconnect behaviour before changing API. Connection-scoped commands such
as database selection need a separate concurrency review.

For SSH/SFTP, identify the actual client coordinate. The maintained
[`mwiede/jsch` fork][jsch] keeps the original package namespace and has different versioning from
the original artifact. Inspect known-host verification, identity loading, timeouts and resource
closure. A Blob trigger with "SFTP" in its name does not implement the upstream SSH connection.
Changing cipher defaults or disabling host-key verification is not a routine connection fix.

### Telemetry

SLF4J fluent key-values, MDC, Logback rendering and OTel export are separate steps. Read the
[event/context examples](dependency-examples.md#slf4j--log-context) and
[Micronaut telemetry reference](micronaut-reference.md#threading-context-and-correlation).
Check actual bridge/appender configuration before adding another exporter or context store.

Micrometer's [`MeterFilter`][meter-filter] can map/ignore tags, reject meters and cap tag-value
growth. Those controls are not retroactive cleanup for meters already registered. Keep record IDs
in approved logs/traces rather than unbounded metric tags; a cap may deny data, so it is a
safeguard rather than a replacement for bounded dimensions.

### Verification libraries

Use the module's assertion/mocking conventions first. AssertJ-Vavr can assert result types without
unsafe extraction. Mockito verifies local collaboration; it does not prove wire contracts.
WireMock's [request journal and verification][wiremock] can check headers, bodies and attempt
counts after exercising the real client. A stubbed response alone does not establish what was sent.

Testcontainers' [JUnit lifecycle integration][testcontainers] distinguishes static class-scoped
containers from per-method instance containers. Its parallel-execution caveat matters before
sharing state. Reuse existing wait strategies and host/emulator wiring rather than adding sleeps.
An emulator proves only its supported features, not cloud identity or production behaviour.

For context tests, note that JUnit's [`assertTimeoutPreemptively`][junit-timeout] runs the
callback on another thread. This can change thread-local behaviour and leave work running when
interruption is ignored. Prefer the harness's normal timeout policy unless preemption is required.
Use existing Taikai/ArchUnit rules and PIT configuration when the question is architectural
dependency direction or mutation resistance; do not install a second harness.

## Read examples as conditional decisions

An example is useful when it names a recurring failure that plausible-looking code hides.
Each contrast states the requirement, failing pattern, safer alternative, cost, primary source
and check. Prefer a few such contrasts to a style catalogue.

Do not copy an illustrative snippet as an approved implementation. In particular:

- Returning a Publisher, subscribing to it and awaiting it imply different owners of completion.
- An SDK retry, application retry and host retry can multiply attempts.
- A returned `null`, empty result, disabled flag and unavailable dependency are different outcomes.
- Mapper annotations, logging fields and tracing headers require the actual configured integration.
- A native feature can still be wrong for privacy, ordering, idempotency or the downstream contract.

When a case differs from an example's assumptions, reopen the decision. Verify the failure the
example warns about using the existing harness, not a test of the snippet alone.

[csv-jackson]: https://github.com/FasterXML/jackson-dataformats-text/tree/jackson-dataformats-text-2.21.2/csv
[opencsv]: https://opencsv.sourceforge.net/
[lettuce]: https://github.com/lettuce-io/lettuce/blob/6.8.0.RELEASE/src/main/java/io/lettuce/core/api/StatefulRedisConnection.java
[jsch]: https://github.com/mwiede/jsch
[meter-filter]: https://github.com/micrometer-metrics/micrometer/blob/v1.17.1/micrometer-core/src/main/java/io/micrometer/core/instrument/config/MeterFilter.java
[wiremock]: https://wiremock.org/docs/verifying/
[testcontainers]: https://github.com/testcontainers/testcontainers-java/blob/1.21.4/docs/test_framework_integration/junit_5.md
[junit-timeout]: https://docs.junit.org/5.11.4/api/org.junit.jupiter.api/org/junit/jupiter/api/Assertions.html
[kafka-send]: https://github.com/apache/kafka/blob/4.2.0/clients/src/main/java/org/apache/kafka/clients/producer/KafkaProducer.java#L833-L881
[servicebus-batch]: https://github.com/Azure/azure-sdk-for-java/blob/azure-messaging-servicebus_7.17.0/sdk/servicebus/azure-messaging-servicebus/src/main/java/com/azure/messaging/servicebus/ServiceBusMessageBatch.java#L76-L116
[amqp-retry]: https://github.com/Azure/azure-sdk-for-java/blob/azure-core_1.51.0/sdk/core/azure-core-amqp/src/main/java/com/azure/core/amqp/AmqpRetryOptions.java
[function-sb]: https://learn.microsoft.com/en-us/azure/azure-functions/functions-bindings-service-bus-trigger
[durable-context]: https://github.com/microsoft/durabletask-java/blob/v1.6.2/client/src/main/java/com/microsoft/durabletask/TaskOrchestrationContext.java#L38-L60
[appconfig-flag]: https://github.com/Azure/azure-sdk-for-java/blob/azure-data-appconfiguration_1.7.2/sdk/appconfiguration/azure-data-appconfiguration/src/main/java/com/azure/data/appconfiguration/models/FeatureFlagConfigurationSetting.java
[azure-identity]: https://github.com/Azure/azure-sdk-for-java/blob/azure-identity_1.13.3/sdk/identity/azure-identity/src/main/java/com/azure/identity/DefaultAzureCredentialBuilder.java
[blob-upload]: https://github.com/Azure/azure-sdk-for-java/blob/azure-storage-blob_12.25.0/sdk/storage/azure-storage-blob/src/main/java/com/azure/storage/blob/BlobClient.java#L211-L270
