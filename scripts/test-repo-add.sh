#!/bin/sh
# Tests scripts/repo-add.sh (t2pr repo add) on a fixture data repo and local git repos.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-repo-add-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/repos" "$tmp/data" "$tmp/elsewhere"
GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1; export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
printf '[user]\n\tname = t\n\temail = t@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
T2PR_DATA_ROOT=$tmp/data; export T2PR_DATA_ROOT
reg=$tmp/data/repositories.local.yaml

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }
has() { printf '%s' "$1" | grep -Fq -- "$2"; }
add() { "$script_dir/repo-add.sh" "$@" 2>&1 </dev/null; }
iadd() { # <answers> <args>: answers the questions, one per line
  in=$1; shift; printf '%b' "$in" | T2PR_INTERACTIVE=1 "$script_dir/repo-add.sh" "$@" 2>&1
}
entry() { awk -v n="  $1:" '$0 == n { f = 1; next } f && /^  [^ ]/ { exit } f && /^[^ ]/ { exit } f { print }' "$reg"; }

mkrepo() { # <dir> [branch ...]: a repo with one commit and the given branches
  d=$1; shift
  git init -q "$d" && git -C "$d" commit -q --allow-empty -m init
  for b in "$@"; do git -C "$d" branch "$b"; done
}

# A path under repos_root, with ticket branches: relative path, pattern from its branches.
mkrepo "$tmp/repos/svc-a" fix/abc-1-one fix/abc-2-two
cat > "$reg" <<EOF
repos_root: $tmp/repos
worktrees_root: $tmp/wt

repositories:
  old-svc:   # keep me
    path: old-svc
    default_branch: main
    branch_pattern: feat/<ticket>_<short-slug>
    instructions:
      - "run make test"

tracker:
  kind: github
EOF
out=$(add "$tmp/repos/svc-a") || bad "add path: exit $?: $out"
has "$out" "svc-a added" && ok "add by path" || bad "add by path: $out"
awk '/^  svc-a:/{f=1} f&&/path:/{print;exit}' "$reg" | grep -q 'path: svc-a$' && ok "path relative to repos_root" || bad "relative path: $(cat "$reg")"
grep -q 'branch_pattern: fix/<ticket>-<short-slug>' "$reg" && ok "pattern from recent branches" || bad "pattern: $(cat "$reg")"
grep -q '^  old-svc:   # keep me' "$reg" && grep -q '^  kind: github' "$reg" && ok "other entries and comments kept" || bad "kept: $(cat "$reg")"
awk '/^repositories:/{r=1} /^tracker:/{t=1} r&&!t&&/^  svc-a:/{f=1} END{exit !f}' "$reg" && ok "entry inside the repositories block" || bad "placement: $(cat "$reg")"

# Duplicate name: refused, file unchanged.
before=$(cat "$reg")
if out=$(add "$tmp/repos/svc-a"); then bad "duplicate accepted: $out"; else
  [ "$(cat "$reg")" = "$before" ] && has "$out" "already in the registry" && ok "duplicate refused, file unchanged" || bad "duplicate: $out"
fi

# A path outside repos_root, no ticket branches: absolute path, pattern from the other entries.
mkrepo "$tmp/elsewhere/svc-b"
out=$(add "$tmp/elsewhere/svc-b" --name b) || bad "add outside: $out"
awk '/^  b:/{f=1} f&&/path:/{print;exit}' "$reg" | grep -Fq "path: $tmp/elsewhere/svc-b" && ok "absolute path outside repos_root, --name" || bad "outside: $(cat "$reg")"
has "$out" "same as your other repos" && ok "pattern falls back to the other entries" || bad "fallback: $out"
has "$out" "no AGENTS.md" && ok "hint when the repo has no AGENTS.md" || bad "agents hint: $out"

# A URL is cloned into repos_root; default branch from origin/HEAD.
mkrepo "$tmp/elsewhere/origin-c"
git -C "$tmp/elsewhere/origin-c" checkout -q -b develop
out=$(add "file://$tmp/elsewhere/origin-c" --branch-pattern 'feature/<ticket>') || bad "add url: $out"
[ -d "$tmp/repos/origin-c/.git" ] && ok "url cloned into repos_root" || bad "clone: $out"
awk '/^  origin-c:/{f=1} f&&/default_branch:/{print;exit}' "$reg" | grep -q 'default_branch: develop' && ok "default branch from origin/HEAD" || bad "branch: $(cat "$reg")"
grep -q 'branch_pattern: feature/<ticket>$' "$reg" && ok "--branch-pattern used" || bad "flag: $(cat "$reg")"

# Terminal: the same set as old-svc (1st repo), reuse after a yes: its branch names and rules.
mkrepo "$tmp/repos/svc-e" fix/abc-9-x
out=$(iadd '1\ny\n' "$tmp/repos/svc-e") || bad "reuse: $out"
e=$(entry svc-e)
has "$out" "Settings of old-svc" && has "$out" "run make test" && ok "shows the settings it will reuse" || bad "reuse shown: $out"
has "$e" "branch_pattern: feat/<ticket>_<short-slug>" && has "$e" '- "run make test"' && ok "reuse copies branch names and rules" || bad "reuse: $e"

# Terminal: a reuse declined falls back to questions; Enter keeps the detected values.
mkrepo "$tmp/repos/svc-f" fix/abc-3-y
out=$(iadd '1\nn\n\n\n\n' "$tmp/repos/svc-f") || bad "decline: $out"
e=$(entry svc-f)
has "$e" "branch_pattern: fix/<ticket>-<short-slug>" && has "$e" "instructions: []" && ok "declined reuse asks; Enter keeps detected values" || bad "decline: $e"

# Terminal: not part of the set; every value from the answers.
mkrepo "$tmp/repos/svc-g"
out=$(iadd 'n\ndevelop\nrel/<ticket>\nrun make lint; no "mocks"\n' "$tmp/repos/svc-g") || bad "manual: $out"
e=$(entry svc-g)
has "$e" "default_branch: develop" && has "$e" "branch_pattern: rel/<ticket>" && has "$e" '- "run make lint"' && has "$e" '- "no \"mocks\""' && ok "no: every value asked" || bad "manual: $e"
iadd 'x\n\n\n\n' "$tmp/repos/svc-g" >/dev/null && bad "duplicate in terminal accepted" || ok "duplicate refused before any question"

# An empty registry block ({}) becomes a real block.
mkrepo "$tmp/repos/svc-d"
printf 'repos_root: %s\n\nrepositories: {}   # none yet\n' "$tmp/repos" > "$reg"
out=$(add "$tmp/repos/svc-d") || bad "add to {}: $out"
grep -q '^repositories:$' "$reg" && grep -q '^  svc-d:$' "$reg" && grep -q 'branch_pattern: feat/<ticket>-<short-slug>' "$reg" && ok "empty block filled, default pattern" || bad "empty: $(cat "$reg")"

# Not a git repo; no registry.
mkdir -p "$tmp/plain"
add "$tmp/plain" >/dev/null && bad "plain folder accepted" || ok "plain folder refused"
rm "$reg"
add "$tmp/repos/svc-d" >/dev/null && bad "no registry accepted" || ok "no registry refused"

[ "$fails" -eq 0 ] || { echo "$fails repo-add test(s) failed" >&2; exit 1; }
echo "all repo-add tests passed"
