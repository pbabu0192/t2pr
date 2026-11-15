#!/bin/sh
# Sets up a t2pr checkout (the engine, or a standalone clone): checks, the registry, the guard
# hook, the /pr-explain link and a tracker access check. Safe to run again.
# usage: install.sh [repos_root] [worktrees_root]
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")   # t2pr code (the engine in new mode)
. "$script_dir/roots.sh"
data=$data_root                 # registry and records (the data repo in new mode; else = root)
registry=$data/repositories.local.yaml
agents_skills=${T2PR_AGENTS_SKILLS:-$HOME/.agents/skills}

is_tty=0
[ -t 1 ] && is_tty=1
tilde() { case $1 in "$HOME"/*) printf '~%s\n' "${1#"$HOME"}" ;; *) printf '%s\n' "$1" ;; esac; }
step() { [ "$is_tty" -eq 0 ] || printf '  ⏳ %s…' "$1"; }
step_end() { [ "$is_tty" -eq 0 ] || printf '\r\033[K'; }
ok() { step_end; echo "  ✅ $1"; }
warn() { step_end; echo "  ⚠️  $1"; }
die() { step_end; echo "❌ $*" >&2; exit 1; }
ask() { # <question> <default y|n>: no when there is no terminal to ask on
  [ -t 0 ] || return 1
  printf '❓ %s ' "$1"
  read -r a || a=''
  case ${a:-$2} in y|Y|yes) return 0 ;; *) return 1 ;; esac
}
repo_count() { grep -c '^  [A-Za-z0-9._-]*:$' "$registry" 2>/dev/null || echo 0; }
next=''
add_next() { next="${next:+$next
}$1"; }

echo "🩺 t2pr doctor: getting this machine ready"

# Tools
command -v copilot >/dev/null 2>&1 || die "copilot (GitHub Copilot CLI) not found; install it first (PREREQUISITES.md)"
command -v acli >/dev/null 2>&1 || command -v gh >/dev/null 2>&1 ||
  die "no tracker CLI found; install acli (Jira) or gh (GitHub Issues), then run this again"

# Checks (about 30 s); details only when they fail
log=${TMPDIR:-/tmp}/t2pr-check-$$.log
step "testing t2pr on this machine"
if "$root/scripts/check.sh" > "$log" 2>&1; then
  ok "t2pr works on this machine"
  rm -f "$log"
else
  step_end
  echo "❌ t2pr does not work on this machine yet; the self-test says:" >&2
  tail -n 15 "$log" | sed 's/^/   /' >&2
  die "full log: $(tilde "$log")"
fi
ok "your notes and ticket records: $(tilde "$data")"

# Registry
if [ ! -f "$registry" ]; then
  repos_root=${1:-} worktrees_root=${2:-}
  echo
  echo "📝 t2pr needs to know where your repos are, and where to put a separate copy of a repo per ticket."
  if [ -z "$repos_root" ] && [ -t 0 ]; then printf '❓ Folder that holds your repos [~/repos]: '; read -r repos_root || repos_root=''; fi
  repos_root=${repos_root:-$HOME/repos}
  repos_root=$(printf '%s' "$repos_root" | sed "s#^~#$HOME#")
  [ -d "$repos_root" ] || { ask "$(tilde "$repos_root") does not exist. Create it? [y/N]" n && mkdir -p "$repos_root"; } ||
    warn "$(tilde "$repos_root") does not exist; clone your repos there, or run this again with another folder"
  if [ -z "$worktrees_root" ] && [ -t 0 ]; then printf '❓ Folder for the per-ticket copies [~/worktrees]: '; read -r worktrees_root || worktrees_root=''; fi
  worktrees_root=${worktrees_root:-$HOME/worktrees}
  worktrees_root=$(printf '%s' "$worktrees_root" | sed "s#^~#$HOME#")
  mkdir -p "$worktrees_root"
  tmp_registry=$(mktemp)
  "$root/scripts/register-repos.sh" "$repos_root" > "$tmp_registry" 2>/dev/null
  awk -v w="$worktrees_root" 'NR == 1 { print; print "worktrees_root: " w; next } { print }' "$tmp_registry" > "$registry"
  rm -f "$tmp_registry"
  ok "your repos: $(repo_count) found in $(tilde "$repos_root")"
  add_next "tell t2pr your tracker (Jira or GitHub): in $(tilde "$registry") fill the tracker: part (example: repositories.example.yaml)"
else
  rr=$(sed -n 's/^repos_root:[[:space:]]*//p' "$registry" | sed 's/[[:space:]]*#.*$//' | head -n 1)
  ok "your repos: $(repo_count) listed${rr:+ in $(tilde "$rr")}"
  grep -q '^worktrees_root:' "$registry" || add_next "tell t2pr where to put per-ticket copies: add  worktrees_root: ~/worktrees  to $(tilde "$registry")"
fi
grep -q "^    branch_pattern: ''" "$registry" &&
  add_next "tell t2pr how you name branches: in $(tilde "$registry") set branch_pattern for each repo, for example feat/<ticket>-<short-slug>"

# Guard hook: a user-level Copilot preToolUse hook. It acts only in t2pr sessions (the launchers
# mark them) and allows everything elsewhere. See scripts/guard.py.
hooks_dir=${COPILOT_HOME:-$HOME/.copilot}/hooks
mkdir -p "$hooks_dir"
guard_cmd="python3 '$root/scripts/guard.py'"
printf '{\n  "version": 1,\n  "hooks": {\n    "preToolUse": [\n      { "type": "command", "bash": "%s", "timeoutSec": 10 }\n    ]\n  }\n}\n' \
  "$(printf '%s' "$guard_cmd" | sed 's/\\/\\\\/g; s/"/\\"/g')" > "$hooks_dir/t2pr-guard.json"
ok "safety guard on: in t2pr sessions, agents cannot push, merge or change tickets without you"
echo "     ℹ️  to switch it off: rm $(tilde "$hooks_dir/t2pr-guard.json")"

# /pr-explain in every Copilot session
link=$agents_skills/pr-explain
if [ "$(readlink "$link" 2>/dev/null || true)" = "$root/.github/skills/pr-explain" ]; then
  ok "\"explain a pull request\" works in every Copilot chat (type /pr-explain)"
elif ask "Make \"explain a pull request\" available in every Copilot chat? [Y/n]" y; then
  mkdir -p "$agents_skills"
  ln -sfn "$root/.github/skills/pr-explain" "$link"
  ok "\"explain a pull request\" works in every Copilot chat (type /pr-explain)"
else
  add_next "optional: to explain pull requests in every Copilot chat, run t2pr doctor again and answer y"
fi

# Tracker access (read-only check)
if [ "${T2PR_SKIP_TRACKER_CHECK:-0}" = 1 ]; then :
else
  step "checking your tracker login"
  if out=$("$root/.github/skills/tracker/scripts/check-access.sh" 2>&1); then
    ok "$(printf '%s\n' "$out" | head -n 1) login works"
  else
    warn "no tracker login yet: $(printf '%s\n' "$out" | grep -v '^$' | tail -n 1)"
    add_next "log in to your tracker: Jira → $(tilde "$root")/.github/skills/tracker/scripts/setup-auth.sh · GitHub → gh auth login"
  fi
fi

add_next "restart Copilot chats that are open now (or type /skills reload in them)"
command -v kickoff >/dev/null 2>&1 || add_next "add the kickoff and prsum commands: $(tilde "$root")/scripts/t2pr install"
add_next "start your first ticket: kickoff <ticket key or link>   (or try: kickoff -x \"look around\", no ticket)"
echo
echo "👉 Next:"
printf '%s\n' "$next" | awk '{ printf "  %d. %s\n", NR, $0 }'
