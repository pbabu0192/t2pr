#!/bin/sh
# t2pr doctor: gets a machine ready, one step at a time. Each step says why it matters, checks,
# and asks only when it must; nothing to edit by hand. Safe to run again: done steps just pass.
# usage: install.sh [repos_root] [worktrees_root]      (t2pr doctor runs it)
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")   # t2pr code (the engine in new mode)
. "$script_dir/roots.sh"
data=$data_root                 # notes and records (the data repo in new mode; else = root)
registry=$data/repositories.local.yaml
agents_skills=${T2PR_AGENTS_SKILLS:-$HOME/.agents/skills}
total=6

is_tty=0
[ -t 1 ] && is_tty=1
tilde() { case $1 in "$HOME"/*) printf '~%s\n' "${1#"$HOME"}" ;; *) printf '%s\n' "$1" ;; esac; }
step() { [ "$is_tty" -eq 0 ] || printf '  ⏳ %s…' "$1"; }
step_end() { [ "$is_tty" -eq 0 ] || printf '\r\033[K'; }
ok() { step_end; echo "  ✅ $1"; }
warn() { step_end; echo "  ⚠️  $1"; }
die() { step_end; echo "❌ $*" >&2; exit 1; }
interactive() { [ -t 0 ] || [ "${T2PR_INTERACTIVE:-0}" = 1 ]; }
ask() { # <question> <default y|n>: no when there is no terminal to ask on
  interactive || return 1
  printf '❓ %s ' "$1"
  read -r a || a=''
  case ${a:-$2} in y|Y|yes) return 0 ;; *) return 1 ;; esac
}
n_step=0
section() { # <title> <why>
  n_step=$((n_step + 1))
  echo
  echo "[$n_step/$total] $1"
  echo "      $2"
}
repo_count() { grep -c '^  [A-Za-z0-9._-]*:$' "$registry" 2>/dev/null || echo 0; }
next=''
add_next() { next="${next:+$next
}$1"; }
. "$script_dir/doctor-fix.sh"

echo "🩺 t2pr doctor: let's get this machine ready ($total steps)"

# 1. Test
section "Test t2pr" "Makes sure t2pr runs on this machine."
command -v copilot >/dev/null 2>&1 || die "install GitHub Copilot CLI first (copilot): see PREREQUISITES.md"
command -v acli >/dev/null 2>&1 || command -v gh >/dev/null 2>&1 ||
  die "install acli (for Jira) or gh (for GitHub Issues) first: see PREREQUISITES.md"
if [ "${T2PR_SKIP_SELFTEST:-0}" = 1 ]; then
  ok "t2pr works (self-test skipped)"
else
  log=${TMPDIR:-/tmp}/t2pr-check-$$.log
  step "testing (about 30 seconds)"
  if "$root/scripts/check.sh" > "$log" 2>&1; then
    ok "t2pr works"
    rm -f "$log"
  else
    step_end
    echo "❌ t2pr does not work on this machine yet; the self-test says:" >&2
    tail -n 15 "$log" | sed 's/^/   /' >&2
    die "full log: $(tilde "$log")"
  fi
fi

# 2. Repos
section "Your repos" "t2pr starts each ticket in the repo that owns it, in a separate copy per ticket."
if [ ! -f "$registry" ]; then
  repos_root=${1:-} worktrees_root=${2:-}
  if [ -z "$repos_root" ] && interactive; then printf '❓ Folder that holds your repos [~/repos]: '; read -r repos_root || repos_root=''; fi
  repos_root=$(printf '%s' "${repos_root:-$HOME/repos}" | sed "s#^~#$HOME#")
  [ -d "$repos_root" ] || { ask "$(tilde "$repos_root") does not exist. Create it? [y/N]" n && mkdir -p "$repos_root"; } ||
    warn "$(tilde "$repos_root") does not exist yet: clone your repos there, then run t2pr doctor again"
  if [ -z "$worktrees_root" ] && interactive; then printf '❓ Folder for the per-ticket copies [~/worktrees]: '; read -r worktrees_root || worktrees_root=''; fi
  worktrees_root=$(printf '%s' "${worktrees_root:-$HOME/worktrees}" | sed "s#^~#$HOME#")
  mkdir -p "$worktrees_root" "$(dirname "$registry")"
  tmp_registry=$(mktemp)
  "$root/scripts/register-repos.sh" "$repos_root" > "$tmp_registry" 2>/dev/null || true
  awk -v w="$worktrees_root" 'NR == 1 { print; print "worktrees_root: " w; next } { print }' "$tmp_registry" > "$registry"
  rm -f "$tmp_registry"
fi
rr=$(registry_value repos_root)
ok "$(repo_count) repos${rr:+ in $(tilde "$(printf '%s' "$rr" | sed "s#^~#$HOME#")")}"
if ! grep -q '^worktrees_root:' "$registry"; then
  printf 'worktrees_root: %s\n' "$HOME/worktrees" | cat - "$registry" > "$registry.tmp.$$" && mv "$registry.tmp.$$" "$registry"
fi
ok "per-ticket copies go to $(tilde "$(registry_value worktrees_root | sed "s#^~#$HOME#")")"
[ "$data" = "$root" ] || echo "      (your notes and ticket records: $(tilde "$data"))"

# 3. Tickets
section "Your tickets" "t2pr reads the ticket before it plans anything."
just_set=0
fix_tracker
kind=$(tracker_kind)
[ "$just_set" -eq 1 ] || case $kind in
  jira) ok "Jira$(p=$(awk '/^tracker:/{t=1;next} t&&/^[^ #]/{exit} t&&$1=="project:"{print $2;exit}' "$registry"); printf '%s' "${p:+, project $p}")" ;;
  github) ok "GitHub Issues" ;;
  '') warn "not set yet" ;;
esac

# 4. Login
section "Tracker login" "So t2pr can read your tickets (it changes a ticket only after you approve)."
if [ -n "$kind" ]; then fix_login; else warn "skipped: set your tickets first (step 3)"; fi

# 5. Branch names
section "Branch names" "t2pr names each ticket's branch the way your team does."
just_set=0
fix_branches
[ "$just_set" -eq 1 ] || grep -q "^    branch_pattern: ''" "$registry" || ok "branch names set for every repo"

# 6. Copilot
section "Copilot" "A safety guard for t2pr sessions, and pull-request explanations in every chat."
# Guard hook: a user-level Copilot preToolUse hook. It acts only in t2pr sessions (the launchers
# mark them) and allows everything elsewhere. See scripts/guard.py.
hooks_dir=${COPILOT_HOME:-$HOME/.copilot}/hooks
mkdir -p "$hooks_dir"
guard_cmd="python3 '$root/scripts/guard.py'"
printf '{\n  "version": 1,\n  "hooks": {\n    "preToolUse": [\n      { "type": "command", "bash": "%s", "timeoutSec": 10 }\n    ]\n  }\n}\n' \
  "$(printf '%s' "$guard_cmd" | sed 's/\\/\\\\/g; s/"/\\"/g')" > "$hooks_dir/t2pr-guard.json"
ok "safety guard on: agents cannot push, merge or change tickets without you"
# Status line: session topic always, recap after 2 idle minutes. A status line set before is
# kept and shown under t2pr's rows. See scripts/statusline.py.
case $(python3 "$root/scripts/statusline.py" --install 2>/dev/null || echo skipped) in
  set|kept) ok "status line on: session topic, and a recap when you come back" ;;
  *) warn "status line not set: Copilot's settings.json could not be read as JSON" ;;
esac
link=$agents_skills/pr-explain
if [ "$(readlink "$link" 2>/dev/null || true)" = "$root/.github/skills/pr-explain" ]; then
  ok "/pr-explain works in every Copilot chat"
elif ask "Use /pr-explain (explain a pull request) in every Copilot chat, not only in t2pr? [Y/n]" y; then
  mkdir -p "$agents_skills"
  ln -sfn "$root/.github/skills/pr-explain" "$link"
  ok "/pr-explain works in every Copilot chat"
else
  ok "/pr-explain only in t2pr sessions (prsum <PR> works everywhere)"
fi
command -v kickoff >/dev/null 2>&1 || add_next "add the kickoff and prsum commands: $(tilde "$root")/scripts/t2pr install"

echo
if [ -z "$next" ]; then
  proj=$(awk '/^tracker:/{t=1;next} t&&/^[^ #]/{exit} t&&$1=="project:"{print $2;exit}' "$registry" 2>/dev/null || true)
  echo "🎉 Ready."
  echo "   1. restart the Copilot chats that are open now"
  echo "   2. start a ticket: kickoff ${proj:-PROJ}-123   (your ticket key or link)"
else
  echo "👉 Almost ready. Still to do:"
  printf '%s\n' "$next" | awk '{ printf "   %d. %s\n", NR, $0 }'
fi
