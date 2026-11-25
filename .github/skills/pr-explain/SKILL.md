---
name: pr-explain
description: Explain a pull request in Simplified Technical English: 1 walkthrough, 2 lesson. Use when the user gives a PR link or number and wants to understand it. Read-only.
---

# PR explain

Input: `<PR> [1|2] [instructions]`. `<PR>` is a URL, `owner/repo#n`, or a bare number. For a bare
number, take the repo from the `prsum` prompt, else from `git remote get-url origin` in the cwd;
ask if neither gives one. No level means 1. Follow the user's instructions over the defaults below.

Workbench root: the `Workbench checkout:` path in the prompt, else three directories above this
skill's resolved real path (`cd <skill dir> && pwd -P`). Scripts and this skill's files are under the
prompt's `t2pr engine:` path, if given.

## Rules

- Read-only. Never edit, comment on, approve or check out the PR, and never fetch or switch
  branches in a local clone. The only writes are the level 2 note and the page files in `prs/<repo>-<n>/`.
- The goal is that the reader understands the PR fast. A diagram and short lines beat paragraphs.
- Write in ASD-STE100 Simplified Technical English: context first, one idea per sentence, at most
  20 words, active voice, one word for one meaning. Use the terms from
  `<workbench>/knowledge/glossary.md` and the repo's own glossary if it has one. Define other
  jargon once.
- This explains; it is not a review. State risks as facts about behaviour, not verdicts. Mark
  anything not read in the code or ticket as an inference.
- Never write before the Gather steps are done. Never restate the PR description; the user can
  read it. Build each point from the diff, the code and the ticket.
- On a diff over ~1500 lines, list files first, then read every file that changes behaviour.

## Gather

All of these, before writing:

```bash
gh pr view <n> -R <owner/repo> --json number,title,body,author,state,baseRefName,headRefName,headRefOid,url,additions,deletions,files,commits,closingIssuesReferences
gh pr diff <n> -R <owner/repo>
gh pr view <n> -R <owner/repo> --comments
gh api repos/<owner>/<repo>/pulls/<n>/comments --paginate --jq '.[] | {path, line, user: .user.login, body}'
gh api repos/<owner>/<repo>/pulls/<n>/reviews --paginate --jq '.[] | {user: .user.login, state, body}'
```

Ticket ref: the first Jira key (`[A-Z][A-Z0-9]+-[0-9]+`) in the title, branch or body, or a linked
GitHub issue (`closingIssuesReferences`, `#123`, `owner/repo#123`). When there is one, always read
it with the `tracker` skill's adapter (`acli jira workitem view <KEY> --fields
summary,description,comment` or `gh issue view <n> -R <owner/repo> --comments`); the "why" comes
from it. Skip it only if the tracker CLI fails, and say so in one line.

Read the surrounding code at the PR head where the diff alone does not show the flow:

```bash
gh api -H 'Accept: application/vnd.github.raw' 'repos/<owner>/<repo>/contents/<path>?ref=<headRefOid>'
```

If the repo has a local clone (`<workbench>/repositories.local.yaml`), read its `AGENTS.md` for
vocabulary. `git -C <clone> show <sha>:<path>` works only if `git cat-file -e <sha>` succeeds.

## Levels

### 1 - Walkthrough (default)

- **Gist:** two lines. The behaviour change, and why, from the ticket when there is one.
- **Example:** one concrete case: the same input, the old result and the new result. Skip it when
  no behaviour changes, and say so.
- **Stories:** one per change the PR makes, so the reader gets the whole chain before the files.
  Need (what must be true), obvious way (the simple route), blocked (the exact constraint that
  stops it, with its evidence), so (the PR's answer as hops in run order, each with phase such as
  build or run, and `path:line`), cost (what now behaves differently or must be undone later).
  Without a blocked reason, say the PR took the obvious way.
- **Diagram:** the changed flow as an ASCII box-and-arrow diagram in a `text` block, at most
  80 columns. Mark each box new, changed or unchanged. When the change is mostly call order
  between parts, draw a top-down ASCII sequence diagram instead.
- **How it works:** the new or changed flow as numbered steps in run order, one line each with
  `path:line`. Across many files, put changed contracts, schemas and config before the code that
  uses them. Show a short snippet only when it carries the point.
- **Why and why not:** for each choice the code shows, the reason, tagged `stated` (name the PR
  body, ticket, commit message or review thread) or `inferred`; then the alternatives the author
  did not take (seen in commits, threads or the code) and why. Read the commit messages in order:
  an approach that changed between commits is often the best "why not". Never present an
  inference as the author's reason.
- **Tests:** each test or group, and the behaviour it proves. Then what is not tested.
- **Watch for:** what could now behave differently; config, flags, migrations, contracts with
  other repos.

### 2 - Learn

Level 1, then:

- **Concepts:** each pattern, library or platform feature that is likely new. One-line
  explanation, a story in the Level 1 shape (the problem it solves, the simple way it beats, how
  it works, its cost), how this PR uses it, and a primary source for the version the build
  resolves.
- **Design:** boundaries, data flow, trade-offs, alternatives and why they lost, failure modes.
- **Core change, line by line:** the few hunks that hold the logic.
- **Check yourself:** 3 to 5 questions, answers at the end.

Put the same content on the page: add a `learn` block to `steps.json` (format in the
`pr-visual.py` docstring: concepts with a story and a primary source, design lines, core hunks with a note per
line, 3 to 5 quiz questions with answers), then rerun `<workbench>/scripts/pr-visual.py
<page folder>/steps.json none`. The page gets a Learn tab; a running builder keeps answering. If
no builder runs, use `pr-page.sh start` (Page step 3). Do not gather again for level 2.

Write the note with the headings of `<workbench>/templates/learning.md`, kept to what was new.
If `<workbench>/tasks/<KEY>/` exists (the task folder for that ref), append it to that `learning.md` under
`## PR <repo>#<n>: <title>`. Otherwise write `<workbench>/prs/<repo>-<n>/learning.md`. Say where.

## Page

Right after the in-session output, without asking, start the review page. The user reads the
chat summary first, then asks questions on the page; a background builder answers there.

1. Write `<workbench>/prs/<repo>-<n>/steps.json` (`<repo>` without the owner). Use the
   `headRefOid` you read and the same gist, example, diagram and steps as the session. Per step
   add `before`, `after`, `why`, `why_not` (each reason with `tag` `stated` or `inferred` and a
   `source`) and `tests`; at the top add `why` (from the ticket) and `threads` (each review
   thread: one-line summary and `resolved` or `open`). Put watch-for points in `extra`, and what
   is not tested in `not_tested`. The format is in the docstring of
   `<workbench>/scripts/pr-visual.py`. Each step picks hunks with `hunks` (strings found in
   them), or unchanged code with `show: [start, end]`.
   The reader wants the core logic, not only the code:
   - `stories`: the session's stories; each concept in `learn` gets its `story`. The page draws
     them as cards, so never put a story in `diagram` or other plain text. Give each hop
     with code its `step` number; the page folds that step's code into the hop.
   - `flow` (only without stories; their hops replace it): the core logic as a call tree in run
     order, one call or decision per line, `[N]` at the end links step N.
   - Each core step: `explain`, the key lines in the code it shows, each with what the line does
     and why. Skip lines that only move or rename.
   - Tests, docs, config and pure renames: `kind: "other"`; the page folds them at the end.
2. Write `context.md` beside it: `Head: <headRefOid>`, `## Summary` (the in-session gist and
   steps, short), `## Sources read` (PR body, ticket, threads, reviews, commits; one per line),
   `## Questions` (empty).
3. Run `<workbench>/scripts/pr-page.sh start <workbench>/prs/<repo>-<n>`. It builds
   `explain.html`, fails if the PR head moved (then gather again), and starts the background
   builder ([BUILDER.md](BUILDER.md)), which opens the page with lavish and sends a notification.
4. Tell the user in one line: the page is coming, ask on the page; `prsum --resume <PR>` later
   if the builder has stopped.

CodeTour only on request: run `<workbench>/scripts/pr-visual.py <steps.json> b`.

## Close

End with one line offering level 2 after level 1. Reuse what you already read.
