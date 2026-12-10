# Commands

Every session starts with `kickoff`. `kickoff -h` prints this list.

| Command | What it does |
|---|---|
| `kickoff` | Every open ticket in one table, `waiting_human` and `blocked` first (no model call) |
| `kickoff PROJ-123 [repo]` | Start or resume a ticket. Inside the repo's clone you can drop the repo name (read from `origin`); use `unknown` if ownership is open |
| `kickoff <ticket URL>` / `kickoff '#123'` | A Jira link or a GitHub issue number or URL works as well as a key |
| `kickoff PROJ-10` (an epic) | Build the epic's shared context pack instead of implementing |
| `kickoff -s "<idea>"` | Shape an idea into a ticket draft in `proposals/<slug>/` |
| `kickoff -x "<idea>"` | Explore an idea: research doc and verdict, no ticket; runs Discover |
| `kickoff -a "<task>" [repo]` | Ad-hoc work, no ticket: task folder `tasks/ADHOC-<n>/`, same gates; resume with `kickoff ADHOC-<n>` |
| `kickoff -w <PR> [1\|2] ["focus"]` | Walkthrough: explain a PR read-only, then a review page you ask questions on |
| `kickoff -w --resume <PR>` | Restart the page builder on an existing review page |
| `kickoff -l <PR> ["focus"]` | Learn: the walkthrough plus a Learn tab |
| `kickoff -v <PR\|branch> [repo]` | Verify a change with `verify-change` in its own session; prints the card |
| `kickoff -f "<text>"` / `kickoff -f` | Feedback about t2pr / your notes and their status |
| `kickoff -m <model> -e <effort> …` | Override model and effort for any of the above; defaults in `scripts/models.sh`, or `KICKOFF_MODEL`, `KICKOFF_EFFORT` |

In a session: `/discover <problem>` (every viable option, as an options card), `/t2pr-feedback
<text>`, `/pr-explain <PR>`. In a terminal: `./scripts/learnings.sh [keyword]` greps past tickets'
`learning.md`; `t2pr drift` finds stale lines in knowledge pages. Old names still work: `prsum` =
`kickoff -w`, `t2pr feedback` = `kickoff -f`.

## Tickets

`kickoff <ticket>` opens Copilot CLI in the owning repo, adds the workbench with `--add-dir` so
every worktree reads the same pack, loads the `ticket-captain` agent and the skills, and starts
intake. It writes a plan and stops; nothing is built until you approve. The 12 phases:
[`WORKFLOW.md`](../WORKFLOW.md).

### Status line: topic and recap

`t2pr doctor` sets Copilot's `statusLine` to `scripts/statusline.py`, for every Copilot session:

- **Topic**, always shown: `◆ PROJ-123 · <first five words of the title>` in a ticket session,
  otherwise Copilot's session name. Under herdr the topic also labels the pane.
- **Recap**, shown when the agent has finished and you have not prompted for 2 minutes:
  `※ recap: <what it worked on, what changed, what waits on you>`. It hides when you prompt.
  One cheap `copilot -p` call (`scripts/recap.py`, model `t2pr_recap_model` in `models.sh`) per
  idle stretch; each session's recaps reuse one session named `t2pr recap`.
- A status line you set before runs under these rows. `T2PR_RECAP=off` turns the recap off;
  `T2PR_RECAP_IDLE_MIN` changes the 2 minutes.

## Shaping (`-s`)

States the problem without a solution; checks it is real (searches the tracker for duplicates,
reads the epic and sibling tickets, reads the repo), marking every claim fact with a source or
assumption; decides type, parent, repo and split; grills only on what could change type, scope or
acceptance criteria; drafts from the team template with tester-runnable criteria; shows the draft
and stops. Nothing reaches the tracker without approval of that exact action.

## Understanding a PR (`-w`, `-l`)

Explains in ASD-STE100 Simplified Technical English. Read-only: no code leaves the machine.

- **Level 1, `-w`:** a summary, why, and the numbered changes (before → after); the parts before
  and after; how the code does each change; what to watch; the review threads. Each reason not
  in the code is tagged `stated` (with its source) or `inferred`.
- **Level 2, `-l`:** level 1, plus a **Learn** tab: concepts with a primary source, each linked to
  the change that uses it, and 3–5 "what would happen if" questions (answers hidden until a
  click). Also writes `learning.md` (in `tasks/<TICKET>/`, or `prs/<repo>-<n>/`).
- **The review page** (`prs/<repo>-<n>/explain.html`): right after the chat summary, a background
  builder (`scripts/pr-page.sh`) builds it, opens it with lavish and notifies you. Top to bottom:
  why; what this PR does, one numbered line per change; the whole picture before and after;
  step by step and what happens now, when they help; then **how the code does it**, one chapter
  per change: a picture (chain, table or before/after), why not the simple way, the code walk
  (click or scroll to a step and its lines light up beside it), and the cost. "Plain words only"
  hides the code. A dotted word shows its meaning. Select any code or text and add a note to ask
  about it; the builder answers in lavish's Conversation panel, adds the question and answer to
  "Questions asked" on the page (kept when you share the file), and keeps the earlier questions in
  mind for follow-ups. A note on a check-yourself question is your answer: the builder says
  right, partly or wrong, and why.
- The builder stops when you close the page or after 60 minutes with no question. `kickoff -w
  --resume <PR>` starts it again on the same page and warns if the PR changed. If the builder is
  blocked or fails, you get a notification with the reason; details are in `builder.log` in the
  page folder.
- Needs the safety guard (`t2pr doctor`), which keeps it read-only on GitHub. Without Node.js
  (npx) you still get the page; you only cannot ask questions on it.
- A bare PR number uses the current clone's `origin`; outside a clone you pick from registered
  repos. A VS Code CodeTour (needs `vsls-contrib.codetour`) only on request.

## Feedback (`-f`)

Saves a note in your data repo's `feedback/` folder (never committed; it can hold client context)
and returns at once. A separate agent (`copilot -p`, model `T2PR_FEEDBACK_MODEL`, default the
review model in `scripts/models.sh`) checks the note against the t2pr code: engine or data, real or
not, a duplicate of an open issue or new. It can only write its decision file; the script acts:

| Decision | Result |
|---|---|
| engine, real | a GitHub issue on the t2pr repo (label `feedback`), or a comment on the duplicate |
| engine, not supported | `rejected`, with the reason in the note |
| data, real | `data fix proposed`; say "apply FB-…" in a session to apply it after your yes |
| unclear, invalid, or a client word in the text | `held`: nothing is posted |

Before anything is posted, a script blocks your registered repo names, the tracker site, project
key and ticket keys, the data folder name, and each line of `feedback/blocklist.txt` (add your
client's name there). `--priority high|medium|low` labels the issue. `t2pr feedback retry <FB-id>`
checks a held note again.
