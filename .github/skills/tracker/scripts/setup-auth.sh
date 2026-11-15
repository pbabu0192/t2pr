#!/usr/bin/env bash
set -euo pipefail

# Jira (acli) login. GitHub needs no script: run `gh auth login`.
script_dir=$(cd "$(dirname "$0")/../../../../scripts" && pwd)
. "$script_dir/roots.sh"
root=$data_root
registry_site=$(awk '
  /^tracker:/ { t = 1; next }
  t && /^[^ #]/ { exit }
  t && /^  [^ ]/ { sec = $1 }
  t && sec == "jira:" && $1 == "site:" { gsub(/["\047]/, "", $2); print $2; exit }
' "$root/repositories.local.yaml" 2>/dev/null || true)
site="${ACLI_SITE:-$registry_site}"
email="${ACLI_EMAIL:-}"
token="${ACLI_TOKEN:-}"

if ! command -v acli >/dev/null 2>&1; then
  printf 'acli is required but was not found on PATH\n' >&2
  exit 1
fi

if [[ -z "$site" || "$site" == *'<'* ]]; then
  printf 'set ACLI_SITE or tracker.jira.site in repositories.local.yaml\n' >&2
  exit 1
fi

if [[ -z "$email" ]]; then
  printf 'ACLI_EMAIL is required\n' >&2
  exit 1
fi

if [[ -z "$token" ]]; then
  printf 'ACLI_TOKEN is required\n' >&2
  exit 1
fi

printf '%s' "$token" | acli jira auth login --site "$site" --email "$email" --token
printf '%s' "$token" | acli confluence auth login --site "$site" --email "$email" --token

acli jira auth status
acli confluence auth status
