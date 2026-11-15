# Session retro reference

## Recurrence queries

Run these with `session_store_sql`. One statement per call, no semicolons. Start at 30 days and widen
only if a candidate returns nothing. Always keep the `LIMIT`.

### First: is the store populated?

Run this before any other query. A zero-row recurrence result is meaningless if the store is empty,
and reading it as "this never happened before" silently biases every candidate towards provisional.

```sql
SELECT count(DISTINCT s.id) AS sessions, count(t.turn_index) AS turns, max(t.timestamp) AS last_turn
FROM sessions s
LEFT JOIN turns t ON t.session_id = s.id
WHERE s.created_at >= now() - INTERVAL '180 days'
```

The store is only usable if it holds a meaningful number of sessions **and** turns, with plausible
timestamps. Observed failure modes: turns absent while sessions exist; `last_turn` returning
`0001-01-01`; `tool_executions` empty across all time. The current session is typically not indexed
yet, so it never appears in its own retro.

If the store is unusable, say so in one line, skip to severity-only triage, and mark every candidate
`store empty` rather than `this session only`. Do not quietly drop the recurrence column.

### Has this lesson come up before?

Replace the `ILIKE` term with a distinctive keyword from the candidate — the tool name, error class or
symbol, not a generic word like "test" or "fix".

```sql
SELECT s.repository, t.timestamp, substr(t.user_message, 1, 160) AS said
FROM turns t
JOIN sessions s ON s.id = t.session_id
WHERE t.timestamp >= now() - INTERVAL '30 days'
  AND t.user_message ILIKE '%<keyword>%'
ORDER BY t.timestamp DESC
LIMIT 20
```

Two or more distinct `session_id`s clears the recurrence bar. One is provisional.

### Which tools keep failing?

Objective friction evidence, and it does not rely on anyone remembering the annoyance.

```sql
SELECT tool_start_name, count(*) AS failures, count(DISTINCT session_id) AS sessions
FROM events
WHERE timestamp >= now() - INTERVAL '30 days'
  AND type = 'tool.execution_complete'
  AND tool_complete_success = false
GROUP BY tool_start_name
ORDER BY failures DESC
LIMIT 15
```

### Which files are churned across many sessions?

Repeated visits to the same file usually mean missing documentation or a missing skill.

```sql
SELECT f.file_path, count(DISTINCT f.session_id) AS sessions
FROM session_files f
JOIN sessions s ON s.id = f.session_id
WHERE f.first_seen_at >= now() - INTERVAL '90 days'
  AND s.repository = '<owner/repo>'
GROUP BY f.file_path
HAVING count(DISTINCT f.session_id) >= 3
ORDER BY sessions DESC
LIMIT 20
```

## Proposal format

Present every candidate in one table, ranked, capped at five. Then one `ask_user` form to accept or
drop each.

| # | Lesson | Evidence | Recurrence | Proposed as |
| --- | --- | --- | --- | --- |
| 1 | one sentence, imperative | file, command or quote | `3 sessions` / `this session only` | memory (user) |

Anything below the bar goes in a single line underneath: "Dropped: … (one-off, failed loudly)." Naming
them matters — it shows the bar was applied rather than the harvest being thin.

## Worked example

From a session on `orders-service`, PROJ-168.

| Lesson | Evidence | Verdict |
| --- | --- | --- |
| Tool output masks secrets. Never copy a literal `******` into code — recover the real value from git through a transform such as `sed 's/./& /g'` | Copied a masked token into an assertion in `OrderFixtureFlowTest.java:77`; the test failed with `expected "******" but was "******"` | **Promote on first occurrence.** Silent class of bug: it looks like a normal string and only shows up as a baffling assertion message |
| A single green run is weak evidence against a deterministic linkage error. Rule out deployment-state confounds before retracting a diagnosis | Correctly diagnosed an OpenTelemetry `NoClassDefFoundError`, retracted it when one staging run passed on the unpinned version, then a second run proved the original diagnosis right | **Promote.** Cost several staging cycles |
| Do not restate a reviewer's claim as fact without checking the source | Presented `TOO_BIG` → `Too Big` as a schema fix; the docs actually disagreed with each other and the format was still open with the partner team | **Promote** if it recurs; provisional otherwise |
| Do not assert on incidental fixture details | Test asserted two SKUs were identical, but that was test-data scarcity, not the behaviour under test | Provisional — one occurrence, and it failed loudly in review |
| Run the retro before `finish-work` | Worktree removal killed bash for the rest of the session, leaving a docs stash unverified | **Promote.** Became the ordering rule in `SKILL.md` |

Note the shape: the strongest entries are all corrections, and two of the five are the agent being
wrong in a way that initially looked right.
