#!/bin/sh
# Tests the shipped delivery skills' scripts (start-work, finish-work, verify-change) in a temp folder:
# worktree placement from the registry, the t2pr guard gate inside the scripts, finish-work refusals,
# and verify-change keeping its config in the workbench, not in the engine.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
skills=$root/.github/skills
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-delivery-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/data" "$tmp/task"

GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1 T2PR_STATE_DIR=$tmp/state T2PR_CONFIG_DIR=$tmp/config
T2PR_GUARD_NO_PARENTS=1 T2PR_DATA_ROOT=$tmp/data
export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM T2PR_STATE_DIR T2PR_CONFIG_DIR T2PR_GUARD_NO_PARENTS T2PR_DATA_ROOT
unset T2PR_SESSION T2PR_SCOPE T2PR_TASK_DIR T2PR_ENGINE_ROOT VERIFY_CHANGE_ROOT VERIFY_CHANGE_CONFIG 2>/dev/null || true
printf '[user]\n\tname = t\n\temail = t@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
printf '#!/bin/sh\necho "[]"\n' > "$tmp/bin/gh" && chmod +x "$tmp/bin/gh"   # no PRs
PATH=$tmp/bin:$PATH; export PATH

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }

# An app repo with an origin, and a workbench registry naming the worktrees root.
git init -q --bare "$tmp/origin.git"
git clone -q "$tmp/origin.git" "$tmp/svc" 2>/dev/null
echo a > "$tmp/svc/a.txt" && git -C "$tmp/svc" add -A && git -C "$tmp/svc" commit -qm init && git -C "$tmp/svc" push -q origin main
printf 'repos_root: %s\nworktrees_root: %s/wt  # comment\nrepositories:\n  svc:\n    path: svc\n' "$tmp" "$tmp" > "$tmp/data/repositories.local.yaml"
status() { # <implementation> <teardown>
  printf 'state: implementing\napprovals:\n  implementation:\n    approved: %s\n  teardown:\n    approved: %s\n' "$1" "$2" > "$tmp/task/status.yaml"
}
new_wt=$skills/start-work/scripts/new-worktree.sh
rm_wt=$skills/finish-work/scripts/remove-worktree.sh
st_wt=$skills/finish-work/scripts/worktree-status.sh

# start-work
out=$("$new_wt" "$tmp/svc" main feat/proj-1-first 2>&1) && [ -d "$tmp/wt/svc/proj-1-first" ] &&
  ok "start-work: worktree under the registry's worktrees_root" || bad "start-work: worktrees_root ($out)"

status false false
set +e
out=$(T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR=$tmp/task "$new_wt" "$tmp/svc" main feat/proj-2-gated 2>&1); rc=$?
set -e
[ "$rc" -eq 4 ] && [ ! -e "$tmp/wt/svc/proj-2-gated" ] && ok "start-work: guard stops it without implementation approval" ||
  bad "start-work: guard gate (rc $rc, $out)"
status true false
T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR=$tmp/task "$new_wt" "$tmp/svc" main feat/proj-2-gated >/dev/null 2>&1 &&
  [ -d "$tmp/wt/svc/proj-2-gated" ] && ok "start-work: runs once implementation is approved" || bad "start-work: approved run"

# finish-work refusals
echo dirty > "$tmp/wt/svc/proj-1-first/dirty.txt"
set +e; out=$("$rm_wt" "$tmp/wt/svc/proj-1-first" 2>&1); rc=$?; set -e
[ "$rc" -eq 3 ] && printf '%s' "$out" | grep -q 'BLOCK=uncommitted' && [ -d "$tmp/wt/svc/proj-1-first" ] &&
  ok "finish-work: refuses uncommitted changes" || bad "finish-work: uncommitted ($rc)"
rm "$tmp/wt/svc/proj-1-first/dirty.txt"
echo b > "$tmp/wt/svc/proj-1-first/b.txt" && git -C "$tmp/wt/svc/proj-1-first" add -A && git -C "$tmp/wt/svc/proj-1-first" commit -qm local
set +e; out=$("$rm_wt" "$tmp/wt/svc/proj-1-first" 2>&1); rc=$?; set -e
[ "$rc" -eq 3 ] && printf '%s' "$out" | grep -q 'exist nowhere but this worktree' &&
  ok "finish-work: refuses commits that exist only in the worktree" || bad "finish-work: local-only commits ($rc $out)"
git -C "$tmp/wt/svc/proj-1-first" push -q -u origin feat/proj-1-first 2>/dev/null
echo c > "$tmp/wt/svc/proj-1-first/c.txt" && git -C "$tmp/wt/svc/proj-1-first" add -A && git -C "$tmp/wt/svc/proj-1-first" commit -qm unpushed
set +e; out=$("$rm_wt" "$tmp/wt/svc/proj-1-first" 2>&1); rc=$?; set -e
[ "$rc" -eq 3 ] && printf '%s' "$out" | grep -q 'not pushed' && ok "finish-work: refuses unpushed commits" || bad "finish-work: unpushed ($rc)"
printf '#!/bin/sh\necho %s\n' "'[{\"number\":7,\"state\":\"OPEN\",\"isDraft\":false,\"url\":\"u\"}]'" > "$tmp/bin/gh"
git -C "$tmp/wt/svc/proj-1-first" push -q 2>/dev/null
set +e; out=$("$rm_wt" "$tmp/wt/svc/proj-1-first" 2>&1); rc=$?; set -e
[ "$rc" -eq 3 ] && printf '%s' "$out" | grep -q 'PR #7 is still open' && ok "finish-work: refuses an open PR" || bad "finish-work: open PR ($rc)"
printf '#!/bin/sh\necho "[]"\n' > "$tmp/bin/gh"
set +e; out=$("$rm_wt" "$tmp/svc" 2>&1); rc=$?; set -e
[ "$rc" -eq 3 ] && printf '%s' "$out" | grep -q 'main checkout' && ok "finish-work: refuses the main checkout" || bad "finish-work: main checkout ($rc)"

# finish-work guard gate, then removal
status true false
set +e; out=$(T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR=$tmp/task "$rm_wt" "$tmp/wt/svc/proj-1-first" 2>&1); rc=$?; set -e
[ "$rc" -eq 4 ] && [ -d "$tmp/wt/svc/proj-1-first" ] && ok "finish-work: guard stops it without teardown approval" || bad "finish-work: guard gate ($rc)"
status true true
T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR=$tmp/task "$rm_wt" "$tmp/wt/svc/proj-1-first" >/dev/null 2>&1 &&
  [ ! -e "$tmp/wt/svc/proj-1-first" ] && ok "finish-work: removes once teardown is approved" || bad "finish-work: approved removal"
"$st_wt" "$tmp/wt/svc/proj-2-gated" | grep -q '^BRANCH=feat/proj-2-gated$' && ok "finish-work: status report reads the branch" || bad "finish-work: status report"

# verify-change keeps config and runs in the workbench, never in the engine
echo d >> "$tmp/svc/a.txt"
out=$(bash "$skills/verify-change/scripts/worktree.sh" prep "$tmp/svc" 2>&1) || true
printf '%s' "$out" | grep -qx "CONFIG=$tmp/data/verify-change" && printf '%s' "$out" | grep -qx "ROOT=$tmp/data/verify-change/runs" &&
  [ -f "$tmp/data/verify-change/runs/.verify-change-root" ] &&
  ok "verify-change: config and runs in the workbench's verify-change/" || bad "verify-change: workbench config ($out)"
[ ! -e "$skills/verify-change/settings.env" ] && [ ! -e "$skills/verify-change/related-repos.yml" ] &&
  ok "verify-change: nothing written into the skill folder" || bad "verify-change: wrote into the skill folder"

# verify-change card: a report with only a missing companion change (no Defects) renders (was KeyError).
printf '# Verification: feat vs main\nVerdict: GAPS\n\n## Defects\nNone found.\n\n## Missing companion changes\n- docs/api.md not updated — add the new field\n' > "$tmp/report.md"
if out=$(python3 "$skills/verify-change/scripts/card.py" "$tmp/report.md" 2>&1) &&
  printf '%s' "$out" | grep -q 'Missing: docs/api.md not updated'; then
  ok "verify-change card: missing companion change renders"
else bad "verify-change card: missing companion change ($out)"; fi

[ "$fails" -eq 0 ] || { echo "$fails delivery skill test(s) failed" >&2; exit 1; }
echo "all delivery skill tests passed"
