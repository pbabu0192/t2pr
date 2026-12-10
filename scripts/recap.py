#!/usr/bin/env python3
"""Writes a one- or two-sentence recap of a Copilot session for statusline.py.

Started in the background by statusline.py once the session has been idle. Reads the recent
human prompts, the main agent's replies and the files edited, asks a small model for a recap
with one `copilot -p` call, and writes {"key", "text"} to the cache file. Removes the lock
(<cache>.lock) when done.

Each Copilot session gets one recap session (a fixed UUID from the session id), resumed on later
idle stretches, so the Sessions list gains at most one "t2pr recap" entry per session.

usage: recap.py <events.jsonl> <key> <cache.json>
  key  the timestamp of the finished turn the recap belongs to
Env: T2PR_RECAP_MODEL (default: t2pr_recap_model in models.sh), COPILOT_BIN, COPILOT_HOME.
"""
import json
import os
import pathlib
import re
import subprocess
import sys
import uuid

HERE = pathlib.Path(__file__).resolve().parent
MAX_EXCERPT = 10000
PROMPT = """You write the recap line a developer sees when they come back to a coding-agent session \
after a break. From the transcript excerpt below, write ONE sentence of at most 25 words: what the \
session is working on, the latest change (a file or decision), and what waits next. Plain text, no \
preamble, no markdown, no quotes. Do not use tools.

Transcript excerpt (oldest first):
"""


def default_model():
    try:
        text = (HERE / "models.sh").read_text()
    except OSError:
        return "claude-haiku-5.5"
    m = re.search(r"^t2pr_recap_model=(\S+)", text, re.M)
    return m.group(1) if m else "claude-haiku-5.5"


def clip(text, n):
    text = " ".join((text or "").split())
    if len(text) <= n:
        return text
    cut = text[: n - 1]
    return (cut.rsplit(" ", 1)[0] if " " in cut else cut) + "…"


def excerpt(events_path, max_bytes=2 * 1024 * 1024):
    try:
        with open(events_path, "rb") as f:
            f.seek(0, 2)
            size = f.tell()
            f.seek(max(0, size - max_bytes))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except OSError:
        return ""
    if size > max_bytes:
        lines = lines[1:]
    items = []
    for line in lines:
        try:
            e = json.loads(line)
        except ValueError:
            continue
        t, d = e.get("type"), e.get("data") or {}
        if t == "user.message" and not e.get("agentId") and not d.get("source"):
            items.append("Developer: " + clip(d.get("content"), 500))
        elif t == "assistant.message" and not e.get("agentId") and (d.get("content") or "").strip():
            items.append("Agent: " + clip(d.get("content"), 700))
        elif t == "tool.execution_complete":
            for fe in d.get("fileEdits") or []:
                if isinstance(fe, dict) and fe.get("path"):
                    items.append(f"Edited: {fe['path']} ({fe.get('kind', 'edit')})")
    out, total = [], 0
    for item in reversed(items):
        if total + len(item) > MAX_EXCERPT:
            break
        out.append(item)
        total += len(item) + 1
    return "\n".join(reversed(out))


def ask(text, sid):
    """Runs the model. Returns the reply, or '' on failure."""
    home = pathlib.Path(os.environ.get("COPILOT_HOME") or pathlib.Path.home() / ".copilot")
    recap_sid = str(uuid.uuid5(uuid.NAMESPACE_URL, "t2pr-recap:" + sid))
    cmd = [os.environ.get("COPILOT_BIN", "copilot"), "-p", PROMPT + text, "-s",
           "--session-id", recap_sid,
           "--model", os.environ.get("T2PR_RECAP_MODEL") or default_model(),
           "--no-custom-instructions", "--disable-builtin-mcps", "--no-ask-user", "--available-tools="]
    if not (home / "session-state" / recap_sid).exists():
        cmd += ["-n", "t2pr recap"]  # --name only works on a new session
    try:
        r = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.SubprocessError):
        return ""
    return clip(r.stdout, 320) if r.returncode == 0 else ""


def main():
    if len(sys.argv) != 4:
        print("usage: recap.py <events.jsonl> <key> <cache.json>", file=sys.stderr)
        return 2
    events_path, key, cache = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3])
    try:
        text = excerpt(events_path)
        reply = ask(text, cache.stem) if text else ""
        tmp = cache.with_suffix(".tmp")
        tmp.write_text(json.dumps({"key": key, "text": reply}) + "\n")
        tmp.replace(cache)
    finally:
        cache.with_suffix(".lock").unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
