---
topic: Domain glossary
why_here: Internal, vendor and downstream names for the same thing differ. Mixing them causes wrong seams and wrong mappings.
---

# Domain glossary

Several vocabularies usually collide in one estate: internal business terms, vendor/partner terms,
and downstream-system (ERP, WMS, OMS) terms. Name things by which contract they belong to. Do not
blur them, and do not rename across a boundary to make them look consistent.

## Purpose

Stop agents mapping the wrong field, picking the wrong seam, or treating two look-alike terms as
one. Add a term only when confusing it has caused, or would cause, a wrong decision. The owning
repo's own `GLOSSARY.md`/`CONTEXT.md` wins for how its code uses a term.

## How to add a term

- One bold term per line or short paragraph: what it means, which contract owns it, what it is
  often confused with.
- Say which side of a boundary uses the name. Keep vendor names at the adapter.
- Note traps: two fields that agree only in the happy path, one word with two meanings across
  teams, an identifier that must already exist in the target environment.
- Cite the source (contract, schema, repo path) when the meaning decides a mapping.
- Keep the `## ` sections below; add new sections only for a new vocabulary group.

## Core terms

Add lines here when a business term needs a fixed meaning across tickets.

**Order (EXAMPLE)** — internal unit of a customer purchase. The partner API calls it a
"consignment"; keep `order` in internal packages and `consignment` in the adapter.

## Quantities

**`requestedQty` vs `availableQty` (EXAMPLE)** — quantity asked for now vs quantity still eligible.
They match only in the happy path; treating them as one field is a mapping bug.

## Identifiers

**`lineNumber` (EXAMPLE)** — outbound line ordinal, derived from position in the flattened outbound
list, not copied from the source line number, because lines from different source records can
repeat line numbers. Carry the source line number separately.

## Upstream and downstream systems

Add lines here naming each system, what it sends or receives, and over which transport.

## Ways of working

**Steel thread** — a thin end-to-end slice proving fetch, map and publish work, deliberately leaving
hardening and edge cases for later. What is left out is a decision, so record it.

**Fixture** — packaged source-like payload driving the real mapper, used to exercise a flow before
the upstream exists. Always temporary, always marked with its removal condition.
