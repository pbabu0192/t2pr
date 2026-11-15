#!/bin/sh
# Tests scripts/drift.py (t2pr drift) on a fixture data repo and two git repos.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-drift-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/repos/svc-a/src" "$tmp/repos/svc-b/src" "$tmp/data/knowledge" "$tmp/data/external"
GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1; export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
printf '[user]\n\tname = t\n\temail = t@example.invalid\n' > "$GIT_CONFIG_GLOBAL"

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }
has() { printf '%s' "$1" | grep -Fq -- "$2"; }

# svc-a: application.yml (topic moved down 5 lines; retry value changed), Client.java
{ i=1; while [ $i -le 30 ]; do echo "key$i: v$i"; i=$((i+1)); done; } > "$tmp/repos/svc-a/src/application.yml"
sed -i.bak '12s/.*/  limit: 9/' "$tmp/repos/svc-a/src/application.yml"              # changed: was retryLimit
sed -i.bak '20s/.*/  topic: orders.created/' "$tmp/repos/svc-a/src/application.yml" # moved: cited at 15
rm "$tmp/repos/svc-a/src/application.yml.bak"
printf 'class Client {\n  void send() {}\n  int timeoutMs = 3000;\n}\n' > "$tmp/repos/svc-a/src/Client.java"
printf 'line1\r\nline2\r\n' > "$tmp/repos/svc-a/src/crlf.txt"
printf 'shared: true\n' > "$tmp/repos/svc-a/README.md"
printf 'topic=orders.created.v2\nx\n' > "$tmp/repos/svc-a/src/topics.properties"
printf 'a\nb\n' > "$tmp/repos/svc-a/src/two.txt"
printf 'shared: true\n' > "$tmp/repos/svc-b/README.md"
for r in svc-a svc-b; do git -C "$tmp/repos/$r" init -q && git -C "$tmp/repos/$r" add -A && git -C "$tmp/repos/$r" commit -qm init; done
printf 'repos_root: "%s"  # quoted\nrepositories:\n  svc-a:\n    path: "svc-a"\n  svc-b:\n    path: '"'"'svc-b'"'"'\n  svc-gone:\n    path: svc-gone\n' "$tmp/repos" > "$tmp/data/repositories.local.yaml"

cat > "$tmp/data/knowledge/messaging.md" <<'EOF'
# Messaging
- Timeout is `timeoutMs` | src/Client.java:3 [fact] (checked 2026-11-01)
- Publishes `orders.created` | src/application.yml:15 [fact] (checked 2026-11-01)
- Retries via `retryLimit` | src/application.yml:L12 [fact] (checked 2026-11-01)
- Send method exists | src/Client.java:2 [fact] (checked 2026-11-01)
- Old client | src/OldClient.java:4 [fact] (checked 2026-11-01)
- Past the end | src/Client.java:99 [fact] (checked 2026-11-01)
- Shared flag (svc-b) | README.md:1 [fact] (checked 2026-11-01)
- Shared flag, no repo named | README.md:1 [fact] (checked 2026-11-01)
- Escape | ../../etc/passwd:1 [fact]
- See https://example.com/docs/page.html:10 and localhost:8080 at 12:30
- CRLF file | src/crlf.txt:2 [fact]
- Topic is `orders.created` | src/topics.properties:1 [fact]
- Range past end | src/two.txt:1-5 [fact]
- Windows | src\\app.yml:3 [fact]
- Wrong case | src/CLIENT.java:1 [fact]
- From svc-gone (svc-gone) | src/x.java:1 [fact]
- Mentions svc-b in the fact but cites svc-a | src/Client.java:3 `timeoutMs` [fact]
- Dot path | ./src/Client.java:3 `timeoutMs` [fact]
- Field before a dot | src/Client.java:2 `send` [fact]
```
- inside a fence | src/application.yml:1
```
EOF
cat > "$tmp/data/external/partner.md" <<'EOF'
| Fact | Value | Citation |
|---|---|---|
| Timeout | `timeoutMs` | `src/Client.java:L3` |
| Placeholder | `x` | `<file>:L<n>` |
EOF
before=$(cd "$tmp" && find data repos -type f -not -path '*/.git/*' | LC_ALL=C sort | xargs cksum)

out=$(python3 -I "$root/scripts/drift.py" "$tmp/data" 2>&1); rc=$?
[ "$rc" -eq 0 ] && ok "drift: exit 0 for a report" || bad "drift: exit code $rc"
has "$out" '~ line 3: Publishes `orders.created`' && has "$out" 'moved to line 20' && ok "moved snippet → ~ with the new line" || bad "moved ($out)"
has "$out" '✗ line 4: Retries via `retryLimit`' && has "$out" 'line 12 now: limit: 9' && ok "changed (:L12 form) → ✗ with the current line" || bad "changed ($out)"
has "$out" '? line 6: Old client' && has "$out" 'it may be in svc-gone' && ok "file in no repo here, a registered repo missing → ? (may be there)" || bad "file gone ($out)"
has "$out" 'line 99 past end (file has 4 lines)' && ok "line past the end → ✗" || bad "past end ($out)"
has "$out" '? line 9: Shared flag, no repo named' && has "$out" 'ambiguous: svc-a, svc-b' && ok "same file in two repos, none named → ? ambiguous" || bad "ambiguous ($out)"
! has "$out" 'line 8: Shared flag (svc-b)' && ok "repo named on the line wins" || bad "named repo ($out)"
has "$out" 'unsafe path' && ok "../ path is not read" || bad "unsafe path ($out)"
! has "$out" 'example.com' && ! has "$out" '8080' && ! has "$out" 'inside a fence' && ! has "$out" '<file>' &&
  ok "URLs, host:port, times, code fences and <placeholders> are not sources" || bad "ignored forms ($out)"
has "$out" 'messaging.md' && has "$out" '✓ 4 still true · 3 exist, not compared' && ok "counts: snippet ✓ vs exists-not-compared kept apart (CRLF read)" || bad "counts ($out)"
has "$out" 'external/partner.md' && has "$out" '✓ 1 still true' && ok "table row with a Citation cell (:L3)" || bad "table row ($out)"
has "$out" 'repo svc-gone is not on this machine' && ok "a registered repo missing on disk: one warning" || bad "missing repo ($out)"
has "$out" "line 13: Topic is \`orders.created\`" && has "$out" 'line 1 now: topic=orders.created.v2' && ok "token match: orders.created is not orders.created.v2" || bad "token match ($out)"
has "$out" 'line 5 past end (file has 2 lines)' && ok "a range checks its end line" || bad "range ($out)"
! has "$out" 'app.yml:3' && ok "Windows paths are not sources" || bad "windows ($out)"
has "$out" 'line 16: Wrong case' && ok "file case must match exactly" || bad "case ($out)"
has "$out" 'repo svc-gone is not on this machine: not checked' && ok "a source in a missing repo is ? (not checked), not ✗" || bad "missing repo source ($out)"
! has "$out" 'line 18:' && ok "a repo named only in the fact text does not win over the repo with the file" || bad "named in fact ($out)"
! has "$out" 'line 19:' && ok "./ paths resolve" || bad "dot path ($out)"
! has "$out" 'line 20:' && ok "a snippet followed by .field still matches (send → send()...)" || bad "boundary ($out)"
mkdir -p "$tmp/solo/knowledge" && printf 'repos_root: %s\nrepositories:\n  svc-a:\n    path: svc-a\n' "$tmp/repos" > "$tmp/solo/repositories.local.yaml"
printf -- '- Old client | src/OldClient.java:4\n' > "$tmp/solo/knowledge/a.md"
o2=$(python3 -I "$root/scripts/drift.py" "$tmp/solo" 2>&1) && has "$o2" '✗ line 1: Old client' && has "$o2" 'file not found in any registered repo' &&
  ok "file in no registered repo (all present) → ✗" || bad "file gone, all present ($o2)"
has "$out" 'have no `snippet`' && has "$out" 'sources not checked' && ! has "$out" '🎉' && ok "footer: no 🎉 while lines are unchecked; says what was not compared" || bad "footer ($out)"
[ "$before" = "$(cd "$tmp" && find data repos -type f -not -path '*/.git/*' | LC_ALL=C sort | xargs cksum)" ] &&
  [ -z "$(git -C "$tmp/repos/svc-a" status --porcelain)" ] && ok "read-only: no file changed" || bad "read-only"

out=$(python3 -I "$root/scripts/drift.py" "$tmp/data" external/partner.md 2>&1) && has "$out" '1 pages with sources' &&
  ! has "$out" 'messaging.md' && ok "one page by name" || bad "one page ($out)"
set +e; out=$(python3 -I "$root/scripts/drift.py" "$tmp/data" ../outside.md 2>&1); rc=$?; set -e
[ "$rc" -eq 2 ] && has "$out" 'not a page in the data repo' && ok "a page outside the data repo → exit 2" || bad "outside page ($rc $out)"
mkdir -p "$tmp/empty/knowledge" && echo '# nothing cited' > "$tmp/empty/knowledge/a.md" && cp "$tmp/data/repositories.local.yaml" "$tmp/empty/"
out=$(python3 -I "$root/scripts/drift.py" "$tmp/empty" 2>&1) && has "$out" 'no cited sources' && ok "no sources → says so, exit 0" || bad "no sources ($out)"
mkdir -p "$tmp/noreg"
out=$(python3 -I "$root/scripts/drift.py" "$tmp/noreg" 2>&1) && has "$out" 'no repositories.local.yaml' && ok "no registry → clear message, exit 0" || bad "no registry ($out)"
out=$(T2PR_DATA_ROOT=$tmp/data T2PR_STATE_DIR=$tmp/state T2PR_CONFIG_DIR=$tmp/cfg sh "$root/scripts/drift.sh" 2>&1) && has "$out" '🔎 t2pr drift' &&
  ok "drift.sh finds the data root" || bad "drift.sh ($out)"

[ "$fails" -eq 0 ] || { echo "$fails drift test(s) failed" >&2; exit 1; }
echo "all drift tests passed"
