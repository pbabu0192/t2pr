# Workbench index

Flat lookup so an agent can load only what a ticket needs.

For parent-epic context, use [the epic index](epics/README.md). Packs separate scope,
existing decisions, dependencies and unresolved source gaps; shared platform work is linked there.

**Precedence: the repo wins.** A repo's own `AGENTS.md`, `CONTEXT.md` and `README.md` are the source
of truth for how its code works. Nothing here describes code structure, because that goes stale
within weeks. This workbench holds judgement, rationale and lessons that do not decay.

**Load order:** this index → the `knowledge/` pages the ticket touches → the `technologies/` pages
those name → `external/` for each outside system involved → the repo page only if the repo has no
`AGENTS.md`.

**Lessons not yet promoted to a page:** `scripts/learnings.sh <keyword>` greps every closed ticket's
`learning.md`. Verifiers run it for the symbols or modules a change touches.

## Knowledge — cross-cutting lessons

| Page | Read it when |
|---|---|
| `knowledge/glossary.md` | any ticket. Domain terms and the traps where systems name the same thing differently |
| `knowledge/cross-repo-contracts.md` | a change must stay in step with another repo. Holds invariants plus the commands that check them |
| `knowledge/external-integrations.md` | calling a partner HTTP API. Failure model, OAuth, prod/non-prod routing, retries |
| `knowledge/messaging.md` | Kafka or Service Bus, debugging whether a message was consumed, or getting topic access |
| `knowledge/validation-and-mapping.md` | mapping a payload between contracts, or deciding what to reject |
| `knowledge/azure-platform.md` | RBAC, app settings, App Configuration, private endpoints, slots |
| `knowledge/observability.md` | logging, metrics, dashboards, alerts |
| `knowledge/feature-flags.md` | adding, routing or removing a feature flag |
| `knowledge/testing-and-local-dev.md` | writing tests or fixtures, or the local stack will not start |
| `knowledge/sftp-file-transfer.md` | partner SFTP file transfer into Azure Storage |
| `knowledge/visuals/kafka-topic-access.html` | explaining Kafka topic access to a person |

## Technologies — how we use them

| Page | Covers |
|---|---|
| `technologies/dependencies.md` | route a capability across the build's actual dependencies before choosing custom code; scope and version checks |
| `technologies/dependency-examples.md` | on demand after the dependency guide: avoid/prefer code contrasts, failure modes and primary sources |
| `technologies/java.md` | enforced architecture rules, formatting, wrappers, naming |
| `technologies/micronaut.md` | version-aware discovery before design; routes a task to native features and related dependencies |
| `technologies/micronaut-reference.md` | on demand after the Micronaut guide: source-linked capability survey |
| `technologies/vavr.md` | when to use `Either`/`Try`/`Option` at boundaries, and their traps |
| `technologies/gradle.md` | running builds, test tiers |
| `technologies/terraform.md` | state, environments, OIDC, validation, deliberate deviations |
| `technologies/dynatrace.md` | dashboards, log pipelines, alerting, DQL |

These pages are examples from one Java/Azure stack. Replace or add pages for your own stack.

## External systems

| Page | Read it when |
|---|---|
| `external/example-partner-api.md` | adding a page for a new external system (template) |

## Repos

Paths, branch patterns, ticket prefixes and related repos live in `repositories.local.yaml`
(copy `repositories.example.yaml`). Repos in one estate can follow different conventions; record
each repo's `branch_pattern` there rather than guessing.

| Repo | Page | Self-documents |
|---|---|---|
| example-service | `repos/example-service/CONTEXT.md` | example |

### AGENTS.md drafts

A repo without its own `AGENTS.md` can get one drafted under `repos/<name>/`, written to be lifted
into that repo root unchanged and raised as a PR. Drafts are **unreviewed**: a starting point, not
authority. See `repos/README.md`.

**When a repo gets its own `AGENTS.md`, delete the draft here.** Do not keep the two in sync — two
copies is how this rots. Shrink the `CONTEXT.md` to a pointer at the same time.

## Adding a page

A lesson earns a page only if it cost real time, will apply again on a different ticket, and is not
already in a repo's own docs. A line in an existing page has a lower bar: capture it the first time
if it would stop a future session repeating work (`AGENTS.md`, Knowledge capture). Otherwise it goes in an existing page, or nowhere. Most candidates
surface from a closed ticket's `learning.md` (`./scripts/learnings.sh` greps across all of them); a
single recurrence is a candidate, not a promotion — wait until it costs time again before writing
the page.

Pages here record the invariant and the check, never current values, because values rot. A contract
map is all current values, so it belongs in `external/` with a date on it, not here. `external/` is
versioned like `knowledge/`, not local-only, because a contract several repos share is exactly the
kind of thing colleagues should get on clone. `epics/` is versioned too, for the same reason: an
epic pack is shared across whoever works its tickets, not personal to whoever built it first.
Single-ticket material is local-only: `tasks/` and `proposals/` are gitignored.
