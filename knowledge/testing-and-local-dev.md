---
topic: Testing and local verification
---

# Testing and local verification

Use `technologies/dependencies.md` to inspect native capabilities in the existing assertion,
mocking, HTTP-stub and container libraries. Reuse the module's harness rather than copying an
example into a new one.

## Prove contracts through the production path

When the question is "will the external system accept what we send", exercise the **real mapper**.
A hand-built payload or a parallel test path proves only that the test agrees with itself.

## Keep transports real, stub only the unsafe boundary

Local end-to-end is worth having when the runtime, transport, auth and payload construction are
genuine — real broker, packaged host, real trigger, real token flow. Stub only what is unsafe or
unavailable, typically the external vendor call.

Fake more than that and it stops catching wiring bugs, which is the only thing it was good at.

## Assert the business contract, not that the pipe ran

A gate proving "a downstream call happened" misses every mapping regression. Compare the mapped body
against a golden fixture and reconcile counts against what was published upstream.

Fixtures must be authored from the downstream contract. See `validation-and-mapping.md`.

## One fixture, one rule

A fixture testing a disputed business rule should hold everything constant except that rule.
Otherwise external noise and unrelated data get mistaken for mapping truth.

## External environments need real master data

A syntactically valid identifier that the target environment has never heard of passes every mapping
test and fails the staging run. Source test identifiers from the vendor or QA data, not from
imagination.

Treat vendor non-prod as a real but unstable dependency. The same payload has returned 404, 500 and
200 on consecutive runs. Keep request, response, status and support IDs so you can tell their
flakiness from your bug.

## Make local verification one command with inspectable phases

A local integration path should be runnable by any colleague and debuggable without rerunning
everything. Separate phases (`up`, `run`, `publish`, `check`, `down`) beat one opaque script.

Local-only protocol differences belong in generated runtime artifacts, never in checked-in config,
and should fail fast if not applied.

## Temporary test surfaces

Fixture triggers that stand in for a missing upstream are useful, but:

- manual dispatch only, never automatic on branch or PR
- private and non-prod only
- routed under a clearly separate namespace, not the production API path
- marked disposable, with the removal condition written next to them

Sending test data to an external system is externally visible. It needs a deliberate operator
choice, not a surprise CI run.

## Trim before presenting

Write only tests that can fail for a real reason. Drop tests for branches that current inputs cannot
reach, and do not add app-side validation for choices already constrained by the workflow that calls
it.

Reuse existing fixtures, models and stub helpers rather than standing up new ones per test. If the
existing pattern is broken or inconsistent, say so rather than silently working around it or
silently copying it.

## Local environment

With Rancher Desktop (or another non-default Docker socket), Testcontainers-backed builds need:

```bash
DOCKER_HOST=unix://$HOME/.rd/docker.sock \
TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock \
make build
```

Without it the build fails with a confusing `DockerClientDelegate.authConfig` error that looks like
a code problem. Enabling the admin socket link is the cleaner long-term fix.

- Apple Silicon: Rancher Desktop needs `useRosetta=true` for amd64 SQL Server (Service Bus
  emulator); under qemu mssql exits 139 — `rdctl set --virtual-machine.use-rosetta=true` [fact]
  (checked 2026-09-30)

Containers shared across a class belong in `static final` fields so startup is paid once per class.
Check the parallel-execution caveat before enabling parallel test workers.

## Typical local Functions stack

Azure Functions repos commonly need the same four things before anything starts: Docker, `mkcert`
certs, Azure Functions Core Tools, and a `local.settings.json`. Some also need a package-registry
token for internal dependencies.

When startup fails, check those before reading code. The errors point somewhere else — a missing
truststore exported from `mkcert -CAROOT` surfaces as a Kafka auth failure, not a cert problem.

**Pin the Azure Functions Core Tools version the README names.** At least one repo pins it because a
newer version breaks on a librdkafka issue. On Apple silicon, some repos also need a manual gRPC
library fix.

## `-PlocalBuild=true` is a different codepath

Some repos use a `localBuild` flag that changes which source files compile. Local and production
packaging are then not the same program.

"It works locally" proves less than usual here. Verify a fix against the production path before
calling it done.

## Acceptance tests are not unit tests

Acceptance suites commonly need the compose stack up and the Functions host running, and
often an Azure login too. They are excluded from the default build for that reason. Do not add one
to the fast tier.
