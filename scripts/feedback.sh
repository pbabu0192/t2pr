#!/bin/sh
# t2pr feedback: save one line about t2pr; a separate agent checks it in the background.
#   feedback.sh [--type T] [--priority high|medium|low] [--where W] [--expected E] [--evidence P] <text>
#                                     save a note; --priority labels the issue "priority: <p>"
#   feedback.sh                       list the notes and their status
#   feedback.sh retry <FB-id>         check a note again (foreground)
#   feedback.sh set-status <FB-id> <data fix applied|dropped>
#   feedback.sh summary               one status line, or nothing
#   feedback.sh process <FB-id>       the check itself (started by save)
# Notes hold client context, so they live in <data root>/feedback/ and are never committed.
# The checker (copilot -p) only judges and writes one decision file. This script runs the
# client-data gate and gh.
set -eu
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/roots.sh"
. "$script_dir/models.sh"

fb=$data_root/feedback
work=$fb/.work
logs=${T2PR_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/t2pr}/feedback
copilot_bin=${COPILOT_BIN:-copilot}
gh_bin=${GH_BIN:-gh}
model=${T2PR_FEEDBACK_MODEL:-$t2pr_review_model}
helper="python3 -I $script_dir/feedback.py"

die() { echo "❌ t2pr feedback: $*" >&2; exit 1; }
field() { sed -n "s/^$2: //p" "$1" | head -n 1; }

set_status() { # <note> <status>
  awk -v s="$2" '!d && /^Status: /{ print "Status: " s; d = 1; next } { print }' "$1" > "$1.tmp.$$"
  mv "$1.tmp.$$" "$1"
}

set_check() { # <note> <text>: replace the "## Check" section
  awk '/^## Check$/{ exit } /^$/{ b++; next } { while (b) { print ""; b-- } print }' "$1" > "$1.tmp.$$"
  printf '\n## Check\n\n%s\n' "$2" >> "$1.tmp.$$"
  mv "$1.tmp.$$" "$1"
}

note_of() { # <FB-id>
  case $1 in FB-[0-9]*) ;; *) die "not a feedback id: $1" ;; esac
  [ -f "$fb/$1.md" ] || die "no note $1 in $(short "$fb")"
  printf '%s\n' "$fb/$1.md"
}

short() { case $1 in "$HOME"/*) printf '~/%s\n' "${1#"$HOME"/}" ;; *) printf '%s\n' "$1" ;; esac; }

ignore_folder() { # keep notes out of commits without changing a tracked file
  git -C "$data_root" rev-parse --git-dir >/dev/null 2>&1 || return 0
  git -C "$data_root" check-ignore -q feedback/x.md && return 0
  gd=$(git -C "$data_root" rev-parse --git-common-dir)
  case $gd in /*) ;; *) gd=$data_root/$gd ;; esac
  mkdir -p "$gd/info"
  printf '/feedback/\n' >> "$gd/info/exclude"
}

feedback_repo() { # owner/repo of the t2pr engine on GitHub
  [ -z "${T2PR_FEEDBACK_REPO:-}" ] || { printf '%s\n' "$T2PR_FEEDBACK_REPO"; return; }
  cfg=${T2PR_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/t2pr}/mode
  url=$(sed -n 's/^source=//p' "$cfg" 2>/dev/null | head -n 1)
  [ -n "$url" ] || url=$(git -C "$engine_root" remote get-url origin 2>/dev/null || true)
  printf '%s\n' "$url" | sed -nE 's#^(https://github\.com/|git@github\.com:)([^/]+/[^/]+)$#\2#p' | sed 's#\.git$##; s#/$##'
}

lock_live() { # <FB-id>: a check runs now
  pid=$(cat "$work/$1.lock/pid" 2>/dev/null || true)
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}

cmd_summary() {
  [ -d "$fb" ] || return 0
  checking=0 stuck=0 held=0 data=0
  for n in "$fb"/FB-*.md; do
    [ -f "$n" ] || continue
    id=$(basename "$n" .md)
    case $(field "$n" Status) in
      new|checking) if lock_live "$id" || [ "$(find "$n" -mmin -2 2>/dev/null)" ]; then checking=$((checking + 1)); else stuck=$((stuck + 1)); fi ;;
      held*) held=$((held + 1)) ;;
      'data fix proposed') data=$((data + 1)) ;;
    esac
  done
  line=''
  add() { [ "$1" -eq 0 ] || line="${line:+$line · }$1 $2"; }
  add "$checking" checking; add "$stuck" "stopped (t2pr feedback retry <id>)"; add "$held" held
  add "$data" "data fix waits"
  [ -z "$line" ] || echo "📝 feedback: $line"
}

cmd_list() {
  found=0
  for n in "$fb"/FB-*.md; do
    [ -f "$n" ] || continue
    [ "$found" -eq 1 ] || { echo "📝 t2pr feedback ($(short "$fb"))"; found=1; }
    title=$(sed -n '1s/^# FB-[0-9-]*: //p' "$n")
    printf '  %s  %-22s %s\n' "$(basename "$n" .md)" "$(field "$n" Status)" "$title"
  done
  [ "$found" -eq 1 ] || { echo "📝 No feedback yet. Save one: t2pr feedback \"<what happened>\""; return 0; }
  s=$(cmd_summary)
  [ -z "$s" ] || { echo; echo "$s"; }
}

cmd_add() {
  type=other where='' expected='' evidence='' priority=''
  while [ "$#" -gt 0 ]; do
    case $1 in
      --type) type=${2:?}; shift 2 ;;
      --where) where=${2:?}; shift 2 ;;
      --priority) priority=${2:?}; shift 2 ;;
      --expected) expected=${2:?}; shift 2 ;;
      --evidence) evidence=${2:?}; shift 2 ;;
      --) shift; break ;;
      -*) die "unknown option $1" ;;
      *) break ;;
    esac
  done
  text=$(printf '%s' "$*" | tr '\n' ' ' | sed 's/  */ /g; s/^ //; s/ $//')
  [ -n "$text" ] || die "say what happened: t2pr feedback \"<text>\""
  case $type in bug|feature|miss|other) ;; *) die "type must be bug, feature, miss or other" ;; esac
  case $priority in ""|high|medium|low) ;; *) die "priority must be high, medium or low" ;; esac
  mkdir -p "$fb" "$work"
  ignore_folder
  day=$(date +%Y%m%d) i=1
  while :; do
    id=FB-$day-$(printf '%02d' "$i")
    (set -C; : > "$fb/$id.md") 2>/dev/null && break
    i=$((i + 1))
  done
  title=$(printf '%s' "$text" | cut -c1-70)
  prio_line=''
  [ -z "$priority" ] || prio_line="Priority: $priority
"
  cat > "$fb/$id.md" <<EOF
# $id: $title

Type: $type
${prio_line}When: $(date '+%Y-%m-%d %H:%M')
Where: ${where:-unknown}
What happened: $text
Expected: ${expected:-unknown}
Evidence: ${evidence:-none}
Status: new
EOF
  if [ "${T2PR_FEEDBACK_SYNC:-0}" = 1 ]; then
    echo "📝 $id saved"
    cmd_process "$id"
  else
    mkdir -p "$logs"
    nohup "$0" process "$id" >> "$logs/$id.log" 2>&1 < /dev/null &
    echo "📝 $id saved; a separate agent checks it now. See: t2pr feedback"
  fi
}

finish() { # <note> <status> <check text>
  set_status "$1" "$2"
  set_check "$1" "$3"
  echo "  $(basename "$1" .md): $2"
}

cmd_process() {
  id=$1 note=$(note_of "$1")
  case $(field "$note" Status) in new|checking) ;; *) echo "  $id: $(field "$note" Status)"; return 0 ;; esac
  mkdir -p "$work"
  if ! mkdir "$work/$id.lock" 2>/dev/null; then
    lock_live "$id" && { echo "  $id: a check runs now"; return 0; }
    rm -rf "$work/$id.lock"; mkdir "$work/$id.lock"
  fi
  echo $$ > "$work/$id.lock/pid"
  trap 'rm -rf "$work/$id.lock"' EXIT
  set_status "$note" checking
  d=$work/$id.d
  rm -rf "$d" "$work/$id.decision.json"; mkdir -p "$d"
  repo=$(feedback_repo)
  issues=$work/$id.issues.json
  { [ -n "$repo" ] && "$gh_bin" issue list -R "$repo" --state open --limit 200 --json number,title,body 2>/dev/null; } > "$issues" || echo '[]' > "$issues"
  [ -s "$issues" ] || echo '[]' > "$issues"
  words=$($helper words "$data_root" | tr '\n' ',' | sed 's/,$//')
  decision=$work/$id.decision.json
  prompt="Use the feedback-to-ticket skill. Note: $note. Open t2pr issues: $issues. t2pr engine: $engine_root. Data repo: $data_root. Client words (never write them in title or body): ${words:-none}. Write the decision JSON to exactly this path: $decision"
  if ! "$copilot_bin" -p "$prompt" -C "$engine_root" --add-dir "$data_root" --model "$model" \
    --allow-tool "write($decision)" --no-ask-user -s --no-color > "$work/$id.checker.log" 2>&1; then
    finish "$note" "held: the checker failed" "Log: $work/$id.checker.log"; return 0
  fi
  if ! out=$($helper decision "$decision" "$d" 2>"$d/err"); then
    finish "$note" "held: the decision is not valid" "$(cat "$d/err") (file: $decision)"; return 0
  fi
  kind=$(printf '%s' "$out" | cut -f1) verdict=$(printf '%s' "$out" | cut -f2)
  dup=$(printf '%s' "$out" | cut -f3) type=$(printf '%s' "$out" | cut -f4)
  check="Kind: $kind
Verdict: $verdict
Reason: $(cat "$d/reason")
Evidence: $(cat "$d/evidence")"
  if [ "$verdict" = unclear ]; then finish "$note" "held: unclear" "$check"; return 0; fi
  if [ "$verdict" = not-supported ]; then finish "$note" "rejected" "$check"; return 0; fi
  if [ "$kind" = data ]; then
    finish "$note" "data fix proposed" "$check
Proposed fix: $(cat "$d/data_fix")"
    return 0
  fi
  [ -n "$repo" ] || { finish "$note" "held: no GitHub repo for t2pr" "$check"; return 0; }
  if hit=$(cat "$d/title" "$d/body" | $helper check "$data_root"); then :; else
    finish "$note" "held: client word \"$hit\" in the issue text" "$check
Title: $(cat "$d/title")"
    return 0
  fi
  printf '%s\n\n_Saved with `t2pr feedback` and checked by a separate agent._\n' "$(cat "$d/body")" > "$d/post"
  if [ "$dup" -gt 0 ]; then
    if url=$("$gh_bin" issue comment "$dup" -R "$repo" --body-file "$d/post" 2>"$d/err"); then
      finish "$note" "comment #$dup" "$check
Issue: $url"
    else
      finish "$note" "held: gh failed" "$check
gh: $(cat "$d/err")"
    fi
    return 0
  fi
  label=enhancement
  [ "$type" != bug ] || label=bug
  "$gh_bin" label create feedback -R "$repo" --color ededed --description "Saved with t2pr feedback" >/dev/null 2>&1 || true
  prio=$(field "$note" Priority)
  set -- --label feedback --label "$label"
  if [ -n "$prio" ]; then
    "$gh_bin" label create "priority: $prio" -R "$repo" --color ededed >/dev/null 2>&1 || true
    set -- "$@" --label "priority: $prio"
  fi
  if url=$("$gh_bin" issue create -R "$repo" --title "$(cat "$d/title")" --body-file "$d/post" "$@" 2>"$d/err"); then
    finish "$note" "created #${url##*/}" "$check
Issue: $url"
  else
    finish "$note" "held: gh failed" "$check
gh: $(cat "$d/err")"
  fi
}

case ${1:-} in
  '') cmd_list ;;
  list) cmd_list ;;
  summary) cmd_summary ;;
  process) [ "$#" -eq 2 ] || die "usage: feedback.sh process <FB-id>"; cmd_process "$2" ;;
  retry)
    [ "$#" -eq 2 ] || die "usage: t2pr feedback retry <FB-id>"
    n=$(note_of "$2"); lock_live "$2" && die "$2: a check runs now"
    set_status "$n" new; cmd_process "$2" ;;
  set-status)
    [ "$#" -eq 3 ] || die "usage: feedback.sh set-status <FB-id> <data fix applied|dropped>"
    case $3 in 'data fix applied'|dropped) ;; *) die "status must be: data fix applied | dropped" ;; esac
    n=$(note_of "$2"); set_status "$n" "$3"; echo "  $2: $3" ;;
  *) cmd_add "$@" ;;
esac
