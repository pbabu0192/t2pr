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

data=$tmp/data
mkdir -p "$data/.git" "$data/knowledge" "$data/nested/.git" "$tmp/engine" "$tmp/app/.git" "$tmp/app/sub"
ln -s "$tmp/app/sub" "$data/link"
run() { # scope taskdir command [cwd] -> exit code
  python3 -I -c 'import json,sys; print(json.dumps({"toolName": "bash", "cwd": sys.argv[2], "toolArgs": json.dumps({"command": sys.argv[1]})}))' "$3" "${4:-/tmp}" |
    env T2PR_GUARD_NO_PARENTS=1 T2PR_SESSION=1 T2PR_SCOPE="$1" T2PR_TASK_DIR="$2" \
      T2PR_ENGINE_ROOT="$tmp/engine" T2PR_DATA_ROOT="${DATA_ROOT-$data}" \
      python3 -I "$guard" >"$tmp/out" 2>"$tmp/err" && echo 0 || echo $?
}

deny() { # scope command [taskdir]
  code=$(run "$1" "${3:-$tmp/task-no}" "$2")
  [ "$code" = 2 ] || no "want DENY ($1): $2 (exit $code)"
}
allow() { # scope command [taskdir] [cwd]
  code=$(run "$1" "${3:-$tmp/task-no}" "$2" "${4:-/tmp}")
  [ "$code" = 0 ] && [ ! -s "$tmp/out" ] || no "want ALLOW ($1): $2 (exit $code: $(cat "$tmp/err"))"
}
ask() { # scope command [cwd] : Copilot asks the owner first
  code=$(run "$1" "$tmp/task-no" "$2" "${3:-/tmp}")
  [ "$code" = 0 ] && grep -q '"permissionDecision": "ask"' "$tmp/out" ||
    no "want ASK ($1): $2 (exit $code: $(cat "$tmp/out" "$tmp/err"))"
}

# Owner-approved outward writes: plain and wrapped forms ask the owner.
ask kickoff 'git push origin feat/x'
ask kickoff '/usr/bin/git push'
ask kickoff 'git -C /repo push'
ask kickoff 'git -c user.name=x push'
ask kickoff 'git --no-pager push'
ask kickoff "sh -c 'git push'"
ask kickoff 'echo done; git commit -m wip'
ask kickoff 'true && git push'
ask kickoff 'echo $(git push)'
ask kickoff 'echo `git push`'
ask kickoff 'env FOO=1 git push'
ask kickoff 'FOO=1 git push'
ask kickoff 'nohup git push &'
ask kickoff 'timeout 5 git commit -m x'
ask kickoff 'echo x | xargs git push'
ask kickoff 'gh pr merge 5 --squash'
ask kickoff 'gh pr create --fill'
ask kickoff 'gh pr review 5 --approve'
ask kickoff 'gh pr comment 5 --body hi'
grep -q 'needs your permission: gh pr comment 5 --body hi' "$tmp/err" || no "ask must name the command"
grep -q 'Data repo' "$tmp/out" && no "the data-repo hint is only for git commit and push"
ask kickoff "gh pr create --title t --body '$(printf 'line %s\n' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20)'"
reason=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["permissionDecisionReason"])' "$tmp/out")
[ "${#reason}" -le 140 ] && [ "$(printf '%s\n' "$reason" | wc -l | tr -d ' ')" = 1 ] ||
  no "ask reason must be one short line, got ${#reason} chars: $reason"
ask kickoff 'git push origin feat/x'
grep -q 'Data repo commits and pushes need no prompt' "$tmp/out" || no "git push ask must give the data-repo hint"

# Normal delivery commands ask; none is mistaken for a force push.
ask kickoff 'git push -u origin feat/x'
ask kickoff 'git push --set-upstream origin feat/x'
ask kickoff 'git commit -am msg'
ask kickoff 'git push origin HEAD:feat/x'
ask kickoff 'git push -o ci.skip origin feat/x'
ask kickoff 'git push --follow-tags'
ask kickoff 'gh pr create --repo o/r --base main --head feat/x --title t --body "a | b; c"'
ask kickoff 'gh pr merge 5 --squash --delete-branch'

# Force pushes and branch deletes: always denied, also in the data repo.
deny kickoff 'bash -lc "cd /repo && git push --force"'
deny kickoff 'git push -f origin main'
deny kickoff 'git push --force-with-lease'
deny kickoff 'git push origin +main'
deny kickoff 'git push origin :feat/x'
deny kickoff 'git push --delete origin feat/x'
deny kickoff "git -C '$data' push --force"

# The data repo: commit and push are allowed (the owner approved the lines in the capture form).
allow kickoff "git -C '$data' add knowledge && git -C '$data' commit -m 'knowledge: x' && git -C '$data' push"
allow kickoff "cd '$data' && git commit -m x && git push" '' "$tmp/app"
allow kickoff "cd '$data/knowledge' && git push"
allow kickoff "bash -c \"cd '$data' && git commit -m x\""
# ...only when the command itself names the data repo; the hook's cwd is the session folder.
ask kickoff "cd knowledge && cd .. && git push" "$data"
ask kickoff 'git push origin main' "$data/knowledge"
# Review findings (gpt-6.1-sol): each must not get the exception.
ask kickoff "git -C/app push origin main"
ask kickoff "git -C'$tmp/app' push"
ask kickoff "cd '$data' | cat; git push origin main"
ask kickoff "cat x | cd '$data'; git push"
ask kickoff "true || cd '$data'; git push"
ask kickoff "cd '$data' & git push"
ask kickoff "git -C '$data/link/..' push origin main"
ask kickoff "GIT_DIR='$tmp/app/.git' git -C '$data' push origin main"
ask kickoff "env GIT_DIR='$tmp/app/.git' git -C '$data' push"
ask kickoff "git -C '$data/nested' push origin main"
ask kickoff "cd '$data/missing'; git push"
ask kickoff "git --work-tree=/x -C '$data' push"
deny kickoff "git -c remote.origin.push=+HEAD:refs/heads/main -C '$data' push origin"
deny kickoff "git -c remote.origin.push=:refs/heads/main push origin"
deny kickoff "git -cpush.default=matching push"
ask kickoff "gh api graphql -f'query=mutation { resolveReviewThread(input:{threadId:\"x\"}) { thread { id } } }'"
ask kickoff "gh api graphql --raw-field='query=mutation { resolveReviewThread(input:{threadId:\"x\"}) { thread { id } } }'"
deny kickoff "gh api graphql -Fquery='mutation { mergePullRequest(input:{pullRequestId:\"x\"}) { clientMutationId } }'"
ask kickoff "cd '$data' && cd '$tmp/app' && git push"
ask kickoff "git -C '$data' push && git -C '$tmp/app' push"
ask kickoff 'cd $SOMEWHERE && git push' "$data"
ask kickoff "git --git-dir=/x/.git -C '$data' push"
ask kickoff "git -C '$data/../app' push"
DATA_ROOT=$tmp/engine; ask kickoff "git -C '$tmp/engine' push"; unset DATA_ROOT  # standalone: data = engine
deny prsum "git -C '$data' push"

deny kickoff 'gh pr close 5'
deny kickoff 'gh issue create -R o/r --title t'
ask kickoff 'acli jira workitem create --project PROJ --type Story'
ask kickoff 'acli jira workitem edit --key PROJ-1 --description-file d.json'
ask kickoff 'acli jira workitem transition --key PROJ-1 --status Done'
ask kickoff "bash -c 'acli jira workitem create --project PROJ'"
ask kickoff 'env X=1 /usr/local/bin/acli jira workitem edit --key PROJ-1'
deny kickoff 'acli jira workitem delete --key PROJ-1'
deny prsum 'acli jira workitem create --project PROJ'
deny prsum 'acli jira workitem transition --key PROJ-1 --status Done'
deny kickoff 'git checkout .'
allow kickoff 'git checkout main'
allow kickoff 'git status && git log --oneline -3'
allow kickoff 'git pushd'  # a different word, not "push"
allow kickoff "echo 'git push is denied'"
allow kickoff 'gh pr view 5 --json title'
allow kickoff 'acli jira workitem view PROJ-1'

# gh api: reads pass; PR comments, thread replies and resolves ask; other writes are blocked.
allow kickoff 'gh api repos/o/r/pulls/5'
allow kickoff 'gh api -X GET search/issues -f q=repo:o/r'
allow kickoff "gh api graphql -f query='query { viewer { login } }'"
deny kickoff 'gh api -X PUT repos/o/r/pulls/5/merge'
deny kickoff 'gh api repos/o/r/issues/5 -f state=closed'
deny kickoff 'gh api --method DELETE repos/o/r/git/refs/heads/x'
deny kickoff "gh api graphql -f query='mutation { mergePullRequest(input: {pullRequestId: \"x\"}) { clientMutationId } }'"
ask kickoff 'gh api repos/o/r/pulls/5/comments/7/replies -f body=thanks'
ask kickoff 'gh api repos/o/r/issues/5/comments -f body=hi'
ask kickoff "gh api graphql -f query='mutation(\$id: ID!) { resolveReviewThread(input: {threadId: \$id}) { thread { id } } }' -f id=T1"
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
run kickoff "$tmp/task-no" 'gh pr close 5' >/dev/null
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["permissionDecision"]=="deny" and "gh pr close" in d["permissionDecisionReason"]' "$tmp/out" ||
  no "deny must print permissionDecision and a reason naming the command"

# Input formats: PascalCase tool_input object; toolArgs as an object; tools without a command.
code=$(printf '{"tool_name":"Bash","tool_input":{"command":"gh pr close 5"}}' |
  env T2PR_GUARD_NO_PARENTS=1 T2PR_SESSION=1 T2PR_SCOPE=kickoff python3 -I "$guard" >/dev/null 2>&1 && echo 0 || echo $?)
[ "$code" = 2 ] || no "PascalCase tool_input must be read (exit $code)"
code=$(printf '{"toolName":"bash","toolArgs":{"command":"gh pr close 5"}}' |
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
code=$(payload 'gh pr close 5' | env -u T2PR_SESSION -u T2PR_SCOPE T2PR_STATE_DIR="$state" \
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

# guard-check.sh (used by skill scripts): "ask" counts as denied, since a script cannot prompt.
gc() { env T2PR_GUARD_NO_PARENTS=1 T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR="$tmp/task-ok" \
  "$script_dir/guard-check.sh" "$1" >/dev/null 2>"$tmp/err" && echo 0 || echo $?; }
[ "$(gc 'git push')" = 2 ] && grep -q "owner's permission" "$tmp/err" || no "guard-check must refuse an ask command"
[ "$(gc 'gh pr close 5')" = 2 ] || no "guard-check must refuse a denied command"
[ "$(gc 'git worktree add ../wt')" = 0 ] || no "guard-check must allow an approved worktree add"

# Fast: a hook timeout fails open.
start=$(python3 -I -c 'import time; print(time.time())')
run kickoff "$tmp/task-no" 'bash -c "git status; git log"' >/dev/null
end=$(python3 -I -c 'import time; print(time.time())')
python3 -I -c 'import sys; sys.exit(0 if float(sys.argv[2]) - float(sys.argv[1]) < 2 else 1)' "$start" "$end" ||
  no "guard must answer in under 2 seconds"

[ "$failed" -eq 0 ] || exit 1
echo "guard tests passed"
