---
topic: Messaging - Kafka in, Service Bus / MQ out
---

# Messaging

Use `technologies/dependencies.md` to identify the actual publisher/consumer integration before
applying a retry, acknowledgement or instrumentation rule. A raw SDK, framework adapter and host
binding can own different parts of the same transport.

## Kafka triggers on Azure Functions

Use the **host-managed Kafka trigger** when Kafka is what starts a Function. A background framework
listener fights the Functions host over lifecycle, shutdown, slot state and invocation tracking.

Trigger bindings are resolved by the Functions host **before application code runs**, so they cannot
read framework config or beans. Broker list, topic, consumer group and credentials all arrive as
Function App settings, with secrets as Key Vault references.

Annotation literals can contain [host-supported app-setting expressions][binding-expressions],
such as `%SETTING%`; compile-time constants do not imply fixed runtime binding values.
The `connection` property resolves an app-setting name without percent signs. Check the installed
extension and specific property before assuming substitution works, especially enum-valued options.

Where the installed Kafka extension cannot configure local PLAINTEXT versus deployed SASL_SSL
through supported settings, patch the **packaged** binding for local only and fail loudly if the
patch did not apply. Prefer supported host configuration when available. Never let checked-in
config drift from production shape.

- KafkaTrigger default `AutoOffsetReset` is `Earliest`; a consumer group with no committed offset reads the whole retained topic on first enable. Decide backlog handling before enabling in prod — Azure/azure-functions-kafka-extension `Config/KafkaOptions.cs:136-146` [fact] (checked 2026-11-03)
- Kafka bindings currently require Functions 4.x on Flex Consumption, Elastic Premium or Dedicated/App Service; check the owning Terraform plan, not only Gradle's `azurefunctions.pricingTier`; declarations still do not prove deployed hosting — https://learn.microsoft.com/en-us/azure/azure-functions/functions-bindings-kafka-trigger [fact] (checked 2026-11-05)

## A deployment slot is a live consumer

A standby slot is a running application. Unless a function is explicitly disabled on that slot, it
joins the same consumer group and commits offsets alongside production.

Disable settings must be **sticky to the slot**, otherwise a swap moves the enabled/disabled state to
the wrong side. See `cross-repo-contracts.md` for the name-matching invariant.

## Verify consumption by offsets, not by looking at the topic

Kafka is a retained log, not a queue. Records stay visible after they are consumed, so seeing them
in a topic browser proves nothing. Check committed consumer-group offsets and fresh handler logs.

## Diagnose connection failures by layer

TLS, SASL and Kafka authorisation fail at different stages and their error text misleads. A
`connecting to a PLAINTEXT broker listener?` hint can appear during an SSL handshake, before
authentication is even attempted — it is a client-library guess, not evidence that the broker is
plaintext or the credentials are wrong.

Work outwards: TCP reach, then TLS handshake, then SASL auth, then topic authorisation.

## Getting access to a managed Kafka topic

Explainer for humans: `knowledge/visuals/kafka-topic-access.html`.

- Where topics, service accounts and ACLs are self-service code, find the repo and the per-SA,
  per-env ACL file layout first; record it here as a fact line [assumption]
- A merged access PR is only the request; access exists after the apply run on main succeeds.
  Check the ACL file actually landed after merge; bots and automerge can drop it [fact]
- Consumer needs READ on the topic and READ on the consumer group; DESCRIBE is not required for a
  plain read [fact]
- Verify in order: rule in ACL file → apply run green → real read with the app's own secret. The
  secret-to-service-account mapping is often in no repo [fact]
- Topic owners approve requests and can let them go stale; chase the owner, not the bot [fact]
- Missing ACL: SASL login works, fetch fails `TopicAuthorizationException`. Dev and prod ACL files
  drift; diff both before go-live [fact]

## Decide poison-record semantics deliberately

Throwing from a trigger gives you an alert, but it does not necessarily stop the offset advancing.
Visibility, retry and offset movement are three separate decisions. Make them explicitly rather than
inheriting whatever the extension happens to do.

## Start new event lanes receipt-only

For a new inbound lane, first prove reachability and payload shape by logging topic, partition and
offset. Add mapping and downstream calls only once broker access, permissions and payload shape are
understood. The risky unknowns are access and contract, not your mapper.

## Outbound publishing

Require a correlation identifier **before** publishing. A message with no MessageId is not
publishable; it is the one key tying XML, logs, tracing and vendor support together.

Split publish failures into *rejected* and *unreachable*, same as HTTP.

Keep publish granularity as a business decision. Where the contract is one SKU per message,
batching differently changes what the receiving system is being told.

Where the transport matters operationally (Service Bus vs MQ), confirm which one is actually wired
before assuming retry, dead-letter and ownership semantics.

- Service Bus access for a slotted Function App needs queue-scoped Data Sender/Receiver for both the
  live and standby slot managed identities; check effective grants on the queue scope including
  inherited ones [fact]

## Polling without a watermark is a stopgap

A fixed rolling poll window with no persisted checkpoint leaves replay, duplicate and gap behaviour
undefined. That can be acceptable for a first slice, but record it as an open design question rather
than letting it look finished.

[binding-expressions]: https://learn.microsoft.com/en-us/azure/azure-functions/functions-bindings-expressions-patterns#app-settings
