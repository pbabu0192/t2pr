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
EOF
cat > "$tmp/bin/osascript" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$tmp/notify.log"
EOF
chmod +x "$tmp/bin/gh" "$tmp/bin/copilot" "$tmp/bin/osascript"
export PATH="$tmp/bin:$PATH"

dir=$tmp/wb/prs/r-5
cat > "$dir/steps.json" <<'EOF'
{"repo": "o/r", "number": 5, "head": "abc123", "title": "Rename x",
 "gist": "x is now y.", "why": "Ticket PROJ-1: y matches the API name.",
 "diagram": "a --> b",
 "steps": [{"title": "Rename field", "file": "A.java", "line": 2, "note": "Renames the field.",
            "before": "field x", "after": "field y",
            "why": [{"text": "match the API name", "tag": "stated", "source": "PR body"},
                    {"text": "fewer mappings", "tag": "inferred"}],
            "why_not": [{"text": "keep x and add an alias: two names for one value", "tag": "inferred"}],
            "tests": "ATest proves y is set", "hunks": ["int y"],
            "explain": [{"line": 2, "note": "the field is now `y`"}]},
           {"title": "Test the rename", "file": "A.java", "line": 2, "note": "Covers y.", "kind": "other", "hunks": ["int y"]}],
 "flow": "save()\n  rename field [1]",
 "threads": [{"summary": "Reviewer asked about the alias; author said no", "state": "resolved"}],
 "not_tested": "the serializer", "extra": "- Watch: JSON name changes"}
EOF
printf '# Context: o/r#5\n\nHead: abc123\n\n## Summary\n\nx is now y.\n\n## Sources read\n\n- PR body\n' > "$dir/context.md"

# --- pr-visual.py renders the new page parts.
"$tmp/wb/scripts/pr-visual.py" "$dir/steps.json" none >/dev/null || no "pr-visual.py must build the page"
page=$dir/explain.html
for want in \
  '<b>Why.</b> Ticket PROJ-1: y matches the API name.' \
  'class=before>field x' 'class=after>field y' \
  'match the API name <span class="tag stated">stated</span> <span class=src>PR body</span>' \
  'fewer mappings <span class="tag inferred">inferred</span>' \
  '<b>Why not.</b>' 'keep x and add an alias: two names for one value' \
  '<b>Tests.</b> ATest proves y is set' \
  '<h3>Review threads</h3>' 'Reviewer asked about the alias; author said no <span class=state>resolved</span>' \
  '<h3>Not tested</h3><p>the serializer' '<h3>Watch for</h3>' \
  '<h2>Flow</h2>' '<code>save()</code>' '<code>rename field</code> <a class=chip href=#s0' \
  '<div class=lnote><span class=nb>1</span>the field is now <code>y</code>' '<td class="no del">2</td><td class="c del"><code>  int x;</code></td><td class="no add">2</td><td class="c add"><code>  int y;</code>' \
  '<h2>Core changes</h2>' 'Other changes (1): tests, docs, config' 'Ask about this step' 'Ask anything'; do
  grep -Fq -- "$want" "$page" || no "page missing: $want"
done
sed 's/"tag": "inferred"}\]/"tag": "maybe"}]/' "$dir/steps.json" > "$tmp/bad.json"
cp "$tmp/bad.json" "$tmp/wb/prs/bad.json"
if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/bad.json" none >/dev/null 2>&1; then
  no "pr-visual.py must reject a why tag other than stated or inferred"
fi
for bad in 's/"kind": "other"/"kind": "misc"/' 's/rename field \[1\]/rename field [9]/' 's/"explain": \[{"line": 2, /"explain": [{/'; do
  sed "$bad" "$dir/steps.json" > "$tmp/wb/prs/bad.json"
  if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/bad.json" none >/dev/null 2>&1; then
    no "pr-visual.py must reject: $bad"
  fi
done
grep -Fq '<details class="card step" id=s1>' "$page" || no "an other step must start folded"
# Level 1 only: no Learn tab.
for absent in 'data-tab=learn' 'id=learn'; do
  if grep -Fq -- "$absent" "$page"; then no "a level 1 page must not have a Learn tab ($absent)"; fi
done

# --- Level 2: a learn block adds the Learn tab.
python3 - "$dir/steps.json" "$tmp/wb/prs/learn.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
s["learn"] = {
  "concepts": [{"name": "Field rename", "explain": "One name for one value.", "use": "x becomes y",
                "source": "https://docs.oracle.com/javase/specs/"}],
  "design": "- Rename in place, no alias",
  "core": [{"title": "The rename", "file": "A.java", "hunks": ["int y"],
            "notes": [{"line": 2, "note": "the new field name"}]}],
  "quiz": [{"q": "Why no alias?", "a": "Two names for one value."},
           {"q": "What does ATest prove?", "a": "y is set."},
           {"q": "What is not tested?", "a": "The serializer."}]}
json.dump(s, open(sys.argv[2], "w"))
PY
"$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/learn.json" none >/dev/null || no "pr-visual.py must build a page with a learn block"
lpage=$tmp/wb/prs/explain.html
for want in 'data-tab=learn' '<section id=learn><h2>Learn</h2>' '<h3>Concepts</h3>' \
  '<b>Field rename.</b> One name for one value.' 'href="https://docs.oracle.com/javase/specs/">source</a>' \
  '<h3>Design</h3>' 'Rename in place, no alias' '<h3>Core change, line by line</h3>' \
  '<span class=nb>1</span>the new field name' '<h3>Check yourself</h3>' 'Why no alias?' \
  '<summary>Show answer</summary><p>Two names for one value.</p>' 'Write your answer as a note on a question'; do
  grep -Fq -- "$want" "$lpage" || no "learn page missing: $want"
done
python3 - "$tmp/wb/prs/learn.json" "$tmp/wb/prs/learn-bad.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1])); s["learn"]["quiz"] = s["learn"]["quiz"][:2]
json.dump(s, open(sys.argv[2], "w"))
PY
if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/learn-bad.json" none >/dev/null 2>&1; then
  no "pr-visual.py must reject a quiz with fewer than 3 questions"
fi
python3 - "$tmp/wb/prs/learn.json" "$tmp/wb/prs/learn-bad.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1])); del s["learn"]["concepts"][0]["source"]
json.dump(s, open(sys.argv[2], "w"))
PY
if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/learn-bad.json" none >/dev/null 2>&1; then
  no "pr-visual.py must reject a concept without a source"
fi

# --- Stories: cards before the files; a hop with a step folds that step's code into it.
story_json() {
python3 - "$tmp/wb/prs/learn.json" "$tmp/wb/prs/story.json" "$1" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
st = {"title": "Rename to match the API", "need": "one name for one value", "obvious": "add an alias",
      "blocked": "the serializer writes both names", "cost": "old clients must update",
      "so": [{"phase": "build", "text": "rename the field", "ref": "A.java:2", "step": 1}]}
s["stories"] = [st]
s["learn"]["concepts"][0]["story"] = dict(st, so=[{"text": "one name"}])
bad = sys.argv[3]
if bad == "twice": s["stories"].append(dict(st, title="Again"))
if bad == "range": st["so"][0]["step"] = 9
if bad == "nohops": del st["so"]
json.dump(s, open(sys.argv[2], "w"))
PY
}
story_json ok
"$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/story.json" none >/dev/null || no "pr-visual.py must build a page with stories"
for want in '<h2>Stories<button class=codeall' '<h3>Rename to match the API</h3>' \
  '<span class=slab>Blocked</span><p>the serializer writes both names' \
  '<span class=sphase>build</span><span class=stext>rename the field</span><span class=sref>A.java:2</span></summary>' \
  '<span class=slab>Cost</span><p>old clients must update' \
  '<li class=hasc><details class="step hop" id=s0><summary><span class=sphase>build' 'const openStep'; do
  grep -Fq -- "$want" "$lpage" || no "story page missing: $want"
done
[ "$(grep -o 'class=story>' "$lpage" | wc -l)" -eq 2 ] || no "a concept story must render in the Learn tab"
if grep -Fq '<h2>Core changes</h2>' "$lpage"; then no "Core changes must hide when every core step is in a story"; fi
if grep -Fq '<h2>Flow</h2>' "$lpage"; then no "Flow must hide when there are stories"; fi
for bad in twice range nohops; do
  story_json "$bad"
  if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/story.json" none >/dev/null 2>&1; then
    no "pr-visual.py must reject a story with: $bad"
  fi
done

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

# --- prsum --learn asks for level 2.
out=$(COPILOT_BIN=echo "$tmp/wb/scripts/pr-explain.sh" --learn o/r#5 2>&1) || no "prsum --learn must succeed: $out"
printf '%s\n' "$out" | grep -Fq 'pr-explain skill on o/r#5 at level 2.' || no "prsum --learn must ask for level 2: $out"

[ "$failed" -eq 0 ] || exit 1
echo "pr page tests passed"
