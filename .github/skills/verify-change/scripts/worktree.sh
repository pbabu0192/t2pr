#!/usr/bin/env bash
# Everything the dispatcher needs from git and the filesystem, in as few calls as possible.
#   worktree.sh prep <repo-root> [PR number|PR URL|ref]   resolve target and base, triage facts, related-repo status, leftovers
#   worktree.sh create <repo-root> <target|WORKTREE> <base-sha>   worktrees + related repos; prints HEAD_WT, BASE_WT, REPORT, RUN_DIR, RELATED
#   worktree.sh finish <run-dir>...                     release runs, then list everything cleanup should offer
#   worktree.sh release <run-dir>                       mark a run finished
#   worktree.sh remove <path>...                        delete run dirs or report entries (refuses runs still in use)
#   worktree.sh list [repo-root]                        finished runs, plus runs stuck in use for over 24h (flagged STALE)
#   worktree.sh old-reports [days]                      reports and saved probes older than <days> (default 14)
#   worktree.sh merge <out> <lane-report>...            merge full-mode lane reports; overall verdict = worst lane; prints the card
#   worktree.sh card <report>                           the result card for a quick report, in a fixed shape
# The user's checkout is never modified. Reports live under <root>/reports/ and survive remove; remove first
# copies the verifier's probes (.verify/ and any file it added or changed in head) to <root>/reports/<run>-probes/.
#   worktree.sh status [repo-root]                      runs in progress: elapsed time and latest progress lines
#   worktree.sh set-root <folder>                       choose where runs and reports live (asked on first use)
# Config (settings.env, related-repos.yml) lives in <config>: $VERIFY_CHANGE_CONFIG, else the t2pr workbench's
# local verify-change/ folder when this skill runs from a t2pr engine (the engine stays unchanged), else <skill-dir>.
# Root: $VERIFY_CHANGE_ROOT, else the folder saved in <config>/settings.env, else <workbench>/verify-change/runs
# in t2pr, else $TMPDIR/verify-change.
# A root holds a .verify-change-root marker; set-root only accepts an empty or already-marked folder, so cleanup
# can never touch files that weren't created by this skill.
set -euo pipefail

skill_dir=$(cd "$(dirname "$0")/.." && pwd)
conf_dir=${VERIFY_CHANGE_CONFIG:-}
t2pr_default_root=""
if [[ -z $conf_dir && -f $skill_dir/../../../scripts/roots.sh ]]; then
  t2pr_data=$(script_dir=$(cd "$skill_dir/../../../scripts" && pwd) sh -c '. "$script_dir/roots.sh" && printf %s "$data_root"' 2>/dev/null || true)
  if [[ -n $t2pr_data ]]; then conf_dir=$t2pr_data/verify-change; t2pr_default_root=$conf_dir/runs; fi
fi
conf_dir=${conf_dir:-$skill_dir}
settings="$conf_dir/settings.env"
saved_root=""
[[ -f $settings ]] && saved_root=$(sed -n 's/^VERIFY_CHANGE_ROOT=//p' "$settings" | head -n 1)
saved_root=${saved_root:-$t2pr_default_root}
root="${VERIFY_CHANGE_ROOT:-${saved_root:-${TMPDIR:-/tmp}/verify-change}}"; root="${root/#\~/$HOME}"; root="${root%/}"; root="${root//\/\//\/}"
# The t2pr default root is created and marked on first use, like set-root does.
if [[ -n $t2pr_default_root && $root == "$t2pr_default_root" && ! -f $root/.verify-change-root ]]; then
  if [[ ! -d $root || -z $(ls -A "$root") ]]; then mkdir -p "$root/reports" && touch "$root/.verify-change-root"; fi
fi
cmd=${1:?usage: worktree.sh prep|create|finish|release|remove|list|old-reports|merge|card|set-root|status ...}

list_runs() {
  shopt -s nullglob
  local filter="" run tag
  [[ -n ${1:-} ]] && filter=$(git -C "$1" rev-parse --show-toplevel)
  for run in "$root"/*/; do
    run=${run%/}
    [[ -f $run/.repo ]] || continue
    [[ -z $filter || $(cat "$run/.repo") == "$filter" ]] || continue
    tag=""
    if [[ -f $run/.in-use ]]; then
      # Marked in use: hide unless the marker is over a day old (crashed session).
      [[ -n $(find "$run/.in-use" -mmin +1440) ]] || continue
      tag="  STALE(in-use >24h)"
    fi
    echo "$run$tag  repo=$(cat "$run/.repo")  created=$(date -r "$run" '+%Y-%m-%d %H:%M')  size=$(du -sh "$run" | cut -f1)"
  done
}

old_reports() {
  [[ -d $root/reports && -f $root/.verify-change-root ]] || return 0
  find "$root/reports" -mindepth 1 -maxdepth 1 \( -name '*.md' -o -name '*-probes' \) -mtime +"${1:-14}" -exec du -sh {} \; \
    | awk '{print $2"  size="$1}'
}

changed_files() {  # changed files between base and target (WORKTREE = working tree incl. untracked)
  local repo=$1 target=$2 base=$3
  if [[ $target == WORKTREE ]]; then
    git -C "$repo" diff --name-only "$base"
    git -C "$repo" ls-files --others --exclude-standard
  else
    git -C "$repo" diff --name-only "$base" "$target"
  fi
}

case $cmd in
status)
  shopt -s nullglob
  filter=""; [[ -n ${2:-} ]] && filter=$(git -C "$2" rev-parse --show-toplevel)
  found=""
  for run in "$root"/*/; do
    run=${run%/}
    [[ -f $run/.in-use && -f $run/.repo ]] || continue
    [[ -z $filter || $(cat "$run/.repo") == "$filter" ]] || continue
    found=1
    started=$(stat -f %m "$run/.in-use" 2>/dev/null || stat -c %Y "$run/.in-use")
    echo "== $(basename "$run")  running $(( ($(date +%s) - started) / 60 )) min  (tail -f $run/progress.log)"
    if [[ -s $run/progress.log ]]; then tail -n 3 "$run/progress.log" | sed 's/^/   /'; else echo "   (no progress yet)"; fi
  done
  [[ -n $found ]] || echo "no verification in progress"
  exit 0 ;;
set-root)
  dir=${2:?folder required}; dir="${dir/#\~/$HOME}"; dir="${dir%/}"
  [[ $dir == /* ]] || { echo "error: give an absolute path (or ~/...)" >&2; exit 1; }
  if [[ -d $dir && ! -f $dir/.verify-change-root && -n $(ls -A "$dir") ]]; then
    echo "error: $dir is not empty; pick a new or empty folder (e.g. $dir/verify-change)" >&2; exit 1
  fi
  mkdir -p "$dir/reports" "$conf_dir" && touch "$dir/.verify-change-root"
  echo "VERIFY_CHANGE_ROOT=$dir" > "$settings"
  echo "ROOT=$dir (saved to $settings)"
  exit 0 ;;
merge)
  out=${2:?output path required}; shift 2; [[ $# -gt 0 ]] || { echo "lane reports required" >&2; exit 2; }
  worst=VERIFIED; lines=()
  for f in "$@"; do
    v=$(grep -m1 -oiE 'verdict:?[*]*:? *[*]* *(NOT VERIFIED|GAPS|VERIFIED)' "$f" 2>/dev/null | grep -oiE '(NOT VERIFIED|GAPS|VERIFIED)$' | tr '[:lower:]' '[:upper:]' || true)
    lane=$(grep -m1 -oE '^LANE: [A-Z]' "$f" 2>/dev/null | sed 's/LANE: //' || true)
    [[ -n $v ]] || v="GAPS (lane report missing or has no verdict: $f)"
    lines+=("- Lane ${lane:-?}: $v — $f")
    case $v in NOT\ VERIFIED*) worst="NOT VERIFIED" ;; GAPS*) [[ $worst == "NOT VERIFIED" ]] || worst=GAPS ;; esac
  done
  {
    echo "# Verification (full mode, ${#@} lanes)"
    echo
    echo "**Verdict: $worst** (worst of the lanes)"
    printf '%s\n' "${lines[@]}"
    for f in "$@"; do echo; echo "---"; echo; if [[ -f $f ]]; then cat "$f"; else echo "(missing: $f)"; fi; done
  } > "$out"
  echo "MERGED=$out"
  echo "VERDICT=$worst"
  printf '%s\n' "${lines[@]}"
  echo "# card"
  python3 -I "$skill_dir/scripts/card.py" --report "$out" "$@" || echo "(card unavailable: python3 missing; relay the merged report's header)"
  exit 0 ;;
card) shift; python3 -I "$skill_dir/scripts/card.py" "$@"; exit 0 ;;
list) list_runs "${2:-}"; exit 0 ;;
old-reports) old_reports "${2:-14}"; exit 0 ;;
release) rm -f "${2:?run dir required}/.in-use"; exit 0 ;;

finish)
  shift; [[ $# -gt 0 ]] || { echo "run dir required" >&2; exit 2; }
  for run in "$@"; do rm -f "$run/.in-use"; done
  repo=$(cat "$1/.repo" 2>/dev/null || true)
  echo "# runs (this invocation and leftovers for this repo)"
  list_runs "$repo"
  echo "# reports and saved probes older than 14 days"
  old_reports 14
  exit 0 ;;

remove)
  shift; [[ $# -gt 0 ]] || { echo "path required" >&2; exit 2; }
  for run in "$@"; do
    run=${run%/}
    [[ $run != *..* ]] || { echo "skip: path may not contain '..': $run" >&2; continue; }
    if [[ $(dirname "$run") == "$root/reports" && -e $run && -f $root/.verify-change-root \
          && ( $run == *.md || $run == *-probes ) ]]; then
      rm -rf "$run"; echo "removed $run"; continue
    fi
    # Refuse anything that isn't a run dir this script created.
    [[ $(dirname "$run") == "$root" && -f $run/.repo ]] || { echo "skip: not a verify-change run dir: $run" >&2; continue; }
    [[ ! -f $run/.in-use || -n $(find "$run/.in-use" -mmin +1440) ]] || { echo "skip: still in use (release it first): $run" >&2; continue; }
    repo=$(cat "$run/.repo")
    if [[ -d $run/head ]]; then
      probes="$root/reports/$(basename "$run")-probes"
      {
        # Files the verifier added, plus files of the change it edited further (hash differs from create time).
        git -C "$run/head" status --porcelain=v1 --untracked-files=all | grep -v '^ D\|^D ' | cut -c4- \
          | sed 's/^"\(.*\)"$/\1/' | sort | comm -13 "$run/.orig-files" - 2>/dev/null || true
        if [[ -f $run/.orig-hashes ]]; then
          while read -r hash path; do
            [[ -f $run/head/$path && $(git -C "$run/head" hash-object -- "$path") != "$hash" ]] && echo "$path" || true
          done < "$run/.orig-hashes"
        fi
        if [[ -d $run/head/.verify ]]; then (cd "$run/head" && find .verify -type f); fi
      } | sort -u > "$run/.probe-files"
      if [[ -s $run/.probe-files ]]; then
        mkdir -p "$probes"
        if (cd "$run/head" && tar -cf - -T "$run/.probe-files" 2>/dev/null) | tar -xf - -C "$probes"; then
          echo "saved probes to $probes"
        else
          echo "warn: some probes not saved ($probes)" >&2
        fi
      fi
    fi
    for wt in "$run/head" "$run/base"; do
      if [[ -d $wt ]]; then git -C "$repo" worktree remove --force "$wt" 2>/dev/null || rm -rf "$wt"; fi
    done
    git -C "$repo" worktree prune 2>/dev/null || true
    rm -rf "$run"
    echo "removed $run"
  done
  exit 0 ;;

prep)
  repo=$(git -C "${2:?repo root required}" rev-parse --show-toplevel)
  given=${3:-}
  default=$(git -C "$repo" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)
  if [[ -z $default ]]; then
    for b in origin/main origin/master main master; do
      git -C "$repo" rev-parse --verify --quiet "$b^{commit}" >/dev/null && { default=$b; break; }
    done
  fi
  dirty=""; [[ -z $given && -n $(git -C "$repo" status --porcelain) ]] && dirty=1
  # A dirty tree is verified against HEAD and needs no default branch; the other paths do.
  need_default() { [[ -n $default ]] || { echo "error: no default branch to compare against (tried origin/HEAD, origin/main, origin/master, main, master)" >&2; exit 1; }; }

  if [[ -z $given ]]; then
    if [[ -n $dirty ]]; then
      target=WORKTREE; base=$(git -C "$repo" rev-parse HEAD)
    else
      need_default
      target=$(git -C "$repo" rev-parse HEAD); base=$(git -C "$repo" merge-base HEAD "$default")
    fi
  elif [[ $given =~ ^[0-9]+$ || $given =~ /pull/([0-9]+) ]]; then
    n=${BASH_REMATCH[1]:-$given}
    if [[ $given == */pull/* ]]; then
      want=$(echo "$given" | sed -E 's#^https?://[^/]+/([^/]+/[^/]+)/pull/.*#\1#' | tr '[:upper:]' '[:lower:]')
      have=$(git -C "$repo" remote get-url origin | sed -E 's#\.git$##; s#.*[:/]([^/]+/[^/]+)$#\1#' | tr '[:upper:]' '[:lower:]')
      [[ $want == "$have" ]] || { echo "error: PR is for $want but this repo's origin is $have; run from a checkout of $want" >&2; exit 1; }
    fi
    git -C "$repo" fetch --quiet origin "pull/$n/head"
    target=$(git -C "$repo" rev-parse FETCH_HEAD)
    pr_base=$default
    if command -v gh >/dev/null; then
      b=$(cd "$repo" && gh pr view "$n" --json baseRefName -q .baseRefName 2>/dev/null || true)
      if [[ -n $b ]]; then git -C "$repo" fetch --quiet origin "$b" && pr_base=origin/$b; fi
    fi
    [[ -n $pr_base ]] || need_default
    base=$(git -C "$repo" merge-base "$target" "$pr_base")
    echo "PR=$n PR_BASE=$pr_base"
    pr_url=$(cd "$repo" && gh pr view "$n" --json url -q .url 2>/dev/null || true)
    [[ -n $pr_url ]] && echo "PR_URL=$pr_url"
    # A PR also gets a short explainer for the user, from a pr-explain / pr-summary skill when one is installed.
    glimpse=""
    for d in "$skill_dir/.." "$HOME/.agents/skills" "$HOME/.claude/skills" "$HOME/.copilot/skills" "$HOME/.gemini/skills"; do
      for s in pr-explain pr-summary; do [[ -z $glimpse && -f $d/$s/SKILL.md ]] && glimpse=$(cd "$d/$s" && pwd -P)/SKILL.md; done
    done
    echo "GLIMPSE_SKILL=${glimpse:-none}"
  else
    need_default
    target=$(git -C "$repo" rev-parse --verify "$given^{commit}")
    base=$(git -C "$repo" merge-base "$target" "$default")
  fi

  files=$(changed_files "$repo" "$target" "$base" | sort -u)
  [[ -n $files ]] || { echo "error: no difference between target and base" >&2; exit 1; }

  if [[ -n ${VERIFY_CHANGE_ROOT:-} || -n $saved_root ]]; then echo "ROOT=$root"; else echo "ROOT_STATUS=unset (using $root until the user picks a folder)"; fi
  echo "CONFIG=$conf_dir"
  echo "REPO=$repo"
  echo "TARGET=$target"
  echo "BASE=$base"
  echo "DEFAULT=${default:-none}"
  if [[ $target != WORKTREE && -n $default ]]; then
    git -C "$repo" merge-base --is-ancestor "$target" "$default" && echo "WARN=target is already merged into $default" || true
    behind=$(git -C "$repo" rev-list --count "$target..$default")
    (( behind > 50 )) && echo "WARN=target is $behind commits behind $default" || true
  fi
  if [[ $target == WORKTREE ]]; then numstat=$(git -C "$repo" diff --numstat "$base"); else numstat=$(git -C "$repo" diff --numstat "$base" "$target"); fi
  echo "FILES=$(echo "$files" | wc -l | tr -d ' ')"
  echo "LINES_NON_TEST=$(echo "$numstat" | grep -viE 'test|spec|__tests__|fixtures?/' | awk '{s+=$1+$2} END {print s+0}')"
  risky=$(echo "$files" | grep -iE 'migrat|schema|\.proto$|\.avsc$|openapi|swagger|\.graphql|auth|secur|permission|\.tf$|\.tfvars$|\.bicep$|dockerfile|\.github/workflows|\.gitlab-ci|jenkinsfile|azure-pipelines|helm|k8s|kustomiz|pom\.xml|build\.gradle|package(-lock)?\.json|go\.(mod|sum)|requirements.*\.txt|pyproject|cargo\.(toml|lock)|\.lock$' | tr '\n' ' ' || true)
  echo "RISKY_FILES=${risky:-none}"
  echo "# diff stat (first 40 lines)"
  { echo "$numstat" | awk '{printf "%6s %6s  %s\n", $1, $2, $3}'
    [[ $target == WORKTREE ]] && git -C "$repo" ls-files --others --exclude-standard | sed 's/^/   new    new  /' || true
  } | head -n 40
  if command -v python3 >/dev/null; then
    python3 -I "$skill_dir/scripts/related.py" status "$conf_dir/related-repos.yml" "$repo"
  else
    echo "RELATED_STATUS=manual (python3 missing: read related-repos.yml yourself)"
  fi
  echo "# leftover runs for this repo"
  list_runs "$repo"
  echo "# reports and saved probes older than 14 days"
  old_reports 14
  exit 0 ;;

create) ;;
*) echo "unknown command: $cmd" >&2; exit 2 ;;
esac

repo=$(git -C "${2:?repo root required}" rev-parse --show-toplevel)
target=${3:?target required}
base_sha=$(git -C "$repo" rev-parse --verify "${4:?base ref required}^{commit}")
if [[ $target == WORKTREE ]]; then
  head_sha=$(git -C "$repo" rev-parse HEAD)
else
  head_sha=$(git -C "$repo" rev-parse --verify "$target^{commit}")
fi
[[ -n $(changed_files "$repo" "$target" "$base_sha") ]] || { echo "error: no difference between target and base" >&2; exit 1; }

mkdir -p "$root/reports"; touch "$root/.verify-change-root"
run=$(mktemp -d "$root/$(basename "$repo")-${head_sha:0:8}-XXXXXX")
echo "$repo" > "$run/.repo"
trap 'rm -f "$run/.in-use"; "$0" remove "$run" >/dev/null 2>&1' ERR
touch "$run/.in-use" "$run/progress.log"

git -C "$repo" worktree add --detach --quiet "$run/head" "$head_sha"
git -C "$repo" worktree add --detach --quiet "$run/base" "$base_sha"

if [[ $target == WORKTREE ]]; then
  # Carry uncommitted and untracked changes into the head worktree.
  git -C "$repo" diff HEAD --binary > "$run/uncommitted.patch"
  if [[ -s $run/uncommitted.patch ]]; then git -C "$run/head" apply --binary "$run/uncommitted.patch"; fi
  git -C "$repo" ls-files --others --exclude-standard -z > "$run/untracked.list"
  if [[ -s $run/untracked.list ]]; then
    (cd "$repo" && tar --null -T "$run/untracked.list" -cf -) | tar -xf - -C "$run/head"
  fi
fi

# Snapshot what the change itself touched, so remove can tell the verifier's probes apart.
git -C "$run/head" status --porcelain=v1 --untracked-files=all | cut -c4- | sed 's/^"\(.*\)"$/\1/' | sort > "$run/.orig-files"
while read -r path; do
  if [[ -f $run/head/$path ]]; then echo "$(git -C "$run/head" hash-object -- "$path") $path"; fi
done < "$run/.orig-files" > "$run/.orig-hashes"

echo "HEAD_WT=$run/head"
echo "BASE_WT=$run/base"
echo "REPORT=$root/reports/$(basename "$run").md"
echo "RUN_DIR=$run"
echo "PROGRESS=$run/progress.log"
trap - ERR  # the run exists now; a related-repo problem must not delete it
if [[ -f $conf_dir/related-repos.yml ]]; then
  if command -v python3 >/dev/null; then
    python3 -I "$skill_dir/scripts/related.py" resolve "$conf_dir/related-repos.yml" "$repo" "$run/related" \
      || echo "RELATED=error|related-repo resolution failed; continuing without them"
  else
    echo "RELATED=manual|python3 missing: read related-repos.yml yourself"
  fi
fi
