# <Partner> <API name>: Knowledge Map (EXAMPLE TEMPLATE)

Copy this file to `external/<partner>-<api>.md` for each external system agents call. Keep the
contract file beside it (e.g. `<partner>-<api>.openapi.json`) when licensing allows; delete this
example once a real page exists.

System: <partner> (vendor). Called by: `example-service`, `example-infra`.
Contract source: `<partner>-<api>.openapi.json`, OpenAPI <version>, API <version>, exported <date>.
Pulled: <date>. Owner: <partner team / contact channel, no personal emails>.
Refresh: ask <owner> for the current contract, replace the file and rebuild this page. Do not patch
this page by hand from a single endpoint; a partial update is worse than a known-stale one.

> **Source of truth:** the contract file above. Cite as `<file>:L<line>` plus a JSON Pointer where
> useful. Mark anything not explicitly in the contract **[INFERRED]**.

## 1. Identity, base URL, auth, global headers

| Fact | Value | Citation |
|---|---|---|
| Base URL (prod) | `https://api.<partner>.example` | `<file>:L<n>` or **[INFERRED]** if only in prose |
| Security scheme | e.g. OAuth2 client credentials | `<file>:L<n>` |
| Token URL | `https://auth.<partner>.example/<path>/token` | `<file>:L<n>` |
| Token lifetime | e.g. `expires_in: 3600` | `<file>:L<n>` |
| Scopes | e.g. none defined | `<file>:L<n>` |
| Global headers | e.g. `Authorization: Bearer`, correlation header name | `<file>:L<n>` |
| Rate limit | e.g. N req/s → `429` (check whether `429` is modelled or prose only) | `<file>:L<n>` |
| Batch limit | e.g. N records/request | `<file>:L<n>` |

## 2. Environments

| Env | Base URL | Token URL | Test data rule | Citation |
|---|---|---|---|---|
| non-prod | `<url>` | `<url>` | e.g. only accepts identifiers already loaded there | `<infra path>` |
| prod | `<url>` | `<url>` | none | `<infra path>` |

How the calling service picks the environment (flag, setting, separate client): `<repo path>`.

## 3. Endpoints by domain

### <Domain>

| Method | Path | Request schema | Success | Errors | Citation |
|---|---|---|---|---|---|
| POST | `/api/v1/<resource>` | `<Schema>` | `201` + id body | `400` `ErrorResponse` | `<file>:L<n>` |

## 4. Failure model

| Outcome | How it shows | Caller classification | Citation |
|---|---|---|---|
| Rejected | 4xx with error envelope + support id | rejected | `<file>:L<n>` |
| Server error | 5xx | rejected or server-error (decide) | none |
| Unreachable | no response: DNS, timeout, reset | unreachable | none |
| Empty 2xx | `200` with `{}` or no body | invalid response, not success | none |
| Auth | `401`/`403` (check if modelled) | rejected; check token/env first | none |

Error envelope(s): `<shape>`; note if more than one envelope schema coexists. Support/trace id field
to log: `<field>`.

## 5. Enums and constraints

| Field | Allowed values / format | Mandatory? | Citation |
|---|---|---|---|

## 6. End-to-end workflows

Numbered call sequences for each business flow, with idempotency key and retry safety per step.

## 7. Quirks, inconsistencies and risks

Add lines here when the contract surprises you, e.g.: misspelled properties, enum casing that
differs per endpoint, bulk endpoints with and without per-record results, create calls that return
no id, required filters on only some endpoints, prose-only rate limits or idempotency guidance,
example/type mismatches, no `servers` block.

## 8. Quick Q&A

**Q: What's the base host?** A: `<url>` (`<file>:L<n>`).

**Q: How do I authenticate?** A: `<flow>` (`<file>:L<n>`).
