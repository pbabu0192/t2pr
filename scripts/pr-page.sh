#!/bin/sh
set -eu

# Builds the PR review page and runs the background builder that answers questions on it.
#
# usage: pr-page.sh start  <page-folder>   build explain.html from steps.json, start the builder
#        pr-page.sh resume <page-folder>   start an answer-only builder on an existing page
#
# The page folder is <workbench>/prs/<repo>-<n>/ and holds steps.json and context.md, written
# by the pr-explain skill. The builder is a headless Copilot run that follows
# .github/skills/pr-explain/BUILDER.md; its pid is in builder.pid and its log in builder.log.
# A builder that exits with an error gets a macOS notification and a line in builder.log.
# Env: COPILOT_BIN, PRSUM_MODEL, PRSUM_EFFORT.

usage() {
  echo 'usage: pr-page.sh start|resume <page-folder>' >&2
  exit 2
}

[ "$#" -eq 2 ] || usage
action=$1
case $action in start|resume) ;; *) usage ;; esac
dir=$2

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/roots.sh"
. "$script_dir/models.sh"
root=$data_root
copilot_bin=${COPILOT_BIN:-copilot}
model=${PRSUM_MODEL:-$t2pr_model}
effort=${PRSUM_EFFORT:-$t2pr_effort}
check_effort "$effort"

[ -d "$dir" ] && [ -f "$dir/steps.json" ] && [ -f "$dir/context.md" ] || {
  if [ "$action" = resume ]; then
    echo "no page in $dir; run: prsum <PR> first" >&2
  else
    echo "missing steps.json or context.md in $dir" >&2
  fi
  exit 1
}
dir=$(CDPATH= cd -- "$dir" && pwd)

if [ -f "$dir/builder.pid" ] && kill -0 "$(cat "$dir/builder.pid")" 2>/dev/null; then
  echo "a builder is already running for this page (pid $(cat "$dir/builder.pid")); ask on the page" >&2
  exit 1
fi

field() { # key from steps.json (top level, string or number)
  python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$dir/steps.json" "$1"
}
repo=$(field repo)
number=$(field number)
head=$(field head)

moved=''
if [ "$action" = start ]; then
  # Fails if the PR head moved since steps.json was written.
  "$script_dir/pr-visual.py" "$dir/steps.json" none >/dev/null
  mode=build
  # The builder answers through lavish (npx); without Node the page is still complete.
  command -v npx >/dev/null 2>&1 || {
    echo "Page ready: $dir/explain.html. Open it in a browser."
    echo "Install Node.js (npx) to ask questions on the page, then run: prsum --resume $repo#$number"
    exit 0
  }
else
  [ -f "$dir/explain.html" ] || { echo "no page in $dir; run: prsum $repo#$number first" >&2; exit 1; }
  now=$(gh pr view "$number" -R "$repo" --json headRefOid -q .headRefOid 2>/dev/null || true)
  if [ -n "$now" ] && [ "$now" != "$head" ]; then
    moved="PR head moved: $head → $now. Show the warning on the page and offer a rebuild."
    echo "PR changed since this page was built ($head → $now). Rebuild with: prsum $repo#$number"
  fi
  mode=answer
fi

prompt="$(roots_prompt) Read $engine_root/.github/skills/pr-explain/BUILDER.md and follow it.
Page folder: $dir. PR: $repo#$number. Mode: $mode.${moved:+ $moved}"

system_tmp_dir=$(CDPATH= cd -- /tmp && pwd -P)
set -- -C "$root" --add-dir "$dir" --add-dir "${TMPDIR:-/tmp}" --add-dir "$system_tmp_dir"
[ "$engine_root" = "$root" ] || set -- "$@" --add-dir "$engine_root"
deny_list=$("$script_dir/deny-args.sh" prsum)
while IFS= read -r a; do set -- "$@" "$a"; done <<EOF
$deny_list
EOF
T2PR_SESSION=1 T2PR_SCOPE=prsum T2PR_TASK_DIR=
export T2PR_SESSION T2PR_SCOPE T2PR_TASK_DIR
# Nobody watches the builder: if it exits with an error (login, crash), notify and log it.
# builder.pid is this wrapper; the guard finds the session marker on Copilot's parent.
nohup sh -c '
  log=$1 label=$2; shift 2
  "$@" > "$log" 2>&1
  rc=$?
  [ "$rc" -eq 0 ] && exit 0
  msg="$label: page builder failed (exit $rc). See $log"
  echo "$msg" >> "$log"
  command -v osascript >/dev/null 2>&1 &&
    osascript -e "on run argv" -e "display notification (item 1 of argv) with title \"prsum\" sound name \"Basso\"" -e "end run" "$msg"
  exit "$rc"' sh "$dir/builder.log" "$repo#$number" "$copilot_bin" "$@" \
  --model "$model" --reasoning-effort "$effort" \
  --no-ask-user --allow-all \
  -p "$prompt" > /dev/null 2>&1 &
echo "$!" > "$dir/builder.pid"
"$script_dir/session-marker.sh" "$(cat "$dir/builder.pid")" prsum

if [ "$mode" = build ]; then
  echo "Page builder started for $repo#$number. You get a notification when the page is ready."
else
  echo "Answer-only builder started for $repo#$number. Ask your questions on the page."
fi
echo "Log: $dir/builder.log"
