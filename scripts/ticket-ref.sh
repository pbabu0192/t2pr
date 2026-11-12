#!/bin/sh
set -eu

# Maps a ticket ref to "<task-folder><TAB><tracker-ref>"; exits 2 when it is not a ticket ref.
#   PROJ-123, Jira URL ending in the key        -> PROJ-123        PROJ-123
#   #123, GH-123                                -> GH-123          #123
#   owner/repo#123, github.com/.../issues/123   -> OWNER--REPO-123 owner/repo#123
#   an existing tasks/<FOLDER> (with WORKBENCH)  -> FOLDER          its status.yaml tracker_ref
# Usage: ticket-ref.sh <ref> [WORKBENCH]

[ "$#" -ge 1 ] || { echo 'usage: ticket-ref.sh <ref> [WORKBENCH]' >&2; exit 2; }
ref=$1
root=${2:-}
tab=$(printf '\t')
name='[A-Za-z0-9_][A-Za-z0-9_.-]*'

upper() { printf '%s' "$1" | tr '[:lower:]' '[:upper:]'; }
emit() { printf '%s%s%s\n' "$1" "$tab" "$2"; exit 0; }
# GitHub owners never contain "--", so it separates owner and repo unambiguously.
github() { emit "$(upper "$1--$2")-$3" "$1/$2#$3"; }

slug=$(printf '%s\n' "$ref" |
  sed -nE "s#^https?://(www\.)?github\.com/($name)/($name)/issues/([0-9]+)([/?\#].*)?\$#\2 \3 \4#p")
[ -z "$slug" ] || { set -- $slug; github "$1" "$2" "$3"; }

slug=$(printf '%s\n' "$ref" | sed -nE "s#^($name)/($name)\#([0-9]+)\$#\1 \2 \3#p")
[ -z "$slug" ] || { set -- $slug; github "$1" "$2" "$3"; }

jira_url=''
case $ref in
  \#*) number=${ref#\#} ;;
  *://*|*/browse/*)
    ref=${ref%%\?*}
    ref=${ref%%\#*}
    ref=${ref%/}
    ref=${ref##*/}
    jira_url=1
    number=''
    ;;
  *) number='' ;;
esac
case $number in
  '') ;;
  *[!0-9]*) exit 2 ;;
  *) emit "GH-$number" "#$number" ;;
esac

key=$(upper "$ref")
# A saved task folder wins over shape guessing, so OWNER--REPO-17 resumes as owner/repo#17.
if [ -n "$root" ] && printf '%s\n' "$key" | grep -Eq '^[A-Z0-9_][A-Z0-9_.-]*-[0-9]+$' &&
  [ -d "$root/tasks/$key" ]; then
  saved=$(cat "$root/tasks/$key"/status.yaml "$root/tasks/$key"/*/status.yaml 2>/dev/null |
    sed -n 's/^tracker_ref:[[:space:]]*//p' | head -1 | tr -d "\"'")
  emit "$key" "${saved:-$key}"
fi
# GH-<n> is a folder name for #<n>, unless the registry says the tracker is Jira.
kind=''
[ -z "$root" ] || kind=$(awk '/^tracker:/ { t = 1; next } t && /^[^ #]/ { exit }
  t && $1 == "kind:" { gsub(/["\047]/, "", $2); print $2; exit }' "$root/repositories.local.yaml" 2>/dev/null || true)
# A Jira URL stays Jira even when its project key is GH.
[ -z "$jira_url" ] || kind=jira
case $kind:$key in
  jira:*) ;;
  *:GH-*) n=${key#GH-}; case $n in ''|*[!0-9]*) ;; *) emit "$key" "#$n" ;; esac ;;
esac
printf '%s\n' "$key" | grep -Eq '^[A-Z][A-Z0-9]+-[0-9]+$' && emit "$key" "$key"

exit 2
