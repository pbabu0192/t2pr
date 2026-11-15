#!/bin/sh
set -eu

usage() {
  echo 'usage: init-task.sh <TICKET> <REPOSITORY> <TITLE> [SOURCE-HANDOFF-PATH]' >&2
  echo '  TICKET: PROJ-123, Jira URL, #123, owner/repo#123 or a GitHub issue URL' >&2
  exit 2
}

[ "$#" -eq 3 ] || [ "$#" -eq 4 ] || usage

repository=$2
title=$3
handoff_source=${4:-}

case "$repository" in
  ''|.*|*/*) echo "invalid repository: $repository" >&2; exit 2 ;;
esac

case "$title" in
  *'
'*) echo "title must be one line" >&2; exit 2 ;;
esac

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/roots.sh"
root=$data_root
parsed=$("$script_dir/ticket-ref.sh" "$1" "$root") || {
  echo "invalid ticket: $1" >&2
  exit 2
}
ticket=${parsed%%	*}
tracker_ref=${parsed#*	}
ticket_dir="$root/tasks/$ticket"
# Ticket-level files are shared by every repo folder under the ticket.
target="$ticket_dir/$repository"
registry="$root/repositories.local.yaml"

if [ -e "$target" ]; then
  echo "task already exists: $target" >&2
  exit 1
fi
if [ -f "$ticket_dir/status.yaml" ] && grep -q "^repository: \"$repository\"" "$ticket_dir/status.yaml"; then
  echo "task already exists (flat layout): $ticket_dir" >&2
  exit 1
fi

if [ "$repository" != "unknown" ] && [ -f "$registry" ]; then
  awk -v repo="$repository" '$0 == "  " repo ":" { found=1 } END { exit !found }' "$registry" || {
    echo "repository not registered: $repository" >&2
    exit 2
  }
fi

if [ -n "$handoff_source" ] && [ ! -f "$root/$handoff_source" ]; then
  echo "source handoff not found: $root/$handoff_source" >&2
  exit 2
fi

tmp="$root/tasks/.$ticket.$repository.tmp.$$"
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/repo"
date_value=$(date '+%Y-%m-%d')
escaped_ticket=$(printf '%s' "$ticket" | sed 's/[\/&\\]/\\&/g')
escaped_repository=$(printf '%s' "$repository" | sed 's/[\/&\\]/\\&/g')
escaped_date=$(printf '%s' "$date_value" | sed 's/[\/&\\]/\\&/g')
yaml_title=$(printf '%s' "$title" | sed "s/'/''/g")
escaped_yaml_title=$(printf '%s' "$yaml_title" | sed 's/[\/&\\]/\\&/g')
escaped_markdown_title=$(printf '%s' "$title" | sed 's/[\/&\\]/\\&/g')
escaped_handoff_source=$(printf '%s' "$handoff_source" | sed 's/[\/&\\]/\\&/g')
escaped_tracker_ref=$(printf '%s' "$tracker_ref" | sed 's/[\/&\\]/\\&/g')

for template in status.yaml intake.md evidence.md decisions.md plan.md handoff.md cross-repo-handoff.md learning.md; do
  case $template in
    intake.md|decisions.md|learning.md)
      [ -e "$ticket_dir/$template" ] && continue
      out="$tmp/$template" ;;
    *) out="$tmp/repo/$template" ;;
  esac
  escaped_title=$escaped_markdown_title
  [ "$template" = "status.yaml" ] && escaped_title=$escaped_yaml_title
  sed \
    -e "s/{{TICKET}}/$escaped_ticket/g" \
    -e "s/{{REPOSITORY}}/$escaped_repository/g" \
    -e "s/{{DATE}}/$escaped_date/g" \
    -e "s/{{TITLE}}/$escaped_title/g" \
    -e "s/{{HANDOFF_SOURCE}}/$escaped_handoff_source/g" \
    -e "s/{{TRACKER_REF}}/$escaped_tracker_ref/g" \
    "$engine_root/templates/$template" > "$out"
done
if ! grep -q '^tracker_ref:' "$tmp/repo/status.yaml"; then
  awk -v ref="$tracker_ref" '{ print } /^ticket:/ { print "tracker_ref: \"" ref "\"" }' \
    "$tmp/repo/status.yaml" > "$tmp/repo/status.yaml.new"
  mv "$tmp/repo/status.yaml.new" "$tmp/repo/status.yaml"
fi

mkdir -p "$ticket_dir"
for shared in "$tmp"/*.md; do
  [ -f "$shared" ] && mv "$shared" "$ticket_dir/"
done
mv "$tmp/repo" "$target"
rm -rf "$tmp"
trap - EXIT HUP INT TERM
echo "created: $target"
