#!/bin/sh
set -eu

# Collects build facts for Discover, so helpers start from facts, not from memory.
# Prints facts.md to stdout. Never fails silently: a source it cannot read goes under
# "## Could not check".
#
# usage: discover-facts.sh <repo-dir> [--offline] [--resolve]
#   --offline  skip the newest-version lookup (no network)
#   --resolve  also run the build tool to print the resolved runtime dependency tree
#
# Gradle only for now. Newest versions come from Maven Central; T2PR_MAVEN_SEARCH overrides
# the search URL (tests).

usage() {
  echo 'usage: discover-facts.sh <repo-dir> [--offline] [--resolve]' >&2
  exit 2
}

[ "$#" -ge 1 ] || usage
repo=$1
shift
offline=0
resolve=0
for a in "$@"; do
  case $a in
    --offline) offline=1 ;;
    --resolve) resolve=1 ;;
    *) usage ;;
  esac
done
[ -d "$repo" ] || { echo "not a directory: $repo" >&2; exit 2; }
repo=$(CDPATH= cd -- "$repo" && pwd)
search=${T2PR_MAVEN_SEARCH:-https://search.maven.org/solrsearch/select}
today=$(date +%Y-%m-%d)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
: > "$tmp/declared"   # coord<TAB>version<TAB>where
: > "$tmp/cnc"        # could-not-check lines

cnc() { printf -- '- %s\n' "$1" >> "$tmp/cnc"; }

# --- build tool
tool=''
for f in build.gradle.kts build.gradle settings.gradle.kts settings.gradle; do
  [ -f "$repo/$f" ] && { tool=gradle; break; }
done
if [ -z "$tool" ]; then
  for f in pom.xml package.json pyproject.toml go.mod Cargo.toml; do
    [ -f "$repo/$f" ] && cnc "build tool for $f: not supported yet (Gradle only)"
  done
fi

# --- declared versions (Gradle)
if [ "$tool" = gradle ]; then
  # Version catalog: libraries with module/group+name and version or version.ref.
  toml=$repo/gradle/libs.versions.toml
  if [ -f "$toml" ]; then
    awk -v file="gradle/libs.versions.toml" '
      function val(s, k,   r) {
        r = s
        if (!match(r, k "[[:space:]]*=[[:space:]]*\"[^\"]*\"")) return ""
        r = substr(r, RSTART, RLENGTH); sub(/^[^"]*"/, "", r); sub(/"$/, "", r); return r
      }
      /^\[/ { sec = $0; next }
      sec == "[versions]" && /=/ {
        k = $1; v = $0; sub(/^[^=]*=[[:space:]]*/, "", v); gsub(/"/, "", v); sub(/[[:space:]]*#.*/, "", v)
        vers[k] = v; next
      }
      sec == "[libraries]" && /=/ {
        line = $0
        m = val(line, "module"); g = val(line, "group"); n = val(line, "name")
        v = val(line, "version"); r = val(line, "version.ref")
        if (m == "" && g != "") m = g ":" n
        if (m == "" && match(line, /"[^":]+:[^":]+:[^"]+"/)) {
          c = substr(line, RSTART + 1, RLENGTH - 2); split(c, p, ":"); m = p[1] ":" p[2]; v = p[3]
        }
        if (m == "") next
        lib[NR] = m; libv[NR] = v; libr[NR] = r; order[++cnt] = NR
      }
      END {
        for (i = 1; i <= cnt; i++) {
          ln = order[i]; v = libv[ln]
          if (v == "" && libr[ln] != "") v = vers[libr[ln]]
          if (v == "") v = "(from platform/BOM)"
          printf "%s\t%s\t%s:%d\n", lib[ln], v, file, ln
        }
      }
    ' "$toml" >> "$tmp/declared"
  fi

  # Build scripts: "group:artifact:version" coordinates and plugin versions.
  for f in build.gradle.kts build.gradle; do
    [ -f "$repo/$f" ] || continue
    awk -v file="$f" '
      {
        line = $0
        while (match(line, /["\x27][A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+:[0-9][^"\x27$]*["\x27]/)) {
          c = substr(line, RSTART + 1, RLENGTH - 2)
          split(c, p, ":")
          printf "%s:%s\t%s\t%s:%d\n", p[1], p[2], p[3], file, NR
          line = substr(line, RSTART + RLENGTH)
        }
        if (match($0, /id[[:space:](]+["\x27][A-Za-z0-9_.-]+["\x27][)]?[[:space:]]+version[[:space:](]+["\x27][^"\x27]+["\x27]/)) {
          s = substr($0, RSTART, RLENGTH)
          id = s; sub(/^id[[:space:](]+["\x27]/, "", id); sub(/["\x27].*$/, "", id)
          v = s; sub(/^.*version[[:space:](]+["\x27]/, "", v); sub(/["\x27].*$/, "", v)
          printf "plugin %s\t%s\t%s:%d\n", id, v, file, NR
        }
      }
    ' "$repo/$f" >> "$tmp/declared"
  done

  # gradle.properties: *Version properties. Known ones map to a Maven coordinate.
  if [ -f "$repo/gradle.properties" ]; then
    awk '
      /^[[:space:]]*[A-Za-z0-9_.]*[Vv]ersion[[:space:]]*=/ {
        k = $0; sub(/[[:space:]]*=.*/, "", k); gsub(/[[:space:]]/, "", k)
        v = $0; sub(/^[^=]*=[[:space:]]*/, "", v); sub(/[[:space:]]+$/, "", v)
        c = "property " k
        if (k == "micronautVersion") c = "io.micronaut.platform:micronaut-platform"
        else if (k == "kotlinVersion") c = "org.jetbrains.kotlin:kotlin-stdlib"
        else if (k == "springBootVersion") c = "org.springframework.boot:spring-boot"
        printf "%s\t%s\tgradle.properties:%d (%s)\n", c, v, NR, k
      }
    ' "$repo/gradle.properties" >> "$tmp/declared"
  fi
fi

# --- newest versions (Maven Central)
: > "$tmp/newest"
if [ "$offline" -eq 1 ]; then
  cnc "newest versions: skipped (--offline)"
elif [ -s "$tmp/declared" ]; then
  if ! command -v curl >/dev/null 2>&1; then
    cnc "newest versions: curl not found"
  else
    checked=0
    failed=0
    cut -f1,2 "$tmp/declared" | sort -u > "$tmp/coords"
    while IFS='	' read -r coord ver; do
      case $coord in plugin\ *|property\ *) continue ;; esac
      g=${coord%%:*}
      a=${coord#*:}
      if out=$(curl -fsS --max-time 10 "$search?q=g:%22$g%22+AND+a:%22$a%22&rows=1&wt=json" 2>/dev/null); then
        latest=$(printf '%s' "$out" | sed -n 's/.*"latestVersion":"\([^"]*\)".*/\1/p' | head -n 1)
        if [ -n "$latest" ]; then
          if [ "$latest" = "$ver" ]; then
            printf -- '- %s %s (latest)\n' "$coord" "$ver" >> "$tmp/newest"
          else
            printf -- '- %s %s → %s\n' "$coord" "$ver" "$latest" >> "$tmp/newest"
          fi
          checked=$((checked + 1))
        else
          cnc "newest version of $coord: not found on Maven Central"
        fi
      else
        failed=$((failed + 1))
        cnc "newest version of $coord: Maven Central did not answer"
      fi
    done < "$tmp/coords"
    [ "$checked" -gt 0 ] && printf '\nSource: Maven Central search, checked %s.\n' "$today" >> "$tmp/newest"
  fi
fi

# --- resolved dependency tree
tree_note="not resolved; rerun with --resolve to run the build tool"
if [ "$resolve" -eq 1 ]; then
  if [ "$tool" = gradle ] && [ -x "$repo/gradlew" ]; then
    if (cd "$repo" && ./gradlew -q dependencies --configuration runtimeClasspath) > "$tmp/tree" 2>"$tmp/tree.err"; then
      tree_note=''
    else
      cnc "dependency tree: ./gradlew dependencies failed ($(head -n 1 "$tmp/tree.err"))"
    fi
  else
    cnc "dependency tree: no ./gradlew in the repo"
  fi
fi

# --- repo docs
docs=''
for f in AGENTS.md CONTEXT.md CLAUDE.md README.md; do
  [ -f "$repo/$f" ] && docs="$docs $f"
done

commit=$(git -C "$repo" rev-parse --short HEAD 2>/dev/null || echo 'not a git repo')

# --- output
printf '# Facts: %s\n\n' "$(basename "$repo")"
printf 'Collected: %s at commit %s by discover-facts.sh\n\n' "$today" "$commit"
printf '## Build\n\n'
if [ -n "$tool" ]; then printf -- '- Tool: %s\n' "$tool"; else printf -- '- Tool: none supported found\n'; fi
printf -- '- Repo docs:%s\n' "${docs:- none}"
printf '\n## Declared versions\n\n'
if [ -s "$tmp/declared" ]; then
  sort -u "$tmp/declared" | awk -F '\t' '{ printf "- %s %s | %s\n", $1, $2, $3 }'
else
  printf 'none found\n'
fi
printf '\n## Newest versions\n\n'
if [ -s "$tmp/newest" ]; then cat "$tmp/newest"; else printf 'none checked\n'; fi
printf '\n## Dependency tree\n\n'
if [ -z "$tree_note" ]; then
  printf '```\n'; cat "$tmp/tree"; printf '```\n'
else
  printf '%s\n' "$tree_note"
fi
printf '\n## Could not check\n\n'
if [ -s "$tmp/cnc" ]; then cat "$tmp/cnc"; else printf 'none\n'; fi
