# Backend domain

Additions to the standards files, not replacements.

## Backend

**Service boundaries**
- Does this change put logic in the right service? Cross-service chattiness, a synchronous call chain that should be an event, or a shared database between services are findings.
- Distributed transaction attempted across services without a saga or compensating action.
- Shared library change that forces every consumer to redeploy in lockstep.

**HTTP / RPC surface**
- Request validation at the edge, with size limits on body, headers, and any collection field.
- Authorisation on every new route (see §Security). Public-by-default routing is a Blocker.
- Response shape stable and paginated; no unbounded collection in a response.
- Correct status codes and idempotent semantics for `PUT`/`DELETE`; `POST` retry story stated.

**Messaging and jobs**
- At-least-once assumed unless proven otherwise — consumers idempotent.
- Ordering assumptions stated and actually guaranteed by the partition/queue key.
- Consumer failure path: retry policy, dead-letter destination, alerting.
- Scheduled jobs: overlap prevention, missed-run behaviour, timezone of the schedule, and behaviour when the job outlives its interval.
- Long-running work not performed inline in a request; no unbounded batch size.

**Data layer** — everything in `standards/reliability.md` §Data applies with full weight here. Pay particular attention to transaction boundary width, N+1, and migration safety on a deployed system.

**Multi-tenancy and identity** — tenant scoping on every query, identity derived server-side from the verified token and never from a request field.

**Deployment coupling** — can this be deployed independently of its consumers and of the database migration? If not, the ordering requirement must be stated in the change.

---

