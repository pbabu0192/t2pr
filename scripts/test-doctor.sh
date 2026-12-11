#!/bin/sh
# Tests t2pr doctor (scripts/install.sh): the step flow, the tracker and branch-name questions,
# and the no-terminal case. Stub copilot/acli/gh; the self-test is skipped (check.sh runs this).
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-doctor-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/repos" "$tmp/data" "$tmp/copilot" "$tmp/agents"

GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1 T2PR_SKIP_SELFTEST=1 T2PR_DATA_ROOT=$tmp/data
COPILOT_HOME=$tmp/copilot T2PR_AGENTS_SKILLS=$tmp/agents T2PR_STATE_DIR=$tmp/state T2PR_CONFIG_DIR=$tmp/config
export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM T2PR_SKIP_SELFTEST T2PR_DATA_ROOT COPILOT_HOME T2PR_AGENTS_SKILLS T2PR_STATE_DIR T2PR_CONFIG_DIR
printf '[user]\n\tname = t\n\temail = dev@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/copilot"
printf '#!/bin/sh\necho "Site: acme.atlassian.net"\nexit 0\n' > "$tmp/bin/acli"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/gh"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/kickoff"   # installed by t2pr install; doctor checks it
chmod +x "$tmp/bin"/*
PATH=$tmp/bin:$PATH; export PATH

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }
has() { printf '%s' "$1" | grep -Fq -- "$2"; }

repo() { # <name> <branch>...
  r=$tmp/repos/$1; shift
  git init -q "$r" && echo x > "$r/a" && git -C "$r" add -A && git -C "$r" commit -qm init
  for b in "$@"; do git -C "$r" branch "$b"; done
}
repo svc-asn feat/whu-226-error-handling feat/whu-134-mapping-fix
repo svc-infra feat-whu-301/vnet feat-whu-302/dns
repo svc-new
printf "repos_root: %s\nrepositories:\n  svc-asn:\n    path: svc-asn\n    branch_pattern: ''\n  svc-infra:\n    path: svc-infra\n    branch_pattern: ''\n  svc-new:\n    path: svc-new\n    branch_pattern: ''\n" "$tmp/repos" > "$tmp/data/repositories.local.yaml"
cp "$tmp/data/repositories.local.yaml" "$tmp/registry.start"
reg=$tmp/data/repositories.local.yaml

# No terminal: nothing is asked, nothing is guessed into the file, Next says to run it in a terminal.
out=$("$root/scripts/install.sh" < /dev/null 2>&1) || true
has "$out" '[1/6] Test t2pr' && has "$out" '[6/6] Copilot' && ok "doctor: six numbered steps, each with its reason" || bad "doctor: steps ($out)"
has "$out" 'run t2pr doctor in a terminal' && ! grep -q '^tracker:' "$reg" && ok "doctor without a terminal: asks nothing, says to run it in a terminal" ||
  bad "doctor without a terminal ($out)"

# A terminal: answers typed in order.
cp "$tmp/registry.start" "$reg"
out=$(printf '1\n\n\ny\ny\n' | T2PR_INTERACTIVE=1 "$root/scripts/install.sh" 2>&1) || true
grep -q '^  kind: jira$' "$reg" && grep -q '^    site: acme.atlassian.net$' "$reg" && grep -q '^    project: WHU$' "$reg" &&
  ok "tracker: Jira, site from the login, project key guessed from branch names" || bad "tracker ($(cat "$reg"))"
awk '/^  svc-asn:/{c=1} /^  svc-infra:/{c=0} c && /branch_pattern: feat\/<ticket>-<short-slug>$/{f=1} END{exit !f}' "$reg" &&
  awk '/^  svc-infra:/{c=1} /^  svc-new:/{c=0} c && /branch_pattern: feat-<ticket>\/<short-slug>$/{f=1} END{exit !f}' "$reg" &&
  awk '/^  svc-new:/{c=1} c && /branch_pattern: feat\/<ticket>-<short-slug>$/{f=1} END{exit !f}' "$reg" &&
  ok "branch names: each repo's own shape; default for a repo with no ticket branches" || bad "branch names ($(cat "$reg"))"
has "$out" 'Jira login works' && [ -L "$tmp/agents/pr-explain" ] && [ -L "$tmp/agents/kickoff" ] && [ -f "$tmp/copilot/hooks/t2pr-guard.json" ] &&
  ok "login checked, guard on, /pr-explain and /kickoff linked" || bad "login, guard, link ($out)"
has "$out" '🎉 Ready.' && has "$out" 'kickoff WHU-123' && ok "ends ready, with a kickoff example in the team's key" || bad "ready ($out)"

# Run again: done steps pass, nothing is asked.
out=$("$root/scripts/install.sh" < /dev/null 2>&1) || true
has "$out" '🎉 Ready.' && ! has "$out" '❓' && ok "a second run: everything passes, no questions" || bad "second run ($out)"

[ "$fails" -eq 0 ] || { echo "$fails doctor test(s) failed" >&2; exit 1; }
echo "all doctor tests passed"
