# Proof catalog

Pick the strongest proof feasible for each claim. Prefer reusing the repo's own harness (CI commands, compose files, testcontainers, fixtures) over building a new one. Each row runs strongest → weakest. Stop at the first you can actually run.

**Universal rules**
- A proof must be able to fail. Run it on base too (VERIFIER step 5.3).
- Show the decisive output, not "tests passed": the assertion, the log line, the HTTP status, the rendered value.
- Static checks (parse, lint, schema-validate) are SUPPORTED-grade at best for behaviour claims. They are fine as PROVEN for "this file is valid".
- Never write to shared systems. Read-only queries against shared **non-prod** environments are allowed (VERIFIER.md, Boundaries). Production is never touched. Prefer local, ephemeral, containerised proof when it is equally strong.

## Code behaviour

| Change | Proof |
|---|---|
| Pure logic / function | Unit test over the claimed inputs plus boundaries, using the repo's test framework. Property-based test if the repo already uses one |
| Bug fix | Regression test reproducing the original bug: fails on base, passes on head |
| Refactor (no behaviour change) | Repo suite green on both. For untested code, write characterisation tests on base and run them unchanged on head |
| HTTP/gRPC endpoint | Start the service locally (repo's run script/compose), hit it with curl/grpcurl or an integration test. Status, body, headers, error cases |
| API contract change | Diff the OpenAPI/proto/GraphQL schema base vs head (`oasdiff`, `buf breaking`, `graphql-inspector`). Run an old client fixture against head |
| DB query / repository | Integration test against an ephemeral DB (testcontainers or `docker run` of the repo's DB engine/version) with seeded data |
| Migration / schema | Apply on an ephemeral DB seeded with base-shape data: up, verify data, down if supported, up again. Check lock behaviour for large-table DDL from the engine's docs |
| Message producer/consumer (Kafka, SQS, RabbitMQ…) | Embedded broker or testcontainer: produce → consume → assert payload, key, headers, idempotency on redelivery, poison message handling |
| Scheduled job / time-based | Inject a clock. Run across the boundary (midnight, DST, month-end, leap day) |
| Concurrency | Stress loop (N threads × M iterations), language race detector (`go test -race`, TSAN, `jcstress`), repeated runs to shake out flakes |
| Retry / timeout / circuit breaker | Fake dependency that fails, hangs, or is slow (WireMock, toxiproxy, a stub server). Assert attempts, backoff, final outcome |
| Error handling | Force each dependency's failure. Assert what the caller sees and that nothing is swallowed |
| Performance claim | Benchmark on base and head with the same input (JMH, `pytest-benchmark`, `hyperfine`, `go test -bench`). Report both numbers and variance |
| Security fix | Exploit repro (the malicious input) succeeds on base, is blocked on head |
| Dependency upgrade | Full suite on head. Read the changelog between versions for breaking changes, and grep for the APIs they touch. Lockfile diff for unexpected transitive changes |
| Deletion / rename / move | Grep every reference (code, config, docs, CI, IaC, dashboards). Build and full test on head |
| Feature flag | Run the path with the flag on and off. Default value proven from config |

## Observability

| Change | Proof |
|---|---|
| New/changed log line | Test capturing log output with the repo's mechanism (Logback `ListAppender`, `caplog`, `pino` destination, `zap/observer`, `testing/slogtest`…). Assert level, message, structured fields, correlation ID present. Assert no secrets/PII in the fields. Optionally run the app and grep the real output |
| New metric | Run locally, scrape `/metrics` (or the exporter's endpoint) after triggering the path. Assert name, type, labels, value change. Check label cardinality is bounded |
| Trace / span | In-memory span exporter in a test (OpenTelemetry `InMemorySpanExporter`). Assert span name, parent, attributes, error status |
| Grafana dashboard JSON | Validate JSON and datasource UIDs. Then `docker run grafana/grafana` with the dashboard and a datasource provisioned (local Prometheus/Loki seeded by running the app or by a fixture), load it via `/api/dashboards/uid/<uid>`, run each panel's query through `/api/ds/query`, and assert non-empty, correctly-shaped results. Check every metric/label/log field the queries reference actually exists in the code |
| Prometheus alert / recording rule | `promtool check rules` plus `promtool test rules` with a series fixture that should and should not fire |
| Loki / LogQL query | Push fixture lines to a local Loki and run the query. Assert parsed fields match what the code emits |
| Hosted backends (Dynatrace, Datadog, New Relic, Azure Monitor/App Insights, Splunk…) | Check every metric, log field, attribute, and service name the query (DQL, KQL, NRQL, SPL…) references actually exists in the code, with matching names, units, and types. Validate against the provider's schema or Terraform provider plan. Run the query read-only in a non-prod tenant where you have access. Firing behaviour is UNPROVEN: give the steps to check it in a sandbox tenant |
| Supportability of a failure path | Force the failure in a probe, capture all telemetry, and check detect / locate / diagnose (`BREAKPOINTS.md`, operability detail). The captured output showing a missing line or field is the proof |
| Dashboard/alert in a related repo still works | Run the query from the related repo against telemetry captured on base and head (local Prometheus/Loki/Grafana). Data on base, none or wrong on head = breakage. Hosted-only backend: reference match + UNPROVEN live check |
| Health check / readiness | Start the app and hit the endpoint in healthy and dependency-down states |

## Infrastructure and delivery

| Change | Proof |
|---|---|
| Terraform | `terraform fmt -check`, `validate`, `tflint`, then `plan` against a local backend with mocked providers, or `terraform test`. Read the plan for replacements of stateful resources |
| Bicep / ARM | `az bicep build`, linter. `what-if` only with a sandbox subscription, else UNPROVEN with steps |
| Kubernetes manifests | `kubeconform` against the cluster version. Apply to `kind`/`k3d` and wait for rollout and readiness |
| Helm chart | `helm lint`, `helm template` → `kubeconform`. Install into `kind` with each values file the change affects |
| Dockerfile | Build, run, hit the health endpoint. Check user is non-root, size vs base, `hadolint` |
| docker-compose | `docker compose config`, then `up` and check each service becomes healthy |
| CI workflow | `actionlint` / `gitlab-ci-lint`. Run locally with `act` where feasible. Otherwise trace each changed step and mark UNPROVEN |
| Shell script | `shellcheck`. `bats` tests or run against a temp dir fixture covering failure paths (`set -euo pipefail` behaviour) |
| Config / env vars | Load the app with the new config. Assert it's read, defaulted, and validated. Missing/invalid value fails fast with a clear message |

## Frontend and content

| Change | Proof |
|---|---|
| UI behaviour | Playwright/Cypress test (or the repo's tool) driving the real page: click, type, assert DOM and network |
| Visual / CSS | Serve locally, take headless screenshots at mobile and desktop widths, light and dark theme if the repo has one. Compare base vs head |
| Accessibility | `axe` via Playwright on the changed pages. Keyboard-only walk of the changed flow |
| Static site / HTML | Serve locally. Check links, assets, and console errors with a headless browser. Validate HTML |
| Copy / docs | Every command and code sample in the changed docs is actually run |
| SEO / meta / sitemap | Fetch the served page and assert the tags. Validate `sitemap.xml`/`robots.txt` |

## Data and AI

| Change | Proof |
|---|---|
| Data pipeline / ETL | Run on a small fixture dataset. Assert output rows, schema, null handling, duplicates, idempotent re-run |
| SQL analytics / dbt | `dbt build` on a local warehouse (DuckDB adapter) with seeds. dbt tests |
| LLM prompt / agent behaviour | A small eval set (5–20 cases incl. adversarial) run on base and head prompts. Report pass counts both sides |
| ML model change | Fixed evaluation set, metric on base vs head, seed fixed |

## When nothing fits

Build the smallest experiment that would fail if the claim were false. If that's impossible locally, the claim is UNPROVEN: write the exact steps, environment, and expected observation a human would use.
