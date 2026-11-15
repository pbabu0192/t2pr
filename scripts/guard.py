#!/usr/bin/env python3
"""t2pr guard: a Copilot CLI preToolUse hook that enforces scripts/deny.txt and the approval gates.

It acts only in t2pr sessions: T2PR_SESSION=1, set by the launchers, read from the hook's own
environment or from a session marker on a parent process id. Outside t2pr it
allows everything.

Blocks, for the session's scope (T2PR_SCOPE: kickoff | prsum):
- every deny.txt pattern, also when wrapped: sh/bash -c '...', $(...), `...`, env/nohup/timeout/
  sudo/xargs prefixes, absolute paths (/usr/bin/git), git global options (git -C dir, git -c k=v);
- `gh api` writes (-X other than GET, -f/-F fields, --input, GraphQL mutations), except in kickoff
  scope: PR thread replies, thread resolve/unresolve and PR/issue comments;
- `git worktree add` unless approvals.implementation.approved is true, and `git worktree remove`
  unless approvals.teardown.approved is true, in $T2PR_TASK_DIR/status.yaml.

Input: the hook JSON on stdin (camelCase toolName/toolArgs or PascalCase tool_name/tool_input).
Deny: prints {"permissionDecision": "deny", "permissionDecisionReason": ...}, the reason on
stderr, and exits 2. Allow: exits 0 with no output. Must stay fast: a hook timeout fails open.
"""
import json
import os
import pathlib
import re
import shlex
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DENY_FILE = ROOT / "scripts" / "deny.txt"
KEYS = ("T2PR_SESSION", "T2PR_SCOPE", "T2PR_TASK_DIR")
SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
WRAPPERS = {"env", "nohup", "sudo", "command", "exec", "time", "nice", "timeout", "xargs", "stdbuf"}
ALLOWED_MUTATIONS = {"addPullRequestReviewThreadReply", "resolveReviewThread", "unresolveReviewThread"}
ALLOWED_REST_WRITES = (
    re.compile(r"^/?repos/[^/]+/[^/]+/pulls/\d+/comments/\d+/replies$"),
    re.compile(r"^/?repos/[^/]+/[^/]+/issues/\d+/comments$"),
)


# --- session detection ---------------------------------------------------------------------
# Hooks may not inherit the session's environment, and macOS hides other processes'
# environments. So the launcher also writes a marker file named by the Copilot process id
# (scripts/session-marker.sh), and the guard looks for a marker on each parent process id.

def marker_dir():
    base = os.environ.get("T2PR_STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state"), "t2pr")
    return pathlib.Path(base) / "sessions"


def marker_env(pid):
    try:
        text = (marker_dir() / str(pid)).read_text()
    except OSError:
        return {}
    return dict(line.split("=", 1) for line in text.splitlines() if "=" in line)


def parent_of(pid):
    stat = pathlib.Path(f"/proc/{pid}/stat")
    if stat.exists():
        try:
            return int(stat.read_text().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            return 0
    try:
        out = subprocess.run(["ps", "-o", "ppid=", "-p", str(pid)],
                             capture_output=True, text=True, timeout=2).stdout
        return int(out.strip() or 0)
    except (OSError, subprocess.SubprocessError, ValueError):
        return 0


def session():
    env = {k: os.environ[k] for k in KEYS if k in os.environ}
    if env.get("T2PR_SESSION") == "1":
        return env
    if os.environ.get("T2PR_GUARD_NO_PARENTS") == "1":  # tests only: do not inherit a real session
        return env
    pid = os.getppid()
    for _ in range(12):
        if pid <= 1:
            break
        e = marker_env(pid)
        if e.get("T2PR_SESSION") == "1":
            return {k: e[k] for k in KEYS if k in e}
        pid = parent_of(pid)
    return {}


# --- command parsing -------------------------------------------------------------------------

def split_top(cmd):
    """Split on unquoted ; & | && || and newlines. Returns the pieces and every $(...)/`...` body."""
    parts, subs, cur, i, quote = [], [], "", 0, ""
    while i < len(cmd):
        c = cmd[i]
        if quote:
            if c == "\\" and quote == '"' and i + 1 < len(cmd):
                cur += cmd[i:i + 2]; i += 2; continue
            if c == quote:
                quote = ""
            elif quote == '"' and cmd.startswith("$(", i):
                j = matching_paren(cmd, i + 1)
                subs.append(cmd[i + 2:j]); cur += cmd[i:j + 1]; i = j + 1; continue
            cur += c; i += 1; continue
        if c in "'\"":
            quote = c; cur += c; i += 1; continue
        if c == "\\" and i + 1 < len(cmd):
            cur += cmd[i:i + 2]; i += 2; continue
        if cmd.startswith("$(", i):
            j = matching_paren(cmd, i + 1)
            subs.append(cmd[i + 2:j]); cur += cmd[i:j + 1]; i = j + 1; continue
        if c == "`":
            j = cmd.find("`", i + 1)
            j = len(cmd) if j < 0 else j
            subs.append(cmd[i + 1:j]); i = j + 1; continue
        if c in ";&|\n":
            parts.append(cur); cur = ""; i += 1; continue
        cur += c; i += 1
    parts.append(cur)
    return [p for p in parts if p.strip()], subs


def matching_paren(s, open_idx):
    depth = 0
    for j in range(open_idx, len(s)):
        if s[j] == "(":
            depth += 1
        elif s[j] == ")":
            depth -= 1
            if depth == 0:
                return j
    return len(s)


def strip_wrappers(argv):
    while argv:
        head = os.path.basename(argv[0])
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", argv[0]):
            argv = argv[1:]
        elif head in WRAPPERS:
            argv = argv[1:]
            while argv and (argv[0].startswith("-") or re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", argv[0])
                            or (head == "timeout" and re.match(r"^\d", argv[0]))):
                takes_value = head in ("nice", "stdbuf") and argv[0] in ("-n",)
                argv = argv[2:] if takes_value else argv[1:]
        else:
            break
    return argv


GIT_OPTS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"}


def normalise(argv):
    argv = list(argv)
    argv[0] = os.path.basename(argv[0])
    if argv[0] == "git":
        rest, out = argv[1:], ["git"]
        while rest and rest[0].startswith("-"):
            opt = rest.pop(0)
            if opt in GIT_OPTS_WITH_VALUE and rest:
                rest.pop(0)
        return out + rest
    return argv


def commands(cmd, depth=0):
    """Every simple command in cmd, as a normalised argv, including nested shells."""
    if depth > 5:
        return []
    out = []
    parts, subs = split_top(cmd)
    for sub in subs:
        out += commands(sub, depth + 1)
    for part in parts:
        try:
            argv = shlex.split(part, comments=True)
        except ValueError:
            argv = part.split()
        argv = strip_wrappers(argv)
        if not argv:
            continue
        if os.path.basename(argv[0]) in SHELLS:
            script = next((argv[i + 1] for i, a in enumerate(argv[:-1])
                           if a.startswith("-") and not a.startswith("--") and "c" in a), None)
            if script is not None:
                out += commands(script, depth + 1)
                continue
        out.append(normalise(argv))
    return out


# --- rules -----------------------------------------------------------------------------------

def deny_patterns(scope):
    pats = []
    for line in DENY_FILE.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        s, pattern = line.split(None, 1)
        if s in ("all", scope):
            prefix = pattern.endswith(":*")
            pats.append((shlex.split(pattern[:-2] if prefix else pattern), prefix, pattern))
    return pats


def matches(argv, words, prefix):
    return argv[:len(words)] == words if prefix else argv == words


def gh_api_write(argv, cwd):
    """(is_write, allowed_in_kickoff) for `gh api ...`."""
    method, fields, endpoint, query_texts, i = None, False, None, [], 2
    while i < len(argv):
        a = argv[i]
        if a in ("-X", "--method") and i + 1 < len(argv):
            method = argv[i + 1].upper(); i += 2; continue
        if a.startswith("--method="):
            method = a.split("=", 1)[1].upper(); i += 1; continue
        if a.startswith("-X") and len(a) > 2:
            method = a[2:].upper(); i += 1; continue
        if a in ("-f", "-F", "--field", "--raw-field") and i + 1 < len(argv):
            fields = True
            if argv[i + 1].startswith("query="):
                query_texts.append(read_value(argv[i + 1][6:], cwd))
            i += 2; continue
        if a == "--input":
            fields = True; i += 2; continue
        if a in ("-H", "--header", "--jq", "-q", "--template", "-t", "--hostname", "--cache") and i + 1 < len(argv):
            i += 2; continue
        if not a.startswith("-") and endpoint is None:
            endpoint = a
        i += 1
    endpoint = endpoint or ""
    if endpoint == "graphql":
        names = set()
        for q in query_texts:
            if q is None or re.search(r"\bmutation\b", q):
                body = q or ""
                inner = body[body.find("{") + 1:] if "{" in body else ""
                names |= set(re.findall(r"\b([A-Za-z_]\w*)\s*\(", inner)) or {"<unknown>"}
        if not names:
            return False, True
        return True, names <= ALLOWED_MUTATIONS
    write = (method not in (None, "GET")) or (fields and method != "GET")
    if not write:
        return False, True
    allowed = (method in (None, "POST")) and any(p.match(endpoint) for p in ALLOWED_REST_WRITES)
    return True, allowed


def read_value(v, cwd):
    if not v.startswith("@"):
        return v
    path = pathlib.Path(v[1:])
    if not path.is_absolute() and cwd:
        path = pathlib.Path(cwd) / path
    try:
        return path.read_text()
    except OSError:
        return None  # unreadable query file: treat as a write


def approved(task_dir, key):
    if not task_dir:
        return False
    status = pathlib.Path(task_dir) / "status.yaml"
    try:
        lines = status.read_text().splitlines()
    except OSError:
        return False
    in_approvals, current = False, None
    for line in lines:
        if re.match(r"^approvals:\s*$", line):
            in_approvals = True; continue
        if in_approvals and re.match(r"^\S", line):
            in_approvals = False
        if not in_approvals:
            continue
        m = re.match(r"^  (\w+):\s*$", line)
        if m:
            current = m.group(1); continue
        m = re.match(r"^    approved:\s*(\S+)", line)
        if m and current == key:
            return m.group(1).strip("'\"").lower() == "true"
    return False


def check(cmd, env, cwd):
    scope = env.get("T2PR_SCOPE", "kickoff")
    task_dir = env.get("T2PR_TASK_DIR", "")
    pats = deny_patterns(scope)
    for argv in commands(cmd):
        for words, prefix, raw in pats:
            if matches(argv, words, prefix):
                return f"t2pr guard: '{' '.join(argv)}' is denied ({raw}, scope {scope}). " \
                       "If the user approved it, give them the exact command to run."
        if argv[:2] == ["gh", "api"]:
            write, allowed = gh_api_write(argv, cwd)
            if write and (scope == "prsum" or not allowed):
                return f"t2pr guard: '{' '.join(argv)}' writes through the GitHub API (scope {scope}). " \
                       "Only PR comments, thread replies and thread resolves are allowed in ticket sessions."
        if argv[:3] == ["git", "worktree", "add"] and not approved(task_dir, "implementation"):
            return "t2pr guard: implementation is not approved in status.yaml " \
                   "(approvals.implementation.approved). Ask the user to approve the plan first."
        if argv[:3] == ["git", "worktree", "remove"] and not approved(task_dir, "teardown"):
            return "t2pr guard: worktree teardown is not approved in status.yaml " \
                   "(approvals.teardown.approved). Ask the user before removing a worktree."
    return None


def main():
    try:
        env = session()
    except Exception:  # never block a non-t2pr session because of a guard bug
        return 0
    if env.get("T2PR_SESSION") != "1":
        return 0
    try:
        data = json.loads(sys.stdin.read() or "{}")
        args = data.get("toolArgs", data.get("tool_input"))
        if isinstance(args, str):
            try:
                args = json.loads(args)
            except ValueError:
                args = {"command": args}
        cmd = args.get("command") if isinstance(args, dict) else None
        if not isinstance(cmd, str) or not cmd.strip():
            return 0
        reason = check(cmd, env, data.get("cwd", ""))
    except Exception as e:  # inside a t2pr session, fail closed
        reason = f"t2pr guard error: {e}"
    if reason:
        print(json.dumps({"permissionDecision": "deny", "permissionDecisionReason": reason}))
        print(reason, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
