#!/bin/sh
set -eu

# Behaviour tests for scripts/statusline.py and scripts/recap.py. Run by check.sh; runs alone too.
# usage: test-statusline.sh

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sl=$script_dir/statusline.py
tmp_root=${TMPDIR:-/tmp}
tmp=${tmp_root%/}/t2pr-statusline-test-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/home/session-state/s1" "$tmp/tasks/PROJ-7/web" "$tmp/tasks/PROJ-8/web"
failed=0
no() { echo "test-statusline: $1" >&2; failed=1; }
has() { printf '%s' "$1" | grep -Fq -- "$2"; }

unset HERDR_ENV HERDR_PANE_ID HERDR_SOCKET_PATH T2PR_SESSION T2PR_SCOPE T2PR_TASK_DIR T2PR_RECAP T2PR_RECAP_IDLE_MIN 2>/dev/null || true
T2PR_STATE_DIR=$tmp/state T2PR_CONFIG_DIR=$tmp/config COPILOT_HOME=$tmp/home T2PR_GUARD_NO_PARENTS=1
COPILOT_BIN=$tmp/bin/copilot PATH=$tmp/bin:$PATH
export T2PR_STATE_DIR T2PR_CONFIG_DIR COPILOT_HOME T2PR_GUARD_NO_PARENTS COPILOT_BIN PATH

# Fake copilot: logs its arguments, prints a fixed recap.
cat > "$tmp/bin/copilot" <<EOF
#!/bin/sh
printf '%s\n' "\$@" > "$tmp/copilot.args"
echo 'Fixed recap.'
EOF
# Fake herdr: logs each call.
cat > "$tmp/bin/herdr" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$tmp/herdr.log"
EOF
chmod +x "$tmp/bin/copilot" "$tmp/bin/herdr"

events=$tmp/home/session-state/s1/events.jsonl
# write_events <minutes ago the last turn ended> [busy]
write_events() {
  python3 -I - "$events" "$1" "${2:-}" <<'PY'
import json, sys, datetime
path, ago, busy = sys.argv[1], float(sys.argv[2]), sys.argv[3]
now = datetime.datetime.now(datetime.timezone.utc)
ts = lambda m: (now - datetime.timedelta(minutes=m)).isoformat().replace("+00:00", "Z")
ev = [
    {"type": "user.message", "timestamp": ts(ago + 3), "data": {"content": "fix login redirect"}},
    {"type": "user.message", "timestamp": ts(ago + 3), "data": {"content": "memory note", "source": "memory"}},
    {"type": "assistant.turn_start", "timestamp": ts(ago + 2), "data": {}},
    {"type": "assistant.message", "agentId": "sub1", "timestamp": ts(ago + 2), "data": {"content": "subagent secret"}},
    {"type": "tool.execution_complete", "timestamp": ts(ago + 1), "data": {"fileEdits": [{"path": "src/login.ts", "kind": "edit"}]}},
    {"type": "assistant.message", "timestamp": ts(ago), "data": {"content": "Fixed the redirect; tests pass."}},
    {"type": "assistant.turn_end", "timestamp": ts(ago), "data": {}},
    {"type": "session.usage_checkpoint", "timestamp": ts(ago), "data": {}},
    {"type": "assistant.turn_end", "agentId": "sub1", "timestamp": ts(ago), "data": {}},
]
if busy:
    ev.append({"type": "user.message", "timestamp": ts(0), "data": {"content": "next thing"}})
with open(path, "w") as f:
    for e in ev:
        f.write(json.dumps(e) + "\n")
PY
}
payload() { printf '{"session_id":"s1","session_name":"%s","transcript_path":"%s"}' "$1" "$tmp/home/session-state/s1"; }
run() { payload "${1-Fix login bug}" | python3 "$sl"; }
wait_cache() {
  i=0
  while [ "$i" -lt 50 ] && [ -e "$tmp/state/recap/s1.lock" ]; do sleep 0.1; i=$((i + 1)); done
}

# Topic: Copilot's session name outside t2pr; nothing when there is none.
write_events 0
out=$(run)
[ "$(printf '%s\n' "$out" | head -1)" = "$(printf '\033[1;36m◆ Fix login bug\033[0m')" ] || no "session name topic: $out"
out=$(run '')
[ -z "$out" ] || no "no name, no recap: nothing printed, got: $out"

# Topic: kickoff shows the ticket, then the first five title words once status.yaml has them.
out=$(T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR=$tmp/tasks/PROJ-8/web run)
has "$out" '◆ PROJ-8' || no "kickoff before status.yaml: $out"
printf "ticket: \"PROJ-7\"\ntitle: 'Handle ''orders'' and returns for every region'\n" > "$tmp/tasks/PROJ-7/web/status.yaml"
out=$(T2PR_SESSION=1 T2PR_SCOPE=kickoff T2PR_TASK_DIR=$tmp/tasks/PROJ-7/web run)
has "$out" "◆ PROJ-7 · Handle 'orders' and returns for…" || no "kickoff topic: $out"
out=$(T2PR_SESSION=1 T2PR_SCOPE=prsum T2PR_TASK_DIR='' run)
has "$out" '◆ Fix login bug' || no "prsum uses the session name: $out"

# Recap: not before 2 idle minutes, and nothing started.
write_events 1
out=$(run)
has "$out" 'recap' && no "recap before 2 idle minutes: $out"
[ ! -e "$tmp/copilot.args" ] || no "recap started before 2 idle minutes"

# Recap: idle 3 minutes starts recap.py once; the next tick shows it.
write_events 3
out=$(run)
has "$out" 'recap' && no "recap shown before it was written: $out"
wait_cache
out=$(run)
has "$out" "$(printf '\033[3;33m※ recap:\033[0m \033[3;90mFixed recap.\033[0m')" || no "recap after idle: $out"
args=$(cat "$tmp/copilot.args" 2>/dev/null || true)
has "$args" 'Developer: fix login redirect' || no "recap prompt has the developer's prompt"
has "$args" 'Edited: src/login.ts (edit)' || no "recap prompt has the edited file"
has "$args" 'Agent: Fixed the redirect; tests pass.' || no "recap prompt has the agent's reply"
has "$args" 'subagent secret' && no "recap prompt must skip subagent messages"
has "$args" 'memory note' && no "recap prompt must skip memory prompts"
has "$args" 'claude-haiku-5.5' || no "recap uses the recap model from models.sh"
has "$args" 't2pr recap' || no "a new recap session is named t2pr recap"
rm -f "$tmp/copilot.args"
run >/dev/null
[ ! -e "$tmp/copilot.args" ] || no "recap must run once per idle stretch"

# Recap: hidden as soon as the developer prompts again.
write_events 3 busy
out=$(run)
has "$out" 'recap' && no "recap while busy: $out"

# Recap: a later idle stretch resumes the same recap session without renaming it.
recap_sid=$(python3 -I -c 'import uuid; print(uuid.uuid5(uuid.NAMESPACE_URL, "t2pr-recap:s1"))')
mkdir -p "$tmp/home/session-state/$recap_sid"
write_events 4
run >/dev/null
wait_cache
args=$(cat "$tmp/copilot.args" 2>/dev/null || true)
has "$args" "$recap_sid" || no "recap resumes its fixed session id"
has "$args" 't2pr recap' && no "a resumed recap session must not pass --name"

# T2PR_RECAP=off: no recap.
write_events 9
out=$(T2PR_RECAP=off run)
has "$out" 'recap' && no "T2PR_RECAP=off still shows a recap: $out"

# herdr: the topic goes to the pane label once, not on every tick.
out=$(HERDR_ENV=1 HERDR_PANE_ID=w1:p1 run)
out=$(HERDR_ENV=1 HERDR_PANE_ID=w1:p1 run)
[ "$(wc -l < "$tmp/herdr.log" | tr -d ' ')" = 1 ] || no "herdr called $(wc -l < "$tmp/herdr.log") times, want 1"
has "$(cat "$tmp/herdr.log")" 'pane report-metadata w1:p1 --source t2pr --title Fix login bug --ttl-ms 120000' || no "herdr call: $(cat "$tmp/herdr.log")"

# Chaining: an earlier status line runs under t2pr's rows with the same stdin.
mkdir -p "$tmp/config"
echo 'grep -q "\"session_id\":\"s1\"" && echo OTHER-LINE' > "$tmp/config/statusline-next"
out=$(run)
[ "$(printf '%s\n' "$out" | tail -1)" = OTHER-LINE ] || no "chained status line: $out"
rm "$tmp/config/statusline-next"

# Install: replaces the command, keeps other settings, saves the old command for chaining.
printf '{"model": "m1", "statusLine": {"type": "command", "command": "oh-my-posh copilot"}}\n' > "$tmp/home/settings.json"
[ "$(python3 "$sl" --install)" = set ] || no "install: set"
python3 -I - "$tmp/home/settings.json" "$sl" <<'PY' || no "install: settings.json"
import json, sys, shlex
d = json.load(open(sys.argv[1]))
assert d["model"] == "m1", d
assert d["statusLine"] == {"type": "command", "command": "python3 " + shlex.quote(sys.argv[2]), "refreshInterval": 30}, d
PY
[ "$(cat "$tmp/config/statusline-next")" = 'oh-my-posh copilot' ] || no "install: old command saved"
[ "$(python3 "$sl" --install)" = kept ] || no "install: second run keeps it"
[ "$(cat "$tmp/config/statusline-next")" = 'oh-my-posh copilot' ] || no "install: rerun must not chain t2pr to itself"
printf '{ // comment\n}\n' > "$tmp/home/settings.json"
[ "$(python3 "$sl" --install)" = skipped ] || no "install: unreadable settings skipped"
[ "$(cat "$tmp/home/settings.json")" = "$(printf '{ // comment\n}')" ] || no "install: unreadable settings left alone"

[ "$failed" -eq 0 ] && echo "statusline tests passed"
exit "$failed"
