---
topic: Azure platform - identity, storage, slots, drift
---

# Azure platform

Hard-won platform behaviour that is not visible in application code.

## Diagnose storage permissions by operation, not role name

- Identify the failing operation, endpoint, credential and required RBAC action before widening roles; `Get Blob Service Properties` uses the Blob endpoint but requires `Microsoft.Storage/storageAccounts/blobServices/read`, with Storage Account Contributor the documented least-privileged built-in role; that role does not prove an ARM endpoint failed | https://learn.microsoft.com/en-us/rest/api/storageservices/get-blob-service-properties#authorization [fact] (checked 2026-11-04)
- Identity-based Blob triggers: current guidance lists Storage Blob Data Owner plus Storage Queue Data Contributor on the trigger connection; default host storage needs additional permissions; check both accounts, not a blanket "Contributor before Owner" rule | https://learn.microsoft.com/en-us/azure/azure-functions/manage-connections?pivots=functions-auth-identity&tabs=bindings#grant-permissions-to-an-identity [fact] (checked 2026-11-04)
- `AzureWebJobsStorage` has its own role guidance; Table Data Contributor enables diagnostic-event persistence for some problems; declared role assignments alone do not prove effective permissions or runtime impact | https://learn.microsoft.com/en-us/azure/azure-functions/manage-connections?pivots=functions-auth-identity&tabs=host#grant-permissions-to-an-identity [fact] (checked 2026-11-04)

The deployment principal may not be allowed to assign the required role. Check its permission
boundary before treating an identity migration as a Terraform-only change. An RBAC change does not
repair a trigger still authenticating with a Shared Key connection string.

## HNS changes the Blob-trigger support contract

- Current Functions guidance requires the event-based implementation for HNS-enabled accounts; default polling does not officially support HNS; SFTP and successful authentication do not establish trigger support; check generated binding and extension version before diagnosing a deployed failure | https://learn.microsoft.com/en-us/azure/azure-functions/functions-bindings-storage-blob-trigger#choose-a-blob-storage-trigger-implementation [fact] (checked 2026-11-04)

## Durable Java and host versions are separate

- Durable's Java SDK version does not identify the host extension selected through the Functions bundle; provider connection and tracking-store connection can select storage independently; resolve connection settings to accounts before claiming isolation | https://learn.microsoft.com/en-us/azure/azure-functions/extension-bundles#define-an-extension-bundle-reference; https://learn.microsoft.com/en-us/azure/durable-task/durable-functions/durable-functions-host-json-settings [fact] (checked 2026-11-05)

## Role assignments and private endpoints are not instant

Expect propagation delay. A failure immediately after apply is not proof the grant is wrong.

## Defender rewrites storage network rules

Microsoft Defender for Storage manages its scanner network exception out of band. Terraform will
want to remove it, Defender will put it back, and the plan never converges.

Ignore that specific nested network-rule field on Defender-scanned storage accounts. This is
expected drift, not a misconfiguration to fix.

## App setting vs App Configuration: the restart difference

- Changing an **app setting** restarts the Function App.
- Changing an **App Configuration** value does not.

That difference decides whether a toggle is usable operationally. Settle it during design, not after
the PR is open.

- No restart does not mean immediate visibility: inspect the application's read/cache/refresh path; even an uncached SDK setting read does not prove visibility of another client's latest write, since App Configuration consistency is relative to supplied sync tokens | https://learn.microsoft.com/en-us/azure/azure-app-configuration/rest-api-consistency [fact] (checked 2026-11-04)

Where Terraform owns a setting map or a flag's existence, anything toggled by hand or by a workflow
is drift and gets reverted by the next apply.

## Private-only endpoints need a network path to test from

A private Function App is not reachable just because CI can deploy to it. Deployment and runtime
invocation take different paths.

Test from the self-hosted runner, which has private network reach. A developer laptop or a VDI
desktop that is not linked to the private DNS zone will report "host does not exist", which looks
like a Terraform bug and is not one. Do not debug infrastructure from that symptom.

## Terraform practicalities

`moved` blocks are worth carrying only when live state has real external dependencies. Adding them
by reflex to an environment with no real data and no external consumer is noise.

Provider refresh can fail against a storage account once shared-key access is disabled, because the
provider still attempts data-plane reads. Disable those provider-level data-plane reads rather than
re-enabling shared keys.

Copy another team's *idea*, not their module boundaries. Variable plumbing that made sense when
storage and function app lived in separate modules just exposes a secret across a boundary when they
live in the same one.

## Cloud failures are rarely one thing

When a deployed function misbehaves, verify separately: deployed commit, package contents, route,
worker state, dependency stack, and the external response. One alarming stack trace usually is not
the root cause.
