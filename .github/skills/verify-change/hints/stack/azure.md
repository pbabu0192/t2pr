# Azure

## Azure

**Identity — check this first**
- **Managed Identity over connection strings and client secrets**, everywhere it's supported. A new connection string in config is a finding when Managed Identity would work.
- `DefaultAzureCredential` is fine locally; in production prefer an explicitly chosen credential to avoid a surprising fallback and slow probe chain.
- RBAC scoped to the resource, not the subscription or resource group. Use the data-plane role (`Storage Blob Data Reader`, `Key Vault Secrets User`) — `Owner`/`Contributor` where a narrower role exists is a Blocker.
- No credential in pipeline variables unmarked as secret; OIDC federation for deployments over a stored service-principal secret.

**Key Vault**
- RBAC authorisation (not legacy access policies), soft-delete and purge protection on, rotation story stated.
- Referenced from App Service / Container Apps settings (`@Microsoft.KeyVault(...)`) rather than copied into plaintext app settings.
- Not read on every request — cached with a sane TTL, and the throttling limit considered.

**Networking**
- Private Endpoints for PaaS data services with `publicNetworkAccess` disabled; service firewalls never `0.0.0.0/0`.
- VNet integration for outbound; NSG rules least privilege; WAF (Front Door / App Gateway) in front of anything internet-facing.
- Minimum TLS 1.2 and HTTPS-only on every service that has the toggle.

**Data services**
- **Azure SQL** — Managed Identity auth, TDE on, transient-fault retry policy configured (this is not optional on Azure SQL), sizing justified, failover group or geo-replication for anything with an RTO.
- **Cosmos DB** — partition key with high cardinality and no hot spot; RU budget stated and 429/`RequestRateTooLarge` retry handled; consistency level chosen deliberately (Session by default — Strong has a real cost); TTL set where data expires; no cross-partition query on a hot path; bulk mode for ingestion.
- **Storage** — anonymous blob access disabled; SAS short-lived, scoped, and preferably user-delegation; versioning/immutability for critical data; lifecycle policy so cost doesn't grow forever.

**Messaging**
- **Event Hubs (Kafka protocol)** — the Kafka rules above apply, with two differences: partition count is immutable after creation, and there is no log compaction. Check the code doesn't assume either.
- **Service Bus** — sessions when ordering is required; `PeekLock` with explicit completion and lock renewal for long processing; `maxDeliveryCount` plus a DLQ someone monitors; duplicate detection window if used as the idempotency mechanism.

**Compute**
- **Container Apps / AKS** — health probes distinct and correct, KEDA scale rule on a metric that actually reflects load, `minReplicas ≥ 1` where cold start is user-visible, revision/rollback strategy stated, image pulled from ACR with Managed Identity, never the `latest` tag.
- **App Service** — Always On, deployment slot with warm-up before swap, health check path configured.
- **Functions** — at-least-once triggers mean **idempotent handlers**; retry semantics differ between host-level and binding-level (know which applies); no long-running work on a Consumption plan; singleton for scheduled triggers on a scaled-out plan; cold-start impact acknowledged.

**Observability**
- Application Insights connection string from config (not the deprecated instrumentation key); sampling rate deliberate; distributed trace context (`traceparent`) propagated across Service Bus and Kafka message headers, or traces break at the async boundary.
- Diagnostic settings route resource logs to Log Analytics with a retention period; alerts defined on the new failure modes, not just dashboards.

**IaC and governance**
- Bicep/Terraform with provider version pinned; remote state in a storage account with locking and encryption; `what-if`/`plan` reviewed in the PR.
- No change that replaces a stateful resource (SQL, Storage, Cosmos) — check the plan output explicitly; this is a Blocker until confirmed.
- Tagging convention followed; Azure Policy compliance considered; zone redundancy or multi-instance for anything production; cost implication of the SKU and of cross-region egress noted.
