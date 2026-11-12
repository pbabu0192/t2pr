---
topic: Dynatrace
---

# Dynatrace

Observability platform. Assumes dashboards, log pipelines and alerting are Terraform-managed in an
observability repo using the `dynatrace-oss/dynatrace` Terraform provider. Detail below is general
Dynatrace practice, checked against docs.dynatrace.com. Add your own repo and tenant facts as
Records lines in the relevant section.

## Repo boundary

Dynatrace config and Azure resource creation are split by **provider, not by the word
"observability"**. The Dynatrace repo declares no `azurerm` and creates no Azure resources; the
infrastructure repo owns the Log Analytics workspace and Application Insights that feed Dynatrace.
Get this wrong and you'll go looking for a dashboard resource in the wrong repo.

**Stay out of environment-wide singletons.** Some Dynatrace config — dynamic log routing
(`dynatrace_openpipeline_v2_logs_routing`) chief among them — is one shared table across every
team, and the Terraform resource **overwrites the whole table on apply**. The provider's own docs
warn: "Deploying an OpenPipeline routing configuration will overwrite the existing one of the same
kind... Ensure all routing configurations of the same kind are defined within a single Terraform or
Monaco configuration to prevent data loss." Own resources scoped to your own objects; leave
singletons to whoever owns the single source of truth for that table.
(https://github.com/dynatrace-oss/terraform-provider-dynatrace/blob/main/docs/resources/openpipeline_v2_logs_routing.md)

## Dashboards: platform, not classic

Dynatrace has two dashboard generations. **Classic dashboards** (`dynatrace_dashboard` /
`dynatrace_json_dashboard`) predate Grail/DQL and cannot query it. **Platform dashboards**
(`dynatrace_document`, `type = "dashboard"`) are Document Store JSON built on DQL query tiles —
this is the current recommended path for ongoing monitoring and the only one that works against
Grail data. If a dashboard resource in a `.tf` file is a `dynatrace_dashboard`, check whether it
even can show the query you're adding before spending time on it.
(https://docs.dynatrace.com/docs/analyze-explore-automate/dashboards-and-notebooks/dashboards-new,
https://docs.dynatrace.com/docs/analyze-explore-automate/dashboards-classic)

Structural rules that bite if skipped:
- Tile IDs in `content.tiles` must match IDs in `content.layouts`, or the tile silently doesn't render.
- Grid is 24 units wide (24 = full row, 12 = half, 6 = quarter).
- **When updating a deployed dashboard, download the live JSON first** (`dtctl get dashboard <id>
  -o json --plain`), edit that, then redeploy it. Reconstructing JSON from scratch, or hand-writing
  an `id`, silently overwrites any edit a human made in the UI since the last apply.
- Fixed series/category colours: `visualizationSettings.coloring.colorRules: [{colorMode:"custom-color",
  comparator:"= *value*", field:"DT.name", type:"string", value, customColor:"#hex"}]` on barChart and
  categoricalBarChart; `= *value*` is substring, so `Failed` colours `Failed: …`; barChart with `by`
  stacks by default — UI export + upload [fact] (checked 2026-11-04)

A common layout: one dashboard module per integration, JSON in `dashboards/*.json` or
`*.json.tftpl`. Renaming a queried service or metric name breaks the chart
with no error — see `knowledge/observability.md` for that failure mode, not repeated here.

## Log pipelines and Grail buckets (OpenPipeline)

Ingestion flows: ingest source → routing (matcher conditions) → pipeline (ordered processors —
parsing, metric extraction, storage) → Grail bucket. Two practices worth carrying into any new
pipeline:

- Keep buckets roughly 2-3TB/day for query performance; route to dedicated buckets rather than
  leaving everything in `default_logs`, which is meant as an unmanaged playground, not a
  destination.
  (https://docs.dynatrace.com/docs/analyze-explore-automate/logs/lma-best-practices)
- An identity a downstream system binds to (bucket `name`, pipeline `custom_id`) should not move
  once something else depends on it by that identity.

**A genuine gotcha**: when an ops-owned dynamic route binds to a pipeline by `custom_id`, and the
pipeline writes to a bucket by `name`, renaming either forces a destroy-and-recreate that orphans
the route and breaks log delivery silently. Guarding both with `lifecycle { prevent_destroy = true }`
is a sound local choice. No Dynatrace or provider doc recommends `prevent_destroy` generally; it is
a guard for a real identity-binding risk. If you add a new identity-bound resource, consider the
same guard rather than assuming Terraform will warn you.

**Spans are short-lived; logs are not.** Spans usually land in the built-in `default_spans` bucket,
which can't be edited; the Dynatrace default is 10 days against 35 for logs. Anything that must be
looked up after about a week, such as a business reference or audit trail, goes on a log line, not
a span attribute. Check before relying on either:
`fetch dt.system.buckets | fields name, dt.system.table, retention_days`.
(https://docs.dynatrace.com/docs/platform/grail/organize-data)

**A long `fetch spans` that returns 0 may be truncated, not empty.** Past the 500 GB scan limit the
result is partial; dtctl flags it, a notebook is easy to miss. Pin `bucket:"default_spans"` or
narrow the window and re-run before trusting a 0.

## Alerting: metric first, log content-match as fallback

Dynatrace's own guidance ranks three alerting strategies: metric-based custom alerts with
thresholds (checked every minute, recommended when a threshold is meaningful), event-based alerts
from logs (no threshold, near-real-time, suited to sparse patterns), and raw DQL-query alerts,
which docs explicitly call "not typically recommended as the primary alerting strategy... can serve
as a fallback."
(https://docs.dynatrace.com/docs/analyze-explore-automate/logs/alerting-on-logs)

**Follow the consuming resource, not an old log-only description.** A tenant can use both metric
events and log-event extraction. Check the current module and emitted telemetry before deciding
whether a new alert is a config-only change.

- Matching event identifiers (`event.name`, `event.type`, `dt.source_entity`) refresh one event; inactivity timeout closes events, while merging distinct events into a problem is a separate control; neither one email per line nor one problem per arbitrary burst follows — https://docs.dynatrace.com/docs/semantic-dictionary/model/davis#davis-event-reports; https://docs.dynatrace.com/docs/analyze-explore-automate/alerting-and-notifications-classic/problem-notifications [fact] (checked 2026-11-04)
- Native Dynatrace PagerDuty notifications document the integration key, but not a cross-notification dedup key; PagerDuty Events API v2 deduplicates only on matching `dedup_key` and `routing_key`. Do not infer one incident/page from shared service config; verify live or use one paging route per problem — https://docs.dynatrace.com/docs/analyze-explore-automate/alerting-and-notifications-classic/problem-notifications/pagerduty-integration; https://docs.pagerduty.com/developer/send-alert-event#alert-de-duplication [fact] (checked 2026-11-05)
- No dedicated Terraform attribute does not mean no capability: provider 1.107.0 exposes generic Davis event-template key/value properties; inspect supported event metadata before adding custom alerting logic; backend acceptance remains a separate check — https://github.com/dynatrace-oss/terraform-provider-dynatrace/blob/v1.107.0/docs/resources/openpipeline_v2_logs_pipelines.md#L2736-L2760; https://docs.dynatrace.com/docs/semantic-dictionary/model/davis#davis-event-report-config-fields [fact] (checked 2026-11-04)

**Management zones scope everything else** — dashboards, alerting profiles — to a set of tagged
entities, e.g. Azure resources tagged with both an application-ID tag and a project tag, or
`entity_type = "SERVICE"` names beginning with a repo prefix. A resource missing a required tag drops out of scope entirely while looking otherwise healthy — check tags before
assuming the zone's rule logic is wrong.

`dynatrace_management_zone` is deprecated in favour of `dynatrace_management_zone_v2`; use `_v2` for new config.
(https://github.com/dynatrace-oss/terraform-provider-dynatrace/blob/main/docs/resources/management_zone.md)

**Two severity vocabularies coexist, and that's expected, not a bug.** The Terraform
`dynatrace_alerting` resource still takes the classic severity enum (`AVAILABILITY`, `ERRORS`,
`PERFORMANCE`, `RESOURCE_CONTENTION`, `CUSTOM_ALERT`, `MONITORING_UNAVAILABLE`) because that's the
schema the resource wraps. Dynatrace's current platform-wide standard is a numeric 1-5 scale
(1 Critical, ... 5 Informational), inherited upward by grouped events and never downgraded once
escalated. Seeing the old enum in a `.tf` file doesn't mean the config is stale; it means you're
looking at that specific resource's API shape.
(https://docs.dynatrace.com/docs/analyze-explore-automate/alerting-and-notifications/standardized-event-severity)

## DQL — the query layer under dashboards, alerts and ad hoc investigation

Chains commands with `|`. Core verbs: `fetch` loads a data source (e.g. `fetch logs`); `filter`/
`filterOut` keep or drop records by condition; `fields` selects/renames/reorders; `sort` orders
records; `summarize` groups and aggregates; `timeseries`/`makeTimeseries` build a time series from
metrics or streamed records.
(https://docs.dynatrace.com/docs/platform/grail/dynatrace-query-language/dql-guide)

Don't relearn DQL syntax by trial and error against a live query. Check whether the observability
repo already carries a DQL reference or query-writing agent skills (e.g. Dynatrace's published
`dt-dql-essentials`, `dt-app-dashboards`, `dt-obs-logs`) and read those first; this page is
judgement, not a DQL manual.

- Keep `dtctl` contexts for shared environments read-only (`apply` safety-blocked; upload test dashboards via the UI); narrow the timeframe, since a 10-day
  `dt.davis.problems` query can scan >10 GB — `dtctl config get-contexts` [fact] (checked 2026-11-01)
- Check whether a flow has traffic via metric `timeseries` (calls by operation/outcome, filter `service.name`), not logs; `contains(content, …)` over 72h can hit the 500 GB scan cap — `dtctl --context <ctx> query` [fact] (checked 2026-11-03)
- DPL: parse Kafka offsets with `LONG:offset`; `INT` is signed 32-bit and past 2^31 the whole pattern fails, dropping every field — https://docs.dynatrace.com/docs/platform/grail/dynatrace-pattern-language/log-processing-numeric [fact] (checked 2026-11-04)
- Tiles disagree on counts: `timeseries interval:1d` widens the window to whole UTC days, `scalar:true` keeps the exact window, so two tiles over the same data can show 2 vs 4 [fact] (checked 2026-11-12)

## Where to look next

- The observability repo's own `CONTEXT.md`/README — domain glossary and repo boundary.
- The observability repo's shared Dynatrace module — the actual pipeline, bucket, management zone
  and alerting Terraform.
- `knowledge/observability.md` — cross-cutting logging/alerting judgement that applies whether or
  not Dynatrace is the backend.
