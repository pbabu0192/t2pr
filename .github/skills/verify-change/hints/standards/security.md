# Security standards

Language-neutral — translate each item into the idiom of the detected stack before judging it.

**Two binding rules:** (1) a documented repo standard beats anything here — suppress what the repo deliberately endorses; (2) never report what tooling already enforces.

## Security

- **Injection** — every interpolated value reaching SQL, shell, LDAP, XPath, template engines, or a NoSQL query. Parameterised, or a finding.
- **Output encoding** — untrusted data rendered into HTML/JS/URL/CSV contexts encoded for *that* context.
- **Authentication** — no auth bypass path; token verification includes signature, expiry, issuer, and audience; no algorithm confusion; sessions invalidated on logout and privilege change.
- **Authorisation** — checked per resource, server-side, on every mutating path. Object-level checks present (no IDOR via a guessable id). Absent authorisation on a new endpoint is a Blocker.
- **Secrets** — nothing hardcoded, nothing in version control, nothing in logs or error responses, nothing in client-visible bundles or config.
- **Crypto** — vetted library, no home-rolled primitives, no weak/deprecated algorithms or modes, random from a CSPRNG, salted adaptive password hashing, IV/nonce never reused.
- **Transport** — TLS enforced, certificate validation never disabled, no downgrade path.
- **Deserialization and parsing** — no untrusted deserialization into arbitrary types, XXE disabled, archive/zip extraction path-traversal-safe, size limits on all parsed input.
- **SSRF and path traversal** — user-controlled URLs and file paths validated against an allowlist, not a denylist; no unvalidated redirects.
- **Access control on files and storage** — no world-readable buckets or overly broad grants introduced.
- **Rate limiting and abuse** — expensive or authentication endpoints protected; no unbounded resource consumption per caller.
- **Dependencies** — new dependency justified, actively maintained, no known critical advisory, version pinned, integrity/lockfile updated.
- **Sensitive data handling** — PII and credentials not logged, minimised in responses, encrypted at rest where required, retention considered.
- **Multi-tenancy** — every query scoped by tenant; a missing tenant predicate is a Blocker.

