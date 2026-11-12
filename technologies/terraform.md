---
topic: Terraform
---

# Terraform

Azure infrastructure as code. Assumes one IaC stack in a dedicated infrastructure repo; check the
owning repo before relying on any convention below.

## Ground rules

Every Azure resource change goes through the owning infrastructure repo. No portal
edits, no second IaC tool. A portal change that is not in code will be reverted by the next apply,
and worse, silently — there is no drift detection.

**Infra repos in one company can differ.** One may be CI-only, with private-endpoint state a laptop
cannot reach; another may allow local state access given a cloud login and an allow-listed IP, and
gate production behind a change-approval record rather than a plain apply. Check which one you are
in before assuming either.

State lives in a remote AzureRM backend with an empty backend block in code — CI supplies the
resource group, storage account, container and key per environment. Do not add them to the repo.

Environments are separated by **separate state storage accounts plus GitHub Environments**, not
Terraform workspaces.

Auth is OIDC federated credentials per GitHub Environment. No stored client secret. This is also
Microsoft's recommended path for GitHub Actions to Azure, so do not "simplify" it back to a service
principal with a secret.

Where the repo has a shared resource-naming module, use it. Do not inline string formatting per
resource.

## Validation

Check what the repo uses as its validation layer, e.g. native `terraform test` (`.tftest.hcl`) with
no Checkov/tfsec/OPA.

Some compliance ground is covered by convention rather than a scanner — existing tests assert Key
Vault references over literals and least-privilege access. If a ticket needs security or compliance
scanning beyond that, raise it; do not quietly add a new tool.

A common pipeline order is lint/test → plan staging and prod in parallel → apply staging → apply prod.

## Deliberate deviations carry a comment

Non-default provider settings in this repo are intentional and carry an inline rationale. Read the
comment before changing one. Several look like mistakes and are not.

## Gotchas

**`terraform test` is directory-local.** It only sees the `tests/` directory beside the
configuration you run it from. Run it at the repo root and it silently finds nothing, which looks
exactly like passing.

```bash
cd <module-dir> && terraform init -backend=false && terraform test
```

**Terraform 1.8.5 test overrides do not support `override_during`.** Use `mock_provider` to control
provider outputs. Keep tests plan-only when applying would destroy `prevent_destroy` resources.

When tests need alternate JSON loaded through `fileset()`/`file()`, use an isolated module copy with
test-specific JSON instead of adding production inputs only for tests.

**State keys are silent.** Where state is split by environment and by stack, initialising against
the wrong container or key does not error — it operates on the wrong state. If a plan shows
unexpected destroys, check which state you initialised against before reading the configuration.

**A `data` source that reads a data plane fails at plan time when the plan runner has no data-plane
access.** Control-plane reads succeed with the same identity, which makes this confusing. Prefer a
control-plane source, or pass the value in.

**Use `moved` blocks when a resource is only being renamed or re-addressed.** Without them Terraform
destroys and recreates, which for anything holding state or a private endpoint is an outage rather
than a refactor.

**A CI matrix is also the scheduler.** Collapsing a matrix into one job removes the bounded
parallelism and per-leg isolation you were relying on. If you hand-roll the fan-out, bound the
concurrency, prefix streamed logs per leg, and make the completion check fail closed when a leg
produced no result.

## Copying another team's module

Copy the idea, not the shape. Their variables encode their environment's assumptions. Re-derive what
each input means here before wiring it up.
