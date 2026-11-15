#!/usr/bin/env bash
set -euo pipefail

# Usage: check-access.sh [jira|github]; defaults to tracker.kind in repositories.local.yaml.
script_dir=$(cd "$(dirname "$0")/../../../../scripts" && pwd)
. "$script_dir/roots.sh"
root=$data_root
kind="${1:-$(awk '
  /^tracker:/ { t = 1; next }
  t && /^[^ #]/ { exit }
  t && $1 == "kind:" { gsub(/["\047]/, "", $2); print $2; exit }
' "$root/repositories.local.yaml" 2>/dev/null || true)}"

case "$kind" in
  jira)
    if ! command -v acli >/dev/null 2>&1; then
      printf 'acli is required but was not found on PATH\n' >&2
      exit 1
    fi
    printf '%s\n' 'Jira'
    acli jira auth status
    printf '\n%s\n' 'Confluence'
    acli confluence auth status
    ;;
  github)
    if ! command -v gh >/dev/null 2>&1; then
      printf 'gh is required but was not found on PATH\n' >&2
      exit 1
    fi
    printf '%s\n' 'GitHub'
    gh auth status
    ;;
  *)
    printf 'tracker kind unknown: pass jira or github, or set tracker.kind in repositories.local.yaml\n' >&2
    exit 2
    ;;
esac
