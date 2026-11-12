# {{TICKET}} - {{TITLE}}

## Outcome

## Acceptance criteria

## Context and comments

## In scope

## Out of scope

## Dependencies

## Stakeholders

## Ambiguities

## Triage

Fast-track eligible only if every row below is Yes, each backed by a checkable citation — file/line,
an exact command and its output, or a named test. A sentence of reasoning is not evidence; a row
without a citation counts as No. Any No means run Recon and Grill as normal.

| Criterion | Yes/No | Evidence (file/line, command + output, or test name) |
| --- | --- | --- |
| Acceptance criteria already unambiguous | | Quote the exact acceptance-criteria text |
| Change location named or found with one grep | | The grep command run and its output |
| No new failure path, dependency, cross-repo impact or infra/CI change | | File/line of the current code at the change site, plus the check that ruled out other callers (e.g. repo-wide grep for the symbol, or the `CONTEXT.md`/`external/*.md` consulted) |
| Verifiable by an existing or trivially-added test | | Name and file/line of the test, or the exact assertion to add |
| Doesn't touch the always-gate list (auth, secrets, main-branch CI/CD, data deletion, cross-repo) | | The file path(s) the change touches |

## Sources

