#!/bin/sh
set -eu

# Behaviour tests for scripts/guard.py. Run by check.sh; runs alone too.
# usage: test-guard.sh

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
guard=$script_dir/guard.py
tmp_root=${TMPDIR:-/tmp}
tmp=${tmp_root%/}/t2pr-guard-test-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/task-ok" "$tmp/task-no"
failed=0
no() { echo "test-guard: $1" >&2; failed=1; }

cat > "$tmp/task-ok/status.yaml" <<'EOF'
ticket: "PROJ-1"
approvals:
  scope:
    approved: false
  implementation:
    approved: true
    by: "owner"
  tracker_mutation:
    approved: false
  teardown:
    approved: true
EOF
sed 's/approved: true/approved: false/' "$tmp/task-ok/status.yaml" > "$tmp/task-no/status.yaml"

# payload <command> : camelCase input with toolArgs as a JSON string, as Copilot may send it.
payload() {
  python3 -I -c 'import json,sys; print(json.dumps({"toolName": "bash", "cwd": "/tmp", "toolArgs": json.dumps({"command": sys.argv[1]})}))' "$1"
}

run() { # scope taskdir command -> exit code
  payload "$3" | env T2PR_GUARD_NO_PARENTS=1 T2PR_SESSION=1 T2PR_SCOPE="$1" T2PR_TASK_DIR="$2" \
    python3 -I "$guard" >"$tmp/out" 2>"$tmp/err" && echo 0 || echo $?
}

deny() { # scope command [taskdir]
  code=$(run "$1" "${3:-$tmp/task-no}" "$2")
  [ "$code" = 2 ] || no "want DENY ($1): $2 (exit $code)"
}
allow() { # scope command [taskdir]
  code=$(run "$1" "${3:-$tmp/task-no}" "$2")
  [ "$code" = 0 ] || no "want ALLOW ($1): $2 (exit $code: $(cat "$tmp/err"))"
}

# Plain and wrapped forms of a denied command.
deny kickoff 'git push origin feat/x'
deny kickoff '/usr/bin/git push'
deny kickoff 'git -C /repo push'
deny kickoff 'git -c user.name=x push'
deny kickoff 'git --no-pager push'
deny kickoff "sh -c 'git push'"
deny kickoff 'bash -lc "cd /repo && git push --force"'
deny kickoff 'echo done; git commit -m wip'
deny kickoff 'true && git push'
deny kickoff 'echo $(git push)'
deny kickoff 'echo `git push`'
deny kickoff 'env FOO=1 git push'
deny kickoff 'FOO=1 git push'
deny kickoff 'nohup git push &'
deny kickoff 'timeout 5 git commit -m x'
deny kickoff 'echo x | xargs git push'
deny kickoff 'gh pr merge 5 --squash'
deny kickoff 'gh pr create --fill'
deny kickoff 'gh issue create -R o/r --title t'
deny kickoff 'acli jira workitem create --project PROJ --type Story'
deny kickoff 'acli jira workitem transition --key PROJ-1 --status Done'
deny kickoff 'git checkout .'
allow kickoff 'git checkout main'
allow kickoff 'git status && git log --oneline -3'
allow kickoff 'git pushd'  # a different word, not "push"
allow kickoff "echo 'git push is denied'"
allow kickoff 'gh pr view 5 --json title'
allow kickoff 'gh pr comment 5 --body hi'
allow kickoff 'acli jira workitem view PROJ-1'

# gh api: reads pass, writes are blocked except PR comments, thread replies and resolves.
allow kickoff 'gh api repos/o/r/pulls/5'
allow kickoff 'gh api -X GET search/issues -f q=repo:o/r'
allow kickoff "gh api graphql -f query='query { viewer { login } }'"
deny kickoff 'gh api -X PUT repos/o/r/pulls/5/merge'
deny kickoff 'gh api repos/o/r/issues/5 -f state=closed'
deny kickoff 'gh api --method DELETE repos/o/r/git/refs/heads/x'
deny kickoff "gh api graphql -f query='mutation { mergePullRequest(input: {pullRequestId: \"x\"}) { clientMutationId } }'"
allow kickoff 'gh api repos/o/r/pulls/5/comments/7/replies -f body=thanks'
allow kickoff 'gh api repos/o/r/issues/5/comments -f body=hi'
allow kickoff "gh api graphql -f query='mutation(\$id: ID!) { resolveReviewThread(input: {threadId: \$id}) { thread { id } } }' -f id=T1"
deny kickoff "gh api graphql -f query='mutation { resolveReviewThread(input: {threadId: \"x\"}) { thread { id } } mergePullRequest(input: {pullRequestId: \"y\"}) { clientMutationId } }'"
deny kickoff 'gh api graphql -F query=@/nonexistent/q.graphql'

# prsum is read-only.
deny prsum 'gh pr comment 5 --body hi'
deny prsum 'gh api repos/o/r/pulls/5/comments/7/replies -f body=thanks'
deny prsum 'git fetch origin'
deny prsum 'git switch main'
allow prsum 'gh pr diff 5 -R o/r'
allow kickoff 'git fetch origin'

# Approval gates.
deny kickoff 'git worktree add ../wt -b feat/x'
allow kickoff 'git worktree add ../wt -b feat/x' "$tmp/task-ok"
deny kickoff 'git worktree remove ../wt'
allow kickoff 'git worktree remove ../wt' "$tmp/task-ok"
deny kickoff 'git -C /repo worktree add ../wt' ''
grep -Fq 'approvals.implementation.approved' "$tmp/err" || no "worktree deny must name the approval field"
deny prsum 'git worktree add ../wt' "$tmp/task-no"

# Deny output: JSON decision and reason.
run kickoff "$tmp/task-no" 'git push' >/dev/null
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["permissionDecision"]=="deny" and "git push" in d["permissionDecisionReason"]' "$tmp/out" ||
  no "deny must print permissionDecision and a reason naming the command"

# Input formats: PascalCase tool_input object; toolArgs as an object; tools without a command.
code=$(printf '{"tool_name":"Bash","tool_input":{"command":"git push"}}' |
  env T2PR_GUARD_NO_PARENTS=1 T2PR_SESSION=1 T2PR_SCOPE=kickoff python3 -I "$guard" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 2 ] || no "PascalCase tool_input must be read (exit $code)"
code=$(printf '{"toolName":"bash","toolArgs":{"command":"git push"}}' |
  env T2PR_GUARD_NO_PARENTS=1 T2PR_SESSION=1 python3 -I "$guard" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 2 ] || no "toolArgs as an object must be read, default scope kickoff (exit $code)"
code=$(printf '{"toolName":"edit","toolArgs":{"path":"a.txt"}}' |
  env T2PR_GUARD_NO_PARENTS=1 T2PR_SESSION=1 python3 -I "$guard" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 0 ] || no "a tool with no command must pass (exit $code)"

# Outside t2pr: everything passes.
code=$(payload 'git push' | env -u T2PR_SESSION T2PR_GUARD_NO_PARENTS=1 python3 -I "$guard" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 0 ] || no "outside a t2pr session the guard must allow (exit $code)"

# Session found through a marker on a parent process id, when the hook inherits no variables.
# The sh stands in for Copilot: it writes its own marker, then runs the guard as a child
# (the trailing "true" keeps sh from exec-ing the guard in its place).
marker=$script_dir/session-marker.sh
state=$tmp/state
code=$(payload 'git push' | env -u T2PR_SESSION -u T2PR_SCOPE T2PR_STATE_DIR="$state" \
  sh -c "'$marker' \$\$ kickoff '$tmp/task-no' && python3 -I '$guard'; rc=\$?; exit \$rc" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 2 ] || no "the guard must find the session through a parent's marker (exit $code)"
code=$(payload 'git worktree add ../wt' | env -u T2PR_SESSION T2PR_STATE_DIR="$state" \
  sh -c "'$marker' \$\$ kickoff '$tmp/task-ok' && python3 -I '$guard'; rc=\$?; exit \$rc" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 0 ] || no "the marker must carry the task folder for approvals (exit $code)"
code=$(payload 'git push' | env -u T2PR_SESSION T2PR_STATE_DIR="$state" sh -c "python3 -I '$guard'; rc=\$?; exit \$rc" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 0 ] || no "a parent without a marker is not a t2pr session (exit $code)"
mkdir -p "$state/sessions"
printf 'T2PR_SESSION=1\n' > "$state/sessions/999999"
T2PR_STATE_DIR="$state" "$marker" $$ prsum >/dev/null
[ ! -f "$state/sessions/999999" ] || no "session-marker.sh must remove markers of dead processes"
grep -q 'T2PR_SCOPE=prsum' "$state/sessions/$$" || no "session-marker.sh must write the scope"
if T2PR_STATE_DIR="$state" "$marker" abc kickoff >/dev/null 2>&1; then no "session-marker.sh must reject a bad pid"; fi
if T2PR_STATE_DIR="$state" "$marker" $$ other >/dev/null 2>&1; then no "session-marker.sh must reject a bad scope"; fi

# Fast: a hook timeout fails open.
start=$(python3 -I -c 'import time; print(time.time())')
run kickoff "$tmp/task-no" 'bash -c "git status; git log"' >/dev/null
end=$(python3 -I -c 'import time; print(time.time())')
python3 -I -c 'import sys; sys.exit(0 if float(sys.argv[2]) - float(sys.argv[1]) < 2 else 1)' "$start" "$end" ||
  no "guard must answer in under 2 seconds"

[ "$failed" -eq 0 ] || exit 1
echo "guard tests passed"
