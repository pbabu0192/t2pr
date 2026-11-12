# Epic context

One pack per epic: background a whole run of tickets shares, gathered once and reused. Start with
the relevant `context.md`; load its `evidence.md` only for the claims or gaps needed. Application
repositories remain authoritative for implementation.

## Building a pack

Follow `ticket-workflow` `EPIC.md`: copy `templates/epic.md` to `epics/<EPIC>/context.md`, gather the
epic and its children from the tracker, record every source with where it lives, date pulled and
owner, carry decisions forward and give every open question an owner or park it. Pasted documents,
exports and diagrams sit beside `context.md`; it indexes them. `evidence.md` holds coverage,
contract sources, ticket changes that matter, implementation/PR evidence and remaining gaps.

Each pack's **High-level flow and code learnings** separates implemented behaviour from intended
routes with no established implementation. Implemented does not mean deployed, accepted or no
longer changing. [PROJ-10](PROJ-10/context.md) is a placeholder example of the shape; delete it
once a real pack exists.

## Index

Add one row per pack. Zero children means the tracker has not decomposed the epic, not that no
related code or work exists.

| Epic | Business boundary | Tracker state | Direct children | Further descendants |
|---|---|---|---:|---:|

## Refresh

Re-run the tracker query for epics, then reconcile each epic's recursive children, comment totals
and links. Refresh the affected pack when a ticket or code contradicts it, preserving the
distinction between fact, assumption, existing decision and open question. Update the row and its
date rather than appending a correction further down. For a code refresh, compare the pinned
revision with current main and inspect the affected flow only; do not relabel old ticket states as
current or turn a pack into a class-by-class code map.
