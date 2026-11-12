---
name: pr-explain
description: Explains a GitHub pull request in Simplified Technical English at a chosen depth - 1 a walkthrough of the logic and tests, 2 a full lesson with a saved learning note. Use when the user passes a PR link or number and wants to know what it does, how it works, or to learn the change. Read-only; never reviews for defects unless asked.
---

# PR explain

Input: `<PR> [1|2] [instructions]`. `<PR>` is a URL, `owner/repo#n`, or a bare number. For a bare
number, take the repo from the `prsum` prompt, else from `git remote get-url origin` in the cwd;
ask if neither gives one. No level means 1. Follow the user's instructions over the defaults below.

Workbench root: the `Workbench checkout:` path in the prompt, else three directories above this
skill's resolved real path (`cd <skill dir> && pwd -P`).

## Rules

- Read-only. Never edit, comment on, approve or check out the PR, and never fetch or switch
  branches in a local clone. The only writes are the level 2 note and the Visual files.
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
- **Diagram:** the changed flow as an ASCII box-and-arrow diagram in a `text` block, at most
  80 columns. Mark each box new, changed or unchanged. When the change is mostly call order
  between parts, draw a top-down ASCII sequence diagram instead.
- **How it works:** the new or changed flow as numbered steps in run order, one line each with
  `path:line`. Across many files, put changed contracts, schemas and config before the code that
  uses them. Show a short snippet only when it carries the point.
- **Key decisions:** choices the code or review threads show, and why, where stated.
- **Tests:** each test or group, and the behaviour it proves. Then what is not tested.
- **Watch for:** what could now behave differently; config, flags, migrations, contracts with
  other repos.

### 2 - Learn

Level 1, then:

- **Concepts:** each pattern, library or platform feature that is likely new. Plain explanation,
  how this PR uses it, and a primary source for the version the build resolves.
- **Design:** boundaries, data flow, trade-offs, alternatives and why they lost, failure modes.
- **Core change, line by line:** the few hunks that hold the logic.
- **Check yourself:** 3 to 5 questions, answers at the end.

Write the note with the headings of `<workbench>/templates/learning.md`, kept to what was new.
If `<workbench>/tasks/<KEY>/` exists (the task folder for that ref), append it to that `learning.md` under
`## PR <repo>#<n>: <title>`. Otherwise write `<workbench>/prs/<repo>-<n>/learning.md`. Say where.

## Visual

After the in-session output, ask one question with the ask_user tool: A, a browser page with
each step's diff (default); B, a CodeTour in VS Code that opens each file at the step; or stay in
the session.

For A or B, write `<workbench>/prs/<repo>-<n>/steps.json` (`<repo>` without the owner). Use the
`headRefOid` you read and the same gist, example, diagram and steps as the session; put key
decisions, tests and watch-for points in `extra`, one per line. The format is in the docstring of
`<workbench>/scripts/pr-visual.py`. Each step picks hunks with `hunks` (strings found in them),
or unchanged code with `show: [start, end]`. Add a test step only when its diff makes the point.
Then run:

```bash
<workbench>/scripts/pr-visual.py <workbench>/prs/<repo>-<n>/steps.json a   # or b
```

It writes `explain.html` (a) or `.tours/pr.tour` (b) and opens it. If it fails, fix
`steps.json` and rerun; if the PR head moved, gather again first.

## Close

End with one line offering what is left: B after A, and level 2 after level 1. Reuse what you
already read.
