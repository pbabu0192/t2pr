#!/bin/sh
set -eu

help_text() {
  cat <<EOF
kickoff: every t2pr session starts here.

  kickoff                                  status: every open ticket, waiting ones first
  kickoff <TICKET|URL> [REPOSITORY]        start or resume a ticket
                                           TICKET: PROJ-123, #123 or owner/repo#123
                                           REPOSITORY: from the registry; default: the cwd clone
  kickoff -s "<idea>"                      shape the idea into a ticket draft
  kickoff -x "<idea>"                      explore the idea; research and verdict, no ticket
  kickoff -a "<task>" [REPOSITORY]         ad-hoc work, no ticket: task folder ADHOC-<n>,
                                           same gates (plan approval, worktree, PR on your yes)
  kickoff -w <PR> [1|2] ["focus"]          walkthrough: explain a PR, then a review page
                                           you ask questions on (read-only)
  kickoff -w --resume <PR>                 restart the page builder on an existing page
  kickoff -l <PR> ["focus"]                learn: the walkthrough plus a Learn tab
  kickoff -v <PR|branch> [REPOSITORY]      verify a change with verify-change, in its own session
  kickoff -f "<text>"                      feedback about t2pr; a background agent files it
  kickoff -f                               your feedback notes and their status

  PR: URL, owner/repo#123 or a number (the cwd clone's origin, else pick a registered repo).

Options (before the flag):
  -m, --model MODEL     default $default_model, or set KICKOFF_MODEL
  -e, --effort EFFORT   default $default_effort, or set KICKOFF_EFFORT
                        one of: $t2pr_efforts
  --here                inside a Copilot chat (the /kickoff skill): turn on the guard
                        for this chat and print the folders and the task, no new Copilot
  -h, --help            this help

Old names still work: prsum <PR> = kickoff -w <PR>; t2pr feedback = kickoff -f.
EOF
}

usage() {
  help_text >&2
  exit 2
}

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/models.sh"
default_model=$t2pr_model
default_effort=$t2pr_effort

model=${KICKOFF_MODEL:-$default_model}
effort=${KICKOFF_EFFORT:-$default_effort}
idea_mode=''
route=''
here=0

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
    -a|--adhoc)
      idea_mode=adhoc
      shift
      ;;
    -w|--walkthrough) route=walkthrough; shift; break ;;
    -l|--learn) route=learn; shift; break ;;
    -v|--verify) route=verify; shift; break ;;
    -f|--feedback) route=feedback; shift; break ;;
    --here) here=1; shift ;;
    -h|--help) help_text; exit 0 ;;
    --) shift; break ;;
    -?*) echo "unknown option: $1" >&2; usage ;;
    *) break ;;
  esac
done

check_effort "$effort"

# Routes to the other launchers; the flags after the route flag are theirs.
if [ "$here" -eq 1 ]; then
  case $route in
    walkthrough|learn) echo "In a chat, use the pr-explain skill: /pr-explain $*"; exit 0 ;;
  esac
fi
case $route in
  walkthrough) exec "$script_dir/pr-explain.sh" -m "$model" -e "$effort" "$@" ;;
  learn) exec "$script_dir/pr-explain.sh" -m "$model" -e "$effort" --learn "$@" ;;
  feedback) exec "$script_dir/feedback.sh" "$@" ;;
  verify) [ "$#" -ge 1 ] || { echo "-v needs a PR or branch to verify" >&2; usage; } ;;
esac

. "$script_dir/roots.sh"
root=$data_root

if [ "$#" -eq 0 ]; then
  exec "$script_dir/status.sh"
fi

registry="$root/repositories.local.yaml"
copilot_bin=${COPILOT_BIN:-copilot}
allow_all_warning='⚠️ WARNING: --allow-all removes confirmation prompts and grants all tools, filesystem paths and URLs. Explicit deny rules still block listed actions; all other operations may proceed without approval.'
system_tmp_dir=$(CDPATH= cd -- /tmp && pwd -P)

# Marks this process (it execs copilot, so $$ is the Copilot pid) as a t2pr session for
# scripts/guard.py, and exports the same values for hooks that inherit the environment.
# With --here, the marker goes on the running Copilot chat instead (see chat_pid).
mark_session() {
  "$script_dir/session-marker.sh" "$session_pid" kickoff "$1"   # also records both roots
  T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR=$1
  export T2PR_SESSION T2PR_SCOPE T2PR_TASK_DIR
}

# The outermost parent process named copilot: the chat that runs this script. The guard walks
# parents from its hook, so the marker must be on a process above the hook. T2PR_SESSION_PID
# overrides it (tests).
chat_pid() {
  [ -z "${T2PR_SESSION_PID:-}" ] || { echo "$T2PR_SESSION_PID"; return; }
  p=$$ found='' i=0
  while [ "$i" -lt 30 ]; do
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ') || break
    case $p in ''|0|1) break ;; esac
    c=$(ps -o comm= -p "$p" 2>/dev/null) || break
    [ "${c##*/}" = copilot ] && found=$p
    i=$((i + 1))
  done
  echo "$found"
}

# A short session name for the Copilot sessions list, e.g. "PROJ-123 · Fix retries".
short() { printf '%s\n' "$1" | head -1 | cut -c1-50; }

# Starts Copilot with the task and the Copilot args (folders, deny list), named $session_name;
# with --here, prints them for the chat that is already open.
start_session() { # <task instruction> -- <copilot args>
  task=$1; shift 2
  if [ "$here" -eq 0 ]; then
    exec "$copilot_bin" "$@" \
      --name "$session_name" \
      --model "$model" --reasoning-effort "$effort" \
      --experimental \
      --allow-all \
      --allow-tool 'shell(osascript:*)' \
      --allow-tool 'shell(herdr notification:*)' \
      --allow-tool 'shell(git:*)' \
      --allow-tool 'shell(gh:*)' \
      --agent ticket-captain \
      -i "$allow_all_warning

$(roots_prompt) $task"
  fi
  echo "t2pr session on: the safety guard now covers this chat."
  while [ "$#" -gt 0 ]; do
    case $1 in
      -C) echo "Repo folder: $2"; shift 2 ;;
      --add-dir) # temp folders: Copilot asks for them when needed
        case $2 in "${TMPDIR:-/tmp}"|"$system_tmp_dir") ;; *) echo "Folder: /add-dir $2" ;; esac
        shift 2 ;;
      *) shift ;;
    esac
  done
  echo "Name: /rename $session_name"
  echo "Model for t2pr: $model, effort $effort (/model to change; effort is fixed per chat)."
  echo "Task: $(roots_prompt) $task"
}

session_pid=$$
if [ "$here" -eq 1 ]; then
  session_pid=$(chat_pid)
  [ -n "$session_pid" ] || {
    echo "--here works only inside a Copilot CLI chat (no copilot process above this one)" >&2
    exit 1
  }
fi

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

[ "$here" -eq 1 ] || command -v "$copilot_bin" >/dev/null || {
  echo "copilot not found on PATH" >&2
  exit 1
}

if [ "$idea_mode" = adhoc ]; then
  # Ad-hoc work gets the next free ADHOC-<n> task folder; tracker_ref "none" means no tracker.
  adhoc_text=$1
  [ -n "$adhoc_text" ] || { echo "-a needs a task description" >&2; usage; }
  n=$(ls -d "$root"/tasks/ADHOC-* 2>/dev/null | sed 's#.*/ADHOC-##' | grep -E '^[0-9]+$' | sort -n | tail -1)
  first=ADHOC-$(( ${n:-0} + 1 ))
  tracker_ref=none
elif [ "$route" = verify ]; then
  verify_target=$1
elif parsed=$("$script_dir/ticket-ref.sh" "$1" "$root"); then
  first=${parsed%%	*}
  tracker_ref=${parsed#*	}
else
  idea_text=$1
  [ -n "$idea_mode" ] || {
    echo "an idea needs -s (shape a ticket) or -x (explore, no ticket)" >&2
    usage
  }
  set -- -C "$root" --add-dir "${TMPDIR:-/tmp}" --add-dir "$system_tmp_dir"
  [ "$engine_root" = "$root" ] || set -- "$@" --add-dir "$engine_root"
  [ -n "$repos_root_cfg" ] && [ -d "$repos_root_cfg" ] && set -- "$@" --add-dir "$repos_root_cfg"
  [ -d "$worktrees_root_cfg" ] && set -- "$@" --add-dir "$worktrees_root_cfg"
  if [ "$idea_mode" = explore ]; then
    task_instruction="Explore this idea in the codebase per Exploring an idea. Never create a ticket or run init-task.sh: $idea_text"
  else
    task_instruction="Shape a ticket for this idea, and stop at the next human gate: $idea_text"
  fi
  deny_list=$("$script_dir/deny-args.sh" kickoff)
  while IFS= read -r a; do set -- "$@" "$a"; done <<EOF
$deny_list
EOF
  if [ "$idea_mode" = explore ]; then session_name="Explore: $(short "$idea_text")"
  else session_name="Shape: $(short "$idea_text")"; fi
  mark_session ''
  start_session "$task_instruction" -- "$@"
  exit 0
fi

if [ "$route" != verify ]; then
  ticket=$first
  ticket_label=$ticket
  [ "$tracker_ref" = "$ticket" ] || ticket_label="$ticket (tracker ref $tracker_ref)"
fi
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
[ "$engine_root" = "$root" ] || set -- "$@" --add-dir "$engine_root"
[ -n "$repos_root_cfg" ] && [ -d "$repos_root_cfg" ] && set -- "$@" --add-dir "$repos_root_cfg"
[ -d "$worktrees_root_cfg" ] && set -- "$@" --add-dir "$worktrees_root_cfg"
deny_list=$("$script_dir/deny-args.sh" kickoff)
while IFS= read -r a; do set -- "$@" "$a"; done <<EOF
$deny_list
EOF
if [ "$idea_mode" = adhoc ]; then
  adhoc_title=$(printf '%s\n' "$adhoc_text" | head -1 | cut -c1-70)
  "$script_dir/init-task.sh" "$ticket" "$repository" "$adhoc_title" >/dev/null
  status_file="$root/tasks/$ticket/$repository/status.yaml"
  sed 's/^tracker_ref:.*/tracker_ref: "none"/' "$status_file" > "$status_file.new" && mv "$status_file.new" "$status_file"
  mark_session "$root/tasks/$ticket/$repository"
  session_name="$ticket · $(short "$adhoc_title")"
  task_instruction="Ad-hoc task $ticket in $repository, no tracker ticket (tracker_ref none). Run the ticket lifecycle with no tracker reads or writes; take intake from this request and record it in intake.md. Stop at the next human gate. Request: $adhoc_text"
elif [ "$route" = verify ]; then
  case $verify_target in
    *[!0-9]*) session_name="Verify $(short "$verify_target") · $repository" ;;
    *) session_name="Verify $repository#$verify_target" ;;
  esac
  mark_session ''
  task_instruction="Use the verify-change skill on $verify_target in $repository. Print its card, then stop."
else
  # The ticket title once intake saved it; before that, the repo.
  title=$(sed -n "s/^title: *'\(.*\)'$/\1/p" "$root/tasks/$ticket/$repository/status.yaml" 2>/dev/null | sed "s/''/'/g")
  case $title in ''|'{{TITLE}}') title=$repository ;; esac
  session_name="$ticket · $(short "$title")"
  mark_session "$root/tasks/$ticket/$repository"
  task_instruction="Handle $ticket_label. Start with intake and stop at the next human gate."
fi

start_session "$task_instruction" -- "$@"
