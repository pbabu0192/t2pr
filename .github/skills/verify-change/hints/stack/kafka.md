# Kafka

## Kafka

**Producer**
- `acks=all` and `enable.idempotence=true` for anything that matters; `max.in.flight.requests.per.connection ≤ 5` with idempotence.
- `delivery.timeout.ms` tuned together with `retries` and `request.timeout.ms` — tuning one alone is a finding.
- **Send result handled.** A fire-and-forget `send()` with no callback or future check silently drops messages.
- Key chosen for the ordering guarantee actually needed. A null key when ordering matters is a bug; a low-cardinality key is a hot partition.
- Transactions (`transactional.id` stable per instance) only where read-process-write atomicity is genuinely required — note the throughput cost.
- `linger.ms`, `batch.size`, and compression set deliberately rather than left at defaults on a high-volume path.

**Consumer**
- `enable.auto.commit=false`, commit **after** successful processing. Auto-commit plus async processing means silent message loss.
- Processing time per poll vs `max.poll.interval.ms` and `max.poll.records` — exceeding it causes a rebalance loop that looks like a mysterious outage.
- **Handlers idempotent** — delivery is at-least-once. A dedupe key or an upsert, not hope.
- `auto.offset.reset` chosen with the replay consequence stated (`earliest` on a new consumer group over a long-retention topic can flood downstream).
- Rebalance listener commits on partition revoke; `cooperative-sticky` assignor to avoid stop-the-world rebalances.
- Backpressure via `pause`/`resume` rather than an unbounded internal queue.
- Consumer count ≤ partition count; extra consumers sit idle.

**Errors and poison messages**
- `ErrorHandlingDeserializer` (or equivalent) so one malformed record doesn't wedge the partition forever.
- Retryable vs non-retryable exceptions classified; DLT/DLQ configured with backoff; DLT depth monitored and someone owns draining it.
- No unbounded in-place retry — it blocks the partition and stalls every later message. Retry-topic vs in-place trade-off stated explicitly.

**Schema and compatibility**
- Schema Registry with a stated compatibility mode. New fields optional with defaults; **no field removal, rename, or type change** without a versioning plan.
- Producer and consumer independently deployable — check both directions of the rollout, not just the happy order.
- Consumers tolerant of unknown fields; `specific.avro.reader` set intentionally.

**Topology and operations**
- Partition count sized for target consumer parallelism (it can be increased but never decreased, and increasing it breaks key→partition affinity).
- `replication.factor ≥ 3` with `min.insync.replicas=2` in production; a topic with RF=1 is a data-loss finding.
- Retention vs compaction matches the semantics: a compacted topic needs non-null keys and explicit tombstone handling.
- Topics declared, not auto-created.

**Kafka Streams**
- `application.id` change resets state — call this out if the diff changes it.
- `exactly_once_v2` cost acknowledged; state stores fault-tolerant with changelog topics; RocksDB memory bounded.
- Event time vs processing time chosen deliberately; window grace period set; late-arrival behaviour defined.
- `num.stream.threads` vs partition count; rolling restart rebalance impact.

**Observability**
- Consumer lag alerted (not just graphed), rebalance rate, producer error rate, DLT depth. A consumer that silently falls behind is the failure mode nobody notices.

---

