#!/usr/bin/env bash
# usage: preview.sh <out-dir> <main|PR-number>
# Builds rules from RULES_REPO at that ref, then renders <out-dir>/report.html.
# Exits 1 when a scenario's expected alerts do not match.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/common.sh"
out=${1:?out dir}
ref=${2:?main or PR number}
[[ -d $RULES_REPO/.git ]] || { echo "RULES_REPO '$RULES_REPO' is not a git repo; set it or alert_preview.rules_repo" >&2; exit 1; }
[[ -s $out/otlp-logs.json ]] || { echo "no captured logs in $out; run capture.sh on first" >&2; exit 1; }
python3 "$here/build_rules.py" "$RULES_REPO" "$ref" "$out"
python3 "$here/report.py" "$out"
