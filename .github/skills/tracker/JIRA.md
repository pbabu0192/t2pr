# Jira adapter

Use the Atlassian MCP server when this session has its tools; else use `acli`. Each teammate
authenticates with their own Atlassian account.

## Atlassian MCP

The Rovo MCP server (`https://mcp.atlassian.com/v2/mcp`), added to Copilot CLI with `/mcp add`.
It logs in through the browser (OAuth); no API token.

- If only `discover`, `executeRead` and `executeWrite` are listed, find each tool below with
  `discover`, then run it with `executeRead` (reads) or `executeWrite` (writes).
- Every call needs a `cloudId`: call `getAccessibleAtlassianResources` once and pick the site that
  matches `tracker.jira.site`.
- Read: `getJiraIssue`, `listJiraIssueComments`, `searchJiraIssuesUsingJql` (same JQL as below).
- Write, only after approval as in SKILL.md: `createJiraIssue`, `editJiraIssue`,
  `addOrEditJiraIssueComment`, `transitionJiraIssue`. Never call a delete tool.
- Body format: get it from `getContentFormatGuide` before the first write; do not guess. Keep one
  heading per template section, as in "ADF bodies".
- After every write, read the work item back with `getJiraIssue` and check the structure.
- Confluence: `getConfluenceContent`, `searchConfluence` (CQL); on a requested write,
  `createConfluenceContent` or `updateConfluenceContent`, then read the page back.

The steps below are the `acli` fallback, and the order to follow with either path.

## Set up `acli` access

Prerequisites:

- Atlassian CLI (`acli`) installed
- Access to the site in `tracker.jira.site` (`<your-site>.atlassian.net`)
- An Atlassian API token for the user's account
- `ACLI_EMAIL` and `ACLI_TOKEN` exported in the process that runs Copilot CLI

```bash
cd '<engine or workbench checkout path>' && ./.github/skills/tracker/scripts/setup-auth.sh
```

The site comes from `ACLI_SITE`, else `tracker.jira.site` in `repositories.local.yaml`. The script
sends the token to `acli` over stdin and does not write or print it. `acli` persists the
authenticated accounts, so the environment variable is only required during login. Verify with
`check-access.sh jira` before Jira work.

## Jira workflow

The project key comes from `tracker.jira.project`; `PROJ` and `PROJ-10` below are placeholders.

1. Read the target epic and recent child tickets before drafting:

   ```bash
   acli jira workitem view PROJ-10 --json
   acli jira workitem search --jql 'parent = PROJ-10 ORDER BY created DESC' \
     --fields 'key,issuetype,summary,description' --limit 5 --json
   ```

2. Draft from [TICKET-TEMPLATE.md](TICKET-TEMPLATE.md) as ADF (rules below), present it and obtain
   explicit approval.
3. Create the approved work item:

   ```bash
   acli jira workitem create --project PROJ --type Story --parent PROJ-10 \
     --summary '<summary>' --description-file '<adf-file>.json' --json
   ```

   `--type` takes `Story`, `Task`, `Bug`, `Spike` or `Subtask`. `--parent` is the epic for a story
   or task, and the parent story for a subtask.

   Run the approved create, edit or transition yourself; each stops at Copilot's permission
   prompt (`scripts/deny.txt` `ask`). `delete` is denied.

4. Read the returned key, then verify the persisted ticket:

   ```bash
   acli jira workitem view PROJ-NNN --fields 'key,issuetype,summary,status,description' --json
   ```

## ADF bodies

- Write every description and comment as structured ADF JSON (`--description-file` accepts ADF).
  Never pass plain text; `acli` collapses it into one paragraph.
- One `heading` node per template section, `paragraph` nodes for prose, `bulletList` for
  Given/When/Then lines and for exclusions.
- After every create or edit, read the ticket back and check the node structure.

## Confluence

Authenticate with the same setup script. Inspect command support before acting:

```bash
acli confluence --help
acli confluence page --help
```

Read pages with `acli confluence page view --id '<page-id>' --json`. If the installed `acli`
cannot create or update pages and the user asks for a write, use Confluence REST v2 with the same
token: `curl -u "$ACLI_EMAIL:$ACLI_TOKEN" https://<your-site>.atlassian.net/wiki/api/v2/pages`.
POST with `spaceId`, `parentId`, status `current` and a storage body; PUT `/pages/<id>` with version
= current + 1. Read the page back after the write. Never print the token.
