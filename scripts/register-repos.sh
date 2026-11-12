#!/bin/sh
set -eu

# Scans repos_root for git clones and prints a repositories.local.yaml body to stdout.
# Usage: register-repos.sh <repos_root> > repositories.local.yaml

repos_root=${1:-}
[ -n "$repos_root" ] || {
  echo "usage: register-repos.sh <repos_root>" >&2
  exit 1
}
[ -d "$repos_root" ] || {
  echo "not a directory: $repos_root" >&2
  exit 1
}
command -v git >/dev/null 2>&1 || {
  echo "git is required but was not found on PATH" >&2
  exit 1
}

repos_root=$(CDPATH= cd -- "$repos_root" && pwd)

found=0
entries=""
for dir in "$repos_root"/*/; do
  [ -d "$dir" ] || continue
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || continue
  # skip a clone of this workbench itself — it's the control plane, not a kickoff target
  [ -f "$dir/.github/skills/ticket-workflow/SKILL.md" ] \
    && [ -f "$dir/scripts/start-ticket.sh" ] && continue
  found=$((found + 1))
  name=$(basename "$dir")
  default_branch=$(git -C "$dir" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')
  [ -n "$default_branch" ] || default_branch=main
  # Branch conventions vary per repo; check its CONTRIBUTING.md and recent branches before filling in.
  entries="$entries
  $name:
    path: $name
    default_branch: $default_branch   # detected from origin/HEAD where available, otherwise 'main' — verify
    branch_pattern: ''   # fill in, e.g. feat/<ticket>-<short-slug>
    instructions: []"
done

echo "repos_root: $repos_root"
echo
cat << 'YAML'
# tracker:                # uncomment and fill in; see repositories.example.yaml
#   kind: jira            # jira | github
#   jira:
#     site: <your-site>.atlassian.net
#     project: PROJ
#   github:
#     repo: <org>/example-service
YAML
echo
if [ "$found" -gt 0 ]; then
  echo "repositories:$entries"
  echo "$found repo(s) registered from $repos_root" >&2
else
  echo "repositories: {}   # no git clones found under $repos_root yet — re-run register-repos.sh once you've cloned some"
  echo "no git clones found directly under $repos_root — registry created with repos_root only" >&2
fi
