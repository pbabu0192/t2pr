---
topic: External integrations (HTTP clients, auth, failure classification)
why_here: The most expensive integration bugs come from getting the failure model of a partner call wrong.
---

# External integrations

Covers Micronaut declarative clients, OAuth token handling, and how a call outcome is classified.
Applies to any ticket calling a partner, ERP or other external HTTP API.

## A missing response is not a failure by default

A Micronaut declarative `@Client` can translate a 404 instead of throwing it. Check the return type,
blocking/reactive path and error-status configuration; see the HTTP client section in
`technologies/micronaut-reference.md`.

This produced a real bug: a POJO client returned `null` on 404, `Try` wrapped it as
`Success(null)`, and a failed call was recorded as success.

**Return `HttpResponse<T>` wherever status decides success.** Operators need status, body and the
upstream support ID. `Optional` is for genuine domain absence, not for a failed POST.

## Classify rejected separately from unreachable

The on-call action is different, so the metric must be different.

- **Rejected** — a response was received: 4xx, and 5xx unless you split it out.
- **Unreachable** — no HTTP response at all: DNS failure, timeout, connection reset.

A sibling service may split this three ways — `Rejected` for 4xx, a separate `ServerError` for
5xx, `Unreachable` for no response. That is a reasonable refinement, not a mistake. Copy it if a 5xx
needs different handling from a 4xx; otherwise two buckets are enough.

**The ordering trap.** `HttpClientResponseException` extends `HttpClientException`, so recover
clauses must go most-specific first:

```java
.recover(HttpClientResponseException.class, e -> Either.left(fromResponse(skus, e)))
.recover(HttpClientException.class, e -> Either.left(unreachable(skus, e)))
```

Swap those two lines and every rejected call is silently reclassified as unreachable. Nothing fails,
no test necessarily catches it, and on-call starts chasing a network problem that does not exist.
The same trap applies to any `Try.recover` or `catch` chain over an exception hierarchy.

## A 2xx is not automatically success

Accept only 200/201 **with a usable body**. Anything else is an invalid response, including an
empty `{}`. External APIs return syntactically fine, semantically useless payloads, and old tests
that used `{}` as a success fixture hid exactly that.

## Keep failure types transport-clean

Failure records should not know about `HttpResponse`. Decode the response at the HTTP boundary and
pass plain records inward. Coupling domain failures to Micronaut created a package cycle and makes
every future client change harder.

Keep typed failure causes rather than flattening to strings, so recovery, metrics and tests stay
precise. See `technologies/vavr.md` for the `Either` left-type invariance trap this runs into.

Use a typed `Operation` enum for metric and alert labels. Free-text operation strings drift per call
site and break dashboards silently.

## OAuth client credentials

- Cache tokens **per target**, with an expiry margin (60s) and a double-checked refresh.
- Re-read client id and secret from Key Vault **on each token fetch**, not at startup, so rotation
  works without a redeploy.
- Token fetch failure must fail closed. Do not call downstream without a token.
- **Never payload-log a token client.** The form body carries `client_id` and `client_secret`.
  Header redaction does not help. This is why the `@LogPayloads` allow-list exists and why token
  clients are excluded from it.

Use **separate `@Client`s** for prod and non-prod base URLs, not runtime URL switching.

## Prod/non-prod dispatch

Resolve the target **once per operation** and reuse it. A guard that reads the flag and a dispatch
that reads it again can disagree if the flag flips between reads, sending a test fixture to
production.

Sending prod data to a non-prod external endpoint is a governance decision, not a config change. It
needs named approval, explicit endpoints, and a default-off flag.

- A shared prod-dispatch flag left `false` in production silently sends prod traffic to the partner's staging auth endpoint; the symptom is weeks of Unauthorized, not a config error. Check the flag value per environment in infra, not only the app default [fact]

## Retries and staging reality

External staging systems are stateful and flaky. The same payload has returned 404, 500 and 200 on
consecutive runs.

- Retrying a non-idempotent create leaves state behind, so later runs fail differently.
- Correlate by commit SHA plus a business key (e.g. an order or return number) before blaming stale
  deploys. Observability tooling lags; the business key does not.
- Record which log attribute carries the business key on which log line, so "was record X received?"
  is one query, not log archaeology.
- Log the decoded response body in staging only. Elsewhere log status and exception, flattened and
  length-capped.

## Verify framework claims before acting on them

A review comment asserted the token client's form encoding was wrong. It was not — Micronaut uses
`@Produces` for request encoding, proven with WireMock. Check the framework source or write the
test; a plausible review comment is not evidence.
