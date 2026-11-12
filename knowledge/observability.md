---
topic: Observability - logging, metrics, alerting
---

# Observability

For provider choices outside Micronaut, use `technologies/dependencies.md` and load only the
relevant code contrast from `technologies/dependency-examples.md`.

## Log for the recovery task

Ask what the person reading this log at 2am has to *do*. For a rejected business message that means
enough to find and replay it: business key, phase, outcome, and which fields were bad.

It does not mean the whole payload. Customer-linkable payloads should not be default logs.

A top-level failure log that only says "record failed" turns every incident into log archaeology.
Include the failure type.

## Sanitise values before logging them

Logging a rejected field's value is genuinely useful for diagnosis, but that value came from outside
the trust boundary. Strip control characters, or an attacker forges log lines. Logs are an input
boundary as well as an output.

Flatten and length-cap anything echoed from an upstream response.

## Gate response bodies by environment

Decoded upstream response bodies are worth logging in staging. Elsewhere, log status and exception
only. Production logs are not a dump bucket, and body capture carries both privacy and log-volume
risk.

## Payload logging is data exposure

Restrict it to an explicit, reviewed allow-list of clients, enforced by an architecture test rather
than convention.

**Never allow it on an OAuth token client.** The form body carries `client_id` and `client_secret`.
Header redaction does not help, because the secret is in the body.

"Turn on HTTP logging" is not one capability. Level, scope, masking, body capture and position
relative to retries are separate decisions, and they decide whether it is safe.

## Diagnostics must not change outcomes

Logging must never alter control flow, retry behaviour or error classification. A rendering failure
inside a logger masked the original downstream failure, and a non-2xx response was being logged as
success.

Decide whether the log describes one physical attempt or the final logical outcome. Inspect the
client implementation and retry/advice ordering before choosing a hook. A client filter and an
interceptor outside retry can serve different lifetimes; neither placement is a universal rule.

## Metric names are a published contract

Dashboards and alerts live outside both repos and fail silently when a metric is renamed — the panel
just reads zero.

Use a typed enum for operation names, not free-text strings, so the vocabulary cannot drift per call
site. Keep a stable tag vocabulary: operation, target, outcome, phase.

**Where the consuming side is Terraform-defined monitoring config (e.g. Dynatrace)**, the risk is the same. Dashboards are JSON
definitions, and nothing validates that a queried metric or service name exists. Rename one and the
chart goes blank with no error anywhere. Service names appear in dashboard queries and alert
matchers as plain strings, so renaming a service breaks observability too. Vendor and provider
detail for Dynatrace itself lives in `technologies/dynatrace.md`; this section stays cross-cutting.

If a dashboard is empty, suspect an upstream rename before suspecting the dashboard.

## Know what actually pages someone

Do not assume a failure reaches a human. Trace the actual alerting path (email, chat, paging) and
check that each hop is wired; a placeholder paging service id looks configured and pages nobody.

Log content-match processors extract events without a metric threshold; event refresh, problem
correlation and notification are separate stages, not one email per matching line. Check volume
before adding a matcher; see `technologies/dynatrace.md` for the event-identity distinction.
Metric events with an alerting profile per flow are the usual option when the requirement needs a
threshold. If alerts key off a generic outcome=failure metric, a new validation rule needs no
observability change; check that before adding one.

Metric events with no entity dimension attach to the shared tenant/environment entity, which every
team on the tenant shares. With `davis_merge = true` Davis folds any mergeable event from the same
~5 minutes into one problem: other teams' deployment events, and other flows' alerts. The title
becomes "Multiple environment problems" and the alert name is lost from the email. A flow left on
`true` still absorbs other teams' events, so per-flow merging does not isolate anything. Use `false`.

CI plan logs (`gh run view --log`) are readable only after the whole workflow run ends; a
production plan waiting for environment approval holds them back. Strip ANSI codes before grepping.
"has moved to" and a list of pipeline processors shifting position are not destroys; read the
`Plan:` line and the `-`/`+` blocks.

Scoping can also silently exclude things: where a management zone is built from resource tags, a
resource missing a tag drops out of alerting entirely while looking perfectly healthy.

## A swallowed exception makes failure invisible

A trigger that catches `Exception`, logs, and does not rethrow reports **success** to the Functions
host for that failure path. The business failure cannot drive exception-based host retry.
Settlement, redelivery and poison handling still depend on the trigger extension, host settings
and lock state; do not infer them from a green invocation alone.

Sometimes that is deliberate, to stop one bad record blocking a batch. If so, say why in a comment
and make sure something else records the failure. If not, rethrow.

Treat "the run was green" as weak evidence. Check that work was actually claimed and completed.

## Prefer boring, typed observability code

Annotation-driven metric collection was evaluated and rejected: the advice could not cleanly see the
resolved target, it saved no call-site lines, it needed unchecked casts, and it silently missed
private self-calls. A plain shared reporter is type-checked and obvious.

Hidden AOP is justified only when it buys real leverage, as with the retry-wrapping interceptor
above.

## Test logs only when logs are the contract

Assert on log output when an operator or an alert genuinely consumes it. Otherwise log assertions
just make refactoring painful.

Operator-search log keys need matching fields in the consuming monitoring query; renaming a log key
breaks the saved search silently [fact]

## Grilling an observability ticket: check three things by default

1. Dashboard scope must match the feature being asked about, not the whole service — check what the
   tiles actually query against the specific flow in scope.
2. Alerting is part of observability, not an optional extra. A dashboard-only ticket is incomplete;
   ask whether failure alerting is in scope even if the ticket doesn't say so.
3. Proactively suggest metric-based alerts alongside log content-match ones. Users may not know
   metric-threshold alerting is available — survey it and offer it, don't wait to be asked.

## Survey native support first

Framework HTTP logging, per-client logger config and runtime log-level endpoints often already exist.
Check them before writing custom observability code. Even when custom code still wins, discovering
the built-in option late costs implementation and review time.

Start with `technologies/micronaut.md`, then load only the relevant section of its capability
reference. Compare logging configuration, filters, per-event fields, MDC propagation and tracing
against the required lifetime. Verify context propagation, log enrichment and backend export
separately. Do not put a business identifier in wire-propagated baggage without checking whether
it is allowed to leave the service.

## Correlation transport differs by service

Two services calling the same partner can carry correlation differently (W3C baggage vs an
`x-correlation-id` header). Check each client's filter and prove the wire headers with a stub
(e.g. WireMock request journal) before assuming the partner sees the same key [fact]
