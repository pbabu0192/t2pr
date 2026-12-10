#!/bin/sh
set -eu

# Behaviour tests for the PR review page: pr-visual.py page content, pr-page.sh start/resume,
# and prsum --resume. Run by check.sh; runs alone too. Uses fake gh, copilot and osascript.
# usage: test-pr-page.sh

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
tmp_root=${TMPDIR:-/tmp}
tmp=${tmp_root%/}/t2pr-pr-page-test-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/wb/prs/r-5"
T2PR_STATE_DIR=$tmp/state; export T2PR_STATE_DIR
# prsum starts only with the safety guard hook installed.
mkdir -p "$tmp/copilot-home/hooks"
printf '{"hooks":{"preToolUse":[{"bash":"python3 %s/scripts/guard.py"}]}}\n' "$tmp/wb" > "$tmp/copilot-home/hooks/t2pr-guard.json"
COPILOT_HOME=$tmp/copilot-home; export COPILOT_HOME
failed=0
no() { echo "test-pr-page: $1" >&2; failed=1; }

# A copy of the workbench, so tests never touch the real prs/ folder.
cp -R "$root/scripts" "$tmp/wb/"
mkdir -p "$tmp/wb/.github/skills"
cp -R "$root/.github/skills/pr-explain" "$tmp/wb/.github/skills/"

head_file=$tmp/head
echo abc123 > "$head_file"
cat > "$tmp/bin/gh" <<EOF
#!/bin/sh
case "\$*" in
  'pr diff'*) printf 'diff --git a/A.java b/A.java\n--- a/A.java\n+++ b/A.java\n@@ -1,2 +1,2 @@\n class A {\n-  int x;\n+  int y;\n' ;;
  'pr view'*) cat "$head_file" ;;
  *'contents/A.java?ref='*) printf 'class A {\n  int y;\n}\n' ;;
  *) exit 1 ;;
esac
EOF
cat > "$tmp/bin/copilot" <<EOF
#!/bin/sh
printf '%s\n' "\$@" > "$tmp/copilot.args"
exit "\$(cat "$tmp/copilot.rc" 2>/dev/null || echo 0)"
EOF
cat > "$tmp/bin/osascript" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$tmp/notify.log"
EOF
printf '#!/bin/sh\n' > "$tmp/bin/npx"
chmod +x "$tmp/bin/gh" "$tmp/bin/copilot" "$tmp/bin/osascript" "$tmp/bin/npx"
export PATH="$tmp/bin:$PATH"

dir=$tmp/wb/prs/r-5
cat > "$dir/steps.json" <<'EOF'
{"repo": "o/r", "number": 5, "head": "abc123", "title": "Rename x", "state": "open",
 "summary": "The field `x` is now `y`.", "why": "Ticket PROJ-1: y matches the API name.",
 "context": [{"label": "Ticket PROJ-1", "text": "rename to match the API"}],
 "terms": {"API": "the contract other services call"},
 "changes": [{"title": "Renames the field", "before": "field x", "after": "field y", "does": "One name for one value.",
   "picture": {"table": {"head": ["Old", "New"], "rows": [{"mark": "changed", "cells": [{"text": "x", "was": "x"}, {"text": "y", "step": 1}]}]}},
   "why_not": {"q": "Why not keep x and add an alias?", "a": "Two names for one value.", "tag": "inferred"},
   "steps": [{"title": "Rename field", "file": "A.java", "line": 2, "note": "the field is now `y`", "hunks": ["int y"]},
             {"title": "The whole class", "file": "A.java", "line": 3, "note": "nothing else changes", "show": [1, 3]}],
   "cost": "old clients must update"}],
 "before": [{"name": "Client", "link": "sends x"}, {"name": "A"}],
 "after": [{"name": "Client", "link": "sends y"}, {"name": "A", "kind": "changed"}],
 "sequence": {"title": "One call", "lanes": [{"name": "Client"}, {"name": "A", "kind": "new"}],
              "steps": [{"from": 0, "to": 1, "label": "y", "plain": "The client sends y."}, {"note": "If y is missing:"},
                        {"from": 1, "to": 0, "label": "error", "plain": "A refuses it.", "fail": true}]},
 "cases": {"before": "Before this PR: clients sent x.", "items": [{"when": "a client sends y", "steps": ["read"], "result": "ok", "text": "✓ Accepted"}]},
 "watch": [{"title": "JSON name changes", "level": "Medium", "text": "Clients that send x break."}],
 "threads": [{"summary": "Reviewer asked about the alias; author said no", "state": "resolved"}],
 "other": [{"file": "ATest.java", "text": "proves y is set"}]}
EOF
printf '# Context: o/r#5\n\nHead: abc123\n\n## Summary\n\nx is now y.\n\n## Sources read\n\n- PR body\n' > "$dir/context.md"

# variant <python that changes s> : writes prs/v.json from steps.json
variant() {
python3 - "$dir/steps.json" "$tmp/wb/prs/v.json" "$1" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
exec(sys.argv[3])
json.dump(s, open(sys.argv[2], "w"))
PY
}
has() { for want in "$@"; do grep -Fq -- "$want" "$page" || no "page missing: $want"; done; }
lacks() { for absent in "$@"; do if grep -Fq -- "$absent" "$page"; then no "page must not have: $absent"; fi; done; }

# --- pr-visual.py: the page in the agreed layout.
"$tmp/wb/scripts/pr-visual.py" "$dir/steps.json" none >/dev/null || no "pr-visual.py must build the page"
page=$dir/explain.html
has '<span class=pill>o/r#5</span><span class=pill>open</span>' \
  '<p class=summary>The field <code>x</code> is now <code>y</code>.</p>' \
  '<div class=whyfull id=why><span class=k>Why</span><p>Ticket PROJ-1: y matches the API name.</p>' '<b>Ticket PROJ-1</b>: rename to match the API' \
  '<button type=button data-go=why>Why ↓</button><button type=button data-go=does>What this PR does ↓</button>' \
  '1 change. Each has a number' \
  '<span class=bl>Before</span><span class=bt>field x</span><span class=al>After</span><span>field y</span>' \
  '<button type=button class=howbtn data-go=ch1>How ↓</button>' \
  '<h3 class=sub2>The whole picture</h3>' '<span class=link>↓ sends y</span>' '<span class="node changed">A<span class="badge changed">CHANGED</span>' \
  '<div class=seqwrap>' '<li class="fail"><span class=n>2</span><span>A refuses it.</span>' '<li class=note>If y is missing:</li>' \
  '<p class=beforeall>Before this PR: clients sent x.</p>' '<span class="end ok">✓ Accepted</span>' \
  '<button type=button id=plain>Plain words only</button>' \
  '<div class=chap id=ch1><h3><span class=cnum>1</span>Renames the field</h3><p class=does>One name for one value.</p>' \
  '<tr class="changed"><td>x<span class=was>x</span> <span class="badge changed">CHANGED</span></td><td><span class=mk>1</span>y</td></tr>' \
  '<p class=wq>Why not keep x and add an alias?</p><p class=wa>Two names for one value. <span class="tag inferred">inferred</span>' \
  '<button type=button class=sc data-c=0 data-k=0><span class=mk>1</span><b>Rename field</b><span class=pl>the field is now <code>y</code></span><span class=sref>A.java:2</span></button>' \
  '<span class=sref>A.java:3</span>' '<template id=code-0-0>' '<template id=code-0-1>' \
  '<div class="r del hl"><span class=no></span><span class=sg>−</span><span class=tx>  int x;</span></div><div class="r add hl"><span class=no>2</span><span class=sg>+</span><span class=tx>  int y;</span></div>' \
  '<div class="r ctx"><span class=no>1</span><span class=sg></span><span class=tx>class A {</span>' \
  '<div class="r ctx hl"><span class=no>3</span><span class=sg></span><span class=tx>}</span>' \
  '<div class=pn><span class=mk>1</span><span>the field is now <code>y</code></span></div>' \
  '<p class=cost><b>Costs:</b> old clients must update</p>' \
  '<span class="lvl Medium">Medium</span>' '<span class="st resolved">resolved</span>' \
  'Other changes (1 file)' '<code>ATest.java</code>: proves y is set' \
  'The answer appears in the Conversation panel beside the page, and in “Questions asked”.' \
  '<script type=application/json id=terms>{"API": "the contract other services call"}</script>' \
  'function showStep' '.cv .pn{'
# The first step's code shows without script: the panel holds it, not only the template.
[ "$(grep -o 'class="r add hl"><span class=no>2' "$page" | wc -l | tr -d ' ')" -eq 2 ] || no "the first step's code must show in the panel and in its template"
lacks 'data-tab=learn' 'id=learn'

# Optional sections stay out when empty.
variant 'for k in ("sequence", "cases", "watch", "threads", "other", "before", "context"): s.pop(k)'
"$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none >/dev/null || no "pr-visual.py must build a page with only the required fields"
page=$tmp/wb/prs/explain.html
has '<p class=nothing>No review comments yet.</p>'
lacks 'id=seqh' 'id=now' 'id=watch' 'Other changes' 'The whole picture' 'class=ctx'

# STE: a long point split into sentences of at most 20 words passes; code in backticks is one word.
variant 's["summary"] = ("w " * 19 + "w. ") * 3 + "Calls `a.b(c, d, e, f, g, h, i, j, k, l, m, n, o, p, q, r, s, t, u)` " + "w " * 17 + "w."'
"$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none >/dev/null || no "pr-visual.py must accept sentences of 20 words or fewer"
out=$(variant 's["why"] = "w " * 25' && "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none 2>&1) && no "pr-visual.py must reject a 25-word why"
printf '%s' "$out" | grep -Fq 'why, sentence 1: 25 words' || no "the STE error must name the field and the count: $out"

# Questions asked: in order, the newest open, a button to its change; a long question is the
# reader's words and passes, a long answer does not.
variant 's["questions"] = [{"q": "Why y? " + "w " * 25, "a": "It matches the API name."}, {"q": "Who reads y?", "a": "Clients that call `A`.", "change": 1}]'
"$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none >/dev/null || no "pr-visual.py must build a page with questions"
page=$tmp/wb/prs/explain.html
has '<button type=button data-go=qa>Questions asked (2) ↓</button>' '<h2 id=qa>Questions asked (2)</h2>' \
  '<details class=qa><summary>Why y? w' '<details class=qa open><summary>Who reads y?</summary><p>Clients that call <code>A</code>.</p><button type=button class=qago data-go=ch1>See change 1 ↓</button></details>' \
  'and in “Questions asked”.'
lacks 'Why y?</summary><p>It matches the API name.</p><button'
for bad in 's["questions"] = [{"q": "Why?"}]' 's["questions"] = [{"q": "Why?", "a": "Because.", "change": 2}]' \
  's["questions"] = [{"q": "Why?", "a": "w " * 21}]'; do
  variant "$bad"
  if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none >/dev/null 2>&1; then no "pr-visual.py must reject questions: $bad"; fi
done
page=$dir/explain.html

# Bad input stops the build with a reason.
for bad in \
  's["changes"][0]["why_not"]["tag"] = "maybe"' \
  's["changes"][0]["steps"][0]["line"] = 9' \
  's["changes"][0]["picture"]["table"]["rows"][0]["cells"][1]["step"] = 5' \
  's["changes"][0]["picture"]["chain"] = {"items": [{"text": "a"}]}' \
  's["changes"][0]["picture"] = {"chain": {"items": [{"text": "a", "kind": "odd"}]}}' \
  'del s["summary"]' 'del s["changes"][0]["cost"]' 's["changes"][0]["steps"] = []' \
  's["watch"][0]["level"] = "Huge"' 's["cases"]["items"][0]["result"] = "great"' \
  's["sequence"]["steps"][0]["to"] = 7' 's["changes"][0]["steps"][0]["file"] = "B.java"' \
  's["summary"] = "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty twentyone."' \
  's["cases"]["items"][0]["text"] = "Short. " + "w " * 21' \
  's["terms"]["API"] = "w " * 21'; do
  variant "$bad"
  if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none >/dev/null 2>&1; then no "pr-visual.py must reject: $bad"; fi
done

# --- Level 2: a learn block adds the Learn tab.
learn='s["learn"] = {"concepts": [{"name": "Field rename", "explain": "One name for one value.", "use": "x becomes y",
  "source": "https://docs.oracle.com/javase/specs/", "change": 1,
  "picture": {"chain": {"items": [{"text": "x"}, {"text": "y", "kind": "ok"}]}}}],
  "quiz": [{"q": "What would happen if a client still sends x?", "a": "A refuses it."},
           {"q": "Why no alias?", "a": "Two names for one value."}, {"q": "What proves y is set?", "a": "ATest."}]}'
variant "$learn"
"$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none >/dev/null || no "pr-visual.py must build a page with a learn block"
page=$tmp/wb/prs/explain.html
has 'data-tab=learn' '<section id=learn>' '<div class=concept><h3>Field rename</h3><p>One name for one value. <a class=src href="https://docs.oracle.com/javase/specs/">Source</a></p>' \
  '<p><b>In this PR:</b> x becomes y</p>' '<span class="pbox ok">y</span>' \
  '<button type=button class=learngo data-go=ch1>See it in the code: change 1 ↓</button>' \
  '<p>1. What would happen if a client still sends x?</p><details><summary>Show answer</summary>A refuses it.</details>' \
  'Write your answer as a note on a question.'
for bad in 's["learn"]["quiz"] = s["learn"]["quiz"][:2]' 'del s["learn"]["concepts"][0]["source"]' 's["learn"]["concepts"][0]["change"] = 2'; do
  variant "$learn
$bad"
  if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/v.json" none >/dev/null 2>&1; then no "pr-visual.py must reject a learn block with: $bad"; fi
done

# --- Without npx, start builds the page and says how to open it; no builder.
if [ ! -x /usr/bin/npx ] && [ ! -x /bin/npx ]; then
  mkdir -p "$tmp/nonode"
  for t in gh copilot osascript; do ln -s "$tmp/bin/$t" "$tmp/nonode/$t"; done
  out=$(PATH="$tmp/nonode:/usr/bin:/bin" "$tmp/wb/scripts/pr-page.sh" start "$dir" 2>&1) || no "start without npx must succeed: $out"
  printf '%s\n' "$out" | grep -Fq "Page ready: $dir/explain.html" || no "start without npx must give the page path: $out"
  [ ! -f "$dir/builder.pid" ] || no "start without npx must not start a builder"
  rm -f "$tmp/copilot.args"
fi

# --- pr-page.sh start: builds the page, starts the builder in the background.
out=$("$tmp/wb/scripts/pr-page.sh" start "$dir" 2>&1) || no "pr-page.sh start must succeed: $out"
sleep 1
[ -f "$dir/builder.pid" ] || no "start must record builder.pid"
[ -f "$tmp/copilot.args" ] || no "start must launch the builder"
args=$(cat "$tmp/copilot.args" 2>/dev/null || true)
for want in '-p' '--no-ask-user' '--allow-all' 'shell(gh pr comment:*)' 'shell(git push:*)' \
  "Workbench checkout: $tmp/wb." 'BUILDER.md' "Page folder: $dir." 'Mode: build'; do
  printf '%s\n' "$args" | grep -Fq -- "$want" || no "builder launch missing: $want"
done
printf '%s\n' "$out" | grep -Fq 'notification when the page is ready' || no "start must tell the user what happens next: $out"
if grep -Fq 'page builder failed' "$tmp/notify.log" 2>/dev/null; then no "a builder that exits 0 must not notify a failure"; fi

# A builder that exits with an error notifies and logs it; nobody watches its terminal.
rm -f "$tmp/copilot.args" "$dir/builder.pid"
echo 3 > "$tmp/copilot.rc"
"$tmp/wb/scripts/pr-page.sh" resume "$dir" >/dev/null 2>&1 || no "resume must start even if the builder later fails"
sleep 1
grep -Fq 'o/r#5: page builder failed (exit 3)' "$tmp/notify.log" 2>/dev/null || no "a failed builder must notify"
grep -Fq 'page builder failed (exit 3)' "$dir/builder.log" 2>/dev/null || no "a failed builder must log the failure"
rm -f "$tmp/copilot.rc"

# A running builder blocks a second one.
sh -c 'sleep 30' &
alive=$!
echo "$alive" > "$dir/builder.pid"
rm -f "$tmp/copilot.args"
if out=$("$tmp/wb/scripts/pr-page.sh" start "$dir" 2>&1); then no "start must refuse while a builder runs"; fi
printf '%s\n' "$out" | grep -Fq 'already running' || no "start must say a builder is already running: $out"
[ ! -f "$tmp/copilot.args" ] || no "start must not launch a second builder"
kill "$alive" 2>/dev/null || true
wait "$alive" 2>/dev/null || true

# --- resume: answer-only, warns when the PR moved.
rm -f "$tmp/copilot.args" "$dir/builder.pid"
out=$("$tmp/wb/scripts/pr-page.sh" resume "$dir" 2>&1) || no "resume must succeed: $out"
sleep 1
grep -Fq 'Mode: answer' "$tmp/copilot.args" 2>/dev/null || no "resume must start an answer-only builder"
if printf '%s\n' "$out" | grep -q 'changed since'; then no "resume must not warn when the head is unchanged"; fi
echo def456 > "$head_file"
rm -f "$tmp/copilot.args" "$dir/builder.pid"
out=$("$tmp/wb/scripts/pr-page.sh" resume "$dir" 2>&1) || no "resume must succeed when the head moved: $out"
sleep 1
printf '%s\n' "$out" | grep -Fq 'PR changed since this page was built (abc123 → def456)' ||
  no "resume must warn when the PR moved: $out"
grep -Fq 'PR head moved: abc123 → def456' "$tmp/copilot.args" 2>/dev/null || no "resume must tell the builder the head moved"
echo abc123 > "$head_file"

if "$tmp/wb/scripts/pr-page.sh" resume "$tmp/wb/prs/none" >/dev/null 2>&1; then
  no "resume must fail when there is no page"
fi
out=$("$tmp/wb/scripts/pr-page.sh" resume "$tmp/wb/prs/none" 2>&1 || true)
printf '%s\n' "$out" | grep -Fq 'no page' || no "resume must say there is no page: $out"

# --- prsum --resume maps a PR ref to its page folder.
rm -f "$tmp/copilot.args" "$dir/builder.pid"
out=$(COPILOT_BIN=copilot "$tmp/wb/scripts/pr-explain.sh" --resume o/r#5 2>&1) || no "prsum --resume must succeed: $out"
sleep 1
grep -Fq "Page folder: $dir." "$tmp/copilot.args" 2>/dev/null || no "prsum --resume must resume prs/<repo>-<n>"

# --- prsum stops without the safety guard; a pasted URL with stray text still parses.
out=$(COPILOT_HOME=$tmp/none COPILOT_BIN=echo "$tmp/wb/scripts/pr-explain.sh" o/r#5 2>&1) && no "prsum must stop without the guard hook"
printf '%s\n' "$out" | grep -Fq 'Run: t2pr doctor' || no "prsum without the guard must say: t2pr doctor: $out"
if COPILOT_HOME=$tmp/none "$tmp/wb/scripts/pr-page.sh" resume "$dir" >/dev/null 2>&1; then no "the page builder must stop without the guard hook"; fi
out=$(COPILOT_BIN=echo "$tmp/wb/scripts/pr-explain.sh" ':https://github.com/o/r/pull/469"' 2>&1) || no "prsum must accept a URL with stray text: $out"
printf '%s\n' "$out" | grep -Fq 'pr-explain skill on o/r#469.' || no "prsum must parse o/r#469 from a URL with stray text: $out"

# --- prsum --learn asks for level 2.
out=$(COPILOT_BIN=echo "$tmp/wb/scripts/pr-explain.sh" --learn o/r#5 2>&1) || no "prsum --learn must succeed: $out"
printf '%s\n' "$out" | grep -Fq 'pr-explain skill on o/r#5 at level 2.' || no "prsum --learn must ask for level 2: $out"

[ "$failed" -eq 0 ] || exit 1
echo "pr page tests passed"
