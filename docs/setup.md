# Setup

Install first: [Quick start](../README.md#quick-start). This page has the details.

## Two modes

| Mode | What runs | When |
|---|---|---|
| **old** (default) | Your current workbench, unchanged | You already have a workbench |
| **new** | An approved t2pr release (the **engine**, `~/.t2pr/engine`) with a separate **data repo** that holds only client content | After `t2pr copy-data` |

```bash
t2pr mode old <current workbench>                   # old mode: your workbench, unchanged
t2pr copy-data <current workbench> <new data repo>  # one time
t2pr mode new                                       # engine + data repo (or: t2pr mode, a menu)
t2pr doctor                                         # 6 guided steps: repos, tickets, login, branch names, guard
```

- **copy-data** stops if a session uses the old workbench, and pauses old-mode `kickoff` while it
  runs. The old workbench can be a clone or a worktree. It copies every file (tracked, untracked,
  ignored), checks the file list and checksums, and makes an independent repo with the full history
  and no remote (`git clone --bare --no-local`). Then it removes the t2pr files and t2pr skills from
  the copy. A skill t2pr does not have is a client custom skill: it stays in the data repo,
  unchanged. You pick the client lines of the old `AGENTS.md`; the copy keeps only those. The old
  workbench is not changed.
- **engine / update** refuse while a new-mode session runs, and stop if t2pr adds a skill with the
  name of a custom skill. They never change the data repo. Exception: when no session is at work
  (`status.yaml` not `in_progress`), `t2pr update` asks whether each one waits at a question; on
  yes it updates (not for a major release), then type `/restart` in each session: the conversation
  stays and the new version loads.
- **A mode change affects new sessions only.** Each session keeps its engine and data root
  (`T2PR_ENGINE_ROOT`, `T2PR_DATA_ROOT`, also in its session marker).
- The two workbenches can drift. Changes are ported only on request.

## Standalone workbench (until `t2pr init`)

`t2pr init` (an empty data repo) is planned in #13. Until then, a clone of t2pr can hold its own
content: the engine and the data are the same folder.

```bash
gh repo clone pbabu0192/t2pr ~/t2pr-workbench && cd ~/t2pr-workbench
cp -Rn examples/workbench/. .                           # starting knowledge layer: INDEX.md, knowledge/, …
./scripts/install.sh [repos_root] [worktrees_root]      # writes repositories.local.yaml if missing
$EDITOR repositories.local.yaml                         # repos, branch_pattern, tracker:
scripts/t2pr install && t2pr mode old ~/t2pr-workbench  # kickoff command on your PATH
```

## The registry: `repositories.local.yaml`

Gitignored; paths differ per person.

**Add a repo later:** `t2pr repo add <path|git-url>`. A URL is cloned into `repos_root` first. It
asks one question: is the new repo part of the same set as one of your repos? Pick one, and it
shows that repo's branch names and rules and reuses them after your yes. Answer no, and it asks for
the default branch, branch names and rules, each with a value found in git that Enter keeps. It adds
the entry and keeps the rest of the file. Without a terminal it uses `--name` and
`--branch-pattern`, else what git shows. Then `kickoff PROJ-123 <name>`.

| Key | What to set |
|---|---|
| `tracker:` | `kind: jira` or `kind: github` plus adapter settings; see `repositories.example.yaml` |
| `repos_root` | Where your clones live (default `~/repos`) |
| `worktrees_root` | Where ticket worktrees go (default `~/worktrees`); sessions get read/write here |
| `repositories.<name>` | `path`, `default_branch`, `branch_pattern`, `instructions` (checked during Recon) |

## Tracker login and global rules

- **Jira:** add the Atlassian MCP server in Copilot (`/mcp add`, URL
  `https://mcp.atlassian.com/v2/mcp`, browser login). Sessions use it first. Also authenticate
  `acli` with your own API token as the fallback, and for `t2pr doctor` (steps in
  `.github/skills/tracker/JIRA.md`).
- **GitHub Issues:** `gh auth login`.
- Run `/skills reload` in any Copilot session that was already open.
- Optional: copy [`templates/copilot-instructions.example.md`](../templates/copilot-instructions.example.md)
  to `~/.copilot/copilot-instructions.md` for rules that apply in every repo.

## Updates and releases

- `t2pr update` installs the newest release; `t2pr update v1.6.0` installs that version (also to
  go back). It prints the versions, a two-sentence summary and a link to the release notes.
- Each merge to `main` with a `feat` or `fix` commit makes a release: a tag `vX.Y.Z` and GitHub
  release notes (semantic-release, `.github/workflows/release.yml`). `fix` = patch, `feat` = minor,
  `feat!` or `BREAKING CHANGE` = major. `chore`, `docs` and the like make no release.
