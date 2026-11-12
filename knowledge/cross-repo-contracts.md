---
topic: Cross-repo contracts
why_here: These couplings are written down in neither repo. Each side looks correct on its own.
---

# Cross-repo contracts

Couplings where two repos must agree on a literal string. Nothing validates them. Both sides
compile, both test suites pass, and the break only shows at runtime or not at all.

This page deliberately records **the invariant and the check**, never the current values. Names get
renamed (e.g. `OrderNotification` -> `OrderConfirmation`) and any value copied here would be
silently wrong within days.

Always `git fetch` before checking. A stale local clone reports false drift.

## Function names must match infra's slot disable list

An Azure deployment slot is a running app. A function not named in the disable list keeps its
timer and Kafka triggers live on the standby slot, so it polls the partner API and commits Kafka
offsets alongside production.

A rename on one side is silent: the app works, Terraform applies, the standby slot just stops being
disabled.

```bash
cd example-service && git fetch -q && git grep -hoE '@FunctionName\("[^"]+"\)' origin/main -- 'src/main/*' | sort -u
cd example-infra && git fetch -q && git grep -n '<slot-disable-list-variable>' origin/main -- '*.tf'
```

Every `@FunctionName` that must not run on the standby slot has to appear, spelled identically.

## App setting placeholders must exist in Terraform

Trigger annotations reference settings as `%NAME%`. The Functions host resolves them at indexing
time, before application code runs, so a missing setting is not a null at runtime — the trigger
fails to index and the function silently never fires.

```bash
cd example-service && git grep -hoE '%[A-Z0-9_]+%' origin/main -- 'src/main/*' | sort -u
cd example-infra && git grep -rn '<SETTING_NAME>' origin/main -- '<service-module>/*.tf'
```

Kafka trigger bindings cannot read Micronaut config or beans. Broker, topic, consumer group,
username and password all have to arrive as Function App settings, with secrets as Key Vault
references.

## Feature flag keys must match, and absence must mean off

The app reads App Configuration keys that Terraform creates. If the key is missing or unreadable
the app must treat it as off, which is what makes app-before-infra deploys safe.

```bash
cd example-service && git grep -hoE '"<flag-prefix>-[a-z0-9-]+"' origin/main -- 'src/main/*' | sort -u
cd example-infra && git grep -hoE '"<flag-prefix>-[a-z0-9-]+"' origin/main -- '*.tf' | sort -u
```

Diff the two lists. A key only on the app side is a flag that can never be switched on. A key only
on the infra side is usually a leftover from a removed feature.

## Metric and alert names are a contract with dashboards

Renaming a metric does not break a build. It breaks dashboards and alerts that live
outside both repos, and the failure mode is a panel that quietly reads zero.

Treat metric names and operation tags as published API. Use a typed enum for operation names, not
free-text strings, so the vocabulary cannot drift per call site.

## Terraform owns runtime config; manual toggles are drift

Where Terraform owns an app setting map or a flag's existence and default, anything set by hand or
by a workflow is drift and gets reverted by the next apply.

Two different mechanisms, and the difference matters operationally:

- App **setting** change restarts the Function App.
- App **Configuration** flag change does not.

Decide which you need during design. Discovering it after the PR is open forces rework.

## Prod/non-prod routing is wired in both repos

A prod-dispatch switch is only safe when the app defaults off, infra creates the flag with a safe
default, and both prod and non-prod secrets exist before deploy. Changing one repo alone leaves the
switch half-wired.

Resolve the target **once per operation**. A review caught a race where the guard read the flag and
the dispatch read it again, so a flip between the two reads could send a test fixture to production.

## Reference implementations, not documented anywhere

A sibling service that already calls the same partner is often the de facto reference for OAuth
and config naming. Check it before inventing a convention.

Do not copy it blindly. Its HTTP failure handling may treat some 5xx as unreachable, or silently
default invalid values where your service must reject. Shared-looking value objects are not shared
policy.

## External systems own data you cannot seed

Partner non-prod environments often accept only identifiers (SKUs, accounts, products) already
loaded there. A syntactically valid identifier invented in a fixture passes mapping tests and fails
the staging workflow with not-found. Source test identifiers from the partner or QA data.
