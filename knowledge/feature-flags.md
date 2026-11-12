---
topic: Feature flags
---

# Feature flags

Use `technologies/dependencies.md` for installed App Configuration and feature-management options.
Keep library defaults separate from the operation's decision when a read fails.

## Pick the mechanism by half-life

**Long-lived rollout state** — which environments have a capability enabled — belongs in
deployment-owned config. Infra owns it, it is reviewed, and it survives redeploys.

**Short-lived diagnostics** — a staging-only switch to capture something while investigating — does
not. Routing those through infra means every flip is a Terraform change plus an apply. That friction
plus the drift risk outweighs the value, and such flags end up removed.

Match the control to how often it will be flipped and by whom.

## Absence must mean off

The app must treat a missing or unreadable flag as disabled. That is what makes deploying the app
before the infra change safe, and it is the difference between a dark feature and an outage.

Keep the cause visible even when both cases prevent publishing. An explicitly disabled flag,
missing definition and failed read are different operational states. Use the existing failure
reporting rather than silently converting every error into an ordinary disabled result.

## Split capability from routing

"Feature enabled" and "send to production" are different risks. One boolean must not mean both.
Keep the capability flag separate from the prod-dispatch flag.

Resolve a routing flag **once per operation**. Reading it for the guard and again for the dispatch
lets a flip between reads send test data to production.

## Dark publish while the contract is unconfirmed

Where an outbound contract is not yet agreed, ship the fetch and map path with publishing disabled.
Mapping evidence and delivery approval are separate milestones, and this lets you prove the first
without committing to the second.

## Plan removal on day one

A temporary flag needs its owner, toggle path, audit trail, restart behaviour, drift behaviour and
removal condition decided before the code lands. Without that it becomes permanent by default.

Removing a flag is cross-repo work: the app-side read, the infra-side definition, and any workflow
or README describing how to toggle it. Leaving the infra half behind leaves a switch that looks live
and is not.

## Terraform owns existence and default

Anything toggled by hand or by a workflow against a Terraform-owned flag is drift and gets reverted
by the next apply. That can be acceptable for staging if it fails off and logs its effective state,
but decide it rather than discovering it.

A repository or CI variable is not a runtime switch. It only matters if a workflow writes it into
app configuration, and Terraform still owns that.
