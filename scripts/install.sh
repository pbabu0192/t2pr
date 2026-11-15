#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")   # t2pr code (the engine in new mode)
. "$script_dir/roots.sh"
data=$data_root                 # registry and records (the data repo in new mode; else = root)

command -v copilot >/dev/null 2>&1 || {
  echo "copilot (GitHub Copilot CLI) not found on PATH; install it first" >&2
  exit 1
}
command -v acli >/dev/null 2>&1 || command -v gh >/dev/null 2>&1 || {
  echo "no tracker CLI on PATH; install acli (Jira) or gh (GitHub Issues), then re-run this script" >&2
  exit 1
}

"$root/scripts/check.sh"

registry_mode=""
repos_root=${1:-}
worktrees_root=${2:-}
default_repos_root="$HOME/repos"
default_worktrees_root="$HOME/worktrees"

if [ ! -f "$data/repositories.local.yaml" ]; then
  echo
  echo "repositories.local.yaml does not exist yet. This registry is how ticket-captain locates"
  echo "your repository clones and the worktrees it creates for each ticket."

  if [ -z "$repos_root" ] && [ -t 0 ]; then
    printf 'Repository clones directory [%s]: ' "$default_repos_root"
    read -r repos_root
  fi
  repos_root=${repos_root:-$default_repos_root}
  if [ ! -d "$repos_root" ]; then
    reply=n
    if [ -t 0 ]; then
      printf '%s does not exist. Create it? [y/N] ' "$repos_root"
      read -r reply
    fi
    case "$reply" in
      y|Y|yes|Yes) mkdir -p "$repos_root" ;;
      *) echo "Leaving $repos_root uncreated. Clone your repos there, or re-run with a different path." >&2 ;;
    esac
  fi

  if [ -z "$worktrees_root" ] && [ -t 0 ]; then
    printf 'Ticket worktrees directory [%s]: ' "$default_worktrees_root"
    read -r worktrees_root
  fi
  worktrees_root=${worktrees_root:-$default_worktrees_root}
  if [ ! -d "$worktrees_root" ]; then
    reply=y
    if [ -t 0 ]; then
      printf '%s does not exist. Create it? [Y/n] ' "$worktrees_root"
      read -r reply
    fi
    case "$reply" in
      n|N|no|No) echo "Leaving $worktrees_root uncreated. start-work will create it on first use." >&2 ;;
      *) mkdir -p "$worktrees_root" ;;
    esac
  fi

  tmp_registry=$(mktemp)
  trap 'rm -f "$tmp_registry"' EXIT
  "$root/scripts/register-repos.sh" "$repos_root" > "$tmp_registry"
  { awk -v w="$worktrees_root" '
      NR == 1 { print; print "worktrees_root: " w; next }
      { print }
    ' "$tmp_registry"
  } > "$data/repositories.local.yaml"
  rm -f "$tmp_registry"
  trap - EXIT
  registry_mode="generated"
elif ! grep -q '^worktrees_root:' "$data/repositories.local.yaml"; then
  echo "Note: repositories.local.yaml has no worktrees_root: entry." >&2
  echo "  Suggested default: $default_worktrees_root" >&2
fi

[ "$data" = "$root" ] || echo "using data repo: $data"
echo "using checkout agent: $root/.github/agents/ticket-captain.agent.md"
echo "using checkout skills: $root/.github/skills"
echo
echo "next steps:"
case "$registry_mode" in
  generated)
    echo "  1. repositories.local.yaml generated from $repos_root (worktrees_root: $worktrees_root)."
    echo "     Review it: fill in the tracker: block, branch_pattern / instructions / supporting_docs /"
    echo "     related_repositories per repo, and remove any repo you don't work in."
    ;;
  *)
    echo "  1. repositories.local.yaml already exists; check it still points at your clones"
    echo "     and has a tracker: block (see repositories.example.yaml)."
    ;;
esac
echo "  2. add these aliases to your shell profile:"
echo "       alias kickoff='$root/scripts/start-ticket.sh'"
echo "       alias prsum='$root/scripts/pr-explain.sh'"
echo "     or, for the engine + client data repo modes: $root/scripts/t2pr install (see README)"
echo "     and, to use /pr-explain in any Copilot session, link the skill once:"
echo "       mkdir -p ~/.agents/skills && ln -sfn '$root/.github/skills/pr-explain' ~/.agents/skills/pr-explain"
echo "  3. set up tracker access from the workbench checkout:"
echo "       cd '$root'"
echo "       Jira:   ./.github/skills/tracker/scripts/setup-auth.sh"
echo "       GitHub: gh auth login"
echo "       then:   ./.github/skills/tracker/scripts/check-access.sh"
echo "  4. run /skills reload in any Copilot CLI session that was already open"

# The guard hook: a user-level Copilot preToolUse hook. It acts only in t2pr sessions (the
# launchers mark them) and allows everything elsewhere. See scripts/guard.py.
hooks_dir=${COPILOT_HOME:-$HOME/.copilot}/hooks
mkdir -p "$hooks_dir"
guard_cmd="python3 '$root/scripts/guard.py'"
printf '{\n  "version": 1,\n  "hooks": {\n    "preToolUse": [\n      { "type": "command", "bash": "%s", "timeoutSec": 10 }\n    ]\n  }\n}\n' \
  "$(printf '%s' "$guard_cmd" | sed 's/\\/\\\\/g; s/"/\\"/g')" > "$hooks_dir/t2pr-guard.json"
echo
echo "Installed the t2pr guard hook: $hooks_dir/t2pr-guard.json"
echo "  It blocks denied git/gh/acli commands (also when wrapped) and checks the approvals in"
echo "  t2pr sessions only. Test it in a kickoff session: ask the agent to run 'sh -c \"git push\"'."
