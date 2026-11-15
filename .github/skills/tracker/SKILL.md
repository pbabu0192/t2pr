---
name: tracker
description: Reads tickets and, on explicit approval, creates or updates them in the team's issue tracker - Jira via acli or GitHub Issues via gh - and reads linked Confluence pages. Use when authenticating tracker access, reading or creating tickets, working under an epic, or reading linked docs.
---

# Tracker

Every workflow step that says "the tracker" comes here. This file picks the adapter; the adapter
file holds the commands.

## Pick the adapter

1. Read `tracker.kind` (`jira` or `github`) from `<workbench>/repositories.local.yaml`.
2. If there is no `tracker:` block, infer from the ref: a `PROJ-123` key or an `atlassian.net` URL
   means Jira; `#123`, `owner/repo#123` or a `github.com/<owner>/<repo>/issues/<n>` URL means
   GitHub. Say which you inferred and suggest the `tracker:` block from `repositories.example.yaml`.
3. Read the adapter before acting: [JIRA.md](JIRA.md) or [GITHUB.md](GITHUB.md).

## Refs and task folders

| Ref given | Task folder | `tracker_ref` |
|---|---|---|
| `PROJ-123`, `https://<your-site>.atlassian.net/browse/PROJ-123` | `PROJ-123` | `PROJ-123` |
| `#123` | `GH-123` | `#123`, resolved against `tracker.github.repo` |
| `owner/repo#123`, `https://github.com/owner/repo/issues/123` | `OWNER--REPO-123` | `owner/repo#123` |

`scripts/ticket-ref.sh <ref>` does this mapping for `start-ticket.sh`, `init-task.sh` and
`status.sh`. `init-task.sh` writes `tracker_ref` into `status.yaml`; use it for every tracker call,
never the folder name.

## Access

Use the absolute `t2pr engine:` path from the kickoff prompt, else its workbench checkout path, not
the current directory:

```bash
cd '<engine or workbench checkout path>' && ./.github/skills/tracker/scripts/check-access.sh   # or: ... jira|github
```

First-time setup: Jira runs `./.github/skills/tracker/scripts/setup-auth.sh` (see JIRA.md);
GitHub runs `gh auth login`.

## Rules for both adapters

1. Read the target epic or parent and its recent children before drafting.
2. Decide the work item type, then draft from the matching shape in
   [TICKET-TEMPLATE.md](TICKET-TEMPLATE.md). Write for BA, QA and developer readers. Keep
   implementation details out unless the user explicitly requests them.
3. Present the draft and obtain explicit approval before creating or updating anything in the
   tracker.
4. Create or update with the adapter's command, then read the persisted ticket back and check the
   stored body structure.

Never change a ticket unless the user explicitly asks. Verify source claims before putting them in
a ticket. Never print a token.
