#!/bin/sh
set -eu

usage() {
  echo 'usage: start-ticket.sh                        show status.sh (every open ticket)' >&2
  echo '       start-ticket.sh [-m MODEL] [-e EFFORT] <TICKET|URL> [REPOSITORY]' >&2
  echo '         TICKET: PROJ-123, #123 or owner/repo#123; URL: Jira or GitHub issue' >&2
  echo '       start-ticket.sh [-m MODEL] [-e EFFORT] -s "<idea>"   shape a new ticket' >&2
  echo '       start-ticket.sh [-m MODEL] [-e EFFORT] -x "<idea>"   explore, no ticket' >&2
  echo >&2
  echo "  -m, --model   default $default_model, or set KICKOFF_MODEL" >&2
  echo "  -e, --effort  default $default_effort, or set KICKOFF_EFFORT" >&2
  echo "                one of: $valid_efforts" >&2
  echo "  -s, --shape   turn the idea into a ticket" >&2
  echo "  -x, --explore investigate the idea, never create a ticket" >&2
  exit 2
}

default_model=claude-opus-5.5
default_effort=medium
valid_efforts='none minimal low medium high xhigh max'

model=${KICKOFF_MODEL:-$default_model}
effort=${KICKOFF_EFFORT:-$default_effort}
idea_mode=''

while [ "$#" -gt 0 ]; do
  case $1 in
    -m|--model)
      [ "$#" -ge 2 ] || usage
      model=$2
      shift 2
      ;;
    -e|--effort)
      [ "$#" -ge 2 ] || usage
      effort=$2
      shift 2
      ;;
    -s|--shape)
      idea_mode=shape
      shift
      ;;
    -x|--explore)
      idea_mode=explore
      shift
      ;;
    -h|--help) usage ;;
    --) shift; break ;;
    -?*) echo "unknown option: $1" >&2; usage ;;
    *) break ;;
  esac
done

case " $valid_efforts " in
  *" $effort "*) ;;
  *)
    echo "invalid effort: $effort" >&2
    echo "one of: $valid_efforts" >&2
    exit 2
    ;;
esac

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")

if [ "$#" -eq 0 ]; then
  exec "$script_dir/status.sh"
fi

registry="$root/repositories.local.yaml"
copilot_bin=${COPILOT_BIN:-copilot}
allow_all_warning='⚠️ WARNING: --allow-all removes confirmation prompts and grants all tools, filesystem paths and URLs. Explicit deny rules still block listed actions; all other operations may proceed without approval.'
system_tmp_dir=$(CDPATH= cd -- /tmp && pwd -P)

registry_get() {
  key=$1
  [ -f "$registry" ] || return 0
  awk -v k="$key:" '
    $1 == k {
      sub("^" k "[[:space:]]*", "")
      sub(/[[:space:]]*#.*$/, "")
      print
      exit
    }
  ' "$registry"
}

repos_root_cfg=$(registry_get repos_root)
worktrees_root_cfg=$(registry_get worktrees_root)
worktrees_root_cfg=${worktrees_root_cfg:-$HOME/worktrees}

command -v "$copilot_bin" >/dev/null || {
  echo "copilot not found on PATH" >&2
  exit 1
}

if parsed=$("$script_dir/ticket-ref.sh" "$1" "$root"); then
  first=${parsed%%	*}
  tracker_ref=${parsed#*	}
else
  idea_text=$1
  [ -n "$idea_mode" ] || {
    echo "an idea needs -s (shape a ticket) or -x (explore, no ticket)" >&2
    usage
  }
  set -- -C "$root" --add-dir "${TMPDIR:-/tmp}" --add-dir "$system_tmp_dir"
  [ -n "$repos_root_cfg" ] && [ -d "$repos_root_cfg" ] && set -- "$@" --add-dir "$repos_root_cfg"
  [ -d "$worktrees_root_cfg" ] && set -- "$@" --add-dir "$worktrees_root_cfg"
  if [ "$idea_mode" = explore ]; then
    task_instruction="Explore this idea in the codebase per Exploring an idea. Never create a ticket or run init-task.sh: $idea_text"
  else
    task_instruction="Shape a ticket for this idea, and stop at the next human gate: $idea_text"
  fi
  exec "$copilot_bin" "$@" \
    --model "$model" --reasoning-effort "$effort" \
    --experimental \
    --allow-all \
    --allow-tool 'shell(osascript:*)' \
    --allow-tool 'shell(herdr notification:*)' \
    --allow-tool 'shell(git:*)' \
    --deny-tool 'shell(git push:*)' --deny-tool 'shell(git commit:*)' \
    --deny-tool 'shell(git merge:*)' --deny-tool 'shell(git reset --hard:*)' \
    --deny-tool 'shell(git clean -f:*)' --deny-tool 'shell(git branch -D:*)' \
    --deny-tool 'shell(git checkout .)' --deny-tool 'shell(git restore .)' \
    --allow-tool 'shell(gh:*)' \
    --deny-tool 'shell(gh pr close:*)' --deny-tool 'shell(gh pr edit:*)' \
    --deny-tool 'shell(gh pr review:*)' --deny-tool 'shell(gh issue create:*)' \
    --deny-tool 'shell(gh issue close:*)' --deny-tool 'shell(gh issue edit:*)' \
    --deny-tool 'shell(gh repo delete:*)' --deny-tool 'shell(gh workflow run:*)' \
    --deny-tool 'shell(gh secret set:*)' --deny-tool 'shell(gh secret delete:*)' \
    --agent ticket-captain \
    -i "$allow_all_warning

Workbench checkout: $root. $task_instruction"
fi

ticket=$first
ticket_label=$ticket
[ "$tracker_ref" = "$ticket" ] || ticket_label="$ticket (tracker ref $tracker_ref)"
repository=${2:-}

[ -f "$registry" ] || {
  echo "missing $registry" >&2
  echo "run: cp -n repositories.example.yaml repositories.local.yaml" >&2
  exit 1
}

if [ -z "$repository" ]; then
  origin=$(git config --get remote.origin.url 2>/dev/null || true)
  origin=${origin%.git}
  repository=$(basename "$origin" 2>/dev/null || true)
fi

repo_path=$(awk -v repo="$repository" '
  $0 == "  " repo ":" { found = 1; next }
  found && /^  [^ ]/ { exit }
  found && $1 == "path:" {
    sub(/^[[:space:]]*path:[[:space:]]*/, "")
    sub(/[[:space:]]*#.*$/, "")
    print
    exit
  }
' "$registry")

if [ -n "$repo_path" ]; then
  case $repo_path in
    /*) ;;
    *)
      [ -n "$repos_root_cfg" ] || {
        echo "path for $repository is relative but no repos_root: is set in $registry" >&2
        exit 1
      }
      repo_path="${repos_root_cfg%/}/$repo_path"
      ;;
  esac
fi

if [ -z "$repo_path" ]; then
  echo "unknown repository: ${repository:-<none>}" >&2
  echo 'pass one of these, or run from inside its clone:' >&2
  awk '/^repositories:/ { in_repos = 1; next }
       in_repos && /^  [^ ]/ { sub(/:$/, "", $1); print "  " $1 }' "$registry" >&2
  exit 2
fi

[ -d "$repo_path" ] || {
  echo "path for $repository does not exist: $repo_path" >&2
  exit 1
}

set -- -C "$repo_path" --add-dir "$root" --add-dir "${TMPDIR:-/tmp}" --add-dir "$system_tmp_dir"
[ -n "$repos_root_cfg" ] && [ -d "$repos_root_cfg" ] && set -- "$@" --add-dir "$repos_root_cfg"
[ -d "$worktrees_root_cfg" ] && set -- "$@" --add-dir "$worktrees_root_cfg"

exec "$copilot_bin" "$@" \
  --model "$model" --reasoning-effort "$effort" \
  --experimental \
  --allow-all \
  --allow-tool 'shell(osascript:*)' \
  --allow-tool 'shell(herdr notification:*)' \
  --allow-tool 'shell(git:*)' \
  --deny-tool 'shell(git push:*)' --deny-tool 'shell(git commit:*)' \
  --deny-tool 'shell(git merge:*)' --deny-tool 'shell(git reset --hard:*)' \
  --deny-tool 'shell(git clean -f:*)' --deny-tool 'shell(git branch -D:*)' \
  --deny-tool 'shell(git checkout .)' --deny-tool 'shell(git restore .)' \
  --allow-tool 'shell(gh:*)' \
  --deny-tool 'shell(gh pr close:*)' --deny-tool 'shell(gh pr edit:*)' \
  --deny-tool 'shell(gh pr review:*)' --deny-tool 'shell(gh issue create:*)' \
  --deny-tool 'shell(gh issue close:*)' --deny-tool 'shell(gh issue edit:*)' \
  --deny-tool 'shell(gh repo delete:*)' --deny-tool 'shell(gh workflow run:*)' \
  --deny-tool 'shell(gh secret set:*)' --deny-tool 'shell(gh secret delete:*)' \
  --agent ticket-captain \
  -i "$allow_all_warning

Workbench checkout: $root. Handle $ticket_label. Start with intake and stop at the next human gate."
