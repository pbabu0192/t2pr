#!/bin/sh
set -eu

# Checks that a Discover run did its work before the options card reaches the user.
# It checks that each search was done and recorded, not that the judgement is right.
#
# usage: discover-check.sh <discover-dir> [--card]
#   <discover-dir>  holds brief.md, facts.md and place-1.md .. place-7.md
#   --card          also check card.md (the merged options card)
# Prints every problem, then PASS or FAIL. Exit 0 on PASS, 1 on FAIL, 2 on bad usage.

usage() {
  echo 'usage: discover-check.sh <discover-dir> [--card]' >&2
  exit 2
}

[ "$#" -ge 1 ] && [ "$#" -le 2 ] || usage
dir=$1
check_card=0
if [ "$#" -eq 2 ]; then
  [ "$2" = --card ] || usage
  check_card=1
fi
[ -d "$dir" ] || { echo "not a directory: $dir" >&2; exit 2; }
tmpf=$(mktemp)
mechs=$(mktemp)
trap 'rm -f "$tmpf" "$mechs"' EXIT HUP INT TERM

problems=0
fail() {
  printf 'FAIL: %s\n' "$1"
  problems=$((problems + 1))
}

# Prints the file with HTML comments removed, so template guidance never counts as content.
strip() {
  awk '
    {
      line = $0
      out = ""
      while (line != "") {
        if (in_c) {
          e = index(line, "-->")
          if (!e) { line = ""; break }
          line = substr(line, e + 3); in_c = 0
        } else {
          s = index(line, "<!--")
          if (!s) { out = out line; line = ""; break }
          out = out substr(line, 1, s - 1); line = substr(line, s + 4); in_c = 1
        }
      }
      print out
    }
  ' "$1"
}

# Prints the non-blank lines under "## <title>" (up to the next "## ").
section() {
  strip "$1" | awk -v t="## $2" '
    $0 == t { on = 1; next }
    /^## / { on = 0 }
    on && $0 ~ /[^[:space:]]/ { print }
  '
}

# Prints the value of "- <key>:" or "<key>:" inside a block of text on stdin.
field() {
  awk -v k="$1" '
    {
      line = $0
      sub(/^[[:space:]]*-[[:space:]]*/, "", line)
      if (index(line, k ":") == 1) {
        v = substr(line, length(k) + 2)
        sub(/^[[:space:]]+/, "", v); sub(/[[:space:]]+$/, "", v)
        print v; exit
      }
    }
  '
}

is_placeholder() {
  case $1 in
    ''|'<'*'>'|*' | '*) return 0 ;;
    *) return 1 ;;
  esac
}

# --- brief.md and facts.md
brief=$dir/brief.md
mode=''
if [ ! -f "$brief" ]; then
  fail "brief.md: missing"
else
  mode=$(strip "$brief" | field Mode)
  case $mode in
    full|light) ;;
    *) fail "brief.md: 'Mode:' must be full or light, got '${mode}'"; mode='' ;;
  esac
  [ -n "$(section "$brief" Problem)" ] || fail "brief.md: '## Problem' is empty"
  [ -n "$(section "$brief" 'Acceptance criteria')" ] || fail "brief.md: '## Acceptance criteria' is empty"
fi
[ -f "$dir/facts.md" ] || fail "facts.md: missing (run discover-facts.sh)"

# --- place-1.md .. place-7.md
options_total=0
places_ok=0
n=1
while [ "$n" -le 7 ]; do
  f=$dir/place-$n.md
  name=place-$n.md
  n_before=$problems
  if [ ! -f "$f" ]; then
    fail "$name: missing"
    n=$((n + 1))
    continue
  fi
  status=$(strip "$f" | field Status)
  helper=$(strip "$f" | field Helper)
  [ -n "$(section "$f" Searched | grep -E '^[[:space:]]*-[[:space:]]*[^[:space:]]')" ] ||
    fail "$name: '## Searched' lists no source or query"
  if [ "$mode" = full ] && [ "$n" -eq 7 ] && [ "$helper" != D ]; then
    fail "$name: full mode needs the blind second-model helper D for place 7, got '${helper}'"
  fi
  case $status in
    options)
      blocks=$(section "$f" Options | awk '/^### /{ c++ } END { print c + 0 }')
      if [ "$blocks" -eq 0 ]; then
        fail "$name: Status is options but '## Options' has no '### ' option"
      fi
      options_total=$((options_total + blocks))
      # One line per option: name|mechanism|source|confidence
      section "$f" Options | awk '
        function flush() { if (name != "") print name "|" m "|" s "|" c }
        /^### / { flush(); name = substr($0, 5); m = s = c = ""; next }
        {
          line = $0; sub(/^[[:space:]]*-[[:space:]]*/, "", line)
          if (index(line, "Mechanism:") == 1) { m = substr(line, 11) }
          else if (index(line, "Source:") == 1) { s = substr(line, 8) }
          else if (index(line, "Confidence:") == 1) { c = substr(line, 12) }
        }
        END { flush() }
      ' | while IFS='|' read -r oname mech src conf; do
        mech=$(printf '%s' "$mech" | sed 's/^ *//; s/ *$//')
        src=$(printf '%s' "$src" | sed 's/^ *//; s/ *$//')
        conf=$(printf '%s' "$conf" | sed 's/^ *//; s/ *$//')
        ! is_placeholder "$mech" || printf 'FAIL: %s: option "%s" has no Mechanism\n' "$name" "$oname"
        ! is_placeholder "$src" || printf 'FAIL: %s: option "%s" has no Source\n' "$name" "$oname"
        case $conf in
          verified|inferred) ;;
          *) printf 'FAIL: %s: option "%s" Confidence must be verified or inferred\n' "$name" "$oname" ;;
        esac
      done > "$tmpf"
      while IFS= read -r line; do
        printf '%s\n' "$line"
        problems=$((problems + 1))
      done < "$tmpf"
      rm -f "$tmpf"
      ;;
    nothing-found) ;;
    could-not-check)
      [ -n "$(section "$f" Reason)" ] || fail "$name: Status is could-not-check but '## Reason' is empty"
      ;;
    *) fail "$name: 'Status:' must be options, nothing-found or could-not-check, got '${status}'" ;;
  esac
  [ "$problems" -eq "$n_before" ] && places_ok=$((places_ok + 1))
  n=$((n + 1))
done

# --- card.md
card_note=''
if [ "$check_card" -eq 1 ]; then
  card=$dir/card.md
  if [ ! -f "$card" ]; then
    fail "card.md: missing"
  else
    : > "$mechs"
    for slot in 'Option 1: Quick' 'Option 2: Native' 'Option 2b: Native after upgrade' 'Option 3: Long-term'; do
      body=$(section "$card" "$slot")
      if [ -z "$body" ]; then
        [ "$slot" = 'Option 2b: Native after upgrade' ] && continue
        fail "card.md: '## $slot' is missing or empty"
        continue
      fi
      mech=$(printf '%s\n' "$body" | field Mechanism)
      src=$(printf '%s\n' "$body" | field Source)
      conf=$(printf '%s\n' "$body" | field Confidence)
      meets=$(printf '%s\n' "$body" | field Meets)
      if is_placeholder "$mech"; then
        fail "card.md: '$slot' has no Mechanism"
      elif [ "$(printf '%s' "$mech" | tr '[:upper:]' '[:lower:]')" = none ]; then
        case $src in
          searched*) ;;
          *) fail "card.md: '$slot' says Mechanism: none, so Source must say 'searched <where>: nothing found'" ;;
        esac
        continue
      else
        printf '%s\t%s\n' "$(printf '%s' "$mech" | tr '[:upper:]' '[:lower:]' | sed 's/^ *//; s/ *$//')" "$slot" >> "$mechs"
      fi
      ! is_placeholder "$src" || fail "card.md: '$slot' has no Source"
      ! is_placeholder "$meets" || fail "card.md: '$slot' has no Meets (fit against each acceptance criterion)"
      case $conf in
        verified|inferred) ;;
        *) fail "card.md: '$slot' Confidence must be verified or inferred" ;;
      esac
    done
    dups=$(cut -f1 "$mechs" | sort | uniq -d)
    if [ -n "$dups" ]; then
      printf '%s\n' "$dups" | while IFS= read -r d; do
        printf 'FAIL: card.md: slots share the mechanism "%s"; each slot needs a different mechanism\n' "$d"
      done > "$tmpf"
      while IFS= read -r line; do
        printf '%s\n' "$line"
        problems=$((problems + 1))
      done < "$tmpf"
      rm -f "$tmpf"
    fi
    rm -f "$mechs"
    [ -n "$(section "$card" Others)" ] || fail "card.md: '## Others' is empty (write 'none' if there are no others)"
    [ -n "$(section "$card" Recommendation)" ] || fail "card.md: '## Recommendation' is empty"
    card_note=', card ok'
  fi
fi

if [ "$problems" -gt 0 ]; then
  echo "FAIL: $problems problem(s); $places_ok/7 places complete"
  exit 1
fi
echo "PASS: 7/7 places, $options_total option(s), mode ${mode}${card_note}"
