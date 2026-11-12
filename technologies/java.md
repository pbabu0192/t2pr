---
topic: Java and code conventions
---

# Java

## Architecture rules are enforced, not advisory

Two rules are enforced by an ArchUnit/Taikai test. They fail the build, so know them before writing
code:

- **No `org.junit.jupiter.api.Assertions`.** Use AssertJ, and AssertJ-Vavr for Vavr types.
- **`@LogPayloads` is restricted to an explicit allow-list of `@Client` interfaces.** OAuth token
  clients are deliberately excluded, because their form body carries `client_id` and
  `client_secret`. Adding a client to that list is a security decision, not a formatting change.

Changing either rule is a discussion, not a quiet edit to the test.

## Formatting

Spotless runs with `ratchetFrom`, so it only formats what your branch actually changed. Do not
reformat untouched files to tidy a diff — it destroys reviewability and blame.

## Wrappers and abstractions

Keep a wrapper only when it adds behaviour, validation, transformation, policy, or a genuinely
useful domain name. A method that only forwards arguments or calls a constructor should be inlined.

Do not introduce an internal model that is an isomorphic copy of an external one. A middle layer
earns its place when it hides real rules or converges several contracts, not to feel decoupled. For
a single producer, single consumer, one-to-one mapping, it is pure cost.

Keep transport quirks at the edge until a second caller appears. An envelope conversion with one
caller belongs in the trigger, not in a prematurely extracted class named after someone else's
protocol.

## Naming across contracts

Several vocabularies coexist: internal business terms, vendor/partner terms and downstream-system
terms. Name a type by the contract it belongs to, and keep vendor terms at the adapter. Do not rename across a boundary to make them look
consistent. See `knowledge/glossary.md`.

## Comments

Comment the non-obvious reason or constraint, in one short line. No comments restating the code, and
no ticket numbers anywhere in source, config descriptions or comments.
