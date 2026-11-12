# Ticket templates

Pick the shape that matches the work item type. `Task` uses the `Story` shape. Each section label
becomes an ADF heading in Jira or a `##` heading in GitHub; see the adapter file.

## Summary

Use a short outcome-focused title. Describe the user or business result, not the implementation.

## Description

```text
Context

<Why this work is needed, what happens today, and who is affected.>

What changes

<Describe the expected behaviour or outcome in business language.>

Acceptance criteria

Scenario 1: <meaningful behaviour>

Given <starting condition>
When <action or event>
Then <observable outcome>

Scenario 2: <meaningful edge or failure case>

Given <starting condition>
When <action or event>
Then <observable outcome>

Out of scope

<Explicit exclusions that prevent scope ambiguity.>
```

## Bug

```text
Context

<What is broken, when it started, and the business impact.>

Steps to reproduce

1. <step>
2. <step>

Expected

<What should happen.>

Actual

<What happens now. Give the evidence: environment, correlation id, log query or failing record.>

Scope

<Whether the fix also covers replay or backfill of records already affected.>
```

## Spike

```text
Question

<The single question this spike answers.>

Why it matters

<The decision that stays blocked until it is answered.>

Timebox

<Days of effort, and the date the answer is needed.>

Done when

<The artefact produced, and where it will be written. A recommendation, a comparison or a
prototype.>

Out of scope

<State that no production behaviour changes.>
```

## Subtask

```text
Parent

<Parent key, and which of its acceptance criteria this slice satisfies.>

What changes

<One slice of the parent, in business language.>

Done when

<The observable outcome, or the parent criterion this contributes to.>
```

## Writing rules

- BA perspective, usable by QA and developers.
- Acceptance criteria describe observable behaviour and include only meaningful scenarios.
- Use the canonical terms from `knowledge/glossary.md`.
- Include technical detail only when the user asks for it or it is part of the contract being tested.
- Preserve unknowns as open questions; do not invent decisions.
- Read the target epic and its recent children for vocabulary, naming and parent context. Do not
  copy their structure. Most carry no description or unstructured prose, so copying lowers quality.
  Use the shape above.

