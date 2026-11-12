---
topic: Validation and mapping at contract boundaries
---

# Validation and mapping

Applies to any ticket moving data between an upstream source, a partner API and a downstream system.

Use `technologies/dependencies.md` to distinguish the actual mapper/validator and CSV/XML tooling.
Load relevant contrasts from `technologies/dependency-examples.md` before adding parsing logic.

## Reject at the inbound boundary

Validate the inbound message before mapping or calling downstream. Bad contract data must not become
a partial downstream update. Log the rejected fields and do not make the outbound call.

## Never silently correct business data

Do not truncate, default, uppercase or coerce a value to make an outbound call pass. Silent
correction hides an upstream contract break and writes false downstream data that someone has to
reconcile later.

If a value does not fit the target contract, that is a business event. Surface it.

## Mandatory and advisory failures are different

- **Mandatory** field missing or malformed: reject, do not send.
- **Advisory** field missing or over-length: log it and still send.

Only the contract decides which is which. Do not promote an advisory rule to a reject because it is
easier to implement.

Keep **presence checks separate from format checks**. A pattern rule does not catch null, and
"missing" and "malformed" need different diagnostics for whoever debugs it.

## A String field is not a type check

With micronaut-serde-jackson 2.16.2, a `String` boundary field takes a JSON number or boolean as
text and unwraps a single-element array; an object or multi-element array fails parsing, so the
failure lands in phase=parse with no business key. Validate the text format with `@Pattern`.

## Bean validation means fail-fast here

Bean validation annotations reject the message. If the rule is "warn and still send", do not express
it as bean validation. Validation groups technically work but confuse the next reader.

## Similar field names are traps

For every external field, record which category it is: source identity, outbound identity, business
quantity, display code, or custom pass-through.

Two fields that look interchangeable usually are not. Watch for:

- A target system that **prioritises one field over another** when both are populated. Sending both
  "for compatibility" means the old one silently wins.
- Two quantity fields that agree only in the happy path.
- An outbound line ordinal that must be positional, because source line numbers can repeat when one
  message spans several upstream orders.

Confirm the consuming system actually *uses* the field, not merely that its schema accepts it. A
schema-valid payload can still fail the business outcome.

## Map semantics, never encodings

Source and target can use different encodings for the same concept. Write a source-to-target meaning
table. Case conversion and string cleanup are not contract mappings, and a passthrough that happens
to parse is not a passthrough that is correct.

## Author fixtures from the downstream contract

Expected-payload fixtures must be written from what the target expects, not copied from the source
message. A fixture derived from the input cannot fail when target semantics drift, which is exactly
when you need it to.

Prefer real payloads and the primary contract over integration docs and cleaned-up sample files.
Docs drift; payloads show current truth.

## Moving a field is safer than duplicating it

When migrating to a different target field, remove the old one rather than populating both. Leaving
the old field nullable "for safety" is what lets a priority rule keep using it.

## A fix does not repair emitted data

A mapping bug fix stops future bad messages. Already-sent wrong data stays wrong. Decide explicitly
whether affected records get resent, and get that decision from the BA rather than assuming.
Backfill changes load, semantics and support expectations, so "send it correctly from now on" is a
different decision from "repair history".
