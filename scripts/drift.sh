#!/bin/sh
# t2pr drift [page ...]: report knowledge-page lines whose cited source no longer matches the code.
# Read-only. The data root comes from scripts/roots.sh (T2PR_DATA_ROOT, session marker or mode file).
set -eu
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/roots.sh"
exec python3 -I "$script_dir/drift.py" "$data_root" "$@"
