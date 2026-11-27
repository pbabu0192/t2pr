#!/bin/sh
# Tests scripts/check-frontmatter.py: values YAML misreads fail, quoted and block values pass.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-frontmatter-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp"

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }

# expect <pass|fail> <name> <frontmatter lines...>
expect() {
  want=$1 name=$2; shift 2
  f="$tmp/$name.md"
  { echo '---'; for l in "$@"; do echo "$l"; done; echo '---'; echo; echo '# Body: has a colon'; } > "$f"
  if out=$("$root/scripts/check-frontmatter.py" "$f" 2>&1); then got=pass; else got=fail; fi
  if [ "$got" = "$want" ]; then ok "$name $want"; else bad "$name: want $want, got $got: $out"; fi
}

expect fail unquoted-colon  'name: s' 'description: Ticket workflow: run a ticket. Use when x.'
expect fail unquoted-hash   'name: s' 'description: Run it #now. Use when x.'
expect fail indicator-start 'name: s' 'description: *bold start'
expect fail open-quote      'name: s' 'description: "Ticket workflow: run'
expect fail inner-quote     'name: s' 'description: "say "hi" now"'
expect fail no-description  'name: s'
expect fail duplicate-key   'name: s' 'description: a' 'description: b'
expect fail not-a-mapping   'name: s' 'description: a' 'just text'
expect pass double-quoted   'name: s' 'description: "Ticket workflow: run a ticket. Use when x."'
expect pass single-quoted   'name: s' "description: 'Ticket workflow: it''s fine. Use when x.'"
expect pass block-scalar    'name: s' 'description: >-' '  Ticket workflow: run a ticket.' '  Use when x.'
expect pass plain-no-colon  'name: s' 'description: Start work in a worktree. Use when x.' 'user-invocable: true'
expect pass inner-dquote    'name: s' 'description: Use for /x <text> or "apply FB-1".'

if "$root/scripts/check-frontmatter.py" "$root"/.github/skills/*/SKILL.md "$root"/.github/agents/*.md; then
  ok "shipped skills and agents"
else
  bad "shipped skills and agents"
fi

[ "$fails" -eq 0 ] || { echo "$fails frontmatter test(s) failed" >&2; exit 1; }
