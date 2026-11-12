---
topic: SFTP / inbound file transfer
---

# SFTP / inbound file transfer

## Applies when

- Adding partner SFTP upload into Azure Storage for a service's inbound file feed.
- Choosing between blob trigger polling, Event Grid, queue trigger, or shared-key fallback.
- Wiring Terraform storage accounts, private endpoints, DNS, RBAC, and Function App settings together.
- Testing a private-endpoint-only inbound feed before the external partner can connect.
- Reusing a pattern from another internal repo without copying its module shape blindly.

## A worked outcome (one real case, generalised)

The partner uploads to an SFTP-enabled ADLS Gen2 storage account with an SSH local user.
The service reads the uploaded blobs through the blob trigger, using an existing team's shared-key connection-string pattern because managed identity hit a Functions polling listener permission wall.
The storage account stays private-endpoint-only and deny-by-default. Partners get one inbound container each, named with the partner token, not a generic placeholder.
End-to-end proof runs from a self-hosted GitHub runner because it has private network reach. A green upload alone is not enough; prove the trigger claimed the blob when that is the thing under test.

## Options considered

| Option | Verdict | Why |
|---|---|---|
| Polling blob trigger with managed identity | Rejected | Recorded blocker: account-level blob-service permissions outside the deploy principal's assignable role set. A role name alone does not identify the failing HTTP endpoint; see `azure-platform.md`. |
| Polling blob trigger with shared key | Chosen | It matched an existing internal pattern and unblocked the Function host. Security trade-off accepted because both accounts stayed private and the team needed a working path. |
| Event Grid-source blob trigger | Rejected | Event Grid push could not deliver to a private-only Function App endpoint. It still used a webhook path, so it did not preserve the blob-trigger shape. |
| Event Grid to Storage Queue, then queue trigger | Parked | It avoided the polling listener, but required a Java trigger change, new Event Grid plumbing, and a different failure model. Re-evaluate against HNS support and private delivery requirements, not only latency. |
| Key Vault reference for the trigger connection string | Rejected | It protected only one app setting, not the host-storage key that the provider composes into app settings. It also added a new start-time dependency and manual secret population gap. |
| One SFTP account, one container per partner | Chosen | Keeps partner data separated without creating one account per partner. Future processed/archive areas should be separate containers or accounts, not subfolders under a partner's upload area. |
| Generic `inbound` container name | Rejected | Too vague once more partners arrive. Genericise the convention, not the identifier. |
| `build-resource-name` for containers | Rejected | Containers are already namespaced inside the storage account. The account-naming module repeats context and still does not carry the partner or role token cleanly. |
| Terraform `moved` blocks after removing staging gates | Added, then reverted | Correct when live state has external dependencies. Not worth carrying when staging had no partner DNS, no real partner key, and no data to protect. |

- Current Microsoft guidance requires an event-based Blob trigger for HNS accounts; the chosen shared-key polling path is not a generally supported HNS pattern; authentication success does not resolve that support constraint | https://learn.microsoft.com/en-us/azure/azure-functions/functions-bindings-storage-blob-trigger#choose-a-blob-storage-trigger-implementation [fact] (checked 2026-11-04)

## Do

- Start from an existing team pattern, then copy the idea, not its module boundaries.
- Separate partner upload auth from Function App read auth; they are different contracts.
- Treat blob trigger polling as needing blob, queue and host-storage plumbing, not just blob read
  access. Keep queue permissions account-scoped while the poison queue is host-created.
- Scope partner blob access to the partner container where possible.
- Check the current identity-based trigger and host-storage role tables separately; see
  `azure-platform.md`. Do not apply a blanket Contributor-before-Owner rule.
- Test the blob data path from the self-hosted runner when the SFTP client path is blocked by
  network ownership, and verify private DNS from the same place the test runs.
- Name the test for what it actually proves: storage upload, trigger processing, or both.

## Don't

- Don't widen container-scoped data RBAC hoping it grants an unrelated account-level action.
- Don't assume managed identity is viable just because the error says
  `AuthorizationPermissionMismatch`. Identify the operation, endpoint and required RBAC action first.
- Don't use Event Grid to keep a private `@BlobTrigger`. Push delivery still cannot reach the private
  Function App endpoint.
- Don't use a virtual desktop or random internal machine as proof the SFTP endpoint works. Missing private DNS
  made "host does not exist" true.
- Don't put processed or archive folders under a partner upload container if the partner has
  container-level access. Subfolders do not isolate permissions.
- Don't leave a green upload workflow ambiguous. It caused false confidence about the trigger until
  the receipt check was added back.

## Gotchas that cost us time

**Managed identity blob trigger failed at host startup.**
Symptom: Function host crashed with `AuthorizationPermissionMismatch` from blob-service property calls.
Recorded diagnosis: account-level blob-service logging permissions were missing. The exact failed
request was not re-established in the November research; do not infer an ARM call from the role.
Historical workaround: shared key unblocked startup. Recheck identity roles and HNS support before reuse.

**Storage Account Contributor was not something Terraform could grant.**
Symptom: The apparent MI fix needed a role the deploy service principal could not assign.
Cause: The team's role-assignment allow-list excluded that role family, and the developer did not have role-assignment write access either.
Fix: Treat it as a platform escalation, not an application Terraform change.

**Defender kept changing storage network rules.**
Symptom: Terraform wanted to remove `private_link_access`; Defender later put it back.
Cause: Microsoft Defender for Storage manages its scanner exception out of band.
Fix: Ignore that specific nested network-rule field in Terraform for Defender-scanned storage accounts.

**Private endpoint testing from a virtual desktop went nowhere.**
Symptom: WinSCP and `nslookup` could not get an address for the SFTP hostname.
Cause: The virtual desktop network was not linked to the storage private DNS zone.
Fix: Test from the self-hosted runner or raise a network/DNS ticket. Do not debug Terraform from that symptom alone.

**DFS endpoint rationale drifted.**
Symptom: DFS was justified with atomic rename, but the chosen processing model left files in place.
Cause: An earlier rationale survived after a later decision removed the behaviour it depended on.
Fix: Keep DFS only for a live secondary reason, such as parity with an existing pattern or future tooling, and document that reason plainly.
