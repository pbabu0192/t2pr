#!/bin/sh
# Tests scripts/feedback.sh (t2pr feedback) with stub copilot and gh on a fixture data repo.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-feedback-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/data/tasks/ACME-12/svc-alpha" "$tmp/bin" "$tmp/state" "$tmp/decisions"
GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1; export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
printf '[user]\n\tname = t\n\temail = t@example.invalid\n' > "$GIT_CONFIG_GLOBAL"

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }
has() { printf '%s' "$1" | grep -Fq -- "$2"; }

cat > "$tmp/data/repositories.local.yaml" <<'EOF'
repos_root: /src/acme-repos
repositories:
  svc-alpha:
    path: /src/acme-repos/svc-alpha
tracker:
  kind: jira
  jira:
    site: acme.atlassian.net
    project: ACME
EOF
printf 'tasks/\n' > "$tmp/data/.gitignore"
git -C "$tmp/data" init -q && git -C "$tmp/data" add -A && git -C "$tmp/data" commit -qm init

# Stub copilot: log the arguments, copy $STUB_DECISION to the path named in the prompt.
cat > "$tmp/bin/copilot" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$STUB_DIR/copilot.args"
prompt=''
while [ "$#" -gt 0 ]; do [ "$1" = -p ] && prompt=$2; shift; done
out=$(printf '%s' "$prompt" | sed -n 's/.*exactly this path: //p')
[ -z "${STUB_DECISION:-}" ] || cp "$STUB_DECISION" "$out"
EOF
# Stub gh: log each call; issue create/comment print a URL.
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB_DIR/gh.log"
case "$1 $2" in
  'issue list') echo '[{"number":12,"title":"kickoff slow","body":"x"}]' ;;
  'issue create') echo 'https://github.com/o/r/issues/77' ;;
  'issue comment') echo "https://github.com/o/r/issues/$3#issuecomment-1" ;;
esac
EOF
chmod +x "$tmp/bin/copilot" "$tmp/bin/gh"

T2PR_DATA_ROOT=$tmp/data T2PR_STATE_DIR=$tmp/state T2PR_FEEDBACK_REPO=o/r STUB_DIR=$tmp
COPILOT_BIN=$tmp/bin/copilot GH_BIN=$tmp/bin/gh T2PR_FEEDBACK_SYNC=1
export T2PR_DATA_ROOT T2PR_STATE_DIR T2PR_FEEDBACK_REPO STUB_DIR COPILOT_BIN GH_BIN T2PR_FEEDBACK_SYNC
fbsh=$root/scripts/feedback.sh

decide() { # <name> <json>: set the stub's decision for the next run
  printf '%s\n' "$2" > "$tmp/decisions/$1.json"
  STUB_DECISION=$tmp/decisions/$1.json; export STUB_DECISION
}
run() { : > "$tmp/gh.log"; "$fbsh" "$@" 2>&1; }
status_of() { sed -n 's/^Status: //p' "$tmp/data/feedback/$1.md"; }
day=$(date +%Y%m%d)

# created
decide created '{"kind":"engine","verdict":"real","type":"bug","reason":"r","evidence":["scripts/t2pr:10"],"duplicate_of":null,"title":"kickoff ignores --model for ideas","body":"## What happened\nIdeas use the default model. PROJ-123 is a placeholder."}'
out=$(run --type bug --where "ACME-12 · svc-alpha · Design" "kickoff ignores the model")
id=FB-$day-01
[ "$(status_of "$id")" = 'created #77' ] && has "$(cat "$tmp/gh.log")" 'issue create -R o/r --title kickoff ignores --model for ideas' &&
  has "$(cat "$tmp/gh.log")" '--label feedback --label bug' && ok "engine + real → issue created with feedback and bug labels" || bad "created ($out)"
grep -q '^Issue: https://github.com/o/r/issues/77' "$tmp/data/feedback/$id.md" && grep -q '^Where: ACME-12 · svc-alpha · Design' "$tmp/data/feedback/$id.md" &&
  ok "the note keeps the client context and the issue link" || bad "note fields"
args=$(cat "$tmp/copilot.args")
has "$args" "write($tmp/data/feedback/.work/$id.decision.json)" && ! has "$args" 'shell(' && ! has "$args" '--allow-all' &&
  has "$args" 'gpt-6.1-sol' && ok "checker: only its decision file is writable, no shell or gh allow, second model family" || bad "checker args ($args)"
has "$args" 'svc-alpha' && has "$args" 'ACME' && ok "checker gets the client words to avoid" || bad "client words in prompt"

# duplicate → comment
decide dup '{"kind":"engine","verdict":"real","type":"bug","reason":"r","evidence":[],"duplicate_of":12,"title":"kickoff slow","body":"Also slow with 8 worktrees."}'
run "kickoff is slow" >/dev/null
[ "$(status_of FB-$day-02)" = 'comment #12' ] && has "$(cat "$tmp/gh.log")" 'issue comment 12 -R o/r' && ! has "$(cat "$tmp/gh.log")" 'issue create' &&
  ok "duplicate → comment on the open issue" || bad "duplicate ($(status_of FB-$day-02))"

# rejected, unclear
decide rej '{"kind":"engine","verdict":"not-supported","reason":"already works: scripts/t2pr:50","evidence":["scripts/t2pr:50"]}'
run "update opens a pager" >/dev/null
[ "$(status_of FB-$day-03)" = rejected ] && ! has "$(cat "$tmp/gh.log")" 'issue create' && grep -q '^Reason: already works' "$tmp/data/feedback/FB-$day-03.md" &&
  ok "not supported → rejected with the reason, nothing posted" || bad "rejected"
decide unc '{"kind":"engine","verdict":"unclear","reason":"which command?"}'
run "it broke" >/dev/null
[ "$(status_of FB-$day-04)" = 'held: unclear' ] && ok "unclear → held" || bad "unclear"

# client-data gate
for w in svc-alpha ACME-12 'ACME' acme.atlassian.net acme-repos; do
  decide gate "{\"kind\":\"engine\",\"verdict\":\"real\",\"type\":\"bug\",\"reason\":\"r\",\"title\":\"t\",\"body\":\"seen in $w today\"}"
  out=$(run "gate $w")
  n=$(ls "$tmp/data/feedback" | grep -c '^FB-.*\.md$')
  s=$(status_of "FB-$day-$(printf '%02d' "$n")")
  has "$s" "held: client word" && ! has "$(cat "$tmp/gh.log")" 'issue create' && ok "gate blocks \"$w\"" || bad "gate $w ($s)"
done
printf 'Globex\n' > "$tmp/data/feedback/blocklist.txt"
decide gate2 '{"kind":"engine","verdict":"real","type":"bug","reason":"r","title":"globex users see it","body":"b"}'
run "blocklist" >/dev/null
n=$(ls "$tmp/data/feedback" | grep -c '^FB-.*\.md$')
has "$(status_of "FB-$day-$(printf '%02d' "$n")")" 'client word "globex"' && ok "gate: blocklist.txt words, any case, title too" || bad "blocklist"

# bad decision, checker failure
decide bad '{"kind":"engine","verdict":"maybe"}'
run "bad json" >/dev/null
n=$(ls "$tmp/data/feedback" | grep -c '^FB-.*\.md$')
[ "$(status_of "FB-$day-$(printf '%02d' "$n")")" = 'held: the decision is not valid' ] && ok "invalid decision → held" || bad "invalid decision"

# data item
decide data '{"kind":"data","verdict":"real","type":"miss","reason":"page is stale","evidence":["knowledge/a.md:3"],"data_fix":"knowledge/a.md:3 old → new"}'
run "knowledge page is wrong" >/dev/null
n=$(ls "$tmp/data/feedback" | grep -c '^FB-.*\.md$'); did="FB-$day-$(printf '%02d' "$n")"
[ "$(status_of "$did")" = 'data fix proposed' ] && grep -q '^Proposed fix: knowledge/a.md:3' "$tmp/data/feedback/$did.md" &&
  ! has "$(cat "$tmp/gh.log")" 'issue create' && ok "data item → proposed fix, no issue" || bad "data item"
"$fbsh" set-status "$did" 'data fix applied' >/dev/null && [ "$(status_of "$did")" = 'data fix applied' ] && ok "set-status after the fix" || bad "set-status"
"$fbsh" set-status "$did" created >/dev/null 2>&1 && bad "set-status must refuse other values" || ok "set-status refuses other values"

# retry: a held note is checked again
decide created '{"kind":"engine","verdict":"real","type":"feature","reason":"r","title":"say which command","body":"b"}'
run retry FB-$day-04 >/dev/null
[ "$(status_of FB-$day-04)" = 'created #77' ] && has "$(cat "$tmp/gh.log")" '--label enhancement' && ok "retry checks a held note again; feature → enhancement" || bad "retry"

# git stays clean; list and summary
[ -z "$(git -C "$tmp/data" status --porcelain)" ] && grep -qx '/feedback/' "$tmp/data/.git/info/exclude" &&
  ok "notes are never committed (info/exclude, no tracked change)" || bad "git status ($(git -C "$tmp/data" status --porcelain))"
out=$("$fbsh")
has "$out" "FB-$day-01  created #77" && has "$out" '📝 feedback:' && has "$out" 'held' && ok "list shows each note and one summary line" || bad "list ($out)"

# background save returns at once; the check finishes later
unset T2PR_FEEDBACK_SYNC
decide created '{"kind":"engine","verdict":"real","type":"bug","reason":"r","title":"bg","body":"b"}'
out=$(run "background one")
has "$out" 'checks it now' || bad "background save ($out)"
n=$(ls "$tmp/data/feedback" | grep -c '^FB-.*\.md$'); bid="FB-$day-$(printf '%02d' "$n")"
i=0; while [ $i -lt 50 ] && { [ "$(status_of "$bid")" != 'created #77' ] || [ ! -s "$tmp/state/feedback/$bid.log" ]; }; do sleep 0.1; i=$((i + 1)); done
[ "$(status_of "$bid")" = 'created #77' ] && [ -s "$tmp/state/feedback/$bid.log" ] && ok "save returns at once; the background check posts the issue" || bad "background ($(status_of "$bid"))"

"$fbsh" --type bug >/dev/null 2>&1 && bad "empty text must fail" || ok "empty text is refused"

# --priority high: an engine lesson from knowledge capture gets the priority label
T2PR_FEEDBACK_SYNC=1; export T2PR_FEEDBACK_SYNC
decide created '{"kind":"engine","verdict":"real","type":"feature","reason":"r","title":"lesson","body":"b"}'
out=$(run --type feature --priority high "kickoff should read the build file first")
n=$(ls "$tmp/data/feedback" | grep -c '^FB-.*\.md$'); pid_="FB-$day-$(printf '%02d' "$n")"
grep -q '^Priority: high$' "$tmp/data/feedback/$pid_.md" && grep -q '^When: ' "$tmp/data/feedback/$pid_.md" &&
  has "$(cat "$tmp/gh.log")" "--label feedback --label enhancement --label priority: high" &&
  ok "--priority high → note field and 'priority: high' label" || bad "priority ($out; $(cat "$tmp/gh.log"))"
"$fbsh" --priority urgent "x" >/dev/null 2>&1 && bad "bad priority must fail" || ok "an unknown priority is refused"

[ "$fails" -eq 0 ] || { echo "$fails feedback test(s) failed" >&2; exit 1; }
echo "all feedback tests passed"
