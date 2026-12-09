# Discover helpers

Pass each helper only the paths and text below, never your own ideas about the answer. A helper
that sees a favoured option anchors on it.

## Who searches what

| Helper | Places | Model |
|---|---|---|
| A | 1 Product, our version · 2 Product, newer versions | session model |
| B | 3 Our organisation | session model |
| C | 4 Another layer · 5 Wider world · 6 Change the problem | session model |
| D | 7 Second mind | second model family per `AGENTS.md`; gets `brief.md` only |
| light | all 7 | session model |

## Places

1. **Product, our version.** What the framework, platform or tool already provides, for the
   versions in `facts.md`. Read the versioned guide's table of contents first; it lists every
   feature family, a search returns only the top hits. Then at least 3 doc queries (Context7 or
   official docs) worded around `## Boundaries`, each a different phrasing.
2. **Product, newer versions.** Release notes between each declared version and the newest in
   `facts.md`. Report only changes that bear on the problem, with the version that adds them.
3. **Our organisation.** `INDEX.md`, then the `knowledge/`, `technologies/` and `external/` pages
   it routes to for this problem; how our repos already solve something similar (`git grep` in
   the clones listed in `repositories.local.yaml`). Read merged code only: never open PRs or
   in-flight branches, which bias the search.
4. **Another layer.** Could another layer solve it? Check each: where (other layer, service or
   repo), contract (change or keep a payload, schema or API), platform or configuration, flow
   (sync or async, push or pull, batch or event), data (new field, table or derived value).
5. **Wider world.** Vendor guides, community modules, other tools that solve this problem.
6. **Change the problem.** A smaller problem with the same result; a manual step; no change at
   all. Say what each gives up.
7. **Second mind.** From the brief alone, list as many distinct mechanisms as you can, including
   unlikely ones, then find a source for each.

## Brief

`<start>` is the output of `date +%s` just before you dispatch.

```
You are a Discover helper. Read-only. Do not edit code or propose a final answer.
Places: <numbers and names from the table above, with their text>
Brief: <discover folder>/brief.md
Facts: <discover folder>/facts.md            (omit for helper D)
Workbench index: <workbench>/INDEX.md         (helper B; others when useful)
Repo (read-only): <repo path>                 (omit for helper D)
For each place write <discover folder>/place-<n>.md from <workbench>/templates/discover-place.md.
Rules:
- Record every source read and query run under "## Searched", even when it found nothing.
- One option per mechanism; a variant of the same mechanism is a note on that option.
- Each option: Mechanism, Source (URL, path:line or command), Confidence verified|inferred.
  No source means inferred.
- Nothing found: Status nothing-found. Blocked (no access, no network): could-not-check with
  "## Reason".
- At most 3 searches per place unless a search opens a clear new lead.
- Time limit: 10 minutes from <start>; check `date +%s` at each place, and at the limit write
  what you have.
- Skip any mechanism family listed under "## Rejected families".
```
