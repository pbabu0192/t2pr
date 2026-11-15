# Sourced by t2pr scripts. Needs $script_dir (this scripts/ folder). Sets:
#   engine_root  t2pr code: scripts/, templates/, .github/ (skills, agent)
#   data_root    records and knowledge: tasks/, prs/, proposals/, knowledge/, INDEX.md,
#                repositories.local.yaml
# Standalone (old mode): data_root = engine_root, as before the split.
# New mode: the first match wins:
#   1. T2PR_DATA_ROOT in the environment (set by `t2pr kickoff|prsum` for the session)
#   2. a session marker on a parent process id with this engine (a running session keeps
#      its roots even if the mode changes later)
#   3. the mode file says mode=new with this engine (a script run by hand in the engine)

engine_root=$(dirname "$script_dir")
data_root=''

roots_marker_get() { # <file> <key>
  sed -n "s/^$2=//p" "$1" 2>/dev/null | head -n 1
}

if [ -n "${T2PR_DATA_ROOT:-}" ]; then
  data_root=$T2PR_DATA_ROOT
else
  roots_state=${T2PR_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/t2pr}
  roots_pid=$$
  roots_i=0
  while [ "$roots_i" -lt 12 ] && [ -z "$data_root" ]; do
    roots_pid=$(ps -o ppid= -p "$roots_pid" 2>/dev/null | tr -d ' ') || break
    case $roots_pid in ''|0|1) break ;; esac
    roots_m=$roots_state/sessions/$roots_pid
    if [ -f "$roots_m" ] && [ "$(roots_marker_get "$roots_m" T2PR_ENGINE_ROOT)" = "$engine_root" ]; then
      data_root=$(roots_marker_get "$roots_m" T2PR_DATA_ROOT)
    fi
    roots_i=$((roots_i + 1))
  done
  if [ -z "$data_root" ]; then
    roots_mode=${T2PR_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/t2pr}/mode
    if [ "$(roots_marker_get "$roots_mode" mode)" = new ] &&
      [ "$(roots_marker_get "$roots_mode" engine)" = "$engine_root" ]; then
      data_root=$(roots_marker_get "$roots_mode" data)
    fi
  fi
fi
data_root=${data_root:-$engine_root}
[ -d "$data_root" ] || { echo "t2pr data root does not exist: $data_root" >&2; exit 1; }
data_root=$(CDPATH= cd -- "$data_root" && pwd)
T2PR_ENGINE_ROOT=$engine_root T2PR_DATA_ROOT=$data_root
export T2PR_ENGINE_ROOT T2PR_DATA_ROOT

# The path line for a Copilot prompt. Standalone keeps the old text exactly.
roots_prompt() {
  if [ "$data_root" = "$engine_root" ]; then
    echo "Workbench checkout: $engine_root."
  else
    echo "Workbench checkout: $data_root. t2pr engine: $engine_root. Paths under scripts/, templates/ and .github/ are in the engine; all other workbench paths are in the workbench checkout. Read the engine AGENTS.md first, then the workbench AGENTS.md; if they disagree, follow the engine."
  fi
}
