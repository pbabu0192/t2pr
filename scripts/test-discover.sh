#!/bin/sh
set -eu

# Behaviour tests for the Discover scripts. Run by check.sh; runs alone too.
# usage: test-discover.sh

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
tmp_root=${TMPDIR:-/tmp}
tmp=${tmp_root%/}/t2pr-discover-test-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp"
check=$script_dir/discover-check.sh
failed=0

no() { echo "test-discover: $1" >&2; failed=1; }

place() { # dir n helper status [extra]
  {
    printf '# Place %s: test\n\nStatus: %s\nHelper: %s\n\n## Searched\n\n- docs query "propagate context across threads"\n' "$2" "$4" "$3"
    if [ "$4" = options ]; then
      printf '\n## Options\n\n### Framework context\n\n- Mechanism: framework context propagation\n- Source: https://docs.example.org/propagation\n- Confidence: verified\n- Note: carries the value across thread hops\n'
    fi
    if [ "$4" = could-not-check ]; then
      printf '\n## Reason\n\nMaven Central unreachable from this network\n'
    fi
  } > "$1/place-$2.md"
}

valid() { # dir
  mkdir -p "$1"
  printf '# Brief\n\nMode: full\n\n## Problem\n\nCarry a per-request value from trigger to final log.\n\n## Acceptance criteria\n\n- AC1: every log line has the value\n' > "$1/brief.md"
  printf '# Facts\n\n- micronaut-core 4.6.2 | build.gradle:12\n' > "$1/facts.md"
  place "$1" 1 A options
  place "$1" 2 A nothing-found
  place "$1" 3 B options
  place "$1" 4 C options
  place "$1" 5 C nothing-found
  place "$1" 6 C could-not-check
  place "$1" 7 D options
  cat > "$1/card.md" <<'EOF'
# Discovery: correlation ID

## Option 1: Quick

- Mechanism: thread-local log context
- Source: https://docs.example.org/mdc
- Meets: AC1 partly (lost on thread hops)
- Confidence: verified

## Option 2: Native

- Mechanism: framework context propagation
- Source: https://docs.example.org/propagation
- Meets: AC1 yes
- Confidence: verified

## Option 3: Long-term

- Mechanism: shared tracing library
- Source: repo-a/build.gradle:30
- Meets: AC1 yes
- Confidence: inferred

## Others

- explicit method argument: fits, changes many signatures

## Recommendation

Option 2: meets AC1 with no new dependency.
EOF
}

expect_pass() { # name dir [--card]
  out=$("$check" "$2" ${3:-} 2>&1) || { no "$1: want PASS, got: $out"; return 0; }
  printf '%s\n' "$out" | grep -q '^PASS' || no "$1: want PASS line, got: $out"
}

expect_fail() { # name pattern dir [--card]
  if out=$("$check" "$3" ${4:-} 2>&1); then
    no "$1: want FAIL, got PASS"
    return 0
  fi
  printf '%s\n' "$out" | grep -Fq -- "$2" || no "$1: want '$2' in: $out"
}

valid "$tmp/ok"
expect_pass "valid run" "$tmp/ok"
expect_pass "valid run with card" "$tmp/ok" --card
"$check" "$tmp/ok" | grep -Fq 'PASS: 7/7 places, 4 option(s), mode full' || no "PASS line must count places and options"

valid "$tmp/missing"; rm "$tmp/missing/place-4.md"
expect_fail "missing place" "place-4.md: missing" "$tmp/missing"

valid "$tmp/nosearch"
sed '/^- docs query/d' "$tmp/nosearch/place-2.md" > "$tmp/x" && mv "$tmp/x" "$tmp/nosearch/place-2.md"
expect_fail "no search recorded" "place-2.md: '## Searched' lists no source or query" "$tmp/nosearch"

valid "$tmp/nosource"
sed 's/^- Source: .*/- Source:/' "$tmp/nosource/place-3.md" > "$tmp/x" && mv "$tmp/x" "$tmp/nosource/place-3.md"
expect_fail "option without source" 'place-3.md: option "Framework context" has no Source' "$tmp/nosource"

valid "$tmp/badconf"
sed 's/^- Confidence: verified/- Confidence: verified | inferred/' "$tmp/badconf/place-1.md" > "$tmp/x" && mv "$tmp/x" "$tmp/badconf/place-1.md"
expect_fail "template confidence left in" "Confidence must be verified or inferred" "$tmp/badconf"

valid "$tmp/helper"; place "$tmp/helper" 7 C options
expect_fail "full mode without second-model helper" "full mode needs the blind second-model helper D" "$tmp/helper"

valid "$tmp/light"; sed 's/^Mode: full/Mode: light/' "$tmp/light/brief.md" > "$tmp/x" && mv "$tmp/x" "$tmp/light/brief.md"
place "$tmp/light" 7 light options
expect_pass "light mode allows one helper" "$tmp/light"

valid "$tmp/noreason"
sed '/^## Reason/,$d' "$tmp/noreason/place-6.md" > "$tmp/x" && mv "$tmp/x" "$tmp/noreason/place-6.md"
expect_fail "could-not-check without reason" "place-6.md: Status is could-not-check but '## Reason' is empty" "$tmp/noreason"

valid "$tmp/badstatus"; sed 's/^Status: options/Status: options | nothing-found | could-not-check/' "$tmp/badstatus/place-1.md" > "$tmp/x" && mv "$tmp/x" "$tmp/badstatus/place-1.md"
expect_fail "template status left in" "place-1.md: 'Status:' must be options" "$tmp/badstatus"

valid "$tmp/comment"
printf '# Brief\n\nMode: full\n\n## Problem\n\n<!-- guidance only -->\n\n## Acceptance criteria\n\n- AC1\n' > "$tmp/comment/brief.md"
expect_fail "template comment is not content" "brief.md: '## Problem' is empty" "$tmp/comment"

valid "$tmp/nofacts"; rm "$tmp/nofacts/facts.md"
expect_fail "facts missing" "facts.md: missing" "$tmp/nofacts"

valid "$tmp/same"
sed 's/^- Mechanism: shared tracing library/- Mechanism: Framework context propagation/' "$tmp/same/card.md" > "$tmp/x" && mv "$tmp/x" "$tmp/same/card.md"
expect_fail "two slots, one mechanism" 'slots share the mechanism "framework context propagation"' "$tmp/same" --card

valid "$tmp/none"
awk '/^## Option 2: Native/{print; print ""; print "- Mechanism: none"; print "- Source: searched framework docs 4.6 and 4.10: nothing found"; skip=1; next} /^## /{skip=0} !skip' "$tmp/none/card.md" > "$tmp/x" && mv "$tmp/x" "$tmp/none/card.md"
expect_pass "native slot may be empty with a search record" "$tmp/none" --card

valid "$tmp/nonebad"
awk '/^## Option 2: Native/{print; print ""; print "- Mechanism: none"; print "- Source: n/a"; skip=1; next} /^## /{skip=0} !skip' "$tmp/nonebad/card.md" > "$tmp/x" && mv "$tmp/x" "$tmp/nonebad/card.md"
expect_fail "empty native slot needs a search record" "Source must say 'searched <where>: nothing found'" "$tmp/nonebad" --card

valid "$tmp/nometts"
sed '/^- Meets: AC1 yes$/d' "$tmp/nometts/card.md" > "$tmp/x" && mv "$tmp/x" "$tmp/nometts/card.md"
expect_fail "slot without fit" "has no Meets" "$tmp/nometts" --card

valid "$tmp/noothers"
awk '/^## Others/{print; skip=1; next} /^## /{skip=0} !skip' "$tmp/noothers/card.md" > "$tmp/x" && mv "$tmp/x" "$tmp/noothers/card.md"
expect_fail "others section required" "'## Others' is empty" "$tmp/noothers" --card

valid "$tmp/many"; rm "$tmp/many/place-1.md" "$tmp/many/place-2.md"
out=$("$check" "$tmp/many" 2>&1 || true)
[ "$(printf '%s\n' "$out" | grep -c '^FAIL: place-')" -eq 2 ] || no "check must report every problem, not stop at the first: $out"

if "$check" >/dev/null 2>&1; then no "no arguments must be a usage error"; fi

# --- discover-facts.sh
facts=$script_dir/discover-facts.sh
repo=$tmp/repo
mkdir -p "$repo/gradle"
cat > "$repo/build.gradle.kts" <<'EOF'
plugins {
    id("io.micronaut.application") version "4.4.2"
}
dependencies {
    implementation("io.vavr:vavr:0.10.4")
    implementation(libs.micronaut.http.client)
    testImplementation('org.junit.jupiter:junit-jupiter:5.10.0')
}
EOF
printf 'micronautVersion=4.6.2\nkotlinVersion = 1.9.24\norg.gradle.jvmargs=-Xmx2g\nacmeSdkVersion=7.1\n' > "$repo/gradle.properties"
cat > "$repo/gradle/libs.versions.toml" <<'EOF'
[versions]
reactor = "3.6.5"

[libraries]
micronaut-http-client = { module = "io.micronaut:micronaut-http-client" }
reactor-core = { group = "io.projectreactor", name = "reactor-core", version.ref = "reactor" }
kafka = "org.apache.kafka:kafka-clients:3.7.0"
EOF
: > "$repo/AGENTS.md"

out=$("$facts" "$repo" --offline) || no "facts --offline must succeed: $out"
for want in \
  '- Tool: gradle' \
  '- Repo docs: AGENTS.md' \
  '- io.vavr:vavr 0.10.4 | build.gradle.kts:5' \
  '- org.junit.jupiter:junit-jupiter 5.10.0 | build.gradle.kts:7' \
  '- plugin io.micronaut.application 4.4.2 | build.gradle.kts:2' \
  '- property micronautVersion 4.6.2 | gradle.properties:1' \
  '- property kotlinVersion 1.9.24 | gradle.properties:2' \
  '- property acmeSdkVersion 7.1 | gradle.properties:4' \
  '- io.projectreactor:reactor-core 3.6.5 | gradle/libs.versions.toml:6' \
  '- org.apache.kafka:kafka-clients 3.7.0 | gradle/libs.versions.toml:7' \
  '- io.micronaut:micronaut-http-client (from platform/BOM) | gradle/libs.versions.toml:5' \
  '- newest versions: skipped (--offline)' \
  'not resolved; rerun with --resolve'; do
  printf '%s\n' "$out" | grep -Fq -- "$want" || no "facts output missing: $want"
done
if printf '%s\n' "$out" | grep -q 'jvmargs'; then no "facts must ignore non-version properties"; fi

# Newest versions through a fake curl; one coordinate gets no answer.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/curl" <<'EOF'
#!/bin/sh
case "$*" in
  *kafka-clients*) exit 7 ;;
  *a:%22vavr%22*) echo '{"response":{"docs":[{"latestVersion":"0.10.5"}]}}' ;;
  *micronaut-http-client*) echo '{"response":{"docs":[{"latestVersion":"4.10.0"}]}}' ;;
  *reactor-core*) echo '{"response":{"docs":[{"latestVersion":"3.6.5"}]}}' ;;
  *) echo '{"response":{"docs":[]}}' ;;
esac
EOF
chmod +x "$tmp/bin/curl"
out=$(PATH="$tmp/bin:$PATH" "$facts" "$repo") || no "facts online must succeed: $out"
for want in \
  '- io.vavr:vavr 0.10.4 → 0.10.5' \
  '- newest version of property micronautVersion: no Maven coordinate; look it up in the product' \
  '- io.projectreactor:reactor-core 3.6.5 (latest)' \
  'Source: Maven Central search, checked' \
  '- newest version of org.apache.kafka:kafka-clients: Maven Central did not answer' \
  '- newest version of org.junit.jupiter:junit-jupiter: not found on Maven Central'; do
  printf '%s\n' "$out" | grep -Fq -- "$want" || no "facts online output missing: $want"
done

# Unsupported build tool is reported, not hidden.
mkdir -p "$tmp/npm"
printf '{}' > "$tmp/npm/package.json"
out=$("$facts" "$tmp/npm" --offline)
printf '%s\n' "$out" | grep -Fq -- '- build tool for package.json: not supported yet (Gradle only)' ||
  no "facts must report an unsupported build tool under Could not check"

# --resolve without a wrapper is reported.
out=$("$facts" "$repo" --offline --resolve)
printf '%s\n' "$out" | grep -Fq -- '- dependency tree: no ./gradlew in the repo' ||
  no "facts --resolve must report a missing gradlew"

if "$facts" "$repo" --bogus >/dev/null 2>&1; then no "facts must reject unknown flags"; fi

# Stack-neutral: the Discover scripts and skill must not name a specific framework or library.
for f in "$script_dir/discover-facts.sh" "$script_dir/discover-check.sh" \
  "$script_dir/../.github/skills/discover/HELPERS.md"; do
  if grep -n -i -E 'micronaut|spring|kotlin|quarkus|vavr|kafka|reactor|dynatrace|azure' "$f" >/dev/null; then
    no "$(basename "$f") names a specific stack; keep Discover stack-neutral"
  fi
done

[ "$failed" -eq 0 ] || exit 1
echo "discover tests passed"
