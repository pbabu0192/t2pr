#!/bin/sh
# Tests the one-line installer (install.sh at the repo root), piped into sh as users run it.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-install-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp"

T2PR_CONFIG_DIR=$tmp/config T2PR_STATE_DIR=$tmp/state T2PR_ENGINE_DIR=$tmp/engine T2PR_BIN_DIR=$tmp/bin
T2PR_RC_FILES=$tmp/zshrc T2PR_YES=1 GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1
export T2PR_CONFIG_DIR T2PR_STATE_DIR T2PR_ENGINE_DIR T2PR_BIN_DIR T2PR_RC_FILES T2PR_YES GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
unset T2PR_DATA_ROOT T2PR_ENGINE_ROOT 2>/dev/null || true
printf '[user]\n\tname = t\n\temail = t@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }
has() { printf '%s' "$1" | grep -Fq -- "$2"; }

# Source: the current working tree with releases; v1.10.0 must beat v1.9.0 (number order, not text).
src=$tmp/src
mkdir -p "$src"
(cd "$root" && git ls-files -co --exclude-standard) | while IFS= read -r f; do
  [ -e "$root/$f" ] || continue
  mkdir -p "$src/$(dirname "$f")"; cp -p "$root/$f" "$src/$f"
done
git -C "$src" init -q && git -C "$src" add -A && git -C "$src" commit -qm one && git -C "$src" tag v1.9.0
echo x >> "$src/README.md" && git -C "$src" commit -qam two && git -C "$src" tag v1.10.0
echo y >> "$src/README.md" && git -C "$src" commit -qam 'not released'
printf "alias kickoff='/old/scripts/start-ticket.sh'\n" > "$tmp/zshrc"
export T2PR_SOURCE=$src

out=$(sh < "$root/install.sh" 2>&1) && ok "installer: runs piped into sh" || { bad "installer: runs"; printf '%s\n' "$out" >&2; }
[ "$(git -C "$tmp/engine" rev-parse HEAD)" = "$(git -C "$src" rev-parse v1.10.0)" ] &&
  ok "installer: newest release by number (v1.10.0 > v1.9.0), not the unreleased head" || bad "installer: newest release"
[ "$(git -C "$tmp/engine" remote get-url origin)" = "$src" ] && [ ! -e "$tmp/engine-2" ] && ok "installer: one clone, origin = source" || bad "installer: one clone"
[ -x "$tmp/bin/t2pr" ] && [ "$(readlink "$tmp/bin/kickoff")" = t2pr ] && [ "$(readlink "$tmp/bin/prsum")" = t2pr ] &&
  ok "installer: t2pr, kickoff, prsum on the bin folder" || bad "installer: commands"
[ "$(readlink "$tmp/bin/t2pr")" = "$(CDPATH= cd -- "$tmp/engine" && pwd)/scripts/t2pr" ] &&
  ok "installer: t2pr links to the engine (an update updates the command)" || bad "installer: link ($(readlink "$tmp/bin/t2pr"))"
grep -q "^engine=$tmp/engine$" "$tmp/config/mode" && grep -q "^source=$src$" "$tmp/config/mode" && grep -q '^engine_version=v1.10.0 ' "$tmp/config/mode" &&
  ok "installer: engine, version and source recorded" || bad "installer: config ($(cat "$tmp/config/mode" 2>/dev/null))"
grep -q '^# t2pr install: alias kickoff=' "$tmp/zshrc" && ok "installer: old alias commented out" || bad "installer: old alias"
has "$out" 't2pr mode old <current workbench path>' && ok "installer: ends with the next step" || bad "installer: next step ($out)"

out=$(sh < "$root/install.sh" 2>&1) && has "$out" 'engine already installed' && [ "$(git -C "$tmp/engine" rev-parse HEAD)" = "$(git -C "$src" rev-parse v1.10.0)" ] &&
  ok "installer: a second run changes nothing" || bad "installer: second run ($out)"

# An incomplete engine (git folder, no files) from an install that stopped is repaired.
git clone -q --no-checkout "$src" "$tmp/engine-half"
out=$(T2PR_ENGINE_DIR=$tmp/engine-half T2PR_CONFIG_DIR=$tmp/config-half sh < "$root/install.sh" 2>&1) &&
  has "$out" 'incomplete' && [ -x "$tmp/engine-half/scripts/t2pr" ] &&
  [ "$(git -C "$tmp/engine-half" rev-parse HEAD)" = "$(git -C "$src" rev-parse v1.10.0)" ] &&
  ok "installer: repairs an incomplete engine folder" || bad "installer: repair ($out)"
mkdir -p "$tmp/not-engine" && echo keep > "$tmp/not-engine/file"
out=$(T2PR_ENGINE_DIR=$tmp/not-engine sh < "$root/install.sh" 2>&1) && bad "installer: foreign folder must fail" ||
  { has "$out" 'is not a t2pr engine' && [ -f "$tmp/not-engine/file" ] && ok "installer: leaves a foreign folder alone" || bad "installer: foreign folder ($out)"; }

out=$(T2PR_SOURCE=$tmp/missing T2PR_ENGINE_DIR=$tmp/engine-x sh < "$root/install.sh" 2>&1) && bad "installer: bad source must fail" ||
  { has "$out" 'cannot read' && ok "installer: unreadable source → clear error" || bad "installer: bad source ($out)"; }

[ "$fails" -eq 0 ] || { echo "$fails install test(s) failed" >&2; exit 1; }
echo "all install tests passed"
