# Sourced by install.sh (t2pr doctor). Fixes what doctor finds by asking simple questions, so a
# newcomer never edits repositories.local.yaml by hand. Needs: $registry, $root, ok, warn, step,
# step_end, add_next, interactive, tilde.

registry_value() { # <key>: a top-level value
  sed -n "s/^$1:[[:space:]]*//p" "$registry" 2>/dev/null | sed 's/[[:space:]]*#.*$//' | head -n 1
}

tracker_kind() {
  awk '/^tracker:/ { t = 1; next } t && /^[^ #]/ { exit }
       t && $1 == "kind:" { gsub(/["\047]/, "", $2); print $2; exit }' "$registry" 2>/dev/null
}

# Each registered repo as "name<TAB>absolute path".
registry_repos() {
  rr=$(registry_value repos_root | sed "s#^~#$HOME#")
  awk '/^repositories:/ { r = 1; next } r && /^[^ #]/ { exit }
       r && /^  [^ ]/ { n = $1; sub(/:$/, "", n); next }
       r && $1 == "path:" { sub(/^[[:space:]]*path:[[:space:]]*/, ""); sub(/[[:space:]]*#.*$/, ""); print n "\t" $0 }' "$registry" |
    while IFS='	' read -r name path; do
      case $path in /*) ;; ~*) path=$HOME${path#\~} ;; *) path=${rr%/}/$path ;; esac
      printf '%s\t%s\n' "$name" "$path"
    done
}

# Recent branch names of a repo, newest first.
recent_branches() {
  git -C "$1" for-each-ref --sort=-committerdate --count=60 --format='%(refname:short)' refs/heads refs/remotes/origin 2>/dev/null |
    sed 's#^origin/##' | grep -v -E '^(HEAD|main|master|develop)$' || true
}

# The most common ticket-branch shape: feat/whu-226-error-handling → feat/<ticket>-<short-slug>.
branch_shape() {
  recent_branches "$1" | tr 'A-Z' 'a-z' | awk '
    match($0, /[a-z][a-z0-9]*-[0-9]+/) {
      pre = substr($0, 1, RSTART - 1); post = substr($0, RSTART + RLENGTH)
      if (post == "") p = pre "<ticket>"
      else if (post ~ /^[-\/_]/) p = pre "<ticket>" substr(post, 1, 1) "<short-slug>"
      else next
      n[p]++; if (n[p] > best) { best = n[p]; bp = p }
    }
    END { if (bp != "") print bp }'
}

# The most common ticket key prefix across the repos: whu-226 → WHU.
guess_project() {
  registry_repos | while IFS='	' read -r _ path; do recent_branches "$path"; done | tr 'A-Z' 'a-z' |
    grep -o -E '[a-z][a-z0-9]*-[0-9]+' | sed 's/-[0-9]*$//' | grep -v -E '^(v|release|hotfix|feat|fix)$' |
    sort | uniq -c | sort -rn | awk 'NR == 1 { print toupper($2) }'
}

# Replaces the tracker: block (or adds one) with the given lines.
write_tracker() { # <block text>
  awk '/^tracker:/ { skip = 1; next }
       skip && /^[^ #]/ { skip = 0 }
       skip { next }
       { print }' "$registry" > "$registry.tmp.$$" &&
    printf '%s\n' "$1" >> "$registry.tmp.$$" && mv "$registry.tmp.$$" "$registry"
}

fix_tracker() {
  [ -z "$(tracker_kind)" ] || return 0
  if ! interactive; then
    add_next "run t2pr doctor in a terminal: it asks where your tickets live"
    return 0
  fi
  echo
  echo "📝 Where do your tickets live?"
  echo "   1) Jira   2) GitHub Issues"
  printf '❓ Choose [1]: '; read -r c || c=''
  case ${c:-1} in
    2)
      first=$(registry_repos | head -n 1 | cut -f2)
      def=$(git -C "$first" remote get-url origin 2>/dev/null | sed -nE 's#^(git@github\.com:|https://github\.com/)([^/]+/[^/]+)$#\2#p' | sed 's#\.git$##')
      printf '❓ GitHub repo for bare #123 tickets (owner/repo) [%s]: ' "$def"; read -r gr || gr=''
      gr=${gr:-$def}
      write_tracker "tracker:
  kind: github
  github:
    repo: $gr"
      ok "tracker: GitHub Issues${gr:+ ($gr)}"; just_set=1
      ;;
    *)
      site=$(acli jira auth status 2>/dev/null | grep -o -E '[A-Za-z0-9-]+\.atlassian\.net' | head -n 1 || true)
      printf '❓ Jira site%s: ' "${site:+ [$site]}"; read -r s || s=''
      site=${s:-$site}
      proj=$(guess_project)
      printf '❓ Jira project key%s: ' "${proj:+ [$proj]}"; read -r p || p=''
      proj=$(printf '%s' "${p:-$proj}" | tr 'a-z' 'A-Z')
      write_tracker "tracker:
  kind: jira
  jira:
    site: $site
    project: $proj"
      ok "tracker: Jira${proj:+, project $proj}${site:+ ($site)}"; just_set=1
      ;;
  esac
}

fix_login() {
  [ "${T2PR_SKIP_TRACKER_CHECK:-0}" = 1 ] && return 0
  kind=$(tracker_kind)
  [ -n "$kind" ] || return 0
  step "checking your $kind login"
  if "$root/.github/skills/tracker/scripts/check-access.sh" >/dev/null 2>&1; then
    case $kind in jira) ok "Jira login works" ;; *) ok "GitHub login works" ;; esac
    return 0
  fi
  step_end
  if ! interactive; then
    add_next "run t2pr doctor in a terminal: it logs you in to $kind"
    return 0
  fi
  case $kind in
    github)
      ask "Not logged in to GitHub. Log in now? [Y/n]" y && gh auth login && { ok "GitHub login works"; return 0; } ;;
    jira)
      if ask "Not logged in to Jira. Log in now? [Y/n]" y; then
        def=$(git config --global user.email 2>/dev/null || true)
        printf '❓ Your Jira email%s: ' "${def:+ [$def]}"; read -r em || em=''
        em=${em:-$def}
        echo "   An API token: create one at https://id.atlassian.com/manage-profile/security/api-tokens"
        printf '❓ Paste the token (hidden): '
        stty -echo 2>/dev/null || true; read -r tk || tk=''; stty echo 2>/dev/null || true; echo
        if ACLI_SITE=$(awk '/^tracker:/{t=1;next} t&&/^[^ #]/{exit} t&&$1=="site:"{print $2;exit}' "$registry") \
          ACLI_EMAIL=$em ACLI_TOKEN=$tk "$root/.github/skills/tracker/scripts/setup-auth.sh" >/dev/null 2>&1; then
          ok "Jira login works"; return 0
        fi
        warn "Jira login failed; check the email and the token"
      fi ;;
  esac
  add_next "log in to $kind: run t2pr doctor again"
}

fix_branches() {
  grep -q "^    branch_pattern: ''" "$registry" || return 0
  shapes=''
  for line in $(registry_repos | tr '\t' '|' | tr ' ' '\001'); do
    name=${line%%|*}; path=$(printf '%s' "${line#*|}" | tr '\001' ' ')
    awk -v n="$name" '/^  [^ ]/ { c = $1; sub(/:$/, "", c) } c == n && $0 == "    branch_pattern: '"''"'" { f = 1 } END { exit !f }' "$registry" || continue
    s=$(branch_shape "$path")
    shapes="$shapes$name	${s:-feat/<ticket>-<short-slug>}	${s:+found}
"
  done
  [ -n "$shapes" ] || return 0
  if ! interactive; then
    add_next "run t2pr doctor in a terminal: it sets your branch names"
    return 0
  fi
  echo
  echo "📝 Branch names, from each repo's recent branches:"
  printf '%s' "$shapes" | awk -F'\t' 'NF { printf "   %-28s %s%s\n", $1, $2, ($3 == "" ? "   (default: no ticket branches yet)" : "") }'
  if ask "Use these? [Y/n]" y; then
    printf '%s' "$shapes" > "$registry.shapes.$$"
    awk -v sf="$registry.shapes.$$" '
      BEGIN { while ((getline l < sf) > 0) { split(l, a, "\t"); s[a[1]] = a[2] } }
      /^  [^ ]/ { c = $1; sub(/:$/, "", c) }
      $0 == "    branch_pattern: '"''"'" && (c in s) { print "    branch_pattern: " s[c]; next }
      { print }' "$registry" > "$registry.tmp.$$" && mv "$registry.tmp.$$" "$registry"
    rm -f "$registry.shapes.$$"
    ok "branch names set"; just_set=1
  else
    add_next "branch names: run t2pr doctor again when you want to set them"
  fi
}
