#!/usr/bin/env python3
"""t2pr status line for Copilot CLI: the session topic, always, and a recap when the session is idle.

Copilot runs this as its `statusLine` command and passes the session as JSON on stdin
(session_id, session_name, transcript_path, ...). It prints:

  ◆ <topic>          kickoff: "<TICKET> · <first five words of status.yaml title>";
                     otherwise Copilot's session name
  ※ recap: <text>    only when the agent finished a turn and nothing happened for
                     T2PR_RECAP_IDLE_MIN minutes (default 2); hidden again once you prompt
  <your own status line, if one was set before t2pr's>

The recap is written by recap.py, started in the background on the first idle tick, once per
idle stretch. Under herdr the topic also labels the pane (herdr pane report-metadata), and the
label expires two minutes after the session stops renewing it.
T2PR_RECAP=off turns the recap off.

usage: statusline.py              status line (stdin: Copilot's JSON)
       statusline.py --install    set it as Copilot's statusLine; keeps the old one chained
"""
import json
import os
import pathlib
import shlex
import subprocess
import sys
import time
from datetime import datetime

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import guard  # noqa: E402  (session marker lookup)

REFRESH_SECONDS = 30
ACTIVITY = {"user.message", "assistant.turn_start", "assistant.turn_end", "assistant.message",
            "tool.execution_start", "tool.execution_complete", "abort"}
IDLE_ENDS = {"assistant.turn_end", "abort"}
LOCK_STALE_SECONDS = 180
HERDR_TTL_MS = 120000
HERDR_RENEW_SECONDS = 60
TOPIC = "\x1b[1;36m"          # bold cyan
RECAP_LABEL = "\x1b[3;33m"    # italic yellow
RECAP_TEXT = "\x1b[3;90m"     # italic grey
RESET = "\x1b[0m"


def state_dir():
    return guard.marker_dir().parent


def config_dir():
    return pathlib.Path(os.environ.get("T2PR_CONFIG_DIR") or os.path.join(
        os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config"), "t2pr"))


def copilot_home():
    return pathlib.Path(os.environ.get("COPILOT_HOME") or os.path.join(os.path.expanduser("~"), ".copilot"))


# --- topic ---------------------------------------------------------------------------------

def yaml_value(text, key):
    """One top-level scalar from status.yaml ('x', "x" or bare). Enough for ticket and title."""
    for line in text.splitlines():
        if not line.startswith(key + ":"):
            continue
        v = line[len(key) + 1:].strip()
        if len(v) >= 2 and v[0] == v[-1] == "'":
            return v[1:-1].replace("''", "'")
        if len(v) >= 2 and v[0] == v[-1] == '"':
            return v[1:-1]
        return v
    return ""


def five_words(title):
    words = title.split()
    return " ".join(words[:5]) + ("…" if len(words) > 5 else "")


def topic(payload):
    env = guard.session()
    task_dir = env.get("T2PR_TASK_DIR", "")
    if env.get("T2PR_SCOPE") == "kickoff" and task_dir:
        task = pathlib.Path(task_dir)
        try:
            text = (task / "status.yaml").read_text()
        except OSError:
            text = ""
        ticket = yaml_value(text, "ticket") or task.parent.name
        title = yaml_value(text, "title")
        return f"{ticket} · {five_words(title)}" if title else ticket
    return (payload.get("session_name") or "").strip()


# --- idle recap ----------------------------------------------------------------------------

def tail_events(path, max_bytes=512 * 1024):
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            size = f.tell()
            f.seek(max(0, size - max_bytes))
            data = f.read()
    except OSError:
        return []
    lines = data.decode("utf-8", "replace").splitlines()
    if size > max_bytes:
        lines = lines[1:]  # first line is likely cut
    out = []
    for line in lines:
        try:
            out.append(json.loads(line))
        except ValueError:
            continue
    return out


def is_main_activity(e):
    if e.get("type") not in ACTIVITY or e.get("agentId"):
        return False
    if e.get("type") == "user.message" and (e.get("data") or {}).get("source"):
        return False  # memory and subagent prompts, not the human
    return True


def parse_ts(ts):
    try:
        return datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError):
        return None


def idle_since(events):
    """Timestamp string of the main agent's last finished turn, or None while busy."""
    for e in reversed(events):
        if is_main_activity(e):
            return e.get("timestamp") if e.get("type") in IDLE_ENDS else None
    return None


def recap(payload):
    if os.environ.get("T2PR_RECAP", "").lower() in ("off", "0", "false", "no"):
        return ""
    sid = payload.get("session_id")
    if not sid:
        return ""
    sdir = pathlib.Path(payload.get("transcript_path") or copilot_home() / "session-state" / sid)
    events_path = sdir / "events.jsonl"
    key = idle_since(tail_events(events_path))
    when = parse_ts(key) if key else None
    if when is None:
        return ""
    try:
        idle_min = float(os.environ.get("T2PR_RECAP_IDLE_MIN", "2"))
    except ValueError:
        idle_min = 2.0
    if time.time() - when < idle_min * 60:
        return ""
    cache = state_dir() / "recap" / f"{sid}.json"
    try:
        saved = json.loads(cache.read_text())
    except (OSError, ValueError):
        saved = {}
    if saved.get("key") == key:
        return saved.get("text", "")
    start_recap(events_path, key, cache)
    return ""


def start_recap(events_path, key, cache):
    cache.parent.mkdir(parents=True, exist_ok=True)
    lock = cache.with_suffix(".lock")
    try:
        if time.time() - lock.stat().st_mtime > LOCK_STALE_SECONDS:
            lock.unlink()
    except OSError:
        pass
    try:
        os.close(os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY))
    except OSError:
        return  # one is already running
    env = {k: v for k, v in os.environ.items() if not k.startswith("HERDR_")}  # child is not this pane's agent
    try:
        subprocess.Popen([sys.executable, str(HERE / "recap.py"), str(events_path), key, str(cache)],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         cwd=str(cache.parent), env=env, start_new_session=True)
    except OSError:
        lock.unlink(missing_ok=True)


# --- herdr ---------------------------------------------------------------------------------

def herdr_title(text, sid):
    """Labels the herdr pane with the topic. The label expires (HERDR_TTL_MS) unless a later tick
    renews it, so it goes away with the session; renewed at most once a minute."""
    pane = os.environ.get("HERDR_PANE_ID")
    if os.environ.get("HERDR_ENV") != "1" or not pane or not text:
        return
    seen = state_dir() / "herdr" / (pane.replace(":", "_").replace("/", "_") + ".title")
    want = f"{sid}\n{text}"
    try:
        if seen.read_text() == want and time.time() - seen.stat().st_mtime < HERDR_RENEW_SECONDS:
            return
    except OSError:
        pass
    try:
        r = subprocess.run(["herdr", "pane", "report-metadata", pane, "--source", "t2pr", "--title", text,
                            "--ttl-ms", str(HERDR_TTL_MS)],
                           stdin=subprocess.DEVNULL, capture_output=True, timeout=3)
    except (OSError, subprocess.SubprocessError):
        return
    if r.returncode == 0:
        seen.parent.mkdir(parents=True, exist_ok=True)
        seen.write_text(want)


# --- chaining the owner's own status line ------------------------------------------------

def next_file():
    return config_dir() / "statusline-next"


def chained(raw):
    try:
        cmd = next_file().read_text().strip()
    except OSError:
        return ""
    if not cmd:
        return ""
    try:
        r = subprocess.run(["/bin/sh", "-c", cmd], input=raw, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return ""
    return r.stdout.rstrip("\n")


def main():
    raw = sys.stdin.read()
    try:
        payload = json.loads(raw) if raw.strip() else {}
    except ValueError:
        payload = {}
    lines = []
    t = topic(payload)
    if t:
        lines.append(f"{TOPIC}◆ {t}{RESET}")
        herdr_title(t, payload.get("session_id", ""))
    r = recap(payload)
    if r:
        lines.append(f"{RECAP_LABEL}※ recap:{RESET} {RECAP_TEXT}{r}{RESET}")
    other = chained(raw)
    if other:
        lines.append(other)
    if lines:
        print("\n".join(lines))


# --- install ------------------------------------------------------------------------------

def install():
    """Point Copilot's statusLine at this script. A different command already there is saved to
    statusline-next and chained under t2pr's rows. Prints one status word: set | kept | skipped."""
    settings = copilot_home() / "settings.json"
    try:
        data = json.loads(settings.read_text()) if settings.exists() else {}
    except (OSError, ValueError):
        print("skipped")  # unreadable or commented settings: leave the owner's file alone
        return
    ours = f"python3 {shlex.quote(str(HERE / 'statusline.py'))}"
    current = data.get("statusLine") or {}
    cmd = current.get("command", "") if isinstance(current, dict) else ""
    if cmd == ours and current.get("refreshInterval") == REFRESH_SECONDS:
        print("kept")
        return
    if cmd and "statusline.py" not in cmd:
        config_dir().mkdir(parents=True, exist_ok=True)
        next_file().write_text(cmd + "\n")
    data["statusLine"] = {"type": "command", "command": ours, "refreshInterval": REFRESH_SECONDS}
    settings.parent.mkdir(parents=True, exist_ok=True)
    tmp = settings.with_name(settings.name + ".t2pr-tmp")
    tmp.write_text(json.dumps(data, indent=2) + "\n")
    tmp.replace(settings)
    print("set")


if __name__ == "__main__":
    if sys.argv[1:] == ["--install"]:
        install()
    else:
        main()
