---
name: dynatrace-alert-preview
description: Optional Dynatrace-only example. Runs local app OTLP logs through Davis log-event rules from a Dynatrace Terraform repo (main or a PR) and renders an HTML alert and email preview. Use when checking logging or alert changes locally against Dynatrace alerts.
---

# Dynatrace alert preview

> Example skill for Dynatrace users. Other observability stacks (Grafana, Datadog…) need their own
> rule engine; delete this folder if unused.

Dynatrace has no local runtime, so dashboards and Davis run only on a tenant. This skill covers the
part that changes in most PRs: does each failure log raise the right alert with the right fields?
It never writes to a Dynatrace tenant.

## Assumptions

- The app runs locally with a docker compose stack that includes the `grafana/otel-lgtm` service
  `otel-lgtm` (Grafana on `localhost:3000`), and the app exports OTLP logs to it.
- The rules repo is a Terraform repo whose davis template (`rules_template`) builds one log-event
  processor per entry in `<template dir>/alerts/<service>.json`: `[{"error_name", "description",
  "record_fields"?}]`. Email preview also reads `<template dir>/variables.tf` and `envs/main.tf`;
  it is skipped when those settings are absent.

## Settings

Optional block in `repositories.local.yaml`; each key has an env-var override that wins.

| Key | Env var | Default |
| --- | --- | --- |
| `app_repo` | `APP_REPO` | none; path, relative to `repos_root` or absolute |
| `rules_repo` | `RULES_REPO` | none; same |
| `compose_file` | `APP_COMPOSE_FILE` | `docker/docker-compose.yml` (relative to app repo) |
| `compose_project` | `APP_COMPOSE_PROJECT` | compose's own default |
| `rules_template` | `RULES_TEMPLATE` | `modules/shared/dynatrace/main.tf` |
| `key_attrs` | `KEY_ATTRS` | `correlationId` (comma list shown on each log line) |

Report-only env vars: `GRAFANA_URL` (default `http://localhost:3000`), `EMAIL_ENV` (default `stg`),
`TENANT_NAME` (shown in the email title).

## Inputs to confirm with the user

1. Rules source: `main` or a rules-repo PR number.
2. Scenarios to run, each with its expected alert (or `none`).
3. Output dir. Default: `tasks/<TICKET>/<REPO>/alert-preview/` (gitignored).

## Workflow

```
S=.github/skills/dynatrace-alert-preview/scripts
OUT=tasks/<TICKET>/<REPO>/alert-preview
```

1. Check the stack: curl your app's health endpoint and `curl -sf localhost:3000/api/health`. If
   down, ask the user to start the app stack.
2. `bash $S/capture.sh on $OUT`. Tell the user it recreates otel-lgtm and wipes local Grafana data.
3. Run each scenario (recipe template in [SCENARIOS.md](SCENARIOS.md)). Append one row per scenario
   to `$OUT/scenarios.tsv`, tab-separated: `label`, a unique needle such as the `orderId`, and the
   expected error names (comma-separated) or `none`.
4. Wait until the last scenario's logs land: `grep -c <needle> $OUT/otlp-logs.json`. Retries with
   backoff can take a minute.
5. `bash $S/preview.sh $OUT <main|PR>`. It exits 1 when any scenario's alerts differ from the expectation.
6. Open the report for review: `npx -y lavish-axi $OUT/report.html`, then `npx -y lavish-axi poll $OUT/report.html`.
   Act on the feedback, re-run step 5, and reply in Lavish.
7. Clean up: `bash $S/capture.sh off`, and delete any WireMock mappings you added.

## Reading the report

- One card per scenario: PASS/FAIL against the expectation, the rendered Davis event, the alert
  email it would produce, the logs from that trace, and Logs/Trace links into local Grafana.
- Email: subject, body template and delay come from the rules repo at the chosen ref. Custom
  property lines are inferred; compare with one real email from your tenant.
- `unresolved placeholder`: the record lacks the field, so Dynatrace shows the literal `{field}`.
- `ERROR logged, no alert`: an ERROR with no matching rule in the same trace. Usually fine when a
  sibling log already alerts. Otherwise it is an alerting gap.
- Rule coverage lists the rules no scenario exercised.

## Limits

Not simulated: Davis problem merging and dedup, `dt.*` enrichment, metric and span tiles, and DQL
dashboards. Check those read-only on a tenant after deploy. Matchers support only
`matchesValue`/`matchesPhrase` joined by `and`. `build_rules.py` stops if the davis template in
`rules_template` changes; update its `TEMPLATE_LINES` to match before trusting results.
