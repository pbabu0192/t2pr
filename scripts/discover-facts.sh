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
# Declared versions: Gradle only for now. Artifact repositories: read from the build files
# (Gradle and Maven) and the user's ~/.m2/settings.xml mirrors and ~/.gradle init scripts.
# Newest versions: each repository's standard maven-metadata.xml, user mirrors first; works
# for Maven Central, Nexus, Artifactory and GitHub Packages alike. curl uses ~/.netrc when
# present; the script never reads or prints credentials.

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
today=$(date +%Y-%m-%d)
central=https://repo.maven.apache.org/maven2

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
        while (match(line, /["\047][A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+:[0-9][^"\047$]*["\047]/)) {
          c = substr(line, RSTART + 1, RLENGTH - 2)
          split(c, p, ":")
          printf "%s:%s\t%s\t%s:%d\n", p[1], p[2], p[3], file, NR
          line = substr(line, RSTART + RLENGTH)
        }
        if (match($0, /id[[:space:](]+["\047][A-Za-z0-9_.-]+["\047][)]?[[:space:]]+version[[:space:](]+["\047][^"\047]+["\047]/)) {
          s = substr($0, RSTART, RLENGTH)
          id = s; sub(/^id[[:space:](]+["\047]/, "", id); sub(/["\047].*$/, "", id)
          v = s; sub(/^.*version[[:space:](]+["\047]/, "", v); sub(/["\047].*$/, "", v)
          printf "plugin %s\t%s\t%s:%d\n", id, v, file, NR
        }
      }
    ' "$repo/$f" >> "$tmp/declared"
  done

  # gradle.properties: every *Version property, the same way for any stack. A property has no
  # Maven coordinate, so its newest version is left to helper A (listed under Could not check).
  if [ -f "$repo/gradle.properties" ]; then
    awk '
      /^[[:space:]]*[A-Za-z0-9_.]*[Vv]ersion[[:space:]]*=/ {
        k = $0; sub(/[[:space:]]*=.*/, "", k); gsub(/[[:space:]]/, "", k)
        v = $0; sub(/^[^=]*=[[:space:]]*/, "", v); sub(/[[:space:]]+$/, "", v)
        printf "property %s\t%s\tgradle.properties:%d\n", k, v, NR
      }
    ' "$repo/gradle.properties" >> "$tmp/declared"
  fi
fi

# --- artifact repositories: url<TAB>where. User-level mirrors first, because they override.
: > "$tmp/repos"
gradle_repos() { # file label
  awk -v file="$2" -v central="$central" '
    {
      line = $0
      if (line ~ /^[[:space:]]*(\/\/|\/\*|\*)/) next
      if (line ~ /mavenCentral[[:space:]]*\(/) printf "%s\t%s:%d (mavenCentral())\n", central, file, NR
      if (line ~ /google[[:space:]]*\(/) printf "https://dl.google.com/dl/android/maven2\t%s:%d (google())\n", file, NR
      if (line ~ /gradlePluginPortal[[:space:]]*\(/) printf "https://plugins.gradle.org/m2\t%s:%d (gradlePluginPortal())\n", file, NR
      if (match(line, /url[[:space:]]*=?[[:space:]]*(uri[[:space:]]*\()?[[:space:]]*["\047][^"\047]+["\047]/) ||
          match(line, /maven[[:space:]]*\([[:space:]]*["\047][^"\047]+["\047]/)) {
        u = substr(line, RSTART, RLENGTH); sub(/^[^"\047]*["\047]/, "", u); sub(/["\047]$/, "", u)
        printf "%s\t%s:%d\n", u, file, NR
      }
    }
  ' "$1"
}
xml_urls() { # file label block-tag
  awk -v file="$2" -v tag="$3" '
    index($0, "<" tag ">") || index($0, "<" tag " ") { on = 1 }
    on && match($0, /<url>[^<]+<\/url>/) {
      u = substr($0, RSTART + 5, RLENGTH - 11); gsub(/[[:space:]]/, "", u)
      printf "%s\t%s:%d\n", u, file, NR
    }
    index($0, "</" tag ">") { on = 0 }
  ' "$1"
}
[ -f "$HOME/.m2/settings.xml" ] && xml_urls "$HOME/.m2/settings.xml" '~/.m2/settings.xml (mirror)' mirror >> "$tmp/repos"
for f in "$HOME/.gradle/init.gradle" "$HOME/.gradle/init.gradle.kts" "$HOME"/.gradle/init.d/*.gradle "$HOME"/.gradle/init.d/*.gradle.kts; do
  [ -f "$f" ] && gradle_repos "$f" "~${f#"$HOME"}" >> "$tmp/repos"
done
for f in settings.gradle.kts settings.gradle build.gradle.kts build.gradle; do
  [ -f "$repo/$f" ] && gradle_repos "$repo/$f" "$f" >> "$tmp/repos"
done
if [ -f "$repo/pom.xml" ]; then
  xml_urls "$repo/pom.xml" pom.xml repositories >> "$tmp/repos"
  xml_urls "$repo/pom.xml" pom.xml pluginRepositories >> "$tmp/repos"
fi
# Keep the first source of each URL, in order.
awk -F '\t' '{ u = $1; sub(/\/+$/, "", u) } !seen[u]++ { print u "\t" $2 }' "$tmp/repos" > "$tmp/repos.u"
mv "$tmp/repos.u" "$tmp/repos"
: > "$tmp/queryable"
while IFS='	' read -r url where; do
  case $url in
    *'$'*) cnc "artifact repository $url ($where): URL uses a variable; not queried" ;;
    http://*|https://*) printf '%s\n' "$url" >> "$tmp/queryable" ;;
    *) cnc "artifact repository $url ($where): not an http(s) URL; not queried" ;;
  esac
done < "$tmp/repos"
if [ ! -s "$tmp/repos" ] && [ -s "$tmp/declared" ]; then
  cnc "artifact repositories: none declared in the build or user settings; used Maven Central"
  printf '%s\n' "$central" > "$tmp/queryable"
fi

# --- newest versions: maven-metadata.xml from each repository in order, first answer wins
: > "$tmp/newest"
if [ "$offline" -eq 1 ]; then
  cnc "newest versions: skipped (--offline)"
elif [ -s "$tmp/declared" ]; then
  if ! command -v curl >/dev/null 2>&1; then
    cnc "newest versions: curl not found"
  else
    cut -f1,2 "$tmp/declared" | sort -u > "$tmp/coords"
    while IFS='	' read -r coord ver; do
      case $coord in
        plugin\ *|property\ *)
          cnc "newest version of $coord: no Maven coordinate; look it up in the product's release notes"
          continue
          ;;
      esac
      path=$(printf '%s' "${coord%%:*}" | tr . /)/${coord#*:}/maven-metadata.xml
      latest=''
      from=''
      notes=''
      while IFS= read -r url; do
        code=$(curl -sS --netrc-optional --max-time 10 -o "$tmp/meta" -w '%{http_code}' "$url/$path" 2>/dev/null) || code=000
        case $code in
          200)
            latest=$(sed -n 's:.*<release>\([^<]*\)</release>.*:\1:p' "$tmp/meta" | head -n 1)
            [ -n "$latest" ] || latest=$(sed -n 's:.*<latest>\([^<]*\)</latest>.*:\1:p' "$tmp/meta" | head -n 1)
            [ -n "$latest" ] || latest=$(sed -n 's:.*<version>\([^<]*\)</version>.*:\1:p' "$tmp/meta" | tail -n 1)
            if [ -n "$latest" ]; then from=$url; break; fi
            ;;
          401|403) notes="$notes; $url needs credentials" ;;
          404) ;;
          *) notes="$notes; $url did not answer" ;;
        esac
      done < "$tmp/queryable"
      if [ -n "$latest" ]; then
        if [ "$latest" = "$ver" ]; then
          printf -- '- %s %s (latest) | %s\n' "$coord" "$ver" "$from" >> "$tmp/newest"
        else
          printf -- '- %s %s → %s | %s\n' "$coord" "$ver" "$latest" "$from" >> "$tmp/newest"
        fi
      elif [ -n "$notes" ]; then
        cnc "newest version of $coord:${notes#;}"
      else
        cnc "newest version of $coord: not found in any artifact repository"
      fi
    done < "$tmp/coords"
    [ -s "$tmp/newest" ] && printf '\nSource: maven-metadata.xml per repository, checked %s.\n' "$today" >> "$tmp/newest"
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
for f in AGENTS.md CONTEXT.md CLAUDE.md .github/copilot-instructions.md README.md; do
  [ -f "$repo/$f" ] && docs="$docs $f"
done

commit=$(git -C "$repo" rev-parse --short HEAD 2>/dev/null || echo 'not a git repo')

# --- output
printf '# Facts: %s\n\n' "$(basename "$repo")"
printf 'Collected: %s at commit %s by discover-facts.sh\n\n' "$today" "$commit"
printf '## Build\n\n'
if [ -n "$tool" ]; then printf -- '- Tool: %s\n' "$tool"; else printf -- '- Tool: none supported found\n'; fi
printf -- '- Repo docs:%s\n' "${docs:- none}"
printf '\n## Artifact repositories\n\n'
if [ -s "$tmp/repos" ]; then
  awk -F '\t' '{ printf "- %s | %s\n", $1, $2 }' "$tmp/repos"
else
  printf 'none declared\n'
fi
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
