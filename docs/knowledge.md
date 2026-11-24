# The knowledge layer

Every session should leave the workbench knowing more about your systems. Before its final
message, the agent proposes reusable findings (a command that worked, where a config or owner
lives, a dead end) as exact lines for a named page. It writes only what you approve, then commits
and pushes the data repo. A lesson about t2pr itself becomes an issue through `kickoff -f
--priority high`, with the same client-data check. Rules: [`AGENTS.md`](../AGENTS.md) "Knowledge
capture"; page bar and load order: your data repo's `INDEX.md` (example:
[`examples/workbench/INDEX.md`](../examples/workbench/INDEX.md)).

**The repo always wins.** Nothing here describes how code works: no file paths, class names or
package layouts. Each repo documents its own code in its `AGENTS.md` and `CONTEXT.md`. The
workbench keeps judgement: why one approach beat another, what went wrong, the traps.

> "The mapper lives in `src/.../OrderMapper.java`" belongs in the repo. "A Micronaut HTTP client
> returns null on a 404 instead of throwing, and that once turned a failure into a recorded
> success" belongs here.

## Rules for pages

- **Bar:** a lesson earns a page only if it cost real time, will apply again on a different ticket,
  and is not already in a repo. Otherwise a line in an existing page, or nowhere.
- **Find stale lines:** `t2pr drift` (read-only) checks every `path:line` source in your knowledge
  pages against the repos. A line with a `` `snippet` `` is compared: still within 3 lines (✓), moved
  (~, new line shown) or changed (✗, current line shown). A line without a snippet is only checked
  for file and line, so put the key value in backticks, as the full dotted name (`orders.created`,
  not `orders`). Commands and URLs are never run. Name the repo on the line when the same file
  exists in several repos.
- **Cache the question, not the answer:** give the `git grep` that finds today's function name,
  not the name itself; names change.
- **Promote:** if `./scripts/learnings.sh` shows a lesson recurring across tickets, promote it into
  `knowledge/` or `technologies/` by hand. The script only surfaces candidates.
- **Budgets:** `scripts/check.sh` enforces context budgets (e.g. `AGENTS.md` ≤ 6000 bytes). Prune
  rather than raise a limit.

## Where a document goes

| Kind | Home | Why |
|---|---|---|
| Epic background, wiki pages, BA documents | `epics/<EPIC>/` | A run of tickets shares it |
| An outside system's contract or API map | `external/<name>.md` | Several repos call it, none owns it |
| Plan, evidence, decisions, handoff, learning | `tasks/<TICKET>/` | One ticket |
| PR learning note, no ticket folder | `prs/<repo>-<n>/` | One PR, local-only |
| Architecture decision record | The repo it constrains | Needs review by the people it binds |
| A lesson that outlives the epic | `knowledge/` | Applies on the next ticket too |

`knowledge/` records the invariant and the check, never current values. A contract map is all
current values, so it lives in `external/` with a date; a durable lesson from it goes to
`knowledge/`. Record source, owner, date pulled and how to regenerate for everything gathered, so
staleness is checkable.

## Where a new rule goes

| Where | Applies | Put it here when a missing rule causes |
|---|---|---|
| `~/.copilot/copilot-instructions.md` | Every session, every repo | Irreversible damage anywhere |
| The workbench | When `ticket-workflow` runs | A wrong answer during ticket work |
| A repo's own `AGENTS.md` | In that repo, shared via review | Wrong code in that repo |
