#!/bin/sh
set -eu

# Writes the t2pr session marker that scripts/guard.py looks for on its parent process ids.
# Hooks may not inherit the session's environment, and macOS hides other processes'
# environments, so the marker is how the guard knows a Copilot process is a t2pr session.
#
# usage: session-marker.sh <pid> <scope> [task-dir]
#   pid       the Copilot process id (a launcher that execs copilot passes its own $$)
#   scope     kickoff | prsum
#   task-dir  tasks/<TICKET>/<REPO> for ticket sessions; empty otherwise
# Also removes markers of processes that no longer run. T2PR_STATE_DIR overrides the folder.

[ "$#" -ge 2 ] && [ "$#" -le 3 ] || { echo 'usage: session-marker.sh <pid> <scope> [task-dir]' >&2; exit 2; }
pid=$1
scope=$2
task_dir=${3:-}
case $pid in ''|*[!0-9]*) echo "not a pid: $pid" >&2; exit 2 ;; esac
case $scope in kickoff|prsum) ;; *) echo "scope must be kickoff or prsum: $scope" >&2; exit 2 ;; esac

state=${T2PR_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/t2pr}
dir=$state/sessions
mkdir -p "$dir"

for f in "$dir"/*; do
  [ -f "$f" ] || continue
  old=${f##*/}
  case $old in ''|*[!0-9]*) continue ;; esac
  kill -0 "$old" 2>/dev/null || rm -f "$f"
done

# T2PR_ENGINE_ROOT and T2PR_DATA_ROOT come from the launcher (scripts/roots.sh exports them);
# scripts run inside the session read them from here when the environment does not have them.
printf 'T2PR_SESSION=1\nT2PR_SCOPE=%s\nT2PR_TASK_DIR=%s\nT2PR_ENGINE_ROOT=%s\nT2PR_DATA_ROOT=%s\n' \
  "$scope" "$task_dir" "${T2PR_ENGINE_ROOT:-}" "${T2PR_DATA_ROOT:-}" > "$dir/$pid"
