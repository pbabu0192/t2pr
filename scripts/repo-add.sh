#!/bin/sh
# t2pr repo add <path|git-url> [--name <n>] [--branch-pattern <p>]
# Adds one repo to repositories.local.yaml in the data repo, so `kickoff <ticket> <name>` works.
# A URL is cloned into repos_root first. Other entries and comments stay as they are.
# In a terminal it asks: same set as an existing repo (show its branch names and rules, reuse them
# after a yes), or not (ask for each value). Without a terminal: the flags, else what git shows.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/roots.sh"
registry=$data_root/repositories.local.yaml

die() { echo "❌ t2pr repo add: $*" >&2; exit 1; }
usage() { echo "usage: t2pr repo add <path|git-url> [--name <n>] [--branch-pattern <p>]" >&2; exit 2; }

src='' name='' pattern=''
while [ "$#" -gt 0 ]; do
  case $1 in
    --name) [ "$#" -ge 2 ] || usage; name=$2; shift 2 ;;
    --branch-pattern) [ "$#" -ge 2 ] || usage; pattern=$2; shift 2 ;;
    -h|--help) usage ;;
    -*) usage ;;
    *) [ -z "$src" ] || usage; src=$1; shift ;;
  esac
done
[ -n "$src" ] || usage
[ -f "$registry" ] || die "no registry at $registry; run: t2pr doctor"
. "$script_dir/doctor-fix.sh"   # registry_value, registry_repos, branch_shape

rr=$(registry_value repos_root | sed "s/^[\"']//; s/[\"']\$//; s#^~#$HOME#")
case $src in
  *://*|git@*:*)
    [ -n "$name" ] || name=$(basename "$src" .git)
    [ -n "$rr" ] || die "repos_root is not set in $registry"
    dir=${rr%/}/$name
    [ ! -e "$dir" ] || die "$dir already exists; pass that path instead of the URL"
    git clone -q "$src" "$dir" || die "git clone failed: $src"
    ;;
  *)
    dir=$(printf '%s' "$src" | sed "s#^~#$HOME#")
    [ -d "$dir" ] || die "not a folder: $src"
    dir=$(CDPATH= cd -- "$dir" && pwd)
    [ -n "$name" ] || name=$(basename "$dir")
    ;;
esac
git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || die "not a git repo: $dir"
printf '%s' "$name" | grep -Eq '^[A-Za-z0-9._-]+$' || die "bad name: $name (use letters, digits, . _ -)"
if registry_repos | cut -f1 | grep -Fxq -- "$name"; then
  die "$name is already in the registry; nothing changed"
fi

branch=$(git -C "$dir" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')
[ -n "$branch" ] || branch=$(git -C "$dir" symbolic-ref --short HEAD 2>/dev/null || echo main)
instr='    instructions: []'

entry_value() { # <repo> <key>: a value of one registry entry
  awk -v n="$1" -v k="$2:" '/^repositories:/ { r = 1; next } r && /^[^ #]/ { exit }
    r && /^  [^ ]/ { c = $1; sub(/:$/, "", c); next }
    r && c == n && $1 == k { sub(/^[[:space:]]*[^:]*:[[:space:]]*/, ""); sub(/[[:space:]]*#.*$/, ""); print; exit }' "$registry"
}
entry_instructions() { # <repo>: the instructions: lines of one entry, as written
  awk -v n="$1" '/^repositories:/ { r = 1; next } r && /^[^ #]/ { exit }
    r && /^  [^ ]/ { c = $1; sub(/:$/, "", c); i = 0; next }
    r && c == n && /^    instructions:/ { i = 1; print; next }
    i && /^    [^ ]/ { i = 0 }
    i && /^      / { print }' "$registry"
}
others_pattern() { # the most common branch_pattern in the registry
  sed -n "s/^    branch_pattern:[[:space:]]*//p" "$registry" | sed 's/[[:space:]]*#.*$//' | grep -v "^''$" |
    sort | uniq -c | sort -rn | awk 'NR == 1 { print $2 }'
}
interactive() { [ -t 0 ] || [ "${T2PR_INTERACTIVE:-0}" = 1 ]; }
ask() { # <question> <default>: prints the answer
  printf '❓ %s [%s]: ' "$1" "$2" >&2; read -r a || a=''; printf '%s\n' "${a:-$2}"
}

if [ -n "$pattern" ]; then
  how='given'
elif interactive; then
  pick=''
  repos=$(registry_repos | cut -f1)
  if [ -n "$repos" ]; then
    echo "📝 Your repos:" >&2
    k=0
    for r in $repos; do k=$((k + 1)); printf '   %d) %-26s %s\n' "$k" "$r" "$(entry_value "$r" branch_pattern)" >&2; done
    a=$(ask "Is $name part of the same set (same branch names and rules) as one of these? Its number, or n" n)
    case $a in
      n|N|no) ;;
      *[!0-9]*) echo "   not a number: asking for each value instead" >&2 ;;
      *) pick=$(printf '%s\n' "$repos" | sed -n "${a}p")
         [ -n "$pick" ] || echo "   no repo $a: asking for each value instead" >&2 ;;
    esac
  fi
  if [ -n "$pick" ]; then
    p=$(entry_value "$pick" branch_pattern)
    i=$(entry_instructions "$pick")
    echo "📝 Settings of $pick:" >&2
    echo "   branch names:   $p" >&2
    rl=$(printf '%s\n' "$i" | sed -n 's/^      - *//p' | sed 's/^"//; s/"$//' | paste -sd ';' - | sed 's/;/; /g')
    echo "   rules:          ${rl:-none}" >&2
    echo "   default branch: $branch (read from $name, not copied)" >&2
    case $(ask "Use these for $name? y/n" y) in
      y|Y|yes) pattern=$p; [ -z "$i" ] || instr=$i; how="same as $pick" ;;
      *) pick='' ;;
    esac
  fi
  if [ -z "$pick" ]; then
    d=$(branch_shape "$dir"); [ -n "$d" ] || d=$(others_pattern); [ -n "$d" ] || d='feat/<ticket>-<short-slug>'
    echo "📝 Settings for $name (Enter keeps the value in brackets):" >&2
    branch=$(ask "Default branch" "$branch")
    pattern=$(ask "Branch names, e.g. feat/<ticket>-<short-slug>" "$d")
    rules=$(ask "Rules the agent must follow here (standards, test or lint commands), separated by ;" none)
    case $rules in
      none|'') ;;
      *) instr="    instructions:
$(printf '%s\n' "$rules" | tr ';' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; /^$/d; s/\\/\\\\/g; s/"/\\"/g; s/.*/      - "&"/')" ;;
    esac
    how='your answer'
  fi
else
  pattern=$(branch_shape "$dir"); how='from its recent branches'
  [ -n "$pattern" ] || { pattern=$(others_pattern); how='same as your other repos'; }
  [ -n "$pattern" ] || { pattern='feat/<ticket>-<short-slug>'; how='default'; }
fi

case $dir in "${rr%/}"/*) [ -n "$rr" ] && path=${dir#"${rr%/}"/} || path=$dir ;; *) path=$dir ;; esac

entry="  $name:
    path: $path
    default_branch: $branch
    branch_pattern: $pattern
$instr"

# Insert at the end of the repositories: block (before the next top-level key), or append one.
tmp=$registry.tmp.$$
printf '%s\n' "$entry" > "$tmp.entry"
awk -v ef="$tmp.entry" '
  function put() { while ((getline l < ef) > 0) print l; done = 1 }
  /^repositories:[[:space:]]*[{][}]/ { print "repositories:"; put(); r = 0; next }
  /^repositories:/ { r = 1; print; next }
  r && /^[[:space:]]*$/ { gap = gap $0 "\n"; next }   # blank lines: held, so the entry goes above them
  r && /^[^ #]/ && !done { put(); r = 0 }
  { printf "%s", gap; gap = ""; print }
  END { if (r && !done) put(); else if (!done) { print "repositories:"; put() }; printf "%s", gap }' "$registry" > "$tmp"
rm -f "$tmp.entry"
mv "$tmp" "$registry"

registry_repos | cut -f1 | grep -Fxq -- "$name" || die "the entry did not land in $registry"
echo "✅ $name added"
echo "   path:           $path"
echo "   default branch: $branch"
echo "   branch names:   $pattern ($how)"
[ -f "$dir/AGENTS.md" ] || echo "   ⚠️  no AGENTS.md in the repo: the agent learns it during Recon; notes can go in repos/$name/"
echo "👉 start a ticket there: kickoff <ticket> $name"
