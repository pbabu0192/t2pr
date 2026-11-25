#!/bin/sh
# Tests scripts/t2pr (mode, engine, copy-data, kickoff) and scripts/roots.sh in a temp folder.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(dirname "$script_dir")
tmp_root=${TMPDIR:-/tmp}
tmp=$(CDPATH= cd -- "${tmp_root%/}" && pwd -P)/t2pr-modes-$$
trap 'kill "$sleeper" 2>/dev/null || true; rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp"
sleeper=''

T2PR_CONFIG_DIR=$tmp/config T2PR_STATE_DIR=$tmp/state T2PR_ENGINE_DIR=$tmp/engine
GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1
export T2PR_CONFIG_DIR T2PR_STATE_DIR T2PR_ENGINE_DIR GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
unset T2PR_DATA_ROOT T2PR_ENGINE_ROOT T2PR_SESSION 2>/dev/null || true
printf '[user]\n\tname = t\n\temail = t@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1" >&2; fails=$((fails + 1)); }
expect() { # <name> <command...>: command must succeed
  name=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi
}
refuse() { # <name> <text> <command...>: command must fail and print <text>
  name=$1 text=$2; shift 2
  if out=$("$@" 2>&1); then bad "$name (did not fail)"; return; fi
  case $out in *"$text"*) ok "$name" ;; *) bad "$name (output: $out)" ;; esac
}
has() { printf '%s' "$1" | grep -Fq -- "$2"; }
t2pr=$root/scripts/t2pr

# Engine source: the current t2pr working tree, committed in a temp repo.
src=$tmp/src
mkdir -p "$src"
(cd "$root" && git ls-files -co --exclude-standard) | while IFS= read -r f; do
  [ -e "$root/$f" ] || continue
  mkdir -p "$src/$(dirname "$f")"; cp -p "$root/$f" "$src/$f"
done
git -C "$src" init -q && git -C "$src" add -A && git -C "$src" commit -qm engine
sha1=$(git -C "$src" rev-parse HEAD)

# Old workbench: an older t2pr plus client content.
old=$tmp/old
cp -PRp "$src" "$old"
mkdir -p "$old/.github/skills/acme-deploy" "$old/knowledge" "$old/tasks/PROJ-1/svc" "$old/svc-clone"
echo 'name: acme-deploy' > "$old/.github/skills/acme-deploy/SKILL.md"
mkdir -p "$old/.github/skills/acme-deploy/scripts"
printf '#!/bin/sh\ncd "$(dirname "$0")/../../../.." && pwd -P\n' > "$old/.github/skills/acme-deploy/scripts/root.sh"
chmod +x "$old/.github/skills/acme-deploy/scripts/root.sh"
echo 'echo acme' > "$old/scripts/acme-tool.sh"
echo 'old t2pr text' >> "$old/scripts/start-ticket.sh.notes"
echo '# Messaging | client fact' > "$old/knowledge/client-messaging.md"
echo '# Workbench index (client)' > "$old/INDEX.md"
printf '\nRun ./gradlew check before handoff.\nCreate the PR after verification.\n' >> "$old/AGENTS.md"
git -C "$old" add -A && git -C "$old" commit -qm 'client content'
git -C "$old" remote add origin https://example.invalid/old.git
echo 'untracked note' > "$old/notes.txt"
printf 'repos_root: %s\nrepositories:\n  svc:\n    path: svc-clone\n' "$old" > "$old/repositories.local.yaml"
echo 'learned: kafka retries' > "$old/tasks/PROJ-1/learning.md"
old_before=$(cd "$old" && find . -type f | LC_ALL=C sort | xargs cksum)

# t2pr with no arguments: where you are and the next command
out=$("$t2pr" 2>&1) || true
has "$out" 'engine  (not installed)' && has "$out" 't2pr mode old <current workbench path>' &&
  ok "status: fresh setup → next is mode old" || bad "status: fresh ($out)"
out=$("$t2pr" help 2>&1) || true
has "$out" 'Setup (once, in this order)' && has "$out" 't2pr engine ' && ok "help: grouped and short" || bad "help ($out)"
out=$(T2PR_CONFIG_DIR=$tmp/cfg-src T2PR_RC_FILES=$tmp/none "$t2pr" install --yes "$tmp/bin-src" 2>&1) || true
grep -q '^source=.' "$tmp/cfg-src/mode" && has "$out" 'engine source:' && ok "install: records the engine source from the clone" ||
  bad "install: engine source ($out)"

# engine
expect "engine: first install needs --from" sh -c "! '$t2pr' engine $sha1 --yes"
printf 'n\n' | T2PR_ENGINE_DIR=$tmp/engine-declined "$t2pr" engine "$sha1" --from "$src" >/dev/null 2>&1 || true
[ ! -e "$tmp/engine-declined" ] && ok "engine: a declined first install leaves nothing behind" || bad "engine: declined first install left a folder"
expect "engine: install at an approved sha" "$t2pr" engine "$sha1" --from "$src" --yes
engine=$(CDPATH= cd -- "$T2PR_ENGINE_DIR" && pwd)
[ "$(git -C "$engine" rev-parse HEAD)" = "$sha1" ] && ok "engine: checked out at the sha" || bad "engine: checked out at the sha"
refuse "engine: unknown sha refused" "unknown version or commit" "$t2pr" engine deadbeef --yes
refuse "engine: unknown version refused" "unknown version or commit" "$t2pr" engine v9.9.9 --yes
refuse "engine: a branch name is refused" "exact commit sha" "$t2pr" engine main --yes
out=$("$t2pr" engine "$sha1" 2>&1 </dev/null) && has "$out" 'already at' && ok "engine: same version asks nothing" || bad "engine: same version ($out)"

# copy-data
refuse "copy-data: target must not exist" "already exists" "$t2pr" copy-data "$old" "$tmp"
mkdir -p "$T2PR_STATE_DIR/copy.lock.d" && echo "$$" > "$T2PR_STATE_DIR/copy.lock.d/pid" && echo "$old" > "$T2PR_STATE_DIR/copy.lock.d/note"
"$t2pr" mode old "$old" >/dev/null
out=$("$t2pr" 2>&1) || true
has "$out" 't2pr copy-data ' && ok "status: engine installed → next is copy-data" || bad "status: copy-data next ($out)"
refuse "kickoff: old mode waits while a copy runs" "old-mode sessions wait" "$t2pr" kickoff
refuse "copy-data: one copy at a time" "another copy-data" "$t2pr" copy-data "$old" "$tmp/data"
rm -rf "$T2PR_STATE_DIR/copy.lock.d"
refuse "copy-data: data repo inside the old workbench refused" "outside the old workbench" "$t2pr" copy-data "$old" "$old/client-data"
refuse "copy-data: nested target with a new parent refused" "outside the old workbench" "$t2pr" copy-data "$old" "$old/new-parent/client-data"
[ ! -e "$old/client-data" ] && [ ! -e "$old/new-parent" ] && ok "copy-data: nested target writes nothing" || bad "copy-data: nested target writes nothing"
refuse "copy-data: a subfolder of a checkout is refused" "top folder" "$t2pr" copy-data "$old/knowledge" "$tmp/data-sub"

data=$tmp/data
out=$("$t2pr" copy-data --keep 1 "$old" "$data" 2>&1) && ok "copy-data: runs" || { bad "copy-data: runs"; printf '%s\n' "$out" >&2; }
[ "$old_before" = "$(cd "$old" && find . -type f | LC_ALL=C sort | xargs cksum)" ] && ok "copy-data: old workbench unchanged" || bad "copy-data: old workbench unchanged"
[ ! -e "$T2PR_STATE_DIR/copy.lock.d" ] && ok "copy-data: lock released" || bad "copy-data: lock released"
[ -z "$(git -C "$data" remote)" ] && ok "data: no remote" || bad "data: no remote"
[ "$(git -C "$data" rev-list --count HEAD)" -eq 3 ] && ok "data: history copied + split commit" || bad "data: history copied + split commit"
[ ! -e "$data/.github/skills/ticket-workflow" ] && [ ! -e "$data/.github/skills/tracker" ] &&
  ok "data: no t2pr skills" || bad "data: no t2pr skills"
[ "$("$data/.github/skills/acme-deploy/scripts/root.sh")" = "$(cd "$data" && pwd -P)" ] &&
  ok "data: custom skill stays, its relative root is the data repo" || bad "data: custom skill stays, its relative root is the data repo"
[ ! -e "$data/.github/agents/ticket-captain.agent.md" ] && [ ! -e "$data/scripts/start-ticket.sh" ] && [ ! -e "$data/templates/plan.md" ] &&
  ok "data: no t2pr agent, scripts or templates" || bad "data: no t2pr agent, scripts or templates"
[ -f "$data/scripts/acme-tool.sh" ] && ok "data: client-only script kept" || bad "data: client-only script kept"
for f in knowledge/client-messaging.md notes.txt repositories.local.yaml tasks/PROJ-1/learning.md INDEX.md; do
  [ -f "$data/$f" ] || bad "data: kept $f"
done
ok "data: knowledge, untracked, ignored and records kept"
git -C "$data" check-ignore -q tasks/PROJ-1/learning.md && ok "data: tasks/ still not committed" || bad "data: tasks/ still not committed"
grep -qx 'Run ./gradlew check before handoff.' "$data/AGENTS.md" && ! grep -q 'Create the PR after' "$data/AGENTS.md" &&
  ! grep -q '^## Human gates' "$data/AGENTS.md" && grep -q 'follow the engine' "$data/AGENTS.md" &&
  ok "data: AGENTS.md has only the picked client rule" || bad "data: AGENTS.md has only the picked client rule"
[ ! -e "$engine/.github/skills/acme-deploy" ] && ok "engine: no custom skill copied in" || bad "engine: no custom skill copied in"
[ -z "$(git -C "$engine" status --porcelain)" ] && ok "engine: git sees no change" || bad "engine: git sees no change"
grep -qx "data=$data" "$T2PR_CONFIG_DIR/mode" && ok "copy-data: records the data repo" || bad "copy-data: records the data repo"

# copy-data with a running session on the old workbench: a warning, not a stop
mkdir -p "$tmp/fakebin" && printf '#!/bin/sh\nsleep 30\n' > "$tmp/fakebin/copilot" && chmod +x "$tmp/fakebin/copilot"
"$tmp/fakebin/copilot" -C "$tmp/svc-repo" --add-dir "$old" -i "Workbench checkout: $old. Handle PROJ-77. Start" &
fake=$!
cp "$T2PR_CONFIG_DIR/mode" "$tmp/mode.saved-run"
out=$("$t2pr" copy-data --keep none "$old" "$tmp/data-run" 2>&1) && has "$out" '1 running session uses the old workbench' &&
  has "$out" "pid $fake in svc-repo (PROJ-77)" && has "$out" 'finish those tickets in old mode' && [ -d "$tmp/data-run/.git" ] &&
  ok "copy-data: a running session is a warning, not a stop" || bad "copy-data: running session ($out)"
kill "$fake" 2>/dev/null; wait "$fake" 2>/dev/null || true
cp "$tmp/mode.saved-run" "$T2PR_CONFIG_DIR/mode"; rm -rf "$tmp/data-run"

# copy-data from a git worktree (the old workbench can be one)
git -C "$old" worktree add -q -b client-wt "$tmp/old-wt"
echo 'worktree-only page' > "$tmp/old-wt/knowledge/wt-page.md"
git -C "$tmp/old-wt" add -A && git -C "$tmp/old-wt" commit -qm 'wt page'
echo 'wt untracked' > "$tmp/old-wt/wt-notes.txt"
cp "$T2PR_CONFIG_DIR/mode" "$tmp/mode.saved"
out=$("$t2pr" copy-data --keep none "$tmp/old-wt" "$tmp/data-wt" 2>&1) && ok "copy-data: worktree source runs" || { bad "copy-data: worktree source runs"; printf '%s\n' "$out" >&2; }
[ -d "$tmp/data-wt/.git" ] && [ "$(git -C "$tmp/data-wt" rev-parse --abbrev-ref HEAD)" = client-wt ] &&
  [ -f "$tmp/data-wt/knowledge/wt-page.md" ] && [ -f "$tmp/data-wt/wt-notes.txt" ] &&
  git -C "$tmp/data-wt" rev-parse -q --verify refs/heads/main >/dev/null &&
  ok "data from worktree: own .git, same branch, all branches, worktree files" || bad "data from worktree: own .git, same branch, all branches, worktree files"
[ -z "$(git -C "$tmp/data-wt" remote)" ] && [ ! -e "$tmp/data-wt/.git/objects/info/alternates" ] &&
  [ -z "$(git -C "$tmp/data-wt" status --porcelain)" ] &&
  ok "data from worktree: no remote, own objects, clean after split commit" || bad "data from worktree: no remote, own objects, clean"
rm -rf "$tmp/data-wt"
cp "$tmp/mode.saved" "$T2PR_CONFIG_DIR/mode"

# mode
"$t2pr" mode new >/dev/null && grep -qx 'mode=new' "$T2PR_CONFIG_DIR/mode" && ok "mode new" || bad "mode new"
printf '\n' | "$t2pr" mode >/dev/null && grep -qx 'mode=new' "$T2PR_CONFIG_DIR/mode" && ok "mode menu: Enter keeps" || bad "mode menu: Enter keeps"
printf '1\n' | "$t2pr" mode >/dev/null && grep -qx 'mode=old' "$T2PR_CONFIG_DIR/mode" && ok "mode menu: 1 = old" || bad "mode menu: 1 = old"
printf '2\n' | "$t2pr" mode >/dev/null && grep -qx 'mode=new' "$T2PR_CONFIG_DIR/mode" && ok "mode menu: 2 = new" || bad "mode menu: 2 = new"

out=$(COPILOT_HOME=$tmp/copilot "$t2pr" 2>&1) || true
has "$out" 't2pr doctor' && ok "status: no guard hook → next is t2pr doctor" || bad "status: hook next ($out)"
mkdir -p "$tmp/copilot/hooks" && printf '{"bash": "python3 %s/scripts/guard.py"}\n' "$engine" > "$tmp/copilot/hooks/t2pr-guard.json"
out=$(COPILOT_HOME=$tmp/copilot "$t2pr" 2>&1) || true
has "$out" 'Ready' && ok "status: all set → ready" || bad "status: ready ($out)"

# kickoff in new mode: engine code, data records
mkdir -p "$data/svc-clone"
printf 'repos_root: %s\nrepositories:\n  svc:\n    path: svc-clone\n' "$data" > "$data/repositories.local.yaml"
out=$(COPILOT_BIN=echo "$t2pr" kickoff PROJ-2 svc 2>&1) || true
has "$out" "--add-dir $data" && has "$out" "--add-dir $engine" && ok "kickoff new: adds data and engine" || bad "kickoff new: adds data and engine ($out)"
has "$out" "Workbench checkout: $data. t2pr engine: $engine." && ok "kickoff new: prompt gives both paths" || bad "kickoff new: prompt gives both paths"
grep -l "T2PR_TASK_DIR=$data/tasks/PROJ-2/svc" "$T2PR_STATE_DIR"/sessions/* >/dev/null 2>&1 &&
  grep -l "T2PR_DATA_ROOT=$data" "$T2PR_STATE_DIR"/sessions/* >/dev/null 2>&1 &&
  ok "kickoff new: marker has task dir and data root" || bad "kickoff new: marker has task dir and data root"
out=$(COPILOT_BIN=echo "$t2pr" kickoff -x "idea" 2>&1) || true
has "$out" "-C $data" && ok "kickoff new: ideas start in the data repo" || bad "kickoff new: ideas start in the data repo"

# t2pr install: kickoff and prsum commands, old aliases commented out
printf 'export X=1\nalias kickoff="/old/scripts/start-ticket.sh"\n  alias prsum=/old/scripts/pr-explain.sh\nalias kk=ls\n' > "$tmp/zshrc"
out=$(T2PR_RC_FILES=$tmp/zshrc "$t2pr" install --yes "$tmp/bin" 2>&1) || true
[ -x "$tmp/bin/t2pr" ] && [ "$(readlink "$tmp/bin/kickoff")" = t2pr ] && [ "$(readlink "$tmp/bin/prsum")" = t2pr ] &&
  ok "install: t2pr, kickoff and prsum in the bin folder" || bad "install: commands ($out)"
[ "$(readlink "$tmp/bin/t2pr")" = "$engine/scripts/t2pr" ] && ok "install: t2pr is a link to the engine, not a copy" ||
  bad "install: t2pr link ($(readlink "$tmp/bin/t2pr"))"
grep -q '^# t2pr install: alias kickoff=' "$tmp/zshrc" && grep -q '^# t2pr install:   alias prsum=' "$tmp/zshrc" &&
  grep -qx 'alias kk=ls' "$tmp/zshrc" && grep -qx 'export X=1' "$tmp/zshrc" && [ -f "$tmp/zshrc.t2pr-bak" ] &&
  has "$out" 'line 2' && has "$out" 'kickoff → /old/scripts/start-ticket.sh' &&
  ok "install: old aliases listed by line, commented out, rest kept, backup made" || bad "install: aliases ($(cat "$tmp/zshrc"))"
out=$(COPILOT_BIN=echo "$tmp/bin/kickoff" PROJ-6 svc 2>&1) || true
has "$out" "Workbench checkout: $data. t2pr engine: $engine." && ok "install: kickoff command runs the current mode" || bad "install: kickoff command ($out)"
out=$(T2PR_RC_FILES=$tmp/zshrc "$t2pr" install "$tmp/bin" < /dev/null 2>&1) || true
! has "$out" 'Old aliases' && ok "install: a second run finds no aliases" || bad "install: second run ($out)"

# kickoff in old mode: old workbench, unchanged behaviour
"$t2pr" mode old >/dev/null
out=$(T2PR_DATA_ROOT=$data COPILOT_BIN=echo "$t2pr" kickoff PROJ-3 svc 2>&1) || true
has "$out" "Workbench checkout: $old. Handle" && ! has "$out" "t2pr engine:" && ok "kickoff old: old workbench, old prompt, ignores outer roots" || bad "kickoff old ($out)"

# scripts in the engine find the data root
T2PR_DATA_ROOT=$data "$engine/scripts/init-task.sh" PROJ-4 svc 'title' >/dev/null 2>&1 &&
  [ -f "$data/tasks/PROJ-4/svc/status.yaml" ] && [ ! -e "$engine/tasks/PROJ-4" ] &&
  ok "init-task: writes to the data root with engine templates" || bad "init-task: writes to the data root with engine templates"
out=$(T2PR_DATA_ROOT=$data "$engine/scripts/learnings.sh" kafka 2>&1)
has "$out" 'kafka retries' && ok "learnings: searches the data root" || bad "learnings: searches the data root ($out)"
out=$("$engine/scripts/learnings.sh" kafka 2>&1)
! has "$out" 'kafka retries' && ok "learnings: old mode, no env → engine folder" || bad "learnings: old mode, no env → engine folder"
out=$(sh -c 'printf "T2PR_SESSION=1\nT2PR_ENGINE_ROOT=%s\nT2PR_DATA_ROOT=%s\n" "$1" "$2" > "$3/sessions/$$"; "$1/scripts/learnings.sh" kafka' _ "$engine" "$data" "$T2PR_STATE_DIR" 2>&1)
has "$out" 'kafka retries' && ok "roots: session marker on a parent pid" || bad "roots: session marker on a parent pid ($out)"
"$t2pr" mode new >/dev/null
out=$("$engine/scripts/learnings.sh" kafka 2>&1)
has "$out" 'kafka retries' && ok "roots: mode file, script run by hand in the engine" || bad "roots: mode file"
out=$("$root/scripts/learnings.sh" kafka 2>&1)
! has "$out" 'kafka retries' && ok "roots: another checkout ignores the mode file" || bad "roots: another checkout ignores the mode file"
out=$(T2PR_DATA_ROOT=$data "$engine/scripts/status.sh" 2>&1) || true
has "$out" 'PROJ-4' && ok "status: lists data-root tasks" || bad "status: lists data-root tasks"

# engine lock: a launch waits for an update; an update waits for a launch
sleep 30 & sleeper=$!
mkdir -p "$T2PR_STATE_DIR/engine.lock.d" && echo "$sleeper" > "$T2PR_STATE_DIR/engine.lock.d/pid"
refuse "engine update: refused while a launch holds the lock" "a session is starting" "$t2pr" engine "$sha1" --yes
"$t2pr" mode new >/dev/null
refuse "kickoff new: refused while an update holds the lock" "an engine update runs" env T2PR_LOCK_WAIT=0 COPILOT_BIN=echo "$t2pr" kickoff PROJ-5 svc
echo 99999999 > "$T2PR_STATE_DIR/engine.lock.d/pid"
out=$(COPILOT_BIN=echo "$t2pr" kickoff PROJ-5 svc 2>&1) && [ ! -e "$T2PR_STATE_DIR/engine.lock.d" ] &&
  ok "engine lock: a stale lock is removed" || bad "engine lock: a stale lock is removed ($out)"

# engine update
printf 'T2PR_SESSION=1\nT2PR_SCOPE=kickoff\nT2PR_TASK_DIR=x\nT2PR_ENGINE_ROOT=%s\n' "$engine" > "$T2PR_STATE_DIR/sessions/$sleeper"
refuse "engine update: refused while a session runs" "sessions run on this engine" "$t2pr" engine "$sha1" --yes
kill "$sleeper" 2>/dev/null; wait "$sleeper" 2>/dev/null || true
echo change >> "$src/README.md" && git -C "$src" commit -qam 'docs: change'
sha2=$(git -C "$src" rev-parse HEAD)
expect "engine update: to a new approved sha" "$t2pr" engine "$sha2" --yes
[ "$(git -C "$engine" rev-parse HEAD)" = "$sha2" ] && [ -f "$data/.github/skills/acme-deploy/SKILL.md" ] &&
  ok "engine update: custom skill untouched" || bad "engine update: custom skill untouched"
# releases: tags, update, version
git -C "$src" tag v1.0.0 "$sha2"
out=$("$t2pr" update --yes 2>&1) && has "$out" 'up to date: v1.0.0' && ok "update: up to date at the newest release" || bad "update: up to date ($out)"
echo feature >> "$src/README.md" && git -C "$src" commit -qam 'feat: new thing' && git -C "$src" tag v1.1.0
echo drop >> "$src/README.md" && git -C "$src" commit -qam 'feat!: drop the old layout' && git -C "$src" tag v2.0.0
out=$("$t2pr" update v1.1.0 </dev/null 2>&1) || true
[ "$(git -C "$engine" rev-parse HEAD)" = "$(git -C "$src" rev-parse v1.1.0)" ] && ! has "$out" '•' && ! has "$out" '❓' &&
  ok "update vX.Y.Z: installs that version, no questions, no change list" || bad "update to a version ($out)"
out=$("$t2pr" update </dev/null 2>&1) || true
[ "$(git -C "$engine" rev-parse HEAD)" = "$(git -C "$src" rev-parse v2.0.0)" ] && has "$out" 'major release' &&
  ok "update: installs the newest release; a major one gets one warning line" || bad "update: newest release ($out)"
has "$out" '📝 New: drop the old layout.' && [ "$(printf '%s\n' "$out" | grep -c '•')" -eq 0 ] &&
  ok "update: a short New/Fixed summary from the release titles, no change list" || bad "update summary ($out)"
refuse "update: an unknown version is refused" "there is no release v9.9.9" "$t2pr" update v9.9.9
out=$("$t2pr" version 2>&1)
has "$out" 'v2.0.0 (' && ok "version: shows the release tag" || bad "version: shows the release tag ($out)"
[ "$(printf '%s\n' "$out" | grep -c "$(basename "$data")")" -eq 1 ] && ok "version: each folder shown once" || bad "version: folder repeated ($out)"
expect "engine: a release tag is accepted" "$t2pr" engine v1.1.0 --yes
"$t2pr" engine --yes >/dev/null 2>&1 && [ "$(git -C "$engine" rev-parse HEAD)" = "$(git -C "$src" rev-parse v2.0.0)" ] &&
  ok "engine: no version → the newest release" || bad "engine: no version → newest"
"$t2pr" engine v1.1.0 --yes >/dev/null 2>&1
grep -q '^engine_version=v1.1.0 (' "$T2PR_CONFIG_DIR/mode" &&
  ok "engine: records the version" || bad "engine: records the version"

# update while sessions wait at a question: the owner confirms, then /restart
echo fix >> "$src/README.md" && git -C "$src" commit -qam 'fix: small' && git -C "$src" tag v1.2.0
T2PR_IDLE_SAMPLE=1; export T2PR_IDLE_SAMPLE
sh -c 'while :; do :; done' & s1=$!   # a session at work uses CPU
task=$T2PR_STATE_DIR/task-a && mkdir -p "$task"
printf 'T2PR_SESSION=1\nT2PR_SCOPE=kickoff\nT2PR_TASK_DIR=%s\nT2PR_ENGINE_ROOT=%s\n' "$task" "$engine" > "$T2PR_STATE_DIR/sessions/$s1"
printf 'phase: intake\nstate: in_progress\n' > "$task/status.yaml"
out=$(printf 'y\n' | T2PR_INTERACTIVE=1 "$t2pr" update v1.2.0 2>&1) && bad "update: must refuse a working session" ||
  { has "$out" 'wait until each one asks you a question' && has "$out" '· in_progress' && ok "update: a session at work (in_progress) blocks it, no question" || bad "update in_progress ($out)"; }
sleep 30 & s2=$!
task2=$T2PR_STATE_DIR/task-b && mkdir -p "$task2"
printf 'T2PR_SESSION=1\nT2PR_SCOPE=kickoff\nT2PR_TASK_DIR=%s\nT2PR_ENGINE_ROOT=%s\n' "$task2" "$engine" > "$T2PR_STATE_DIR/sessions/$s2"
printf 'phase: plan\nstate: "waiting_human"\n' > "$task2/status.yaml"
out=$(printf 'y\n' | T2PR_INTERACTIVE=1 "$t2pr" update v1.2.0 2>&1) && bad "update: must refuse a working session" ||
  { has "$out" "pid $s1" && ! has "$out" "pid $s2" && has "$out" '1 open session(s) can stay open' &&
    ok "update: names only the session at work; the others may stay open" || bad "update names working ($out)"; }
kill "$s2" 2>/dev/null; wait "$s2" 2>/dev/null || true
rm -f "$T2PR_STATE_DIR/sessions/$s2"
printf 'phase: plan\nstate: in_progress\n' > "$task2/status.yaml"
sleep 30 & s2=$!   # in_progress in status.yaml, but no CPU: the session is idle
printf 'T2PR_SESSION=1\nT2PR_SCOPE=kickoff\nT2PR_TASK_DIR=%s\nT2PR_ENGINE_ROOT=%s\n' "$task2" "$engine" > "$T2PR_STATE_DIR/sessions/$s2"
kill "$s1"; wait "$s1" 2>/dev/null || true
out=$(printf 'n\n' | T2PR_INTERACTIVE=1 "$t2pr" update v1.2.0 2>&1) || true
has "$out" "pid $s2" && has "$out" '· in_progress, idle' && has "$out" 'Is each one waiting' &&
  ok "update: an in_progress session that uses no CPU counts as idle; the owner is asked" || bad "update idle in_progress ($out)"
kill "$s2" 2>/dev/null; wait "$s2" 2>/dev/null || true
rm -f "$T2PR_STATE_DIR/sessions/$s2"
sh -c 'while :; do :; done' & s1=$!
printf 'T2PR_SESSION=1\nT2PR_SCOPE=kickoff\nT2PR_TASK_DIR=%s\nT2PR_ENGINE_ROOT=%s\n' "$task" "$engine" > "$T2PR_STATE_DIR/sessions/$s1"
printf 'phase: intake\nstate: "waiting_human"\n' > "$task/status.yaml"
out=$(printf 'n\n' | T2PR_INTERACTIVE=1 "$t2pr" update v1.2.0 2>&1) && bad "update: a no must refuse" ||
  { has "$out" '· waiting_human' && [ "$(git -C "$engine" rev-parse HEAD)" = "$(git -C "$src" rev-parse v1.1.0)" ] && ok "update: the owner says no → nothing changes" || bad "update no ($out)"; }
out=$("$t2pr" update v1.2.0 </dev/null 2>&1) && bad "update: no terminal must refuse" || ok "update: no terminal to ask → refused"
out=$(printf 'y\n' | T2PR_INTERACTIVE=1 "$t2pr" update v1.2.0 2>&1) &&
  [ "$(git -C "$engine" rev-parse HEAD)" = "$(git -C "$src" rev-parse v1.2.0)" ] && has "$out" 'type /restart' &&
  ok "update: sessions waiting at a question → installs, then says /restart" || bad "update waiting ($out)"
out=$(printf 'y\n' | T2PR_INTERACTIVE=1 "$t2pr" update v2.0.0 2>&1) && bad "update: a major release must refuse" ||
  { has "$out" 'stop them or wait' && ok "update: a major release never runs under open sessions" || bad "update major ($out)"; }
kill "$s1" 2>/dev/null; wait "$s1" 2>/dev/null || true

mkdir -p "$src/.github/skills/acme-deploy" && echo x > "$src/.github/skills/acme-deploy/SKILL.md"
git -C "$src" add -A && git -C "$src" commit -qm 'feat: clash'
refuse "engine update: stops on a skill name clash" "same as your custom skill" "$t2pr" engine "$(git -C "$src" rev-parse HEAD)" --yes
# the installed t2pr command (a copy) follows the engine
mkdir -p "$tmp/bin2" && { cat "$t2pr"; echo '# an older copy'; } > "$tmp/bin2/t2pr" && chmod +x "$tmp/bin2/t2pr"
out=$("$tmp/bin2/t2pr" engine v2.0.0 --yes 2>&1) || true
[ "$(readlink "$tmp/bin2/t2pr")" = "$engine/scripts/t2pr" ] && has "$out" 't2pr command now follows the engine' &&
  ok "old installed copy: turns itself into the link to the engine" || bad "old copy → link ($out)"
mkdir -p "$tmp/bin3" && cp "$tmp/bin2/t2pr" "$tmp/bin3/t2pr.real" 2>/dev/null; cat "$t2pr" > "$tmp/bin3/t2pr" && chmod +x "$tmp/bin3/t2pr" && ln -sfn t2pr "$tmp/bin3/kickoff"
out=$("$tmp/bin3/t2pr" version 2>&1) || true
[ -L "$tmp/bin3/t2pr" ] && has "$out" 'engine ' && ok "old installed copy: any command repairs it, then runs" || bad "old copy, any command ($out)"
[ -f "$t2pr" ] && [ ! -L "$t2pr" ] && ok "a checkout's own scripts/t2pr is never replaced" || bad "checkout script was replaced"
out=$("$t2pr" doctorx 2>&1) || true
has "$out" 'unknown command: doctorx' && ok "unknown command: says so before the help" || bad "unknown command ($out)"
"$t2pr" engine v1.1.0 --yes >/dev/null 2>&1
echo dirty > "$engine/README.md"
refuse "engine update: refused with local changes" "local changes" "$t2pr" engine "$sha2" --yes
git -C "$engine" checkout -q -- README.md

[ "$fails" -eq 0 ] || { echo "$fails mode test(s) failed" >&2; exit 1; }
echo "all mode tests passed"
