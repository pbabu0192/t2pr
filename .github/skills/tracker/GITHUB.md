# GitHub Issues adapter

Use `gh` (checked against gh 2.101: `--parent`, `--type`, `--add-sub-issue`, and the `parent`,
`subIssues`, `issueType` JSON fields). Authenticate once with `gh auth login`; verify with
`check-access.sh github`.

## Repo

`owner/repo#123` and issue URLs carry their repo. A bare `#123` (task folder `GH-123`) uses
`tracker.github.repo` from `repositories.local.yaml`; if that is unset, ask. Always pass
`-R <owner/repo>`.

## Read

```bash
gh issue view 123 -R <owner/repo> --json number,title,body,state,labels,issueType,parent,subIssues,url
gh issue view 123 -R <owner/repo> --comments
gh issue list -R <owner/repo> --search '<words> in:title,body' --state all --limit 20
```

Search before shaping so a new issue does not duplicate an open or closed one.

## Epics and types

- An epic is a parent issue; its children are sub-issues. The epic pack folder follows the same
  mapping (`epics/GH-10` for `#10`). Teams that use milestones or an `epic` label instead: record
  which in the epic pack and read children with `gh issue list --milestone` or `--label`.
- Work item type: use the org issue type (`--type Bug`) when the repo has issue types, else a
  label (`story`, `task`, `bug`, `spike`). A subtask is a sub-issue of its parent story.

## Write (only after explicit approval)

```bash
gh issue create -R <owner/repo> --title '<summary>' --body-file '<body>.md' \
  --type Story --parent 10          # or --label story; --parent for a subtask or epic child
gh issue edit 123 -R <owner/repo> --body-file '<body>.md'
gh issue comment 123 -R <owner/repo> --body-file '<comment>.md'
```

`kickoff` denies `gh issue create`, `gh issue edit` and `gh issue close`. When the session blocks
the approved write, give the user the exact command to run, then read the issue back.

## Markdown bodies

- One `##` heading per template section, plain paragraphs for prose, a bullet list for
  Given/When/Then lines and for exclusions.
- After every create or edit, run `gh issue view` and check the stored body renders those
  sections.
