# Report template

Write the report in this shape. Keep every section, heading, field label and table column exactly as written: a script copies them, whole, into the user's summary card. Write "None." where empty. Quote real output, never paraphrase it. Paths as `file:line`.

**Write in Simplified Technical English (ASD-STE100).** The card shows your words as written, never shortened, so they must be short and plain:
- One idea per sentence. At most 20 words. At most 2 sentences per field.
- Active voice, present tense. Name who does or sees what: "Support sees X", not "X is surfaced".
- Simple common words. Not: actionable, appropriately, leverage, ensure, robust, facilitate, utilise.
- One word for one thing. Use the repo's own names for its parts.

```markdown
# Verification: <target> vs <base>

**Verdict: VERIFIED | GAPS | NOT VERIFIED**
Claims: <n> proven · <n> supported · <n> unproven · <n> refuted | Defects: <n> | Missing companion changes: <n> | Surfaces touched: <n>/15 | Approach: Sound | Questionable | Wrong problem | Unnecessary: <n> | Decisions challenged: <n>
Mode: quick | full (lanes A, B, C) | quick → full (escalated: <reason>) · Model: <model> · Time: <used>/<limit> min
Independence: fresh-context sub-agent | separate session | NOT INDEPENDENT
Instructions: none | followed | partly followed: <what wasn't followed, and why>
Knowledge used: none | <pages read; lessons keywords run>
Environments touched: local only | <env>: <read-only queries run, e.g. "stg Dynatrace: 6 DQL queries (.verify/*.dql)">
Probes: saved to `<reports>/<run>-probes/` when the worktrees are removed

## Change
<what the change does, from the diff: 2 sentences. Before → after, in behaviour, not code.>

## Intent
<one-sentence restatement> (Ambiguity: <alt reading, or "none">)

## Approach: Sound | Questionable | Wrong problem
- Problem statement (written before reading the diff): <…>
- Verifier's own sketch (written before reading the diff): <…>
- Root cause vs symptom: <bug fixes: symptom reproduced on base? other paths to the same cause tried, with results; "n/a" otherwise>
- Existing mechanism / simpler alternative: <`file:line` and why it's better, or "none found">
- Verdict reasoning: <one or two lines>

## Claims
| ID | Claim | Grade | Evidence |
|---|---|---|---|
| C1 | … | PROVEN | `<command>` → exit 0 on head, exit 1 on base (`<decisive output line>`) |

## Defects (proven)
Failed claims and breakages from the sweep, including in related repos.
### D1 <title: what goes wrong, ≤10 words> — Blocker | Major | Minor
- Impact: <who sees what, and when. E.g. "Support sees only the phase. They cannot see why the replay failed.">
- Proof: <one line: the run and its decisive result. E.g. "Probe expects 'connect timed out'. The result has only the phase. The test fails.">
- Why <severity>: <one line: the consequence that sets the severity>
- Surface: <claim ID or sweep surface #>
- Where: `file:line` (or `repo:file:line`)
- Fix size: one line | small (one file) | medium (several files) | redesign
- Smallest fix: <1–2 sentences, described, not applied>
- Repro: `<exact command>` (probe at `<path in HEAD_WT>`)
- Output: <decisive lines, quoted>
- Expected: <per intent>

## Breaking-point sweep
| # | Surface | Touched? | Evidence | Result |
|---|---|---|---|---|
| 1 | Callers & callees | yes | 3 call sites (`a.py:12`, …) | ✅ all callers' tests pass on head |
| 4 | Config & environments | yes | new key `orders.maxRetries` | ⚠️ gap: missing from `helm/values-prod.yaml` |
| 8 | Security & access | no | no input, auth or exposure change in diff | — |
(all 15 rows, plus any added; start every Result with ✅, ⚠️ or ❌, or — when not touched)

## Missing companion changes
- <surface> — what's missing, where (`repo:file`), the precedent that shows it's needed, suggested update

## Scope notes
Harmless output changes for callers outside the intent's scope. "None." if none.
- `<shared unit file:line>` → `<caller file:line>`: <what its output now does differently> — Action: mention in PR | narrow the change

## Convention divergence
"None." if none.
- <new convention> at `file:line` vs `<sibling file:line>`, …: <difference> — Trade-off: <…> — Ask: <question for the author> | Deliberate: <why it's better>

## Operability
"N/A: surface #12 not touched" when it isn't.
Start the Diagnose cell with ⚠️ when a field needed to diagnose is missing.
| Failure mode | Forced by | Emitted (captured) | Detect | Locate | Diagnose: missing fields | Precedent |
|---|---|---|---|---|---|---|

## Related repos
Checked: <name@sha, …> | not checked: <reason>

## Suspected, not proven (max 3)
- <hypothesis> — settle with: <experiment>

## Unnecessary
Bullets only for unneeded code. Justifications for needed code go in prose, or nowhere.
- `file:line` — <dead | speculative | scope creep | duplicates `helper file:line`> — proof: <grep result / deleted and suite still green>

## Decisions
| Decision | Alternative | Repo precedent | Verdict |
|---|---|---|---|

## Repo fit
- ✅ Rules followed, with the rule's source file
- ⚠️ Rule broken or pattern deviation, with the rule's source or the `file:line` the change departs from

## Baseline
| Check | Base | Head |
|---|---|---|

## Time limit reached
Items not checked because the time limit ran out, each graded UNPROVEN. "None." if the limit wasn't reached.

## Unproven: how a human can verify
One item per UNPROVEN claim (and per SUPPORTED claim where PROVEN was feasible), plus any other check worth a human's time.
1. (C<n>) Check: <where and how, 1–2 sentences>. Expect: <what the human sees if it works>.

## Probes to adopt
- `<path in HEAD_WT>` — proves C<n>; follows `<sibling test it was modelled on>`
```

**Severity** comes from consequence: Blocker = wrong behaviour, data loss, breach, or outage if merged. Major = real risk or a broken documented repo rule. Minor = maintenance cost. Don't inflate it, and don't soften it.
