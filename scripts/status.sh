#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/roots.sh"
root=$data_root
tasks_dir="$root/tasks"

# Optional ticket ref (PROJ-123, #123, owner/repo#123 or a Jira/GitHub issue URL) limits output to that task.
sel='*'
if [ "$#" -gt 0 ]; then
  parsed=$("$script_dir/ticket-ref.sh" "$1" "$root") || {
    echo "usage: status.sh [PROJ-123|#123|owner/repo#123|issue URL]" >&2
    exit 2
  }
  sel=${parsed%%	*}
  ref=$1
  set -- "$tasks_dir/$sel"/status.yaml "$tasks_dir/$sel"/*/status.yaml
  [ -f "$1" ] || [ -f "$2" ] || { echo "no task for $ref (tasks/$sel)"; exit 0; }
fi

field() {
  line=$(grep "^$1:" "$2" 2>/dev/null | head -1) || true
  val=${line#*: }
  case $val in
    \"*) val=${val#\"}; val=${val%%\"*} ;;
    \'*) val=${val#\'}; val=${val%%\'*} ;;
    *) val=${val%%#*} ;;
  esac
  printf '%s' "$val" | sed -e 's/[[:space:]]*$//'
}

rank() {
  case $1 in
    waiting_human) echo 0 ;;
    blocked) echo 1 ;;
    in_progress) echo 2 ;;
    handed_off) echo 3 ;;
    landed) echo 4 ;;
    closed) echo 5 ;;
    *) echo 6 ;;
  esac
}

term_width=$(tput cols 2>/dev/null) || term_width=100
case $term_width in ''|*[!0-9]*) term_width=100 ;; esac
[ "$term_width" -ge 40 ] || term_width=100

# Wraps TEXT at word boundaries to WIDTH columns, one line per output line,
# trailing spaces stripped. Plain truncation throws away real information;
# this keeps all of it, just spread across lines instead of one wide row.
wrap_text() {
  width=$1
  text=$2
  printf '%s\n' "$text" | fold -s -w "$width" | sed -e "s/[[:space:]]*\$//"
}

# Wraps TEXT at WIDTH and indents every resulting line by INDENT spaces.
print_wrapped() {
  indent=$1
  text=$2
  pad=$(printf '%*s' "$indent" '')
  width=$((term_width - indent))
  [ "$width" -ge 20 ] || width=20
  wrap_text "$width" "$text" | sed "s/^/$pad/"
}

set -- "$tasks_dir"/$sel/status.yaml "$tasks_dir"/$sel/*/status.yaml
if [ ! -e "$1" ] && [ ! -e "$2" ]; then
  echo "no tickets under tasks/"
  exit 0
fi

registry="$root/repositories.local.yaml"
repos_root_cfg=$(awk '
  $1 == "repos_root:" {
    sub(/^repos_root:[[:space:]]*/, "")
    sub(/[[:space:]]*#.*$/, "")
    print
    exit
  }
' "$registry" 2>/dev/null) || true
worktrees_root_cfg=$(awk '
  $1 == "worktrees_root:" {
    sub(/^worktrees_root:[[:space:]]*/, "")
    sub(/[[:space:]]*#.*$/, "")
    print
    exit
  }
' "$registry" 2>/dev/null) || true
worktrees_root_cfg=${worktrees_root_cfg:-$HOME/worktrees}
gh_available=0
command -v gh >/dev/null 2>&1 && gh_available=1

# A tab is POSIX "IFS whitespace", so read/sort collapse empty fields next
# to it (e.g. an empty branch shifts every later column left by one). Use
# the unit-separator byte instead; it's never whitespace and never collapsed.
fs=$(printf '\037')
tmp=${TMPDIR:-/tmp}/t2pr-status-$$
trap 'rm -f "$tmp"' EXIT HUP INT TERM

for status in "$tasks_dir"/$sel/status.yaml "$tasks_dir"/$sel/*/status.yaml; do
  [ -f "$status" ] || continue
  ticket=$(field ticket "$status")
  phase=$(field phase "$status")
  state=$(field state "$status")
  repository=$(field repository "$status")
  next_action=$(field next_action "$status")
  printf "%s${fs}%s${fs}%s${fs}%s${fs}%s${fs}%s\n" "$(rank "$state")" "$ticket" "$state" "$phase" "$repository" "$next_action"
done > "$tmp"

# Size TICKET/STATE/PHASE/REPOSITORY to what the data actually needs (floor
# at the header label), instead of a fixed guess, so NEXT_ACTION (the
# actionable column) gets whatever width is left over.
widths=$(awk -F "$fs" '
  { if (length($2) > tw) tw = length($2)
    if (length($3) > sw) sw = length($3)
    if (length($4) > pw) pw = length($4)
    if (length($5) > rw) rw = length($5) }
  END {
    if (tw < 6) tw = 6
    if (sw < 5) sw = 5
    if (pw < 5) pw = 5
    if (rw < 10) rw = 10
    print tw, sw, pw, rw
  }
' "$tmp")
ticket_w=${widths%% *}; rest=${widths#* }
state_w=${rest%% *}; rest=${rest#* }
phase_w=${rest%% *}
repo_w=${rest#* }

next_action_width=$((term_width - ticket_w - state_w - phase_w - repo_w - 8))
[ "$next_action_width" -ge 30 ] || next_action_width=30
row_indent=$((ticket_w + state_w + phase_w + repo_w + 8))
row_pad=$(printf '%*s' "$row_indent" '')

printf "%-${ticket_w}s  %-${state_w}s  %-${phase_w}s  %-${repo_w}s  %s\n" \
  TICKET STATE PHASE REPOSITORY NEXT_ACTION
sort -t "$fs" -k1,1n "$tmp" | while IFS="$fs" read -r _ ticket state phase repository next_action; do
  wrapped=$(wrap_text "$next_action_width" "$next_action")
  printf "%-${ticket_w}s  %-${state_w}s  %-${phase_w}s  %-${repo_w}s  %s\n" \
    "$ticket" "$state" "$phase" "$repository" "$(printf '%s\n' "$wrapped" | head -n 1)"
  printf '%s\n' "$wrapped" | tail -n +2 | sed "s/^/$row_pad/"
done

echo
echo "Worktrees:"

wt_tmp=${TMPDIR:-/tmp}/t2pr-worktrees-$$
: > "$wt_tmp"
trap 'rm -f "$tmp" "$wt_tmp"' EXIT HUP INT TERM

if [ -d "$worktrees_root_cfg" ]; then
  for status in "$tasks_dir"/$sel/status.yaml "$tasks_dir"/$sel/*/status.yaml; do
    [ -f "$status" ] || continue
    ticket=$(field ticket "$status")
    ticket_lower=$(printf '%s' "$ticket" | tr '[:upper:]' '[:lower:]')
    find "$worktrees_root_cfg" -mindepth 2 -maxdepth 2 -type d -iname "*${ticket_lower}-*" -not -path "*/.trash/*" 2>/dev/null |
    while IFS= read -r wt_path; do
      repo_name=$(basename "$(dirname "$wt_path")")
      branch=$(git -C "$wt_path" branch --show-current 2>/dev/null) || branch=""
      pr_info="none"
      if [ "$gh_available" -eq 1 ] && [ -n "$branch" ]; then
        pr_info=$(cd "$wt_path" && gh pr list --head "$branch" --state all --json number,state \
          --jq 'if (.[0] == null) then "none" else "#\(.[0].number) \(.[0].state)" end' 2>/dev/null) || pr_info="?"
        [ -n "$pr_info" ] || pr_info="none"
      fi
      printf "%s${fs}%s${fs}%s${fs}%s${fs}%s\n" "$ticket" "$repo_name" "$branch" "$pr_info" "$wt_path" >> "$wt_tmp"
    done
  done
fi

if [ -s "$wt_tmp" ]; then
  wt_widths=$(awk -F "$fs" '
    { if (length($1) > tw) tw = length($1)
      if (length($2) > rw) rw = length($2)
      if (length($4) > pw) pw = length($4) }
    END {
      if (tw < 6) tw = 6
      if (rw < 10) rw = 10
      if (pw < 2) pw = 2
      print tw, rw, pw
    }
  ' "$wt_tmp")
  wt_ticket_w=${wt_widths%% *}; wt_rest=${wt_widths#* }
  wt_repo_w=${wt_rest%% *}
  wt_pr_w=${wt_rest#* }

  wt_detail_width=$((term_width - wt_ticket_w - wt_repo_w - wt_pr_w - 6))
  [ "$wt_detail_width" -ge 20 ] || wt_detail_width=20
  wt_row_indent=$((wt_ticket_w + wt_repo_w + wt_pr_w + 6))
  wt_row_pad=$(printf '%*s' "$wt_row_indent" '')

  printf "%-${wt_ticket_w}s  %-${wt_repo_w}s  %-${wt_pr_w}s  %s\n" \
    TICKET REPOSITORY PR "BRANCH / PATH"
  sort -u "$wt_tmp" | while IFS="$fs" read -r ticket repo_name branch pr_info wt_path; do
    [ -n "$branch" ] && detail="$branch -> $wt_path" || detail="$wt_path"
    case $pr_info in
      *MERGED*) detail="$detail ⚠ merged; delete this worktree" ;;
    esac
    wrapped=$(wrap_text "$wt_detail_width" "$detail")
    printf "%-${wt_ticket_w}s  %-${wt_repo_w}s  %-${wt_pr_w}s  %s\n" \
      "$ticket" "$repo_name" "$pr_info" "$(printf '%s\n' "$wrapped" | head -n 1)"
    printf '%s\n' "$wrapped" | tail -n +2 | sed "s/^/$wt_row_pad/"
  done
else
  echo "  none found under $worktrees_root_cfg"
fi

echo
echo "PR / ticket-state checks:"

if [ "$gh_available" -ne 1 ]; then
  echo "  skipped: gh not on PATH"
  exit 0
fi

any_alert=0
for status in "$tasks_dir"/$sel/status.yaml "$tasks_dir"/$sel/*/status.yaml; do
  [ -f "$status" ] || continue
  ticket=$(field ticket "$status")
  branch=$(field branch "$status")
  repository=$(field repository "$status")
  state=$(field state "$status")
  phase=$(field phase "$status")

  [ -n "$branch" ] || continue
  [ -n "$repository" ] && [ "$repository" != "unknown" ] || continue

  repo_path=$(awk -v repo="$repository" '
    $0 == "  " repo ":" { found = 1; next }
    found && /^  [^ ]/ { exit }
    found && $1 == "path:" {
      sub(/^[[:space:]]*path:[[:space:]]*/, "")
      sub(/[[:space:]]*#.*$/, "")
      print
      exit
    }
  ' "$registry" 2>/dev/null) || true
  [ -n "$repo_path" ] || continue
  case $repo_path in
    /*) ;;
    *) [ -n "$repos_root_cfg" ] && repo_path="${repos_root_cfg%/}/$repo_path" ;;
  esac
  [ -d "$repo_path/.git" ] || continue

  merged_pr=$(cd "$repo_path" && gh pr list --head "$branch" --state merged --json number,url --jq '.[0] | "#\(.number) \(.url)"' 2>/dev/null) || true
  [ -n "$merged_pr" ] || continue

  if [ "$state" != "closed" ]; then
    echo "  ALERT $ticket ($repository)"
    print_wrapped 10 "PR $merged_pr merged, ticket state is '$state' (phase: $phase); verify closure"
    any_alert=1
  fi
done

[ "$any_alert" -eq 1 ] || echo "  none"
