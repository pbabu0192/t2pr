#!/bin/sh
set -eu

usage() {
  echo 'usage: pr-explain.sh [-m MODEL] [-e EFFORT] [--learn] <PR> [1|2] [instructions...]' >&2
  echo '       pr-explain.sh --resume <PR>' >&2
  echo >&2
  echo '  PR            URL, owner/repo#123, or a number (cwd origin, else pick a registered repo)' >&2
  echo '  1|2           walkthrough (default), or full learn with a saved note' >&2
  echo '  --learn       same as level 2: the review page also gets a Learn tab' >&2
  echo "  -m, --model   default $model" >&2
  echo "  -e, --effort  default $effort; one of: $t2pr_efforts" >&2
  echo '  --resume      start an answer-only builder on the existing review page' >&2
  exit 2
}

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/models.sh"
model=$t2pr_model
effort=$t2pr_effort
resume=0
learn=0

while [ "$#" -gt 0 ]; do
  case $1 in
    -m|--model) [ "$#" -ge 2 ] || usage; model=$2; shift 2 ;;
    -e|--effort) [ "$#" -ge 2 ] || usage; effort=$2; shift 2 ;;
    --resume) resume=1; shift ;;
    --learn) learn=1; shift ;;
    -h|--help) usage ;;
    --) shift; break ;;
    -?*) echo "unknown option: $1" >&2; usage ;;
    *) break ;;
  esac
done
[ "$#" -ge 1 ] || usage
check_effort "$effort"
deny_list=$("$script_dir/deny-args.sh" prsum)   # stops here without the safety guard

. "$script_dir/roots.sh"
root=$data_root
registry=$root/repositories.local.yaml
repos_root=$(awk '$1 == "repos_root:" { sub(/^[^:]*:[[:space:]]*/, ""); sub(/[[:space:]]*#.*$/, ""); print; exit }' "$registry" 2>/dev/null || true)

github_repo() {
  git -C "$1" remote get-url origin 2>/dev/null |
    sed -nE 's#^(git@github\.com:|https://github\.com/)([^/]+/[^/]+)$#\2#p' | sed 's#\.git$##'
}

# Lists registered repos with the title of PR $number in each, then reads a choice from stdin.
pick_repo() {
  [ -f "$registry" ] || { echo "no $registry to pick a repo from" >&2; return 1; }
  pick_dir=$(mktemp -d)
  trap 'rm -rf "$pick_dir"' INT TERM
  awk '/^repositories:/ { r = 1; next }
       r && /^  [^ ]/ { n = $1; sub(/:$/, "", n); next }
       r && $1 == "path:" { sub(/^[[:space:]]*path:[[:space:]]*/, ""); sub(/[[:space:]]*#.*$/, ""); print n "\t" $0 }' \
    "$registry" > "$pick_dir/list"
  count=0
  while IFS='	' read -r _ clone; do
    case $clone in /*) ;; *) clone=${repos_root%/}/$clone ;; esac
    slug=$(github_repo "$clone")
    [ -n "$slug" ] || continue
    count=$((count + 1))
    printf '%s\n' "$slug" > "$pick_dir/$count.repo"
    gh pr view "$number" -R "$slug" --json title,state \
      -q '.title + " (" + (.state | ascii_downcase) + ")"' \
      > "$pick_dir/$count.title" 2>/dev/null < /dev/null &
  done < "$pick_dir/list"
  wait
  [ "$count" -gt 0 ] || { echo "no registered repo has a GitHub origin" >&2; rm -rf "$pick_dir"; return 1; }

  echo "PR #$number in which repo?" >&2
  default='' found=0 i=1
  while [ "$i" -le "$count" ]; do
    title=$(cat "$pick_dir/$i.title")
    [ -n "$title" ] && { found=$((found + 1)); default=$i; }
    printf '  %d) %-40s %s\n' "$i" "$(cut -d/ -f2 "$pick_dir/$i.repo")" "${title:--}" >&2
    i=$((i + 1))
  done
  [ "$found" -eq 1 ] || default=''
  printf 'Repo [%s]: ' "$default" >&2
  read -r choice || choice=''
  choice=${choice:-$default}
  case $choice in
    ''|*[!0-9]*) rm -rf "$pick_dir"; echo "no repo chosen" >&2; return 1 ;;
  esac
  [ "$choice" -ge 1 ] && [ "$choice" -le "$count" ] || { rm -rf "$pick_dir"; echo "no repo $choice" >&2; return 1; }
  cat "$pick_dir/$choice.repo"
  rm -rf "$pick_dir"
}

pr=$1
shift
case $pr in
  *github.com/*/pull/*)   # also a URL pasted with stray text around it
    path=${pr#*github.com/}
    repo=$(printf '%s' "$path" | cut -d/ -f1-2)
    number=$(printf '%s' "$path" | cut -d/ -f4)
    number=${number%%[!0-9]*}
    ;;
  */*#*)
    repo=${pr%%#*}
    number=${pr#*#}
    ;;
  *)
    number=${pr#\#}
    repo=$(github_repo .)
    ;;
esac

case $number in
  ''|*[!0-9]*) echo "not a PR number: $pr" >&2; usage ;;
esac

[ -n "$repo" ] || repo=$(pick_repo) || exit 2

if [ "$resume" -eq 1 ]; then
  PRSUM_MODEL=$model PRSUM_EFFORT=$effort exec "$script_dir/pr-page.sh" resume "$root/prs/${repo#*/}-$number"
fi

level=''
case ${1:-} in
  1|2) level=$1; shift ;;
esac
[ "$learn" -eq 0 ] || level=2

copilot_bin=${COPILOT_BIN:-copilot}
system_tmp_dir=$(CDPATH= cd -- /tmp && pwd -P)

prompt="⚠️ WARNING: --allow-all removes confirmation prompts and grants all tools, filesystem paths and URLs. Explicit deny rules still block listed actions; all other operations may proceed without approval.

$(roots_prompt) Use the pr-explain skill on $repo#$number"
[ -n "$level" ] && prompt="$prompt at level $level"
prompt="$prompt."
[ "$#" -gt 0 ] && prompt="$prompt Instructions: $*"

set -- -C "$root" --add-dir "${TMPDIR:-/tmp}" --add-dir "$system_tmp_dir"
[ "$engine_root" = "$root" ] || set -- "$@" --add-dir "$engine_root"
[ -n "$repos_root" ] && [ -d "$repos_root" ] && set -- "$@" --add-dir "$repos_root"

while IFS= read -r a; do set -- "$@" "$a"; done <<EOF
$deny_list
EOF
"$script_dir/session-marker.sh" "$$" prsum
T2PR_SESSION=1 T2PR_SCOPE=prsum T2PR_TASK_DIR=
export T2PR_SESSION T2PR_SCOPE T2PR_TASK_DIR

name="PR $repo#$number"
[ "$level" = 2 ] && name="Learn $repo#$number"
exec "$copilot_bin" "$@" \
  --name "$name" \
  --model "$model" --reasoning-effort "$effort" \
  --allow-all \
  --allow-tool 'shell(gh pr view:*)' --allow-tool 'shell(gh pr diff:*)' \
  --allow-tool 'shell(gh api:*)' \
  --allow-tool 'shell(git remote:*)' --allow-tool 'shell(git show:*)' \
  --allow-tool 'shell(git cat-file:*)' --allow-tool 'shell(git log:*)' \
  --allow-tool 'shell(acli jira workitem view:*)' --allow-tool 'shell(gh issue view:*)' \
  -i "$prompt"
