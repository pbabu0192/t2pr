# Recording an external system

When a ticket needs the contract of a system outside our repos, and no `external/<name>.md` exists,
write one. Scope it by who owns the system, not by the ticket that prompted it; a contract called
from several repos is not epic material.

Open it with a header giving the system, which repos call it, the source, the date pulled, the
owner, and how to regenerate it. Rebuild from the source rather than patching endpoints by hand; a
partly updated map is worse than a known-stale one, because nothing shows which half is current.

Keep judgement out of it. When working through a contract teaches something that outlives it, for
example that an endpoint is an upsert so retries are safe, put that line in `knowledge/` and leave
the map as a record of what the contract says today.
