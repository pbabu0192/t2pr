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
            "tests": "ATest proves y is set", "hunks": ["int y"]}],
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
  '<b>Review threads.</b>' 'Reviewer asked about the alias; author said no <span class=state>resolved</span>' \
  '<b>Not tested.</b> the serializer'; do
  grep -Fq -- "$want" "$page" || no "page missing: $want"
done
sed 's/"tag": "inferred"}\]/"tag": "maybe"}]/' "$dir/steps.json" > "$tmp/bad.json"
cp "$tmp/bad.json" "$tmp/wb/prs/bad.json"
if "$tmp/wb/scripts/pr-visual.py" "$tmp/wb/prs/bad.json" none >/dev/null 2>&1; then
  no "pr-visual.py must reject a why tag other than stated or inferred"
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

[ "$failed" -eq 0 ] || exit 1
echo "pr page tests passed"
